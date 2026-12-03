# Turret image refresh

With the pinned Linux BYOND binaries and `strace` available, run:

    python3 -B tests/turret_rendering/run.py --byond-bin "$BYOND_BIN" --output /new/evidence/directory

The runner extracts the production turret refresh and view-size procs. A small
native world uses an in-memory list for client images and a counter for attempted
writes to that list. The CGI run refuses player admission and socket creation.
The output directory holds the projected source, compile log, network trace and
JSON result. To compare against another checkout or source snapshot, pass
`--source-root /path/to/baseline`.

The probe replaces the images on one turret 32 times at the edge of the
preload window and refreshes a parked group 100 times. It checks publication
of boundary images on the first refresh, retirement on replacement and leaving
the viewport, camera pan and z transitions, visibility from the same and a
different turret vehicle, the buckled look exception, and reset of the image
sink. The offline suite checks the normal human Life call and login reset.

The image list counts are server-side publication attempts through the probe's
replacement transport. The probe does not capture client traffic, server tick
cost, Dream Seeker pixels, pointer targets or frame timings.
