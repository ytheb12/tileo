extends PanelContainer
## End of run: days survived, best, seed, new run.

signal new_run

var label: Label

func _ready() -> void:
	visible = false
	position = Vector2(390, 380)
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
	box.add_child(label)
	var b := Button.new()
	b.text = "New run"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(new_run_pressed)
	box.add_child(b)

func show_summary(days: int, best: int, seed: int) -> void:
	label.text = "Your settlement has fallen.\nDays survived: %d\nBest: %d\nMap seed: %d" % [days, best, seed]
	visible = true

func new_run_pressed() -> void:
	visible = false
	new_run.emit()
