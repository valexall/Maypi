import { mkdir, readFile, writeFile } from 'node:fs/promises';

const input = process.argv[2];
if (!input) throw new Error('Indica el extracto JSON de OpenStreetMap.');
const { elements } = JSON.parse(await readFile(input, 'utf8'));
const nodes = new Map(elements
  .filter((element) => element.type === 'node')
  .map(({ id, lat, lon }) => [id, [lat, lon]]));
const roads = [];
for (const way of elements) {
  const name = way.tags?.name?.trim();
  if (way.type !== 'way' || !way.tags?.highway || !name) continue;
  const points = way.nodes.map((id) => nodes.get(id));
  if (points.length < 2 || points.some((point) => !point)) continue;
  roads.push([name, points.flat().map((value) => Math.round(value * 1e6))]);
}
if (!roads.length) throw new Error('El extracto no contiene calles.');

const directory = new URL('../assets/map/', import.meta.url);
await mkdir(directory, { recursive: true });
await writeFile(new URL('abancay_streets.json', directory), JSON.stringify({
  attribution: '© OpenStreetMap contributors',
  license: 'https://opendatacommons.org/licenses/odbl/1-0/',
  source: 'https://api.openstreetmap.org/api/0.6/map.json?bbox=-72.919,-13.665,-72.848,-13.607',
  bounds: [-13.665, -72.919, -13.607, -72.848],
  roads,
}) + '\n');
console.log(`${roads.length} tramos registrados.`);
