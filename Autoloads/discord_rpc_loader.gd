extends Node
## Desktop-only Discord Rich Presence loader (lives in res://Autoloads/ so Android/iOS/Web
## exports can exclude addons/discord-rpc-gd/* completely without breaking autoload boot).

const DISCORD_APP_ID: int = 1429848946213126245

var is_desktop: bool = false
var discord_rpc: Object = null


func _ready() -> void:
	set_process(false)
	# Never touch Discord RPC on Android, iOS, Web, or when the GDExtension is not loaded.
	if OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile") \
			or OS.has_feature("web") or GameManager.mobile_mode_active \
			or GameManager.force_web_mode or not Engine.has_singleton("DiscordRPC"):
		return

	discord_rpc = Engine.get_singleton("DiscordRPC")
	if discord_rpc == null:
		return

	is_desktop = true
	discord_rpc.app_id = DISCORD_APP_ID
	discord_rpc.large_image = "portada"
	discord_rpc.start_timestamp = int(Time.get_unix_time_from_system())
	discord_rpc.refresh()
	set_process(true)


func _process(_delta: float) -> void:
	if is_desktop and discord_rpc != null:
		discord_rpc.run_callbacks()
