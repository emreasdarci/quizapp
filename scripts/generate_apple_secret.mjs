#!/usr/bin/env node
/**
 * Generates an Apple Sign-In ES256 Client Secret JWT (valid 180 days)
 * locally from an Apple Developer .p8 private key for Supabase Auth.
 *
 * Usage:
 *   node scripts/generate_apple_secret.mjs --team TEAM_ID --key KEY_ID --client blog.quizapp.app.signin --p8 "C:\Users\...\Downloads\AuthKey_XXXX.p8"
 */

import crypto from 'crypto';
import fs from 'fs';

const args = process.argv.slice(2);
function getArg(name, fallback = '') {
  const idx = args.indexOf(`--${name}`);
  return idx >= 0 && args[idx + 1] ? args[idx + 1] : fallback;
}

const teamId = getArg('team');
const keyId = getArg('key');
const clientId = getArg('client', 'blog.quizapp.app.signin');
const p8Path = getArg('p8');
const days = Number(getArg('days', '180'));

if (!teamId || !keyId || !p8Path) {
  console.error('Usage: node scripts/generate_apple_secret.mjs --team <TEAM_ID> --key <KEY_ID> --p8 <PATH_TO_P8> [--client blog.quizapp.app.signin]');
  process.exit(1);
}

const pem = fs.readFileSync(p8Path, 'utf8');
const b64url = (buf) => Buffer.from(buf).toString('base64url');

const now = Math.floor(Date.now() / 1000);
const header = { alg: 'ES256', kid: keyId };
const payload = {
  iss: teamId,
  iat: now,
  exp: now + Math.min(days, 180) * 86400,
  aud: 'https://appleid.apple.com',
  sub: clientId,
};

const signingInput = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(payload))}`;
const sig = crypto.sign('sha256', Buffer.from(signingInput), {
  key: pem,
  dsaEncoding: 'ieee-p1363',
});

const jwt = `${signingInput}.${b64url(sig)}`;
console.log(jwt);
