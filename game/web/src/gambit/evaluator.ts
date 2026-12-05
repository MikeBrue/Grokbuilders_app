/**
 * Compiles a validated gambit graph into a fast evaluator, run once per unit per tick.
 *
 * Semantics (keeps the FFXII gambit spirit):
 *  - Evaluation starts at the Unit Brain and pulls the 'action' wire.
 *  - An Action node is a VALID branch iff its optional `when` input is true (or unwired)
 *    AND the world says the action is currently feasible (ability ready, target exists...).
 *  - A Priority Selector walks its slots #1..#N in order and returns the FIRST valid branch.
 *    Selectors nest; a selector with a false `when` is invalid as a whole.
 *  - If nothing is valid the unit falls back to "advance" (decision = null).
 *  - Condition values are memoised per tick, so a condition shared by several branches is evaluated once.
 */
import { validateGraph, edgeInto, type GambitGraph, type GNode, type ValidationOptions } from './graph';
import { clampInt, type Decision, type GambitContext } from './nodeTypes';
import { graphRegistry } from './registry';

/** Minimum a domain context must offer; conditions call domain-specific methods via their evalBool. */
export interface BaseContext { canDo(d: Decision<any>): boolean }

export type TraceState = 'true' | 'false' | 'chosen' | 'rejected' | 'skipped' | 'invalid';
export interface EvalResult<A extends string = any> {
  decision: Decision<A> | null;
  /** Node ids on the winning path (root → selectors → action → gating conditions). */
  activeNodes: string[];
  /** Edge ids on the winning path. */
  activeEdges: string[];
  /** Per-node state for the debug overlay. */
  trace: Record<string, TraceState>;
}
export interface CompiledGambit<C extends BaseContext = GambitContext> { graph: GambitGraph; evaluate(ctx: C): EvalResult }

export class GraphCompileError extends Error {
  constructor(public issues: { code: string; message: string }[]) { super(issues.map((i) => i.message).join('; ')); }
}

export function compileGraph<C extends BaseContext = GambitContext>(graph: GambitGraph, opts: ValidationOptions = {}): CompiledGambit<C> {
  const NODE_TYPES = graphRegistry(graph);
  const v = validateGraph(graph, opts);
  if (!v.ok) throw new GraphCompileError(v.errors);
  const byId = new Map(graph.nodes.map((n) => [n.id, n] as const));
  const root = graph.nodes.find((n) => n.type === 'root')!;
  const src = (n: GNode, port: string) => {
    const e = edgeInto(graph, n.id, port);
    return e ? { node: byId.get(e.from.node)!, edge: e.id } : null;
  };

  return {
    graph,
    evaluate(ctx: C): EvalResult {
      const trace: Record<string, TraceState> = {};
      const memo = new Map<string, boolean>();
      // bool evaluation, collecting the nodes/edges it depended on
      const evalBool = (n: GNode, nodes: string[], edges: string[]): boolean => {
        nodes.push(n.id);
        if (memo.has(n.id)) return memo.get(n.id)!;
        const p = n.params; let r = false;
        const input = (port: string) => {
          const s = src(n, port)!; edges.push(s.edge); return evalBool(s.node, nodes, edges);
        };
        switch (n.type) {
          case 'and': r = input('a') && input('b'); break;      // short-circuit
          case 'or': r = input('a') || input('b'); break;
          case 'not': r = !input('a'); break;
          default: { const def = NODE_TYPES[n.type]; r = def?.evalBool ? !!def.evalBool(ctx, p) : false; }
        }
        memo.set(n.id, r); trace[n.id] = r ? 'true' : 'false';
        return r;
      };
      const gate = (n: GNode, nodes: string[], edges: string[]): boolean => {
        const s = src(n, 'when');
        if (!s) return true;
        edges.push(s.edge);
        return evalBool(s.node, nodes, edges);
      };
      type Branch = { decision: Decision; nodes: string[]; edges: string[] } | null;
      const evalAction = (n: GNode): Branch => {
        const nodes: string[] = [n.id], edges: string[] = [];
        if (!gate(n, nodes, edges)) { trace[n.id] = 'invalid'; return null; }
        if (n.type === 'selector') {
          const slots = clampInt(n.params.slots, 1, 8, 3);
          for (let i = 1; i <= slots; i++) {
            const s = src(n, `b${i}`); if (!s) continue;
            const r = evalAction(s.node);
            if (r) {
              trace[n.id] = 'chosen';
              // mark untried later slots as skipped
              for (let j = i + 1; j <= slots; j++) { const t = src(n, `b${j}`); if (t && !trace[t.node.id]) trace[t.node.id] = 'skipped'; }
              return { decision: r.decision, nodes: [...nodes, ...r.nodes], edges: [...edges, s.edge, ...r.edges] };
            }
          }
          trace[n.id] = 'invalid'; return null;
        }
        const def = NODE_TYPES[n.type];
        if (def?.category !== 'action') return null;
        const d: Decision<any> = { action: n.type, params: n.params, nodeId: n.id };
        if (!ctx.canDo(d)) { trace[n.id] = 'rejected'; return null; }
        trace[n.id] = 'chosen';
        return { decision: d, nodes, edges };
      };
      const s = src(root, 'in')!;
      const r = evalAction(s.node);
      trace[root.id] = r ? 'chosen' : 'invalid';
      return r
        ? { decision: r.decision, activeNodes: [root.id, ...r.nodes], activeEdges: [s.edge, ...r.edges], trace }
        : { decision: null, activeNodes: [root.id], activeEdges: [], trace };
    },
  };
}
