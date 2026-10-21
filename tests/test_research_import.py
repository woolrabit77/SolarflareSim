"""Independent small adapter checks; run once per changed scope."""
import sys,pathlib,tempfile,json,unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'tools'),str(ROOT/'.runtime/python-libs')]
import numpy as np
import cdflib
from cdflib import cdfwrite
import import_research_data as adapter

class ResearchImportTests(unittest.TestCase):
    def test_right_handed_rotation(self):
        a=np.array([1.,2.,3.]);b=np.array([4.,-2.,1.])
        np.testing.assert_allclose(adapter.rotation(np.cross(a,b)),np.cross(adapter.rotation(a),adapter.rotation(b)))
        np.testing.assert_allclose(adapter.rotation(adapter.rotation(a)),a)
        self.assertEqual(np.linalg.det(adapter.rotation(np.eye(3))),1)

    def test_cdf_units_quality_product(self):
        with tempfile.TemporaryDirectory(dir=ROOT/'.runtime/tmp') as folder:
            path=pathlib.Path(folder)/'omni-test.cdf'
            cdf=cdfwrite.CDF(path,delete=True)
            cdf.write_globalattrs({'Logical_source':{0:'omni_hro_1min'}})
            epochs=cdflib.cdfepoch.compute_epoch([[2015,3,17,0,m,0,0] for m in range(3)])
            cdf.write_var({'Variable':'Epoch','Data_Type':cdf.CDF_EPOCH,'Num_Elements':1,'Rec_Vary':True,'Dim_Sizes':[]},var_data=epochs)
            fields={'proton_density':('n/cc',[5,999.99,7]),'flow_speed':('km/s',[400,401,402]),'T':('K',[1e5,1e5,1e5]),'BX_GSE':('nT',[3,3,3]),'BY_GSM':('nT',[4,4,4]),'BZ_GSM':('nT',[-5,-5,-5])}
            for key,(unit,values) in fields.items():
                cdf.write_var({'Variable':key,'Data_Type':cdf.CDF_DOUBLE,'Num_Elements':1,'Rec_Vary':True,'Dim_Sizes':[]},var_attrs={'UNITS':unit,'FILLVAL':999.99},var_data=np.array(values,dtype=float))
            cdf.close()
            result=adapter.omni_cdf(path,adapter.utc('2015-03-17T00:00:00Z'),adapter.utc('2015-03-17T00:02:00Z'))
            np.testing.assert_allclose(result['rows'][0]['b_t'],[-3e-9,-5e-9,4e-9],rtol=1e-14)
            self.assertEqual(result['rows'][0]['n_m3'],5e6)
            self.assertFalse(result['rows'][1]['valid'])
            self.assertIsNone(result['rows'][1]['b_t'])
            self.assertEqual(result['metadata']['extra_delay_s'],0)
            self.assertEqual(result['rows'][2]['utc_s']-result['rows'][0]['utc_s'],120)

    def test_real_source_and_gap_policy(self):
        j=json.loads((ROOT/'assets/research/omni-event.json').read_text(encoding='utf-8'))
        self.assertEqual(j['metadata']['source_sha256'],adapter.sha(ROOT/'.runtime/research-raw/omni-2015-5m.dat.gz'))
        self.assertEqual(len(j['rows']),145)
        self.assertEqual(j['metadata']['cadence_s'],300)
        self.assertEqual(j['rows'][0]['utc_s'],adapter.utc('2015-03-17T00:00:00Z'))
        self.assertTrue(any(r['valid'] for r in j['rows']))

    def test_original_mhd_provenance(self):
        j=json.loads((ROOT/'assets/research/mhd-case.json').read_text(encoding='utf-8'))
        self.assertEqual(j['metadata']['source_sha256'],'dc608f9fe27ea3ad72f86f71077ee79a1209d14376bd52efcb7dd6a80e25a746')
        self.assertEqual(j['metadata']['source_cells'],1939456)
        self.assertEqual(j['metadata']['time_basis'],'steady_state')
        self.assertEqual(len(j['frames']),1)
        self.assertTrue(any(j['frames'][0]['valid']))
        self.assertTrue(any(not v for v in j['frames'][0]['valid']))

    def test_tecplot_affine_brick_and_attribution(self):
        with tempfile.TemporaryDirectory(dir=ROOT/'.runtime/tmp') as folder:
            path=pathlib.Path(folder)/'affine.dat'
            variables=['X [R]','Y [R]','Z [R]','`r [amu/cm^3]','U_x [km/s]','U_y [km/s]','U_z [km/s]','B_x [nT]','B_y [nT]','B_z [nT]','p [nPa]','J_x [`mA/m^2]','J_y [`mA/m^2]','J_z [`mA/m^2]']
            text='TITLE="numerical affine fixture"\nVARIABLES ='+','.join('"'+v+'"' for v in variables)+'\nZONE T="N=0000001", N=8, E=1, F=FEPOINT, ET=BRICK\nAUXDATA COORDSYSTEM="GSM"\nAUXDATA RBODY="2.0"\n'
            for z in [2,4]:
                for y in [2,4]:
                    for x in [4,6]:text+=' '.join(map(str,[x,y,z,10+x+2*y+3*z,x,y,z,3,4,5,2,1,2,3]))+'\n'
            text+='1 2 3 4 5 6 7 8\n'
            path.write_text(text)
            metadata={'title':'affine fixture','solver':'test','source_url':'test fixture','source_revision':'1','time_basis':'steady_state','limitations':'numerical only','credit':'test','license':'test'}
            result=adapter.tecplot(path,(3,3,3),((-6,-4),(2,4),(2,4)),metadata)
            fields=result['frames'][0]['fields'];i=13
            self.assertAlmostEqual(fields['n_m3'][i],(10+5+2*3+3*3)*adapter.AMU*1e6/adapter.MP)
            self.assertEqual([fields[k][i] for k in ['ux','uy','uz']],[-5000,3000,3000])
            np.testing.assert_allclose([fields[k][i] for k in ['bx','by','bz']],[-3e-9,5e-9,4e-9])
            self.assertEqual(result['metadata']['title'],'affine fixture')
            self.assertNotIn('case_ka',result['metadata'])
            path.write_text(text.replace('B_x [nT]','B_x [T]'))
            with self.assertRaisesRegex(ValueError,'variable order/units'):adapter.tecplot(path,(3,3,3),metadata=metadata)

    def test_duplicate_epochs_rejected(self):
        rows=[{'utc_s':1},{'utc_s':1}]
        with self.assertRaisesRegex(ValueError,'duplicate'):adapter.observations(rows,ROOT/'README.md','fixture',60,'fixture')

if __name__=='__main__':
    suite=unittest.defaultTestLoader.loadTestsFromTestCase(ResearchImportTests)
    result=unittest.TextTestRunner(verbosity=2).run(suite)
    out={'passed':result.testsRun-len(result.failures)-len(result.errors),'failed':len(result.failures)+len(result.errors),'scope':'new scientific input adapters and real-data provenance only'}
    (ROOT/'docs/validation/research-import-results.json').write_text(json.dumps(out,indent=2))
    raise SystemExit(0 if result.wasSuccessful() else 1)
