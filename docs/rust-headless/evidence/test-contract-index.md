# 기존 검사의 계약 색인

소스에서 check/assert 호출이 있는 줄을 추출했다. 실행 결과는 runtime-checks.json과 구분한다.

## tests/approximate_flow_regression.gd


## tests/continuous_regressions.gd

- L49: `check(aligned and not geometry.result.vertices.is_empty(),"Signed line arclength makes animated phase follow B on both integration halves")`
- L55: `check(f.storm_arrival(f.domain().xmax)==28.0 and f.wind(28.5,f.domain().xmax).storm,"Legacy CME geometry update interval includes travel across the full domain")`
- L62: `check(sim.live_events.size()==1 and sim.history.all(func(row):return int(row.get("segment",0))<=1),"Continuing an earlier same-time live state removes discarded future segments")`
- L71: `check(csv_ok,"CSV cannot export a discarded future configuration sharing the current timestamp")`
- L81: `check(job.result.state==serial.snapshot(),"Isolated worker preserves exact serial Float64 state and numerical step")`
- L82: `check(origin.on.time_s==0 and origin.off.time_s==0,"Worker never mutates its input state or live scene")`
- L86: `check(job.result.frames.size()==1 and not job.result.recording,"Worker recording honors global 900-frame limit across batches")`
- L99: `check(sim.snapshot()==changed,"Completed old worker state cannot overwrite a live edit or paused time")`
- L108: `check(sim.step_index>0 and sim.config.sat_moment_am2==1e6 and runner.published_batches==1,"Current worker batch publishes paired state while preserving edited field")`
- L123: `check(app.map_low==null and app.view.field_min_t==1e-14 and app.view.field_max_t==1e-6,"Retired color-range inputs leave the actual Tesla range untouched")`
- L124: `check(app.view.layers["Coordinate grid"] and app.view.layers["Coordinate readout"],"Continuous view preserves default Cartesian grid, basis and coordinate aids")`
- L128: `check(app.cancel_sweep_button.visible and not app.cancel_sweep_button.disabled and not app.telemetry_window.visible,"Active sweep retains a reachable bottom cancellation control while popup is locked")`
- L130: `check(not app.sweep.active and not app.sim.busy,"Bottom cancellation releases sweep ownership immediately")`

## tests/continuous_view_tests.gd

- L44: `check(EM.length(f.planet_field(p))==0.0 and EM.length(f.satellite_field(p,0))>0.0,"Satellite-only condition removes planetary field but keeps independent source")`
- L45: `check(f.magnetic(p,0,true)==f.satellite_field(p,0) and EM.length(f.magnetic(p,0,false))==0.0,"Satellite-only ON/OFF isolates the artificial field")`
- L47: `check(EM.length(f.magnetic(p,0,true))==0.0,"Physical satellite switch removes source rather than changing display branch")`
- L50: `check(EM.length(f.planet_field(p))>0.0,"Planet field can be restored independently")`
- L54: `check(Config.migrate(old).planet_field_enabled and Config.migrate(old).satellite_enabled,"Older saved configurations preserve both original field sources")`
- L60: `check(near(f.estimates(0).magnetopause_m/before,0.5,0.002),"Pressure-balance guide visibly contracts with increased wind pressure")`
- L71: `check(error.is_empty() and sim.on.time_s==time and sim.step_index==steps,"Live satellite edit preserves current clock and integration step")`
- L72: `check(sim.on.snapshot().particles==particles and sim.on.snapshot().rng_state==rng,"Live edit keeps existing particle positions, velocities, weights and RNG")`
- L73: `check(sim.on.config.sat_moment_am2==1e6 and sim.off.config.sat_distance_m==6000.0 and sim.on.active_artificial_field,"Live field changes reach both engines before next integration")`
- L74: `check(sim.on.fields.domain()==domain and sim.off.fields.domain()==domain,"Live satellite movement retains fixed injection and measurement domain")`
- L75: `check(sim.on.measurement_epoch_s==time and sim.on.measured_number==0 and sim.live_events.size()==1,"Live conditions start an explicitly recorded new measurement window")`
- L77: `check(not sim.apply_live_satellite({"sat_distance_m":1e8}).is_empty() and sim.snapshot()==old,"Out-of-domain live movement is rejected atomically")`
- L78: `check(not sim.apply_live_satellite({"speed_m_s":2000.0}).is_empty() and sim.snapshot()==old,"Live satellite interface cannot silently change solar wind")`
- L79: `check(sim.step() and near(sim.on.telemetry().measurement_elapsed_s,0.1),"New measurement time excludes all previous satellite conditions")`
- L82: `check(sim.frames.back().state.config.satellite_enabled==false and sim.frames.back().state.step_index==sim.step_index,"Recording captures live change at its exact timestamp without fake physical step")`
- L88: `check(saved.is_empty() and not data.has("error"),"Recording with evolving field configuration validates and loads")`
- L93: `check(restored.snapshot()==sim.snapshot() and not restored.config.satellite_enabled,"Replay restores exact historical configuration, domain and measurement epoch")`
- L97: `check(restored.snapshot()==sim.snapshot(),"Numerical continuation after live-state replay stays deterministic")`
- L101: `check(meta.parameter_events.size()==2 and meta.initial_config.satellite_enabled and not meta.config.satellite_enabled and meta.measurement.window_start_s==sim.on.measurement_epoch_s,"Export preserves initial/final conditions and separate live-change events")`
- L102: `else: check(false,"Export preserves initial/final conditions and separate live-change events")`
- L111: `check(sim.snapshot()==before,"Optimized transaction checkpoint restores full state without Float64 serialization")`
- L114: `check(not sim.step() and sim.off.snapshot()==before.off and sim.on.snapshot()==before.on,"ON branch failure rolls back already completed OFF branch exactly")`
- L121: `check(engine.on.step() and near(engine.on.particles[0].p[0],-3900.0),"Render optimization leaves exact field-free SI displacement unchanged")`
- L129: `check(app.view.visible and app.solar_view==app.view,"Sun and local trajectories share one continuous canvas from launch")`
- L130: `check(not app.settings_window.visible and not app.telemetry_window.visible and app.view.size.x>1400,"Closed popups free the full observation width")`
- L132: `check(app.settings_window.visible,"Settings open as a separate closable popup")`
- L135: `check(near(app.pending.density_1au_m3,1e7,1e-8) and near(app.pending.speed_m_s,400000.0),"nPa strength input produces independently known density while retaining km/s speed")`
- L141: `check(app.locked_buttons.all(func(b):return b.disabled) and app.view.mouse_filter==Control.MOUSE_FILTER_STOP,"Playback locks staged buttons while keeping the observation camera usable")`
- L148: `check(app.view.zoom>zoom and app.sim.snapshot()==playing_state,"Mouse wheel zooms the observation camera during playback without touching numerical state")`
- L151: `check(app.sim.config.sat_moment_am2==2e16 and app.sim.on.time_s==time and app.sim.running,"Bottom satellite control changes live field without pausing or resetting")`
- L154: `check(app.locked_buttons.all(func(b):return not b.disabled) and app.view.mouse_filter==Control.MOUSE_FILTER_STOP,"Pause restores popup and camera controls")`
- L160: `check(app.view.field_min_t==low and app.view.field_max_t==high,"Changing field units preserves actual Tesla limits")`
- L163: `check(Vector3(a.r,a.g,a.b).distance_to(Vector3(b.r,b.g,b.b))>0.5,"Weak and strong magnetic fields have visibly separated fixed colors")`
- L167: `check(not app.sim.config.planet_field_enabled and app.sim.config.satellite_enabled,"Native settings apply a physical satellite-only experiment")`

## tests/coupled_integration_tests.gd

- L23: `check(event.load_path("res://assets/research/matched-20230424.json").is_empty(),"Actual MMS1/GAMERA same-event asset loads with provenance")`
- L24: `check(event.statistics("b").n==20 and event.statistics("speed").n==0,"Twenty original-cell B pairs accepted; flagged FPI speed remains absent")`
- L26: `check(absf(first.observed.bx*1e9-8.664882057905197)<1e-8 and absf(first.observed.by*1e9+11.489905736843745)<1e-8 and absf(first.observed.bz*1e9+50.2834636648496)<1e-8,"Independent original first MMS GSM vector maps to local (-X,Z,Y)")`
- L27: `check(absf(first.time_s-1682330460.0434341)<0.0001 and first.field_time_s==first.time_s,"Actual fractional MJD time preserved, not an invented 10:00 frame")`
- L29: `check(modern.load_path("res://assets/research/mhd-20230424.json").is_empty() and modern.frames.size()==3 and modern.metadata.radius_m==6378100.0,"Three same-event 3D frames preserve source radius and SI contract")`
- L30: `check(modern.metadata.derived_fields.has("jx") and modern.data.frames[0].has("derived_current_valid"),"Derived display current is explicitly marked instead of native J")`
- L33: `check(parsed.error.is_empty() and parsed.frame.time_s==1.25 and parsed.axes[0][0]==-1.5*6378000.0,"PostIDL axes come from declared bins, never repeated/averaged row coordinates")`
- L36: `check(f.ux[0]==400000.0 and f.uy[0]==30000.0 and f.uz[0]==20000.0 and is_equal_approx(f.bx[0],-7e-9) and is_equal_approx(f.by[0],9e-9) and is_equal_approx(f.bz[0],8e-9),"3D vectors and dimensional n/U/P/B/J rotate with proper signs")`
- L40: `check(main.category_options.item_count==10 and main.coupled_panel.event.rows.size()==20,"Right popup exposes real comparison and direct MHD compute controls")`
- L43: `check(not main.category_options.is_item_disabled(9) and main.research_panel.quantity_options.is_item_disabled(4),"Comparison stays usable in research playback; unverified native current is disabled")`

## tests/coupled_render_capture.gd


## tests/coupled_review_regression.gd

- L17: `check(rejects,"Malformed/negative/fractional/nonfinite expiry counts rejected before state restoration")`
- L19: `check(IO.validate_snapshot(state).is_empty(),"Legacy recording without optional expiry counter still accepted")`
- L33: `check(not parser.result.error.is_empty() and not parser.result.has("path"),"Actual output write failure cannot publish a successful saved path")`

## tests/event_failure_state.gd


## tests/event_mhd_contract.gd

- L13: `check(event.load_bundle().is_empty(),"Audited real driver and actual MMS orbit load as a complete case")`
- L15: `check(event.data.rows.size()==26 and event.data.metadata.blocked_original_interval.missing_plasma_records==44,"Selected complete 26-minute input does not disguise the rejected original interval")`
- L18: `check(not Case.validate(gap,event.track).is_empty(),"A missing source minute cannot silently become an interpolated observation")`
- L20: `check(not Case.validate(bad,event.track).is_empty(),"Provider fill is rejected before a scientific process can start")`
- L22: `check(not Case.validate(late,event.track).is_empty(),"Missing future BSN coverage for upstream propagation is rejected")`
- L26: `check(prepared.error.is_empty(),"A scientific job contains actual IMF, orbit, parameter and provenance files")`
- L28: `check(params.contains("#SOLARWINDFILE\nT\nIMF.dat") and params.contains("vary\t\tTypeBcWest") and params.contains("#UPDATEB0\n60.0"),"Official variable boundary and time-dependent Earth axis are enabled")`
- L30: `check(imf.contains("#SATELLITEXYZ\n30.000000000000") and imf.contains("#TIMEDELAY\n0.0") and imf.contains("2023 04 24 09 27 00 000"),"Original BSN clock is retained and the native reference plane applies no second L1 delay")`
- L41: `check(converted.error.is_empty() and converted.data.frames.size()==2 and converted.data.frames[0].time_s==1682329200.0 and converted.data.metadata.time_basis=="UTC","Only evaluation frames publish with true 2023-04-24 09:40 UTC rather than elapsed seconds")`
- L43: `check(not Output.load_folder(folder).error.is_empty(),"A changed calculation input is rejected before a result can claim event provenance")`

## tests/event_native_format.gd


## tests/event_observer_match.gd

- L16: `check(parsed.error.is_empty() and parsed.rows[0].time_s==t and absf(parsed.rows[0].b_t[0]+1e-9)<1e-20 and absf(parsed.rows[0].b_t[1]-3e-9)<1e-20 and absf(parsed.rows[0].b_t[2]-2e-9)<1e-20,"Official satellite columns preserve UTC and proper GSM-to-local vector rotation")`
- L17: `check(not Observer.read_satellite(text.replace("785","786"),t-780).error.is_empty(),"Native UTC cannot disagree with the physical elapsed time")`
- L24: `check(paired.error.is_empty() and absf(paired.data.rows[0].modeled.bx-2e-9)<1e-20,"Equal 60-second windows reproduce the independently known linear-field mean")`
- L27: `check(issue.is_empty() and absf(event.statistics("b").rmse)<1e-10 and absf(event.statistics("b","baseline").rmse-8)<1e-10,"An explicit native MHD control is retained instead of overwritten by the prescribed dipole")`
- L29: `check(not Observer.compare(gap,control,reference).error.is_empty(),"Missing native observer coverage refuses a fabricated comparison mean")`
- L32: `check(not Observer.compare(displaced,control,reference).error.is_empty(),"A mismatched physical observer position is rejected")`
- L34: `check(not Observer.compare(native,other,reference).error.is_empty(),"Unmatched numeric CFL settings cannot enter the paired forcing comparison")`
- L36: `check(not Observer.read_completed(empty).error.is_empty(),"Unfinished or failed native jobs cannot publish observational accuracy")`

## tests/event_position_precision.gd


## tests/event_review_regressions.gd

- L21: `check(key==Observer.conditions_hash(control,"same-orbit"),"Actual paired parameters differ only in upstream forcing")`
- L22: `check(key!=Observer.conditions_hash(control.replace("0.2\t\tCflExpl","0.6\t\tCflExpl"),"same-orbit") and key!=Observer.conditions_hash(control,"different-orbit"),"Actual numeric settings and orbit enter the comparison condition fingerprint")`
- L25: `check(panel.case_options.selected==0 and panel.observed_case.issue.is_empty() and not panel.start_button.disabled,"Real application loads audited observed input as its default new calculation")`
- L28: `check(panel.driver_event.rows.is_empty() and panel.driver_event.metadata.is_empty() and not panel.driver_plot.visible,"Failed new comparison clears previous statistics and export data")`
- L35: `check(panel.load_task<0 and shell.research_player.dataset.metadata.title=="last","Rapid source changes publish the last requested background dataset")`
- L40: `check(panel.load_task<0 and shell.research_player.dataset.metadata.title=="last","Leaving a queued load prevents stale publication over a newer user choice")`

## tests/flow_detail_tests.gd

- L25: `check(app.view.playback_rate==123.5,"Direct playback entry accepts an exact fractional multiplier")`
- L28: `check(app.view.playback_rate==604800.0 and app.rate_input.max_value==7,"Direct days per second entry supports the full 7-day limit")`
- L33: `check(app.sim.on.time_s==Solar.first_arrival(app.sim.config,inlet) and app.sim.on.particles.is_empty(),"Arrival start skips only empty source transit without fabricating particles")`
- L34: `check(app.view.display_time()==app.sim.on.time_s and app.sim.on.fields.wind(app.view.display_time(),inlet).present,"Arrival start opens when plasma is first present at the inlet")`
- L37: `check(not Config.migrate(legacy).start_at_arrival,"Older configurations retain their original start semantics")`
- L40: `check(not app.sim.config.planet_field_enabled and app.sim.config.satellite_enabled,"Planet-off control leaves an independent satellite-only field")`
- L42: `check(is_equal_approx(app.sim.config.sat_moment_am2,1e18) and app.sim.on.time_s==numerical_time,"Satellite moment change applies without advancing precise time")`
- L44: `check(not app.sim.config.satellite_enabled,"Satellite off removes its field source")`
- L46: `check(app.settings_window.position.x>app.size.x*0.5 and app.settings_window.size.x<=500,"Settings popup docks compactly at the right")`
- L47: `check(app.settings_window.transparent_bg and app.settings_window.theme.get_stylebox("panel","PanelContainer").bg_color.a<1.0,"Settings popup has a translucent native viewport and panel")`
- L49: `check(app.view.solar_radius()<=28 and app.view.screen(Vector2.ZERO).x>app.size.x*0.5,"Small Sun accompanies the main planetary observation area")`

## tests/flow_regression_tests.gd

- L29: `check(app.view.playback_rate==100.0 and app.sim.speed==100.0 and app.sim.transit_speed==100.0,"Default requested playback rate is 100x in visual and precise controls")`
- L31: `check(app.sim.speed==604800.0 and app.sim.transit_speed==604800.0,"Maximum 7 days per second reaches the solver and transit rates")`
- L32: `check(is_equal_approx(exp(app.rate_slider.max_value),604800.0) and app.rate_readout.text.contains("일/s"),"Rate slider reaches 7 days/s and displays understandable units")`
- L37: `check(app.sim.in_transit(),"Solar-release start is still in source transit")`
- L43: `check(not app.sim.in_transit() and before_key!=app.view.overlay.completed_key,"Jump across source transit regenerates geometry for arrived IMF")`
- L50: `check(app.view.preview_time_s==app.sim.on.time_s and app.sim.replay_index<0,"Continue from recorded frame synchronizes the display clock")`

## tests/flow_view_tests.gd

- L23: `check(app.view.display_time()==app.sim.on.time_s,"Display uses the solver clock; no separate visual clock")`
- L28: `check(app.view.zoom==earth_zoom*2.0 and app.sim.running,"Bottom zoom works during playback")`
- L32: `check(app.view.zoom==satellite_zoom*0.5,"Satellite focus also supports zoom out")`
- L34: `check(is_equal_approx(app.sim.config.sat_moment_am2,1e18),"Log moment slider applies SI moment immediately")`
- L36: `check(is_equal_approx(app.sim.config.sat_moment_am2,2.5e18),"Scientific coefficient preserves the selected exponent")`
- L38: `check(app.sim.config.sat_moment_am2==0.0,"Zero dipole moment remains available")`
- L40: `check(wind_tab.is_ancestor_of(app.inputs.storm_duration_s.spin) and wind_tab.is_ancestor_of(app.inputs.speed_m_s.spin),"Ordinary wind and finite CME settings share the same tab")`
- L41: `check(app.info_buttons.storm_duration_s.tooltip_text.contains("일반 태양풍은 계속"),"Duration info explains finite CME duration versus continuous quiet supply")`
- L43: `check(app.parameter_help.dialog_text.contains("CME"),"Info icon opens a native explanatory popup")`
- L49: `check(app.sim.snapshot()==held,"Single-step holds numerical state while particle calculation is off")`
- L51: `check(not app.sim.recording,"Particle-off mode cannot record fake particle frames")`

## tests/matched_event_tests.gd

- L17: `check(event.load_data(c).is_empty(),"Explicit same-event UTC/SI vectors load")`
- L19: `check(s.n==3 and is_equal_approx(s.bias,2.0) and is_equal_approx(s.mae,2.0) and is_equal_approx(s.rmse,2.160246899469287),"Bias/MAE/RMSE match independently worked 1,2,3 nT errors; flagged row excluded")`
- L20: `check(event.statistics("b")==s,"Total field uses magnitude of paired mean vectors")`
- L21: `check(event.statistics("n_m3").n==0,"Unavailable density stays unavailable instead of zero")`
- L22: `check(event.statistics("bx","baseline").n==s.n,"Prescribed baseline uses identical paired population")`
- L24: `check(not Event.validate(c).is_empty(),"Different event identities rejected")`
- L26: `check(not Event.validate(c).is_empty(),"Frame mismatch outside declared time tolerance rejected")`
- L28: `check(not Event.validate(c).is_empty(),"Unconverted SM cannot be relabeled as GSM")`
- L30: `check(event.export_to(folder).is_empty() and IO.read_json(folder+".json").statistics.b.mhd.n==3,"CSV and provenance JSON export same accepted population")`

## tests/matched_orbit_tests.gd

- L15: `check(player.track.size()==20 and player.probe_label=="MMS1 실제 관측 궤도","Same-event action opens actual MMS1 orbit with explicit observer identity")`
- L16: `check(Array(player.position_at(event.rows[0].time_s))==event.rows[0].position_m and Array(player.position_at(event.rows[-1].time_s))==event.rows[-1].position_m,"Orbit endpoints equal original colocated comparison positions without extrapolation")`
- L22: `check(clean,"Derived display current is omitted from exported source-field observations")`
- L23: `check(main.research_panel.source_label.text.contains(str(player.dataset.metadata.source_hash_scope)),"Selected-index SHA scope is displayed explicitly after review fix")`

## tests/mhd_completed_capture.gd


## tests/mhd_completed_output.gd

- L14: `check(parser.result.error.is_empty(),"Complete original physical-time output converts with official units, headers and proper rotation")`
- L17: `check(dataset.metadata.time_basis=="simulation_seconds" and dataset.times[0]==0 and dataset.times[-1]>=1200.0 and dataset.times.size()>8,"Steady iterations excluded; actual saved physical times reach 20 minutes")`
- L20: `check(not upstream.is_empty() and absf(upstream.n_m3*1e-6-20.0)<1.0 and upstream.ux>0,"Pressure-pulse density and Sun-to-Earth velocity survive SI/local display conversion")`
- L22: `check(DirAccess.copy_absolute(parser.result.path,destination)==OK and FileAccess.get_sha256(destination)==FileAccess.get_sha256(parser.result.path),"Packaged time series is the completed validated computation, not generated display deformation")`

## tests/mhd_progress_tests.gd


## tests/mhd_publish_regression.gd


## tests/native_acceleration_tests.gd

- L32: `check(ClassDB.class_exists("SolarWindKernel"),"Native GDExtension is registered")`
- L65: `check(false,"CUDA kernel initialized: "+backend_seen)`
- L67: `check(expected==cpu_ok and (compare(reference,cpu) if expected else cpu.snapshot()==cpu_before),"CPU Float64 parity and rollback: "+fixture[0])`
- L68: `check(expected==gpu_ok and (compare(reference,gpu) if expected else gpu.snapshot()==gpu_before),"CUDA Float64 parity and rollback: "+fixture[0])`
- L80: `check(impacts.step() and impacts.impacts==2 and impacts.latitude_samples[7]==1 and impacts.latitude_samples[10]==1,"Actual segment-circle surface hits populate signed latitude bins")`
- L81: `check(is_equal_approx(impacts.latitude_number[7]+impacts.latitude_number[10],200.0),"Latitude accumulation uses macroparticle weights")`
- L84: `check(impacts.latitude_samples.count(0)==18,"New measurement window clears latitude bins")`
- L86: `check(impacts.latitude_samples[7]==1 and impacts.latitude_samples[10]==1,"Recording restore preserves measured latitude bins")`
- L96: `if not engine.step():check(false,"Benchmark step: "+engine.last_error);break`

## tests/native_smoke.gd


## tests/observational_comparison.gd


## tests/particle_display_changes.gd

- L22: `check(var_to_bytes(without.result.state)==var_to_bytes(with_lines.result.state) and var_to_bytes(without.result.history)==var_to_bytes(with_lines.result.history),"Enabling coupled B geometry leaves exact numerical state, RNG and measurements unchanged")`
- L23: `check(not without.result.has("magnetic_geometry") and with_lines.result.has("magnetic_geometry"),"Hidden B lines request no extra geometry work")`
- L26: `check(not cached.result.has("magnetic_geometry"),"An unchanged static B shape is reused without retracing")`
- L30: `check(Geometry.state_key(c,tail,"Combined",domain,1)!=Geometry.state_key(c,tail+1.0,"Combined",domain,1),"Local storm trailing edge remains dynamic while crossing the domain")`
- L32: `check(Geometry.state_key(c,beyond_box,"Combined",domain,1)!=Geometry.state_key(c,beyond_box+1.0,"Combined",domain,1),"A front beyond the particle box still updates B lines within their extended trace range")`
- L42: `check(consecutive and is_equal_approx(track.points[0].x,0.58),"Old samples are dropped; all retained recent points stay consecutive without decimation chords")`
- L45: `check(main.view.trajectory_overlay.segments.size()==2*(track.points.size()-1) and main.view.trajectory_overlay.segments[0]==main.view.screen(track.points[0]),"Only recorded local path segments are drawn, with no synthetic Sun-to-inlet connector")`
- L47: `check(main.view.trails[17].points.size()==1 and main.view.trajectory_overlay.segments.is_empty(),"An expired history disappears instead of bridging the time gap with a line")`

## tests/particle_gate_tests.gd

- L20: `check(app.sim.snapshot()==before and not app.view.layers["Particles"],"Particle switch off holds numerical time, positions, velocities and source transit")`
- L22: `check(app.sim.snapshot()==before and not app.sim.running,"Single-step cannot integrate while particles are disabled")`
- L24: `check(not app.sweep.active and not app.sim.busy,"Automatic experiments cannot bypass the disabled particle computation")`
- L27: `check(app.sim.config.sat_moment_am2==2e16 and app.sim.on.time_s==before.on.time_s,"Field and satellite edits still apply while particle motion is held")`
- L36: `check(app.sim.on.time_s>before.on.time_s and app.view.layers["Particles"] and app.particles_check.button_pressed and not app.layer_checks.has("Particles"),"Re-enabling particles resumes saved state with a single synchronized switch")`

## tests/particle_line_pause.gd

- L27: `check(settled and main.view.line_density==32 and not main.view.overlay.coherent_updates,"Pause starts independent replacement geometry through the actual view cache after a pending density change")`
- L28: `check(main.physics_runner.published_batches==0 and main.sim.on.time_s==0.0,"The discarded pre-pause numerical state and its geometry do not publish late")`
- L32: `check(await settle(main) and main.view.line_density==48 and main.sim.on.time_s==0.0,"Same-epoch integrated geometry invalidates the view cache and becomes visible")`

## tests/particle_line_playback.gd

- L20: `check(main.view.overlay.lines.visible,"Particle B geometry is visible before playback")`
- L32: `check(main.sim.on.time_s>0 and main.physics_runner.published_batches>=8,"Actual numerical batches continue while line density changes")`
- L33: `check(visible_batches>=7,"B lines remain visible during advancing playback after changing line count")`
- L34: `check(exact_batches>=7,"Visible dynamic B lines share the exact published particle/map epoch")`
- L37: `check(main.view.overlay.lines.visible and not main.view.overlay.pending and main.view.line_density==32,"The requested density completes and remains visible after pause")`

## tests/particle_retirement_tests.gd

- L21: `check(engine.step() and engine.particles.size()==1 and engine.particles[0].id==101,"Old/absorbed tracers disappear and young tracer survives: "+backend)`
- L22: `check(engine.impacts==1 and engine.get("expired_tracers")==1,"Expiry is separate from actual Earth impacts: "+backend)`
- L24: `check(restored.particles[0].born_time_s==1500 and restored.get("expired_tracers")==1,"Recording preserves birth time and expiry count: "+backend)`
- L29: `check(view.trails.is_empty(),"Retired particle loses its whole visible trail immediately, even at same saved time")`

## tests/popup_keyboard_regression.gd

- L24: `check(ui.sim.running,"Actual Space down/up activates focused popup playback exactly once")`
- L26: `check(not ui.sim.running,"Focused popup playback pauses exactly once")`
- L32: `check(ui.live_enabled.button_pressed!=before and not ui.sim.running,"Focused satellite checkbox toggles without starting playback")`
- L41: `check(ui.sim.running and ui.sim.on.time_s>0 and ui.settings_window.visible,"Settings stay open during advancing precise simulation")`

## tests/popup_playback_tests.gd

- L18: `check(ui.sim.running and ui.settings_window.visible,"Space starts playback while settings remain open")`
- L20: `check(not ui.sim.running and ui.settings_window.visible,"Space pauses without closing settings")`
- L22: `check(ui.sim.running,"Focused settings Window routes playback shortcut")`
- L24: `check(not ui.sim.running,"Pinned popup button pauses playback")`
- L26: `check(ui.sim.running and ui.settings_window.visible,"Pinned popup button resumes with panel open")`
- L28: `check(ui.live_distance.editable and ui.distance_slider.editable,"Live satellite controls remain available during playback")`
- L29: `check(not ui.inputs.speed_m_s.spin.editable,"Initial wind conditions stay locked during playback")`
- L35: `check(not ui.sim.running,"Typing in a focused numeric field does not start playback")`
- L41: `check(ui.settings_apply.visible,"Apply/reset is visible for staged satellite settings")`
- L42: `check(ui.settings_scroll.size.y>200 and ui.settings_play.get_global_rect().end.y<ui.settings_scroll.get_global_rect().position.y,"Playback header stays above scrolling settings")`
- L45: `check(rect.position.x>=dimensions.x*0.55 and rect.end.x<=dimensions.x-12 and rect.end.y<dimensions.y-90,"Right popup leaves scene and bottom transport clear at %dx%d" % [dimensions.x,dimensions.y])`
- L48: `check(ui.research_player.running and ui.settings_window.visible,"Pinned playback also controls actual observation replay")`
- L50: `check(not ui.research_player.running,"Popup shortcut pauses research replay")`

## tests/precision_regression_tests.gd

- L20: `check(cpu.step() and gpu.step(),"Both verified native backends still execute after metadata fix")`
- L21: `check(cpu.accelerator.kernel.call("backend")=="Native CPU Float64" and gpu.accelerator.kernel.call("backend")=="CUDA GPU Float64","Backend provenance belongs to each isolated kernel instance")`
- L28: `check(not sim.step() and sim.snapshot()==before,"Paired failure rolls back backend provenance and latitude state together")`
- L31: `check(IO.validate_snapshot(invalid).contains("backend"),"Malformed backend recording metadata is rejected before restore")`
- L39: `check(inlet.x>=0 and inlet.x<app.view.size.x,"Arrival-start camera includes the first visible source inlet")`
- L55: `check(high>low and close>high and app.sim.snapshot()==snapshot,"Precise trajectory display density and zoom reveal more actual paths without changing physics")`

## tests/precision_ui_tests.gd

- L19: `check(app.view.layers["Particles"] and app.particles_check.button_pressed,"Default view uses actual precise trajectories")`
- L22: `check(app.parameter_tabs.get_tab_count()==10 and app.category_options.item_count==app.parameter_tabs.get_tab_count(),"All settings grouped into ten right-popup categories")`
- L23: `check(app.settings_window.is_ancestor_of(app.rate_input) and app.settings_window.is_ancestor_of(app.distance_slider) and app.settings_window.is_ancestor_of(app.latitude_plot),"Time, live satellite and latitude graph are all in the right popup")`
- L27: `check(app.start_options.selected==1 and app.sim.on.time_s==Solar.first_arrival(app.sim.config,app.sim.on.fields.domain().xmin),"Start selector is synchronized and arrival begins at the first local visible front")`
- L30: `check(app.settings_window.visible and not app.settings_window.exclusive,"Right settings remain usable during playback without modal camera blocking")`
- L38: `check(app.view.zoom>zoom and app.sim.running,"Wheel zoom works during actual playback")`
- L48: `check(app.view.center!=before,"Drag pan works during playback")`
- L51: `check(is_equal_approx(app.sim.config.sat_distance_m,7*app.sim.config.radius_m) and app.sim.on.time_s==time,"Satellite distance slider applies live without advancing physical time")`
- L53: `check(app.parameter_tabs.current_tab==4 and app.settings_window.visible,"Measurement button opens the latitude graph category")`
- L56: `check(not exported.has("error") and FileAccess.file_exists(exported.csv),"Latitude CSV/JSON are exported with physical units and empty-data semantics")`
- L58: `check(metadata.bin_width_deg==10 and metadata.area_definition.contains("not a full 3D"),"Latitude export states the 2D meridian measurement area")`
- L61: `check(IO.validate_snapshot(invalid).contains("latitude"),"Malformed saved latitude arrays are rejected")`

## tests/research_regressions.gd

- L19: `check(not Dataset.validate(c).is_empty(),"Malformed internal radius rejected before render")`
- L25: `check(player.field_time(0.5)==0.0 and player.field_time(1.5)==1.0,"Held MHD snapshot reports its actual saved field time")`
- L28: `check(geometry.result.velocity.is_empty() and not geometry.result.message.is_empty() and geometry.result.bounds.size==Vector2.ZERO,"Outside slice is missing instead of clamped")`
- L39: `check(viewer.texture!=null and viewer.geometry_field_time==0.0,"Completed geometry publishes with its own time during faster playback")`
- L50: `check(is_equal_approx(ui.active_zoom(),before*1.5625),"Repeated real plus-button signals use active research camera")`
- L55: `check(ui.research_player.time==100 and ui.research_player.field_time(100)==0,"One step moves observer to next track point without advancing steady field")`
- L59: `check(ui.research_panel.probe_plot.samples.is_empty(),"Switch to observations clears previous MHD observer curve")`

## tests/research_replay_tests.gd

- L25: `check(d.load_data(c).is_empty(),"3D SI data accepted")`
- L27: `check(absf(s.get("n_m3",0)-17.0)<1e-12,"Independent affine 3D trilinear golden value")`
- L28: `check(d.sample(PackedFloat64Array([-0.1,1,1]),0).is_empty(),"Outside volume is missing, not extrapolated")`
- L29: `check(d.sample(PackedFloat64Array([1,1,1]),1).is_empty(),"Outside physical time is missing")`
- L31: `check(trace.size()==4 and trace[-1].z>trace[0].z and absf(trace[-1].z-trace[-1].x)<1e-6,"Actual velocity trace advances in all three dimensions")`
- L34: `check(d.sample(PackedFloat64Array([1,1,1]),0).is_empty(),"Masked interpolation corner invalidates result")`
- L36: `check(not d.load_data(c).is_empty(),"Unconverted units rejected")`
- L38: `check(not d.load_data(c).is_empty(),"Unconverted coordinates rejected")`
- L40: `check(not d.load_data(c).is_empty(),"Steady cases cannot masquerade as a time sequence")`
- L42: `check(real.load_path("res://assets/research/omni-event.json").is_empty(),"Real OMNI event opens offline")`
- L43: `check(real.metadata.cadence_s==300 and real.metadata.extra_delay_s==0 and real.rows.size()>100,"Five-minute source and zero duplicate delay preserved")`
- L47: `check(real.observation_at(real.times[0]).is_empty(),"Invalid observation stays missing")`
- L49: `check(not real.load_data(obs).is_empty(),"Duplicate OMNI propagation delay rejected")`
- L52: `check(not real.load_data(obs).is_empty(),"Duplicate observation epochs rejected")`
- L54: `check(player.open("res://assets/research/mhd-case.json").is_empty(),"Actual author-deposited global 3D MHD case opens")`
- L55: `check(player.dataset.shape==Vector3i(65,41,21) and player.dataset.metadata.source_cells==1939456 and player.dataset.metadata.time_basis=="steady_state","Source cells, 3D grid and steady-state provenance kept")`
- L57: `check(not player.running and player.time==0,"Single steady case cannot invent field evolution")`
- L59: `check(not player.probe_rows()[0].fields.is_empty(),"3D virtual observer samples real MHD fields")`
- L62: `check(player.load_track("user://research-track-test.json").is_empty(),"3D observer trajectory loads with explicit time basis")`
- L64: `check(player.running and player.time>0 and player.field_time(player.time)==0,"Observer clock moves through a fixed steady field")`
- L66: `check(rows.size()==257 and rows[-1].observer_time_s==100 and rows[-1].field_time_s==0,"Observer profile has distinct observer and physical field times")`
- L67: `check(player.export_probe("user://research-observer-test").is_empty() and FileAccess.get_file_as_string("user://research-observer-test.csv").contains("physical_field_time_s"),"Virtual observer CSV and metadata preserve definitions")`
- L78: `check(ui.research_active and not ui.view.visible and ui.research_view.visible and ui.sim.snapshot()==before,"Research playback and camera selection preserve hidden physics state")`
- L80: `check(ui.sim.snapshot()==before and ui.live_enabled.disabled,"Precomputed results reject artificial-field edits")`
- L85: `check(ui.research_view.zoom>zoom,"Research camera zoom remains usable during playback")`
- L87: `check(ui.sim.snapshot()==before and ui.view.visible and not ui.research_view.visible,"Returning restores precise view without resetting state")`

## tests/run_tests.gd

- L50: `check(near(EM.dynamic_pressure(5e6, 4e5), 1.338097538952e-9), "SI proton dynamic pressure = 1.338097538952 nPa")`
- L51: `check(near(EM.magnetic_pressure(5e-9), 9.9471839379e-12, 1e-9), "SI magnetic pressure at 5 nT")`
- L53: `check(near(b[2], -1.25000000068e-8, 1e-9), "Dipole equatorial field and sign")`
- L55: `check(near(b[2] / b2[2], 8.0), "Dipole inverse-cube scaling")`
- L57: `check(near(axial[2] / -b[2], 2.0), "Dipole polar/equatorial ratio is 2")`
- L59: `check(near(rotated[1], axial[2]), "Dipole rotates consistently with moment")`
- L60: `check(EM.length(EM.dipole(EM.vec(), EM.vec(1, 0, 0), 1.0)) < 1e-5, "Finite source core has no singularity")`
- L61: `check(EM.length(EM.toroid(EM.vec(4, 0, 0), EM.vec(0, 0, 1), 2, 0.5, 1e6)) == 0.0, "Ideal toroid has zero external field")`
- L63: `check(near(tor[1], 0.100000000054, 1e-9) and tor[0] == 0.0, "Toroid Ampere-law field and azimuthal direction")`
- L65: `check(near(v[0], 4.99375390381012) and near(v[1], -0.249843847595253), "Boris update matches independent PlasmaPy worked example")`
- L67: `check(v == EM.vec(3, 1, 3), "Electric-only Lorentz acceleration")`
- L71: `check(near(EM.dot(v, v), 1.0, 1e-11), "Boris conserves kinetic energy in static uniform B after 10000 steps")`
- L79: `check(EM.length(EM.add(fine, EM.mul(exact, -1))) < EM.length(EM.add(coarse, EM.mul(exact, -1))) * 0.26, "Boris gyro phase exhibits second-order convergence")`
- L84: `check(Config.validate(c).is_empty(), "Default configuration validates")`
- L87: `check(Config.validate(p).is_empty(), name + " preset validates")`
- L88: `check(Config.planet(c, "Venus").planet_b_t == 0.0 and Config.planet(c, "Mars").planet_b_t == 0.0, "Venus and Mars have no invented global intrinsic dipole")`
- L92: `check(near(f.wind(0).dynamic_pressure / p1, 0.25), "Distance changes density and dynamic pressure by inverse-square model")`
- L98: `check(near(f.estimates(0).magnetopause_m / rm1, 0.5, 0.002), "Pressure balance exhibits approximately P^-1/6 scaling")`
- L105: `check(not f.wind(arrival - 0.001).storm and f.wind(arrival + 0.001).storm and not f.wind(arrival + 2.001).storm, "CME slab propagates with a finite trailing edge")`
- L106: `check(near(f.wind(arrival + 0.001).density / f.wind(0).density, c.storm_density_factor), "CME density enhancement is applied at arrival")`
- L112: `check(near(EM.length(p0), 42164000) and absf(pquarter[1]) > 42163000, "GEO uses geocentric distance and moves away from sunward axis")`
- L115: `check(not Config.validate(c).is_empty(), "GEO gate validation uses actual orbital domain instead of inactive fixed distance")`
- L117: `check(Config.validate(c).is_empty(), "Valid upstream L1 measurement gate is accepted")`
- L119: `check(not Config.validate(c).is_empty(), "Non-finite configuration is rejected")`
- L122: `check(not Config.validate(c).is_empty(), "Satellite overlapping planet is rejected")`
- L128: `check(engine.step(), "Field-free particle macro step succeeds")`
- L129: `check(near(engine.particles[0].p[0], -1050) and engine.particles[0].p[2] == 0, "Field-free motion is exact and spatial z remains zero")`
- L130: `check(engine.measured_tracers == 1 and engine.measured_number == 2e8, "Gate crossing counts macroparticle physical weight")`
- L131: `check(near(engine.telemetry().particle_flux_m2_s, 5e5), "Flux uses gate area, one-meter depth and elapsed time")`
- L132: `check(near(engine.telemetry().energy_flux_w_m2, 4.181554809225e-16), "Energy flux uses full kinetic energy and SI units")`
- L133: `check(engine.step() and engine.impacts == 1 and engine.particles.is_empty(), "Absorbing surface catches a crossing segment")`
- L134: `check(engine.measured_tracers == 1, "A tracer contributes at most one gate crossing")`
- L138: `check(false, "Zero-source paired steps remain stable")`
- L139: `check(pair.off.snapshot() == pair.on.snapshot(), "Shield ON/OFF coincide when artificial moment is zero")`
- L140: `check(is_nan(Simulation.new(c).reductions().particle_pct), "Zero baseline reports N/A rather than assigned effectiveness")`
- L146: `check(off.step() and on.step(), "Finite artificial dipole integrates with adaptive substeps")`
- L147: `check(absf(on.particles[0].v[2] - off.particles[0].v[2]) > 1.0, "Artificial field changes charged-particle trajectories without assigned shielding fraction")`
- L148: `check(on.max_gyro_angle <= c.gyro_limit_rad * 1.001, "Adaptive substeps respect gyro-angle limit")`
- L153: `check(not guarded.step() and not guarded.last_error.is_empty(), "Extreme field triggers an explicit numerical safeguard")`
- L154: `check(guarded.snapshot() == before, "Failed ON branch rolls back the complete paired tick")`
- L165: `check(not excessive.step() and excessive.snapshot() == before, "Extreme emission is rejected before unbounded allocation")`
- L170: `check(stable, "Default Earth scenario completes initial numerical steps")`
- L179: `check(a.snapshot() == b.snapshot(), "Same seed and steps reproduce the complete paired state")`
- L184: `check(a.frames.size() == 21, "Recording stores origin and actual completed-step states")`
- L186: `check(IO.save_recording(path, a).is_empty(), "Recording JSON write succeeds")`
- L188: `check(not data.has("error"), "Recording JSON validates and loads")`
- L193: `check(b.snapshot() == a.snapshot(), "Full precision JSON roundtrip restores exact numerical state")`
- L197: `check(b.snapshot() == a.snapshot(), "Recorded RNG and emission state reproduce subsequent integration")`
- L202: `check(b.replay_index == 3, "Replay retains fractional display time and delivers 15 FPS at 20 render FPS")`
- L204: `check(IO.save_config(path, c).is_empty() and not IO.load_config(path).has("error"), "Simulation settings save/load roundtrip")`
- L210: `check(not out.has("error"), "CSV/JSON export succeeds")`
- L219: `check(headings.has("particle_flux_m2_s") and headings.has("off_crossing_tracers") and headings.has("energy_pct"), "CSV includes units, matched control counts and separate energy reduction")`
- L220: `check(near(last[headings.find("particle_flux_m2_s")].to_float(), 5e5), "CSV preserves an independently known flux value")`
- L222: `check(meta.model == "prescribed-field-2D3V-nonrelativistic" and meta.measurement.extrusion_depth_m == 1.0 and meta.has("final_state"), "JSON identifies model, boundary, units and complete final state")`
- L227: `check(sweep.results.size() == 2 and sweep.error.is_empty(), "Sweep numerically executes both distance cells")`
- L229: `check(not exported.has("error"), "Sweep exports numerical results and settings")`
- L239: `check(main.sim.config.radius_m == 1000 and main.sim.config.dt_s == 0.1, "UI applies numerical inputs atomically")`
- L242: `check(main.sim.config.speed_m_s == 1200, "SpinBox signal changes applied physics parameter")`
- L247: `check(near(main.inputs.equivalent_b.spin.value, initial_b / 8.0, 0.001, 0.001), "Derived field input stays synchronized when source radius changes")`
- L251: `check(main.custom_editor.text.contains('"x_m":1'), "Other input synchronization preserves uncommitted custom sources")`
- L255: `check(near(main.sim.on.time_s, 0.1), "UI single-step advances exactly one physics tick")`
- L258: `check(not main.sim.config.shield_on and main.sim.off.snapshot() == before.off and main.sim.on.snapshot() == before.on and main.sim.step_index == before.step_index, "Shield display toggle selects branch without modifying existing physics")`
- L264: `check(not old_key and main.view.cache_dirty, "Paused camera change invalidates field cache independently of simulation time")`
- L266: `check(not main.view.cache_dirty and main.sim.snapshot() == before, "Visualization rebuild leaves numerical results unchanged")`
- L271: `check(main.sim.replay_index == 0 and main.sim.running, "UI recording and replay actions connect to live controller")`
- L277: `check(not main.sweep.active and not main.sim.busy, "Rejected sweep releases main simulation compute budget")`

## tests/shield_checkpoint_tests.gd

- L28: `check(interrupted.start(spec).is_empty(), "checkpointed experiment starts")`
- L30: `check(await wait_until_done(interrupted) and interrupted.results.size() == 1, "interrupted run preserves one completed cell")`
- L33: `check(not saved.has("error") and saved.status == "cancelled" and saved.results.size() == 1, "completed cell and cancellation status survive a checkpoint read")`
- L34: `check(Store.read(path, {}).has("error"), "code fingerprint mismatch prevents an unsafe resume")`
- L36: `check(log.contains("heartbeat") and log.contains("cancelled"), "heartbeat and interruption are recorded in the run log")`
- L38: `check(resumed.resume(path).is_empty() and await wait_until_done(resumed) and resumed.results.size() == 2, "a new runner continues only the unfinished cell")`
- L41: `check(full.start(full_spec).is_empty() and await wait_until_done(full) and full.results.size() == 2, "uninterrupted comparison run completes")`
- L42: `check(comparable(resumed.results) == comparable(full.results), "resumed and uninterrupted runs produce identical scientific results")`
- L45: `check(full.elapsed_s() == finished_time, "completed run time excludes later idle time")`
- L50: `check(Store.read(tampered_path, Store.fingerprints()).has("error"), "damaged checkpoint payload is rejected")`

## tests/shield_experiments_tests.gd

- L95: `check(scripted.step(), "scripted controlled trajectories finish")`
- L96: `check(native.step(), "native controlled trajectories finish")`
- L99: `check(a.exposure_tracers == 2 and is_equal_approx(a.exposure_weight, 5.0), "first exposure crossings retain particle weights")`
- L100: `check(a.shell_tracers == 1 and is_equal_approx(a.shell_weight, 2.0) and is_equal_approx(a.ratio, 0.4), "entry ratio is shell weight divided by exposure weight")`
- L101: `check(a.regions.low_day.count == 1 and a.regions.low_day.weight == 2.0, "magnetic latitude and day sector classify the shell crossing")`
- L102: `check(a.events[0].boundary_theta_deg != null and a.events[0].boundary_bn_ratio != null and a.events[0].boundary_vz_fraction == 0.0, "first boundary position and normal field are attached to each entry")`
- L103: `check(b.exposure_tracers == a.exposure_tracers and b.shell_tracers == a.shell_tracers and is_equal_approx(b.ratio, a.ratio) and absf(b.events[0].boundary_bn_ratio - a.events[0].boundary_bn_ratio) < 1e-9, "native and GDScript entry measurements agree")`
- L108: `check(gpu.accelerator.backend_label.contains("CUDA GPU") and g.exposure_tracers == a.exposure_tracers and g.shell_tracers == a.shell_tracers and is_equal_approx(g.ratio, a.ratio) and absf(g.events[0].boundary_bn_ratio - a.events[0].boundary_bn_ratio) < 1e-9, "CUDA and GDScript entry measurements agree")`
- L113: `check(scripted.entry_summary().shell_tracers == 0, "new measurement window clears entry counters")`
- L115: `check(scripted.entry_summary() == a, "snapshot restores entry events and weighted totals")`
- L128: `check(header.has("boundary_theta_deg") and first[0] == "OFF", "entry CSV contains the boundary crossing for each branch")`
- L130: `check(false, "entry CSV is created")`
- L131: `check(saved.get("magnetosphere_entry", {}).get("off", {}).get("shell_tracers", 0) == 1, "JSON export preserves the entry summary")`
- L137: `check(reference_ok and comparison.step() and same_trajectory(reference, comparison), geometry + " curved field trajectory parity: " + backend)`
- L144: `check(Confined.quiet_planet_radius(c) == r0, "planning computes the same planet boundary without fitting the field")`
- L149: `check(nose_ratio >= 1.8 and nose_ratio <= 2.2, "default axis nose field/source ratio is within 1.8..2.2")`
- L152: `check(absf(CurvedFit.clock_factor(c, false)) < 1e-12, "northward IMF has zero dayside clock factor")`
- L155: `check(absf(CurvedFit.clock_factor(c, false) - 1.0) < 1e-12, "southward IMF has unit dayside clock factor")`
- L160: `check(EM.dot(south_field, normal) > EM.dot(north_field, normal), "literature proxy opens a positive southward normal field at the nose")`
- L165: `check(open_ok and actual.step() and same_trajectory(open_reference, actual), "reconnection proxy trajectory parity: " + backend)`
- L168: `check(EntryAssessment.assess(north_sample, south_sample).status == "표본 부족", "49 shell crossings cannot pass the physical comparison")`
- L170: `check(EntryAssessment.assess(north_sample, south_sample).status == "기준 통과", "50 samples, stronger southward entry and at most 10% low-day entry pass the specified criteria")`
- L172: `check(EntryAssessment.assess(north_sample, south_sample).status == "기준 미달", "low-day entry over 10% fails the specified criteria")`
- L174: `check(EntryAssessment.assess(north_sample, south_sample).status == "수치 신뢰 부족", "numerical retirement prevents a physical pass")`
- L179: `check(separated.size() == 2 and Experiment.minimum_moments(separated, 40.0).size() == 2, "aggregation and minimum thresholds keep reconnection settings separate")`
- L183: `check(negative_ci.display_ci_low_pct == negative_ci.ci_low_pct and negative_ci.display_ci_high_pct == negative_ci.ci_high_pct and negative_ci.display_ci_high_pct < 0.0, "negative shielding confidence intervals are shown without clipping")`
- L185: `check(not Experiment.is_preview(reduced_reference) and Experiment.sample_label(reduced_reference).contains("seed 4개") and Experiment.is_preview({"seeds": 4, "target_crossings": 400, "tracers": 300}), "only the explicitly authorized reference-budget reduction uses and labels four seeds")`
- L190: `check(ok and pressure.pressure_probe_crossings == 1 and pressure.pressure_probe_number == 3.0 and absf(pressure.pressure_probe_momentum / expected_momentum - 1.0) < 1e-12, "probe measures weighted number and x momentum on " + backend)`
- L191: `check(pressure.step() and pressure.pressure_probe_crossings == 1, "probe does not recount a particle that remains downstream on " + backend)`
- L195: `check(returned and pressure.step() and pressure.pressure_probe_crossings == 2 and pressure.pressure_probe_number == 6.0, "probe counts repeated forward crossings and ignores the reverse crossing on " + backend)`
- L204: `check(absf(unchanged.effective_pressure_pa / wind.total_pressure_pa - 1.0) < 1e-12, "identical probe fluxes reproduce upstream total pressure")`
- L209: `check(absf(reduced.effective_pressure_pa / expected_pressure - 1.0) < 1e-12, "shadow pressure applies separate measured momentum and number ratios")`
- L217: `check(not feedback.has("error") and feedback.shadow_converged and attempts.size() == 2 and absf(feedback.on_standoff_m / feedback.off_standoff_m - 1.0) < 1e-12, "satellite-off pressure iteration converges with unchanged standoff")`
- L218: `check(feedback.entry_region_reductions.size() == 6 and is_nan(feedback.entry_region_reductions.low_day.eta_pct), "regional entry reductions preserve an undefined zero baseline")`
- L220: `check(absf(entry_change.eta_entry_pct - (-60.0)) < 1e-9 and absf(entry_change.eta_entry_weight_pct - 20.0) < 1e-9 and absf(entry_change.entry_region_reductions.polar_day.eta_pct - (-60.0)) < 1e-9, "entry-ratio reduction uses each branch exposure while raw shell-weight change remains separate")`
- L222: `check(is_nan(undefined_entry.eta_entry_pct), "entry-ratio change is undefined without a valid OFF exposure baseline")`
- L225: `check(Shadow.probe(overlap, feedback.off_standoff_m).get("overlap", false), "satellite within the planetary magnetopause is excluded")`
- L233: `check(not unstable_result.has("error") and not unstable_result.shadow_converged and oscillations.size() == 3, "three changing pressure iterations remain explicitly nonconverged")`
- L235: `check(not Experiment.aggregate([rejected])[0].eligible_minimum, "nonconverged shadow cells cannot enter quantitative minima")`

## tests/shield_fidelity_tests.gd

- L46: `check(nose_ratio >= 1.8 and nose_ratio <= 2.2, "curved field nose/source ratio 1.8..2.2 for the y-axis dipole (actual %.6f)" % nose_ratio)`
- L51: `check(close(f.magnetic(outside, 0, false), f._wind_vacuum(0, outside[0]).b), "outside is IMF only")`
- L52: `check(close(f.wind(0, inside[0], inside[1], false).e, EM.vec()), "inside E is zero")`
- L53: `check(close(f.wind(0, outside[0], outside[1], false).e, f._wind_vacuum(0, outside[0]).e), "outside E remains upstream convection")`
- L54: `check(close(f.magnetic(inside, 0, false), EM.add(f.planet_field(inside), Confined.image_sum(model.planet_sources, inside, EM.vec(), r0))), "inside excludes IMF and includes the image")`
- L57: `check(close(vf.magnetic(inside, 0, false), EM.add(vf.planet_field(inside), vf.wind(0, inside[0]).b)), "vacuum path preserves its original field sum")`
- L60: `check(close(tf.magnetic(inside, 0, false), tf.planet_field(inside)), "before wind arrival the source is not confined")`
- L77: `check(same, geometry + " confined GDScript / " + backend + " parity")`
- L93: `check(median < 0.48072101747551 and p95 < 0.925070669352622, "curved median and p95 normal field decrease from preserved planar comparison")`
- L102: `check(absf(exposure.off_particle_flux_m2_s - expected) <= 1.96 * sigma, "planet ON confined exposure flux matches projected upstream expectation at 95%")`
- L111: `check(entry_assessment.status == "기준 통과", "shell entry comparison satisfies the requested measured criteria")`
- L120: `check(engine.step() and engine.measured_tracers == 1 and engine.measured_number == 1e12, "curved exposure first crossing on " + backend)`
- L121: `check(engine.step() and engine.measured_tracers == 1, "curved exposure never counts the same ion twice on " + backend)`
- L127: `check(attempts == [0.5, 0.25, 0.125] and retry.numerically_reliable and retry.final_dt_s == 0.125 and retry.retirement_ratio == 0.04, "retirement control re-runs exactly twice at half dt and accepts final 4%")`
- L129: `check(not Job.run_reliable({"dt_s": 0.5}, {}, null, bad).numerically_reliable, "persistent retirement above 5% is marked unreliable")`
- L133: `check(is_nan(excluded.min_moment_ci) and excluded.excluded_points == 1, "unreliable cells are excluded from required moment inference")`
- L135: `check(is_nan(Experiment.minimum_moments(Experiment.aggregate([preview_row]), 50)[0].min_moment_ci), "preview results cannot create a quantitative required moment")`
- L137: `check(raw_ci.ci_high_pct > 100 and raw_ci.display_ci_high_pct == raw_ci.ci_high_pct, "display and export retain the same statistical confidence interval")`
- L141: `check(cells.size() == 10 and cells[0].config.tracers == 300 and cells[0].timing.expected_off_crossings >= 399.9, "quantitative defaults are 5 seeds, 400 target crossings, 300 tracers with two model groups")`
- L146: `check(lab.sample_label.text.contains("미리보기 · 정량 사용 불가") and lab.experiment_inputs.seeds.value == 2 and lab.experiment_inputs.target_crossings.value == 60, "quick preview is visibly labelled and selects 2 seeds / 60 crossings")`
- L150: `check(lab.result_sample_label.text.contains("미리보기 · 정량 사용 불가") and not lab.sample_label.text.contains("미리보기"), "published preview label survives changes to the next-run settings")`
- L152: `check(lab.config.planet_field_enabled and lab.config.field_model == "confined" and lab.both_models.disabled, "exposure selection atomically enables Earth field and the compatible confined model")`
- L154: `check(exported_metadata.measurement.kind == "planet_exposure" and not exported_metadata.measurement.has("plane_x_m") and exported_metadata.measurement.normalization.contains("integral"), "exposure export defines the actual curve and area-time normalization")`
- L158: `check(probe.planet_t == 0 and probe.satellite_t == 0 and probe.imf_t > 0, "confined observation outside both sources displays only IMF")`

## tests/shield_graph_export_tests.gd

- L20: `check(png_error.is_empty() and csv_error.is_empty(), "headless graph PNG and CSV are generated")`
- L22: `check(loaded == OK and image.get_width() == 1200 and image.get_height() > 650, "PNG decodes at its intended resolution")`
- L24: `check(file != null and file.get_csv_line().has("series") and file.get_csv_line()[1] == "진공 OFF", "CSV preserves series labels and data")`
- L32: `check(not bundle.has("error") and FileAccess.file_exists(base + "-bundle.json") and FileAccess.file_exists(base + "-bundle-sample.png") and FileAccess.file_exists(base + "-bundle-sample.csv") and FileAccess.file_exists(base + "-bundle.html"), "bundle contains the scientific data, graph PNG/CSV and summary HTML")`
- L33: `check(html.contains("미리보기") and html.contains("수치 신뢰 부족") and not html.contains("<script") and not html.contains("https://"), "offline summary retains reliability warnings without external scripts")`

## tests/shield_lab_tests.gd

- L29: `check(near(Scaling.bubble_radius(c, p), analytic, 1e-6), "numeric dipole bubble matches analytic pressure balance")`
- L32: `check(near(Scaling.bubble_radius(check_c, p), 1e8, 1e-6), "required moment inverts bubble radius")`
- L33: `check(m > 2.5e23 and m < 3.3e23, "100,000 km bubble needs about 3e23 A m2 at 1.34 nPa")`
- L35: `check(earth > 9.8 and earth < 10.8, "compression-corrected Earth standoff is near 10 Rp (got %.2f)" % earth)`
- L37: `check(is_inf(Scaling.required_moment(toroid, 1e7, p)) and is_nan(Scaling.bubble_radius(toroid, p)), "ideal toroid has no external bubble")`
- L38: `check(Scaling.regime(toroid, w, NAN, p, 1e8, NAN).id == "none", "toroid regime is no field")`
- L40: `check(is_nan(Scaling.bubble_radius(weak, p)), "weak source has no bubble")`
- L42: `check(s.regime.id == "transition", "258 km bubble is between ion scales and the tenfold fluid threshold (got %s)" % s.regime.id)`
- L43: `check(s.inside_planet_magnetosphere, "default 6 Rp satellite sits inside the corrected magnetopause")`
- L45: `check(Scaling.summary(big, 2.0 * c.radius_m).regime.id == "fluid", "1e24 A m2 bubble is in the fluid regime")`
- L47: `check(curve.size() == 10 and curve[9].y > curve[0].y, "required moment grows with distance")`
- L55: `check(agg.size() == 2 and near(agg[0].mean_pct, 15.0, 1e-12) and near(agg[0].ci_high_pct - agg[0].mean_pct, 12.706 * sqrt(50.0) / sqrt(2.0), 1e-9), "t-interval over two seeds")`
- L57: `check(mins.size() == 1 and near(mins[0].min_moment_mean, exp(lerpf(log(1.0), log(10.0), 25.0 / 50.0)), 1e-9), "log-interpolated mean crossing")`
- L58: `check(is_nan(mins[0].min_moment_ci), "wide CI is not counted as reaching the target")`
- L60: `check(zero_on[0].ci_low_pct < 100.0, "zero ON events retain counting uncertainty")`
- L62: `check(Experiment.minimum_moments(empty, 50.0)[0].status.contains("N/A"), "undefined baselines are N/A, not a failed target")`
- L66: `check(engine.snapshot().overflow_retired == 9 and engine.telemetry().overflow_retired == 9, "numerical retirement survives saved state and telemetry")`
- L77: `check(Config.validate(cell).is_empty(), "experiment cell config is valid: " + Config.validate(cell))`
- L81: `check(not result.has("error"), "cell runs: " + str(result.get("error", "")))`
- L83: `check(int(result.get("off_crossings", 0)) >= 30, "baseline collects at least half the expected 60 crossings")`
- L84: `check(result.get("eta_particle_pct", 0.0) > 50.0, "strong 12 Rp dipole shields the gate")`
- L85: `check(result.off_crossings == 54 and result.on_crossings == 0 and near(result.off_number, 3.1786321193158561e22, 1e-12), "batch optimization preserves the independently recorded baseline counts and weighted flux")`

## tests/shield_lab_ui_tests.gd

- L15: `check(not lab.config.planet_field_enabled and lab.config.sat_distance_m == 12.0 * lab.config.radius_m, "opens at 12 Rp in satellite-only conditions")`
- L17: `check(lab.config.planet_field_enabled and lab.config.field_model == "confined" and lab.config.reconnection_entry == "literature" and lab.config.shadow_pressure_enabled and lab.config.measurement_kind == "planet_exposure" and lab.level_checks.Storm2015.button_pressed, "experiment 1 preset selects the storm, Earth field, reconnection and pressure feedback")`
- L18: `check(lab.experiment1_panel.visible and not lab.experiment2_panel.visible, "experiment 1 shows its Earth boundary and entry panel")`
- L19: `check(lab.distance_list.text == "15, 30, 100" and int(lab.experiment_inputs.moment_count.value) == 6 and not lab.both_models.button_pressed, "experiment 1 sets its distance and moment axes")`
- L21: `check(not lab.config.planet_field_enabled and lab.config.measurement_kind == "planet_disk" and lab.both_models.button_pressed and lab.distance_list.text == "12, 30, 100", "experiment 2 preset selects an unmagnetized planet, disk metric and both models")`
- L22: `check(lab.experiment2_panel.visible and not lab.experiment1_panel.visible, "experiment 2 shows its surface latitude panel")`
- L24: `check(lab.config.sat_distance_m == 42164000.0 and lab.config.placement == "Fixed axis", "GEO is fixed at the noon distance")`
- L26: `check(lab.config.sat_distance_m == 1.5e9, "L1 preset selects 1.5e9 m")`
- L28: `check(lab.config.sat_distance_m == 12.0 * lab.config.radius_m, "nearby preset returns to 12 Rp")`
- L29: `check(lab.live_detail.text.contains("가상 자기권계면 · 행성장 ON 가정") and lab.live_detail.text.contains("가상 충격파 코"), "live view labels hypothetical planetary boundaries when the intrinsic field is off")`
- L32: `check(first_event != null and first_event.get_text(0) == "OFF" and absf(first_event.get_text(1).to_float() - 25.0) < 1e-9 and absf(first_event.get_text(2).to_float() - 0.125) < 1e-9, "live entry table shows each particle's first boundary angle and normal-field ratio")`
- L35: `check(lab.theory.bubble_m > before, "moment edit changes the theory card")`
- L40: `check(lab.runner.frame.time_s > start, "30 playback frames advance the published simulation time")`
- L43: `check(lab.runner.frame.on == particles, "live satellite edit retains all particle IDs and positions")`
- L46: `check(lab.runner.frame.time_s == time_before, "visual layers and camera leave physics untouched")`
- L51: `check(estimate.wall_s == estimate.serial_s, "one cell is not incorrectly divided across idle workers")`
- L52: `check(lab.start_experiment(spec).is_empty(), "two-cell tiny experiment starts")`
- L56: `check(not lab.experiment.active and lab.experiment.results.size() == 2, "two real experiment cells publish result rows")`
- L57: `for row in lab.experiment.results: check(not row.has("error"), "cell has no execution error")`
- L59: `check(not live.has("error") and FileAccess.file_exists(live.get("csv", "")) and FileAccess.file_exists(live.get("json", "")), "live CSV and JSON are written")`
- L61: `check(exported.get("final_state", {}).get("on", {}).has("overflow_retired"), "live saved state includes numerical retirement counts")`
- L66: `check(files_ok, "experiment writes both metric summaries, selected minimum and JSON")`
- L73: `check(not lab.comparison_curves.is_empty() and lab.comparison_curves[0].name.contains("미리보기"), "saved experiment JSON overlays its labeled preview curve")`
- L74: `check(lab.comparison_omitted == 1 and lab.experiment_chart_warning.text.contains("1점") and lab.comparison_curves[0].points.size() == 1, "comparison hides incomplete or numerically excluded points with a warning")`
- L76: `check(FileAccess.file_exists(checkpoint_path) and lab.resume_experiment(checkpoint_path).is_empty() and lab.experiment.results.size() == 2, "UI resumes a saved checkpoint and restores completed results")`
- L80: `check(FileAccess.file_exists(bundle_base + ".html") and FileAccess.file_exists(bundle_base + "-experiment.png") and FileAccess.file_exists(bundle_base + "-experiment.csv"), "UI exports an offline result bundle with graph images and data")`
- L87: `check(not lab.surface_latitude_chart.series.is_empty() and lab.surface_latitude_chart.series[0].name.contains("미리보기") and lab.surface_latitude_detail.text.contains("정량 사용 불가"), "surface graph labels preview values as non-quantitative")`
- L91: `check(absf(lab.surface_latitude_chart.series[0].points[0].y - surface_row.off_surface_latitudes[0].energy_flux_w_m2) < 1e-12 and lab.surface_latitude_detail.text.contains("11:30 UTC"), "surface latitude averages keep distinct observed timestamps separate")`
- L94: `check(lab.start_experiment(switched).is_empty() and lab.comparison_curves.is_empty() and lab.experiment_chart.series.is_empty(), "starting with a different metric clears mismatched comparison curves and old results")`
- L101: `check(lab.config.sat_moment_am2 == 1e18, "saved settings reload the chosen satellite moment")`
- L103: `check(lab.config.reconnection_entry == "literature" and lab.config.field_model == "confined" and lab.config.planet_field_enabled, "reconnection selection enables the compatible field and planet")`
- L105: `check(lab.config.reconnection_entry == "off" and lab.config.field_model == "vacuum", "switching to vacuum disables the reconnection proxy")`
- L107: `check(lab.config.shadow_pressure_enabled and lab.config.field_model == "confined" and lab.config.planet_field_enabled and lab.config.measurement_kind == "planet_exposure", "shadow pressure selection enables its compatible measurement and field")`
- L109: `check(absf(lab.config.density_1au_m3 * lab.config.ion_mass_kg * lab.config.speed_m_s * lab.config.speed_m_s * 1e9 - 19.35941) < 0.001 and lab.config.get("omni_utc_s", 0) == 1426591800.0, "2015 storm preset uses the observed peak and preserves its timestamp")`
- L111: `check(lab.wind_option.selected == 5 and not lab.config.has("omni_utc_s"), "editing a wind input selects custom rather than the observed peak")`
- L113: `check(lab.wind_option.get_popup().get_item_tooltip(3).contains("배"), "extreme preset explains its pressure ratio to the 2015 peak")`
- L117: `check(not event_spec.has("error") and event_spec.event_times.size() > 1 and event_spec.event_times.has(1426591800.0), "storm time selection defaults to representative observed times plus the peak")`
- L119: `check(lab.experiment_spec().has("error"), "storm time entry rejects times without a quality-observed sample")`
- L123: `check(lab.storm_chart.series.size() == 3 and lab.storm_chart.references[0].value == 6.6 and lab.storm_detail.text.contains("1칸"), "storm chart shows OFF, ON, Shue and GEO and excludes nonconverged cells")`
- L128: `check(lab.config.planet == "Mars" and not lab.config.planet_field_enabled and lab.config.radius_m == 3.3895e6 and absf(lab.config.sat_distance_m / lab.config.radius_m - original_rp) < 1e-9, "Mars selection turns off the planetary field and preserves the Rp distance")`
- L129: `check(lab.regime_detail.text.contains("유도 자기권"), "applicability card warns that induced magnetospheres are omitted")`
- L131: `check(lab.config.planet == "Venus" and lab.config.distance_au == 0.7233, "Venus selection uses its existing distance")`
- L133: `check(lab.config.planet == "Custom" and lab.config.radius_m == 4e6 and absf(lab.config.sat_distance_m / lab.config.radius_m - original_rp) < 1e-9 and lab.inputs.radius_m.editable, "custom radius remains editable and keeps the satellite Rp distance")`
- L135: `check(lab.experiment_spec().metric_key == "eta_surface_energy_pct", "surface energy is selectable as the experiment criterion")`
- L136: `check(lab.config.measurement_halfheight_r == 1.0 and not lab.inputs.measurement_halfheight_r.editable, "disk half-height is visibly fixed to one planetary radius")`
- L139: `check(lab.right_panel.get_global_rect().end.x <= 1101 and lab.view.size.x >= 290, "minimum window retains the viewport and right panel")`

## tests/shield_multistep_tests.gd

- L32: `check(injected[0] and not injected[1].has("error") and not injected[1].get("fallback", false) and same_state(injected[2], injected[3]), "64 steps preserve RNG, particle states and weighted results for ordinary injection")`
- L38: `check(collision[0] and same_state(collision[2], collision[3]) and collision[2].impacts == 1 and collision[2].satellite_impacts == 1 and collision[2].pressure_probe_crossings == 1, "surface, satellite, gate and pressure events match in their original order")`
- L44: `check(entered[0] and same_state(entered[2], entered[3]) and entered[2].entry_summary().shell_tracers == 1, "curved boundary and shell entry events and exposure area match")`
- L48: `check(overflow[0] and same_state(overflow[2], overflow[3]) and overflow[2].satellite_boundary_overflows == 1, "in-boundary retirement and its replay sample match")`
- L57: `check(same and new.backend.contains("multi-step"), "paired experiment cell has identical counts, weighted sums, impact totals and work")`

## tests/shield_omni_tests.gd

- L14: `check(rows.size() == 114, "use only the 114 original quality-flagged OMNI rows")`
- L16: `check(peak.utc_s == 1426591800.0 and absf(Omni.dynamic_pressure(peak) * 1e9 - 19.35941) < 0.001, "pick the observed 2015-03-17 11:30 UTC dynamic-pressure maximum")`
- L18: `check(selection.any(func(row): return row.utc_s == peak.utc_s), "representative steady cases include the peak")`
- L19: `check(selection.all(func(row): return row.valid and row.imf_flag == 1 and row.sw_flag == 1), "representatives contain no invalid or interpolated rows")`
- L21: `check(not selected.has("error") and selected.rows.size() == 2, "explicit observed times resolve to separate steady inputs")`
- L22: `check(Omni.select_times(rows, [int(peak.utc_s) + 1]).has("error"), "unobserved timestamps are rejected, not interpolated")`
- L27: `check(cells.size() == 2 and cells[0].meta.omni_utc_s != cells[1].meta.omni_utc_s and absf(cells[1].meta.shue_rp - 7.33156) < 0.001, "each chosen time produces its own cell and Shue comparison")`
- L30: `check(Experiment.aggregate([first, second]).size() == 2, "different timestamps are never averaged into the same result")`
- L37: `check(same, "local three-component IMF is reconstructed without a coordinate swap")`
- L38: `check(absf(Omni.shue_1998_rp(peak) - 7.33156) < 0.001, "Shue comparison uses GSM north component and measured dynamic pressure")`
- L40: `check(Omni.apply_row(mars, peak).has("error"), "1 AU Earth observation is not silently used at Mars")`

## tests/shield_planet_tests.gd

- L18: `check(is_finite(off_theory.planet_standoff_m) and not off_theory.inside_planet_magnetosphere and off_theory.regime.notes.all(func(note): return not note.contains("직접 노출되지 않습니다")), "hypothetical Earth field does not imply an active magnetosphere when the field is off")`
- L21: `check(mars.radius_m == 3.3895e6 and mars.distance_au == 1.5237 and venus.radius_m == 6.0518e6 and venus.distance_au == 0.7233, "planet choices use existing radii and heliocentric distances")`
- L23: `check(Config.validate(custom).is_empty() and custom.planet == "Custom", "custom planet preserves editable physical values")`
- L26: `check(absf(wind.density / (mars.density_1au_m3 / pow(mars.distance_au, 2.0)) - 1.0) < 1e-12, "planet distance uses the existing solar-wind scaling")`
- L28: `check(surface.samples == 3 and absf(surface.flux_w_m2 - 30.0 / (2.0 * PI * 10.0 * 5.0)) < 1e-12, "surface energy uses total weighted impact energy per arc-length and time")`
- L29: `check(is_nan(Job.surface_flux([], 10.0, 0.0).flux_w_m2), "zero measurement time is undefined")`
- L32: `check(Config.validate(c).is_empty() and c.measurement_x_r == -1.05 and c.measurement_halfheight_r == 1.0, "planet disk uses the exact requested position and half-height")`
- L34: `check(not real.has("error") and real.off_crossings > 0 and real.off_surface_samples > 0, "real paired cell measures both disk and surface impacts")`
- L35: `check(absf(real.eta_disk_particle_pct) < 1e-9 and absf(real.eta_surface_energy_pct) < 1e-9, "zero satellite moment gives identical paired disk and surface metrics")`
- L36: `check(real.off_surface_latitudes.size() == 18 and real.on_surface_latitudes.size() == 18, "surface latitude energy distributions are retained in each cell")`
- L40: `check(IO.save_recording(recording_path, recording).is_empty() and not IO.load_recording(recording_path).has("error"), "disk measurement recordings can be saved and reopened")`
- L45: `check(disk_min == 10.0 and surface_min == 1.0, "minimum moment uses the selected metric and its own event counts")`
- L47: `check(Experiment.aggregate([first, other], "eta_disk_particle_pct").size() == 2, "results from different planets cannot share a statistical group")`

## tests/shield_sampling_tests.gd

- L26: `check(timing.expected_off_crossings >= 400 - 1e-9, model + " wide L1 box retains the 400 target sample")`
- L29: `check(absf(Experiment.timing_for(original, 60).measure_s - 3100.0884) < 1e-4, "original vacuum regression keeps its exact measurement window after removing the sample cap")`
- L51: `check(same, geometry + " satellite-only " + phase + " parity on " + backend)`

## tests/shield_satellite_tests.gd

- L25: `check(collision.step() and collision.satellite_impacts == 1 and collision.impacts == 0 and collision.particles.is_empty(), "satellite segment intersection is a separate absorption on " + backend)`
- L27: `check(collision.satellite_impacts == 1 and collision.telemetry().satellite_impacts == 1, "satellite absorption survives save and restore on " + backend)`
- L29: `check(miss.step() and miss.satellite_impacts == 0 and miss.particles.size() == 1, "trajectory outside the satellite is not absorbed on " + backend)`
- L31: `check(disabled.step() and disabled.satellite_impacts == 0 and disabled.particles.size() == 1, "legacy nonabsorbing behavior is retained on " + backend)`
- L33: `check(not Config.validate(defaults).is_empty(), "normal configuration retains the 8192 substep limit")`
- L35: `check(Config.validate(defaults).is_empty(), "experiment configuration allows 65536 substeps")`
- L37: `check(cell.satellite_absorbing and cell.experiment_mode and cell.max_substeps == 65536, "experiment defaults enable satellite absorption and the higher limit")`
- L38: `check(not Trap.assess(99, 99, 0).accepted and not Trap.assess(100, 99, 0).accepted, "fewer than 100 or incomplete traces cannot justify trapping")`
- L39: `check(Trap.assess(100, 100, 1).accepted and not Trap.assess(100, 100, 2).accepted, "at most one percent may reach the measurement surface")`
- L50: `check(traced.accepted and traced.completed == 100 and traced.reached == 0 and traced.dt_s == trace_config.dt_s / 8.0, "100 in-boundary trajectories are followed to actual domain exit at dt/8")`
- L55: `check(overflow.step() and overflow.overflow_retired == 1 and overflow.satellite_boundary_overflows == 1 and overflow.satellite_overflow_samples.size() == 1, "an actual in-boundary overflow is recorded and remains retired without 100 traces")`
- L57: `check(restored.satellite_boundary_overflows == 1 and restored.satellite_overflow_samples.size() == 1, "overflow samples survive the saved particle state")`

## tests/solar_source_tests.gd

- L44: `check(c.source_mode == "Solar launch" and sim.last_error.is_empty(), "Default starts at Sun and validates")`
- L45: `check(sim.on.particles.is_empty() and sim.off.particles.is_empty(), "No prefilled local tracers before Sun-origin arrival")`
- L46: `check(near(Solar.quiet_arrival(c),372255.42675) and near(Solar.quiet_arrival(c,inlet),371968.73175), "Independent Earth golden flight times use solar surface and actual inlet")`
- L49: `check(near(Solar.quiet_arrival(faster)*2.0,Solar.quiet_arrival(c)), "Doubling terminal speed halves Sun-to-planet transit")`
- L52: `check(near(Solar.flight_distance(far)-Solar.flight_distance(c),149597870700.0), "Adding 1 AU adds exact SI path length")`
- L54: `check(not wind.present and wind.density == 0.0 and wind.dynamic_pressure == 0.0 and wind.b[0] == 0.0, "No upstream plasma or IMF ahead of solar front")`
- L55: `check(is_nan(sim.on.telemetry().particle_flux_m2_s) and sim.on.telemetry().measurement_elapsed_s == 0.0, "No flux denominator before local measurement window")`
- L58: `check(sim.on.time_s == 0.0, "Paused transit leaves source clock unchanged")`
- L61: `check(near(sim.on.time_s,10800.0) and sim.step_index == 0 and sim.analytical_segments == 1, "Independent transit playback advances analytical time, not particle steps")`
- L62: `check(sim.on.snapshot().rng_state == rng_before and sim.on.particles.is_empty() and sim.config.dt_s == 0.5, "Empty transport preserves RNG and numerical timestep")`
- L63: `check(sim.advance_transit(1e9) and near(sim.on.time_s,371968.73175) and not sim.in_transit(), "Analytical transport clamps at exact first local inflow")`
- L64: `check(sim.on.fields.wind(sim.on.time_s,inlet).present and sim.on.particles.is_empty(), "Local source activates at arrival before tracer sampling")`
- L68: `check(steps_ok and not sim.on.particles.is_empty() and sim.on.injected_tracers > 0, "Arrival hands off to actual local particle integration and emission")`
- L69: `check(sim.on.snapshot() == sim.off.snapshot(), "Sun-launched paired control stays identical with zero artificial field")`
- L70: `check(near(sim.on.telemetry().measurement_elapsed_s,40.0) and sim.step_index == 80, "Flux clock excludes four-day flight and counts only local elapsed time")`
- L78: `check(near(Solar.first_arrival(c,inlet),arrival) and arrival < Solar.quiet_arrival(c,inlet), "Faster CME can be the first Sun-origin inflow")`
- L79: `check(not fields.wind(arrival-0.001,inlet).present and fields.wind(arrival+0.001,inlet).storm and not fields.wind(arrival+c.storm_duration_s+0.001,inlet).present, "Sun-launched CME has causal leading edge and finite trailing edge")`
- L80: `check(near(Solar.next_inflow(c,arrival+c.storm_duration_s+1.0,inlet),Solar.quiet_arrival(c,inlet)), "Empty gap after fast CME waits for the quiet front")`
- L84: `check(old.config.source_mode == "Local boundary" and not old.on.particles.is_empty() and not old.in_transit(), "Legacy settings retain populated local-boundary semantics")`
- L89: `check(not Config.validate(c).is_empty(), "Reject local inlet beyond solar surface")`
- L101: `check(error.is_empty() and not data.has("error"), "Solar source recording saves and validates")`
- L106: `check(restored.snapshot() == sim.snapshot() and restored.analytical_segments == 2, "Replay restores exact Sun-flight timestamps and separate segment count")`
- L110: `check(restored.snapshot() == sim.snapshot(), "Continuation after solar-flight recording is deterministic")`
- L113: `check(not IO.validate_snapshot(invalid).is_empty(), "Malformed new segment counter is rejected before replay")`
- L115: `check(not output.has("error"), "Sun-origin run exports CSV and JSON")`
- L120: `check(metadata.solar_source.mode == "Solar launch" and near(metadata.measurement.window_start_s,371968.73175) and columns.has("measurement_elapsed_s") and columns.has("solar_arrival_s"), "Exports distinguish source flight and local measurement time")`
- L125: `check(sweep.error.is_empty() and sweep.results.size() == 1 and near(sweep.results[0].measurement_elapsed_s,1.0) and near(sweep.results[0].measurement_start_s,371968.73175), "Sweep measures its requested local window after Sun-to-inlet travel")`
- L133: `check(main.solar_view == main.view and main.view.visible, "Opening screen shows Sun and planet on one continuous canvas")`
- L137: `check(main.sim.on.time_s == 0.0 and main.sim.in_transit(), "Disabling arrival start reopens at solar-surface release")`
- L139: `check(near(main.sim.on.time_s,3600.0) and main.sim.step_index == 0, "Sun-flight single-step advances one hour without fake particle steps")`
- L143: `check(main.view.visible and main.solar_view == main.view and not main.sim.on.particles.is_empty(), "Applying legacy local mode keeps the continuous canvas with populated local boundary")`
- L149: `check(main.view.visible and not main.sim.in_transit() and main.sim.on.particles.is_empty(), "First arrival keeps the continuous canvas before tracer sampling")`

## tests/unified_color_cache_regressions.gd

- L15: `check(first!=main.research_view.style_key(),"Changing nanotesla bounds invalidates geometry without six-decimal rounding collisions")`
- L18: `check(material.get_shader_parameter("trajectory_pass")==true and material.get_shader_parameter("field_min_t")==2e-9 and material.get_shader_parameter("field_max_t")==8e-8,"Stored particle histories use the common GPU field formula and SI palette bounds")`
- L19: `check(material.get_shader_parameter("planet_moment_b")==main.view.overlay.map_material.get_shader_parameter("planet_moment_b") and material.get_shader_parameter("satellite_position")==main.view.overlay.map_material.get_shader_parameter("satellite_position"),"Trajectory color sampling shares the map's actual field and current satellite position")`

## tests/unified_review_regressions.gd

- L42: `check(Vector2(main.research_view.low,main.research_view.high)==nT_bounds and is_equal_approx(main.research_view.high,5e-8),"MHD worker receives invariant SI bounds when nT changes to microtesla")`
- L46: `check(absf(actual.r-expected.r)<0.005 and absf(actual.g-expected.g)<0.005 and absf(actual.b-expected.b)<0.005,"MHD map color uses SI values with the common palette after a unit switch")`
- L47: `check(not job.result.line_values.velocity.is_empty() and is_equal_approx(job.result.line_values.velocity[0][0],2e-8),"MHD streamline colors carry the same SI magnetic magnitude as the map")`
- L49: `check(main.workspace.body_renderer.planet_name=="Earth" and main.research_view.planet_texture==main.workspace.body_renderer.texture and main.view.planet_renderer.planet_name=="Mars","Earth MHD owns its body renderer independently of an inactive Mars experiment")`
- L51: `check(main.research_view.planet_texture==null,"Unknown imported body is rendered neutrally instead of borrowing another model's planet")`
- L53: `check(main.workspace.plot.y_low<1e-8 and main.workspace.plot.y_high>4e-7,"Plot preserves values beyond the map color range rather than flattening them at its ceiling")`
- L55: `check(counter.sample_calls==0,"All hidden spatial layers request zero field samples")`
- L64: `check(not main.view.overlay.lines.visible and main.view.overlay.pending,"Late GEO field-line geometry is hidden instead of being relabeled with the current time")`
- L66: `check(main.view.overlay.lines.visible and main.view.overlay.generation_time==main.sim.on.time_s,"Paused dynamic field lines publish at the exact same epoch as the map and probe")`
- L72: `check(main.view.trails.has(17) and main.view.trails[17].points.size()==3 and main.view.trails[17].points[1].y>0,"Hidden particle trajectories still record each published position without inventing a reappearance chord")`

## tests/unified_visualization_tests.gd

- L28: `check(Engine.max_fps==15,"Presentation cap is 15 fps, not a changed integration step")`
- L32: `check(not main.view.show_trajectories and main.view.layers["Particles"] and main.sim.snapshot()==state,"Hiding paths preserves the calculator and the exact numerical state")`
- L33: `check(main.workspace.checks.streamlines.disabled and not main.workspace.checks.streamlines.tooltip_text.is_empty(),"Prescribed-field particles cannot claim an unsupported plasma velocity field")`
- L34: `check(main.view.get_parent()==main.workspace.canvas and main.research_view.get_parent()==main.workspace.canvas,"Both display adapters occupy one shared result canvas")`
- L36: `check(is_equal_approx(main.workspace.low.value,0.001) and is_equal_approx(main.workspace.high.value,0.1) and context.palette.ranges.b.high==1e-7,"Changing units preserves the physical color range")`
- L38: `check(dataset.load_data(candidate).is_empty(),"Transient source fixture accepted for new common result contract")`
- L42: `check(partial.size()==2 and partial.ux==full.ux and partial.by==full.by,"Vector-only lookup preserves original interpolation while skipping unused quantities")`
- L44: `check(path.size()>2 and absf(path[-1].x-3100.0)<0.01 and path[-1].y==500.0,"MHD material path follows actual time-varying U and saved-time transitions")`
- L47: `check(steady.pathline(Vector3(100,500,500),0,20,200).is_empty(),"A steady snapshot never invents a material trajectory")`
- L56: `check(shown.time_s==10 and absf(shown.value_si-2e-8)<1e-18,"Readout uses the published field time when playback requests a later frame")`
- L58: `check(rows.size()==3 and rows[1].value_si==shown.value_si and rows[1].time_s==shown.time_s,"Graph and on-canvas probe use the same point, time and sampling method")`
- L59: `check(main.view.field_max_t==5e-8 and is_equal_approx(main.research_view.high,5e-8) and not main.research_view.automatic_range,"Both display adapters receive one SI-backed color range")`
- L63: `check(absf(actual.r-expected.r)<0.005 and absf(actual.g-expected.g)<0.005 and absf(actual.b-expected.b)<0.005,"MHD map and shared physical palette use the same color transform")`
- L65: `check(not main.research_view.show_map and not main.research_view.show_magnetic and not main.research_view.show_velocity and not main.workspace.plot.visible,"Common checkboxes independently control map, field lines, velocity lines and graph")`
- L67: `check(main.research_player.probe==context.probe_m and main.research_player.track.is_empty(),"A canvas-selected physical point is shared with observer tools")`
- L69: `check(context.is_observation() and main.workspace.checks.map.disabled and main.workspace.checks.trajectories.disabled and not main.workspace.checks.graph.disabled,"Observation input keeps source identity and disables unsupported spatial layers")`
- L71: `check(not context.is_research() and context.palette.ranges.b.high==5e-8 and main.sim.snapshot()==state,"Returning to particles preserves its numerical result and the shared color criterion")`
- L79: `check(runner.launched_batches>=10 and runner.launched_batches<=15,"Calculator dispatch is limited to 15 batches per second even with 1000 caller ticks")`
- L82: `check(runner.launched_batches==launches,"Disabled calculation dispatches no new work")`

## tests/worker_lifecycle_tests.gd

- L49: `check(sim.step_index==0 and sim.frames.size()==1 and sim.record_phase==0.0,"Restarting a one-frame recording rejects outstanding previous-generation frames")`
- L62: `check(other.step_index==0 and other.on.time_s==0.0,"A canceled or replaced sweep cell cannot receive another simulation's outstanding state")`
- L74: `check(not sweep.active and sweep.error.is_empty() and sweep.results.size()==2 and absf(sweep.results[0].measurement_elapsed_s-0.2)<1e-12 and absf(sweep.results[1].measurement_elapsed_s-0.2)<1e-12,"Background sweep completes both requested measurement windows without batch overshoot")`
- L90: `check(not app.sim.config.shield_on and app.sim.step_index==0,"Native ON/OFF display change survives publication after a pending-job pause and resume")`
- L109: `check(not tracked.is_empty() and track.points.size()<=192 and track.points.size()==track.times.size() and track.points.back()==latest and track.points[0]!=first,"Bounded trajectory window keeps only consecutive recent computed positions")`

