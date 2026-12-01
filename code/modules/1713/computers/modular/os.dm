// Operating systems and programs for modular computers. Each is one shared
// definition, built the first time any computer asks for it, so a computer
// only stores ids. These globals start empty: the world's global initialiser
// is at its size limit (docs: global initialiser limit), so nothing is built
// at startup.
var/global/list/computer_os_defs = null
var/global/list/computer_program_defs = null

/datum/computer_os
	var/id = ""
	var/name = ""
	var/version = ""
	// Window look: "cli" now; "desktop" and "mobile" in later ages.
	var/shell = "cli"
	// Lowest processor tier that runs it.
	var/min_cpu = 1
	// Programs that come with the OS.
	var/list/bundled = null
	var/list/boot_lines = null

/datum/computer_os/unga_cli
	id = "unga_cli"
	name = "Unga OS"
	version = "1969 edition"
	bundled = list("files", "net", "mail", "chat", "board", "factory", "registry")
	boot_lines = list("UNGA OS - 1969 EDITION", "CORE MEMORY CHECK ... OK", "TYPE A COMMAND OR CHOOSE ONE BELOW.")

/datum/computer_os/unga_94
	id = "unga_94"
	name = "Unga OS 94"
	version = "2013 edition"
	shell = "desktop"
	min_cpu = 2
	bundled = list("files", "net", "dir", "mail", "chat", "board", "web", "market", "registry", "factory", "smarthome")
	boot_lines = list("Unga OS 94", "Starting the desktop...")

/datum/computer_program
	var/id = ""
	var/name = ""
	var/desc = ""
	// Capabilities the computer's modules must grant.
	var/list/requires = null

/datum/computer_program/files
	id = "files"
	name = "Files"
	desc = "Write, read, print and copy text files."
	requires = list(COMPUTER_CAP_STORAGE)

/// Returns the computer operating system definition with the given id.
/proc/computer_os_def(id)
	if (!computer_os_defs)
		computer_os_defs = list()
		for (var/T in subtypesof(/datum/computer_os))
			var/datum/computer_os/O = new T
			computer_os_defs[O.id] = O
	return computer_os_defs[id]

/// Returns the computer program definition with the given id.
/proc/computer_program_def(id)
	if (!computer_program_defs)
		computer_program_defs = list()
		for (var/T in subtypesof(/datum/computer_program))
			var/datum/computer_program/P = new T
			computer_program_defs[P.id] = P
	return computer_program_defs[id]

/datum/computer_program/net
	id = "net"
	name = "Network"
	desc = "Name this machine, list the network and host services."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/mail
	id = "mail"
	name = "Mail"
	desc = "Send and read mail through a mail server."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/chat
	id = "chat"
	name = "Chat"
	desc = "Talk live in a chat server's room."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/board
	id = "board"
	name = "Board"
	desc = "Read and post on a bulletin board server."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/factory
	id = "factory"
	name = "Factory"
	desc = "Read the factory monitors on the network."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/registry
	id = "registry"
	name = "Registry"
	desc = "Look up permits, plates, deeds and warrants in a registry."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/dir
	id = "dir"
	name = "Directory"
	desc = "Every machine and service you can reach, routers included."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/web
	id = "web"
	name = "Browser"
	desc = "Read the sites other players host."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_program/market
	id = "market"
	name = "Market"
	desc = "Read and post listings on a player market."
	requires = list(COMPUTER_CAP_NET)

/datum/computer_os/unga_mobile
	id = "unga_mobile"
	name = "Unga Mobile"
	version = "2026 edition"
	shell = "mobile"
	min_cpu = 3
	bundled = list("files", "net", "dir", "mail", "chat", "board", "web", "market", "registry", "smarthome")
	boot_lines = list("Unga Mobile", "Looking for a signal...")

/datum/computer_program/smarthome
	id = "smarthome"
	name = "Smart Home"
	desc = "Send commands to the smart hubs on the network."
	requires = list(COMPUTER_CAP_NET)
