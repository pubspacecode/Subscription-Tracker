import fs from 'node:fs/promises';
import path from 'node:path';

const root = process.cwd();
const source = path.join(root, 'research/service_catalog/recurring_provider_candidates.csv');
const outputDir = path.join(root, 'assets/catalog');
await fs.mkdir(outputDir, { recursive: true });
const logoDirectory = path.join(outputDir, 'brand-logos');
const logoAssets = new Set(await fs.readdir(logoDirectory).catch(() => []));

function logoAssetFor(id, fallbackFile) {
  const serviceSlug = id.replace(/^[a-z]{2}-/, '');
  const candidates = [
    `orbit_${id}.png`,
    `orbit_${serviceSlug}.png`,
    `orbit_${serviceSlug.replaceAll('-', '_')}.png`,
    `orbit_${serviceSlug.replaceAll('_', '-')}.png`,
  ];
  for (const candidate of candidates) {
    if (logoAssets.has(candidate)) return `assets/catalog/brand-logos/${candidate}`;
  }
  return fallbackFile ? `assets/catalog/brand-logos/${fallbackFile}` : undefined;
}

function parseCsv(text) {
  const rows = [];
  let row = [], cell = '', quoted = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') { cell += '"'; i++; }
      else if (ch === '"') quoted = false;
      else cell += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') { row.push(cell); cell = ''; }
    else if (ch === '\n') { row.push(cell); rows.push(row); row = []; cell = ''; }
    else if (ch !== '\r') cell += ch;
  }
  if (cell || row.length) { row.push(cell); rows.push(row); }
  const [headers, ...values] = rows;
  return values.filter(r => r.some(Boolean)).map(r => Object.fromEntries(headers.map((h, i) => [h, r[i] ?? ''])));
}

const countryRows = parseCsv(await fs.readFile(source, 'utf8'));
const providerGroups = new Map();
for (const row of countryRows) {
  const key = `${row.country_code}:${row.display_name.toLowerCase()}`;
  const existing = providerGroups.get(key);
  if (existing) {
    if (!existing.categoryIds.includes(row.category_id)) existing.categoryIds.push(row.category_id);
  } else {
    const id = `${row.country_code.toLowerCase()}-${row.display_name.toLowerCase().replace(/[^a-z0-9]+/g, '-')}`.replace(/-$/, '');
    providerGroups.set(key, {
      id,
      name: row.display_name,
      countryCode: row.country_code,
      categoryIds: [row.category_id],
      keywords: [row.display_name],
      officialUrl: row.official_url,
      ...(logoAssetFor(id) ? { logoAssetPath: logoAssetFor(id) } : {}),
    });
  }
}
const providers = [...providerGroups.values()].map(row => ({
  ...row,
  categoryId: row.categoryIds[0],
  categoryIds: undefined,
}));

const globalServices = [
  ['netflix','Netflix','video_streaming'],
  ['youtube_premium','YouTube Premium','video_streaming'],
  ['amazon_prime','Amazon Prime Video','video_streaming'],
  ['disney_plus','Disney+','video_streaming'],
  ['hulu','Hulu','video_streaming'],
  ['hbo_max','Max','video_streaming'],
  ['apple_tv','Apple TV+','video_streaming'],
  ['spotify','Spotify','music_streaming'],
  ['apple_music','Apple Music','music_streaming'],
  ['google_one','Google One','cloud_storage_backup'],
  ['dropbox','Dropbox','cloud_storage_backup'],
  ['icloud_plus','iCloud+','cloud_storage_backup'],
  ['slack','Slack','productivity_software'],
  ['zoom','Zoom','productivity_software'],
  ['chatgpt','ChatGPT Plus','ai_tools'],
  ['github','GitHub Copilot','ai_tools'],
  ['microsoft_365','Microsoft 365','productivity_software'],
  ['adobe_creative_cloud','Adobe Creative Cloud','creative_software'],
  ['crunchyroll','Crunchyroll','video_streaming'],
  ['apple_arcade','Apple Arcade','gaming'],
  ['paramount_plus','Paramount+','video_streaming'],
  ['discovery_plus','Discovery+','video_streaming'],
  ['amazon_kids_plus','Amazon Kids+','video_streaming'],
  ['f1_tv','F1 TV','sports_streaming'],
  ['tidal','Tidal','music_streaming'],
  ['amazon_music_unlimited','Amazon Music Unlimited','music_streaming'],
  ['deezer','Deezer','music_streaming'],
  ['youtube_music','YouTube Music','music_streaming'],
  ['pandora_premium','Pandora Premium','music_streaming'],
  ['soundcloud_go_plus','SoundCloud Go+','music_streaming'],
  ['xbox_game_pass_ultimate','Xbox Game Pass Ultimate','gaming'],
  ['playstation_plus','PlayStation Plus','gaming'],
  ['nintendo_switch_online','Nintendo Switch Online','gaming'],
  ['ea_play','EA Play','gaming'],
  ['ubisoft_plus','Ubisoft+','gaming'],
  ['geforce_now','GeForce Now','gaming'],
  ['sync_com','Sync.com','cloud_storage_backup'],
  ['lastpass','LastPass','security_privacy'],
  ['onepassword','1Password','security_privacy'],
  ['airtable','Airtable','productivity_software'],
  ['trello','Trello','productivity_software'],
  ['asana','Asana','productivity_software'],
  ['monday_com','Monday.com','productivity_software'],
  ['figma','Figma','creative_software'],
  ['sketch','Sketch','creative_software'],
  ['miro','Miro','productivity_software'],
  ['canva_pro','Canva Pro','creative_software'],
  ['supernotes','Supernotes','productivity_software'],
  ['notion','Notion','productivity_software'],
  ['evernote','Evernote','productivity_software'],
  ['todoist','Todoist','productivity_software'],
  ['things','Things','productivity_software'],
  ['omnifocus','OmniFocus','productivity_software'],
  ['bear','Bear','productivity_software'],
  ['ulysses','Ulysses','productivity_software'],
  ['fantastical','Fantastical','productivity_software'],
  ['apple_one','Apple One','productivity_software'],
  ['perplexity_pro','Perplexity Pro','ai_tools'],
  ['reddit_premium','Reddit Premium','social_membership'],
  ['x_premium','X Premium','social_membership'],
  ['apple_news_plus','Apple News+','news_magazines'],
  ['new_york_times','New York Times','news_magazines'],
  ['wall_street_journal','Wall Street Journal','news_magazines'],
  ['washington_post','Washington Post','news_magazines'],
  ['economist','The Economist','news_magazines'],
  ['financial_times','Financial Times','news_magazines'],
  ['bloomberg','Bloomberg','news_magazines'],
  ['peloton_digital','Peloton Digital','fitness_membership'],
  ['classpass','ClassPass','fitness_membership'],
  ['calm','Calm','wellness_subscription'],
  ['headspace','Headspace','wellness_subscription'],
  ['noom','Noom','wellness_subscription'],
  ['weight_watchers','Weight Watchers','wellness_subscription'],
  ['betterhelp','BetterHelp','telehealth_therapy'],
  ['myfitnesspal_premium','MyFitnessPal Premium','fitness_membership'],
  ['fitbit_premium','Fitbit Premium','fitness_membership'],
  ['whoop','Whoop','fitness_membership'],
  ['patreon','Patreon','creator_membership'],
  ['twitch_turbo','Twitch Turbo','video_streaming'],
  ['medium_membership','Medium Membership','news_magazines'],
  ['pocket_premium','Pocket Premium','productivity_software'],
  ['nordvpn','NordVPN','security_privacy'],
  ['expressvpn','ExpressVPN','security_privacy'],
  ['surfshark','Surfshark','security_privacy'],
  ['audible','Audible','books_audiobooks'],
  ['scribd','Scribd','books_audiobooks'],
  ['tesla_connectivity','Tesla Connectivity','automotive_services'],
  ['anthropic_claude','Anthropic Claude','ai_tools'],
  ['midjourney','Midjourney','ai_tools'],
  ['jasper_ai','Jasper AI','ai_tools'],
  ['replika','Replika','ai_tools'],
  ['onedrive','OneDrive','cloud_storage_backup'],
  ['box','Box','cloud_storage_backup'],
  ['peloton','Peloton','fitness_membership'],
  ['strava','Strava','fitness_membership'],
  ['nike_training_club','Nike Training Club','fitness_membership'],
  ['apple_fitness_plus','Apple Fitness+','fitness_membership'],
  ['myfitnesspal','MyFitnessPal','fitness_membership'],
  ['codecademy','Codecademy','education_apps'],
  ['babbel','Babbel','education_apps'],
  ['rosetta_stone','Rosetta Stone','education_apps'],
  ['busuu_premium','Busuu Premium','education_apps'],
  ['memrise_pro','Memrise Pro','education_apps'],
  ['coursera','Coursera','education_apps'],
  ['skillshare','Skillshare','education_apps'],
  ['masterclass','MasterClass','education_apps'],
  ['duolingo_plus','Duolingo Plus','education_apps'],
  ['udemy','Udemy','education_apps'],
  ['linkedin_learning','LinkedIn Learning','education_apps'],
  ['blinkist','Blinkist','books_audiobooks'],
  ['turbo_tax','TurboTax','business_saas'],
  ['quickbooks','QuickBooks','business_saas'],
  ['robinhood_gold','Robinhood Gold','investment_contribution'],
  ['revolut','Revolut','bank_account_fee'],
  ['airbnb_plus','Airbnb Plus','travel_membership'],
  ['uber_one','Uber One','food_delivery_membership'],
  ['ring_protect','Ring Protect','home_security'],
  ['nest_aware','Nest Aware','home_security'],
  ['hey','Hey','productivity_software'],
  ['home_chef','Home Chef','meal_grocery_subscription'],
];
const logoFiles = {
  netflix: 'netflix.png', youtube_premium: 'youtube_premium.png', amazon_prime: 'prime_video.png',
  disney_plus: 'disney_plus.png', hulu: 'hulu.png', hbo_max: 'max.png', apple_tv: 'apple_tv_plus.png',
  spotify: 'spotify.png', apple_music: 'apple_music.png', google_one: 'google_one.png',
  microsoft_365: 'microsoft_365.png',
  adobe_creative_cloud: 'adobe_creative_cloud.png', crunchyroll: 'crunchyroll.png',
  apple_arcade: 'apple_arcade.png', paramount_plus: 'paramount_plus.png',
  discovery_plus: 'discovery_plus_india.png', youtube_music: 'youtube_premium.png',
  apple_one: 'apple_tv_plus.png',
};
const globalRecords = globalServices.map(([id, name, categoryId]) => ({
  id, name, countryCode: null, categoryId,
  keywords: [name, ...(id === 'zoom' ? ['Zoom Pro'] : [])], isGlobal: true,
  ...(logoAssetFor(id, logoFiles[id]) ? { logoAssetPath: logoAssetFor(id, logoFiles[id]) } : {}),
}));

const marketExtras = {
  US: [
    ['peacock','Peacock','video_streaming'],
    ['espn_plus','ESPN+','sports_streaming'],
    ['tinder_gold','Tinder Gold','dating_membership'],
    ['bumble_boost','Bumble Boost','dating_membership'],
    ['hinge_preferred','Hinge Preferred','dating_membership'],
    ['okcupid_premium','OkCupid Premium','dating_membership'],
    ['eharmony','eHarmony','dating_membership'],
    ['doordash_dashpass','DoorDash DashPass','food_delivery_membership'],
    ['postmates_unlimited','Postmates Unlimited','food_delivery_membership'],
    ['instacart_express','Instacart Express','meal_grocery_subscription'],
    ['blue_apron','Blue Apron','meal_grocery_subscription'],
    ['uber_eats_pass','Uber Eats Pass','food_delivery_membership'],
    ['comcast_xfinity','Comcast Xfinity','broadband'],
    ['google_fi','Google Fi','mobile_postpaid'],
    ['mint_mobile','Mint Mobile','mobile_postpaid'],
    ['att_wireless','AT&T Wireless','mobile_postpaid'],
  ],
  GB: [
    ['deliveroo_plus','Deliveroo Plus','food_delivery_membership'],
    ['monzo_plus','Monzo Plus','bank_account_fee'],
    ['asos_premier','ASOS Premier','retail_warehouse_membership'],
    ['citymapper_pass','Citymapper Pass','public_transport_pass'],
  ],
  SG: [
    ['grab_subscription','Grab Subscription','food_delivery_membership'],
    ['foodpanda_pro','foodpanda Pro','food_delivery_membership'],
  ],
};
const byMarket = new Map();
for (const row of providers) {
  const list = byMarket.get(row.countryCode) ?? [];
  list.push(row);
  byMarket.set(row.countryCode, list);
}
for (const [code, rows] of Object.entries(marketExtras)) {
  const list = byMarket.get(code) ?? [];
  for (const [id, name, categoryId] of rows) {
    if (list.some((item) => item.name.toLowerCase() === name.toLowerCase())) continue;
    list.push({
      id: `${code.toLowerCase()}-${id}`, name, countryCode: code, categoryId,
      keywords: [name], officialUrl: '',
      ...(logoAssetFor(id) ? { logoAssetPath: logoAssetFor(id) } : {}),
    });
  }
  byMarket.set(code, list);
}
for (const [code, list] of byMarket) {
  list.sort((a, b) => a.name.localeCompare(b.name) || a.categoryId.localeCompare(b.categoryId));
  await fs.writeFile(path.join(outputDir, `${code}.json`), JSON.stringify(list));
}
await fs.writeFile(path.join(outputDir, 'global.json'), JSON.stringify(globalRecords));
const worldwideByName = new Map();
for (const service of [...globalRecords, ...[...byMarket.values()].flat()]) {
  const key = service.name.trim().toLocaleLowerCase();
  if (!worldwideByName.has(key)) worldwideByName.set(key, service);
}
const worldwideRecords = [...worldwideByName.values()].sort((a, b) =>
  a.name.localeCompare(b.name),
);
await fs.writeFile(
  path.join(outputDir, 'worldwide.json'),
  JSON.stringify(worldwideRecords),
);
await fs.writeFile(path.join(outputDir, 'manifest.json'), JSON.stringify({
  schemaVersion: 1,
  catalogVersion: '2026.10.27.1',
  supportedCountries: [
    ['IN','India','INR'],['US','United States','USD'],['GB','United Kingdom','GBP'],['IE','Ireland','EUR'],
    ['DE','Germany','EUR'],['FR','France','EUR'],['ES','Spain','EUR'],['IT','Italy','EUR'],['NL','Netherlands','EUR'],
    ['SE','Sweden','SEK'],['NO','Norway','NOK'],['DK','Denmark','DKK'],['FI','Finland','EUR'],['CA','Canada','CAD'],
    ['AU','Australia','AUD'],['NZ','New Zealand','NZD'],['SG','Singapore','SGD'],['JP','Japan','JPY'],
    ['KR','South Korea','KRW'],['AE','United Arab Emirates','AED'],
  ].map(([code,name,currencyCode]) => ({ code, name, currencyCode })),
  globalCount: globalRecords.length,
  worldwideCount: worldwideRecords.length,
  marketCounts: Object.fromEntries([
    'IN','US','GB','IE','DE','FR','ES','IT','NL','SE','NO','DK','FI','CA','AU','NZ','SG','JP','KR','AE',
  ].map(code => [code, (byMarket.get(code) ?? []).length])),
}));
for (const code of ['IN','US','GB','IE','DE','FR','ES','IT','NL','SE','NO','DK','FI','CA','AU','NZ','SG','JP','KR','AE']) {
  if (!byMarket.has(code)) await fs.writeFile(path.join(outputDir, `${code}.json`), '[]');
}
console.log(JSON.stringify({ global: globalRecords.length, markets: Object.fromEntries([
  'IN','US','GB','IE','DE','FR','ES','IT','NL','SE','NO','DK','FI','CA','AU','NZ','SG','JP','KR','AE',
].map(code => [code, (byMarket.get(code) ?? []).length])), worldwide: worldwideRecords.length }, null, 2));
