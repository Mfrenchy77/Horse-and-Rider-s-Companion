/* eslint-env node */
'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

// Exercise public handlers with the real HTML parsers. Only Firebase, CORS,
// logging and external HTTP are replaced; no credentials or live data are used.
function harness({fetch, conversation, tokens = ['token-1'], existingRequestIds = []} = {}) {
  const pushes = [];
  const errors = [];
  const tokenOwners = [];
  const requestIdSet = new Set(existingRequestIds);
  const admin = {
    app() {},
    auth: () => ({
      verifyIdToken: async (token) => {
        if (token === 'test-token') return {uid: 'uid-1', email_verified: true};
        throw new Error('bad token');
      },
    }),
    messaging: () => ({
      sendEachForMulticast: async (message) => pushes.push(message),
    }),
    firestore: () => ({collection: (colName) => ({doc: (id) => ({
      get: async () => colName === 'Requests' ?
        {exists: requestIdSet.has(id), data: () => ({})} :
        {exists: !!conversation, data: () => conversation},
      collection: () => ({get: async () => {
        tokenOwners.push(id);
        return {docs: tokens.map((token) => ({id: token, data: () => ({token})}))};
      }}),
    })})}),
  };
  const realLinkPreview = require('../link_preview');
  const publicLookup = async () => [{address: '93.184.216.34', family: 4}];
  const linkPreviewMock = {
    ...realLinkPreview,
    createPreviewMetaHandler: (opts = {}) => realLinkPreview.createPreviewMetaHandler({
      lookupFn: publicLookup,
      ...opts,
    }),
    createFetchReadableHandler: (opts = {}) => realLinkPreview.createFetchReadableHandler({
      lookupFn: publicLookup,
      ...opts,
    }),
    createResolveImageHandler: (opts = {}) => realLinkPreview.createResolveImageHandler({
      lookupFn: publicLookup,
      ...opts,
    }),
  };
  const exports = {};
  const mocks = {
    'cors': () => (req, res, next) => next(),
    'firebase-admin': admin,
    'firebase-functions/logger': {error: (...args) => errors.push(args), info() {}},
    'firebase-functions/params': {
      defineSecret: (name) => ({
        value: () => (name === 'EMAIL_API_KEY' ? '' : 'test-secret'),
      }),
    },
    'firebase-functions/v2/https': {onRequest: (_, handler) => handler, onCall: (_, handler) => handler},
    'firebase-functions/v2/firestore': {
      onDocumentCreated: (_, handler) => handler,
      onDocumentWritten: (_, handler) => handler,
    },
    'firebase-functions/v2/scheduler': {onSchedule: (_, handler) => handler},
  };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, '../index.js'), 'utf8'), {
    exports, URL, AbortSignal,
    fetch: fetch || (async () => { throw new Error('Unexpected network access'); }),
    require: (id) => mocks[id] ||
      (id === './connections' ? require('../connections') :
      id === './account_deletion' ? require('../account_deletion') :
      id === './suggestions' ? require('../suggestions') :
      id === './dictionary' ? require('../dictionary') :
      id === './dictionary_community' ? require('../dictionary_community') :
      id === './dictionary_groups' ? require('../dictionary_groups') :
      id === './invitations' ? require('../invitations') :
      id === './link_preview' ? linkPreviewMock :
      id === './iframely_provider' ? require('../iframely_provider') :
      id === './curriculum_drafts' ? require('../curriculum_drafts') :
      id === './curriculum_revisions' ? require('../curriculum_revisions') :
      id === './share_preview' ? require('../share_preview') :
      id === './public_horse_profile' ? require('../public_horse_profile') :
      id === './public_rider_profile' ? require('../public_rider_profile') :
      id === './email_delivery' ? require('../email_delivery') :
      id === './resource_notifications' ? require('../resource_notifications') :
      id === './article_private_media' ? require('../article_private_media') :
      id === './resource_articles' ? require('../resource_articles') :
      id === './term_of_the_week' ? require('../term_of_the_week') :
      id === './curriculum_chunks' ? require('../curriculum_chunks') : require(id)),
  }, {filename: 'index.js'});
  return {handlers: exports, pushes, errors, tokenOwners};
}

function response({url = 'https://stable.example/guide', status = 200,
  type = 'text/html', html = '', headers = {}} = {}) {
  return {url, ok: status >= 200 && status < 300, status,
    headers: {get: (name) => name === 'content-type' ? type : headers[name]}, text: async () => html, json: async () => []};
}

async function request(handler, {method = 'POST', body = {}, headers = {authorization: 'Bearer test-token'}} = {}) {
  let status = 200;
  return new Promise((resolve, reject) => {
    const res = {
      headers: {},
      set(k, v) { this.headers[k] = v; return this; },
      status(value) { status = value; return this; },
      send(value) { resolve({status, body: value}); },
      json(value) { resolve({status, body: JSON.parse(JSON.stringify(value))}); },
    };
    Promise.resolve(handler({method, body, headers}, res)).catch(reject);
  });
}

for (const name of ['previewMeta', 'fetchReadable', 'resolveImage']) {
  test(`${name} rejects non-POST requests`, {timeout: 2000}, async () => {
    const {handlers} = harness();
    assert.equal((await request(handlers[name], {method: 'GET'})).status, 400);
  });
  for (const url of [undefined, 42, '']) {
    test(`${name} rejects invalid URL input ${url}`, {timeout: 2000}, async () => {
      const {handlers} = harness();
      assert.equal((await request(handlers[name], {body: {url}})).status, 400);
    });
  }
  test(`${name} reports upstream failures`, {timeout: 2000}, async () => {
    const {handlers} = harness({fetch: async () => response({status: 503})});
    assert.equal((await request(handlers[name], {body: {url: 'https://stable.example'}})).status, 502);
  });
  test(`${name} handles network exceptions`, {timeout: 2000}, async () => {
    const {handlers} = harness();
    assert.equal((await request(handlers[name], {body: {url: 'https://stable.example'}})).status, 500);
  });
}

test('previewMeta extracts metadata and resolves relative image URLs after redirects', async () => {
  const {handlers} = harness({fetch: async (url) => {
    if (String(url).endsWith('/cover.jpg')) {
      return response({url: 'https://stable.example/cover.jpg', type: 'image/jpeg'});
    }
    return response({html: `
    <title>Fallback</title><meta property="og:title" content="Training guide">
    <meta name="description" content="Learn transitions">
    <meta property="og:image" content="/cover.jpg">`});
  }});
  const result = await request(handlers.previewMeta, {body: {url: 'https://old.example'}});
  assert.deepEqual(result, {status: 200, body: {
    url: 'https://stable.example/guide', canonicalUrl: 'https://stable.example/guide',
    title: 'Training guide', description: 'Learn transitions',
    image: 'https://stable.example/cover.jpg',
    images: ['https://stable.example/cover.jpg'],
    imageValidated: true,
    siteName: 'stable.example',
    resourceType: 'link',
    metadataSource: 'html',
  }});
});

test('previewMeta reports restrictions from the publisher response', async () => {
  for (const headers of [
    {'x-frame-options': 'SAMEORIGIN'},
    {'x-frame-options': 'DENY'},
    {'content-security-policy': 'default-src \'self\'; frame-ancestors \'none\''},
  ]) {
    const {handlers} = harness({fetch: async () => response({headers})});
    const result = await request(handlers.previewMeta, {body: {url: 'https://stable.example'}});
    assert.equal(result.body.blocksEmbedding, true);
  }
});

test('previewMeta falls back to title and empty optional metadata', async () => {
  const {handlers} = harness({fetch: async () => response({html: '<title>Guide</title>'})});
  const result = await request(handlers.previewMeta, {body: {url: 'https://stable.example'}});
  assert.equal(result.body.title, 'Guide');
  assert.equal(result.body.image, '');
  assert.equal(result.body.description, '');
});

for (const name of ['previewMeta', 'fetchReadable']) {
  test(`${name} rejects non-HTML content`, async () => {
    const {handlers} = harness({fetch: async () => response({type: 'application/pdf'})});
    assert.equal((await request(handlers[name], {body: {url: 'https://stable.example'}})).status, 415);
  });
}

test('fetchReadable extracts a readable article with text and image', async () => {
  const paragraph = 'Training horses requires patience and consistent practice. '.repeat(30);
  const {handlers} = harness({fetch: async () => response({html: `
    <html><head><title>Horse training</title>
    <meta property="og:image" content="/horse.png"></head>
    <body><article><h1>Horse training</h1><p>${paragraph}</p></article></body></html>`})});
  const result = await request(handlers.fetchReadable, {body: {url: 'https://stable.example'}});
  assert.equal(result.status, 200);
  assert.match(result.body.textContent, /requires patience/);
  assert.ok(result.body.length > 100);
  assert.equal(result.body.image, 'https://stable.example/horse.png');
});

test('fetchReadable reports unparseable pages', async () => {
  const {handlers} = harness({fetch: async () => response({html: '<html></html>'})});
  assert.equal((await request(handlers.fetchReadable, {body: {url: 'https://stable.example'}})).status, 422);
});

test('resolveImage returns a direct image and proxy URL', async () => {
  const {handlers} = harness({fetch: async () => response({type: 'image/png', url: 'https://stable.example/horse.png'})});
  const result = await request(handlers.resolveImage, {body: {url: 'https://stable.example/horse.png'}});
  assert.equal(result.body.resolvedUrl, 'https://stable.example/horse.png');
  assert.equal(result.body.proxiedUrl, 'https://wsrv.nl/?url=https%3A%2F%2Fstable.example%2Fhorse.png');
});

test('resolveImage validates HTML image candidates and falls back from HEAD to GET', async () => {
  const calls = [];
  const {handlers} = harness({fetch: async (url, options = {}) => {
    calls.push([url, options.method]);
    if (url === 'https://stable.example/guide') {
      return response({html: '<meta property="og:image" content="/wp-content/uploads/horse.jpg">'});
    }
    if (url.includes('/wp-json/')) return response({status: 404});
    return response({status: options.method === 'HEAD' ? 405 : 200, type: 'image/jpeg'});
  }});
  const result = await request(handlers.resolveImage, {body: {url: 'https://stable.example/guide'}});
  assert.equal(result.body.resolvedUrl, 'https://stable.example/wp-content/uploads/horse.jpg');
  assert.ok(calls.some(([, method]) => method === 'HEAD'));
  assert.ok(calls.some(([, method]) => method === 'GET'));
});

test('resolveImage recovers stale thumbnails from current page metadata before media search', async () => {
  const page = 'https://stable.example/guide';
  const stale = 'https://stable.example/legacy.jpg';
  const replacement = 'https://cdn.example/replacement.jpg';
  const calls = [];
  const {handlers} = harness({fetch: async (url) => {
    calls.push(url);
    if (url === page) {
      return response({html: `<meta property="og:image" content="${replacement}">`});
    }
    return url === replacement ? response({type: 'image/jpeg'}) : response({status: 404});
  }});
  const result = await request(handlers.resolveImage, {body: {url: page, hint: stale}});
  assert.equal(result.body.resolvedUrl, replacement);
  assert.deepEqual(calls, [page, replacement]);
});

test('resolveImage bounds probes when page images and the legacy hint return 404', async () => {
  const page = 'https://stable.example/guide';
  const probes = [];
  const images = Array.from({length: 30}, (_, i) => `<img src="/image-${i}.jpg">`).join('');
  const {handlers} = harness({fetch: async (url) => {
    if (url === page) return response({html: images});
    probes.push(url);
    return response({status: 404});
  }});
  const result = await request(handlers.resolveImage, {
    body: {url: page, hint: 'https://stable.example/stale.jpg'},
  });
  assert.equal(result.status, 404);
  assert.equal(probes.filter((url) => !url.includes('/wp-json/')).length, 12);
  assert.ok(probes.filter((url) => url.includes('/wp-json/')).length <= 3);
});

test('resolveImage reports pages with no image', async () => {
  const {handlers} = harness({fetch: async (url) => response({status: url.includes('/wp-json/') ? 404 : 200})});
  assert.equal((await request(handlers.resolveImage, {body: {url: 'https://stable.example'}})).status, 404);
});

test('retired onMessageCreated trigger is no longer exported', () => {
  const h = harness();
  assert.equal(h.handlers.onMessageCreated, undefined);
});

test('onRequestCreated ignores missing events, non-pending, and migrated legacy requests', async () => {
  const h = harness({tokens: ['token-1']});
  await h.handlers.onRequestCreated({});
  await h.handlers.onRequestCreated({
    params: {requestId: 'r1'},
    data: {data: () => ({
      status: 'dismissed',
      partiesIds: ['rider@example.com', 'trainer@example.com'],
      senderEmail: 'rider@example.com',
    })},
  });
  await h.handlers.onRequestCreated({
    params: {requestId: 'r2'},
    data: {data: () => ({
      status: 'pending',
      migratedFromLegacy: true,
      partiesIds: ['rider@example.com', 'trainer@example.com'],
      senderEmail: 'rider@example.com',
    })},
  });
  assert.equal(h.pushes.length, 0);
  assert.equal(h.errors.length, 0);
});

test('onRequestCreated notifies recipients, excludes sender case-insensitively, and deduplicates tokens', async () => {
  const h = harness({tokens: ['token-1', 'token-1']});
  await h.handlers.onRequestCreated({
    params: {requestId: 'req-42'},
    data: {data: () => ({
      status: 'pending',
      partiesIds: ['rider@example.com', 'trainer@example.com'],
      senderEmail: 'Rider@Example.com',
      senderName: 'Rider',
      title: 'Horse transfer',
      summary: 'Please accept Apollo',
    })},
  });
  assert.deepEqual(h.tokenOwners, ['trainer@example.com']);
  assert.equal(h.pushes.length, 1);
  assert.deepEqual(Array.from(h.pushes[0].tokens), ['token-1']);
  assert.equal(h.pushes[0].data.requestId, 'req-42');
  assert.equal(h.errors.length, 0);
});
