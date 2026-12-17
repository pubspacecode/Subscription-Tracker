import fs from 'node:fs/promises';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const run = promisify(execFile);
const root = process.cwd();
const screenshots = path.resolve(root, '../../Documents/screenshots');
const output = path.join(root, 'assets/catalog/brand-logos');
const scale = 2532 / 2048;
const cropSize = 128;
const cropX = 45;

// Coordinates refer to the 946×2048 preview shown in the supplied screenshots.
// Each asset is a direct crop of the provider mark as it appears in Orbit.
const marks = {
  1596: [
    ['netflix', 515], ['youtube_premium', 684], ['amazon_prime', 855],
    ['disney_plus', 1025], ['hulu', 1195], ['hbo_max', 1365],
    ['apple_tv', 1535], ['paramount_plus', 1705],
  ],
  1597: [
    ['peacock', 433], ['discovery_plus', 605], ['crunchyroll', 777],
    ['espn_plus', 948], ['amazon_kids_plus', 1119], ['f1_tv', 1288],
    ['spotify', 1628], ['apple_music', 1798],
  ],
  1598: [
    ['tidal', 417], ['amazon_music_unlimited', 586], ['deezer', 756],
    ['youtube_music', 926], ['pandora_premium', 1097], ['soundcloud_go_plus', 1266],
    ['xbox_game_pass_ultimate', 1584], ['playstation_plus', 1753],
  ],
  1599: [
    ['nintendo_switch_online', 450], ['ea_play', 620], ['ubisoft_plus', 790],
    ['apple_arcade', 960], ['geforce_now', 1130], ['sync_com', 1470], ['slack', 1758],
  ],
  1600: [
    ['zoom', 245],
    ['lastpass', 416], ['onepassword', 585], ['airtable', 755], ['trello', 925],
    ['asana', 1095], ['monday_com', 1265], ['figma', 1435], ['sketch', 1604], ['miro', 1775],
  ],
  1601: [
    ['canva_pro', 447], ['supernotes', 618], ['microsoft_365', 789],
    ['adobe_creative_cloud', 959], ['notion', 1130], ['evernote', 1300],
    ['todoist', 1470], ['things', 1640], ['omnifocus', 1810],
  ],
  1602: [
    ['fantastical', 420], ['apple_one', 590], ['perplexity_pro', 760],
    ['reddit_premium', 1066], ['x_premium', 1236], ['apple_news_plus', 1547],
  ],
  1603: [
    ['peloton_digital', 500], ['classpass', 670], ['calm', 840], ['headspace', 1010],
    ['noom', 1180], ['weight_watchers', 1350], ['betterhelp', 1520], ['myfitnesspal_premium', 1690],
  ],
  1604: [
    ['fitbit_premium', 435], ['whoop', 605], ['turbo_tax', 920], ['quickbooks', 1090],
    ['robinhood_gold', 1260], ['monzo_plus', 1430], ['revolut', 1600],
  ],
  1605: [
    ['asos_premier', 500], ['codecademy', 840], ['babbel', 1010], ['rosetta_stone', 1180],
    ['busuu_premium', 1350], ['memrise_pro', 1520], ['coursera', 1690],
  ],
  1606: [
    ['masterclass', 440], ['duolingo_plus', 610], ['udemy', 780], ['linkedin_learning', 950],
    ['blinkist', 1120], ['nordvpn', 1460], ['expressvpn', 1630], ['surfshark', 1800],
  ],
  1607: [
    ['audible', 550], ['scribd', 720], ['comcast_xfinity', 890], ['airbnb_plus', 1200],
    ['uber_one', 1370], ['grab_subscription', 1540], ['citymapper_pass', 1710],
  ],
  1608: [
    ['tinder_gold', 550], ['bumble_boost', 720], ['hinge_preferred', 890],
    ['okcupid_premium', 1060], ['eharmony', 1230], ['vodafone_uk', 1510],
  ],
  1609: [
    ['ring_protect', 520], ['nest_aware', 690], ['hey', 990], ['tesla_connectivity', 1450],
    ['chatgpt', 1620], ['midjourney', 1790],
  ],
  1610: [
    ['anthropic_claude', 260], ['jasper_ai', 430], ['replika', 585], ['dropbox', 925],
    ['google_one', 1095], ['icloud_plus', 1265], ['onedrive', 1435], ['box', 1605],
  ],
  1611: [
    ['peloton', 600], ['myfitnesspal', 770], ['strava', 940], ['fitbit_premium', 1110],
    ['nike_training_club', 1280], ['apple_fitness_plus', 1450], ['new_york_times', 1790],
  ],
  1612: [
    ['wall_street_journal', 430], ['washington_post', 600], ['economist', 770],
    ['financial_times', 940], ['bloomberg', 1110], ['doordash_dashpass', 1450],
    ['uber_eats_pass', 1620], ['postmates_unlimited', 1790],
  ],
  1613: [
    ['instacart_express', 430], ['hellofresh', 600], ['blue_apron', 770],
    ['verizon', 1110], ['att_wireless', 1280], ['t_mobile', 1450], ['google_fi', 1620],
    ['mint_mobile', 1790],
  ],
  1614: [
    ['verizon', 425], ['att_wireless', 595], ['t_mobile', 765], ['google_fi', 935],
    ['mint_mobile', 1105], ['patreon', 1280], ['twitch_turbo', 1450],
    ['medium_membership', 1620], ['pocket_premium', 1790],
  ],
};

await fs.mkdir(output, { recursive: true });
let written = 0;
for (const [screenshotId, entries] of Object.entries(marks)) {
  const input = path.join(screenshots, `IMG_${screenshotId}.PNG`);
  for (const [id, previewY] of entries) {
    const top = Math.round(previewY * scale - cropSize / 2);
    const filename = `orbit_${id}.png`;
    await run('sips', [
      '--cropToHeightWidth', String(cropSize), String(cropSize),
      '--cropOffset', String(top), String(cropX), input,
      '--out', path.join(output, filename),
    ]);
    written++;
  }
}
console.log(`Cropped ${written} Orbit logo marks from the supplied screenshots.`);
