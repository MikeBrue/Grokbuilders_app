import { describe, expect, it } from 'vitest';
import { RACES, TOWER_TYPES } from '../src/core/types';
import { towerCost } from '../src/data/towers';
import {
  AIDefender, BUDGET_TIERS, HumanDefender, ScriptedLevelDefender, buildSlots, defenseCost, defenseToLevel, validateDefense, verifyDefense,
  type AIDifficulty, type BudgetTierId, type DefenseLoadout,
} from '../src/opposition/defense';
import { SAMPLE_SWARMS, fitRoster, pairSeed, recordSwarm, replaySwarm, rosterCost, makeSwarm } from '../src/opposition/swarm';
import { decodeCode, encodeDefense, encodeSwarm } from '../src/opposition/codes';
import { NORMALIZED, resolveAttacker } from '../src/opposition/rules';
import { defenderUnlocks, awardVerification, freshDefender } from '../src/opposition/defenderProgress';
import { onCampaignBattle } from '../src/opposition/campaign';
import { freshSave, migrate } from '../src/progression/save';
import { newRun, selectableNodes, recordBattle, applyReward } from '../src/progression/run';
import { PATHS, generateLevel } from '../src/sim/levels';
import { Rng } from '../src/core/rng';
import { defaultGraph } from '../src/gambit/defaults';

const DIFFS: AIDifficulty[] = ['easy', 'normal', 'hard'];
const TIERS = Object.keys(BUDGET_TIERS) as BudgetTierId[];

describe('build slots', () => {
  it('are deterministic, off-path and plentiful on every map', () => {
    for (let t = 0; t < PATHS.length; t++) {
      expect(buildSlots(t)).toEqual(buildSlots(t));
      expect(buildSlots(t).length).toBeGreaterThan(14);
    }
  });
});

describe('defender controllers', () => {
  it('AI defender produces valid builds within budget for every race × difficulty × tier × map', () => {
    for (const race of RACES) for (const difficulty of DIFFS) for (const tier of TIERS) for (let template = 0; template < PATHS.length; template++) {
      const d = new AIDefender(difficulty).defense({ attackerRace: race, seed: 1234 + template, tier, template, scouting: SAMPLE_SWARMS[4] });
      expect(validateDefense(d), `${race}/${difficulty}/${tier}/${template}`).toEqual([]);
      expect(defenseCost(d)).toBeLessThanOrEqual(BUDGET_TIERS[tier].defense);
      expect(d.towers.length).toBeGreaterThan(2);
    }
  });
  it('AI difficulty shapes the build', () => {
    const req = { attackerRace: 'biological' as const, seed: 99, tier: 'standard' as const, template: 0 };
    const easy = new AIDefender('easy').defense(req), normal = new AIDefender('normal').defense(req), hard = new AIDefender('hard').defense({ ...req, scouting: SAMPLE_SWARMS[0] });
    expect(defenseCost(easy)).toBeLessThanOrEqual(BUDGET_TIERS.standard.defense * 0.7);
    expect(easy.towers.every((t) => t.level === 1)).toBe(true);
    expect(normal.towers.some((t) => t.level >= 2)).toBe(true);
    expect(Object.keys(hard.graphs).length).toBeGreaterThan(0);
    expect(Object.keys(normal.graphs)).toHaveLength(0);
  });
  it('AI counters the attacker race and scouting info', () => {
    const count = (race: any, type: string, scouting?: any, diff: AIDifficulty = 'normal') => {
      let n = 0; for (let s = 0; s < 20; s++) n += new AIDefender(diff).defense({ attackerRace: race, seed: s, tier: 'siege', template: 1, scouting }).towers.filter((t) => t.type === type).length; return n;
    };
    expect(count('biological', 'flame')).toBeGreaterThan(count('technological', 'flame'));
    expect(count('technological', 'pulse')).toBeGreaterThan(count('biological', 'pulse'));
    const shieldSwarm = SAMPLE_SWARMS.find((s) => s.id === 'sample-tech-shield')!;
    expect(count('technological', 'pulse', shieldSwarm, 'hard')).toBeGreaterThan(count('technological', 'pulse', undefined, 'hard'));
    expect(count('technological', 'pulse', shieldSwarm, 'normal')).toBe(count('technological', 'pulse', undefined, 'normal')); // only hard scouts
  });
  it('scripted, AI and human controllers all yield playable levels', () => {
    const req = { attackerRace: 'adaptable' as const, seed: 5, depth: 2, kind: 'elite' as const, tier: 'skirmish' as const, template: 2 };
    expect(new ScriptedLevelDefender().level(req)).toEqual(generateLevel(5, 2, 'elite'));
    const d = new AIDefender('normal').defense(req);
    expect(new HumanDefender(d).level().towers).toHaveLength(d.towers.length);
    expect(new AIDefender('normal').level(req)).toEqual(defenseToLevel(d));
  });
});

describe('defense validation & defender progression', () => {
  const d = (towers: any[], tier: BudgetTierId = 'skirmish'): DefenseLoadout => ({ kind: 'defense', version: 1, id: 'x', name: 'x', author: 'a', template: 0, tier, seed: 1, towers, graphs: {}, createdAt: 0 });
  it('rejects bad slots, duplicates, over-budget and locked content', () => {
    expect(validateDefense(d([{ slot: 999, type: 'gun', level: 1 }]))[0]).toMatch(/does not exist/);
    expect(validateDefense(d([{ slot: 1, type: 'gun', level: 1 }, { slot: 1, type: 'gun', level: 1 }])).join()).toMatch(/twice/);
    expect(validateDefense(d([0, 1, 2, 3, 4, 5, 6].map((slot) => ({ slot, type: 'mortar', level: 1 })))).join()).toMatch(/over budget/);
    const un = defenderUnlocks(freshDefender());
    expect(validateDefense(d([{ slot: 0, type: 'pulse', level: 1 }]), un).join()).toMatch(/not unlocked/);
    expect(validateDefense(d([{ slot: 0, type: 'gun', level: 3, path: 'a' }]), un).join()).toMatch(/higher defender rank/);
    const p = freshDefender(); awardVerification(p, 'a', 3); awardVerification(p, 'a', 3); // paid once
    expect(p.xp).toBe(35);
    awardVerification(p, 'b', 3); expect(defenderUnlocks(p).archetypes.has('pulse')).toBe(true);
  });
});

describe('verification & determinism', () => {
  const defense = new AIDefender('hard').defense({ attackerRace: 'biological', seed: 4242, tier: 'standard', template: 3, scouting: SAMPLE_SWARMS[0] });
  it('same loadouts + seed = same result, every time', () => {
    const lvl = defenseToLevel(defense);
    for (const s of SAMPLE_SWARMS) {
      const a = replaySwarm(lvl, s, NORMALIZED, pairSeed(defense.seed, s.id));
      const b = replaySwarm(lvl, s, NORMALIZED, pairSeed(defense.seed, s.id));
      expect(a).toEqual(b);
    }
  });
  it('verification is deterministic and its proof changes with the defense', () => {
    const r1 = verifyDefense(defense, SAMPLE_SWARMS), r2 = verifyDefense(JSON.parse(JSON.stringify(defense)), SAMPLE_SWARMS);
    expect(r1).toEqual(r2);
    const tweaked = { ...defense, towers: defense.towers.slice(1) };
    expect(verifyDefense(tweaked, SAMPLE_SWARMS).proof).not.toBe(r1.proof);
    expect(verifyDefense(defense, SAMPLE_SWARMS.slice(0, 1)).held).toBe(false); // needs ≥ 2 test swarms
  });
  it('a strong defense can hold and a token defense cannot', () => {
    const strong = new AIDefender('hard').defense({ attackerRace: 'adaptable', seed: 7, tier: 'siege', template: 1 });
    const weak: DefenseLoadout = { ...strong, towers: [{ slot: 0, type: 'frost', level: 1 }] };
    const swarms = SAMPLE_SWARMS.filter((s) => s.race === 'adaptable');
    expect(verifyDefense(weak, swarms).held).toBe(false);
    expect(verifyDefense(weak, swarms).entries.every((e) => e.attackerWon)).toBe(true);
  });
});

describe('swarm loadouts', () => {
  it('recorded swarm builds replay identically, including after a share-code round trip', () => {
    const run = newRun('technological', 77);
    run.boons.push({ id: 'vigor', name: 'Vigor', description: '', mods: [{ stat: 'maxHp', op: 'mul', value: 0.12 }] });
    const sw = recordSwarm(run, { te_plating: 2 }, ['aegis', 'drone', 'drone', 'disruptor'], { drone: defaultGraph('drone') }, 'rec', 1000);
    const lvl = generateLevel(3, 1, 'battle');
    const a = replaySwarm(lvl, sw, { talents: true }, 9), b = replaySwarm(lvl, sw, { talents: true }, 9);
    expect(a).toEqual(b);
    const back = decodeCode(encodeSwarm(sw));
    expect(back.kind).toBe('swarm');
    expect(replaySwarm(lvl, back.value as any, { talents: true }, 9)).toEqual(a);
  });
  it('talent snapshot applies only with talents rules; normalized ignores it', () => {
    const sw = makeSwarm({ id: 's', name: 's', race: 'biological', roster: ['brute'], source: 'recorded', talents: { bio_hide: 3 } });
    expect(resolveAttacker('biological', { talents: true }, sw).modifiers.resolve('maxHp', 100)).toBeCloseTo(124);
    expect(resolveAttacker('biological', NORMALIZED, sw).modifiers.resolve('maxHp', 100)).toBe(100);
    expect(resolveAttacker('biological', NORMALIZED, sw).maxActions).toBe(6);
  });
  it('fitRoster trims deterministically to budget', () => {
    const r = fitRoster(SAMPLE_SWARMS[0].roster, 100);
    expect(rosterCost(r)).toBeLessThanOrEqual(100); expect(fitRoster(SAMPLE_SWARMS[0].roster, 100)).toEqual(r);
  });
});

describe('share codes', () => {
  it('round-trip defenses and swarms; reject garbage', () => {
    const d = new AIDefender('hard').defense({ attackerRace: 'technological', seed: 3, scouting: SAMPLE_SWARMS[4] });
    const code = encodeDefense(d);
    expect(code.startsWith('GSD1.')).toBe(true);
    expect(code.length).toBeLessThan(JSON.stringify(d).length);
    expect(decodeCode(code)).toEqual({ kind: 'defense', value: d });
    expect(decodeCode(encodeSwarm(SAMPLE_SWARMS[2]))).toEqual({ kind: 'swarm', value: SAMPLE_SWARMS[2] });
    expect(() => decodeCode('hello')).toThrow(/prefix/);
    expect(() => decodeCode('GSD1.!!!!')).toThrow();
  });
});

describe('defender mode unlock gating', () => {
  it('is locked on a fresh save and unlocks only on a campaign (boss) win, recording the swarm', () => {
    const save = freshSave(); expect(save.defender.unlocked).toBe(false);
    const run = newRun('biological', 12); const rng = new Rng(1);
    // win non-boss battles: no unlock
    for (let i = 0; i < 4; i++) {
      const n = selectableNodes(run)[0];
      recordBattle(run, n.id, true, 1, save.races.biological, rng);
      expect(onCampaignBattle(save, run, n.id, true, ['brute'], {}, i).unlockedNow).toBe(false);
      applyReward(run, run.pendingRewards[0]);
    }
    expect(save.defender.unlocked).toBe(false); expect(save.library).toHaveLength(0);
    const boss = selectableNodes(run)[0]; expect(boss.kind).toBe('boss');
    expect(onCampaignBattle(save, run, boss.id, false, ['brute'], {}, 5).unlockedNow).toBe(false); // a loss never unlocks
    recordBattle(run, boss.id, true, 1, save.races.biological, rng);
    const out = onCampaignBattle(save, run, boss.id, true, ['brute', 'swarmling'], {}, 6);
    expect(out.unlockedNow).toBe(true); expect(save.defender.unlocked).toBe(true);
    expect(save.library[0]).toMatchObject({ race: 'biological', roster: ['brute', 'swarmling'], source: 'recorded' });
    expect(onCampaignBattle(save, run, boss.id, true, ['brute'], {}, 7).unlockedNow).toBe(false); // already unlocked
  });
  it('v2 saves migrate: defender unlocked iff a race already had a win', () => {
    expect(migrate({ version: 2, races: { adaptable: { stats: { wins: 1 } } } }).defender.unlocked).toBe(true);
    expect(migrate({ version: 2, races: {} }).defender.unlocked).toBe(false);
  });
  it('community defenses become community nodes in new runs', () => {
    const d = new AIDefender('normal').defense({ attackerRace: 'biological', seed: 8 });
    const run = newRun('biological', 3, [d]);
    const node = run.map.nodes.find((n) => n.kind === 'community')!;
    expect(node.depth).toBe(2); expect(node.defenseId).toBe(d.id);
  });
});
void towerCost; void TOWER_TYPES;
