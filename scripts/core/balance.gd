class_name Balance
extends RefCounted
## Loads every gameplay number from data/balance.json.

const DEFAULT_PATH := "res://data/balance.json"

static func load_default() -> Dictionary:
	return load_from(DEFAULT_PATH)

static func load_from(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Could not parse balance file: %s" % path)
		return {}
	return data
