class_name SoundPool
extends Node3D
## Hands out sound players round-robin. A single player cuts itself off when asked to
## play again, so rapid fire needs several. World sounds and flat (UI) sounds have their own pools.

const WORLD_VOICES := 12
const FLAT_VOICES := 4

var _world: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next_world: int = 0
var _next_flat: int = 0


func _ready() -> void:
	for i: int in WORLD_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"SFX"
		voice.max_distance = 70.0
		voice.unit_size = 6.0
		add_child(voice)
		_world.append(voice)
	for i: int in FLAT_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"UI"
		add_child(voice)
		_flat.append(voice)


## Plays a sound at a place in the world.
func play_at(
	stream: AudioStream, position: Vector3, pitch: float = 1.0, volume_db: float = 0.0
) -> void:
	if stream == null:
		return
	var voice: AudioStreamPlayer3D = _world[_next_world]
	_next_world = (_next_world + 1) % _world.size()
	voice.stream = stream
	voice.global_position = position
	voice.pitch_scale = pitch
	voice.volume_db = volume_db
	voice.play()


## Plays a sound with no position, for the interface and announcements.
func play_flat(stream: AudioStream, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var voice: AudioStreamPlayer = _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	voice.stream = stream
	voice.pitch_scale = pitch
	voice.volume_db = volume_db
	voice.play()
