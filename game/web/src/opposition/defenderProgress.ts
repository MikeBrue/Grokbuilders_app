/**
 * Defender-mode progression: its own XP/rank track, siloed from all three race talent trees.
 * Rank gates tower archetypes and the max tier a player-built defense may use.
 */
import type { TowerType } from '../core/types';

export interface DefenderProgress {
  unlocked: boolean;
  unlockedBy?: string;   // e.g. "biological campaign win"
  xp: number;
  verifiedIds: string[]; // defenses that already paid verification XP
}
export const freshDefender = (): DefenderProgress => ({ unlocked: false, xp: 0, verifiedIds: [] });

export const RANKS = [
  { rank: 1, xp: 0, archetypes: ['gun', 'flame', 'tesla', 'frost'] as TowerType[], maxTier: 2, label: 'Sentry' },
  { rank: 2, xp: 40, archetypes: ['pulse'] as TowerType[], maxTier: 3, label: 'Warden' },
  { rank: 3, xp: 120, archetypes: ['mortar'] as TowerType[], maxTier: 3, label: 'Castellan' },
];
export function defenderRank(p: DefenderProgress) { return [...RANKS].reverse().find((r) => p.xp >= r.xp)!; }
export function defenderUnlocks(p: DefenderProgress): { archetypes: Set<TowerType>; maxTier: number } {
  const rk = defenderRank(p).rank;
  const ranks = RANKS.filter((r) => r.rank <= rk);
  return { archetypes: new Set(ranks.flatMap((r) => r.archetypes)), maxTier: Math.max(...ranks.map((r) => r.maxTier)) };
}
/** XP for a successful verification (paid once per defense id). */
export function awardVerification(p: DefenderProgress, defenseId: string, swarmsHeld: number): number {
  if (p.verifiedIds.includes(defenseId)) return 0;
  const xp = 20 + 5 * swarmsHeld; p.xp += xp; p.verifiedIds.push(defenseId); return xp;
}
/** Defender mode unlocks after beating the swarm campaign (any race's boss). */
export function unlockDefender(p: DefenderProgress, by: string): boolean {
  if (p.unlocked) return false; p.unlocked = true; p.unlockedBy = by; return true;
}
