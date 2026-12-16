extends PanelContainer
## End of run: days survived, best, seed, new run.

signal new_run

var label: Label

func _ready() -> void:
	visible = false
	position = Vector2(390, 380)
	add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PAPER, UiKit.ACCENT, 16, 20))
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
