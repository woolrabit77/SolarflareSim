# Fidelity ongoing work

Workspace: C:\Users\woolr\Desktop\자연재해 시뮬개발

User explicitly requested persistent work and execution of docs/agents/CODEX_SHIELD_FIDELITY_PROMPT.md. The goal is active. Implementation, literature checks, regression, native build and executable startup are done. The bounded reference calculation is still running. Do not mark the goal complete until final reference artifacts and the requested seven-part Korean report are done.

## Background run

- Unified exec session: 65121 (PowerShell .scratch/shield-fidelity/run_reference.ps1). Read compact checkpoint and wrapper logs before polling the session.
- A thread heartbeat named 자기 방패 기준 실행 마무리 is active every 10 minutes; automation id is `automation`. Disable it through automation_update when final reporting is complete.
- First actual start approximately 2026-10-26 10:35:42.844 UTC.
- Absolute six-hour cutoff: 2026-10-26 16:35:42.844 UTC = 2026-10-27 01:35:42.844 KST. The runner itself enforces it, including planning/restart gaps.
- plan.json/checkpoint.json under docs/validation/shield-reference; checkpoint replacement preserves .bak. Completed rows only; running cells discarded safely at cancellation.
- Initial capped-window 7 completed cells are archived in initial-capped-window, never mixed with current results. Removing the old maximum measurement-time cap ensured requested expected OFF400 is retained even in large boxes. The old vacuum baseline measurement window stays exactly 3100.0884s (new focused assertion passed).
- Final estimate: full 2880 cells 110.325h; allowed four reductions ->1710 grid cells 45.337h. Plus 30 mandatory three-moment comparison cells =1740 total. Run is a six-hour partial reference because all permitted cuts remain too expensive. Do not reduce statistics or invent extra cuts.
- Quantitative protocol: seeds5, OFF target400, tracers300, sat radius200km, gate halfheight2Rp, NativeCPU. Models vacuum/confined gate planetOFF; confined exposure planetON. Grid moments6 log18..25, distances12/30/100Rp/L1, levelsQuiet/Severe/Extreme, geomDipole/Multipole. Exclude L1Extreme, L1Severe, MultipoleL1.
- First 30 cells are Dipole12RpQuiet moments1e20/3e21/3e22, models vacuum/confined,5seeds. Exclude numerically unreliable cells from minima; display raw η only as explicitly labelled reference when needed.
- Mandatory comparison is complete: all30cells, confined1e20 five numerically reliable seeds meanη82.5232487509% (Student t95%80.46–84.59), vacuum1e20 reference-only mean77.0877494390%; remaining four model/moment groups reference-only100%. All25excluded seeds still fail retirement after retries. Do not tune model to expectations or describe numerical-quality acceptance as physical validation.
- The prompt's1.45e21 analytical reference reproduces at protectedhalfwidth1Rp (1.44810941525e21). Actual requestedhalfwidth2Rp gives3.27372700916e21, stored independently in analysis.comparison_theory. This is a measurementwidth difference, not model improvement. Updated postprocessor and Korean renderer explain it; core fingerprints are unchanged.

## Finish steps after background ends

1. Confirm wrapper log REFERENCE EXIT and final checkpoint cancelled/complete, elapsed and results. No need to rerun the calculation.
2. Wrapper automatically runs scripts/shield/reference_report.gd then .scratch/shield-fidelity/render_reference.py. If needed rerun postprocessing only, using check.ps1 -Script scripts/shield/reference_report.gd then bundled Python render_reference.py. Postprocessor refuses changed core-code fingerprints. After the wrapper completes, also run bundled Python .scratch/shield-fidelity/render_completion.py to regenerate docs/SHIELD_FIDELITY_RESULT.md with the final snapshot (the wrapper does not call this new renderer). Both renderers and the seven-part report were independently reviewed by Standards/Spec; no new findings. The current RESULT is an explicitly labelled 50-cell interim rendering, not the final report; do not deliver it as completed before regeneration.
3. Review docs/SHIELD_REFERENCE_RUN.md for final counts, model comparison, CI/mean/theory minima, excluded cells and actual time. Raw JSON/CSV are under docs/validation/shield-reference. Keep missing conditions explicitly unverified.
4. Refresh docs in build/docs and README/GLOSSARY if changed. Executable already built at build/SolarWindLab.exe; lab and --classic headless startup exit0. Rebuild only if executable code changes, not for updated docs/data.
5. Mark local issue5/6 complete with actual partial scope and known failure, commit final reference evidence/doc updates. Do not commit unrelated new user changes.
6. Report in Korean seven numbered categories required by prompt: A4 values/Bn, exposureflux, B1/B2, paired three moments vs1.45e21theory, reference scope/time, per-file tests, limits/unverified. Link durable reports and executable using absolute paths.
7. Mark active goal complete only then. Disable/delete the follow-up heartbeat once done so it does not keep running. User authorized persistent work; no further permission needed.

## Verified results; do not rerun successful validation

- Old43 test scripts:41 normal executed passes +2 explicitly skipped headless captures. First run had3 recording failures from enum labels; repaired loader only allows known field_model/measurement_kind enums, targeted reruns now run_tests72/0, continuous_view33/0, solar_source32/0. Original logs kept.
- shield_lab_tests22/0 after removing only unstable30s assertion, numerical baseline still OFF54 ON0 weighted3.1786321193158561e22.
- shield_lab_ui_tests18/0; native_acceleration_tests25/0; native_smoke realCUDAFloat64 active.
- New shield_fidelity_tests37/1. ONLY FAIL: closed planet's old -1.1Rp gate OFF/ON6 each in target40 cold-beam case; criterion<=1 remains. Additional prescribed refinement dt0.5→0.25 reduced retirement16→0 while keeping both counts6, so failure persists after numerical-quality acceptance. Full result docs/validation/shield-fidelity-fields.json and shield-inner-gate-refinement.json. Initial36/1 and refined37/1 logs both preserved; no unrelated passes repeated.
- New shield_sampling_tests27/0 covers wide-box400 target, unchanged original vacuum window, satellite-only Dipole/Multipole/Custom/Toroid ×quiet/storm/absent ×CPU/CUDA against GD.
- Combined45 scripts:42 executed passes,2 headless skips,1 new fidelity failure. docs/SHIELD_FIDELITY_TESTS.md has per-file results. Do not rerun all passes.
- Exposure cold-beam: observed1.63922830535109e12, expected1.57918296962655e12 m^-2s^-1, sigma1.7992868765683e11,95%pass; OFF/ON83 each, retired6total.
- 64 curved boundary diagnostic at planet angles37deg/elevation21deg: median|Bn|/|B|.5605832611,p95.90528755. Image planar Bn0 and tangentialnose2 pass. No coefficient tuning.
- Energy IMF0 maxrelative3.44e-15,29/32first turns; IMF5nT firstturn p95~2e-15, later upstream-convection totalchange up1.37295 is physical prescribed-E work, not zero-E error.
- OMNI114 valid rows,31excluded flags; storedlocalY is GSMBz. median8.40845145585%,max15.926739489%,passes10%median; peak19.359409nPa, balance6.5576076Rp vsShue7.3315637Rp. Te150000K assumption. Shue empirical fit, not observed crossings.
- Optional same-event peak turning diagnostic is now done:64coldrays,63firstturns in2s,retired0; turn radius/Shue radius median.9991012,p95.9992672;14near-axis median(-x/r0)=.9983796. docs/validation/shield-omni-turning.json. Do not describe this as an observed particle distribution.
- Reference postprocessor now calculates all selected114 analytical points AND all original192 analytical points(24conditions×8moments), independent of particle completion. analysis.json and theory-selected.csv/theory-original.csv preserve them. Minimum rows show received/eligible moment coverage. Report uses the embedded source_checkpoint snapshot for consistent means/CI/rawcounts. This does not substitute theory for missing particle cells.
- At cancellation the running experiment clears its queue, so checkpoint.remaining_cells may be0 even with unfinished cells. Use total minus len(results), or analysis.unfinished_cells, for final missing counts.
- Lunar Wieser2010 DOI10.1029/2009GL041721 public paper: surface100nT,30km20nT,diameter360km,580eV,1–1.5nPa,ENA reduction>50%. Approx same conditions: vacuum mean protonreduction.00691797%, confined0%; cold1000rays reflect0 and decrease0 bothmodels. Differentobservable ENA vsprotons; no evidence of agreement. All input assumptions/evidence in docs/SHIELD_FIDELITY_VALIDATION.md. Source links already verified; no more internet needed.

## Constraints

No .runtime writes, downloads/new libraries, removal of old functionality, coefficient tuning, weakened physics or tests. Existing --classic retained. Native compile cache redirected to .scratch/shield-fidelity/build-cache and requires escalation due Windows sandbox compiler rename restrictions. No further native build needed. Core fingerprints stored in plan/checkpoint; editing core while run is active risks postprocessing mismatch.

Memory used: registry reordered during the run. The latest verified range is MEMORY.md28–34 (validation reuse, isolated runtime, model bounds), rollout01a13e3a-e712-7f50-8d3d-e068a387b630; research preference also points to01a14371-a72c-77d1-95ea-73f2615c8b7c. Re-check line ranges at final reporting if the registry reordered again. Final response must end in one oai-mem-citation block. No memory update authorized.
