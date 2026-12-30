extends ColorRect
## Shared modal. The draft stays outside GameState until the player saves it.

signal closed(value: String)

const Flat := preload("res://scripts/flat_ui.gd")
const Names := preload("res://scripts/display_name.gd")

var _original: String
var _commit: Callable
var _field: Panel
var _entry: LineEdit
var _clear: Button
var _hint: Label
var _counter: Label
var _save: Button
var _web
var _web_callback

func open(hud, role: String, current: String, portrait: Texture2D, commit: Callable) -> void:
	name = "NameDialog"
	_original = current
	_commit = commit
	size = Vector2(720, 1280)
	color = Color("28211c73")
	z_index = 130
	# Keep the actions above the mobile keyboard.
	var y := 112 if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") else 397
	var card: Panel = hud.plate(self, Rect2(52, y, 616, 486), Flat.PAPER, 50)
	card.mouse_filter = MOUSE_FILTER_STOP
	hud.plate(card, Rect2(40, 42, 92, 92), "ffdf83", 46)
	hud.image(card, portrait, Rect2(40, 42, 92, 92))
	var title := "修改%s名字" % role
	var heading: Label = hud.text(card, title, Rect2(154, 39, 350, 53), 37)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var old: Label = hud.text(card, "当前名字：" + current, Rect2(154, 92, 362, 40), 24, "796953")
	old.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	old.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var close: Button = hud.button(card, "CloseName", Rect2(500, 18, 88, 88), cancel)
	hud.plate(close, Rect2(10, 10, 68, 68), "f2eadd", 34)
	hud.image(close, Flat.icon("close"), Rect2(20, 20, 48, 48))

	_field = hud.plate(card, Rect2(40, 166, 536, 106), "ffffff", 30)
	_clear = hud.button(_field, "ClearName", Rect2(454, 10, 80, 86), _clear_text)
	hud.plate(_clear, Rect2(20, 23, 40, 40), "e8e5dd", 20)
	hud.image(_clear, Flat.icon("close"), Rect2(26, 29, 28, 28))
	_hint = hud.text(card, "", Rect2(44, 274, 380, 70), 23, Flat.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_counter = hud.text(card, "", Rect2(428, 274, 144, 70), 24, Flat.MUTED)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var back: Button = hud.button(card, "CancelName", Rect2(40, 360, 220, 88), cancel)
	back.text = "取消"
	Flat.skin(back, Flat.SOFT, 30, 44)
	_save = hud.button(card, "SaveName", Rect2(280, 360, 296, 88), _submit)
	_save.text = "保存"
	Flat.skin(_save, Flat.YELLOW, 30, 44)

	var area := Rect2(24, 8, 430, 90)
	if OS.has_feature("web"):
		_web = JavaScriptBridge.get_interface("catNameInput")
	if _web != null:
		# The Web preset has no virtual keyboard. Let the browser handle IME,
		# selection and the keyboard in the same rectangle as the native field.
		_web_callback = JavaScriptBridge.create_callback(_on_web_input)
		var pos := _field.global_position + area.position
		_web.open(title, current, pos.x, pos.y, area.size.x, area.size.y, _web_callback)
	else:
		_entry = LineEdit.new()
		_entry.name = "NameInput"
		_entry.text = current
		_entry.placeholder_text = "请输入新名字"
		_entry.add_theme_font_override("font", Flat.font())
		_entry.add_theme_font_size_override("font_size", 38)
		_entry.add_theme_color_override("font_color", Color(Flat.INK))
		_entry.add_theme_color_override("font_placeholder_color", Color("998f80"))
		_entry.add_theme_color_override("caret_color", Color("347666"))
		_entry.add_theme_color_override("selection_color", Color("b9e7d3"))
		_entry.add_theme_color_override("font_selected_color", Color(Flat.INK))
		for state in ["normal", "focus"]:
			_entry.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		hud.place(_field, _entry, area)
		_entry.mouse_filter = MOUSE_FILTER_STOP
		_entry.text_changed.connect(_validate)
		_entry.text_submitted.connect(func(_value: String): _submit())
		_entry.grab_focus()
		_entry.edit()
		_entry.select_all()
	_validate(current)

func _on_web_input(args: Array) -> void:
	match args[0]:
		"cancel": cancel()
		"save": _submit()
		"input": _validate(args[1], args[2])

func _validate(text: String, composing := false) -> void:
	var value := Names.clean(text)
	var problem := "" if composing else Names.error(value)
	_save.disabled = composing or not problem.is_empty() or value == _original
	_clear.visible = not text.is_empty()
	_hint.text = "最多 %d 个字" % Names.LIMIT if problem.is_empty() else problem
	_counter.text = "%d / %d" % [value.length(), Names.LIMIT]
	_field.add_theme_stylebox_override("panel", Flat.box("ffffff", 30, "409577" if problem.is_empty() else "db785e", 4))
	for label in [_hint, _counter]:
		label.add_theme_color_override("font_color", Color(Flat.MUTED if problem.is_empty() else Flat.PRICE_LOW))

func _clear_text() -> void:
	if _web != null:
		_web.clear()
	else:
		_entry.clear()
		_entry.grab_focus()
		_entry.edit()
	_validate("")

func _submit() -> void:
	if not visible or (_web != null and _web.composing) or (_entry and _entry.has_ime_text()):
		return
	var text: String = _web.value if _web != null else _entry.text
	_validate(text)
	if _save.disabled:
		return
	var value := Names.clean(text)
	if _commit.call(value):
		_finish(value)
	else:
		_hint.text = "未能保存，请重试"
		_hint.add_theme_color_override("font_color", Color(Flat.PRICE_LOW))

func cancel() -> void:
	_finish("")

func _finish(value: String) -> void:
	if not visible:
		return
	hide()
	_close_input()
	closed.emit(value)
	queue_free()

func _close_input() -> void:
	if _web != null:
		_web.close()
		_web = null

func _exit_tree() -> void:
	_close_input()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		cancel()
