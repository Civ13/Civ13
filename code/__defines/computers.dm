// Modular computers (code/modules/1713/computers/modular/).
// Module slots a chassis offers.
#define COMPUTER_SLOT_CPU "cpu"
#define COMPUTER_SLOT_DRIVE "drive"
#define COMPUTER_SLOT_MEDIA "media"
#define COMPUTER_SLOT_EXPANSION "expansion"

// Capabilities modules grant; programs list the ones they need.
#define COMPUTER_CAP_CPU "cpu"
#define COMPUTER_CAP_STORAGE "storage"
#define COMPUTER_CAP_MEDIA "media"
#define COMPUTER_CAP_PRINT "print"

// Saved file caps: characters per file body and name, files per medium.
// One KB of capacity holds 1,000 characters of names and text.
#define COMPUTER_FILE_MAX_CHARS 2500
#define COMPUTER_FILE_NAME_MAX 24
#define COMPUTER_FILES_PER_MEDIUM 40
#define COMPUTER_CHARS_PER_KB 1000
#define COMPUTER_PRINTER_MAX_PAPER 20

// Wired LAN (code/modules/1713/computers/modular/network.dm).
#define COMPUTER_SLOT_NET "net"
#define COMPUTER_CAP_NET "net"
// Most cable segments one network rebuild walks; a bigger network fails closed.
#define COMPUTER_LAN_MAX_SEGMENTS 2048
// Machines a network carries without a switch.
#define COMPUTER_LAN_FREE_HOSTS 2
#define COMPUTER_HOSTNAME_MAX 16
// Services a computer can host for its network.
#define COMPUTER_SERVICE_MAIL "mail"
#define COMPUTER_SERVICE_CHAT "chat"
#define COMPUTER_SERVICE_BOARD "board"
#define COMPUTER_SERVICE_TERMINALS "terminals"
// Saved service records on a drive (mail, board posts), and their caps.
#define COMPUTER_RECORDS_PER_DRIVE 200
#define COMPUTER_MAILBOXES_PER_SERVER 50
#define COMPUTER_BOARD_THREADS 20
#define COMPUTER_MAIL_SUBJECT_MAX 40
#define COMPUTER_MAIL_BODY_MAX 1000
#define COMPUTER_POST_BODY_MAX 600
#define COMPUTER_CHAT_LINE_MAX 200
#define COMPUTER_CHAT_SCROLLBACK 50
// Per key: one message every 2 seconds, 30 board posts an hour.
#define COMPUTER_SEND_DELAY (2 SECONDS)
#define COMPUTER_POSTS_PER_HOUR 30
// Terminal seats a timesharing host serves per processor tier.
#define COMPUTER_SEATS_PER_TIER 4

// 2013 desktops, laptops, routers and sites (phase 4).
#define COMPUTER_SLOT_POWER "power"
#define COMPUTER_SERVICE_WEB "web"
#define COMPUTER_SERVICE_MARKET "market"
#define COMPUTER_SERVICE_REGISTRY "registry"
// Networks one search crosses through routers, and hostnames a router's filter holds.
#define COMPUTER_ROUTER_NETWORKS 8
#define COMPUTER_ROUTER_FILTER_MAX 16
// Copper data cable segments a network carries before the signal fades unless
// a powered switch or router on it repeats it. Fibre segments do not count.
#define COMPUTER_COPPER_RUN 100
// Longest tunnel label a backbone router holds (backbone.dm).
#define COMPUTER_TUNNEL_MAX 12
// Microwave link dishes (microwave.dm): longest link, a dish's mast height in
// terrain levels above its tile, and how tall natural rock stands to a beam.
#define COMPUTER_MICROWAVE_RANGE 60
#define COMPUTER_MICROWAVE_MAST 2
#define COMPUTER_MICROWAVE_ROCK 3
// Drive files whose names start with this are a site's pages.
#define COMPUTER_WEB_PREFIX "WWW-"
#define COMPUTER_MARKET_ADS 40
#define COMPUTER_REGISTRY_ENTRIES 100
#define COMPUTER_REGISTRY_FIELD_MAX 40
#define COMPUTER_BATTERY_MAX 100

// Wireless, phones and the smart hub service (phase 5).
// Tiles an access point reaches on its own level, and wireless machines it serves.
#define COMPUTER_AP_RANGE 7
#define COMPUTER_AP_CLIENTS 8
// 2026 mesh access point: reach, clients, and the mesh hops it takes to find a cabled node.
#define COMPUTER_MESH_RANGE 11
#define COMPUTER_MESH_CLIENTS 16
#define COMPUTER_MESH_HOPS 4
// What a wireless signal loses on its way, on top of one per tile: each wall it
// passes by material, a shut door, each storey floor between the two ends.
// Natural rock stops it outright.
#define COMPUTER_SIGNAL_LIGHT 1
#define COMPUTER_SIGNAL_STONE 3
#define COMPUTER_SIGNAL_METAL 5
#define COMPUTER_SIGNAL_FLOOR 3
#define COMPUTER_SIGNAL_BLOCKED 1000
// Radio bounces: a signal walled off on the straight line may go round by open
// tiles, losing one more for the reflection. Searched only for radios reaching
// this far or less, so a cell tower's long reach never walks a big area.
#define COMPUTER_SIGNAL_BOUNCE_LOSS 1
#define COMPUTER_SIGNAL_BOUNCE_RANGE 12
// Seconds of a smartphone's battery each thing done in its apps costs.
#define COMPUTER_PHONE_ACTION_COST 5
// Smart hub access levels (code/modules/1713/smart_home.dm), also read by the
// computers' Smart Home program.
#define SMART_GUEST 0
#define SMART_RESIDENT 1
#define SMART_OWNER 2

// Modems over telephone lines (phase 6): most utility poles one dial walks.
#define COMPUTER_POLE_MAX 1024

// Region uplinks (phase 7): the relay channel mail rides, its body cap (an
// envelope holds 256 characters) and the outbound queue it shares.
#define COMPUTER_UPLINK_CHANNEL "data"
#define COMPUTER_UPLINK_BODY_MAX 200
#define COMPUTER_UPLINK_QUEUE_LIMIT 50

// Satellite data relays (phase 8): tiles a data relay satellite covers around
// its ground station; two relays link when their coverage overlaps.
#define COMPUTER_SAT_COVERAGE 50
