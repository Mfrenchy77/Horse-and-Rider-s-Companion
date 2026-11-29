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
  createPreviewCache,
  createPreviewMetaHandler,
  createResolveImageHandler,
  createSecondaryProviderAdapter,
  decodeHtmlEntities,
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
    fetchFn: async (fetchUrl, opts = {}) => {
      seenUserAgent = opts.headers?.['user-agent'] || '';
      if (String(fetchUrl).endsWith('ElizaShoulderIn_lores.jpg')) {
        return {
          ok: true,
          status: 200,
          url: fetchUrl,
          headers: {get: (k) => (k.toLowerCase() === 'content-type' ? 'image/jpeg' : null)},
          body: {cancel: async () => {}},
        };
      }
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
    images: ['https://elizasydnordressage.com/wp-content/uploads/2023/05/ElizaShoulderIn_lores.jpg'],
    imageValidated: true,
    siteName: 'Eliza Sydnor Dressage',
    resourceType: 'externalArticle',
    metadataSource: 'html',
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

test('extractPageMetadata prioritizes meta description over short JSON-LD caption & falls back to paragraph', () => {
  const hhHtml = `
    <html><head>
      <title>How to nail the perfect half pass | Horse &amp; Hound</title>
      <meta name="description" content="In the half pass the horse moves sideways along the diagonal line while looking in the direction of movement." />
      <meta property="og:image" content="https://cdn.example/halfpass.jpg" />
      <script type="application/ld+json">
        {"@type":"ImageObject","description":"A good half pass"}
      </script>
      <script type="application/ld+json">
        {"@type":"NewsArticle","headline":"How to nail the perfect half pass","description":"Short JSON-LD caption"}
      </script>
    </head></html>`;
  const hh = extractPageMetadata(hhHtml, 'https://www.horseandhound.co.uk/dressage/how-to-ride-half-pass-40409');
  assert.equal(hh.title, 'How to nail the perfect half pass');
  assert.match(hh.description, /moves sideways along the diagonal/);

  const hmHtml = `
    <html><head>
      <title>Collection and the Neck&#8230; &#8211; The Horse Magazine</title>
      <link rel="alternate" type="application/json+oembed" href="https://www.horsemagazine.com/thm/wp-json/oembed/1.0/embed?url=https%3A%2F%2Fwww.horsemagazine.com%2Fthm%2F2023%2F03%2Fcollection-and-the-neck%2F" />
    </head>
    <body>
      <header>
        <img src="/thm/wp-content/themes/horse/header-logo.png" width="300" height="80" />
        <img src="/thm/wp-content/uploads/2021/06/Heroes-Web-Banner1.jpg" />
      </header>
      <article>
        <img src="/thm/wp-content/uploads/2023/03/Fig-1-Hilary-Clayton-1-1024x625.jpeg" />
        <p>By Dr. Clayton</p>
        <p>Careful analysis of head and neck posture shows how poll height affects balance, longitudinal suppleness, and collection.</p>
      </article>
    </body></html>`;
  const hm = extractPageMetadata(hmHtml, 'https://www.horsemagazine.com/thm/2023/03/collection-and-the-neck/');
  assert.equal(hm.title, 'Collection and the Neck… – The Horse Magazine');
  assert.match(hm.description, /Careful analysis of head and neck posture/);
  assert.equal(
      hm.image,
      'https://www.horsemagazine.com/thm/wp-content/uploads/2023/03/Fig-1-Hilary-Clayton-1-1024x625.jpeg',
  );
  assert.equal(decodeHtmlEntities('How To Groom &#8211; Guide &amp; Tips'), 'How To Groom – Guide & Tips');
});

test('previewMeta recovers WordPress metadata on 403 HTML and preserves unvalidated image on 403 media probe', async () => {
  const pageUrl = 'https://systemequine.com/grooming-your-horse-guide/';
  const thumbUrl = 'https://systemequine.com/wp-content/uploads/2021/06/grooming-horse-1200x801.jpg';
  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async (u) => {
      if (u === pageUrl || u === thumbUrl) {
        return {ok: false, status: 403, url: u, headers: {get: () => 'text/html'}, body: {cancel: async () => {}}};
      }
      if (u.includes('/wp-json/oembed/1.0/embed')) {
        return {
          ok: true,
          status: 200,
          url: u,
          headers: {get: () => 'application/json'},
          json: async () => ({
            title: 'How To Groom Your Horse &#8211; Easy 8-Step Guide',
            provider_name: 'System Equine',
            thumbnail_url: thumbUrl,
          }),
        };
      }
      if (u.includes('/wp-json/wp/v2/posts')) {
        return {
          ok: true,
          status: 200,
          url: u,
          headers: {get: () => 'application/json'},
          json: async () => ([{
            title: {rendered: 'How To Groom Your Horse &#8211; Easy 8-Step Guide'},
            excerpt: {rendered: '<p>Step-by-step daily grooming routine for healthy coat and hooves.</p>'},
            _embedded: {'wp:featuredmedia': [{source_url: thumbUrl}]},
          }]),
        };
      }
      return {ok: false, status: 404, url: u, headers: {get: () => 'text/plain'}, body: {cancel: async () => {}}};
    },
  });

  const res = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: pageUrl}}, res);
  assert.equal(res.statusCode, 200);
  assert.equal(res.body.title, 'How To Groom Your Horse – Easy 8-Step Guide');
  assert.equal(res.body.description, 'Step-by-step daily grooming routine for healthy coat and hooves.');
  assert.equal(res.body.image, thumbUrl);
  assert.equal(res.body.imageValidated, false);
  assert.equal(res.body.siteName, 'System Equine');
  assert.equal(res.body.metadataSource, 'wordpress-rest');
});

test('previewMeta falls back to YouTube oEmbed and blocks SSRF inside WordPress/oEmbed links', async () => {
  const ytHandler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async (u) => {
      if (u.startsWith('https://www.youtube.com/oembed')) {
        return {
          ok: true,
          status: 200,
          url: u,
          headers: {get: () => 'application/json'},
          json: async () => ({
            title: 'Groundwork Leading Tutorial',
            provider_name: 'YouTube',
            thumbnail_url: 'https://i.ytimg.com/vi/r4eZ2UKPLvs/hqdefault.jpg',
          }),
        };
      }
      return {ok: false, status: 429, url: u, headers: {get: () => 'text/html'}, body: {cancel: async () => {}}};
    },
  });
  const ytRes = makeRes();
  await ytHandler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: 'https://www.youtube.com/watch?v=r4eZ2UKPLvs'},
  }, ytRes);
  assert.equal(ytRes.statusCode, 200);
  assert.equal(ytRes.body.title, 'Groundwork Leading Tutorial');
  assert.equal(ytRes.body.image, 'https://i.ytimg.com/vi/r4eZ2UKPLvs/hqdefault.jpg');
  assert.equal(ytRes.body.resourceType, 'video');
  assert.equal(ytRes.body.metadataSource, 'oembed');

  // Ensure SSRF private-IP rejection applies when HTML redirects or links internal oEmbed hosts
  const ssrfHandler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async (host) => host === 'metadata.internal.example' ?
      [{address: '169.254.169.254', family: 4}] :
      [{address: '93.184.216.34', family: 4}],
    fetchFn: async (u) => {
      assert.equal(u.includes('metadata.internal.example'), false);
      return {
        ok: true,
        status: 200,
        url: 'https://stable.example/post',
        headers: {get: () => 'text/html'},
        text: async () => '<title>Safe</title><link rel="alternate" type="application/json+oembed" href="https://metadata.internal.example/wp-json/oembed" />',
      };
    },
  });
  const ssrfRes = makeRes();
  await ssrfHandler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: 'https://stable.example/post'},
  }, ssrfRes);
  assert.equal(ssrfRes.statusCode, 200);
});

test('previewMeta cache deduplicates in-flight requests, supports force refresh, and skips auth/rate-limit errors', async () => {
  let fetches = 0;
  let now = 1000;
  const cache = createPreviewCache({nowFn: () => now, successTtlMs: 60000});
  const handler = createPreviewMetaHandler({
    verifyIdToken: async (tok) => tok === 'ok' ? {uid: 'u1', email_verified: true} : (() => {
      throw new Error('bad');
    })(),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    cache,
    fetchFn: async (u) => {
      if (String(u).endsWith('.jpg')) {
        return {ok: true, status: 200, url: u, headers: {get: () => 'image/jpeg'}, body: {cancel: async () => {}}};
      }
      fetches += 1;
      await new Promise((r) => setTimeout(r, 15));
      return {
        ok: true,
        status: 200,
        url: u,
        headers: {get: () => 'text/html'},
        text: async () => `<title>Cached ${fetches}</title><meta name="description" content="Complete summary for test case."><meta property="og:image" content="https://stable.example/pic.jpg">`,
      };
    },
  });

  const unauth = makeRes();
  await handler({method: 'POST', headers: {}, body: {url: 'https://stable.example/cached'}}, unauth);
  assert.equal(unauth.statusCode, 401);

  const [r1, r2] = [makeRes(), makeRes()];
  await Promise.all([
    handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: 'https://stable.example/cached'}}, r1),
    handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: 'https://stable.example/cached'}}, r2),
  ]);
  assert.equal(fetches, 1);
  assert.equal(r1.body.title, 'Cached 1');
  assert.equal(r2.body.title, 'Cached 1');

  const r3 = makeRes();
  await handler({method: 'POST', headers: {authorization: 'Bearer ok'}, body: {url: 'https://stable.example/cached'}}, r3);
  assert.equal(fetches, 1);

  const rRefresh = makeRes();
  await handler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: 'https://stable.example/cached', refresh: true},
  }, rRefresh);
  assert.equal(fetches, 2);
  assert.equal(rRefresh.body.title, 'Cached 2');
});

test('createSecondaryProviderAdapter isolates credentials, enforces timeout, and rescues 422 challenges', async () => {
  const seenInputs = [];
  const adapter = createSecondaryProviderAdapter({
    name: 'mock-provider',
    timeoutMs: 100,
    fetchMetadata: async (input) => {
      seenInputs.push(input);
      return {
        title: 'Shoulder-In Course &#8211; Rescued',
        description: 'Clear aids for riding shoulder-in.',
        image: 'javascript:alert(1)',
        canonicalUrl: 'https://elizasydnordressage.com/project/shoulder-in-course/',
        resourceType: 'externalArticle',
      };
    },
  });
  const handler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    secondaryProvider: adapter,
    fetchFn: async () => ({
      ok: true,
      status: 200,
      url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
      headers: {get: () => 'text/html'},
      text: async () => '<html><head><title>Just a moment...</title></head><body>sgcaptcha</body></html>',
    }),
  });

  const res = makeRes();
  await handler({
    method: 'POST',
    headers: {authorization: 'Bearer ok', cookie: 'secret=123'},
    body: {url: 'https://elizasydnordressage.com/project/shoulder-in-course/'},
  }, res);
  assert.equal(res.statusCode, 200);
  assert.equal(res.body.title, 'Shoulder-In Course – Rescued');
  assert.equal(res.body.image, '');
  assert.equal(res.body.metadataSource, 'secondary:mock-provider');
  assert.deepEqual(Object.keys(seenInputs[0]).sort(), ['signal', 'url']);

  const throwingAdapter = createSecondaryProviderAdapter({
    name: 'failing',
    fetchMetadata: async () => {
      throw new Error('upstream down');
    },
  });
  const fallbackHandler = createPreviewMetaHandler({
    verifyIdToken: async () => ({uid: 'u1', email_verified: true}),
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    secondaryProvider: throwingAdapter,
    fetchFn: async () => ({
      ok: true,
      status: 200,
      url: 'https://restricted.example/page',
      headers: {get: () => 'text/html'},
      text: async () => '<html><head><title>Just a moment...</title></head><body>sgcaptcha</body></html>',
    }),
  });
  const restricted = makeRes();
  await fallbackHandler({
    method: 'POST',
    headers: {authorization: 'Bearer ok'},
    body: {url: 'https://restricted.example/page'},
  }, restricted);
  assert.equal(restricted.statusCode, 422);
  assert.equal(restricted.body.restricted, true);
});

test('resolveImage excludes header logos, prioritizes Tier-1 og:image, and reserves WordPress probes', async () => {
  const page = 'https://www.horsemagazine.com/thm/2023/03/collection-and-the-neck/';
  const goodPhoto = 'https://www.horsemagazine.com/thm/wp-content/uploads/2023/03/PBfeat.jpg';
  const handler = createResolveImageHandler({
    lookupFn: async () => [{address: '93.184.216.34', family: 4}],
    fetchFn: async (u) => {
      if (u === page) {
        return {
          ok: true,
          status: 200,
          url: page,
          headers: {get: () => 'text/html'},
          text: async () => `
            <html><head>
              <link rel="alternate" type="application/json+oembed" href="https://www.horsemagazine.com/thm/wp-json/oembed/1.0/embed?url=x" />
            </head><body>
              <img src="/thm/wp-content/themes/horse/header-logo.png" />
              <img src="/thm/wp-content/uploads/broken-1-1024x683.jpg" />
              <img src="/thm/wp-content/uploads/broken-2.jpg" />
              <img src="/thm/wp-content/uploads/broken-3.jpg" />
              <img src="/thm/wp-content/uploads/broken-4.jpg" />
              <img src="/thm/wp-content/uploads/broken-5.jpg" />
              <img src="/thm/wp-content/uploads/broken-6.jpg" />
            </body></html>`,
        };
      }
      if (u.includes('/thm/wp-json/oembed/')) {
        return {ok: true, status: 200, url: u, headers: {get: () => 'application/json'}, json: async () => ({})};
      }
      if (u.includes('/thm/wp-json/wp/v2/media?search=broken-1')) {
        return {
          ok: true,
          status: 200,
          url: u,
          headers: {get: () => 'application/json'},
          json: async () => ([{source_url: goodPhoto}]),
        };
      }
      if (u === goodPhoto) {
        return {ok: true, status: 200, url: u, headers: {get: () => 'image/jpeg'}, body: {cancel: async () => {}}};
      }
      return {ok: false, status: 404, url: u, headers: {get: () => 'text/plain'}, body: {cancel: async () => {}}};
    },
  });
  const res = makeRes();
  await handler({method: 'POST', headers: {}, body: {url: page}}, res);
  assert.equal(res.statusCode, 200);
  assert.equal(res.body.resolvedUrl, goodPhoto);
});
