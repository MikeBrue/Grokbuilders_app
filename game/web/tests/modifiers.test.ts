import { describe, expect, it } from 'vitest';
import { ModifierStack, RaceIsolationError, resolveUnitStats } from '../src/progression/modifiers';
import { UNITS } from '../src/data/units';
import { buildLoadout, BASE_GAMBIT_SLOTS } from '../src/progression/run';
import { freshSave } from '../src/progression/save';
import { purchase } from '../src/progression/talents';

describe('modifier stack', () => {
  it('resolves (base + adds) * (1 + muls), respecting unit-type filters', () => {
    const s = new ModifierStack('biological')
      .add({ race: 'biological', stat: 'maxHp', op: 'add', value: 10, source: 'a' })
      .add({ race: 'biological', stat: 'maxHp', op: 'mul', value: 0.5, source: 'b' })
      .add({ race: 'biological', stat: 'maxHp', op: 'mul', value: 0.5, unitType: 'brute', source: 'c' });
    expect(s.resolve('maxHp', 100, 'swarmling')).toBe(165);
    expect(s.resolve('maxHp', 100, 'brute')).toBe(220);
    expect(s.resolve('speed', 50)).toBe(50);
  });
  it('applies to resolved unit stats', () => {
    const s = new ModifierStack('technological').add({ race: 'technological', stat: 'resistEnergy', op: 'add', value: 0.2, source: 't' })
      .add({ race: 'technological', stat: 'empDuration', op: 'add', value: 1, source: 't' });
    const st = resolveUnitStats(UNITS.disruptor, s);
    expect(st.resist.energy).toBeCloseTo(-0.1);
    expect(st.empDuration).toBe(3);
  });
  it('rejects foreign-race modifiers and foreign-race units', () => {
    const s = new ModifierStack('technological');
    expect(() => s.add({ race: 'biological', stat: 'maxHp', op: 'mul', value: 1, source: 'x' })).toThrow(RaceIsolationError);
    expect(() => resolveUnitStats(UNITS.brute, s)).toThrow(RaceIsolationError);
  });
});

describe('cross-race isolation (loadouts)', () => {
  it('buying bio talents changes bio units only; tech units, tech currency and tech unlocks are untouched', () => {
    const save = freshSave();
    save.races.biological.essence = 500; save.races.technological.essence = 77;
    const techBefore = buildLoadout('technological', save.races.technological);
    const droneBefore = resolveUnitStats(UNITS.drone, techBefore.modifiers);
    const ts = { race: 'biological' as const, essence: save.races.biological.essence, talents: save.races.biological.talents };
    for (const id of ['bio_hide', 'bio_hide', 'bio_pools', 'bio_brood', 'bio_adrenal', 'bio_instinct', 'bio_ganglia']) expect(purchase(ts, id).ok).toBe(true);
    save.races.biological.essence = ts.essence;

    const bio = buildLoadout('biological', save.races.biological);
    expect(resolveUnitStats(UNITS.brute, bio.modifiers).maxHp).toBeGreaterThan(UNITS.brute.hp);
    expect(bio.unitTypes).toContain('broodmother');
    expect(bio.allowedNodeTypes.has('allyHpBelow')).toBe(true);
    expect(bio.maxActions).toBe(BASE_GAMBIT_SLOTS + 1);
    expect(bio.budgetBonus).toBe(15);

    const tech = buildLoadout('technological', save.races.technological);
    expect(resolveUnitStats(UNITS.drone, tech.modifiers)).toEqual(droneBefore);
    expect(tech.modifiers.list()).toHaveLength(0);
    expect(tech.unitTypes).toEqual(techBefore.unitTypes);
    expect(tech.allowedNodeTypes.has('allyHpBelow')).toBe(false);
    expect(tech.maxActions).toBe(BASE_GAMBIT_SLOTS);
    expect(save.races.technological.essence).toBe(77);
    expect(save.races.adaptable).toEqual(freshSave().races.adaptable);
  });
  it('a bio modifier stack can never resolve a tech unit', () => {
    const save = freshSave();
    const bio = buildLoadout('biological', save.races.biological);
    expect(() => resolveUnitStats(UNITS.aegis, bio.modifiers)).toThrow(RaceIsolationError);
  });
});
