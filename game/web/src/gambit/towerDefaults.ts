/** Default tower gambit graphs per archetype. */
import type { TowerType } from '../core/types';
import { TOWERS } from '../data/towers';
import { buildPriorityGraph, type Row } from './defaults';
import type { GambitGraph } from './graph';

const first: Row = { action: 'targetFirst' };
export const DEFAULT_TOWER_ROWS: Record<TowerType, Row[]> = {
  gun: [{ when: { type: 'enemiesAtLeast', params: { n: 4 } }, action: 'overcharge' }, first],
  flame: [{ when: { type: 'clusterAtLeast', params: { n: 3, range: 40 } }, action: 'targetCluster' }, first],
  tesla: [{ when: { type: 'clusterAtLeast', params: { n: 3, range: 60 } }, action: 'overcharge' }, { action: 'targetCluster' }, first],
  frost: [first],
  pulse: [{ action: 'targetShielded' }, { when: { type: 'enemiesAtLeast', params: { n: 3 } }, action: 'overcharge' }, first],
  mortar: [{ action: 'targetCluster' }, first],
};

export function defaultTowerGraph(type: TowerType): GambitGraph {
  if (!TOWERS[type]) throw new Error(`unknown tower ${type}`);
  return buildPriorityGraph(type, DEFAULT_TOWER_ROWS[type], 'tower');
}

/** Simplest tower brain: always shoot the unit closest to the exit. Used by early scripted levels. */
export function basicTowerGraph(type: TowerType): GambitGraph {
  return buildPriorityGraph(type, [first], 'tower');
}
