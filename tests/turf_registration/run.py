"""Check production turf registration, repeated constructors and replacement offline."""
import argparse
import pathlib
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--byond-bin', type=pathlib.Path, required=True)
a = p.parse_args()
root = pathlib.Path(__file__).resolve().parents[2]
source = (root / 'code/game/turfs/turf.dm').read_text()
registry = (root / 'code/game/turfs/turf_registry.dm').read_text()
body = source.split('/turf/proc/turf_base_new()\n', 1)[1].split('\n/turf/proc/initialize()', 1)[0]
with tempfile.TemporaryDirectory(prefix='civ13-turf-registration-') as folder:
    work = pathlib.Path(folder)
    dme = work / 'probe.dme'
    dme.write_text('''#define FALSE 0
#define TRUE 1
#define GAME_STATE_PLAYING 3
var/global/list/turfs = list()
var/global/list/new_turfs = list()
var/global/datum/ticker
var/global/ground_placing = FALSE // only streamed ground sets these two
var/global/datum/streamed_ground
var/global/persistence_saved_atom_construction = FALSE
/datum/var/current_state = 0
/turf/var/restoring = FALSE
/turf/var/light_power = 0
/turf/var/light_range = 0
/turf/var/has_opaque_atom = FALSE
/turf/proc/update_light()
/turf/proc/lighting_turf_init()
/turf/proc/levelupdate()
/turf/proc/calculate_window_coeff()
/turf/New()
	..()
	turf_base_new()
/turf/proc/turf_base_new()
''' + body + registry + '''
/turf/alternate
/world/OpenPort(port)
    if (port == "none") return ..(port)
    return 0
/world
    maxx = 32
    maxy = 32
/world/New()
    OpenPort("none")
    var/turf/T = locate(1,1,1)
    var/expected = world.maxx * world.maxy
    if (turfs.len != expected) CRASH("initial count")
    T.New()
    if (turfs.len != expected) CRASH("duplicate constructor")
    new /turf/alternate(T)
    if (turfs.len != expected) CRASH("replacement count")
    T = locate(1,1,1)
    if (!(T in turfs) || !turf_registry_has(T) || turf_registry_add(T)) CRASH("replacement membership")
    if (turf_registry_has(null) || !turf_registry_has(locate(world.maxx, world.maxy, 1))) CRASH("edge membership")
    turf_registry_remove(T)
    if (turf_registry_has(T) || !turf_registry_has(locate(2,1,1)) || !turf_registry_add(T) || !turf_registry_has(T)) CRASH("removal")
    text2file("PASS", "result.txt")
    shutdown()
''')
    result = subprocess.run([str(a.byond_bin / 'dm.exe'), str(dme)], cwd=work, capture_output=True, text=True)
    print(result.stdout)
    if result.returncode: raise SystemExit(result.returncode)
    try:
        result = subprocess.run([str(a.byond_bin / 'dd.exe'), 'probe.dmb', '-trusted', '-invisible', '-close', '-log', 'runtime.log'], cwd=work, capture_output=True, text=True, timeout=30)
    except subprocess.TimeoutExpired:
        print((work / 'runtime.log').read_text() if (work / 'runtime.log').exists() else 'No runtime log', flush=True)
        raise
    print((work / 'runtime.log').read_text() if (work / 'runtime.log').exists() else result.stdout)
    if not (work / 'result.txt').exists(): raise SystemExit('No passing runtime result')
    print((work / 'result.txt').read_text())
