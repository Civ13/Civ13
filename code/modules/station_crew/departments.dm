// Station Crew departments (traditional SS13 crew, no AI or cyborgs). Each
// head can do every job in their department and hands out its posts. When a
// head is absent the Head of Personnel stands in, then the Captain.
// The round mode starts them with crew_roster_start(station_crew_departments()).
// Access words (access.dm) go on members' badges; heads get head_access too,
// and the Captain gets every word.

/proc/station_crew_departments()
	return list(
		/datum/department/station_command,
		/datum/department/station_service,
		/datum/department/station_security,
		/datum/department/station_engineering,
		/datum/department/station_medical,
		/datum/department/station_science,
		/datum/department/station_supply,
	)

/datum/department/station_command
	radio_key = "c"
	id = "command"
	name = "Command"
	head_title = "Captain"
	posts = list("Bridge Officer", "Traffic Controller")
	colour = "#3c5aa8"
	access = list("command", "bridge", "eva")
	head_access = list("command_head")
	top_authority = TRUE

/datum/department/station_service
	radio_key = "v"
	id = "service"
	name = "Service"
	head_title = "Head of Personnel"
	posts = list("Bartender", "Cook", "Botanist", "Janitor", "Curator", "Chaplain", "Lawyer", "Clown", "Mime")
	colour = "#4f9a3a"
	access = list("service", "kitchen", "bar", "hydroponics")
	head_access = list("service_head", "bridge")
	personnel_authority = TRUE

/datum/department/station_security
	radio_key = "s"
	id = "security"
	name = "Security"
	head_title = "Head of Security"
	posts = list("Security Officer", "Warden", "Detective")
	colour = "#b8312f"
	access = list("security", "brig", "maintenance")
	head_access = list("security_head", "bridge", "armoury")

/datum/department/station_engineering
	radio_key = "e"
	id = "engineering"
	name = "Engineering"
	head_title = "Chief Engineer"
	posts = list("Station Engineer", "Reactor Operator", "Atmospheric Technician")
	colour = "#d9a227"
	access = list("engineering", "maintenance", "eva", "reactor")
	head_access = list("engineering_head", "bridge")

/datum/department/station_medical
	radio_key = "m"
	id = "medical"
	name = "Medical"
	head_title = "Chief Medical Officer"
	posts = list("Medical Doctor", "Paramedic", "Chemist", "Virologist", "Coroner")
	colour = "#3fa7c9"
	access = list("medical", "chemistry", "morgue")
	head_access = list("medical_head", "bridge")

/datum/department/station_science
	radio_key = "n"
	id = "science"
	name = "Science"
	head_title = "Research Director"
	posts = list("Scientist", "Roboticist", "Xenobiologist")
	colour = "#8a4fb5"
	access = list("science", "research")
	head_access = list("science_head", "bridge")

/datum/department/station_supply
	radio_key = "u"
	id = "supply"
	name = "Supply"
	head_title = "Quartermaster"
	posts = list("Cargo Technician", "Salvage Technician", "Shaft Miner")
	colour = "#a5743a"
	access = list("supply", "cargo", "mining", "maintenance")
	head_access = list("supply_head", "bridge")
