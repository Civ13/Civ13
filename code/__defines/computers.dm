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
