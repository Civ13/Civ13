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

// The game keeps most commands under one name, "IC". Here they are sorted by what they are for;
// one that isn't listed stays under the game's own name.
const TOPICS = Object.entries({
  'Talk and people': 'whisper introduce_yourself point_out_person open_emote_panel surrender intimidate showoff relationships_verb teach_language check_languages check_default_language issue_order_verb rally_point open_roster offer_adoption faction_list religion_list pray take_a_new_name set_flavour_text',
  'Body and rest': 'lay_down body_status stamina_menu check_diet check_immunizations bathe wring_out_clothes tie_or_let_down_hair floor_exercise stop_exercise resist outbreak_sheet abandon_mob',
  Moving: 'check_movement look_around look_up_verb face_direction jump_across jump_down_edge climb_up_ledge let_go_of_edge climb_down_tree_verb swim_up_verb surface_verb dive_verb ascend_slowly_verb hold_car_door climb_through_hatch_verb turn_in_verb turn_out_verb stop_pulling',
  Fighting: 'choose_combat_stance choose_martial_school practise_martial_forms_verb pull_punches toggle_gun_mode toggle_aim_into_floor lob_upstairs brace_polearm toggle_held_grip toggle_wrist_loop untie_lanyard eject_magazine',
  'Hands and work': 'mode secondary_action search_the_floor search_thoroughly open_storage_window_here use_hidden_compartment fit_false_bottom craft_within_reach_listed crafting_atlas forage_nearby dig_pay_dirt sift_resources sketch_a_design building_plan_display',
  'Learning and trade': 'choose_trade show_practice_progress skills_guide choose_field_of_study check_scholarship take_apprentice leave_apprenticeship write_recipe_manual investigate_science_samples',
  'Places and law': 'name_this_place describe_room judge_room read_the_sky view_star_chart view_birth_chart write_testimony bring_suit court_summons demand_release write_person_record_verb memory status_display context_display evidence_display',
}).flatMap(([topic, ids]) => ids.split(' ').map(id => [id, topic]));
const TOPIC = new Map(TOPICS);

/** The commands by topic: [[topic, [{id, name}]]], each in the order of the alphabet. */
export function topics(tabs) {
  const out = new Map(TOPICS.map(([, topic]) => [topic, []]));
  for (const [tab, commands] of Object.entries(tabs)) {
    for (const [id, name] of Object.entries(commands)) {
      const topic = TOPIC.get(id) ?? (tab === 'IC' || tab === 'Commands' ? 'Other' : tab);
      if (!out.has(topic)) out.set(topic, []);
      out.get(topic).push({ id, name });
    }
  }
  return [...out].filter(([, rows]) => rows.length).map(([topic, rows]) => [topic, rows.sort((a, b) => a.name.localeCompare(b.name))]);
}
