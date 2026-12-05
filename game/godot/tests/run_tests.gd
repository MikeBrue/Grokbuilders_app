extends SceneTree
## Headless test runner:  godot --headless --path . -s tests/run_tests.gd [-- --filter=<substring>]
## Every script in res://tests/suites/ is a TestCase; every method named test_* is a test.

func _initialize() -> void:
	var filter: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--filter="):
			filter = a.substr(9)
	var files: PackedStringArray = DirAccess.get_files_at("res://tests/suites")
	var names: Array[String] = []
	for f: String in files:
		if f.ends_with(".gd"):
			names.append(f)
	names.sort()
	var passed: int = 0
	var failed: int = 0
	var t0: int = Time.get_ticks_msec()
	for f: String in names:
		var script: GDScript = load("res://tests/suites/" + f)
		if script == null:
			print("FAIL  %s (could not load suite)" % f)
			failed += 1
			continue
		var methods: Array[String] = []
		for m: Dictionary in script.get_script_method_list():
			var n: String = m["name"]
			if n.begins_with("test_") and not methods.has(n):
				methods.append(n)
		for m: String in methods:
			var full: String = "%s::%s" % [f.get_basename(), m]
			if filter != "" and not full.contains(filter):
				continue
			var tc: TestCase = script.new()
			var s: int = Time.get_ticks_msec()
			tc.call(m)
			var ms: int = Time.get_ticks_msec() - s
			if tc.failures.is_empty():
				passed += 1
				print("ok    %s (%d ms)" % [full, ms])
			else:
				failed += 1
				print("FAIL  %s" % full)
				for x: String in tc.failures.slice(0, 12):
					print("        - " + x)
				if tc.failures.size() > 12:
					print("        ... %d more" % (tc.failures.size() - 12))
			for nn: String in tc.notes:
				print("        note: " + nn)
	print("\n%d passed, %d failed (%.1fs)" % [passed, failed, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failed > 0 else 0)
