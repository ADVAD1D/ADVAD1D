extends Node2D
## The "end" of the simulation (monitor_cinematic.tscn, after arena 3): the simulation monitor in
## front, in the feed's ASCII style and in arena 4's colour, shows the session report while the
## commander dismisses the soldier (the dialogue box). The garbled lines make the room restless,
## and once the last line is on screen the picture suddenly crashes: torn, filled with garbage,
## switched off like an old monitor, a kernel panic on black, and the scene changes (the
## transition's static relinks the feed into arena 4's tutorial). Esc goes straight to the crash.

@export var next_scene: PackedScene
@export var speaker_name: String = "COMMANDER"
## Seconds before the dialogue box opens, once the picture has printed itself.
@export var dialogue_delay: float = 0.8
## Lines (indices in MONITOR_LINES) during which the room grows restless.
@export var unrest_lines: PackedInt32Array = PackedInt32Array([8, 9])
## The picture's glitches meanwhile (seconds between them, at random).
@export var unrest_glitch_interval: Vector2 = Vector2(0.4, 1.1)
## Seconds the last line stays on screen before the crash (no press needed).
@export var crash_delay: float = 0.9

@export_group("Crash")
## Seconds of tearing and garbage, of the switch-off, of black before the panic and of panic
## before the scene changes.
@export var glitch_time: float = 1.2
@export var collapse_time: float = 0.45
@export var black_time: float = 0.35
@export var panic_time: float = 1.8
## The tear's frames per second (the picture stutters instead of moving smoothly).
@export var crash_fps: float = 15.0
@export var crash_sound: AudioStream
@export var crash_sound_db: float = -2.0
## Volume of the generated buzz and switch-off sound.
@export var buzz_db: float = -9.0
## The panic printed on black after the switch-off (not translated: a readout of the sim).
@export var panic_lines: PackedStringArray = PackedStringArray()
@export var panic_line_interval: float = 0.12
@export var panic_position: Vector2 = Vector2(14, 24)
@export var panic_line_height: float = 11.0
@export var text_color: Color = Color(1.0, 0.169, 1.0)
@export var font: Font = preload("res://Assets/Fonts/Kenney Pixel.ttf")
@export var font_size: int = 16

const MONITOR_LINES: PackedStringArray = [
	"Simulation complete. Congratulations on passing every trial.",
	"You will now be sent to a real training test.",
	"Thank you for your commitment and patience during this test.",
	"We will now disconnect you and continue with the others.",
	"(The simulator is only a close approximation of handling a ship.)",
	"(In real combat, more factors may affect its control and handling.)",
	"(If you are shot, you will not respawn.)",
	"(The organization reserves all rights regarding any possible trauma or physical or psychological damage.)",
	"3hESDFjYJ7tYv1VgZ5ZrPXpGw2X4FEcmUWkDkyt3pUxSx3rhWG6duhVwRtDgW7wvL1",
	"29abKyAKR7EGtuhoHxZ8y9adgFxE",
	"SEND IN THE NEXT ONE!",
]
const SimMonitorFeed = preload("res://Scripts/Cinematics/sim_monitor_feed.gd")
## The shared dialogue box script, by path, so it doesn't depend on the global class cache.
const DialogueBox = preload("res://Scripts/UI/cinematic_dialogue.gd")
const BUZZ_RATE: int = 22050

var _crashing: bool = false
var _leaving: bool = false
var _panic_shown: int = 0
var _cursor_on: bool = false
var _crash_time: float = 0.0
var _crash_frame: int = -1
var _crash_material: ShaderMaterial

@onready var feed: Sprite2D = $Feed
@onready var monitor: SimMonitorFeed = $Feed/Monitor
@onready var dialogue: DialogueBox = $UILayer/Dialogue
@onready var crash_rect: ColorRect = $UILayer/Crash
@onready var panic: Control = $UILayer/Panic
## The CRT overlay reads the screen too: without a new copy of it, it would show the screen as
## it was before the crash overlay and the panic drew (on only during the crash).
@onready var crash_copy: BackBufferCopy = $UILayer/CrashCopy
@onready var crt: ColorRect = $UILayer/CRT


func _ready() -> void:
	GameManager.can_pause = false
	crash_rect.visible = false
	crash_copy.visible = false
	panic.visible = false
	panic.draw.connect(_draw_panic)
	dialogue.line_started.connect(_on_line_started)
	dialogue.line_shown.connect(_on_line_shown)
	await Signal(feed, "revealed")
	await get_tree().create_timer(dialogue_delay).timeout
	if not _crashing and is_inside_tree():
		dialogue.play(MONITOR_LINES, speaker_name)


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	get_viewport().set_input_as_handled()
	if not _crashing:
		_crash()
	else:
		_leave()


## From the first garbled line on, the room stays restless until the crash.
func _on_line_started(index: int) -> void:
	if unrest_lines.has(index):
		monitor.set_unrest(true)
		feed.set("glitch_interval", unrest_glitch_interval)


func _on_line_shown(index: int) -> void:
	if index != MONITOR_LINES.size() - 1:
		return
	await get_tree().create_timer(crash_delay).timeout
	if is_inside_tree():
		_crash()


func _crash() -> void:
	if _crashing:
		return
	_crashing = true
	# Everything stops where it is: the music, the dialogue (box and typing) and its input
	MusicPlayer.stop()
	dialogue.process_mode = Node.PROCESS_MODE_DISABLED
	_play(crash_sound, crash_sound_db, 0.75)
	_play(_make_buzz(), buzz_db, 1.0)
	monitor.crash()
	if crt.material:
		GameManager.play_glitch_effect(crt.material)
	crash_rect.visible = true
	crash_copy.visible = true
	_crash_material = crash_rect.material as ShaderMaterial


## The crash, by its own clock (timers would stretch it on a slow frame rate): the tear at a
## stuttering frame rate, harder as it goes; the switch-off; black; the kernel panic, a line at
## a time with a blinking cursor; then the scene changes.
func _process(delta: float) -> void:
	if not _crashing or _leaving:
		return
	_crash_time += delta
	var collapse_start: float = glitch_time
	var black_start: float = collapse_start + collapse_time
	var panic_start: float = black_start + black_time
	if _crash_time < collapse_start:
		var frame: int = floori(_crash_time * crash_fps)
		if frame != _crash_frame:
			_crash_frame = frame
			_tear_frame(_crash_time / glitch_time)
	elif _crash_time < black_start:
		if _crash_frame >= 0:
			# The switch-off squashes the picture as it was at the last frame
			_crash_frame = -1
			_tear_frame(-1.0)
			dialogue.visible = false
		_crash_material.set_shader_parameter("collapse", (_crash_time - collapse_start)
				/ collapse_time)
	elif _crash_time < panic_start:
		_crash_material.set_shader_parameter("collapse", 1.0)
		_crash_material.set_shader_parameter("blackout", 1.0)
		feed.visible = false
	elif _crash_time < panic_start + panic_time:
		panic.visible = true
		var shown: int = mini(floori((_crash_time - panic_start) / panic_line_interval) + 1,
				panic_lines.size())
		var cursor_on: bool = fmod(_crash_time - panic_start, 0.5) < 0.25
		if shown != _panic_shown or cursor_on != _cursor_on:
			_panic_shown = shown
			_cursor_on = cursor_on
			panic.queue_redraw()
	else:
		_leave()


## One frame of the tear, by how far the glitch has gone (0 to 1; below 0 clears it).
func _tear_frame(progress: float) -> void:
	if progress < 0.0:
		for parameter in ["tear", "split", "invert", "blocks"]:
			_crash_material.set_shader_parameter(parameter, 0.0)
		return
	var strength: float = 0.35 + 0.65 * progress
	_crash_material.set_shader_parameter("seed", randf() * 100.0)
	_crash_material.set_shader_parameter("tear", strength * randf_range(0.5, 1.0))
	_crash_material.set_shader_parameter("split", float(randi_range(0, 3)) * strength)
	_crash_material.set_shader_parameter("invert", 0.25 * strength * randf())
	_crash_material.set_shader_parameter("blocks", 0.12 * strength * randf())


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	MusicPlayer.stop()
	GameManager.can_pause = true
	# Arena 3's win leaves phase_to_start past its last phase: arena 4 starts from phase 1
	GameManager.phase_to_start = 1
	GameManager.boss_checkpoint_health = -1
	GameManager.post_boss_phases = false
	GameManager.reset_score()
	if next_scene:
		SceneTransition.change_scene_to_packed(next_scene)
	else:
		_log_message("ERROR: next_scene is not set for the monitor cinematic.")


func _draw_panic() -> void:
	for i in _panic_shown:
		var baseline: Vector2 = panic_position + Vector2(0, panic_line_height * i)
		panic.draw_string_outline(font, baseline, panic_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, 6, Color(text_color, 0.07))
		panic.draw_string_outline(font, baseline, panic_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, 2, Color(text_color, 0.2))
		panic.draw_string(font, baseline, panic_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, text_color)
	if _cursor_on and _panic_shown > 0:
		var last: int = _panic_shown - 1
		var width: float = font.get_string_size(panic_lines[last], HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size).x
		panic.draw_rect(Rect2(panic_position + Vector2(width + 3, panic_line_height * last - 7),
				Vector2(4, 7)), text_color)


func _play(stream: AudioStream, volume_db: float, pitch: float) -> void:
	if stream == null:
		return
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.bus = &"SFX"
	add_child(player)
	player.play()


## The crash's sound, made here: the last bit of audio looping like a frozen game (a short
## buzz of square wave and noise that changes now and then), then the monitor switching off
## (a falling tone). It lasts the glitch and the switch-off.
func _make_buzz() -> AudioStreamWAV:
	var frozen: int = roundi(glitch_time * BUZZ_RATE)
	var off: int = roundi(collapse_time * BUZZ_RATE)
	var data: PackedByteArray = PackedByteArray()
	data.resize((frozen + off) * 2)
	var chunk: PackedFloat32Array = PackedFloat32Array()
	var position_in_chunk: int = 0
	var phase: float = 0.0
	for i in frozen + off:
		var sample: float = 0.0
		if i < frozen:
			if position_in_chunk >= chunk.size():
				# A new frozen chunk every so often, the same one looping in between
				if chunk.is_empty() or randf() < 0.18:
					chunk = _buzz_chunk()
				position_in_chunk = 0
			sample = chunk[position_in_chunk]
			position_in_chunk += 1
		else:
			var t: float = float(i - frozen) / off
			phase += TAU * lerpf(520.0, 35.0, sqrt(t)) / BUZZ_RATE
			sample = sin(phase) * (1.0 - t) * 0.7
		data.encode_s16(i * 2, clampi(roundi(sample * 32767.0), -32768, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = BUZZ_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _buzz_chunk() -> PackedFloat32Array:
	var chunk: PackedFloat32Array = PackedFloat32Array()
	chunk.resize(roundi(randf_range(0.03, 0.07) * BUZZ_RATE))
	var period: float = BUZZ_RATE / randf_range(90.0, 420.0)
	var noise: float = randf_range(0.2, 0.6)
	for i in chunk.size():
		var square: float = 1.0 if fmod(i, period) < period * 0.5 else -1.0
		# Crushed to a few levels, like a broken sound card
		chunk[i] = snappedf(square * (1.0 - noise) + randf_range(-1.0, 1.0) * noise, 0.25) * 0.5
	return chunk


func _log_message(message) -> void:
	if not GameManager.is_debug_text:
		return
	var final_string: String = ""
	if typeof(message) == TYPE_ARRAY:
		for arg in message:
			final_string += str(arg) + " "
		final_string = final_string.strip_edges()
	else:
		final_string = str(message)
	print_rich("[color=yellow][DEV LOG][/color] " + final_string)
