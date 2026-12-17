extends Node

const MOBILE_SCANLINES_SHADER_PATH: String = "res://Shaders/CRT_mobile_scanlines.gdshader"
const META_PC_CRT_SHADER: StringName = &"_pc_crt_shader"

var _mobile_scanlines_shader: Shader = null


func _get_mobile_scanlines_shader() -> Shader:
	if _mobile_scanlines_shader == null:
		_mobile_scanlines_shader = ResourceLoader.load(
				MOBILE_SCANLINES_SHADER_PATH, "Shader") as Shader
	return _mobile_scanlines_shader


func update_crt_shader_quality(mat: ShaderMaterial) -> void:
	if not is_instance_valid(mat):
		return

	# Mobile: swap to the ultra-lightweight 1-tap nearest scanlines shader (preserves
	# each scene's brightness, scanlines, and vignette with zero warp/roll/noise/sin/pow).
	# PC keeps CRT.gdshader untouched.
	if GameManager.mobile_mode_active or OS.has_feature("mobile"):
		var mobile_shader: Shader = _get_mobile_scanlines_shader()
		if mobile_shader != null and mat.shader != mobile_shader:
			if mat.shader != null and not mat.has_meta(META_PC_CRT_SHADER):
				mat.set_meta(META_PC_CRT_SHADER, mat.shader)
			mat.shader = mobile_shader
		mat.set_shader_parameter("aberration", 0.0)
		return

	# Restore PC CRT shader if mobile mode was toggled off in the same session.
	if mat.has_meta(META_PC_CRT_SHADER):
		var pc_shader: Shader = mat.get_meta(META_PC_CRT_SHADER) as Shader
		if pc_shader != null and mat.shader != pc_shader:
			mat.shader = pc_shader

	# High Quality Base Settings
	mat.set_shader_parameter("aberration", 0.02)
	mat.set_shader_parameter("distort_intensity", 0.02)
	mat.set_shader_parameter("static_noise_intensity", 0.01)

	if OS.has_feature("web") or GameManager.force_web_mode:
		mat.set_shader_parameter("low_quality", true)
		mat.set_shader_parameter("roll", false)
	else:
		# On PC
		if GameManager.pc_optimize_shaders:
			# Player toggled optimization on: use lightweight CRT path
			mat.set_shader_parameter("low_quality", true)
			mat.set_shader_parameter("roll", false)
		else:
			# Default / High Quality (the roll can be turned off in the menu settings):
			mat.set_shader_parameter("low_quality", false)
			mat.set_shader_parameter("roll", GameManager.crt_roll_enabled)

## Whether the CRT roll can play at all: the lightweight paths (mobile, web, PC shader
## optimization) always turn it off, whatever GameManager.crt_roll_enabled says.
func is_roll_supported() -> bool:
	if GameManager.mobile_mode_active or OS.has_feature("web") or GameManager.force_web_mode:
		return false
	return not GameManager.pc_optimize_shaders

## Re-applies the CRT settings to every CRT shader of the open scene (the settings panel
## calls it after a change, so the arena or menu updates without reloading).
func refresh_current_scene() -> void:
	_apply_to_scene(get_tree().current_scene)

func _ready():
	get_tree().node_added.connect(_on_node_added)
	call_deferred("_apply_to_scene", get_tree().current_scene)

func _on_node_added(node: Node) -> void:
	if node.get_parent() == get_tree().root:
		call_deferred("_apply_to_scene", node)

func _apply_to_scene(scene: Node) -> void:
	if not is_instance_valid(scene):
		return
	for node in scene.find_children("*", "CanvasItem", true, false):
		if node.material is ShaderMaterial:
			var mat = node.material as ShaderMaterial
			var shader = mat.shader
			if shader != null and shader.resource_path.contains("CRT"):
				update_crt_shader_quality(mat)
				
				# Hide completely on mobile if retro_shader_active is false
				if GameManager.mobile_mode_active and not GameManager.retro_shader_active:
					node.visible = false
				else:
					node.visible = true
