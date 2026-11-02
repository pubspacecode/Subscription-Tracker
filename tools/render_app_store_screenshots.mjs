import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const captures = path.join(root, 'build/app_store_capture');
const output = path.join(root, 'assets/app_store/screenshots');

const pages = [
  {
    id: '01-spend-overview', shot: 'home',
    title: 'Your subscriptions, in one view',
    copy: 'See monthly spend, active plans and the next bill at a glance.',
    note: 'A clearer picture of recurring costs',
  },
  {
    id: '02-renewal-calendar', shot: 'calendar',
    title: 'Plan for every renewal',
    copy: 'See upcoming subscription dates together in one simple calendar.',
    note: 'Know what is due, and when',
  },
  {
    id: '03-spending-insights', shot: 'analytics',
    title: 'Understand your spending',
    copy: 'Explore recurring costs and spending trends before deciding what stays.',
    note: 'Make informed choices, your way',
  },
  {
    id: '04-review-and-remove', shot: 'subscription-detail',
    title: 'Keep what matters. Remove what doesn’t.',
    copy: 'Review billing details, then mark a plan cancelled or delete it yourself.',
    note: 'You stay in control of every change',
  },
  {
    id: '05-usage-reminders', shot: 'usage-reminders',
    title: 'Make each plan count',
    copy: 'Set a personal “still using?” reminder interval for subscriptions you want to review.',
    note: 'A gentle nudge to check in',
  },
  {
    id: '06-reminder-controls', shot: 'notifications',
    title: 'Reminders on your schedule',
    copy: 'Choose renewal and usage reminder times, and switch notifications on or off.',
    note: 'Flexible controls, right in the app',
  },
];

const descriptions = {
  iphone: {
    width: 2622, height: 1206,
    portrait: { x: 1160, y: 50, w: 1380, h: 1106, position: '50% 51%' },
    landscape: { x: 1050, y: 264, w: 1500, h: 690 },
    logoY: 84,
    titleY: 255,
    copyY: 540,
    noteY: 880,
    textW: 860,
    titleSize: 94,
    copySize: 40,
    noteSize: 27,
  },
  ipad: {
    width: 2064, height: 2752,
    screen: { x: 166, y: 515, w: 1732, h: 2309 },
    logoY: 78,
    titleY: 175,
    copyY: 340,
    noteY: 450,
    textW: 1740,
    titleSize: 76,
    copySize: 34,
    noteSize: 24,
  },
};

function escapeHtml(value) {
  return value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}

function htmlFor(page, platform, imageData) {
  const d = descriptions[platform];
  const isIpad = platform === 'ipad';
  const sourceIsPortrait = isIpad || ['subscription-detail', 'usage-reminders', 'notifications'].includes(page.shot);
  const photo = isIpad ? d.screen : (sourceIsPortrait ? {
    ...d.portrait,
    position: page.shot === 'subscription-detail' ? '50% 100%' : page.shot === 'notifications' ? '50% 70%' : '50% 76%',
  } : d.landscape);
  const imgFit = isIpad ? 'contain' : (sourceIsPortrait ? 'cover' : 'contain');
  const objectPosition = sourceIsPortrait && !isIpad ? `object-position:${photo.position};` : '';
  const ipadImageDecoration = isIpad ? 'border:2px solid rgba(182,166,255,.45);border-radius:38px;' : '';
  const screenshot = `<div class="shot" style="left:${photo.x}px;top:${photo.y}px;width:${photo.w}px;height:${photo.h}px;${ipadImageDecoration}"><img src="${imageData}" style="object-fit:${imgFit};${objectPosition}" /></div>`;
  const logo = `<div class="brand" style="top:${d.logoY}px"><span class="brandMark"></span><span>RENEWLIA</span></div>`;
  const copyY = !isIpad && page.id === '04-review-and-remove' ? 620 : d.copyY;
  const copyBlock = isIpad
    ? `<div class="copy ipadCopy" style="top:${d.titleY}px;width:${d.textW}px"><h1 style="font-size:${d.titleSize}px">${escapeHtml(page.title)}</h1><p style="font-size:${d.copySize}px">${escapeHtml(page.copy)}</p></div><div class="note ipadNote" style="top:${d.noteY}px">${escapeHtml(page.note)}</div>`
    : `<div class="copy iphoneCopy" style="top:${d.titleY}px;width:${d.textW}px"><h1 style="font-size:${d.titleSize}px">${escapeHtml(page.title)}</h1><p style="font-size:${d.copySize}px;top:${copyY - d.titleY}px">${escapeHtml(page.copy)}</p></div><div class="note iphoneNote" style="top:${d.noteY}px;width:${d.textW}px">${escapeHtml(page.note)}</div>`;

  return `<!doctype html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:${d.width}px;height:${d.height}px;overflow:hidden}
    body{position:relative;color:#fff;font-family:-apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;background:radial-gradient(ellipse at 80% 12%,rgba(93,39,155,.34),transparent 43%),radial-gradient(ellipse at 8% 100%,rgba(90,39,150,.20),transparent 38%),linear-gradient(140deg,#100a1c 0%,#09070f 66%,#100b1d 100%)}
    body:before{content:"";position:absolute;inset:0;background:linear-gradient(90deg,rgba(7,5,12,.12),transparent 62%);pointer-events:none}
    .brand{position:absolute;left:100px;display:flex;align-items:center;gap:18px;font-size:26px;letter-spacing:6px;font-weight:800;color:#f5f1ff}
    .brandMark{width:42px;height:42px;border-radius:13px;display:inline-block;position:relative;background:linear-gradient(145deg,#16072d,#080611);border:1px solid rgba(173,140,255,.42);box-shadow:0 0 28px rgba(157,108,255,.32)}
    .brandMark:before{content:"";position:absolute;inset:6px;border:3px solid #a47aff;border-radius:50%;box-shadow:0 0 9px rgba(164,122,255,.7)}
    .brandMark:after{content:"";position:absolute;width:7px;height:7px;left:17px;top:17px;border-radius:50%;background:#6ef0bd;box-shadow:0 0 10px #6ef0bd}
    .copy{position:absolute;left:100px;z-index:2}.copy h1{padding:0;margin:0;font-weight:800;line-height:1.06;letter-spacing:-2.5px;text-wrap:balance;color:#fff}.copy p{position:absolute;left:0;margin:0;line-height:1.35;color:#c5bdcf;font-weight:450;max-width:100%}
    .note{position:absolute;left:100px;color:#b5a0ff;font-weight:650;letter-spacing:.5px;z-index:2}.note:before{content:"";display:inline-block;width:35px;height:4px;border-radius:5px;background:#a98aff;vertical-align:middle;margin-right:18px}
    .shot{position:absolute;z-index:1;overflow:hidden;background:#000;box-shadow:0 36px 90px rgba(0,0,0,.48),0 0 0 1px rgba(255,255,255,.13);border-radius:34px}
    .shot img{display:block;width:100%;height:100%}
    .ipadCopy{left:162px;text-align:center}.ipadCopy h1{letter-spacing:-1.5px}.ipadCopy p{position:static;margin:18px auto 0;color:#c6bfd0;line-height:1.35}.ipadNote{left:0;width:100%;text-align:center;font-weight:600}.ipadNote:before{display:none}
  </style></head><body>${logo}${copyBlock}${screenshot}</body></html>`;
}

async function run() {
  await fs.mkdir(path.join(output, 'iphone'), { recursive: true });
  await fs.mkdir(path.join(output, 'ipad'), { recursive: true });
  const browser = await chromium.launch({ headless: true });
  try {
    for (const platform of ['iphone', 'ipad']) {
      const pageContext = await browser.newPage({ viewport: { width: descriptions[platform].width, height: descriptions[platform].height }, deviceScaleFactor: 1 });
      for (const item of pages) {
        const file = path.join(captures, platform, `${item.shot}.png`);
        const imageData = `data:image/png;base64,${(await fs.readFile(file)).toString('base64')}`;
        await pageContext.setContent(htmlFor(item, platform, imageData), { waitUntil: 'load' });
        await pageContext.screenshot({ path: path.join(output, platform, `${item.id}.png`), type: 'png' });
      }
      await pageContext.close();
    }
  } finally {
    await browser.close();
  }
}

run().catch((error) => { console.error(error); process.exit(1); });
