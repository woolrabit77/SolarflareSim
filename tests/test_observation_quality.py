import pathlib,sys,json
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'tools'),str(ROOT/'.runtime/python-libs')]
from import_research_data import omni_mirror,utc,save
result=omni_mirror(ROOT/'.runtime/research-raw/omni-2015-5m.dat.gz',utc('2015-03-17T00:00:00Z'),utc('2015-03-17T12:00:00Z'))
rows={r['utc_s']:r for r in result['rows']}
both=rows[utc('2015-03-17T06:55:00Z')]
assert both['imf_flag']==2 and both['sw_flag']==2 and not both['valid'] and both['b_t'] is None
mixed=rows[utc('2015-03-17T02:20:00Z')]
assert mixed['imf_flag']==1 and mixed['sw_flag']==2 and not mixed['valid'] and mixed['n_m3'] is None
observed=rows[utc('2015-03-17T00:00:00Z')]
assert observed['imf_flag']==1 and observed['sw_flag']==1 and observed['valid'] and observed['n_m3']>0
assert result['metadata']['usable_rows']==114 and result['metadata']['missing_rows']==31 and len(rows)==145
save(result,ROOT/'assets/research/omni-event.json')
save({'passed':4,'failed':0,'scope':'newly discovered source interpolation flags only; no repeated previous suite','usable_rows':114,'masked_source_rows':31},ROOT/'docs/validation/observation-quality-results.json')
print('VERIFICATION: 4 passed, 0 failed')
