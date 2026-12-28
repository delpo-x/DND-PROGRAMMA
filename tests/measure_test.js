// Rulers and areas of the phone map: same squares as scripts/map_measure.gd.
// Both sides read tests/measure_cases.json. node tests/measure_test.js
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const win = {};
win.window = win;
vm.runInNewContext(fs.readFileSync(path.join(__dirname, '..', 'web', 'mapview.js'), 'utf8'), win);
let bad = 0;
for (const c of JSON.parse(fs.readFileSync(path.join(__dirname, 'measure_cases.json'), 'utf8'))) {
  const a = win.MapMeasure.on({ cols: 99, rows: 99, walls: c.walls || [] }, c.m);
  const cells = Object.keys(a.cells).sort().join(' ');
  const ok = a.len === c.len && cells === c.cells.slice().sort().join(' ');
  if (!ok) bad++;
  console.log((ok ? 'ok   ' : 'FAIL ') + c.name + (ok ? '' : ' ' + a.len + ' ' + cells));
}
console.log('measure test: ' + (bad ? bad + ' FAIL' : 'OK'));
process.exit(bad ? 1 : 0);
