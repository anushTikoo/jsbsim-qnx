extends Control

const FlightStream := preload("res://flight_stream.gd")
const RESOLUTION := Vector2i(1450, 280)
const CREAM := Color("#f1ecdf")
const GOLD := Color("#f4be72")
const FACE := Color("#151c1c")
const RIM := Color("#878478")
const DARK := Color("#0c1012")
const GAUGES := [138, 363, 588, 813, 1038, 1263]
const CAPTIONS := ["AIRSPEED · KT", "PITCH / BANK", "ALTITUDE · FT MSL",
	"TRUE HEADING", "VERTICAL · FT/MIN", "ENGINE · RPM"]
const CENTER_Y := 139.0

var _font: Font = ThemeDB.fallback_font
var _knots := 0.0
var _pitch := 0.0
var _bank := 0.0
var _altitude := 0.0
var _heading := 0.0
var _climb := 0.0
var _rpm := 0.0
var _valid := false


func read_flight(flight: FlightStream) -> void:
	_valid = flight.packet_count > 0
	_knots = flight.airspeed_knots
	_pitch = flight.pitch
	_bank = flight.roll
	_altitude = flight.altitude_m / FlightStream.METERS_PER_FOOT
	_heading = fposmod(rad_to_deg(flight.heading), 360.0)
	_climb = flight.vertical_speed_fpm
	_rpm = flight.propeller_rpm


func _draw() -> void:
	var top := Color("#4b4b43")
	var lower := Color("#2b302c")
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(1450, 0),
		Vector2(1450, 280), Vector2(0, 280)]), PackedColorArray([top, top, lower, lower]))
	draw_rect(Rect2(3, 3, 1444, 274), Color("#6e6e61"), false, 3)
	draw_line(Vector2(20, 258), Vector2(1430, 258), Color("#64645a"), 2)
	for x in [27, 250, 475, 700, 925, 1150, 1375, 1423]:
		_screw(Vector2(x, 29))
		_screw(Vector2(x, 246))
	for i in range(GAUGES.size()):
		_text(Vector2(GAUGES[i], 30), CAPTIONS[i], 20)

	_airspeed(Vector2(GAUGES[0], CENTER_Y))
	_attitude(Vector2(GAUGES[1], CENTER_Y))
	_altimeter(Vector2(GAUGES[2], CENTER_Y))
	_compass(Vector2(GAUGES[3], CENTER_Y))
	_vertical_speed(Vector2(GAUGES[4], CENTER_Y))
	_tachometer(Vector2(GAUGES[5], CENTER_Y))
	for x in GAUGES:
		var at := Vector2(x, CENTER_Y)
		draw_arc(at, 80, deg_to_rad(214.0), deg_to_rad(265.0), 20,
			Color(0.82, 0.87, 0.83, 0.29), 2.0, true)
		draw_arc(at, 78, deg_to_rad(236.0), deg_to_rad(268.0), 14,
			Color(0.82, 0.87, 0.83, 0.16), 2.0, true)


func _airspeed(at: Vector2) -> void:
	_bezel(at)
	_arc(at, 70, 41, 85, 0, 160, Color("#e4e2d5"))
	_arc(at, 77, 47, 127, 0, 160, Color("#86a57b"))
	_arc(at, 77, 127, 158, 0, 160, GOLD)
	_scale(at, 0, 160, 10, 2)
	_needle(at, _angle(_knots, 0, 160), 67)
	_hub(at)
	_window(at + Vector2(0, 69), "%03d" % roundi(_knots))


func _attitude(at: Vector2) -> void:
	_bezel(at)
	var radius := 71.0
	draw_circle(at, radius, Color("#6c98b3"), true, -1, true)
	var horizon := clampf(rad_to_deg(_pitch) * 2.5, -radius, radius)
	var turn := -_bank
	var start := asin(horizon / radius)
	var earth := PackedVector2Array()
	for i in range(33):
		var theta := lerpf(start, PI - start, float(i) / 32.0)
		earth.append(at + (Vector2.from_angle(theta) * radius).rotated(turn))
	if absf(horizon) < radius:
		draw_colored_polygon(earth, Color("#9c6b4b"))
	elif horizon < 0.0:
		draw_circle(at, radius, Color("#9c6b4b"), true, -1, true)

	for offset in range(-50, 51, 25):
		var y := horizon + offset
		if absf(y) >= radius:
			continue
		var half := minf(44.0 if offset == 0 else 21.0, sqrt(radius * radius - y * y))
		draw_line(at + Vector2(-half, y).rotated(turn),
			at + Vector2(half, y).rotated(turn), CREAM, 2.5, true)

	for angle in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60]:
		var direction := Vector2.UP.rotated(deg_to_rad(angle))
		var length := 12 if angle % 30 == 0 else 6
		draw_line(at + direction * (85 - length), at + direction * 85, CREAM, 2, true)
	var bank_mark := at + Vector2.UP.rotated(clampf(_bank, -PI / 3.0, PI / 3.0)) * 73
	_pointer(bank_mark, clampf(_bank, -PI / 3.0, PI / 3.0), GOLD)
	for side in [-1.0, 1.0]:
		var inside := at + Vector2(side * 15, 2)
		var outside := at + Vector2(side * 52, 2)
		draw_line(inside, outside, GOLD, 3.5, true)
		draw_line(inside, inside + Vector2(0, 8), GOLD, 3.5, true)
	draw_circle(at + Vector2(0, 2), 3.5, GOLD, true, -1, true)
	_window(at + Vector2(0, 69), "%+d° / %+d°" % [
		roundi(rad_to_deg(_pitch)), roundi(rad_to_deg(_bank))], 134)


func _altimeter(at: Vector2) -> void:
	_bezel(at)
	for i in range(50):
		var angle := TAU * i / 50.0
		_tick(at, angle, 79, 13 if i % 5 == 0 else 5)
		if i % 5 == 0:
			_text(at + Vector2.UP.rotated(angle) * 55 + Vector2(0, 6), str(i / 5), 18)
	_needle(at, TAU * fposmod(_altitude / 10000.0, 1.0), 43, 7.0)
	_needle(at, TAU * fposmod(_altitude / 1000.0, 1.0), 69, 4.0)
	_hub(at)
	_window(at + Vector2(0, 69), "%d" % roundi(_altitude))


func _compass(at: Vector2) -> void:
	_bezel(at)
	for i in range(36):
		var angle := deg_to_rad(10.0 * i - _heading)
		_tick(at, angle, 79, 12 if i % 3 == 0 else 5)
		if i % 3 == 0:
			var label := str(i)
			match i:
				0: label = "N"
				9: label = "E"
				18: label = "S"
				27: label = "W"
			_text(at + Vector2.UP.rotated(angle) * 56 + Vector2(0, 5), label, 16)
	_pointer(at + Vector2(0, -82), 0.0, GOLD)
	draw_line(at + Vector2(0, -27), at + Vector2(0, 22), GOLD, 3, true)
	draw_line(at + Vector2(-22, -4), at + Vector2(22, -4), GOLD, 3, true)
	draw_line(at + Vector2(-9, 15), at + Vector2(9, 15), GOLD, 3, true)
	_window(at + Vector2(0, 69), "%03d°" % (roundi(_heading) % 360))


func _vertical_speed(at: Vector2) -> void:
	_bezel(at)
	for i in range(17):
		var rate := i * 250 - 2000
		var angle := _vsi_angle(rate)
		_tick(at, angle, 79, 11 if i % 4 == 0 else 5)
		if i % 4 == 0:
			var label := "0" if rate == 0 else str(absi(rate) / 1000)
			_text(at + Vector2.UP.rotated(angle) * 58 + Vector2(0, 5), label, 17)
	_text(at + Vector2(17, 33), "× 1000", 17)
	_needle(at, _vsi_angle(clampf(_climb, -2000.0, 2000.0)), 68)
	_hub(at)
	_window(at + Vector2(0, 69), "%+d" % roundi(_climb))


func _tachometer(at: Vector2) -> void:
	_bezel(at)
	_arc(at, 77, 15, 27, 0, 30, Color("#86a57b"))
	_arc(at, 77, 27, 30, 0, 30, Color("#c45a47"))
	_scale(at, 0, 30, 1, 5)
	_text(at + Vector2(0, 37), "× 100", 17)
	_needle(at, _angle(_rpm / 100.0, 0, 30), 67)
	_hub(at)
	_window(at + Vector2(0, 69), "%d" % roundi(_rpm))


func _bezel(at: Vector2) -> void:
	draw_circle(at + Vector2(0, 4), 97, DARK, true, -1, true)
	draw_circle(at, 94, RIM, true, -1, true)
	draw_circle(at, 90, Color("#343a3c"), true, -1, true)
	draw_circle(at, 86, DARK, true, -1, true)
	draw_circle(at, 83, FACE, true, -1, true)
	draw_arc(at, 92, deg_to_rad(201), deg_to_rad(322), 24, Color("#b5af9d"), 3.0, true)
	draw_arc(at, 87, deg_to_rad(26), deg_to_rad(138), 24, Color("#575e56"), 2.0, true)


func _scale(at: Vector2, low: int, high: int, step: int, label_every: int) -> void:
	for i in range(low, high + 1, step):
		var angle := _angle(i, low, high)
		var mark := ((i - low) / step) % label_every == 0
		_tick(at, angle, 78, 12 if mark else 5)
		if mark:
			_text(at + Vector2.UP.rotated(angle) * 53 + Vector2(0, 5), str(i), 16)


func _tick(at: Vector2, angle: float, radius: float, length: float) -> void:
	var direction := Vector2.UP.rotated(angle)
	draw_line(at + direction * (radius - length), at + direction * radius, CREAM, 2, true)


func _arc(at: Vector2, radius: float, start: float, end: float,
		low: float, high: float, color: Color) -> void:
	draw_arc(at, radius, _angle(start, low, high) - PI / 2.0,
		_angle(end, low, high) - PI / 2.0, 28, color, 5, true)


func _angle(value: float, low: float, high: float) -> float:
	return lerpf(-2.27, 2.27, clampf(inverse_lerp(low, high, value), 0.0, 1.0))


func _vsi_angle(rate: float) -> float:
	return -PI / 2.0 + deg_to_rad(128.0) * rate / 2000.0


func _needle(at: Vector2, angle: float, length: float, width := 4.0) -> void:
	if not _valid:
		return
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(0, -length).rotated(angle), at + Vector2(width, 0).rotated(angle),
		at + Vector2(0, 11).rotated(angle), at + Vector2(-width, 0).rotated(angle),
	]), CREAM)


func _hub(at: Vector2) -> void:
	draw_circle(at, 7, Color("#666966"), true, -1, true)
	draw_circle(at, 4, DARK, true, -1, true)


func _pointer(at: Vector2, angle: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(0, 9).rotated(angle), at + Vector2(-6, -1).rotated(angle),
		at + Vector2(6, -1).rotated(angle),
	]), color)


func _window(at: Vector2, value: String, width := 89.0) -> void:
	var frame := Rect2(at - Vector2(width / 2.0, 13), Vector2(width, 30))
	draw_rect(frame, Color("#151d1b"))
	draw_rect(frame, Color("#747c6d"), false, 1.5)
	_text(at + Vector2(0, 10), value if _valid else "—", 25, Color("#e1ebcd"))


func _screw(at: Vector2) -> void:
	draw_circle(at, 6, DARK, true, -1, true)
	draw_circle(at - Vector2(0, 1), 4, RIM, true, -1, true)
	draw_line(at + Vector2(-2, 1), at + Vector2(2, -3), DARK, 1.3, true)


func _text(at: Vector2, value: String, font_size: int, color := CREAM) -> void:
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(_font, at - Vector2(width / 2.0, 0), value,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
