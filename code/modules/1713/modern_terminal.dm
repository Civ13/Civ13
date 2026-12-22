/obj/structure/telecom/terminal
	name = "cable network terminal"
	desc = "A powered text terminal. It sends messages to other terminals on the same cable network."
	icon = 'icons/obj/computers.dmi'
	icon_state = "ibm"
	powerneeded = 5
	var/tmp/last_message = -100

/obj/structure/telecom/terminal/persistence_runtime_var(var_name)
	return var_name == "last_message" || ..()

/obj/structure/telecom/terminal/attack_hand(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || H.z != z || !within_reach(H, src))
		return
	var/choice = player_input(H, "Local network terminal", name, null, "anything", list("Send", "Exchange board", "Power", "Cancel"), FALSE)
	if (!H || H.stat != CONSCIOUS || !H.can_use_hands() || H.z != z || !within_reach(H, src))
		return
	if (choice == "Power")
		enabled = !enabled
		if (!enabled && powersource)
			powersource.update_power(-powerneeded, 1, src)
	if (choice == "Exchange board")
		open_board(H)
	if (choice == "Send")
		var/message = player_input(H, "Message to connected terminals (200 characters)", name, null, "text", null, TRUE)
		if (H && H.stat == CONSCIOUS && H.can_use_hands() && H.z == z && within_reach(H, src))
			to_chat(H, "Delivered to [send_network_message(sanitize(message, 200))] terminals.")

/// Sends message to terminals on the network. Returns the number reached, or 0 if it cannot send.
/obj/structure/telecom/terminal/proc/send_network_message(message)
	if (!message || world.time < last_message + 20 || !operational())
		return 0
	last_message = world.time
	var/delivered = 0
	var/list/hearers = list()
	for (var/obj/structure/telecom/terminal/T in civ_telecom_devices)
		if (delivered >= 32)
			break
		if (T == src || istype(T, /obj/structure/telecom/terminal/data_lan) || !T.operational() || !civ_network_connected(T))
			continue
		delivered++
		for (var/mob/living/human/H in view(3, T))
			if (hearers.len >= 32)
				break
			if (!(H in hearers) && H.client && H.stat == CONSCIOUS)
				hearers |= H
				to_chat(H, "[T] displays: [message]")
	return delivered
