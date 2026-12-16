extends SceneTree
## Runs every test_* method in res://tests/test_*.gd. Exit 1 on any failure.

class ErrorCounter extends Logger:
	var count := 0
	var last := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s %s (%s:%d)" % [code, rationale, file, line]
	func _log_message(message: String, error: bool) -> void:
		pass

var _ran := false

## Tests run on the first frame, once the root node is inside the tree.
func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run()
	return false

func _run() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	var dir := DirAccess.open("res://tests")
	var files: Array[String] = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL %s: could not load" % f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var inst = script.new()
			if inst.has_method("before_each"):
				inst.before_each()
			var errors_before := errors.count
			inst.call(name)
			if errors.count > errors_before:
				inst.failures.append("runtime error: " + errors.last)
			if inst.failures.is_empty():
				passed += 1
				print("PASS %s::%s" % [f, name])
			else:
				failed += 1
				print("FAIL %s::%s: %s" % [f, name, "; ".join(inst.failures)])
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
