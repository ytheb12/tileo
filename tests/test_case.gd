extends RefCounted
## Base for test files. Failures are recorded, not thrown.

var failures: Array[String] = []

func assert_eq(a, b, msg := "") -> void:
	if typeof(a) != typeof(b) and not ((a is int or a is float) and (b is int or b is float)):
		failures.append("expected %s (%s) == %s (%s) %s" % [a, type_string(typeof(a)), b, type_string(typeof(b)), msg])
	elif a != b:
		failures.append("expected %s == %s %s" % [a, b, msg])

func assert_true(c, msg := "") -> void:
	if not c:
		failures.append("expected true %s" % msg)

func assert_false(c, msg := "") -> void:
	if c:
		failures.append("expected false %s" % msg)
