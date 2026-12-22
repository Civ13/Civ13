// Finding a command by typing its name, as in the game's own command line.

const plain = text => text.toLowerCase().replace(/[-\s]+/g, ' ').trim();

/** The commands that fit what was typed, best first: [{id, name, tab}]. Everything fits an empty line. */
export function fitting(tabs, typed) {
  const want = plain(typed), found = [];
  for (const [tab, commands] of Object.entries(tabs)) {
    for (const [id, name] of Object.entries(commands)) {
      const has = plain(name), at = ` ${has}`.indexOf(` ${want}`);
      const rank = has === want ? 0 : at === 0 ? 1 : at > 0 ? 2 : has.includes(want) ? 3 : 4;
      if (rank < 4) found.push({ id, name, tab, rank });
    }
  }
  return found.sort((a, b) => a.rank - b.rank || a.name.localeCompare(b.name)).map(({ id, name, tab }) => ({ id, name, tab }));
}

/** What `say hello` and `me waves` do in the game's command line, or null for any other command. */
export function spoken(typed) {
  const [, word, text] = /^\s*(say|me)\s+"?([\s\S]+)$/i.exec(typed) ?? [];
  return text ? { do: word.toLowerCase() === 'say' ? 'say' : 'emote', text: text.trim() } : null;
}
