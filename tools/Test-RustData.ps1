param([switch]$Format, [switch]$Inventory, [switch]$RefreshLock,[switch]$Release,[switch]$ResolveDependencies,
      [ValidateSet('field_oracle','injection_oracle','particle_oracle','paired_restart','shield_cell','experiment_summary','experiment_resume')][string]$CoreTest)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$toolchain = Join-Path $repo '.runtime/rust-stage2/rustup/toolchains/stable-x86_64-pc-windows-gnu'
if (Test-Path $toolchain) {
    # This compiler's Windows GNU linker needs ASCII library/output paths.
    $portable = Join-Path $env:TEMP 'solar-wind-rust-stage2/toolchain'
    if (!(Test-Path (Join-Path $portable 'bin/rustc.exe'))) {
        New-Item -Force -ItemType Directory $portable | Out-Null
        Copy-Item -Recurse -Path (Join-Path $toolchain '*') -Destination $portable
    }
    $env:CARGO_HOME = Join-Path $repo '.runtime/rust-stage2/cargo'
    $env:RUSTUP_HOME = Join-Path $repo '.runtime/rust-stage2/rustup'
    foreach ($name in @('rustfmt.exe', 'cargo-fmt.exe')) {
        if (Test-Path (Join-Path $toolchain "bin/$name")) {
            Copy-Item -Force (Join-Path $toolchain "bin/$name") (Join-Path $portable "bin/$name")
        }
    }
    $env:CARGO_TARGET_DIR = Join-Path $env:TEMP 'solar-wind-rust-stage2/target'
    $env:RUSTFLAGS = '-C link-self-contained=yes'
    $env:PATH = (Join-Path $portable 'bin') + ';' + (Join-Path $portable 'lib/rustlib/x86_64-pc-windows-gnu/bin/self-contained') + ';' + $env:PATH
}
Push-Location (Join-Path $repo 'rust')
try {
    if ($ResolveDependencies) {
        & cargo generate-lockfile
    } elseif ($RefreshLock) {
        & cargo generate-lockfile --offline
    } elseif ($Inventory) {
        & rustc --version
        & cargo tree --locked -p sim-core
    } elseif ($Release) {
        & cargo test --release --locked --workspace
    } elseif ($CoreTest) {
        $testPackage = if ($CoreTest -eq 'experiment_resume') { 'sim-io' } else { 'sim-core' }
        & cargo test --locked -p $testPackage --test $CoreTest -- --nocapture
    } elseif ($Format) {
        & cargo fmt --all
    } else {
        & cargo test --locked --workspace
    }
    if ($LASTEXITCODE -ne 0) { throw "Rust command failed with exit code $LASTEXITCODE" }
} finally { Pop-Location }
