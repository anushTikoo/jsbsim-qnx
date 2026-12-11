extends PanelContainer

signal file_selected(path: String)
signal cancelled

var _directory := ""
var _title := Label.new()
var _description := Label.new()
var _path := LineEdit.new()
var _files := ItemList.new()
var _message := Label.new()
var _up: Button


func _ready() -> void:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	add_child(layout)
	_title.add_theme_font_size_override("font_size", 25)
	layout.add_child(_title)
	layout.add_child(_description)

	var location := HBoxContainer.new()
	location.add_theme_constant_override("separation", 8)
	layout.add_child(location)
	_up = _button(location, "Up", func() -> void: _show_directory(_directory.get_base_dir()))
	_button(location, "Home", func() -> void: _show_directory(OS.get_environment("HOME")))
	_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path.placeholder_text = "Enter a file or folder path"
	_path.text_submitted.connect(_open_path)
	location.add_child(_path)

	_files.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_files.auto_tooltip = false
	_files.item_selected.connect(func(index: int) -> void: _path.text = _files.get_item_metadata(index))
	_files.item_activated.connect(func(index: int) -> void: _open_path(_files.get_item_metadata(index)))
	layout.add_child(_files)
	_message.add_theme_color_override("font_color", Color("#f7cb80"))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_message)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	layout.add_child(actions)
	_button(actions, "Cancel", func() -> void: cancelled.emit())
	_button(actions, "Open", func() -> void: _open_path(_path.text))


func browse(title: String, description: String, fallback_dir: String) -> void:
	_title.text = title
	_description.text = description
	var start := _directory if not _directory.is_empty() else OS.get_environment("HOME")
	_show_directory(start if DirAccess.dir_exists_absolute(start) else fallback_dir)
	show()
	_path.grab_focus()


func _show_directory(path: String) -> void:
	var directory := DirAccess.open(path)
	if not directory:
		_message.text = "Could not open this folder. Check the path and permissions."
		return
	_directory = directory.get_current_dir()
	_path.text = _directory
	_up.disabled = _directory == "/"
	_files.clear()
	for name in directory.get_directories():
		_files.set_item_metadata(_files.add_item(name + "/"), _directory.path_join(name))
	for name in directory.get_files():
		if name.get_extension().to_lower() == "xml":
			_files.set_item_metadata(_files.add_item(name), _directory.path_join(name))
	_message.text = "This folder contains no XML files or subfolders." if _files.item_count == 0 else ""


func _open_path(value: String) -> void:
	if value.is_empty():
		_message.text = "Choose an XML file or enter its path."
		return
	var path := value
	if path == "~" or path.begins_with("~/"):
		path = OS.get_environment("HOME") + path.substr(1)
	if not path.is_absolute_path():
		path = _directory.path_join(path)
	path = path.simplify_path()
	if DirAccess.dir_exists_absolute(path):
		_show_directory(path)
	elif FileAccess.file_exists(path):
		_directory = path.get_base_dir()
		file_selected.emit(path)
	else:
		_message.text = "File or folder not found on the QNX guest. Check the path and try again."


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()


func _button(parent: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(80, 35)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
