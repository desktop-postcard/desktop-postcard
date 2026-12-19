// Builds the website (desktoppostcard.com) into an output folder: a copy of site/, plus pages made from
// the Markdown in docs/: the user guide (/guide/), the privacy policy (/privacy/) and support (/support/).
// The pages reuse site/index.html's styles, header, footer and theme switch, so they always match the site.
// Run by .github/workflows/website.yml, or locally to preview:
//   MARKED=<folder of the marked package> node scripts/build-site.mjs <output folder> [version]
// GUIDE_DOCS can name another docs/ folder for the guide (the workflow uses the latest release's, so the
// guide matches the downloads); privacy and support always come from this checkout (main), so a change
// to them goes live without waiting for a release. marked (MIT) is installed only for this step.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const out = process.argv[2], version = process.argv[3] || '0.0.0';
if (!out) { console.error('usage: node scripts/build-site.mjs <output folder> [version]'); process.exit(1); }
const markedDir = process.env.MARKED || 'node_modules/marked';
const { Marked } = await import(pathToFileURL(path.join(markedDir, 'lib/marked.esm.js')).href);

const root = path.resolve(import.meta.dirname, '..');
const guideDocs = process.env.GUIDE_DOCS || path.join(root, 'docs');

// The home page, with the version filled in
fs.cpSync(path.join(root, 'site'), out, { recursive: true });
const homeFile = path.join(out, 'index.html');
const site = fs.readFileSync(homeFile, 'utf8').replaceAll('__VERSION__', version);
if (site.includes('__VERSION__')) throw new Error('version placeholder left');
fs.writeFileSync(homeFile, site);

const between = (s, a, b) => { const i = s.indexOf(a), j = s.indexOf(b, i); if (i < 0 || j < 0) throw new Error(`site/index.html: no ${a}…${b}`); return s.slice(i, j + b.length); };
// Pieces of the home page, with links made to work one folder down (/guide/, /privacy/, /support/)
const oneDown = (html, here) => html
  .replace(/href="#"/g, 'href="../"')
  .replace(/href="#(?!main")([^"]+)"/g, 'href="../#$1"') // #main stays: each page has its own <main id="main"> for "Skip to content"
  .replace(/src="images\//g, 'src="../images/')
  .replace(/href="(guide|privacy|support)\/"/g, (m, p) => (p === here ? 'href="./" aria-current="page"' : `href="../${p}/"`));
const style = between(site, '<style>', '</style>');
const theme = between(site, '  // Light / dark switch', '  })();');
const preTheme = between(site, '<script>try {', '</script>');
const docStyle = `
  /* Pages made from docs/ (scripts/build-site.mjs) */
  .page { padding-top: 48px; padding-bottom: 96px; }
  .doc { max-width: 72ch; }
  .doc h1 { font-size: clamp(32px, 4vw, 44px); line-height: 1.1; letter-spacing: -.02em; margin: 0 0 20px; max-width: none; text-align: left; }
  .doc h2 { font-size: 26px; letter-spacing: -.01em; margin: 56px 0 14px; scroll-margin-top: 88px; }
  .doc h3 { font-size: 19px; margin: 32px 0 10px; scroll-margin-top: 88px; }
  .doc ul, .doc ol { padding-left: 22px; }
  .doc li { margin: 4px 0; }
  .doc code { font: 13.5px/1.4 ui-monospace, "SF Mono", Consolas, monospace; background: var(--bg-soft); border: 1px solid var(--line); border-radius: 6px; padding: 1px 5px; overflow-wrap: anywhere; }
  .doc table { border-collapse: collapse; width: 100%; margin: 12px 0 20px; font-size: 15px; }
  .doc th, .doc td { text-align: left; padding: 8px 12px; border-bottom: 1px solid var(--line); vertical-align: top; }
  .doc th { font-weight: 600; background: var(--bg-soft); }
  .doc td:nth-child(2) { white-space: nowrap; }
  .doc img { display: block; max-width: 100%; height: auto; border-radius: 12px; border: 1px solid var(--line); box-shadow: var(--shadow); margin: 8px 0; }
  .doc .inline-toc { display: none; }
  @media (max-width: 900px) { .page { padding-top: 32px; } .doc .inline-toc { display: block; } }
  .guide { display: grid; grid-template-columns: 220px minmax(0, 1fr); gap: 56px; align-items: start; }
  .guide nav.toc { position: sticky; top: 88px; font-size: 14px; }
  .guide nav.toc p { margin: 0 0 10px; font-weight: 600; }
  .guide nav.toc ol { list-style: none; margin: 0; padding: 0; }
  .guide nav.toc a { display: block; padding: 4px 0; color: var(--muted); text-decoration: none; }
  .guide nav.toc a:hover { color: var(--text); text-decoration: none; }
  @media (max-width: 900px) { .guide { grid-template-columns: 1fr; gap: 0; } .guide nav.toc { display: none; } }
</style>`;

const page = ({ dir, md, title, desc, withToc }) => {
  const ids = new Map(), toc = [];
  const slug = text => {
    const base = text.toLowerCase().trim().replace(/<[^>]+>/g, '').replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/\s/g, '-');
    const n = ids.get(base) || 0; ids.set(base, n + 1);
    return n ? `${base}-${n}` : base;
  };
  const marked = new Marked({ gfm: true });
  marked.use({
    renderer: {
      // Headings get the same ids as on GitHub, so the docs' own links (#uninstalling) work
      heading({ tokens, depth }) {
        const text = this.parser.parseInline(tokens), id = slug(text);
        if (depth === 2 && id !== 'contents') toc.push({ id, text });
        return `<h${depth} id="${id}">${text}</h${depth}>\n`;
      },
    },
  });
  // Links between the docs (user-guide.md#x) become links between the pages (../guide/#x)
  let body = marked.parse(md).replace(/href="(user-guide|privacy|support)\.md(#[^"]*)?"/g,
    (m, p, hash = '') => `href="${p === dir || (p === 'user-guide' && dir === 'guide') ? '' : `../${p === 'user-guide' ? 'guide' : p}/`}${hash}"`);
  // Images point at site/images/ so they also show on GitHub; on the site that folder is the root's images/
  body = body.replace(/"\.\.\/site\/images\//g, '"../images/');
  // The guide's own Contents list is kept for phones; wide screens get the sidebar instead
  body = body.replace(/<h2 id="contents">Contents<\/h2>\s*<ol>/, '<h2 id="contents" class="inline-toc">Contents</h2>\n<ol class="inline-toc">');
  const article = `<article class="doc">\n${body}</article>`;
  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<meta name="description" content="${desc}">
<link rel="icon" type="image/svg+xml" href="../images/icon.svg">
<link rel="canonical" href="https://desktoppostcard.com/${dir}/">
<meta property="og:type" content="article">
<meta property="og:site_name" content="Desktop Postcard">
<meta property="og:url" content="https://desktoppostcard.com/${dir}/">
<meta property="og:title" content="${title}">
<meta property="og:description" content="${desc}">
<meta name="twitter:card" content="summary">
${preTheme}
${style.replace('</style>', docStyle)}
</head>
<body>
${oneDown(between(site, '<header class="nav">', '</header>'), dir)}
<main id="main" class="wrap page${withToc ? ' guide' : ''}">
${withToc ? `  <nav class="toc" aria-label="Contents">
    <p>Contents</p>
    <ol>
${toc.map(t => `      <li><a href="#${t.id}">${t.text}</a></li>`).join('\n')}
    </ol>
  </nav>
` : ''}  ${article}
</main>
${oneDown(between(site, '<footer>', '</footer>'), dir)}
<script>
${theme}
</script>
</body>
</html>
`;
  fs.mkdirSync(path.join(out, dir), { recursive: true });
  fs.writeFileSync(path.join(out, dir, 'index.html'), html);
  console.log(`${dir}: ${ids.size} headings`);
};

const read = (folder, name) => fs.readFileSync(path.join(folder, name), 'utf8');
page({ dir: 'guide', md: read(guideDocs, 'user-guide.md'), title: 'Desktop Postcard User Guide', withToc: true,
  desc: 'How to use Desktop Postcard: the menu, sources, Spaces and displays, Launch at Login, and uninstalling.' });
page({ dir: 'privacy', md: read(path.join(root, 'docs'), 'privacy.md'), title: 'Desktop Postcard Privacy Policy',
  desc: 'Desktop Postcard collects nothing about you: no account, no analytics, no tracking.' });
page({ dir: 'support', md: read(path.join(root, 'docs'), 'support.md'), title: 'Desktop Postcard Support',
  desc: 'Get help with Desktop Postcard, report a problem, or report a security issue.' });

// Page not found: GitHub Pages shows /404.html for any missing address, at any depth, so its links start at the root
const fromRoot = html => html
  .replace(/href="#"/g, 'href="/"')
  .replace(/href="#(?!main")([^"]+)"/g, 'href="/#$1"')
  .replace(/src="images\//g, 'src="/images/')
  .replace(/href="(guide|privacy|support)\/"/g, 'href="/$1/"');
fs.writeFileSync(path.join(out, '404.html'), `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Page not found · Desktop Postcard</title>
<meta name="robots" content="noindex">
<link rel="icon" type="image/svg+xml" href="/images/icon.svg">
${preTheme}
${style.replace('</style>', docStyle)}
</head>
<body>
${fromRoot(between(site, '<header class="nav">', '</header>'))}
<main id="main" class="wrap page">
  <article class="doc">
<h1>Page not found</h1>
<p>There's no page at this address. It may have moved or the link may have a typo.</p>
<p><a href="/">Go to the home page</a></p>
  </article>
</main>
${fromRoot(between(site, '<footer>', '</footer>'))}
<script>
${theme}
</script>
</body>
</html>
`);
console.log('404: page not found');
