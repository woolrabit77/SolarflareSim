# Fidelity delivery ready

Workspace: C:\Users\woolr\Desktop\자연재해 시뮬개발

User explicitly requested persistent work and execution of docs/agents/CODEX_SHIELD_FIDELITY_PROMPT.md. Implementation, literature checks, regression, native build, executable startup, final saved evidence and the Korean seven-part report are ready. The reference process is gone; the interrupted partial run is finalized without changing its original checkpoint. The inner-gate criterion remains failed. Normal six-hour termination, actual stop time and stop cause are unverified. Do not restart this expired run.

## Archived reference run

- Unified exec session65121 returned Unknown process id; monitor cell198 was missing after a polling timeout. Get-Process confirmed0 Godot processes on2026-10-26 23:48UTC. Original runner logs have no DONE/EXIT record. Exact stop time/cause are unverified.
- Last preserved checkpoint:95 unique cells, elapsed14994.664998531342s (4.165185h), last write2026-10-26 14:45:38UTC. Numerically reliable45, excluded50, unfinished1645. Mandatory comparison30 plus Dipole12RpQuiet grid65. Raw complete=false/cancelled=false preserved exactly; run-status.json separately binds the interruption observation to CP SHA2560779bb78426f67d44f985524a43104190d67cf9582997844c84cdc2b1ea5edd7.
- Heartbeat 자기 방패 기준 실행 마무리, idautomation, was updated through automation_update to PAUSED after final artifacts were ready. No further scheduled work is needed.
- First actual start approximately 2026-10-26 10:35:42.844 UTC.
- Original absolute six-hour cutoff:2026-10-26 16:35:42.844UTC =2026-10-27 01:35:42.844KST. The code enforces it including planning/restart gaps, but this interrupted process has no observed normal cutoff. The deadline was already past when resumed, so no new particle cells were launched.
- plan.json/checkpoint.json under docs/validation/shield-reference; checkpoint replacement preserves .bak. Completed rows only; running cells discarded safely at cancellation.
- Initial capped-window 7 completed cells are archived in initial-capped-window, never mixed with current results. Removing the old maximum measurement-time cap ensured requested expected OFF400 is retained even in large boxes. The old vacuum baseline measurement window stays exactly 3100.0884s (new focused assertion passed).
- Final estimate: full2880cells110.325h; allowed four reductions ->1710gridcells45.337h. Plus30mandatory comparisoncells =1740total. All permitted cuts remain too expensive. Preserve interrupted partial scope; do not reduce statistics or invent extra cuts.
- Quantitative protocol: seeds5, OFF target400, tracers300, sat radius200km, gate halfheight2Rp, NativeCPU. Models vacuum/confined gate planetOFF; confined exposure planetON. Grid moments6 log18..25, distances12/30/100Rp/L1, levelsQuiet/Severe/Extreme, geomDipole/Multipole. Exclude L1Extreme, L1Severe, MultipoleL1.
- First 30 cells are Dipole12RpQuiet moments1e20/3e21/3e22, models vacuum/confined,5seeds. Exclude numerically unreliable cells from minima; display raw η only as explicitly labelled reference when needed.
- Mandatory comparison is complete: all30cells, confined1e20 five numerically reliable seeds meanη82.5232487509% (Student t95%80.46–84.59), vacuum1e20 reference-only mean77.0877494390%; remaining four model/moment groups reference-only100%. All25excluded seeds still fail retirement after retries. Do not tune model to expectations or describe numerical-quality acceptance as physical validation.
- The prompt's1.45e21 analytical reference reproduces at protectedhalfwidth1Rp (1.44810941525e21). Actual requestedhalfwidth2Rp gives3.27372700916e21, stored independently in analysis.comparison_theory. This is a measurementwidth difference, not model improvement. Updated postprocessor and Korean renderer explain it; core fingerprints are unchanged.

## Delivered evidence

1. docs/validation/shield-reference contains the unmodified CP/.bak,95-row CSV/JSON, minimum50/90, theory114/192, run-status.json and original execution logs. Core14fingerprints match.
2. reference_report.gd, render_reference.py and render_completion.py completed successfully from the final95-cell snapshot. Independent Standards/Spec reviewers found0additional issues in interruption preservation/reporting. There is no normal6htermination claim.
3. docs/SHIELD_FIDELITY_RESULT.md is the requested seven-part final report; SHIELD_REFERENCE_RUN.md is the full minimum/reference table; SHIELD_FIDELITY_AUDIT.md maps every requirement to evidence; shield-fidelity-final-audit.json confirms data/log/hash consistency. It preserves the failed physical test and incomplete conditions.
4. build/docs and build README/GLOSSARY were refreshed. The existing EXE and DLL hashes match release evidence. Package inventory now covers270files and records the interrupted reference/42pass·2skip·1fail scope. No extra scientific tests or EXE rebuild were needed for documentation updates.
5. Local issues1–6 are closed; issue5 explicitly says interrupted partial delivery. The final evidence is ready for the final scoped commit. Do not stage unrelated user work.
6. Final user response must retain the seven requested Korean categories and link the report/EXE. Memory citation requirement below still applies.
7. After the final scoped commit and clean worktree check, complete the active goal through update_goal. All required files and the requested honest failure/unverified reporting are ready. Do not describe the remaining1645particle cells as computed.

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
