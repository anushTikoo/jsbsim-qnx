extends RefCounted

const PORT := 5550
const METERS_PER_FOOT := 0.3048
const FDM_VERSION := 24
const PACKET_BYTES := 408
const ENGINE_RPM_OFFSET := 140
const WHEEL_COUNT_OFFSET := 304
const CONTROL_SURFACE_OFFSET := 368

const ORIGIN_LAT := deg_to_rad(29.759526)
const ORIGIN_LON := deg_to_rad(-95.163839)
const EARTH_RADIUS_M := 6378137.0

var position := Vector3(0.0, 4.305 * METERS_PER_FOOT, 0.0)
var roll := 0.0
var pitch := 0.0
var heading := deg_to_rad(200.0)
var airspeed_knots := 0.0
var vertical_speed_fpm := 0.0
var altitude_m := 0.0
var agl_m := position.y
var propeller_rpm := 0.0
var wheels_on_ground := 0
var elevator := 0.0
var flaps := Vector2.ZERO
var ailerons := Vector2.ZERO
var rudder := 0.0
var packet_count := 0
var received_at_ms := 0

var _udp := PacketPeerUDP.new()
var _packet := StreamPeerBuffer.new()


func bind() -> Error:
	_packet.big_endian = true
	return _udp.bind(PORT, "127.0.0.1")


func close() -> void:
	_udp.close()


func poll(on_sample := Callable()) -> bool:
	var updated := false
	for i in range(128):
		if _udp.get_available_packet_count() == 0:
			break
		if _decode(_udp.get_packet()):
			packet_count += 1
			updated = true
			if on_sample.is_valid() and not on_sample.call():
				break
	if updated:
		received_at_ms = Time.get_ticks_msec()
	return updated


func _decode(bytes: PackedByteArray) -> bool:
	if bytes.size() != PACKET_BYTES:
		return false
	_packet.data_array = bytes
	_packet.seek(0)
	if _packet.get_u32() != FDM_VERSION:
		return false
	_packet.seek(8)
	var longitude := _packet.get_double()
	var latitude := _packet.get_double()
	var altitude := _packet.get_double()
	var agl := _packet.get_float()
	var bank := _packet.get_float()
	var nose := _packet.get_float()
	var yaw := _packet.get_float()
	_packet.seek(68)
	var speed := _packet.get_float()
	var climb := _packet.get_float()
	_packet.seek(ENGINE_RPM_OFFSET)
	var rpm := _packet.get_float()
	_packet.seek(WHEEL_COUNT_OFFSET)
	var wheels := _packet.get_u32()
	if wheels > 3:
		return false
	var contact := 0
	for i in range(wheels):
		if _packet.get_u32() != 0:
			contact |= 1 << i
	_packet.seek(CONTROL_SURFACE_OFFSET)
	var elevator_sample := _packet.get_float()
	_packet.get_float()
	var flap_sample := Vector2(_packet.get_float(), _packet.get_float())
	var aileron_sample := Vector2(_packet.get_float(), _packet.get_float())
	var rudder_sample := _packet.get_float()

	for value in [longitude, latitude, altitude, agl, bank, nose, yaw, speed, climb, rpm]:
		if not is_finite(value):
			return false
	if absf(latitude) > PI / 2.0 or absf(longitude) > PI:
		return false
	if not flap_sample.is_finite() or not aileron_sample.is_finite() or \
			not is_finite(elevator_sample) or not is_finite(rudder_sample):
		return false

	var east := (longitude - ORIGIN_LON) * cos(ORIGIN_LAT) * EARTH_RADIUS_M
	var north := (latitude - ORIGIN_LAT) * EARTH_RADIUS_M
	position = Vector3(east, agl, -north)
	altitude_m = altitude
	agl_m = agl
	roll = bank
	pitch = nose
	heading = yaw
	airspeed_knots = speed
	vertical_speed_fpm = climb * 60.0
	propeller_rpm = rpm
	wheels_on_ground = contact
	elevator = clampf(elevator_sample, -1.0, 1.0)
	flaps = flap_sample.clamp(Vector2.ZERO, Vector2.ONE)
	ailerons = aileron_sample.clamp(-Vector2.ONE, Vector2.ONE)
	rudder = clampf(rudder_sample, -1.0, 1.0)
	return true
