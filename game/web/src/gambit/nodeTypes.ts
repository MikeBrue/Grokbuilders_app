/**
 * Gambit node-type registry. Pure data + pure functions: no DOM, no sim imports.
 *
 * Port kinds:
 *  - 'bool'   : a condition signal (Condition / Logic nodes output it)
 *  - 'action' : a candidate behaviour branch (Action / Selector nodes output it)
 * Wires always run OUTPUT -> INPUT and must connect ports of the same kind.
 */
import type { AbilityId, DamageType, TowerType } from '../core/types';
import { DAMAGE_TYPES, TOWER_TYPES } from '../core/types';

export type PortKind = 'bool' | 'action';
export type NodeCategory = 'root' | 'condition' | 'logic' | 'action' | 'flow';

export interface PortDef { id: string; kind: PortKind; label: string; optional?: boolean }
export type ParamValue = number | string;
export interface ParamDef {
  key: string; label: string; kind: 'number' | 'select';
  min?: number; max?: number; step?: number; options?: string[]; default: ParamValue;
}

export interface NodeTypeDef {
  type: string;
  category: NodeCategory;
  label: string;
  description: string;
  params: ParamDef[];
  inputs: (params: Record<string, ParamValue>) => PortDef[];
  outputs: PortDef[];
  /** Action nodes: ability the unit type / tower archetype must have. */
  ability?: AbilityId | string;
  /** Condition nodes: pure evaluation against the domain's context. */
  evalBool?: (ctx: any, p: Record<string, ParamValue>) => boolean;
  /** If true, node must be unlocked (talent or in-run reward) before use. */
  locked?: boolean;
}

/** What the evaluator can ask the world. Implemented by the sim (and by fakes in tests). */
export interface GambitContext {
  selfHpPct(): number;
  alliesInRange(range: number): number;
  lowestAllyHpPct(range: number): number; // 100 if none
  towersInRange(range: number, type: TowerType | 'any'): number;
  lastDamageType(): DamageType | null;
  abilityReady(a: AbilityId): boolean;
  shieldActive(): boolean;
  distanceToExit(): number; // px
  random(): number;         // [0,1)
  canDo(d: Decision): boolean;
}

export type ActionKind = 'advance' | 'retreat' | 'hold' | 'attack' | 'heal' | 'split' | 'shield' | 'emp' | 'adapt' | 'sprint';
export interface Decision<A extends string = ActionKind> { action: A; params: Record<string, ParamValue>; nodeId: string }
export type GraphDomain = 'unit' | 'tower';

export const when: PortDef = { id: 'when', kind: 'bool', label: 'when', optional: true };
const boolOut: PortDef[] = [{ id: 'out', kind: 'bool', label: 'out' }];
const actOut: PortDef[] = [{ id: 'out', kind: 'action', label: 'branch' }];
const noIn = () => [] as PortDef[];
export const towerOpts = ['any', ...TOWER_TYPES];
export const range = (d = 100): ParamDef => ({ key: 'range', label: 'range', kind: 'number', min: 10, max: 400, step: 10, default: d });
export const pct = (d: number, label = 'HP %'): ParamDef => ({ key: 'pct', label, kind: 'number', min: 1, max: 100, step: 1, default: d });

export function cond<C>(type: string, label: string, description: string, params: ParamDef[], evalBool: (ctx: C, p: Record<string, ParamValue>) => boolean, locked = false): NodeTypeDef {
  return { type, category: 'condition', label, description, params, inputs: noIn, outputs: boolOut, locked, evalBool };
}
export function action(type: string, label: string, description: string, ability: AbilityId | string | undefined, params: ParamDef[] = [], locked = false): NodeTypeDef {
  return { type, category: 'action', label, description, params, inputs: () => [when], outputs: actOut, ability, locked };
}

/** Nodes shared by every domain (unit + tower). */
export const SHARED_NODE_TYPES: Record<string, NodeTypeDef> = {
  root: { type: 'root', category: 'root', label: 'Brain', description: 'Final decision each tick.',
    params: [], inputs: () => [{ id: 'in', kind: 'action', label: 'decision' }], outputs: [] },

  // ---- flow ----
  selector: { type: 'selector', category: 'flow', label: 'Priority Selector',
    description: 'Tries branches top to bottom; the first valid branch wins (gambit order).',
    params: [{ key: 'slots', label: 'slots', kind: 'number', min: 1, max: 8, step: 1, default: 3 }],
    inputs: (p) => [when, ...Array.from({ length: clampInt(p.slots, 1, 8, 3) }, (_, i) => ({ id: `b${i + 1}`, kind: 'action' as const, label: `#${i + 1}`, optional: true }))],
    outputs: actOut },

  // ---- logic ----
  and: { type: 'and', category: 'logic', label: 'AND', description: 'True if both inputs are true.', params: [],
    inputs: () => [{ id: 'a', kind: 'bool', label: 'a' }, { id: 'b', kind: 'bool', label: 'b' }], outputs: boolOut },
  or: { type: 'or', category: 'logic', label: 'OR', description: 'True if either input is true.', params: [], locked: true,
    inputs: () => [{ id: 'a', kind: 'bool', label: 'a' }, { id: 'b', kind: 'bool', label: 'b' }], outputs: boolOut },
  not: { type: 'not', category: 'logic', label: 'NOT', description: 'Inverts its input.', params: [], locked: true,
    inputs: () => [{ id: 'a', kind: 'bool', label: 'a' }], outputs: boolOut },

};

/** Attacker-unit node registry. */
export const NODE_TYPES: Record<string, NodeTypeDef> = {
  ...SHARED_NODE_TYPES,
  // ---- conditions ----
  always: cond<GambitContext>('always', 'Always', 'Always true.', [], () => true),
  selfHpBelow: cond<GambitContext>('selfHpBelow', 'Self HP <', 'Own HP below a percentage.', [pct(50)], (c, p) => c.selfHpPct() < Number(p.pct)),
  selfHpAbove: cond<GambitContext>('selfHpAbove', 'Self HP >', 'Own HP above a percentage.', [pct(70)], (c, p) => c.selfHpPct() > Number(p.pct)),
  towerInRange: cond<GambitContext>('towerInRange', 'Tower in range', 'A tower of this type is within range.',
    [{ key: 'tower', label: 'tower', kind: 'select', options: towerOpts, default: 'any' }, range(100)],
    (c, p) => c.towersInRange(Number(p.range), p.tower as TowerType | 'any') > 0),
  towersAtLeast: cond<GambitContext>('towersAtLeast', 'Towers ≥ N', 'At least N towers (of type) within range.',
    [{ key: 'n', label: 'N', kind: 'number', min: 1, max: 10, step: 1, default: 2 },
     { key: 'tower', label: 'tower', kind: 'select', options: towerOpts, default: 'any' }, range(120)],
    (c, p) => c.towersInRange(Number(p.range), p.tower as TowerType | 'any') >= Number(p.n), true),
  allyHpBelow: cond<GambitContext>('allyHpBelow', 'Ally HP <', 'An ally within range is below HP %.', [pct(60), range(80)], (c, p) => c.lowestAllyHpPct(Number(p.range)) < Number(p.pct), true),
  alliesAtLeast: cond<GambitContext>('alliesAtLeast', 'Allies ≥ N', 'At least N allies within range.',
    [{ key: 'n', label: 'N', kind: 'number', min: 1, max: 20, step: 1, default: 3 }, range(80)], (c, p) => c.alliesInRange(Number(p.range)) >= Number(p.n), true),
  lastHitBy: cond<GambitContext>('lastHitBy', 'Last hit by', 'Last damage taken was of this type.',
    [{ key: 'dmg', label: 'damage', kind: 'select', options: DAMAGE_TYPES, default: 'thermal' }], (c, p) => c.lastDamageType() === (p.dmg as DamageType)),
  nearExit: cond<GambitContext>('nearExit', 'Near exit', 'Within distance of the breach point.', [range(150)], (c, p) => c.distanceToExit() <= Number(p.range), true),
  shieldUp: cond<GambitContext>('shieldUp', 'Shielded', 'Unit currently has a shield.', [], (c) => c.shieldActive()),
  chance: cond<GambitContext>('chance', 'Chance %', 'Random roll each tick (seeded).', [pct(25, 'chance %')], (c, p) => c.random() * 100 < Number(p.pct), true),

  // ---- actions ----
  advance: action('advance', 'Advance', 'Move along the path toward the breach.', undefined),
  retreat: action('retreat', 'Retreat', 'Back off along the path.', undefined, [], true),
  hold: action('hold', 'Hold', 'Stand still.', undefined, [], true),
  attack: action('attack', 'Attack Tower', 'Shoot/smash a tower in attack range.', 'attack',
    [{ key: 'target', label: 'target', kind: 'select', options: ['nearest', 'weakest', 'strongest', ...TOWER_TYPES], default: 'nearest' }]),
  heal: action('heal', 'Heal Ally', 'Heal the most wounded ally nearby.', 'heal'),
  split: action('split', 'Split', 'Divide into two units sharing HP.', 'split'),
  shield: action('shield', 'Project Shield', 'Shield self and nearby allies.', 'shield'),
  emp: action('emp', 'EMP Pulse', 'Disable towers in radius.', 'emp'),
  adapt: action('adapt', 'Adapt', 'Shift resistance toward last damage type.', 'adapt'),
  sprint: action('sprint', 'Sprint', 'Burst of speed at a small HP cost.', 'sprint'),
};

export function clampInt(v: unknown, min: number, max: number, dflt: number): number {
  const n = typeof v === 'number' && Number.isFinite(v) ? Math.round(v) : dflt;
  return Math.max(min, Math.min(max, n));
}

export function defaultParams(type: string): Record<string, ParamValue> {
  const def = NODE_TYPES[type];
  const p: Record<string, ParamValue> = {};
  if (def) for (const pd of def.params) p[pd.key] = pd.default;
  return p;
}

/** Node types that are always available without unlocks. */
export const BASE_NODE_TYPES = Object.values(NODE_TYPES).filter((d) => !d.locked).map((d) => d.type);
export const LOCKED_NODE_TYPES = Object.values(NODE_TYPES).filter((d) => d.locked).map((d) => d.type);
