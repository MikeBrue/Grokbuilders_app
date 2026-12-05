/**
 * Tower archetypes with tiers (levels 1-3, scripted elites may go higher) and a choice of two
 * upgrade paths that kick in from tier 2. Pure data + a stat resolver.
 */
import type { DamageType, TowerType } from '../core/types';

export type TowerPath = 'a' | 'b';
export interface TowerStats {
  damageType: DamageType; damage: number; range: number; cd: number; hp: number;
  splash?: number; chain?: number; slow?: number; /** damage multiplier vs shields */ shieldMult?: number;
}
export interface PathDef { name: string; description: string; apply: (s: TowerStats) => TowerStats }
export interface TowerDef extends TowerStats {
  type: TowerType; name: string; role: string; color: string; cost: number;
  abilities: string[]; paths: Record<TowerPath, PathDef>;
}

const P = (name: string, description: string, apply: (s: TowerStats) => TowerStats): PathDef => ({ name, description, apply });

export const TOWERS: Record<TowerType, TowerDef> = {
  gun: { type: 'gun', name: 'Gatling', role: 'Reliable single-target kinetic DPS.', damageType: 'kinetic', damage: 9, range: 110, cd: 0.45, hp: 220,
    color: '#b0bec5', cost: 50, abilities: ['overcharge'], paths: {
      a: P('Minigun', 'Fires 40% faster.', (s) => ({ ...s, cd: s.cd * 0.6 })),
      b: P('Railgun', 'Double damage, +40 range, slower.', (s) => ({ ...s, damage: s.damage * 2, range: s.range + 40, cd: s.cd * 1.3 })) } },
  flame: { type: 'flame', name: 'Flamer', role: 'Short-range thermal splash. Anti-swarm.', damageType: 'thermal', damage: 5, range: 72, cd: 0.3, hp: 260, splash: 38,
    color: '#ff7043', cost: 60, abilities: [], paths: {
      a: P('Napalm', '+20 splash radius, +30% damage.', (s) => ({ ...s, splash: (s.splash ?? 0) + 20, damage: s.damage * 1.3 })),
      b: P('Inferno', '+25 range, +60% damage.', (s) => ({ ...s, range: s.range + 25, damage: s.damage * 1.6 })) } },
  tesla: { type: 'tesla', name: 'Tesla', role: 'Energy that chains between clustered units. Shorts tech.', damageType: 'energy', damage: 17, range: 100, cd: 1.1, hp: 190, chain: 2,
    color: '#ffee58', cost: 70, abilities: ['overcharge'], paths: {
      a: P('Storm Coil', '+2 chain jumps.', (s) => ({ ...s, chain: (s.chain ?? 0) + 2 })),
      b: P('Arc Lance', '+80% damage.', (s) => ({ ...s, damage: s.damage * 1.8 })) } },
  frost: { type: 'frost', name: 'Cryo', role: 'Slows the leading unit.', damageType: 'cold', damage: 3, range: 92, cd: 0.8, hp: 170, slow: 0.5,
    color: '#80deea', cost: 45, abilities: [], paths: {
      a: P('Permafrost', 'Slow strengthened to 65%.', (s) => ({ ...s, slow: 0.35 })),
      b: P('Shatter', 'Triple damage.', (s) => ({ ...s, damage: s.damage * 3 })) } },
  pulse: { type: 'pulse', name: 'Shield Breaker', role: 'Energy pulses that shred shields (×3 vs shields).', damageType: 'energy', damage: 8, range: 90, cd: 0.6, hp: 200, shieldMult: 3,
    color: '#ea80fc', cost: 65, abilities: ['overcharge'], paths: {
      a: P('Disruptor Array', 'Shield multiplier ×5.', (s) => ({ ...s, shieldMult: 5 })),
      b: P('Ion Burst', 'Pulses splash 30 px.', (s) => ({ ...s, splash: 30 })) } },
  mortar: { type: 'mortar', name: 'Mortar', role: 'Long-range kinetic artillery with big splash, slow fire.', damageType: 'kinetic', damage: 22, range: 170, cd: 2.2, hp: 240, splash: 45,
    color: '#a1887f', cost: 80, abilities: ['overcharge'], paths: {
      a: P('Cluster Shells', '+20 splash radius.', (s) => ({ ...s, splash: (s.splash ?? 0) + 20 })),
      b: P('Heavy Shells', '+80% damage.', (s) => ({ ...s, damage: s.damage * 1.8 })) } },
};

export const MAX_TIER = 3;
export const towerScale = (level: number) => 1 + 0.2 * (level - 1);

/** Effective stats for an archetype at a tier, with its upgrade path applied from tier 2. */
export function towerStats(type: TowerType, level: number, path?: TowerPath): TowerStats {
  const d = TOWERS[type]; const sc = towerScale(level);
  let s: TowerStats = { damageType: d.damageType, damage: d.damage * sc, range: d.range, cd: d.cd, hp: d.hp * sc,
    splash: d.splash, chain: d.chain, slow: d.slow, shieldMult: d.shieldMult };
  if (path && level >= 2) s = d.paths[path].apply(s);
  return s;
}

/** Cost to buy a tower up to `level` (tier 1 base, +80% for tier 2, +120% for tier 3). */
export function towerCost(type: TowerType, level: number): number {
  const c = TOWERS[type].cost; let total = c;
  if (level >= 2) total += Math.round(c * 0.8);
  if (level >= 3) total += Math.round(c * 1.2);
  return total;
}
