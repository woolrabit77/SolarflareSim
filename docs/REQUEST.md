# Project: Solar Wind–Magnetosphere Simulation in Godot

## 1. ROLE

You are an experienced Godot Engine developer specializing in computational physics, scientific visualization, and interactive 2D simulations.

Your task is to **design, implement, test, and deliver a fully functional Godot 4.x project** that simulates interactions between the solar wind, planetary magnetospheres, and artificial magnetic-field satellites.

Prioritize physical consistency, numerical reliability, interactivity, and maintainable code.

Do not stop at planning or generating code snippets. Build the actual runnable project.

## 2. PROJECT CONTEXT

The simulation will be used by a researcher investigating whether an artificial magnetic-field satellite positioned between the Sun and a planet could reduce solar-wind exposure.

The researcher will independently conduct the experiments, interpret numerical results, and evaluate engineering feasibility.

**Your responsibility is limited to building the simulation software and supplying reliable measurement and data-export capabilities.**

Do not conduct the research, draw feasibility conclusions, or write a scientific research report.

## 3. CORE SIMULATION ARCHITECTURE

Design the project around three independently maintained systems:

1. **Physics Engine:** Calculates electromagnetic fields, solar-wind behavior, charged-particle motion, and interactions with planetary and artificial magnetic fields.
2. **Visualization Engine:** Renders particles, field lines, field-strength maps, shock fronts, planetary environments, and other simulation layers.
3. **Simulation Controller:** Manages parameters, presets, playback, experiments, telemetry, recording, and data export.

Separate physical calculations from visualization. Changes to graphical settings must not alter simulation results.

### 3.1 Physical Models

Implement the most physically consistent model achievable within a practical Godot project.

The initial working model should use:

- A 2.5D coordinate system: two spatial dimensions with three-component velocity and electromagnetic-field vectors.
- Lorentz-force integration for charged particles.
- Planetary and artificial magnetic-field models based on appropriate physical equations.
- Solar-wind density, velocity, temperature, pressure, and interplanetary magnetic-field parameters.
- Magnetic-pressure and solar-wind dynamic-pressure calculations.
- Physically justified approximations for magnetopause and bow-shock locations where appropriate.

Use these governing relationships as applicable:

**Lorentz Force**

\[
\mathbf{F}=q(\mathbf{E}+\mathbf{v}\times\mathbf{B})
\]

**Solar-Wind Dynamic Pressure**

\[
P_{\mathrm{dyn}}=\rho v^2
\]

**Magnetic Pressure**

\[
P_B=\frac{B^2}{2\mu_0}
\]

**Magnetic Dipole Field**

\[
\mathbf{B}(\mathbf r)=\frac{\mu_0}{4\pi r^3}
\left[3(\mathbf m\cdot\hat{\mathbf r})\hat{\mathbf r}-\mathbf m\right]
\]

Use SI units internally.

A fluid or MHD-based solver may be introduced as a separate advanced simulation mode when feasible. Never treat a prescribed-field particle simulation as equivalent to self-consistent MHD.

Clearly distinguish directly computed values, analytical estimates, and illustrative visual effects.

Use numerical integration methods appropriate for the selected model, with configurable time steps and stability safeguards.

## 4. REQUIRED SIMULATION FEATURES

### 4.1 Solar Wind and Solar Activity

Implement a configurable solar-wind system supporting:

- Particle velocity and propagation direction.
- Particle density and temperature.
- Ion and electron properties.
- Interplanetary magnetic-field strength and orientation.
- Solar-wind dynamic pressure.
- Solar-wind intensity presets, including quiet, moderate, severe, and extreme conditions.
- Configurable solar-storm and coronal mass ejection (CME) events.
- Propagating CME fronts and time-dependent solar-wind disturbances.
- Adjustable storm duration, speed, density enhancement, and magnetic-field changes.

Provide both sliders and precise numerical input fields.

Visually represent solar-wind streams, CME propagation, and solar-flare expansion. Keep purely illustrative solar-flare graphics separate from the solar-wind physics calculations.

### 4.2 Planetary Environment

Provide presets for:

- Mercury
- Venus
- Earth
- Mars
- Jupiter
- Saturn
- Uranus
- Neptune

Each preset should load suitable physical parameters, including:

- Planetary radius and mass.
- Default Sun–planet distance.
- Intrinsic magnetic-field properties, when applicable.
- Appropriate magnetosphere assumptions.
- Relevant environmental parameters.

Do not assign Earth-like intrinsic dipole magnetospheres to planets that lack them.

Allow the user to customize planetary radius, magnetic-field properties, and Sun–planet distance.

When distance changes, update solar-wind environmental conditions using a documented distance-dependent model.

Support both physically representative presets and hypothetical parameter configurations.

### 4.3 Artificial Magnetic Shield Satellite

Implement a configurable satellite positioned between the Sun and the target planet.

Required parameters:

- Satellite position and distance from the planet.
- Satellite dimensions.
- Magnetic-field strength and orientation.
- Magnetic dipole moment.
- Magnetic geometry.
- Shield ON/OFF toggle.

Supported field configurations:

1. Dipole
2. Toroidal
3. Multipole
4. Customizable combinations of field sources

Field configurations must follow physically meaningful equations or documented approximations.

Do not arbitrarily assign shielding performance to a field geometry. In particular, account for the predominantly confined field of an ideal toroidal coil.

Include convenient placement presets such as:

- Sun–Earth L1 region
- Geostationary orbital distance
- Custom Sun–planet axis position

Distinguish orbital distance from actual orbital motion and geometry. Do not treat GEO as a permanently Sun-facing location.

Changes to satellite parameters should update the simulation and measurements.

### 4.4 Magnetic Fields and Magnetosphere

Provide interactive visualization of:

- Planetary magnetic-field lines.
- Artificial magnetic-field lines.
- Combined magnetic-field geometry.
- Magnetic-field magnitude using color gradients.
- Solar-wind trajectories and particle deflection.
- Approximate magnetopause and bow-shock boundaries.
- Solar-wind impact and exposure regions.
- Magnetosphere compression during storm events.

Allow independent visibility controls for:

- Magnetic field lines.
- Magnetic-field color map.
- Solar-wind particles and streams.
- Solar-wind impact regions.
- Magnetopause and bow-shock boundaries.
- Planetary and satellite indicators.

Do not fabricate field deformation, reconnection, or bow-shock dynamics that the selected physics model cannot calculate. Use clearly labeled analytical approximations or illustrative layers when necessary.

### 4.5 Electromagnetic Spectrum Visualization

Provide an optional educational visualization layer showing:

- Infrared
- Visible light
- Ultraviolet
- X-rays
- Gamma rays

These layers must be independent from the solar-wind particle simulation.

Do not calculate attenuation of electromagnetic radiation by an ordinary static magnetic shield, since this is not a valid shielding mechanism.

### 4.6 Camera and Coordinate System

Implement:

- Smooth camera panning and zooming.
- Viewport rotation.
- Persistent Cartesian coordinate grid.
- Sun–planet connection axis.
- Screen-coordinate basis indicators.
- World-coordinate and distance readouts.
- Adjustable visualization scale.
- Reset-view and focus-on-object controls.

Ensure that screen scaling does not change physical distances or simulation calculations.

Use appropriate visual scaling when displaying extremely large astronomical distances alongside comparatively small magnetospheres and satellites.

## 5. SIMULATION CONTROL

Provide the following controls:

- Play
- Pause
- Resume
- Reset
- Simulation speed adjustment
- Single-step execution
- Recording
- Replay
- Frame-by-frame inspection

Support 15 FPS inspection or recording output while keeping numerical physics time steps independent of rendering frequency.

Record sufficient simulation states and metadata to reproduce previous runs.

The same initial conditions, parameters, and random seed should produce reproducible results.

## 6. TELEMETRY AND DATA ANALYSIS

Create a real-time telemetry interface.

Where supported by the selected model, display:

- Solar-wind velocity, density, and temperature.
- Solar-wind dynamic pressure (nPa).
- Particle and energy flux at specified measurement boundaries.
- Planetary magnetopause standoff distance.
- Estimated bow-shock position.
- Magnetic-field strength at selected locations.
- Satellite magnetic-field parameters.
- Particle deflection statistics.
- Relative exposure or shielding effectiveness.
- Simulation time and numerical time step.

### 6.1 Shielding Comparison

Implement a controlled comparison between:

- Shield OFF: baseline simulation.
- Shield ON: otherwise identical simulation.

For a specified measurement boundary, calculate the relative particle-flux reduction:

\[
\eta_\Phi=
\left(1-\frac{\Phi_{\mathrm{ON}}}
{\Phi_{\mathrm{OFF}}}\right)\times100\%
\]

Where possible, calculate energy-flux reduction separately.

Clearly define measurement boundaries and calculation methods.

Do not equate local particle-flux reduction with complete planetary protection.

### 6.2 Experiment Tools

Provide:

- Side-by-side or overlay comparison of shield ON/OFF results.
- Time-series graphs of key measurements.
- Automatic parameter sweeps for satellite distance and magnetic-field strength.
- Heatmap visualization of parameter-sweep results.
- Saving and loading of simulation configurations.
- Export of numerical results to CSV.
- Export of experiment settings and metadata to JSON.

Make all output data accessible without modifying source code.

## 7. USER INTERFACE AND VISUAL DESIGN

Build a clean, responsive scientific simulation interface.

Suggested layout:

- **Center:** Main simulation viewport.
- **Left Panel:** Planet, solar wind, satellite, and magnetic-field configuration.
- **Right Panel:** Real-time telemetry, graphs, and experiment comparison.
- **Bottom Bar:** Playback, recording, time controls, and timeline.

Use collapsible sections for advanced settings.

Clearly display physical units beside numerical inputs.

Use consistent color schemes for magnetic fields, solar-wind particles, and storm disturbances.

Prioritize readability and scientific interpretation over decorative effects.

The simulation should remain usable when multiple visualization layers are enabled.

## 8. IMPLEMENTATION STRATEGY

Develop incrementally while keeping the Godot project runnable.

### Phase 1 — Foundation
Create the Godot project structure, coordinate system, camera, basic UI, magnetic-field calculations, and solar-wind particle model.

### Phase 2 — Planet and Satellite
Implement planetary presets, artificial magnetic-field sources, field visualization, and shield ON/OFF functionality.

### Phase 3 — Solar Storms and Interaction
Implement configurable solar-wind disturbances, CME propagation, particle interaction, impact-region visualization, and applicable magnetosphere estimates.

### Phase 4 — Measurements and Experiment Tools
Implement telemetry, recording, replay, comparison tools, parameter sweeps, plots, and data export.

### Phase 5 — Refinement and Testing
Improve performance, numerical stability, usability, visualization, and documentation. Add advanced physics only when its implementation can be tested and justified.

Choose a practical code architecture. GDScript may handle UI and control logic, while computationally intensive systems may use C++ GDExtension or GPU compute when necessary.

Do not introduce unnecessary dependencies or complexity.

## 9. TESTING AND QUALITY REQUIREMENTS

Perform implementation-level verification to ensure that the simulation functions correctly.

At minimum, test:

- Basic electromagnetic equations and units.
- Dipole-field scaling and orientation.
- Numerical particle integration.
- Physical parameter updates.
- Shield ON/OFF behavior.
- Stability under extreme input values.
- Deterministic recording and replay.
- Accuracy and completeness of exported data.
- Correct behavior of the user interface.

Fix errors discovered during development.

Document known numerical and physical limitations.

Do not invent successful test results. If a feature cannot be verified, state its status clearly.

## 10. DELIVERABLES

Provide:

1. A complete, runnable Godot 4.x project.
2. All required source code, scenes, and assets.
3. A short README explaining installation and execution.
4. Instructions for using simulation controls and experiment tools.
5. A concise reference describing implemented physics models, assumptions, units, and measurement definitions.
6. Automated tests or reproducible test scenarios where practical.
7. Functional CSV/JSON export capabilities.

Do not write a scientific feasibility report or draw conclusions about the practical viability of magnetic-shield satellites.

## 11. EXECUTION RULES

- Start implementation immediately after establishing the project structure.
- Make reasonable technical decisions autonomously.
- Do not request confirmation for routine implementation choices.
- Do not replace functional features with static mockups.
- Do not present illustrative effects as numerical physics results.
- Maintain a runnable project throughout development.
- Prioritize correct core simulation behavior over optional visual enhancements.
- When a requested feature exceeds the implemented physical model, provide a clearly labeled approximation or document the limitation rather than inventing behavior.
- Complete and test as much of the specification as possible.

**Final priority: Deliver a usable, interactive, physically defensible Godot simulation that allows the researcher to configure magnetic-shield scenarios, observe solar-wind interactions, collect numerical measurements, and independently analyze the results.**