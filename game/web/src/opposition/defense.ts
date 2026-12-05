/**
 * Defender side: serializable defense loadouts on build slots, the DefenderController
 * abstraction (scripted / AI / human), and deterministic verification against swarms.
 */
import { Rng } from '../core/rng';
import { TOWER_TYPES, dist, type Race, type TowerType } from '../core/types';
import { MAX_TIER, TOWERS, towerCost, type TowerPath } from '../data/towers';
import { UNITS } from '../data/units';
import { buildPriorityGraph, type Row } from '../gambit/defaults';
import { parseGraph, validateGraph, type GambitGraph } from '../gambit/graph';
import { baseTypes } from '../gambit/registry';
import { DEFAULT_TOWER_ROWS } from '../gambit/towerDefaults';
import { MAP_H, MAP_W, PATHS, distToPath, generateLevel, pathLength, pointAt, type EncounterKind, type LevelDef } from '../sim/levels';
import { NORMALIZED, type MatchRules } from './rules';
import { pairSeed, replaySwarm, type SwarmLoadout } from './swarm';

// ------------------------------------------------------------------ budgets & slots
export type BudgetTierId = 'skirmish' | 'standard' | 'siege';
export const BUDGET_TIERS: Record<BudgetTierId, { name: string; defense: number; attack: number; quota: number }> = {
  skirmish: { name: 'Skirmish', defense: 480, attack: 260, quota: 6 },
  standard: { name: 'Standard', defense: 640, attack: 380, quota: 8 },
  siege: { name: 'Siege', defense: 760, attack: 520, quota: 10 },
};

export interface BuildSlot { id: number; x: number; y: number }
const slotCache = new Map<number, BuildSlot[]>();
/** Allowed build slots for a map template (deterministic). */
export function buildSlots(template: number): BuildSlot[] {
  if (slotCache.has(template)) return slotCache.get(template)!;
  const path = PATHS[template]; const L = pathLength(path); const out: BuildSlot[] = [];
  for (let s = 40; s < L - 30; s += 58) {
    const a = pointAt(path, s), b = pointAt(path, s + 1);
    const dx = b.x - a.x, dy = b.y - a.y, len = Math.hypot(dx, dy) || 1;
    for (const side of [-1, 1]) {
      const q = { x: Math.round(a.x - (dy / len) * 50 * side), y: Math.round(a.y + (dx / len) * 50 * side) };
      if (q.x < 24 || q.y < 24 || q.x > MAP_W - 24 || q.y > MAP_H - 24) continue;
      if (distToPath(path, q) < 36) continue;
      if (out.some((o) => dist(o, q) < 46)) continue;
      out.push({ id: out.length, ...q });
    }
  }
  slotCache.set(template, out); return out;
}

// ------------------------------------------------------------------ loadout
export interface PlacedTower { slot: number; type: TowerType; level: number; path?: TowerPath }
export interface DefenseLoadout {
  kind: 'defense'; version: 1; id: string; name: string; author: string;
  template: number; tier: BudgetTierId; seed: number;
  towers: PlacedTower[];
  graphs: Partial<Record<TowerType, GambitGraph>>;
  createdAt: number;
}

export const defenseCost = (d: Pick<DefenseLoadout, 'towers'>) => d.towers.reduce((a, t) => a + towerCost(t.type, t.level), 0);

export function defenseToLevel(d: DefenseLoadout): LevelDef {
  const slots = buildSlots(d.template); const tier = BUDGET_TIERS[d.tier];
  return { seed: d.seed, depth: 0, kind: 'community', path: PATHS[d.template], quota: tier.quota, budget: tier.attack, name: d.name,
    towers: d.towers.map((t) => ({ type: t.type, x: slots[t.slot].x, y: slots[t.slot].y, level: t.level, ...(t.level >= 2 ? { path: t.path ?? 'a' } : {}) })),
    towerGraphs: d.graphs };
}

export interface DefenseLimits { archetypes?: Set<TowerType>; maxTier?: number }
export function validateDefense(d: DefenseLoadout, limits: DefenseLimits = {}): string[] {
  const errs: string[] = [];
  if (!PATHS[d.template]) return ['unknown map template'];
  if (!BUDGET_TIERS[d.tier]) return ['unknown budget tier'];
  const slots = buildSlots(d.template); const used = new Set<number>();
  for (const t of d.towers) {
    if (!slots[t.slot]) errs.push(`slot ${t.slot} does not exist`);
    if (used.has(t.slot)) errs.push(`slot ${t.slot} used twice`); used.add(t.slot);
    if (!TOWERS[t.type]) { errs.push(`unknown tower ${t.type}`); continue; }
    if (!(t.level >= 1 && t.level <= MAX_TIER)) errs.push(`${TOWERS[t.type].name}: tier ${t.level} out of range`);
    if (limits.archetypes && !limits.archetypes.has(t.type)) errs.push(`${TOWERS[t.type].name} is not unlocked for your defender rank`);
    if (limits.maxTier && t.level > limits.maxTier) errs.push(`tier ${t.level} needs a higher defender rank`);
    if (t.path && t.path !== 'a' && t.path !== 'b') errs.push('bad upgrade path');
  }
  const cost = defenseCost(d), budget = BUDGET_TIERS[d.tier].defense;
  if (cost > budget) errs.push(`over budget: ${cost} / ${budget}`);
  const allowed = new Set(baseTypes('tower'));
  for (const [type, g] of Object.entries(d.graphs)) {
    if (!g) continue;
    const v = validateGraph(g, { abilities: TOWERS[type as TowerType]?.abilities ?? [], allowedTypes: allowed });
    if (!v.ok || g.domain !== 'tower') errs.push(`${TOWERS[type as TowerType]?.name ?? type} graph: ${v.errors[0]?.message ?? 'not a tower graph'}`);
  }
  return errs;
}

export function parseDefense(raw: any): DefenseLoadout {
  if (!raw || raw.kind !== 'defense' || !Array.isArray(raw.towers)) throw new Error('not a defense loadout');
  const graphs: Partial<Record<TowerType, GambitGraph>> = {};
  for (const [k, g] of Object.entries(raw.graphs ?? {})) if (TOWERS[k as TowerType]) graphs[k as TowerType] = parseGraph(g);
  return { kind: 'defense', version: 1, id: String(raw.id), name: String(raw.name ?? 'Unnamed defense').slice(0, 60), author: String(raw.author ?? 'anon').slice(0, 40),
    template: Number(raw.template) | 0, tier: (BUDGET_TIERS[raw.tier as BudgetTierId] ? raw.tier : 'standard') as BudgetTierId, seed: Number(raw.seed) >>> 0,
    towers: raw.towers.map((t: any) => ({ slot: Number(t.slot) | 0, type: t.type, level: Number(t.level) | 0, ...(t.path ? { path: t.path } : {}) })),
    graphs, createdAt: Number(raw.createdAt) || 0 };
}

// ------------------------------------------------------------------ controllers
export interface DefenseRequest {
  attackerRace: Race; seed: number;
  template?: number; tier?: BudgetTierId;
  /** Campaign placement (scripted levels). */
  depth?: number; kind?: EncounterKind;
  /** Scouting info about the attacker (used by hard AI). */
  scouting?: SwarmLoadout | null;
  /** Restrict the build (Defender Mode suggestions respect the player's defender rank). */
  limits?: { archetypes?: ReadonlySet<TowerType>; maxTier?: number };
}
export interface DefenderController {
  readonly kind: 'scripted' | 'ai' | 'human';
  /** Produce the level the attacker will face. */
  level(req: DefenseRequest): LevelDef;
}

/** (a) The hand-authored / run-generated campaign layouts. */
export class ScriptedLevelDefender implements DefenderController {
  readonly kind = 'scripted' as const;
  level(req: DefenseRequest): LevelDef { return generateLevel(req.seed, req.depth ?? 0, req.kind ?? 'battle'); }
}

/** (c) A player-built defense (defender mode / community uploads). */
export class HumanDefender implements DefenderController {
  readonly kind = 'human' as const;
  constructor(readonly loadout: DefenseLoadout) {}
  level(): LevelDef { return defenseToLevel(this.loadout); }
}

export type AIDifficulty = 'easy' | 'normal' | 'hard';

const RACE_WEIGHTS: Record<Race, Record<TowerType, number>> = {
  biological: { flame: 3, tesla: 2.5, mortar: 2, gun: 1, frost: 1, pulse: 0.3 },
  adaptable: { gun: 1.5, flame: 1.5, tesla: 1.5, frost: 1.2, mortar: 1.2, pulse: 0.8 },
  technological: { tesla: 3, pulse: 2.5, gun: 1.2, frost: 1, mortar: 1, flame: 0.6 },
};
const PATH_PICK: Record<TowerType, (r: Race) => TowerPath> = {
  gun: (r) => (r === 'biological' ? 'a' : 'b'), flame: () => 'a', tesla: (r) => (r === 'biological' ? 'a' : 'b'),
  frost: (r) => (r === 'technological' ? 'b' : 'a'), pulse: (r) => (r === 'technological' ? 'a' : 'b'), mortar: (r) => (r === 'biological' ? 'a' : 'b'),
};

/** Scouting summary used by the hard AI. */
export function scout(swarm: SwarmLoadout | null | undefined) {
  if (!swarm || !swarm.roster.length) return null;
  const n = swarm.roster.length;
  const cheap = swarm.roster.filter((u) => UNITS[u].cost <= 15).length / n;
  const healers = swarm.roster.filter((u) => UNITS[u].abilities.includes('heal')).length;
  const shielders = swarm.roster.filter((u) => UNITS[u].abilities.includes('shield')).length;
  const empers = swarm.roster.filter((u) => UNITS[u].abilities.includes('emp')).length;
  const tanks = swarm.roster.filter((u) => UNITS[u].hp >= 200).length / n;
  return { cheap, healers, shielders, empers, tanks, n };
}

/** (b) Heuristic AI defender that builds a DefenseLoadout from a budget. */
export class AIDefender implements DefenderController {
  readonly kind = 'ai' as const;
  constructor(readonly difficulty: AIDifficulty) {}

  level(req: DefenseRequest): LevelDef { return defenseToLevel(this.defense(req)); }

  weights(race: Race, scouting?: SwarmLoadout | null): Record<TowerType, number> {
    if (this.difficulty === 'easy') return Object.fromEntries(TOWER_TYPES.map((t) => [t, 1])) as Record<TowerType, number>;
    const w = { ...RACE_WEIGHTS[race] };
    const s = this.difficulty === 'hard' ? scout(scouting) : null;
    if (s) {
      if (s.cheap > 0.5) { w.flame += 1.5; w.tesla += 1.5; w.mortar += 1.5; }
      if (s.shielders) w.pulse += 2;
      if (s.tanks > 0.3) { w.gun += 1; w.frost += 1; }
      if (s.empers) w.mortar += 1; // out-range EMP carriers
    }
    return w;
  }

  defense(req: DefenseRequest): DefenseLoadout {
    const rng = new Rng(req.seed ^ 0xdef);
    const template = req.template ?? rng.int(0, PATHS.length - 1);
    const tierId = req.tier ?? 'standard'; const budget = BUDGET_TIERS[tierId].defense;
    const slots = buildSlots(template); const path = PATHS[template];
    const w = this.weights(req.attackerRace, req.scouting);
    if (req.limits?.archetypes) for (const t of TOWER_TYPES) if (!req.limits.archetypes.has(t)) w[t] = 0;
    const coverage = (slot: BuildSlot, r: number) => { let c = 0; const L = pathLength(path); for (let s = 0; s < L; s += 10) if (dist(pointAt(path, s), slot) <= r) c += 1 + s / L; return c; };
    const spendable = this.difficulty === 'easy' ? budget * 0.7 : budget;
    const towerShare = this.difficulty === 'easy' ? 1 : this.difficulty === 'normal' ? 0.75 : 0.65;
    const towers: PlacedTower[] = []; let spent = 0;
    const free = new Set(slots.map((s) => s.id));
    const pickType = (): TowerType => {
      const entries = TOWER_TYPES.map((t) => [t, w[t]] as const);
      // diversity: adaptable swarms adapt to one damage type, so penalise repeats
      const counts = new Map<string, number>(); for (const t of towers) counts.set(TOWERS[t.type].damageType, (counts.get(TOWERS[t.type].damageType) ?? 0) + 1);
      const adj = entries.map(([t, x]) => [t, req.attackerRace === 'adaptable' && this.difficulty !== 'easy' ? x / (1 + (counts.get(TOWERS[t].damageType) ?? 0)) : x] as const);
      const tot = adj.reduce((a, [, x]) => a + x, 0); let r = rng.next() * tot;
      for (const [t, x] of adj) { if ((r -= x) <= 0) return t; }
      return adj[0][0];
    };
    let guard = 0;
    while (free.size && guard++ < 200) {
      const type = pickType(); const c = TOWERS[type].cost;
      if (spent + c > spendable * towerShare) { if (spent + 45 > spendable * towerShare) break; else continue; }
      let slotId: number;
      if (this.difficulty === 'easy') slotId = rng.pick([...free]);
      else slotId = [...free].map((id) => [id, coverage(slots[id], TOWERS[type].range)] as const).sort((a, b) => b[1] - a[1] || a[0] - b[0])[0][0];
      free.delete(slotId); towers.push({ slot: slotId, type, level: 1 }); spent += c;
    }
    // upgrades with the leftover budget
    if (this.difficulty !== 'easy') {
      const maxTier = Math.min(this.difficulty === 'hard' ? 3 : 2, req.limits?.maxTier ?? 3);
      let progress = true;
      while (progress) {
        progress = false;
        for (const t of [...towers].sort((a, b) => w[b.type] - w[a.type])) {
          if (t.level >= maxTier) continue;
          const delta = towerCost(t.type, t.level + 1) - towerCost(t.type, t.level);
          if (spent + delta > spendable) continue;
          t.level++; spent += delta; progress = true;
          if (t.level === 2) t.path = PATH_PICK[t.type](req.attackerRace);
        }
      }
      // fill leftover with cheap towers
      for (const type of (['frost', 'gun'] as TowerType[]).filter((t) => w[t] > 0)) while (free.size && spent + TOWERS[type].cost <= spendable) {
        const id = [...free].map((i) => [i, coverage(slots[i], TOWERS[type].range)] as const).sort((a, b) => b[1] - a[1] || a[0] - b[0])[0][0];
        free.delete(id); towers.push({ slot: id, type, level: 1 }); spent += TOWERS[type].cost;
      }
    }
    return { kind: 'defense', version: 1, id: `ai-${this.difficulty}-${req.seed.toString(36)}`, name: `AI ${this.difficulty} defense`, author: 'AI',
      template, tier: tierId, seed: req.seed >>> 0, towers, graphs: this.graphs(towers, req), createdAt: 0 };
  }

  /** Hard AI programs its towers from scouting; others use default tower graphs. */
  graphs(towers: PlacedTower[], req: DefenseRequest): Partial<Record<TowerType, GambitGraph>> {
    if (this.difficulty !== 'hard') return {};
    const s = scout(req.scouting); const out: Partial<Record<TowerType, GambitGraph>> = {};
    for (const type of new Set(towers.map((t) => t.type))) {
      const rows: Row[] = [{ when: { type: 'leakImminent', params: { range: 160 } }, action: 'targetFirst' }];
      if (s?.healers && type !== 'mortar') rows.push({ when: { type: 'healerInRange' }, action: 'targetHealer' });
      if (s?.shielders && (type === 'pulse' || type === 'tesla')) rows.push({ action: 'targetShielded' });
      if (s && s.tanks > 0.3 && type === 'gun') rows.push({ action: 'targetHighestHp' });
      rows.push(...DEFAULT_TOWER_ROWS[type].filter((r) => r.action !== 'targetFirst' || r.when));
      rows.push({ action: 'targetFirst' });
      out[type] = buildPriorityGraph(type, rows.slice(0, 6), 'tower');
    }
    return out;
  }
}

// ------------------------------------------------------------------ verification
export interface VerificationEntry { swarmId: string; swarmName: string; race: Race; attackerWon: boolean; breached: number; quota: number; time: number }
export interface VerificationReport { held: boolean; rules: MatchRules; entries: VerificationEntry[]; proof: string }

export const MIN_TEST_SWARMS = 2;

export function fnv(str: string): string {
  let h = 2166136261; for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); }
  return (h >>> 0).toString(16).padStart(8, '0');
}

/** Replay a defense against each test swarm. Fully deterministic: same inputs → same report. */
export function verifyDefense(d: DefenseLoadout, swarms: SwarmLoadout[], rules: MatchRules = NORMALIZED): VerificationReport {
  const level = defenseToLevel(d);
  const entries = swarms.map((s) => {
    const r = replaySwarm(level, s, rules, pairSeed(d.seed, s.id));
    return { swarmId: s.id, swarmName: s.name, race: s.race, attackerWon: r.won, breached: r.breached, quota: r.quota, time: +r.time.toFixed(3) };
  });
  const held = swarms.length >= MIN_TEST_SWARMS && entries.every((e) => !e.attackerWon) && validateDefense(d).length === 0;
  const proof = fnv(JSON.stringify({ d: { ...d, name: '', author: '', createdAt: 0 }, s: swarms.map((s) => s.id), rules, entries }));
  return { held, rules, entries, proof };
}
