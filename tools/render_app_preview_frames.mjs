import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const output = path.join(root, 'assets/app_store/app_preview_frames');
const portraitCapture = path.join(root, 'build/app_store_capture/iphone_portrait');
const landscapeSource = path.join(root, 'assets/app_store/screenshots/iphone');

const pages = [
  { id: '01-spend-overview', shot: 'home', title: 'Your subscriptions, in one view', copy: 'See monthly spend, active plans and the next bill at a glance.', note: 'A clearer picture of recurring costs' },
  { id: '02-renewal-calendar', shot: 'calendar', title: 'Plan for every renewal', copy: 'See upcoming subscription dates together in one simple calendar.', note: 'Know what is due, and when' },
  { id: '03-spending-insights', shot: 'analytics', title: 'Understand your spending', copy: 'Explore recurring costs and spending trends before deciding what stays.', note: 'Make informed choices, your way' },
  { id: '04-review-and-remove', shot: 'subscription-detail', title: 'Keep what matters. Remove what doesn’t.', copy: 'Review billing details, then mark a plan cancelled or delete it yourself.', note: 'You stay in control of every change' },
  { id: '05-usage-reminders', shot: 'usage-reminders', title: 'Make each plan count', copy: 'Set a personal “still using?” reminder interval for subscriptions you want to review.', note: 'A gentle nudge to check in' },
  { id: '06-reminder-controls', shot: 'notifications', title: 'Reminders on your schedule', copy: 'Choose renewal and usage reminder times, and switch notifications on or off.', note: 'Flexible controls, right in the app' },
];

const escapeHtml = (text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const brand = '<div class="brand"><span class="mark"></span><span>RENEWLIA</span></div>';
const statusBar = `<div class="status"><span class="time">9:41</span><span class="indicators"><svg viewBox="0 0 34 22" aria-hidden="true"><rect x="1" y="14" width="5" height="7" rx="1"/><rect x="9" y="10" width="5" height="11" rx="1"/><rect x="17" y="6" width="5" height="15" rx="1"/><rect x="25" y="2" width="5" height="19" rx="1"/></svg><svg viewBox="0 0 28 22" aria-hidden="true"><path d="M2 7.5a18 18 0 0 1 24 0L14 20Z"/><path d="M6 11.5a12 12 0 0 1 16 0L14 20Z" fill="#120d1c"/><path d="M10 15a6 6 0 0 1 8 0L14 20Z"/><circle cx="14" cy="19" r="1.4" fill="#120d1c"/></svg><svg viewBox="0 0 48 22" aria-hidden="true"><rect x="1" y="2" width="40" height="18" rx="5" fill="none" stroke="currentColor" stroke-width="2"/><rect x="3.5" y="4.5" width="35" height="13" rx="3"/><rect x="43" y="7" width="3" height="8" rx="1.5"/><text x="20.5" y="14.7" text-anchor="middle" font-size="10" font-family="Arial,sans-serif" font-weight="700" fill="#120d1c">100</text></svg></span></div>`;

function portraitHtml(item, data) {
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:886px;height:1920px;overflow:hidden}
    body{position:relative;color:#fff;font-family:-apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;background:radial-gradient(ellipse at 80% 8%,rgba(98,45,166,.42),transparent 42%),radial-gradient(ellipse at 10% 90%,rgba(91,43,159,.22),transparent 38%),linear-gradient(145deg,#100a1c,#09070f 68%,#100b1d)}
    .status{position:absolute;z-index:4;left:120px;right:120px;top:377px;display:flex;align-items:center;justify-content:space-between;color:#fff;font-size:21px;font-weight:600;line-height:1}.indicators{display:flex;gap:8px;align-items:center}.indicators svg{display:block;height:20px;fill:currentColor}.indicators svg:last-child{width:45px;height:20px}
    .brand{position:absolute;top:66px;left:56px;display:flex;align-items:center;gap:15px;font-size:19px;letter-spacing:4px;font-weight:800;color:#f5f1ff}
    .mark{width:34px;height:34px;border-radius:11px;position:relative;background:linear-gradient(145deg,#16072d,#080611);border:1px solid rgba(173,140,255,.5);box-shadow:0 0 24px rgba(157,108,255,.35)}
    .mark:before{content:"";position:absolute;inset:5px;border:2.5px solid #a47aff;border-radius:50%;box-shadow:0 0 8px rgba(164,122,255,.7)}
    .mark:after{content:"";position:absolute;width:6px;height:6px;left:13px;top:13px;border-radius:50%;background:#6ef0bd;box-shadow:0 0 8px #6ef0bd}
    h1{position:absolute;top:134px;left:56px;right:56px;margin:0;font-size:54px;line-height:1.04;letter-spacing:-1.7px;font-weight:800;text-wrap:balance;color:#fff}
    p{position:absolute;top:272px;left:58px;right:58px;margin:0;font-size:24px;line-height:1.32;color:#c5bdcf;font-weight:450}
    .shot{position:absolute;left:93px;top:362px;width:700px;height:1513px;overflow:hidden;border-radius:34px;background:#050409;border:1px solid rgba(182,166,255,.45);box-shadow:0 28px 75px rgba(0,0,0,.48),0 0 40px rgba(121,77,195,.12)}
    .shot img{display:block;width:100%;height:100%;object-fit:cover;object-position:50% 50%}
    .footer{position:absolute;left:0;right:0;bottom:16px;text-align:center;color:#b5a0ff;font-weight:650;font-size:16px;letter-spacing:.3px;text-shadow:0 2px 12px #09070f}
    .footer:before{content:"";display:inline-block;width:24px;height:3px;border-radius:4px;background:#a98aff;vertical-align:middle;margin-right:12px}
  </style></head><body>${statusBar}${brand}<h1>${escapeHtml(item.title)}</h1><p>${escapeHtml(item.copy)}</p><div class="shot"><img src="${data}" /></div><div class="footer">${escapeHtml(item.note)}</div></body></html>`;
}

function landscapeHtml(data, width = 1920, height = 886) {
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:${width}px;height:${height}px;overflow:hidden}
    body{position:relative;display:flex;align-items:center;justify-content:center;background:radial-gradient(ellipse at 80% 12%,rgba(93,39,155,.34),transparent 43%),radial-gradient(ellipse at 8% 100%,rgba(90,39,150,.20),transparent 38%),linear-gradient(140deg,#100a1c 0%,#09070f 66%,#100b1d 100%)}
    img{display:block;width:${width}px;height:${height}px;object-fit:fill}.status{position:absolute;z-index:4;top:16px;left:56px;right:56px;display:flex;align-items:center;justify-content:space-between;color:#fff;font:600 18px/1 -apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif}.indicators{display:flex;gap:7px;align-items:center}.indicators svg{display:block;height:18px;fill:currentColor}.indicators svg:last-child{width:43px;height:19px}
  </style></head><body>${statusBar}<img src="${data}" /></body></html>`;
}

async function run() {
  const landscapeDir = path.join(output, 'landscape-1920x886');
  const portraitDir = path.join(output, 'portrait-886x1920');
  await fs.mkdir(landscapeDir, { recursive: true });
  await fs.mkdir(portraitDir, { recursive: true });
  const browser = await chromium.launch({ headless: true });
  try {
    const landscapePage = await browser.newPage({ viewport: { width: 1920, height: 886 }, deviceScaleFactor: 1 });
    for (const item of pages) {
      const data = `data:image/png;base64,${(await fs.readFile(path.join(landscapeSource, `${item.id}.png`))).toString('base64')}`;
      await landscapePage.setContent(landscapeHtml(data), { waitUntil: 'load' });
      await landscapePage.screenshot({ path: path.join(landscapeDir, `${item.id}.png`), type: 'png' });
    }
    await landscapePage.close();

    const storeScreenshotDir = path.join(root, 'assets/app_store/screenshots/iphone');
    const storeShotPage = await browser.newPage({ viewport: { width: 2622, height: 1206 }, deviceScaleFactor: 1 });
    for (const item of pages) {
      const file = path.join(storeScreenshotDir, `${item.id}.png`);
      const data = `data:image/png;base64,${(await fs.readFile(file)).toString('base64')}`;
      await storeShotPage.setContent(landscapeHtml(data, 2622, 1206), { waitUntil: 'load' });
      await storeShotPage.screenshot({ path: file, type: 'png' });
    }
    await storeShotPage.close();

    const portraitPage = await browser.newPage({ viewport: { width: 886, height: 1920 }, deviceScaleFactor: 1 });
    for (const item of pages) {
      const data = `data:image/png;base64,${(await fs.readFile(path.join(portraitCapture, `${item.shot}.png`))).toString('base64')}`;
      await portraitPage.setContent(portraitHtml(item, data), { waitUntil: 'load' });
      await portraitPage.screenshot({ path: path.join(portraitDir, `${item.id}.png`), type: 'png' });
    }
    await portraitPage.close();
  } finally {
    await browser.close();
  }
}

run().catch((error) => { console.error(error); process.exit(1); });
