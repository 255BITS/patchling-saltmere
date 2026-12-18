// Optional smaller delivery format for GitHub Pages. Keep the original
// edition and the downloadable ZIP in PNG. No changes to dimensions or alpha.
import { mkdir, readFile } from 'node:fs/promises';
import { join } from 'node:path';
import sharp from 'sharp';

const [source, output] = process.argv.slice(2);
if (!source || !output) throw new Error('Usage: node tools/webp.mjs play/art webp');
const meta = JSON.parse(await readFile(new URL('../edition/edition.json', import.meta.url)));
await mkdir(output, { recursive: true });
const queue = Object.values(meta.images).filter(s => s !== 'art/realm.png');

async function encode() {
  while (queue.length) {
    const path = queue.shift();
    if (!/^art\/[a-z0-9-]+\.png$/.test(path)) throw new Error(path);
    const image = sharp(join(source, path.slice(4)));
    const original = await image.metadata();
    const target = join(output, path.slice(4, -4) + '.webp');
    await image.webp({ quality: 96, alphaQuality: 100, smartSubsample: true, effort: 6 }).toFile(target);
    const result = await sharp(target).metadata();
    const alpha = input => input.ensureAlpha().extractChannel('alpha').raw().toBuffer();
    if (!(await alpha(sharp(join(source, path.slice(4))))).equals(await alpha(sharp(target)))) {
      throw new Error(path + ' changed transparency');
    }
    for (const key of ['width', 'height']) {
      if (result[key] !== original[key]) throw new Error(path + ' changed ' + key);
    }
  }
}
await Promise.all(Array.from({ length: 3 }, encode));
