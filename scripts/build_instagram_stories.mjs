#!/usr/bin/env node
/**
 * QuiZapp Instagram Story / Reels "Coming Soon" Video Generator (TR + EN)
 * -----------------------------------------------------------------------
 * Renders 6 crisp 1080x1920 (9:16, 30 fps) H.264 + AAC fast-start MP4 videos
 * using headless Chrome WebCodecs (VideoEncoder + AudioEncoder) + OfflineAudioContext
 * + real QuiZapp artwork & sound effects:
 *
 *   Turkish (store/instagram/stories/):
 *     01-lansman-teaser-yakinda.mp4     (12s — Grand Launch Teaser)
 *     02-sahne-sorusu-yakinda.mp4       (13s — Interactive Dark Scene Trivia)
 *     03-canli-duello-yakinda.mp4       (12s — Live Rooms & Cinema Leagues)
 *
 *   English (store/instagram-en/stories/):
 *     01-launch-teaser-coming-soon.mp4  (12s — Grand Launch Teaser)
 *     02-scene-trivia-coming-soon.mp4   (13s — Interactive Dark Scene Trivia)
 *     03-live-duel-coming-soon.mp4      (12s — Live Rooms & Cinema Leagues)
 */

import fs from 'fs';
import path from 'path';
import http from 'http';
import { spawn } from 'child_process';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '..');

const CHROME_CANDIDATES = [
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
  'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
  path.join(process.env.LOCALAPPDATA || '', 'Google\\Chrome\\Application\\chrome.exe'),
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
];

function findBrowser() {
  for (const p of CHROME_CANDIDATES) {
    if (p && fs.existsSync(p)) return p;
  }
  throw new Error('Chrome/Edge not found.');
}

const TR_DIR = path.join(ROOT, 'store', 'instagram', 'stories');
const EN_DIR = path.join(ROOT, 'store', 'instagram-en', 'stories');
fs.mkdirSync(TR_DIR, { recursive: true });
fs.mkdirSync(EN_DIR, { recursive: true });

const ALL_JOBS = [
  { id: 'teaser', lang: 'tr', duration: 12, outPath: path.join(TR_DIR, '01-lansman-teaser-yakinda.mp4') },
  { id: 'quiz',   lang: 'tr', duration: 13, outPath: path.join(TR_DIR, '02-sahne-sorusu-yakinda.mp4') },
  { id: 'duel',   lang: 'tr', duration: 12, outPath: path.join(TR_DIR, '03-canli-duello-yakinda.mp4') },
  { id: 'teaser', lang: 'en', duration: 12, outPath: path.join(EN_DIR, '01-launch-teaser-coming-soon.mp4') },
  { id: 'quiz',   lang: 'en', duration: 13, outPath: path.join(EN_DIR, '02-scene-trivia-coming-soon.mp4') },
  { id: 'duel',   lang: 'en', duration: 12, outPath: path.join(EN_DIR, '03-live-duel-coming-soon.mp4') },
];
const filterArgs = process.argv.slice(2);
const JOBS = filterArgs.length ? ALL_JOBS.filter(j => filterArgs.includes(j.id) || filterArgs.includes(j.lang)) : ALL_JOBS;

const MIME = {
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.ttf': 'font/ttf',
  '.wav': 'audio/wav',
  '.js': 'application/javascript',
  '.html': 'text/html; charset=utf-8',
};

// Client-side renderer & fast-start ISO-BMFF MP4 muxer executed inside headless Chrome
const RENDERER_JS = fs.readFileSync(path.join(__dirname, 'instagram_story_renderer.js'), 'utf8');

async function main() {
  const browser = findBrowser();
  console.log(`Using browser: ${browser}`);

  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://127.0.0.1');

    if (url.pathname === '/') {
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end('<!doctype html><meta charset="utf-8"><script src="/renderer.js"></script>');
      return;
    }
    if (url.pathname === '/renderer.js') {
      res.writeHead(200, { 'Content-Type': 'application/javascript; charset=utf-8' });
      res.end(RENDERER_JS);
      return;
    }
    if (url.pathname === '/jobs') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(JOBS.map(({ id, lang, duration }) => ({ id, lang, duration }))));
      return;
    }
    if (url.pathname.startsWith('/asset/')) {
      const rel = url.pathname.slice('/asset/'.length);
      const abs = path.resolve(ROOT, rel);
      if (!abs.startsWith(ROOT) || !fs.existsSync(abs)) {
        res.writeHead(404); res.end('Not found'); return;
      }
      const ext = path.extname(abs).toLowerCase();
      res.writeHead(200, { 'Content-Type': MIME[ext] || 'application/octet-stream' });
      fs.createReadStream(abs).pipe(res);
      return;
    }
    if (url.pathname === '/log') {
      let body = '';
      req.on('data', c => body += c);
      req.on('end', () => { console.log(body); res.end('ok'); });
      return;
    }
    if (url.pathname === '/upload') {
      const idx = Number(url.searchParams.get('idx'));
      const job = JOBS[idx];
      const chunks = [];
      req.on('data', c => chunks.push(c));
      req.on('end', () => {
        const buf = Buffer.concat(chunks);
        fs.writeFileSync(job.outPath, buf);
        console.log(`  SAVED: ${path.relative(ROOT, job.outPath)} (${(buf.length / (1024 * 1024)).toFixed(2)} MB)`);
        res.end('ok');
      });
      return;
    }
    if (url.pathname === '/done') {
      res.end('bye');
      console.log('\nAll 6 Instagram Story videos rendered successfully!');
      server.close();
      if (chromeProc) try { chromeProc.kill(); } catch {}
      process.exit(0);
      return;
    }
    if (url.pathname === '/error') {
      let body = '';
      req.on('data', c => body += c);
      req.on('end', () => {
        console.error('RENDER ERROR:\n', body);
        res.end('err');
        server.close();
        if (chromeProc) try { chromeProc.kill(); } catch {}
        process.exit(1);
      });
      return;
    }
    res.writeHead(404); res.end('Not found');
  });

  let chromeProc = null;
  server.listen(0, '127.0.0.1', () => {
    const port = server.address().port;
    chromeProc = spawn(browser, [
      '--headless=new',
      '--no-sandbox',
      '--disable-gpu',
      '--autoplay-policy=no-user-gesture-required',
      `http://127.0.0.1:${port}/`,
    ], { stdio: 'ignore' });
    chromeProc.on('exit', (code) => {
      if (code && code !== 0) {
        console.error('Chrome exited unexpectedly with code', code);
      }
    });
  });
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
