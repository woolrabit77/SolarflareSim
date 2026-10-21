# Source review

## Matched event and direct MHD — 2026-10-18

Fixed point: `.runtime/baselines/coupled-mhd-20261017`; no Git repository. Independent read-only Standards and Spec agents reviewed the new comparison, native process adapter, field conversion and UI against `COUPLED_MHD_IMPLEMENTATION_SPEC.md`. Review agents did not run automatic checks or edit implementation files.

### Standards

Resolved findings: malformed expiry counters accepted during checkpoint restoration; output-write failure reported as successful conversion; release paths selected with obsolete `standalone` instead of Godot 4 `template`; cancellation races before child creation and between quick postprocessing processes; and completed calculations overriding a user-selected dataset or a return to the particle experiment. Conversion now checks write errors, the launcher requires the scientific DONE marker, and revision checks preserve a changed view while exposing a separate completed-result button. The final focused read-only follow-up confirmed that last publication fix, with no remaining P1/P2 in that scope.

### Spec

Resolved provenance and model-boundary issues: SM/GSM proper rotation and source-specific Earth radius; actual saved UTC rather than invented frames; original containing-cell comparison rather than display resampling; derived GAMERA J excluded from native-current controls/observer exports; partial-file hashes distinguished from whole-file checksums; and cached selections rebuilt from verified original byte ranges. Actual MMS1 orbit and fixed magnetic color bounds accompany the paired-event action. Pending asynchronous loads discard stale revisions.

The final read-only Spec follow-up found no remaining P1/P2. The original source evolution is separate from display resampling, and the controlled BATS-R-US run is separate from the public GAMERA/MMS1 event. Both scientific limits and unsuccessful coarse-grid attempts are recorded. Focused first-success checks and actual completed-run evidence are in `VALIDATION.md`; older successful suites were not repeated.

## Settings playback and observation report — 2026-10-17

Fixed point: `.runtime/baselines/popup-report-20261017/immersive_main.gd`; project has no Git repository. Independent Standards and Spec agents read the changed UI and report calculations; neither ran tests or edited files.

### Standards

Two P2 issues were found and resolved. `Window.window_input` precedes GUI dispatch, so consuming Space in that signal does not prevent a focused playback button from toggling again. The handler now defers Space to focused BaseButton controls. A new native key-down/key-up regression confirms one playback activation and preserves checkbox behavior. The report's computed values could also be changed as ordinary narrative; they now use read-only tables/evidence elements, while interpretation keeps the shared prose editor. No additional calculation correctness issues were found.

### Spec

The same focused-control requirement was found and fixed: settings must remain usable while open. Fixed transport and categories, scrolling content, category-specific reset, live satellite edits and preserved initial-condition locking implement the current request. The report explicitly separates measured GOES envelope exclusions, model-to-model Shue differences and unknown shielding/latitude accuracy. No new self-consistent MHD solver or calibrated real-world protection claim is made.

Report browser inspection is unperformed because of the browser URL policy block; native interaction/capture scopes passed once each. Details are in VALIDATION.md.

Final read-only follow-up: Standards and Spec both confirmed the reported fixes. Remaining P1/P2 findings: Standards 0, Spec 0. Neither review agent ran automated checks.

## Continuous observation review — 2026-10-16

Fixed point: `.runtime/baselines/continuous-20261016`, a copy of the pre-change files because the project has no Git repository. Two independent read-only axes used `CONTINUOUS_VIEW.md`, the supplied request and the latest user messages. No review agent ran tests.

### Standards

Resolved: running-sweep cancellation was hidden by popup locking; resumed same-time historical segments could survive after rollback; field-line pulses moved against B on one integration half; legacy CME geometry invalidation stopped too early. Review of the new isolated physics worker also found a recording-stop/restart generation race and publication overwriting an ON/OFF display selection. Monotonic recording/activation generations, source revision and object identity now guard publication. Replacement-based paired rollback and immutable worker inputs were retained.

### Spec

Resolved: unreachable cancellation; Tesla bounds that clamped weak-field ranges and invalid entries that disagreed with the actual palette; missing coordinate aids; a pressure guide incorrectly extending upstream. A follow-up found that linking the inlet to a rolling trail head invented a local chord, and that sweeps still ran heavy physics on the UI thread. Supply paths now end at the inlet, local samples are decimated without replacing bending by a chord, and sweep cells use isolated jobs with a duration stop target and an always-reachable bottom cancellation control.

Focused checks are documented in `VALIDATION.md`. Pressure-shape guidance remains distinct from computed external fields and does not claim self-consistent MHD.

## Sun-origin follow-up — 2026-10-16

Two separate read-only Standards/Spec reviews inspected the new global transport, local source handoff, recording, sweeps and view integration. Three actionable findings were fixed: local CME graphics now use the same Sun-to-inlet arrival as the physical fields; CME controls explain solar-surface versus local-inlet timestamps; Apply/load selects local view immediately for legacy mode and labels its already-arrived inflow assumption. Solar-origin arrival still opens local view automatically, with the Sun strip retained. New script type-inference errors discovered during focused execution were corrected. The 31 focused checks passed once; no repeated full-suite run was performed.

Read-only Standards and Spec reviews were performed separately on the initial implementation using the `code-review` workflow. This folder began without a Git repository, so current files and the supplied `docs/REQUEST.md` served as the review scope.

## Standards

Four actionable issues were identified and fixed before final verification: population allocation had to be rejected before constructing an excessive batch; paused camera changes needed explicit field-cache invalidation; a rejected sweep had to release the main simulation's busy state; replay had to preserve fractional display time across internal seeks. Regression checks cover these behaviors.

## Spec

Four issues were identified, including the overlapping paused-camera issue. The three additional fixes were: share actual L1/GEO domain calculation with measurement validation; preserve uncommitted custom-source text when synchronizing unrelated controls; and recompute the derived equivalent field when source radius/moment changes. Regression checks cover these behaviors.

The first combined verification also found actual UI value synchronization and JSON precision issues. SpinBox values now update their text through normal guarded value signals. Recording numerical states/configurations use lossless Variant payloads rather than relying on the JSON decimal parser for bit-identical continuation. The zero-field source now does not impose an artificial source-length substep constraint.

The physical limitations in `PHYSICS.md` remain intentional: prescribed fields, finite 2D3V domain and no self-consistent plasma/MHD, induced magnetosphere, atmosphere or photon attenuation.

## Interface/graphics follow-up — 2026-10-16

Separate read-only reviews found three redesigned-UI issues: focused controls could consume the Space shortcut, that shortcut bypassed sweep playback ownership, and manually edited wind values could retain a preset label. All were corrected and the three focused native event-path checks passed once. The review also identified HUD occlusion by a child planet texture; the 3D texture is now drawn explicitly between world graphics and the foreground readouts. The original physics/controller modules were not changed, and the original full verification suite was not rerun.

## Precise acceleration and research replay review — 2026-10-16

Fixed point for the new UI/research work: `.runtime/baselines/research-20261016`; no Git repository. Two independent read-only agents reviewed Standards and Spec against the confirmed0–2 scope and original request. Neither ran tests or edited files.

### Standards

Resolved native instance/backend provenance and failed-buffer capacity recovery. Research fixes: strict Tecplot variable/units and custom attribution; CDF product/SI conversion; complete AMR bounds fallback after nearest-center candidates; finite optional internal radius; explicit missing out-of-range slices; sphere/plane intersection; immutable background geometry and publication that cannot starve during fast frame playback.

### Spec

Resolved actual trajectory-density display, inlet-visible arrival, research camera routing and repeated ±buttons, all3IMF components, independent steady observer/field clocks and trajectory stepping, real saved-frame versus replay-cursor timing, stale plots on mode switch and stale-source/field geometry relabeling. Source/settings changes discard old geometry; advancing time can publish a completed frame only with its own saved time. Precomputed fields never receive arbitrary artificial dipoles.

New adapter/replay/regression checks and actual exported rendering passed once per scope as recorded in VALIDATION.md. The public MHD example's steady paleomagnetic condition and the5-minute OMNI fallback are explicitly disclosed; no event-matched validation, newly implemented MHD solver or kinetic shielding result is claimed.

A final primary-source format check confirmed the T05 subset's GSE velocity and IMF/SW quality columns. Source-interpolated flags are now excluded and retained as metadata; the focused4-check quality scope and observation-only native capture were used. Previous successful kernel/UI/MHD checks were not rerun.
# Unified selected-result screen — 2026-10-19

Fixed point: `.runtime/baselines/unified-20261019`; this remains a local project without Git. The code-review workflow used separate read-only Standards and Spec agents. Neither ran tests or edited files.

Resolved: MHD unit conversion changing the palette (worker samples and bounds now SI), hidden particle histories reconnecting missing time with a chord (history stays recorded), late GEO/front magnetic geometry mislabeled as current (exact epoch or hidden/pending), and inactive Mars/Jupiter appearance leaking into Earth MHD (dataset body attribution and independent renderer). Follow-up Spec review found no remaining important findings. Standards follow-up identified malformed optional body_name types; non-string/unknown values now use a neutral disk, also covered by the new native release capture path.

Further inspection resolved six-decimal cache collisions for sub-microtesla color bounds, clipped graph amplitudes above the color maximum, and separate species colors on particle paths. Paths now share the GPU map's field formula and physical palette; graph positions retain the data range. Moving observer cursors reuse their fixed track series. Selected saved MHD time is published with the corresponding image, probe and plot cursor. Steady fields retain a separate observer clock.

The new scopes passed once (2 approximate-removal, 19 common-contract, 10 review regressions, 3 color/cache regressions). No old successful suite, global solver or CUDA benchmark was repeated. Native export inspection found an excluded diagnostic resource and relative log path; the diagnostic moved under packaged scripts and capture uses an absolute log path. Scope and release render evidence are recorded in VALIDATION.md. No new physical-accuracy claim follows from display unification.

# Observed-event boundary driver — 2026-10-19

Fixed point: `.runtime/baselines/event-driver-20261019`, retained because this project has no Git repository. The code-review workflow used independent read-only Standards and Spec agents; neither ran tests. Both follow-up reviews found no remaining important P1/P2 source defects.

Resolved finding: a failed new comparison left the previous Event rows available to metric selection and export. Both load failure and fresh-job comparison failure now replace the Event and plot reference, clearing old statistics and export state. Additional inspection added a common-condition fingerprint of actual PARAM settings (excluding only description and upstream forcing), actual orbit bytes, and solver revision. Same event/time labels alone cannot qualify unmatched numeric/grid/axis settings as a paired forcing experiment.

The importer rejects declared HAPI fills and documented original OMNI fills, retains original GSE vectors/UTC, conversion matrices and library versions, and discloses the unverified source RE definition. Background result loading honors the last requested path and discards obsolete queued requests after a newer user selection. Source changes never reuse a previous successful comparison under the new run's label. Targeted regression scopes are in VALIDATION.md; no old successful test suite was repeated.

Final methods review found no important P1/P2 in the report arithmetic, local/GSM component and bias mapping, completion/provenance gate or shared-time/palette capture route. Additional inspection extended comparison clearing to observed-job start, native failure and cancellation before comparison generation; two new real UI signal cases passed once. The first centered comparison window explicitly includes the last 30 seconds of nominal conditioning. Actual metric values and rendered output remain separate completion evidence, rather than being inferred from this source review.

The completed official observer uses rounded printed coordinates. Position validation now derives their rounding bound from the actual mantissa/exponent precision, uses Float64 distances and preserves the original extraction point. A real same-orbit printed difference of 381.259 m is allowed within its calculated rounding bound; an actual 2 km displacement is rejected. The three new precision checks passed once.

# Running-particle magnetic lines and expired paths — 2026-10-19

User clarified that the disappearing lines occur in the prescribed-field particle result after changing density during playback. A new real UI/worker reproduction failed the advancing visibility/exact-epoch checks before the fix. Dynamic geometry was continually made obsolete by the next numerical publication. The numerical worker now prepares the required B geometry after advancement and publishes both together. The integrator, RNG, dt and safeguards are unchanged; static geometry is reused and hidden lines add no tracing.

The code-review workflow used the independent read-only Standards/Spec agents again for this newly reported scope. Both found one additional P2, now resolved: the static field key initially used the narrower particle box although paths extend farther, and a pause/same-epoch geometry transition could be missed by the view cache. Keys now include actual trace bounds plus maximum-step overshoot; coherent mode changes and geometry publication invalidate the view. Follow-up source review found no remaining P1/P2. The reviewers did not run tests or edit files.

Recent paths now discard old samples rather than decimating them into long chords, retaining consecutive published samples only within 70 seconds and a 192-point cap. The synthetic Sun/inlet connector is removed. New checks passed once per scope (5 playback, 8 state/cache/history, 3 pause/cache); previously successful physics, CUDA, common-screen and solver checks were not repeated. The initial numerical equivalence fixture was corrected to one exact dt because wall-budget-limited batch lengths are not a deterministic comparison.

