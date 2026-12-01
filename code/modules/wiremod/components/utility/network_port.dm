// The circuit bridge (modern computers phase 4): a circuit on data cable talks
// to other circuits on the same network by name. Ports register themselves
// in the modular computers' one runtime table (computer_lan_state["ports"]),
// so a send looks through live ports, never the map.
/obj/item/circuit_component/network_port
	name = "network port component"
	display_name = "Network Port"
	category = "Utility"
	desc = "Sends a line of text to the Network Port called Target on another circuit on the same data cable network, and receives lines sent to Name here. The circuit must stand on data cable. Lines are cut to 200 characters and one port sends at most once every 2 seconds."

	var/datum/port/input/name_input
	var/datum/port/input/target_input
	var/datum/port/input/message_input
	var/datum/port/input/send_input
	var/datum/port/output/received_output
	var/datum/port/output/sender_output
	var/datum/port/output/received_signal
	var/tmp/last_send = null

/obj/item/circuit_component/network_port/populate_ports()
	name_input = add_input_port("Name", PORT_TYPE_STRING)
	target_input = add_input_port("Target", PORT_TYPE_STRING)
	message_input = add_input_port("Message", PORT_TYPE_STRING)
	send_input = add_input_port("Send", PORT_TYPE_SIGNAL, trigger = PROC_REF(send_line))
	received_output = add_output_port("Received", PORT_TYPE_STRING)
	sender_output = add_output_port("Sender", PORT_TYPE_STRING)
	received_signal = add_output_port("Received signal", PORT_TYPE_SIGNAL)
	var/list/ports = computer_lan_table("ports")
	ports |= src

/obj/item/circuit_component/network_port/Destroy()
	if (computer_lan_state && computer_lan_state["ports"])
		var/list/ports = computer_lan_state["ports"]
		ports -= src
	return ..()

/// Returns the cleaned hostname set on the name input.
/obj/item/circuit_component/network_port/proc/port_name()
	return computer_clean_hostname(name_input.value)

/// Returns the LAN network at the circuit's location, or null.
/obj/item/circuit_component/network_port/proc/port_network()
	return computer_lan_network_at(get_turf(parent))

/// Sends the message input to the target host on the local network, rate limited.
/obj/item/circuit_component/network_port/proc/send_line(datum/port/input/input)
	if (!parent || (!isnull(last_send) && world.time < last_send + COMPUTER_SEND_DELAY))
		return
	var/datum/data_network/N = port_network()
	var/target = computer_clean_hostname(target_input.value)
	var/text = computer_clean_text(message_input.value, COMPUTER_CHAT_LINE_MAX)
	if (!N || !length(target) || !length(text))
		return
	last_send = world.time
	var/sender = port_name()
	for (var/obj/item/circuit_component/network_port/P in computer_lan_table("ports"))
		if (P != src && !QDELETED(P) && P.parent && P.port_name() == target && P.port_network() == N)
			P.receive_line(sender, text)

/// Outputs the sender and text of a received line and fires the received signal.
/obj/item/circuit_component/network_port/proc/receive_line(sender, text)
	sender_output.set_output(sender)
	received_output.set_output(text)
	received_signal.set_output(COMPONENT_SIGNAL)
