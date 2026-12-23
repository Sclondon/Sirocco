// Make Sirocco's display face from Metamorphous (OFL, Reserved Font Name "Metamorphous", so the modified copy gets
// its own name): drop the figures and the marks numbers are written with from the character map, so they fall back
// to the TEXT face (Rajdhani) and a number is never drawn half in one face, half in the other. Glyphs stay in the
// file, unmapped. Usage: NODE_PATH=<a node_modules with opentype.js> node tools/font_strip_figures.js Metamorphous-Regular.ttf assets/fonts/SiroccoDisplay-Regular.otf
// (Metamorphous itself: Google Fonts, OFL; not kept in the repo.)
const ot = require('opentype.js');
const fs = require('fs');
const [inp, out] = process.argv.slice(2);
const buf = fs.readFileSync(inp);
const font = ot.parse(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength));
const drop = new Set('0123456789.,:%+/×'.split('').map(c => c.codePointAt(0)));
let n = 0;
for (let i = 0; i < font.glyphs.length; i++) {
  const g = font.glyphs.get(i);
  const keep = (g.unicodes || []).filter(u => !drop.has(u));
  if (keep.length !== (g.unicodes || []).length) n++;
  g.unicodes = keep;
  g.unicode = keep.length ? keep[0] : undefined;
}
const fam = 'Sirocco Display';
const set = (k, v) => { for (const p of Object.keys(font.names)) { if (!font.names[p][k]) font.names[p][k] = {}; font.names[p][k].en = v; } };
for (const p of Object.keys(font.names)) delete font.names[p].trademark;
set('fontFamily', fam);
set('fontSubfamily', 'Regular');
set('fullName', fam + ' Regular');
set('postScriptName', 'SiroccoDisplay-Regular');
set('uniqueID', 'SiroccoDisplay-Regular 1.0');
font.familyName = fam;
font.styleName = 'Regular';
fs.writeFileSync(out, Buffer.from(font.toArrayBuffer()));
console.log('glyphs', font.glyphs.length, 'unmapped', n, 'copyright', font.names.windows.copyright.en, 'bytes', fs.statSync(out).size);
