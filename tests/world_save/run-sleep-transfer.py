"""Stage or run the frozen protected-sleep fixture with real buckling and native persistence."""
import argparse
import importlib.util
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('cross_level_runner', Path(__file__).with_name('run-cross-level.py'))
BASE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BASE)

# Buckling links are lazy fields in the game; the fixture saves them as plain ones.
LAZY_FIELDS = '''
#define SET_LAZY(field, value) field = value
#define SET_LAZY_ON(owner, field, value) owner.field = value
'''
# The probe has no creature index: forceMove() only tells it where a mob went.
MOVEMENT_FIELDS = '''
#define isliving(A) istype(A, /mob/living)
/proc/npc_spatial_index_mob(mob/living/M)
	return
/proc/npc_spatial_unindex_mob(mob/living/M)
	return
'''
HELPERS = (
    '/mob/living/human/proc/release_protected_sleep_buckle',
    '/mob/living/human/proc/enter_protected_sleep',
    '/mob/living/human/proc/complete_protected_wakeup',
)
LEGACY_HELPERS = 'tests/world_save/sleep_transfer_fixture/legacy_sleep_helpers.dm'
MOVEMENT_HELPERS = ('/proc/persistence_live_contents', '/proc/persistence_movement_allowed',
                    '/atom/movable/proc/forceMove', '/atom/movable/proc/clear_throw_launch')
BUCKLING = ('/obj/proc/buckle_mob', '/obj/proc/unbuckle_mob', '/obj/proc/post_buckle_mob')
CASES = ('normal', 'legacy-wake', 'unrelated-occupant', 'refused-unbuckle', 'busy',
         'busy-recheck', 'moved-origin', 'refused-move', 'invalid-return',
         'inventory-busy', 'inventory-move', 'inventory-rebuckle', 'legacy-save', 'disk',
         'diagnostic-cross-level', 'diagnostic-chain', 'diagnostic-duplicate', 'diagnostic-null-frame')
MINIMUM_CHECKS = dict(zip(CASES, (14, 7, 10, 10, 10, 9, 7, 9, 7, 7, 7, 8, 11, 16, 30, 40, 20, 12)))
RECORD_PROC = '/map_storage/proc/record_save_reference_failure'
PRESENTATION_DEFAULT = '#ifndef CIV13_ROOT_TREE_PRESENTATION\n#define CIV13_ROOT_TREE_PRESENTATION 1\n#endif\n'
CONTROLS = {
    'old-bed': ('disk', 'FAIL: protected sleeper kept its distant bed link'),
    'persistence-gate': ('busy', 'FAIL: entry moved during persistence'),
    'other-occupant': ('unrelated-occupant', 'FAIL: stale sleep pointer unbuckled a different occupant'),
    'wake-actor': ('normal', 'FAIL: wake helper moved the wrong actor'),
    'move-rollback': ('refused-move', 'FAIL: failed relocation committed sleep protection'),
    'inventory-gate': ('inventory-busy', 'FAIL: inventory callback bypassed transfer revalidation'),
    'diagnostic-record': ('diagnostic-cross-level', 'FAIL: cross-level failure record missing'),
}


def mutate(source, control):
    if not control or control == 'diagnostic-record':
        return source
    if control == 'old-bed':
        body = BASE.extract_proc(source, HELPERS[0])
        source = BASE.replace_once(source, body, HELPERS[0] + '()\n\treturn TRUE\n', 'old-bed release control')
        return BASE.replace_once(source, 'inducedSSD || buckled || !return_turf || !sleep_turf || get_turf(src) != return_turf',
                                 'inducedSSD || !return_turf || !sleep_turf || get_turf(src) != return_turf', 'old-bed revalidation control')
    if control == 'persistence-gate':
        # All six pre-hook and post-hook gates are removed only in this projection.
        before = 'persistence_sleep_transfer_blocked() || '
        if source.count(before) != 5:
            raise RuntimeError('Persistence control requires all five exact source gates')
        after_transfer = ' || persistence_sleep_transfer_blocked())\n'
        if source.count(after_transfer) != 1:
            raise RuntimeError('Persistence control requires one exact post-transfer gate')
        return source.replace(before, '').replace(after_transfer, ')\n')
    before, after = {
        'other-occupant': ('\tif (seat.buckled_mob != src)\n\t\treturn FALSE\n', ''),
        'wake-actor': ('\tforceMove(return_turf)\n', '\tsleep_decoy.forceMove(return_turf)\n'),
        # Keep rollback locals referenced: constant FALSE is optimized away and
        # correctly rejected by the zero-warning native compiler contract.
        'move-rollback': ('\tif (!sleep_turf || get_turf(src) != sleep_turf)\n', '\tif (cross_case == "never-selected")\n'),
        'inventory-gate': ('\tif (persistence_sleep_transfer_blocked() || inducedSSD || buckled || !return_turf || !sleep_turf || get_turf(src) != return_turf)\n', '\tif (FALSE)\n'),
    }[control]
    return BASE.replace_once(source, before, after, 'sleep mutation control')


def omit_record(source):
    body = BASE.extract_proc(source, RECORD_PROC)
    header = body.splitlines()[0]
    return BASE.replace_once(source, body, header + '\n\treturn\n', 'diagnostic-record control')


def presentation_default(source):
    if source.count(PRESENTATION_DEFAULT) != 1:
        raise RuntimeError('Expected exactly one enabled production presentation default')
    return PRESENTATION_DEFAULT


def prepare(output, control=None, root=ROOT):
    receipt = BASE.prepare(output, root=root)
    output = Path(output)
    receipt.update(scope=__doc__, negative_control=control,
                   actual_client_timing_verified=False, full_gameplay_verified=False)
    if control == 'diagnostic-record':
        path = output / 'functions.dm'
        path.write_text(omit_record(path.read_text(encoding='utf-8')), encoding='utf-8')
    for relative, target, paths in (
        ('code/game/mob/living/carbon/human/human_helpers.dm', 'sleep_helpers.dm', HELPERS),
        ('code/game/objects/buckling.dm', 'buckling.dm', BUCKLING),
        ('code/game/atoms_movable.dm', 'force_move.dm', MOVEMENT_HELPERS),
    ):
        raw = (root / relative).read_bytes()
        if target == 'sleep_helpers.dm':
            # Only the buckle release is still production code; the removed
            # teleport helpers come from their frozen historical fixture.
            legacy = (root / LEGACY_HELPERS).read_bytes()
            receipt['source_sha256'][LEGACY_HELPERS] = BASE.sha(legacy)
            projected = '\n'.join(BASE.extract_proc((raw if path == HELPERS[0] else legacy).decode('utf-8-sig'), path) for path in paths)
        else:
            projected = '\n'.join(BASE.extract_proc(raw.decode('utf-8-sig'), path) for path in paths)
        receipt['source_sha256'][relative] = BASE.sha(raw)
        receipt['source_projections'][target] = {'source': relative, 'procedures': paths,
                                                 'unmodified_sha256': BASE.sha(projected.encode())}
        if target == 'sleep_helpers.dm':
            projected = mutate(projected, control)
            # Physical-zone helper is a production projection, outside the
            # existing three-helper mutation/control contract.
            projected += BASE.extract_proc(raw.decode('utf-8-sig'), '/proc/is_protected_sleep_location')
        (output / target).write_text(projected, encoding='utf-8')
    cross = (output / 'cross_level_probe.dm').read_text(encoding='utf-8')
    if cross.count('/world/New()\n') != 1:
        raise RuntimeError('Expected one cross-level startup adapter')
    (output / 'cross_level_probe.dm').write_text(cross[:cross.index('/world/New()\n')], encoding='utf-8')
    raw = (root / 'tests/world_save/sleep_transfer_probe.dm').read_bytes()
    receipt['source_sha256']['tests/world_save/sleep_transfer_probe.dm'] = BASE.sha(raw)
    (output / 'sleep_transfer_probe.dm').write_bytes(raw)
    environment = (output / 'probe.dme').read_text(encoding='utf-8')
    visibility = 'code/modules/visibility/los_context.dm'
    raw = (root / visibility).read_bytes()
    default = presentation_default(raw.decode('utf-8-sig'))
    receipt['source_sha256'][visibility] = BASE.sha(raw)
    receipt['source_projections']['presentation_default'] = {'source': visibility, 'sha256': BASE.sha(default.encode())}
    # The cross-level fixture disables tree presentation; replace its adapter
    # with the actual enabled default plus fixture-only observation hooks.
    shared = '// Fixture-only opt-out: this serializer probe does not model tree presentation.\n#define CIV13_ROOT_TREE_PRESENTATION 0\n'
    if environment.count(shared) > 1:
        raise RuntimeError('Expected at most one shared presentation default')
    environment = default + environment.replace(shared, '', 1)
    environment += LAZY_FIELDS + MOVEMENT_FIELDS
    environment += '\n' + '\n'.join(f'#include "{name}"' for name in (
        'sleep_helpers.dm', 'buckling.dm', 'force_move.dm', 'sleep_transfer_probe.dm')) + '\n'
    (output / 'probe.dme').write_text(environment, encoding='utf-8')
    BASE.refresh_receipt(output, receipt)
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--prepare-only', action='store_true')
    mode.add_argument('--compile-only', action='store_true')
    mode.add_argument('--run-native', action='store_true', help='Requires maintainer approval; launches trusted DreamDaemon')
    parser.add_argument('--byond-bin', type=Path)
    parser.add_argument('--byond-archive', type=Path)
    parser.add_argument('--case', choices=CASES, action='append')
    parser.add_argument('--negative-control', choices=tuple(CONTROLS))
    args = parser.parse_args()
    if not args.prepare_only and not args.byond_bin:
        parser.error('--byond-bin is required for native compilation/execution')
    if args.negative_control and args.case:
        parser.error('Each control selects its exact intended assertion')
    if args.byond_archive and (not args.run_native or args.case):
        parser.error('Current runtime admits only the selected sleep CI cases')
    runtime = BASE.selected_runtime(args.byond_bin, args.byond_archive)
    output = Path(tempfile.mkdtemp(prefix='civ13-sleep-transfer-'))
    receipt = prepare(output, args.negative_control)
    cases, expected = args.case or CASES, {}
    if args.negative_control:
        case, result = CONTROLS[args.negative_control]
        cases, expected = (case,), {case: result}
    minimum = MINIMUM_CHECKS.copy()
    if args.negative_control:
        minimum[cases[0]] = {'old-bed': 4, 'persistence-gate': 5, 'other-occupant': 7,
                             'wake-actor': 12, 'move-rollback': 5, 'inventory-gate': 5,
                             'diagnostic-record': 9}[args.negative_control]
    receipt.update(cases=list(cases), expected_results=expected, minimum_checks=minimum)
    BASE.refresh_receipt(output, receipt)
    print(f'Retained evidence: {output}', flush=True)
    if not args.prepare_only:
        if runtime: BASE.native(output, args.byond_bin, cases, receipt, expected, args.compile_only, runtime=runtime)
        else: BASE.native(output, args.byond_bin, cases, receipt, expected, args.compile_only)


if __name__ == '__main__':
    main()
