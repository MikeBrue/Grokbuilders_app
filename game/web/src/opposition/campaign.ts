/** Campaign → opposition hooks (pure): record winning swarms and gate Defender Mode. */
import type { GambitGraph } from '../gambit/graph';
import type { RunState } from '../progression/run';
import { LIBRARY_MAX, type SaveData } from '../progression/save';
import { unlockDefender } from './defenderProgress';
import { recordSwarm, type SwarmLoadout } from './swarm';

export interface VictoryOutcome { recorded: SwarmLoadout | null; unlockedNow: boolean }

/** Call after a run battle is recorded. Only a cleared boss (campaign win) records + unlocks. */
export function onCampaignBattle(save: SaveData, run: RunState, nodeId: string, won: boolean, roster: string[], graphs: Record<string, GambitGraph>, now: number): VictoryOutcome {
  const node = run.map.nodes.find((n) => n.id === nodeId);
  if (!won || node?.kind !== 'boss') return { recorded: null, unlockedNow: false };
  const sw = recordSwarm(run, { ...save.races[run.race].talents }, roster, graphs, `${run.race} campaign winner`, now);
  save.library = [sw, ...save.library.filter((x) => x.id !== sw.id)].slice(0, LIBRARY_MAX);
  return { recorded: sw, unlockedNow: unlockDefender(save.defender, `${run.race} campaign win`) };
}
