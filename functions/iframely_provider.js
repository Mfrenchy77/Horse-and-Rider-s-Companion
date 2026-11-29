/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const crypto = require('node:crypto');
const {
  APP_USER_AGENT,
  MAX_HTML_BYTES,
  cleanHostname,
  dedupUrls,
  isPlausibleImageUrl,
  isVideoPageUrl,
  probeImageUrl,
  readTextWithLimit,
  safeFetch,
  safeHttpUrl,
  sanitizeMetaText,
} = require('./link_preview');

const IFRAMELY_API_ENDPOINT = 'https://iframe.ly/api/iframely';
const DEFAULT_IFRAMELY_ENABLED = false;
const DEFAULT_IFRAMELY_MONTHLY_BUDGET = 400;
const MIN_MONTHLY_BUDGET = 1;
const MAX_MONTHLY_BUDGET = 100000;
const DEFAULT_IFRAMELY_TIMEOUT_MS = 6000;
const DEFAULT_SUCCESS_CACHE_TTL_MS = 24 * 60 * 60 * 1000;
const DEFAULT_NEGATIVE_CACHE_TTL_MS = 6 * 60 * 60 * 1000;
const IFRAMELY_QUOTA_COLLECTION = 'LinkPreviewProviderQuotas';
const IFRAMELY_CACHE_COLLECTION = 'LinkPreviewProviderCache';

const INELIGIBLE_EXTENSIONS = new Set([
  '.pdf',
  '.zip',
  '.gz',
  '.tar',
  '.exe',
  '.dmg',
  '.apk',
  '.mp4',
  '.mov',
  '.m4v',
  '.webm',
  '.mp3',
  '.wav',
  '.m4a',
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.svg',
  '.bmp',
  '.ico',
  '.xml',
  '.json',
  '.csv',
]);

const PRIVATE_OR_AUTH_PATH_RE = new RegExp(
    '^/(login|signin|sign-in|logout|signout|wp-admin|account|accounts/(login|signin|sign-in)|checkout|cart|settings|messages)(/|$)',
    'i',
);
const MEDIA_DISALLOWED_REL_RE = /\b(logo|icon|favicon|avatar|badge|brand)\b/i;

function parseMonthlyBudget(rawValue, fallback = DEFAULT_IFRAMELY_MONTHLY_BUDGET) {
  const num = Number.parseInt(String(rawValue ?? ''), 10);
  if (!Number.isFinite(num) || num <= 0) return fallback;
  return Math.max(MIN_MONTHLY_BUDGET, Math.min(MAX_MONTHLY_BUDGET, num));
}

function utcMonthKey(nowMs = Date.now()) {
  const d = new Date(nowMs);
  const year = d.getUTCFullYear();
  const month = String(d.getUTCMonth() + 1).padStart(2, '0');
  return `iframely_${year}_${month}`;
}

function normalizeUrlForCache(rawUrl) {
  try {
    const u = new URL(String(rawUrl || '').trim());
    u.hash = '';
    return u.toString();
  } catch {
    return String(rawUrl || '').trim();
  }
}

function hashUrlKey(rawUrl) {
  const normalized = normalizeUrlForCache(rawUrl);
  return crypto.createHash('sha256').update(normalized).digest('hex');
}

function redactSecret(text, apiKey) {
  let out = String(text || '');
  if (!out) return '';
  out = out.replace(/([?&](?:api_key|key)=)[^&\s"']+/gi, '$1[REDACTED]');
  const cleanKey = typeof apiKey === 'string' ? apiKey.trim() : '';
  if (cleanKey) {
    out = out.split(cleanKey).join('[REDACTED]');
    const encoded = encodeURIComponent(cleanKey);
    if (encoded && encoded !== cleanKey) {
      out = out.split(encoded).join('[REDACTED]');
    }
  }
  return out;
}

function containsSensitiveKeyOrEmbedHost(urlStr, apiKey) {
  if (!urlStr || typeof urlStr !== 'string') return false;
  const cleanKey = typeof apiKey === 'string' ? apiKey.trim() : '';
  if (cleanKey) {
    if (urlStr.includes(cleanKey) || urlStr.includes(encodeURIComponent(cleanKey))) {
      return true;
    }
  }
  try {
    const u = new URL(urlStr);
    const host = u.hostname.toLowerCase();
    if (/(^|\.)(iframe\.ly|iframely\.net)$/i.test(host)) return true;
    if (u.searchParams.has('api_key') || u.searchParams.has('key')) return true;
    return false;
  } catch {
    return true;
  }
}

function isEligibleForIframely(rawUrl) {
  if (typeof rawUrl !== 'string' || !rawUrl.trim()) return false;
  let parsed;
  try {
    parsed = new URL(rawUrl.trim());
  } catch {
    return false;
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return false;
  if (parsed.username || parsed.password) return false;
  const host = parsed.hostname.toLowerCase();
  if (!host || host === 'localhost' || host.endsWith('.local') || host.endsWith('.internal')) {
    return false;
  }
  if (/(^|\.)(iframe\.ly|iframely\.net)$/i.test(host)) return false;

  const pathLower = parsed.pathname.toLowerCase();
  if (PRIVATE_OR_AUTH_PATH_RE.test(pathLower)) return false;
  for (const ext of INELIGIBLE_EXTENSIONS) {
    if (pathLower.endsWith(ext)) return false;
  }
  return true;
}

function asArray(val) {
  if (!val) return [];
  if (Array.isArray(val)) return val;
  if (typeof val === 'object') return [val];
  return [];
}

function collectLinkHrefSet(linkItems, baseUrl) {
  const out = new Set();
  for (const item of asArray(linkItems)) {
    const href = safeHttpUrl(item?.href, baseUrl);
    if (href) out.add(href);
  }
  return out;
}

function inferIframelyResourceType(data, canonicalUrl, description) {
  if (isVideoPageUrl(canonicalUrl)) return 'video';
  const metaMedium = String(data?.meta?.medium || '').toLowerCase();
  if (metaMedium === 'video') return 'video';

  const players = asArray(data?.links?.player);
  for (const player of players) {
    const mime = String(player?.type || '').toLowerCase();
    if (mime.startsWith('video/')) return 'video';
  }
  try {
    const u = new URL(canonicalUrl);
    if (/\/(reel|reels|video|videos|watch)\b/i.test(u.pathname) && players.length > 0) {
      return 'video';
    }
  } catch {
    // ignore
  }

  if (metaMedium === 'article') return 'externalArticle';
  try {
    const host = cleanHostname(canonicalUrl).toLowerCase();
    const isSocialHost =
      host === 'facebook.com' ||
      host.endsWith('.facebook.com') ||
      host === 'fb.com' ||
      host === 'instagram.com' ||
      host.endsWith('.instagram.com') ||
      host === 'x.com' ||
      host === 'twitter.com';
    if (!isSocialHost && description.length >= 40) {
      return 'externalArticle';
    }
  } catch {
    // ignore
  }
  return 'link';
}

function errorStatusToMetric(status) {
  if (status === 403) return 'error403Count';
  if (status === 404 || status === 410) return 'error404Count';
  if (status === 429) return 'error429Count';
  return 'error5xxCount';
}

function isNegativeCacheableStatus(status) {
  return status === 403 || status === 404 || status === 410;
}

function extractIframelyError(data) {
  if (!data || typeof data !== 'object') return null;
  const status = Number(data.status);
  const hasErrorStatus = Number.isInteger(status) && status >= 400;
  const hasErrorField = typeof data.error === 'string' && data.error.trim().length > 0;
  if (!hasErrorStatus && !hasErrorField) return null;
  if (data.meta && typeof data.meta === 'object' && Object.keys(data.meta).length > 0) {
    return null;
  }
  const rawOrigin = Number(data.origin_status);
  return {
    status: hasErrorStatus ? status : 502,
    code: typeof data.code === 'string' ? data.code.slice(0, 80) : '',
    originStatus: Number.isInteger(rawOrigin) ? rawOrigin : null,
  };
}

function parseIframelyResponse(data, targetUrl, {apiKey = ''} = {}) {
  if (!data || typeof data !== 'object') return null;

  const rawCanonical =
    safeHttpUrl(data?.meta?.canonical, targetUrl) ||
    safeHttpUrl(data?.url, targetUrl) ||
    safeHttpUrl(targetUrl, targetUrl) ||
    targetUrl;
  const canonicalUrl = containsSensitiveKeyOrEmbedHost(rawCanonical, apiKey) ?
    (safeHttpUrl(targetUrl, targetUrl) || targetUrl) :
    rawCanonical;

  const title = sanitizeMetaText(data?.meta?.title || '', 240);
  const description = sanitizeMetaText(data?.meta?.description || '', 500);
  const siteName =
    sanitizeMetaText(data?.meta?.site || '', 120) ||
    cleanHostname(canonicalUrl);

  const logoAndIconUrls = new Set([
    ...collectLinkHrefSet(data?.links?.logo, canonicalUrl),
    ...collectLinkHrefSet(data?.links?.icon, canonicalUrl),
  ]);

  const rawThumbnails = [
    ...asArray(data?.links?.thumbnail),
    ...asArray(data?.links?.image).filter((item) => {
      const type = String(item?.type || '').toLowerCase();
      return !type || type.startsWith('image/');
    }),
  ];

  const scoredThumbs = [];
  for (const item of rawThumbnails) {
    const href = safeHttpUrl(item?.href, canonicalUrl);
    if (!href) continue;
    if (logoAndIconUrls.has(href)) continue;
    if (containsSensitiveKeyOrEmbedHost(href, apiKey)) continue;
    if (!isPlausibleImageUrl(href)) continue;

    const relText = Array.isArray(item?.rel) ? item.rel.join(' ') : String(item?.rel || '');
    if (MEDIA_DISALLOWED_REL_RE.test(relText)) continue;

    const width = Number(item?.media?.width);
    const height = Number(item?.media?.height);
    if (Number.isFinite(width) && width > 0 && width < 120) continue;
    if (Number.isFinite(height) && height > 0 && height < 80) continue;

    const area = (Number.isFinite(width) && width > 0 ? width : 600) *
      (Number.isFinite(height) && height > 0 ? height : 315);
    const mime = String(item?.type || '').toLowerCase();
    const isGif = mime === 'image/gif' || /\.gif(\?|$)/i.test(href);
    scoredThumbs.push({href, score: area - (isGif ? 100000 : 0)});
  }

  scoredThumbs.sort((a, b) => b.score - a.score);
  const candidateImages = dedupUrls(scoredThumbs.map((entry) => entry.href)).slice(0, 6);

  if (!title && !description && candidateImages.length === 0) return null;

  const resourceType = inferIframelyResourceType(data, canonicalUrl, description);
  return {
    url: canonicalUrl,
    canonicalUrl,
    title,
    description,
    candidateImages,
    siteName,
    resourceType,
  };
}

function createMemoryMonthlyQuotaStore({nowFn = Date.now} = {}) {
  const docs = new Map();
  return {
    async reserve(monthlyBudget) {
      const budget = parseMonthlyBudget(monthlyBudget);
      const now = nowFn();
      const monthKey = utcMonthKey(now);
      const existing = docs.get(monthKey) || {provider: 'iframely', monthKey, used: 0, budget};
      if (existing.used >= budget) {
        const updated = {
          ...existing,
          budget,
          quotaBlockedCount: (existing.quotaBlockedCount || 0) + 1,
          updatedAtMs: now,
        };
        docs.set(monthKey, updated);
        return {allowed: false, used: existing.used, budget, monthKey};
      }
      const nextUsed = existing.used + 1;
      docs.set(monthKey, {
        ...existing,
        used: nextUsed,
        budget,
        updatedAtMs: now,
      });
      return {allowed: true, used: nextUsed, budget, monthKey};
    },
    async recordMetric(monthKey, metricName) {
      const key = monthKey || utcMonthKey(nowFn());
      const existing = docs.get(key) || {provider: 'iframely', monthKey: key, used: 0};
      docs.set(key, {
        ...existing,
        [metricName]: (existing[metricName] || 0) + 1,
        updatedAtMs: nowFn(),
      });
    },
    snapshot(monthKey) {
      return docs.get(monthKey || utcMonthKey(nowFn())) || null;
    },
  };
}

function createFirestoreMonthlyQuotaStore(
    firestore,
    {collectionName = IFRAMELY_QUOTA_COLLECTION, nowFn = Date.now} = {},
) {
  if (!firestore) return createMemoryMonthlyQuotaStore({nowFn});

  return {
    async reserve(monthlyBudget) {
      const budget = parseMonthlyBudget(monthlyBudget);
      const now = nowFn();
      const monthKey = utcMonthKey(now);
      const ref = firestore.collection(collectionName).doc(monthKey);
      try {
        return await firestore.runTransaction(async (tx) => {
          const snap = await tx.get(ref);
          const data = snap.exists ? (snap.data() || {}) : {};
          const used = Number.isInteger(data.used) && data.used >= 0 ? data.used : 0;
          if (used >= budget) {
            const blocked = (Number(data.quotaBlockedCount) || 0) + 1;
            tx.set(ref, {
              provider: 'iframely',
              monthKey,
              used,
              budget,
              quotaBlockedCount: blocked,
              updatedAtMs: now,
            }, {merge: true});
            return {allowed: false, used, budget, monthKey};
          }
          const nextUsed = used + 1;
          tx.set(ref, {
            provider: 'iframely',
            monthKey,
            used: nextUsed,
            budget,
            updatedAtMs: now,
          }, {merge: true});
          return {allowed: true, used: nextUsed, budget, monthKey};
        });
      } catch {
        // Fail-closed: never spend paid external API quota if shared quota state cannot be verified.
        return {allowed: false, used: 0, budget, monthKey, error: true};
      }
    },
    async recordMetric(monthKey, metricName) {
      const key = monthKey || utcMonthKey(nowFn());
      const ref = firestore.collection(collectionName).doc(key);
      try {
        await firestore.runTransaction(async (tx) => {
          const snap = await tx.get(ref);
          const data = snap.exists ? (snap.data() || {}) : {};
          const prev = Number(data[metricName]) || 0;
          tx.set(ref, {
            provider: 'iframely',
            monthKey: key,
            [metricName]: prev + 1,
            updatedAtMs: nowFn(),
          }, {merge: true});
        });
      } catch {
        // Non-fatal metric update failure
      }
    },
  };
}

function createMemoryIframelyCache({maxEntries = 300, nowFn = Date.now} = {}) {
  const map = new Map();
  return {
    async get(rawUrl) {
      const key = hashUrlKey(rawUrl);
      const entry = map.get(key);
      if (!entry) return {hit: false, value: null};
      if (nowFn() >= entry.expiresAtMs) {
        map.delete(key);
        return {hit: false, value: null};
      }
      return {hit: true, value: entry.value};
    },
    async set(rawUrl, value, ttlMs) {
      if (!Number.isFinite(ttlMs) || ttlMs <= 0) return;
      const key = hashUrlKey(rawUrl);
      if (map.has(key)) map.delete(key);
      while (map.size >= maxEntries) {
        const oldest = map.keys().next().value;
        if (oldest === undefined) break;
        map.delete(oldest);
      }
      map.set(key, {value, expiresAtMs: nowFn() + ttlMs});
    },
  };
}

function createFirestoreIframelyCache(
    firestore,
    {collectionName = IFRAMELY_CACHE_COLLECTION, nowFn = Date.now} = {},
) {
  if (!firestore) return null;
  return {
    async get(rawUrl) {
      try {
        const snap = await firestore.collection(collectionName).doc(hashUrlKey(rawUrl)).get();
        if (!snap.exists) return {hit: false, value: null};
        const data = snap.data() || {};
        if (!Number.isFinite(data.expiresAtMs) || nowFn() >= data.expiresAtMs) {
          return {hit: false, value: null};
        }
        if (data.negative === true) return {hit: true, value: null};
        const payload = data.payload;
        if (!payload || typeof payload !== 'object') return {hit: false, value: null};
        return {hit: true, value: payload};
      } catch {
        return {hit: false, value: null};
      }
    },
    async set(rawUrl, value, ttlMs) {
      if (!Number.isFinite(ttlMs) || ttlMs <= 0) return;
      try {
        await firestore.collection(collectionName).doc(hashUrlKey(rawUrl)).set({
          expiresAtMs: nowFn() + ttlMs,
          negative: value == null,
          payload: value || null,
          updatedAtMs: nowFn(),
        });
      } catch {
        // Non-fatal cache write failure
      }
    },
  };
}

function buildIframelyApiUrl(targetUrl, apiKey, endpoint = IFRAMELY_API_ENDPOINT) {
  const u = new URL(endpoint);
  u.searchParams.set('url', targetUrl);
  u.searchParams.set('api_key', apiKey);
  u.searchParams.set('omit_script', '1');
  return u.toString();
}

function createIframelyAdapter({
  enabled = DEFAULT_IFRAMELY_ENABLED,
  getApiKey = () => '',
  monthlyBudget = DEFAULT_IFRAMELY_MONTHLY_BUDGET,
  timeoutMs = DEFAULT_IFRAMELY_TIMEOUT_MS,
  apiEndpoint = IFRAMELY_API_ENDPOINT,
  quotaStore = createMemoryMonthlyQuotaStore(),
  cacheStore = null,
  memoryCache = createMemoryIframelyCache(),
  successCacheTtlMs = DEFAULT_SUCCESS_CACHE_TTL_MS,
  negativeCacheTtlMs = DEFAULT_NEGATIVE_CACHE_TTL_MS,
  nowFn = Date.now,
  fetchFn = fetch,
  lookupFn,
  probeImageFn = probeImageUrl,
  logger = null,
} = {}) {
  const effectiveBudget = parseMonthlyBudget(monthlyBudget);
  const inFlight = new Map();

  const logSafe = (level, msg, meta = {}) => {
    const fn = logger?.[level];
    if (typeof fn === 'function') fn(msg, meta);
  };

  return {
    name: 'iframely',
    isEnabled: () => Boolean(enabled),
    async lookup(targetUrl, {parentSignal} = {}) {
      if (!enabled) return null;
      if (!isEligibleForIframely(targetUrl)) return null;

      const cacheKey = normalizeUrlForCache(targetUrl);
      if (memoryCache) {
        const memHit = await memoryCache.get(cacheKey);
        if (memHit.hit) {
          await quotaStore.recordMetric(utcMonthKey(nowFn()), 'cacheHitCount');
          return memHit.value;
        }
      }

      const existing = inFlight.get(cacheKey);
      if (existing) return existing;

      const run = async () => {
        if (cacheStore) {
          const sharedHit = await cacheStore.get(cacheKey);
          if (sharedHit.hit) {
            if (memoryCache) {
              const ttl = sharedHit.value ? successCacheTtlMs : negativeCacheTtlMs;
              await memoryCache.set(cacheKey, sharedHit.value, ttl);
            }
            await quotaStore.recordMetric(utcMonthKey(nowFn()), 'cacheHitCount');
            return sharedHit.value;
          }
        }

        let apiKey = '';
        try {
          apiKey = String(getApiKey?.() || '').trim();
        } catch (e) {
          logSafe('warn', 'Iframely secret unavailable', {
            provider: 'iframely',
            code: String(e?.code || 'secret_error'),
          });
          return null;
        }
        if (!apiKey) {
          logSafe('warn', 'Iframely API key is empty; skipping fallback', {provider: 'iframely'});
          return null;
        }

        const reservation = await quotaStore.reserve(effectiveBudget);
        if (!reservation.allowed) {
          logSafe('warn', 'Iframely monthly quota exhausted or unavailable', {
            provider: 'iframely',
            monthKey: reservation.monthKey,
            used: reservation.used,
            budget: reservation.budget,
          });
          return null;
        }

        const timeoutSignal = AbortSignal.timeout(timeoutMs);
        const signal = parentSignal && typeof AbortSignal.any === 'function' ?
          AbortSignal.any([parentSignal, timeoutSignal]) :
          timeoutSignal;

        const cacheBoth = async (val, ttl) => {
          if (memoryCache) await memoryCache.set(cacheKey, val, ttl);
          if (cacheStore) await cacheStore.set(cacheKey, val, ttl);
        };

        let hostForLog = '';
        try {
          hostForLog = cleanHostname(targetUrl);
          const requestUrl = buildIframelyApiUrl(targetUrl, apiKey, apiEndpoint);
          const resp = await safeFetch(requestUrl, {
            method: 'GET',
            headers: {
              'user-agent': APP_USER_AGENT,
              'accept': 'application/json',
            },
            signal,
            fetchFn,
            lookupFn,
          });

          if (!resp.ok) {
            const status = resp.status;
            await resp.body?.cancel?.();
            await quotaStore.recordMetric(reservation.monthKey, errorStatusToMetric(status));
            if (isNegativeCacheableStatus(status)) {
              await cacheBoth(null, negativeCacheTtlMs);
            }
            logSafe('info', 'Iframely upstream failure', {
              provider: 'iframely',
              status,
              host: hostForLog,
            });
            return null;
          }

          let payloadText;
          try {
            payloadText = await readTextWithLimit(resp, MAX_HTML_BYTES);
          } catch {
            await quotaStore.recordMetric(reservation.monthKey, 'parseErrorCount');
            return null;
          }

          let data;
          try {
            data = JSON.parse(payloadText);
          } catch {
            await quotaStore.recordMetric(reservation.monthKey, 'parseErrorCount');
            return null;
          }

          const apiError = extractIframelyError(data);
          if (apiError) {
            await quotaStore.recordMetric(reservation.monthKey, errorStatusToMetric(apiError.status));
            if (isNegativeCacheableStatus(apiError.status)) {
              await cacheBoth(null, negativeCacheTtlMs);
            }
            const logMeta = {
              provider: 'iframely',
              status: apiError.status,
              host: hostForLog,
            };
            if (apiError.code) logMeta.code = apiError.code;
            if (apiError.originStatus !== null) logMeta.originStatus = apiError.originStatus;
            logSafe('info', 'Iframely upstream failure', logMeta);
            return null;
          }

          const parsed = parseIframelyResponse(data, targetUrl, {apiKey});
          if (!parsed) {
            await quotaStore.recordMetric(reservation.monthKey, 'emptyCount');
            await cacheBoth(null, negativeCacheTtlMs);
            return null;
          }

          const probeBatch = parsed.candidateImages.slice(0, 3);
          const probeResults = await Promise.all(
              probeBatch.map(async (candidate) => ({
                candidate,
                ...(await probeImageFn(candidate, signal, {fetchFn, lookupFn})),
              })),
          );

          const validated = [];
          const definitelyBroken = new Set();
          const unconfirmed = [];
          for (const check of probeResults) {
            if (check.ok) {
              validated.push(check.candidate);
            } else if (check.status === 400 || check.status === 404 || check.status === 410) {
              definitelyBroken.add(check.candidate);
            } else {
              // SiteGround/WAFs on GCP can answer image probes with 202/200 HTML challenges,
              // 403, 429, or 503. Keep the Iframely-reported thumbnail as unvalidated so the
              // user's browser can load or proxy it normally.
              unconfirmed.push(check.candidate);
            }
          }

          let image = '';
          let images = [];
          let imageValidated = false;
          if (validated.length > 0) {
            image = validated[0];
            images = dedupUrls([
              ...validated,
              ...parsed.candidateImages.filter((u) => !definitelyBroken.has(u)),
            ]).slice(0, 6);
            imageValidated = true;
          } else if (unconfirmed.length > 0) {
            image = unconfirmed[0];
            images = dedupUrls([
              ...unconfirmed,
              ...parsed.candidateImages.filter((u) => !definitelyBroken.has(u)),
            ]).slice(0, 6);
            imageValidated = false;
          }

          if (!parsed.title && !parsed.description && !image) {
            await quotaStore.recordMetric(reservation.monthKey, 'emptyCount');
            await cacheBoth(null, negativeCacheTtlMs);
            return null;
          }

          const result = {
            url: parsed.url,
            canonicalUrl: parsed.canonicalUrl,
            title: parsed.title,
            description: parsed.description,
            image,
            images,
            imageValidated,
            siteName: parsed.siteName,
            resourceType: parsed.resourceType,
            metadataSource: 'secondary:iframely',
          };

          await quotaStore.recordMetric(reservation.monthKey, 'successCount');
          await cacheBoth(result, successCacheTtlMs);
          return result;
        } catch (err) {
          const metric = err?.name === 'TimeoutError' ? 'timeoutCount' : 'error5xxCount';
          await quotaStore.recordMetric(reservation.monthKey, metric);
          logSafe('warn', 'Iframely lookup failed safely', {
            provider: 'iframely',
            host: hostForLog,
            error: redactSecret(err?.message || err, apiKey),
          });
          return null;
        }
      };

      const promise = run();
      inFlight.set(cacheKey, promise);
      try {
        return await promise;
      } finally {
        if (inFlight.get(cacheKey) === promise) {
          inFlight.delete(cacheKey);
        }
      }
    },
  };
}

module.exports = {
  DEFAULT_IFRAMELY_ENABLED,
  DEFAULT_IFRAMELY_MONTHLY_BUDGET,
  DEFAULT_IFRAMELY_TIMEOUT_MS,
  DEFAULT_NEGATIVE_CACHE_TTL_MS,
  DEFAULT_SUCCESS_CACHE_TTL_MS,
  IFRAMELY_API_ENDPOINT,
  IFRAMELY_CACHE_COLLECTION,
  IFRAMELY_QUOTA_COLLECTION,
  buildIframelyApiUrl,
  containsSensitiveKeyOrEmbedHost,
  createFirestoreIframelyCache,
  createFirestoreMonthlyQuotaStore,
  createIframelyAdapter,
  createMemoryIframelyCache,
  createMemoryMonthlyQuotaStore,
  extractIframelyError,
  hashUrlKey,
  isEligibleForIframely,
  parseIframelyResponse,
  parseMonthlyBudget,
  redactSecret,
  utcMonthKey,
};
