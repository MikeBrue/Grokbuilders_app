/** App-level state: persistent save (localStorage) + active run. */
import type { Race } from '../core/types';
import { UNITS } from '../data/units';
import { defaultGraph } from '../gambit/defaults';
import { cloneGraph, type GambitGraph } from '../gambit/graph';
import { loadSave, resetSave, writeSave, type KVStorage, type SaveData } from '../progression/save';
import type { RunState } from '../progression/run';
import { LIBRARY_MAX } from '../progression/save';
import { HttpRepository, LocalRepository, type StrategyRepository } from '../opposition/repository';
import { makeSwarm, type SwarmLoadout } from '../opposition/swarm';

const RUN_KEY = 'gambit-td.run';
const storage: KVStorage = typeof localStorage !== 'undefined' ? localStorage : { getItem: () => null, setItem() {}, removeItem() {} };

export const app = {
  save: loadSave(storage) as SaveData,
  run: null as RunState | null,
  persist() { writeSave(storage, this.save); if (this.run) storage.setItem(RUN_KEY, JSON.stringify(this.run)); else storage.removeItem(RUN_KEY); },
  reset() { this.save = resetSave(storage); this.run = null; storage.removeItem(RUN_KEY); },
  progress(race: Race) { return this.save.races[race]; },
  /** The race-scoped saved graph for a unit type (default if none saved). */
  graphFor(unitType: string): GambitGraph {
    const race = UNITS[unitType].race;
    return cloneGraph(this.save.races[race].graphs[unitType] ?? defaultGraph(unitType));
  },
  addToLibrary(s: SwarmLoadout) {
    this.save.library = [s, ...this.save.library.filter((x) => x.id !== s.id)].slice(0, LIBRARY_MAX); this.persist();
  },
  setGraph(unitType: string, g: GambitGraph) {
    const race = UNITS[unitType].race;
    this.save.races[race].graphs[unitType] = cloneGraph(g); this.persist();
  },
};
try { const r = storage.getItem(RUN_KEY); if (r) { const run = JSON.parse(r); if (run?.status && run.status !== 'over') app.run = run; } } catch { /* ignore */ }

export function saveSwarmToLibrary(race: Race, roster: string[], graphs: Record<string, GambitGraph>, name: string) {
  const now = Date.now(); const p = app.progress(race);
  app.addToLibrary(makeSwarm({ id: `rec-${now.toString(36)}`, name, race, roster, graphs, source: 'recorded', talents: { ...p.talents },
    boons: app.run?.race === race ? app.run.boons : [], unlockedNodes: app.run?.race === race ? app.run.unlockedNodes : [],
    unlockedUnits: app.run?.race === race ? app.run.unlockedUnits : [], createdAt: now }));
}

export const localRepo = new LocalRepository(storage);
const httpRepo = new HttpRepository('/api');
/** The repository uploads/results go to (local by default; dev server if chosen in settings). */
export const repo = (): StrategyRepository => (app.save.settings.repository === 'dev-server' ? httpRepo : localRepo);
