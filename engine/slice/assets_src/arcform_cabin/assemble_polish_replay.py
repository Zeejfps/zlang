"""Append successful native polish commands to the preserved complete replay."""
import json
from pathlib import Path
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
old=[json.loads(l) for l in (out/'before_polish/cabin.jsonl').read_text().splitlines() if l.strip()]
old=[c for c in old if c.get('query')!='doc.validate' and c.get('command')!='file.export_fbx' and not(c.get('command')=='doc.save_as' and c['args']['path'].endswith('/cabin.arcform'))]
edits=[json.loads(l) for l in (src/'polish_edits.jsonl').read_text().splitlines() if l.strip()]
(src/'cabin.jsonl').write_text(''.join(json.dumps(c,separators=(',',':'))+'\n' for c in old+edits),encoding='utf-8')
