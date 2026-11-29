"""Arcform Windows pipe workaround; no modelling outside Arcform."""
import subprocess, sys
from pathlib import Path
sys.dont_write_bytecode = True
exe = Path.home() / 'AppData/Local/Arcform/current/arcform.exe'
p = subprocess.run([str(exe), 'run', sys.argv[1]], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
print(p.stdout.decode(errors='replace'))
print(p.stderr.decode(errors='replace'), file=sys.stderr)
sys.exit(p.returncode)
