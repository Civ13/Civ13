"""Prepare separately; launch only with a parent-issued exact-packet UTC lease."""
import argparse
import datetime as dt
import hashlib
import json
import re
import shutil
import subprocess
import time
from pathlib import Path

from guard_config import BINARIES, LIMITS, digest
# Compile checks follow the canonical compiler pin.
PINNED_BYOND = __import__('json').loads((__import__('pathlib').Path(__file__).resolve().parents[2] / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']

BASE = '75890d883190355e430f9958fd102864ee88429a'
# Files that hold the HUD code the probe runs. Their digests are recorded as evidence;
# check_inputs() decides whether the reviewed behaviour is still there.
PRODUCTION = ('civ13.dme', 'code/world.dm', 'code/_onclick/hud/base_screen_objects.dm',
              'code/game/mob/living/carbon/human/human_hud.dm',
              'code/game/mob/living/carbon/human/human_life.dm',
              'code/game/mob/living/carbon/human/human.dm', 'code/modules/organs/organ.dm',
              'code/game/mob/living/carbon/human/traits.dm', 'icons/mob/screen1_full.dmi')
ROOT = Path(__file__).resolve().parents[2]
BIN = Path('C:/Program Files (x86)/BYOND/bin')

def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, text=True).strip()

def proc_lines(source, signature):
    """One proc's statements, without comments or blank lines."""
    match = re.search(r'^' + re.escape(signature) + r'\n((?:[ \t].*\n|//.*\n|\n)*)', source, re.M)
    if not match:
        raise ValueError('Missing reviewed HUD proc: ' + signature)
    lines = (line.split('//', 1)[0].rstrip() for line in match[1].splitlines())
    return [line for line in lines if line.strip()]

def check_inputs(read=lambda name: (ROOT / name).read_text(encoding='utf-8')):
    """Refuse to probe HUD code that no longer works the way the probe assumes."""
    screen = read('code/_onclick/hud/base_screen_objects.dm')
    overlay = '/obj/screen/damageoverlay'
    expected = {
        # Redrawing the health half first is the ordering fault the probe reproduces.
        overlay + '/update_icon()': ['\toverlays.Cut()', '\tUpdateHealthState()', '\tunderlays.Cut()',
                                     '\tUpdateVisionState()', '\treturn'],
        overlay + '/process()': ['\tupdate_icon()', '\treturn'],
        # Blindness is the only thing that may draw the black underlay.
        overlay + '/proc/UpdateVisionState()': ['\tif (parentmob.eye_blind)', '\t\tunderlays |= list(blind_icon)'],
    }
    for signature, lines in expected.items():
        if proc_lines(screen, signature) != lines:
            raise ValueError('Changed reviewed HUD proc: ' + signature)
    if not any('H.damageoverlaytemp = FALSE' in line for line in proc_lines(screen, overlay + '/proc/UpdateHealthState()')):
        raise ValueError('Health redraw no longer consumes damageoverlaytemp')
    if '\tvar/global/image/blind_icon = image(\'icons/mob/screen1_full.dmi\', "blackimageoverlay")' not in proc_lines(screen, overlay):
        raise ValueError('Changed shared blindness image')
    life = proc_lines(read('code/game/mob/living/carbon/human/human_life.dm'), '/mob/living/human/handle_regular_hud_updates()')
    if life[:2] != ['\tfor (var/obj/screen/H in HUDprocess)', '\t\tH.process()']:
        raise ValueError('Changed HUD processing loop')
    tech = proc_lines(read('code/game/mob/living/carbon/human/human_hud.dm'), '/mob/living/human/create_HUDtech()')
    if tech[-3:] != ['\t\tif (HUD.process_flag)', '\t\t\tH.HUDprocess += HUD', '\treturn']:
        raise ValueError('Changed HUD registration')

def probe_include():
    return ('\n#define HUD_PINNED_BYOND_BUILD ' + PINNED_BYOND.split('.')[1]
            + '\n#include "tests/hud_visual/probe.dm"\n')

def prepare(out):
    if out.exists():
        raise RuntimeError('Fresh packet directory required')
    if git('diff', 'HEAD') or git('diff', '--cached'):
        raise RuntimeError('Commit the reviewed fixture before freezing')
    out.mkdir(parents=True)
    source = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
    world = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
    anchor = world.index('/world/New()')
    parent = world.index('\n\t..()', anchor)
    world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
    world = world.replace('/world/New()', '/world/proc/unused_hud_probe_startup()', 1)
    world = world.replace('/world/Topic(T, addr, master, key)', '/world/proc/unused_hud_probe_topic(T, addr, master, key)', 1)
    world_path = ROOT / '.hud_visual_world.dm'
    dme = ROOT / '.hud_visual_fixture.dme'
    if world_path.exists() or dme.exists():
        raise RuntimeError('Preserve existing generated inputs')
    world_path.write_text(world,encoding='utf-8')
    source = source.replace('code\\world.dm', world_path.name)
    source = re.sub(r'^#include\s+"[^"\n]+\.dmm"\s*$', '', source, flags=re.M)
    source += probe_include()
    dme.write_text(source,encoding='utf-8')
    generated = {str(p.relative_to(ROOT)): digest(p) for p in (dme,world_path)}
    harness = {str(p.relative_to(ROOT)): digest(p) for p in (ROOT/'tests/hud_visual').glob('*.py')}
    check_inputs()
    production = {name: digest(ROOT/name) for name in PRODUCTION}
    for name,expected in BINARIES.items():
        if digest(BIN/name) != expected:
            raise RuntimeError('Unexpected executable '+name)
    (out/'config').mkdir()
    (out/'config/config.txt').write_text('server_name Isolated HUD fixture\n')
    shutil.copytree(ROOT/'config/names',out/'config/names')
    packet = dict(head=git('rev-parse','HEAD'),base=BASE,root=str(ROOT),out=str(out),
                  generated=generated,harness=harness,production=production,
                  probe=digest(ROOT/'tests/hud_visual/probe.dm'),binaries=BINARIES,
                  commands=[[str(BIN/'DreamMaker.exe'),'-max_errors','0',str(dme)],
                            [str(BIN/'DreamDaemon.exe'),'.hud_visual_fixture.dmb','59474','-ip','127.0.0.1','-invisible','-close','-trusted','-log','runtime.log']],
                  limits=dict(shared_seconds=120,compile_seconds=75,compile_cpu_seconds=30,
                              runtime_seconds=30,runtime_cpu_seconds=10,cleanup_seconds=10,
                              compile_private_bytes=1024*1024**2,runtime_private_bytes=512*1024**2,
                              watcher_private_bytes=128*1024**2))
    (out/'packet.json').write_text(json.dumps(packet,indent=2)+'\n')
    print(json.dumps(dict(packet=str(out/'packet.json'),sha256=digest(out/'packet.json'),head=packet['head'])))

def execute(out, grant):
    p=json.loads((out/'packet.json').read_text(encoding='utf-8'))
    g=json.loads(grant.read_text(encoding='utf-8'))
    now=dt.datetime.now(dt.timezone.utc)
    if g['packet_sha256'] != digest(out/'packet.json') or g['head'] != p['head'] or not g['exclusive_blackout_only']:
        raise RuntimeError('Exact parent lease mismatch')
    if not dt.datetime.fromisoformat(g['start_utc']) <= now <= dt.datetime.fromisoformat(g['end_utc']):
        raise RuntimeError('Outside parent UTC launch window')
    if git('rev-parse','HEAD') != p['head'] or git('diff','HEAD'):
        raise RuntimeError('Frozen source changed')
    for group in ('generated','harness','production'):
        for path,expected in p[group].items():
            if digest(ROOT/path) != expected:
                raise RuntimeError('Frozen input changed '+path)
    if digest(ROOT/'tests/hud_visual/probe.dm') != p['probe']:
        raise RuntimeError('Probe changed')
    with (out/'USED').open('x') as f:
        f.write(now.isoformat())
    from windows import Adapter
    a=Adapter()
    report=dict(head=p['head'],packet_sha256=digest(out/'packet.json'),start_utc=now.isoformat(),phases=[])
    start=time.monotonic()
    try:
        a.preflight(LIMITS)
        a.open()
        for index,phase in enumerate(('compile','runtime')):
            if dt.datetime.now(dt.timezone.utc) > dt.datetime.fromisoformat(g['end_utc']):
                raise RuntimeError('Parent launch window expired before phase spawn')
            if phase=='runtime':
                stdout=(out/'compile.stdout.log').read_text(errors='replace')
                stderr=(out/'compile.stderr.log').read_text(errors='replace')
                if '0 errors, 0 warnings' not in stdout+stderr or PINNED_BYOND not in stdout+stderr:
                    raise RuntimeError('Pinned warning-free compile not established')
                for suffix in ('.dmb','.rsc'):
                    shutil.copy2(ROOT/('.hud_visual_fixture'+suffix),out/('.hud_visual_fixture'+suffix))
                # Tighten the same owned Job for the sequential runtime phase.
                import ctypes as c
                from windows import JobLimits
                limits=JobLimits()
                limits.basic.flags=0x2000|0x8|0x100
                limits.basic.active=1
                limits.process_memory=p['limits']['runtime_private_bytes']
                a.check(a.k.SetInformationJobObject(a.job,9,c.byref(limits),c.sizeof(limits)))
            process=a.launch(p['commands'][index], ROOT if index==0 else out, out,phase)
            identity=a.identity(process)
            row=dict(phase=phase,identity=identity,samples=[])
            report['phases'].append(row)
            print(json.dumps(dict(started=phase,identity=identity)),flush=True)
            phase_start=time.monotonic()
            while not a.exited(process):
                sample=a.sample(process)
                sample['elapsed']=time.monotonic()-phase_start
                sockets=a.sockets(process)
                sample['sockets']=sockets
                row['samples'].append(sample)
                if any(s['state']=='listen' and (s['address']!='127.0.0.1' or s['port']!=59474) for s in sockets):
                    raise RuntimeError('Unexpected owned listener')
                if index==1 and (out/'entered.txt').exists() and any(s['state']=='listen' for s in sockets):
                    raise RuntimeError('Port closure not established after fixture entry')
                if (sample['elapsed']>p['limits'][phase+'_seconds'] or sample['cpu_seconds']>p['limits'][phase+'_cpu_seconds'] or
                    sample['private_bytes']>p['limits'][phase+'_private_bytes'] or sample['watcher_private_bytes']>128*1024**2 or
                    time.monotonic()-start>110):
                    raise RuntimeError('Owned resource/shared deadline exceeded')
                time.sleep(.05)
            row['final']=a.finish(process)
            row['elapsed']=time.monotonic()-phase_start
            if (row['final']['exit_code'] or row['final']['active_processes'] or
                row['final']['cpu_seconds']>p['limits'][phase+'_cpu_seconds'] or
                row['elapsed']>p['limits'][phase+'_seconds'] or time.monotonic()-start>110):
                raise RuntimeError('Phase did not exit successfully')
        result=(out/'result.txt').read_text(encoding='utf-8')
        logs='\n'.join(f.read_text(errors='replace') for f in out.glob('*.log'))
        if not result.startswith('PASS ') or any(s in logs for s in ('BUG:','UNEXPECTED','Runtime in','runtime error','Bad ref','FAIL ')):
            raise RuntimeError('Native result or diagnostic failure: '+result)
        report['result']=result
        report['pass']=True
    except BaseException as error:
        report['pass']=False
        report['error']=str(error)
        raise
    finally:
        report['cleanup']=a.cleanup(None,10)
        report['elapsed']=time.monotonic()-start
        (out/'receipt.json').write_text(json.dumps(report,indent=2)+'\n')
        print(json.dumps({k:report[k] for k in ('pass','cleanup','elapsed') if k in report}),flush=True)
        if not report['cleanup']['all_exited']:
            raise RuntimeError('Cleanup unconfirmed')

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--prepare',action='store_true')
    parser.add_argument('--grant',type=Path)
    args=parser.parse_args()
    if args.prepare:
        prepare(args.out)
    elif args.grant:
        execute(args.out,args.grant)
    else:
        parser.error('Explicit --prepare or parent-issued --grant required')
