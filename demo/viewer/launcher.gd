extends Control

const XmlPicker = preload("res://xml-picker.gd")
const CONSOLE_PREVIEW_BYTES := 8192
const BACKGROUND := Color("#0b1018")
const PANEL := Color("#141e2a")
const INSET := Color("#101924")
const BORDER := Color("#2f4155")
const TEXT := Color("#edf4fc")
const MUTED := Color("#aebed1")
const ACCENT := Color("#77d8ff")
const SUCCESS := Color("#82deae")
const FAILURE := Color("#ffab9f")
const INCOMPLETE := Color("#f7cb80")

var _bundle := ""
var _pid := -1
var _scenario_run := false
var _custom_run := false
var _results := ""
var _since_refresh := 0.0
var _scenarios: OptionButton
var _scenario_detail: Label
var _requirements_label: Label
var _clear_requirements_button: Button
var _import_notice: PanelContainer
var _import_title: Label
var _import_detail: Label
var _outcome: PanelContainer
var _outcome_title: Label
var _outcome_detail: Label
var _outcome_tween: Tween
var _path: Label
var _tabs: TabBar
var _preview: TextEdit
var _layout: VBoxContainer
var _file_picker: XmlPicker
var _picker_opener: Control
var _picking_requirements := false
var _actions: Array[Button] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--bundle":
		push_error("Open the launcher with run.sh.")
		get_tree().quit(1)
		return
	_bundle = args[1]
	_apply_theme()

	var bg := ColorRect.new()
	bg.color = BACKGROUND
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	var layout := VBoxContainer.new()
	_layout = layout
	layout.add_theme_constant_override("separation", 18)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := _label("JSBSim on QNX", 32, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var subtitle := _label("Flight dynamics workspace", 14, MUTED)
	subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(subtitle)
	layout.add_child(HSeparator.new())

	var workspace := HBoxContainer.new()
	workspace.add_theme_constant_override("separation", 18)
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(workspace)

	var sidebar := ScrollContainer.new()
	sidebar.custom_minimum_size.x = 352
	sidebar.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.add_child(sidebar)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 16)
	sidebar.add_child(controls)
	var scenario := _add_panel(controls)
	scenario.add_child(_label("Scenario runner", 21, TEXT))
	_scenarios = OptionButton.new()
	_scenarios.custom_minimum_size.y = 36
	_scenarios.fit_to_longest_item = false
	_scenarios.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	scenario.add_child(_scenarios)
	_scenario_detail = _body("")
	scenario.add_child(_scenario_detail)
	_add_scenario("Runway 20 takeoff and landing", "flight/scripts/runway.xml",
		"Watch the C172 take off, land, and roll to a stop in 55 simulated seconds.")
	_add_scenario("Climb check · baseline", "flight/scripts/climb-baseline.xml",
		"Keep baseline throttle and check that the aircraft is still climbing at 16 s.", true)
	_add_scenario("Climb check · reduced throttle", "flight/scripts/climb.xml",
		"Reduce throttle at 8 s and check that the aircraft is still climbing at 16 s.", true)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	scenario.add_child(actions)
	var live := _add_action(actions, "Run live", _run_scenario.bind(false))
	var primary_colors := {"normal": ACCENT, "hover": Color("#a3e7ff"), "pressed": Color("#60c6f0")}
	for state in primary_colors:
		var fill: Color = primary_colors[state]
		live.add_theme_stylebox_override(state, _surface(fill, fill, 10, 5))
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		live.add_theme_color_override(color, BACKGROUND)
	_add_action(actions, "Run for logs", _run_scenario.bind(true))
	_add_action(scenario, "Import XML…", _pick_xml.bind(false))
	var requirements := HBoxContainer.new()
	requirements.add_theme_constant_override("separation", 8)
	scenario.add_child(requirements)
	_add_action(requirements, "Requirements XML…", _pick_xml.bind(true))
	_clear_requirements_button = _add_action(requirements, "Clear", _clear_requirements)
	_clear_requirements_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_requirements_label = _body("")
	scenario.add_child(_requirements_label)

	_import_notice = PanelContainer.new()
	scenario.add_child(_import_notice)
	var notice := VBoxContainer.new()
	notice.add_theme_constant_override("separation", 4)
	_import_notice.add_child(notice)
	_import_title = _label("", 15, TEXT)
	_import_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_child(_import_title)
	_import_detail = _body("")
	notice.add_child(_import_detail)
	_scenarios.item_selected.connect(_show_scenario_detail)
	_show_scenario_detail(0)

	var manual := _add_panel(controls)
	manual.add_child(_label("Manual flight", 21, TEXT))
	manual.add_child(_body("Fly the C172 with keyboard controls."))
	_add_action(manual, "Start manual flight", _launch_manual)

	var results := _add_panel(workspace)
	results.add_child(_label("Run results", 21, TEXT))
	_outcome = PanelContainer.new()
	results.add_child(_outcome)
	var verdict := VBoxContainer.new()
	verdict.add_theme_constant_override("separation", 4)
	_outcome.add_child(verdict)
	_outcome_title = _label("", 24, TEXT)
	_outcome_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	verdict.add_child(_outcome_title)
	_outcome_detail = _body("")
	verdict.add_child(_outcome_detail)
	_show_result("Ready to run", "Choose a scenario to view its flight data here.", MUTED, false)
	_tabs = TabBar.new()
	_tabs.add_tab("Console")
	_tabs.add_tab("Measurements CSV")
	_tabs.tab_changed.connect(func(_tab: int) -> void: _refresh_results())
	results.add_child(_tabs)
	_preview = TextEdit.new()
	_preview.editable = false
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.placeholder_text = "JSBSim messages and diagnostics appear here."
	_preview.add_theme_font_size_override("font_size", 14)
	results.add_child(_preview)
	_path = _label("", 12, MUTED)
	_path.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	results.add_child(_path)
	_path.hide()

	if _motion_enabled():
		create_tween().tween_property(workspace, "modulate:a", 1.0, 0.24).from(0.72) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_file_picker = XmlPicker.new()
	_file_picker.add_theme_stylebox_override("panel", _surface(PANEL, BORDER, 18, 16))
	_file_picker.file_selected.connect(_file_selected)
	_file_picker.cancelled.connect(_close_picker)
	_file_picker.hide()
	margin.add_child(_file_picker)


func _apply_theme() -> void:
	theme = Theme.new()
	theme.default_font_size = 15
	for type in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, _surface(Color("#1d2b3b"), BORDER, 10, 5))
		theme.set_stylebox("hover", type, _surface(Color("#26394d"), ACCENT, 10, 5))
		theme.set_stylebox("pressed", type, _surface(INSET, ACCENT, 10, 5))
		theme.set_stylebox("disabled", type, _surface(INSET, BORDER, 10, 5))
		var focus := _surface(Color.TRANSPARENT, ACCENT, 0, 0)
		focus.draw_center = false
		focus.set_border_width_all(2)
		theme.set_stylebox("focus", type, focus)
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_disabled_color", type, MUTED)
	for state in ["tab_unselected", "tab_hovered", "tab_selected"]:
		var selected: bool = state == "tab_selected"
		var style := _surface(PANEL if state == "tab_unselected" else Color("#223449"),
			BORDER, 12, 7)
		if selected:
			style.border_color = ACCENT
			style.border_width_bottom = 2
		theme.set_stylebox(state, "TabBar", style)
	theme.set_color("font_selected_color", "TabBar", TEXT)
	theme.set_color("font_unselected_color", "TabBar", MUTED)
	var log_surface := _surface(INSET, BORDER, 12, 10)
	theme.set_stylebox("normal", "TextEdit", log_surface)
	theme.set_stylebox("read_only", "TextEdit", log_surface)
	theme.set_color("font_readonly_color", "TextEdit", TEXT)
	theme.set_color("font_placeholder_color", "TextEdit", MUTED)


func _surface(fill: Color, border: Color, horizontal: int, vertical: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style


func _add_panel(parent: Container) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var surface := _surface(PANEL, BORDER, 16, 14)
	surface.shadow_color = Color("#00000068")
	surface.shadow_size = 5
	surface.shadow_offset = Vector2(0, 3)
	panel.add_theme_stylebox_override("panel", surface)
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	return content


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _body(value: String) -> Label:
	var label := _label(value, 14, MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _add_action(parent: Container, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 35
	button.pressed.connect(action)
	parent.add_child(button)
	_actions.append(button)
	return button


func _add_scenario(label: String, path: String, detail: String, require_climb: bool = false) -> void:
	var index := _scenarios.item_count
	_scenarios.add_item(label)
	_scenarios.set_item_metadata(index, {
		"path": path if path.is_absolute_path() else _bundle.path_join(path),
		"require_climb": require_climb,
		"requirements": "",
		"detail": detail,
	})


func _show_scenario_detail(index: int) -> void:
	var scenario: Dictionary = _scenarios.get_item_metadata(index)
	_scenario_detail.text = scenario.detail
	var path: String = scenario.requirements
	_requirements_label.visible = not path.is_empty()
	_requirements_label.text = path.get_file()
	_requirements_label.tooltip_text = path
	_clear_requirements_button.visible = not path.is_empty()
	_import_notice.hide()


func _pick_xml(requirements: bool) -> void:
	_picking_requirements = requirements
	_picker_opener = get_viewport().gui_get_focus_owner()
	_layout.hide()
	if requirements:
		_file_picker.browse("Attach requirements XML",
			"Choose a requirements file for the selected scenario.", _bundle)
	else:
		_file_picker.browse("Import scenario XML",
			"Choose a JSBSim run script on the QNX guest.", _bundle)


func _close_picker() -> void:
	_file_picker.hide()
	_layout.show()
	if is_instance_valid(_picker_opener):
		_picker_opener.grab_focus()


func _file_selected(path: String) -> void:
	_close_picker()
	if _picking_requirements:
		_import_requirements(path)
	else:
		_import_scenario(path)


func _validate_xml(path: String, args: PackedStringArray) -> bool:
	var output: Array = []
	var validator := _bundle.path_join("flight/JSBSim-check-scenario")
	args.append(path)
	var code := OS.execute(validator, args, output, true)
	if code != 0:
		var detail := "" if output.is_empty() else str(output[0]).strip_edges()
		if detail.is_empty():
			detail = "The file could not be checked. Verify that it is readable and try again."
		elif "XML parse error:" in detail:
			var file_prefix := "In file " + path.get_file() + ": line "
			if detail.begins_with(file_prefix):
				detail = "Line " + detail.trim_prefix(file_prefix).replace("\nXML parse error:", " · XML error:")
			detail += "\nFix the XML and import it again."
		_show_import("Could not import " + path.get_file(), detail, FAILURE)
	return code == 0


func _import_scenario(path: String) -> void:
	if not _validate_xml(path, PackedStringArray()):
		return
	_add_scenario(path.get_file(), path, "Imported JSBSim run script.")
	_scenarios.select(_scenarios.item_count - 1)
	_show_scenario_detail(_scenarios.selected)
	_show_import("Scenario imported", "Run it live or record measurements.", SUCCESS)


func _import_requirements(path: String) -> void:
	if not _validate_xml(path, PackedStringArray(["--requirements", "flight"])):
		return
	var scenario: Dictionary = _scenarios.get_selected_metadata()
	scenario.requirements = path
	_scenarios.set_item_metadata(_scenarios.selected, scenario)
	_show_scenario_detail(_scenarios.selected)
	_show_import("Requirements attached", "These checks apply to the selected scenario.", SUCCESS)


func _clear_requirements() -> void:
	var scenario: Dictionary = _scenarios.get_selected_metadata()
	scenario.requirements = ""
	_scenarios.set_item_metadata(_scenarios.selected, scenario)
	_show_scenario_detail(_scenarios.selected)


func _show_import(title: String, detail: String, color: Color) -> void:
	_import_notice.add_theme_stylebox_override("panel", _notice_style(color))
	_import_title.add_theme_color_override("font_color", color)
	_import_title.text = title
	_import_detail.text = detail
	_import_notice.show()


func _notice_style(color: Color) -> StyleBoxFlat:
	var style := _surface(PANEL.lerp(color, 0.08), BORDER, 12, 9)
	style.border_color = color.darkened(0.42)
	style.border_width_left = 3
	return style


func _motion_enabled() -> bool:
	return OS.get_environment("JSBSIM_REDUCED_MOTION") != "1"


func _show_result(title: String, detail: String, color: Color, animate: bool = true) -> void:
	_outcome.add_theme_stylebox_override("panel", _notice_style(color))
	_outcome_title.add_theme_color_override("font_color", color)
	_outcome_title.text = title
	_outcome_detail.text = detail
	if _outcome_tween:
		_outcome_tween.kill()
	if animate and _motion_enabled():
		_outcome_tween = create_tween()
		_outcome_tween.tween_property(_outcome, "modulate:a", 1.0, 0.18).from(0.72) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_verdict(verdict: String) -> void:
	var summary := verdict.get_slice("\n", 0)
	var parts := summary.split(" — ", true, 1)
	var detail := parts[1] if parts.size() > 1 else summary
	if _custom_run and parts[0] in ["PASS", "FAIL"]:
		_tabs.current_tab = 0
		var checks := verdict.split("\n", false)
		if checks.size() == 2:
			detail = checks[1].get_slice(" | ", 1)
		else:
			detail += " See Console for measurements and thresholds."
	match parts[0]:
		"PASS": _show_result("Requirements passed" if _custom_run else "Climb check passed", detail, SUCCESS)
		"FAIL": _show_result("Requirements failed" if _custom_run else "Climb check failed", detail, FAILURE)
		"Complete": _show_result("Scenario complete", detail, SUCCESS)
		"Incomplete": _show_result("Run incomplete", detail, INCOMPLETE)
		_:
			_tabs.current_tab = 0
			_show_result("Scenario error", detail, FAILURE)


func _run_scenario(headless: bool) -> void:
	var scenario: Dictionary = _scenarios.get_selected_metadata()
	var run_id := "ui-%d-%d-%d" % [int(Time.get_unix_time_from_system()),
		OS.get_process_id(), Time.get_ticks_msec()]
	var results := _bundle.path_join("runs").path_join(run_id)
	var args := PackedStringArray(["--scenario", scenario.path])
	if headless:
		args.append("--headless")
	_custom_run = not scenario.requirements.is_empty()
	if _custom_run:
		args.append_array(["--requirements", scenario.requirements])
	elif scenario.require_climb:
		args.append("--require-climb")
	args.append_array(["--results", results])
	_launch(args, results, "Running scenario…" if headless else "Live flight in progress",
		"JSBSim is recording flight data." if headless
		else "For a complete result, let the scenario finish before closing the viewer.")


func _launch_manual() -> void:
	_launch(PackedStringArray(["--manual"]), "", "Manual flight in progress",
		"Press Esc in the flight window to return.")


func _launch(args: PackedStringArray, results: String, title: String, detail: String) -> void:
	var command := PackedStringArray([_bundle.path_join("run.sh")])
	command.append_array(args)
	_pid = OS.create_process("/bin/sh", command)
	if _pid < 0:
		_show_result("Could not start the run", "Check that the demo was fully extracted and try again.", FAILURE)
		return
	_scenario_run = not results.is_empty()
	if _scenario_run:
		_results = results
		_path.text = results
		_path.tooltip_text = results
		_path.show()
	_show_result(title, detail, ACCENT)
	_set_busy(true)
	_refresh_results()


func _process(delta: float) -> void:
	if _pid < 0:
		return
	if not OS.is_process_running(_pid):
		var exit_code := OS.get_process_exit_code(_pid)
		_pid = -1
		_set_busy(false)
		var verdict_path := _results.path_join("verdict.txt")
		if _scenario_run and FileAccess.file_exists(verdict_path):
			_show_verdict(FileAccess.get_file_as_string(verdict_path).strip_edges())
		elif exit_code == 0:
			_show_result("Manual flight ended", "Start another flight or choose a scripted scenario.", MUTED)
		elif _scenario_run and FileAccess.file_exists(_results.path_join("console.log")):
			_tabs.current_tab = 0
			if exit_code == 2:
				_show_result("Run input could not be loaded",
					"Check Console for the scenario or requirements file error.", FAILURE)
			else:
				_show_result("Scenario error", "Open Console for the engine diagnostic.", FAILURE)
		else:
			_show_result("Run could not finish",
				"The launcher received exit code %d. Check the terminal output." % exit_code, FAILURE)
		_refresh_results()
		return
	_since_refresh += delta
	if _since_refresh >= 0.5:
		_since_refresh = 0.0
		_refresh_results()


func _set_busy(busy: bool) -> void:
	for button in _actions:
		button.disabled = busy
	_scenarios.disabled = busy


func _refresh_results() -> void:
	var is_csv := _tabs.current_tab == 1
	_preview.placeholder_text = "Recorded flight measurements appear here." if is_csv \
		else "JSBSim messages and diagnostics appear here."
	if _results.is_empty():
		_preview.text = ""
		return
	var name := "measurements.csv" if is_csv else "console.log"
	var file := FileAccess.open(_results.path_join(name), FileAccess.READ)
	if not file:
		_preview.text = ""
		return
	var header := file.get_line() if is_csv else ""
	var offset := maxi(file.get_position(), file.get_length() - CONSOLE_PREVIEW_BYTES)
	if offset > file.get_position():
		file.seek(offset)
		file.get_line()
	var text := file.get_as_text(true) if offset == 0 else file.get_buffer(CONSOLE_PREVIEW_BYTES).get_string_from_utf8()
	var content := header + "\n" + text if is_csv else text
	if _preview.text != content:
		_preview.text = content
		if _custom_run and _pid < 0 and not is_csv:
			_preview.set_caret_line(_preview.get_line_count() - 1)
