/**
 * Data-driven talent trees, one per race, plus pure purchase/refund rules.
 * A talent can only ever be owned by, bought for, or applied to its own race.
 */
import type { Race } from '../core/types';
import { RaceIsolationError, type Modifier, type StatId } from './modifiers';

export type TalentEffect =
  | { kind: 'mod'; stat: StatId; op: 'add' | 'mul'; perRank: number; unitType?: string }
  | { kind: 'unlockNode'; nodeTypes: string[] }
  | { kind: 'unlockUnit'; unitType: string };

export interface TalentDef {
  id: string; race: Race; name: string; description: string;
  /** Layout position in the tree view (grid units). */
  col: number; row: number;
  maxRank: number;
  /** Cost of each rank (index 0 = rank 1). */
  cost: number[];
  requires: { id: string; rank: number }[];
  effects: TalentEffect[];
}

const T = (race: Race, id: string, name: string, description: string, col: number, row: number, cost: number[],
  effects: TalentEffect[], requires: { id: string; rank: number }[] = []): TalentDef =>
  ({ id, race, name, description, col, row, maxRank: cost.length, cost, requires, effects });
const mod = (stat: StatId, op: 'add' | 'mul', perRank: number, unitType?: string): TalentEffect => ({ kind: 'mod', stat, op, perRank, unitType });
const req = (id: string, rank = 1) => ({ id, rank });

export const TALENT_TREES: Record<Race, TalentDef[]> = {
  biological: [
    T('biological', 'bio_hide', 'Thick Hide', '+8% max HP per rank.', 0, 0, [5, 10, 15], [mod('maxHp', 'mul', 0.08)]),
    T('biological', 'bio_pools', 'Spawning Pools', '+15 starting budget per rank.', 2, 0, [6, 12], [mod('startBudget', 'add', 15)]),
    T('biological', 'bio_mitosis', 'Rapid Mitosis', '+1 HP regen/s per rank.', 0, 1, [8, 12, 16], [mod('hpRegen', 'add', 1)], [req('bio_hide')]),
    T('biological', 'bio_chitin', 'Chitin Carapace', '+8% thermal resistance per rank.', 1, 1, [8, 12, 16], [mod('resistThermal', 'add', 0.08)], [req('bio_hide', 2)]),
    T('biological', 'bio_adrenal', 'Adrenal Glands', '+6% speed per rank.', 2, 1, [8, 14], [mod('speed', 'mul', 0.06)], [req('bio_pools')]),
    T('biological', 'bio_brood', 'Brood Gestation', 'Unlocks the Broodmother for every bio run.', 3, 1, [20], [{ kind: 'unlockUnit', unitType: 'broodmother' }], [req('bio_pools')]),
    T('biological', 'bio_fission', 'Fission Sacs', '+12% chance per rank that a dying unit bursts into a Swarmling.', 0, 2, [12, 16, 22], [mod('deathSplitChance', 'add', 0.12)], [req('bio_mitosis')]),
    T('biological', 'bio_acid', 'Acid Blood', '+10% damage per rank.', 1, 2, [10, 15, 20], [mod('damage', 'mul', 0.1)], [req('bio_chitin')]),
    T('biological', 'bio_instinct', 'Pack Instinct', 'Unlocks gambit nodes: Ally HP <, Allies ≥ N.', 2, 2, [14], [{ kind: 'unlockNode', nodeTypes: ['allyHpBelow', 'alliesAtLeast'] }], [req('bio_adrenal')]),
    T('biological', 'bio_ganglia', 'Neural Ganglia', '+1 gambit action slot per rank.', 2, 3, [15, 25], [mod('gambitSlots', 'add', 1)], [req('bio_instinct')]),
    T('biological', 'bio_hive', 'Hive Mind', 'Unlocks OR / NOT nodes and +10% Biomass gain.', 1, 4, [30],
      [{ kind: 'unlockNode', nodeTypes: ['or', 'not'] }, mod('essenceGain', 'mul', 0.1)], [req('bio_ganglia'), req('bio_fission')]),
  ],
  adaptable: [
    T('adaptable', 'ad_plastic', 'Plasticity', '+25% adaptation speed per rank.', 0, 0, [5, 10, 15], [mod('adaptSpeed', 'mul', 0.25)]),
    T('adaptable', 'ad_tissue', 'Dense Tissue', '+6% max HP per rank.', 2, 0, [5, 10, 15], [mod('maxHp', 'mul', 0.06)]),
    T('adaptable', 'ad_bank', 'Gene Bank', '+15 starting budget per rank.', 3, 0, [6, 12], [mod('startBudget', 'add', 15)]),
    T('adaptable', 'ad_sense', 'Threat Sense', 'Unlocks gambit nodes: Towers ≥ N, Near exit.', 0, 1, [12], [{ kind: 'unlockNode', nodeTypes: ['towersAtLeast', 'nearExit'] }], [req('ad_plastic')]),
    T('adaptable', 'ad_memory', 'Immune Memory', '+10% max adaptation resistance per rank.', 1, 1, [10, 16], [mod('adaptCap', 'add', 0.1)], [req('ad_plastic', 2)]),
    T('adaptable', 'ad_spectrum', 'Broad Spectrum', '+5% to all resistances per rank.', 2, 1, [10, 15, 20], [mod('resistAll', 'add', 0.05)], [req('ad_tissue')]),
    T('adaptable', 'ad_chimera', 'Chimeric Splice', 'Unlocks the Chimera for every adaptable run.', 3, 1, [20], [{ kind: 'unlockUnit', unitType: 'chimera' }], [req('ad_bank')]),
    T('adaptable', 'ad_cortex', 'Distributed Cortex', '+1 gambit action slot per rank.', 0, 2, [15, 25], [mod('gambitSlots', 'add', 1)], [req('ad_sense')]),
    T('adaptable', 'ad_mitosis', 'Fast Mitosis', '+12% ability cooldown rate per rank.', 2, 2, [12, 18], [mod('cooldownRate', 'mul', 0.12)], [req('ad_spectrum')]),
    T('adaptable', 'ad_symbiosis', 'Symbiosis', '+20% heal power per rank.', 3, 2, [10, 15], [mod('healPower', 'mul', 0.2)], [req('ad_chimera')]),
    T('adaptable', 'ad_genome', 'Recursive Genome', 'Unlocks OR / NOT / Chance nodes and +10% Genes gain.', 1, 3, [30],
      [{ kind: 'unlockNode', nodeTypes: ['or', 'not', 'chance'] }, mod('essenceGain', 'mul', 0.1)], [req('ad_cortex'), req('ad_memory')]),
  ],
  technological: [
    T('technological', 'te_plating', 'Alloy Plating', '+8% max HP per rank.', 0, 0, [5, 10, 15], [mod('maxHp', 'mul', 0.08)]),
    T('technological', 'te_targeting', 'Targeting Suite', '+10% damage per rank.', 2, 0, [6, 12, 18], [mod('damage', 'mul', 0.1)]),
    T('technological', 'te_procure', 'Procurement', '+15 starting budget per rank.', 3, 0, [6, 12], [mod('startBudget', 'add', 15)]),
    T('technological', 'te_capacitor', 'Capacitor Banks', '+15% shield strength per rank.', 0, 1, [8, 12, 16], [mod('shieldStrength', 'mul', 0.15)], [req('te_plating')]),
    T('technological', 'te_insulation', 'Insulation', '+10% energy resistance per rank.', 1, 1, [8, 14], [mod('resistEnergy', 'add', 0.1)], [req('te_plating')]),
    T('technological', 'te_os', 'Tactical OS', 'Unlocks gambit nodes: Towers ≥ N, Retreat, Hold.', 2, 1, [12], [{ kind: 'unlockNode', nodeTypes: ['towersAtLeast', 'retreat', 'hold'] }], [req('te_targeting')]),
    T('technological', 'te_disruptor', 'Disruptor Schematics', 'Unlocks the Disruptor for every tech run.', 3, 1, [20], [{ kind: 'unlockUnit', unitType: 'disruptor' }], [req('te_procure')]),
    T('technological', 'te_coils', 'Overcharged Coils', '+0.5 s EMP duration per rank.', 3, 2, [10, 15, 20], [mod('empDuration', 'add', 0.5)], [req('te_disruptor')]),
    T('technological', 'te_cpu', 'Coprocessor', '+1 gambit action slot per rank.', 2, 2, [15, 25], [mod('gambitSlots', 'add', 1)], [req('te_os')]),
    T('technological', 'te_overclock', 'Overclock', '+8% speed and attack rate per rank.', 0, 2, [12, 18], [mod('speed', 'mul', 0.08), mod('attackRate', 'mul', 0.08)], [req('te_capacitor')]),
    T('technological', 'te_boolean', 'Boolean Core', 'Unlocks OR / NOT / Near exit nodes and +10% Data gain.', 1, 3, [30],
      [{ kind: 'unlockNode', nodeTypes: ['or', 'not', 'nearExit'] }, mod('essenceGain', 'mul', 0.1)], [req('te_cpu'), req('te_insulation')]),
  ],
};

export const CURRENCY_NAME: Record<Race, string> = { biological: 'Biomass', adaptable: 'Genes', technological: 'Data' };

export function talentDef(race: Race, id: string): TalentDef | undefined {
  return TALENT_TREES[race].find((t) => t.id === id);
}
/** Owning race of any talent id (undefined if unknown). */
export function talentRace(id: string): Race | undefined {
  for (const race of Object.keys(TALENT_TREES) as Race[]) if (talentDef(race, id)) return race;
  return undefined;
}

/** The minimal per-race state the rules operate on. */
export interface TalentState { race: Race; essence: number; talents: Record<string, number> }

export type RuleResult = { ok: true } | { ok: false; reason: string };

export function canPurchase(s: TalentState, id: string): RuleResult {
  const t = talentDef(s.race, id);
  if (!t) {
    const other = talentRace(id);
    return { ok: false, reason: other ? `${id} belongs to the ${other} tree, not ${s.race}` : `unknown talent ${id}` };
  }
  const rank = s.talents[id] ?? 0;
  if (rank >= t.maxRank) return { ok: false, reason: 'already at max rank' };
  for (const r of t.requires) {
    if ((s.talents[r.id] ?? 0) < r.rank) return { ok: false, reason: `requires ${talentDef(s.race, r.id)?.name ?? r.id} rank ${r.rank}` };
  }
  const cost = t.cost[rank];
  if (s.essence < cost) return { ok: false, reason: `needs ${cost} ${CURRENCY_NAME[s.race]} (have ${s.essence})` };
  return { ok: true };
}

export function purchase(s: TalentState, id: string): RuleResult {
  const chk = canPurchase(s, id); if (!chk.ok) return chk;
  const t = talentDef(s.race, id)!; const rank = s.talents[id] ?? 0;
  s.essence -= t.cost[rank]; s.talents[id] = rank + 1;
  return { ok: true };
}

export function canRefund(s: TalentState, id: string): RuleResult {
  const t = talentDef(s.race, id);
  if (!t) return { ok: false, reason: `talent ${id} is not in the ${s.race} tree` };
  const rank = s.talents[id] ?? 0;
  if (rank <= 0) return { ok: false, reason: 'not owned' };
  for (const other of TALENT_TREES[s.race]) {
    if ((s.talents[other.id] ?? 0) <= 0) continue;
    const need = other.requires.find((r) => r.id === id);
    if (need && rank - 1 < need.rank) return { ok: false, reason: `${other.name} depends on it` };
  }
  return { ok: true };
}

/** Refund one rank, returning its full cost. */
export function refund(s: TalentState, id: string): RuleResult {
  const chk = canRefund(s, id); if (!chk.ok) return chk;
  const t = talentDef(s.race, id)!; const rank = s.talents[id];
  s.essence += t.cost[rank - 1];
  if (rank - 1 === 0) delete s.talents[id]; else s.talents[id] = rank - 1;
  return { ok: true };
}

/** Refund the whole tree. */
export function refundAll(s: TalentState): number {
  let total = 0;
  for (const [id, rank] of Object.entries(s.talents)) {
    const t = talentDef(s.race, id); if (!t) continue;
    for (let i = 0; i < rank; i++) total += t.cost[i];
  }
  s.essence += total; s.talents = {};
  return total;
}

/** Modifiers granted by owned talents of exactly this race. Foreign ids are ignored. */
export function talentModifiers(s: TalentState): Modifier[] {
  const out: Modifier[] = [];
  for (const [id, rank] of Object.entries(s.talents)) {
    const t = talentDef(s.race, id); if (!t || rank <= 0) continue;
    for (const e of t.effects) if (e.kind === 'mod')
      out.push({ race: s.race, stat: e.stat, op: e.op, value: e.perRank * Math.min(rank, t.maxRank), unitType: e.unitType, source: `talent:${id}` });
  }
  return out;
}

export function talentUnlocks(s: TalentState): { nodeTypes: string[]; unitTypes: string[] } {
  const nodeTypes = new Set<string>(), unitTypes = new Set<string>();
  for (const [id, rank] of Object.entries(s.talents)) {
    const t = talentDef(s.race, id); if (!t || rank <= 0) continue;
    for (const e of t.effects) {
      if (e.kind === 'unlockNode') e.nodeTypes.forEach((n) => nodeTypes.add(n));
      if (e.kind === 'unlockUnit') unitTypes.add(e.unitType);
    }
  }
  return { nodeTypes: [...nodeTypes], unitTypes: [...unitTypes] };
}

export function validateTrees(): string[] {
  const problems: string[] = [];
  for (const [race, tree] of Object.entries(TALENT_TREES) as [Race, TalentDef[]][]) {
    const ids = new Set(tree.map((t) => t.id));
    for (const t of tree) {
      if (t.race !== race) problems.push(`${t.id} race mismatch`);
      for (const r of t.requires) {
        if (!ids.has(r.id)) problems.push(`${t.id} requires foreign/unknown ${r.id}`);
        else if (r.rank > tree.find((x) => x.id === r.id)!.maxRank) problems.push(`${t.id} requires impossible rank`);
      }
    }
  }
  return problems;
}
