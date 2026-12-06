class_name BuildInfo
extends RefCounted
## The build string of the main menu's corner (menus.md §1): v<application/config/version>, then the export stamp
## (game/build.txt, written by tools/stamp_build.sh before an export), else "dev" when the developer tools are on,
## else the version alone. And whether the developer tools are on (menus.md §1: the look panel, the frame-time
## overlay, the Capture preset row): in a debug build or with --dev on the command line.

const STAMP := "res://build.txt"

## tests: force the developer tools on (true) or off (false); null follows the build and the command line
static var dev_override: Variant = null


static func dev_tools() -> bool:
	if dev_override != null:
		return bool(dev_override)
	return OS.is_debug_build() or OS.get_cmdline_args().has("--dev") or OS.get_cmdline_user_args().has("--dev")


static func text() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	var stamp := ""
	if FileAccess.file_exists(STAMP):
		stamp = FileAccess.get_file_as_string(STAMP).strip_edges()
	if stamp == "" and dev_tools():
		stamp = "dev"
	if v == "":
		return stamp
	return ("v%s  %s" % [v, stamp]) if stamp != "" else "v%s" % v
