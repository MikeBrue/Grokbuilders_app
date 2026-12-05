/**
 * Roguelite run: a short branching map of encounters, in-run rewards between levels,
 * and end-of-run essence payout (win OR loss, loss scaled by progress). Pure logic.
 * Everything here is scoped to the run's race.
 */
import { Rng } from '../core/rng';
import type { Race } from '../core/types';
import { UNITS, unitsOfRace } from '../data/units';
import { BASE_NODE_TYPES, LOCKED_NODE_TYPES, NODE_TYPES } from '../gambit/nodeTypes';
import { type EncounterKind, type LevelDef } from '../sim/levels';
import { ScriptedLevelDefender, defenseToLevel, type DefenseLoadout } from '../opposition/defense';
import { ModifierStack, type Modifier, type StatId } from './modifiers';
import { talentModifiers, talentUnlocks, type TalentState } from './talents';
import type { RaceProgress } from './save';

export const RUN_DEPTH = 5;
export { BASE_GAMBIT_SLOTS } from './modifiers';
import { BASE_GAMBIT_SLOTS } from './modifiers';

export interface MapNode { id: string; depth: number; kind: EncounterKind; next: string[]; seed: number;
  /** Community challenge node: the uploaded defense snapshot this node plays against. */
  defense?: DefenseLoadout; defenseId?: string }
export interface RunMap { nodes: MapNode[] }

export interface Boon { id: string; name: string; description: string; mods: { stat: StatId; op: 'add' | 'mul'; value: number; unitType?: string }[] }
export type Reward =
  | { kind: 'boon'; boon: Boon }
  | { kind: 'unit'; unitType: string }
  | { kind: 'node'; nodeType: string };

export interface RunState {
  race: Race; seed: number; map: RunMap;
  current: string | null;           // last cleared node
  cleared: string[];
  boons: Boon[]; unlockedNodes: string[]; unlockedUnits: string[];
  status: 'map' | 'reward' | 'over';
  pendingRewards: Reward[];
  won: boolean;
  lastProgress: number;             // progress fraction of the battle that ended the run
}

export function generateRunMap(seed: number, depth = RUN_DEPTH): RunMap {
  const rng = new Rng(seed);
  const layers: MapNode[][] = [];
  for (let d = 0; d < depth; d++) {
    const width = d === 0 || d === depth - 1 ? 1 : rng.int(2, 3);
    layers.push(Array.from({ length: width }, (_, i) => ({
      id: `d${d}n${i}`, depth: d, next: [], seed: rng.int(1, 1e9),
      kind: (d === depth - 1 ? 'boss' : d > 0 && rng.next() < 0.35 ? 'elite' : 'battle') as EncounterKind,
    })));
  }
  for (let d = 0; d < depth - 1; d++) {
    const cur = layers[d], nxt = layers[d + 1];
    cur.forEach((n, i) => {
      // connect to the "aligned" node, plus maybe a neighbour
      const j = Math.round((i / Math.max(1, cur.length - 1)) * (nxt.length - 1));
      n.next.push(nxt[j].id);
      const k = j + (rng.next() < 0.5 ? -1 : 1);
      if (nxt[k] && rng.next() < 0.6) n.next.push(nxt[k].id);
    });
    // every next-layer node must be reachable
    nxt.forEach((m, j) => {
      if (!cur.some((n) => n.next.includes(m.id))) cur[Math.min(cur.length - 1, Math.round((j / Math.max(1, nxt.length - 1)) * (cur.length - 1)))].next.push(m.id);
    });
  }
  return { nodes: layers.flat() };
}

/** Community defenses (if any) appear as a 'community' node in the middle of the map. */
export function newRun(race: Race, seed: number, community: DefenseLoadout[] = []): RunState {
  const map = generateRunMap(seed);
  if (community.length) {
    const rng = new Rng(seed ^ 0xc0); const layer = map.nodes.filter((n) => n.depth === 2);
    const node = layer[rng.int(0, layer.length - 1)]; const d = rng.pick(community);
    node.kind = 'community'; node.defense = d; node.defenseId = d.id;
  }
  return { race, seed, map, current: null, cleared: [], boons: [], unlockedNodes: [], unlockedUnits: [],
    status: 'map', pendingRewards: [], won: false, lastProgress: 0 };
}

export function selectableNodes(run: RunState): MapNode[] {
  if (run.status !== 'map') return [];
  if (!run.current) return run.map.nodes.filter((n) => n.depth === 0);
  const cur = run.map.nodes.find((n) => n.id === run.current)!;
  return run.map.nodes.filter((n) => cur.next.includes(n.id));
}
const scripted = new ScriptedLevelDefender();
/** Campaign defenders: scripted layouts, or the uploaded human defense for community nodes. */
export const levelFor = (n: MapNode, race: Race = 'biological'): LevelDef => {
  if (n.defense) return { ...defenseToLevel(n.defense), depth: n.depth, name: `🌐 ${n.defense.name}` };
  return scripted.level({ attackerRace: race, seed: n.seed, depth: n.depth, kind: n.kind });
};

// ---------------------------------------------------------------- loadout (talents + run)
export interface Loadout {
  race: Race;
  modifiers: ModifierStack;
  allowedNodeTypes: Set<string>;
  unitTypes: string[];
  maxActions: number;
  budgetBonus: number;
}

/** Combine one race's talents with that race's run state. Foreign-race data cannot enter: the stack rejects it. */
export function buildLoadout(race: Race, progress: RaceProgress, run?: RunState): Loadout {
  if (run && run.race !== race) throw new Error(`run is ${run.race}, loadout requested for ${race}`);
  const ts: TalentState = { race, essence: progress.essence, talents: progress.talents };
  const stack = new ModifierStack(race).addAll(talentModifiers(ts));
  for (const b of run?.boons ?? []) for (const m of b.mods) stack.add({ race, ...m, source: `boon:${b.id}` } as Modifier);
  const tu = talentUnlocks(ts);
  const allowed = new Set([...BASE_NODE_TYPES, ...tu.nodeTypes, ...(run?.unlockedNodes ?? [])]);
  const units = unitsOfRace(race).filter((u) => u.starter || tu.unitTypes.includes(u.id) || run?.unlockedUnits.includes(u.id)).map((u) => u.id);
  return {
    race, modifiers: stack, allowedNodeTypes: allowed, unitTypes: units,
    maxActions: Math.round(stack.resolve('gambitSlots', BASE_GAMBIT_SLOTS)),
    budgetBonus: Math.round(stack.resolve('startBudget', 0)),
  };
}

// ---------------------------------------------------------------- rewards
const BOONS: Record<Race | 'any', Boon[]> = {
  any: [
    { id: 'vigor', name: 'Vigor', description: '+12% max HP this run.', mods: [{ stat: 'maxHp', op: 'mul', value: 0.12 }] },
    { id: 'fury', name: 'Fury', description: '+12% damage this run.', mods: [{ stat: 'damage', op: 'mul', value: 0.12 }] },
    { id: 'supply', name: 'Supply Drop', description: '+30 budget per level this run.', mods: [{ stat: 'startBudget', op: 'add', value: 30 }] },
    { id: 'cortex', name: 'Extra Gambit Slot', description: '+1 gambit action slot this run.', mods: [{ stat: 'gambitSlots', op: 'add', value: 1 }] },
    { id: 'haste', name: 'Haste', description: '+8% speed this run.', mods: [{ stat: 'speed', op: 'mul', value: 0.08 }] },
  ],
  biological: [
    { id: 'b_regen', name: 'Hyperregeneration', description: '+2 HP regen/s this run.', mods: [{ stat: 'hpRegen', op: 'add', value: 2 }] },
    { id: 'b_spores', name: 'Spore Bloom', description: '+15% split-on-death chance this run.', mods: [{ stat: 'deathSplitChance', op: 'add', value: 0.15 }] },
  ],
  adaptable: [
    { id: 'a_flux', name: 'Flux Genome', description: '+50% adaptation speed this run.', mods: [{ stat: 'adaptSpeed', op: 'mul', value: 0.5 }] },
    { id: 'a_hardened', name: 'Hardened Cells', description: '+8% all resistances this run.', mods: [{ stat: 'resistAll', op: 'add', value: 0.08 }] },
  ],
  technological: [
    { id: 't_shields', name: 'Shield Overclock', description: '+30% shield strength this run.', mods: [{ stat: 'shieldStrength', op: 'mul', value: 0.3 }] },
    { id: 't_emp', name: 'Pulse Amplifier', description: '+1 s EMP duration this run.', mods: [{ stat: 'empDuration', op: 'add', value: 1 }] },
  ],
};

export function rollRewards(run: RunState, progress: RaceProgress, rng: Rng, count = 3): Reward[] {
  const lo = buildLoadout(run.race, progress, run);
  const pool: Reward[] = [];
  for (const b of [...BOONS.any, ...BOONS[run.race]]) pool.push({ kind: 'boon', boon: b });
  for (const u of unitsOfRace(run.race)) if (!lo.unitTypes.includes(u.id)) pool.push({ kind: 'unit', unitType: u.id });
  for (const n of LOCKED_NODE_TYPES) if (!lo.allowedNodeTypes.has(n)) pool.push({ kind: 'node', nodeType: n });
  rng.shuffle(pool);
  // ensure variety: prefer one of each kind when possible
  const out: Reward[] = [];
  for (const k of ['unit', 'node', 'boon'] as const) { const r = pool.find((p) => p.kind === k && !out.includes(p)); if (r) out.push(r); }
  for (const p of pool) if (out.length < count && !out.includes(p)) out.push(p);
  return out.slice(0, count);
}

export function rewardLabel(r: Reward): { title: string; text: string } {
  if (r.kind === 'boon') return { title: r.boon.name, text: r.boon.description };
  if (r.kind === 'unit') return { title: `New unit: ${UNITS[r.unitType].name}`, text: UNITS[r.unitType].blurb + ' (this run)' };
  return { title: `Gambit node: ${NODE_TYPES[r.nodeType].label}`, text: NODE_TYPES[r.nodeType].description + ' (this run)' };
}

export function applyReward(run: RunState, r: Reward): void {
  if (r.kind === 'boon') run.boons.push(r.boon);
  if (r.kind === 'unit' && !run.unlockedUnits.includes(r.unitType)) run.unlockedUnits.push(r.unitType);
  if (r.kind === 'node' && !run.unlockedNodes.includes(r.nodeType)) run.unlockedNodes.push(r.nodeType);
  run.pendingRewards = []; run.status = 'map';
}

// ---------------------------------------------------------------- results & payout
export function recordBattle(run: RunState, nodeId: string, won: boolean, progressFrac: number, progress: RaceProgress, rng: Rng): void {
  const node = run.map.nodes.find((n) => n.id === nodeId)!;
  if (won) {
    run.cleared.push(nodeId); run.current = nodeId;
    if (node.kind === 'boss') { run.status = 'over'; run.won = true; run.lastProgress = 1; return; }
    run.pendingRewards = rollRewards(run, progress, rng); run.status = 'reward';
  } else { run.status = 'over'; run.won = false; run.lastProgress = progressFrac; }
}

/** Essence earned for a finished run. Losses still pay, scaled by how far you got. */
export function runEssence(run: RunState, essenceGainMul = 1): number {
  let base = 0;
  for (const id of run.cleared) {
    const n = run.map.nodes.find((m) => m.id === id)!;
    base += 10 + 4 * n.depth + (n.kind === 'elite' || n.kind === 'community' ? 8 : 0) + (n.kind === 'boss' ? 30 : 0);
  }
  if (!run.won) base = base * 0.75 + 6 * run.lastProgress; // partial credit for the failed level
  return Math.round(base * essenceGainMul);
}

/** Bank a finished run into ONLY that race's progression. */
export function bankRun(run: RunState, progress: RaceProgress): number {
  const stack = buildLoadout(run.race, progress).modifiers;
  const earned = runEssence(run, stack.resolve('essenceGain', 1));
  progress.essence += earned;
  progress.stats.runs++; if (run.won) progress.stats.wins++;
  progress.stats.totalEarned += earned;
  progress.stats.bestDepth = Math.max(progress.stats.bestDepth, run.cleared.length);
  return earned;
}
