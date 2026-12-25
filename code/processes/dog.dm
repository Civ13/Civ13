/process/dog

/process/dog/setup()
	name = "dog process"
	schedule_interval = 0.2 SECONDS
	start_delay = 0.5 MINUTES
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_HIGH
	processes.dog = src

/process/dog/fire()
	try
		for (current in current_list)
			if (!isDeleted(current))
				var/mob/living/simple_animal/complex_animal/dog/dog = current
				var/atom/follow_target = dog.following
				if (follow_target && (QDELETED(follow_target) || !get_turf(follow_target)) && !ecology_animal_frozen(dog))
					if (dog.walking_to == follow_target)
						SET_LAZY_ON(dog, walking_to, null)
					dog.following = null
				if (dog.stat == CONSCIOUS && dog.walking_to && !ecology_animal_frozen(dog))
					if (QDELETED(dog.walking_to) || !isturf(dog.loc) || dog.z != dog.walking_to.z)
						if (QDELETED(dog.walking_to))
							SET_LAZY_ON(dog, walking_to, null)
						continue
					if (ismob(dog.walking_to))
						var/mob/M = dog.walking_to
						if (world.time - M.last_movement >= 10)
							continue
					if (abs(dog.x - dog.walking_to.x) > 1 || abs(dog.y - dog.walking_to.y) > 1 || dog.walking_to != dog.following)
						var/direction = get_dir(dog, dog.walking_to)
						var/turf/target = get_step(dog.loc, direction)
						if (!target || target.density)
							continue
						step(dog, direction)
			else
				catchBadType(current)
				dog_mob_list -= current
			PROCESS_LIST_CHECK
			PROCESS_TICK_CHECK

	catch (var/exception/e)
		catchException(e)

/process/dog/reset_current_list()
	PROCESS_USE_FASTEST_LIST(dog_mob_list)

/process/dog/statProcess(client/C)
	..(C)
	C.add_stat("[dog_mob_list.len] mobs")

/process/dog/htmlProcess()
	return ..() + "[dog_mob_list.len] mobs"
