/* eslint-disable require-jsdoc */
'use strict';

const {createHash} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');

const CHUNKS_SUBCOLLECTION = 'Chunks';
const DEFAULT_CHUNK_BYTE_LIMIT = 256 * 1024;

function sha256Hex(text) {
  return createHash('sha256').update(text, 'utf8').digest('hex');
}

function splitIntoChunks(serialized, chunkByteLimit = DEFAULT_CHUNK_BYTE_LIMIT) {
  const limit = Math.max(1024, chunkByteLimit);
  const chunks = [];
  let offset = 0;
  let index = 0;
  do {
    let end = Math.min(serialized.length, offset + limit);
    while (Buffer.byteLength(serialized.slice(offset, end), 'utf8') > limit) {
      end -= Math.max(1, Math.floor((end - offset) / 4));
    }
    // A Firestore string is UTF-8. Keep both halves of a surrogate pair in
    // the same document so neither half becomes a replacement character.
    const last = serialized.charCodeAt(end - 1);
    const next = serialized.charCodeAt(end);
    if (last >= 0xd800 && last <= 0xdbff && next >= 0xdc00 && next <= 0xdfff) {
      end -= 1;
    }
    const payload = serialized.slice(offset, end);
    chunks.push({
      id: String(index).padStart(4, '0'),
      index,
      payload,
      chunkChecksum: sha256Hex(payload),
      byteLength: Buffer.byteLength(payload, 'utf8'),
    });
    offset = end;
    index += 1;
  } while (offset < serialized.length);
  return chunks;
}

function joinVerifiedChunks(header, chunkDocs, label) {
  const ordered = [...chunkDocs].sort((a, b) => a.index - b.index);
  if (ordered.length !== header.chunkCount) {
    throw new HttpsError(
        'data-loss',
        `${label} is incomplete: expected ${header.chunkCount} chunks, found ${ordered.length}.`,
    );
  }
  const parts = [];
  for (const [index, chunk] of ordered.entries()) {
    if (chunk.index !== index) {
      throw new HttpsError('data-loss', `${label} chunk index mismatch at position ${index}.`);
    }
    if (typeof chunk.payload !== 'string' || sha256Hex(chunk.payload) !== chunk.chunkChecksum) {
      throw new HttpsError('data-loss', `${label} chunk ${index} failed checksum verification.`);
    }
    parts.push(chunk.payload);
  }
  const serialized = parts.join('');
  if (sha256Hex(serialized) !== header.checksum) {
    throw new HttpsError('data-loss', `${label} failed snapshot integrity checksum verification.`);
  }
  return serialized;
}

module.exports = {
  CHUNKS_SUBCOLLECTION,
  DEFAULT_CHUNK_BYTE_LIMIT,
  joinVerifiedChunks,
  sha256Hex,
  splitIntoChunks,
};
