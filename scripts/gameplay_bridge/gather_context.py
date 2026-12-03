"""Reviewed first-gather conditional source projection; never executes DM.

Restricted to two known conditional symbols. Not a general DM preprocessor.
Whole-file disabled hashes bind master10d264e5 plus the explicit physical
stationary-wait change, grass busy-admission guard and call-local mining work
images. The shared wait tracks repeat-lock ownership and hands elapsed workload
back to its caller for settlement, including mining error cleanup. The
projection includes player takeover guards and distinguishes bridge actions
from human input. These checks verify source projections.
"""
import hashlib
import re

FEATURE = "CIV13_GAMEPLAY_BRIDGE"
MARKER = "CIV13_GAMEPLAY_WAIT_GUARDS"
PATHS = ("code/_helpers/mobs.dm", "code/game/turfs/floor_attackby.dm",
         "code/modules/gameplay_bridge/bridge.dm", "code/modules/gameplay_bridge/mechanics.dm")
DISABLED_SHA256 = {
 PATHS[0]: "3c2ca704b1bc5a50e20fc3dcf7cab23b5186389c9c508454b921b81eb294d82f",
 PATHS[1]: "14f112aad553f4b4423ac9b122061b6d99083d30bd920bd221f73748e9902206",
 PATHS[2]: "6cb65dbca2363db5b9cf200e9719dbff34861819c9753b99da8a8da9cdd2aae2",
 PATHS[3]: "95c1f401ed1728e2257b0220c0b4ae9895cfcca817bfb347d07cb945d2a87b02",
}
CLIENT_FILES = ("code/modules/client/client_procs.dm", "code/modules/client/movement.dm")


def isolate_client_new(source):
    """Remove one actual entry method; the fixture supplies one denied New."""
    pattern = r"(?ms)^/client/New\([^\n]*\)\n.*?(?=^/(?!/)|\Z)"
    if len(re.findall(r"(?m)^/client/New\(", source)) != 1:
        raise ValueError("client entry isolation drift")
    result, count = re.subn(pattern, "", source, count=1)
    if count != 1 or re.search(r"(?m)^/client/New\(", result):
        raise ValueError("client entry removal failed")
    return result

def project(source, symbols):
    """Restricted conditional projector, NOT DM/macro expansion or includes.

    Only two known object symbols/ifdef/ifndef/else/endif are interpreted.
    Nonconditional text, includes and unrelated defines remain byte-for-byte.
    Unsupported conditional syntax fails rather than guessing.
    """
    defined = set(symbols); stack = []; active = True; output = []
    for line in source.splitlines(True):
        op = line.strip().split()
        if op and op[0] in ('#ifdef', '#ifndef'):
            if len(op) != 2 or op[1] not in (FEATURE, MARKER): raise ValueError('unknown condition')
            condition = op[1] in defined
            if op[0] == '#ifndef': condition = not condition
            stack.append((active, condition, False)); active = active and condition
        elif op and op[0] == '#else':
            if len(op)!=1 or not stack or stack[-1][2]: raise ValueError('invalid else')
            parent, condition, _ = stack[-1];stack[-1]=(parent,condition,True)
            active = parent and not condition
        elif op and op[0] == '#endif':
            if len(op)!=1 or not stack: raise ValueError('invalid endif')
            active = stack.pop()[0]
        elif op and op[0] in ('#if', '#elif', '#undef'):
            raise ValueError('unsupported directive')
        elif op and op[0] == '#define' and len(op)>1 and op[1] in (FEATURE, MARKER):
            if len(op)!=2: raise ValueError('valued feature macro')
            if active: defined.add(op[1])
        elif active:
            output.append(line)
    if stack: raise ValueError('unclosed condition')
    return ''.join(output), defined

def verify_disabled(files):
    for path, expected in DISABLED_SHA256.items():
        actual = hashlib.sha256(project(files[path], set())[0].encode()).hexdigest()
        if actual != expected:
            raise ValueError("disabled whole-file projection drift: " + path)
