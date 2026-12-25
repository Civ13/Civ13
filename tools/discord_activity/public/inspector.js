// Pure state and formatting helpers for the side inspector drawer, right-click menu keyboard
// navigation/filtering, recent command tracking, and world-object hover labels. No DOM here so
// Node unit tests can exercise every helper directly.

export const MAX_RECENT_COMMANDS = 6;
export const MENU_FILTER_THRESHOLD = 8;
export const DRAWER_TABS = ['status', 'tile', 'verbs'];

/** Records an executed command at the front of `list`, deduplicated and capped at `max`. */
export function recordRecentCommand(list, entry, max = MAX_RECENT_COMMANDS) {
  if (!entry || typeof entry.id !== 'string' || !entry.id) return Array.isArray(list) ? list.slice(0, max) : [];
  const item = {
    id: entry.id,
    name: typeof entry.name === 'string' && entry.name.trim() ? entry.name.trim() : entry.id,
    own: entry.own !== false,
    ...(entry.itemId ? { itemId: entry.itemId } : {}),
  };
  const keyOf = row => `${row.itemId ?? ''}:${row.id}`;
  const seen = keyOf(item);
  const rest = (Array.isArray(list) ? list : []).filter(row => row && typeof row.id === 'string' && keyOf(row) !== seen);
  return [item, ...rest].slice(0, Math.max(0, max));
}

/** Whether the right-click context menu has enough buttons to show an inline quick-filter input. */
export const shouldShowMenuFilter = (totalButtons, threshold = MENU_FILTER_THRESHOLD) => totalButtons > threshold;

/** Filters grouped menu definitions `{ label, items: [{ text, ... }] }` by case-insensitive substring. */
export function filterMenuGroups(groups, query) {
  const safeGroups = Array.isArray(groups) ? groups : [];
  const want = String(query ?? '').trim().toLowerCase();
  if (!want) return safeGroups;
  const out = [];
  for (const group of safeGroups) {
    const labelMatches = String(group.label ?? '').toLowerCase().includes(want);
    const items = labelMatches
      ? (group.items ?? [])
      : (group.items ?? []).filter(item => String(item.text ?? '').toLowerCase().includes(want));
    if (items.length) out.push({ ...group, items });
  }
  return out;
}

/** Next focus index moving by `delta` across `count` visible items, wrapping cleanly. */
export function nextMenuFocusIndex(currentIndex, count, delta) {
  if (!count || count < 1) return -1;
  if (currentIndex < 0 || currentIndex >= count) return delta >= 0 ? 0 : count - 1;
  return (currentIndex + delta % count + count) % count;
}

/**
 * Pure keyboard navigation reducer for `#menu`.
 * Returns `{ type: 'move', index } | { type: 'expand' } | { type: 'collapse' } | { type: 'activate' } | { type: 'close' } | null`.
 */
export function handleMenuNavKey(key, { currentIndex = -1, count = 0, isSummary = false, isOpen = false, hasSearchFocus = false } = {}) {
  if (key === 'Escape') return { type: 'close' };
  if (key === 'ArrowDown') {
    const index = nextMenuFocusIndex(currentIndex, count, 1);
    return index >= 0 ? { type: 'move', index } : null;
  }
  if (key === 'ArrowUp') {
    const index = nextMenuFocusIndex(currentIndex, count, -1);
    return index >= 0 ? { type: 'move', index } : null;
  }
  if (hasSearchFocus) {
    if (key === 'Enter' && count > 0) return { type: 'activate' };
    return null;
  }
  if (key === 'ArrowRight') {
    if (isSummary && !isOpen) return { type: 'expand' };
    return null;
  }
  if (key === 'ArrowLeft') {
    if (isSummary && isOpen) return { type: 'collapse' };
    if (!isSummary) return { type: 'collapse' };
    return null;
  }
  if (key === 'Enter' || key === ' ') {
    if (count > 0 && currentIndex >= 0) return { type: 'activate' };
    return null;
  }
  return null;
}

/** Initial state for the collapsible side drawer (collapsed by default on narrow viewports). */
export function createDrawerState({ narrow = false } = {}) {
  return { open: !narrow, tab: 'status' };
}

/** Toggles whether the side drawer panel is expanded. */
export const toggleDrawer = state => ({ ...state, open: !state.open });

/** Selects a valid inspector tab and opens the drawer. */
export function selectDrawerTab(state, tab) {
  if (!DRAWER_TABS.includes(tab)) return state;
  return { ...state, open: true, tab };
}

/** Opens the drawer directly to the Tile inspector tab. */
export const openTileInspector = state => ({ ...state, open: true, tab: 'tile' });

const titleCase = text => {
  const s = String(text ?? '').replace(/_/g, ' ').trim();
  return s ? s[0].toUpperCase() + s.slice(1) : '';
};

/** Returns structured display fields from a raw `play.status` snapshot. */
export function formatStatusSnapshot(status) {
  if (!status || typeof status !== 'object') return null;
  const maxHealth = Number.isFinite(status.max_health) && status.max_health > 0 ? status.max_health : 100;
  const health = Number.isFinite(status.health) ? status.health : null;
  const bars = [];
  if (health !== null) {
    const pct = Math.max(0, Math.min(100, Math.round(health * 100 / maxHealth)));
    bars.push({ key: 'health', label: 'Health', value: `${health}/${maxHealth}`, pct, tone: pct <= 25 ? 'bad' : pct <= 55 ? 'warn' : 'good' });
  }
  for (const [key, label] of [['hunger', 'Hunger'], ['thirst', 'Thirst'], ['blood', 'Blood'], ['stamina', 'Stamina']]) {
    if (Number.isFinite(status[key])) {
      const pct = Math.max(0, Math.min(100, Math.round(status[key])));
      bars.push({ key, label, value: `${pct}%`, pct, tone: pct <= 20 ? 'bad' : pct <= 45 ? 'warn' : 'good' });
    }
  }
  const activeSide = status.active_side === 'Left' ? 'Left' : 'Right';
  const inactiveSide = activeSide === 'Left' ? 'Right' : 'Left';
  const rows = [];
  if (status.area) rows.push({ label: 'Area', value: String(status.area) });
  if (status.intent) rows.push({ label: 'Intent', value: titleCase(status.intent) });
  if (status.zone) rows.push({ label: 'Target', value: titleCase(status.zone) });
  if (status.stance || status.speed) {
    const move = [titleCase(status.stance), titleCase(status.speed)].filter(Boolean).join(' / ');
    if (move) rows.push({ label: 'Posture', value: move });
  }
  rows.push({ label: `${activeSide} (active)`, value: status.active_hand ? String(status.active_hand) : 'Empty' });
  rows.push({ label: inactiveSide, value: status.inactive_hand ? String(status.inactive_hand) : 'Empty' });
  const flags = [];
  if (status.resting) flags.push('Resting');
  if (status.deep_sleep) flags.push('Deep sleep');
  else if (status.asleep) flags.push('Asleep');
  if (status.pulling) flags.push(`Pulling: ${status.pulling}`);
  return {
    name: String(status.name ?? ''),
    condition: String(status.condition ?? (status.stat === 2 ? 'Dead' : status.stat === 1 ? 'Unconscious' : 'Conscious')),
    bars,
    rows,
    flags,
  };
}

/** Returns the hover status-bar label for any world atom, mob, turf, or HUD hit. */
export function hoverLabelForHit(hit, hinted) {
  if (!hit) return '';
  if (hit.hud) return hinted ? hinted(hit.name ?? '') : String(hit.name ?? '');
  return typeof hit.name === 'string' ? hit.name : '';
}
