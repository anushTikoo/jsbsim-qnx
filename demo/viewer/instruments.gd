extends CanvasLayer

const INK := Color("#edf4fa")
const MUTED := Color("#b9cadd")
const LIVE := Color("#9ce0d3")
const WAITING := Color("#f3ce92")

var _status: Label
var _camera: Label
var _mode: Label
var _keys: Label
var _pilot: Label
var _axes: Label
var _pilot_panel: PanelContainer
var _readings: HBoxContainer
var _bottom: VBoxContainer
var _help: CenterContainer
var _values: Array[Label] = []


func _ready() -> void:
	var layout := Control.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top := HBoxContainer.new()
	layout.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 19
	top.offset_right = -19
	top.offset_top = 15
	top.add_theme_constant_override("separation", 12)

	var identity := VBoxContainer.new()
	identity.add_theme_constant_override("separation", 1)
	var title := _label("C172 Skyhawk", 25, INK)
	identity.add_child(title)
	_mode = _label("Scripted flight   /   QNX", 16, MUTED)
	identity.add_child(_mode)
	top.add_child(_panel(identity, 16, 8))

	var pilot_slot := CenterContainer.new()
	pilot_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(pilot_slot)
	var commands := VBoxContainer.new()
	commands.add_theme_constant_override("separation", 1)
	_pilot = _label("", 18, INK)
	_axes = _label("", 15, MUTED)
	_pilot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_axes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	commands.add_child(_pilot)
	commands.add_child(_axes)
	_pilot_panel = _panel(commands, 14, 5)
	_pilot_panel.hide()
	pilot_slot.add_child(_pilot_panel)

	var source := VBoxContainer.new()
	source.alignment = BoxContainer.ALIGNMENT_CENTER
	_status = _label("Waiting for JSBSim", 18, WAITING)
	source.add_child(_status)
	_camera = _label("Chase view", 16, MUTED)
	source.add_child(_camera)
	top.add_child(_panel(source, 16, 8))

	_bottom = VBoxContainer.new()
	layout.add_child(_bottom)
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.offset_left = 19
	_bottom.offset_right = -19
	_bottom.offset_bottom = -20
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.add_theme_constant_override("separation", 8)
	_readings = HBoxContainer.new()
	_readings.add_theme_constant_override("separation", 10)
	_bottom.add_child(_readings)
	for caption in [["Airspeed", "kt"], ["Altitude", "ft MSL"], ["Height", "ft AGL"],
			["Heading", "°T"], ["Pitch", "°"], ["Bank", "°"]]:
		var gauge := VBoxContainer.new()
		gauge.add_theme_constant_override("separation", 0)
		gauge.add_child(_label(caption[0], 17, MUTED))
		var reading := HBoxContainer.new()
		reading.add_theme_constant_override("separation", 6)
		var value := _label("—", 32, INK)
		_values.append(value)
		reading.add_child(value)
		var unit := _label(caption[1], 14, LIVE)
		unit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		reading.add_child(unit)
		gauge.add_child(reading)
		var panel := _panel(gauge, 12, 7)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_readings.add_child(panel)
	_keys = _label("V  View       Esc  Exit", 16, INK)
	var strip := _panel(_keys, 12, 4)
	strip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bottom.add_child(strip)
	_make_help(layout)


func manual() -> void:
	_mode.text = "Manual flight   /   QNX"
	_keys.text = "W/S  Throttle     Arrows  Pitch & bank     A/D  Rudder     B  Park     V  View     H  Help"
	_pilot_panel.show()


func pilot(throttle: float, elevator: float, aileron: float, rudder: float, brakes: bool) -> void:
	_pilot.text = "Throttle %d%%     ·     Brakes %s" % [roundi(throttle * 100), "ON" if brakes else "OFF"]
	_axes.text = "Pilot commands    Pitch %+d%%    Roll %+d%%    Rudder %+d%%" % [
		roundi(-elevator * 100), roundi(aileron * 100), roundi(rudder * 100)]


func toggle_help() -> void:
	_help.visible = not _help.visible


func _make_help(layout: Control) -> void:
	_help = CenterContainer.new()
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(_help)
	_help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	content.add_child(_label("Flight controls", 29, INK))
	var keys := GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", 33)
	keys.add_theme_constant_override("v_separation", 8)
	for row in [
		["W / S", "Increase or decrease throttle"],
		["Down / Up", "Raise or lower the nose"],
		["Left / Right", "Bank left or right"],
		["A / D", "Rudder in flight, nosewheel steering on the ground"],
		["B / Space", "Toggle parking brake / hold wheel brakes"],
		["V", "Cycle cockpit, chase and runway cameras"],
		["Mouse", "Drag to orbit and scroll to zoom in chase view"],
		["F", "Switch between 720p and automatic 3D resolution"],
		["R / Esc", "Reset the flight / exit"],
	]:
		keys.add_child(_label(row[0], 19, LIVE))
		keys.add_child(_label(row[1], 19, INK))
	content.add_child(keys)
	content.add_child(_label("H   Close controls", 17, MUTED))
	_help.add_child(_panel(content, 27, 21))
	_help.hide()


func clear_flight() -> void:
	for value in _values:
		value.text = "—"


func impact(reason: String) -> void:
	_help.hide()
	status(reason)
	_camera.text = "Returning to the runway…"


func status(message: String, live := false) -> void:
	if _status.text == message:
		return
	_status.text = message
	_status.add_theme_color_override("font_color", LIVE if live else WAITING)


func camera(label: String, cockpit: bool) -> void:
	_camera.text = label
	_readings.visible = not cockpit
	_bottom.offset_bottom = -5 if cockpit else -16


func flight(speed: float, altitude: float, height: float, heading: float,
		pitch: float, roll: float) -> void:
	_values[0].text = "%05.1f" % speed
	_values[1].text = "%d" % roundi(altitude)
	_values[2].text = "%.1f" % height
	_values[3].text = "%03d" % (roundi(heading) % 360)
	_values[4].text = "%+.1f" % pitch
	_values[5].text = "%+.1f" % roll


func _panel(content: Control, horizontal: int, vertical: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101b28f5")
	style.border_color = Color("#42566b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(content)
	return panel


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
