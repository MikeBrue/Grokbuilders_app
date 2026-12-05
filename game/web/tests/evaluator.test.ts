import { describe, expect, it } from 'vitest';
import { compileGraph, GraphCompileError } from '../src/gambit/evaluator';
import { defaultGraph } from '../src/gambit/defaults';
import { emptyGraph } from '../src/gambit/graph';
import { builder, fakeCtx } from './helpers';

function threeRow() {
  // #1 hp<30 -> retreat, #2 tower in range -> attack, #3 advance
  const b = builder(); const sel = b.n('selector', { slots: 3 });
  const hp = b.n('selfHpBelow', { pct: 30 }), tw = b.n('towerInRange', { tower: 'any', range: 100 });
  const r = b.n('retreat'), at = b.n('attack'), ad = b.n('advance');
  b.w(sel, 'root', 'in'); b.w(r, sel, 'b1'); b.w(at, sel, 'b2'); b.w(ad, sel, 'b3'); b.w(hp, r, 'when'); b.w(tw, at, 'when');
  return { g: b.g, ids: { sel, hp, tw, r, at, ad } };
}

describe('evaluation order', () => {
  it('first valid branch in priority order wins', () => {
    const { g, ids } = threeRow(); const c = compileGraph(g);
    expect(c.evaluate(fakeCtx({ selfHpPct: () => 10, towersInRange: () => 2 })).decision?.nodeId).toBe(ids.r);
    expect(c.evaluate(fakeCtx({ selfHpPct: () => 90, towersInRange: () => 2 })).decision?.nodeId).toBe(ids.at);
    expect(c.evaluate(fakeCtx({ selfHpPct: () => 90, towersInRange: () => 0 })).decision?.nodeId).toBe(ids.ad);
  });
  it('lower slots are not evaluated once a higher one wins (short-circuit)', () => {
    const { g, ids } = threeRow(); const ctx = fakeCtx({ selfHpPct: () => 10 });
    const r = compileGraph(g).evaluate(ctx);
    expect(ctx.calls.towersInRange).toBeUndefined();
    expect(r.trace[ids.at]).toBe('skipped');
  });
  it('infeasible actions are rejected and the next branch is tried', () => {
    const { g, ids } = threeRow();
    const r = compileGraph(g).evaluate(fakeCtx({ selfHpPct: () => 10, towersInRange: () => 1, feasible: (d) => d.action !== 'retreat' }));
    expect(r.decision?.nodeId).toBe(ids.at);
    expect(r.trace[ids.r]).toBe('rejected');
  });
  it('slot position, not node creation order, sets priority', () => {
    const { g, ids } = threeRow();
    // swap slot 1 and 2 wires
    for (const e of g.edges) { if (e.to.port === 'b1') e.to.port = 'b2'; else if (e.to.port === 'b2') e.to.port = 'b1'; }
    const r = compileGraph(g).evaluate(fakeCtx({ selfHpPct: () => 10, towersInRange: () => 1 }));
    expect(r.decision?.nodeId).toBe(ids.at);
  });
  it('nested selectors and selector gating', () => {
    const b = builder(); const outer = b.n('selector', { slots: 2 }), inner = b.n('selector', { slots: 2 });
    const gate = b.n('shieldUp'), sp = b.n('sprint'), at = b.n('attack'), ad = b.n('advance');
    b.w(outer, 'root', 'in'); b.w(inner, outer, 'b1'); b.w(ad, outer, 'b2'); b.w(gate, inner, 'when'); b.w(sp, inner, 'b1'); b.w(at, inner, 'b2');
    const c = compileGraph(b.g);
    expect(c.evaluate(fakeCtx({ shieldActive: () => false })).decision?.nodeId).toBe(ad);
    expect(c.evaluate(fakeCtx({ shieldActive: () => true })).decision?.nodeId).toBe(sp);
    expect(c.evaluate(fakeCtx({ shieldActive: () => true, feasible: (d) => d.action !== 'sprint' })).decision?.nodeId).toBe(at);
  });
  it('AND / OR / NOT logic', () => {
    const mk = (type: 'and' | 'or') => {
      const b = builder(); const l = b.n(type), n = b.n('not'), x = b.n('shieldUp'), y = b.n('selfHpBelow', { pct: 50 }), a = b.n('advance');
      b.w(a, 'root', 'in'); b.w(l, a, 'when'); b.w(n, l, 'a'); b.w(x, n, 'a'); b.w(y, l, 'b');
      return compileGraph(b.g);
    };
    const and = mk('and'), or = mk('or');
    const ctx = (shield: boolean, hp: number) => fakeCtx({ shieldActive: () => shield, selfHpPct: () => hp });
    expect(and.evaluate(ctx(false, 10)).decision).not.toBeNull();
    expect(and.evaluate(ctx(true, 10)).decision).toBeNull();
    expect(and.evaluate(ctx(false, 90)).decision).toBeNull();
    expect(or.evaluate(ctx(true, 10)).decision).not.toBeNull();
    expect(or.evaluate(ctx(true, 90)).decision).toBeNull();
  });
  it('shared conditions are evaluated once per tick', () => {
    const b = builder(); const sel = b.n('selector', { slots: 2 }); const hp = b.n('selfHpBelow', { pct: 50 });
    const a1 = b.n('sprint'), a2 = b.n('retreat'), ad = b.n('advance');
    const s2 = b.n('selector', { slots: 2 });
    b.w(s2, 'root', 'in'); b.w(sel, s2, 'b1'); b.w(ad, s2, 'b2'); b.w(a1, sel, 'b1'); b.w(a2, sel, 'b2'); b.w(hp, a1, 'when'); b.w(hp, a2, 'when');
    const ctx = fakeCtx({ selfHpPct: () => 90 });
    compileGraph(b.g).evaluate(ctx);
    expect(ctx.calls.selfHpPct).toBe(1);
  });
  it('returns the active path (nodes + edges) for the debug overlay', () => {
    const { g, ids } = threeRow();
    const r = compileGraph(g).evaluate(fakeCtx({ selfHpPct: () => 90, towersInRange: () => 3 }));
    expect(r.activeNodes).toEqual(['root', ids.sel, ids.at, ids.tw]);
    const e = (from: string, to: string) => g.edges.find((x) => x.from.node === from && x.to.node === to)!.id;
    expect(r.activeEdges).toEqual([e(ids.sel, 'root'), e(ids.at, ids.sel), e(ids.tw, ids.at)]);
    expect(r.trace[ids.hp]).toBe('false');
    expect(r.trace[ids.r]).toBe('invalid');
  });
  it('null decision when nothing is valid (sim then advances)', () => {
    const b = builder(); const a = b.n('attack'); b.w(a, 'root', 'in');
    expect(compileGraph(b.g).evaluate(fakeCtx({ feasible: () => false })).decision).toBeNull();
  });
  it('refuses to compile invalid graphs', () => {
    expect(() => compileGraph(emptyGraph('drone'))).toThrow(GraphCompileError);
  });
  it('default graphs compile and decide', () => {
    const r = compileGraph(defaultGraph('disruptor')).evaluate(fakeCtx({ towersInRange: () => 1 }));
    expect(r.decision?.action).toBe('emp');
  });
});
