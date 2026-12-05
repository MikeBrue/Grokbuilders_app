/**
 * Versioned, race-keyed save. Every piece of meta progression (currency, talents,
 * permanent unlocks, saved gambit graphs, stats) lives under save.races[race].
 *
 * Version history
 *  v1 (legacy prototype): { version: 1, essence: number, talents: Record<id, rank> } — one shared pool.
 *  v2:                    { version: 2, races: { [race]: RaceProgress } }
 *  v3 (current):          v2 + { defender: DefenderProgress, library: SwarmLoadout[] }
 * Migration v2→v3: defender mode starts unlocked iff any race already has a campaign win; empty swarm library.
 * Migration v1→v2: each legacy talent is moved into the tree that owns it (unknown ids dropped);
 * the shared legacy essence is split evenly (floored) between the three races.
 */
import { RACES, type Race } from '../core/types';
import { UNITS } from '../data/units';
import { parseGraph, type GambitGraph } from '../gambit/graph';
import { talentDef, talentRace } from './talents';
import { freshDefender, type DefenderProgress } from '../opposition/defenderProgress';
import { parseSwarm, type SwarmLoadout } from '../opposition/swarm';
import { parseDefense, type DefenseLoadout } from '../opposition/defense';

export const SAVE_VERSION = 3;
export const LIBRARY_MAX = 24;
export const SAVE_KEY = 'gambit-td.save';

export interface RaceProgress {
  essence: number;
  talents: Record<string, number>;
  graphs: Record<string, GambitGraph>;
  stats: { runs: number; wins: number; bestDepth: number; totalEarned: number };
}
export interface SaveData {
  version: number;
  races: Record<Race, RaceProgress>;
  /** Defender mode: its own progression, siloed from the race trees. */
  defender: DefenderProgress & { drafts: DefenseLoadout[] };
  /** Recorded winning swarm builds (test enemies for defender mode). */
  library: SwarmLoadout[];
  settings: { author: string; repository: 'local' | 'dev-server' };
}

export interface KVStorage { getItem(k: string): string | null; setItem(k: string, v: string): void; removeItem(k: string): void }

export const freshRace = (): RaceProgress => ({ essence: 0, talents: {}, graphs: {}, stats: { runs: 0, wins: 0, bestDepth: 0, totalEarned: 0 } });
export function freshSave(): SaveData {
  return { version: SAVE_VERSION, races: { biological: freshRace(), adaptable: freshRace(), technological: freshRace() },
    defender: { ...freshDefender(), drafts: [] }, library: [], settings: { author: 'you', repository: 'local' } };
}

const num = (v: unknown, d = 0) => (typeof v === 'number' && Number.isFinite(v) && v >= 0 ? Math.floor(v) : d);

/** Sanitise one race's block: drop talents not in this race's tree, clamp ranks, drop foreign graphs. */
function sanitizeRace(race: Race, raw: any): RaceProgress {
  const out = freshRace();
  if (!raw || typeof raw !== 'object') return out;
  out.essence = num(raw.essence);
  for (const [id, rank] of Object.entries(raw.talents ?? {})) {
    const t = talentDef(race, id);
    if (!t) continue; // foreign or unknown talent: never imported into this race
    const r = Math.min(num(rank), t.maxRank);
    if (r > 0) out.talents[id] = r;
  }
  for (const [unitType, g] of Object.entries(raw.graphs ?? {})) {
    if (UNITS[unitType]?.race !== race) continue;
    try { out.graphs[unitType] = parseGraph(g); } catch { /* corrupt graph -> default used */ }
  }
  const s = raw.stats ?? {};
  out.stats = { runs: num(s.runs), wins: num(s.wins), bestDepth: num(s.bestDepth), totalEarned: num(s.totalEarned) };
  return out;
}

export function migrate(raw: any): SaveData {
  if (!raw || typeof raw !== 'object') return freshSave();
  let data = raw;
  if (data.version === 1) {
    const races: Record<string, any> = {};
    const share = Math.floor(num(data.essence) / RACES.length);
    for (const r of RACES) races[r] = { essence: share, talents: {} };
    for (const [id, rank] of Object.entries(data.talents ?? {})) {
      const r = talentRace(id); if (r) races[r].talents[id] = rank;
    }
    data = { version: 2, races };
  }
  if (data.version === 2) {
    const anyWin = RACES.some((r) => num(data.races?.[r]?.stats?.wins) > 0);
    data = { ...data, version: 3, defender: { ...freshDefender(), unlocked: anyWin, ...(anyWin ? { unlockedBy: 'campaign win (migrated)' } : {}), drafts: [] }, library: [] };
  }
  if (data.version !== 3) return freshSave(); // unknown / future version: start clean rather than corrupt
  const out = freshSave();
  for (const r of RACES) out.races[r] = sanitizeRace(r, data.races?.[r]);
  const d = data.defender ?? {};
  out.defender = { unlocked: !!d.unlocked, ...(d.unlockedBy ? { unlockedBy: String(d.unlockedBy) } : {}), xp: num(d.xp),
    verifiedIds: Array.isArray(d.verifiedIds) ? d.verifiedIds.map(String) : [], drafts: [] };
  for (const x of Array.isArray(d.drafts) ? d.drafts : []) { try { out.defender.drafts.push(parseDefense(x)); } catch { /* drop */ } }
  for (const x of Array.isArray(data.library) ? data.library.slice(0, LIBRARY_MAX) : []) { try { out.library.push(parseSwarm(x)); } catch { /* drop */ } }
  out.settings = { author: String(data.settings?.author ?? 'you').slice(0, 40), repository: data.settings?.repository === 'dev-server' ? 'dev-server' : 'local' };
  return out;
}

export function loadSave(storage: KVStorage, key = SAVE_KEY): SaveData {
  const txt = storage.getItem(key);
  if (!txt) return freshSave();
  try { return migrate(JSON.parse(txt)); } catch { return freshSave(); }
}
export function writeSave(storage: KVStorage, data: SaveData, key = SAVE_KEY): void {
  storage.setItem(key, JSON.stringify({ ...data, version: SAVE_VERSION }));
}
export function resetSave(storage: KVStorage, key = SAVE_KEY): SaveData { storage.removeItem(key); return freshSave(); }

export class MemoryStorage implements KVStorage {
  m = new Map<string, string>();
  getItem(k: string) { return this.m.get(k) ?? null; }
  setItem(k: string, v: string) { this.m.set(k, v); }
  removeItem(k: string) { this.m.delete(k); }
}
