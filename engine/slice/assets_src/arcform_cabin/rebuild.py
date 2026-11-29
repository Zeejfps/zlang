"""One fresh native replay, explicit Windows pipes. No QA or byte comparisons."""
import subprocess,sys
from pathlib import Path
sys.dont_write_bytecode=True
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
exe=Path.home()/'AppData/Local/Arcform/current/arcform.exe'
p=subprocess.run([str(exe),'run',str(src/'cabin.jsonl')],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
(out/'bridge_replay_stdout.log').write_bytes(p.stdout)
(out/'bridge_replay_stderr.log').write_bytes(p.stderr)
print('Fresh Arcform replay exit:',p.returncode)
if p.returncode: print(p.stderr.decode(errors='replace'))
sys.exit(p.returncode)
