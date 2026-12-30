// Checks Sparkle's published security advisories against the Sparkle version in project.yml and the one in
// the newest release, which is what users have. GitHub can't alert us itself: Dependabot can't read
// project.yml, and Sparkle's advisories aren't always in GitHub's database. Fails if an advisory was fixed in
// a newer version than either, if its fixed version is missing, unreadable or carries a note, or if the list
// or the release can't be read, so nothing is passed unseen.
// Run by sparkle-advisories.yml; also works locally: node scripts/check-sparkle-advisories.mjs
// To try other versions instead: node scripts/check-sparkle-advisories.mjs <version> [<version> ...]
import { readFile } from 'node:fs/promises';

// Advisories that don't affect this app, so they stop failing the check: 'GHSA-…': 'why it doesn't apply'.
// The log says when an entry can be removed.
const ignored = {
  'GHSA-gcjm-h3jh-p2vc': 'Only affects updates delivered as a .pkg installer. Ours are the app in a zip, and we never signed a .pkg.',
};

const api = 'https://api.github.com/';
const knownAdvisories = 9; // published by December 30, 2026; a shorter list means some are missing
const attempts = 3;
const waitMinutes = Number(process.env.WAIT_MINUTES ?? 5);

// The log is shown as is, so text from an advisory is kept on one line (GitHub reads lines that start with "::").
const oneLine = value => String(value ?? '').replace(/[\s\p{Cc}]+/gu, ' ').trim().slice(0, 300);

// "2.11", "2.11.2" or "2.11.0-beta.2"; undefined for anything else.
function parseVersion(text) {
  const match = /^v?(\d+)\.(\d+)(?:\.(\d+))?(?:-([0-9a-z.-]+))?$/i.exec(text.trim());
  return match && { numbers: [match[1], match[2], match[3] ?? 0].map(Number), beta: match[4]?.split('.') };
}

// Below 0 if a is older than b. A beta is older than its release, as in Semantic Versioning.
function compare(a, b) {
  for (let i = 0; i < 3; i++) if (a.numbers[i] !== b.numbers[i]) return a.numbers[i] - b.numbers[i];
  if (!a.beta || !b.beta) return (a.beta ? 0 : 1) - (b.beta ? 0 : 1);
  for (let i = 0; i < Math.max(a.beta.length, b.beta.length); i++) {
    const [x, y] = [a.beta[i], b.beta[i]];
    if (x === y) continue;
    if (x === undefined || y === undefined) return x === undefined ? -1 : 1;
    const [xIsNumber, yIsNumber] = [x, y].map(part => /^\d+$/.test(part));
    if (xIsNumber && yIsNumber) { if (Number(x) !== Number(y)) return Number(x) - Number(y); continue; }
    if (xIsNumber !== yIsNumber) return xIsNumber ? -1 : 1;
    return x < y ? -1 : 1;
  }
  return 0;
}

// The fixed version is free text, such as "2.11.2", "1.27.3, 2.0.1" or "2.11 (and follow mitigations section)".
// Apart from notes in parentheses it must be versions only. The newest one counts.
function fixedVersion(text) {
  const parts = text.replace(/\([^()]*\)/g, ' ').split(',').map(part => parseVersion(part.replace(/^\s*>=/, '')));
  return parts.every(Boolean) ? parts.sort(compare).at(-1) : undefined;
}

// Why this advisory needs attention, or undefined if our version has the fix.
function problem(advisory, ours) {
  const entries = advisory.vulnerabilities;
  if (!Array.isArray(entries) || entries.length === 0) return 'lists no versions, so read the advisory';
  const problems = entries.map(entry => {
    const text = oneLine(entry?.patched_versions);
    if (!text) return 'names no fixed version, so read the advisory';
    const fixed = fixedVersion(text);
    if (!fixed) return `has a fixed version that can't be read ("${text}"), so read the advisory`;
    if (compare(ours, fixed) < 0) return `fixed in ${text}`;
    // We have the version, but a note can mean that isn't enough.
    if (text.includes('(')) return `has a note with its fixed version ("${text}"), so read the advisory`;
    return undefined;
  });
  return [...new Set(problems.filter(Boolean))].join('; ') || undefined;
}

async function get(url, headers) {
  // The token must not go anywhere else, and no other address has the real list.
  if (!url.startsWith(api)) throw new Error(`unexpected address ${oneLine(url)}`);
  const response = await fetch(url, {
    headers: { Accept: 'application/vnd.github+json', ...headers }, signal: AbortSignal.timeout(30_000),
  });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response;
}

async function getAdvisories(headers) {
  const all = [];
  for (let url = `${api}repos/sparkle-project/Sparkle/security-advisories?per_page=100`; url;) {
    const response = await get(url, headers);
    const page = await response.json();
    if (!Array.isArray(page)) throw new Error('the answer is not a list');
    all.push(...page);
    url = /<([^>]+)>;\s*rel="next"/.exec(response.headers.get('link') ?? '')?.[1];
  }
  if (all.length < knownAdvisories) throw new Error(`only ${all.length} advisories, expected at least ${knownAdvisories}`);
  if (!all.every(advisory => /^GHSA(-[0-9a-z]{4}){3}$/.test(advisory?.ghsa_id))) throw new Error('an entry has no GHSA ID');
  return all;
}

// The newest release's tag and the Sparkle version it was built with.
async function getRelease(headers) {
  const repo = `${api}repos/${process.env.GITHUB_REPOSITORY ?? 'desktop-postcard/desktop-postcard'}`;
  const tag = (await (await get(`${repo}/releases/latest`, headers)).json())?.tag_name;
  if (typeof tag !== 'string' || !tag) throw new Error('the release has no tag');
  const project = await get(`${repo}/contents/project.yml?ref=${encodeURIComponent(`refs/tags/${tag}`)}`,
    { ...headers, Accept: 'application/vnd.github.raw+json' });
  return { name: `release ${oneLine(tag)}`, version: pinnedVersion(await project.text()) };
}

// GitHub allows few requests without a token from its shared runners, but may refuse this token, or show it
// an empty list, for another project's advisories. So whatever goes wrong with the token is tried without it.
async function withOrWithoutToken(work) {
  const token = process.env.GITHUB_TOKEN;
  if (token) {
    try {
      return await work({ Authorization: `Bearer ${token}` });
    } catch (error) {
      console.log(`With the token: ${oneLine(error.message)}. Trying without it.`);
    }
  }
  return work({});
}

async function withRetries(what, work) {
  for (let attempt = 1; ; attempt++) {
    try {
      return await withOrWithoutToken(work);
    } catch (error) {
      console.log(`${what}, attempt ${attempt} failed: ${oneLine(error.message)}`);
      if (attempt === attempts) throw new Error(`Couldn't get ${what}, so nothing was checked: ${oneLine(error.message)}.`);
      await new Promise(resolve => setTimeout(resolve, waitMinutes * 60_000));
    }
  }
}

function pinnedVersion(project) {
  const version = /^ {2}Sparkle:\r?\n(?: {4}.*\r?\n)*? {4}exactVersion: *["']?([^\s"'#]+)/m.exec(project)?.[1];
  if (!version) throw new Error("no exactVersion for Sparkle in project.yml");
  return version;
}

const fail = message => {
  console.log(process.env.GITHUB_ACTIONS ? `::error title=Sparkle advisories::${message}` : `FAILED: ${message}`);
  process.exitCode = 1;
};

try {
  for (const [id, reason] of Object.entries(ignored)) {
    if (!reason?.trim()) throw new Error(`${id} is on the ignore list without a reason.`);
  }
  const given = process.argv.slice(2);
  const project = given.length ? undefined : await readFile(new URL('../project.yml', import.meta.url), 'utf8');
  const [advisories, release] = await Promise.all([
    withRetries("Sparkle's advisories", getAdvisories),
    given.length ? undefined : withRetries('the newest release', getRelease),
  ]);
  const places = given.length
    ? given.map(version => ({ name: 'given version', version }))
    : [{ name: 'project.yml', version: pinnedVersion(project) }, release];
  for (const place of places) {
    place.parsed = parseVersion(place.version);
    if (!place.parsed) throw new Error(`Couldn't read the Sparkle version in ${place.name}: "${oneLine(place.version)}".`);
    console.log(`${place.name}: Sparkle ${place.version}`);
  }

  console.log(`${advisories.length} published advisories`);
  const stillNeeded = new Set();
  const failedPlaces = new Set();
  for (const advisory of advisories) {
    const id = advisory.ghsa_id;
    const found = advisory.withdrawn_at ? [] : places
      .map(place => ({ place, why: problem(advisory, place.parsed) })).filter(({ why }) => why);
    const details = found.map(({ place, why }) => `${place.name} (Sparkle ${place.version}): ${why}`).join('. ');
    if (found.length === 0) {
      console.log(`${id}: ${advisory.withdrawn_at ? 'withdrawn' : 'OK'}`);
    } else if (Object.hasOwn(ignored, id)) {
      stillNeeded.add(id);
      console.log(`${id}: ignored. ${details}. Reason: ${ignored[id]}`);
    } else {
      for (const { place } of found) failedPlaces.add(place);
      fail(`${id}, severity ${oneLine(advisory.severity) || 'not given'}. ${details}. `
        + `${oneLine(advisory.summary)} https://github.com/sparkle-project/Sparkle/security/advisories/${id}`);
    }
  }
  for (const id of Object.keys(ignored)) {
    if (!stillNeeded.has(id)) console.log(`${id}: can be removed from the ignore list`);
  }
  if (failedPlaces.size > 0) {
    console.log(release && failedPlaces.size === 1 && failedPlaces.has(release)
      ? 'project.yml is fine, but users still have the older Sparkle until the next release.'
      : 'Update Sparkle in project.yml and appcast.yml, then release.');
    console.log('If an advisory does not affect this app, add it to the ignore list in scripts/check-sparkle-advisories.mjs with the reason.');
  }
} catch (error) {
  fail(oneLine(error.message));
}
