"""Run a staged door fixture and check its native verdict and assertion count."""
import json
import subprocess


def run_door_probe(daemon, work, expected_checks):
    process = subprocess.run([str(daemon), 'civ13.dmb', 'none', '-ip', '127.0.0.1',
                              '-close', '-trusted', '-invisible'],
                             cwd=work, capture_output=True, timeout=300)
    if process.returncode:
        print(f'FAIL: DreamDaemon exited with status {process.returncode}')
        return 1

    try:
        result = (work / 'result.txt').read_text(encoding='utf-8').strip()
        if result != 'PASS':
            raise ValueError(result or 'empty result.txt')
        receipt = json.loads((work / 'receipt.json').read_text(encoding='utf-8'))
        if (not isinstance(receipt, dict) or receipt.get('checks') != expected_checks
                or receipt.get('error', 'missing') is not None):
            raise ValueError(f'Expected {expected_checks} completed checks without an error, got {receipt!r}')
    except (ValueError, OSError) as error:
        print(f'FAIL: {error}')
        return 1

    print('PASS', json.dumps(receipt))
    return 0
