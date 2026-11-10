"""Instrument a read-only copy of the actual Godot integrator for event-order evidence."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
p=ROOT/'scripts/physics/particle_engine.gd'
source=p.read_text(encoding='utf8')
start=source.index('func advance_particle(')
end=source.index('func residence_limit_s()',start)
body=source[start:end]
def insert(anchor,extra):
    global body
    assert body.count(anchor)==1,anchor
    body=body.replace(anchor,anchor+'\n'+extra)
def event(kind,fraction,epoch,indent):
    return indent+f'oracle_events.append({{"kind":"{kind}","fraction":{fraction},"time_s":{epoch},"substep":substeps}})'
insert('func advance_particle(input: Dictionary, dt: float) -> Dictionary:','\toracle_events.clear()\n\toracle_h.clear()\n\toracle_retries.clear()')
body=body.replace('\t\tfor retry in range(12):','\t\tvar oracle_retry_count:=0\n\t\tfor retry in range(12):\n\t\t\toracle_retry_count=retry+1')
body=body.replace('\t\tif h < 1e-16 or not is_finite(h):','\t\toracle_h.append(h)\n\t\toracle_retries.append(oracle_retry_count)\n\t\tif h < 1e-16 or not is_finite(h):')
insert('\t\t\t\tprobe_count += 1',event('probe','probe_f','now + probe_f*h','\t\t\t\t'))
insert('\t\t\t\t\texposure_event = true',event('exposure','exposure_f','now + exposure_f*h','\t\t\t\t\t'))
insert('\t\t\t\t\tp["entry_boundary_vz_fraction"] = absf(new_velocity[2]) / maxf(EM.length(new_velocity), 1e-30)',event('boundary','boundary_f','now + boundary_f*h','\t\t\t\t\t'))
insert('\t\t\t\t\tentry_event = {"latitude_deg": rad_to_deg(asin(clampf(EM.dot(crossing, axis) / maxf(EM.length(crossing), 1e-30), -1.0, 1.0))), "day": crossing[0] < 0.0, "weight": p.weight, "boundary_theta_deg": p.get("entry_boundary_theta_deg"), "boundary_bn_ratio": p.get("entry_boundary_bn_ratio"), "boundary_vz_fraction": p.get("entry_boundary_vz_fraction")}',event('shell','shell_f','now + shell_f*h','\t\t\t\t\t'))
line='\t\t\t\tp.measured = true'
assert body.count(line)==2
body=body.replace(line,line+'\n'+event('measurement','fraction','now + fraction*h','\t\t\t\t'),1)
anchor=line+'\n\t\t\t\t# Flux telemetry'
assert body.count(anchor)==1
body=body.replace(anchor,line+'\n'+event('measurement','f','now + f*h','\t\t\t\t')+'\n\t\t\t\t# Flux telemetry')
insert('\t\t\thit = not satellite_hit','\t\t\toracle_events.append({"kind":"satellite_impact" if satellite_hit else "planet_impact","fraction":hit_fraction,"time_s":now+hit_fraction*h,"substep":substeps})')
lines=[]
for line in body.splitlines():
    indent=line[:len(line)-len(line.lstrip())]
    if line.lstrip().startswith('return {"error":'):
        lines.append(event('error','0.0','time_s+elapsed',indent))
    if line.lstrip().startswith('return {"particle": p, "alive": false'):
        lines.append(event('substep_retired','0.0','time_s+elapsed',indent))
    if line.lstrip().startswith('return {"particle": p, "alive": not hit'):
        lines.append('\tif outside and not hit and not satellite_hit:')
        lines.append('\t\toracle_events.append({"kind":"domain_exit","fraction":1.0,"time_s":time_s+elapsed,"substep":maxi(substeps-1,0)})')
    lines.append(line)
source=source[:start]+'\n'.join(lines)+'\n\n'+source[end:]
source=source.replace('extends RefCounted','extends RefCounted\nvar oracle_events:Array=[]\nvar oracle_h:Array=[]\nvar oracle_retries:Array=[]',1)
(ROOT/'.scratch/rust-headless/particle_trace.gd').write_text(source,encoding='utf8',newline='\n')
print('Instrumented original advance_particle; application source unchanged.')
