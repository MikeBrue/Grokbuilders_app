import { describe, expect, it } from 'vitest';
import { MemoryStorage, SAVE_KEY, SAVE_VERSION, freshSave, loadSave, migrate, resetSave, writeSave } from '../src/progression/save';
import { defaultGraph } from '../src/gambit/defaults';

describe('save / load', () => {
  it('round-trips a race-keyed save', () => {
    const m = new MemoryStorage(); const s = freshSave();
    s.races.adaptable.essence = 42; s.races.adaptable.talents.ad_plastic = 2; s.races.adaptable.graphs.morph = defaultGraph('morph');
    s.races.adaptable.stats.runs = 3;
    writeSave(m, s);
    const back = loadSave(m);
    expect(back).toEqual(s);
    expect(JSON.parse(m.getItem(SAVE_KEY)!).version).toBe(SAVE_VERSION);
    expect(Object.keys(back.races).sort()).toEqual(['adaptable', 'biological', 'technological']);
  });
  it('missing or corrupt data yields a fresh save', () => {
    const m = new MemoryStorage();
    expect(loadSave(m)).toEqual(freshSave());
    m.setItem(SAVE_KEY, '{not json'); expect(loadSave(m)).toEqual(freshSave());
    expect(migrate({ version: 99, races: {} })).toEqual(freshSave());
  });
  it('migrates v1 (shared pool) into per-race silos', () => {
    const v1 = { version: 1, essence: 90, talents: { bio_hide: 2, te_plating: 1, ad_plastic: 3, ghost_talent: 1 } };
    const s = migrate(v1);
    expect(s.version).toBe(3);
    expect(s.races.biological).toMatchObject({ essence: 30, talents: { bio_hide: 2 } });
    expect(s.races.technological).toMatchObject({ essence: 30, talents: { te_plating: 1 } });
    expect(s.races.adaptable).toMatchObject({ essence: 30, talents: { ad_plastic: 3 } });
  });
  it('sanitises: foreign talents/graphs are dropped from a race, ranks clamped, negatives zeroed', () => {
    const s = migrate({ version: 2, races: {
      technological: { essence: -5, talents: { bio_hide: 3, te_plating: 99 }, graphs: { brute: defaultGraph('brute'), drone: defaultGraph('drone') } },
    } });
    expect(s.races.technological.essence).toBe(0);
    expect(s.races.technological.talents).toEqual({ te_plating: 3 });
    expect(Object.keys(s.races.technological.graphs)).toEqual(['drone']);
    expect(s.races.biological.talents).toEqual({});
  });
  it('reset clears storage', () => {
    const m = new MemoryStorage(); const s = freshSave(); s.races.biological.essence = 9; writeSave(m, s);
    expect(resetSave(m)).toEqual(freshSave()); expect(m.getItem(SAVE_KEY)).toBeNull();
  });
});
