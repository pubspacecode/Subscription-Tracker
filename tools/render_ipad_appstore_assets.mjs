import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const captures = path.join(root, 'build/app_store_capture');
const assetRoot = path.join(root, 'assets/app_store');
const pages = [
  { id: '01-spend-overview', shot: 'home', title: 'Your subscriptions, in one view', copy: 'See monthly spend, active plans and the next bill at a glance.', note: 'A clearer picture of recurring costs' },
  { id: '02-renewal-calendar', shot: 'calendar', title: 'Plan for every renewal', copy: 'See upcoming subscription dates together in one simple calendar.', note: 'Know what is due, and when' },
  { id: '03-spending-insights', shot: 'analytics', title: 'Understand your spending', copy: 'Explore recurring costs and spending trends before deciding what stays.', note: 'Make informed choices, your way' },
  { id: '04-review-and-remove', shot: 'subscription-detail', title: 'Keep what matters. Remove what doesn’t.', copy: 'Review billing details, then mark a plan cancelled or delete it yourself.', note: 'You stay in control of every change' },
  { id: '05-usage-reminders', shot: 'usage-reminders', title: 'Make each plan count', copy: 'Set a personal “still using?” reminder interval for subscriptions you want to review.', note: 'A gentle nudge to check in' },
  { id: '06-reminder-controls', shot: 'notifications', title: 'Reminders on your schedule', copy: 'Choose renewal and usage reminder times, and switch notifications on or off.', note: 'Flexible controls, right in the app' },
];

const status = `<div class="status"><span class="time">9:41</span><span class="icons"><svg viewBox="0 0 34 22"><rect x="1" y="14" width="5" height="7" rx="1"/><rect x="9" y="10" width="5" height="11" rx="1"/><rect x="17" y="6" width="5" height="15" rx="1"/><rect x="25" y="2" width="5" height="19" rx="1"/></svg><svg viewBox="0 0 28 22"><path d="M2 7.5a18 18 0 0 1 24 0L14 20Z"/><path d="M6 11.5a12 12 0 0 1 16 0L14 20Z" fill="#100a1c"/><path d="M10 15a6 6 0 0 1 8 0L14 20Z"/><circle cx="14" cy="19" r="1.4" fill="#100a1c"/></svg><svg class="battery" viewBox="0 0 48 22"><rect x="1" y="2" width="40" height="18" rx="5" fill="none" stroke="currentColor" stroke-width="2"/><rect x="3.5" y="4.5" width="35" height="13" rx="3"/><rect x="43" y="7" width="3" height="8" rx="1.5"/><text x="20.5" y="14.7" text-anchor="middle" font-size="10" font-family="Arial,sans-serif" font-weight="700" fill="#100a1c">100</text></svg></span></div>`;
const brand = '<div class="brand"><span class="mark"></span><span>RENEWLIA</span></div>';
const escapeHtml = (text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

function pageHtml(item, data, orientation) {
  const landscape = orientation === 'landscape';
  const width = landscape ? 2752 : 2064;
  const height = landscape ? 2064 : 2752;
  const screen = landscape
    ? { x: 760, y: 380, w: 1910, h: 1433 }
    : { x: 203, y: 480, w: 1658, h: 2210 };
  const copyMarkup = landscape
    ? `<div class="copy landscape-copy"><h1>${escapeHtml(item.title)}</h1><p>${escapeHtml(item.copy)}</p><div class="note">${escapeHtml(item.note)}</div></div>`
    : `<div class="copy portrait-copy"><h1>${escapeHtml(item.title)}</h1><p>${escapeHtml(item.copy)}</p></div><div class="note portrait-note">${escapeHtml(item.note)}</div>`;
  const brandTop = landscape ? 125 : 102;
  const statusPos = landscape
    ? `top:${screen.y + 26}px;left:${screen.x + 48}px;right:${width - screen.x - screen.w + 48}px;`
    : `top:${screen.y + 24}px;left:${screen.x + 44}px;right:${width - screen.x - screen.w + 44}px;`;
  const markup = `<!doctype html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:${width}px;height:${height}px;overflow:hidden}
    body{position:relative;color:#fff;font-family:-apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;background:radial-gradient(ellipse at 82% 9%,rgba(98,45,166,.38),transparent 42%),radial-gradient(ellipse at 8% 95%,rgba(91,43,159,.2),transparent 38%),linear-gradient(145deg,#100a1c,#09070f 66%,#100b1d)}
    .brand{position:absolute;z-index:2;top:${brandTop}px;left:88px;display:flex;align-items:center;gap:20px;font-size:27px;letter-spacing:6px;font-weight:800;color:#f5f1ff}
    .mark{width:46px;height:46px;border-radius:14px;position:relative;background:linear-gradient(145deg,#16072d,#080611);border:1px solid rgba(173,140,255,.5);box-shadow:0 0 28px rgba(157,108,255,.35)}.mark:before{content:"";position:absolute;inset:7px;border:3px solid #a47aff;border-radius:50%;box-shadow:0 0 9px rgba(164,122,255,.7)}.mark:after{content:"";position:absolute;width:8px;height:8px;left:18px;top:18px;border-radius:50%;background:#6ef0bd;box-shadow:0 0 10px #6ef0bd}
    .status{position:absolute;z-index:4;display:flex;align-items:center;justify-content:space-between;color:#fff;font-size:24px;font-weight:600;line-height:1}.icons{display:flex;gap:10px;align-items:center}.icons svg{display:block;height:25px;fill:currentColor}.icons .battery{width:52px;height:24px}
    .screen{position:absolute;z-index:1;left:${screen.x}px;top:${screen.y}px;width:${screen.w}px;height:${screen.h}px;overflow:hidden;border-radius:30px;background:#000;border:2px solid rgba(182,166,255,.42);box-shadow:0 32px 84px rgba(0,0,0,.52),0 0 48px rgba(121,77,195,.12)}.screen img{display:block;width:100%;height:100%;object-fit:cover;object-position:center}
    .copy{position:absolute;z-index:2;color:#fff}.copy h1{margin:0;font-size:78px;line-height:1.04;letter-spacing:-2px;font-weight:800;text-wrap:balance}.copy p{margin:30px 0 0;color:#c5bdcf;font-size:37px;line-height:1.32;font-weight:450}
    .landscape-copy{left:88px;top:590px;width:580px}.landscape-copy h1{font-size:76px}.landscape-copy p{font-size:35px;margin-top:32px}.note{color:#b5a0ff;font-weight:650;letter-spacing:.4px;font-size:24px}.landscape-copy .note{margin-top:60px}.landscape-copy .note:before,.portrait-note:before{content:"";display:inline-block;width:34px;height:4px;border-radius:5px;background:#a98aff;vertical-align:middle;margin-right:16px}
    .portrait-copy{left:88px;right:88px;top:220px;text-align:center}.portrait-copy h1{font-size:77px}.portrait-copy p{font-size:34px;margin:26px auto 0;max-width:1720px}.portrait-note{position:absolute;z-index:2;top:2714px;left:0;width:100%;text-align:center;font-size:22px}
  </style></head><body>${brand}${copyMarkup}<div class="screen"><img src="${data}" /></div><div class="status" style="${statusPos}">${status.substring(status.indexOf('>') + 1, status.lastIndexOf('</div>'))}</div></body></html>`;
  return { markup, width, height };
}

async function renderSet(browser, dir, targetW, targetH, orientation, captureDir) {
  await fs.mkdir(dir, { recursive: true });
  const baseW = orientation === 'landscape' ? 2752 : 2064;
  const baseH = orientation === 'landscape' ? 2064 : 2752;
  const scale = Math.min(targetW / baseW, targetH / baseH);
  const browserPage = await browser.newPage({ viewport: { width: targetW, height: targetH }, deviceScaleFactor: 1 });
  try {
    for (const item of pages) {
      const data = `data:image/png;base64,${(await fs.readFile(path.join(captureDir, `${item.shot}.png`))).toString('base64')}`;
      const { markup } = pageHtml(item, data, orientation);
      const scaled = markup.replace('</style>', `.canvas{transform:scale(${scale});transform-origin:top left}</style>`);
      const html = scaled.replace('<body>', `<body><div class="canvas" style="position:absolute;inset:0;width:${baseW}px;height:${baseH}px">`).replace('</body>', '</div></body>');
      await browserPage.setContent(html, { waitUntil: 'load' });
      await browserPage.screenshot({ path: path.join(dir, `${item.id}.png`), type: 'png' });
    }
  } finally {
    await browserPage.close();
  }
}

async function run() {
  const browser = await chromium.launch({ headless: true });
  try {
    const portrait = path.join(captures, 'ipad');
    const landscape = path.join(captures, 'ipad_landscape');
    await renderSet(browser, path.join(assetRoot, 'app_preview_frames/ipad/landscape-1600x1200'), 1600, 1200, 'landscape', landscape);
    await renderSet(browser, path.join(assetRoot, 'app_preview_frames/ipad/portrait-1200x1600'), 1200, 1600, 'portrait', portrait);
    await renderSet(browser, path.join(assetRoot, 'screenshots/ipad-2732x2048'), 2732, 2048, 'landscape', landscape);
    await renderSet(browser, path.join(assetRoot, 'screenshots/ipad-2048x2732'), 2048, 2732, 'portrait', portrait);
    await renderSet(browser, path.join(assetRoot, 'screenshots/ipad-2752x2064'), 2752, 2064, 'landscape', landscape);
    await renderSet(browser, path.join(assetRoot, 'screenshots/ipad'), 2064, 2752, 'portrait', portrait);
  } finally {
    await browser.close();
  }
}

run().catch((error) => { console.error(error); process.exit(1); });
