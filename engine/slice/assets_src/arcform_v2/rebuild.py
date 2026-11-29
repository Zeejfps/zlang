"""Replay the native command log in fresh Arcform processes with Windows pipes."""
import hashlib
import json
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1]/'out/assets/arcform_v2'
EXE = Path.home()/'AppData/Local/Arcform/current/arcform.exe'

def hashes():
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in
            [HERE/'mine_cart.arcform', OUT/'mine_cart.fbx']}

def main():
    initial = hashes() if (HERE/'mine_cart.arcform').exists() and (OUT/'mine_cart.fbx').exists() else None
    results = []
    for i in range(2):
        proc = subprocess.run([str(EXE), 'run', str(HERE/'mine_cart.jsonl')],
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
        (OUT/f'rebuild_{i+1}_stdout.log').write_bytes(proc.stdout)
        (OUT/f'rebuild_{i+1}_stderr.log').write_bytes(proc.stderr)
        validation = json.loads(proc.stdout)
        if not validation['valid'] or validation['issues']:
            raise RuntimeError(validation)
        results.append(dict(returncode=proc.returncode, validation=validation, sha256=hashes()))
    same = results[0]['sha256'] == results[1]['sha256']
    report = dict(command=[str(EXE), 'run', str(HERE/'mine_cart.jsonl')],
                  original_mcp_sha256=initial, runs=results, byte_identical=same,
                  matches_mcp=initial == results[0]['sha256'])
    (OUT/'rebuild_verification.json').write_text(json.dumps(report, indent=2))
    if not same:
        raise RuntimeError('Independent rebuild bytes differ')
    proc = subprocess.run([str(EXE), 'run', str(HERE/'capture_arcform.jsonl')],
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
    (OUT/'capture_stdout.log').write_bytes(proc.stdout)
    (OUT/'capture_stderr.log').write_bytes(proc.stderr)
    print(json.dumps(report, indent=2))

if __name__ == '__main__':
    main()
