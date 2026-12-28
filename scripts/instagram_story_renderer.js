// =========================================================================
// 1. MINIMAL FAST-START ISO-BMFF MP4 MUXER (H.264 avcC + AAC mp4a)
// =========================================================================
class Mp4Muxer {
  constructor(width, height, fps, sampleRate, channels) {
    this.width = width;
    this.height = height;
    this.fps = fps;
    this.videoTimescale = 90000;
    this.videoDelta = Math.round(this.videoTimescale / fps);
    this.audioTimescale = sampleRate;
    this.channels = channels;
    this.videoSamples = []; // { data: Uint8Array, isKey: bool }
    this.audioSamples = []; // { data: Uint8Array }
    this.avcC = null;
    this.audioSpecificConfig = new Uint8Array([0x11, 0x90]); // 48kHz stereo AAC-LC default
  }

  addVideoSample(data, isKey, description) {
    if (description && !this.avcC) {
      this.avcC = new Uint8Array(description);
    }
    this.videoSamples.push({ data: new Uint8Array(data), isKey });
  }

  addAudioSample(data, description) {
    if (description) {
      this.audioSpecificConfig = new Uint8Array(description);
    }
    this.audioSamples.push({ data: new Uint8Array(data) });
  }

  static concat(arrays) {
    let total = 0;
    for (const a of arrays) total += a.byteLength;
    const out = new Uint8Array(total);
    let off = 0;
    for (const a of arrays) {
      out.set(a, off);
      off += a.byteLength;
    }
    return out;
  }

  static u32(v) {
    const b = new Uint8Array(4);
    new DataView(b.buffer).setUint32(0, v >>> 0, false);
    return b;
  }

  static u16(v) {
    const b = new Uint8Array(2);
    new DataView(b.buffer).setUint16(0, v & 0xffff, false);
    return b;
  }

  static str(s) {
    const b = new Uint8Array(s.length);
    for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i);
    return b;
  }

  static box(type, ...parts) {
    const payload = Mp4Muxer.concat(parts);
    return Mp4Muxer.concat([Mp4Muxer.u32(8 + payload.byteLength), Mp4Muxer.str(type), payload]);
  }

  static fullBox(type, version, flags, ...parts) {
    const vf = new Uint8Array([version & 0xff, (flags >> 16) & 0xff, (flags >> 8) & 0xff, flags & 0xff]);
    return Mp4Muxer.box(type, vf, ...parts);
  }

  buildEsds() {
    const asc = this.audioSpecificConfig;
    const decSpecInfo = Mp4Muxer.concat([new Uint8Array([0x05, asc.length]), asc]);
    const decCfgPayload = Mp4Muxer.concat([
      new Uint8Array([
        0x40,       // objectTypeIndication: MPEG-4 Audio (AAC)
        0x15,       // streamType: AudioStream (5 << 2) | 1
        0x00, 0x00, 0x00, // bufferSizeDB
      ]),
      Mp4Muxer.u32(192000), // maxBitrate
      Mp4Muxer.u32(160000), // avgBitrate
      decSpecInfo,
    ]);
    const decCfg = Mp4Muxer.concat([new Uint8Array([0x04, decCfgPayload.length]), decCfgPayload]);
    const slCfg = new Uint8Array([0x06, 0x01, 0x02]);
    const esPayload = Mp4Muxer.concat([new Uint8Array([0x00, 0x02, 0x00]), decCfg, slCfg]);
    const esDesc = Mp4Muxer.concat([new Uint8Array([0x03, esPayload.length]), esPayload]);
    return Mp4Muxer.fullBox('esds', 0, 0, esDesc);
  }

  buildMoov(videoOffsets, audioOffsets) {
    const movieTimescale = 1000;
    const vDurTs = this.videoSamples.length * this.videoDelta;
    const vDurMs = Math.round((vDurTs / this.videoTimescale) * movieTimescale);
    const aDurTs = this.audioSamples.length * 1024;
    const aDurMs = Math.round((aDurTs / this.audioTimescale) * movieTimescale);
    const movieDur = Math.max(vDurMs, aDurMs);

    const unityMatrix = new Uint8Array([
      0,1,0,0, 0,0,0,0, 0,0,0,0,
      0,0,0,0, 0,1,0,0, 0,0,0,0,
      0,0,0,0, 0,0,0,0, 0x40,0,0,0
    ]);

    const mvhd = Mp4Muxer.fullBox('mvhd', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.u32(0),
      Mp4Muxer.u32(movieTimescale), Mp4Muxer.u32(movieDur),
      Mp4Muxer.u32(0x00010000), // rate 1.0
      Mp4Muxer.u16(0x0100),     // volume 1.0
      new Uint8Array(10),
      unityMatrix,
      new Uint8Array(24),
      Mp4Muxer.u32(3)           // next track ID
    );

    // ---- VIDEO TRACK ----
    const vTkhd = Mp4Muxer.fullBox('tkhd', 0, 3,
      Mp4Muxer.u32(0), Mp4Muxer.u32(0),
      Mp4Muxer.u32(1), Mp4Muxer.u32(0), Mp4Muxer.u32(vDurMs),
      new Uint8Array(8),
      Mp4Muxer.u16(0), Mp4Muxer.u16(0), Mp4Muxer.u16(0), Mp4Muxer.u16(0),
      unityMatrix,
      Mp4Muxer.u32(this.width << 16), Mp4Muxer.u32(this.height << 16)
    );
    const vMdhd = Mp4Muxer.fullBox('mdhd', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.u32(0),
      Mp4Muxer.u32(this.videoTimescale), Mp4Muxer.u32(vDurTs),
      Mp4Muxer.u16(0x55c4), Mp4Muxer.u16(0)
    );
    const vHdlr = Mp4Muxer.fullBox('hdlr', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.str('vide'), new Uint8Array(12), Mp4Muxer.str('VideoHandler\0')
    );
    const vmhd = Mp4Muxer.fullBox('vmhd', 0, 1, new Uint8Array(8));
    const dref = Mp4Muxer.fullBox('dref', 0, 0, Mp4Muxer.u32(1), Mp4Muxer.fullBox('url ', 0, 1));
    const dinf = Mp4Muxer.box('dinf', dref);

    const avcCBox = Mp4Muxer.box('avcC', this.avcC);
    const avc1 = Mp4Muxer.box('avc1',
      new Uint8Array(6), Mp4Muxer.u16(1),
      new Uint8Array(16),
      Mp4Muxer.u16(this.width), Mp4Muxer.u16(this.height),
      Mp4Muxer.u32(0x00480000), Mp4Muxer.u32(0x00480000),
      Mp4Muxer.u32(0), Mp4Muxer.u16(1),
      new Uint8Array(32),
      Mp4Muxer.u16(0x0018), Mp4Muxer.u16(0xffff),
      avcCBox
    );
    const vStsd = Mp4Muxer.fullBox('stsd', 0, 0, Mp4Muxer.u32(1), avc1);
    const vStts = Mp4Muxer.fullBox('stts', 0, 0,
      Mp4Muxer.u32(1), Mp4Muxer.u32(this.videoSamples.length), Mp4Muxer.u32(this.videoDelta)
    );
    const keyNums = [];
    for (let i = 0; i < this.videoSamples.length; i++) {
      if (this.videoSamples[i].isKey) keyNums.push(Mp4Muxer.u32(i + 1));
    }
    const vStss = Mp4Muxer.fullBox('stss', 0, 0, Mp4Muxer.u32(keyNums.length), ...keyNums);
    const vStsc = Mp4Muxer.fullBox('stsc', 0, 0,
      Mp4Muxer.u32(1), Mp4Muxer.u32(1), Mp4Muxer.u32(1), Mp4Muxer.u32(1)
    );
    const vSizes = this.videoSamples.map(s => Mp4Muxer.u32(s.data.byteLength));
    const vStsz = Mp4Muxer.fullBox('stsz', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.u32(this.videoSamples.length), ...vSizes
    );
    const vStco = Mp4Muxer.fullBox('stco', 0, 0,
      Mp4Muxer.u32(videoOffsets.length), ...videoOffsets.map(o => Mp4Muxer.u32(o))
    );
    const vStbl = Mp4Muxer.box('stbl', vStsd, vStts, vStss, vStsc, vStsz, vStco);
    const vMinf = Mp4Muxer.box('minf', vmhd, dinf, vStbl);
    const vMdia = Mp4Muxer.box('mdia', vMdhd, vHdlr, vMinf);
    const vTrak = Mp4Muxer.box('trak', vTkhd, vMdia);

    // ---- AUDIO TRACK ----
    const aTkhd = Mp4Muxer.fullBox('tkhd', 0, 3,
      Mp4Muxer.u32(0), Mp4Muxer.u32(0),
      Mp4Muxer.u32(2), Mp4Muxer.u32(0), Mp4Muxer.u32(aDurMs),
      new Uint8Array(8),
      Mp4Muxer.u16(0), Mp4Muxer.u16(0), Mp4Muxer.u16(0x0100), Mp4Muxer.u16(0),
      unityMatrix,
      Mp4Muxer.u32(0), Mp4Muxer.u32(0)
    );
    const aMdhd = Mp4Muxer.fullBox('mdhd', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.u32(0),
      Mp4Muxer.u32(this.audioTimescale), Mp4Muxer.u32(aDurTs),
      Mp4Muxer.u16(0x55c4), Mp4Muxer.u16(0)
    );
    const aHdlr = Mp4Muxer.fullBox('hdlr', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.str('soun'), new Uint8Array(12), Mp4Muxer.str('SoundHandler\0')
    );
    const smhd = Mp4Muxer.fullBox('smhd', 0, 0, new Uint8Array(4));
    const mp4a = Mp4Muxer.box('mp4a',
      new Uint8Array(6), Mp4Muxer.u16(1),
      new Uint8Array(8),
      Mp4Muxer.u16(this.channels), Mp4Muxer.u16(16),
      Mp4Muxer.u16(0), Mp4Muxer.u16(0),
      Mp4Muxer.u32(this.audioTimescale << 16),
      this.buildEsds()
    );
    const aStsd = Mp4Muxer.fullBox('stsd', 0, 0, Mp4Muxer.u32(1), mp4a);
    const aStts = Mp4Muxer.fullBox('stts', 0, 0,
      Mp4Muxer.u32(1), Mp4Muxer.u32(this.audioSamples.length), Mp4Muxer.u32(1024)
    );
    const aStsc = Mp4Muxer.fullBox('stsc', 0, 0,
      Mp4Muxer.u32(1), Mp4Muxer.u32(1), Mp4Muxer.u32(1), Mp4Muxer.u32(1)
    );
    const aSizes = this.audioSamples.map(s => Mp4Muxer.u32(s.data.byteLength));
    const aStsz = Mp4Muxer.fullBox('stsz', 0, 0,
      Mp4Muxer.u32(0), Mp4Muxer.u32(this.audioSamples.length), ...aSizes
    );
    const aStco = Mp4Muxer.fullBox('stco', 0, 0,
      Mp4Muxer.u32(audioOffsets.length), ...audioOffsets.map(o => Mp4Muxer.u32(o))
    );
    const aStbl = Mp4Muxer.box('stbl', aStsd, aStts, aStsc, aStsz, aStco);
    const aMinf = Mp4Muxer.box('minf', smhd, dinf, aStbl);
    const aMdia = Mp4Muxer.box('mdia', aMdhd, aHdlr, aMinf);
    const aTrak = Mp4Muxer.box('trak', aTkhd, aMdia);

    return Mp4Muxer.box('moov', mvhd, vTrak, aTrak);
  }

  finalize() {
    const ftyp = Mp4Muxer.box('ftyp',
      Mp4Muxer.str('isom'), Mp4Muxer.u32(0x200),
      Mp4Muxer.str('isom'), Mp4Muxer.str('iso2'), Mp4Muxer.str('avc1'), Mp4Muxer.str('mp41')
    );

    const zeroV = new Array(this.videoSamples.length).fill(0);
    const zeroA = new Array(this.audioSamples.length).fill(0);
    const dummyMoov = this.buildMoov(zeroV, zeroA);
    const mdatDataStart = ftyp.byteLength + dummyMoov.byteLength + 8;

    const videoOffsets = [];
    const audioOffsets = [];
    const chunks = [];
    let cursor = mdatDataStart;
    for (const s of this.videoSamples) {
      videoOffsets.push(cursor);
      chunks.push(s.data);
      cursor += s.data.byteLength;
    }
    for (const s of this.audioSamples) {
      audioOffsets.push(cursor);
      chunks.push(s.data);
      cursor += s.data.byteLength;
    }

    const moov = this.buildMoov(videoOffsets, audioOffsets);
    const mdat = Mp4Muxer.box('mdat', ...chunks);
    return Mp4Muxer.concat([ftyp, moov, mdat]);
  }
}

// =========================================================================
// 2. EASING & CANVAS DRAWING HELPERS
// =========================================================================
const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const prog = (t, t0, t1) => clamp((t - t0) / (t1 - t0), 0, 1);
const easeOutCubic = x => 1 - Math.pow(1 - x, 3);
const easeOutQuart = x => 1 - Math.pow(1 - x, 4);
const easeInOutCubic = x => x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
const easeOutBack = x => {
  const c1 = 1.70158, c3 = c1 + 1;
  return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2);
};
const lerp = (a, b, x) => a + (b - a) * x;

function roundRectPath(ctx, x, y, w, h, r) {
  r = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function drawCoverImage(ctx, img, x, y, w, h, r = 0) {
  ctx.save();
  if (r > 0) {
    roundRectPath(ctx, x, y, w, h, r);
    ctx.clip();
  }
  const ir = img.width / img.height;
  const br = w / h;
  let dw = w, dh = h, dx = x, dy = y;
  if (ir > br) {
    dh = h; dw = h * ir; dx = x - (dw - w) / 2;
  } else {
    dw = w; dh = w / ir; dy = y - (dh - h) / 2;
  }
  ctx.drawImage(img, dx, dy, dw, dh);
  ctx.restore();
}

function wrapText(ctx, text, maxW) {
  const words = text.split(' ');
  const lines = [];
  let cur = '';
  for (const w of words) {
    const test = cur ? cur + ' ' + w : w;
    if (ctx.measureText(test).width > maxW && cur) {
      lines.push(cur);
      cur = w;
    } else {
      cur = test;
    }
  }
  if (cur) lines.push(cur);
  return lines;
}

function drawGlassCard(ctx, x, y, w, h, r = 28, borderCol = 'rgba(183,167,255,0.28)', fillTop = 'rgba(34,30,66,0.88)', fillBot = 'rgba(18,16,36,0.92)') {
  ctx.save();
  roundRectPath(ctx, x, y, w, h, r);
  const g = ctx.createLinearGradient(x, y, x, y + h);
  g.addColorStop(0, fillTop);
  g.addColorStop(1, fillBot);
  ctx.fillStyle = g;
  ctx.shadowColor = 'rgba(0,0,0,0.52)';
  ctx.shadowBlur = 38;
  ctx.shadowOffsetY = 16;
  ctx.fill();
  ctx.shadowColor = 'transparent';
  ctx.lineWidth = 2;
  ctx.strokeStyle = borderCol;
  ctx.stroke();
  ctx.restore();
}

function drawPill(ctx, cx, cy, text, opts = {}) {
  const {
    font = '800 26px "DM Sans"',
    bg = 'rgba(255,202,98,0.14)',
    border = 'rgba(255,202,98,0.45)',
    color = '#ffca62',
    padX = 32,
    height = 58,
  } = opts;
  ctx.save();
  ctx.font = font;
  const tw = ctx.measureText(text).width;
  const w = tw + padX * 2;
  roundRectPath(ctx, cx - w / 2, cy - height / 2, w, height, height / 2);
  ctx.fillStyle = bg;
  ctx.fill();
  ctx.lineWidth = 2;
  ctx.strokeStyle = border;
  ctx.stroke();
  ctx.fillStyle = color;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, cx, cy + 1);
  ctx.restore();
}

// Crisp ambient cinema backdrop shared by all stories
function drawCinemaBackdrop(ctx, t, accentHue = 0) {
  const W = 1080, H = 1920;
  const bg = ctx.createLinearGradient(0, 0, 0, H);
  bg.addColorStop(0, '#090814');
  bg.addColorStop(0.42, '#141030');
  bg.addColorStop(1, '#080712');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, W, H);

  // Rotating / breathing ambient spotlight orbs
  const orb1X = 540 + Math.sin(t * 0.7) * 180;
  const orb1Y = 520 + Math.cos(t * 0.5) * 110;
  const g1 = ctx.createRadialGradient(orb1X, orb1Y, 0, orb1X, orb1Y, 640);
  g1.addColorStop(0, accentHue === 1 ? 'rgba(34,197,155,0.26)' : 'rgba(115,76,245,0.36)');
  g1.addColorStop(1, 'rgba(115,76,245,0)');
  ctx.fillStyle = g1;
  ctx.fillRect(0, 0, W, H);

  const orb2X = 540 - Math.sin(t * 0.55) * 240;
  const orb2Y = 1400 + Math.cos(t * 0.65) * 130;
  const g2 = ctx.createRadialGradient(orb2X, orb2Y, 0, orb2X, orb2Y, 580);
  g2.addColorStop(0, 'rgba(255,202,98,0.18)');
  g2.addColorStop(1, 'rgba(255,202,98,0)');
  ctx.fillStyle = g2;
  ctx.fillRect(0, 0, W, H);

  // Subtle top cinema projector beam
  ctx.save();
  const beam = ctx.createLinearGradient(540, 0, 540, 1080);
  beam.addColorStop(0, 'rgba(255,202,98,0.14)');
  beam.addColorStop(0.5, 'rgba(130,96,255,0.06)');
  beam.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = beam;
  ctx.beginPath();
  ctx.moveTo(410, 0);
  ctx.lineTo(670, 0);
  ctx.lineTo(1060, 1180);
  ctx.lineTo(20, 1180);
  ctx.closePath();
  ctx.fill();
  ctx.restore();

  // Subtle animated cinema filmstrip perforations on left & right margins
  const scroll = (t * 68) % 72;
  ctx.fillStyle = 'rgba(255,255,255,0.055)';
  for (let y = -72 + scroll; y < H + 72; y += 72) {
    roundRectPath(ctx, 16, y, 16, 26, 4);
    ctx.fill();
    roundRectPath(ctx, W - 32, y, 16, 26, 4);
    ctx.fill();
  }

  // Drifting golden cinema dust particles
  for (let i = 0; i < 28; i++) {
    const seed = i * 97.3;
    const px = ((seed * 31.7 + Math.sin(t * 0.6 + i) * 38) % (W - 100)) + 50;
    const py = H - (((seed * 53.1 + t * (34 + (i % 5) * 14)) % (H + 80)) - 40);
    const r = 2 + (i % 4) * 1.3;
    const a = 0.16 + 0.25 * (0.5 + 0.5 * Math.sin(t * 2.5 + i * 1.7));
    ctx.fillStyle = i % 3 === 0 ? `rgba(255,202,98,${a})` : `rgba(196,181,253,${a * 0.85})`;
    ctx.beginPath();
    ctx.arc(px, py, r, 0, Math.PI * 2);
    ctx.fill();
  }
}

function drawGooglePlayIcon(ctx, cx, cy, s) {
  ctx.save();
  ctx.translate(cx - s / 2, cy - s / 2);
  const k = s / 24;
  ctx.scale(k, k);
  ctx.fillStyle = '#38bdf8';
  ctx.beginPath();
  ctx.moveTo(4.2, 2.6); ctx.lineTo(4.2, 21.4); ctx.lineTo(12.8, 12.8); ctx.closePath(); ctx.fill();
  ctx.fillStyle = '#34d399';
  ctx.beginPath();
  ctx.moveTo(4.2, 2.6); ctx.lineTo(15.7, 10.1); ctx.lineTo(12.8, 12.8); ctx.closePath(); ctx.fill();
  ctx.fillStyle = '#f43f5e';
  ctx.beginPath();
  ctx.moveTo(4.2, 21.4); ctx.lineTo(15.7, 15.7); ctx.lineTo(12.8, 12.8); ctx.closePath(); ctx.fill();
  ctx.fillStyle = '#ffca62';
  ctx.beginPath();
  ctx.moveTo(15.7, 10.1); ctx.lineTo(19.6, 12.0); ctx.lineTo(19.6, 13.7); ctx.lineTo(15.7, 15.7); ctx.lineTo(12.8, 12.8); ctx.closePath(); ctx.fill();
  ctx.restore();
}

function drawAppleIcon(ctx, cx, cy, s) {
  ctx.save();
  ctx.translate(cx - s / 2, cy - s / 2);
  ctx.scale(s / 24, s / 24);
  ctx.fillStyle = '#ffffff';
  const p = new Path2D('M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.97 6.33c.64-.78 1.08-1.86.96-2.94-.93.04-2.06.62-2.72 1.4-.58.68-1.1 1.78-.96 2.84 1.04.08 2.08-.52 2.72-1.3z');
  ctx.fill(p);
  ctx.restore();
}

// Reusable Dual-Platform Coming Soon Finale Scene (used at the end of each Story)
function drawComingSoonFinale(ctx, assets, lang, tLocal, ctaText, subHook) {
  const W = 1080;
  const isEn = lang === 'en';

  const pLogo = easeOutBack(prog(tLocal, 0.0, 0.55));
  const pTitle = easeOutQuart(prog(tLocal, 0.25, 0.80));
  const pBadges = easeOutBack(prog(tLocal, 0.55, 1.10));
  const pFoot = easeOutCubic(prog(tLocal, 0.85, 1.35));

  // Pulsing halo behind logo
  ctx.save();
  const pulse = 1 + 0.06 * Math.sin(tLocal * 5.2);
  const h = ctx.createRadialGradient(540, 520, 40, 540, 520, 340 * pulse);
  h.addColorStop(0, 'rgba(115,76,245,0.55)');
  h.addColorStop(0.55, 'rgba(255,202,98,0.18)');
  h.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = h;
  ctx.fillRect(100, 140, 880, 760);
  ctx.restore();

  // Logo + Brand
  ctx.save();
  ctx.translate(540, 460);
  ctx.scale(pLogo, pLogo);
  ctx.globalAlpha = clamp(pLogo * 1.4);
  ctx.shadowColor = 'rgba(103,67,223,0.75)';
  ctx.shadowBlur = 50;
  drawCoverImage(ctx, assets.logo, -110, -110, 220, 220, 54);
  ctx.shadowColor = 'transparent';
  ctx.fillStyle = '#ffffff';
  ctx.font = '900 66px "DM Sans"';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'top';
  ctx.fillText('QuiZapp', 0, 132);
  ctx.restore();

  // Huge COMING SOON / ÇOK YAKINDA
  ctx.save();
  ctx.globalAlpha = pTitle;
  const ty = lerp(820, 735, pTitle);
  drawPill(ctx, 540, ty - 18, isEn ? '✦ ANDROID & iOS · FREE TO PLAY ✦' : '✦ ANDROID & iOS · ÜCRETSİZ ✦', {
    font: '800 24px "DM Sans"',
    height: 52,
    padX: 30,
  });

  const goldG = ctx.createLinearGradient(200, ty + 40, 880, ty + 230);
  goldG.addColorStop(0, '#fff7db');
  goldG.addColorStop(0.5, '#ffca62');
  goldG.addColorStop(1, '#f09c20');

  ctx.font = '700 162px "Barlow Condensed"';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'top';
  ctx.fillStyle = goldG;
  ctx.shadowColor = 'rgba(255,202,98,0.34)';
  ctx.shadowBlur = 32;
  ctx.fillText(isEn ? 'COMING SOON' : 'ÇOK YAKINDA', 540, ty + 32, 920);
  ctx.shadowColor = 'transparent';

  ctx.fillStyle = '#d6d3ec';
  ctx.font = '600 34px "DM Sans"';
  const lines = wrapText(ctx, subHook, 860);
  lines.forEach((ln, idx) => ctx.fillText(ln, 540, ty + 216 + idx * 46));
  ctx.restore();

  // Dual Store Badges (Google Play + App Store)
  ctx.save();
  const by = 1135;
  ctx.globalAlpha = clamp(pBadges * 1.3);
  const bw = 428, bh = 136, gap = 28;
  const x1 = (W - (bw * 2 + gap)) / 2;
  const x2 = x1 + bw + gap;

  // Badge 1: Google Play
  ctx.save();
  ctx.translate(x1 + bw / 2, by + bh / 2);
  ctx.scale(lerp(0.84, 1, pBadges), lerp(0.84, 1, pBadges));
  drawGlassCard(ctx, -bw / 2, -bh / 2, bw, bh, 30, 'rgba(255,202,98,0.55)', 'rgba(42,36,80,0.94)', 'rgba(20,17,40,0.96)');
  drawGooglePlayIcon(ctx, -bw / 2 + 64, 0, 56);
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = '#ffca62';
  ctx.font = '800 21px "DM Sans"';
  ctx.fillText(isEn ? 'SOON ON' : 'YAKINDA', -bw / 2 + 114, -22);
  ctx.fillStyle = '#ffffff';
  ctx.font = '900 40px "DM Sans"';
  ctx.fillText('Google Play', -bw / 2 + 114, 18);
  ctx.restore();

  // Badge 2: App Store
  ctx.save();
  ctx.translate(x2 + bw / 2, by + bh / 2);
  ctx.scale(lerp(0.84, 1, pBadges), lerp(0.84, 1, pBadges));
  drawGlassCard(ctx, -bw / 2, -bh / 2, bw, bh, 30, 'rgba(167,139,250,0.55)', 'rgba(42,36,80,0.94)', 'rgba(20,17,40,0.96)');
  drawAppleIcon(ctx, -bw / 2 + 64, -2, 54);
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = '#ffca62';
  ctx.font = '800 21px "DM Sans"';
  ctx.fillText(isEn ? 'SOON ON' : 'YAKINDA', -bw / 2 + 114, -22);
  ctx.fillStyle = '#ffffff';
  ctx.font = '900 40px "DM Sans"';
  ctx.fillText('App Store', -bw / 2 + 114, 18);
  ctx.restore();
  ctx.restore();

  // Bottom Safe-Zone CTA Pill + Website (above y=1650 Instagram Story safe margin!)
  ctx.save();
  ctx.globalAlpha = pFoot;
  const ctaY = lerp(1465, 1425, pFoot);
  const pulseBtn = 1 + 0.025 * Math.sin(tLocal * 6.5);
  ctx.translate(540, ctaY);
  ctx.scale(pulseBtn, pulseBtn);
  const cw = 720, ch = 96;
  roundRectPath(ctx, -cw / 2, -ch / 2, cw, ch, 48);
  const cg = ctx.createLinearGradient(-cw / 2, 0, cw / 2, 0);
  cg.addColorStop(0, '#ffca62');
  cg.addColorStop(1, '#f09c20');
  ctx.fillStyle = cg;
  ctx.shadowColor = 'rgba(255,202,98,0.42)';
  ctx.shadowBlur = 34;
  ctx.fill();
  ctx.shadowColor = 'transparent';
  ctx.fillStyle = '#130f26';
  ctx.font = '900 34px "DM Sans"';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(ctaText, 0, 2);

  // Shimmering white diagonal light sweep across button
  const sweep = ((tLocal * 1.1) % 1.8) - 0.3;
  if (sweep > 0 && sweep < 1) {
    ctx.save();
    roundRectPath(ctx, -cw / 2, -ch / 2, cw, ch, 48);
    ctx.clip();
    const sx = lerp(-cw / 2 - 120, cw / 2 + 120, sweep);
    const sg = ctx.createLinearGradient(sx - 60, 0, sx + 60, 0);
    sg.addColorStop(0, 'rgba(255,255,255,0)');
    sg.addColorStop(0.5, 'rgba(255,255,255,0.48)');
    sg.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = sg;
    ctx.fillRect(sx - 60, -ch / 2, 120, ch);
    ctx.restore();
  }
  ctx.restore();

  ctx.save();
  ctx.globalAlpha = pFoot;
  ctx.fillStyle = '#c4c1de';
  ctx.font = '700 32px "DM Sans"';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('quizapp.blog', 540, 1545);
  ctx.restore();
}

// =========================================================================
// 3. STORY #1: GRAND LAUNCH TEASER (12s)
// =========================================================================
function renderStoryTeaser(ctx, assets, lang, t) {
  const isEn = lang === 'en';
  drawCinemaBackdrop(ctx, t, 0);

  // Scene A (0.0 - 2.6s): Cinematic Logo & Hook Reveal
  if (t < 2.9) {
    const enter = easeOutBack(prog(t, 0.05, 0.75));
    const exit = 1 - easeInOutCubic(prog(t, 2.3, 2.85));
    ctx.save();
    ctx.globalAlpha = clamp(enter * 1.4) * exit;

    // Animated cinema aperture ring behind logo
    ctx.save();
    ctx.translate(540, 680);
    ctx.rotate(t * 0.55);
    ctx.strokeStyle = 'rgba(255,202,98,0.28)';
    ctx.lineWidth = 3;
    ctx.setLineDash([18, 14]);
    ctx.beginPath(); ctx.arc(0, 0, 230 * enter, 0, Math.PI * 2); ctx.stroke();
    ctx.strokeStyle = 'rgba(167,139,250,0.34)';
    ctx.setLineDash([8, 12]);
    ctx.beginPath(); ctx.arc(0, 0, 290 * enter, 0, Math.PI * 2); ctx.stroke();
    ctx.restore();

    ctx.save();
    ctx.translate(540, 680);
    ctx.scale(enter, enter);
    ctx.shadowColor = 'rgba(103,67,223,0.75)';
    ctx.shadowBlur = 55;
    drawCoverImage(ctx, assets.logo, -128, -128, 256, 256, 62);
    ctx.restore();

    const pText = easeOutQuart(prog(t, 0.45, 1.1));
    ctx.save();
    ctx.globalAlpha = pText * exit;
    drawPill(ctx, 540, 965, isEn ? '✦ NEW TRIVIA ARENA ✦' : '✦ YENİ BİLGİ YARIŞMASI ARENASI ✦', {
      font: '800 26px "DM Sans"', height: 56, padX: 32,
    });

    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    ctx.font = '700 148px "Barlow Condensed"';
    ctx.fillStyle = '#ffffff';
    ctx.fillText(isEn ? 'REMEMBER' : 'SAHNEYİ', 540, lerp(1070, 1020, pText), 920);

    const g = ctx.createLinearGradient(200, 1180, 880, 1340);
    g.addColorStop(0, '#fff5d6'); g.addColorStop(0.55, '#ffca62'); g.addColorStop(1, '#f09c20');
    ctx.fillStyle = g;
    ctx.fillText(isEn ? 'THE SCENE?' : 'HATIRLADIN MI?', 540, lerp(1240, 1168, pText), 920);

    ctx.fillStyle = '#cbc8e4';
    ctx.font = '600 34px "DM Sans"';
    ctx.fillText(isEn ? 'Movies · TV Series · Anime · Cartoons' : 'Dizi · Film · Anime · Çizgi Film', 540, 1370);
    ctx.restore();
    ctx.restore();
  }

  // Scene B (2.4 - 5.6s): Scrolling Cover Art Wall + Animated 476+ & 28,500+ Counters
  if (t >= 2.35 && t < 5.75) {
    const tS = t - 2.35;
    const enter = easeOutQuart(prog(tS, 0.0, 0.55));
    const exit = 1 - easeInOutCubic(prog(tS, 2.8, 3.35));
    ctx.save();
    ctx.globalAlpha = enter * exit;

    const covers = isEn
      ? [assets.cov_bb, assets.cov_int, assets.cov_dk, assets.cov_aot, assets.cov_inc, assets.cov_mat, assets.cov_dark, assets.cov_sha]
      : [assets.cov_bb, assets.cov_lm, assets.cov_hab, assets.cov_aot, assets.cov_dark, assets.cov_pr, assets.cov_int, assets.cov_dk];

    // 2 smooth counter-scrolling horizontal cover strips in upper-middle area
    const cw = 340, ch = 220, gap = 24;
    for (let row = 0; row < 2; row++) {
      const dir = row === 0 ? -1 : 1;
      const offset = (tS * 115 * dir) % (cw + gap);
      const y = 310 + row * (ch + 24);
      for (let i = -1; i < 5; i++) {
        const idx = ((i + row * 4) % covers.length + covers.length) % covers.length;
        const x = i * (cw + gap) + offset;
        ctx.save();
        drawCoverImage(ctx, covers[idx], x, y, cw, ch, 24);
        roundRectPath(ctx, x, y, cw, ch, 24);
        ctx.lineWidth = 2.5;
        ctx.strokeStyle = 'rgba(255,202,98,0.34)';
        ctx.stroke();
        ctx.restore();
      }
    }

    // Animated KPI Glass Cards
    const cntP = easeOutQuart(prog(tS, 0.25, 1.55));
    const nShows = Math.round(476 * cntP);
    const nQs = Math.round(28500 * cntP);
    const fmtQs = isEn ? nQs.toLocaleString('en-US') : nQs.toLocaleString('de-DE');

    const y1 = lerp(950, 860, enter);
    drawGlassCard(ctx, 84, y1, 912, 310, 36, 'rgba(255,202,98,0.45)');
    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    const g1 = ctx.createLinearGradient(240, y1 + 30, 840, y1 + 200);
    g1.addColorStop(0, '#fff5d6'); g1.addColorStop(0.55, '#ffca62'); g1.addColorStop(1, '#f09c20');
    ctx.fillStyle = g1;
    ctx.font = '700 186px "Barlow Condensed"';
    ctx.fillText(`${nShows}+`, 540, y1 + 26);
    ctx.fillStyle = '#ffffff';
    ctx.font = '800 38px "DM Sans"';
    ctx.fillText(isEn ? 'MOVIES, SERIES & CARTOONS' : 'DİZİ, FİLM & ÇİZGİ FİLM', 540, y1 + 226);

    const y2 = lerp(1310, 1210, easeOutQuart(prog(tS, 0.15, 0.7)));
    drawGlassCard(ctx, 84, y2, 912, 310, 36, 'rgba(167,139,250,0.48)');
    const g2 = ctx.createLinearGradient(240, y2 + 30, 840, y2 + 200);
    g2.addColorStop(0, '#ffffff'); g2.addColorStop(0.55, '#d8ccff'); g2.addColorStop(1, '#9b7dff');
    ctx.fillStyle = g2;
    ctx.font = '700 176px "Barlow Condensed"';
    ctx.fillText(`${fmtQs}+`, 540, y2 + 32);
    ctx.fillStyle = '#ffffff';
    ctx.font = '800 38px "DM Sans"';
    ctx.fillText(isEn ? 'HANDCRAFTED TRIVIA QUESTIONS' : 'ÖZGÜN SAHNE & REPLİK SORUSU', 540, y2 + 226);

    ctx.restore();
  }

  // Scene C (5.3 - 8.6s): 3D Cinema Mascot + 3 Kinetic Feature Cards
  if (t >= 5.25 && t < 8.7) {
    const tS = t - 5.25;
    const enter = easeOutQuart(prog(tS, 0.0, 0.5));
    const exit = 1 - easeInOutCubic(prog(tS, 2.85, 3.4));
    ctx.save();
    ctx.globalAlpha = enter * exit;

    // Floating 3D Cinema Illustration
    const bob = Math.sin(tS * 3.8) * 14;
    const sc = easeOutBack(prog(tS, 0.05, 0.65));
    ctx.save();
    ctx.translate(540, 560 + bob);
    ctx.scale(sc, sc);
    const halo = ctx.createRadialGradient(0, 0, 20, 0, 0, 300);
    halo.addColorStop(0, 'rgba(124,90,255,0.46)');
    halo.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = halo;
    ctx.fillRect(-300, -300, 600, 600);
    const cw = 490;
    const ch = cw * (assets.cinema.height / assets.cinema.width);
    ctx.shadowColor = 'rgba(0,0,0,0.6)';
    ctx.shadowBlur = 45;
    ctx.drawImage(assets.cinema, -cw / 2, -ch / 2, cw, ch);
    ctx.restore();

    const cards = isEn ? [
      { ico: '⚡', title: '15-Second Rapid Rounds', sub: 'Spot clues & use 4 tactical jokers', col: 'rgba(255,202,98,0.48)' },
      { ico: '🔥', title: '1v1 Duels & 12-Player Rooms', sub: 'Share a 6-digit code & play live', col: 'rgba(167,139,250,0.48)' },
      { ico: '🛡️', title: 'Offline Mode · No Forced Ads', sub: 'Zero sign-up needed · Pure trivia', col: 'rgba(52,211,153,0.48)' },
    ] : [
      { ico: '⚡', title: '15 Saniyelik Hızlı Turlar', sub: 'İpucunu yakala · 4 taktiksel joker kullan', col: 'rgba(255,202,98,0.48)' },
      { ico: '🔥', title: '1v1 Düello & 12 Kişilik Oda', sub: '6 haneli kodla arkadaşlarınla canlı yarış', col: 'rgba(167,139,250,0.48)' },
      { ico: '🛡️', title: 'Çevrimdışı · Zorunlu Reklam Yok', sub: 'Hesapsız hemen oyna · Kesintisiz keyif', col: 'rgba(52,211,153,0.48)' },
    ];

    cards.forEach((c, i) => {
      const cp = easeOutBack(prog(tS, 0.25 + i * 0.22, 0.85 + i * 0.22));
      const cy = 890 + i * 230;
      const cx = lerp(i % 2 === 0 ? -180 : 180, 0, cp);
      ctx.save();
      ctx.globalAlpha = clamp(cp * 1.4) * exit;
      ctx.translate(cx, 0);
      drawGlassCard(ctx, 84, cy, 912, 194, 32, c.col);
      ctx.font = '72px "Segoe UI Emoji", "DM Sans"';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(c.ico, 168, cy + 98);
      ctx.textAlign = 'left';
      ctx.fillStyle = '#ffffff';
      ctx.font = '800 40px "DM Sans"';
      ctx.fillText(c.title, 242, cy + 74);
      ctx.fillStyle = '#c5c2df';
      ctx.font = '600 28px "DM Sans"';
      ctx.fillText(c.sub, 242, cy + 126);
      ctx.restore();
    });

    ctx.restore();
  }

  // Scene D (8.3 - 12.0s): Dual-Store Coming Soon Finale
  if (t >= 8.25) {
    drawComingSoonFinale(
      ctx, assets, lang, t - 8.25,
      isEn ? '🔔 FOLLOW · BE THE FIRST TO PLAY' : '🔔 TAKİP ET · İLK SEN OYNA',
      isEn ? 'Offline solo play or live multiplayer rooms — launching soon on both stores!'
           : 'Çevrimdışı tek başına ya da canlı odalarda arkadaşlarınla — yakında iki platformda!'
    );
  }
}

// =========================================================================
// 4. STORY #2: INTERACTIVE DARK SCENE TRIVIA -> COMING SOON (13s)
// =========================================================================
function renderStoryQuiz(ctx, assets, lang, t) {
  const isEn = lang === 'en';
  drawCinemaBackdrop(ctx, t, 0);

  // Subtle blurred Dark cover background during intro & gameplay
  if (t < 9.9) {
    const a = t < 9.1 ? 0.22 : 0.22 * (1 - prog(t, 9.1, 9.8));
    ctx.save();
    ctx.globalAlpha = a;
    drawCoverImage(ctx, assets.cov_dark, 0, 0, 1080, 1920, 0);
    ctx.restore();
  }

  // Scene A (0.0 - 2.1s): Challenge Hook
  if (t < 2.2) {
    const p1 = easeOutBack(prog(t, 0.05, 0.65));
    const exit = 1 - easeInOutCubic(prog(t, 1.7, 2.15));
    ctx.save();
    ctx.globalAlpha = clamp(p1 * 1.4) * exit;

    drawCoverImage(ctx, assets.cov_dark, 190, 420, 700, 430, 36);
    roundRectPath(ctx, 190, 420, 700, 430, 36);
    ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,202,98,0.55)'; ctx.stroke();

    drawPill(ctx, 540, 920, isEn ? '🎬 DARK · SCENE CHALLENGE' : '🎬 DARK · SAHNE SORUSU', {
      font: '800 28px "DM Sans"', height: 58,
    });

    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    ctx.font = '700 116px "Barlow Condensed"';
    ctx.fillStyle = '#ffffff';
    ctx.fillText(isEn ? 'TRUE CINEPHILE?' : 'GERÇEK SİNEFİL MİSİN?', 540, 1005, 920);

    const g = ctx.createLinearGradient(220, 1140, 860, 1280);
    g.addColorStop(0, '#fff5d6'); g.addColorStop(0.55, '#ffca62'); g.addColorStop(1, '#f09c20');
    ctx.fillStyle = g;
    ctx.font = '700 136px "Barlow Condensed"';
    ctx.fillText(isEn ? 'GUESS IN 5 SEC!' : '5 SANİYEDE BİL!', 540, 1145, 920);
    ctx.restore();
  }

  // Scene B (1.85 - 9.7s): Live Interactive Quiz + 50/50 Joker + Green Answer Reveal!
  if (t >= 1.85 && t < 9.8) {
    const tS = t - 1.85;
    const enter = easeOutQuart(prog(tS, 0.0, 0.55));
    const exit = 1 - easeInOutCubic(prog(tS, 7.35, 7.9));
    ctx.save();
    ctx.globalAlpha = enter * exit;
    ctx.translate(0, lerp(110, 0, enter));

    // Top mini header inside safe zone
    drawGlassCard(ctx, 76, 268, 928, 108, 28, 'rgba(167,139,250,0.34)');
    drawCoverImage(ctx, assets.logo, 104, 290, 64, 64, 16);
    ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
    ctx.fillStyle = '#ffffff'; ctx.font = '900 38px "DM Sans"';
    ctx.fillText('Dark', 190, 324);

    // 5-Second Live Countdown Pill & Bar (counts down from tS=0.3 to tS=5.3)
    const timerFrac = 1 - prog(tS, 0.3, 5.3);
    const secsLeft = Math.ceil(timerFrac * 5);
    const revealed = tS >= 5.45;
    const jokerOn = tS >= 3.35;

    drawPill(ctx, 888, 322, revealed ? (isEn ? '✓ CORRECT!' : '✓ DOĞRU!') : `⏱ ${secsLeft}s`, {
      font: '900 30px "DM Sans"',
      bg: revealed ? 'rgba(31,157,126,0.28)' : 'rgba(255,202,98,0.18)',
      border: revealed ? '#34d399' : '#ffca62',
      color: revealed ? '#6ee7b7' : '#ffca62',
      height: 60, padX: 28,
    });

    // Countdown progress bar
    roundRectPath(ctx, 76, 404, 928, 18, 9);
    ctx.fillStyle = 'rgba(255,255,255,0.10)';
    ctx.fill();
    if (timerFrac > 0.01) {
      roundRectPath(ctx, 76, 404, Math.max(18, 928 * timerFrac), 18, 9);
      const tg = ctx.createLinearGradient(76, 0, 1004, 0);
      tg.addColorStop(0, '#9b7dff'); tg.addColorStop(1, '#ffca62');
      ctx.fillStyle = tg;
      ctx.fill();
    }

    // Question Card
    drawGlassCard(ctx, 76, 452, 928, 360, 34, 'rgba(255,202,98,0.40)');
    ctx.textAlign = 'left'; ctx.textBaseline = 'top';
    ctx.fillStyle = '#ffca62'; ctx.font = '800 26px "DM Sans"';
    ctx.fillText(isEn ? 'SCENE · QUESTION 1 / 10' : 'SAHNE · SORU 1 / 10', 124, 494);

    const qText = isEn
      ? "What does Jonas show Michael when he returns to the day before his father's death in Dark?"
      : "Dark'ta Jonas babasının ölümünden önceki güne gittiğinde Michael'a hangi belgeyi gösterir?";
    ctx.fillStyle = '#ffffff';
    ctx.font = '800 42px "DM Sans"';
    const qLines = wrapText(ctx, qText, 830);
    qLines.forEach((ln, i) => ctx.fillText(ln, 124, 548 + i * 56));

    // 4 Options with 50/50 elimination + Correct green highlight
    const opts = isEn
      ? ['Farewell letter', 'Missing poster', 'Birth certificate', 'Cave map']
      : ['Veda mektubu', 'Kayıp ilanı', 'Doğum belgesi', 'Mağara haritası'];
    const letters = ['A', 'B', 'C', 'D'];

    opts.forEach((txt, idx) => {
      const op = easeOutBack(prog(tS, 0.25 + idx * 0.12, 0.72 + idx * 0.12));
      const oy = 852 + idx * 144;
      const eliminated = jokerOn && (idx === 1 || idx === 2);
      const isWinner = revealed && idx === 0;

      ctx.save();
      ctx.globalAlpha = clamp(op * 1.4) * exit * (eliminated ? 0.30 : 1.0);
      const bCol = isWinner ? '#34d399' : (eliminated ? 'rgba(255,255,255,0.12)' : 'rgba(183,167,255,0.28)');
      const fTop = isWinner ? 'rgba(31,157,126,0.42)' : 'rgba(32,28,62,0.88)';
      const fBot = isWinner ? 'rgba(18,108,86,0.52)' : 'rgba(18,16,36,0.92)';
      drawGlassCard(ctx, 76, oy, 928, 120, 28, bCol, fTop, fBot);

      // Letter circle
      ctx.beginPath();
      ctx.arc(146, oy + 60, 34, 0, Math.PI * 2);
      ctx.fillStyle = isWinner ? '#34d399' : 'rgba(103,67,223,0.40)';
      ctx.fill();
      ctx.fillStyle = isWinner ? '#0b1e17' : '#e2dbff';
      ctx.font = '900 32px "DM Sans"';
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(isWinner ? '✓' : letters[idx], 146, oy + 62);

      ctx.textAlign = 'left';
      ctx.fillStyle = '#ffffff';
      ctx.font = '800 36px "DM Sans"';
      ctx.fillText(txt, 210, oy + 62);

      if (isWinner) {
        drawPill(ctx, 842, oy + 60, isEn ? '+150 PTS 🔥' : '+150 PUAN 🔥', {
          font: '900 26px "DM Sans"',
          bg: '#ffca62', border: '#fff2c2', color: '#130f26',
          height: 54, padX: 24,
        });
      }
      ctx.restore();
    });

    // Live 50/50 Joker notification pill
    if (tS >= 3.25 && !revealed) {
      const jp = easeOutBack(prog(tS, 3.25, 3.7));
      ctx.save();
      ctx.translate(540, 1515);
      ctx.scale(jp, jp);
      drawPill(ctx, 0, 0, isEn ? '⚡ 50/50 JOKER ACTIVATED!' : '⚡ 50/50 JOKERİ KULLANILDI!', {
        font: '900 30px "DM Sans"',
        bg: 'rgba(103,67,223,0.42)', border: '#a78bfa', color: '#ffffff',
        height: 70, padX: 38,
      });
      ctx.restore();
    } else if (revealed) {
      const rp = easeOutBack(prog(tS, 5.45, 5.95));
      ctx.save();
      ctx.translate(540, 1515);
      ctx.scale(rp, rp);
      drawPill(ctx, 0, 0, isEn ? '🔥 DID YOU GET IT RIGHT?' : '🔥 DOĞRU BİLEBİLDİN Mİ?', {
        font: '900 32px "DM Sans"',
        bg: 'rgba(31,157,126,0.34)', border: '#34d399', color: '#a7f3d0',
        height: 72, padX: 40,
      });
      ctx.restore();
    }

    ctx.restore();
  }

  // Scene C (9.45 - 13.0s): Dual-Store Coming Soon Finale
  if (t >= 9.4) {
    drawComingSoonFinale(
      ctx, assets, lang, t - 9.4,
      isEn ? '🎬 FOLLOW FOR LAUNCH DAY!' : '🎬 LANSMAN GÜNÜ İÇİN TAKİP ET!',
      isEn ? '28,500+ scene & quote questions across 476+ titles — coming soon!'
           : '476+ yapımda 28.500+ sahne ve replik sorusu — çok yakında!'
    );
  }
}

// =========================================================================
// 5. STORY #3: LIVE DUELS, ROOM CODE & CINEMA LEAGUES -> COMING SOON (12s)
// =========================================================================
function renderStoryDuel(ctx, assets, lang, t) {
  const isEn = lang === 'en';
  drawCinemaBackdrop(ctx, t, 1);

  // Scene A (0.0 - 2.6s): VS Face-Off Hook
  if (t < 2.8) {
    const enter = easeOutBack(prog(t, 0.05, 0.7));
    const exit = 1 - easeInOutCubic(prog(t, 2.25, 2.75));
    ctx.save();
    ctx.globalAlpha = clamp(enter * 1.4) * exit;

    drawPill(ctx, 540, 385, isEn ? '⚡ LIVE MULTIPLAYER ARENA' : '⚡ CANLI ÇOK OYUNCULU ARENA', {
      font: '800 26px "DM Sans"', height: 56,
    });

    // Two opposing avatars sliding in toward VS badge
    const lx = lerp(80, 290, enter);
    const rx = lerp(1000, 790, enter);

    ctx.save();
    ctx.shadowColor = 'rgba(103,67,223,0.7)'; ctx.shadowBlur = 40;
    drawCoverImage(ctx, assets.av1, lx - 120, 520, 240, 240, 120);
    ctx.restore();
    ctx.beginPath(); ctx.arc(lx, 640, 122, 0, Math.PI * 2);
    ctx.lineWidth = 6; ctx.strokeStyle = '#a78bfa'; ctx.stroke();

    ctx.save();
    ctx.shadowColor = 'rgba(255,202,98,0.65)'; ctx.shadowBlur = 40;
    drawCoverImage(ctx, assets.av2, rx - 120, 520, 240, 240, 120);
    ctx.restore();
    ctx.beginPath(); ctx.arc(rx, 640, 122, 0, Math.PI * 2);
    ctx.lineWidth = 6; ctx.strokeStyle = '#ffca62'; ctx.stroke();

    // VS medallion
    const vsc = easeOutBack(prog(t, 0.25, 0.8));
    ctx.save();
    ctx.translate(540, 640); ctx.scale(vsc, vsc);
    ctx.beginPath(); ctx.arc(0, 0, 68, 0, Math.PI * 2);
    const vg = ctx.createLinearGradient(-68, -68, 68, 68);
    vg.addColorStop(0, '#ffca62'); vg.addColorStop(1, '#f09c20');
    ctx.fillStyle = vg; ctx.fill();
    ctx.fillStyle = '#130f26'; ctx.font = '700 66px "Barlow Condensed"';
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText('VS', 0, 4);
    ctx.restore();

    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    ctx.font = '700 138px "Barlow Condensed"';
    ctx.fillStyle = '#ffffff';
    ctx.fillText(isEn ? 'CHALLENGE' : 'ARKADAŞINA', 540, 880, 920);
    const g = ctx.createLinearGradient(200, 1020, 880, 1180);
    g.addColorStop(0, '#fff5d6'); g.addColorStop(0.55, '#ffca62'); g.addColorStop(1, '#f09c20');
    ctx.fillStyle = g;
    ctx.fillText(isEn ? 'YOUR FRIENDS!' : 'MEYDAN OKU!', 540, 1025, 920);

    ctx.fillStyle = '#cbc8e4'; ctx.font = '600 34px "DM Sans"';
    ctx.fillText(isEn ? '1v1 Duels & 12-Player Live Rooms' : '1v1 Düello & 12 Kişilik Canlı Odalar', 540, 1220);
    ctx.restore();
  }

  // Scene B (2.35 - 5.8s): Animated 6-Character Room Code + Live Lobby Specs
  if (t >= 2.35 && t < 5.9) {
    const tS = t - 2.35;
    const enter = easeOutQuart(prog(tS, 0.0, 0.5));
    const exit = 1 - easeInOutCubic(prog(tS, 2.95, 3.5));
    ctx.save();
    ctx.globalAlpha = enter * exit;

    drawPill(ctx, 540, 355, isEn ? '📡 INSTANT PRIVATE LOBBY' : '📡 ANINDA ÖZEL ODA KUR', {
      font: '800 26px "DM Sans"', height: 56,
    });

    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    ctx.fillStyle = '#ffffff'; ctx.font = '700 98px "Barlow Condensed"';
    ctx.fillText(isEn ? 'SHARE YOUR 6-DIGIT CODE' : '6 HANELİ KODU PAYLAŞ', 540, 442, 920);

    // 6 Animated Flipping Code Tiles: Q Z 4 8 K 9
    const code = ['Q', 'Z', '4', '8', 'K', '9'];
    const tw = 128, th = 162, gap = 22;
    const startX = (1080 - (tw * 6 + gap * 5)) / 2;
    code.forEach((ch, idx) => {
      const cp = easeOutBack(prog(tS, 0.2 + idx * 0.14, 0.62 + idx * 0.14));
      const x = startX + idx * (tw + gap);
      const y = 620;
      ctx.save();
      ctx.translate(x + tw / 2, y + th / 2);
      ctx.scale(cp, cp);
      drawGlassCard(ctx, -tw / 2, -th / 2, tw, th, 26, 'rgba(255,202,98,0.65)', 'rgba(103,67,223,0.42)', 'rgba(28,22,56,0.92)');
      ctx.fillStyle = '#ffca62';
      ctx.font = '700 94px "Barlow Condensed"';
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(ch, 0, 6);
      ctx.restore();
    });

    // Two mode cards: 1v1 Duel & 12-Player Group Room
    const mP = easeOutQuart(prog(tS, 0.9, 1.5));
    ctx.save();
    ctx.globalAlpha = mP * exit;
    const my = lerp(960, 885, mP);
    drawGlassCard(ctx, 84, my, 438, 360, 32, 'rgba(255,202,98,0.52)');
    drawCoverImage(ctx, assets.cov_mat, 108, my + 24, 390, 184, 22);
    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    ctx.fillStyle = '#ffffff'; ctx.font = '900 40px "DM Sans"';
    ctx.fillText(isEn ? '1v1 Duel' : '1v1 Düello', 303, my + 232);
    ctx.fillStyle = '#ffca62'; ctx.font = '700 28px "DM Sans"';
    ctx.fillText(isEn ? 'Head-to-Head · 2 Players' : 'Birebir · 2 Oyuncu', 303, my + 288);

    drawGlassCard(ctx, 558, my, 438, 360, 32, 'rgba(167,139,250,0.52)');
    drawCoverImage(ctx, assets.cov_pr, 582, my + 24, 390, 184, 22);
    ctx.fillStyle = '#ffffff'; ctx.font = '900 40px "DM Sans"';
    ctx.fillText(isEn ? 'Group Room' : 'Grup Odası', 777, my + 232);
    ctx.fillStyle = '#c4b5fd'; ctx.font = '700 28px "DM Sans"';
    ctx.fillText(isEn ? 'Up to 12 Live Players' : '12 Oyuncuya Kadar', 777, my + 288);

    drawPill(ctx, 540, 1345, isEn ? '🔒 ENCRYPTED LIVE CHAT · SAME QUESTIONS' : '🔒 ŞİFRELİ CANLI SOHBET · AYNI SORULAR', {
      font: '800 25px "DM Sans"',
      bg: 'rgba(31,157,126,0.20)', border: 'rgba(52,211,153,0.5)', color: '#6ee7b7',
      height: 62, padX: 34,
    });
    ctx.restore();
    ctx.restore();
  }

  // Scene C (5.45 - 8.65s): Animated Rising Cinema Leagues Ladder
  if (t >= 5.45 && t < 8.75) {
    const tS = t - 5.45;
    const enter = easeOutQuart(prog(tS, 0.0, 0.45));
    const exit = 1 - easeInOutCubic(prog(tS, 2.75, 3.25));
    ctx.save();
    ctx.globalAlpha = enter * exit;

    drawPill(ctx, 540, 340, isEn ? '🏆 CINEMA LEAGUES' : '🏆 SİNEMA LİGLERİ', {
      font: '800 26px "DM Sans"', height: 56,
    });
    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    ctx.fillStyle = '#ffffff'; ctx.font = '700 106px "Barlow Condensed"';
    ctx.fillText(isEn ? 'CLIMB TO DIRECTOR' : "FİGÜRAN'DAN YÖNETMEN'E", 540, 428, 920);

    drawGlassCard(ctx, 76, 595, 928, 860, 38, 'rgba(183,167,255,0.34)');

    const bars = isEn ? [
      { name: 'Extra', rp: '0 RP', ico: '🎬', h: 170, c1: '#7e7ba8', c2: '#39365c' },
      { name: 'Supporting', rp: '200 RP', ico: '🎭', h: 290, c1: '#60a5fa', c2: '#294688' },
      { name: 'Lead Actor', rp: '600 RP', ico: '⭐', h: 420, c1: '#a78bfa', c2: '#5532b8' },
      { name: 'Director', rp: 'TOP', ico: '🏆', h: 560, c1: '#ffe08a', c2: '#e5961c', gold: true },
    ] : [
      { name: 'Figüran', rp: '0 RP', ico: '🎬', h: 170, c1: '#7e7ba8', c2: '#39365c' },
      { name: 'Yardımcı', rp: '200 RP', ico: '🎭', h: 290, c1: '#60a5fa', c2: '#294688' },
      { name: 'Başrol', rp: '600 RP', ico: '⭐', h: 420, c1: '#a78bfa', c2: '#5532b8' },
      { name: 'Yönetmen', rp: 'ZİRVE', ico: '🏆', h: 560, c1: '#ffe08a', c2: '#e5961c', gold: true },
    ];

    const baseY = 1320;
    const bw = 186, gap = 28;
    const startX = (1080 - (bw * 4 + gap * 3)) / 2;

    bars.forEach((b, i) => {
      const bp = easeOutBack(prog(tS, 0.18 + i * 0.22, 0.95 + i * 0.22));
      const curH = Math.max(24, b.h * clamp(bp, 0, 1.06));
      const x = startX + i * (bw + gap);
      const y = baseY - curH;

      ctx.save();
      roundRectPath(ctx, x, y, bw, curH, 24);
      const bg = ctx.createLinearGradient(x, y, x, baseY);
      bg.addColorStop(0, b.c1); bg.addColorStop(1, b.c2);
      ctx.fillStyle = bg;
      if (b.gold) { ctx.shadowColor = 'rgba(255,202,98,0.48)'; ctx.shadowBlur = 40; }
      ctx.fill();
      ctx.shadowColor = 'transparent';
      ctx.lineWidth = b.gold ? 3 : 2;
      ctx.strokeStyle = b.gold ? '#fff4cc' : 'rgba(255,255,255,0.22)';
      ctx.stroke();

      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.font = '56px "Segoe UI Emoji", "DM Sans"';
      ctx.fillText(b.ico, x + bw / 2, y + 62);

      ctx.fillStyle = b.gold ? '#ffca62' : '#d2cfe8';
      ctx.font = '800 26px "DM Sans"';
      ctx.fillText(b.rp, x + bw / 2, y - 30);

      ctx.fillStyle = b.gold ? '#ffca62' : '#ffffff';
      ctx.font = '800 30px "DM Sans"';
      ctx.fillText(b.name, x + bw / 2, baseY + 46);
      ctx.restore();
    });

    ctx.restore();
  }

  // Scene D (8.3 - 12.0s): Dual-Store Coming Soon Finale
  if (t >= 8.25) {
    drawComingSoonFinale(
      ctx, assets, lang, t - 8.25,
      isEn ? '🎬 TAG YOUR TRIVIA RIVAL!' : '🎬 DİZİ/FİLM RAKİBİNİ ETİKETLE!',
      isEn ? 'Compete live with friends & rise to Director — launching soon!'
           : 'Arkadaşlarınla canlı yarış, Yönetmen ligine yüksel — çok yakında!'
    );
  }
}

// =========================================================================
// 6. STUDIO CINEMA SOUND DESIGN (Felt Piano, Stereo Hall Reverb, Sub-Drop)
// =========================================================================
function createHallImpulse(ac, duration = 2.8, decay = 2.6) {
  const sr = ac.sampleRate;
  const len = Math.floor(sr * duration);
  const buf = ac.createBuffer(2, len, sr);
  let seed = 133742;
  const rand = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return (seed / 0xffffffff) * 2 - 1;
  };
  for (let ch = 0; ch < 2; ch++) {
    const data = buf.getChannelData(ch);
    let lp1 = 0, lp2 = 0;
    for (let i = 0; i < len; i++) {
      const t = i / len;
      // Smooth warm dark-hall damping (rolls off harsh highs over time)
      const env = Math.pow(1 - t, decay) * Math.min(1, i / (sr * 0.018));
      const n = rand();
      lp1 += (n - lp1) * 0.24;
      lp2 += (lp1 - lp2) * 0.18;
      data[i] = lp2 * env * 0.85;
    }
    // Subtle early room reflections for natural studio depth
    const reflections = ch === 0 ? [0.019, 0.037, 0.061] : [0.023, 0.043, 0.067];
    reflections.forEach((rt, idx) => {
      const pos = Math.floor(rt * sr);
      if (pos < len) data[pos] += (0.28 / (idx + 1)) * (ch === 0 ? 1 : -1);
    });
  }
  return buf;
}

function createNoiseBuffer(ac, seconds = 4.0) {
  const sr = ac.sampleRate;
  const len = Math.floor(sr * seconds);
  const buf = ac.createBuffer(2, len, sr);
  let seed = 9876543;
  const rand = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return (seed / 0xffffffff) * 2 - 1;
  };
  for (let ch = 0; ch < 2; ch++) {
    const d = buf.getChannelData(ch);
    // Warm pink-ish noise (Paul Kellet approximation)
    let b0 = 0, b1 = 0, b2 = 0;
    for (let i = 0; i < len; i++) {
      const w = rand();
      b0 = 0.99765 * b0 + w * 0.099046;
      b1 = 0.96300 * b1 + w * 0.2965164;
      b2 = 0.57000 * b2 + w * 1.0526913;
      d[i] = (b0 + b1 + b2 + w * 0.1848) * 0.16;
    }
  }
  return buf;
}

function makeSoftClipCurve(amount = 0.35) {
  const n = 1024;
  const curve = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const x = (i * 2) / n - 1;
    curve[i] = Math.tanh(x * (1 + amount * 2.2)) / Math.tanh(1 + amount * 2.2);
  }
  return curve;
}

async function renderSoundtrack(job) {
  const sampleRate = 48000;
  const dur = job.duration;
  const ac = new OfflineAudioContext(2, sampleRate * dur, sampleRate);
  const noiseBuf = createNoiseBuffer(ac, 4.5);

  // Mastering chain: gentle warm tape saturation -> studio compressor -> out
  const comp = ac.createDynamicsCompressor();
  comp.threshold.value = -12;
  comp.knee.value = 18;
  comp.ratio.value = 4.5;
  comp.attack.value = 0.008;
  comp.release.value = 0.22;
  comp.connect(ac.destination);

  const tape = ac.createWaveShaper();
  tape.curve = makeSoftClipCurve(0.28);
  tape.connect(comp);

  const master = ac.createGain();
  master.gain.setValueAtTime(0.0001, 0);
  master.gain.linearRampToValueAtTime(0.86, 0.22);
  master.gain.setValueAtTime(0.86, dur - 0.85);
  master.gain.exponentialRampToValueAtTime(0.0008, dur);
  master.connect(tape);

  // Lush stereo dark concert-hall reverb bus
  const reverb = ac.createConvolver();
  reverb.buffer = createHallImpulse(ac, 2.8, 2.5);
  const revFilt = ac.createBiquadFilter();
  revFilt.type = 'lowpass';
  revFilt.frequency.value = 3400;
  const revSend = ac.createGain();
  revSend.gain.value = 0.42;
  revSend.connect(reverb);
  reverb.connect(revFilt);
  revFilt.connect(master);

  // Helper: Warm acoustic Felt-Piano / Rhodes note with natural hammer & stereo width
  const playFeltNote = (freq, start, length, vel = 0.14, pan = 0, bright = 1.0) => {
    if (start >= dur - 0.05) return;
    const end = Math.min(dur, start + length);
    const panner = ac.createStereoPanner();
    panner.pan.value = Math.max(-0.85, Math.min(0.85, pan));
    panner.connect(master);
    panner.connect(revSend);

    const noteGain = ac.createGain();
    noteGain.gain.setValueAtTime(0.0001, start);
    noteGain.gain.linearRampToValueAtTime(vel, start + 0.016);
    noteGain.gain.exponentialRampToValueAtTime(vel * 0.48, start + 0.35);
    noteGain.gain.exponentialRampToValueAtTime(0.0004, end);

    const lp = ac.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.setValueAtTime(Math.min(4200, freq * 5.5 * bright), start);
    lp.frequency.exponentialRampToValueAtTime(Math.max(380, freq * 1.9), end);
    lp.connect(noteGain);
    noteGain.connect(panner);

    // Rich warm overtones (pure fundamental + soft 2nd + delicate 3rd harmonic)
    const harmonics = [
      [1.0, 1.0, 0],
      [2.0, 0.24 * bright, 0.35],
      [3.0, 0.07 * bright, -0.45],
    ];
    harmonics.forEach(([mult, amp, detuneHz]) => {
      const osc = ac.createOscillator();
      osc.type = 'sine';
      osc.frequency.value = freq * mult + detuneHz;
      const g = ac.createGain();
      g.gain.value = amp;
      osc.connect(g);
      g.connect(lp);
      osc.start(start);
      osc.stop(end + 0.05);
    });

    // Subtle organic felt-hammer transient thump (makes it sound acoustic, not synthetic)
    const hSrc = ac.createBufferSource();
    hSrc.buffer = noiseBuf;
    const hBp = ac.createBiquadFilter();
    hBp.type = 'bandpass';
    hBp.frequency.value = Math.min(1800, Math.max(320, freq * 2.2));
    hBp.Q.value = 1.6;
    const hGain = ac.createGain();
    hGain.gain.setValueAtTime(vel * 0.22, start);
    hGain.gain.exponentialRampToValueAtTime(0.0001, start + 0.024);
    hSrc.connect(hBp); hBp.connect(hGain); hGain.connect(panner);
    hSrc.start(start, (freq % 2.1), 0.04);
  };

  // Helper: Silky warm analog string/air pad (pure sine + softly filtered triangle)
  const playWarmPad = (freqs, t0, t1, gainVal = 0.055) => {
    const end = Math.min(dur, t1 + 0.4);
    const lp = ac.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.setValueAtTime(420, t0);
    lp.frequency.linearRampToValueAtTime(920, t0 + (t1 - t0) * 0.65);
    lp.frequency.linearRampToValueAtTime(520, end);
    const env = ac.createGain();
    env.gain.setValueAtTime(0.0001, t0);
    env.gain.linearRampToValueAtTime(gainVal, t0 + 0.65);
    env.gain.setValueAtTime(gainVal * 0.92, Math.max(t0 + 0.7, t1 - 0.55));
    env.gain.exponentialRampToValueAtTime(0.0005, end);
    lp.connect(env);
    env.connect(master);
    env.connect(revSend);

    freqs.forEach((f, idx) => {
      const p = ac.createStereoPanner();
      p.pan.value = (idx % 2 === 0 ? -0.35 : 0.35);
      const o1 = ac.createOscillator();
      o1.type = 'triangle';
      o1.frequency.value = f * 0.9992;
      const o2 = ac.createOscillator();
      o2.type = 'sine';
      o2.frequency.value = f * 1.0008;
      o1.connect(p); o2.connect(p); p.connect(lp);
      o1.start(t0); o1.stop(end + 0.05);
      o2.start(t0); o2.stop(end + 0.05);
    });
  };

  // Helper: Smooth cinema air whoosh transition
  const playWhoosh = (centerTime, span = 0.65, peakGain = 0.24, panFrom = -0.5, panTo = 0.5) => {
    const t0 = Math.max(0, centerTime - span * 0.65);
    const t1 = Math.min(dur, centerTime + span * 0.55);
    if (t1 <= t0 + 0.05) return;
    const src = ac.createBufferSource();
    src.buffer = noiseBuf;
    const bp = ac.createBiquadFilter();
    bp.type = 'bandpass';
    bp.Q.value = 1.4;
    bp.frequency.setValueAtTime(160, t0);
    bp.frequency.exponentialRampToValueAtTime(1250, centerTime);
    bp.frequency.exponentialRampToValueAtTime(220, t1);
    const g = ac.createGain();
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(peakGain, centerTime);
    g.gain.exponentialRampToValueAtTime(0.0001, t1);
    const pan = ac.createStereoPanner();
    pan.pan.setValueAtTime(panFrom, t0);
    pan.pan.linearRampToValueAtTime(panTo, t1);
    src.connect(bp); bp.connect(g); g.connect(pan);
    pan.connect(master); pan.connect(revSend);
    src.start(t0, (centerTime * 0.37) % 2.0, t1 - t0 + 0.1);
  };

  // Helper: Subtle tactile organic click/tick (clean foley, NOT 8-bit beep)
  const playTactilePop = (at, pitch = 780, vol = 0.16, pan = 0) => {
    if (at >= dur - 0.05) return;
    const p = ac.createStereoPanner();
    p.pan.value = pan;
    p.connect(master); p.connect(revSend);

    const o = ac.createOscillator();
    o.type = 'sine';
    o.frequency.setValueAtTime(pitch * 1.45, at);
    o.frequency.exponentialRampToValueAtTime(pitch * 0.65, at + 0.045);
    const g = ac.createGain();
    g.gain.setValueAtTime(vol, at);
    g.gain.exponentialRampToValueAtTime(0.0001, at + 0.055);
    o.connect(g); g.connect(p);
    o.start(at); o.stop(at + 0.07);
  };

  // Helper: Interstellar/Dark style deep cinematic watchmaker clock tick
  const playClockTick = (at, accent = false) => {
    if (at >= dur - 0.05) return;
    const src = ac.createBufferSource();
    src.buffer = noiseBuf;
    const bp = ac.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.value = accent ? 1650 : 1220;
    bp.Q.value = 6.5;
    const g = ac.createGain();
    g.gain.setValueAtTime(accent ? 0.36 : 0.25, at);
    g.gain.exponentialRampToValueAtTime(0.0001, at + 0.045);
    src.connect(bp); bp.connect(g); g.connect(master); g.connect(revSend);
    src.start(at, accent ? 0.2 : 0.8, 0.06);
  };

  // Helper: Deep velvety Hollywood/Netflix-style Sub-Drop + Lush Piano Horizon Finale!
  const playStudioFinale = (hitTime) => {
    // 1. Breath riser swelling cleanly into the hit
    playWhoosh(hitTime - 0.06, 0.95, 0.30, -0.35, 0.35);

    // 2. Deep chesty cinema sub-boom (pure velvety fundamental drop, zero buzz)
    const sub = ac.createOscillator();
    sub.type = 'sine';
    sub.frequency.setValueAtTime(84, hitTime);
    sub.frequency.exponentialRampToValueAtTime(36.71, hitTime + 0.45); // settles on D1
    const subG = ac.createGain();
    subG.gain.setValueAtTime(0.001, hitTime);
    subG.gain.linearRampToValueAtTime(0.46, hitTime + 0.025);
    subG.gain.exponentialRampToValueAtTime(0.16, hitTime + 0.9);
    subG.gain.exponentialRampToValueAtTime(0.0005, Math.min(dur, hitTime + 3.2));
    sub.connect(subG); subG.connect(master);
    sub.start(hitTime); sub.stop(Math.min(dur, hitTime + 3.3));

    // 3. Soft warm low-passed cinematic brass fifth bloom (D2 + A2)
    playWarmPad([73.42, 110.0, 146.83, 220.0], hitTime, dur - 0.1, 0.075);

    // 4. Luxurious grand-piano rolled Dadd9 chord shimmering across stereo hall!
    const finaleChord = [
      { f: 146.83, dt: 0.00, v: 0.18, p: -0.35 }, // D3
      { f: 220.00, dt: 0.03, v: 0.16, p: -0.18 }, // A3
      { f: 293.66, dt: 0.06, v: 0.17, p:  0.00 }, // D4
      { f: 329.63, dt: 0.10, v: 0.14, p:  0.18 }, // E4 (cinematic add9 color!)
      { f: 369.99, dt: 0.14, v: 0.15, p:  0.34 }, // F#4 (warm major resolution!)
      { f: 440.00, dt: 0.19, v: 0.13, p:  0.48 }, // A4
      { f: 587.33, dt: 0.26, v: 0.10, p: -0.25 }, // D5 shimmering top bell overtone
    ];
    finaleChord.forEach(n => {
      playFeltNote(n.f, hitTime + n.dt, dur - (hitTime + n.dt), n.v, n.p, 1.15);
    });
  };

  // --- MUSICAL BED: Warm Modern Cinema Score (Zero harsh synths, zero toy beeps) ---
  const finaleAt = job.id === 'quiz' ? 9.45 : 8.30;

  // Lush warm pad progression leading up to the finale
  playWarmPad([146.83, 220.0, 261.63, 329.63], 0.0, 2.7, 0.052);          // Dm9
  playWarmPad([116.54, 174.61, 220.0, 293.66], 2.5, 5.5, 0.056);          // Bbmaj7
  playWarmPad([130.81, 196.0, 246.94, 293.66], 5.3, finaleAt - 0.1, 0.06);// C6/9 lift

  // Gentle organic felt-piano cinematic pulse motifs (tactile, human timing)
  const pianoEvents = [
    // Opening warm motif (Dm9)
    [0.12, 146.83, 2.4, 0.16, -0.3],
    [0.16, 261.63, 2.2, 0.12,  0.15],
    [0.20, 329.63, 2.0, 0.11,  0.35],
    [1.15, 293.66, 1.4, 0.10,  0.22],
    [1.80, 220.00, 1.4, 0.10, -0.15],
    // Section 2 (Bbmaj9)
    [2.50, 116.54, 2.6, 0.16, -0.35],
    [2.55, 220.00, 2.4, 0.12,  0.10],
    [2.60, 293.66, 2.2, 0.11,  0.32],
    [3.65, 329.63, 1.5, 0.10,  0.40],
    [4.45, 261.63, 1.5, 0.09, -0.10],
    // Section 3 (Gm9 -> Asus4 tension lift)
    [5.35, 196.00, 2.6, 0.15, -0.25],
    [5.40, 293.66, 2.3, 0.12,  0.18],
    [5.45, 349.23, 2.1, 0.11,  0.35],
    [6.60, 329.63, 1.6, 0.11,  0.25],
  ];
  pianoEvents.forEach(([st, f, l, v, p]) => {
    if (st < finaleAt - 0.35) playFeltNote(f, st, l, v, p, 0.95);
  });

  // Subtle muted heartbeat sub-pulse (every 1.0s before finale — warm & deep, never harsh)
  for (let bt = 0.0; bt < finaleAt - 0.5; bt += 1.0) {
    const k = ac.createOscillator();
    k.type = 'sine';
    k.frequency.setValueAtTime(76, bt);
    k.frequency.exponentialRampToValueAtTime(36, bt + 0.16);
    const kg = ac.createGain();
    kg.gain.setValueAtTime(0.001, bt);
    kg.gain.linearRampToValueAtTime(0.24, bt + 0.014);
    kg.gain.exponentialRampToValueAtTime(0.0005, bt + 0.28);
    k.connect(kg); kg.connect(master);
    k.start(bt); k.stop(bt + 0.30);
  }

  // --- SCENE-SYNCED TASTEFUL FOLEY & TRANSITIONS ---
  if (job.id === 'teaser') {
    playWhoosh(0.22, 0.7, 0.20, -0.4, 0.4);
    playWhoosh(2.45, 0.65, 0.22, 0.45, -0.45);
    playWhoosh(5.35, 0.65, 0.22, -0.45, 0.45);
    playTactilePop(5.55, 580, 0.14, -0.25);
    playTactilePop(5.77, 680, 0.14,  0.00);
    playTactilePop(5.99, 780, 0.14,  0.25);
  } else if (job.id === 'quiz') {
    playWhoosh(0.18, 0.65, 0.20, -0.35, 0.35);
    playWhoosh(1.95, 0.60, 0.20, 0.35, -0.35);
    // Crisp watchmaker clock ticks for the 5-second countdown
    for (let s = 0; s < 5; s++) {
      playClockTick(2.15 + s * 1.0, s % 2 === 0);
    }
    // Tasteful airy shimmer for 50/50 joker
    playWhoosh(5.20, 0.42, 0.18, -0.6, 0.6);
    playFeltNote(587.33, 5.20, 1.1, 0.12, 0.2, 1.25);
    // Warm lush harp/piano chord bloom when answer turns emerald green!
    [293.66, 369.99, 440.0, 587.33, 659.25].forEach((f, idx) => {
      playFeltNote(f, 7.30 + idx * 0.045, 1.8, 0.13, -0.3 + idx * 0.15, 1.25);
    });
  } else if (job.id === 'duel') {
    playWhoosh(0.20, 0.65, 0.22, -0.4, 0.4);
    playWhoosh(2.40, 0.60, 0.20, 0.4, -0.4);
    // Crisp tactile glass pops as Q-Z-4-8-K-9 flip in
    [440, 493.88, 523.25, 587.33, 659.25, 783.99].forEach((f, i) => {
      playTactilePop(2.55 + i * 0.14, f, 0.15, -0.45 + i * 0.18);
    });
    // Rising felt-piano progression synced to the 4 League bars growing
    playWhoosh(5.50, 0.60, 0.20, -0.4, 0.4);
    [293.66, 329.63, 369.99, 440.0].forEach((f, i) => {
      playFeltNote(f, 5.65 + i * 0.22, 1.6, 0.13, -0.3 + i * 0.2, 1.15);
    });
  }

  // Grand Hollywood/Studio Finale Impact for "ÇOK YAKINDA / COMING SOON"!
  playStudioFinale(finaleAt);

  return await ac.startRendering();
}

// =========================================================================
// 7. MAIN ENTRYPOINT: LOAD ASSETS, ENCODE VIDEO + AUDIO, POST MP4
// =========================================================================
async function loadImg(url) {
  const img = new Image();
  img.src = url;
  await img.decode();
  return img;
}

async function runJob(job) {
  const log = (msg) => fetch('/log', { method: 'POST', body: `[${job.lang.toUpperCase()} ${job.id}] ${msg}` }).catch(() => {});
  await log('Loading fonts, artwork & SFX...');

  // Load project fonts
  const barlow = new FontFace('Barlow Condensed', 'url(/asset/assets/fonts/barlowcondensed-BarlowCondensed-Bold.ttf)', { weight: '700' });
  const dm = new FontFace('DM Sans', 'url(/asset/assets/fonts/dmsans-DMSans.ttf)', { weight: '100 900' });
  await Promise.all([barlow.load(), dm.load()]);
  document.fonts.add(barlow);
  document.fonts.add(dm);

  const assetMap = {
    logo: '/asset/assets/images/logo/quizapp_logo.png',
    cinema: '/asset/assets/images/logo/cinema.png',
    av1: '/asset/assets/images/avatars/av_001.jpg',
    av2: '/asset/assets/images/avatars/av_004.jpg',
    cov_bb: '/asset/assets/images/covers/show_001.jpg',
    cov_lm: '/asset/assets/images/covers/tr_005.jpg',
    cov_hab: '/asset/assets/images/covers/trm_001.jpg',
    cov_aot: '/asset/assets/images/covers/show_065.jpg',
    cov_int: '/asset/assets/images/covers/movie_017.jpg',
    cov_dk: '/asset/assets/images/covers/movie_003.jpg',
    cov_inc: '/asset/assets/images/covers/movie_013.jpg',
    cov_mat: '/asset/assets/images/covers/movie_016.jpg',
    cov_sha: '/asset/assets/images/covers/movie_001.jpg',
    cov_dark: '/asset/assets/images/covers/show_101.jpg',
    cov_pr: '/asset/assets/images/covers/tr_002.jpg',
  };
  const assets = {};
  await Promise.all(Object.entries(assetMap).map(async ([k, u]) => { assets[k] = await loadImg(u); }));

  const W = 1080, H = 1920, FPS = 30;
  const totalFrames = job.duration * FPS;
  const muxer = new Mp4Muxer(W, H, FPS, 48000, 2);

  // 1) Encode Audio Track (AAC-LC 48kHz stereo — Studio Cinema Sound Design)
  await log('Synthesizing studio cinema soundtrack & encoding AAC audio...');
  const audioBuf = await renderSoundtrack(job);
  let audioErr = null;
  const audioEncoder = new AudioEncoder({
    output: (chunk, meta) => {
      const buf = new Uint8Array(chunk.byteLength);
      chunk.copyTo(buf);
      muxer.addAudioSample(buf, meta?.decoderConfig?.description);
    },
    error: (e) => { audioErr = e; },
  });
  audioEncoder.configure({ codec: 'mp4a.40.2', sampleRate: 48000, numberOfChannels: 2, bitrate: 160000 });

  const ch0 = audioBuf.getChannelData(0);
  const ch1 = audioBuf.getChannelData(1);
  const blockSize = 1024;
  for (let off = 0; off < audioBuf.length; off += blockSize) {
    const n = Math.min(blockSize, audioBuf.length - off);
    const planar = new Float32Array(n * 2);
    planar.set(ch0.subarray(off, off + n), 0);
    planar.set(ch1.subarray(off, off + n), n);
    const ad = new AudioData({
      format: 'f32-planar',
      sampleRate: 48000,
      numberOfFrames: n,
      numberOfChannels: 2,
      timestamp: Math.round((off / 48000) * 1e6),
      data: planar,
    });
    audioEncoder.encode(ad);
    ad.close();
  }
  await audioEncoder.flush();
  audioEncoder.close();
  if (audioErr) throw audioErr;

  // 2) Encode Video Track (H.264 High Profile 1080x1920 @ 30fps)
  await log(`Rendering & encoding ${totalFrames} frames (1080x1920 @ ${FPS}fps)...`);
  const canvas = document.createElement('canvas');
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext('2d', { alpha: false });

  let videoErr = null;
  const videoEncoder = new VideoEncoder({
    output: (chunk, meta) => {
      const buf = new Uint8Array(chunk.byteLength);
      chunk.copyTo(buf);
      muxer.addVideoSample(buf, chunk.type === 'key', meta?.decoderConfig?.description);
    },
    error: (e) => { videoErr = e; },
  });
  videoEncoder.configure({
    codec: 'avc1.42E028',
    width: W,
    height: H,
    bitrate: 9000000,
    framerate: FPS,
    avc: { format: 'avc' },
  });

  const renderFn = job.id === 'teaser' ? renderStoryTeaser : (job.id === 'quiz' ? renderStoryQuiz : renderStoryDuel);
  for (let f = 0; f < totalFrames; f++) {
    const t = f / FPS;
    renderFn(ctx, assets, job.lang, t);
    const vf = new VideoFrame(canvas, {
      timestamp: Math.round(t * 1e6),
      duration: Math.round(1e6 / FPS),
    });
    videoEncoder.encode(vf, { keyFrame: f % 30 === 0 });
    vf.close();
    if (videoEncoder.encodeQueueSize > 8) {
      await new Promise(r => setTimeout(r, 4));
    }
  }
  await videoEncoder.flush();
  videoEncoder.close();
  if (videoErr) throw videoErr;

  await log(`Muxing fast-start MP4 (${muxer.videoSamples.length} video, ${muxer.audioSamples.length} audio frames)...`);
  const mp4 = muxer.finalize();
  await fetch(`/upload?idx=${job.idx}`, {
    method: 'POST',
    headers: { 'Content-Type': 'video/mp4' },
    body: mp4,
  });
}

(async () => {
  try {
    const jobs = await (await fetch('/jobs')).json();
    for (let i = 0; i < jobs.length; i++) {
      await runJob({ ...jobs[i], idx: i });
    }
    await fetch('/done', { method: 'POST', body: 'OK' });
  } catch (err) {
    await fetch('/error', { method: 'POST', body: String(err && err.stack || err) });
  }
})();
