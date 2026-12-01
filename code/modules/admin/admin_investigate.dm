//By Carnwennan

//This system was made as an alternative to all the in-game lists and variables used to log stuff in-game.
//lists and variables are great. However, they have several major flaws:
//Firstly, they use memory. TGstation has one of the highest memory usage of all the ss13 branches.
//Secondly, they are usually stored in an object. This means that they aren't centralised. It also means that
//the data is lost when the object is deleted! This is especially annoying for things like the singulo engine!
/// Returns the folder where investigation logs are kept.
/proc/get_investigate_file_dir()
	return "data/investigate/"


//SYSTEM
/// Returns the investigation log file for subject.
/proc/investigate_subject2file(var/subject)
	return file("[get_investigate_file_dir()][subject].html")

/// Startup hook that clears the old investigation logs.
/hook/startup/proc/resetInvestigate()
	investigate_reset()
	return TRUE

/// Deletes the investigation logs. Returns TRUE when they were removed.
/proc/investigate_reset()
	if (fdel(get_investigate_file_dir()))	return TRUE
	return FALSE

/// Writes message about this atom and its position to the investigation log for subject.
/atom/proc/investigate_log(var/message, var/subject)
	if (!message)	return
	var/F = investigate_subject2file(subject)
	if (!F)	return
	to_chat(F, "<small>[time2text(world.timeofday,"hh:mm")] \ref[src] ([x],[y],[z])</small> || [src] [message]<br>")


