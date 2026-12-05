/** Serializable attacker loadouts ("swarm builds") + bundled samples + replay. */
import type { Race } from '../core/types';
import { UNITS } from '../data/units';
import { defaultGraph } from '../gambit/defaults';
import { cloneGraph, parseGraph, type GambitGraph } from '../gambit/graph';
import { Battle, type BattleResult } from '../sim/battle';
import type { LevelDef } from '../sim/levels';
import type { Boon, RunState } from '../progression/run';
import { resolveAttacker, type MatchRules, type TalentSnapshot } from './rules';

export interface SwarmLoadout extends TalentSnapshot {
  kind: 'swarm'; version: 1; id: string; name: string; race: Race;
  /** Spawn order. */
  roster: string[];
  graphs: Record<string, GambitGraph>;
  source: 'sample' | 'recorded' | 'imported';
  createdAt: number;
}

export const rosterCost = (roster: string[]) => roster.reduce((a, u) => a + UNITS[u].cost, 0);

/** Deterministically trim a roster (from the end) to fit a budget. */
export function fitRoster(roster: string[], budget: number): string[] {
  const out: string[] = []; let spent = 0;
  for (const u of roster) { if (spent + UNITS[u].cost > budget) continue; out.push(u); spent += UNITS[u].cost; }
  return out;
}

export function makeSwarm(p: { id: string; name: string; race: Race; roster: string[]; graphs?: Record<string, GambitGraph>; source: SwarmLoadout['source'];
  talents?: Record<string, number>; boons?: Boon[]; unlockedNodes?: string[]; unlockedUnits?: string[]; createdAt?: number }): SwarmLoadout {
  const graphs: Record<string, GambitGraph> = {};
  for (const u of new Set(p.roster)) graphs[u] = cloneGraph(p.graphs?.[u] ?? defaultGraph(u));
  return { kind: 'swarm', version: 1, id: p.id, name: p.name, race: p.race, roster: [...p.roster], graphs, source: p.source,
    talents: { ...(p.talents ?? {}) }, boons: [...(p.boons ?? [])], unlockedNodes: [...(p.unlockedNodes ?? [])], unlockedUnits: [...(p.unlockedUnits ?? [])],
    createdAt: p.createdAt ?? 0 };
}

/** Snapshot the swarm that just won a run battle (talents snapshot = that race's talents at the time). */
export function recordSwarm(run: RunState, talents: Record<string, number>, roster: string[], graphs: Record<string, GambitGraph>, name: string, now: number): SwarmLoadout {
  return makeSwarm({ id: `rec-${now.toString(36)}-${run.seed.toString(36)}`, name, race: run.race, roster, graphs, source: 'recorded', talents,
    boons: run.boons, unlockedNodes: run.unlockedNodes, unlockedUnits: run.unlockedUnits, createdAt: now });
}

const rep = (n: number, ...u: string[]) => Array.from({ length: n }, () => u).flat();
/** Bundled sample swarms so defender mode works on a fresh install. */
export const SAMPLE_SWARMS: SwarmLoadout[] = [
  makeSwarm({ id: 'sample-bio-rush', name: 'Bio: Swarmling Rush', race: 'biological', source: 'sample', roster: [...rep(6, 'brute'), ...rep(20, 'swarmling')].slice(0, 26) }),
  makeSwarm({ id: 'sample-bio-brood', name: 'Bio: Brood Wall', race: 'biological', source: 'sample', roster: rep(4, 'brute', 'broodmother', 'swarmling', 'swarmling') }),
  makeSwarm({ id: 'sample-ad-split', name: 'Adaptable: Split & Adapt', race: 'adaptable', source: 'sample', roster: rep(6, 'splitter', 'morph', 'morph') }),
  makeSwarm({ id: 'sample-ad-chimera', name: 'Adaptable: Chimera Escort', race: 'adaptable', source: 'sample', roster: rep(3, 'chimera', 'morph', 'morph', 'splitter') }),
  makeSwarm({ id: 'sample-tech-shield', name: 'Tech: Shielded Drones', race: 'technological', source: 'sample', roster: rep(4, 'aegis', 'drone', 'drone', 'drone') }),
  makeSwarm({ id: 'sample-tech-emp', name: 'Tech: EMP Column', race: 'technological', source: 'sample', roster: rep(4, 'disruptor', 'aegis', 'drone', 'drone') }),
];

/** Seed for a (defense, swarm) pairing: stable, so replays are identical. */
export function pairSeed(defenseSeed: number, swarmId: string): number {
  let h = 2166136261 ^ defenseSeed;
  for (let i = 0; i < swarmId.length; i++) { h ^= swarmId.charCodeAt(i); h = Math.imul(h, 16777619); }
  return h >>> 0;
}

export function swarmBattle(level: LevelDef, swarm: SwarmLoadout, rules: MatchRules, seed: number): Battle {
  const lo = resolveAttacker(swarm.race, rules, swarm);
  const roster = fitRoster(swarm.roster.filter((u) => lo.unitTypes.includes(u)), level.budget);
  return new Battle({ race: swarm.race, level, roster, graphs: swarm.graphs, modifiers: lo.modifiers,
    allowedNodeTypes: lo.allowedNodeTypes, maxActions: lo.maxActions, seed });
}
export function replaySwarm(level: LevelDef, swarm: SwarmLoadout, rules: MatchRules, seed: number): BattleResult {
  return swarmBattle(level, swarm, rules, seed).runToEnd();
}

export function parseSwarm(raw: any): SwarmLoadout {
  if (!raw || raw.kind !== 'swarm' || !Array.isArray(raw.roster) || typeof raw.id !== 'string') throw new Error('not a swarm loadout');
  const race = raw.race as Race;
  for (const u of raw.roster) if (UNITS[u]?.race !== race) throw new Error(`unit ${u} is not ${race}`);
  const graphs: Record<string, GambitGraph> = {};
  for (const [k, g] of Object.entries(raw.graphs ?? {})) if (UNITS[k]?.race === race) graphs[k] = parseGraph(g);
  return makeSwarm({ ...raw, graphs, source: raw.source === 'sample' ? 'sample' : raw.source === 'recorded' ? 'recorded' : 'imported' });
}
