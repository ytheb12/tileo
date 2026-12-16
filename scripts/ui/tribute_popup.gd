extends PanelContainer
## Shows what the tribute demanded and what happened.

signal continued

var label: Label
var button: Button

func _ready() -> void:
	visible = false
	position = Vector2(390, 150)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("2b2f38")
	style.border_color = Color("ffd34d")
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(500, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 20)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(label)
	button = Button.new()
	button.text = "Continue"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(continue_pressed)
	box.add_child(button)

func show_result(result: Dictionary, balance: Dictionary) -> void:
	var parts: Array[String] = []
	for r in result.demand:
		parts.append("%d %s" % [int(result.demand[r]), r])
	var text := "The kingdom demands tribute:\n%s\n\n" % ", ".join(parts)
	match result.outcome:
		"paid":
			text += "Paid in full. Three settlers arrive, and the oldest curse lifts."
		"cursed":
			var name: String = balance.curses[result.curse.id].name
			if result.curse.id == "barren":
				name += " (%s)" % balance.biomes[result.curse.biome].name
			text += "You could not pay. You are cursed with %s." % name
		"dead":
			text += "You could not pay, and the kingdom's patience is spent."
	label.text = text
	button.visible = result.outcome != "dead"
	visible = true

func continue_pressed() -> void:
	visible = false
	continued.emit()
