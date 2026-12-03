"""Check the opt-in transport wiring without opening a browser or server."""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def source(path):
    return (ROOT / path).read_text(encoding="utf-8-sig")


class RadioMusic(unittest.TestCase):
    def test_live_station_and_receiver_controls_admit_music(self):
        telecom = source("code/modules/1713/modern_telecom.dm")
        music = source("code/modules/1713/radio_music.dm")
        self.assertIn("civ_radio_music_service().open_receiver(src, H)", telecom)
        self.assertIn("civ_radio_music_service().prompt_track(src, H)", telecom)
        self.assertIn("H != S.presenter || !S.can_present(H)", music)
        self.assertIn("S.node_receiver_available(R)", music)
        self.assertIn("in view(3, R)", music)

    def test_game_master_file_contains_an_opt_in_catalogue_reader(self):
        self.assertIn(r'code\modules\1713\radio_music.dm', source("civ13.dme"))
        self.assertIn("config/radio-music.json", source(".gitignore"))
        sample = json.loads(source("config/radio-music.example.json"))
        self.assertEqual(sample["tracks"]["calibration-01"]["seconds"], 180)
        self.assertIn("CC0", sample["tracks"]["calibration-01"]["rights"])

    def test_explicit_equipment_and_disconnect_cleanup(self):
        lessons = source("code/modules/research_tree/node_broadcast.dm")
        client = source("code/modules/client/client_procs.dm")
        self.assertIn("civ_radio_music.equipment_interrupted(src)", lessons)
        self.assertIn("civ_radio_music.stop_station(src)", lessons)
        disconnect = client.split("/client/Del()", 1)[1].split("\n/", 1)[0]
        self.assertIn("if (radio_music_listener)\n\t\tradio_music_listener.close(FALSE)", disconnect)

    def test_window_close_retires_the_browser_and_audio(self):
        music = source("code/modules/1713/radio_music.dm")
        command = music.split("/client/verb/radio_music_close", 1)[1].split("\n/", 1)[0]
        self.assertIn("radio_music_listener.close()", command)
        close = music.split("/datum/civ_radio_music_listener/proc/close", 1)[1]
        self.assertLess(close.index("owner.radio_music_listener = null"), close.index("show_browse(owner, null,"))
