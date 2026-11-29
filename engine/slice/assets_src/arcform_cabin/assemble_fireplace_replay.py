"""Append native command edits to the preserved pre-fireplace command stream."""
import json
from pathlib import Path
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
old=[json.loads(x) for x in (out/'before_fireplace/cabin.jsonl').read_text().splitlines() if x]
old=[r for r in old if r.get('query')!='doc.validate' and r.get('command')!='file.export_fbx' and not (r.get('command')=='doc.save_as' and r['args']['path'].endswith('/cabin.arcform'))]
edits=[json.loads(x) for x in (src/'fireplace_edits.jsonl').read_text().splitlines() if x]
(src/'cabin.jsonl').write_text(''.join(json.dumps(r,separators=(',',':'))+'\n' for r in old+edits))
