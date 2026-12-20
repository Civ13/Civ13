// Station Crew departments (traditional SS13 crew, no AI or cyborgs). Each
// head can do every job in their department and hands out its posts. When a
// head is absent the Head of Personnel stands in, then the Captain.
// The round mode starts them with crew_roster_start(station_crew_departments()).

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
	id = "command"
	name = "Command"
	head_title = "Captain"
	posts = list("Bridge Officer", "Traffic Controller")
	colour = "#3c5aa8"
	top_authority = TRUE

/datum/department/station_service
	id = "service"
	name = "Service"
	head_title = "Head of Personnel"
	posts = list("Bartender", "Cook", "Botanist", "Janitor", "Curator", "Chaplain", "Lawyer", "Clown", "Mime")
	colour = "#4f9a3a"
	personnel_authority = TRUE

/datum/department/station_security
	id = "security"
	name = "Security"
	head_title = "Head of Security"
	posts = list("Security Officer", "Warden", "Detective")
	colour = "#b8312f"

/datum/department/station_engineering
	id = "engineering"
	name = "Engineering"
	head_title = "Chief Engineer"
	posts = list("Station Engineer", "Reactor Operator", "Atmospheric Technician")
	colour = "#d9a227"

/datum/department/station_medical
	id = "medical"
	name = "Medical"
	head_title = "Chief Medical Officer"
	posts = list("Medical Doctor", "Paramedic", "Chemist", "Virologist", "Coroner")
	colour = "#3fa7c9"

/datum/department/station_science
	id = "science"
	name = "Science"
	head_title = "Research Director"
	posts = list("Scientist", "Roboticist", "Xenobiologist")
	colour = "#8a4fb5"

/datum/department/station_supply
	id = "supply"
	name = "Supply"
	head_title = "Quartermaster"
	posts = list("Cargo Technician", "Salvage Technician", "Shaft Miner")
	colour = "#a5743a"
