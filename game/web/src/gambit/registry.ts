import type { GambitGraph } from './graph';
import { NODE_TYPES, type GraphDomain, type NodeTypeDef } from './nodeTypes';
import { TOWER_NODE_TYPES } from './towerNodes';

export function registryFor(domain: GraphDomain | undefined): Record<string, NodeTypeDef> {
  return domain === 'tower' ? TOWER_NODE_TYPES : NODE_TYPES;
}
export const graphRegistry = (g: Pick<GambitGraph, 'domain'>) => registryFor(g.domain);
export function baseTypes(domain: GraphDomain): string[] {
  return Object.values(registryFor(domain)).filter((d) => !d.locked || domain === 'tower').map((d) => d.type);
}
