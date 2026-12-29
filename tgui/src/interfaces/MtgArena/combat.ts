import type { BattlefieldCardView, CombatView } from './types';

export type CombatOutcomeTone = 'good' | 'trade' | 'bad' | 'neutral';

export type CombatOutcome = {
  attackerDies: boolean;
  blockerDies: boolean;
  trampleDamage: number;
  label: string;
  tone: CombatOutcomeTone;
};

export type MinBlockerStatus = {
  current: number;
  required: number;
  satisfied: boolean;
};

function hasKeyword(card: BattlefieldCardView, keyword: string): boolean {
  const lower = keyword.toLowerCase();
  return Boolean(card.keywords?.some(item => item.toLowerCase() === lower));
}

function lethalThreshold(card: BattlefieldCardView, incomingDeathtouch: boolean): number {
  const remaining = Math.max(0, (card.toughness ?? 0) - (card.damage ?? 0));
  if (remaining <= 0) return 0;
  return incomingDeathtouch ? 1 : remaining;
}

/**
 * Estimates combat damage outcome between an attacker and one or more blockers,
 * accounting for power, toughness, existing damage, first/double strike,
 * deathtouch, trample, indestructible, shield counters, and regeneration shields.
 */
export function combatOutcome(
  attacker: BattlefieldCardView,
  blockers: BattlefieldCardView[],
  focusBlockerId?: number,
): CombatOutcome | null {
  if (typeof attacker.power !== 'number' || typeof attacker.toughness !== 'number' || blockers.length === 0) {
    return null;
  }

  const atkPower = Math.max(0, attacker.power);
  const atkFirst = hasKeyword(attacker, 'first strike');
  const atkDouble = hasKeyword(attacker, 'double strike');
  const atkDeathtouch = hasKeyword(attacker, 'deathtouch');
  const atkTrample = hasKeyword(attacker, 'trample');

  const atkState = {
    damage: attacker.damage ?? 0,
    deathtouched: false,
    shieldCounters: attacker.counters?.shield ?? 0,
    regenShields: attacker.shields ?? 0,
    indestructible: hasKeyword(attacker, 'indestructible'),
    dead: false,
  };

  const blockerStates = blockers.map(card => ({
    card,
    power: Math.max(0, card.power ?? 0),
    toughness: card.toughness ?? 0,
    damage: card.damage ?? 0,
    deathtouched: false,
    first: hasKeyword(card, 'first strike'),
    double: hasKeyword(card, 'double strike'),
    deathtouch: hasKeyword(card, 'deathtouch'),
    shieldCounters: card.counters?.shield ?? 0,
    regenShields: card.shields ?? 0,
    indestructible: hasKeyword(card, 'indestructible'),
    dead: false,
  }));

  let trampleDamage = 0;

  const dealDamage = (strike: 'first' | 'normal') => {
    const attackerHits = strike === 'first' ? (atkFirst || atkDouble) : (!atkFirst || atkDouble);
    const activeBlockers = blockerStates.filter(state => !state.dead && (strike === 'first' ? (state.first || state.double) : (!state.first || state.double)));

    // Attacker assigns damage to living blockers in order, then tramples overflow.
    if (!atkState.dead && attackerHits && atkPower > 0) {
      let remaining = atkPower;
      const living = blockerStates.filter(state => !state.dead);
      for (let idx = 0; idx < living.length; idx += 1) {
        if (remaining <= 0) break;
        const state = living[idx];
        const need = Math.max(0, atkDeathtouch ? 1 : state.toughness - state.damage);
        const isLast = idx === living.length - 1;
        const assign = atkTrample || !isLast ? Math.min(remaining, need) : remaining;
        if (assign > 0) {
          if (state.shieldCounters > 0) {
            state.shieldCounters -= 1;
          } else {
            state.damage += assign;
            if (atkDeathtouch) state.deathtouched = true;
          }
          remaining -= assign;
        }
      }
      if (atkTrample && remaining > 0) {
        trampleDamage += remaining;
      }
    }

    // Active blockers deal damage to attacker.
    if (!atkState.dead) {
      let totalIncoming = 0;
      let incomingDeathtouch = false;
      for (const state of activeBlockers) {
        if (state.power > 0) {
          totalIncoming += state.power;
          if (state.deathtouch) incomingDeathtouch = true;
        }
      }
      if (totalIncoming > 0) {
        if (atkState.shieldCounters > 0) {
          atkState.shieldCounters -= 1;
        } else {
          atkState.damage += totalIncoming;
          if (incomingDeathtouch) atkState.deathtouched = true;
        }
      }
    }

    // State-based lethal checks at the end of the strike step.
    const atkLethal = atkState.damage >= (attacker.toughness ?? 0) || (atkState.deathtouched && atkState.damage > 0);
    if (atkLethal && !atkState.indestructible) {
      if (atkState.shieldCounters > 0) {
        atkState.shieldCounters -= 1;
        atkState.damage = 0;
        atkState.deathtouched = false;
      } else if (atkState.regenShields > 0) {
        atkState.regenShields -= 1;
        atkState.damage = 0;
        atkState.deathtouched = false;
      } else {
        atkState.dead = true;
      }
    }
    for (const state of blockerStates) {
      const lethal = state.damage >= state.toughness || (state.deathtouched && state.damage > 0);
      if (lethal && !state.indestructible) {
        if (state.shieldCounters > 0) {
          state.shieldCounters -= 1;
          state.damage = 0;
          state.deathtouched = false;
        } else if (state.regenShields > 0) {
          state.regenShields -= 1;
          state.damage = 0;
          state.deathtouched = false;
        } else {
          state.dead = true;
        }
      }
    }
  };

  const anyFirstStrike = atkFirst || atkDouble || blockerStates.some(state => state.first || state.double);
  if (anyFirstStrike) dealDamage('first');
  dealDamage('normal');

  const focused = focusBlockerId !== undefined
    ? blockerStates.find(state => state.card.id === focusBlockerId) ?? blockerStates[blockerStates.length - 1]
    : blockerStates[0];

  const attackerDies = atkState.dead;
  const blockerDies = Boolean(focused?.dead);

  let base: string;
  let tone: CombatOutcomeTone;
  if (attackerDies && !blockerDies) {
    base = 'Kills';
    tone = 'good';
  } else if (attackerDies && blockerDies) {
    base = 'Trades';
    tone = 'trade';
  } else if (!attackerDies && blockerDies) {
    base = 'Dies';
    tone = 'bad';
  } else {
    base = 'Survives';
    tone = 'neutral';
  }

  const label = trampleDamage > 0 ? `${base} (${trampleDamage} trample)` : base;
  return { attackerDies, blockerDies, trampleDamage, label, tone };
}

/** Ordinal label for multi-blocker ordering (`1st`, `2nd`, `3rd`, `4th`, ...). */
export function ordinal(rank: number): string {
  const mod100 = rank % 100;
  if (mod100 >= 11 && mod100 <= 13) return `${rank}th`;
  const mod10 = rank % 10;
  if (mod10 === 1) return `${rank}st`;
  if (mod10 === 2) return `${rank}nd`;
  if (mod10 === 3) return `${rank}rd`;
  return `${rank}th`;
}

/**
 * Returns a map from `${blockerId}:${attackerId}` to its 1-based block order
 * whenever 2 or more blockers are assigned to the same attacker.
 */
export function blockerOrderMap(
  draftBlocks: Record<string, number[]>,
  combatBlockers?: CombatView['blockers'],
): Map<string, number> {
  const byAttacker = new Map<number, number[]>();
  const add = (attackerId: number, blockerId: number) => {
    const list = byAttacker.get(attackerId) ?? [];
    if (!list.includes(blockerId)) list.push(blockerId);
    byAttacker.set(attackerId, list);
  };
  for (const entry of combatBlockers ?? []) {
    if (typeof entry.blockerId !== 'number') continue;
    for (const attackerId of entry.attackerIds ?? []) add(attackerId, entry.blockerId);
  }
  for (const [blockerKey, attackerIds] of Object.entries(draftBlocks)) {
    const blockerId = Number(blockerKey);
    if (!Number.isFinite(blockerId)) continue;
    for (const attackerId of attackerIds) add(attackerId, blockerId);
  }
  const result = new Map<string, number>();
  for (const [attackerId, blockers] of byAttacker) {
    if (blockers.length < 2) continue;
    blockers.forEach((blockerId, index) => {
      result.set(`${blockerId}:${attackerId}`, index + 1);
    });
  }
  return result;
}

/**
 * Computes menace / multi-blocker requirement status for an attacker.
 * Returns null if the attacker only needs 0 or 1 blocker.
 */
export function minBlockerStatus(
  attacker: { id?: number; minBlockers?: number },
  draftBlocks: Record<string, number[]>,
  combatBlockers?: CombatView['blockers'],
): MinBlockerStatus | null {
  const required = attacker.minBlockers ?? 1;
  if (required <= 1 || typeof attacker.id !== 'number') return null;
  const blockers = new Set<number>();
  for (const entry of combatBlockers ?? []) {
    if (typeof entry.blockerId === 'number' && entry.attackerIds?.includes(attacker.id)) {
      blockers.add(entry.blockerId);
    }
  }
  for (const [blockerKey, attackerIds] of Object.entries(draftBlocks)) {
    const blockerId = Number(blockerKey);
    if (Number.isFinite(blockerId) && attackerIds.includes(attacker.id)) {
      blockers.add(blockerId);
    }
  }
  const current = blockers.size;
  return { current, required, satisfied: current >= required };
}

export { lethalThreshold };
