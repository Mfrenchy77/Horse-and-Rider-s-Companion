/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const dns = require('node:dns');
const net = require('node:net');

const APP_USER_AGENT =
  'HorseAndRidersCompanion/1.0 (+https://horse-and-riders-compani-d2bd4.web.app)';

const DEFAULT_HEADERS = {
  'user-agent': APP_USER_AGENT,
  'accept':
    'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  'accept-language': 'en-US,en;q=0.9',
};

const IMAGE_HEADERS = {
  'user-agent': APP_USER_AGENT,
  'accept': 'image/avif,image/webp,image/png,image/jpeg,*/*;q=0.8',
};

const MAX_HTML_BYTES = 2 * 1024 * 1024;
const MAX_REDIRECTS = 5;
const REQUEST_TIMEOUT_MS = 9000;
const RATE_WINDOW_MS = 60 * 1000;
const RATE_LIMIT_MAX = 30;
const MAX_RATE_KEYS = 2000;

const ALLOWED_ORIGINS = new Set([
  'https://horse-and-riders-compani-d2bd4.web.app',
  'https://horse-and-riders-compani-d2bd4.firebaseapp.com',
  'https://horseandriderscompanion.com',
  'https://www.horseandriderscompanion.com',
]);

class HttpStatusError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

let cheerioMod = null;
let jsdomMod = null;
let readabilityMod = null;

function getCheerio() {
  if (!cheerioMod) cheerioMod = require('cheerio');
  return cheerioMod;
}

function getReadability() {
  if (!jsdomMod) jsdomMod = require('jsdom');
  if (!readabilityMod) readabilityMod = require('@mozilla/readability');
  return {
    JSDOM: jsdomMod.JSDOM,
    Readability: readabilityMod.Readability,
  };
}

function isOriginAllowed(origin, {allowLocalhost = false} = {}) {
  if (!origin || typeof origin !== 'string') return false;
  if (ALLOWED_ORIGINS.has(origin)) return true;
  if (allowLocalhost && /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i.test(origin)) {
    return true;
  }
  return false;
}

function applyCors(req, res, {allowLocalhost = process.env.FUNCTIONS_EMULATOR === 'true'} = {}) {
  const origin = req?.headers?.origin;
  res.set?.('Vary', 'Origin');
  if (origin) {
    if (!isOriginAllowed(origin, {allowLocalhost})) {
      res.status(403).json({error: 'Origin not allowed'});
      return false;
    }
    res.set?.('Access-Control-Allow-Origin', origin);
    res.set?.('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.set?.('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.set?.('Access-Control-Max-Age', '3600');
  }
  if (req?.method === 'OPTIONS') {
    if (typeof res.send === 'function') {
      res.status(204).send('');
    } else {
      res.status(204).json({});
    }
    return false;
  }
  return true;
}

function ipv4Bytes(ip) {
  const parts = ip.split('.');
  if (parts.length !== 4) return null;
  const nums = parts.map((p) => Number(p));
  if (nums.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) return null;
  return nums;
}

function extractMappedIpv4(normalizedIp) {
  const lower = normalizedIp.toLowerCase();
  let rest = null;
  if (lower.startsWith('::ffff:')) {
    rest = lower.slice('::ffff:'.length);
  } else {
    const expandedMatch = lower.match(/^(?:0{1,4}:){5}ffff:(.+)$/i);
    if (expandedMatch) rest = expandedMatch[1];
  }
  if (!rest) return null;
  if (net.isIPv4(rest)) return rest;
  const hexGroups = rest.split(':');
  if (hexGroups.length !== 2) return null;
  const hi = Number.parseInt(hexGroups[0], 16);
  const lo = Number.parseInt(hexGroups[1], 16);
  if (!Number.isInteger(hi) || !Number.isInteger(lo)) return null;
  if (hi < 0 || hi > 0xffff || lo < 0 || lo > 0xffff) return null;
  return `${(hi >> 8) & 0xff}.${hi & 0xff}.${(lo >> 8) & 0xff}.${lo & 0xff}`;
}

function isDisallowedIp(rawIp) {
  if (!rawIp || typeof rawIp !== 'string') return true;
  const ip = rawIp.trim().replace(/^\[/, '').replace(/\]$/, '').split('%')[0].toLowerCase();
  const mapped = extractMappedIpv4(ip);
  if (mapped) return isDisallowedIp(mapped);

  const family = net.isIP(ip);
  if (family === 4) {
    const b = ipv4Bytes(ip);
    if (!b) return true;
    const [a, c] = b;
    if (a === 0 || a === 10 || a === 127) return true;
    if (a === 100 && c >= 64 && c <= 127) return true;
    if (a === 169 && c === 254) return true;
    if (a === 172 && c >= 16 && c <= 31) return true;
    if (a === 192 && c === 0 && (b[2] === 0 || b[2] === 2)) return true;
    if (a === 192 && c === 168) return true;
    if (a === 198 && (c === 18 || c === 19)) return true;
    if (a === 198 && c === 51 && b[2] === 100) return true;
    if (a === 203 && c === 0 && b[2] === 113) return true;
    if (a >= 224) return true;
    return false;
  }

  if (family === 6) {
    if (ip === '::' || ip === '::1') return true;
    const firstHex = ip.split(':')[0];
    if (firstHex.startsWith('fc') || firstHex.startsWith('fd')) return true;
    if (firstHex.startsWith('fe8') || firstHex.startsWith('fe9') ||
        firstHex.startsWith('fea') || firstHex.startsWith('feb')) {
      return true;
    }
    if (firstHex.startsWith('ff')) return true;
    if (ip.startsWith('2001:db8:') || ip.startsWith('2001:0db8:')) return true;
    return false;
  }

  return true;
}

async function defaultLookupFn(hostname, opts) {
  return dns.promises.lookup(hostname, opts);
}

async function assertSafeRemoteUrl(rawUrl, {lookupFn = defaultLookupFn} = {}) {
  let parsed;
  try {
    parsed = new URL(rawUrl);
  } catch {
    throw new HttpStatusError(400, 'Invalid URL');
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new HttpStatusError(400, 'Only HTTP and HTTPS URLs are supported');
  }
  if (parsed.username || parsed.password) {
    throw new HttpStatusError(400, 'URL credentials are not allowed');
  }

  const host = parsed.hostname.toLowerCase().replace(/^\[/, '').replace(/\]$/, '');
  if (!host ||
      host === 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      host.endsWith('.internal')) {
    throw new HttpStatusError(400, 'Disallowed destination host');
  }

  if (net.isIP(host)) {
    if (isDisallowedIp(host)) {
      throw new HttpStatusError(400, 'Disallowed network destination');
    }
    return parsed.toString();
  }

  let records;
  try {
    records = await lookupFn(host, {all: true, verbatim: true});
  } catch {
    throw new HttpStatusError(502, 'Unable to resolve destination host');
  }
  const list = Array.isArray(records) ? records : (records ? [records] : []);
  if (list.length === 0) {
    throw new HttpStatusError(502, 'Destination host resolved to no addresses');
  }
  for (const rec of list) {
    const addr = typeof rec === 'string' ? rec : rec?.address;
    if (isDisallowedIp(addr)) {
      throw new HttpStatusError(400, 'Disallowed private or reserved IP destination');
    }
  }
  return parsed.toString();
}

async function safeFetch(
    rawUrl,
    {
      fetchFn = fetch,
      lookupFn = defaultLookupFn,
      signal,
      method = 'GET',
      headers = DEFAULT_HEADERS,
      maxRedirects = MAX_REDIRECTS,
    } = {},
) {
  let currentUrl = await assertSafeRemoteUrl(rawUrl, {lookupFn});
  let currentMethod = method;

  for (let hop = 0; hop <= maxRedirects; hop++) {
    const resp = await fetchFn(currentUrl, {
      method: currentMethod,
      headers,
      redirect: 'manual',
      signal,
    });

    const location = resp.headers?.get?.('location');
    const isRedirect = resp.status >= 300 && resp.status < 400 && Boolean(location);
    if (!isRedirect) {
      const finalUrl = resp.url || currentUrl;
      if (finalUrl && finalUrl !== currentUrl) {
        await assertSafeRemoteUrl(finalUrl, {lookupFn});
      }
      return resp;
    }

    await resp.body?.cancel?.();
    if (hop >= maxRedirects) {
      throw new HttpStatusError(400, 'Too many redirects');
    }

    let nextUrl;
    try {
      nextUrl = new URL(location, currentUrl).toString();
    } catch {
      throw new HttpStatusError(400, 'Invalid redirect URL');
    }
    currentUrl = await assertSafeRemoteUrl(nextUrl, {lookupFn});
    if (resp.status === 303 || ((resp.status === 301 || resp.status === 302) && currentMethod === 'POST')) {
      currentMethod = 'GET';
    }
  }

  throw new HttpStatusError(400, 'Too many redirects');
}

async function readTextWithLimit(resp, maxBytes = MAX_HTML_BYTES) {
  const lenHeader = Number(resp.headers?.get?.('content-length') || 0);
  if (Number.isFinite(lenHeader) && lenHeader > maxBytes) {
    await resp.body?.cancel?.();
    throw new HttpStatusError(413, 'Upstream response exceeds size limit');
  }

  if (resp.body && typeof resp.body.getReader === 'function') {
    const reader = resp.body.getReader();
    const decoder = new TextDecoder('utf-8', {fatal: false});
    let received = 0;
    let out = '';
    let done = false;
    while (!done) {
      const chunk = await reader.read();
      done = Boolean(chunk.done);
      if (done) break;
      const value = chunk.value;
      received += value ? value.byteLength : 0;
      if (received > maxBytes) {
        await reader.cancel().catch(() => {});
        throw new HttpStatusError(413, 'Upstream response exceeds size limit');
      }
      out += decoder.decode(value, {stream: true});
    }
    out += decoder.decode();
    return out;
  }

  const text = await resp.text();
  if (Buffer.byteLength(String(text || ''), 'utf8') > maxBytes) {
    throw new HttpStatusError(413, 'Upstream response exceeds size limit');
  }
  return text;
}

function createRateLimiter({limit = RATE_LIMIT_MAX, windowMs = RATE_WINDOW_MS, now = () => Date.now()} = {}) {
  const buckets = new Map();
  return function check(key) {
    const t = now();
    const bucket = buckets.get(key);
    if (!bucket || t >= bucket.resetAt) {
      if (buckets.size >= MAX_RATE_KEYS) {
        for (const [k, v] of buckets.entries()) {
          if (t >= v.resetAt) buckets.delete(k);
          if (buckets.size < MAX_RATE_KEYS) break;
        }
      }
      buckets.set(key, {count: 1, resetAt: t + windowMs});
      return {allowed: true};
    }
    if (bucket.count >= limit) {
      return {
        allowed: false,
        retryAfterSeconds: Math.max(1, Math.ceil((bucket.resetAt - t) / 1000)),
      };
    }
    bucket.count += 1;
    return {allowed: true};
  };
}

function clientIpKey(req) {
  const forwarded = String(req?.headers?.['x-forwarded-for'] || '').split(',')[0].trim();
  return forwarded || req?.ip || 'anonymous';
}

async function requireVerifiedUser(req, verifyIdToken) {
  const authHeader = String(req?.headers?.authorization || '');
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  if (!match || !match[1]) {
    throw new HttpStatusError(401, 'Authentication required');
  }
  let decoded;
  try {
    decoded = await verifyIdToken(match[1].trim());
  } catch {
    throw new HttpStatusError(401, 'Invalid authentication token');
  }
  if (!decoded || decoded.email_verified !== true) {
    throw new HttpStatusError(403, 'Verified email required');
  }
  return decoded;
}

function badRequest(res, msg) {
  res.status(400).json({error: msg});
}

function absUrl(maybeRelative, baseUrl) {
  try {
    if (!maybeRelative) return '';
    const base = new URL(baseUrl);
    const u = new URL(maybeRelative, base);
    return u.toString();
  } catch {
    return maybeRelative || '';
  }
}

function isSameOrigin(a, b) {
  try {
    return new URL(a).origin === new URL(b).origin;
  } catch {
    return false;
  }
}

function looksLikeDirectImage(u) {
  try {
    const p = new URL(u).pathname.toLowerCase();
    return ['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp', '.svg'].some((ext) => p.endsWith(ext));
  } catch {
    return false;
  }
}

function pathLooksLikeWpUpload(u) {
  try {
    const p = new URL(u).pathname.toLowerCase();
    return p.includes('/wp-content/uploads') || p.includes('/uploads/');
  } catch {
    return false;
  }
}

async function probeImageUrl(u, signal, {fetchFn = fetch, lookupFn = defaultLookupFn} = {}) {
  try {
    let r = await safeFetch(u, {
      method: 'HEAD',
      headers: IMAGE_HEADERS,
      signal,
      fetchFn,
      lookupFn,
    });
    let ct = String(r.headers?.get?.('content-type') || '').toLowerCase();
    let ok = r.ok && ct.startsWith('image/');
    let status = r.status;
    await r.body?.cancel?.();
    if (!ok) {
      r = await safeFetch(u, {
        method: 'GET',
        headers: {...IMAGE_HEADERS, Range: 'bytes=0-0'},
        signal,
        fetchFn,
        lookupFn,
      });
      ct = String(r.headers?.get?.('content-type') || '').toLowerCase();
      ok = r.ok && ct.startsWith('image/');
      status = r.status;
      await r.body?.cancel?.();
    }
    return {ok, status};
  } catch {
    return {ok: false, status: 0};
  }
}

async function isImageUrl(u, signal, {fetchFn = fetch, lookupFn = defaultLookupFn} = {}) {
  const res = await probeImageUrl(u, signal, {fetchFn, lookupFn});
  return res.ok;
}

function isPlausibleImageUrl(resolvedUrl) {
  if (!resolvedUrl) return false;
  try {
    const parsed = new URL(resolvedUrl);
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return false;
    const pathname = parsed.pathname.toLowerCase();
    if (pathname.endsWith('.svg')) return false;
    if (/(favicon|emoji|spacer|pixel|1x1|blank\.gif|sprite|gravatar|avatar)/.test(pathname)) {
      return false;
    }
    const badName = new RegExp(
        '(^|[/_-])(logo|custom-logo|header[-_]?logo|web[-_]?banner|ad[-_]?banner|advert|sponsor|promo[-_]?banner)([/_.-]|$)',
    );
    if (badName.test(pathname)) {
      return false;
    }
    if (pathname.includes('/wp-content/themes/') && /(logo|header|icon|badge)/.test(pathname)) {
      return false;
    }
    return true;
  } catch {
    return false;
  }
}

function isPlausibleContentImg($el, resolvedUrl) {
  if (!isPlausibleImageUrl(resolvedUrl)) return false;
  try {
    const alt = String($el.attr('alt') || '').toLowerCase();
    const cls = String($el.attr('class') || '').toLowerCase();
    const id = String($el.attr('id') || '').toLowerCase();
    const combined = `${alt} ${cls} ${id}`;
    if (/(favicon|emoji|spacer|pixel|1x1|blank\.gif|sprite|gravatar|avatar)/.test(combined)) {
      return false;
    }
    if (cls.includes('custom-logo')) return false;
    const w = Number($el.attr('width'));
    const h = Number($el.attr('height'));
    if (Number.isFinite(w) && w > 0 && w < 80) return false;
    if (Number.isFinite(h) && h > 0 && h < 80) return false;
    return true;
  } catch {
    return false;
  }
}

function dedupUrls(urls) {
  const seen = Object.create(null);
  const out = [];
  for (const u of urls) {
    if (!u || seen[u]) continue;
    seen[u] = true;
    out.push(u);
  }
  return out;
}

function collectTieredImageCandidates(html, baseUrl, {filterPlausible = true} = {}) {
  const cheerio = getCheerio();
  const $ = cheerio.load(html || '');
  const tier1 = [];

  const metaSelectors = [
    'meta[property="og:image:secure_url"]',
    'meta[property="og:image"]',
    'meta[name="og:image"]',
    'meta[name="twitter:image"]',
    'meta[name="twitter:image:src"]',
    'meta[property="twitter:image"]',
  ];
  for (const sel of metaSelectors) {
    $(sel).each((_, el) => {
      const content = $(el).attr('content');
      if (content) tier1.push(absUrl(content, baseUrl));
    });
  }

  $('link[rel="image_src"]').each((_, el) => {
    const href = $(el).attr('href');
    if (href) tier1.push(absUrl(href, baseUrl));
  });

  $('script[type="application/ld+json"]').each((_, el) => {
    try {
      const data = JSON.parse($(el).text());
      const images = [];
      (function walk(x) {
        if (!x) return;
        if (Array.isArray(x)) return x.forEach(walk);
        if (typeof x === 'object') {
          if (x.image) images.push(x.image);
          if (x.thumbnailUrl) images.push(x.thumbnailUrl);
          Object.values(x).forEach(walk);
        }
      })(data);
      const flattened = (images.flat && images.flat(99)) || images;
      flattened.forEach((v) => {
        if (typeof v === 'string') tier1.push(absUrl(v, baseUrl));
        else if (v && typeof v.url === 'string') tier1.push(absUrl(v.url, baseUrl));
        else if (v && typeof v.contentUrl === 'string') tier1.push(absUrl(v.contentUrl, baseUrl));
      });
    } catch {
      // ignore JSON parse issues
    }
  });

  const collectScopeImages = (selector) => {
    const scopeList = [];
    $(selector).each((_, el) => {
      const $el = $(el);
      const rawCandidates = [
        $el.attr('src'),
        $el.attr('data-src'),
        $el.attr('data-lazy-src'),
      ];
      for (const raw of rawCandidates) {
        const u = safeHttpUrl(raw, baseUrl);
        if (u && (!filterPlausible || isPlausibleContentImg($el, u))) {
          scopeList.push(u);
          break;
        }
      }
      const srcset = $el.attr('srcset') || $el.attr('data-srcset');
      if (srcset) {
        srcset
            .split(',')
            .map((s) => s.trim().split(' ')[0])
            .forEach((uStr) => {
              const u = safeHttpUrl(uStr, baseUrl);
              if (u && (!filterPlausible || isPlausibleContentImg($el, u))) {
                scopeList.push(u);
              }
            });
      }
    });
    return scopeList;
  };

  const articleImgs = collectScopeImages('article img, .entry-content img, .post-content img, figure img');
  const mainImgs = collectScopeImages('main img');
  const generalImgs = collectScopeImages('img');

  const sourceList = [];
  $('article source[srcset], main source[srcset], source[srcset]').each((_, el) => {
    const srcset = $(el).attr('srcset');
    if (!srcset) return;
    srcset
        .split(',')
        .map((s) => s.trim().split(' ')[0])
        .forEach((uStr) => {
          const u = safeHttpUrl(uStr, baseUrl);
          if (u && (!filterPlausible || isPlausibleImageUrl(u))) sourceList.push(u);
        });
  });

  $('a[href]').each((_, el) => {
    const href = $(el).attr('href');
    if (href && looksLikeDirectImage(href)) {
      const u = safeHttpUrl(href, baseUrl);
      if (u && (!filterPlausible || isPlausibleImageUrl(u))) sourceList.push(u);
    }
  });

  const cleanTier1 = dedupUrls(tier1.map((u) => safeHttpUrl(u, baseUrl)).filter(Boolean));
  const tier3 = dedupUrls([
    ...sortCandidatesHeuristically(dedupUrls(articleImgs), baseUrl),
    ...sortCandidatesHeuristically(dedupUrls(mainImgs), baseUrl),
    ...sortCandidatesHeuristically(dedupUrls(generalImgs), baseUrl),
    ...sourceList,
  ]).filter((u) => !cleanTier1.includes(u));

  return {tier1: cleanTier1, tier3};
}

function collectImageCandidates(html, baseUrl) {
  const {tier1, tier3} = collectTieredImageCandidates(html, baseUrl, {filterPlausible: true});
  return [...tier1, ...tier3];
}

function sortCandidatesHeuristically(candidates, pageUrl) {
  const scoreOf = (u) => {
    let s = 0;
    if (isSameOrigin(u, pageUrl)) s += 40;
    if (pathLooksLikeWpUpload(u)) s += 30;
    if (looksLikeDirectImage(u)) s += 10;
    try {
      const host = new URL(u).host.toLowerCase();
      if (/^i\d*\.wp\.com$/.test(host)) s -= 10;
      if (host.endsWith('gravatar.com')) s -= 10;
    } catch {
      // ignore
    }
    try {
      const pathname = new URL(u).pathname.toLowerCase();
      if (/-full\b/.test(pathname)) s += 3;
      if (/[_-]\d{2,4}\b/.test(pathname)) s += 2;
    } catch {
      // ignore
    }
    return s;
  };

  return candidates
      .map((u) => ({u, s: scoreOf(u)}))
      .sort((a, b) => b.s - a.s)
      .map(({u}) => u);
}

function wpBaseOrigins(pageUrl, oembedLink) {
  const bases = [];
  if (oembedLink) {
    try {
      const u = new URL(oembedLink);
      const idx = u.pathname.indexOf('/wp-json/');
      if (idx !== -1) {
        bases.push(`${u.origin}${u.pathname.slice(0, idx)}`);
      }
    } catch {
      // ignore
    }
  }
  try {
    const u = new URL(pageUrl);
    bases.push(u.origin);
    const segs = u.pathname.split('/').filter(Boolean);
    if (segs.length >= 2 && segs[0] !== 'wp-json' && segs[0] !== 'wp-content') {
      bases.push(`${u.origin}/${segs[0]}`);
    }
  } catch {
    // ignore
  }
  return Array.from(new Set(bases));
}

async function wpMediaCandidates(
    pageUrl,
    originalUrl,
    signal,
    {oembedLink = '', fetchFn = fetch, lookupFn = defaultLookupFn} = {},
) {
  const out = [];
  try {
    const from = (u) => {
      try {
        return new URL(u).pathname.split('/').pop() || '';
      } catch {
        return '';
      }
    };
    const file = from(originalUrl || pageUrl);
    const nameNoExt = decodeURIComponent(file).replace(/\.[a-z0-9]+$/i, '');

    const variants = Array.from(new Set([
      nameNoExt,
      nameNoExt.replace(/[-_]\d+x\d+$/i, ''),
      nameNoExt.replace(/[_-]\d+$/, ''),
      nameNoExt.replace(/_/g, '-'),
      nameNoExt.replace(/-/g, '_'),
      nameNoExt.toLowerCase(),
    ])).filter(Boolean);

    const bases = wpBaseOrigins(pageUrl, oembedLink);
    const primaryBase = bases[0] || new URL(pageUrl).origin;

    try {
      const oembed = oembedLink ||
        `${primaryBase}/wp-json/oembed/1.0/embed?url=${encodeURIComponent(pageUrl)}`;
      const r = await safeFetch(oembed, {headers: DEFAULT_HEADERS, signal, fetchFn, lookupFn});
      if (r.ok && String(r.headers?.get?.('content-type') || '').toLowerCase().includes('json')) {
        const j = await r.json();
        const thumb = safeHttpUrl(j?.thumbnail_url, pageUrl);
        if (thumb) out.push(thumb);
      } else {
        await r.body?.cancel?.();
      }
    } catch {
      // ignore
    }

    for (const v of variants.slice(0, 2)) {
      if (signal?.aborted) break;
      const api = `${primaryBase}/wp-json/wp/v2/media?search=${encodeURIComponent(v)}`;
      try {
        const r = await safeFetch(api, {headers: DEFAULT_HEADERS, signal, fetchFn, lookupFn});
        if (!r.ok || !String(r.headers?.get?.('content-type') || '').toLowerCase().includes('json')) {
          await r.body?.cancel?.();
          continue;
        }
        const arr = await r.json();
        for (const item of (Array.isArray(arr) ? arr : [])) {
          const direct = safeHttpUrl(item?.source_url, pageUrl);
          if (direct) out.push(direct);
          const full = safeHttpUrl(item?.media_details?.sizes?.full?.source_url, pageUrl);
          if (full) out.push(full);
        }
        if (out.length >= 6) break;
      } catch {
        // ignore
      }
    }
  } catch {
    // ignore
  }

  return dedupUrls(out.map((u) => absUrl(u, pageUrl)).filter(Boolean));
}

function proxied(u) {
  return `https://wsrv.nl/?url=${encodeURIComponent(u)}`;
}

function requiresTopLevelBrowser(headers) {
  const frameOptions = headers.get('x-frame-options') || '';
  if (/\b(?:deny|sameorigin)\b/i.test(frameOptions)) return true;
  const policy = headers.get('content-security-policy') || '';
  return policy.split(/[;,]/).some((directive) => {
    const [name, ...sources] = directive.trim().toLowerCase().split(/\s+/);
    return name === 'frame-ancestors' && !sources.includes('*');
  });
}

function handleEndpointError(res, logger, err) {
  if (err instanceof HttpStatusError) {
    return res.status(err.status).json({error: err.message});
  }
  if (err && err.name === 'TimeoutError') {
    return res.status(504).json({error: 'Upstream request timed out'});
  }
  logger?.error?.(err);
  return res.status(500).json({error: String(err?.message || err)});
}

const NAMED_HTML_ENTITIES = {
  amp: '&',
  apos: '\'',
  quot: '"',
  lt: '<',
  gt: '>',
  nbsp: ' ',
  ndash: '–',
  mdash: '—',
  hellip: '…',
  lsquo: '‘',
  rsquo: '’',
  ldquo: '“',
  rdquo: '”',
};

function decodeHtmlEntities(raw) {
  if (typeof raw !== 'string' || !raw.includes('&')) return String(raw || '');
  return raw
      .replace(/&#(\d+);/g, (m, dec) => {
        const code = Number.parseInt(dec, 10);
        return Number.isFinite(code) && code >= 32 && code <= 0x10ffff ? String.fromCodePoint(code) : m;
      })
      .replace(/&#x([0-9a-f]+);/gi, (m, hex) => {
        const code = Number.parseInt(hex, 16);
        return Number.isFinite(code) && code >= 32 && code <= 0x10ffff ? String.fromCodePoint(code) : m;
      })
      .replace(/&([a-z]+);/gi, (m, name) => NAMED_HTML_ENTITIES[name.toLowerCase()] ?? m);
}

function sanitizeMetaText(raw, maxLen) {
  if (typeof raw !== 'string') return '';
  const decoded = decodeHtmlEntities(raw);
  let collapsed = '';
  for (let i = 0; i < decoded.length; i++) {
    const code = decoded.charCodeAt(i);
    collapsed += (code < 32 || code === 127) ? ' ' : decoded[i];
  }
  const clean = collapsed.replace(/\s+/g, ' ').trim();
  if (!clean) return '';
  if (clean.length <= maxLen) return clean;
  return `${clean.slice(0, maxLen - 1).trim()}…`;
}

function stripHtmlToText(rawHtml, maxLen) {
  if (typeof rawHtml !== 'string' || !rawHtml.trim()) return '';
  return sanitizeMetaText(rawHtml.replace(/<[^>]*>/g, ' '), maxLen);
}

function safeHttpUrl(maybeRelative, baseUrl) {
  if (typeof maybeRelative !== 'string' || !maybeRelative.trim()) return '';
  try {
    const u = new URL(maybeRelative.trim(), baseUrl);
    if (u.protocol !== 'http:' && u.protocol !== 'https:') return '';
    return u.toString();
  } catch {
    return '';
  }
}

function cleanHostname(urlStr) {
  try {
    return new URL(urlStr).hostname.replace(/^www\./i, '');
  } catch {
    return '';
  }
}

function jsonLdTypes(node) {
  const raw = node?.['@type'];
  if (typeof raw === 'string') return [raw.toLowerCase()];
  if (Array.isArray(raw)) {
    return raw.filter((v) => typeof v === 'string').map((v) => v.toLowerCase());
  }
  return [];
}

function extractJsonLdImageUrl(value, baseUrl) {
  if (!value) return '';
  if (typeof value === 'string') return safeHttpUrl(value, baseUrl);
  if (Array.isArray(value)) {
    for (const item of value) {
      const found = extractJsonLdImageUrl(item, baseUrl);
      if (found) return found;
    }
    return '';
  }
  if (typeof value === 'object') {
    if (typeof value.url === 'string') return safeHttpUrl(value.url, baseUrl);
    if (typeof value.contentUrl === 'string') return safeHttpUrl(value.contentUrl, baseUrl);
  }
  return '';
}

function collectJsonLdNodes($) {
  const nodes = [];
  const pushNode = (item) => {
    if (!item || typeof item !== 'object') return;
    if (Array.isArray(item)) {
      item.forEach(pushNode);
      return;
    }
    if (Array.isArray(item['@graph'])) {
      item['@graph'].forEach(pushNode);
    }
    nodes.push(item);
  };
  $('script[type="application/ld+json"]').each((_, el) => {
    try {
      pushNode(JSON.parse($(el).text()));
    } catch {
      // Ignore malformed publisher JSON-LD blocks
    }
  });
  return nodes;
}

function extractJsonLdMeta(nodes, finalUrl) {
  const articleTypes = new Set([
    'article',
    'blogposting',
    'newsarticle',
    'course',
    'learningresource',
    'howto',
    'scholarlyarticle',
  ]);
  let title = '';
  let description = '';
  let image = '';
  let siteName = '';
  let resourceType = '';

  const priorityOf = (types) => {
    if (types.some((t) => t === 'videoobject')) return 5;
    if (types.some((t) => articleTypes.has(t))) return 4;
    if (types.some((t) => t === 'webpage' || t === 'itempage')) return 3;
    if (types.some((t) => t === 'website')) return 2;
    if (types.some((t) => t === 'organization' || t === 'person' || t === 'breadcrumblist' || t === 'imageobject')) {
      return 0;
    }
    return 1;
  };

  const ordered = nodes
      .map((n) => ({node: n, priority: priorityOf(jsonLdTypes(n))}))
      .sort((a, b) => b.priority - a.priority);

  for (const {node, priority} of ordered) {
    const types = jsonLdTypes(node);
    if (priority >= 1) {
      if (!title && typeof (node.headline || node.name) === 'string') {
        title = sanitizeMetaText(node.headline || node.name, 240);
      }
      if (priority >= 3 && !description && typeof node.description === 'string') {
        description = sanitizeMetaText(node.description, 500);
      }
      if (!image) {
        image =
          extractJsonLdImageUrl(node.image, finalUrl) ||
          extractJsonLdImageUrl(node.thumbnailUrl, finalUrl);
      }
    }
    if (!siteName && types.includes('website') && typeof node.name === 'string') {
      siteName = sanitizeMetaText(node.name, 120);
    }
    if (!siteName && node.publisher && typeof node.publisher.name === 'string') {
      siteName = sanitizeMetaText(node.publisher.name, 120);
    }
    if (!resourceType && types.includes('videoobject')) {
      resourceType = 'video';
    } else if (!resourceType && types.some((t) => articleTypes.has(t))) {
      resourceType = 'externalArticle';
    }
  }
  return {title, description, image, siteName, resourceType};
}

function extractFirstParagraphExcerpt($) {
  const scopes = ['article p', '.entry-content p, .post-content p', 'main p', 'p'];
  for (const selector of scopes) {
    let found = '';
    $(selector).each((_, el) => {
      if (found) return;
      const text = sanitizeMetaText($(el).text(), 500);
      if (text.length >= 40) found = text;
    });
    if (found) return found;
  }
  return '';
}

function isVideoPageUrl(urlStr) {
  try {
    const u = new URL(urlStr);
    const host = u.hostname.toLowerCase().replace(/^www\./, '');
    if (host === 'youtu.be') return u.pathname.length > 1;
    if (host === 'youtube.com' || host === 'm.youtube.com' || host === 'youtube-nocookie.com') {
      return u.pathname === '/watch' || /^\/(shorts|embed|live)\/[^/]+/.test(u.pathname);
    }
    if (host === 'vimeo.com' || host === 'player.vimeo.com') {
      return /\/\d+/.test(u.pathname);
    }
    return false;
  } catch {
    return false;
  }
}

function extractPageDetails(html, finalUrl) {
  const cheerio = getCheerio();
  const $ = cheerio.load(html || '');
  const metaAttr = (selectors) => {
    for (const sel of selectors) {
      const val = $(sel).attr('content');
      if (typeof val === 'string' && val.trim()) return val.trim();
    }
    return '';
  };

  const jsonLd = extractJsonLdMeta(collectJsonLdNodes($), finalUrl);

  const title =
    sanitizeMetaText(metaAttr(['meta[property="og:title"]', 'meta[name="og:title"]']), 240) ||
    sanitizeMetaText(metaAttr(['meta[name="twitter:title"]', 'meta[property="twitter:title"]']), 240) ||
    jsonLd.title ||
    sanitizeMetaText($('title').first().text(), 240) ||
    sanitizeMetaText($('article h1, main h1, h1').first().text(), 240);

  const metaDescription =
    sanitizeMetaText(metaAttr(['meta[property="og:description"]', 'meta[name="og:description"]']), 500) ||
    sanitizeMetaText(metaAttr(['meta[name="twitter:description"]', 'meta[property="twitter:description"]']), 500) ||
    sanitizeMetaText(metaAttr(['meta[name="description"]']), 500);

  const description = metaDescription || jsonLd.description || extractFirstParagraphExcerpt($);
  const {tier1, tier3} = collectTieredImageCandidates(html, finalUrl, {filterPlausible: true});
  const image = tier1[0] || tier3[0] || '';

  const canonicalUrl =
    safeHttpUrl($('link[rel="canonical"]').attr('href'), finalUrl) ||
    safeHttpUrl(metaAttr(['meta[property="og:url"]']), finalUrl) ||
    safeHttpUrl(finalUrl, finalUrl) ||
    finalUrl;

  const siteName =
    sanitizeMetaText(metaAttr(['meta[property="og:site_name"]']), 120) ||
    jsonLd.siteName ||
    sanitizeMetaText(metaAttr(['meta[name="application-name"]']), 120) ||
    cleanHostname(canonicalUrl || finalUrl);

  const ogType = metaAttr(['meta[property="og:type"]']).toLowerCase();
  let resourceType = 'link';
  if (isVideoPageUrl(canonicalUrl) || isVideoPageUrl(finalUrl) || ogType.startsWith('video') || jsonLd.resourceType === 'video') {
    resourceType = 'video';
  } else if (ogType === 'article' || jsonLd.resourceType === 'externalArticle' || $('article').length > 0) {
    resourceType = 'externalArticle';
  }

  const oembedUrl = safeHttpUrl(
      $('link[rel="alternate"][type="application/json+oembed"]').attr('href'),
      finalUrl,
  );

  return {
    meta: {
      canonicalUrl,
      title,
      description,
      image,
      siteName,
      resourceType,
    },
    metaDescription,
    tier1,
    tier3,
    oembedUrl,
  };
}

function extractPageMetadata(html, finalUrl) {
  return extractPageDetails(html, finalUrl).meta;
}

function isLikelyChallengeResponse(html, headers, meta) {
  const cfMitigated = String(headers?.get?.('cf-mitigated') || '').toLowerCase();
  if (cfMitigated.includes('challenge')) return true;
  const hasRealMeta = Boolean(meta.description || meta.image);
  const titleLower = String(meta.title || '').toLowerCase();
  const isChallengeTitle =
    !titleLower ||
    titleLower === 'just a moment...' ||
    titleLower.includes('attention required') ||
    titleLower.includes('robot or human');
  if (hasRealMeta || !isChallengeTitle) return false;
  const lower = String(html || '').slice(0, 65536).toLowerCase();
  return (
    lower.includes('sgcaptcha') ||
    lower.includes('cdn-cgi/challenge-platform') ||
    lower.includes('enable javascript and cookies to continue') ||
    lower.includes('verify you are human')
  );
}

async function fetchVideoOembed(urlStr, signal, {fetchFn = fetch, lookupFn = defaultLookupFn} = {}) {
  try {
    const u = new URL(urlStr);
    const host = u.hostname.toLowerCase().replace(/^www\./, '');
    let endpoint = '';
    let defaultSite = '';
    if (host === 'youtu.be' || host === 'youtube.com' || host === 'm.youtube.com' || host === 'youtube-nocookie.com') {
      if (!isVideoPageUrl(urlStr)) return null;
      endpoint = `https://www.youtube.com/oembed?url=${encodeURIComponent(urlStr)}&format=json`;
      defaultSite = 'YouTube';
    } else if (host === 'vimeo.com' || host === 'player.vimeo.com') {
      if (!isVideoPageUrl(urlStr)) return null;
      endpoint = `https://vimeo.com/api/oembed.json?url=${encodeURIComponent(urlStr)}`;
      defaultSite = 'Vimeo';
    } else {
      return null;
    }
    const r = await safeFetch(endpoint, {headers: DEFAULT_HEADERS, signal, fetchFn, lookupFn});
    if (!r.ok || !String(r.headers?.get?.('content-type') || '').toLowerCase().includes('json')) {
      await r.body?.cancel?.();
      return null;
    }
    const j = await r.json();
    const title = sanitizeMetaText(j?.title || '', 240);
    const image = safeHttpUrl(j?.thumbnail_url, urlStr);
    const siteName = sanitizeMetaText(j?.provider_name || defaultSite, 120) || defaultSite;
    if (!title && !image) return null;
    return {
      title,
      description: '',
      image,
      siteName,
      resourceType: 'video',
      metadataSource: 'oembed',
    };
  } catch {
    return null;
  }
}

async function fetchWordPressMetadata(
    pageUrl,
    {oembedLink = '', signal, fetchFn = fetch, lookupFn = defaultLookupFn} = {},
) {
  const out = {
    title: '',
    description: '',
    image: '',
    siteName: '',
    resourceType: '',
    metadataSource: '',
  };
  let bases;
  let slug = '';
  let pathLower = '';
  try {
    const parsed = new URL(pageUrl);
    pathLower = parsed.pathname.toLowerCase();
    const segs = parsed.pathname.split('/').filter(Boolean);
    slug = segs[segs.length - 1] || '';
    bases = wpBaseOrigins(pageUrl, oembedLink);
  } catch {
    return null;
  }
  const primaryBase = bases[0];
  if (!primaryBase) return null;

  // Step 2a: Official WordPress oEmbed endpoint (1 bounded request)
  try {
    const endpoint = oembedLink ||
      `${primaryBase}/wp-json/oembed/1.0/embed?url=${encodeURIComponent(pageUrl)}`;
    const r = await safeFetch(endpoint, {headers: DEFAULT_HEADERS, signal, fetchFn, lookupFn});
    if (r.ok && String(r.headers?.get?.('content-type') || '').toLowerCase().includes('json')) {
      const j = await r.json();
      out.title = sanitizeMetaText(j?.title || '', 240);
      out.image = safeHttpUrl(j?.thumbnail_url, pageUrl);
      out.siteName = sanitizeMetaText(j?.provider_name || '', 120);
      if (out.title || out.image) out.metadataSource = 'oembed';
    } else {
      await r.body?.cancel?.();
    }
  } catch {
    // ignore
  }

  // Step 2b: WordPress REST v2 post/page/project slug query (at most 2 bounded requests)
  if (slug && !signal?.aborted) {
    const postTypes = pathLower.includes('/project/') ?
      ['project', 'posts'] :
      ['posts', 'pages'];
    let probes = 0;
    outer:
    for (const base of bases) {
      for (const type of postTypes) {
        if (signal?.aborted || probes >= 2) break outer;
        probes += 1;
        const api = `${base}/wp-json/wp/v2/${type}?slug=${encodeURIComponent(slug)}&_embed=wp:featuredmedia`;
        try {
          const r = await safeFetch(api, {headers: DEFAULT_HEADERS, signal, fetchFn, lookupFn});
          if (!r.ok || !String(r.headers?.get?.('content-type') || '').toLowerCase().includes('json')) {
            await r.body?.cancel?.();
            continue;
          }
          const arr = await r.json();
          if (Array.isArray(arr) && arr.length > 0) {
            const item = arr[0];
            const restTitle = stripHtmlToText(item?.title?.rendered || '', 240);
            const restDesc = stripHtmlToText(item?.excerpt?.rendered || '', 500);
            const media = item?._embedded?.['wp:featuredmedia']?.[0];
            const restImg =
              safeHttpUrl(media?.source_url, pageUrl) ||
              safeHttpUrl(media?.media_details?.sizes?.full?.source_url, pageUrl);
            if (restTitle && !out.title) out.title = restTitle;
            if (restDesc) out.description = restDesc;
            if (restImg) out.image = restImg;
            out.resourceType = 'externalArticle';
            out.metadataSource = 'wordpress-rest';
            break outer;
          }
        } catch {
          // ignore
        }
      }
    }
  }

  if (!out.title && !out.description && !out.image) return null;
  return out;
}

function createPreviewCache({
  maxEntries = 300,
  successTtlMs = 15 * 60 * 1000,
  restrictedTtlMs = 2 * 60 * 1000,
  nowFn = Date.now,
} = {}) {
  const store = new Map();
  const inFlight = new Map();

  const normalizeKey = (rawUrl) => {
    try {
      const u = new URL(rawUrl);
      u.hash = '';
      return u.toString();
    } catch {
      return rawUrl;
    }
  };

  return {
    get(rawUrl) {
      const key = normalizeKey(rawUrl);
      const entry = store.get(key);
      if (!entry) return null;
      if (nowFn() >= entry.expiresAt) {
        store.delete(key);
        return null;
      }
      return entry;
    },
    set(rawUrl, status, body) {
      if (status !== 200 && status !== 422) return;
      const ttl = status === 200 ? successTtlMs : restrictedTtlMs;
      if (ttl <= 0) return;
      const key = normalizeKey(rawUrl);
      if (store.has(key)) store.delete(key);
      while (store.size >= maxEntries) {
        const oldest = store.keys().next().value;
        if (oldest === undefined) break;
        store.delete(oldest);
      }
      store.set(key, {status, body, expiresAt: nowFn() + ttl});
    },
    async runExclusive(rawUrl, fn) {
      const key = normalizeKey(rawUrl);
      const pending = inFlight.get(key);
      if (pending) return pending;
      const promise = Promise.resolve().then(fn);
      inFlight.set(key, promise);
      try {
        return await promise;
      } finally {
        if (inFlight.get(key) === promise) {
          inFlight.delete(key);
        }
      }
    },
  };
}

const GENERIC_STUB_TITLES = new Set([
  'facebook',
  'instagram',
  'twitter',
  'x',
  'tiktok',
  'youtube',
  'log in',
  'login',
  'log in or sign up to view',
  'log into facebook',
  'sign in',
  'just a moment...',
  'attention required!',
  'robot or human?',
  'access denied',
]);

function isGenericStubTitle(title) {
  const clean = sanitizeMetaText(String(title || ''), 240)
      .replace(/\s*[•|·–—-]\s*(instagram|facebook)\s*$/i, '')
      .trim()
      .toLowerCase();
  if (!clean) return true;
  if (GENERIC_STUB_TITLES.has(clean)) return true;
  if (/^(log\s*in|sign\s*in)\b/.test(clean) && clean.length <= 45) return true;
  return false;
}

function isMateriallyIncompletePreview(preview) {
  if (!preview || typeof preview !== 'object') return true;
  const title = String(preview.title || '').trim();
  const description = String(preview.description || '').trim();
  const image = String(preview.image || '').trim();
  return !title || isGenericStubTitle(title) || !description || !image;
}

const AUTH_OR_LOGIN_PATH_RE =
  /^\/(login|signin|sign-in|accounts\/(login|signin|sign-in)|checkpoint|challenge|auth\/login)(\/|$)/i;

function isAuthOrLoginUrl(rawUrl) {
  if (!rawUrl || typeof rawUrl !== 'string') return false;
  try {
    return AUTH_OR_LOGIN_PATH_RE.test(new URL(rawUrl).pathname);
  } catch {
    return false;
  }
}

function selectSecondaryLookupUrl(originalUrl, finalUrl) {
  if (!finalUrl || isAuthOrLoginUrl(finalUrl)) return originalUrl;
  return finalUrl;
}

function mergeSecondaryMetadata(primary, secondary) {
  if (!secondary || typeof secondary !== 'object') return primary;
  if (!primary || typeof primary !== 'object') return secondary;

  let changed = false;
  let url = primary.url || '';
  let canonicalUrl = primary.canonicalUrl || url;
  if (isAuthOrLoginUrl(url) && secondary.url && !isAuthOrLoginUrl(secondary.url)) {
    url = secondary.url;
    changed = true;
  }
  if (
    isAuthOrLoginUrl(canonicalUrl) &&
    secondary.canonicalUrl &&
    !isAuthOrLoginUrl(secondary.canonicalUrl)
  ) {
    canonicalUrl = secondary.canonicalUrl;
    changed = true;
  }

  let title = primary.title || '';
  if (secondary.title && (!title || isGenericStubTitle(title)) && !isGenericStubTitle(secondary.title)) {
    title = secondary.title;
    changed = true;
  }

  let description = primary.description || '';
  if (!description && secondary.description) {
    description = secondary.description;
    changed = true;
  }

  let image = primary.image || '';
  let imageValidated = Boolean(image && primary.imageValidated === true);
  if ((!image || (!imageValidated && secondary.imageValidated)) && secondary.image) {
    image = secondary.image;
    imageValidated = Boolean(secondary.imageValidated);
    changed = true;
  }

  const combinedImages = dedupUrls([
    ...(image ? [image] : []),
    ...(Array.isArray(primary.images) ? primary.images : []),
    ...(Array.isArray(secondary.images) ? secondary.images : []),
  ]).slice(0, 6);
  if (combinedImages.length > (Array.isArray(primary.images) ? primary.images.length : 0)) {
    changed = true;
  }

  let siteName = primary.siteName || '';
  const primaryHost = cleanHostname(primary.canonicalUrl || primary.url || '');
  if (secondary.siteName && (!siteName || siteName.toLowerCase() === primaryHost.toLowerCase())) {
    if (secondary.siteName.toLowerCase() !== primaryHost.toLowerCase()) {
      siteName = secondary.siteName;
      changed = true;
    }
  }

  let resourceType = primary.resourceType || 'link';
  if (resourceType === 'link' && (secondary.resourceType === 'video' || secondary.resourceType === 'externalArticle')) {
    resourceType = secondary.resourceType;
    changed = true;
  }

  let metadataSource = primary.metadataSource || 'html';
  if (changed && secondary.metadataSource) {
    metadataSource = `${metadataSource}+${secondary.metadataSource}`;
  }

  return {
    ...primary,
    url,
    canonicalUrl,
    title,
    description,
    image,
    images: combinedImages,
    imageValidated,
    siteName,
    resourceType,
    metadataSource,
  };
}

function stripSensitiveUrlParams(rawUrl) {
  if (!rawUrl) return '';
  try {
    const u = new URL(rawUrl);
    if (/(^|\.)(iframe\.ly|iframely\.net)$/i.test(u.hostname)) return '';
    if (u.searchParams.has('api_key') || u.searchParams.has('key')) return '';
    return u.toString();
  } catch {
    return '';
  }
}

function createSecondaryProviderAdapter({
  name,
  fetchMetadata,
  timeoutMs = 5000,
} = {}) {
  if (!name || typeof fetchMetadata !== 'function') {
    throw new Error('Secondary provider adapter requires name and fetchMetadata');
  }
  return {
    name: String(name),
    async lookup(url, {parentSignal} = {}) {
      const timeoutSignal = AbortSignal.timeout(timeoutMs);
      const signal = parentSignal && typeof AbortSignal.any === 'function' ?
        AbortSignal.any([parentSignal, timeoutSignal]) :
        timeoutSignal;
      try {
        // Security boundary: NEVER forward user auth tokens, cookies, or UIDs.
        const raw = await fetchMetadata({url, signal});
        if (!raw || typeof raw !== 'object') return null;
        const canonicalUrl = stripSensitiveUrlParams(safeHttpUrl(raw.canonicalUrl || raw.url, url)) || url;
        const title = sanitizeMetaText(raw.title || '', 240);
        const description = sanitizeMetaText(raw.description || '', 500);
        const rawImages = Array.isArray(raw.images) ? raw.images : [];
        const images = dedupUrls([
          stripSensitiveUrlParams(safeHttpUrl(raw.image || raw.imageUrl, canonicalUrl)),
          ...rawImages.map((entry) => stripSensitiveUrlParams(safeHttpUrl(entry, canonicalUrl))),
        ].filter(Boolean)).slice(0, 6);
        const image = images[0] || '';
        const siteName = sanitizeMetaText(raw.siteName || cleanHostname(canonicalUrl), 120);
        if (!title && !description && !image) return null;
        const allowedTypes = new Set(['link', 'video', 'externalArticle']);
        return {
          url: canonicalUrl,
          canonicalUrl,
          title,
          description,
          image,
          images,
          imageValidated: Boolean(image && raw.imageValidated === true),
          siteName,
          resourceType: allowedTypes.has(raw.resourceType) ? raw.resourceType : 'link',
          metadataSource: `secondary:${name}`,
        };
      } catch {
        return null;
      }
    },
  };
}

async function selectAndValidateImages({
  tier1 = [],
  stage2Image = '',
  tier3 = [],
  pageUrl,
  oembedLink = '',
  signal,
  fetchFn = fetch,
  lookupFn = defaultLookupFn,
}) {
  const ordered = dedupUrls([
    ...tier1,
    stage2Image,
    ...tier3,
  ].filter(Boolean));
  if (ordered.length === 0) {
    return {image: '', images: [], imageValidated: false};
  }

  const probeBatch = ordered.slice(0, 4);
  const probeResults = await Promise.all(
      probeBatch.map(async (candidate) => ({
        candidate,
        ...(await probeImageUrl(candidate, signal, {fetchFn, lookupFn})),
      })),
  );

  const validated = [];
  let sawForbiddenOrRateLimit = false;
  const brokenUrls = new Set();
  for (const res of probeResults) {
    if (res.ok) {
      validated.push(res.candidate);
    } else {
      brokenUrls.add(res.candidate);
      if (res.status === 403 || res.status === 429) {
        sawForbiddenOrRateLimit = true;
      }
    }
  }

  // Stage 3 fallback: if all probed candidates failed and none passed, try WP media search once
  // (skip if Stage 2 already retrieved a publisher image whose origin returned 403/429 to probes).
  if (validated.length === 0 && !signal?.aborted && !(sawForbiddenOrRateLimit && stage2Image)) {
    const wpCands = await wpMediaCandidates(
        pageUrl,
        ordered[0],
        signal,
        {oembedLink, fetchFn, lookupFn},
    );
    const freshWp = wpCands.filter((u) => !brokenUrls.has(u)).slice(0, 2);
    for (const u of freshWp) {
      if (signal?.aborted) break;
      const check = await probeImageUrl(u, signal, {fetchFn, lookupFn});
      if (check.ok) {
        validated.push(u);
      } else if (check.status === 403 || check.status === 429) {
        sawForbiddenOrRateLimit = true;
      }
    }
  }

  if (validated.length > 0) {
    const gallery = dedupUrls([
      ...validated,
      ...ordered.filter((u) => !brokenUrls.has(u)),
    ]).slice(0, 6);
    return {image: validated[0], images: gallery, imageValidated: true};
  }

  // If the primary declared publisher image returned 403/429 (CDN blocks server probe,
  // e.g. systemequine.com), still surface it with imageValidated: false so client UI
  // or SmartImage can attempt a normal browser render.
  const publisherDeclared = stage2Image || tier1[0] || '';
  if (publisherDeclared && sawForbiddenOrRateLimit) {
    return {
      image: publisherDeclared,
      images: [publisherDeclared],
      imageValidated: false,
    };
  }

  return {image: '', images: [], imageValidated: false};
}

function createPreviewMetaHandler({
  verifyIdToken,
  fetchFn = fetch,
  lookupFn = defaultLookupFn,
  logger,
  rateLimiter = createRateLimiter(),
  cache = createPreviewCache(),
  secondaryProvider = null,
  allowLocalhostCors = process.env.FUNCTIONS_EMULATOR === 'true',
} = {}) {
  return async (req, res) => {
    if (!applyCors(req, res, {allowLocalhost: allowLocalhostCors})) return;
    try {
      if (req.method !== 'POST') return badRequest(res, 'Use POST');
      const {url, refresh} = req.body || {};
      if (!url || typeof url !== 'string') return badRequest(res, 'Missing url');

      const user = await requireVerifiedUser(req, verifyIdToken);
      const rate = rateLimiter(`previewMeta:${user.uid}`);
      if (!rate.allowed) {
        res.set?.('Retry-After', String(rate.retryAfterSeconds));
        return res.status(429).json({error: 'Too many requests'});
      }

      const forceRefresh = refresh === true;
      if (!forceRefresh && cache) {
        const cached = cache.get(url);
        if (cached) {
          return res.status(cached.status).json(cached.body);
        }
      }

      const computeResult = async () => {
        const signal = AbortSignal.timeout(REQUEST_TIMEOUT_MS);
        const videoOembedPromise = isVideoPageUrl(url) ?
          fetchVideoOembed(url, signal, {fetchFn, lookupFn}) :
          Promise.resolve(null);

        let htmlResp = null;
        let fetchErr = null;
        try {
          htmlResp = await safeFetch(url, {fetchFn, lookupFn, signal});
        } catch (err) {
          fetchErr = err;
        }

        const videoOembed = await videoOembedPromise;

        // If HTML request threw (except SSRF 400 validation errors which must fail loudly)
        if (fetchErr) {
          if (fetchErr instanceof HttpStatusError && fetchErr.status === 400) {
            throw fetchErr;
          }
          if (videoOembed) {
            return {
              status: 200,
              body: {
                url,
                canonicalUrl: url,
                title: videoOembed.title,
                description: videoOembed.description,
                image: videoOembed.image,
                images: videoOembed.image ? [videoOembed.image] : [],
                imageValidated: Boolean(videoOembed.image),
                siteName: videoOembed.siteName,
                resourceType: 'video',
                metadataSource: 'oembed',
              },
            };
          }
          if (secondaryProvider && !signal.aborted) {
            const sec = await secondaryProvider.lookup(url, {parentSignal: signal});
            if (sec) return {status: 200, body: sec};
          }
          throw fetchErr;
        }

        if (!htmlResp.ok) {
          const upstreamStatus = htmlResp.status;
          await htmlResp.body?.cancel?.();

          if (videoOembed) {
            return {
              status: 200,
              body: {
                url,
                canonicalUrl: url,
                title: videoOembed.title,
                description: videoOembed.description,
                image: videoOembed.image,
                images: videoOembed.image ? [videoOembed.image] : [],
                imageValidated: Boolean(videoOembed.image),
                siteName: videoOembed.siteName,
                resourceType: 'video',
                metadataSource: 'oembed',
              },
            };
          }

          if (upstreamStatus === 403 || upstreamStatus >= 500) {
            const wp = await fetchWordPressMetadata(url, {signal, fetchFn, lookupFn});
            if (wp) {
              const imgRes = await selectAndValidateImages({
                stage2Image: wp.image,
                pageUrl: url,
                signal,
                fetchFn,
                lookupFn,
              });
              let wpBody = {
                url,
                canonicalUrl: url,
                title: wp.title,
                description: wp.description,
                image: imgRes.image,
                images: imgRes.images,
                imageValidated: imgRes.imageValidated,
                siteName: wp.siteName || cleanHostname(url),
                resourceType: wp.resourceType || 'link',
                metadataSource: wp.metadataSource || 'oembed',
              };
              if (secondaryProvider && isMateriallyIncompletePreview(wpBody)) {
                const sec = await secondaryProvider.lookup(url, {parentSignal: signal});
                if (sec) wpBody = mergeSecondaryMetadata(wpBody, sec);
              }
              return {status: 200, body: wpBody};
            }
          }

          if (secondaryProvider && upstreamStatus !== 404 && upstreamStatus !== 410) {
            const sec = await secondaryProvider.lookup(url, {parentSignal: signal});
            if (sec) return {status: 200, body: sec};
          }

          return {
            status: 502,
            body: {error: `Fetch failed: ${upstreamStatus}`},
          };
        }

        const contentType = (htmlResp.headers?.get?.('content-type') || '').toLowerCase();
        if (!contentType.includes('text/html') && !contentType.includes('application/xhtml+xml')) {
          await htmlResp.body?.cancel?.();
          return {status: 415, body: {error: 'URL is not HTML content'}};
        }

        const html = await readTextWithLimit(htmlResp, MAX_HTML_BYTES);
        const finalUrl = htmlResp.url || url;
        const details = extractPageDetails(html, finalUrl);
        const blocksEmbedding = requiresTopLevelBrowser(htmlResp.headers);

        if (isLikelyChallengeResponse(html, htmlResp.headers, details.meta)) {
          const wp = await fetchWordPressMetadata(finalUrl, {
            oembedLink: details.oembedUrl,
            signal,
            fetchFn,
            lookupFn,
          });
          if (wp) {
            const imgRes = await selectAndValidateImages({
              stage2Image: wp.image,
              pageUrl: finalUrl,
              oembedLink: details.oembedUrl,
              signal,
              fetchFn,
              lookupFn,
            });
            return {
              status: 200,
              body: {
                url: finalUrl,
                canonicalUrl: finalUrl,
                title: wp.title,
                description: wp.description,
                image: imgRes.image,
                images: imgRes.images,
                imageValidated: imgRes.imageValidated,
                siteName: wp.siteName || cleanHostname(finalUrl),
                resourceType: wp.resourceType || 'link',
                metadataSource: wp.metadataSource || 'oembed',
                ...(blocksEmbedding ? {blocksEmbedding: true} : {}),
              },
            };
          }
          if (secondaryProvider) {
            const secUrl = selectSecondaryLookupUrl(url, finalUrl);
            const sec = await secondaryProvider.lookup(secUrl, {parentSignal: signal});
            if (sec) {
              return {
                status: 200,
                body: {
                  ...sec,
                  ...(blocksEmbedding ? {blocksEmbedding: true} : {}),
                },
              };
            }
          }
          return {
            status: 422,
            body: {
              error: 'Publisher restricted automated preview',
              restricted: true,
            },
          };
        }

        let title = details.meta.title;
        let description = details.meta.description;
        let siteName = details.meta.siteName;
        let resourceType = details.meta.resourceType;
        let stage2Image = videoOembed?.image || '';
        let metadataSource = 'html';

        if (videoOembed) {
          title = title || videoOembed.title;
          siteName = siteName || videoOembed.siteName;
          resourceType = 'video';
          metadataSource = 'html+oembed';
        } else if (!details.metaDescription || details.tier1.length === 0) {
          const wp = await fetchWordPressMetadata(finalUrl, {
            oembedLink: details.oembedUrl,
            signal,
            fetchFn,
            lookupFn,
          });
          if (wp) {
            if (!title && wp.title) title = wp.title;
            if (!details.metaDescription && wp.description) description = wp.description;
            if (wp.image) stage2Image = wp.image;
            if (!siteName && wp.siteName) siteName = wp.siteName;
            metadataSource = `html+${wp.metadataSource || 'oembed'}`;
          }
        }

        const imgRes = await selectAndValidateImages({
          tier1: details.tier1,
          stage2Image,
          tier3: details.tier3,
          pageUrl: finalUrl,
          oembedLink: details.oembedUrl,
          signal,
          fetchFn,
          lookupFn,
        });

        let body = {
          url: finalUrl,
          canonicalUrl: details.meta.canonicalUrl,
          title,
          description,
          image: imgRes.image,
          images: imgRes.images,
          imageValidated: imgRes.imageValidated,
          siteName,
          resourceType,
          metadataSource,
          ...(blocksEmbedding ? {blocksEmbedding: true} : {}),
        };

        if (secondaryProvider && isMateriallyIncompletePreview(body)) {
          const secUrl = selectSecondaryLookupUrl(url, finalUrl);
          const sec = await secondaryProvider.lookup(secUrl, {parentSignal: signal});
          if (sec) {
            body = {
              ...mergeSecondaryMetadata(body, sec),
              ...(blocksEmbedding ? {blocksEmbedding: true} : {}),
            };
          }
        }

        return {
          status: 200,
          body,
        };
      };

      const outcome = cache ? await cache.runExclusive(url, computeResult) : await computeResult();
      if (cache && outcome) {
        cache.set(url, outcome.status, outcome.body);
      }
      return res.status(outcome.status).json(outcome.body);
    } catch (e) {
      return handleEndpointError(res, logger, e);
    }
  };
}

function createFetchReadableHandler({
  verifyIdToken,
  fetchFn = fetch,
  lookupFn = defaultLookupFn,
  logger,
  rateLimiter = createRateLimiter(),
  allowLocalhostCors = process.env.FUNCTIONS_EMULATOR === 'true',
} = {}) {
  return async (req, res) => {
    if (!applyCors(req, res, {allowLocalhost: allowLocalhostCors})) return;
    try {
      if (req.method !== 'POST') return badRequest(res, 'Use POST');
      const {url} = req.body || {};
      if (!url || typeof url !== 'string') return badRequest(res, 'Missing url');

      const user = await requireVerifiedUser(req, verifyIdToken);
      const rate = rateLimiter(`fetchReadable:${user.uid}`);
      if (!rate.allowed) {
        res.set?.('Retry-After', String(rate.retryAfterSeconds));
        return res.status(429).json({error: 'Too many requests'});
      }

      const signal = AbortSignal.timeout(REQUEST_TIMEOUT_MS);
      const r = await safeFetch(url, {fetchFn, lookupFn, signal});
      if (!r.ok) {
        await r.body?.cancel?.();
        return res.status(502).json({error: `Fetch failed: ${r.status}`});
      }

      const contentType = (r.headers?.get?.('content-type') || '').toLowerCase();
      if (!contentType.includes('text/html')) {
        await r.body?.cancel?.();
        return res.status(415).json({error: 'URL is not HTML content'});
      }

      const html = await readTextWithLimit(r, MAX_HTML_BYTES);
      const cheerio = getCheerio();
      const $ = cheerio.load(html);

      const ogImage =
        $('meta[property="og:image"]').attr('content') ||
        $('meta[name="twitter:image"]').attr('content') ||
        $('meta[property="og:image:secure_url"]').attr('content') ||
        '';
      const metaDesc =
        $('meta[name="description"]').attr('content') ||
        $('meta[property="og:description"]').attr('content') ||
        '';

      const finalUrl = r.url || url;
      const {JSDOM, Readability} = getReadability();
      const dom = new JSDOM(html, {url: finalUrl});
      const article = new Readability(dom.window.document).parse();

      if (!article) return res.status(422).json({error: 'Unable to parse article'});

      return res.json({
        url: finalUrl,
        title: article.title || $('title').text() || '',
        description: article.excerpt || metaDesc || '',
        image: absUrl(ogImage, finalUrl),
        byline: article.byline || '',
        length: article.length || 0,
        siteName: $('meta[property="og:site_name"]').attr('content') || '',
        content: article.content,
        textContent: article.textContent,
      });
    } catch (e) {
      return handleEndpointError(res, logger, e);
    }
  };
}

function createResolveImageHandler({
  fetchFn = fetch,
  lookupFn = defaultLookupFn,
  logger,
  rateLimiter = createRateLimiter(),
  allowLocalhostCors = process.env.FUNCTIONS_EMULATOR === 'true',
} = {}) {
  return async (req, res) => {
    if (!applyCors(req, res, {allowLocalhost: allowLocalhostCors})) return;
    try {
      if (req.method !== 'POST') return badRequest(res, 'Use POST');
      const {url, hint} = req.body || {};
      if (!url || typeof url !== 'string') return badRequest(res, 'Missing url');

      const rate = rateLimiter(`resolveImage:${clientIpKey(req)}`);
      if (!rate.allowed) {
        res.set?.('Retry-After', String(rate.retryAfterSeconds));
        return res.status(429).json({error: 'Too many requests'});
      }

      const signal = AbortSignal.timeout(REQUEST_TIMEOUT_MS);
      const resp = await safeFetch(url, {fetchFn, lookupFn, signal});
      if (!resp.ok) {
        await resp.body?.cancel?.();
        return res.status(502).json({error: `Fetch failed: ${resp.status}`});
      }
      const finalUrl = resp.url || url;
      const contentType = (resp.headers?.get?.('content-type') || '').toLowerCase();

      if (contentType.startsWith('image/')) {
        await resp.body?.cancel?.();
        res.set?.('Cache-Control', 'public, max-age=1800, s-maxage=3600');
        return res.json({resolvedUrl: finalUrl, proxiedUrl: proxied(finalUrl)});
      }
      if (!contentType.includes('text/html')) {
        await resp.body?.cancel?.();
        return res.status(404).json({error: 'No image found'});
      }

      const html = await readTextWithLimit(resp, MAX_HTML_BYTES);
      const details = extractPageDetails(html, finalUrl);
      const seen = new Set();

      const findImage = async (candidates, limit) => {
        let checked = 0;
        for (const candidate of candidates) {
          if (signal.aborted || checked >= limit) break;
          const image = absUrl(candidate, finalUrl);
          if (!image || seen.has(image)) continue;
          seen.add(image);
          checked += 1;
          if (await isImageUrl(image, signal, {fetchFn, lookupFn})) return image;
        }
        return null;
      };

      const orderedHtmlCandidates = [...details.tier1, ...details.tier3, hint];
      let image = await findImage(orderedHtmlCandidates, 6);
      if (!image && !signal.aborted) {
        const wp = await wpMediaCandidates(
            finalUrl,
            hint || details.tier1[0] || details.tier3[0] || url,
            signal,
            {oembedLink: details.oembedUrl, fetchFn, lookupFn},
        );
        image = await findImage(sortCandidatesHeuristically(wp, finalUrl), 3);
      }
      if (image) {
        res.set?.('Cache-Control', 'public, max-age=1800, s-maxage=3600');
        return res.json({resolvedUrl: image, proxiedUrl: proxied(image)});
      }
      if (signal.aborted) return res.status(504).json({error: 'Image lookup timed out'});
      return res.status(404).json({error: 'No image found'});
    } catch (e) {
      return handleEndpointError(res, logger, e);
    }
  };
}

module.exports = {
  ALLOWED_ORIGINS,
  APP_USER_AGENT,
  MAX_HTML_BYTES,
  MAX_REDIRECTS,
  absUrl,
  applyCors,
  assertSafeRemoteUrl,
  cleanHostname,
  collectImageCandidates,
  collectTieredImageCandidates,
  createFetchReadableHandler,
  createPreviewCache,
  createPreviewMetaHandler,
  createRateLimiter,
  createResolveImageHandler,
  createSecondaryProviderAdapter,
  decodeHtmlEntities,
  dedupUrls,
  extractPageMetadata,
  fetchVideoOembed,
  fetchWordPressMetadata,
  isDisallowedIp,
  isGenericStubTitle,
  isImageUrl,
  isLikelyChallengeResponse,
  isMateriallyIncompletePreview,
  isOriginAllowed,
  isPlausibleContentImg,
  isPlausibleImageUrl,
  isVideoPageUrl,
  mergeSecondaryMetadata,
  probeImageUrl,
  readTextWithLimit,
  requiresTopLevelBrowser,
  safeFetch,
  safeHttpUrl,
  sanitizeMetaText,
  sortCandidatesHeuristically,
  wpMediaCandidates,
};
