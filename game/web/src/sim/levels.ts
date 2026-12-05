/** Procedural level (encounter) generation. Pure + seeded. */
import { basicTowerGraph } from '../gambit/towerDefaults';
import { Rng } from '../core/rng';
import { TOWER_TYPES, dist, type TowerType, type Vec } from '../core/types';
import type { TowerPath } from '../data/towers';

export const MAP_W = 960, MAP_H = 540;
export type EncounterKind = 'battle' | 'elite' | 'boss' | 'community';

export interface TowerPlacement { type: TowerType; x: number; y: number; level: number; path?: TowerPath }
export interface LevelDef { seed: number; depth: number; kind: EncounterKind; path: Vec[]; towers: TowerPlacement[]; quota: number; budget: number; name: string;
  /** Tower gambit graphs keyed by archetype (defaults used when absent). */
  towerGraphs?: Partial<Record<TowerType, import('../gambit/graph').GambitGraph>> }

export const PATHS: Vec[][] = [
  [{ x: 0, y: 270 }, { x: 220, y: 270 }, { x: 220, y: 110 }, { x: 520, y: 110 }, { x: 520, y: 430 }, { x: 780, y: 430 }, { x: 780, y: 270 }, { x: 960, y: 270 }],
  [{ x: 0, y: 90 }, { x: 760, y: 90 }, { x: 760, y: 270 }, { x: 200, y: 270 }, { x: 200, y: 450 }, { x: 960, y: 450 }],
  [{ x: 0, y: 450 }, { x: 180, y: 450 }, { x: 180, y: 100 }, { x: 420, y: 100 }, { x: 420, y: 440 }, { x: 680, y: 440 }, { x: 680, y: 100 }, { x: 960, y: 100 }],
  [{ x: 0, y: 270 }, { x: 320, y: 270 }, { x: 320, y: 80 }, { x: 640, y: 80 }, { x: 640, y: 460 }, { x: 960, y: 460 }],
];

export function pathLength(p: Vec[]): number { let L = 0; for (let i = 1; i < p.length; i++) L += dist(p[i - 1], p[i]); return L; }
export function pointAt(p: Vec[], s: number): Vec {
  let rem = Math.max(0, s);
  for (let i = 1; i < p.length; i++) {
    const d = dist(p[i - 1], p[i]);
    if (rem <= d) { const t = d ? rem / d : 0; return { x: p[i - 1].x + (p[i].x - p[i - 1].x) * t, y: p[i - 1].y + (p[i].y - p[i - 1].y) * t }; }
    rem -= d;
  }
  return { ...p[p.length - 1] };
}
export function distToPath(p: Vec[], q: Vec): number {
  let best = Infinity;
  for (let i = 1; i < p.length; i++) {
    const a = p[i - 1], b = p[i]; const dx = b.x - a.x, dy = b.y - a.y; const L2 = dx * dx + dy * dy;
    const t = L2 ? Math.max(0, Math.min(1, ((q.x - a.x) * dx + (q.y - a.y) * dy) / L2)) : 0;
    best = Math.min(best, Math.hypot(q.x - (a.x + dx * t), q.y - (a.y + dy * t)));
  }
  return best;
}

export function generateLevel(seed: number, depth: number, kind: EncounterKind): LevelDef {
  const rng = new Rng(seed * 7919 + depth * 31 + 17);
  const path = PATHS[rng.int(0, PATHS.length - 1)];
  const L = pathLength(path);
  const count = 3 + Math.round(depth * 1.25) + (kind === 'elite' ? 2 : 0) + (kind === 'boss' ? 1 : 0);
  const baseLevel = 1 + Math.floor(depth / 3); // tier 3 only via elite rolls
  const towers: TowerPlacement[] = [];
  let guard = 0;
  // weights: early levels mostly guns; later more variety
  const pool: TowerType[] = depth === 0 ? ['gun', 'gun', 'frost', 'flame'] : depth === 1 ? ['gun', 'flame', 'tesla', 'frost', 'gun'] : kind !== 'boss' && depth < 4 ? ['gun', 'flame', 'tesla', 'frost', 'pulse', 'gun'] : [...TOWER_TYPES, 'gun'];
  while (towers.length < count && guard++ < 2000) {
    const s = rng.next() * L * 0.85 + L * 0.08;
    const c = pointAt(path, s); const ang = rng.next() * Math.PI * 2; const off = 38 + rng.next() * 30;
    const q = { x: c.x + Math.cos(ang) * off, y: c.y + Math.sin(ang) * off };
    if (q.x < 20 || q.y < 20 || q.x > 940 || q.y > 520) continue;
    if (distToPath(path, q) < 30) continue;
    if (towers.some((t) => Math.hypot(t.x - q.x, t.y - q.y) < 46)) continue;
    const elite = kind !== 'battle' && rng.next() < 0.3;
    const lv = Math.min(3, baseLevel + (elite ? 1 : 0)); // MAX_TIER
    towers.push({ type: rng.pick(pool), x: Math.round(q.x), y: Math.round(q.y), level: lv, ...(lv >= 2 ? { path: (rng.next() < 0.5 ? 'a' : 'b') as TowerPath } : {}) });
  }
  const quota = 4 + Math.round(depth * 1.25) + (kind === 'elite' ? 1 : 0) + (kind === 'boss' ? 1 : 0);
  const budget = 150 + depth * 65 + (kind === 'elite' ? 30 : 0) + (kind === 'boss' ? 90 : 0);
  const names = { battle: 'Outpost', elite: 'Fortified Line', boss: 'Citadel', community: 'Community Defense' } as const;
  // Scripted campaign towers get "dumb" brains (shoot the leader); only the deepest levels
  // (depth ≥ 5, i.e. the end of 6-level maps) use the archetype default graphs (overcharge,
  // cluster focus, …). Programmed towers are much stronger — that's the Defender Mode skill.
  const smart = depth >= 5;
  const towerGraphs = smart ? undefined : Object.fromEntries(TOWER_TYPES.map((t) => [t, basicTowerGraph(t)]));
  return { seed, depth, kind, path, towers, quota, budget, name: `${names[kind]} ${depth + 1}`, ...(towerGraphs ? { towerGraphs } : {}) };
}
