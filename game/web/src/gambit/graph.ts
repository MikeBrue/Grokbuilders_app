/**
 * Gambit graph model: plain JSON-serializable data plus pure helpers for
 * mutation, validation and (de)serialization. Rendering lives in src/ui/editor.ts.
 */
import type { AbilityId } from '../core/types';
import { type GraphDomain, type NodeTypeDef, type ParamValue, type PortDef } from './nodeTypes';
import { graphRegistry, registryFor } from './registry';

export const GRAPH_VERSION = 1;

export interface GNode { id: string; type: string; x: number; y: number; params: Record<string, ParamValue> }
export interface PortRef { node: string; port: string }
export interface GEdge { id: string; from: PortRef; to: PortRef }
/** `unitType` is the unit type (domain 'unit', default) or the tower archetype (domain 'tower'). */
export interface GambitGraph { version: number; unitType: string; domain?: GraphDomain; nodes: GNode[]; edges: GEdge[] }

export interface ValidationIssue { code: string; message: string; nodeId?: string; edgeId?: string }
export interface ValidationResult { ok: boolean; errors: ValidationIssue[]; warnings: ValidationIssue[] }

export interface ValidationOptions {
  /** Abilities of the unit type; action nodes needing anything else are rejected. */
  abilities?: (AbilityId | string)[];
  /** Node types usable (base + unlocked). Omit to allow everything. */
  allowedTypes?: Set<string>;
  /** Max number of Action nodes ("gambit slots"). */
  maxActions?: number;
}

// ---------------------------------------------------------------- helpers
let idCounter = 0;
export function newId(prefix: string, g?: GambitGraph): string {
  const taken = new Set([...(g?.nodes.map((n) => n.id) ?? []), ...(g?.edges.map((e) => e.id) ?? [])]);
  let id: string;
  do { id = `${prefix}${(++idCounter).toString(36)}`; } while (taken.has(id));
  return id;
}

export function emptyGraph(unitType: string, domain: GraphDomain = 'unit'): GambitGraph {
  return { version: GRAPH_VERSION, unitType, ...(domain === 'tower' ? { domain } : {}), nodes: [{ id: 'root', type: 'root', x: 900, y: 200, params: {} }], edges: [] };
}

export const cloneGraph = (g: GambitGraph): GambitGraph => JSON.parse(JSON.stringify(g));
export const nodeById = (g: GambitGraph, id: string) => g.nodes.find((n) => n.id === id);

type Reg = Record<string, NodeTypeDef>;
export function inputPorts(n: GNode, reg: Reg): PortDef[] { return reg[n.type]?.inputs(n.params) ?? []; }
export function outputPorts(n: GNode, reg: Reg): PortDef[] { return reg[n.type]?.outputs ?? []; }
export function findPort(n: GNode, port: string, dir: 'in' | 'out', reg: Reg): PortDef | undefined {
  return (dir === 'in' ? inputPorts(n, reg) : outputPorts(n, reg)).find((p) => p.id === port);
}
export function defaultParamsFor(reg: Reg, type: string): Record<string, ParamValue> {
  const p: Record<string, ParamValue> = {};
  for (const pd of reg[type]?.params ?? []) p[pd.key] = pd.default;
  return p;
}

/** Edge feeding a given input port (inputs accept at most one wire). */
export const edgeInto = (g: GambitGraph, node: string, port: string) =>
  g.edges.find((e) => e.to.node === node && e.to.port === port);

export function addNode(g: GambitGraph, type: string, x: number, y: number): GNode {
  const reg = graphRegistry(g);
  if (!reg[type]) throw new Error(`unknown node type ${type}`);
  const n: GNode = { id: newId('n', g), type, x, y, params: defaultParamsFor(reg, type) };
  g.nodes.push(n);
  return n;
}

export function removeNode(g: GambitGraph, id: string): void {
  if (nodeById(g, id)?.type === 'root') return; // root is permanent
  g.nodes = g.nodes.filter((n) => n.id !== id);
  g.edges = g.edges.filter((e) => e.from.node !== id && e.to.node !== id);
}

export function removeEdge(g: GambitGraph, id: string): void { g.edges = g.edges.filter((e) => e.id !== id); }

/** Drop edges pointing at ports that no longer exist (e.g. selector slot count lowered). */
export function pruneDanglingEdges(g: GambitGraph): void {
  const reg = graphRegistry(g);
  g.edges = g.edges.filter((e) => {
    const a = nodeById(g, e.from.node), b = nodeById(g, e.to.node);
    return !!a && !!b && !!findPort(a, e.from.port, 'out', reg) && !!findPort(b, e.to.port, 'in', reg);
  });
}

/** True if `target` is reachable from `start` following wire direction. */
function reaches(g: GambitGraph, start: string, target: string): boolean {
  const seen = new Set<string>(); const stack = [start];
  while (stack.length) {
    const cur = stack.pop()!;
    if (cur === target) return true;
    if (seen.has(cur)) continue; seen.add(cur);
    for (const e of g.edges) if (e.from.node === cur) stack.push(e.to.node);
  }
  return false;
}

export type ConnectCheck = { ok: true } | { ok: false; reason: string };

/** Check whether a wire from (fromNode.fromPort) -> (toNode.toPort) is legal. Replacing an existing wire into the input is allowed. */
export function canConnect(g: GambitGraph, from: PortRef, to: PortRef): ConnectCheck {
  const a = nodeById(g, from.node), b = nodeById(g, to.node);
  if (!a || !b) return { ok: false, reason: 'missing node' };
  if (a.id === b.id) return { ok: false, reason: 'cannot wire a node to itself' };
  const reg = graphRegistry(g);
  const po = findPort(a, from.port, 'out', reg), pi = findPort(b, to.port, 'in', reg);
  if (!po || !pi) return { ok: false, reason: 'no such port' };
  if (po.kind !== pi.kind) return { ok: false, reason: `cannot connect ${po.kind} output to ${pi.kind} input` };
  if (reaches(g, b.id, a.id)) return { ok: false, reason: 'would create a cycle' };
  return { ok: true };
}

export function connect(g: GambitGraph, from: PortRef, to: PortRef): ConnectCheck & { edge?: GEdge } {
  const chk = canConnect(g, from, to);
  if (!chk.ok) return chk;
  g.edges = g.edges.filter((e) => !(e.to.node === to.node && e.to.port === to.port));
  const edge: GEdge = { id: newId('e', g), from: { ...from }, to: { ...to } };
  g.edges.push(edge);
  return { ok: true, edge };
}

// ---------------------------------------------------------------- validation
export function findCycle(g: GambitGraph): string[] | null {
  const color = new Map<string, 0 | 1 | 2>(); const stack: string[] = [];
  const adj = new Map<string, string[]>();
  for (const n of g.nodes) adj.set(n.id, []);
  for (const e of g.edges) adj.get(e.from.node)?.push(e.to.node);
  const dfs = (u: string): string[] | null => {
    color.set(u, 1); stack.push(u);
    for (const v of adj.get(u) ?? []) {
      const c = color.get(v) ?? 0;
      if (c === 1) return stack.slice(stack.indexOf(v));
      if (c === 0) { const r = dfs(v); if (r) return r; }
    }
    stack.pop(); color.set(u, 2); return null;
  };
  for (const n of g.nodes) if (!color.get(n.id)) { const r = dfs(n.id); if (r) return r; }
  return null;
}

export function validateGraph(g: GambitGraph, opts: ValidationOptions = {}): ValidationResult {
  const errors: ValidationIssue[] = [], warnings: ValidationIssue[] = [];
  const err = (code: string, message: string, extra: Partial<ValidationIssue> = {}) => errors.push({ code, message, ...extra });
  if (!g || !Array.isArray(g.nodes) || !Array.isArray(g.edges)) {
    return { ok: false, errors: [{ code: 'MALFORMED', message: 'graph is malformed' }], warnings };
  }
  const NODE_TYPES = graphRegistry(g);
  if (g.domain !== undefined && g.domain !== 'unit' && g.domain !== 'tower') err('MALFORMED', `unknown graph domain ${g.domain}`);
  const ids = new Set<string>();
  for (const n of g.nodes) {
    if (ids.has(n.id)) err('DUPLICATE_ID', `duplicate node id ${n.id}`, { nodeId: n.id });
    ids.add(n.id);
    const def = NODE_TYPES[n.type];
    if (!def) { err('UNKNOWN_NODE_TYPE', `unknown node type "${n.type}"`, { nodeId: n.id }); continue; }
    if (opts.allowedTypes && !opts.allowedTypes.has(n.type) && n.type !== 'root')
      err('NODE_LOCKED', `${def.label} is not unlocked for this race`, { nodeId: n.id });
    if (def.ability && opts.abilities && !opts.abilities.includes(def.ability))
      err('ABILITY_UNAVAILABLE', `${def.label}: this unit lacks the "${def.ability}" ability`, { nodeId: n.id });
    for (const pd of def.params) {
      const v = n.params?.[pd.key];
      if (pd.kind === 'number' && (typeof v !== 'number' || !Number.isFinite(v) || (pd.min !== undefined && v < pd.min) || (pd.max !== undefined && v > pd.max)))
        err('BAD_PARAM', `${def.label}: ${pd.label} must be a number in [${pd.min}, ${pd.max}]`, { nodeId: n.id });
      if (pd.kind === 'select' && !pd.options!.includes(String(v)))
        err('BAD_PARAM', `${def.label}: invalid ${pd.label} "${v}"`, { nodeId: n.id });
    }
  }
  const roots = g.nodes.filter((n) => n.type === 'root');
  if (roots.length === 0) err('NO_ROOT', 'graph needs a Brain node');
  if (roots.length > 1) err('MULTIPLE_ROOTS', 'only one Brain node allowed');

  const intoInput = new Set<string>(); const edgeIds = new Set<string>();
  for (const e of g.edges) {
    if (edgeIds.has(e.id)) err('DUPLICATE_ID', `duplicate edge id ${e.id}`, { edgeId: e.id });
    edgeIds.add(e.id);
    const a = nodeById(g, e.from.node), b = nodeById(g, e.to.node);
    if (!a || !b) { err('DANGLING_EDGE', 'wire references a missing node', { edgeId: e.id }); continue; }
    if (a.id === b.id) { err('SELF_LOOP', 'node wired to itself', { edgeId: e.id, nodeId: a.id }); continue; }
    const po = findPort(a, e.from.port, 'out', NODE_TYPES), pi = findPort(b, e.to.port, 'in', NODE_TYPES);
    if (!po || !pi) { err('BAD_PORT', 'wire references a missing port', { edgeId: e.id }); continue; }
    if (po.kind !== pi.kind) err('PORT_KIND_MISMATCH', `cannot feed ${po.kind} into ${pi.kind}`, { edgeId: e.id });
    const key = `${b.id}:${pi.id}`;
    if (intoInput.has(key)) err('INPUT_MULTIPLY_CONNECTED', `input ${pi.label} has more than one wire`, { edgeId: e.id, nodeId: b.id });
    intoInput.add(key);
  }
  const cyc = findCycle(g);
  if (cyc) err('CYCLE', `cycle detected: ${cyc.join(' → ')}`, { nodeId: cyc[0] });

  // required (non-optional) inputs on logic nodes / root
  for (const n of g.nodes) {
    const def = NODE_TYPES[n.type]; if (!def) continue;
    for (const p of def.inputs(n.params)) {
      if (!p.optional && !intoInput.has(`${n.id}:${p.id}`)) {
        if (n.type === 'root') err('ROOT_UNCONNECTED', 'Brain has no decision wired in', { nodeId: n.id });
        else err('MISSING_INPUT', `${def.label}: input "${p.label}" is not connected`, { nodeId: n.id });
      }
    }
  }
  const actions = g.nodes.filter((n) => NODE_TYPES[n.type]?.category === 'action').length;
  if (opts.maxActions !== undefined && actions > opts.maxActions)
    err('TOO_MANY_ACTIONS', `${actions} action nodes exceeds gambit slot limit of ${opts.maxActions}`);

  // reachability (warning only)
  if (roots.length === 1 && !cyc) {
    const reach = new Set<string>(); const st = [roots[0].id];
    while (st.length) { const c = st.pop()!; if (reach.has(c)) continue; reach.add(c); for (const e of g.edges) if (e.to.node === c) st.push(e.from.node); }
    for (const n of g.nodes) if (!reach.has(n.id)) warnings.push({ code: 'UNREACHABLE', message: `${NODE_TYPES[n.type]?.label ?? n.type} does not feed the Brain`, nodeId: n.id });
  }
  return { ok: errors.length === 0, errors, warnings };
}

// ---------------------------------------------------------------- serialization
export function serializeGraph(g: GambitGraph): string { return JSON.stringify(g); }

export function parseGraph(json: string | unknown): GambitGraph {
  const raw = typeof json === 'string' ? JSON.parse(json) : json;
  if (!raw || typeof raw !== 'object') throw new Error('graph JSON must be an object');
  const r = raw as Partial<GambitGraph>;
  if (!Array.isArray(r.nodes) || !Array.isArray(r.edges) || typeof r.unitType !== 'string') throw new Error('graph JSON missing nodes/edges/unitType');
  const domain: GraphDomain = r.domain === 'tower' ? 'tower' : 'unit';
  const reg = registryFor(domain);
  const g: GambitGraph = {
    version: GRAPH_VERSION,
    unitType: r.unitType,
    ...(domain === 'tower' ? { domain } : {}),
    nodes: r.nodes.map((n: any) => ({ id: String(n.id), type: String(n.type), x: Number(n.x) || 0, y: Number(n.y) || 0,
      params: { ...defaultParamsFor(reg, String(n.type)), ...(n.params ?? {}) } })),
    edges: r.edges.map((e: any) => ({ id: String(e.id), from: { node: String(e.from?.node), port: String(e.from?.port) }, to: { node: String(e.to?.node), port: String(e.to?.port) } })),
  };
  return g;
}
