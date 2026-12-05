import { describe, expect, it } from 'vitest';
import { RACES } from '../src/core/types';
import { TALENT_TREES, canPurchase, purchase, refund, refundAll, talentModifiers, talentUnlocks, validateTrees, type TalentState } from '../src/progression/talents';

const st = (race: any, essence = 1000, talents: Record<string, number> = {}): TalentState => ({ race, essence, talents });

describe('talent trees', () => {
  it('each race has a real graph of 8-12 talents with intra-race prerequisites', () => {
    expect(validateTrees()).toEqual([]);
    for (const r of RACES) {
      expect(TALENT_TREES[r].length).toBeGreaterThanOrEqual(8);
      expect(TALENT_TREES[r].length).toBeLessThanOrEqual(12);
      expect(TALENT_TREES[r].some((t) => t.requires.length >= 2)).toBe(true);
      expect(TALENT_TREES[r].every((t) => t.race === r)).toBe(true);
    }
  });
  it('purchase spends the rank cost and increments rank', () => {
    const s = st('biological', 20);
    expect(purchase(s, 'bio_hide').ok).toBe(true);
    expect(s).toMatchObject({ essence: 15, talents: { bio_hide: 1 } });
    expect(purchase(s, 'bio_hide').ok).toBe(true);
    expect(s.essence).toBe(5);
  });
  it('blocks purchase without prerequisites, essence, or past max rank', () => {
    const s = st('biological', 1000);
    expect(canPurchase(s, 'bio_mitosis')).toMatchObject({ ok: false, reason: expect.stringMatching(/requires Thick Hide/) });
    purchase(s, 'bio_hide');
    expect(canPurchase(s, 'bio_chitin').ok).toBe(false); // needs Thick Hide rank 2
    purchase(s, 'bio_hide');
    expect(canPurchase(s, 'bio_chitin').ok).toBe(true);
    purchase(s, 'bio_hide');
    expect(canPurchase(s, 'bio_hide')).toMatchObject({ ok: false, reason: 'already at max rank' });
    expect(canPurchase(st('biological', 2), 'bio_hide')).toMatchObject({ ok: false, reason: expect.stringMatching(/needs 5 Biomass/) });
  });
  it('multi-prerequisite talents need all parents', () => {
    const s = st('biological', 10000);
    for (const id of ['bio_pools', 'bio_adrenal', 'bio_instinct', 'bio_ganglia']) expect(purchase(s, id).ok).toBe(true);
    expect(canPurchase(s, 'bio_hive').ok).toBe(false); // also needs Fission Sacs
    for (const id of ['bio_hide', 'bio_mitosis', 'bio_fission']) purchase(s, id);
    expect(canPurchase(s, 'bio_hive').ok).toBe(true);
  });
  it('refund returns the rank cost and is blocked while dependants rely on it', () => {
    const s = st('biological', 100);
    purchase(s, 'bio_hide'); purchase(s, 'bio_hide'); purchase(s, 'bio_chitin');
    expect(refund(s, 'bio_hide')).toMatchObject({ ok: false, reason: expect.stringMatching(/Chitin Carapace depends/) });
    expect(refund(s, 'bio_chitin').ok).toBe(true);
    const before = s.essence; expect(refund(s, 'bio_hide').ok).toBe(true); expect(s.essence).toBe(before + 10);
    expect(refund(s, 'bio_pools')).toMatchObject({ ok: false, reason: 'not owned' });
  });
  it('refundAll restores every spent point', () => {
    const s = st('technological', 200);
    for (const id of ['te_plating', 'te_plating', 'te_capacitor', 'te_targeting', 'te_os']) purchase(s, id);
    refundAll(s); expect(s).toMatchObject({ essence: 200, talents: {} });
  });
  it('effects become race-tagged modifiers and unlocks', () => {
    const s = st('technological', 1000); purchase(s, 'te_plating'); purchase(s, 'te_plating'); purchase(s, 'te_targeting'); purchase(s, 'te_os');
    const mods = talentModifiers(s);
    expect(mods.find((m) => m.stat === 'maxHp')).toMatchObject({ race: 'technological', op: 'mul', value: 0.16 });
    expect(mods.every((m) => m.race === 'technological')).toBe(true);
    expect(talentUnlocks(s).nodeTypes).toEqual(expect.arrayContaining(['towersAtLeast', 'retreat', 'hold']));
  });
});

describe('cross-race isolation (talent rules)', () => {
  it('cannot buy another race’s talent', () => {
    const tech = st('technological', 1000);
    expect(canPurchase(tech, 'bio_hide')).toMatchObject({ ok: false, reason: expect.stringMatching(/belongs to the biological tree/) });
    expect(purchase(tech, 'bio_hide').ok).toBe(false);
    expect(tech).toMatchObject({ essence: 1000, talents: {} });
  });
  it('foreign talent ids smuggled into a race state grant nothing', () => {
    const tech = st('technological', 0, { bio_hide: 3, bio_brood: 1, te_plating: 1 });
    const mods = talentModifiers(tech);
    expect(mods.map((m) => m.source)).toEqual(['talent:te_plating']);
    expect(talentUnlocks(tech).unitTypes).toEqual([]);
    expect(refund(tech, 'bio_hide').ok).toBe(false);
  });
});
