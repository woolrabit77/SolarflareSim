"""New regression scope: never accept 9-series original OMNI fills from a mirror."""
import copy
import importlib.util
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('driver',ROOT/'tools/import-event-driver.py')
driver=importlib.util.module_from_spec(spec);spec.loader.exec_module(driver)
raw=json.loads((ROOT/'.runtime/event-driver-20230424/amda-omni-20230424-0927-0952.json').read_text())
info=json.loads((ROOT/'.runtime/event-driver-20230424/amda-info.json').read_text())
fills={i:float(p['fill']) for i,p in enumerate(info['parameters']) if i in [2,3,4,6,8]}
checks=[]
assert driver.usable(raw[0],fills)
for index,value in [(2,9999.99),(3,999.99),(4,9999999.),(6,99999.9),(8,9999.99)]:
    row=copy.deepcopy(raw[0])
    if isinstance(row[index],list):row[index][1]=value
    else:row[index]=value
    assert not driver.usable(row,fills),(index,value)
    checks.append({'name':f'Original OMNI fill at field {index} rejected','passed':True})
row=copy.deepcopy(raw[0]);row[2]=[1,2]
assert not driver.usable(row,fills)
checks.append({'name':'Wrong vector shape rejected','passed':True})
out={'passed':len(checks),'failed':0,'checks':checks,'scope':'New original-fill and malformed-vector regression only; existing successful source/UTC/event preparation tests not rerun'}
(ROOT/'docs/validation/event-driver-quality.json').write_text(json.dumps(out,indent=2),encoding='utf-8')
print(f"EVENT QUALITY: {len(checks)} passed, 0 failed")
