// Civ13 integration for core/core_assets.dme (asset_manifest.dm, asset_ui.dm, asset_stream.dm).
//
// Keeps all compiled .dmi/.ogg resource references compiled (never fcopy_rsc() or icon(file(...)))
// and routes UI webroot offloading, dynamic preload_rsc zip pack switching, and predictive
// load_resource() warm-ups through the shared core asset streaming subsystem.
//
// Local delivery remains the default until ASSET_MANIFEST_PATH (and optionally ASSET_CDN_BASE_URL)
// are configured in config/config.txt.

// ---------------------------------------------------------------------------
// UI asset group registration (lazy, zero eager global lists)

/datum/asset_ui_group/civ13_tgui
	id = "civ13_tgui"
	files = list(
		"civ13-tgui-bootstrap.js" = 'UI/tgui/civ13-tgui-bootstrap.js',
		"civ13-tgui.js" = 'UI/tgui/civ13-tgui.js',
		"civ13-tgui.css" = 'UI/tgui/civ13-tgui.css',
	)

/// TRUE when TGUI assets are delivered from HTTP(S) CDN/webroot instead of browse_rsc().
/proc/civ13_tgui_webroot_active(target = null)
	return asset_ui().delivery_mode(target, "civ13_tgui") == ASSET_UI_MODE_WEBROOT

/// TRUE when classic NanoUI common assets (CSS, JS, fonts, images) are delivered from CDN/webroot.
/proc/civ13_nanoui_webroot_active(target = null)
	return asset_ui().delivery_mode(target, "nanoui_common") == ASSET_UI_MODE_WEBROOT

/// Ensures TGUI assets are ready for user when webroot delivery is active.
/// Returns TRUE if webroot handled delivery (0 browse_rsc() calls); FALSE falls back to legacy browse_rsc().
/proc/civ13_tgui_ensure_assets(mob/user)
	if (!civ13_tgui_webroot_active(user))
		return FALSE
	asset_ui().ensure_group(user, "civ13_tgui")
	return TRUE

/// Builds the TGUI HTML shell referencing immutable CDN/webroot URLs when webroot mode is active,
/// or returns null so /datum/nanoui/tgui/get_html() emits the standard local browse_rsc shell.
/proc/civ13_tgui_webroot_html(datum/nanoui/tgui/ui)
	if (!istype(ui) || !civ13_tgui_webroot_active(ui.user))
		return null
	var/datum/asset_ui_registry/reg = asset_ui()
	var/bootstrap_url = reg.url_for(ui.user, "civ13_tgui", "civ13-tgui-bootstrap.js")
	var/js_url = reg.url_for(ui.user, "civ13_tgui", "civ13-tgui.js")
	var/css_url = reg.url_for(ui.user, "civ13_tgui", "civ13-tgui.css")
	if (!bootstrap_url || !js_url || !css_url)
		return null
	var/version = reg.version_of(ui.user, "civ13_tgui") || ""
	var/assets_json = replacetext(json_encode(list("css" = css_url, "js" = js_url)), "<", "\\u003c")
	return {"
<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge">
<title>Civ13 Interface</title></head>
<body style="background:#211c16;color:#eee5d3;font-family:sans-serif" data-ref="\ref[ui]" data-window="[html_encode(ui.window_id)]" data-generation="[ui.render_generation]" data-assets="[html_encode(version)]">
<div id="root"></div>
<p id="tgui-loading">Loading interface...</p>
<script>window.Civ13TguiAssets=[assets_json];</script>
<script type="application/json" id="tgui-initial">[ui.initial_snapshot()]</script>
<script src="[html_encode(bootstrap_url)]" onerror="document.getElementById('tgui-loading').textContent='This window could not load. Close it and open it again.'"></script>
</body></html>
"}

/// Resolves a classic NanoUI script or stylesheet filename to its CDN/webroot URL when webroot mode
/// is active, or returns filename unchanged for local browse_rsc() delivery.
/proc/civ13_nanoui_asset_url(target, filename)
	if (!istext(filename) || !length(filename))
		return filename
	if (!civ13_nanoui_webroot_active(target))
		return filename
	var/url = asset_ui().url_for(target, "nanoui_common", filename)
	return url || filename

// ---------------------------------------------------------------------------
// Streaming context resolvers (region, ruleset, zone, tech_level)

/// Normalizes a game identifier (map ID, gamemode, region) into a lowercase ASCII alphanumeric/underscore slug.
/proc/civ13_asset_slug(raw)
	if (!istext(raw) || !length(raw))
		return null
	var/lower = lowertext(trim(raw))
	var/out = ""
	var/last_sep = TRUE
	for (var/i = 1, i <= length(lower), i++)
		var/c = text2ascii(lower, i)
		if ((c >= 48 && c <= 57) || (c >= 97 && c <= 122))
			out += ascii2text(c)
			last_sep = FALSE
		else if (!last_sep && (c == 32 || c == 45 || c == 95 || c == 47))
			out += "_"
			last_sep = TRUE
	while (length(out) && copytext(out, length(out)) == "_")
		out = copytext(out, 1, length(out))
	return length(out) ? out : null

/// Maps map.ordinal_age (0..9) to a stable tech-level selector key for manifest matching.
/proc/civ13_asset_tech_level_key()
	if (!istype(map))
		return null
	switch (map.ordinal_age)
		if (0)
			return "stone"
		if (1)
			return "bronze"
		if (2)
			return "medieval"
		if (3)
			return "colonial"
		if (4)
			return "industrial"
		if (5)
			return "early_modern"
		if (6)
			return "ww2"
		if (7)
			return "cold_war"
		if (8)
			return "modern"
		if (9)
			return "near_future"
	return "age_[map.ordinal_age]"

/// Resolves the active ruleset selector key from map metadata.
/proc/civ13_asset_ruleset_key()
	if (!istype(map))
		return null
	if (map.is_zombie)
		return "outbreak"
	if (istext(map.gamemode) && length(map.gamemode))
		return civ13_asset_slug(map.gamemode)
	if (istext(map.ID) && length(map.ID))
		return civ13_asset_slug(map.ID)
	return null

/// Resolves the active region selector key from shard_group (if enabled) or map ID.
/proc/civ13_asset_region_key()
	if (shard_group && shard_group.enabled && istext(shard_group.region) && length(shard_group.region))
		return civ13_asset_slug(shard_group.region)
	if (istype(map) && istext(map.ID) && length(map.ID))
		return civ13_asset_slug(map.ID)
	return null

/// Resolves the active zone selector key for client C (or explicit area A).
/proc/civ13_asset_zone_key(client/C, area/A = null)
	var/area/target_area = A
	if (!istype(target_area) && istype(C) && C.mob)
		target_area = get_area(C.mob)
	if (!istype(target_area))
		return null
	if (istext(target_area.env_ambient_id) && length(target_area.env_ambient_id))
		return civ13_asset_slug(target_area.env_ambient_id)
	if (target_area.is_void_area)
		return "void"
	if (target_area.location == AREA_OUTSIDE)
		return "outdoor"
	return "indoor"

/// Builds the full streaming context assoc list for client C.
/proc/civ13_asset_client_context(C)
	var/list/ctx = list()
	var/reg = civ13_asset_region_key()
	if (reg)
		ctx[ASSET_CTX_REGION] = reg
	var/rs = civ13_asset_ruleset_key()
	if (rs)
		ctx[ASSET_CTX_RULESET] = rs
	var/tl = civ13_asset_tech_level_key()
	if (tl)
		ctx[ASSET_CTX_TECH_LEVEL] = tl
	var/zn = istype(C, /client) ? civ13_asset_zone_key(C) : null
	if (zn)
		ctx[ASSET_CTX_ZONE] = zn
	return length(ctx) ? ctx : null

// ---------------------------------------------------------------------------
// Compiled resource warm-up lists (lazy static; strictly compiled literals)

/// Returns compiled resource refs to warm via load_resource() for pack_id, or null.
/// Built lazily on first call so nothing enters BYOND's capped global initialiser.
/proc/civ13_asset_files_for_pack(pack_id)
	if (!istext(pack_id) || !length(pack_id))
		return null
	var/static/list/pack_refs
	if (!pack_refs)
		pack_refs = list(
			"base" = list(
				'icons/mob/screen/1713Style.dmi',
				'icons/mob/screen/effects.dmi',
				'icons/mob/screen/healthdoll.dmi',
				'icons/mob/screen/needs.dmi',
				'icons/mob/human.dmi',
				'icons/mob/human_face.dmi',
				'icons/turf/floors.dmi',
				'icons/turf/walls.dmi',
			),
			"zone_ocean" = list(
				'icons/turf/beach.dmi',
				'icons/turf/water_flow.dmi',
				'sound/ambience/deepwater.ogg',
				'sound/ambience/ship1.ogg',
				'sound/ambience/shore.ogg',
			),
			"zone_space" = list(
				'icons/mob/screen/orbit_panel.dmi',
				'icons/mob/screen/orbit_sky.dmi',
				'icons/turf/sky.dmi',
			),
			"era_early" = list(
				'sound/ambience/woodland1.ogg',
				'sound/weapons/arrow_fly.ogg',
			),
			"era_modern" = list(
				'sound/ambience/ww2_battle_distant.ogg',
				'sound/machines/ambulance_siren.ogg',
				'sound/machines/autoloader.ogg',
			),
			"ruleset_outbreak" = list(
				'icons/turf/roads.dmi',
				'sound/ambience/alarm4.ogg',
				'sound/ambience/rain.ogg',
			),
		)
	return pack_refs[pack_id]

// ---------------------------------------------------------------------------
// Lifecycle and context change hooks

/// Synchronizes preload_rsc and queues starter load_resource() warm-ups on client connect.
/proc/civ13_assets_on_client_connect(client/C)
	if (!istype(C))
		return
	asset_streamer().sync_client(C)

/// Releases per-client streaming and UI browse_rsc tracking state on client disconnect.
/proc/civ13_assets_on_client_disconnect(client/C)
	if (!C)
		return
	if (asset_streamer_instance)
		asset_streamer_instance.clear_client(C)
	else if (asset_ui_instance)
		asset_ui_instance.clear_client(C)

/// Notifies the asset streamer when a client moves into an area with a different zone key.
/// Fast no-op when the zone key did not change or streaming is unconfigured.
/proc/civ13_assets_on_zone_change(client/C, area/A)
	if (!istype(C) || !istype(A))
		return
	if (!asset_streamer_instance && (!config || (!config.asset_manifest_path && !config.asset_cdn_base_url)))
		return
	var/next_zone = civ13_asset_zone_key(C, A)
	if (!next_zone)
		return
	var/datum/asset_client_state/S = asset_streamer().state_for(C, FALSE)
	if (S && islist(S.context) && S.context[ASSET_CTX_ZONE] == next_zone)
		return
	asset_streamer().on_zone_change(C, next_zone)

/// Broadcasts a tech-level context change to connected clients when map.ordinal_age advances.
/proc/civ13_assets_on_era_change()
	if (!length(clients))
		return
	if (!asset_streamer_instance && (!config || (!config.asset_manifest_path && !config.asset_cdn_base_url)))
		return
	var/tl = civ13_asset_tech_level_key()
	if (!tl)
		return
	asset_streamer().broadcast_context_change(clients, ASSET_CTX_TECH_LEVEL, tl)

// ---------------------------------------------------------------------------
// Operator telemetry and admin diagnostics

/// Returns a bounded telemetry snapshot for operator APIs and admin diagnostics without
/// eagerly allocating dormant asset streaming singletons.
/proc/civ13_asset_telemetry()
	var/list/stream_stats = asset_streamer_instance ? asset_streamer_instance.stats() : list(
		"clients" = 0,
		"queued_clients" = 0,
		"pending" = 0,
		"total_sent" = 0,
		"total_dedup_skipped" = 0,
		"total_dropped" = 0,
		"total_preload_switches" = 0,
	)
	var/list/ui_stats = list(
		"browse_sent_count" = asset_ui_instance ? asset_ui_instance.browse_sent_count : 0,
		"browse_dedup_count" = asset_ui_instance ? asset_ui_instance.browse_dedup_count : 0,
		"webroot_resolved_count" = asset_ui_instance ? asset_ui_instance.webroot_resolved_count : 0,
		"default_mode" = asset_ui_instance ? asset_ui_instance.default_mode : ASSET_UI_MODE_AUTO,
	)
	var/manifest_loaded = asset_manifest_instance ? (asset_manifest_instance.loaded ? TRUE : FALSE) : FALSE
	var/cdn_configured = config && istext(config.asset_cdn_base_url) && length(config.asset_cdn_base_url) ? TRUE : FALSE
	var/manifest_configured = config && istext(config.asset_manifest_path) && length(config.asset_manifest_path) ? TRUE : FALSE
	return list(
		"active" = (asset_streamer_instance || asset_ui_instance || manifest_loaded) ? TRUE : FALSE,
		"cdn_configured" = cdn_configured,
		"manifest_configured" = manifest_configured,
		"manifest_loaded" = manifest_loaded,
		"preload_policy" = config ? config.asset_preload_policy : 1,
		"ui_mode" = (config && config.asset_ui_mode) ? config.asset_ui_mode : ASSET_UI_MODE_AUTO,
		"streamer" = stream_stats,
		"ui" = ui_stats,
	)

/// Admin diagnostic verb displaying current asset streaming and UI offload counters.
/client/proc/asset_streaming_stats()
	set category = "Debug"
	set name = "Asset Streaming Stats"
	set desc = "Show asset pack streaming and UI delivery telemetry."
	if (!check_rights(R_SERVER|R_DEBUG))
		return
	var/list/t = civ13_asset_telemetry()
	var/list/s = t["streamer"]
	var/list/u = t["ui"]
	var/msg = "<b>Asset Streaming</b><br>"
	msg += "Active: [t["active"] ? "yes" : "no"] | CDN configured: [t["cdn_configured"] ? "yes" : "no"] | Manifest configured: [t["manifest_configured"] ? "yes" : "no"] (loaded: [t["manifest_loaded"] ? "yes" : "no"])<br>"
	msg += "Preload policy: [t["preload_policy"]] | UI mode: [t["ui_mode"]]<br>"
	msg += "Streamer: clients=[s["clients"]], queued=[s["queued_clients"]], pending=[s["pending"]], switches=[s["total_preload_switches"]], sent=[s["total_sent"]], dedup=[s["total_dedup_skipped"]], dropped=[s["total_dropped"]]<br>"
	msg += "UI: browse_sent=[u["browse_sent_count"]], browse_dedup=[u["browse_dedup_count"]], webroot_resolved=[u["webroot_resolved_count"]]"
	to_chat(src, "<span class='notice'>[msg]</span>")
