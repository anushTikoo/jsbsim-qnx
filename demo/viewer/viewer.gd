extends Node3D

const FlightStream := preload("res://flight_stream.gd")
const Airfield := preload("res://airfield.gd")
const Aircraft := preload("res://aircraft.gd")
const Cockpit := preload("res://cockpit.gd")
const Instruments := preload("res://instruments.gd")
const PilotControls := preload("res://pilot_controls.gd")
const ImpactEffect := preload("res://impact_effect.gd")
const HARD_LANDING_FPM := -800.0
const MIN_RENDER_SIZE := Vector2i(1280, 720)
const MIN_RENDER_FPS := 30.0
const FPS_WARMUP_FRAMES := 8
const FPS_SAMPLE_MS := 4000

enum View { COCKPIT, CHASE, RUNWAY }

var _flight := FlightStream.new()
var _airfield := Airfield.new()
var _aircraft := Aircraft.new()
var _cockpit := Cockpit.new()
var _hud := Instruments.new()
var _camera := Camera3D.new()
var _view := View.CHASE
var _jsbsim_pid := -1
var _jsbsim_exit := -1
var _jsbsim_finished := false
var _reported_climb := false
var _first_packet := true
var _telemetry_live := false
var _pilot: PilotControls
var _flight_directory := ""
var _scenario_args := PackedStringArray()
var _previous_pose := Transform3D.IDENTITY
var _has_previous_pose := false
var _recent_descent := 0.0
var _airborne := false
var _impact_reason := ""
var _impact: Node3D
var _impact_time := 0.0
var _view_before_impact := View.COCKPIT
var _use_720p := false
var _fallback_scale := 1.0
var _fps_started_ms := -1
var _fps_frames := 0
var _orbit_yaw := -0.72
var _orbit_pitch := 0.18
var _orbit_distance := 14.0


func _ready() -> void:
	add_child(_airfield)
	add_child(_aircraft)
	_aircraft.add_child(_cockpit)
	add_child(_hud)
	add_child(_camera)
	_camera.current = true
	_camera.far = 8500.0
	_apply_flight()
	_select_view(View.CHASE)
	get_window().size_changed.connect(_update_render_resolution)
	_update_render_resolution()

	if not _listen():
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 3 and args[0] == "--flight-dir" and args[2] == "scenario":
		_flight_directory = args[1]
		_scenario_args = args.slice(3)
		get_tree().auto_accept_quit = false
		_start_jsbsim()
	elif args.size() == 3 and args[0] == "--flight-dir" and args[2] in ["manual", "scripted"]:
		_flight_directory = args[1]
		if args[2] == "manual":
			_pilot = PilotControls.new()
			_hud.manual()
			_select_view(View.COCKPIT)
		_start_jsbsim()
	elif not args.is_empty():
		push_error("Use run.sh to select a flight.")
		get_tree().quit(1)


func _listen() -> bool:
	var result := _flight.bind()
	if result != OK:
		push_error("Could not bind JSBSim telemetry to 127.0.0.1:%d (%s)" %
			[FlightStream.PORT, error_string(result)])
		get_tree().quit(1)
		return false
	print("Listening for JSBSim FGNetFDM on 127.0.0.1:%d" % FlightStream.PORT)
	return true


func _start_jsbsim() -> void:
	var directory := _flight_directory
	var executable := directory.path_join("JSBSim-pilot" if _pilot else "JSBSim")
	if not FileAccess.file_exists(executable):
		push_error("Missing JSBSim executable at %s" % executable)
		get_tree().quit(1)
		return
	var args := PackedStringArray([directory])
	if not _scenario_args.is_empty():
		args = _scenario_args
	elif not _pilot:
		args = PackedStringArray([
			"--root=" + directory,
			"--script=scripts/c1723.xml",
			"--initfile=" + directory.path_join("runway-start.xml"),
			"--logdirectivefile=" + directory.path_join("telemetry.xml"),
			"--realtime", "--end=65", "--nohighlight",
		])
	_jsbsim_pid = OS.create_process(executable, args)
	if _jsbsim_pid < 0:
		push_error("Could not start %s" % executable)
		get_tree().quit(1)
		return
	print("Started JSBSim PID %d" % _jsbsim_pid)


func _process(delta: float) -> void:
	_track_render_fps()
	if _impact:
		_impact_time += delta
		if _impact_time > 0.14:
			_aircraft.hide()
		if _impact_time >= ImpactEffect.DURATION:
			_reset_manual_flight()
		return
	if _pilot and not _jsbsim_finished:
		_pilot.update(delta, get_window().has_focus())
		_hud.pilot(_pilot.throttle, _pilot.elevator, _pilot.aileron, _pilot.rudder, _pilot.brake_on)
		_cockpit.update_controls(_pilot.elevator, _pilot.aileron)
	if _flight.poll(_inspect_manual_sample if _pilot else Callable()):
		_apply_flight()
		_place_camera()
		if _first_packet:
			_first_packet = false
			_log_flight("First sample")
		if not _impact_reason.is_empty() and _stop_jsbsim():
			_show_impact(_impact_reason)
			return
		if _scenario_args.is_empty() and not _reported_climb and _flight.agl_m >= 15.24:
			_reported_climb = true
			_log_flight("Reached 50 ft AGL")
	_update_status()
	if _telemetry_live:
		_aircraft.update_propeller(_flight.propeller_rpm, delta)


func _update_render_resolution() -> void:
	_fps_started_ms = -1
	var size := get_window().size
	if size.x <= 0 or size.y <= 0:
		return
	_fallback_scale = maxf(float(MIN_RENDER_SIZE.x) / size.x, float(MIN_RENDER_SIZE.y) / size.y)
	var render_scale := _fallback_scale if _use_720p else maxf(1.0, _fallback_scale)
	get_viewport().scaling_3d_scale = render_scale
	var render_size := Vector2i((Vector2(size) * render_scale).round())
	print("3D render target %d×%d (window %d×%d)" % [render_size.x, render_size.y, size.x, size.y])


func _track_render_fps() -> void:
	if _use_720p or _fallback_scale >= 1.0 or Engine.get_process_frames() < FPS_WARMUP_FRAMES:
		return
	if get_window().mode == Window.MODE_MINIMIZED:
		_fps_started_ms = -1
		return
	var now := Time.get_ticks_msec()
	if _fps_started_ms < 0:
		_fps_started_ms = now
		_fps_frames = 0
		return
	_fps_frames += 1
	var elapsed := now - _fps_started_ms
	if elapsed < FPS_SAMPLE_MS:
		return
	var fps := _fps_frames * 1000.0 / elapsed
	_fps_started_ms = now
	_fps_frames = 0
	if fps < MIN_RENDER_FPS:
		print("3D resolution fallback after %.1f FPS over %.1f s" % [fps, elapsed / 1000.0])
		_use_720p = true
		_update_render_resolution()


func _update_status() -> void:
	if _jsbsim_pid > 0 and not OS.is_process_running(_jsbsim_pid):
		_jsbsim_exit = OS.get_process_exit_code(_jsbsim_pid)
		_jsbsim_pid = -1
		_jsbsim_finished = true
		_log_flight("JSBSim exited with code %d" % _jsbsim_exit)
		if _jsbsim_exit != 0 and not _scenario_args.is_empty():
			get_tree().quit(1)
			return
	var age := Time.get_ticks_msec() - _flight.received_at_ms
	_telemetry_live = not _first_packet and age < 1200 and not _jsbsim_finished
	if _jsbsim_finished:
		if _pilot:
			_hud.status("Flight ended  •  R to reset" if _jsbsim_exit == 0 else "JSBSim failed  •  R to reset")
		elif _jsbsim_exit != 0 or _first_packet or (_scenario_args.is_empty() and not _reported_climb):
			_hud.status("JSBSim run failed")
		else:
			_hud.status("Flight complete")
	elif _telemetry_live:
		_hud.status("Live  •  JSBSim", true)
	elif not _first_packet:
		_hud.status("Telemetry paused")


func _apply_flight() -> void:
	_aircraft.position = _flight.position
	_aircraft.rotation = Vector3(_flight.pitch, -_flight.heading, -_flight.roll)
	_aircraft.update_surfaces(_flight, _airfield)
	_cockpit.update_flight(_flight)
	if _flight.packet_count > 0:
		_hud.flight(_flight.airspeed_knots, _flight.altitude_m / FlightStream.METERS_PER_FOOT,
			_flight.agl_m / FlightStream.METERS_PER_FOOT, fposmod(rad_to_deg(_flight.heading), 360),
			rad_to_deg(_flight.pitch), rad_to_deg(_flight.roll))


func _place_camera() -> void:
	match _view:
		View.COCKPIT:
			_camera.global_transform = _cockpit.global_transform.rotated_local(Vector3.RIGHT, Cockpit.VIEW_PITCH)
		View.CHASE:
			var track := Basis(Vector3.UP, -_flight.heading)
			var target := _aircraft.position + Vector3.UP * 0.45
			var horizontal := _orbit_distance * cos(_orbit_pitch)
			var offset := Vector3(sin(_orbit_yaw) * horizontal,
				sin(_orbit_pitch) * _orbit_distance, cos(_orbit_yaw) * horizontal)
			_camera.position = target + track * offset
			_camera.position.y = maxf(_camera.position.y, _airfield.ground_height(_camera.position) + 0.55)
			_camera.look_at(target)
		View.RUNWAY:
			var runway := Basis(Vector3.UP, -Airfield.COURSE)
			_camera.position = runway * Vector3(19.8, 2.9, -29)
			_camera.look_at(_aircraft.position + Vector3.UP * 0.65)
			var distance := _camera.position.distance_to(_aircraft.position)
			_camera.fov = lerpf(39.0, 16.0, smoothstep(42.0, 240.0, distance))


func _select_view(view: View) -> void:
	_view = view
	var cockpit := view == View.COCKPIT
	_cockpit.activate(cockpit)
	_camera.cull_mask = 1 | (Cockpit.LAYER if cockpit else Aircraft.LAYER)
	_camera.fov = 56.0 if cockpit else 53.0
	_camera.near = 0.16 if cockpit else 0.9
	_hud.camera(["Cockpit view", "Chase · Drag to orbit", "Runway view"][view], cockpit)
	_place_camera()


func _unhandled_input(event: InputEvent) -> void:
	if _view != View.CHASE or _impact:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_orbit_yaw = wrapf(_orbit_yaw - event.relative.x * 0.008, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + event.relative.y * 0.006, -0.70, 1.35)
	elif event is InputEventMouseButton and event.pressed and \
			event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88
		_orbit_distance = clampf(_orbit_distance * factor, 8.0, 28.0)
	else:
		return
	_place_camera()
	get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if _impact and event.keycode not in [KEY_R, KEY_ESCAPE]:
		return
	if event.keycode == KEY_V:
		_select_view((_view + 1) % View.size() as View)
	elif event.keycode == KEY_F:
		_use_720p = not _use_720p
		_update_render_resolution()
	elif _pilot and event.keycode == KEY_H:
		_hud.toggle_help()
	elif _pilot and event.keycode == KEY_B:
		_pilot.parking_brake = not _pilot.parking_brake
	elif _pilot and event.keycode == KEY_R:
		_reset_manual_flight()
	elif event.keycode == KEY_ESCAPE:
		_close_flight()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _scenario_args.is_empty():
		_close_flight()


func _close_flight() -> void:
	if _scenario_args.is_empty():
		get_tree().quit()
	elif _jsbsim_pid > 0 and OS.is_process_running(_jsbsim_pid):
		if _stop_jsbsim():
			get_tree().quit(4)
	else:
		_update_status()
		get_tree().quit(0 if _jsbsim_finished and _jsbsim_exit == 0 else 1)


func _reset_manual_flight() -> void:
	if not _stop_jsbsim():
		_hud.status("Could not reset JSBSim")
		return
	if _impact:
		_impact.queue_free()
		_impact = null
		_aircraft.show()
		_select_view(_view_before_impact)
	_flight.close()
	_flight = FlightStream.new()
	_pilot = PilotControls.new()
	_jsbsim_finished = false
	_reported_climb = false
	_first_packet = true
	_telemetry_live = false
	_has_previous_pose = false
	_impact_reason = ""
	_airborne = false
	_recent_descent = 0.0
	_hud.clear_flight()
	_hud.status("Waiting for JSBSim")
	_aircraft.update_propeller(0.0, 0.0)
	_apply_flight()
	_place_camera()
	if _listen():
		_start_jsbsim()


func _stop_jsbsim() -> bool:
	if _jsbsim_pid > 0 and OS.is_process_running(_jsbsim_pid):
		if OS.kill(_jsbsim_pid) != OK and OS.is_process_running(_jsbsim_pid):
			return false
	_jsbsim_pid = -1
	return true


func _inspect_manual_sample() -> bool:
	var attitude := Basis.from_euler(Vector3(_flight.pitch, -_flight.heading, -_flight.roll))
	var pose := Transform3D(attitude, _flight.position)
	if _has_previous_pose:
		_impact_reason = _check_impact(pose)
	_previous_pose = pose
	_has_previous_pose = true
	_recent_descent = _flight.vertical_speed_fpm
	_airborne = _flight.wheels_on_ground == 0 and (_airborne or _flight.agl_m > 1.65)
	return _impact_reason.is_empty()


func _check_impact(pose: Transform3D) -> String:
	if _airfield.grove.impact(_previous_pose, pose, Aircraft.TREE_CONTACTS):
		return "Tree strike"
	if _flight.wheels_on_ground != 0 and _airborne and \
			minf(_recent_descent, _flight.vertical_speed_fpm) <= HARD_LANDING_FPM:
		return "Hard ground impact"
	if _flight.agl_m < 6.5:
		for point: Vector3 in Aircraft.AIRFRAME_CONTACTS:
			var contact := pose * point
			if contact.y < _airfield.ground_height(contact) - 0.08:
				return "Airframe struck the ground"
	return ""


func _show_impact(reason: String) -> void:
	_log_flight(reason)
	_view_before_impact = _view
	_select_view(View.CHASE)
	_aircraft.update_propeller(0.0, 0.0)
	_impact = ImpactEffect.new()
	_impact.position = _aircraft.position + Vector3.UP * 0.4
	_impact.position.y = maxf(_impact.position.y, _airfield.ground_height(_impact.position) + 0.6)
	add_child(_impact)
	_impact_time = 0.0
	_telemetry_live = false
	_hud.impact(reason)


func _exit_tree() -> void:
	_stop_jsbsim()


func _log_flight(label: String) -> void:
	print("%s | packets=%d | %.1f kt | %.1f ft AGL | %.1f° true | pitch %.1f° | bank %.1f°" %
		[label, _flight.packet_count, _flight.airspeed_knots,
		_flight.agl_m / FlightStream.METERS_PER_FOOT, rad_to_deg(_flight.heading),
		rad_to_deg(_flight.pitch), rad_to_deg(_flight.roll)])
