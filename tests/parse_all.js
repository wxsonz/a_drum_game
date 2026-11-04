// Same output as parse_all.gd, from the web player's parser.
const fs = require('fs'), path = require('path');
const TJA = require('../../taiko_sim/src/tja.js');
const lib = path.join(__dirname, '../../taiko_library');
const cat = JSON.parse(fs.readFileSync(path.join(lib, '../taiko_sim/catalog.json')));
const out = [];
for (const song of cat) {
  const chart = TJA.parse(TJA.decode(fs.readFileSync(path.join(lib, song.tja))));
  for (const c of chart.courses) {
    const rolls = c.all.filter(n => n.end != null).length;
    out.push([song.dir, c.name, c.all.length, c.hits.length, rolls, c.measures.length, c.branches.length, c.end.toFixed(3), chart.offset.toFixed(3), c.hits.slice(0, 8).map(n => n.hand).join('')].join('|'));
  }
}
fs.writeFileSync(path.join(__dirname, 'out_js.txt'), out.join('\n') + '\n');
