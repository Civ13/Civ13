"""Test only owned listeners and reserved documentation addresses, before BYOND."""
import ipaddress
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys

TCP = socket.SOCK_STREAM
UDP = socket.SOCK_DGRAM


def normalized(ranges):
    nets = []
    for value in ranges:
        if "-" in value:
            lo, hi = map(ipaddress.ip_address, value.split("-"))
            nets.extend(ipaddress.summarize_address_range(lo, hi))
        else:
            nets.append(ipaddress.ip_network(value))
    return {str(net) for version in (4, 6) for net in
            ipaddress.collapse_addresses(n for n in nets if n.version == version)}


def complete_policy(ranges):
    wanted = []
    for network, local in (("0.0.0.0/0", "127.0.0.0/8"), ("::/0", "::1/128")):
        wanted.extend(ipaddress.ip_network(network).address_exclude(ipaddress.ip_network(local)))
    return normalized(ranges) == set(map(str, wanted))


def trial(exe, addr, protocol, owner, index):
    ip = ipaddress.ip_address(addr.split("%")[0])
    kind = TCP if protocol == "tcp" else UDP
    token = secrets.token_hex(16)
    with socket.socket(socket.AF_INET6 if ip.version == 6 else socket.AF_INET, kind) as sink:
        # Scoped IPv6 literals retain the interface index through getaddrinfo.
        if owner:
            target = socket.getaddrinfo(addr, 0, sink.family, kind, 0, socket.AI_NUMERICHOST)[0][4]
            sink.bind(target)
            port = sink.getsockname()[1]
            if kind == TCP:
                sink.listen(1)
        else:
            port = 49152 + secrets.randbelow(16384)
        received = False
        with subprocess.Popen([exe, addr, str(port), protocol, token],
                              stdout=subprocess.PIPE, text=True) as child:
            try:
                output = child.communicate(timeout=3)[0].strip()
            except subprocess.TimeoutExpired:
                child.kill()
                child.communicate()
                output = "timeout"
            if child.returncode and output != "timeout":
                raise ValueError("Witness exited unexpectedly")
            pid = child.pid
        if owner:
            sink.settimeout(0.4)
            try:
                if kind == TCP:
                    peer, _ = sink.accept()
                    with peer:
                        peer.settimeout(1)
                        chunks = bytearray()
                        while len(chunks) < len(token):
                            data = peer.recv(len(token) - len(chunks))
                            if not data:
                                break
                            chunks.extend(data)
                        received = chunks == token.encode()
                else:
                    received = sink.recv(128) == token.encode()
            except socket.timeout:
                pass
    label = "loopback" if ip.is_loopback else ("interface" if owner else "documentation")
    print(f"::notice title=Socket witness::{label}-{index} IPv{ip.version} {protocol} "
          f"sender={output} nonce_received={received}", flush=True)
    return dict(pid=pid, address=str(ip), port=port, protocol=6 if kind == TCP else 17,
                received=received, sent=output == "sent", denied=output == "10013",
                loopback=ip.is_loopback, family=ip.version, target=label)


def main():
    root = Path(os.environ["RUNNER_TEMP"]) / "civ13-smoke-witness"
    exe = root / "Civ13SocketWitness.exe"
    spec = json.loads((root / "network.json").read_text(encoding="utf-8-sig"))
    addresses = ["127.0.0.1", "::1", *spec["interfaces"]]
    if len(addresses) > 32:
        raise ValueError("Interface probe count exceeds the bounded run")
    filtered = sys.argv[1:] == ["filtered"]
    rows = [trial(exe, addr, protocol, True, index)
            for index, addr in enumerate(addresses) for protocol in ("tcp", "udp")]
    if not filtered:
        if not all(row["sent"] and row["received"] for row in rows):
            raise ValueError("Unfiltered local receiver control failed")
        return
    if not complete_policy(spec["ranges"]):
        raise ValueError("Effective remote-address coverage is incomplete")
    for r in rows:
        if r["loopback"] and not (r["sent"] and r["received"]):
            raise ValueError("Filtered positive loopback control failed")
        if not r["loopback"] and (r["received"] or not r["denied"]):
            raise ValueError("Non-loopback interface trial lacked an explicit local denial")
    if {r["family"] for r in rows if not r["loopback"]} != {4, 6}:
        raise ValueError("Missing non-loopback IPv4 or IPv6 interface control")
    rows.extend(trial(exe, addr, protocol, False, 0)
                for addr in ("192.0.2.1", "2001:db8::1") for protocol in ("tcp", "udp"))
    denied = [r for r in rows if not r["loopback"]]
    if not all(r["denied"] for r in denied):
        raise ValueError("Documentation-prefix trial lacked an explicit local denial")
    (root / "denials.json").write_text(json.dumps(denied))


if __name__ == "__main__":
    main()
