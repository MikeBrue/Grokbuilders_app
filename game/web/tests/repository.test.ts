import { describe, expect, it } from 'vitest';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { EventEmitter } from 'node:events';
import { HttpRepository, LocalRepository, UploadRejected, type StrategyRepository } from '../src/opposition/repository';
import { AIDefender, verifyDefense } from '../src/opposition/defense';
import { SAMPLE_SWARMS } from '../src/opposition/swarm';
import { MemoryStorage } from '../src/progression/save';
import { devBackend } from '../src/opposition/devBackend';

const defense = new AIDefender('hard').defense({ attackerRace: 'biological', seed: 11, tier: 'siege', template: 1, scouting: SAMPLE_SWARMS[0] });
const verified = { ...verifyDefense(defense, SAMPLE_SWARMS.slice(0, 2)), held: true }; // contract tests only need a held report
const unverified = { ...verified, held: false };

/** Fake fetch that routes into the real dev-backend middleware. */
function devFetch(dir: string): typeof fetch {
  let mw: any; (devBackend(dir).configureServer as any)({ middlewares: { use: (f: any) => (mw = f) } } as any);
  return (async (url: string, init: any = {}) => {
    const req: any = new EventEmitter(); req.url = url; req.method = init.method ?? 'GET';
    let status = 200; let body = '';
    const done = new Promise<void>((resolve) => {
      const res: any = { set statusCode(v: number) { status = v; }, setHeader() {}, end(b: string) { body = b; resolve(); } };
      mw(req, res, () => { status = 404; body = '{}'; resolve(); });
    });
    queueMicrotask(() => { if (init.body) req.emit('data', init.body); req.emit('end'); });
    await done;
    return { ok: status < 300, status, json: async () => JSON.parse(body), text: async () => body } as any;
  }) as any;
}

function contract(name: string, make: () => StrategyRepository) {
  describe(`StrategyRepository contract: ${name}`, () => {
    it('rejects unverified uploads', async () => {
      await expect(make().upload(defense, unverified)).rejects.toThrow();
    });
    it('uploads, lists, gets, and tracks attempts/clears per race', async () => {
      const r = make();
      const rec = await r.upload(defense, verified);
      expect(rec).toMatchObject({ id: defense.id, attempts: 0, clears: 0 });
      expect((await r.list()).map((x) => x.id)).toContain(defense.id);
      await r.recordResult(defense.id, { cleared: false, race: 'biological', talents: false });
      const after = await r.recordResult(defense.id, { cleared: true, race: 'technological', talents: false });
      expect(after).toMatchObject({ attempts: 2, clears: 1, byRace: { biological: { attempts: 1, clears: 0 }, technological: { attempts: 1, clears: 1 } } });
      expect((await r.get(defense.id))!.attempts).toBe(2);
      expect((await r.get(defense.id))!.defense).toEqual(defense);
    });
    it('re-uploading the same id updates instead of duplicating', async () => {
      const r = make(); await r.upload(defense, verified); await r.upload({ ...defense, name: 'renamed' }, verified);
      const all = (await r.list()).filter((x) => x.id === defense.id);
      expect(all).toHaveLength(1); expect(all[0].defense.name).toBe('renamed');
    });
    it('recording a result for an unknown id fails', async () => {
      await expect(make().recordResult('nope', { cleared: true, race: 'adaptable', talents: false })).rejects.toThrow();
    });
  });
}

const mem = new MemoryStorage();
contract('LocalRepository', () => { mem.m.clear(); return new LocalRepository(mem); });
contract('HttpRepository + dev backend', () => new HttpRepository('/api', devFetch(fs.mkdtempSync(path.join(os.tmpdir(), 'gsd-')))));

describe('LocalRepository persistence', () => {
  it('survives a new instance over the same storage', async () => {
    const s = new MemoryStorage(); await new LocalRepository(s).upload(defense, verified);
    expect((await new LocalRepository(s).list())[0].id).toBe(defense.id);
    expect(UploadRejected).toBeDefined();
  });
});
