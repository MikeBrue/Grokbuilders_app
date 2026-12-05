/**
 * Exports the web version's game data (units, towers, talents, node catalogs, default graphs,
 * boons, sample swarms, maps, tuning tables) to JSON under data/. Run with tools/ts_bridge/export.sh.
 * The Godot port reads ONLY these JSON files; this script is just how they were generated.
 */
import fs from 'node:fs';
import { UNITS, ABILITY_INFO } from '../../../gambit-td/src/data/units';
import { TOWERS, MAX_TIER, towerStats } from '../../../gambit-td/src/data/towers';
import { TALENT_TREES, CURRENCY_NAME } from '../../../gambit-td/src/progression/talents';
import { NODE_TYPES } from '../../../gambit-td/src/gambit/nodeTypes';
import { TOWER_NODE_TYPES } from '../../../gambit-td/src/gambit/towerNodes';
import { DEFAULT_ROWS } from '../../../gambit-td/src/gambit/defaults';
import { DEFAULT_TOWER_ROWS } from '../../../gambit-td/src/gambit/towerDefaults';
import { PATHS } from '../../../gambit-td/src/sim/levels';
import { BUDGET_TIERS } from '../../../gambit-td/src/opposition/defense';
import { RANKS } from '../../../gambit-td/src/opposition/defenderProgress';
import { SAMPLE_SWARMS } from '../../../gambit-td/src/opposition/swarm';
import { STAT_LABEL, BASE_GAMBIT_SLOTS } from '../../../gambit-td/src/progression/modifiers';
import * as run from '../../../gambit-td/src/progression/run';
import { Rng } from '../../../gambit-td/src/core/rng';
import { freshRace } from '../../../gambit-td/src/progression/save';

const out = process.argv[2] ?? '../../data';
const w = (name: string, v: unknown) => fs.writeFileSync(`${out}/${name}`, JSON.stringify(v, null, 1) + '\n');

// ---- units
w('units.json', {
  races: {
    biological: { name: 'Biological', icon: 'BIO', color: '#66bb6a', currency: CURRENCY_NAME.biological, flavor: 'Overwhelm with mass, regeneration and death-splitting. Burns easily.', deathSpawn: 'swarmling' },
    adaptable: { name: 'Adaptable', icon: 'ADA', color: '#ba68c8', currency: CURRENCY_NAME.adaptable, flavor: 'Resistances drift toward whatever is hurting you. Patient and resilient.', deathSpawn: '' },
    technological: { name: 'Technological', icon: 'TEC', color: '#4fc3f7', currency: CURRENCY_NAME.technological, flavor: 'Shields, EMP pulses and ranged fire. Shorts out near tesla coils.', deathSpawn: '' },
  },
  damageTypes: ['kinetic', 'thermal', 'energy', 'cold'],
  abilities: ABILITY_INFO,
  units: UNITS,
});

// ---- towers: path effects as data ops (verified below against the TS functions)
const PATH_OPS: Record<string, Record<string, { op: 'mul' | 'add' | 'set'; stat: string; value: number }[]>> = {
  gun: { a: [{ op: 'mul', stat: 'cd', value: 0.6 }], b: [{ op: 'mul', stat: 'damage', value: 2 }, { op: 'add', stat: 'range', value: 40 }, { op: 'mul', stat: 'cd', value: 1.3 }] },
  flame: { a: [{ op: 'add', stat: 'splash', value: 20 }, { op: 'mul', stat: 'damage', value: 1.3 }], b: [{ op: 'add', stat: 'range', value: 25 }, { op: 'mul', stat: 'damage', value: 1.6 }] },
  tesla: { a: [{ op: 'add', stat: 'chain', value: 2 }], b: [{ op: 'mul', stat: 'damage', value: 1.8 }] },
  frost: { a: [{ op: 'set', stat: 'slow', value: 0.35 }], b: [{ op: 'mul', stat: 'damage', value: 3 }] },
  pulse: { a: [{ op: 'set', stat: 'shieldMult', value: 5 }], b: [{ op: 'set', stat: 'splash', value: 30 }] },
  mortar: { a: [{ op: 'add', stat: 'splash', value: 20 }], b: [{ op: 'mul', stat: 'damage', value: 1.8 }] },
};
const STATS = ['damage', 'range', 'cd', 'hp', 'splash', 'chain', 'slow', 'shieldMult'] as const;
const towers: Record<string, unknown> = {};
for (const [type, d] of Object.entries(TOWERS)) {
  const base: Record<string, number> = {};
  for (const s of STATS) base[s] = (d as any)[s] ?? 0;
  for (const p of ['a', 'b'] as const) {
    for (const lv of [2, 3]) {
      const ts = towerStats(type as any, lv, p) as any; const sc = 1 + 0.2 * (lv - 1);
      const mine: Record<string, number> = { ...base, damage: base.damage * sc, hp: base.hp * sc };
      for (const o of PATH_OPS[type][p]) mine[o.stat] = o.op === 'mul' ? mine[o.stat] * o.value : o.op === 'add' ? mine[o.stat] + o.value : o.value;
      for (const s of STATS) if (Math.abs((ts[s] ?? 0) - mine[s]) > 1e-9) throw new Error(`path op mismatch ${type}/${p}/${s}`);
    }
  }
  towers[type] = { type, name: d.name, role: d.role, color: d.color, cost: d.cost, damageType: d.damageType, ...base, abilities: d.abilities,
    paths: { a: { name: d.paths.a.name, description: d.paths.a.description, ops: PATH_OPS[type].a }, b: { name: d.paths.b.name, description: d.paths.b.description, ops: PATH_OPS[type].b } } };
}
w('towers.json', { maxTier: MAX_TIER, tierScale: 0.2, costTier2: 0.8, costTier3: 1.2, order: Object.keys(TOWERS), towers });

// ---- talents
w('talents.json', { trees: TALENT_TREES, baseGambitSlots: BASE_GAMBIT_SLOTS, statLabels: STAT_LABEL });

// ---- node catalogs (metadata; condition/action semantics are implemented per type in GDScript)
const portsOf = (def: any) => {
  if (def.type === 'selector') return { dynamic: 'selector' };
  return { list: def.inputs({}) };
};
const catalog = (reg: Record<string, any>) => Object.values(reg).map((d) => ({
  type: d.type, category: d.category, label: d.label, description: d.description, params: d.params,
  inputs: portsOf(d), outputs: d.outputs, ability: d.ability ?? '', locked: !!d.locked,
}));
w('unit_nodes.json', { domain: 'unit', nodes: catalog(NODE_TYPES) });
w('tower_nodes.json', { domain: 'tower', nodes: catalog(TOWER_NODE_TYPES) });

// ---- default graphs (as priority rows; built into graphs by the same layout routine)
w('default_graphs.json', { unit: DEFAULT_ROWS, tower: DEFAULT_TOWER_ROWS, towerBasic: [{ action: 'targetFirst' }] });

// ---- boons (read through rollRewards' pool via a probe of every race)
const boons: Record<string, unknown[]> = {};
{
  for (const race of ['biological', 'adaptable', 'technological'] as const) {
    const r = run.newRun(race, 1); const seen = new Map<string, any>();
    for (let s = 0; s < 400; s++) for (const rw of run.rollRewards(r, freshRace(), new Rng(s), 50)) if (rw.kind === 'boon') seen.set(rw.boon.id, rw.boon);
    boons[race] = [...seen.values()];
  }
}
const anyIds = ['vigor', 'fury', 'supply', 'cortex', 'haste'];
w('boons.json', {
  any: (boons.biological as any[]).filter((b) => anyIds.includes(b.id)).sort((a, b) => anyIds.indexOf(a.id) - anyIds.indexOf(b.id)),
  biological: (boons.biological as any[]).filter((b) => !anyIds.includes(b.id)),
  adaptable: (boons.adaptable as any[]).filter((b) => !anyIds.includes(b.id)),
  technological: (boons.technological as any[]).filter((b) => !anyIds.includes(b.id)),
});

// ---- maps, levels, opposition tuning
w('maps.json', { width: 960, height: 540, paths: PATHS });
w('opposition.json', {
  budgetTiers: BUDGET_TIERS, ranks: RANKS, minTestSwarms: 2, normalizedSlots: 6, libraryMax: 24,
  raceWeights: {
    biological: { flame: 3, tesla: 2.5, mortar: 2, gun: 1, frost: 1, pulse: 0.3 },
    adaptable: { gun: 1.5, flame: 1.5, tesla: 1.5, frost: 1.2, mortar: 1.2, pulse: 0.8 },
    technological: { tesla: 3, pulse: 2.5, gun: 1.2, frost: 1, mortar: 1, flame: 0.6 },
  },
  pathPick: {
    gun: { biological: 'a', adaptable: 'b', technological: 'b' }, flame: { biological: 'a', adaptable: 'a', technological: 'a' },
    tesla: { biological: 'a', adaptable: 'b', technological: 'b' }, frost: { biological: 'a', adaptable: 'a', technological: 'b' },
    pulse: { biological: 'b', adaptable: 'b', technological: 'a' }, mortar: { biological: 'a', adaptable: 'b', technological: 'b' },
  },
  sampleSwarms: SAMPLE_SWARMS.map((s) => ({ id: s.id, name: s.name, race: s.race, roster: s.roster })),
});
w('sim.json', { dt: 1 / 30, spawnGap: 0.55, maxUnits: 80, timeLimit: 240, runDepth: run.RUN_DEPTH,
  level: { budgetBase: 150, budgetPerDepth: 65, eliteBudget: 30, bossBudget: 90, smartDepth: 5 } });
console.log('exported to', out);
