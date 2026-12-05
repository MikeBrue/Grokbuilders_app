import { describe, expect, it } from 'vitest';
import { Rng } from '../src/core/rng';
import { applyReward, bankRun, buildLoadout, generateRunMap, newRun, recordBattle, rollRewards, runEssence, selectableNodes } from '../src/progression/run';
import { freshSave } from '../src/progression/save';

describe('run map', () => {
  it('is a connected layered DAG from one start to one boss, 5 levels deep', () => {
    for (let seed = 1; seed < 50; seed++) {
      const m = generateRunMap(seed);
      const depth = Math.max(...m.nodes.map((n) => n.depth)) + 1;
      expect(depth).toBe(5);
      expect(m.nodes.filter((n) => n.depth === 0)).toHaveLength(1);
      expect(m.nodes.filter((n) => n.kind === 'boss')).toHaveLength(1);
      for (const n of m.nodes) {
        if (n.depth < depth - 1) expect(n.next.length).toBeGreaterThan(0);
        for (const nx of n.next) expect(m.nodes.find((x) => x.id === nx)!.depth).toBe(n.depth + 1);
        if (n.depth > 0) expect(m.nodes.some((p) => p.next.includes(n.id))).toBe(true);
      }
    }
  });
});

describe('run flow', () => {
  it('win → reward choice → map; loss ends run', () => {
    const save = freshSave(); const run = newRun('adaptable', 7); const rng = new Rng(1);
    const first = selectableNodes(run)[0];
    recordBattle(run, first.id, true, 1, save.races.adaptable, rng);
    expect(run.status).toBe('reward'); expect(run.pendingRewards).toHaveLength(3);
    expect(new Set(run.pendingRewards.map((r) => r.kind)).size).toBe(3);
    const nodeReward = run.pendingRewards.find((r) => r.kind === 'node')!;
    applyReward(run, nodeReward);
    expect(buildLoadout('adaptable', save.races.adaptable, run).allowedNodeTypes.has((nodeReward as any).nodeType)).toBe(true);
    expect(buildLoadout('adaptable', save.races.adaptable).allowedNodeTypes.has((nodeReward as any).nodeType)).toBe(false); // run-only
    const next = selectableNodes(run)[0];
    recordBattle(run, next.id, false, 0.5, save.races.adaptable, rng);
    expect(run.status).toBe('over'); expect(run.won).toBe(false);
  });
  it('boons are scoped to the run race', () => {
    const save = freshSave(); const run = newRun('technological', 3);
    run.boons.push({ id: 'vigor', name: 'v', description: '', mods: [{ stat: 'maxHp', op: 'mul', value: 0.12 }] });
    const lo = buildLoadout('technological', save.races.technological, run);
    expect(lo.modifiers.list()[0].race).toBe('technological');
    expect(() => buildLoadout('biological', save.races.biological, run)).toThrow();
  });
  it('rewards never offer foreign-race units', () => {
    const save = freshSave(); const run = newRun('biological', 11);
    for (let i = 0; i < 20; i++) for (const r of rollRewards(run, save.races.biological, new Rng(i)))
      if (r.kind === 'unit') expect(r.unitType).toBe('broodmother');
  });
});

describe('essence payout', () => {
  const play = (wins: number, lose: boolean, prog = 0) => {
    const save = freshSave(); const run = newRun('biological', 5); const rng = new Rng(2);
    for (let i = 0; i < wins; i++) { const n = selectableNodes(run)[0]; recordBattle(run, n.id, true, 1, save.races.biological, rng); if (run.status === 'reward') applyReward(run, run.pendingRewards[0]); }
    if (lose) recordBattle(run, selectableNodes(run)[0].id, false, prog, save.races.biological, rng);
    return { save, run };
  };
  it('failure still pays, scaled by progress; winning pays most', () => {
    const lose0 = runEssence(play(0, true, 0).run), lose0half = runEssence(play(0, true, 0.5).run);
    const lose2 = runEssence(play(2, true, 0).run), win = runEssence(play(5, false).run);
    expect(lose0half).toBeGreaterThan(lose0);
    expect(lose2).toBeGreaterThan(lose0half);
    expect(win).toBeGreaterThan(lose2);
    expect(play(5, false).run.won).toBe(true);
  });
  it('banking credits only the run race', () => {
    const { save, run } = play(2, true, 0.3);
    const earned = bankRun(run, save.races.biological);
    expect(earned).toBeGreaterThan(0);
    expect(save.races.biological.essence).toBe(earned);
    expect(save.races.biological.stats).toMatchObject({ runs: 1, wins: 0, bestDepth: 2 });
    expect(save.races.technological.essence).toBe(0);
    expect(save.races.adaptable.essence).toBe(0);
  });
  it('essenceGain talent multiplies payout for that race', () => {
    const { save, run } = play(5, false);
    const expected = runEssence(run, 1.1);
    save.races.biological.talents = { bio_hive: 1 } as any; // direct grant for test
    expect(bankRun(run, save.races.biological)).toBe(expected); expect(expected).toBeGreaterThan(runEssence(run));
  });
});
