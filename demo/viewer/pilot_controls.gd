extends RefCounted

const PORT := 5551
const SEND_INTERVAL := 1.0 / 30.0

var throttle := 0.0
var elevator := 0.0
var aileron := 0.0
var rudder := 0.0
var brake_on := true
var parking_brake := true

var _remaining := 0.0
var _udp := PacketPeerUDP.new()


func _init() -> void:
	_udp.set_dest_address("127.0.0.1", PORT)


func update(delta: float, focused: bool) -> void:
	if focused:
		throttle = clampf(throttle + 0.75 * delta * _axis(KEY_W, KEY_S), 0.0, 1.0)
		var keyboard_pitch := _axis(KEY_UP, KEY_DOWN)
		elevator = move_toward(elevator, 0.42 * keyboard_pitch, 1.8 * delta)
		aileron = move_toward(aileron, 0.30 * _axis(KEY_RIGHT, KEY_LEFT), 1.8 * delta)
		rudder = move_toward(rudder, 0.44 * _axis(KEY_D, KEY_A), 2.5 * delta)
	else:
		elevator = 0.0
		aileron = 0.0
		rudder = 0.0
	brake_on = parking_brake or (focused and Input.is_key_pressed(KEY_SPACE))

	_remaining -= delta
	if _remaining <= 0.0:
		_remaining = SEND_INTERVAL
		_udp.put_packet(PackedByteArray([1, roundi(throttle * 100),
			_encode_axis(elevator), _encode_axis(aileron), _encode_axis(rudder), int(brake_on)]))


func _axis(positive: Key, negative: Key) -> float:
	return float(Input.is_key_pressed(positive)) - float(Input.is_key_pressed(negative))


func _encode_axis(value: float) -> int:
	return roundi(value * 100.0) + 100
