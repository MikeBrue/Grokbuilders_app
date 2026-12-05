/** Default gambit graphs per unit type, built with only base (unlocked) node types. */
import { UNITS } from '../data/units';
import { defaultParamsFor, emptyGraph, type GambitGraph, type GNode } from './graph';
import type { GraphDomain, ParamValue } from './nodeTypes';
import { registryFor } from './registry';

export type CondSpec = { type: string; params?: Record<string, ParamValue> } | { and: [CondSpec, CondSpec] };
export interface Row { when?: CondSpec; action: string; params?: Record<string, ParamValue> }

/** Lay out: conditions (col 0-1) → actions (col 2) → selector (col 3) → root (col 4). */
export function buildPriorityGraph(unitType: string, rows: Row[], domain: GraphDomain = 'unit'): GambitGraph {
  const g = emptyGraph(unitType, domain); const reg = registryFor(domain);
  let nid = 0, eid = 0;
  const node = (type: string, x: number, y: number, params?: Record<string, ParamValue>): GNode => {
    const n: GNode = { id: `${type}_${++nid}`, type, x, y, params: { ...defaultParamsFor(reg, type), ...(params ?? {}) } };
    g.nodes.push(n); return n;
  };
  const wire = (from: GNode, to: GNode, port: string) => g.edges.push({ id: `w${++eid}`, from: { node: from.id, port: 'out' }, to: { node: to.id, port } });
  const rowH = 150;
  const sel = node('selector', 700, 40 + ((rows.length - 1) * rowH) / 2, { slots: Math.max(rows.length, 1) });
  const root = g.nodes[0]; root.x = 960; root.y = sel.y;
  wire(sel, root, 'in');
  const buildCond = (c: CondSpec, x: number, y: number): GNode => {
    if ('and' in c) {
      const a = node('and', x, y);
      wire(buildCond(c.and[0], x - 230, y - 40), a, 'a');
      wire(buildCond(c.and[1], x - 230, y + 60), a, 'b');
      return a;
    }
    return node(c.type, x, y, c.params);
  };
  rows.forEach((r, i) => {
    const y = 40 + i * rowH;
    const act = node(r.action, 440, y, r.params);
    wire(act, sel, `b${i + 1}`);
    if (r.when) wire(buildCond(r.when, 'and' in r.when ? 220 : 200, y), act, 'when');
  });
  return g;
}

const attack = (target = 'nearest'): Row => ({ action: 'attack', params: { target } });
const advance: Row = { action: 'advance' };

export const DEFAULT_ROWS: Record<string, Row[]> = {
  swarmling: [{ when: { type: 'towerInRange', params: { tower: 'flame', range: 90 } }, action: 'sprint' },
    { when: { type: 'selfHpAbove', params: { pct: 85 } }, action: 'attack', params: { target: 'weakest' } }, advance],
  brute: [{ when: { type: 'selfHpBelow', params: { pct: 35 } }, action: 'sprint' },
    { when: { type: 'selfHpAbove', params: { pct: 50 } }, action: 'attack', params: { target: 'nearest' } }, advance],
  broodmother: [{ when: { type: 'selfHpAbove', params: { pct: 75 } }, action: 'split' }, { action: 'heal' }, attack('weakest'), advance],
  morph: [{ when: { type: 'selfHpBelow', params: { pct: 90 } }, action: 'adapt' }, attack('nearest'), advance],
  splitter: [{ when: { and: [{ type: 'selfHpAbove', params: { pct: 80 } }, { type: 'towerInRange', params: { tower: 'any', range: 120 } }] }, action: 'split' },
    { action: 'adapt' }, attack('nearest'), advance],
  chimera: [{ action: 'heal' }, { action: 'adapt' }, attack('strongest'), advance],
  drone: [{ when: { type: 'towerInRange', params: { tower: 'tesla', range: 110 } }, action: 'sprint' }, attack('weakest'), advance],
  aegis: [{ when: { type: 'towerInRange', params: { tower: 'any', range: 130 } }, action: 'shield' }, attack('nearest'), advance],
  disruptor: [{ when: { type: 'towerInRange', params: { tower: 'any', range: 90 } }, action: 'emp' }, attack('strongest'), advance],
};

export function defaultGraph(unitType: string): GambitGraph {
  if (!UNITS[unitType]) throw new Error(`unknown unit ${unitType}`);
  return buildPriorityGraph(unitType, DEFAULT_ROWS[unitType] ?? [attack(), advance]);
}
