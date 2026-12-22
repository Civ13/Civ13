#!/usr/bin/env python3
"""Stands in for savestream_helper on a slow disk: answers writes and finish late, or never.

    slow_helper.py write <file>     the file name holds the delay in seconds: "x.delay-0.5", "x.delay-stuck"
"""
import re
import sys
import time

delay = re.search(r"delay-(stuck|[\d.]+)", sys.argv[2])[1]


def reply(text):
    data = text.encode()
    sys.stdout.buffer.write(len(data).to_bytes(4, "little") + data)
    sys.stdout.buffer.flush()


while len(head := sys.stdin.buffer.read(5)) == 5:
    op = chr(head[0])
    sys.stdin.buffer.read(int.from_bytes(head[1:], "little"))
    if op in "WF":
        time.sleep(600 if delay == "stuck" else float(delay))
    reply('{"published":1}' if op == "F" else "OK")
    if op == "Q":
        break
