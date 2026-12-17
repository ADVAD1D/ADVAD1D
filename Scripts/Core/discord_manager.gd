extends Node
## Legacy helper kept safe for non-desktop exports (uses dynamic singleton lookup).

func _ready() -> void:
	if OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile") \
			or OS.has_feature("web") or not Engine.has_singleton("DiscordRPC"):
		return
	var discord_rpc: Object = Engine.get_singleton("DiscordRPC")
	discord_rpc.app_id = 1429848946213126245
	discord_rpc.large_image = "portada"
	discord_rpc.large_image_text = "Try it now!"
	discord_rpc.small_image = "boss"
	discord_rpc.small_image_text = "Fighting the end boss! D:"
	discord_rpc.start_timestamp = int(Time.get_unix_time_from_system())
	discord_rpc.refresh()
