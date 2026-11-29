"""Reliable Windows headless Arcform replay; checks two independent rebuilds.

The explicit subprocess pipes avoid Arcform's stdout error under PowerShell
redirection. It still executes exactly `arcform.exe run mine_cart.jsonl`.
"""
import hashlib
import json
from pathlib import Path
import subprocess

HERE=Path(__file__).resolve().parent
OUT=HERE.parents[1]/'out/assets/arcform'
EXE=Path.home()/'AppData/Local/Arcform/current/arcform.exe'

def hashes():
    return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in
            [HERE/'mine_cart.arcform',OUT/'mine_cart.fbx']}

def main():
    results=[]
    for i in range(2):
        proc=subprocess.run([str(EXE),'run',str(HERE/'mine_cart.jsonl')],
                            stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)
        (OUT/f'rebuild_{i+1}_stdout.log').write_bytes(proc.stdout)
        (OUT/f'rebuild_{i+1}_stderr.log').write_bytes(proc.stderr)
        validation=json.loads(proc.stdout)
        if not validation['valid'] or validation['issues']: raise RuntimeError(validation)
        if b'ran 208 command(s)' not in proc.stderr: raise RuntimeError(proc.stderr.decode())
        results.append(dict(returncode=proc.returncode,validation=validation,sha256=hashes()))
    same=results[0]['sha256']==results[1]['sha256']
    report=dict(command=[str(EXE),'run',str(HERE/'mine_cart.jsonl')],runs=results,byte_identical=same)
    (OUT/'rebuild_verification.json').write_text(json.dumps(report,indent=2))
    if not same: raise RuntimeError('Rebuild bytes changed; inspect rebuild_verification.json')
    print('Two fresh Arcform runs: valid, byte-identical .arcform and FBX.')

if __name__=='__main__':main()
