/// Returns the server's display name from the config, or Civilization 13 if unset.
/proc/customserver_name()
	if (!customserver_name)
		if (config.server_name)
			customserver_name = config.server_name
		else
			customserver_name = "Civilization 13"
	return customserver_name