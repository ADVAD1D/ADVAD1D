extends AudioStreamPlayer

signal volume_changed(volume_percent)

const min_linear_volume = 0.0001
const max_linear_volume = 0.3

var linear_volume: float = max_linear_volume

var is_fading: bool = false
var _current_track_path: String = ""
var _fade_tween: Tween = null
var _pitch_tween: Tween = null
var _skill_slow_active: bool = false
var _break_slow_active: bool = false

var no_music_scenes = [
	"res://Scenes/tutorial.tscn",
	"res://Scenes/tutorial_arena2.tscn",
	"res://Scenes/tutorial_arena3.tscn",
	"res://Scenes/tutorial_arena4.tscn",
	"res://Scenes/spash_screen.tscn",
	"res://Scenes/language_select.tscn"
]

# Store file paths instead of preloading all AudioStreams into RAM at boot.
# Tracks are loaded on demand one at a time and released as soon as playback changes or stops.
var scene1_specific_playlist: Dictionary = {
	"res://Scenes/Abduction.tscn": "res://Assets/Audio/Music/circuit-pathway-387799.ogg",
	"res://Scenes/ending.tscn": "res://Assets/Audio/Music/star-runner-411375.ogg",
	"res://Scenes/credits_roll.tscn": "res://Assets/Audio/Music/psychronic-moon-rider-481779.ogg",
	"res://Scenes/main_menu.tscn": "res://Assets/Audio/Music/in-time-all-hope-was-lost-411362.ogg",
	"res://Scenes/skin_selector.tscn": "res://Assets/Audio/Music/where-we-used-to-be-415885.ogg",
	"res://Scenes/achievements.tscn": "res://Assets/Audio/Music/psychronic-ascension-theory-520113.ogg",
	"res://Scenes/shop.tscn": "res://Assets/Audio/Music/psychronic-steel-dragon-371006.ogg",
	"res://Scenes/ai_console.tscn": "res://Assets/Audio/Music/psychronic-hypnotic-crystals-415889.ogg",
	"res://Scenes/UI/ai_console_subviewport.tscn": "res://Assets/Audio/Music/psychronic-hypnotic-crystals-415889.ogg",
	"res://Scenes/test_room_cinematic.tscn": "res://Assets/Audio/Music/psychronic-somber-monolith-408777.ogg",
	"res://Scenes/monitor_cinematic.tscn": "res://Assets/Audio/Music/psychronic-somber-monolith-408777.ogg",
	"res://Scenes/mental_control.tscn": "res://Assets/Audio/Music/psychronic-signal-from-the-deep-281013.ogg",
}

@onready var sfx_player: AudioStreamPlayer = $SFXPlayer

## Volume of a single song next to the rest, in dB, by file name (e.g.
## "psychronic-high-alert-21859.ogg": -4.0). Negative = quieter (-3 is a little, -10 sounds
## about half as loud).
## Songs not listed play at the player's volume.
var song_volume_offsets_db: Dictionary = {
	"naboz-arcade-rider-_audio_-_UPaxou7mXsQ_.ogg": -8.0,
}

#the max size for game resource(music) for itchio browser support is 200mb on index.pck
#ogg format is better for this

var arena_playlists = {
	0: [
		"res://Assets/Audio/Music/neon-rising-336846.ogg",
		"res://Assets/Audio/Music/digital-dream-391529.ogg",
		"res://Assets/Audio/Music/velvet-malware-454813.ogg",
		"res://Assets/Audio/Music/psychronic-break-forward-468745.ogg",
		"res://Assets/Audio/Music/blue-light-district-397940.ogg",
		"res://Assets/Audio/Music/the-fight-left-in-us-391531.ogg",
		"res://Assets/Audio/Music/psychronic-breakpoint-triumph-468746.ogg",
		"res://Assets/Audio/Music/ascending-data-418712.ogg",
		"res://Assets/Audio/Music/digital-disconnect-454806.ogg",
	],
	1: [
		"res://Assets/Audio/Music/psychronic-the-stars-donx27t-wait-for-you-481769.ogg",
		"res://Assets/Audio/Music/psychronic-breach-vector-521613.ogg",
		"res://Assets/Audio/Music/psychronic-the-architectx27s-gaze-521611.ogg",
		"res://Assets/Audio/Music/psychronic-carrier-signal-468740.ogg",
		"res://Assets/Audio/Music/psychronic-hyperspace-hustle-448682.ogg",
		"res://Assets/Audio/Music/psychronic-plasma-stream-415882.ogg",
		"res://Assets/Audio/Music/psychronic-obsidian-surge-382255.ogg",
		"res://Assets/Audio/Music/psychronic-cyber-spider-407852.ogg",
	],
	2: [
		"res://Assets/Audio/Music/psychronic-alien-commandos-147564.ogg",
		"res://Assets/Audio/Music/psychronic-sewer-nightclub-21429.ogg",
		"res://Assets/Audio/Music/psychronic-high-alert-21859.ogg",
		"res://Assets/Audio/Music/psychronic-night-prowler-21321.ogg",
		"res://Assets/Audio/Music/psychronic-cracked-out-robot-21431.ogg",
		"res://Assets/Audio/Music/psychronic-continued-investigation-21863.ogg",
		"res://Assets/Audio/Music/psychronic-internal-reflection-21325.ogg",
		"res://Assets/Audio/Music/psychronic-futuristic-resources-21861.ogg",
		"res://Assets/Audio/Music/naboz-arcade-rider-_audio_-_UPaxou7mXsQ_.ogg",
		"res://Assets/Audio/Music/psychronic-let-the-games-begin-21858.ogg",
	],
	# Arena 4 (glitch, the final arena): its own themes, made for the game (synthesized,
	# 150-186 BPM, each one ends in a tape stop like a reboot)
	3: [
		"res://Assets/Audio/Music/adnex-final-breach.ogg",
		"res://Assets/Audio/Music/adnex-kernel-panic.ogg",
		"res://Assets/Audio/Music/adnex-segfault.ogg",
		"res://Assets/Audio/Music/adnex-buffer-overflow.ogg",
		"res://Assets/Audio/Music/adnex-null-pointer.ogg",
		"res://Assets/Audio/Music/adnex-stack-trace.ogg",
		"res://Assets/Audio/Music/adnex-root-access.ogg",
		"res://Assets/Audio/Music/adnex-signal-lost.ogg",
		# Three that don't share the others' template (own form, meter and instruments)
		"res://Assets/Audio/Music/adnex-memory-leak.ogg",
		"res://Assets/Audio/Music/adnex-last-protocol.ogg",
	]
}

#licences
#Music by <a href="https://pixabay.com/es/users/psychronic-13092015/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=336846">Douglas Gustafson</a> from <a href="https://pixabay.com/music//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=336846">Pixabay</a>
#Music by <a href="https://pixabay.com/es/users/white_records-32584949/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=394174">Maksym Dudchyk</a> from <a href="https://pixabay.com//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=394174">Pixabay</a>
#Music by <a href="https://pixabay.com/es/users/sergepavkinmusic-6130722/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=335098">Sergii Pavkin</a> from <a href="https://pixabay.com/music//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=335098">Pixabay</a>
#Music by <a href="https://pixabay.com/es/users/lesiakower-25701529/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=109038">Lesiakower</a> from <a href="https://pixabay.com//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=109038">Pixabay</a>
#Music by <a href="https://pixabay.com/es/users/amaksi-28332361/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=121540">Aleksey Voronin</a> from <a href="https://pixabay.com/music//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=121540">Pixabay</a>
#Music by <a href="https://pixabay.com/es/users/lnplusmusic-47631836/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=400483">Andrii Poradovskyi</a> from <a href="https://pixabay.com/music//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=400483">Pixabay</a>
#Music by <a href="https://pixabay.com/es/users/artur_aravidi_music-37133175/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=193108">Artur Aravidi</a> from <a href="https://pixabay.com//?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=193108">Pixabay</a>

var shuffled_playlist = []

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	#fix lag shutering in change music signal, use call deferred
	finished.connect(_on_music_finished)
	get_tree().scene_changed.connect(_on_scene_changed)
	if is_instance_valid(sfx_player):
		sfx_player.finished.connect(func(): sfx_player.stream = null)

	# Saved volume (GameManager loads before this autoload)
	linear_volume = clamp(GameManager.music_volume_percent / 100.0 * max_linear_volume,
			min_linear_volume, max_linear_volume)
	volume_db = _song_db()
	
	_emit_volume_changed()
	_on_scene_changed()
	
var current_playing_arena_index: int = -1

func _unload_current_stream() -> void:
	stop()
	stream = null
	_current_track_path = ""

func _play_track_from_path(track_path: String) -> void:
	if track_path.is_empty():
		return
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	is_fading = false
	# Release the previous AudioStream reference before loading the next track so only one
	# compressed Ogg stream stays allocated in RAM at any given time.
	if _current_track_path != track_path or stream == null:
		_unload_current_stream()
		var loaded_stream: AudioStream = ResourceLoader.load(
				track_path, "AudioStream") as AudioStream
		if loaded_stream == null:
			_log_message(["ERROR: Could not load music track: ", track_path])
			return
		stream = loaded_stream
		_current_track_path = track_path
	volume_db = _song_db()
	play()

func _on_music_finished():
	if is_fading:
		return
	call_deferred("play_next_shuffled_song")
	
func _on_scene_changed():
	if _skill_slow_active:
		set_skill_menu_slow_mode(false)
	if _break_slow_active:
		set_phase_break_slow_mode(false)
	if get_tree().current_scene == null:
		return
	var current_scene_path = get_tree().current_scene.scene_file_path
	_log_message(["Actual Scene: ", current_scene_path])
	
	if scene1_specific_playlist.has(current_scene_path):
		var specific_song_path: String = scene1_specific_playlist[current_scene_path]
		current_playing_arena_index = -1 # No longer in an arena
		
		if _current_track_path != specific_song_path or not playing:
			_play_track_from_path(specific_song_path)
			_log_message(["Playing specific track: ", specific_song_path.get_file()])
			
	elif current_scene_path in no_music_scenes:
		_unload_current_stream()
		current_playing_arena_index = -1
		return

	elif get_tree().current_scene.has_method("is_arena_won") \
			and get_tree().current_scene.is_arena_won():
		_unload_current_stream()
		current_playing_arena_index = -1
		return
			
	else:
		if not playing or current_playing_arena_index != GameManager.current_arena_index:
			shuffled_playlist.clear()
			play_next_shuffled_song()

func play_next_shuffled_song():
	if get_tree().current_scene == null:
		return
	var current_scene_path = get_tree().current_scene.scene_file_path
	
	if scene1_specific_playlist.has(current_scene_path):
		_play_track_from_path(scene1_specific_playlist[current_scene_path])
		return
		
	if shuffled_playlist.is_empty():
		_log_message("Playlist finished, shuffling again!")
		var current_playlist = arena_playlists.get(GameManager.current_arena_index, arena_playlists[0])
		shuffled_playlist = current_playlist.duplicate()
		shuffled_playlist.shuffle()
	
	current_playing_arena_index = GameManager.current_arena_index
	
	var next_song_path: String = shuffled_playlist.pop_front()
	_play_track_from_path(next_song_path)
	_emit_volume_changed()
	_log_message(["Now sounds: ", next_song_path.get_file()])
	
func play_sfx(sound_resource: AudioStream):
	if is_instance_valid(sfx_player) and sound_resource:
		sfx_player.stream = sound_resource
		sfx_player.play()

func fade_out_and_stop(duration: float):
	if not playing or is_fading:
		return
		
	is_fading = true
	_log_message("Starting fade out of the music...")
	var faded_track: String = _current_track_path
	
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "volume_db", -80.0, duration)
	
	await _fade_tween.finished
	_fade_tween = null
	
	if _current_track_path == faded_track:
		_unload_current_stream()
		current_playing_arena_index = -1
		# Back to the player's volume (0 dB would be louder than the volume slider's 100%)
		volume_db = _song_db()
	is_fading = false
	_log_message("Music Stopped.")
	
func increase_volume():
	linear_volume = clamp(linear_volume + (max_linear_volume * 0.05), min_linear_volume, max_linear_volume)
	volume_db = _song_db()
	_emit_volume_changed()
	_save_volume()

func decrease_volume():
	linear_volume = clamp(linear_volume - (max_linear_volume * 0.05), min_linear_volume, max_linear_volume)
	volume_db = _song_db()
	_emit_volume_changed()
	_save_volume()

## Every volume change (pause menu or main menu settings) is saved right away.
func _save_volume() -> void:
	GameManager.music_volume_percent = get_volume_percent()
	GameManager.save_data()

func get_volume_percent() -> float:
	return (linear_volume / max_linear_volume) * 100.0

## The player's volume plus the current song's offset from song_volume_offsets_db.
func _song_db() -> float:
	var offset: float = 0.0
	if not _current_track_path.is_empty():
		offset = song_volume_offsets_db.get(_current_track_path.get_file(), 0.0)
	elif stream:
		offset = song_volume_offsets_db.get(stream.resource_path.get_file(), 0.0)
	return linear_to_db(linear_volume) + offset

func _emit_volume_changed():
	volume_changed.emit(get_volume_percent())


## Keeps arena music playing in smooth slow-motion while the Arcade Skill Menu pauses gameplay,
## then glides pitch back to normal and restores pause behavior when the menu closes.
func set_skill_menu_slow_mode(active: bool, slow_pitch: float = 0.64) -> void:
	if _pitch_tween and _pitch_tween.is_valid():
		_pitch_tween.kill()
		_pitch_tween = null

	if active:
		_skill_slow_active = true
		process_mode = Node.PROCESS_MODE_ALWAYS
		_pitch_tween = create_tween() \
				.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		_pitch_tween.tween_property(self, "pitch_scale", slow_pitch, 0.24) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_skill_slow_active = false
		process_mode = Node.PROCESS_MODE_INHERIT
		if is_inside_tree():
			_pitch_tween = create_tween() \
					.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
			_pitch_tween.tween_property(self, "pitch_scale", 1.0, 0.24) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			pitch_scale = 1.0


## Smoothly slows music pitch during the Arcade between-phase breather while keeping
## normal pause behavior (unlike the skill menu, pressing Esc still pauses the music).
func set_phase_break_slow_mode(active: bool, slow_pitch: float = 0.68) -> void:
	if _skill_slow_active:
		return
	if _pitch_tween and _pitch_tween.is_valid():
		_pitch_tween.kill()
		_pitch_tween = null

	_break_slow_active = active
	var target_pitch: float = slow_pitch if active else 1.0
	if is_inside_tree():
		_pitch_tween = create_tween().set_ignore_time_scale(true)
		_pitch_tween.tween_property(self, "pitch_scale", target_pitch, 0.28) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		pitch_scale = target_pitch
	
func _log_message(message):
	if GameManager.is_debug_text == true:
		var final_string = ""
		if typeof(message) == TYPE_ARRAY:
			for arg in message:
				final_string += str(arg) + " "
			final_string = final_string.strip_edges()
		else:
			final_string = str(message)
		print_rich("[color=yellow][DEV LOG][/color] " + final_string)
	else:
		return
