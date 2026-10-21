# Implementation map

This is a runnable prescribed-field test-particle laboratory, not a scientific feasibility study.

| System | Responsibility | Source |
|---|---|---|
| Physics | SI electromagnetic equations and Float64 vector operations | `scripts/physics/em.gd` |
| Physics | Solar-surface release, constant-speed global arrival and next local inflow event | `scripts/physics/solar_source.gd` |
| Physics | Planetary fields, artificial sources, upstream environment, CME slab and analytical estimates | `scripts/physics/fields.gd` |
| Physics | 2D3V weighted particle transport, subcycled Boris update, absorption, gate crossing | `scripts/physics/particle_engine.gd` |
| Model | Presets, defaults, configuration validation | `scripts/model/config.gd` |
| Controller | Paired transactional stepping, fixed numerical dt, playback, recording and replay | `scripts/controller/simulation.gd` |
| Controller | Isolated paired Float64 jobs and guarded state publication, also used by sweep cells | `scripts/controller/physics_job.gd`, `scripts/controller/physics_runner.gd` |
| Controller | Config/recording JSON, telemetry CSV and full-state metadata | `scripts/controller/data_io.gd` |
| Controller | Incremental parameter sweep, partial export and cancellation | `scripts/controller/sweep.gd` |
| Visualization | Coordinate transform, pan/zoom/rotation, grid, field projection, scalar field map, particles and educational layers | `scripts/view/simulation_view.gd` |
| Visualization | Compressed Sun–planet overview, bulk/front timing and persistent compact Sun strip | `scripts/view/solar_system_view.gd` |
| Visualization | Procedural solar granulation, limb darkening and corona | `scripts/view/sun_renderer.gd`, `assets/shaders/sun.gdshader` |
| Visualization | Independent 3D planet sphere, surface/cloud/night textures, atmospheric rim and illustrative rings | `scripts/view/planet_renderer.gd`, `assets/shaders/` |
| Visualization | Time-series plotting and parameter heatmap | `scripts/view/plot.gd`, `scripts/view/heatmap.gd` |
| Visualization | Single Sun-to-planet canvas, computed line trajectories, coordinate aids and pressure guides | `scripts/view/continuous_view.gd` |
| Visualization | Immutable worker field-line generation, cached meshes and GPU magnetic-magnitude palette/map | `scripts/view/field_geometry.gd`, `scripts/view/field_overlay.gd`, `assets/shaders/field_*.gdshader` |
| Interface | Native Godot controls, units, expandable panels, precise inputs and experiment actions | `scripts/ui/main.gd` |
| Interface | Wide observation shell, closable native popups, grouped right popup settings and camera interaction during playback, live satellite controls and nPa input | `scripts/ui/immersive_main.gd` |
| Interface | Korean labels, embedded OFL font and native variable-weight font settings | `scripts/ui/language.gd`, `assets/fonts/` |

The physics API never reads window size, camera position, rendering FPS, visibility toggles or drawing caches. Only controller ticks advance state. View changes cannot change a numerical trajectory. Parameter editing is staged, then applied atomically with a reset. Shield display selection is immediate because both branches already exist.

The supplied user specification is retained in `docs/REQUEST.md`. Implementation choices: Godot UI with shared native CPU/CUDA test-particle kernel; no embedded MHD solver, overlay comparison, a moving Earth GEO orbit, and arbitrary combinations of finite dipoles for custom geometry. The ideal toroidal coil uses a separate exact confinement approximation. No orbital propagation is implied for the L1 or fixed-axis presets.

Practical bounds: 16–2000 configured source tracers per species (initial population in Local boundary mode only), maximum 10000 active particles per branch, up to 8192 substeps per particle per macro tick, 900 full paired recording frames, 100 sweep cells and 32 custom dipoles. Exceeding numerical limits reports a failure and leaves the previous successful numerical state intact. These are computational safeguards, not caps on physical B or assigned shield effectiveness.

Solar launch is the default. Empty global transit advances analytically at a separately selected playback speed, stopping exactly at next local inflow. It preserves dt/RNG and counts analytical segments separately from particle steps. Local measurements exclude initial solar transit, and sweeps begin their duration at first local arrival. Saved runs without source_mode migrate to the original Local boundary semantics. Full definitions are in `SOLAR_SOURCE.md`.

## Research and native acceleration additions — 2026-10-16

- `native/kernel_model.h`, `native/accelerator.c`: shared Float64 CPU/CUDA integration kernel and per-instance backend status.
- `scripts/physics/native_accelerator.gd`: SI batch packing/commit boundary, Auto CPU and explicit CUDA.
- `scripts/view/latitude_plot.gd`: actual weighted 2D surface-hit latitude bins; exports and snapshots preserve them.
- `tools/import_research_data.py`: offline OMNI CDF/subset and strict GSM Cartesian Tecplot conversion, provenance, source containing-cell interpolation with coverage fallback.
- `scripts/model/research_dataset.gd`: bounded canonical SI input, masks, time validation and 3D sampling; no solver mutation.
- `scripts/controller/research_player.gd`: independent replay cursor, saved field time, observer trajectory clock and exports.
- `scripts/view/research_geometry_job.gd`, `research_view.gd`: isolated display geometry, actual 3D U/B integration, snapshot-time publication, slice camera.
- `scripts/view/research_probe_plot.gd`, `scripts/ui/research_controls.gd`: grouped right-side scientific-source controls and virtual-observer curves.

Research playback preserves the hidden test-particle state. A precomputed MHD result never receives arbitrary artificial dipoles or implied feedback. Single-frame data and steady-state metadata are distinct. Native integration, imported field reconstruction and GPU display are separate numerical paths with different validation scopes.
