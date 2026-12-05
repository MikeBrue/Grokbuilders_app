import { describe, expect, it } from 'vitest';
import { canConnect, connect, findCycle, parseGraph, serializeGraph, validateGraph, addNode, removeNode, pruneDanglingEdges, emptyGraph } from '../src/gambit/graph';
import { BASE_NODE_TYPES } from '../src/gambit/nodeTypes';
import { defaultGraph } from '../src/gambit/defaults';
import { UNITS } from '../src/data/units';
import { BASE_GAMBIT_SLOTS } from '../src/progression/run';
import { builder } from './helpers';

const codes = (g: any, o = {}) => validateGraph(g, o).errors.map((e) => e.code);

describe('graph validation', () => {
  it('every default graph is valid with only base nodes and base slots', () => {
    for (const u of Object.values(UNITS)) {
      const v = validateGraph(defaultGraph(u.id), { abilities: u.abilities, allowedTypes: new Set(BASE_NODE_TYPES), maxActions: BASE_GAMBIT_SLOTS });
      expect(v.errors, u.id).toEqual([]);
      expect(v.warnings, u.id).toEqual([]);
    }
  });
  it('a minimal graph root <- advance is valid', () => {
    const b = builder(); const a = b.n('advance'); b.w(a, 'root', 'in');
    expect(validateGraph(b.g).ok).toBe(true);
  });
  it('requires the Unit Brain to be wired', () => {
    expect(codes(emptyGraph('drone'))).toContain('ROOT_UNCONNECTED');
  });
  it('rejects unknown node types, missing/multiple roots and duplicate ids', () => {
    const b = builder(); const a = b.n('advance'); b.w(a, 'root', 'in');
    b.g.nodes.push({ id: 'x', type: 'teleport', x: 0, y: 0, params: {} });
    expect(codes(b.g)).toContain('UNKNOWN_NODE_TYPE');
    const g2 = { ...b.g, nodes: b.g.nodes.filter((n) => n.type !== 'root') };
    expect(codes(g2)).toContain('NO_ROOT');
    const g3 = { ...b.g, nodes: [...b.g.nodes, { id: 'root2', type: 'root', x: 0, y: 0, params: {} }] };
    expect(codes(g3)).toContain('MULTIPLE_ROOTS');
    const g4 = { ...b.g, nodes: [...b.g.nodes, { ...b.g.nodes[1] }] };
    expect(codes(g4)).toContain('DUPLICATE_ID');
  });
  it('rejects port kind mismatches and doubly-wired inputs', () => {
    const b = builder(); const c = b.n('always'); b.w(c, 'root', 'in');
    expect(codes(b.g)).toContain('PORT_KIND_MISMATCH');
    const b2 = builder(); const a1 = b2.n('advance'), a2 = b2.n('attack'); b2.w(a1, 'root', 'in'); b2.w(a2, 'root', 'in');
    expect(codes(b2.g)).toContain('INPUT_MULTIPLY_CONNECTED');
  });
  it('rejects missing required logic inputs and bad params', () => {
    const b = builder(); const a = b.n('advance'); const and = b.n('and'); const c = b.n('always');
    b.w(a, 'root', 'in'); b.w(and, a, 'when'); b.w(c, and, 'a');
    expect(codes(b.g)).toContain('MISSING_INPUT');
    const b2 = builder(); const h = b2.n('selfHpBelow', { pct: 500 }); const a2 = b2.n('advance'); b2.w(h, a2, 'when'); b2.w(a2, 'root', 'in');
    expect(codes(b2.g)).toContain('BAD_PARAM');
    const b3 = builder(); const t = b3.n('towerInRange', { tower: 'laser' }); const a3 = b3.n('advance'); b3.w(t, a3, 'when'); b3.w(a3, 'root', 'in');
    expect(codes(b3.g)).toContain('BAD_PARAM');
  });
  it('rejects cycles (validation + findCycle)', () => {
    const b = builder(); const s1 = b.n('selector', { slots: 2 }), s2 = b.n('selector', { slots: 2 });
    b.w(s1, 'root', 'in'); b.w(s1, s2, 'b1'); b.w(s2, s1, 'b1');
    expect(codes(b.g)).toContain('CYCLE');
    expect(findCycle(b.g)).not.toBeNull();
    const n = builder(); const x = n.n('not'), y = n.n('not'); n.w(x, y, 'a'); n.w(y, x, 'a');
    expect(codes(n.g)).toContain('CYCLE');
  });
  it('canConnect refuses cycles, self-wires and kind mismatches; connect replaces existing input wire', () => {
    const b = builder(); const s1 = b.n('selector'), s2 = b.n('selector'), a = b.n('advance'), c = b.n('always');
    b.w(s1, s2, 'b1');
    expect(canConnect(b.g, { node: s2, port: 'out' }, { node: s1, port: 'b1' })).toMatchObject({ ok: false, reason: expect.stringMatching(/cycle/) });
    expect(canConnect(b.g, { node: s1, port: 'out' }, { node: s1, port: 'b2' }).ok).toBe(false);
    expect(canConnect(b.g, { node: c, port: 'out' }, { node: s1, port: 'b2' }).ok).toBe(false);
    expect(connect(b.g, { node: a, port: 'out' }, { node: s2, port: 'b1' }).ok).toBe(true);
    expect(b.g.edges.filter((e) => e.to.node === s2 && e.to.port === 'b1')).toHaveLength(1);
  });
  it('enforces locks, unit abilities and slot limits', () => {
    const b = builder('drone'); const sel = b.n('selector', { slots: 3 }); const h = b.n('heal'); const o = b.n('or'); const c1 = b.n('always'), c2 = b.n('always');
    const a = b.n('advance'), a2 = b.n('attack');
    b.w(sel, 'root', 'in'); b.w(h, sel, 'b1'); b.w(a, sel, 'b2'); b.w(a2, sel, 'b3'); b.w(o, a, 'when'); b.w(c1, o, 'a'); b.w(c2, o, 'b');
    const cs = codes(b.g, { abilities: UNITS.drone.abilities, allowedTypes: new Set(BASE_NODE_TYPES), maxActions: 2 });
    expect(cs).toContain('ABILITY_UNAVAILABLE');
    expect(cs).toContain('NODE_LOCKED');
    expect(cs).toContain('TOO_MANY_ACTIONS');
  });
  it('warns about nodes that do not feed the brain', () => {
    const b = builder(); const a = b.n('advance'); b.w(a, 'root', 'in'); b.n('always');
    const v = validateGraph(b.g); expect(v.ok).toBe(true); expect(v.warnings[0].code).toBe('UNREACHABLE');
  });
  it('removing a node removes its wires; lowering selector slots prunes wires; root is permanent', () => {
    const g = defaultGraph('brute'); const sel = g.nodes.find((n) => n.type === 'selector')!;
    sel.params.slots = 1; pruneDanglingEdges(g);
    expect(g.edges.some((e) => e.to.node === sel.id && e.to.port === 'b2')).toBe(false);
    const n = addNode(g, 'always', 0, 0); removeNode(g, n.id); expect(g.nodes.find((x) => x.id === n.id)).toBeUndefined();
    removeNode(g, 'root'); expect(g.nodes.some((x) => x.type === 'root')).toBe(true);
  });
});

describe('serialization', () => {
  it('round-trips through JSON', () => {
    const g = defaultGraph('splitter');
    const back = parseGraph(serializeGraph(g));
    expect(back).toEqual(g);
    expect(validateGraph(back).ok).toBe(true);
  });
  it('fills missing params with defaults and rejects garbage', () => {
    const g = parseGraph({ unitType: 'drone', nodes: [{ id: 'root', type: 'root' }, { id: 'h', type: 'selfHpBelow' }], edges: [] });
    expect(g.nodes[1].params.pct).toBe(50);
    expect(() => parseGraph('{"nodes": 3}')).toThrow();
    expect(() => parseGraph('not json')).toThrow();
  });
});
