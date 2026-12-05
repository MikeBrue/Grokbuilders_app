/** Runs reference scenarios in the web (TS) version and writes tests/fixtures/parity.json for the Godot parity test. */
import fs from 'node:fs';
import { Rng } from '../../../gambit-td/src/core/rng';
import { RACES } from '../../../gambit-td/src/core/types';
import { UNITS, unitsOfRace } from '../../../gambit-td/src/data/units';
import { generateLevel } from '../../../gambit-td/src/sim/levels';
import { Battle } from '../../../gambit-td/src/sim/battle';
import { ModifierStack } from '../../../gambit-td/src/progression/modifiers';
import { generateRunMap } from '../../../gambit-td/src/progression/run';
import { AIDefender, buildSlots, defenseToLevel } from '../../../gambit-td/src/opposition/defense';
import { SAMPLE_SWARMS, pairSeed, replaySwarm } from '../../../gambit-td/src/opposition/swarm';
import { NORMALIZED } from '../../../gambit-td/src/opposition/rules';
import { fnv } from '../../../gambit-td/src/opposition/defense';
import { encodeDefense, encodeSwarm } from '../../../gambit-td/src/opposition/codes';

const out = process.argv[2] ?? '../../tests/fixtures';
const rng = [1, 42, 123456789, 4294967295].map((seed) => { const r = new Rng(seed); return { seed, values: Array.from({ length: 8 }, () => r.next()) }; });
const levelReqs = [[13, 0, 'battle'], [26, 2, 'elite'], [39, 3, 'battle'], [52, 4, 'boss'], [7, 5, 'boss']] as const;
const levels = levelReqs.map(([seed, depth, kind]) => { const l = generateLevel(seed, depth, kind); return { seed, depth, kind, quota: l.quota, budget: l.budget, towers: l.towers, smart: !l.towerGraphs }; });
const maps = [1, 99, 2024].map((seed) => ({ seed, nodes: generateRunMap(seed).nodes }));
const slots = [0, 1, 2, 3].map((t) => buildSlots(t));
const strip = (r: any) => ({ won: r.won, breached: r.breached, spawned: r.spawned, killed: r.killed, towersDestroyed: r.towersDestroyed, time: +r.time.toFixed(4) });

const campaign: unknown[] = [];
for (const race of RACES) for (const [seed, depth, kind] of levelReqs.slice(0, 4)) {
  const lvl = generateLevel(seed, depth, kind); const types = unitsOfRace(race).filter((u) => u.starter).map((u) => u.id);
  let budget = lvl.budget; const roster: string[] = []; let i = 0;
  while (true) { const t = types[i++ % types.length]; if (UNITS[t].cost > budget) { if (types.every((x) => UNITS[x].cost > budget)) break; continue; } budget -= UNITS[t].cost; roster.push(t); }
  const r = new Battle({ race, level: lvl, roster, graphs: {}, modifiers: new ModifierStack(race) }).runToEnd();
  campaign.push({ race, seed, depth, kind, roster, result: strip(r) });
}
const ai: unknown[] = []; const swarms: unknown[] = [];
for (const diff of ['easy', 'normal', 'hard'] as const) for (const race of RACES) {
  const req = { attackerRace: race, seed: 1000 + race.length * 7, tier: 'standard' as const, template: race.length % 4, scouting: SAMPLE_SWARMS.find((s) => s.race === race) };
  const d = new AIDefender(diff).defense(req);
  ai.push({ difficulty: diff, req: { ...req, scouting: req.scouting?.id ?? null }, towers: d.towers, graphTypes: Object.keys(d.graphs) });
  for (const s of SAMPLE_SWARMS.filter((x) => x.race === race)) swarms.push({ difficulty: diff, attackerRace: race, swarm: s.id, seed: pairSeed(d.seed, s.id), result: strip(replaySwarm(defenseToLevel(d), s, NORMALIZED, pairSeed(d.seed, s.id))) });
}
const codeDefense = new AIDefender('hard').defense({ attackerRace: 'technological', seed: 3, scouting: SAMPLE_SWARMS[4] });
const codes = { defense: encodeDefense(codeDefense), swarm: encodeSwarm(SAMPLE_SWARMS[2]), swarmId: SAMPLE_SWARMS[2].id, defenseJson: JSON.stringify(codeDefense) };
fs.writeFileSync(`${out}/parity.json`, JSON.stringify({ generatedFrom: 'gambit-td (web/TypeScript)', codes, rng, levels, maps, slots, campaign, ai, swarms,
  pairSeed: [[1, 'sample-bio-rush', pairSeed(1, 'sample-bio-rush')], [123456, 'abc', pairSeed(123456, 'abc')]], fnv: [['hello', fnv('hello')], ['{"a":1}', fnv('{"a":1}')]] }, null, 1));
console.log('parity fixture written');
