"""Check the normal driver memory store using observations emitted by DreamDaemon."""

import json
from pathlib import Path
import subprocess
import sys
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools/agent-control'))
from memory import CharacterMemory, observation_scope


def load_memory(observation, directory, port):
    client = SimpleNamespace(host='127.0.0.1', port=port)
    scope = observation_scope(client, observation or {})
    if scope is None:
        raise ValueError('Native managed observation has no durable memory identity')
    return CharacterMemory.load_scoped(observation['self']['name'], directory, scope)


def save_local_memory(memory, observation, label):
    if memory.data['facts'] or memory.data['sites']:
        raise ValueError("A different scope read another scope's local memory")
    memory.observe(observation)
    if not memory.data['sites']:
        raise ValueError('Native observation did not record its local site')
    memory.remember(label)
    memory.save()


def verify_local_memory(memory, label):
    if memory.data['facts'] != [label] or not memory.data['sites']:
        raise ValueError('Same scope failed to restore its local memory')


def check_disk_memory(evidence, first, second, *, same_life, port=1771):
    before, after = [json.loads((evidence / filename).read_text(encoding='utf-8'))
                     for filename in (first, second)]
    directory = evidence / 'driver-memory'
    memory = load_memory(before, directory, port)
    label = 'An observation from the original life'
    save_local_memory(memory, before, label)
    restarted = load_memory(after, directory, port)
    if same_life:
        if restarted.path != memory.path or restarted.data['sites'] != memory.data['sites']:
            raise ValueError('A cold game and driver restart lost regional observations for the same life')
        subprocess.run([sys.executable, '-B', str(Path(__file__).resolve()), str(evidence / second),
                        str(directory), str(port), label], check=True, timeout=20)
        alternatives = ['replacement-worker-observation.json', 'sibling-slot-observation.json',
                        'another-realm-observation.json']
        separate = [json.loads((evidence / filename).read_text(encoding='utf-8')) for filename in alternatives]
        paths = {memory.path}
        identities = {after['memory_identity']['character']}
        for observation in separate:
            tested = load_memory(observation, directory, port)
            identity = observation['memory_identity']['character']
            if identity in identities or tested.path in paths or tested.data['facts'] or tested.data['sites']:
                raise ValueError("A worker, slot or realm read another scope's memory")
            paths.add(tested.path)
            identities.add(identity)
    elif restarted.path == memory.path or restarted.data['facts'] or restarted.data['sites']:
        raise ValueError("A new life in the same slot read the old life's memory")
    verify_local_memory(load_memory(before, directory, port), label)
    print('PASS managed memory ' + ('after cold restart' if same_life else 'starts fresh on re-entry'), flush=True)


if __name__ == '__main__':
    observation_path, memory_directory, port, fact = sys.argv[1:]
    observation = json.loads(Path(observation_path).read_text(encoding='utf-8'))
    verify_local_memory(load_memory(observation, memory_directory, int(port)), fact)
