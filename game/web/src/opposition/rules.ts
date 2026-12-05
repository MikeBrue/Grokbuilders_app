/**
 * Attacker-side loadout resolution for opposition play (skirmish, community challenges,
 * verification). Two rule sets:
 *  - normalized (default for fairness): no talent/boon stat modifiers, every unit-gambit node
 *    unlocked, NORMALIZED_SLOTS action slots, every unit of the race available.
 *  - talents: the swarm's recorded talent snapshot + boons + run unlocks apply (siloed by race).
 */
import type { Race } from '../core/types';
import { unitsOfRace } from '../data/units';
import { NODE_TYPES } from '../gambit/nodeTypes';
import { BASE_GAMBIT_SLOTS, ModifierStack, type Modifier } from '../progression/modifiers';
import type { Boon, Loadout } from '../progression/run';
import { talentModifiers, talentUnlocks } from '../progression/talents';
import { BASE_NODE_TYPES } from '../gambit/nodeTypes';

export interface MatchRules { talents: boolean }
export const NORMALIZED: MatchRules = { talents: false };
export const NORMALIZED_SLOTS = 6;

export interface TalentSnapshot { talents: Record<string, number>; boons: Boon[]; unlockedNodes: string[]; unlockedUnits: string[] }

export function resolveAttacker(race: Race, rules: MatchRules, snap?: TalentSnapshot): Loadout {
  if (!rules.talents) {
    return { race, modifiers: new ModifierStack(race), allowedNodeTypes: new Set(Object.keys(NODE_TYPES)),
      unitTypes: unitsOfRace(race).map((u) => u.id), maxActions: NORMALIZED_SLOTS, budgetBonus: 0 };
  }
  const ts = { race, essence: 0, talents: snap?.talents ?? {} };
  const stack = new ModifierStack(race).addAll(talentModifiers(ts));
  for (const b of snap?.boons ?? []) for (const m of b.mods) stack.add({ race, ...m, source: `boon:${b.id}` } as Modifier);
  const tu = talentUnlocks(ts);
  return {
    race, modifiers: stack,
    allowedNodeTypes: new Set([...BASE_NODE_TYPES, ...tu.nodeTypes, ...(snap?.unlockedNodes ?? [])]),
    unitTypes: unitsOfRace(race).filter((u) => u.starter || tu.unitTypes.includes(u.id) || snap?.unlockedUnits.includes(u.id)).map((u) => u.id),
    maxActions: Math.round(stack.resolve('gambitSlots', BASE_GAMBIT_SLOTS)),
    budgetBonus: 0, // opposition budgets are fixed by the challenge tier
  };
}
