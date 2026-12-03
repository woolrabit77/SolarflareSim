extends RefCounted
## Single source of truth for the application's identity and version.
## project.godot (config/version) and export_presets.cfg (file/product version) must
## match VERSION; tools/Check-Version.ps1 verifies this and tools/Build.ps1 stamps BUILD
## into the staged copy used for the release export (the working tree is never modified).
const NAME := "Solar Wind Lab"
const NAME_KO := "자기 방패 위성 실험실"
const VERSION := "1.1.0"
## "dev" in the working tree; the release build replaces it with "<git short hash>-<yyyymmdd>".
const BUILD := "dev"
const WEBSITE := "https://github.com/woolrabit77/SolarflareSim"

## "Solar Wind Lab 1.0.0 (build dev)"
static func describe() -> String:
	return "%s %s (build %s)" % [NAME, VERSION, BUILD]

## Version with the build id, e.g. "1.0.0+dev".
static func full_version() -> String:
	return "%s+%s" % [VERSION, BUILD]
