/**
 * Tower-side gambit node registry (defender programming). Same graph model, ports and
 * evaluator as unit gambits; only the condition/action vocabulary differs.
 */
import { RACES, type Race } from '../core/types';
import { UNITS } from '../data/units';
import { SHARED_NODE_TYPES, action, cond, pct, range, type Decision, type NodeTypeDef } from './nodeTypes';

export type TowerActionKind = 'targetFirst' | 'targetLast' | 'targetLowestHp' | 'targetHighestHp' | 'targetHealer' | 'targetShielded'
  | 'targetUnitType' | 'targetCluster' | 'overcharge' | 'holdFire';

export interface TowerGambitContext {
  enemiesInRange(): number;
  hpPct(): number;
  countInRange(filter: 'healer' | 'shielded' | string): number; // string = unit type id
  clusterSize(radius: number): number;
  attackerRace(): Race | null;
  leaderDistanceToExit(): number;
  abilityReady(): boolean;
  random(): number;
  canDo(d: Decision<TowerActionKind>): boolean;
}

const unitOpts = Object.keys(UNITS);
const n = (d: number, max = 20) => ({ key: 'n', label: 'N', kind: 'number' as const, min: 1, max, step: 1, default: d });

export const TOWER_NODE_TYPES: Record<string, NodeTypeDef> = {
  ...SHARED_NODE_TYPES,
  root: { ...SHARED_NODE_TYPES.root, label: 'Tower Brain', description: 'Targeting decision of this tower each tick.' },
  // conditions
  always: cond<TowerGambitContext>('always', 'Always', 'Always true.', [], () => true),
  enemiesAtLeast: cond<TowerGambitContext>('enemiesAtLeast', 'Enemies ≥ N', 'At least N attackers in range.', [n(3)], (c, p) => c.enemiesInRange() >= Number(p.n)),
  towerHpBelow: cond<TowerGambitContext>('towerHpBelow', 'Tower HP <', 'This tower is damaged below HP %.', [pct(50)], (c, p) => c.hpPct() < Number(p.pct)),
  healerInRange: cond<TowerGambitContext>('healerInRange', 'Healer in range', 'A unit with the Heal ability is in range.', [], (c) => c.countInRange('healer') > 0),
  shieldedInRange: cond<TowerGambitContext>('shieldedInRange', 'Shielded in range', 'A shielded unit is in range.', [], (c) => c.countInRange('shielded') > 0),
  clusterAtLeast: cond<TowerGambitContext>('clusterAtLeast', 'Cluster ≥ N', 'Some unit in range has ≥ N others within radius.', [n(4), range(50)],
    (c, p) => c.clusterSize(Number(p.range)) >= Number(p.n)),
  attackerRaceIs: cond<TowerGambitContext>('attackerRaceIs', 'Attacker race is', 'The attacking swarm is of this race.',
    [{ key: 'race', label: 'race', kind: 'select', options: RACES, default: 'biological' }], (c, p) => c.attackerRace() === p.race),
  leakImminent: cond<TowerGambitContext>('leakImminent', 'Leak imminent', 'Lead unit in range is within distance of the breach.', [range(200)],
    (c, p) => c.leaderDistanceToExit() <= Number(p.range)),
  unitTypeInRange: cond<TowerGambitContext>('unitTypeInRange', 'Unit type in range', 'A unit of this type is in range.',
    [{ key: 'unit', label: 'unit', kind: 'select', options: unitOpts, default: 'brute' }], (c, p) => c.countInRange(String(p.unit)) > 0),
  chance: cond<TowerGambitContext>('chance', 'Chance %', 'Random roll each tick (seeded).', [pct(25, 'chance %')], (c, p) => c.random() * 100 < Number(p.pct)),
  // actions (targeting modes + abilities)
  targetFirst: action('targetFirst', 'Target First', 'Unit furthest along the path.', undefined),
  targetLast: action('targetLast', 'Target Last', 'Unit least far along the path.', undefined),
  targetLowestHp: action('targetLowestHp', 'Focus Lowest HP', 'Finish off the weakest unit in range.', undefined),
  targetHighestHp: action('targetHighestHp', 'Focus Highest HP', 'Grind down the tankiest unit in range.', undefined),
  targetHealer: action('targetHealer', 'Prioritise Healers', 'Shoot units that can heal.', undefined),
  targetShielded: action('targetShielded', 'Prioritise Shielded', 'Shoot shielded units first.', undefined),
  targetUnitType: action('targetUnitType', 'Target Unit Type', 'Shoot a specific unit type.', undefined,
    [{ key: 'unit', label: 'unit', kind: 'select', options: unitOpts, default: 'brute' }]),
  targetCluster: action('targetCluster', 'Target Densest', 'Shoot the unit with most neighbours (great for splash/chain).', undefined),
  overcharge: action('overcharge', 'Overcharge', 'Double fire rate for 3 s (12 s cooldown).', 'overcharge'),
  holdFire: action('holdFire', 'Hold Fire', 'Do not shoot this tick.', undefined),
};
