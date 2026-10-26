# Physics, units and measurement reference

## Model classification

The implementation is **nonrelativistic prescribed-field 2D3V transport**: positions `(x,y,0)` in meters and three-component velocities in m/s. Scalar arithmetic and stored vectors use GDScript `float` and `PackedFloat64Array` (double precision). The Sun lies along negative x; upstream particles enter through the left x boundary. Fields are sampled on z=0 and vz evolves under Lorentz force, but z displacement is suppressed. This slice approximation cannot reproduce general 3D trajectories or global 3D protection.

There is no Poisson, Maxwell, fluid, hybrid or MHD solve. No feedback from particle currents/space charge, no collisions, atmosphere, reconnection, induced magnetosphere, magnetodisc, magnetopause current enhancement or ring environment. Mass and radius identify the planet; gravity acts only in the illustrative circular GEO placement, not on fast wind particles.

## Equations and units

- `dv/dt=(q/m)(E+v×B)`. Charges use coulombs and masses kg. Default ion is a proton; custom ion mass and charge are supported. Electron density follows the ion charge state for quasi-neutral source weights.
- Boris velocity update: electric half-kick, magnetic rotation with `t=(q/m)B Δt/2`, `s=2t/(1+t·t)`, electric half-kick. A drift–rotate–drift update samples prescribed fields at the spatial and temporal midpoint. The substep is limited by `|q/m| |B| Δt ≤ gyro_limit` and a field-length/transit criterion. No force or field clipping is used.
- The planet is absorbing. Segment–circle intersections prevent surface tunneling. Artificial sources are prescribed current/magnetization distributions and do not absorb particles as spacecraft hardware.
- Planetary and finite satellite dipoles: `B=μ0[3(m·r̂)r̂−m]/(4πr³)` outside the source sphere. Inside, a uniformly magnetized sphere has `B=μ0 m/(2π a³)`. This regularization represents a finite source, not a point singularity. Surface equatorial `B_eq=μ0 |m|/(4πa³)`.
- Multipole: superposition of two opposite finite dipoles displaced ±1.5 source radii along the magnetic axis; each core radius is 0.5 source radii. Custom sources are finite dipoles with signed moments and independent relative positions and axes.
- Ideal toroid: within the circular toroidal cross section `(ρ−R)²+z_axis²≤(0.25R)²`, `B=μ0 NI/(2πρ) eφ`. Outside, B=0. This ideal continuous-winding approximation ignores leakage and conductor details; it does not assign an external shielding envelope.
- `P_dyn=n_i m_i U²`; `P_thermal=kB(n_i T_i+n_e T_e)`; `P_B=B²/(2μ0)`. Internally pressures use Pa; the interface displays nPa. The conventional dynamic pressure here has no factor 1/2.
- Upstream electric field is the prescribed motional `E=−U×B_IMF`. Static planetary/artificial dipoles do not contribute an assumed electric field. A propagating changing IMF is a kinematic approximation; Faraday-consistent induced E is **not** solved.

For distance d in AU, `n(d)=n(1AU)/d²`, `T(d)=T(1AU)d^−0.7`, constant quiet bulk U, radial IMF `Bx∝d^−2`, transverse IMF `By,Bz∝d^−1`. This is a documented illustrative radial/Parker-inspired environment model, not an ephemeris or measured forecast. Storm preset values are representative configurable scenarios, not observed events.

## CME and solar visuals

The default **Solar launch** mode releases quiet wind at the solar surface at t=0. For planet distance D and local coordinate x, quiet arrival is `(D+x−R_sun)/U`; CME arrival is `start+(D+x−R_sun)/V_CME`. The nominal solar radius is 6.957×10⁸ m. The finite CME slab changes speed, density, temperature and IMF during its configured duration. Before either front arrives, upstream density/IMF/E are zero; the local domain starts empty. A faster CME may arrive before the quiet front, with an empty gap behind its finite trailing edge. Global transport uses constant radial terminal speed and carries bulk fronts; it does not solve coronal acceleration or full-AU individual Lorentz trajectories. Local boundary Maxwellian tracers are resampled on arrival. [Solar source details](SOLAR_SOURCE.md) define the timing and clock handoff.

**Local boundary** compatibility mode preserves earlier saved runs: quiet wind is present at reset and CME arrival is `start+(x−x_min)/V_CME`. Both modes supply prescribed disturbances and pressure estimates, not shock formation or a self-consistent solar eruption. Parameters are drawn at injection from the local current environment. Test particles subsequently follow prescribed E/B and their carried weights do not change to match a fluid density field.

The five electromagnetic-spectrum wave layers are educational only. They are independent of charged-particle transport. No magnetic attenuation of infrared, visible, UV, X-ray or gamma radiation is calculated. A separate global Sun–planet view compresses distance and enlarges body glyphs, with these scale changes labelled. Solar granulation/corona are procedural display effects. The local viewport retains SI coordinates and physical planetary radius; a compact global strip keeps the Sun visible above it.

## Analytical boundaries

The vacuum dipole magnitude on the subsolar surface is evaluated directly. With `P_ext=P_dyn+P_thermal+P_IMF`, the estimate is `R_MP=R_P [B_subsolar²/(2 μ0 P_ext)]^(1/6)`. If it lies below the surface, or there is no intrinsic dipole, MP is N/A. This is a pressure-balance nose estimate, without shielding by magnetopause currents. It is not an MHD result and is not fitted to Earth's observed magnetopause.

The bow-shock nose offset uses the gasdynamic Farris–Russell form `Δ/R_c=0.81[(γ−1)M²+2]/[(γ+1)(M²−1)]`, with γ=5/3 and the explicit rough curvature assumption `R_c=R_MP`. The fast-speed upper bound `sqrt(v_A²+c_s²)` gives a conservative Mach estimate. A nose is shown only for M>1.05 and an exterior intrinsic-dipole MP. Unmagnetized planets have no estimated induced shock in this model. Curves through the noses are **parabolic visualization guides**, not calculated surfaces. They exert no force on particles. Storm pressure can compress the estimated nose, but field deformation and reconnection are never synthesized.

## Planetary and orbital presets

Mean radii, masses and approximate semimajor distances are based on NASA/JPL references below. Rounded representative equatorial dipole fields (µT): Mercury 0.20, Venus 0, Earth 30, Mars 0, Jupiter 417, Saturn 21, Uranus 23, Neptune 14. They are configurable reduced presets, not modern field harmonics. Dipole tilts are projected relative to the local +y axis; spin obliquity, source offsets and high multipoles are omitted. Mercury's offset dipole and the complex Uranus/Neptune fields require a richer model for detailed interpretation.

Fixed axis: satellite center `(-distance, transverse_offset)`. Sun–Earth L1 region: fixed approximately 1.5×10⁹ m sunward; no restricted-three-body trajectory is solved. GEO: Earth-only circle at 42,164 km **geocentric radius**, phase advances with `ω=sqrt(GM/r³)`. GEO is not kept permanently Sun-facing. Satellite glyph size may be enlarged for visibility; field distances and current distributions always use SI coordinates.

## Sampling and measurements

Domain: x minimum is the further upstream of the selected extent and satellite distance+3 Rp; x maximum and transverse half-height are configured in Rp. Solar launch starts empty. In Local boundary mode only, initial particles are spatially uniform, with Maxwellian thermal velocities around bulk wind. They are not equilibrated in the imposed field. Every species has N initial proposals, with weight `n × L_x × 2H × 1m / N`. Proposals inside the planet are omitted without renormalizing density.

Upstream proposal rate per species is `N U_quiet/L_x`. New y is uniform over ±H; three thermal velocity components are Maxwellian with `σ=sqrt(kBT/m)`. A proposal carries weight `n max(vx,0) × 2H × 1m / rate`. Negative-vx proposals carry zero weight and are discarded. Thus velocity proposals are correctly weighted for flux across the x source plane. Emission is quantized to completed macro ticks; improve temporal convergence by reducing dt. There is no continuous inflow from side boundaries: oblique or highly thermal populations can lose density through open transverse edges. This is an explicit finite-domain limitation, particularly for electrons.

Measurement gate: fixed x in Rp, y∈[−half_height,+half_height], **extrusion depth 1 m**. Count each tracer's first +x crossing that occurs within the gate before any planetary absorption. Later recrossings do not count again. Its full 3D kinetic energy `½m(vx²+vy²+vz²)` is accumulated. In Both mode, telemetry reports ions; electron-only mode reports electrons. Impacts count absorbing-surface tracer hits, not a global surface-dose model. Deflection is the unweighted mean angle between initial and gate-crossing velocity for counted tracers.

`Φ=sum(weights)/(gate_area×measurement_elapsed_s)` and `F_E=sum(weight×energy)/(gate_area×measurement_elapsed_s)` are **cumulative averages**, not instantaneous flux. Solar launch measures elapsed time from the first local inlet arrival, excluding initial interplanetary flight but including subsequent local filling transients and any CME-to-quiet gap. Local boundary measures since reset. Both branches have identical source generation schedules and seed; removal/deflection does not consume RNG. `ηΦ=(1−Φ_ON/Φ_OFF)×100%`; energy reduction is separate. Zero baseline → N/A/blank CSV/null JSON. Negative reduction is preserved. Finite sample counts and original units accompany exports. No statistical confidence intervals or planetary-protection conclusion are manufactured.

## Reproducibility, limits and data

Live satellite changes preserve all current positions/velocities, RNG, numerical time and fixed domain. They update the independent artificial source at the next accepted step, store a timestamped parameter event, and reset cumulative measurement counters/epoch for both branches; previously counted particles retain their one-crossing flags. Planet field can be disabled independently for a satellite-only control condition. No source field is manufactured by strengthening Earth's dipole. Historical frames carry the contemporaneous configuration, fixed domain, events and measurement epoch. Same-time future segments are filtered when replay resumes or exports an earlier condition.

새 기본 방패 실험실의 예외: 2–300 Rp 범위에서 위성을 즉시 이동하면서 입자를 유지하기 위해 기존 영역 밖으로 옮길 때 열린 유입 영역을 넓힌다. 새 유입면·유입 추적률·매크로 입자 가중치가 바뀌며 측정 창은 새로 시작한다. 이동 직후 값은 이전 입자와 새 유입이 섞인 과도 상태다. 이 동작은 `scripts/shield/lab_runner.gd`에 한정되고, 기존 `--classic` 화면과 `Simulation.apply_live_satellite()`의 고정 영역 규칙은 유지한다. 경계 영향이 중요한 정량 비교에는 자동 실험의 독립 예열 칸을 사용한다.

Native observation uses an isolated Float64 worker state for particle integration and sweep cells. Only a complete paired state is published, guarded by simulation identity, configuration revision, physical step, recording generation and frame count. UI pause/reset/live edits/replay invalidate outdated publications. Rendering uses single-precision GPU field colors as display only; numerical E/B and trajectories remain Float64. In the vacuum model, pressure-balance boundaries and the faint tail silhouette never exert forces or deform the physical imposed field; the confined model instead applies the E/B boundary rule documented below.

Identical configuration, seed, Godot version/build and step sequence reproduce a run. Across platforms, floating-point implementation differences can prevent bit-identical trajectories; compare tolerances. RNG state is serialized as a decimal string to avoid JSON integer precision loss. Recordings contain complete paired particle states, RNG and injection state, accumulated measurements and exact macro-step indices. Lossless Godot Variant byte payloads (base64; objects disabled when decoding) preserve all Float64 state and the original configuration, since decimal JSON parsing can otherwise round by one ULP. Configuration and telemetry remain readable JSON. Sampling targets 15 Hz of simulation time at completed macro steps, at most one snapshot per tick, with actual timestamps; dt>1/15 s reduces available state frequency. Display replay is 15 FPS, so physical elapsed time must be read from stored timestamps. At 900 snapshots or a 128 MiB raw-state budget, recording stops explicitly. The loader accepts files up to 256 MiB.

Substep, population and v≤0.1c checks report errors and roll back the paired macro tick. They do not silently alter the field, particle charge or time step. Extremely magnetized electrons or strong compact sources need smaller dt and may be impractical in GDScript. Performance limits lower playback throughput, not numerical accuracy settings. No blanket guarantee is made for arbitrary extreme configurations.

CSV includes SI-unit columns for both branches' fluxes and crossing counts, pressure and analytical estimates, plus reduction percentages. JSON supplies configuration, model classification, measurement definition, software version and final full state. Config and recording schemas are versioned. Sweep exports include the forced dipole/fixed-axis mode, all grid values, actual duration, seed, crossing counts, field-strength conversion and partial/complete status. Camera/visibility settings never enter the physical state.

## Confined prescribed field

`field_model`은 기존 기본값 `"vacuum"`과 지정 경계 근사 `"confined"`를 지원한다. 후자는 총압과 압축 계수 2로 원천별 코 거리를 탐색하고 Shue 함수형 `r=r0[2/(1+cosθ)]^0.58` 안에 원천+평면 영상 쌍극자, IMF=0·E=0을 적용한다. 밖에서는 IMF와 상류 대류 전기장만 쓴다. 진공 모드의 이론 경계 표시는 힘을 가하지 않지만 가둔 모드의 경계는 적분 장을 바꾼다. 동적 경계의 Faraday 유도장·곡면 전류·전자–이온 분리 전기장·충격파·자기초 감속은 풀지 않는다. 노출량은 낮쪽 경계에 방사 방향 0.3 Rp를 더한 곡선의 첫 안쪽 통과율이다. 곡면 Bn과 내부 침투 기준의 미달이 남았으므로 [검증 기록](SHIELD_FIDELITY_VALIDATION.md)을 함께 읽는다.

## References

- [PlasmaPy Boris integrator documentation and source](https://docs.plasmapy.org/en/stable/api/plasmapy.simulation.particle_integrators.BorisIntegrator.html) — numerical velocity pusher; implementation here also uses symmetric position drift and subcycling.
- [JPL planetary physical parameters](https://ssd.jpl.nasa.gov/planets/phys_par.html) — representative planet sizes and masses.
- [NASA planetary fact sheets](https://nssdc.gsfc.nasa.gov/planetary/factsheet/) — orbital and dipole parameters; rounded reduced presets are documented above.
- [NASA Venus facts](https://science.nasa.gov/venus/venus-facts/) and [NASA Mars facts](https://science.nasa.gov/mars/facts/) — no Earth-like intrinsic global dipole is assigned.
- Farris, M.H. & Russell, C.T. (1994), *Determining the standoff distance of the bow shock: Mach number dependence and use of models*, JGR 99(A9), 17681–17689, DOI 10.1029/94JA01020. The curvature substitution is an implementation approximation, not a claim from the paper.
