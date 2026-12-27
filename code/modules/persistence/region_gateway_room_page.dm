// The room panel of the cartographer's room (layout by Fable): the room's
// three choices as ordinary buttons, numbered as in the room - 1 the wall
// atlas, 2 the desk, 3 the door. An empty href leaves that card without a
// button; the Characters card then shows characters_note as its reason, and
// an empty overview_href hides the World Overview card. characters_note and
// land_line are html-safe text from the caller.
/proc/region_gateway_room_page(overview_href, characters_href, characters_note, wake_href, land_line, list/companions = null)
	var/list/page = list({"<html><head><title>The cartographer's room</title>[region_gateway_style()]<style>
		.gw-card.gw-room-main{border-color:#b48c4d;border-left-color:#c9a25c;background:#3a2e1f}
		.gw-num{flex:0 0 auto;box-sizing:border-box;width:24px;height:24px;border:1px solid #c9a25c;border-radius:12px;font-family:Georgia,'Times New Roman',serif;font-size:13px;line-height:22px;text-align:center;color:#ffd985;background:#211c16}
		.gw-why{color:#f3c79a;font-size:12px;margin-top:4px}
		.gw-land{color:#c4e8c0;font-size:12px;margin-top:4px}
		</style></head><body><div class='gw'><div class='gw-eyebrow'>The cartographer's room</div><h1>Choose where to begin</h1><p class='gw-lede'>Use the room or the buttons.</p>"})
	if(overview_href)
		page += "<div class='gw-card'><div class='gw-num'>1</div><div class='gw-who'><div class='gw-name'>World Overview</div><div class='gw-detail'>The public map, region status and player counts.</div></div><a class='gw-btn' href='[overview_href]'>Open</a></div>"
	page += "<div class='gw-card'><div class='gw-num'>2</div><div class='gw-who'><div class='gw-name'>Your Characters</div><div class='gw-detail'>Your own characters and where they are.</div>"
	if(!characters_href && characters_note)
		page += "<div class='gw-why'>[characters_note]</div>"
	page += "</div>[characters_href ? "<a class='gw-btn' href='[characters_href]'>Open</a>" : ""]</div>"
	page += "<div class='gw-card gw-room-main'><div class='gw-num'>3</div><div class='gw-who'><div class='gw-name'>Wake up</div><div class='gw-detail'>Continue as your character. If their land is asleep, see it wake.</div>"
	if(land_line)
		page += "<div class='gw-land'>[land_line]</div>"
	page += "</div>[wake_href ? "<a class='gw-btn gw-main' href='[wake_href]'>Wake up</a>" : ""]</div>"
	if(islist(companions) && companions.len)
		for(var/comp_id in companions)
			var/list/comp = companions[comp_id]
			if(!islist(comp))
				continue
			var/comp_name = html_encode(comp["name"] || comp_id)
			var/comp_desc = html_encode(comp["description"] || "")
			page += "<div class='gw-card'><div class='gw-who'><div class='gw-name'>[comp_name]</div>[comp_desc ? "<div class='gw-detail'>[comp_desc]</div>" : ""]</div><a class='gw-btn' href='byond://?gateway_companion=[url_encode(comp_id)]'>Play</a></div>"
	page += "<p class='gw-note'>Examine the painting on the wall for a closer look.</p></div></body></html>"
	return jointext(page, "")
