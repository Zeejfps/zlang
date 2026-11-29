"""Replay v3 twice in fresh Arcform processes using explicit Windows pipes."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'out/assets/arcform_v3'
EXE = Path.home() / 'AppData/Local/Arcform/current/arcform.exe'

def hashes():
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
            for p in (HERE/'mine_cart.arcform', OUT/'mine_cart.fbx')}

def run(script, label):
    p = subprocess.run([str(EXE), 'run', str(HERE/script)],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
    (OUT/(label+'_stdout.log')).write_bytes(p.stdout)
    (OUT/(label+'_stderr.log')).write_bytes(p.stderr)
    return p

def main():
    initial = hashes() if (HERE/'mine_cart.arcform').exists() and (OUT/'mine_cart.fbx').exists() else None
    results = []
    for i in range(2):
        p = run('mine_cart.jsonl', 'rebuild_'+str(i+1))
        validation = json.loads(p.stdout)
        if not validation['valid'] or validation['issues']:
            raise RuntimeError(validation)
        results.append(dict(returncode=p.returncode, validation=validation, sha256=hashes()))
    report = dict(command=[str(EXE), 'run', str(HERE/'mine_cart.jsonl')],
                  original_mcp_sha256=initial, runs=results,
                  byte_identical=results[0]['sha256']==results[1]['sha256'],
                  matches_mcp=initial==results[0]['sha256'])
    (OUT/'rebuild_verification.json').write_text(json.dumps(report, indent=2))
    if not report['byte_identical']:
        raise RuntimeError('Independent replay bytes differ')
    for stage in ('before','after'):
        run('capture_'+stage+'.jsonl', 'capture_'+stage)
    print(json.dumps(report, indent=2))

if __name__ == '__main__':
    main()

