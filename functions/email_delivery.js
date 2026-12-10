/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const crypto = require('node:crypto');
const logger = require('firebase-functions/logger');

const DEFAULT_APP_ORIGIN = 'https://horseandriderscompanion.com';
const DEFAULT_FROM_EMAIL = 'Horse & Rider\'s Companion <notifications@horseandriderscompanion.com>';
const DEFAULT_UNSUBSCRIBE_TTL_MS = 180 * 24 * 60 * 60 * 1000;

function readEnv(env, key, fallback = '') {
  const value = env && typeof env[key] === 'string' ? env[key].trim() : '';
  return value || fallback;
}

function getUnsubscribeSecret(env = process.env, explicitSecret = '') {
  const direct = typeof explicitSecret === 'string' ? explicitSecret.trim() : '';
  if (direct) return direct;
  const fromEnv = readEnv(env, 'NOTIFICATION_UNSUBSCRIBE_SECRET');
  if (fromEnv) return fromEnv;
  if (readEnv(env, 'FUNCTIONS_EMULATOR') === 'true' || readEnv(env, 'NODE_ENV') === 'test') {
    return 'local-dev-unsubscribe-secret-do-not-use-in-prod';
  }
  return '';
}

function encodeBase64Url(input) {
  return Buffer.from(input, 'utf8').toString('base64url');
}

function decodeBase64Url(input) {
  return Buffer.from(input, 'base64url').toString('utf8');
}

function signPayload(encodedPayload, secret) {
  return crypto
      .createHmac('sha256', secret)
      .update(encodedPayload)
      .digest('base64url');
}

// Mints a signed HMAC-SHA256 unsubscribe token scoped strictly to a
// notification category (and optionally a specific channel such as `email`)
// so a one-click link in email cannot alter unrelated categories or account
// emails.
function createUnsubscribeToken(
    {
      uid,
      scope = 'newResources',
      channel = null,
      version = null,
      ttlMs = DEFAULT_UNSUBSCRIBE_TTL_MS,
      nowFn = Date.now,
    },
    {secret = '', env = process.env} = {},
) {
  const trimmedUid = typeof uid === 'string' ? uid.trim() : '';
  if (!trimmedUid) {
    throw new Error('uid is required to create an unsubscribe token');
  }
  const signingKey = getUnsubscribeSecret(env, secret);
  if (!signingKey) {
    throw new Error('NOTIFICATION_UNSUBSCRIBE_SECRET is not configured');
  }
  const normalizedChannel =
    typeof channel === 'string' && channel.trim() ? channel.trim() : null;
  const payload = {
    uid: trimmedUid,
    scope,
    ...(normalizedChannel ? {channel: normalizedChannel} : {}),
    ...(typeof version === 'number' && Number.isInteger(version) ? {v: version} : {}),
    exp: nowFn() + ttlMs,
  };
  const encoded = encodeBase64Url(JSON.stringify(payload));
  const sig = signPayload(encoded, signingKey);
  return `${encoded}.${sig}`;
}

function verifyUnsubscribeToken(
    token,
    {
      secret = '',
      env = process.env,
      nowFn = Date.now,
      expectedScope = 'newResources',
      expectedChannel = null,
    } = {},
) {
  if (typeof token !== 'string' || !token.includes('.')) {
    return {valid: false, reason: 'malformed'};
  }
  const signingKey = getUnsubscribeSecret(env, secret);
  if (!signingKey) {
    return {valid: false, reason: 'unconfigured'};
  }
  const parts = token.trim().split('.');
  if (parts.length !== 2) {
    return {valid: false, reason: 'malformed'};
  }
  const [encoded, providedSig] = parts;
  if (!encoded || !providedSig) {
    return {valid: false, reason: 'malformed'};
  }
  const expectedSig = signPayload(encoded, signingKey);
  const providedBuf = Buffer.from(providedSig, 'utf8');
  const expectedBuf = Buffer.from(expectedSig, 'utf8');
  if (
    providedBuf.length !== expectedBuf.length ||
    !crypto.timingSafeEqual(providedBuf, expectedBuf)
  ) {
    return {valid: false, reason: 'invalid_signature'};
  }
  let parsed;
  try {
    parsed = JSON.parse(decodeBase64Url(encoded));
  } catch (_) {
    return {valid: false, reason: 'invalid_payload'};
  }
  if (!parsed || typeof parsed.uid !== 'string' || !parsed.uid.trim()) {
    return {valid: false, reason: 'invalid_uid'};
  }
  if (parsed.scope !== expectedScope) {
    return {valid: false, reason: 'invalid_scope'};
  }
  const parsedChannel =
    typeof parsed.channel === 'string' && parsed.channel.trim() ?
      parsed.channel.trim() :
      null;
  if (expectedChannel !== null && expectedChannel !== undefined) {
    if (parsedChannel !== expectedChannel) {
      return {valid: false, reason: 'invalid_channel'};
    }
  } else if (parsedChannel !== null) {
    // Reject channel-bound tokens on legacy endpoints that do not expect one.
    return {valid: false, reason: 'unexpected_channel'};
  }
  if (typeof parsed.exp !== 'number' || parsed.exp < nowFn()) {
    return {valid: false, reason: 'expired'};
  }
  return {
    valid: true,
    uid: parsed.uid.trim(),
    scope: parsed.scope,
    ...(parsedChannel ? {channel: parsedChannel} : {}),
    ...(typeof parsed.v === 'number' ? {version: parsed.v} : {}),
  };
}

function buildUnsubscribeUrl(
    token,
    {appOrigin = DEFAULT_APP_ORIGIN, path = '/notifications/unsubscribe'} = {},
) {
  const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  const normalizedPath = String(path || '/notifications/unsubscribe').startsWith('/') ?
    String(path || '/notifications/unsubscribe') :
    `/${path}`;
  return `${origin}${normalizedPath}?token=${encodeURIComponent(token)}`;
}

// Creates a real HTTPS email sender supporting Resend and SendGrid via Node 22
// built-in `fetch`, with an explicit `unconfigured` skip when `EMAIL_API_KEY`
// is missing (and clean injection hooks for automated tests).
function createEmailSender({
  provider,
  apiKey,
  fromEmail,
  replyTo,
  fetchFn = typeof fetch === 'function' ? fetch : null,
  env = process.env,
  log = logger,
} = {}) {
  const resolvedProvider = (
    provider || readEnv(env, 'EMAIL_PROVIDER', 'resend')
  ).toLowerCase();
  const resolvedKey = typeof apiKey === 'string' && apiKey.trim() ?
    apiKey.trim() :
    readEnv(env, 'EMAIL_API_KEY');
  const resolvedFrom = fromEmail || readEnv(env, 'EMAIL_FROM', DEFAULT_FROM_EMAIL);
  const resolvedReplyTo = replyTo || readEnv(env, 'EMAIL_REPLY_TO');

  return async function sendEmail(recipients, mail) {
    const toList = Array.from(
        new Set(
            (Array.isArray(recipients) ? recipients : [recipients])
                .map((e) => (typeof e === 'string' ? e.trim().toLowerCase() : ''))
                .filter(Boolean),
        ),
    );
    if (toList.length === 0) {
      return {sent: false, skipped: true, reason: 'no_recipients'};
    }
    if (!resolvedKey) {
      log?.warn?.('Email provider not configured; set EMAIL_API_KEY to enable live email delivery', {
        provider: resolvedProvider,
        recipientCount: toList.length,
        hasSubject: Boolean(mail?.subject),
      });
      return {sent: false, skipped: true, reason: 'unconfigured'};
    }
    if (typeof fetchFn !== 'function') {
      throw new Error('No fetch implementation available for email delivery');
    }

    const headers = {};
    if (mail?.unsubscribeUrl) {
      headers['List-Unsubscribe'] = `<${mail.unsubscribeUrl}>`;
      headers['List-Unsubscribe-Post'] = 'List-Unsubscribe=One-Click';
    }

    if (resolvedProvider === 'sendgrid') {
      const payload = {
        personalizations: [{to: toList.map((email) => ({email}))}],
        from: {email: extractBareEmail(resolvedFrom), name: extractDisplayName(resolvedFrom)},
        subject: String(mail?.subject || ''),
        content: [
          {type: 'text/plain', value: String(mail?.text || '')},
          ...(mail?.html ? [{type: 'text/html', value: String(mail.html)}] : []),
        ],
        ...(Object.keys(headers).length > 0 ? {headers} : {}),
        ...(resolvedReplyTo ? {reply_to: {email: extractBareEmail(resolvedReplyTo)}} : {}),
      };
      const resp = await fetchFn('https://api.sendgrid.com/v3/mail/send', {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${resolvedKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(payload),
      });
      if (!resp.ok) {
        const bodyText = typeof resp.text === 'function' ? await resp.text() : '';
        throw new Error(`SendGrid email send failed (${resp.status}): ${bodyText}`);
      }
      return {sent: true, provider: 'sendgrid', recipientCount: toList.length};
    }

    // Default: Resend HTTPS API
    const payload = {
      from: resolvedFrom,
      to: toList,
      subject: String(mail?.subject || ''),
      text: String(mail?.text || ''),
      ...(mail?.html ? {html: String(mail.html)} : {}),
      ...(Object.keys(headers).length > 0 ? {headers} : {}),
      ...(resolvedReplyTo ? {reply_to: resolvedReplyTo} : {}),
    };
    const idempotencyKey =
      typeof mail?.idempotencyKey === 'string' && mail.idempotencyKey.trim() ?
        mail.idempotencyKey.trim().slice(0, 256) :
        '';
    const resp = await fetchFn('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${resolvedKey}`,
        'Content-Type': 'application/json',
        ...(idempotencyKey ? {'Idempotency-Key': idempotencyKey} : {}),
      },
      body: JSON.stringify(payload),
    });
    if (!resp.ok) {
      const bodyText = typeof resp.text === 'function' ? await resp.text() : '';
      throw new Error(`Resend email send failed (${resp.status}): ${bodyText}`);
    }
    const result = typeof resp.json === 'function' ?
      await resp.json().catch(() => ({})) :
      {};
    return {
      sent: true,
      provider: 'resend',
      id: result?.id || null,
      recipientCount: toList.length,
    };
  };
}

function extractBareEmail(address) {
  const match = String(address || '').match(/<([^>]+)>/);
  return (match ? match[1] : String(address || '')).trim();
}

function extractDisplayName(address) {
  const match = String(address || '').match(/^([^<]+)<[^>]+>$/);
  return match ? match[1].trim().replace(/^"|"$/g, '') : undefined;
}

module.exports = {
  DEFAULT_APP_ORIGIN,
  DEFAULT_FROM_EMAIL,
  buildUnsubscribeUrl,
  createEmailSender,
  createUnsubscribeToken,
  verifyUnsubscribeToken,
};
