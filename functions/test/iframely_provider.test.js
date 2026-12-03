/* eslint-env node */
/* eslint max-len: ["error", {"code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true}] */
'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {createPreviewMetaHandler} = require('../link_preview');
const {
  createFirestoreMonthlyQuotaStore,
  createIframelyAdapter,
  createMemoryIframelyCache,
  createMemoryMonthlyQuotaStore,
  extractIframelyError,
  isEligibleForIframely,
  parseIframelyResponse,
  redactSecret,
} = require('../iframely_provider');

const PUBLIC_LOOKUP = async () => [{address: '93.184.216.34', family: 4}];
const DUMMY_KEY = 'dummy-test-iframely-key-999';

function makeRes() {
  return {
    statusCode: 200,
    headers: {},
    body: null,
    set(k, v) {
      this.headers[k] = v;
      return this;
    },
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(data) {
      this.body = data;
      return this;
    },
    send(data) {
      this.body = data;
      return this;
    },
  };
}

function jsonResp(data, status = 200) {
  const bodyStr = typeof data === 'string' ? data : JSON.stringify(data);
  return {
    ok: status >= 200 && status < 300,
    status,
    url: 'https://iframe.ly/api/iframely',
    headers: {get: (k) => (k.toLowerCase() === 'content-type' ? 'application/json' : null)},
    text: async () => bodyStr,
    body: {cancel: async () => {}},
  };
}

function htmlResp(url, html, status = 200) {
  return {
    ok: status >= 200 && status < 300,
    status,
    url,
    headers: {get: (k) => (k.toLowerCase() === 'content-type' ? 'text/html; charset=utf-8' : null)},
    text: async () => html,
    body: {cancel: async () => {}},
  };
}

function imgResp(url, status = 200, contentType = 'image/jpeg') {
  return {
    ok: status >= 200 && status < 300,
    status,
    url,
    headers: {get: (k) => (k.toLowerCase() === 'content-type' ? contentType : null)},
    body: {cancel: async () => {}},
  };
}

test('feature flag disabled by default makes zero API, secret, or quota calls', async () => {
  let keyCalls = 0;
  let fetchCalls = 0;
  let quotaCalls = 0;
  const adapter = createIframelyAdapter({
    getApiKey: () => {
      keyCalls += 1;
      return DUMMY_KEY;
    },
    quotaStore: {
      async reserve() {
        quotaCalls += 1;
        return {allowed: true};
      },
      async recordMetric() {
        quotaCalls += 1;
      },
    },
    fetchFn: async () => {
      fetchCalls += 1;
      return jsonResp({});
    },
    lookupFn: PUBLIC_LOOKUP,
  });

  assert.equal(adapter.isEnabled(), false);
  const out = await adapter.lookup('https://elizasydnordressage.com/project/shoulder-in-course/');
  assert.equal(out, null);
  assert.equal(keyCalls, 0);
  assert.equal(fetchCalls, 0);
  assert.equal(quotaCalls, 0);
});

test('missing or throwing secret skips Iframely without spending quota or leaking details', async () => {
  let quotaReserves = 0;
  const logs = [];
  const logger = {
    warn: (m, meta) => logs.push({m, meta}),
    info: (m, meta) => logs.push({m, meta}),
  };

  for (const getter of [() => '', () => { throw new Error(`Secret ${DUMMY_KEY} failed`); }]) {
    const adapter = createIframelyAdapter({
      enabled: true,
      getApiKey: getter,
      quotaStore: {
        async reserve() {
          quotaReserves += 1;
          return {allowed: true};
        },
        async recordMetric() {},
      },
      fetchFn: async () => {
        throw new Error('Should not fetch');
      },
      lookupFn: PUBLIC_LOOKUP,
      logger,
    });
    const out = await adapter.lookup('https://elizasydnordressage.com/project/shoulder-in-course/');
    assert.equal(out, null);
  }
  assert.equal(quotaReserves, 0);
  assert.equal(JSON.stringify(logs).includes(DUMMY_KEY), false);
});

test('rescues Eliza Sydnor 422 challenge via Iframely and strips scripts, html, logos, and icons', async () => {
  const elizaUrl = 'https://elizasydnordressage.com/project/shoulder-in-course/';
  const thumbUrl = 'https://elizasydnordressage.com/wp-content/uploads/2023/05/ElizaShoulderIn_lores.jpg';
  const logoUrl = 'https://elizasydnordressage.com/wp-content/uploads/2023/04/ESD_LogoWeb.png';
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  let iframelyRequests = 0;

  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        iframelyRequests += 1;
        assert.equal(u.includes('omit_script=1'), true);
        return jsonResp({
          url: elizaUrl,
          html: '<script>evil()</script><iframe src="https://iframe.ly/embed?api_key=' + DUMMY_KEY + '"></iframe>',
          meta: {
            title: 'Shoulder-In Course - Eliza Sydnor Dressage',
            description: 'Step-by-step course explaining shoulder-in aids and common errors.',
            site: 'Eliza Sydnor Dressage',
            canonical: elizaUrl,
            medium: 'article',
          },
          links: {
            logo: [{href: logoUrl, rel: ['logo', 'ssl'], type: 'image/png'}],
            icon: [{href: 'https://elizasydnordressage.com/favicon.ico', rel: ['icon'], type: 'image/x-icon'}],
            thumbnail: [
              {href: logoUrl, rel: ['thumbnail', 'ssl'], media: {width: 240, height: 120}, type: 'image/png'},
              {href: thumbUrl, rel: ['thumbnail', 'ssl'], media: {width: 1200, height: 800}, type: 'image/jpeg'},
            ],
          },
        });
      }
      if (u === thumbUrl) return imgResp(u, 200);
      return imgResp(u, 404);
    },
  });

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: PUBLIC_LOOKUP,
    secondaryProvider: adapter,
    cache: null,
    fetchFn: async () => htmlResp(elizaUrl, '<html><head><title>Just a moment...</title></head><body>sgcaptcha</body></html>'),
  });

  const res = makeRes();
  await handler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: elizaUrl},
  }, res);

  assert.equal(res.statusCode, 200);
  assert.equal(res.body.title, 'Shoulder-In Course - Eliza Sydnor Dressage');
  assert.equal(res.body.description, 'Step-by-step course explaining shoulder-in aids and common errors.');
  assert.equal(res.body.image, thumbUrl);
  assert.deepEqual(res.body.images, [thumbUrl]);
  assert.equal(res.body.imageValidated, true);
  assert.equal(res.body.siteName, 'Eliza Sydnor Dressage');
  assert.equal(res.body.resourceType, 'externalArticle');
  assert.equal(res.body.metadataSource, 'secondary:iframely');
  assert.equal(res.body.html, undefined);
  assert.equal(JSON.stringify(res.body).includes(DUMMY_KEY), false);
  assert.equal(iframelyRequests, 1);
  assert.equal(quota.snapshot('iframely_2026_11').used, 1);
  assert.equal(quota.snapshot('iframely_2026_11').successCount, 1);
});

test('handles Facebook & Instagram social responses including single-object links and login walls', async () => {
  const fbUrl = 'https://www.facebook.com/TamarackHillFarm/posts/pfbid02test';
  const fbPhoto = 'https://scontent.fbcdn.example/v/t39/tamarack.jpg';
  const igUrl = 'https://www.instagram.com/p/C9NavarroTest/';
  const igPhoto = 'https://scontent.igcdn.example/v/navarro.jpg';

  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (u.includes(encodeURIComponent(fbUrl))) {
        return jsonResp({
          url: fbUrl,
          html: '<div class="iframely-embed"><script async src="//cdn.iframe.ly/embed.js"></script></div>',
          meta: {
            title: 'Tamarack Hill Farm on Facebook',
            description: 'Notes on progressive gymnastics and balance over cavalletti.',
            site: 'Facebook',
          },
          links: {
            // Iframely returns a single object instead of array when length === 1
            thumbnail: {href: fbPhoto, type: 'image/jpeg', media: {width: 960, height: 720}},
            icon: {href: 'https://static.xx.fbcdn.net/rsrc.php/yD/r/d4ZIVX-5C-b.ico'},
          },
        });
      }
      if (u.includes(encodeURIComponent(igUrl))) {
        return jsonResp({
          url: igUrl,
          html: '<blockquote class="instagram-media"></blockquote><script src="//www.instagram.com/embed.js"></script>',
          meta: {
            title: 'Abigail Anne Martinez on Instagram: "Matt French and Navarro practicing in-hand work"',
            description: 'Matt French and Navarro working calmly through transitions.',
            site: 'Instagram',
          },
          links: {
            thumbnail: [{href: igPhoto, type: 'image/jpeg', media: {width: 1080, height: 1350}}],
          },
        });
      }
      if (u === igPhoto) return imgResp(u, 200);
      // Simulate Facebook CDN blocking HEAD/Range GET probes (403) while still providing official publisher image URL
      if (u === fbPhoto) return imgResp(u, 403, 'text/html');
      return imgResp(u, 404);
    },
  });

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: PUBLIC_LOOKUP,
    secondaryProvider: adapter,
    cache: null,
    fetchFn: async (u) => {
      if (u === fbUrl) {
        return htmlResp(fbUrl, '<html><head><title>Log into Facebook | Facebook</title></head><body>Please log in</body></html>');
      }
      return htmlResp(igUrl, '<html><head><title>Instagram</title></head><body>Login</body></html>');
    },
  });

  const fbRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: fbUrl}}, fbRes);
  assert.equal(fbRes.statusCode, 200);
  assert.equal(fbRes.body.title, 'Tamarack Hill Farm on Facebook');
  assert.match(fbRes.body.description, /cavalletti/);
  assert.equal(fbRes.body.image, fbPhoto);
  assert.equal(fbRes.body.imageValidated, false);
  assert.equal(fbRes.body.resourceType, 'link');
  assert.equal(fbRes.body.html, undefined);

  const igRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: igUrl}}, igRes);
  assert.equal(igRes.statusCode, 200);
  assert.match(igRes.body.title, /Matt French and Navarro/);
  assert.equal(igRes.body.image, igPhoto);
  assert.equal(igRes.body.imageValidated, true);
  assert.equal(igRes.body.siteName, 'Instagram');
});

test('Dressage Today 403 recovers cleanly, negative-caches result, and preserves partial primary metadata', async () => {
  const dtUrl = 'https://dressagetoday.com/instruction/understanding-half-pass/';
  const partialUrl = 'https://stable.example/article-missing-photo';
  let iframelyCalls = 0;
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  const cache = createMemoryIframelyCache({nowFn: () => Date.UTC(2026, 10, 28)});

  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    memoryCache: cache,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async () => {
      iframelyCalls += 1;
      return jsonResp({error: 'Forbidden from publisher'}, 403);
    },
  });

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: PUBLIC_LOOKUP,
    secondaryProvider: adapter,
    cache: null,
    fetchFn: async (u) => {
      if (u === partialUrl) {
        return htmlResp(partialUrl, `
          <html><head>
            <meta property="og:title" content="Strong Primary Title" />
            <meta name="description" content="Trusted publisher description from HTML." />
          </head><body></body></html>`);
      }
      return htmlResp(dtUrl, 'Blocked', 403);
    },
  });

  const res1 = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: dtUrl}}, res1);
  assert.equal(res1.statusCode, 502);
  assert.equal(iframelyCalls, 1);
  assert.equal(quota.snapshot('iframely_2026_11').error403Count, 1);

  // Repeat request for same 403 URL hits negative cache without calling Iframely again
  const res2 = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: dtUrl}}, res2);
  assert.equal(res2.statusCode, 502);
  assert.equal(iframelyCalls, 1);
  assert.equal(quota.snapshot('iframely_2026_11').cacheHitCount, 1);

  // When primary HTML already extracted title + description without image, Iframely failure preserves primary cleanly
  const partialRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: partialUrl}}, partialRes);
  assert.equal(partialRes.statusCode, 200);
  assert.equal(partialRes.body.title, 'Strong Primary Title');
  assert.equal(partialRes.body.description, 'Trusted publisher description from HTML.');
  assert.equal(partialRes.body.image, '');
});

test('merges missing thumbnail conservatively without downgrading existing title or description', async () => {
  const pageUrl = 'https://equestrian.example/shoulder-in-notes';
  const recoveredThumb = 'https://cdn.equestrian.example/diagram-1200x800.jpg';
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});

  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        return jsonResp({
          url: pageUrl,
          meta: {
            title: 'Lower-quality generic Iframely title',
            description: 'Shorter Iframely summary',
            site: 'Equestrian Journal',
          },
          links: {
            thumbnail: [{href: recoveredThumb, type: 'image/jpeg', media: {width: 1200, height: 800}}],
          },
        });
      }
      if (u === recoveredThumb) return imgResp(u, 200);
      return imgResp(u, 404);
    },
  });

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: PUBLIC_LOOKUP,
    secondaryProvider: adapter,
    cache: null,
    fetchFn: async () => htmlResp(pageUrl, `
      <html><head>
        <meta property="og:title" content="Exact Publisher Title" />
        <meta name="description" content="Detailed publisher explanation of inside hind engagement and bend." />
      </head></html>`),
  });

  const res = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: pageUrl}}, res);
  assert.equal(res.statusCode, 200);
  assert.equal(res.body.title, 'Exact Publisher Title');
  assert.equal(res.body.description, 'Detailed publisher explanation of inside hind engagement and bend.');
  assert.equal(res.body.image, recoveredThumb);
  assert.equal(res.body.imageValidated, true);
  assert.equal(res.body.siteName, 'Equestrian Journal');
  assert.equal(res.body.metadataSource, 'html+secondary:iframely');
});

test('filters broken 404 images, tiny icons, api_key URLs, and iframe.ly embed URLs', async () => {
  const pageUrl = 'https://stable.example/gallery-filter';
  const brokenThumb = 'https://stable.example/broken-404.jpg';
  const validThumb = 'https://stable.example/real-photo.jpg';
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});

  const parsed = parseIframelyResponse({
    url: `https://iframe.ly/api/iframely?url=x&api_key=${DUMMY_KEY}`,
    meta: {title: 'Filtered Test', description: 'Clean text'},
    links: {
      logo: [{href: 'https://stable.example/brand.png'}],
      icon: [{href: 'https://stable.example/favicon-96.png'}],
      thumbnail: [
        {href: `https://stable.example/secret.jpg?api_key=${DUMMY_KEY}`, media: {width: 800, height: 600}},
        {href: 'https://iframe.ly/abc123/thumb.jpg', media: {width: 800, height: 600}},
        {href: 'https://stable.example/tiny.jpg', media: {width: 48, height: 48}},
        {href: 'https://stable.example/brand.png', media: {width: 300, height: 300}},
        {href: brokenThumb, media: {width: 1000, height: 700}},
        {href: validThumb, media: {width: 900, height: 600}},
      ],
    },
  }, pageUrl, {apiKey: DUMMY_KEY});

  assert.equal(parsed.canonicalUrl, pageUrl);
  assert.deepEqual(parsed.candidateImages, [brokenThumb, validThumb]);

  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        return jsonResp({
          url: pageUrl,
          meta: {title: 'Filtered Test'},
          links: {
            thumbnail: [
              {href: brokenThumb, media: {width: 1000, height: 700}},
              {href: validThumb, media: {width: 900, height: 600}},
            ],
          },
        });
      }
      if (u === validThumb) return imgResp(u, 200);
      return imgResp(u, 404);
    },
  });

  const out = await adapter.lookup(pageUrl);
  assert.equal(out.image, validThumb);
  assert.deepEqual(out.images, [validThumb]);
  assert.equal(out.imageValidated, true);
});

test('enforces monthly budget strictly across concurrent distinct requests and deduplicates identical URLs', async () => {
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  let upstreamCalls = 0;

  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    monthlyBudget: 5,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        upstreamCalls += 1;
        await new Promise((r) => setTimeout(r, 10));
        return jsonResp({
          url: u,
          meta: {title: `Title ${upstreamCalls}`, description: 'Concurrent test'},
        });
      }
      return imgResp(u, 404);
    },
  });

  // 5 concurrent lookups for the SAME URL spend only 1 quota hit & 1 upstream HTTP call
  const sameResults = await Promise.all(
      Array.from({length: 5}, () => adapter.lookup('https://social.example/post/same-1')),
  );
  assert.equal(upstreamCalls, 1);
  assert.equal(sameResults.filter(Boolean).length, 5);
  assert.equal(quota.snapshot('iframely_2026_11').used, 1);

  // 10 concurrent lookups for DISTINCT URLs with 4 remaining hits allow only 4 and block 6
  const distinctResults = await Promise.all(
      Array.from({length: 10}, (_, i) => adapter.lookup(`https://social.example/post/distinct-${i}`)),
  );
  assert.equal(distinctResults.filter(Boolean).length, 4);
  assert.equal(distinctResults.filter((r) => r === null).length, 6);
  assert.equal(quota.snapshot('iframely_2026_11').used, 5);
  assert.equal(quota.snapshot('iframely_2026_11').quotaBlockedCount, 6);
  assert.equal(upstreamCalls, 5);
});

test('uses shared cache across adapter instances and handles timeouts, 404, 429, 5xx, and malformed JSON without leaking secrets', async () => {
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  const sharedDocs = new Map();
  const fakeCacheStore = {
    async get(u) {
      return sharedDocs.has(u) ? {hit: true, value: sharedDocs.get(u)} : {hit: false, value: null};
    },
    async set(u, val) {
      sharedDocs.set(u, val);
    },
  };
  const logged = [];
  const logger = {
    warn: (m, meta) => logged.push({m, meta}),
    info: (m, meta) => logged.push({m, meta}),
  };

  let mode = 'ok';
  let upstreamCount = 0;
  const makeAdapter = () => createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    cacheStore: fakeCacheStore,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    logger,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        upstreamCount += 1;
        if (mode === 'timeout') {
          const err = new Error(`Timed out calling https://iframe.ly/api/iframely?api_key=${DUMMY_KEY}`);
          err.name = 'TimeoutError';
          throw err;
        }
        if (mode === 'bad_json') return jsonResp('not-json{', 200);
        if (mode === '429') return jsonResp({}, 429);
        if (mode === '503') return jsonResp({}, 503);
        if (mode === '404') return jsonResp({}, 404);
        return jsonResp({url: 'https://cache.example/p1', meta: {title: 'Shared Cache Hit'}});
      }
      return imgResp(u, 404);
    },
  });

  // Instance A populates shared cache; Instance B (cold memory cache) hits shared cache
  const a = makeAdapter();
  const b = makeAdapter();
  const first = await a.lookup('https://cache.example/p1');
  const second = await b.lookup('https://cache.example/p1');
  assert.equal(first.title, 'Shared Cache Hit');
  assert.equal(second.title, 'Shared Cache Hit');
  assert.equal(upstreamCount, 1);

  for (const m of ['timeout', 'bad_json', '429', '503', '404']) {
    mode = m;
    const out = await b.lookup(`https://fail.example/${m}`);
    assert.equal(out, null);
  }
  const snap = quota.snapshot('iframely_2026_11');
  assert.equal(snap.timeoutCount, 1);
  assert.equal(snap.parseErrorCount, 1);
  assert.equal(snap.error429Count, 1);
  assert.equal(snap.error5xxCount, 1);
  assert.equal(snap.error404Count, 1);
  assert.equal(JSON.stringify(logged).includes(DUMMY_KEY), false);
  assert.equal(redactSecret(`err api_key=${DUMMY_KEY}`, DUMMY_KEY).includes(DUMMY_KEY), false);
});

test('ineligible URLs (PDFs, images, localhost, login paths) never invoke Iframely', () => {
  for (const url of [
    'https://example.com/guide.pdf',
    'https://example.com/photo.jpg',
    'https://example.com/login',
    'https://example.com/wp-admin/edit.php',
    'http://localhost:8080/test',
    'https://iframe.ly/abc123',
  ]) {
    assert.equal(isEligibleForIframely(url), false, `Expected ${url} to be ineligible`);
  }
  assert.equal(isEligibleForIframely('https://elizasydnordressage.com/project/shoulder-in-course/'), true);
});

test('Firestore transaction quota store enforces budget atomically under real emulator concurrency', {
  skip: process.env.FIRESTORE_EMULATOR_HOST ? false : 'Requires FIRESTORE_EMULATOR_HOST',
}, async () => {
  const admin = require('firebase-admin');
  const {initializeApp, deleteApp} = require('firebase-admin/app');
  const {getFirestore} = require('firebase-admin/firestore');
  const appName = `quota-test-${Date.now()}`;
  const app = initializeApp({projectId: 'demo-iframely-quota'}, appName);
  try {
    const db = getFirestore(app);
    const store = createFirestoreMonthlyQuotaStore(db, {nowFn: () => Date.UTC(2026, 10, 28)});
    const results = await Promise.all(
        Array.from({length: 12}, () => store.reserve(4)),
    );
    assert.equal(results.filter((r) => r.allowed).length, 4);
    assert.equal(results.filter((r) => !r.allowed).length, 8);
    const snap = await db.collection('LinkPreviewProviderQuotas').doc('iframely_2026_11').get();
    assert.equal(snap.data().used, 4);
    assert.equal(snap.data().quotaBlockedCount, 8);
  } finally {
    await deleteApp(app).catch(() => {});
  }
  void admin;
});

test('handles Iframely HTTP 200 JSON error envelopes, metrics, logging, and negative caching accurately', async () => {
  assert.equal(
      extractIframelyError({
        status: 403,
        error: 'Blocked',
        meta: {title: 'Usable Title'},
      }),
      null,
  );
  assert.deepEqual(
      extractIframelyError({
        code: 'origin.http.403',
        status: 403,
        origin_status: 403,
        error: 'Forbidden',
      }),
      {status: 403, code: 'origin.http.403', originStatus: 403},
  );

  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  const cache = createMemoryIframelyCache({nowFn: () => Date.UTC(2026, 10, 28)});
  const logged = [];
  const logger = {
    info: (m, meta) => logged.push({level: 'info', m, meta}),
    warn: (m, meta) => logged.push({level: 'warn', m, meta}),
  };

  let upstreamCalls = 0;
  const responsesByHost = {
    'practicalhorseman.com': {
      code: 'origin.http.403',
      status: 403,
      origin_status: 403,
      title: 'Content is private or requires a login',
      error: `Blocked for key ${DUMMY_KEY}`,
    },
    'www.instagram.com': {
      code: 'iframely.http.404',
      status: 404,
      origin_status: 400,
      error: 'Iframely detected a soft 404 error',
    },
    'ratelimit.example': {
      code: 'iframely.http.429',
      status: 429,
      error: 'Rate limited',
    },
    'transient.example': {
      code: 'origin.http.503',
      status: 503,
      error: 'Service unavailable',
    },
  };

  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    memoryCache: cache,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    logger,
    fetchFn: async (requestUrl) => {
      upstreamCalls += 1;
      const target = new URL(requestUrl).searchParams.get('url');
      const host = new URL(target).hostname;
      return jsonResp(responsesByHost[host], 200);
    },
  });

  // 403 envelope -> error403Count, logged cleanly without key, and negatively cached on repeat
  const ph1 = await adapter.lookup('https://practicalhorseman.com/why-self-carriage-matters-in-every-discipline/');
  assert.equal(ph1, null);
  const ph2 = await adapter.lookup('https://practicalhorseman.com/why-self-carriage-matters-in-every-discipline/');
  assert.equal(ph2, null);
  assert.equal(upstreamCalls, 1);

  // 404 soft-404 envelope -> error404Count, logged cleanly, and negatively cached on repeat
  const ig1 = await adapter.lookup('https://www.instagram.com/p/DdLOS68DdtA/');
  assert.equal(ig1, null);
  const ig2 = await adapter.lookup('https://www.instagram.com/p/DdLOS68DdtA/');
  assert.equal(ig2, null);
  assert.equal(upstreamCalls, 2);

  // Transient 429 and 503 envelopes -> metric increments, NOT negatively cached (repeat hits upstream)
  assert.equal(await adapter.lookup('https://ratelimit.example/post'), null);
  assert.equal(await adapter.lookup('https://ratelimit.example/post'), null);
  assert.equal(upstreamCalls, 4);

  assert.equal(await adapter.lookup('https://transient.example/post'), null);
  assert.equal(await adapter.lookup('https://transient.example/post'), null);
  assert.equal(upstreamCalls, 6);

  const snap = quota.snapshot('iframely_2026_11');
  assert.equal(snap.error403Count, 1);
  assert.equal(snap.error404Count, 1);
  assert.equal(snap.error429Count, 2);
  assert.equal(snap.error5xxCount, 2);
  assert.equal(snap.emptyCount, undefined);
  assert.equal(snap.cacheHitCount, 2);

  assert.equal(logged.length, 6);
  assert.deepEqual(logged[0], {
    level: 'info',
    m: 'Iframely upstream failure',
    meta: {
      provider: 'iframely',
      status: 403,
      host: 'practicalhorseman.com',
      code: 'origin.http.403',
      originStatus: 403,
    },
  });
  assert.deepEqual(logged[1], {
    level: 'info',
    m: 'Iframely upstream failure',
    meta: {
      provider: 'iframely',
      status: 404,
      host: 'instagram.com',
      code: 'iframely.http.404',
      originStatus: 400,
    },
  });
  assert.equal(JSON.stringify(logged).includes(DUMMY_KEY), false);
});

test('preserves original Facebook and Instagram post URLs across login-wall redirects for Iframely fallback', async () => {
  const fbPost = 'https://www.facebook.com/TamarackHillFarm/posts/12345';
  const fbLogin = 'https://www.facebook.com/login/?next=https%3A%2F%2Fwww.facebook.com%2FTamarackHillFarm%2Fposts%2F12345';
  const igPost = 'https://www.instagram.com/p/AbCdEf123/';
  const igLogin = 'https://www.instagram.com/accounts/login/?next=%2Fp%2FAbCdEf123%2F';
  const fbThumb = 'https://cdn.example/fb-post.jpg';
  const igThumb = 'https://cdn.example/ig-post.jpg';

  assert.equal(isEligibleForIframely(igLogin), false);

  const requestedIframelyUrls = [];
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        const target = new URL(u).searchParams.get('url');
        requestedIframelyUrls.push(target);
        if (target === fbPost) {
          return jsonResp({
            url: fbPost,
            meta: {
              title: 'Tamarack Hill Farm Clinic Notes',
              description: 'Helpful balance and rhythm exercise over ground poles.',
              site: 'Facebook',
            },
            links: {thumbnail: [{href: fbThumb, type: 'image/jpeg', media: {width: 800, height: 600}}]},
          });
        }
        if (target === igPost) {
          return jsonResp({
            url: igPost,
            meta: {
              title: 'Abigail Anne Martinez',
              description: 'Caption from Instagram post about half-pass.',
              site: 'Instagram',
            },
            links: {thumbnail: [{href: igThumb, type: 'image/jpeg', media: {width: 800, height: 800}}]},
          });
        }
        return jsonResp({error: 'Not found'}, 404);
      }
      if (u === fbThumb || u === igThumb) return imgResp(u, 200);
      return imgResp(u, 404);
    },
  });

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: PUBLIC_LOOKUP,
    secondaryProvider: adapter,
    cache: null,
    fetchFn: async (u) => {
      if (u === fbPost) {
        return htmlResp(
            fbLogin,
            '<html><head><title>Log into Facebook</title></head><body>Log in to continue</body></html>',
        );
      }
      if (u === igPost) {
        return htmlResp(
            igLogin,
            '<html><head><meta property="og:title" content="Login • Instagram" /></head><body>Sign in</body></html>',
        );
      }
      return htmlResp(u, 'Not found', 404);
    },
  });

  const fbRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: fbPost}}, fbRes);
  assert.equal(fbRes.statusCode, 200);
  assert.equal(fbRes.body.url, fbPost);
  assert.equal(fbRes.body.canonicalUrl, fbPost);
  assert.equal(fbRes.body.title, 'Tamarack Hill Farm Clinic Notes');
  assert.equal(fbRes.body.image, fbThumb);
  assert.equal(fbRes.body.imageValidated, true);

  const igRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: igPost}}, igRes);
  assert.equal(igRes.statusCode, 200);
  assert.equal(igRes.body.url, igPost);
  assert.equal(igRes.body.canonicalUrl, igPost);
  assert.equal(igRes.body.title, 'Abigail Anne Martinez');
  assert.equal(igRes.body.image, igThumb);
  assert.equal(igRes.body.imageValidated, true);

  assert.deepEqual(requestedIframelyUrls, [fbPost, igPost]);
});

test('falls back to Iframely on non-SSRF primary network errors while failing loudly on SSRF 400', async () => {
  const articleUrl = 'https://restricted.example/shoulder-in';
  let iframelyCalls = 0;
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});
  const adapter = createIframelyAdapter({
    enabled: true,
    getApiKey: () => DUMMY_KEY,
    quotaStore: quota,
    nowFn: () => Date.UTC(2026, 10, 28),
    lookupFn: PUBLIC_LOOKUP,
    fetchFn: async (u) => {
      if (String(u).startsWith('https://iframe.ly/api/iframely')) {
        iframelyCalls += 1;
        return jsonResp({
          url: articleUrl,
          meta: {
            title: 'Recovered From Network Reset',
            description: 'Iframely rescued when direct origin socket dropped.',
            site: 'Restricted Example',
          },
        });
      }
      return imgResp(u, 404);
    },
  });

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: PUBLIC_LOOKUP,
    secondaryProvider: adapter,
    cache: null,
    fetchFn: async () => {
      throw new Error('ECONNRESET');
    },
  });

  const netRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: articleUrl}}, netRes);
  assert.equal(netRes.statusCode, 200);
  assert.equal(netRes.body.title, 'Recovered From Network Reset');
  assert.equal(netRes.body.metadataSource, 'secondary:iframely');
  assert.equal(iframelyCalls, 1);

  const ssrfRes = makeRes();
  await handler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: 'http://127.0.0.1/internal'},
  }, ssrfRes);
  assert.equal(ssrfRes.statusCode, 400);
  assert.equal(iframelyCalls, 1);
});

test('preserves Iframely thumbnail as unvalidated when GCP image probe receives 202 or 200 HTML challenge', async () => {
  const brokenUrl = 'https://elizasydnordressage.com/wp-content/uploads/2023/05/missing-404.jpg';
  const challengedThumb = 'https://elizasydnordressage.com/wp-content/uploads/2023/05/ElizaShoulderIn_lores.jpg';
  const quota = createMemoryMonthlyQuotaStore({nowFn: () => Date.UTC(2026, 10, 28)});

  for (const challengeProbe of [
    () => imgResp(challengedThumb, 202, 'text/html'),
    () => imgResp(challengedThumb, 200, 'text/html; charset=utf-8'),
  ]) {
    const adapter = createIframelyAdapter({
      enabled: true,
      getApiKey: () => DUMMY_KEY,
      quotaStore: quota,
      memoryCache: createMemoryIframelyCache(),
      lookupFn: PUBLIC_LOOKUP,
      fetchFn: async (u) => {
        if (String(u).startsWith('https://iframe.ly/api/iframely')) {
          return jsonResp({
            url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
            meta: {
              title: 'Shoulder-In Course - Eliza Sydnor Dressage',
              description: 'Shoulder-in guide.',
              site: 'Eliza Sydnor Dressage',
            },
            links: {
              thumbnail: [
                {href: brokenUrl, type: 'image/jpeg', media: {width: 1000, height: 800}},
                {href: challengedThumb, type: 'image/jpeg', media: {width: 800, height: 600}},
              ],
            },
          });
        }
        if (u === challengedThumb) return challengeProbe();
        return imgResp(u, 404);
      },
    });

    const out = await adapter.lookup('https://elizasydnordressage.com/project/shoulder-in-course/');
    assert.equal(out.image, challengedThumb);
    assert.deepEqual(out.images, [challengedThumb]);
    assert.equal(out.imageValidated, false);
    assert.equal(out.metadataSource, 'secondary:iframely');
  }
});
