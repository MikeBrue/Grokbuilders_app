/** The battle about to be set up / played, independent of where it came from. */
import type { Race } from '../core/types';
import type { GambitGraph } from '../gambit/graph';
import type { LevelDef } from '../sim/levels';
import type { Loadout } from '../progression/run';
import type { MatchRules } from '../opposition/rules';
import type { SwarmLoadout } from '../opposition/swarm';

export interface BattleSpec {
  mode: 'run' | 'skirmish' | 'challenge' | 'test';
  title: string; race: Race; level: LevelDef; seed: number; loadout: Loadout;
  rules?: MatchRules;
  defenderLabel: string;
  nodeId?: string;          // run
  challengeId?: string;     // community challenge
  swarm?: SwarmLoadout;     // test: fixed swarm replay (defender mode)
  /** Filled by the setup screen. */
  roster?: string[];
  graphs?: Record<string, GambitGraph>;
}
let current: BattleSpec | null = null;
export const setSpec = (s: BattleSpec) => { current = s; };
export const getSpec = () => current;
