/* eslint-env node */
/* eslint max-len: ["error", {"code": 120}] */
'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {
  APP_USER_AGENT,
  MAX_HTML_BYTES,
  applyCors,
  assertSafeRemoteUrl,
  createFetchReadableHandler,
  createPreviewMetaHandler,
  createResolveImageHandler,
  extractPageMetadata,
  isDisallowedIp,
  isLikelyChallengeResponse,
  readTextWithLimit,
  safeFetch,
} = require('../link_preview');

function makeRes() {
  const res = {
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
  return res;
}

test('isDisallowedIp rejects private, loopback, link-local, metadata, and mapped IPv6 addresses', () => {
  for (const ip of [
    '127.0.0.1',
    '10.0.0.1',
    '172.16.0.1',
    '192.168.1.50',
    '169.254.169.254',
    '100.64.0.1',
    '224.0.0.1',
    '::1',
    '::',
    'fc00::1',
    'fd12:3456::1',
    'fe80::1',
    '::ffff:127.0.0.1',
    '::ffff:7f00:1',
    '0:0:0:0:0:ffff:169.254.169.254',
  ]) {
    assert.equal(isDisallowedIp(ip), true, `Expected ${ip} to be rejected`);
  }

  for (const ip of ['93.184.216.34', '1.1.1.1', '2606:4700:4700::1111']) {
    assert.equal(isDisallowedIp(ip), false, `Expected ${ip} to be allowed`);
  }
});

test('assertSafeRemoteUrl blocks unsafe schemes, credentials, internal hosts, and private DNS answers', async () => {
  const publicLookup = async () => [{address: '93.184.216.34', family: 4}];
  await assert.rejects(assertSafeRemoteUrl('file:///etc/passwd', {lookupFn: publicLookup}), {status: 400});
  await assert.rejects(assertSafeRemoteUrl('https://user:pass@example.com', {lookupFn: publicLookup}), {status: 400});
  await assert.rejects(assertSafeRemoteUrl('http://metadata.google.internal/', {lookupFn: publicLookup}), {status: 400});
  await assert.rejects(
      assertSafeRemoteUrl('https://rebind.example', {
        lookupFn: async () => [{address: '169.254.169.254', family: 4}],
      }),
      {status: 400},
  );
  const safe = await assertSafeRemoteUrl('https://example.com/path', {lookupFn: publicLookup});
  assert.equal(safe, 'https://example.com/path');
});

test('safeFetch validates every manual redirect hop and enforces redirect cap', async () => {
  const lookupFn = async (host) =>
    host === 'internal.localtest' ?
      [{address: '127.0.0.1', family: 4}] :
      [{address: '93.184.216.34', family: 4}];

  await assert.rejects(
      safeFetch('https://public.example/start', {
        lookupFn,
        fetchFn: async () => ({
          status: 302,
          headers: {get: (k) => (k === 'location' ? 'http://169.254.169.254/latest' : null)},
          body: {cancel: async () => {}},
        }),
      }),
      {status: 400},
  );

  await assert.rejects(
      safeFetch('https://public.example/loop', {
        lookupFn: async () => [{address: '93.184.216.34', family: 4}],
        fetchFn: async () => ({
          status: 302,
          headers: {get: (k) => (k === 'location' ? 'https://public.example/loop' : null)},
          body: {cancel: async () => {}},
        }),
      }),
      {status: 400},
  );
});

test('readTextWithLimit aborts oversized HTML payloads', async () => {
  await assert.rejects(
      readTextWithLimit({
        headers: {get: () => String(MAX_HTML_BYTES + 10)},
        body: {cancel: async () => {}},
      }),
      {status: 413},
  );

  let cancelled = false;
  const chunkSize = 1024 * 1024;
  let reads = 0;
  await assert.rejects(
      readTextWithLimit({
        headers: {get: () => null},
        body: {
          getReader() {
            return {
              async read() {
                reads += 1;
                if (reads <= 3) {
                  return {done: false, value: new Uint8Array(chunkSize)};
                }
                return {done: true};
              },
              async cancel() {
                cancelled = true;
              },
            };
          },
        },
      }),
      {status: 413},
  );
  assert.equal(cancelled, true);
});

test('applyCors rejects disallowed origins and echoes allowlisted origins', () => {
  const denied = makeRes();
  assert.equal(applyCors({method: 'POST', headers: {origin: 'https://evil.example'}}, denied), false);
  assert.equal(denied.statusCode, 403);
  assert.equal(denied.headers['Access-Control-Allow-Origin'], undefined);

  const allowed = makeRes();
  assert.equal(
      applyCors({method: 'POST', headers: {origin: 'https://horse-and-riders-compani-d2bd4.web.app'}}, allowed),
      true,
  );
  assert.equal(allowed.headers['Access-Control-Allow-Origin'], 'https://horse-and-riders-compani-d2bd4.web.app');
});

test('previewMeta and fetchReadable require verified Firebase Auth while resolveImage stays public with cache', async () => {
  const previewHandler = createPreviewMetaHandler({
    verifyIdToken: async (token) => {
      if (token === 'unverified') return {uid: 'u1', email_verified: false};
      if (token === 'verified') return {uid: 'u1', email_verified: true};
      throw new Error('invalid');
    },
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async () => ({
      ok: true,
      status: 200,
      url: 'https://example.com',
      headers: {get: (k) => (k === 'content-type' ? 'text/html' : null)},
      text: async () => '<title>Safe</title>',
    }),
  });

  const readableHandler = createFetchReadableHandler({
    verifyIdToken: async () => {
      throw new Error('invalid');
    },
  });

  const unauthRes = makeRes();
  await previewHandler({method: 'POST', headers: {}, body: {url: 'https://example.com'}}, unauthRes);
  assert.equal(unauthRes.statusCode, 401);

  const unverifiedRes = makeRes();
  await previewHandler(
      {method: 'POST', headers: {authorization: 'Bearer unverified'}, body: {url: 'https://example.com'}},
      unverifiedRes,
  );
  assert.equal(unverifiedRes.statusCode, 403);

  const okRes = makeRes();
  await previewHandler(
      {method: 'POST', headers: {authorization: 'Bearer verified'}, body: {url: 'https://example.com'}},
      okRes,
  );
  assert.equal(okRes.statusCode, 200);
  assert.equal(okRes.body.title, 'Safe');

  const readableUnauth = makeRes();
  await readableHandler({method: 'POST', headers: {}, body: {url: 'https://example.com'}}, readableUnauth);
  assert.equal(readableUnauth.statusCode, 401);

  const resolveHandler = createResolveImageHandler({
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async () => ({
      ok: true,
      status: 200,
      url: 'https://example.com/photo.jpg',
      headers: {get: (k) => (k === 'content-type' ? 'image/jpeg' : null)},
      body: {cancel: async () => {}},
    }),
  });
  const resolveRes = makeRes();
  await resolveHandler({method: 'POST', headers: {}, body: {url: 'https://example.com/photo.jpg'}}, resolveRes);
  assert.equal(resolveRes.statusCode, 200);
  assert.equal(resolveRes.headers['Cache-Control'], 'public, max-age=1800, s-maxage=3600');
});

test('extractPageMetadata extracts Eliza Sydnor Open Graph & Yoast JSON-LD with honest user-agent', async () => {
  const elizaHtml = `
    <html>
      <head>
        <title>Shoulder-In Course - Eliza Sydnor Dressage</title>
        <link rel="canonical" href="/project/shoulder-in-course/" />
        <meta property="og:type" content="article" />
        <meta property="og:title" content="Shoulder-In Course - Eliza Sydnor Dressage" />
        <meta property="og:description" content="This course explains the shoulder-in, the aids for asking for this movement, and common errors made when doing a shoulder-in." />
        <meta property="og:url" content="https://elizasydnordressage.com/project/shoulder-in-course/" />
        <meta property="og:site_name" content="Eliza Sydnor Dressage" />
        <meta property="og:image" content="https://elizasydnordressage.com/wp-content/uploads/2023/05/ElizaShoulderIn_lores.jpg" />
        <script type="application/ld+json">
          {"@context":"https://schema.org","@graph":[{"@type":"WebPage","name":"Fallback WebPage Title","thumbnailUrl":"https://i0.wp.com/elizasydnordressage.com/thumb.jpg"},{"@type":"WebSite","name":"Eliza Sydnor Dressage"}]}
        </script>
      </head>
      <body><article><h1>Shoulder-In Course</h1></article></body>
    </html>`;

  let seenUserAgent = '';
  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '35.212.109.219', family: 4}],
    fetchFn: async (_url, opts = {}) => {
      seenUserAgent = opts.headers?.['user-agent'] || '';
      return {
        ok: true,
        status: 200,
        url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
        headers: {get: (k) => (k.toLowerCase() === 'content-type' ? 'text/html; charset=UTF-8' : null)},
        text: async () => elizaHtml,
      };
    },
  });

  const res = makeRes();
  await handler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: 'https://elizasydnordressage.com/project/shoulder-in-course/'},
  }, res);

  assert.equal(seenUserAgent, APP_USER_AGENT);
  assert.equal(seenUserAgent.includes('HorseAndRidersCompanion/'), true);
  assert.equal(res.statusCode, 200);
  assert.deepEqual(res.body, {
    url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
    canonicalUrl: 'https://elizasydnordressage.com/project/shoulder-in-course/',
    title: 'Shoulder-In Course - Eliza Sydnor Dressage',
    description:
      'This course explains the shoulder-in, the aids for asking for this movement, and common errors made when doing a shoulder-in.',
    image: 'https://elizasydnordressage.com/wp-content/uploads/2023/05/ElizaShoulderIn_lores.jpg',
    siteName: 'Eliza Sydnor Dressage',
    resourceType: 'externalArticle',
  });
});

test('extractPageMetadata enforces precedence, JSON-LD fallback, relative URLs, and logo filtering', () => {
  const twitterAndJsonLd = extractPageMetadata(`
    <html><head>
      <title>HTML Title</title>
      <meta name="twitter:title" content="Twitter Preferred Title" />
      <meta name="twitter:description" content="Twitter Desc" />
      <meta name="twitter:image" content="/images/twitter-cover.webp" />
      <meta name="description" content="HTML Desc" />
      <link rel="canonical" href="/canonical-post" />
      <script type="application/ld+json">
        {"@type":"VideoObject","name":"JSON-LD Video","description":"JSON-LD Desc","thumbnailUrl":"/vid.jpg"}
      </script>
    </head></html>`, 'https://www.riderguide.example/posts/123');
  assert.equal(twitterAndJsonLd.title, 'Twitter Preferred Title');
  assert.equal(twitterAndJsonLd.description, 'Twitter Desc');
  assert.equal(twitterAndJsonLd.image, 'https://www.riderguide.example/images/twitter-cover.webp');
  assert.equal(twitterAndJsonLd.canonicalUrl, 'https://www.riderguide.example/canonical-post');
  assert.equal(twitterAndJsonLd.siteName, 'riderguide.example');
  assert.equal(twitterAndJsonLd.resourceType, 'video');

  const jsonLdOnly = extractPageMetadata(`
    <html><head>
      <title>Raw Page Title</title>
      <script type="application/ld+json">
        {"@type":"Article","headline":"Structured Article Title","description":"Structured summary","image":{"url":"media/horse.png"},"publisher":{"name":"Practical Horsemanship"}}
      </script>
    </head></html>`, 'https://practical.example/articles/shoulder-in');
  assert.equal(jsonLdOnly.title, 'Structured Article Title');
  assert.equal(jsonLdOnly.description, 'Structured summary');
  assert.equal(jsonLdOnly.image, 'https://practical.example/articles/media/horse.png');
  assert.equal(jsonLdOnly.siteName, 'Practical Horsemanship');
  assert.equal(jsonLdOnly.resourceType, 'externalArticle');

  const imgFallback = extractPageMetadata(`
    <html><head><title>Plain Post</title></head>
    <body>
      <img src="/assets/site-logo.png" class="custom-logo" width="120" height="40" />
      <img src="data:image/png;base64,AAAA" />
      <img src="/icons/favicon-32x32.png" width="32" height="32" />
      <main><img src="/photos/dressage-lesson.jpg" alt="Dressage lesson" /></main>
    </body></html>`, 'https://stable.example/post');
  assert.equal(imgFallback.description, '');
  assert.equal(imgFallback.image, 'https://stable.example/photos/dressage-lesson.jpg');
});

test('previewMeta detects anti-bot challenges and enforces rate limits and timeouts', async () => {
  const challengeHtml = '<html><head><title>Just a moment...</title></head><body>sgcaptcha</body></html>';
  assert.equal(
      isLikelyChallengeResponse(challengeHtml, {get: () => null}, {title: 'Just a moment...', description: '', image: ''}),
      true,
  );

  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async () => ({
      ok: true,
      status: 200,
      url: 'https://protected.example/article',
      headers: {get: (k) => (k.toLowerCase() === 'content-type' ? 'text/html' : null)},
      text: async () => challengeHtml,
    }),
  });
  const restrictedRes = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: 'https://protected.example/article'}}, restrictedRes);
  assert.equal(restrictedRes.statusCode, 422);
  assert.equal(restrictedRes.body.restricted, true);

  const timeoutHandler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async () => {
      const err = new Error('aborted');
      err.name = 'TimeoutError';
      throw err;
    },
  });
  const timeoutRes = makeRes();
  await timeoutHandler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: 'https://slow.example/page'}}, timeoutRes);
  assert.equal(timeoutRes.statusCode, 504);

  const rateHandler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    rateLimiter: () => ({allowed: false, retryAfterSeconds: 42}),
  });
  const rateRes = makeRes();
  await rateHandler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: 'https://example.com'}}, rateRes);
  assert.equal(rateRes.statusCode, 429);
  assert.equal(rateRes.headers['Retry-After'], '42');
});
