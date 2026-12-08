class_name Widgets
extends RefCounted
## Factory helpers for the hand-built control UI: labelled slider rows with live
## values, segmented selectors, and panel cards. Keeps the panels declarative.

## ScrollContainer with an explicit touch-drag handler. On native Android/iOS
## the engine scrolls on touch drags out of the box, but in HTML5 exports that
## path is unreliable, so we track the drag ourselves (deltas only). Real touch
## events arrive as InputEventScreenTouch/ScreenDrag; mouse users keep the
## wheel and the scrollbar.
class TouchScroll extends ScrollContainer:
	var _dragging := false

	func _init() -> void:
		pass


	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			_dragging = event.pressed
		elif event is InputEventScreenDrag and _dragging:
			var vbar := get_v_scroll_bar()
			var limit := int(maxf(0.0, vbar.max_value - vbar.page))
			scroll_vertical = clampi(scroll_vertical - int(event.relative.y), 0, limit)
			accept_event()

## A slider row: title on the left, live value on the right, slider below.
class SliderRow extends VBoxContainer:
	var slider: HSlider
	var value_label: Label
	var formatter: Callable


## A horizontal radio-style button group.
class Segmented extends HBoxContainer:
	var buttons: Array[Button] = []
	var values: Array = []
	var on_select: Callable
	var selected_index: int = 0

	func _init() -> void:
		add_theme_constant_override("separation", 4)

	func add_option(text: String, value: Variant) -> void:
		var button := Button.new()
		button.text = text
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 18)
		button.custom_minimum_size = Vector2(0, 46)
		var index := buttons.size()
		button.pressed.connect(func() -> void: _choose(index))
		add_child(button)
		buttons.append(button)
		values.append(value)

	func _choose(index: int) -> void:
		set_selected(index)
		if on_select.is_valid():
			on_select.call(values[index])

	func set_selected(index: int) -> void:
		if buttons.is_empty():
			return
		selected_index = clampi(index, 0, buttons.size() - 1)
		for i in buttons.size():
			buttons[i].set_pressed_no_signal(i == selected_index)


## A bordered card. Add controls to its `body`.
class Card extends PanelContainer:
	var body: VBoxContainer

	func _init(title: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		var sb := StyleBoxFlat.new()
		sb.bg_color = ClinicalTheme.PANEL_BG
		sb.border_color = ClinicalTheme.BORDER
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 16.0
		sb.content_margin_right = 16.0
		sb.content_margin_top = 12.0
		sb.content_margin_bottom = 14.0
		add_theme_stylebox_override("panel", sb)
		body = VBoxContainer.new()
		body.add_theme_constant_override("separation", 8)
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		if not title.is_empty():
			body.add_child(Widgets.heading(title))
		add_child(body)


static func label(text: String, size: int = 20, color: Color = ClinicalTheme.TEXT_DIM) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node


static func heading(text: String) -> Label:
	return label(text.to_upper(), 16, ClinicalTheme.TEXT_FAINT)


static func spacer(height: float = 6.0) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(0, height)
	return node


## A labelled slider with a live monospaced value read-out.
static func slider_row(
	title: String,
	min_value: float,
	max_value: float,
	step: float,
	value: float,
	formatter: Callable
) -> SliderRow:
	var row := SliderRow.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	var title_label := label(title, 19, ClinicalTheme.TEXT_DIM)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.value_label = label(formatter.call(value), 19, ClinicalTheme.TEXT)
	row.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.value_label.add_theme_font_override("font", ClinicalTheme.FONT_MONO)
	top.add_child(title_label)
	top.add_child(row.value_label)
	row.add_child(top)
	row.slider = HSlider.new()
	row.slider.min_value = min_value
	row.slider.max_value = max_value
	row.slider.step = step
	row.slider.value = value
	row.slider.custom_minimum_size = Vector2(0, 36)
	row.slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.slider.focus_mode = Control.FOCUS_NONE
	row.formatter = formatter
	row.add_child(row.slider)
	row.slider.value_changed.connect(func(v: float) -> void:
		row.value_label.text = formatter.call(v))
	return row


static func card(title: String) -> Card:
	return Card.new(title)


## A vertical scroll container with dark, tight scrollbars.
static func scroll_area() -> ScrollContainer:
	var scroll := TouchScroll.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return scroll


# ---------------------------------------------------------------------------
# Value formatters (used as slider callables)
# ---------------------------------------------------------------------------

static func fmt_bpm(v: float) -> String:
	return "%d bpm" % roundi(v)


static func fmt_ms(v: float) -> String:
	return "%d ms" % roundi(v)


static func fmt_deg(v: float) -> String:
	return "%d°" % roundi(v)


static func fmt_percent(v: float) -> String:
	return "%d %%" % roundi(v * 100.0)


static func fmt_mm(v: float) -> String:
	return "%.1f mm" % v


static func fmt_mm_signed(v: float) -> String:
	return "%+.2f mm" % v
