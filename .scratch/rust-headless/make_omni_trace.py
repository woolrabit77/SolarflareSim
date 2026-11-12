"""Inject only the input loader into the unchanged original OMNI filter body."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
source=(ROOT/'scripts/shield/omni_storm.gd').read_text(encoding='utf8')
body=source[source.index('static func _read_rows()'):source.index('static func valid_rows()')]
assert body.count('var data := IO.read_json(PATH)')==1
body=body.replace('static func _read_rows()','static func read_rows(input: Array)')
body=body.replace('var data := IO.read_json(PATH)','var data := {"rows": input}')
(ROOT/'.scratch/rust-headless/omni_rows_trace.gd').write_text('extends RefCounted\n'+body.rstrip()+'\n',encoding='utf8',newline='\n')
print('OMNI filter: original body; only loader replaced with supplied rows')
