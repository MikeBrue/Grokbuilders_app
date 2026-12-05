/** Shared, render-agnostic core types. */
export type Race = 'biological' | 'adaptable' | 'technological';
export const RACES: Race[] = ['biological', 'adaptable', 'technological'];

export type DamageType = 'kinetic' | 'thermal' | 'energy' | 'cold';
export const DAMAGE_TYPES: DamageType[] = ['kinetic', 'thermal', 'energy', 'cold'];

export type TowerType = 'gun' | 'flame' | 'tesla' | 'frost' | 'pulse' | 'mortar';
export const TOWER_TYPES: TowerType[] = ['gun', 'flame', 'tesla', 'frost', 'pulse', 'mortar'];

export type AbilityId = 'attack' | 'heal' | 'split' | 'shield' | 'emp' | 'adapt' | 'sprint';

export interface Vec { x: number; y: number }
export const dist = (a: Vec, b: Vec) => Math.hypot(a.x - b.x, a.y - b.y);
