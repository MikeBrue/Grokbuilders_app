/**
 * Where uploaded (verified) defenses live. No real server exists, so everything goes through
 * StrategyRepository. LocalRepository = localStorage; HttpRepository = the optional Vite dev
 * backend (see devBackend.ts) or any future hosted service implementing the same REST contract:
 *   GET  /api/defenses            -> DefenseRecord[]
 *   POST /api/defenses            -> DefenseRecord      body: { defense, verification }
 *   POST /api/defenses/:id/result -> DefenseRecord      body: { cleared, race, talents }
 */
import type { Race } from '../core/types';
import type { KVStorage } from '../progression/save';
import { parseDefense, verifyDefense, type DefenseLoadout, type VerificationReport } from './defense';
import type { SwarmLoadout } from './swarm';

export interface ResultReport { cleared: boolean; race: Race; talents: boolean }
export interface DefenseRecord {
  id: string; defense: DefenseLoadout; verification: VerificationReport;
  uploadedAt: number; attempts: number; clears: number;
  byRace: Record<string, { attempts: number; clears: number }>;
  local?: boolean; // authored on this device
}
export interface StrategyRepository {
  readonly name: string;
  list(): Promise<DefenseRecord[]>;
  get(id: string): Promise<DefenseRecord | null>;
  upload(defense: DefenseLoadout, verification: VerificationReport, opts?: { local?: boolean }): Promise<DefenseRecord>;
  recordResult(id: string, r: ResultReport): Promise<DefenseRecord>;
}

export class UploadRejected extends Error {}

/** Shared server-side-style acceptance checks (used by every implementation). */
export function acceptUpload(defense: DefenseLoadout, verification: VerificationReport): void {
  if (!verification?.held) throw new UploadRejected('defense is not verified (it must hold against every test swarm)');
}
/** Optional stronger check: re-run verification and compare the proof. */
export function reverify(defense: DefenseLoadout, verification: VerificationReport, swarms: SwarmLoadout[]): boolean {
  const r = verifyDefense(defense, swarms, verification.rules);
  return r.held && r.proof === verification.proof;
}

function applyResult(rec: DefenseRecord, r: ResultReport): DefenseRecord {
  rec.attempts++; if (r.cleared) rec.clears++;
  const b = (rec.byRace[r.race] ??= { attempts: 0, clears: 0 }); b.attempts++; if (r.cleared) b.clears++;
  return rec;
}

export class LocalRepository implements StrategyRepository {
  readonly name = 'This device';
  constructor(private storage: KVStorage, private key = 'gambit-td.community', private now = () => Date.now()) {}
  private read(): DefenseRecord[] {
    try { const v = JSON.parse(this.storage.getItem(this.key) ?? '[]'); return Array.isArray(v) ? v : []; } catch { return []; }
  }
  private write(rs: DefenseRecord[]) { this.storage.setItem(this.key, JSON.stringify(rs)); }
  listSync(): DefenseRecord[] { return this.read(); }
  async list() { return this.read(); }
  async get(id: string) { return this.read().find((r) => r.id === id) ?? null; }
  async upload(defense: DefenseLoadout, verification: VerificationReport, opts: { local?: boolean } = {}) {
    acceptUpload(defense, verification);
    const d = parseDefense(defense); const rs = this.read();
    const existing = rs.find((r) => r.id === d.id);
    if (existing) { existing.defense = d; existing.verification = verification; this.write(rs); return existing; }
    const rec: DefenseRecord = { id: d.id, defense: d, verification, uploadedAt: this.now(), attempts: 0, clears: 0, byRace: {}, local: !!opts.local };
    rs.unshift(rec); this.write(rs); return rec;
  }
  async recordResult(id: string, r: ResultReport) {
    const rs = this.read(); const rec = rs.find((x) => x.id === id);
    if (!rec) throw new Error(`no defense ${id}`);
    applyResult(rec, r); this.write(rs); return rec;
  }
}

export class HttpRepository implements StrategyRepository {
  readonly name = 'Dev server';
  constructor(private base = '/api', private f: typeof fetch = (...a) => fetch(...a)) {}
  private async j<T>(path: string, init?: RequestInit): Promise<T> {
    const res = await this.f(this.base + path, { headers: { 'content-type': 'application/json' }, ...init });
    if (!res.ok) throw new Error(`${res.status} ${await res.text()}`);
    return res.json() as Promise<T>;
  }
  list() { return this.j<DefenseRecord[]>('/defenses'); }
  async get(id: string) { return (await this.list()).find((r) => r.id === id) ?? null; }
  async upload(defense: DefenseLoadout, verification: VerificationReport) {
    acceptUpload(defense, verification);
    return this.j<DefenseRecord>('/defenses', { method: 'POST', body: JSON.stringify({ defense, verification }) });
  }
  recordResult(id: string, r: ResultReport) { return this.j<DefenseRecord>(`/defenses/${encodeURIComponent(id)}/result`, { method: 'POST', body: JSON.stringify(r) }); }
  static async available(base = '/api'): Promise<boolean> {
    try { const r = await fetch(base + '/health'); return r.ok; } catch { return false; }
  }
}
export { applyResult };
