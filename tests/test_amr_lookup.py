import pathlib,sys,json
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'tools'),str(ROOT/'.runtime/python-libs')]
import numpy as np
from import_research_data import containing_bricks
# One coarse cell contains the query. Forty closer tiny cells are all outside it.
lo=np.array([[0.,10.,10.]]+[[-.1,10+i*.001,10.] for i in range(40)])
hi=np.array([[10.,20.,20.]]+[[-.05,10+i*.001+.0005,10.01] for i in range(40)])
chosen,valid=containing_bricks(lo,hi,np.array([[.001,10.001,10.001],[100.,100.,100.]]))
assert valid[0] and chosen[0]==0,'Coarse containing cell was missed by nearest-center candidates'
assert not valid[1],'Outside data was extrapolated'
(ROOT/'docs/validation/amr-lookup-results.json').write_text(json.dumps({'passed':2,'failed':0,'scope':'review-discovered coarse/fine containing-cell coverage and outside-domain mask'}))
print('VERIFICATION: 2 passed, 0 failed')
