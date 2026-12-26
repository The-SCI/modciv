extends SceneTree
## Headless Automated Test Orchestrator for Modciv 4X Engine, Mods, UI & Visual Systems.
## Runs all modular suites under res://tests/suites/ by default, or a single suite via:
##   godot4 --headless --path /home/antigravity/modciv --script res://tests/run_tests.gd -- --suite=v04_beta
## Available suite keys: core_4x, ui_and_hud, v03_waves, v03_depth, v04_beta

var _passed: int = 0
var _failed: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Modciv Automated Headless Test Suite ===")
	var requested_suite: String = _parse_suite_arg()
	var suites: Array[Dictionary] = [
		{"key": "core_4x", "label": "Core 4X Engine & Modding", "obj": TestSuiteCore4X.new(self, root)},
		{"key": "ui_and_hud", "label": "UI, HUD, Map Art & Sync Guards", "obj": TestSuiteUiAndHud.new(self, root)},
		{"key": "v03_waves", "label": "v0.2.14–v0.3.3 Waves", "obj": TestSuiteV03Waves.new(self, root)},
		{"key": "v03_depth", "label": "v0.3.4–v0.3.9 Depth & Aesthetics", "obj": TestSuiteV03Depth.new(self, root)},
		{"key": "v04_beta", "label": "v0.4.0-beta Polish, Hotkeys, AI & Refactoring", "obj": TestSuiteV04Beta.new(self, root)},
		{"key": "v041_features", "label": "v0.4.1-beta Depth, Chronicle, Scenarios & Civ Studio", "obj": TestSuiteV041Features.new(self, root)},
	]

	var ran_any: bool = false
	for entry: Dictionary in suites:
		var skey: String = str(entry["key"])
		if not requested_suite.is_empty() and requested_suite != skey:
			continue
		ran_any = true
		var s_obj: TestSuiteBase = entry["obj"] as TestSuiteBase
		s_obj.run_all()

	if not ran_any:
		printerr("[FAIL] Unknown --suite='%s' (expected: core_4x, ui_and_hud, v03_waves, v03_depth, v04_beta, v041_features)" % requested_suite)
		_failed += 1

	print("--------------------------------------------")
	print("RESULTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


func _parse_suite_arg() -> String:
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(OS.get_cmdline_user_args())
	for a: String in all_args:
		if a.begins_with("--suite="):
			return a.substr("--suite=".length()).strip_edges()
	return ""


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] " + label)
	else:
		_failed += 1
		printerr("[FAIL] " + label)
