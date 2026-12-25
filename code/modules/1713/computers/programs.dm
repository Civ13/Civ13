///////////DATUMS////////////////////
/datum/email
	var/subject = "no subject"
	var/sender = "unknown"
	var/receiver = "unknown"
	var/message = ""
	var/date = "0:00"
	var/read = FALSE

/datum/email/New(list/properties = null)
	..()
	if (!properties) return

	for (var/propname in vars)
		if (!isnull(properties[propname]))
			vars[propname] = properties[propname]

/datum/program
	var/name = "program"
	var/description = "a basic computer program."
	var/list/compatible_os = list("unga OS 94")
	var/list/tmp_comp_vars = list() //where local vars get stored, as items in the list
	var/mainbody = "---"
	var/mainmenu = "---"
	var/does_checks = FALSE //If the computer should check regularly, i.e., check for new emails to announce them.

	var/tmp/mob/living/human/user //who is using the computer, from origin
	var/obj/structure/computer/origin // holder: where the program is located

/// Runs the program's checks, if it has any.
/datum/program/proc/does_checks_proc()
	if (!does_checks)
		return

/// Clears the program's temporary variables.
/datum/program/proc/reset_tmp_vars()
	tmp_comp_vars = list()

/// Builds and returns the full HTML page for this program for user.
/datum/program/proc/do_html(mob/living/human/user)
	var/fullpage = {"
			<!DOCTYPE html>
			<html>
			<head>[computer_browser_style]<title>[name]</title></head>
			<body>
			<center>[mainmenu]</center>
			<hr style="height:4px;border-width:0;color:gray;background-color:gray">
			[mainbody]
			</body>
			</html>
			"}
	show_browse(user, fullpage,"window=[name];border=1;can_close=1;can_resize=0;can_minimize=0;titlebar=1;size=800x600")

// The sole browser dispatch boundary. Program implementations handle the
// already-bound actor through an internal proc, never a Topic override.
/// Returns TRUE when actor is the signed-in user of this program's active console session.
/datum/program/proc/program_actor_ready(mob/living/human/actor, generation = null)
	if (!actor || actor != usr || actor != user || !origin || QDELETED(origin) || origin.user != actor || origin.active_console_program != src || !(src in origin.programs))
		return FALSE
	if (!isnull(generation) && generation != origin.console_session_generation)
		return FALSE
	return origin.console_operator_ready(actor)

/datum/program/Topic(href, href_list, hsrc)
	var/mob/living/human/actor = usr
	if (!program_actor_ready(actor))
		return
	actor.face_atom(origin)
	return program_action(href_list, actor, origin.console_session_generation)

/// Handles an action from the program window. Does nothing by default.
/datum/program/proc/program_action(list/href_list, mob/living/human/user, session_generation)
	return

///////////////////ORION TRAIL GAME//////////////////////////////////
//////////////////////////////////////////////////////////////////////
#define ORION_TRAIL_WINTURN		9

//Orion Trail Events
#define ORION_TRAIL_RAIDERS		"Raiders"
#define ORION_TRAIL_FLUX		"Interstellar Flux"
#define ORION_TRAIL_ILLNESS		"Illness"
#define ORION_TRAIL_BREAKDOWN	"Breakdown"
#define ORION_TRAIL_LING		"Changelings?"
#define ORION_TRAIL_LING_ATTACK "Changeling Ambush"
#define ORION_TRAIL_MALFUNCTION	"Malfunction"
#define ORION_TRAIL_COLLISION	"Collision"
#define ORION_TRAIL_SPACEPORT	"Spaceport"
#define ORION_TRAIL_BLACKHOLE	"BlackHole"
#define ORION_TRAIL_OLDSHIP		"Old Ship"
#define ORION_TRAIL_SEARCH		"Old Ship Search"

#define ORION_STATUS_START		1
#define ORION_STATUS_NORMAL		2
#define ORION_STATUS_GAMEOVER	3
#define ORION_STATUS_MARKET		4

/datum/program/orion_trail
	name = "The Orion Trail"
	description = "Learn how our descendants will get to Orion, and have fun in the process!"
	var/busy = FALSE //prevent clickspam that allowed people to ~speedrun~ the game.
	var/engine = 0
	var/hull = 0
	var/electronics = 0
	var/food = 80
	var/fuel = 60
	var/turns = 4
	var/alive = 4
	var/eventdat = null
	var/event = null
	var/list/settlers = list("Harry","Larry","Bob")
	var/list/events = list(ORION_TRAIL_RAIDERS		= 3,
						   ORION_TRAIL_FLUX			= 1,
						   ORION_TRAIL_ILLNESS		= 3,
						   ORION_TRAIL_BREAKDOWN	= 2,
						   ORION_TRAIL_LING			= 3,
						   ORION_TRAIL_MALFUNCTION	= 2,
						   ORION_TRAIL_COLLISION	= 1,
						   ORION_TRAIL_SPACEPORT	= 2,
						   ORION_TRAIL_OLDSHIP		= 2
						   )
	var/list/stops = list()
	var/list/stopblurbs = list()
	var/lings_aboard = 0
	var/spaceport_raided = 0
	var/spaceport_freebie = 0
	var/last_spaceport_action = ""
	var/gameStatus = ORION_STATUS_START
	var/canContinueEvent = 0

	var/killed_crew = 0

/// Resets the game to its starting trail, stops and stop descriptions.
/datum/program/orion_trail/proc/Reset()
	// Sets up the main trail
	stops = list("Pluto","Asteroid Belt","Proxima Centauri","Dead Space","Rigel Prime","Tau Ceti Beta","Black Hole","Space Outpost Beta-9","Orion Prime")
	stopblurbs = list(
		"Pluto, long since occupied with long-range sensors and scanners, stands ready to, and indeed continues to probe the far reaches of the galaxy.",
		"At the edge of the Sol system lies a treacherous asteroid belt. Many have been crushed by stray asteroids and misguided judgement.",
		"The nearest star system to Sol, in ages past it stood as a reminder of the boundaries of sub-light travel, now a low-population sanctuary for adventurers and traders.",
		"This region of space is particularly devoid of matter. Such low-density pockets are known to exist, but the vastness of it is astounding.",
		"Rigel Prime, the center of the Rigel system, burns hot, basking its planetary bodies in warmth and radiation.",
		"Tau Ceti Beta has recently become a waypoint for colonists headed towards Orion. There are many ships and makeshift stations in the vicinity.",
		"Sensors indicate that a black hole's gravitational field is affecting the region of space we were headed through. We could stay of course, but risk of being overcome by its gravity, or we could change course to go around, which will take longer.",
		"You have come into range of the first man-made structure in this region of space. It has been constructed not by travellers from Sol, but by colonists from Orion. It stands as a monument to the colonists' success.",
		"You have made it to Orion! Congratulations! Your crew is one of the few to start a new foothold for mankind!"
		)

/// Starts a new game with a fresh crew.
/datum/program/orion_trail/proc/newgame()
	// Set names of settlers in crew
	settlers = list()
	for(var/i = 1; i <= 3; i++)
		add_crewmember()
	add_crewmember("[usr]")
	// Re-set items to defaults
	engine = 1
	hull = 1
	electronics = 1
	food = 80
	fuel = 60
	alive = 4
	turns = 1
	event = null
	gameStatus = ORION_STATUS_NORMAL
	lings_aboard = 0
	killed_crew = 0

	//spaceport junk
	spaceport_raided = 0
	spaceport_freebie = 0
	last_spaceport_action = ""

/datum/program/orion_trail/do_html(mob/living/human/user)
	if(fuel <= 0 || food <=0 || settlers.len == 0)
		gameStatus = ORION_STATUS_GAMEOVER
		event = null
	mainbody = ""
	if(gameStatus == ORION_STATUS_GAMEOVER)
		mainbody = "<center><h1>Game Over</h1></center>"
		mainbody += "Like many before you, your crew never made it to Orion, lost to space... <br><b>Forever</b>."
		if(!settlers.len)
			mainbody += "<br>Your entire crew died, and your ship joins the fleet of ghost-ships littering the galaxy."
		else
			if(food <= 0)
				mainbody += "<br>You ran out of food and starved."
			if(fuel <= 0)
				mainbody += "<br>You ran out of fuel, and drift, slowly, into a star."

		mainbody += "<P ALIGN=Right><a href='?src=\ref[src];menu=1'>May They Rest In Peace</a></P>"

	else if(event)
		mainbody = "[eventdat]"
	else if(gameStatus == ORION_STATUS_NORMAL)
		var/title = "title"
		var/subtext = "subtext"
		if (stops.len && stops[turns])
			title = stops[turns]
		if (stopblurbs.len && stopblurbs[turns])
			subtext = stopblurbs[turns]
		mainbody = "<center><h1>[title]</h1></center>"
		mainbody += "[subtext]"
		mainbody += "<h3><b>Crew:</b></h3>"
		mainbody += english_list(settlers)
		mainbody += "<br><b>Food: </b>[food] | <b>Fuel: </b>[fuel]"
		mainbody += "<br><b>Engine Parts: </b>[engine] | <b>Hull Panels: </b>[hull] | <b>Electronics: </b>[electronics]"
		if(turns == 7)
			mainbody += "<P ALIGN=Right><a href='?src=\ref[src];pastblack=1'>Go Around</a> <a href='?src=\ref[src];blackhole=1'>Continue</a></P>"
		else
			mainbody += "<P ALIGN=Right><a href='?src=\ref[src];continue=1'>Continue</a></P>"
		mainbody += "<P ALIGN=Right><a href='?src=\ref[src];killcrew=1'>Kill a Crewmember</a></P>"
		mainbody += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
	else
		mainbody = "<center><h2>The Orion Trail</h2></center>"
		mainbody += "<br><center><h3>Experience the journey of your descendants!</h3></center><br><br>"
		mainbody += "<center><b><a href='?src=\ref[src];newgame=1'>New Game</a></b></center>"
	..()

/datum/program/orion_trail/program_action(list/href_list, mob/living/human/user, session_generation)
	if(busy)
		return
	busy = TRUE

	var/xp_gained = 0
	if (href_list["continue"]) //Continue your travels
		if(gameStatus == ORION_STATUS_NORMAL && !event && turns != 7)
			if(turns >= ORION_TRAIL_WINTURN)
				win(user)
				xp_gained += 34
			else
				food -= (alive+lings_aboard)*2
				fuel -= 5
				if(turns == 2 && prob(30))
					event = ORION_TRAIL_COLLISION
					event()
				else if(prob(75))
					event = pickweight(events)
					if(lings_aboard)
						if(event == ORION_TRAIL_LING || prob(55))
							event = ORION_TRAIL_LING_ATTACK
					event()
				turns += 1

	else if(href_list["newgame"]) //Reset everything
		if(gameStatus == ORION_STATUS_START)
			Reset()
			newgame()
	else if(href_list["menu"]) //back to the main menu
		if(gameStatus == ORION_STATUS_GAMEOVER)
			gameStatus = ORION_STATUS_START
			event = null
			food = 80
			fuel = 60
			settlers = list("Harry","Larry","Bob")
	else if(href_list["search"]) //search old ship
		if(event == ORION_TRAIL_OLDSHIP)
			event = ORION_TRAIL_SEARCH
			event()
	else if(href_list["slow"]) //slow down
		if(event == ORION_TRAIL_FLUX)
			food -= (alive+lings_aboard)*2
			fuel -= 5
		event = null
	else if(href_list["pastblack"]) //slow down
		if(turns == 7)
			food -= ((alive+lings_aboard)*2)*3
			fuel -= 15
			turns += 1
			event = null
	else if(href_list["useengine"]) //use parts
		if(event == ORION_TRAIL_BREAKDOWN)
			engine = max(0, --engine)
			event = null
	else if(href_list["useelec"]) //use parts
		if(event == ORION_TRAIL_MALFUNCTION)
			electronics = max(0, --electronics)
			event = null
	else if(href_list["usehull"]) //use parts
		if(event == ORION_TRAIL_COLLISION)
			hull = max(0, --hull)
			event = null
	else if(href_list["wait"]) //wait 3 days
		if(event == ORION_TRAIL_BREAKDOWN || event == ORION_TRAIL_MALFUNCTION || event == ORION_TRAIL_COLLISION)
			food -= ((alive+lings_aboard)*2)*3
			event = null
	else if(href_list["keepspeed"]) //keep speed
		if(event == ORION_TRAIL_FLUX)
			if(prob(75))
				event = "Breakdown"
				event()
			else
				event = null
	else if(href_list["blackhole"]) //keep speed past a black hole
		if(turns == 7)
			if(prob(75))
				event = ORION_TRAIL_BLACKHOLE
				event()
			else
				event = null
				turns += 1
	else if(href_list["holedeath"])
		if(event == ORION_TRAIL_BLACKHOLE)
			gameStatus = ORION_STATUS_GAMEOVER
			event = null
	else if(href_list["eventclose"]) //end an event
		if(canContinueEvent)
			event = null

	else if(href_list["killcrew"]) //shoot a crewmember
		if(gameStatus == ORION_STATUS_NORMAL || event == ORION_TRAIL_LING)
			var/sheriff = remove_crewmember() //I shot the sheriff
			killed_crew++

			if(settlers.len == 0 || alive == 0)
				to_chat(usr, "The last crewmember [sheriff], shot themselves, GAME OVER!")
				gameStatus = ORION_STATUS_GAMEOVER
				event = null

				if(killed_crew >= 4)
					xp_gained -= 15//no cheating by spamming game overs

			if(event == ORION_TRAIL_LING) //only ends the ORION_TRAIL_LING event, since you can do this action in multiple places
				event = null
				killed_crew-- // the kill was valid

	//Spaceport specific interactions
	//they get a header because most of them don't reset event (because it's a shop, you leave when you want to)
	//they also call event() again, to regen the eventdata, which is kind of odd but necessary
	else if(href_list["buycrew"]) //buy a crewmember
		if(gameStatus == ORION_STATUS_MARKET)
			if(!spaceport_raided && food >= 10 && fuel >= 10)
				var/bought = add_crewmember()
				last_spaceport_action = "You hired [bought] as a new crewmember."
				fuel -= 10
				food -= 10
				event()
				killed_crew-- // I mean not really but you know

	else if(href_list["sellcrew"]) //sell a crewmember
		if(gameStatus == ORION_STATUS_MARKET)
			if(!spaceport_raided && settlers.len > 1)
				var/sold = remove_crewmember()
				last_spaceport_action = "You sold your crewmember, [sold]!"
				fuel += 7
				food += 7
				event()

	else if(href_list["leave_spaceport"])
		if(gameStatus == ORION_STATUS_MARKET)
			event = null
			gameStatus = ORION_STATUS_NORMAL
			spaceport_raided = 0
			spaceport_freebie = 0
			last_spaceport_action = ""

	else if(href_list["raid_spaceport"])
		if(gameStatus == ORION_STATUS_MARKET)
			if(!spaceport_raided)
				var/success = min(15 * alive,100) //default crew (4) have a 60% chance
				spaceport_raided = 1

				var/FU = 0
				var/FO = 0
				if(prob(success))
					FU = rand(5,15)
					FO = rand(5,15)
					last_spaceport_action = "You successfully raided the spaceport! You gained [FU] Fuel and [FO] Food! (+[FU]FU,+[FO]FO)"
					xp_gained += 10
				else
					FU = rand(-5,-15)
					FO = rand(-5,-15)
					last_spaceport_action = "You failed to raid the spaceport! You lost [FU*-1] Fuel and [FO*-1] Food in your scramble to escape! ([FU]FU,[FO]FO)"

					//your chance of lose a crewmember is 1/2 your chance of success
					//this makes higher % failures hurt more, don't get cocky space cowboy!
					if(prob(success*5))
						var/lost_crew = remove_crewmember()
						last_spaceport_action = "You failed to raid the spaceport! You lost [FU*-1] Fuel and [FO*-1] Food, AND [lost_crew] in your scramble to escape! ([FU]FI,[FO]FO,-Crew)"


				fuel += FU
				food += FO
				event()

	else if(href_list["buyparts"])
		if(gameStatus == ORION_STATUS_MARKET)
			if(!spaceport_raided && fuel > 5)
				switch(text2num(href_list["buyparts"]))
					if(1) //Engine Parts
						engine++
						last_spaceport_action = "Bought Engine Parts"
					if(2) //Hull Plates
						hull++
						last_spaceport_action = "Bought Hull Plates"
					if(3) //Spare Electronics
						electronics++
						last_spaceport_action = "Bought Spare Electronics"
				fuel -= 5 //they all cost 5
				event()

	else if(href_list["trade"])
		if(gameStatus == ORION_STATUS_MARKET)
			if(!spaceport_raided)
				switch(text2num(href_list["trade"]))
					if(1) //Fuel
						if(fuel > 5)
							fuel -= 5
							food += 5
							last_spaceport_action = "Traded Fuel for Food"
							event()
					if(2) //Food
						if(food > 5)
							fuel += 5
							food -= 5
							last_spaceport_action = "Traded Food for Fuel"
							event()
	busy = FALSE
	sleep(0.5)
	do_html()
/// Builds the random event the crew faces on the trail.
/datum/program/orion_trail/proc/event()
	eventdat = "<center><h1>[event]</h1></center>"
	canContinueEvent = 0
	switch(event)
		if(ORION_TRAIL_RAIDERS)
			eventdat += "Raiders have come aboard your ship!"
			if(prob(50))
				var/sfood = rand(1,10)
				var/sfuel = rand(1,10)
				food -= sfood
				fuel -= sfuel
				eventdat += "<br>They have stolen [sfood] <b>Food</b> and [sfuel] <b>Fuel</b>."
			else if(prob(10))
				var/deadname = remove_crewmember()
				eventdat += "<br>[deadname] tried to fight back, but was killed."
			else
				eventdat += "<br>Fortunately, you fended them off without any trouble."
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];eventclose=1'>Continue</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			canContinueEvent = 1

		if(ORION_TRAIL_FLUX)
			eventdat += "This region of space is highly turbulent. <br>If we go slowly we may avoid more damage, but if we keep our speed we won't waste supplies."
			eventdat += "<br>What will you do?"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];slow=1'>Slow Down</a> <a href='?src=\ref[src];keepspeed=1'>Continue</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"

		if(ORION_TRAIL_OLDSHIP)
			eventdat += "<br>Your crew spots an old ship floating through space. It might have some supplies, but then again it looks rather unsafe."
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];search=1'>Search it</a><a href='?src=\ref[src];eventclose=1'>Leave it</a></P><P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			canContinueEvent = 1

		if(ORION_TRAIL_SEARCH)
			switch(rand(100))
				if(0 to 15)
					var/rescued = add_crewmember()
					var/oldfood = rand(1,7)
					var/oldfuel = rand(4,10)
					food += oldfood
					fuel += oldfuel
					eventdat += "<br>As you look through it you find some supplies and a living person!"
					eventdat += "<br>[rescued] was rescued from the abandoned ship!"
					eventdat += "<br>You found [oldfood] <b>Food</b> and [oldfuel] <b>Fuel</b>."
				if(15 to 35)
					var/lfuel = rand(4,7)
					var/deadname = remove_crewmember()
					fuel -= lfuel
					eventdat += "<br>[deadname] was lost deep in the wreckage, and your own vessel lost [lfuel] <b>Fuel</b> maneuvering to the abandoned ship."
				if(35 to 65)
					var/oldfood = rand(5,11)
					food += oldfood
					engine++
					eventdat += "<br>You found [oldfood] <b>Food</b> and some parts amongst the wreck."
				else
					eventdat += "<br>As you look through the wreck you cannot find much of use."
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];eventclose=1'>Continue</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			canContinueEvent = 1

		if(ORION_TRAIL_ILLNESS)
			eventdat += "A deadly illness has been contracted!"
			var/deadname = remove_crewmember()
			eventdat += "<br>[deadname] was killed by the disease."
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];eventclose=1'>Continue</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			canContinueEvent = 1

		if(ORION_TRAIL_BREAKDOWN)
			eventdat += "Oh no! The engine has broken down!"
			eventdat += "<br>You can repair it with an engine part, or you can make repairs for 3 days."
			if(engine >= 1)
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];useengine=1'>Use Part</a><a href='?src=\ref[src];wait=1'>Wait</a></P>"
			else
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];wait=1'>Wait</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"

		if(ORION_TRAIL_MALFUNCTION)
			eventdat += "The ship's systems are malfunctioning!"
			eventdat += "<br>You can replace the broken electronics with spares, or you can spend 3 days troubleshooting the AI."
			if(electronics >= 1)
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];useelec=1'>Use Part</a><a href='?src=\ref[src];wait=1'>Wait</a></P>"
			else
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];wait=1'>Wait</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"

		if(ORION_TRAIL_COLLISION)
			eventdat += "Something hit us! Looks like there's some hull damage."
			if(prob(25))
				var/sfood = rand(5,15)
				var/sfuel = rand(5,15)
				food -= sfood
				fuel -= sfuel
				eventdat += "<br>[sfood] <b>Food</b> and [sfuel] <b>Fuel</b> was vented out into space."
			if(prob(10))
				var/deadname = remove_crewmember()
				eventdat += "<br>[deadname] was killed by rapid depressurization."
			eventdat += "<br>You can repair the damage with hull plates, or you can spend the next 3 days welding scrap together."
			if(hull >= 1)
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];usehull=1'>Use Part</a><a href='?src=\ref[src];wait=1'>Wait</a></P>"
			else
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];wait=1'>Wait</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"

		if(ORION_TRAIL_BLACKHOLE)
			eventdat += "You were swept away into the black hole."
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];holedeath=1'>Oh...</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			settlers = list()

		if(ORION_TRAIL_LING)
			eventdat += "Strange reports warn of changelings infiltrating crews on trips to Orion..."
			if(settlers.len <= 2)
				eventdat += "<br>Your crew's chance of reaching Orion is so slim the changelings likely avoided your ship..."
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];eventclose=1'>Continue</a></P>"
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
				if(prob(10)) // "likely", I didn't say it was guaranteed!
					lings_aboard = min(++lings_aboard,2)
			else
				if(lings_aboard) //less likely to stack lings
					if(prob(20))
						lings_aboard = min(++lings_aboard,2)
				else if(prob(70))
					lings_aboard = min(++lings_aboard,2)

				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];killcrew=1'>Kill a Crewmember</a></P>"
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];eventclose=1'>Risk it</a></P>"
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			canContinueEvent = 1

		if(ORION_TRAIL_LING_ATTACK)
			if(lings_aboard <= 0) //shouldn't trigger, but hey.
				eventdat += "Haha, fooled you, there are no changelings on board!"
				eventdat += "<br>(You should report this to a coder :S)"
			else
				var/ling1 = remove_crewmember()
				var/ling2 = ""
				if(lings_aboard >= 2)
					ling2 = remove_crewmember()

				eventdat += "Changelings among your crew suddenly burst from hiding and attack!"
				if(ling2)
					eventdat += "<br>[ling1] and [ling2]'s arms twist and contort into grotesque blades!"
				else
					eventdat += "<br>[ling1]'s arm twists and contorts into a grotesque blade!"

				var/chance2attack = alive*20
				if(prob(chance2attack))
					var/chancetokill = 30*lings_aboard-(5*alive) //eg: 30*2-(10) = 50%, 2 lings, 2 crew is 50% chance
					if(prob(chancetokill))
						var/deadguy = remove_crewmember()
						var/murder_text = pick("The changeling[ling2 ? "s" : ""] bring[ling2 ? "" : "s"] down [deadguy] and disembowel[ling2 ? "" : "s"] them in a spray of gore!", \
						"[ling2 ? pick(ling1, ling2) : ling1] corners [deadguy] and impales them through the stomach!", \
						"[ling2 ? pick(ling1, ling2) : ling1] decapitates [deadguy] in a single cleaving arc!")
						eventdat += "<br>[murder_text]"
					else
						eventdat += "<br><br><b>You valiantly fight off the changeling[ling2 ? "s":""]!</b>"
						if(ling2)
							food += 30
							lings_aboard = max(0,lings_aboard-2)
						else
							food += 15
							lings_aboard = max(0,--lings_aboard)
						eventdat += "<br><i>Well, it's perfectly good food...</i>\
						<br>You cut the changeling[ling2 ? "s" : ""] into meat, gaining <b>[ling2 ? "30" : "15"]</b> Food!"
				else
					eventdat += "<br><br>[pick("Sensing unfavorable odds", "After a failed attack", "Suddenly breaking nerve")], \
					the changeling[ling2 ? "s":""] vanish[ling2 ? "" : "es"] into space through the airlocks! You're safe... for now."
					if(ling2)
						lings_aboard = max(0,lings_aboard-2)
					else
						lings_aboard = max(0,--lings_aboard)

			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];eventclose=1'>Continue</a></P>"
			eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			canContinueEvent = 1


		if(ORION_TRAIL_SPACEPORT)
			gameStatus = ORION_STATUS_MARKET
			if(spaceport_raided)
				eventdat += "The spaceport is on high alert! You've been barred from docking by the local authorities after your failed raid."
				if(last_spaceport_action)
					eventdat += "<br><b>Last Spaceport Action:</b> [last_spaceport_action]"
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];leave_spaceport=1'>Depart Spaceport</a></P>"
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];close=1'>Close</a></P>"
			else
				eventdat += "Your jump into the sector yields a spaceport - a lucky find!"
				eventdat += "<br>This spaceport is home to travellers who failed to reach Orion, but managed to find a different home..."
				eventdat += "<br>Trading terms: FU = Fuel, FO = Food"
				if(last_spaceport_action)
					eventdat += "<br><b>Last action:</b> [last_spaceport_action]"
				eventdat += "<h3><b>Crew:</b></h3>"
				eventdat += english_list(settlers)
				eventdat += "<br><b>Food: </b>[food] | <b>Fuel: </b>[fuel]"
				eventdat += "<br><b>Engine Parts: </b>[engine] | <b>Hull Panels: </b>[hull] | <b>Electronics: </b>[electronics]"


				//If your crew is pathetic you can get freebies (provided you haven't already gotten one from this port)
				if(!spaceport_freebie && (fuel < 20 || food < 20))
					spaceport_freebie++
					var/FU = 10
					var/FO = 10
					var/freecrew = 0
					if(prob(30))
						FU = 25
						FO = 25

					if(prob(10))
						add_crewmember()
						freecrew++

					eventdat += "<br>The traders of the spaceport take pity on you, and generously give you some free supplies! (+[FU]FU, +[FO]FO)"
					if(freecrew)
						eventdat += "<br>You also gain a new crewmember!"

					fuel += FU
					food += FO

				//CREW INTERACTIONS
				eventdat += "<P ALIGN=Right>Crew Management:</P>"

				//Buy crew
				if(food >= 10 && fuel >= 10)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];buycrew=1'>Hire a New Crewmember (-10FU, -10FO)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You cannot afford a new crewmember.</P>"

				//Sell crew
				if(settlers.len > 1)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];sellcrew=1'>Sell Crew for Fuel and Food (+7FU, +7FO)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You have no other crew to sell.</P>"

				//BUY/SELL STUFF
				eventdat += "<P ALIGN=Right>Spare Parts:</P>"

				//Engine parts
				if(fuel > 5)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];buyparts=1'>Buy Engine Parts (-5FU)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You cannot afford engine parts.</a>"

				//Hull plates
				if(fuel > 5)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];buyparts=2'>Buy Hull Plates (-5FU)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You cannot afford hull plates.</a>"

				//Electronics
				if(fuel > 5)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];buyparts=3'>Buy Spare Electronics (-5FU)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You cannot afford spare electronics.</a>"

				//Trade
				if(fuel > 5)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];trade=1'>Trade Fuel for Food (-5FU,+5FO)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You don't have 5FU to trade.</P"

				if(food > 5)
					eventdat += "<P ALIGN=Right><a href='?src=\ref[src];trade=2'>Trade Food for Fuel (+5FU,-5FO)</a></P>"
				else
					eventdat += "<P ALIGN=Right>You don't have 5FO to trade.</P"

				//Raid the spaceport
				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];raid_spaceport=1'>!! Raid Spaceport !!</a></P>"

				eventdat += "<P ALIGN=Right><a href='?src=\ref[src];leave_spaceport=1'>Depart Spaceport</a></P>"


//Add Random/Specific crewmember
/// Adds a crew member to the game, using the name specific when given.
/datum/program/orion_trail/proc/add_crewmember(var/specific = "")
	var/newcrew = ""
	if(specific)
		newcrew = specific
	else
		if(prob(50))
			newcrew = pick(first_names_male)
		else
			newcrew = pick(first_names_female)
	if(newcrew)
		settlers += newcrew
		alive++
	return newcrew


//Remove Random/Specific crewmember
/// Removes a crew member, optionally avoiding dont_remove.
/datum/program/orion_trail/proc/remove_crewmember(specific = "", dont_remove = "")
	var/list/safe2remove = settlers
	var/removed = ""
	if(dont_remove)
		safe2remove -= dont_remove
	if(specific && specific != dont_remove)
		safe2remove = list(specific)
	else
		removed = pick(safe2remove)

	if(removed)
		if(lings_aboard && prob(40*lings_aboard)) //if there are 2 lings you're twice as likely to get one, obviously
			lings_aboard = max(0,--lings_aboard)
		settlers -= removed
		alive--
	return removed


/// Ends the game as a win for user.
/datum/program/orion_trail/proc/win(mob/user)
	gameStatus = ORION_STATUS_START

#undef ORION_TRAIL_WINTURN
#undef ORION_TRAIL_RAIDERS
#undef ORION_TRAIL_FLUX
#undef ORION_TRAIL_ILLNESS
#undef ORION_TRAIL_BREAKDOWN
#undef ORION_TRAIL_LING
#undef ORION_TRAIL_LING_ATTACK
#undef ORION_TRAIL_MALFUNCTION
#undef ORION_TRAIL_COLLISION
#undef ORION_TRAIL_SPACEPORT
#undef ORION_TRAIL_BLACKHOLE
#undef ORION_TRAIL_OLDSHIP
#undef ORION_TRAIL_SEARCH

#undef ORION_STATUS_START
#undef ORION_STATUS_NORMAL
#undef ORION_STATUS_GAMEOVER
#undef ORION_STATUS_MARKET

/////////////////////////////////////////////////////////////
/datum/program/monkeysoftmail
	name = "MonkeySoft E-Mail Client"
	description = "Send and Receive emails using the latest MonkeySoft Mail Client!"
	compatible_os = list("unga OS 94","unga OS")
	does_checks = TRUE
	tmp_comp_vars = list(
		"mail_rec" = "Recipient",
		"mail_snd" = "Sender",
		"mail_subj" = "Subject",
		"mail_msg" = "Message",
	)
 //pre-loaded emails for companies so they get notifications
/datum/program/monkeysoftmail/blue/New()
	..()
	tmp_comp_vars["mail_snd"]="mail@blu.ug"
/datum/program/monkeysoftmail/red/New()
	..()
	tmp_comp_vars["mail_snd"]="mail@rednikov.ug"
/datum/program/monkeysoftmail/yellow/New()
	..()
	tmp_comp_vars["mail_snd"]="mail@goldstein.ug"
/datum/program/monkeysoftmail/green/New()
	..()
	tmp_comp_vars["mail_snd"]="mail@kogama.ug"
/datum/program/monkeysoftmail/police/New()
	..()
	tmp_comp_vars["mail_snd"]="mail@police.gov"
/datum/program/monkeysoftmail/does_checks_proc()
	..()
	if (map && tmp_comp_vars["mail_snd"] && origin)
		var/list/email_list = map.emails[tmp_comp_vars["mail_snd"]]
		if (map && islist(email_list))
			for(var/i, i <= email_list.len, i++)
				if (istype(email_list[i], /datum/email))
					var/datum/email/em = email_list[i]
					if (!em.read)
						playsound(origin.loc,'sound/machines/computer/mail.ogg',60)
						origin.visible_message("<big><font color='yellow'>\icon[getFlatIcon(origin)]You've got mail!</font></big>")
						return
	return
/datum/program/monkeysoftmail/reset_tmp_vars()
	tmp_comp_vars = list(
		"mail_rec" = "Recipient",
		"mail_snd" = "Sender",
		"mail_subj" = "Subject",
		"mail_msg" = "Message",
	)

// Mail is stored as text; escape at each HTML boundary, not on save.
/// Returns value HTML-encoded as mail text.
/proc/monkeysoftmail_text_html(value)
	return html_encode("[value]")

/// Returns value HTML-encoded as a mail body with line breaks normalised.
/proc/monkeysoftmail_body_html(value)
	var/encoded = monkeysoftmail_text_html(value)
	var/carriage_return = ascii2text(13)
	encoded = replacetext(encoded, "[carriage_return]\n", "\n")
	encoded = replacetext(encoded, carriage_return, "\n")
	return replacetext(encoded, "\n", "<br>")

/datum/program/monkeysoftmail/do_html(mob/living/human/user)
	if (mainmenu == "---")
		mainmenu = "<h2><font color=#60AFFE>MONKEYSOFT</font> E-MAIL CLIENT</h2><br>"
		mainmenu += "<a href='?src=\ref[src];sendmail=1'>Send e-mail</a>&nbsp;<a href='?src=\ref[src];mail=99999'>Inbox</a>"
		var/mdomain = "monkeysoft.ug"
		switch(user.civilization)
			if ("Rednikov Industries")
				mdomain = "rednikov.ug"
			if ("Giovanni Blu Stocks")
				mdomain = "blu.ug"
			if ("Kogama Kraftsmen")
				mdomain = "kogama.ug"
			if ("Goldstein Solutions")
				mdomain = "goldstein.ug"
			if ("Sheriff Office")
				mdomain = "police.gov"
			if ("Government")
				mdomain = "usa.gov"
		var/cname = "mail@[mdomain]"
		if (user.original_job_title == "Legitimate Business")
			var/uname = "[lowertext(replacetext(user.real_name," ","_"))]@[mdomain]"
			uname = replacetext(uname,"'","")
			cname = uname
		if (user.original_job_title == "McKellen Staff" || user.original_job_title == "McKellen Manager")
			mdomain = "mckellens.ug"
			cname = "mail@[mdomain]"
		if (tmp_comp_vars["mail_snd"] == "Sender")
			tmp_comp_vars["mail_snd"] = cname
		if (map)
			var/list/email_list = map.emails[cname]
			if (islist(email_list) && email_list.len>=1)
				for(var/i = email_list.len, i > 0, i--)
					if (istype(email_list[i], /datum/email))
						var/datum/email/em = email_list[i]
						if (em.read)
							mainbody += "<a href='?src=\ref[src];mail=[i]'>[monkeysoftmail_text_html(em.date)] ([monkeysoftmail_text_html(em.sender)]): [monkeysoftmail_text_html(em.subject)]</a><br>"
						else
							mainbody += "<b><i>(NEW)</i> <a href='?src=\ref[src];mail=[i]'>[monkeysoftmail_text_html(em.date)] ([monkeysoftmail_text_html(em.sender)]): [monkeysoftmail_text_html(em.subject)]</b></a><br>"
	..()

/// Returns the email at raw_code in cname's inbox, or null when missing or malformed.
/datum/program/monkeysoftmail/proc/valid_email(cname, raw_code)
	if (!map || !istext(cname) || !istext(raw_code) || !length(raw_code))
		return null
	var/list/email_list = map.emails[cname]
	if (!islist(email_list))
		return null
	var/tcode = text2num(raw_code)
	if (!isnum(tcode) || round(tcode) != tcode || tcode < 1 || tcode > email_list.len || "[tcode]" != raw_code)
		return null
	var/datum/email/chosen = email_list[tcode]
	return istype(chosen) ? chosen : null

/datum/program/monkeysoftmail/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	var/mdomain = "monkeysoft.ug"
	switch(user.civilization)
		if ("Rednikov Industries")
			mdomain = "rednikov.ug"
		if ("Giovanni Blu Stocks")
			mdomain = "blu.ug"
		if ("Kogama Kraftsmen")
			mdomain = "kogama.ug"
		if ("Goldstein Solutions")
			mdomain = "goldstein.ug"
		if ("Sheriff Office")
			mdomain = "police.gov"
		if ("Government")
			mdomain = "usa.gov"
	var/cname = "mail@[mdomain]"
	if (user.original_job_title == "Legitimate Business")
		var/uname = "[lowertext(replacetext(user.real_name," ","_"))]@[mdomain]"
		uname = replacetext(uname,"'","")
		cname = uname
	if (user.original_job_title == "McKellen Staff" || user.original_job_title == "McKellen Manager")
		mdomain = "mckellens.ug"
		cname = "mail@[mdomain]"
	if (tmp_comp_vars["mail_snd"]=="Sender")
		tmp_comp_vars["mail_snd"] = cname
	mainbody = "<b>Logged in as <i>[monkeysoftmail_text_html(cname)]</i></b><br>"
	if (href_list["mail"])
		if (href_list["mail"]=="99999")
			if (map)
				var/list/email_list = map.emails[cname]
				if (islist(email_list) && email_list.len>=1)
					for(var/i = email_list.len, i > 0, i--)
						if (istype(email_list[i], /datum/email))
							var/datum/email/em = email_list[i]
							if (em.read)
								mainbody += "<a href='?src=\ref[src];mail=c[i]'>[monkeysoftmail_text_html(em.date)] ([monkeysoftmail_text_html(em.sender)]): [monkeysoftmail_text_html(em.subject)]</a><br>"
							else
								mainbody += "<b><i>(NEW)</i> <a href='?src=\ref[src];mail=c[i]'>[monkeysoftmail_text_html(em.date)] ([monkeysoftmail_text_html(em.sender)]): [monkeysoftmail_text_html(em.subject)]</b></a><br>"

		else
			var/raw_code = findtext(href_list["mail"], "c") == 1 ? copytext(href_list["mail"], 2) : href_list["mail"]
			var/datum/email/chosen = valid_email(cname, raw_code)
			if (chosen)
				var/tcode = text2num(raw_code)
				chosen.read = TRUE
				mainbody += "---<br>From: <i>[monkeysoftmail_text_html(chosen.sender)]</i><br>To: <i>[monkeysoftmail_text_html(chosen.receiver)]</i><br><i>Received at [monkeysoftmail_text_html(chosen.date)]</i><br>---<br><b>[monkeysoftmail_text_html(chosen.subject)]</b><br>[monkeysoftmail_body_html(chosen.message)]<br>"
				mainbody += "<a href='?src=\ref[src];replymail=[tcode]'>Reply</a><br>"
			else
				mainbody += "<b>That message is no longer available.</b><br>"

	if (href_list["sendmail"])
		switch(href_list["sendmail"])
			if ("2")
				var/prompt_result = WWinput(user, "Who to send the e-mail to?","e-mail",cname,list("mail@rednikov.ug","mail@kogama.ug","mail@goldstein.ug","mail@blu.ug","mail@police.gov"))
				if (!program_actor_ready(user, session_generation))
					return
				tmp_comp_vars["mail_rec"] = prompt_result
			if ("3")
				var/prompt_result = player_input(user, "What is the subject?", "e-mail", tmp_comp_vars["mail_subj"], "text", null, FALSE)
				if (!program_actor_ready(user, session_generation))
					return
				tmp_comp_vars["mail_subj"] = prompt_result
			if ("4")
				var/prompt_result = player_input(user, "What is the message?", "e-mail", tmp_comp_vars["mail_msg"], "message", null, FALSE)
				if (!program_actor_ready(user, session_generation))
					return
				tmp_comp_vars["mail_msg"] = prompt_result
			if ("5")
				var/prompt_result = WWinput(user, "Send from which e-mail account?","e-mail",tmp_comp_vars["mail_snd"],list(cname))
				if (!program_actor_ready(user, session_generation))
					return
				tmp_comp_vars["mail_snd"] = prompt_result

//		mainbody += "From: <a href='?src=\ref[src];sendmail=5'>[tmp_comp_vars["mail_snd"]]</a><br>To: <a href='?src=\ref[src];sendmail=2'>[tmp_comp_vars["mail_rec"]]</a><br>"
		mainbody += "From: [monkeysoftmail_text_html(tmp_comp_vars["mail_snd"])]<br>To: <a href='?src=\ref[src];sendmail=2'>[monkeysoftmail_text_html(tmp_comp_vars["mail_rec"])]</a><br>"
		mainbody += "Subject: <a href='?src=\ref[src];sendmail=3'>[monkeysoftmail_text_html(tmp_comp_vars["mail_subj"])]</a><br><br>"
		mainbody += "Message: <a href='?src=\ref[src];sendmail=4'>[monkeysoftmail_body_html(tmp_comp_vars["mail_msg"])]</a><br>"
		mainbody += "<a href='?src=\ref[src];mail_send=1'>Send</a><br>"
	if (href_list["mail_send"])
		if (!map || !istext(tmp_comp_vars["mail_rec"]) || !length(tmp_comp_vars["mail_rec"]) || tmp_comp_vars["mail_rec"] == "Recipient")
			return
		var/datum/email/eml = new/datum/email
		eml.subject = tmp_comp_vars["mail_subj"]
		eml.sender = tmp_comp_vars["mail_snd"]
		eml.receiver = tmp_comp_vars["mail_rec"]
		eml.message = tmp_comp_vars["mail_msg"]
		eml.date = roundduration2text()
		map.emails[eml.receiver] += list(eml)
		reset_tmp_vars()
		WWalert(user,"Mail sent successfully!","E-mail Sent")
	if (href_list["replymail"])
		var/datum/email/chosen = valid_email(cname, href_list["replymail"])
		if (chosen)
			tmp_comp_vars["mail_subj"] = "RE:[chosen.subject]"
			tmp_comp_vars["mail_snd"] = chosen.receiver
			tmp_comp_vars["mail_rec"] = chosen.sender
			tmp_comp_vars["mail_msg"] = "___________________\n[chosen.message]"
			mainbody += "From: [monkeysoftmail_text_html(chosen.receiver)]<br>To: [monkeysoftmail_text_html(chosen.sender)]<br>"
			mainbody += "Subject: RE:[monkeysoftmail_text_html(chosen.subject)]<br><br>"
			mainbody += "Message: <a href='?src=\ref[src];sendmail=4'>[monkeysoftmail_body_html(tmp_comp_vars["mail_msg"])]</a><br>"
			mainbody += "<a href='?src=\ref[src];mail_send=1'>Send</a><br>"
		else
			mainbody += "<b>That message is no longer available.</b><br>"

	sleep(0.5)
	do_html(user)

/////////////////////////////////////////////////
/////////////////////DEEPNET MARKETPLACE/////////
/datum/program/deepnet
	name = "D.E.E.P.N.E.T."
	description = "The not-so-legal marketplace for all your dodgy needs."
	compatible_os = list("unga OS 94","unga OS")

/datum/program/deepnet/do_html(mob/living/human/user)
	if (mainmenu == "---")
		mainmenu = "<h2>D.E.E.P.N.E.T.</h2><br>"
		mainmenu += "<b>All deliveries in a maximum of 2 minutes!</i></b><br>"
		mainmenu += "<a href='?src=\ref[src];deepnet=2'>Buy</a>&nbsp;<a href='?src=\ref[src];deepnet=3'>Sell</a>&nbsp;<a href='?src=\ref[src];deepnet=4'>Account</a><br>"
	..()

// Seller-side actions must resolve the live order against the requesting
// character's account, not against the buttons shown by an earlier render.
/// Returns the marketplace order id for actor when they are the active seller, or null.
/datum/program/deepnet/proc/active_seller_order(id, mob/living/human/actor)
	if (!map || !istext(id) || !istype(actor) || QDELETED(actor) || actor != usr || actor != user || !origin || QDELETED(origin) || actor != origin.user || actor.stat || actor.lying || !actor.can_use_hands() || actor.z != origin.z || !within_reach(actor, origin))
		return null
	var/account = deepnet_account(actor)
	var/list/order = map.globalmarketplace[id]
	if (!islist(order) || order.len < 7 || order[1] != account || order[5] != "deepnet" || order[6] != id || order[7] != 1)
		return null
	var/obj/item/I = order[2]
	return istype(I) && !QDELETED(I) ? order : null

/// Returns the marketplace account name for actor.
/datum/program/deepnet/proc/deepnet_account(mob/living/human/actor)
	return actor.original_job_title == "Legitimate Business" ? actor.real_name : actor.civilization

/datum/program/deepnet/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	var/u_account = deepnet_account(user)
	if (href_list["deepnet"])
		if (findtext(href_list["deepnet"], "b") == 1)
			if (!map)
				return
			var/tcode = copytext(href_list["deepnet"], 2)
			var/list/order = map.globalmarketplace[tcode]
			if (!islist(order) || order.len < 7 || order[5] != "deepnet" || order[6] != tcode || order[7] != 1 || !isnum(order[4]) || order[4] <= 0)
				mainbody += "<b>That listing is no longer available.</b>"
				sleep(0.5)
				do_html(user)
				return
			var/obj/item/BO = order[2]
			if (!istype(BO) || QDELETED(BO))
				mainbody += "<b>That listing is no longer available.</b>"
				sleep(0.5)
				do_html(user)
				return
			var/turf/site = get_turf(origin)
			if (!site)
				return
			var/cost = order[4]
			if (!istype(user.l_hand, /obj/item/stack/money) && !istype(user.r_hand, /obj/item/stack/money))
				mainbody += "<b>You need to have money in one of your hands!</b>"
				sleep(0.5)
				do_html(user)
				return
			else
				var/obj/item/stack/money/mstack = null
				if (istype(user.l_hand, /obj/item/stack/money))
					mstack = user.l_hand
				else
					mstack = user.r_hand
				if (!is_counterfeit_money(mstack) && mstack.value > 0 && mstack.value * mstack.amount >= cost && mstack.use(ceil(cost / mstack.value)))
					order[7] = 0
					map.globalmarketplace -= tcode
					BO.forceMove(site)
					mainbody += "You fulfill the order."
					var/seller = order[1]
					map.marketplaceaccounts[seller] += cost
					sleep(0.5)
					do_html(user)
					return
				else
					mainbody += "<b>Not enough money!</b>"
					sleep(0.5)
					do_html(user)
					return

		if (findtext(href_list["deepnet"],"ch") == 1)
			var/tcode = copytext(href_list["deepnet"], 3)
			var/mob/living/human/actor = usr
			var/obj/map_metadata/order_map = map
			var/obj/structure/computer/order_computer = origin
			var/list/order = active_seller_order(tcode, actor)
			if (!order)
				return
			var/cost = order[4]
			var/newprice = player_input(actor, "What shall the new price be, in dollars?", "DEEPNET", cost/4, "num", null, TRUE)
			if (!program_actor_ready(user, session_generation) || !isnum(newprice) || newprice <= 0 || map != order_map || origin != order_computer || active_seller_order(tcode, actor) != order)
				return
			order[4] = newprice*4
			mainbody += "You update the listing's price."
			sleep(0.5)
			do_html(actor)
			return
		if (findtext(href_list["deepnet"],"cn") == 1)
			var/tcode = copytext(href_list["deepnet"], 3)
			var/mob/living/human/actor = usr
			var/list/order = active_seller_order(tcode, actor)
			if (!order)
				return
			var/turf/site = get_turf(origin)
			if (!site)
				return
			var/obj/item/BO = order[2]
			order[7] = 0
			map.globalmarketplace -= tcode
			BO.forceMove(site)
			mainbody += "You cancel your sell order and get your items back."
			sleep(0.5)
			do_html(actor)
			return
		switch(href_list["deepnet"])
			if ("2") //buy
				var/list/currlist = list()
				for (var/i in map.globalmarketplace)
					if (map.globalmarketplace[i][7]==1 && map.globalmarketplace[i][5]=="deepnet")
						currlist += list(list(map.globalmarketplace[i][6],"[istype(map.globalmarketplace[i][2],/obj/item/stack) ? "[map.globalmarketplace[i][3]] of " : ""] <b>[map.globalmarketplace[i][2]]</b>, for [map.globalmarketplace[i][4]/4] dollars (<i>by [map.globalmarketplace[i][1]]</i>)"))
				if (isemptylist(currlist))
					mainbody += "<b>There are no orders on the DEEPNET!</b>"
				for (var/list/k in currlist)
					mainbody += "<a href='?src=\ref[src];deepnet=b[k[1]]'>[k[2]]</a><br>"
			if ("3","6","7","8") //sell
				mainbody += "<a href='?src=\ref[src];deepnet=6'>Add New</a>&nbsp;<a href='?src=\ref[src];deepnet=7'>Change</a>&nbsp;<a href='?src=\ref[src];deepnet=8'>Cancel</a><br><br>"
				if (href_list["deepnet"] == "6") //add
					var/obj/item/M = user.get_active_hand()
					if (M && istype(M))
						if (istype(M, /obj/item/stack))
							var/obj/item/stack/ST = M
							if (ST.amount <= 0)
								return
							else
								var/price = player_input(user, "What price do you want to place the [ST.amount] [ST] for sale in the DEEPNET? (in dollars) 0 to cancel.", null, null, "num", null, TRUE)
								if (!program_actor_ready(user, session_generation) || !isnum(price) || QDELETED(ST) || user.get_active_hand() != ST)
									return
								if (price <= 0)
									return
								else
									//owner, object, amount, price, sale/buy, fulfilled
									var/idx = rand(1,999999)
									map.globalmarketplace += list("[idx]" = list(u_account,ST,ST.amount,price*4,"deepnet","[idx]",1))
									user.drop_from_inventory(ST)
									ST.forceMove(locate(0,0,0))
									mainbody += "You place \the [ST] for sale in the <b>DEEPNET</b>."
									sleep(0.5)
									do_html(user)
									return
						else
							var/price = player_input(user, "What price do you want to place the [M] for sale in the DEEPNET? (in dollars).", null, null, "num", null, TRUE)
							if (!program_actor_ready(user, session_generation) || !isnum(price) || QDELETED(M) || user.get_active_hand() != M)
								return
							if (price <= 0)
								return
							else
								//owner, object, amount, price, sale/buy, id number, fulfilled
								var/idx = rand(1,999999)
								map.globalmarketplace += list("[idx]" = list(u_account,M,1,price*4,"deepnet","[idx]",1))
								user.drop_from_inventory(M)
								M.forceMove(locate(0,0,0))
								mainbody += "You place \the [M] for sale in the <b>DEEPNET</b>."
								sleep(0.5)
								do_html(user)
								return
					else
						WWalert(user,"Failed to create the order! You need to have the item in your active hand.","DEEPNET")
				if (href_list["deepnet"] == "7") //change
					var/list/currlist = list()
					for (var/i in map.globalmarketplace)
						if (active_seller_order(i, user))
							currlist += list(list(map.globalmarketplace[i][6],"[istype(map.globalmarketplace[i][2],/obj/item/stack) ? "[map.globalmarketplace[i][3]] of " : ""] <b>[map.globalmarketplace[i][2]]</b>, for [map.globalmarketplace[i][4]/4] dollars (<i>by [map.globalmarketplace[i][1]]</i>)"))
					if (isemptylist(currlist))
						mainbody += "You have no orders on the market!"
						sleep(0.5)
						do_html(user)
						return
					for (var/list/k in currlist)
						mainbody += "<a href='?src=\ref[src];deepnet=ch[k[1]]'>[k[2]]</a><br>"
				if (href_list["deepnet"] == "8") //cancel
					var/list/currlist = list()
					for (var/i in map.globalmarketplace)
						if (active_seller_order(i, user))
							currlist += list(list(map.globalmarketplace[i][6],"[istype(map.globalmarketplace[i][2],/obj/item/stack) ? "[map.globalmarketplace[i][3]] of " : ""] <b>[map.globalmarketplace[i][2]]</b>, for [map.globalmarketplace[i][4]/4] dollars (<i>by [map.globalmarketplace[i][1]]</i>)"))
					if (isemptylist(currlist))
						mainbody += "You have no orders on the market!"
						sleep(0.5)
						do_html(user)
						return
					for (var/list/k in currlist)
						mainbody += "<a href='?src=\ref[src];deepnet=cn[k[1]]'>[k[2]]</a><br>"

			if ("4") //account
				mainbody += "<big>Account: <b>[u_account]</b></big><br><br>"
				var/accmoney = map.marketplaceaccounts[u_account]
				if (map.marketplaceaccounts[u_account])
					if (accmoney <= 0)
						mainbody += "<b>Your account is empty!</b>"
						map.marketplaceaccounts[u_account] = 0
					else
						mainbody += "You have [accmoney/4] dollars in your account.<br>"
						mainbody += "<a href='?src=\ref[src];deepnet=5'>Withdraw</a>"
				else
					mainbody += "<b>Your account is empty!</b>"
			if ("5") //withdraw
				var/accmoney = map.marketplaceaccounts[u_account]
				if (accmoney > 0)
					aotd_pay_dollars(get_turf(origin), accmoney / 4)
					accmoney = 0
					map.marketplaceaccounts[u_account] = 0
					do_html(user)
	sleep(0.5)
	do_html(user)

///////////////////////////////////////////////////
/////////////////////CARTRADER MARKETPLACE/////////

/datum/program/cartrader
	name = "CARTRADER Platform"
	description = "The number 1 online car dealership."
	compatible_os = list("unga OS 94","unga OS")

/// Returns the catalog mapping Cartrader listing names to their dollar prices.
/datum/program/cartrader/proc/car_prices()
	return list(
		"Yamasaki M125 motorcycle (160)" = 160,
		"ASNO Piccolino (400)" = 400,
		"ASNO Quattroporte (500)" = 500,
		"Yamasaki Kazoku (600)" = 600,
		"SMC Wyoming (700)" = 700,
		"SMC Falcon (750)" = 750,
		"Ubermacht Erstenklasse (800)" = 800,
		"Yamasaki Shinobu 5000 (1200)" = 1200,
	)

/datum/program/cartrader/do_html(mob/living/human/user)
	var/list/choice = car_prices()
	mainmenu = "<h2>CARTRADER NETWORK</h2><br>"
	if(mainbody == "---")
		mainbody = ""
		for (var/i in choice)
			mainbody += "<a href='?src=\ref[src];cartrader=[i]'>[i]</a><br>"
	..()

/datum/program/cartrader/program_action(list/href_list, mob/living/human/user, session_generation)
	if (href_list["carlist"])
		var/list/choice = car_prices()
		mainbody = ""
		for (var/i in choice)
			mainbody += "<a href='?src=\ref[src];cartrader=[i]'>[i]</a><br>"
		sleep(0.5)
		do_html(user)
	if (href_list["cartrader"])
		var/selection = href_list["cartrader"]
		var/list/catalog = car_prices()
		if (!(selection in catalog))
			return
		var/c_cost = catalog[selection]
		var/cost_value = c_cost * 4
		var/found = FALSE
		for(var/turf/T in get_area_turfs(/area/caribbean/supply))
			for (var/obj/structure/ST in storey_contents_at(T, 0))
				found = TRUE
				break
			for (var/mob/living/human/HT in storey_contents_at(T, 0))
				found = TRUE
				break
		if (found)
			mainbody = "<h2>CARTRADER NETWORK</h2><br><font color='yellow'>Clear the arrival area first.</font><br><a href='?src=\ref[src];carlist=1'>Return to List</a><br>"
			sleep(0.5)
			do_html(user)
			return

		var/obj/effects/premadevehicles/PV
		var/chosencolor = WWinput(user,"Which color do you want?","Car Purchase","Black",list("Black","Red","Blue","Green","Yellow","Dark Grey","Light Grey","White"))
		if (!program_actor_ready(user, session_generation) || !chosencolor)
			return
		var/basecolor = chosencolor
		switch(chosencolor)
			if ("Black")
				chosencolor = "#181717"
			if ("Light Grey")
				chosencolor = "#919191"
			if ("Dark Grey")
				chosencolor = "#616161"
			if ("White")
				chosencolor = "#FFFFFF"
			if ("Green")
				chosencolor = "#007F00"
			if ("Red")
				chosencolor = "#7F0000"
			if ("Yellow")
				chosencolor = "#b8b537"
			if ("Blue")
				chosencolor = "#00007F"
		for(var/turf/T in get_area_turfs(/area/caribbean/supply))
			if (found)
				break
			for (var/obj/structure/ST in storey_contents_at(T, 0))
				found = TRUE
				break
			for (var/mob/living/human/HT in storey_contents_at(T, 0))
				found = TRUE
				break
		if (found)
			mainbody = "<h2>CARTRADER NETWORK</h2><br><font color='yellow'>Clear the arrival area first.</font><br><a href='?src=\ref[src];carlist=1'>Return to List</a><br>"
			sleep(0.5)
			do_html(user)
			return
		if (istype(user.get_active_hand(),/obj/item/stack/money) || istype(user.get_inactive_hand(),/obj/item/stack/money))
			var/obj/item/stack/money/D
			if (istype(user.get_active_hand(),/obj/item/stack/money))
				D = user.get_active_hand()
			else if (istype(user.get_inactive_hand(),/obj/item/stack/money))
				D = user.get_inactive_hand()
			else
				mainbody = "<h2>CARTRADER NETWORK</h2><br><font color='yellow'>Not enough money!</font><br><a href='?src=\ref[src];carlist=1'>Return to List</a><br>"
				sleep(0.5)
				do_html(user)
				return
			if (!D || QDELETED(D) || is_counterfeit_money(D) || D.value <= 0 || D.amount * D.value < cost_value || !D.use(ceil(cost_value / D.value)))
				mainbody = "<h2>CARTRADER NETWORK</h2><br><font color='yellow'>Not enough money!</font><br><a href='?src=\ref[src];carlist=1'>Return to List</a><br>"
				sleep(0.5)
				do_html(user)
				return
		else
			mainbody = "<h2>CARTRADER NETWORK</h2><br><font color='yellow'>Not enough money!</font><br><a href='?src=\ref[src];carlist=1'>Return to List</a><br>"
			sleep(0.5)
			do_html(user)
			return

		if (href_list["cartrader"] == "Yamasaki M125 motorcycle (160)")
			var/obj/structure/vehicle/motorcycle/m125/full/N = new /obj/structure/vehicle/motorcycle/m125/full(locate(origin.x+4,origin.y-1,origin.z))
			N.do_color(basecolor)
			new /obj/item/clothing/head/helmet/motorcycle(locate(origin.x+4,origin.y-1,origin.z))
		else if (href_list["cartrader"] == "ASNO Quattroporte (500)")
			PV = new /obj/effects/premadevehicles/asno/quattroporte(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "ASNO Quattroporte", basecolor))

		else if (href_list["cartrader"] == "ASNO Piccolino (400)")
			PV = new /obj/effects/premadevehicles/asno/piccolino(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "ASNO Piccolino", basecolor))

		else if (href_list["cartrader"] == "Ubermacht Erstenklasse (800)")
			PV = new /obj/effects/premadevehicles/ubermacht/erstenklasse(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "Ubermacht Erstenklasse", basecolor))

		else if (href_list["cartrader"] == "SMC Falcon (750)")
			PV = new /obj/effects/premadevehicles/smc/falcon(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "SMC Falcon", basecolor))

		else if (href_list["cartrader"] == "Yamasaki Kazoku (600)")
			PV = new /obj/effects/premadevehicles/yamasaki/kazoku(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "Yamasaki Kazoku", basecolor))

		else if (href_list["cartrader"] == "Yamasaki Shinobu 5000 (1200)")
			PV = new /obj/effects/premadevehicles/yamasaki/shinobu(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "Yamasaki Shinobu 5000", basecolor))
		else if  (href_list["cartrader"] == "SMC Wyoming (700)")
			PV = new /obj/effects/premadevehicles/smc/wyoming(locate(origin.x+3,origin.y-3,origin.z))
			spawn(5)
				map.vehicle_registrations += list(list("[PV.reg_number]",user.civilization, "SMC Wyoming", basecolor))
		if (PV)
			PV.custom_color = chosencolor
			PV.doorcode = rand(1000,9999)
			PV.new_number()
			var/obj/item/weapon/key/civ/C = new /obj/item/weapon/key/civ(origin.loc)
			C.name = "[PV.reg_number] key"
			C.icon_state = "modern"
			C.code = PV.doorcode
			var/obj/item/weapon/key/civ/C2 = new /obj/item/weapon/key/civ(origin.loc)
			C2.name = "[PV.reg_number] key"
			C2.icon_state = "modern"
			C2.code = PV.doorcode

////////////////////////////POLICE STUFF//////////////////////////////////////
//////////////////////////////////////////////////////////////////////////////
/datum/program/squadtracker
	name = "Squad-Trak"
	description = "Tracks the location of your squad."
	compatible_os = list("unga OS 94","unga OS 94 Law Enforcement Edition")

/datum/program/squadtracker/do_html(mob/living/human/user)
	mainmenu = "<h2>SQUAD STATUS</h2><br>"
	if (origin.operatingsystem == "unga OS 94 Law Enforcement Edition" && user.civilization != "Sheriff Office" && user.civilization != "Paramedics" && user.civilization != "Government")
		mainbody = "<font color ='red'><b>ACCESS DENIED</b></font>"
	else
		mainbody = ""
		for(var/mob/living/human/H in player_list)
			if (H.civilization == user.civilization)
				var/tst = ""
				if (H.stat == UNCONSCIOUS)
					tst = "(Unresponsive)"
				else if (H.stat == DEAD)
					tst = "(Dead)"
				mainbody += "<b>[H.name]</b> at <b>[H.get_coded_loc()]</b> ([H.x],[H.y]) <b><i>[tst]</i></b><br>"
	..()

/datum/program/licenseplates
	name = "License Plate Registry"
	description = "Connects to the main Department of Transportation server to check on the updated status of a license plate."
	compatible_os = list("unga OS 94 Law Enforcement Edition")

/datum/program/licenseplates/do_html(mob/living/human/user)
	mainmenu = "<h2>LICENSE PLATE DATABASE</h2><br>"
	if (user.civilization != "Sheriff Office" && user.civilization != "Government")
		mainbody = "<font color ='red'><b>ACCESS DENIED</b></font>"
	else
		mainbody = ""
		for(var/list/L in map.vehicle_registrations)
			mainbody += "<b>[L[1]]</b> - <b>[L[4]] [L[3]]</b> - registered to <b>[L[2]]</b><br>"
	..()

/datum/program/bail
	name = "Bails"
	description = "Pay a bail for someone in jail here."
	compatible_os = list("unga OS 94 Law Enforcement Edition")

/datum/program/bail/do_html(mob/living/human/user)
	mainmenu = "<h2>BAIL PAYMENT INTERFACE</h2><br>"
	mainmenu += "<a href='?src=\ref[src];bail=1'>Pay Bail</a>"
	..()

/datum/program/bail/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	for(var/mob/living/human/H in world) // DEBUG: Change to player_list
		var/area/A = get_area(H)
		if (istype(A, /area/caribbean/prison/jail))
			if (H.civilization != "Sheriff Office" && H.civilization != "Government")
				if (H.bail_price > 0)
					mainbody += "<b>[H.real_name] - [H.bail_price] dollars</b>"
	if (href_list["bail"])
		if (href_list["bail"] == "1")
			var/list/available_prisoners = list("Cancel")
			for(var/mob/living/human/H in world) // DEBUG: Change to player_list
				var/area/A = get_area(H)
				if (istype(A, /area/caribbean/prison/jail))
					if (H.civilization != "Sheriff Office" && H.civilization != "Government")
						if (H.bail_price > 0)
							available_prisoners += H
			var/choice = WWinput(usr, "Who do you wish to pay the bail for?","Choose a bail","Cancel",available_prisoners)
			if (!program_actor_ready(user, session_generation) || choice == "Cancel" || !choice)
				return
			else
				var/mob/living/human/U
				U = choice
				if (istype(user.get_active_hand(),/obj/item/stack/money) || istype(user.get_inactive_hand(),/obj/item/stack/money))
					var/obj/item/stack/money/M
					if (istype(user.get_active_hand(),/obj/item/stack/money))
						M = user.get_active_hand()
					else if (istype(user.get_inactive_hand(),/obj/item/stack/money))
						M = user.get_inactive_hand()
					// The prisoner menu sleeps: a repeat answer must not pay or score
					// a bail that has already been paid.
					if (QDELETED(U) || U.bail_price <= 0)
						return
					if (M && !QDELETED(M) && M.value*M.amount >= U.bail_price*4 && M.use(U.bail_price/5))
						U.forceMove(locate(105,104,1))
						U.bail_price = 0
						mainbody = ""
						mainbody += "<font color='green'>[U.real_name] has been <b>released</b> on bail.</span>"
						available_prisoners -= U
						map.scores["Sheriff Office"] += 200
						sleep(0.5)
						do_html(user)
						return
					else
						mainbody = ""
						mainbody += "<font color='red'>Not enough money! You need to have [U.bail_price] dollars in your hands to pay for the bail.</font>"
						sleep(0.5)
						do_html(user)
						return
				else
					mainbody += "<font color='red'>You need to have [U.bail_price] dollars in your hands to pay for the bail.</span>"
					sleep(0.5)
					do_html(user)
					return
	sleep(0.5)
	do_html(user)

/datum/program/swiftfix
	name = "SwiftFix"
	description = "Office repairs right at your door, instantly."
	compatible_os = list("unga OS 94")

/datum/program/swiftfix/do_html(mob/living/human/user)
	mainmenu = "<h2>S W I F T   F I X</h2><br>"
	mainmenu += "<a href='?src=\ref[src];fix=1'>Restore doors</a>"
	..()

/datum/program/swiftfix/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	if (href_list["fix"])
		if (href_list["fix"] == "1")
			if (user.civilization == "Goldstein Solutions" || user.civilization == "Kogama Kraftsmen" || user.civilization ==  "Rednikov Industries" || user.civilization ==  "Giovanni Blu Stocks")
				if (istype(user.get_active_hand(),/obj/item/stack/money) || istype(user.get_inactive_hand(),/obj/item/stack/money))
					var/obj/item/stack/money/M
					if (istype(user.get_active_hand(),/obj/item/stack/money))
						M = user.get_active_hand()
					else if (istype(user.get_inactive_hand(),/obj/item/stack/money))
						M = user.get_inactive_hand()
					if (M && M.value*M.amount >= 100*4)
						var/repair_group = user.civilization
						if(WWinput(user, "This will attempt to repair any missing doors for 100 dollars. Are you sure?", "Door Repair", "Yes", list("Yes", "No")) == "No")
							return
						else if (!program_actor_ready(user, session_generation) || user.civilization != repair_group || QDELETED(M) || !user.item_is_in_hands(M) || M.value*M.amount < 100*4 || !M.use(100/5)) // re-check after the prompt sleeps
							return
						else
							switch(user.civilization)
								if ("Goldstein Solutions")
									for (var/obj/effect/spawner/objspawner/door/yellow/YD in world)
										YD.activated = TRUE
										spawn(100)
										YD.activated = FALSE
								if ("Kogama Kraftsmen")
									for (var/obj/effect/spawner/objspawner/door/green/GD in world)
										GD.activated = TRUE
										spawn(100)
										GD.activated = FALSE
								if ("Rednikov Industries")
									for (var/obj/effect/spawner/objspawner/door/red/RD in world)
										RD.activated = TRUE
										spawn(100)
										RD.activated = FALSE
								if ("Giovanni Blu Stocks")
									for (var/obj/effect/spawner/objspawner/door/blue/BD in world)
										BD.activated = TRUE
										spawn(100)
										BD.activated = FALSE
							mainbody += "<font color='green'><b>Your HQ doors have been repaired</b>.</span>"
							sleep(0.5)
							do_html(user)
							return
					else
						mainbody += "<font color='red'>Not enough money! You need to have 100 dollars in your hands to pay for the repairs.</font>"
						sleep(0.5)
						do_html(user)
						return
				else
					mainbody += "<font color='red'>You need to have 100 dollars in your hands to pay for the repairs.</span>"
					sleep(0.5)
					do_html(user)
					return
			else
				mainbody += "<font color='orange'>This service is for companies only.</span>"
				sleep(0.5)
				do_html(user)
				return
	sleep(0.5)
	do_html(user)

/datum/program/permits
	name = "Gun Permit Registry"
	description = "Connects to the main Department of Justice server for automated gun permit requests."
	compatible_os = list("unga OS 94 Law Enforcement Edition")

/datum/program/permits/do_html(mob/living/human/user)
	mainmenu = "<h2>GUN PERMITS</h2><br>"
	mainmenu += "<a href='?src=\ref[src];permits=1'>Request Permit</a>"
	if (user.civilization == "Sheriff Office" || user.civilization == "Paramedics" || user.civilization == "Government")
		mainbody = "<font color='yellow'>This service is intended for civilians.</font>"
	..()

/datum/program/permits/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	if (href_list["permits"])
		if (user.civilization == "Sheriff Office" || user.civilization == "Paramedics" || user.civilization == "Government")
			mainbody = "<font color='yellow'>This service is intended for civilians.</font>"
			sleep(0.5)
			do_html(user)
			return
		else if (user.gun_permit)
			mainbody += "<font color='green'>You are already licenced.</font>"
			sleep(0.5)
			do_html(user)
			return
		else if (user.civilization in map.warrants)
			mainbody += "<font color='red'>All the members of your company have had their gun permits revoked, and the issue of new ones has been suspended due to the murder of a law enforcement officer.</font>"
			sleep(0.5)
			do_html(user)
			return
		else if (user.real_name in map.warrants)
			mainbody += "<font color='red'>You have, or had, a warrant in your name, so your request was <b>denied</b>.</font>"
			sleep(0.5)
			do_html(user)
			return
		else
			if (istype(user.get_active_hand(),/obj/item/stack/money) || istype(user.get_inactive_hand(),/obj/item/stack/money))
				var/obj/item/stack/money/M
				if (istype(user.get_active_hand(),/obj/item/stack/money))
					M = user.get_active_hand()
				else if (istype(user.get_inactive_hand(),/obj/item/stack/money))
					M = user.get_inactive_hand()
				if (M && M.value*M.amount >= 100*4)
					M.amount-=100/5
					if (M.amount <= 0)
						qdel(M)
				else
					mainbody += "<font color='red'>Not enough money! You need to have 100 dollars in your hands to pay for the permit.</font>"
					sleep(0.5)
					do_html(user)
					return
				user.gun_permit = TRUE
				mainbody += "<font color='green'>Your licence was <b>approved</b>.</span>"
				map.scores["Sheriff Office"] += 100
			else
				mainbody += "<font color='red'>You need to have 100 dollars in your hands to pay for the permit.</span>"
				sleep(0.5)
				do_html(user)
				return
	sleep(0.5)
	do_html(user)

/datum/program/warrants
	name = "Warrant Terminal"
	description = "Connects to the main Department of Justice server for up-to-date information on pending warrants."
	compatible_os = list("unga OS 94 Law Enforcement Edition")

/datum/program/warrants/do_html(mob/living/human/user)
	if (mainmenu == "---")
		mainmenu = "<h2>WARRANT TERMINAL</h2><br>"
		mainmenu += "<a href='?src=\ref[src];warrants=2'>List Warrants</a>&nbsp;<a href='?src=\ref[src];warrants=3'>Register Suspect</a>&nbsp;<a href='?src=\ref[src];warrants=4'>Issue a Warrant</a>"
	..()
/datum/program/warrants/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	if (href_list["warrants"])
		if (href_list["warrants"] == "2")
			for(var/obj/item/weapon/paper/police/warrant/SW in map.pending_warrants)
				mainbody += "[SW.arn]: [SW.tgt], working for [SW.tgtcmp] <a href='?src=\ref[src];warrants=w[SW.arn]'>(print)</a><br>"

		if (findtext(href_list["warrants"],"w"))
			if (user.civilization != "Sheriff Office" && user.civilization != "Government")
				mainbody += "<font color ='red'><b>ACCESS DENIED</b></font>"
				sleep(0.5)
				do_html(user)
				return
			else
				var/tcode = replacetext(href_list["warrants"],"w","")
				for(var/obj/item/weapon/paper/police/warrant/SW in map.pending_warrants)
					if (SW.arn == text2num(tcode))
						var/obj/item/weapon/paper/police/warrant/NW = new/obj/item/weapon/paper/police/warrant(origin.loc)
						SET_LAZY_ON(NW, tgt_mob, SW.tgt_mob)
						NW.tgt = SW.tgt
						NW.tgtcmp = SW.tgtcmp
						NW.reason = SW.reason
						NW.arn = SW.arn
						playsound(origin.loc, 'sound/machines/printer.ogg', 100, TRUE)
						mainbody += "Successfully printed warrant number [tcode]."
						sleep(0.5)
						do_html(user)
						return
		if (href_list["warrants"] == "3")
			if (user.civilization != "Sheriff Office" && user.civilization != "Paramedics" && user.civilization != "Government")
				var/done = FALSE
				var/found = FALSE
				for (var/mob/living/human/S in warrant_suspects_near(user))
					if (S.civilization != user.civilization && S.handcuffed && S != user)
						found = TRUE
						for(var/obj/item/weapon/paper/police/warrant/SW in map.pending_warrants)
							if (SW.tgt_mob == S)
								map.scores["Sheriff Office"] += 100
								var/obj/item/stack/money/dollar/DLR = new/obj/item/stack/money/dollar(origin.loc)
								DLR.amount = 20
								DLR.update_icon()
								done = TRUE
								mainbody += "<font color='green'>Processed warrant no. <b>[SW.arn]</b> for <b>[SW.tgt]</b>, as a citizens arrest. Thank you for your service.</font>"
								map.pending_warrants -= SW
								SW.forceMove(null)
								qdel(SW)
								for(var/mob/living/human/HP in player_list)
									if (HP.civilization == "Sheriff Office")
										to_chat(HP, "<big><font color='yellow'>A suspect with a pending warrant has been dropped off at the station by a citizens arrest.</font></big>")
					if (!done && found)
						mainbody += "<font color='yellow'>There are no outstanding warrants for any of the suspects.</font>"
					else if (!done && !found)
						mainbody += "<font color='yellow'>There are no suspects present.</font>"
					else
						mainbody += "<font color='yellow'>There are no outstanding warrants for any of the suspects.</font>"
					sleep(0.5)
					do_html(user)
					return
			else
				var/done = FALSE
				var/found = FALSE
				for (var/mob/living/human/S in warrant_suspects_near(user))
					found = TRUE
					for(var/obj/item/weapon/paper/police/warrant/SW in map.pending_warrants)
						if (SW.tgt_mob == S)
							map.scores["Sheriff Office"] += 300
							done = TRUE
							mainbody += "<font color='green'>Processed warrant no. <b>[SW.arn]</b> for <b>[SW.tgt]</b>.</font>"
							map.pending_warrants -= SW
							SW.forceMove(null)
							qdel(SW)
				if (!done && found)
					mainbody += "<font color='yellow'>There are no outstanding warrants for any of the suspects.</font>"
				else if (!done && !found)
					mainbody += "<font color='yellow'>There are no suspects present.</font>"
				else
					mainbody += "<font color='yellow'>There are no outstanding warrants for any of the suspects.</font>"
		if (href_list["warrants"] == "4")
			if (user.original_job_title != "County Judge" || user.civilization != "Government")
				mainbody += "<font color ='red'><b>ACCESS DENIED - ONLY Government officials may use this feature.</b></font>"
				sleep(0.5)
				do_html(user)
				return
			else
				var/list/civilians = list("Cancel")
				var/list/crimelist = list("Cancel","Assault","Murder","Manslaugther","Kidnapping","Hostage taking","Terrorism","Arson","Fleeing & Eluding","Jailbreak","Private Property Damage","Public Property Damage","Vandalism","General Traffic Violation","Threat of Death or Bodily Harm","Trespassing","Grand Theft Auto","Possession of illegal disks","Possession of narcotics","Possession of illegal firearms","Distribution of illegal disks","Distribution of narcotics","Distribution of illegal firearms","Obstruction of Justice","Theft","Contempt of Court","Tax evasion","Medical malpractice","Neglect of duties","Police misconduct")
				for (var/mob/living/human/M in world)
					if(M.stat != DEAD)
						civilians += M
				var/choice = WWinput(usr, "Who to issue a warrant for?","Assign a person","Cancel",civilians)
				if (!program_actor_ready(user, session_generation) || user.original_job_title != "County Judge" || user.civilization != "Government" || choice == "Cancel" || !choice)
					return
				else
					var/mob/living/human/U
					U = choice
					var/crimechoice = WWinput(usr, "Choose a crime:","Arrest Warrant Reason","Cancel",crimelist)
					if (!program_actor_ready(user, session_generation) || user.original_job_title != "County Judge" || user.civilization != "Government" || QDELETED(U) || crimechoice == "Cancel" || !crimechoice)
						return
					else
						if (!(U.real_name in map.warrants))
							map.warrants += U.real_name
							U.gun_permit = 0
							var/obj/item/weapon/paper_bin/police/PAR = first_police_paper_bin()
							if (PAR)
								var/obj/item/weapon/paper/police/warrant/RW = new /obj/item/weapon/paper/police/warrant(PAR.loc)
								SET_LAZY_ON(RW, tgt_mob, U)
								RW.tgt = U.real_name
								RW.tgtcmp = U.civilization
								RW.reason = crimechoice
								RW.info = "<center>DEPARTMENT OF JUSTICE<hr><large><b>Arrest Warrant No. [RW.arn]</b></large><hr><br>Law Enforcement Agencies are hereby authorized and directed to detain <b>[RW.tgt]</b>, working for <b><i>[RW.tgtcmp]</i></b>, for the following reasons:<br><br><i>- [RW.reason]</i><br><br>They will disregard any claims of immunity or privilege by the Suspect or agents acting on the Suspect's behalf. Law Enforcement Agencies shall bring <b>[RW.tgt]</b> forthwith to the local station.<br><br><small><center><i>Form Model 13-B</i><center></small><hr>"
								RW.spawntimer = 12000
							var/obj/item/weapon/paper/police/warrant/RW2 = new /obj/item/weapon/paper/police/warrant(null)
							SET_LAZY_ON(RW2, tgt_mob, U)
							RW2.tgt = U.real_name
							RW2.tgtcmp = U.civilization
							RW2.reason = crimechoice
							RW2.info = "<center>DEPARTMENT OF JUSTICE<hr><large><b>Arrest Warrant No. [RW2.arn]</b></large><hr><br>Law Enforcement Agencies are hereby authorized and directed to detain <b>[RW2.tgt]</b>, working for <b><i>[RW2.tgtcmp]</i></b>, for the following reasons:<br><br><i>- [RW2.reason]</i><br><br>They will disregard any claims of immunity or privilege by the Suspect or agents acting on the Suspect's behalf. Law Enforcement Agencies shall bring <b>[RW2.tgt]</b> forthwith to the local station.<br><br><small><center><i>Form Model 13-B</i><center></small><hr>"
							map.pending_warrants += RW2
							RW2.forceMove(null)
							if (U.original_job_title != "Legitimate Business")
								global_broadcast(FREQP,"<big>Attention, a warrant has been issued for [RW2.tgt], working for [RW2.tgtcmp], please detain the suspect as soon as possible.</big>")
							else
								global_broadcast(FREQP,"<big>Attention, a warrant has been issued for [RW2.tgt], please detain the suspect as soon as possible.</big>")
							mainbody += "<font color='yellow'>Warrant has been issued for [RW2.tgt].</font>"
							sleep(0.5)
							do_html(user)
						else
							mainbody += "<font color='orange'>A warrant has <b>already been issued</b> for [U.real_name].</font>"
							sleep(0.5)
							do_html(user)
							return
			return

	sleep(0.5)
	do_html(user)

/datum/program/gunregistry
	name = "Firearm Database"
	description = "Connects to the main Department of Justice server to check updated status on all legally owned guns."
	compatible_os = list("unga OS 94 Law Enforcement Edition")

/datum/program/gunregistry/do_html(mob/living/human/user)
	mainmenu = "<h2>FIREARM REGISTRY DATABASE</h2><br>"
	mainbody = ""
	if (user.civilization != "Sheriff Office" && user.civilization != "Government")
		mainbody += "<font color ='red'><b>ACCESS DENIED</b></font>"
		return
	else
		for(var/list/L in map.gun_registrations)
			mainbody += "<b>[L[1]] (no. [L[2]])</b> - registered to <b>[L[3]]</b><br>"
	..()

/datum/program/fingerprintregistry
	name = "Fingerprint Database"
	description = "Connects to the main Department of Justice server to list all known fingerprints."
	compatible_os = list("unga OS 94 Law Enforcement Edition")

/datum/program/fingerprintregistry/do_html(mob/living/human/user)
	mainmenu = "<h2>FINGERPRINT REGISTRY DATABASE</h2><br>"
	mainbody = ""
	if (user.civilization != "Sheriff Office" && user.civilization != "Government")
		mainbody += "<font color ='red'><b>ACCESS DENIED</b></font>"
		return
	else
		for (var/mob/living/human/M in mob_list)
			mainbody += "<b>[M.real_name]</b> - fingerprint string:<br> <b>[M.get_full_print()]</b><br><br>"
	..()

/////////////////////////////////////////////////////////
/////////////////////NILE.UG MARKETPLACE/////////////////
////////////////A legal shop for non-gun stuff///////////
/datum/program/nilestore
	name = "nile.ug Store"
	description = "The internet store for all your shopping needs."
	compatible_os = list("unga OS 94","unga OS")

/datum/program/nilestore/do_html(mob/living/human/user)
	if (mainmenu == "---")
		mainmenu = "<h2><font color=#C19A6B>nile</font>.ug</h2><br>"
		mainmenu += "<b>We deliver worldwide!</i></b><br>"
		mainmenu += "<a href='?src=\ref[src];nile=2'>Buy</a>&nbsp;<a href='?src=\ref[src];nile=3'>Sell</a>&nbsp;<a href='?src=\ref[src];nile=4'>Account</a><br>"
	..()

// Seller-side actions must resolve the live order against the requesting
// character's group account, not the buttons shown by an earlier render.
/// Returns the marketplace order id for actor when they are the active seller, or null.
/datum/program/nilestore/proc/active_seller_order(id, mob/living/human/actor)
	if (!map || !istext(id) || !istype(actor) || QDELETED(actor) || actor != usr || actor != user || !origin || QDELETED(origin) || actor != origin.user || actor.stat || actor.lying || !actor.can_use_hands() || actor.z != origin.z || !within_reach(actor, origin))
		return null
	var/account = actor.civilization
	var/list/order = map.globalmarketplace[id]
	if (!islist(order) || order.len < 7 || order[1] != account || order[5] != "nile" || order[6] != id || order[7] != 1)
		return null
	var/obj/item/I = order[2]
	return istype(I) && !QDELETED(I) ? order : null

/datum/program/nilestore/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	if (href_list["nile"])
		if (findtext(href_list["nile"], "b") == 1)
			if (!map)
				return
			var/tcode = copytext(href_list["nile"], 2)
			var/list/order = map.globalmarketplace[tcode]
			if (!islist(order) || order.len < 7 || order[5] != "nile" || order[6] != tcode || order[7] != 1 || !isnum(order[4]) || order[4] <= 0)
				mainbody += "<b>That listing is no longer available.</b>"
				sleep(0.5)
				do_html(user)
				return
			var/obj/item/BO = order[2]
			if (!istype(BO) || QDELETED(BO))
				mainbody += "<b>That listing is no longer available.</b>"
				sleep(0.5)
				do_html(user)
				return
			var/turf/site = get_turf(origin)
			if (!site)
				return
			var/cost = order[4]
			if (!istype(user.l_hand, /obj/item/stack/money) && !istype(user.r_hand, /obj/item/stack/money))
				mainbody += "<b>You need to have money in one of your hands!</b>"
				sleep(0.5)
				do_html(user)
				return
			else
				var/obj/item/stack/money/mstack = null
				if (istype(user.l_hand, /obj/item/stack/money))
					mstack = user.l_hand
				else
					mstack = user.r_hand
				if (!is_counterfeit_money(mstack) && mstack.value > 0 && mstack.value * mstack.amount >= cost && mstack.use(ceil(cost / mstack.value)))
					order[7] = 0
					map.globalmarketplace -= tcode
					BO.forceMove(site)
					mainbody += "You fulfill the order."
					var/seller = order[1]
					map.marketplaceaccounts[seller] += cost
					sleep(0.5)
					do_html(user)
					return
				else
					mainbody += "<b>Not enough money!</b>"
					sleep(0.5)
					do_html(user)
					return

		if (findtext(href_list["nile"],"ch") == 1)
			var/tcode = copytext(href_list["nile"], 3)
			var/mob/living/human/actor = usr
			var/obj/map_metadata/order_map = map
			var/obj/structure/computer/order_computer = origin
			var/list/order = active_seller_order(tcode, actor)
			if (!order)
				return
			var/cost = order[4]
			var/newprice = player_input(actor, "What shall the new price be, in dollars?", "nile.ug", cost/4, "num", null, TRUE)
			if (!program_actor_ready(user, session_generation) || !isnum(newprice) || newprice <= 0 || map != order_map || origin != order_computer || active_seller_order(tcode, actor) != order)
				return
			order[4] = newprice*4
			mainbody += "You update the listing's price."
			sleep(0.5)
			do_html(actor)
			return
		if (findtext(href_list["nile"],"cn") == 1)
			var/tcode = copytext(href_list["nile"], 3)
			var/mob/living/human/actor = usr
			var/list/order = active_seller_order(tcode, actor)
			if (!order)
				return
			var/turf/site = get_turf(origin)
			if (!site)
				return
			var/obj/item/BO = order[2]
			order[7] = 0
			map.globalmarketplace -= tcode
			BO.forceMove(site)
			mainbody += "You cancel your sell order and get your items back."
			sleep(0.5)
			do_html(actor)
			return
		switch(href_list["nile"])
			if ("2") //buy
				var/list/currlist = list()
				for (var/i in map.globalmarketplace)
					if (map.globalmarketplace[i][7]==1 && map.globalmarketplace[i][5]=="nile")
						currlist += list(list(map.globalmarketplace[i][6],"[istype(map.globalmarketplace[i][2],/obj/item/stack) ? "[map.globalmarketplace[i][3]] of " : ""] <b>[map.globalmarketplace[i][2]]</b>, for [map.globalmarketplace[i][4]/4] dollars (<i>by [map.globalmarketplace[i][1]]</i>)"))
				if (isemptylist(currlist))
					mainbody = "<b>We do not currently have any stock. Sorry for the inconvenience.</b>"
				else

					for (var/list/k in currlist)
						mainbody += "<a href='?src=\ref[src];nile=b[k[1]]'>[k[2]]</a><br>"
			if ("3","6","7","8") //sell
				mainbody = "<a href='?src=\ref[src];nile=6'>Add New</a>&nbsp;<a href='?src=\ref[src];nile=7'>Change</a>&nbsp;<a href='?src=\ref[src];nile=8'>Cancel</a><br><br>"
				if (href_list["nile"] == "6") //add
					var/obj/item/M = user.get_active_hand()
					if (M && istype(M))
						if (istype(M, /obj/item/stack))
							var/obj/item/stack/ST = M
							if (ST.amount <= 0)
								return
							else
								var/price = player_input(user, "What price do you want to place the [ST.amount] [ST] for sale in the nile? (in dollars) 0 to cancel.", null, null, "num", null, TRUE)
								if (!program_actor_ready(user, session_generation) || !isnum(price) || QDELETED(ST) || user.get_active_hand() != ST)
									return
								if (price <= 0)
									return
								else
									//owner, object, amount, price, sale/buy, fulfilled
									var/idx = rand(1,999999)
									map.globalmarketplace += list("[idx]" = list(user.civilization,ST,ST.amount,price*4,"nile","[idx]",1))
									user.drop_from_inventory(ST)
									ST.forceMove(locate(0,0,0))
									mainbody += "You place \the [ST] for sale at <b>nile.ug</b>."
									sleep(0.5)
									do_html(user)
									return
						else
							var/price = player_input(user, "What price do you want to place the [M] for sale at nile.ug? (in dollars).", null, null, "num", null, TRUE)
							if (!program_actor_ready(user, session_generation) || !isnum(price) || QDELETED(M) || user.get_active_hand() != M)
								return
							if (price <= 0)
								return
							else
								//owner, object, amount, price, sale/buy, id number, fulfilled
								var/idx = rand(1,999999)
								map.globalmarketplace += list("[idx]" = list(user.civilization,M,1,price*4,"nile","[idx]",1))
								user.drop_from_inventory(M)
								M.forceMove(locate(0,0,0))
								mainbody += "You place \the [M] for sale in the <b>nile.ug</b>."
								sleep(0.5)
								do_html(user)
								return
					else
						WWalert(user,"Failed to create the order! You need to have the item in your active hand.","nile.ug")
				if (href_list["nile"] == "7") //change
					var/list/currlist = list()
					for (var/i in map.globalmarketplace)
						if (active_seller_order(i, user))
							currlist += list(list(map.globalmarketplace[i][6],"[istype(map.globalmarketplace[i][2],/obj/item/stack) ? "[map.globalmarketplace[i][3]] of " : ""] <b>[map.globalmarketplace[i][2]]</b>, for [map.globalmarketplace[i][4]/4] dollars (<i>by [map.globalmarketplace[i][1]]</i>)"))
					if (isemptylist(currlist))
						mainbody = "You have no orders on the market!"
						sleep(0.5)
						do_html(user)
						return
					for (var/list/k in currlist)
						mainbody += "<a href='?src=\ref[src];nile=ch[k[1]]'>[k[2]]</a><br>"
				if (href_list["nile"] == "8") //cancel
					var/list/currlist = list()
					for (var/i in map.globalmarketplace)
						if (active_seller_order(i, user))
							currlist += list(list(map.globalmarketplace[i][6],"[istype(map.globalmarketplace[i][2],/obj/item/stack) ? "[map.globalmarketplace[i][3]] of " : ""] <b>[map.globalmarketplace[i][2]]</b>, for [map.globalmarketplace[i][4]/4] dollars (<i>by [map.globalmarketplace[i][1]]</i>)"))
					if (isemptylist(currlist))
						mainbody = "You have no orders on the market!"
						sleep(0.5)
						do_html(user)
						return
					for (var/list/k in currlist)
						mainbody += "<a href='?src=\ref[src];nile=cn[k[1]]'>[k[2]]</a><br>"

			if ("4") //account
				mainbody = "<big>Account: <b>[user.civilization]</b></big><br><br>"
				var/accmoney = map.marketplaceaccounts[user.civilization]
				if (map.marketplaceaccounts[user.civilization])
					if (accmoney <= 0)
						mainbody += "<b>Your account is empty!</b>"
						map.marketplaceaccounts[user.civilization] = 0
					else
						mainbody += "You have [accmoney/4] dollars in your company's account.<br>"
						mainbody += "<a href='?src=\ref[src];nile=5'>Withdraw</a>"
				else
					mainbody += "<b>Your account is empty!</b>"
			if ("5") //withdraw
				var/accmoney = map.marketplaceaccounts[user.civilization]
				if (accmoney > 0)
					aotd_pay_dollars(get_turf(origin), accmoney / 4)
					accmoney = 0
					map.marketplaceaccounts[user.civilization] = 0
					do_html(user)
	sleep(0.5)
	do_html(user)


/////////////////////////////////////////////////////////
/////////////////////E-LEKTRA SHOP/////////////////////////
////////////////Where companies can get percursors///////////
/datum/program/elektra
	name = "E-LEKTRA Store"
	description = "Suppliers of the basic materials for tech production."
	compatible_os = list("unga OS 94","unga OS")

/datum/program/elektra/do_html(mob/living/human/user)
	if (mainmenu == "---")
		mainmenu = "<h2><font color='yellow'>E</font><font color='orange'>-LEKTRA</font> STORE</h2><br>"
		mainmenu += "<b>We sell all the chemicals needed for advanced tech production.</i></b><br>"
		mainmenu += "<a href='?src=\ref[src];elektra=2'>Buy</a><br>"
	..()

/datum/program/elektra/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	if (findtext(href_list["elektra"], "B-") == 1)
		if (!map)
			return
		var/selectedprec = copytext(href_list["elektra"], 3)
		var/list/assigned = map.assign_precursors[user.civilization]
		if (!islist(assigned) || !(selectedprec in assigned))
			mainbody = "Authentication Error!"
			sleep(0.5)
			do_html(user)
			return
		var/list/chosenprec = map.precursor_stocks[selectedprec]
		if (!islist(chosenprec) || chosenprec.len < 2 || !isnum(chosenprec[1]) || chosenprec[1] <= 0 || !isnum(chosenprec[2]) || chosenprec[2] <= 0)
			mainbody = "<b>We are currently out of stock. Please visit soon!</b>"
			sleep(0.5)
			do_html(user)
			return
		var/forsale
		switch(selectedprec)
			if ("indigon crystals")
				forsale = /obj/item/stack/precursor/blue
			if ("crimsonite crystals")
				forsale = /obj/item/stack/precursor/red
			if ("verdine crystals")
				forsale = /obj/item/stack/precursor/green
			if ("galdonium crystals")
				forsale = /obj/item/stack/precursor/yellow
		if (!forsale)
			mainbody = "Authentication Error!"
			sleep(0.5)
			do_html(user)
			return
		var/turf/site = get_turf(origin)
		if (!site)
			return
		if (!istype(user.l_hand, /obj/item/stack/money) && !istype(user.r_hand, /obj/item/stack/money))
			mainbody = "<b>You need to have money in one of your hands!</b>"
			sleep(0.5)
			do_html(user)
			return
		else
			var/obj/item/stack/money/mstack = null
			if (istype(user.l_hand, /obj/item/stack/money))
				mstack = user.l_hand
			else
				mstack = user.r_hand
			var/cost = chosenprec[2]
			if (!is_counterfeit_money(mstack) && mstack.value > 0 && mstack.value * mstack.amount >= cost && mstack.use(ceil(cost / mstack.value)))
				var/obj/item/stack/precursor/PR = new forsale(null)
				if (PR)
					PR.forceMove(site)
				mainbody = "You fulfill the order."
				chosenprec[2] = min(360, round(chosenprec[2] * 1.1))
				chosenprec[1] -= 1
				sleep(0.5)
				do_html(user)
				return
			else
				mainbody = "<b>Not enough money!</b>"
				sleep(0.5)
				do_html(user)
				return

	if (href_list["elektra"] == "2") //buy
		var/forsale_opt = map.assign_precursors[user.civilization]
		mainbody = ""
		if (forsale_opt)
			for(var/i in map.assign_precursors[user.civilization])
				var/cost = map.precursor_stocks[i][2]
				var/available = map.precursor_stocks[i][1]
				if (available>0)
					mainbody += "<a href='?src=\ref[src];elektra=B-[i]'>[i], [cost/4] dollars ([available] available)</a><br>"
			if (mainbody == "")
				mainbody = "<b>We are currently out of stock. Please visit soon!</b>"
		else
			mainbody = "<b>We are currently out of stock. Please visit soon!</b>"

	sleep(0.5)
	do_html(user)

/////////////////////////////////////////////////////////////////////////
//////////////////////////////JUNGLE BANK////////////////////////////////
///////For legitimate businessmen to deposit money and buy stocks////////
/datum/program/junglebank
	name = "JUNGLE Bank"
	description = "The oldest bank in the area. Established 313 B.C."
	compatible_os = list("unga OS 94","unga OS")

/datum/program/junglebank/do_html(mob/living/human/user)
	if (mainmenu == "---")
		mainmenu = "<h2>JUNGLE Bank</h2><br>"
		mainmenu += "<b><i>For all your financial needs.</i></b><br>"
		if (user.original_job_title == "Legitimate Business" || (user.civilization in aotd_companies()))
			mainmenu += "<a href='?src=\ref[src];bank=2'>Buy Stocks</a>&nbsp;<a href='?src=\ref[src];bank=3'>Sell Stocks</a>&nbsp;<a href='?src=\ref[src];bank=4'>Account</a><br>"
		else
			mainbody = "<font color='red'><b>ACCESS DENIED</b></font><br>"
	..()

/datum/program/junglebank/program_action(list/href_list, mob/living/human/user, session_generation)
	mainbody = ""
	if (!map || (user.original_job_title != "Legitimate Business" && !(user.civilization in aotd_companies())))
		return
	if (href_list["bank"])
		if (findtext(href_list["bank"], "b") == 1)
			var/tcode = copytext(href_list["bank"], 2)
			var/list/order = map.globalmarketplace[tcode]
			// A lagged repeat click on the link must not buy the same stock again.
			if (!islist(order) || order.len < 7 || order[5] != "bank" || order[6] != tcode || map.globalmarketplace[tcode][7] != 1 || order[2] != null || !isnum(order[4]) || order[4] <= 0)
				mainbody += "<b>That stock is no longer for sale.</b>"
				sleep(0.5)
				do_html(user)
				return
			var/cost = order[4]
			if (map.marketplaceaccounts[user.name])
				if (map.marketplaceaccounts[user.name] < cost)
					mainbody += "<b>You don't have enough money in your account!<br>You have [map.marketplaceaccounts[user.name]/4] dollars and need [cost/4] dollars.</b>"
					sleep(0.5)
					do_html(user)
					return
				else
					map.globalmarketplace[tcode][7] = 0
					map.globalmarketplace[tcode][2] = user
					mainbody += "You buy the [map.globalmarketplace[tcode][1]] stocks."
					map.marketplaceaccounts[user.name] -= cost
					sleep(0.5)
					do_html(user)
					return
			else
				mainbody += "<b>You don't have enough money in your account!<br>You have 0 dollars and need [cost/4] dollars.</b>"
				sleep(0.5)
				do_html(user)
				return
		if (findtext(href_list["bank"], "s") == 1)
			var/tcode = copytext(href_list["bank"], 2)
			var/list/order = map.globalmarketplace[tcode]
			if (!islist(order) || order.len < 7 || order[5] != "bank" || order[6] != tcode || order[7] != 0 || order[2] != user || !isnum(order[4]) || order[4] <= 0)
				mainbody += "<b>You do not own that stock.</b>"
				sleep(0.5)
				do_html(user)
				return
			var/cost = order[4]
			var/choice1 = WWinput(user, "Are you sure you want to sell [order[1]] stocks for [cost/4] dollars?","Selling Stocks","No", list("Yes","No"))
			// The prompt sleeps: only sell a stock this user still owns, so two
			// answers cannot both pay out.
			if (!program_actor_ready(user, session_generation) || !map)
				return
			if (choice1 != "Yes" || !map.globalmarketplace[tcode] || map.globalmarketplace[tcode][7] != 0 || map.globalmarketplace[tcode][2] != user)
				sleep(0.5)
				do_html(user)
				return
			else
				var/list/live_order = map.globalmarketplace[tcode]
				if (!islist(live_order) || live_order.len < 7 || live_order[5] != "bank" || live_order[6] != tcode || !isnum(live_order[4]) || live_order[4] <= 0)
					sleep(0.5)
					do_html(user)
					return
				cost = map.globalmarketplace[tcode][4]
				map.globalmarketplace[tcode][7] = 1
				map.globalmarketplace[tcode][2] = null
				mainbody += "You sell the [map.globalmarketplace[tcode][1]] stocks."
				map.marketplaceaccounts[user.name] += cost
				sleep(0.5)
				do_html(user)
				return
		switch(href_list["bank"])
			if ("2") //buy
				var/list/currlist = list()
				for (var/i in map.globalmarketplace)
					if (map.globalmarketplace[i][7]==1 && map.globalmarketplace[i][5]=="bank" && map.globalmarketplace[i][2]==null)
						currlist += list(list(map.globalmarketplace[i][6],"<b>[map.globalmarketplace[i][1]]</b>, for [map.globalmarketplace[i][4]/4] dollars"))
				if (isemptylist(currlist))
					mainbody += "<b>There are no stocks available to buy!</b>"
				for (var/list/k in currlist)
					mainbody += "<a href='?src=\ref[src];bank=b[k[1]]'>[k[2]]</a><br>"
			if ("3") //sell
				var/list/currlist = list()
				for (var/i in map.globalmarketplace)
					if (map.globalmarketplace[i][7]==0 && map.globalmarketplace[i][5]=="bank" && map.globalmarketplace[i][2]==user)
						currlist += list(list(map.globalmarketplace[i][6],"<b>[map.globalmarketplace[i][1]]</b>, for [map.globalmarketplace[i][4]/4] dollars"))
				if (isemptylist(currlist))
					mainbody += "<b>There are no stocks available to sell!</b>"
				for (var/list/k in currlist)
					mainbody += "<a href='?src=\ref[src];bank=s[k[1]]'>[k[2]]</a><br>"
			if ("4") //account
				mainbody += "<big>Account: <b>[user]</b></big><br><br>"
				var/accmoney = map.marketplaceaccounts[user.name]
				if (map.marketplaceaccounts[user.name])
					if (accmoney <= 0)
						mainbody += "<a href='?src=\ref[src];bank=5'>Withdraw</a>&nbsp;<a href='?src=\ref[src];bank=6'>Deposit</a><br>"
						mainbody += "<b>Your account is empty!</b>"
						map.marketplaceaccounts[user.name] = 0
					else
						mainbody += "<a href='?src=\ref[src];bank=5'>Withdraw</a>&nbsp;<a href='?src=\ref[src];bank=6'>Deposit</a><br>"
						mainbody += "You have [accmoney/4] dollars in your bank account.<br>"
				else
					mainbody += "<a href='?src=\ref[src];bank=5'>Withdraw</a>&nbsp;<a href='?src=\ref[src];bank=6'>Deposit</a><br>"
					mainbody += "<b>Your account is empty!</b>"
			if ("5") //withdraw
				var/accmoney = map.marketplaceaccounts[user.name]
				if (accmoney > 0)
					aotd_pay_dollars(get_turf(origin), accmoney / 4)
					accmoney = 0
					map.marketplaceaccounts[user.name] = 0
					do_html(user)
			if ("6") //deposit
				if (!istype(user.l_hand, /obj/item/stack/money) && !istype(user.r_hand, /obj/item/stack/money))
					mainbody += "<b>You need to have money in one of your hands!</b>"
					sleep(0.5)
					do_html(user)
					return
				else
					var/obj/item/stack/money/mstack = null
					if (istype(user.l_hand, /obj/item/stack/money))
						mstack = user.l_hand
					else
						mstack = user.r_hand
					if (is_counterfeit_money(mstack))
						qdel(mstack)
						mainbody += "<b>The teller spots counterfeit bills and keeps them.</b><br>"
						sleep(0.5)
						do_html(user)
						return
					var/deposited = mstack.value*mstack.amount
					qdel(mstack)
					mainbody += "You deposit [deposited/4] dollars into your account.<br>"
					map.marketplaceaccounts[user.name] += deposited
					sleep(0.5)
					do_html(user)
					return
	sleep(0.5)
	do_html(user)


///////////////////////////////////////////////////////////////////////
//////////////////////////MIL SIM CAR SPAWNER//////////////////////////

/datum/program/carspawn
	name = "CARTRADER Platform"
	description = "The number 1 online car dealership."
	compatible_os = list("unga OS 94","unga OS")

	var/list/dutch_choice = list(
		"2A6 Leopard Tank (1000)",
		"CV90 IFV (800)",
		"Mercedes-Benz Jeep with MG (400)",
		"DAF YA-4442 Supply Truck (300)",
		"Mercedes-Benz Jeep (200)",
		)
	var/list/rus_choice = list(
		"T-90A Tank (1200)",
		"BMD-2 IFV (900)",
		"BTR-80 APC (700)",
		"Tigr-M Humvee with MG (400)",
		"KamAZ-4350 Truck (300)",
		"Tigr-M Humvee (200)",
		)
	var/list/british_choice = list(
		"FV4034 Challenger 2 Tank (1000)",
		"Mercedes-Benz Jeep with MG (400)",
		"DAF YA-4442 Supply Truck (300)",
		"Mercedes-Benz Jeep (200)",
		)

/datum/program/carspawn/do_html(mob/living/human/user)
	var/list/choice
	mainmenu = "<h2>SUPPLY NETWORK</h2><br>"
	if(mainbody == "---")
		mainbody = "Supply Points Available: "
		switch (user.faction_text)
			if (DUTCH)
				mainbody += "[faction1_supply_points]<br>"
				choice = dutch_choice
			if (RUSSIAN)
				mainbody += "[faction2_supply_points]<br>"
				choice = rus_choice
			if (BRITISH)
				mainbody += "[faction1_supply_points]<br>"
				choice = british_choice
		for (var/i in choice)
			mainbody += "<a href='?src=\ref[src];vehiclegiver=[i]'>[i]</a><br>"
	..()

/datum/program/carspawn/program_action(list/href_list, mob/living/human/user, session_generation)
	if (href_list["vehiclelist"])
		var/list/choice
		mainbody = "Supply Points Available: "
		switch (user.faction_text)
			if (DUTCH)
				mainbody += "[faction1_supply_points]<br>"
				choice = dutch_choice
			if (RUSSIAN)
				mainbody += "[faction2_supply_points]<br>"
				choice = rus_choice
			if (BRITISH)
				mainbody += "[faction1_supply_points]<br>"
				choice = british_choice
		for (var/i in choice)
			mainbody += "<a href='?src=\ref[src];vehiclegiver=[i]'>[i]</a><br>"
		sleep(0.5)
		do_html(user)
	if (href_list["vehiclegiver"])
		var/list/allowed_choice
		switch (user.faction_text)
			if (DUTCH)
				allowed_choice = dutch_choice
			if (RUSSIAN)
				allowed_choice = rus_choice
			if (BRITISH)
				allowed_choice = british_choice
			else
				return
		var/selection = href_list["vehiclegiver"]
		if (!(selection in allowed_choice))
			return
		var/list/parts = splittext(selection, "(")
		if (parts.len < 2)
			return
		var/cost = text2num(replacetext(parts[2], ")", ""))
		if (!isnum(cost) || cost <= 0)
			return
		var/found = FALSE
		switch (user.faction_text)
			if (DUTCH)
				for(var/turf/T in get_area_turfs(/area/caribbean/supply/dutch))
					if (found)
						break
					for (var/obj/structure/ST in storey_contents_at(T, 0))
						found = TRUE
						break
					for (var/mob/living/human/HT in storey_contents_at(T, 0))
						found = TRUE
						break
			if (RUSSIAN)
				for(var/turf/T in get_area_turfs(/area/caribbean/supply/russian))
					if (found)
						break
					for (var/obj/structure/ST in storey_contents_at(T, 0))
						found = TRUE
						break
					for (var/mob/living/human/HT in storey_contents_at(T, 0))
						found = TRUE
						break
			if (BRITISH)
				for(var/turf/T in get_area_turfs(/area/caribbean/supply/british))
					if (found)
						break
					for (var/obj/structure/ST in storey_contents_at(T, 0))
						found = TRUE
						break
					for (var/mob/living/human/HT in storey_contents_at(T, 0))
						found = TRUE
						break

		if (found)
			mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Clear the supply area first.</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
			sleep(0.5)
			do_html(user)
			return

		var/obj/effects/premadevehicles/PV
		switch (user.faction_text)
			if (DUTCH)
				for(var/turf/T in get_area_turfs(/area/caribbean/supply/dutch))
					if (found)
						break
					for (var/obj/structure/ST in storey_contents_at(T, 0))
						found = TRUE
						break
					for (var/mob/living/human/HT in storey_contents_at(T, 0))
						found = TRUE
						break
			if (RUSSIAN)
				for(var/turf/T in get_area_turfs(/area/caribbean/supply/russian))
					if (found)
						break
					for (var/obj/structure/ST in storey_contents_at(T, 0))
						found = TRUE
						break
					for (var/mob/living/human/HT in storey_contents_at(T, 0))
						found = TRUE
						break
			if (BRITISH)
				for(var/turf/T in get_area_turfs(/area/caribbean/supply/british))
					if (found)
						break
					for (var/obj/structure/ST in storey_contents_at(T, 0))
						found = TRUE
						break
					for (var/mob/living/human/HT in storey_contents_at(T, 0))
						found = TRUE
						break

		if (found)
			mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Clear the arrival area first.</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
			sleep(0.5)
			do_html(user)
			return
		switch (user.faction_text)
			if (DUTCH)
				if (faction1_supply_points)
					if (faction1_supply_points >= cost)
						faction1_supply_points -= cost
					else
						mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Not enough points!</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
						sleep(0.5)
						do_html(user)
						return
				else
					mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Not enough points!</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
					sleep(0.5)
					do_html(user)
					return
			if (RUSSIAN)
				if (faction2_supply_points)
					if (faction2_supply_points >= cost)
						faction2_supply_points -= cost
					else
						mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Not enough points!</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
						sleep(0.5)
						do_html(user)
						return
				else
					mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Not enough points!</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
					sleep(0.5)
					do_html(user)
					return
			if (BRITISH)
				if (faction1_supply_points)
					if (faction1_supply_points >= cost)
						faction1_supply_points -= cost
					else
						mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Not enough points!</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
						sleep(0.5)
						do_html(user)
						return
				else
					mainbody = "<h2>SUPPLY NETWORK</h2><br><font color='yellow'>Not enough points!</font><br><a href='?src=\ref[src];vehiclelist=1'>Return to List</a><br>"
					sleep(0.5)
					do_html(user)
					return
			else
				to_chat(user, "<h1>Your faction does not have any points pool, report this to a developer! (Bierkraan#9876)</h1>")
				return

		switch (selection)
			if ("2A6 Leopard Tank (1000)")
				PV = new /obj/effects/premadevehicles/tank/leopard2a6(locate(origin.x+3,origin.y-5,origin.z))
			if ("CV90 IFV (800)")
				PV = new /obj/effects/premadevehicles/apc/cv90(locate(origin.x+3,origin.y-5,origin.z))
			if ("Mercedes-Benz Jeep with MG (400)")
				PV = new /obj/effects/premadevehicles/car/mercedes/mg(locate(origin.x+3,origin.y-5,origin.z))
			if ("DAF YA-4442 Supply Truck (300)")
				PV = new /obj/effects/premadevehicles/truck/daf(locate(origin.x+3,origin.y-5,origin.z))
			if ("Mercedes-Benz Jeep (200)")
				PV = new /obj/effects/premadevehicles/car/mercedes(locate(origin.x+3,origin.y-5,origin.z))

			if ("T-90A Tank (1200)")
				PV = new /obj/effects/premadevehicles/tank/t90a(locate(origin.x+3,origin.y-5,origin.z))
			if ("BMD-2 IFV (900)")
				PV = new /obj/effects/premadevehicles/apc/bmd2(locate(origin.x+3,origin.y-5,origin.z))
			if ("BTR-80 APC (700)")
				PV = new /obj/effects/premadevehicles/apc/btr80(locate(origin.x+3,origin.y-5,origin.z))
			if ("Tigr-M Humvee with MG (400)")
				PV = new /obj/effects/premadevehicles/car/tigr/mg(locate(origin.x+3,origin.y-5,origin.z))
			if ("KamAZ-4350 Truck (300)")
				PV = new /obj/effects/premadevehicles/truck/kamaz(locate(origin.x+3,origin.y-5,origin.z))
			if ("Tigr-M Humvee (200)")
				PV = new /obj/effects/premadevehicles/car/tigr(locate(origin.x+3,origin.y-5,origin.z))

			if ("FV4034 Challenger 2 Tank (1000)")
				PV = new /obj/effects/premadevehicles/tank/challenger2(locate(origin.x+3,origin.y-5,origin.z))

		message_admins("[user.name] ([user.ckey]) ([user.faction_text]) bought a vehicle at ([origin.x],[origin.y],[origin.z])(<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[origin.x];Y=[origin.y];Z=[origin.z]'>JMP</a>)", user.ckey)
		log_game("[user.name] ([user.ckey]) ([user.faction_text]) bought a [selection] at ([origin.x],[origin.y],[origin.z])(<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[origin.x];Y=[origin.y];Z=[origin.z]'>JMP</a>)")
		if (PV)
			switch (user.faction_text)
				if (DUTCH)
					PV.doorcode = 5970
					new /obj/item/weapon/key/dutch(origin.loc)
				if (RUSSIAN)
					PV.doorcode = 4975
					new /obj/item/weapon/key/russian(origin.loc)
				if (BRITISH)
					PV.doorcode = 1990
					new /obj/item/weapon/key/british(origin.loc)

/////TRACKING SYSTEM////////

/datum/program/platoontracker
	name = "Platoon Tracking System"
	description = "Tracks the location of your platoon."
	compatible_os = list("unga OS 94","unga OS 94 Law Enforcement Edition")

/datum/program/platoontracker/do_html(mob/living/human/user)
	mainmenu = "<h2>PLATOON STATUS</h2><br>"
	mainbody = ""
	for(var/mob/living/human/H in human_mob_list)
		if (H.faction_text == user.faction_text)
			var/tst = ""
			if (H.stat == UNCONSCIOUS)
				tst = "(Unresponsive)"
			else if (H.stat == DEAD)
				tst = "(Dead)"
			mainbody += "<b>[H.name]</b> at <b>[H.get_coded_loc()]</b> ([H.x],[H.y]) <b><i>[tst]</i></b><br>"
	..()

// People close enough to hand in at the terminal: within 2 tiles and on the user's storey (loft_storeys.dm).
/// Returns the humans within 2 tiles of user on the same storey.
/proc/warrant_suspects_near(mob/user)
	. = list()
	for (var/mob/living/human/S in range(2, user))
		if (!storey_out_of_reach(S, user))
			. += S
