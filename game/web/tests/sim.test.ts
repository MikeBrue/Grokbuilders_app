import { describe, expect, it } from 'vitest';
import { Battle } from '../src/sim/battle';
import { generateLevel } from '../src/sim/levels';
import { buildLoadout } from '../src/progression/run';
import { freshRace } from '../src/progression/save';
import { ModifierStack } from '../src/progression/modifiers';
import { builder } from './helpers';
import { emptyGraph } from '../src/gambit/graph';

const lvl = generateLevel(42, 0, 'battle');
const mk = (race: any, roster: string[], graphs = {}, mods?: ModifierStack) => {
  const lo = buildLoadout(race, freshRace());
  return new Battle({ race, level: lvl, roster, graphs, modifiers: mods ?? lo.modifiers, allowedNodeTypes: lo.allowedNodeTypes, maxActions: lo.maxActions });
};

describe('battle sim', () => {
  it('is deterministic and terminates', () => {
    const a = mk('technological', Array(8).fill('drone')).runToEnd();
    const b = mk('technological', Array(8).fill('drone')).runToEnd();
    expect(a).toEqual(b);
    expect(a.spawned).toBeGreaterThanOrEqual(8);
  });
  it('behaviour comes from the gambit graph (Hold never breaches; Advance does)', () => {
    const hold = builder('swarmling'); const h = hold.n('hold'); hold.w(h, 'root', 'in');
    // hold is a locked node -> invalid for fresh profile -> falls back to default and warns
    const b1 = mk('biological', Array(5).fill('swarmling'), { swarmling: hold.g });
    expect(b1.warnings.length).toBe(1);
    // with it allowed, hold really holds
    const lo = buildLoadout('biological', freshRace());
    const b2 = new Battle({ race: 'biological', level: lvl, roster: Array(5).fill('swarmling'), graphs: { swarmling: hold.g }, modifiers: lo.modifiers, allowedNodeTypes: new Set([...lo.allowedNodeTypes, 'hold']), maxActions: 4 });
    for (let i = 0; i < 300; i++) b2.step();
    expect(b2.breached).toBe(0);
    expect(b2.units.every((u) => u.s === 0 && u.lastAction === 'hold')).toBe(true);
  });
  it('records the evaluated path on each unit for the debug overlay', () => {
    const b = mk('adaptable', ['morph']);
    for (let i = 0; i < 5; i++) b.step();
    expect(b.units[0].lastEval?.activeNodes[0]).toBe('root');
  });
  it('invalid graphs fall back to the default brain', () => {
    const b = mk('technological', ['drone'], { drone: emptyGraph('drone') });
    expect(b.warnings[0]).toMatch(/invalid gambit graph/);
    expect(b.brain('drone')!.graph.nodes.length).toBeGreaterThan(1);
  });
  it('refuses foreign-race units or modifier stacks', () => {
    expect(() => mk('technological', ['brute'])).toThrow();
    expect(() => mk('technological', ['drone'], {}, new ModifierStack('biological'))).toThrow();
  });
  it('talent stats reach the sim (EMP duration)', () => {
    const empStun = (extra: number) => {
      const stack = new ModifierStack('technological');
      if (extra) stack.add({ race: 'technological', stat: 'empDuration', op: 'add', value: extra, source: 'test' });
      const b = mk('technological', ['disruptor'], {}, stack);
      for (let i = 0; i < 2000 && !b.units.some((u) => u.lastAction === 'emp'); i++) b.step();
      return Math.max(...b.towers.map((t) => t.stunT));
    };
    expect(empStun(1.5)).toBeGreaterThan(empStun(0) + 1);
  });
});
