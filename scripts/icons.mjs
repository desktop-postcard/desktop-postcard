// Generates the app icon (an Icon Composer bundle), GitHub avatar and website stamp from one stamp design.
// Writes the icon's layers to DesktopPostcard/AppIcon.icon, the other SVG and PNG files to Design/, and the
// website icon (icon.svg, icon-32.png) to site/images/.
// Run from the repo root: npm install --no-save sharp && node scripts/icons.mjs
import fs from 'node:fs';
import path from 'node:path';
import sharp from 'sharp';

// Colours shared with the website (site/index.html and site/images/icon.svg).
const C = {
  tileTop: '#F1E6D4', tileBottom: '#F1E6D4', paper: '#FFFAF2', shadow: '#281C10',
  skyTop: '#F6B26B', skyBottom: '#E8743B', sun: '#FFF4DC', hill: '#2F6F62', hillDark: '#1E4D44',
};

// The stamp: perforated paper with a sun over hills, art drawn in a 448 x 528 box.
function stamp({ cx, cy, w, h, tilt, id, shadow = 0.22 }) {
  const x = cx - w / 2, y = cy - h / 2, m = w * 0.1, r = w * 0.033;
  const nx = 13, ny = Math.round(nx * h / w);
  let holes = '';
  for (let i = 0; i <= nx; i++) { const hx = x + (w * i) / nx; holes += `<circle cx="${hx.toFixed(1)}" cy="${y}" r="${r.toFixed(1)}"/><circle cx="${hx.toFixed(1)}" cy="${y + h}" r="${r.toFixed(1)}"/>`; }
  for (let i = 0; i <= ny; i++) { const hy = y + (h * i) / ny; holes += `<circle cx="${x}" cy="${hy.toFixed(1)}" r="${r.toFixed(1)}"/><circle cx="${x + w}" cy="${hy.toFixed(1)}" r="${r.toFixed(1)}"/>`; }
  const aw = w - 2 * m, ah = h - 2 * m;
  const defs = `<mask id="${id}perf" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="#fff"/><g fill="#000">${holes}</g></mask>
    <linearGradient id="${id}sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${C.skyTop}"/><stop offset="1" stop-color="${C.skyBottom}"/></linearGradient>
    <filter id="${id}sh" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="${(w * 0.035).toFixed(1)}"/></filter>`;
  const body = `<g transform="rotate(${tilt} ${cx} ${cy})">
    <rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${C.shadow}" opacity="${shadow}" filter="url(#${id}sh)" transform="translate(${(w * 0.012).toFixed(1)} ${(w * 0.035).toFixed(1)})"/>
    <rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${C.paper}" mask="url(#${id}perf)"/>
    <svg x="${x + m}" y="${y + m}" width="${aw}" height="${ah}" viewBox="0 0 448 528" preserveAspectRatio="none">
      <rect width="448" height="528" fill="url(#${id}sky)"/>
      <circle cx="300" cy="190" r="62" fill="${C.sun}"/>
      <path d="M0 380 C90 310 170 300 250 350 S380 360 448 300 V528 H0Z" fill="${C.hill}"/>
      <path d="M0 440 C110 395 200 395 290 425 S400 440 448 420 V528 H0Z" fill="${C.hillDark}"/>
    </svg></g>`;
  return { defs, body };
}

const tileGrad = `<linearGradient id="tile" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${C.tileTop}"/><stop offset="1" stop-color="${C.tileBottom}"/></linearGradient>`;

// App icon: Apple's macOS grid, an 824 pt rounded tile on a 1024 canvas.
const s1 = stamp({ cx: 512, cy: 512, w: 520, h: 600, tilt: 6, id: 'i' });
const appIcon = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>${tileGrad}${s1.defs}</defs>
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#tile)"/>
${s1.body}
</svg>`;

// GitHub avatar: full bleed square, larger stamp.
const s2 = stamp({ cx: 512, cy: 512, w: 640, h: 738, tilt: 6, id: 'a' });
const avatar = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>${tileGrad}${s2.defs}</defs>
<rect width="1024" height="1024" fill="url(#tile)"/>
${s2.body}
</svg>`;

// Website stamp: the same tilted stamp with its shadow, on a transparent square (logo and favicon).
const s3 = stamp({ cx: 512, cy: 500, w: 640, h: 738, tilt: 6, id: "w", shadow: 0.32 });
const siteStamp = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>${s3.defs}</defs>
${s3.body}
</svg>`;

const root = process.cwd();
const design = path.join(root, 'Design');
fs.mkdirSync(design, { recursive: true });
fs.writeFileSync(path.join(design, 'AppIcon.svg'), appIcon);
fs.writeFileSync(path.join(design, 'Avatar.svg'), avatar);
fs.writeFileSync(path.join(design, 'Stamp.svg'), siteStamp);

const render = (svg, size, file) => sharp(Buffer.from(svg), { density: 72 * Math.max(1, size / 1024) * 4 })
  .resize(size, size).png().toFile(file);

// App icon: an Icon Composer bundle (DesktopPostcard/AppIcon.icon). Each layer is an SVG on Apple's full
// 1024 canvas; macOS masks it to its rounded square and adds the glass, depth and shadows. Compiling it needs
// Xcode 26 or newer, which also writes the classic AppIcon.icns for macOS 15.
const L = { cx: 512, cy: 512, w: 650, h: 750, tilt: 6 };
function scallopedStamp({ x, y, w, h, nx, ny, r }) {
  // The paper's outline: a rectangle with half-round perforation bites along every edge.
  let d = `M${x + r} ${y}`;
  for (let i = 1; i < nx; i++) { const hx = x + (w * i) / nx; d += ` H${(hx - r).toFixed(2)} A${r} ${r} 0 0 0 ${(hx + r).toFixed(2)} ${y}`; }
  d += ` H${x + w - r} A${r} ${r} 0 0 0 ${x + w} ${y + r}`;
  for (let i = 1; i < ny; i++) { const hy = y + (h * i) / ny; d += ` V${(hy - r).toFixed(2)} A${r} ${r} 0 0 0 ${x + w} ${(hy + r).toFixed(2)}`; }
  d += ` V${y + h - r} A${r} ${r} 0 0 0 ${x + w - r} ${y + h}`;
  for (let i = nx - 1; i > 0; i--) { const hx = x + (w * i) / nx; d += ` H${(hx + r).toFixed(2)} A${r} ${r} 0 0 0 ${(hx - r).toFixed(2)} ${y + h}`; }
  d += ` H${x + r} A${r} ${r} 0 0 0 ${x} ${y + h - r}`;
  for (let i = ny - 1; i > 0; i--) { const hy = y + (h * i) / ny; d += ` V${(hy + r).toFixed(2)} A${r} ${r} 0 0 0 ${x} ${(hy - r).toFixed(2)}`; }
  d += ` V${y + r} A${r} ${r} 0 0 0 ${x + r} ${y}Z`;
  return d;
}
const lx = L.cx - L.w / 2, ly = L.cy - L.h / 2, lm = L.w * 0.1;
const nxL = 13, nyL = Math.round(nxL * L.h / L.w);
const layer = (body, defs = '') => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">${defs ? `<defs>${defs}</defs>` : ''}<g transform="rotate(${L.tilt} ${L.cx} ${L.cy})">${body}</g></svg>
`;
const art = (inner) => `<g transform="translate(${lx + lm} ${ly + lm}) scale(${((L.w - 2 * lm) / 448).toFixed(5)} ${((L.h - 2 * lm) / 528).toFixed(5)})">${inner}</g>`;
const layers = {
  'paper.svg': layer(`<path d="${scallopedStamp({ x: lx, y: ly, w: L.w, h: L.h, nx: nxL, ny: nyL, r: +(L.w * 0.033).toFixed(1) })}" fill="${C.paper}"/>`),
  'sky.svg': layer(art('<rect width="448" height="528" fill="url(#sky)"/>'),
    `<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${C.skyTop}"/><stop offset="1" stop-color="${C.skyBottom}"/></linearGradient>`),
  'sun.svg': layer(art(`<circle cx="300" cy="190" r="62" fill="${C.sun}"/>`)),
  'hills.svg': layer(art(`<path d="M0 380 C90 310 170 300 250 350 S380 360 448 300 V528 H0Z" fill="${C.hill}"/><path d="M0 440 C110 395 200 395 290 425 S400 440 448 420 V528 H0Z" fill="${C.hillDark}"/>`)),
};
const srgb = (hex) => 'srgb:' + [1, 3, 5].map(i => (parseInt(hex.slice(i, i + 2), 16) / 255).toFixed(5)).join(',') + ',1.00000';
const group = (name, layerList, glass) => ({
  layers: layerList.map(n => ({ glass, 'image-name': `${n}.svg`, name: n })),
  name, shadow: { kind: 'neutral', opacity: 0.5 }, specular: true, translucency: { enabled: false, value: 0.5 },
});
const iconJson = {
  fill: { 'linear-gradient': [srgb(C.tileTop), srgb(C.tileBottom)] },
  // First group is the top one: the picture sits on the paper.
  groups: [group('Picture', ['hills', 'sun', 'sky'], true), group('Paper', ['paper'], false)],
  'supported-platforms': { squares: ['macOS'] },
};
const iconDir = path.join(root, 'DesktopPostcard/AppIcon.icon');
fs.rmSync(iconDir, { recursive: true, force: true });
fs.mkdirSync(path.join(iconDir, 'Assets'), { recursive: true });
for (const [n, svg] of Object.entries(layers)) fs.writeFileSync(path.join(iconDir, 'Assets', n), svg);
fs.writeFileSync(path.join(iconDir, 'icon.json'), JSON.stringify(iconJson, null, 2) + '\n');
fs.rmSync(path.join(root, 'DesktopPostcard/Assets.xcassets'), { recursive: true, force: true });


// GitHub organization avatar.
await render(avatar, 1024, path.join(design, 'Avatar.png'));

// Website icon: the stamp as SVG, plus a 32 px PNG for browsers that don't show SVG icons.
fs.writeFileSync(path.join(root, 'site/images/icon.svg'), siteStamp);
await render(siteStamp, 32, path.join(root, 'site/images/icon-32.png'));
console.log('Icons written.');
