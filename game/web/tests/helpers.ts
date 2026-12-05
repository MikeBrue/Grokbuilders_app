import type { GambitContext, Decision } from '../src/gambit/nodeTypes';
import { emptyGraph, type GambitGraph } from '../src/gambit/graph';

export function fakeCtx(over: Partial<GambitContext> & { feasible?: (d: Decision) => boolean } = {}): GambitContext & { calls: Record<string, number> } {
  const calls: Record<string, number> = {};
  const count = (k: string) => { calls[k] = (calls[k] ?? 0) + 1; };
  return {
    calls,
    selfHpPct: () => { count('selfHpPct'); return over.selfHpPct?.() ?? 100; },
    alliesInRange: (r) => over.alliesInRange?.(r) ?? 0,
    lowestAllyHpPct: (r) => over.lowestAllyHpPct?.(r) ?? 100,
    towersInRange: (r, t) => { count('towersInRange'); return over.towersInRange?.(r, t) ?? 0; },
    lastDamageType: () => over.lastDamageType?.() ?? null,
    abilityReady: (a) => over.abilityReady?.(a) ?? true,
    shieldActive: () => over.shieldActive?.() ?? false,
    distanceToExit: () => over.distanceToExit?.() ?? 500,
    random: () => over.random?.() ?? 0.5,
    canDo: (d) => over.feasible?.(d) ?? true,
  };
}

/** Tiny builder: g.n(type, params) returns id; g.w(from, to, port). */
export function builder(unitType = 'drone') {
  const g: GambitGraph = emptyGraph(unitType);
  let i = 0;
  return {
    g,
    n(type: string, params: Record<string, any> = {}) {
      const id = `${type}${++i}`;
      g.nodes.push({ id, type, x: 0, y: 0, params: { ...defaults(type), ...params } });
      return id;
    },
    w(from: string, to: string, port: string, fromPort = 'out') {
      g.edges.push({ id: `e${g.edges.length + 1}`, from: { node: from, port: fromPort }, to: { node: to, port } });
    },
  };
}
import { defaultParams } from '../src/gambit/nodeTypes';
const defaults = defaultParams;
