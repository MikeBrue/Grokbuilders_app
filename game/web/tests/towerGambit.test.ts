import { describe, expect, it } from 'vitest';
import { TOWER_TYPES } from '../src/core/types';
import { TOWERS, towerCost, towerStats } from '../src/data/towers';
import { compileGraph } from '../src/gambit/evaluator';
import { buildPriorityGraph } from '../src/gambit/defaults';
import { emptyGraph, parseGraph, serializeGraph, validateGraph } from '../src/gambit/graph';
import { baseTypes } from '../src/gambit/registry';
import { defaultTowerGraph } from '../src/gambit/towerDefaults';
import type { TowerGambitContext } from '../src/gambit/towerNodes';
import { Battle } from '../src/sim/battle';
import { generateLevel, type LevelDef } from '../src/sim/levels';
import { ModifierStack } from '../src/progression/modifiers';

const tctx = (o: Partial<TowerGambitContext> = {}): TowerGambitContext => ({
  enemiesInRange: () => 3, hpPct: () => 100, countInRange: () => 0, clusterSize: () => 0, attackerRace: () => 'biological',
  leaderDistanceToExit: () => 999, abilityReady: () => true, random: () => 0.5, canDo: () => true, ...o,
});

describe('tower archetypes', () => {
  it('tiers scale stats; paths apply from tier 2; costs grow', () => {
    expect(towerStats('gun', 2).damage).toBeGreaterThan(towerStats('gun', 1).damage);
    expect(towerStats('gun', 1, 'b').damage).toBe(towerStats('gun', 1).damage); // path inert at tier 1
    expect(towerStats('gun', 2, 'b').range).toBe(TOWERS.gun.range + 40);
    expect(towerStats('gun', 2, 'a').cd).toBeLessThan(towerStats('gun', 2).cd);
    expect(towerCost('tesla', 3)).toBeGreaterThan(towerCost('tesla', 2));
    expect(TOWER_TYPES).toHaveLength(6);
  });
});

describe('tower gambits', () => {
  it('default tower graphs are valid tower-domain graphs', () => {
    for (const t of TOWER_TYPES) {
      const g = defaultTowerGraph(t);
      expect(g.domain).toBe('tower');
      expect(validateGraph(g, { abilities: TOWERS[t].abilities, allowedTypes: new Set(baseTypes('tower')) }).errors, t).toEqual([]);
    }
  });
  it('registries are separate: unit nodes are unknown in tower graphs and vice versa', () => {
    const tg = emptyGraph('gun', 'tower'); tg.nodes.push({ id: 'a', type: 'advance', x: 0, y: 0, params: {} }); tg.edges.push({ id: 'e', from: { node: 'a', port: 'out' }, to: { node: 'root', port: 'in' } });
    expect(validateGraph(tg).errors.map((e) => e.code)).toContain('UNKNOWN_NODE_TYPE');
    const ug = emptyGraph('drone'); ug.nodes.push({ id: 'a', type: 'targetHealer', x: 0, y: 0, params: {} }); ug.edges.push({ id: 'e', from: { node: 'a', port: 'out' }, to: { node: 'root', port: 'in' } });
    expect(validateGraph(ug).errors.map((e) => e.code)).toContain('UNKNOWN_NODE_TYPE');
  });
  it('overcharge needs the ability (frost has none)', () => {
    const g = buildPriorityGraph('frost', [{ action: 'overcharge' }, { action: 'targetFirst' }], 'tower');
    expect(validateGraph(g, { abilities: TOWERS.frost.abilities }).errors.map((e) => e.code)).toContain('ABILITY_UNAVAILABLE');
  });
  it('evaluates in priority order with tower conditions', () => {
    const g = buildPriorityGraph('gun', [
      { when: { type: 'healerInRange' }, action: 'targetHealer' },
      { when: { type: 'enemiesAtLeast', params: { n: 4 } }, action: 'overcharge' },
      { action: 'targetFirst' }], 'tower');
    const c = compileGraph<TowerGambitContext>(g, { abilities: TOWERS.gun.abilities });
    expect(c.evaluate(tctx({ countInRange: (f) => (f === 'healer' ? 1 : 0) })).decision?.action).toBe('targetHealer');
    expect(c.evaluate(tctx({ enemiesInRange: () => 5 })).decision?.action).toBe('overcharge');
    expect(c.evaluate(tctx({ enemiesInRange: () => 5, canDo: (d) => d.action !== 'overcharge' })).decision?.action).toBe('targetFirst');
    expect(c.evaluate(tctx()).decision?.action).toBe('targetFirst');
  });
  it('tower graphs round-trip through JSON keeping their domain', () => {
    const g = defaultTowerGraph('pulse'); const back = parseGraph(serializeGraph(g));
    expect(back).toEqual(g);
  });
  it('tower graphs drive the sim (Hold Fire towers never shoot; healer focus hits healers)', () => {
    const base = generateLevel(5, 0, 'battle');
    const mk = (lvl: LevelDef) => new Battle({ race: 'biological', level: lvl, roster: ['brute', 'broodmother', 'brute', 'broodmother'], graphs: {}, modifiers: new ModifierStack('biological'), seed: 3 });
    const hold = buildPriorityGraph('gun', [{ action: 'holdFire' }], 'tower');
    const lvlHold: LevelDef = { ...base, towers: [{ type: 'gun', x: 260, y: 230, level: 1 }], towerGraphs: { gun: hold } };
    const b = mk(lvlHold); b.runToEnd();
    expect(b.killed).toBe(0);
    expect(b.towers[0].lastAction).toMatch(/hold fire|idle/);
    const heal = buildPriorityGraph('gun', [{ action: 'targetHealer' }, { action: 'targetFirst' }], 'tower');
    const lvlHeal: LevelDef = { ...base, towers: base.towers.map((t) => ({ ...t, type: 'gun' as const })), towerGraphs: { gun: heal } };
    const b2 = mk(lvlHeal); let sawHealerFocus = false;
    for (let i = 0; i < 4000 && !b2.done; i++) { b2.step(); if (b2.towers.some((t) => t.lastAction === 'targetHealer')) sawHealerFocus = true; }
    expect(sawHealerFocus).toBe(true);
  });
});
