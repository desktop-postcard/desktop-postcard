// Checks that the two image services still answer in the layout SpotlightSource.swift and
// BingSource.swift expect. Sends the same requests as the app, for US images (and German ones for
// Bing, which the app combines from many regions), with nothing about the computer or the user. Tries up to three times, five minutes apart, so a short outage passes.
// Run by live-check.yml; also works locally: node scripts/check-services.mjs

const spotlightURL = 'https://fd.api.iris.microsoft.com/v4/api/selection'
  + '?placement=88000820&bcnt=4&country=US&locale=en-US&fmt=json';
const bingURL = market => 'https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=8&mkt=' + market;

async function getJSON(url) {
  const response = await fetch(url, { cache: 'no-store' });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

const isLink = value => typeof value === 'string' && value.startsWith('https://');

async function checkSpotlight() {
  const body = await getJSON(spotlightURL);
  const entries = body?.batchrsp?.items;
  if (!Array.isArray(entries) || entries.length === 0) throw new Error('no batchrsp.items');
  // Each entry's "item" is a JSON document encoded as a string.
  const ads = entries.map(entry => {
    try { return JSON.parse(entry.item).ad; } catch { return undefined; }
  });
  const usable = ads.filter(ad => isLink(ad?.landscapeImage?.asset));
  if (usable.length === 0) throw new Error('no item has ad.landscapeImage.asset');
  return `${usable.length} of ${entries.length} images usable`;
}

// The app matches a photo across regions by the name between "OHR." and the first "_" in urlbase.
const bingName = urlbase => urlbase.match(/OHR\.([^_]+)_/)?.[1];

async function checkBing(market) {
  const body = await getJSON(bingURL(market));
  const images = body?.images;
  if (!Array.isArray(images) || images.length === 0) throw new Error('no images');
  const usable = images.filter(image =>
    typeof image.startdate === 'string'
    && typeof image.urlbase === 'string' && image.urlbase.startsWith('/')
    && typeof image.copyright === 'string');
  if (usable.length === 0) throw new Error('no image has startdate, urlbase and copyright');
  if (!usable.every(image => bingName(image.urlbase))) throw new Error('a urlbase has no OHR.<name>_ part');
  // The app skips images with "wp": false (not for wallpaper). If the flag disappears, that check stops working.
  if (!images.some(image => typeof image.wp === 'boolean')) throw new Error('no image has the wp flag');
  const withheld = images.filter(image => image.wp === false).length;
  return `${usable.length} of ${images.length} images usable, ${withheld} not for wallpaper`;
}

const checks = {
  'Windows Spotlight': checkSpotlight,
  'Bing (en-US)': () => checkBing('en-US'),
  'Bing (de-DE)': () => checkBing('de-DE'),
};
const attempts = 3;
const waitMinutes = Number(process.env.WAIT_MINUTES ?? 5);
let failed = false;

for (const [name, check] of Object.entries(checks)) {
  for (let attempt = 1; ; attempt++) {
    try {
      console.log(`${name}: OK, ${await check()}`);
      break;
    } catch (error) {
      console.log(`${name}: attempt ${attempt} failed: ${error.message}`);
      if (attempt === attempts) { failed = true; break; }
      await new Promise(resolve => setTimeout(resolve, waitMinutes * 60_000));
    }
  }
}

if (failed) {
  console.log('A service no longer answers the way the app expects. See SpotlightSource.swift or BingSource.swift.');
  process.exit(1);
}
