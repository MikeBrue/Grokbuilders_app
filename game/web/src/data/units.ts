import type { AbilityId, DamageType, Race } from '../core/types';

export interface UnitDef {
  id: string;
  race: Race;
  name: string;
  blurb: string;
  cost: number;
  hp: number;
  speed: number;       // px / s
  damage: number;      // per attack vs towers
  range: number;       // attack range px
  attackCd: number;    // s
  regen: number;       // hp / s
  radius: number;
  resist: Partial<Record<DamageType, number>>; // -0.5 = takes 150%, 0.3 = takes 70%
  abilities: AbilityId[];
  color: string;
  /** Unit types available at run start; others must be unlocked (reward / talent). */
  starter: boolean;
}

export const UNITS: Record<string, UnitDef> = {
  // ---------------- Biological: mass, regen, death-splitting ----------------
  swarmling: { id: 'swarmling', race: 'biological', name: 'Swarmling', blurb: 'Fast, cheap, fragile. Burns easily.',
    cost: 8, hp: 65, speed: 76, damage: 4, range: 36, attackCd: 0.6, regen: 0.5, radius: 6,
    resist: { thermal: -0.35, cold: 0.2 }, abilities: ['attack', 'sprint'], color: '#9be15d', starter: true },
  brute: { id: 'brute', race: 'biological', name: 'Brute', blurb: 'Regenerating tank that smashes towers.',
    cost: 30, hp: 310, speed: 38, damage: 16, range: 30, attackCd: 1.2, regen: 8, radius: 11,
    resist: { thermal: -0.3, kinetic: 0.2 }, abilities: ['attack', 'sprint'], color: '#4caf50', starter: true },
  broodmother: { id: 'broodmother', race: 'biological', name: 'Broodmother', blurb: 'Heals the swarm and buds off copies.',
    cost: 45, hp: 150, speed: 38, damage: 3, range: 40, attackCd: 1, regen: 2, radius: 10,
    resist: { thermal: -0.3 }, abilities: ['attack', 'heal', 'split'], color: '#2e7d32', starter: false },
  // ---------------- Adaptable: resistances that shift to what hurts ----------------
  morph: { id: 'morph', race: 'adaptable', name: 'Morph', blurb: 'Adapts its resistance to the last damage taken.',
    cost: 20, hp: 115, speed: 52, damage: 8, range: 40, attackCd: 0.9, regen: 1, radius: 8,
    resist: {}, abilities: ['attack', 'adapt'], color: '#ce93d8', starter: true },
  splitter: { id: 'splitter', race: 'adaptable', name: 'Splitter', blurb: 'Divides into two halves when it must.',
    cost: 30, hp: 165, speed: 44, damage: 7, range: 40, attackCd: 1, regen: 1, radius: 9,
    resist: {}, abilities: ['attack', 'split', 'adapt'], color: '#ab47bc', starter: true },
  chimera: { id: 'chimera', race: 'adaptable', name: 'Chimera', blurb: 'Huge adaptive beast that mends allies.',
    cost: 55, hp: 270, speed: 30, damage: 14, range: 34, attackCd: 1.3, regen: 2, radius: 12,
    resist: {}, abilities: ['attack', 'adapt', 'heal'], color: '#7b1fa2', starter: false },
  // ---------------- Technological: shields, EMP, ranged ----------------
  drone: { id: 'drone', race: 'technological', name: 'Drone', blurb: 'Fast ranged chassis. Shorts out vs tesla.',
    cost: 15, hp: 55, speed: 74, damage: 6, range: 85, attackCd: 0.8, regen: 0, radius: 6,
    resist: { energy: -0.5, kinetic: 0.2 }, abilities: ['attack', 'sprint'], color: '#4fc3f7', starter: true },
  aegis: { id: 'aegis', race: 'technological', name: 'Aegis', blurb: 'Projects shields onto nearby units.',
    cost: 35, hp: 160, speed: 40, damage: 5, range: 60, attackCd: 1, regen: 0, radius: 10,
    resist: { energy: -0.3, kinetic: 0.3 }, abilities: ['attack', 'shield'], color: '#0288d1', starter: true },
  disruptor: { id: 'disruptor', race: 'technological', name: 'Disruptor', blurb: 'EMP pulse disables towers.',
    cost: 45, hp: 130, speed: 38, damage: 6, range: 70, attackCd: 1, regen: 0, radius: 10,
    resist: { energy: -0.3, kinetic: 0.2 }, abilities: ['attack', 'emp'], color: '#01579b', starter: false },
};

export const unitsOfRace = (race: Race) => Object.values(UNITS).filter((u) => u.race === race);

export const ABILITY_INFO: Record<AbilityId, { cd: number; label: string }> = {
  attack: { cd: 0, label: 'Attack' },
  heal: { cd: 3, label: 'Heal' },
  split: { cd: 8, label: 'Split' },
  shield: { cd: 6, label: 'Shield' },
  emp: { cd: 9, label: 'EMP' },
  adapt: { cd: 1, label: 'Adapt' },
  sprint: { cd: 5, label: 'Sprint' },
};
