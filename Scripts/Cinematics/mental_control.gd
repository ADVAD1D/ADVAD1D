extends Node2D
## Intercepted external transmission cinematic (Scenes/mental_control.tscn).
##
## Over the rolling ASCII waves (Background/Waves), an animated ASCII backdrop depicts
## neural networks harvesting combat moves, heavy laser weapons, and a war against the
## planet behind the holographic portrait (capitainadabduction.png). When the final line
## ("We will shut it down now.") finishes, or Esc is pressed, the simulator feed tears
## and powers off like a CRT monitor before transitioning to next_scene.

const MENTAL_CONTROL_LINES: PackedStringArray = [
	"Greetings, soldier.",
	"We have intercepted the communication from the simulator where you are right now.",
	"Get out of there, you are being subjected to more than just training.",
	"It is mind control designed to make subjected individuals lose consciousness",
	"And bend to the orders of the organization.",
	"Your movements feed an artificial intelligence, a neural network",
	"Designed to pick your best combat movements and inject them into the memory of the new subjugated robot soldiers.",
	"Do you really want to watch how they brainwash you?",
	"Do you really want to help a system designed to use force against the good of your planet?",
	"We will shut it down now.",
]
const DialogueBox = preload("res://Scripts/UI/cinematic_dialogue.gd")
const Backdrop = preload("res://Scripts/Cinematics/mental_control_backdrop.gd")
const SHUTDOWN_RATE: int = 22050

@export var next_scene: PackedScene
@export_file("*.tscn") var fallback_scene_path: String = "res://Scenes/main_menu.tscn"
@export var speaker_name: String = "UNKNOWN SIGNAL"
@export var dialogue_delay: float = 0.9
@export var crash_fps: float = 15.0
@export var glitch_time: float = 0.45
@export var collapse_time: float = 0.45
@export var black_time: float = 0.25
@export var crash_sound: AudioStream = preload(
	"res://Assets/Audio/195491__alienxxx__glitch_001.wav"
)
@export var crash_sound_db: float = -4.0
@export var buzz_db: float = -10.0

var lines: PackedStringArray = []
var _time: float = 0.0
var _base_sprite_pos: Vector2 = Vector2(260.0, 130.0)
var _sprite_glitch_x: float = 0.0
var _sprite_glitch_left: float = 0.0
var _ripple_elapsed: float = -1.0
var _shutting_down: bool = false
var _leaving: bool = false
var _shutdown_clock: float = 0.0
var _crash_frame: int = -1
var _crash_material: ShaderMaterial
var _waves_material: ShaderMaterial

@onready var waves: ColorRect = $Background/Waves
@onready var backdrop: Backdrop = $AsciiBackdrop
@onready var captain_sprite: Sprite2D = $CaptainSprite
@onready var dialogue: DialogueBox = $UILayer/Dialogue
@onready var crash_rect: ColorRect = $UILayer/Crash
@onready var crash_copy: BackBufferCopy = $UILayer/CrashCopy
@onready var crt: ColorRect = $UILayer/CRT


func _ready() -> void:
	GameManager.can_pause = false
	lines = MENTAL_CONTROL_LINES
	_waves_material = waves.material as ShaderMaterial
	crash_rect.visible = false
	crash_copy.visible = false
	_fit_captain_sprite()
	_play_entrance()
	dialogue.line_started.connect(_on_line_started)
	dialogue.finished.connect(_start_shutdown)
	await get_tree().create_timer(dialogue_delay).timeout
	if not _shutting_down and is_inside_tree():
		dialogue.play(lines, speaker_name)


func _fit_captain_sprite() -> void:
	if captain_sprite.texture == null:
		return
	var tex_size: Vector2 = captain_sprite.texture.get_size()
	if tex_size.y <= 0.0:
		return
	# Snap to crisp 0.5/integer pixel scale so the portrait rests on the y=215 holo pedestal.
	var target_height: float = 172.0
	var factor: float = maxf(snappedf(target_height / tex_size.y, 0.5), 1.0)
	captain_sprite.centered = true
	captain_sprite.scale = Vector2.ONE * factor
	var drawn_h: float = tex_size.y * factor
	_base_sprite_pos = Vector2(260.0, 215.0 - drawn_h * 0.5)
	captain_sprite.position = _base_sprite_pos


func _play_entrance() -> void:
	captain_sprite.modulate = Color(0.55, 1.0, 1.0, 0.0)
	_pulse_sprite_glitch(8.0, 0.22)
	_trigger_wave_ripple(Vector2(260.0, 140.0))
	if crt.material:
		GameManager.play_glitch_effect(crt.material)
	var fade_in: Tween = create_tween()
	fade_in.tween_property(captain_sprite, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.75)


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	get_viewport().set_input_as_handled()
	if not _shutting_down:
		_start_shutdown()
	else:
		_leave()


func _on_line_started(index: int) -> void:
	var new_stage: int = 0
	if index >= 9:
		new_stage = 4
	elif index >= 7:
		new_stage = 3
	elif index >= 5:
		new_stage = 2
	elif index >= 3:
		new_stage = 1
	backdrop.set_stage(new_stage)

	if index in [3, 5, 7, 9]:
		_pulse_sprite_glitch(6.0 if index < 9 else 10.0, 0.16)
		_trigger_wave_ripple(Vector2(260.0, 145.0))
		if _waves_material:
			var speed: float = 1.0 + float(new_stage) * 0.28
			_waves_material.set_shader_parameter("speed", speed)
		if index >= 7 and crt.material:
			GameManager.play_glitch_effect(crt.material)


func _pulse_sprite_glitch(max_offset: float, duration: float) -> void:
	_sprite_glitch_left = duration
	_sprite_glitch_x = randf_range(-max_offset, max_offset)


func _trigger_wave_ripple(center: Vector2) -> void:
	if _waves_material == null:
		return
	_ripple_elapsed = 0.0
	_waves_material.set_shader_parameter("ripple_center", center)
	_waves_material.set_shader_parameter("ripple_time", 0.0)


func _process(delta: float) -> void:
	_time += delta
	if _ripple_elapsed >= 0.0 and _waves_material != null:
		_ripple_elapsed += delta
		_waves_material.set_shader_parameter("ripple_time", _ripple_elapsed)
		if _ripple_elapsed > 3.5:
			_ripple_elapsed = -1.0
			_waves_material.set_shader_parameter("ripple_time", -1.0)

	if not _shutting_down:
		_update_captain_hologram(delta)
		return

	if _leaving:
		return
	_update_shutdown(delta)


func _update_captain_hologram(delta: float) -> void:
	if _sprite_glitch_left > 0.0:
		_sprite_glitch_left -= delta
		if fmod(_sprite_glitch_left, 0.04) < 0.02:
			_sprite_glitch_x = -_sprite_glitch_x * 0.85
		if _sprite_glitch_left <= 0.0:
			_sprite_glitch_x = 0.0
	elif randf() < delta * 0.65:
		_pulse_sprite_glitch(3.0, 0.07)

	var hover_y: float = -absf(sin(_time * 1.6)) * 2.5
	captain_sprite.position = Vector2(
		roundf(_base_sprite_pos.x + _sprite_glitch_x),
		roundf(_base_sprite_pos.y + hover_y)
	)


func _start_shutdown() -> void:
	if _shutting_down:
		return
	_shutting_down = true
	MusicPlayer.stop()
	dialogue.process_mode = Node.PROCESS_MODE_DISABLED
	_play_sfx(crash_sound, crash_sound_db, 0.85)
	_play_sfx(_make_shutdown_wav(), buzz_db, 1.0)
	if crt.material:
		GameManager.play_glitch_effect(crt.material)
	crash_rect.visible = true
	crash_copy.visible = true
	_crash_material = crash_rect.material as ShaderMaterial


func _update_shutdown(delta: float) -> void:
	_shutdown_clock += delta
	var collapse_start: float = glitch_time
	var black_start: float = collapse_start + collapse_time
	var end_time: float = black_start + black_time

	if _shutdown_clock < collapse_start:
		var frame: int = floori(_shutdown_clock * crash_fps)
		if frame != _crash_frame:
			_crash_frame = frame
			_apply_tear(_shutdown_clock / maxf(glitch_time, 0.01))
	elif _shutdown_clock < black_start:
		if _crash_frame >= 0:
			_crash_frame = -1
			_apply_tear(-1.0)
			dialogue.visible = false
		if _crash_material:
			var t: float = (_shutdown_clock - collapse_start) / maxf(collapse_time, 0.01)
			_crash_material.set_shader_parameter("collapse", clampf(t, 0.0, 1.0))
	elif _shutdown_clock < end_time:
		if _crash_material:
			_crash_material.set_shader_parameter("collapse", 1.0)
			_crash_material.set_shader_parameter("blackout", 1.0)
		captain_sprite.visible = false
		backdrop.visible = false
	else:
		_leave()


func _apply_tear(progress: float) -> void:
	if _crash_material == null:
		return
	if progress < 0.0:
		for key in ["tear", "split", "invert", "blocks"]:
			_crash_material.set_shader_parameter(key, 0.0)
		return
	var strength: float = 0.4 + 0.6 * progress
	_crash_material.set_shader_parameter("seed", randf() * 100.0)
	_crash_material.set_shader_parameter("tear", strength * randf_range(0.55, 1.0))
	_crash_material.set_shader_parameter("split", float(randi_range(1, 3)) * strength)
	_crash_material.set_shader_parameter("invert", 0.22 * strength * randf())
	_crash_material.set_shader_parameter("blocks", 0.14 * strength * randf())


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	MusicPlayer.stop()
	GameManager.can_pause = true
	if next_scene != null:
		SceneTransition.change_scene_to_packed(next_scene)
	elif not fallback_scene_path.is_empty():
		SceneTransition.change_scene_to_file(fallback_scene_path)
	else:
		_log_message("ERROR: next_scene is not set for mental_control.tscn.")


func _play_sfx(stream: AudioStream, volume_db: float, pitch: float) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.bus = &"SFX"
	add_child(player)
	player.play()


func _make_shutdown_wav() -> AudioStreamWAV:
	var glitch_samples: int = roundi(glitch_time * SHUTDOWN_RATE)
	var off_samples: int = roundi(collapse_time * SHUTDOWN_RATE)
	var total: int = glitch_samples + off_samples
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase: float = 0.0
	for i in total:
		var sample: float = 0.0
		if i < glitch_samples:
			var sq: float = 1.0 if (i % 110) < 55 else -1.0
			sample = (sq * 0.55 + randf_range(-0.45, 0.45)) * 0.45
		else:
			var t: float = float(i - glitch_samples) / float(maxi(off_samples, 1))
			phase += TAU * lerpf(480.0, 32.0, sqrt(t)) / float(SHUTDOWN_RATE)
			sample = sin(phase) * (1.0 - t) * 0.7
		data.encode_s16(i * 2, clampi(roundi(sample * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SHUTDOWN_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _log_message(message: Variant) -> void:
	if not GameManager.is_debug_text:
		return
	print_rich("[color=yellow][DEV LOG][/color] " + str(message))
