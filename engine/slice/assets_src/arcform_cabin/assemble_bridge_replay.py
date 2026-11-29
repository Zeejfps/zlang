"""Append successful native bridge edits to the preserved complete history."""
import json
from pathlib import Path
src = Path(__file__).resolve().parent
out = src.parents[1] / 'out/assets/arcform_cabin'
old = [json.loads(line) for line in (out / 'before_bridge/cabin.jsonl').read_text().splitlines() if line.strip()]
old = [c for c in old if 'query' not in c and c.get('command') != 'file.export_fbx' and not (c.get('command') == 'doc.save_as' and c['args']['path'].endswith('/cabin.arcform'))]
edits = [json.loads(line) for line in (src / 'bridge_edits.jsonl').read_text().splitlines() if line.strip()]
(src / 'cabin.jsonl').write_text(''.join(json.dumps(c, separators=(',', ':')) + '\n' for c in old + edits), encoding='utf-8')
