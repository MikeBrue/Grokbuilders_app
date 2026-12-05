/**
 * Tiny dev backend as Vite middleware: stores uploaded defenses as JSON on disk (.data/defenses.json).
 * Only active under `npm run dev` / `vite preview`. Real hosting (auth, moderation, server-side
 * re-verification at scale) is future work.
 */
import fs from 'node:fs';
import path from 'node:path';
import type { Plugin } from 'vite';

export function devBackend(dir = '.data'): Plugin {
  const file = path.resolve(dir, 'defenses.json');
  const read = (): any[] => { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return []; } };
  const write = (v: any[]) => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, JSON.stringify(v, null, 2)); };
  const body = (req: any) => new Promise<any>((res, rej) => { let s = ''; req.on('data', (c: any) => (s += c)); req.on('end', () => { try { res(s ? JSON.parse(s) : {}); } catch (e) { rej(e); } }); });
  const handler = async (req: any, res: any, next: any) => {
    const url: string = req.url ?? '';
    if (!url.startsWith('/api/')) return next();
    const send = (code: number, v: unknown) => { res.statusCode = code; res.setHeader('content-type', 'application/json'); res.end(JSON.stringify(v)); };
    try {
      if (url === '/api/health') return send(200, { ok: true });
      if (url === '/api/defenses' && req.method === 'GET') return send(200, read());
      if (url === '/api/defenses' && req.method === 'POST') {
        const { defense, verification } = await body(req);
        if (!defense?.id || defense.kind !== 'defense') return send(400, { error: 'bad defense' });
        if (!verification?.held) return send(422, { error: 'defense is not verified' });
        const all = read(); let rec = all.find((r) => r.id === defense.id);
        if (rec) Object.assign(rec, { defense, verification });
        else { rec = { id: defense.id, defense, verification, uploadedAt: Date.now(), attempts: 0, clears: 0, byRace: {} }; all.unshift(rec); }
        write(all); return send(200, rec);
      }
      const m = url.match(/^\/api\/defenses\/([^/]+)\/result$/);
      if (m && req.method === 'POST') {
        const r = await body(req); const all = read(); const rec = all.find((x) => x.id === decodeURIComponent(m[1]));
        if (!rec) return send(404, { error: 'not found' });
        rec.attempts++; if (r.cleared) rec.clears++;
        const b = (rec.byRace[r.race] ??= { attempts: 0, clears: 0 }); b.attempts++; if (r.cleared) b.clears++;
        write(all); return send(200, rec);
      }
      send(404, { error: 'unknown endpoint' });
    } catch (e) { send(500, { error: String(e) }); }
  };
  return { name: 'gambit-dev-backend', configureServer(s) { s.middlewares.use(handler); }, configurePreviewServer(s) { s.middlewares.use(handler); } };
}
