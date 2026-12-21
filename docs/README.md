# ADVAD

![Banner](../Images/ADVADLOGODEF.png)

![Arena 01 Gameplay](../Images/arena-01.jpg)
![Combat in Arena 03](../Images/combat.jpg)
![Ship Selector](../Images/ship-selector.jpg)
![The Shop](../Images/shop.jpg)
![Secret Holo Feed](../Images/holo-feed.jpg)

Advad is a fast-paced 2D space shooter game prototype developed with the Godot 4.5 / 4.6 engine. Pilot your ship through dangerous asteroid fields and confront enemies as you dodge, shoot, and survive to achieve the highest score.

## Key Features

- **Dynamic Movement:** Control your ship with an acceleration and friction-based movement system.
- **Shooting and Combat:** Engage in combat against waves of enemies and obstacles.
- **Dash Mechanic:** Evade dangers with a quick boost that makes you invulnerable for a short period.
- **Ship Selection:** Choose from 20 different ship designs to customize your experience.
- **Visual Effects:** Enjoy particle effects, explosions, and a CRT shader that gives it a retro touch.
- **Scoring System:** Compete for the highest score.
- **Discord Support:** Integration with Discord RPC to display your game status.

## How to Play

### Controls

- **Movement:** `W`, `A`, `S`, `D` or `Arrow Keys`
- **Shoot:** `Spacebar`
- **Dash (Boost):** `E`
- **Pause:** `Escape`
- **Skip Cutscenes:** `Enter`

## Game Flow and Pipeline

The game flow is designed as a fast-paced arcade loop focused on progression through phases of increasing difficulty.

1.  **Start and Main Menu (`main_menu.tscn`):**
	*   The game begins in the main menu.
	*   The player can start a game, go to the ship selection screen (`skin_selector.tscn`), view credits, or exit.
	*   The selected ship is stored globally in the `GameManager` singleton.

2.  **Starting the Game:**
	*   Upon pressing "Play", the game state is reset via `GameManager.reset_game_state()`, setting the score to 0 and the initial phase to 1.
	*   The main game scene (`main.tscn`) is loaded.

3.  **Gameplay Loop (`main.tscn` and `PhaseManager`):**
	*   Progression is controlled by the `PhaseManager` node.
	*   At the start, `PhaseManager` initiates the phase stored in `GameManager.phase_to_start`.
	*   Each phase has two conditions: a **score objective** and a **time limit**.
	*   Difficulty (enemy speed and quantity) adjusts dynamically at the beginning of each phase.

4.  **Progression and Retries:**
	*   **Phase Success:** If the player reaches the required score within the time limit, the phase is successfully completed. `PhaseManager` increments the phase counter in `GameManager` and immediately starts the next phase, increasing difficulty without reloading the scene.
	*   **Failure (Time or Death):**
		*   If time runs out or the player dies, the game scene is reloaded (`get_tree().reload_current_scene()`).
		*   Since the phase was not completed, the `phase_to_start` value in `GameManager` is not incremented.
		*   This causes the player to **retry the same phase** from the beginning, creating a fast and challenging game loop.

5.  **Victory:**
	*   After successfully completing the last phase, `PhaseManager` stops enemy generation and removes a barrier in the level, indicating that the player has won the arena.

## Project Structure

The project is organized into the following main folders:

-   **`/Scenes`**: Contains all game scenes, such as the main menu, levels, and individual components (player, enemies, asteroids).
-   **`/Scripts`**: Houses all GDScript scripts that control the game's logic.
-   **`/Assets`**: Includes all artistic and audio resources, such as sprites, fonts, and sound effects.
-   **`/Autoloads`**: Contains singleton node scripts that manage the global game state, such as `GameManager.gd`.
-   **`/addons`**: Stores third-party plugins used in the project, such as Discord integration and a Kanban task system.
-   **`project.godot`**: The main Godot project configuration file.

### Key Scripts

-   **`GameManager.gd`**: Manages the global game state, including score, ship selection, and pause status. It is crucial for maintaining progression between scenes.
-   **`PhaseManager.gd`**: Controls the main game loop, managing phases, difficulty, score objectives, and time limits.
-   **`main.gd`**: Controls the logic of the main game scene, player death, and visual effects.
-   **`player.gd`**: Defines the player's behavior, including movement, shooting, and the dash mechanic.

## Web Export Architecture & Performance

ADVAD features a web (HTML5) export that runs entirely within the browser. However, due to WebAssembly and Godot 4 export limitations, the web version operates in **Single-Threaded Mode**.

### Why is performance lower on Web?
Unlike the native desktop builds (Windows/Linux) which utilize Godot's multithreading capabilities to dispatch rendering, physics, and scripting across multiple CPU cores, the web version forces all engine subsystems to run sequentially on a single browser thread. 
This hardware bottleneck, combined with the browser's execution overhead and WebGL2 limitations (compared to native Vulkan), results in significantly fewer system resources being available. Heavy GPU tasks, particularly complex pixel shaders and high-density particle systems, can severely impact framerates.

### How we mitigate this (The `web_optimizer` Autoload)
To ensure the game remains fast and responsive on browsers without maintaining two separate codebases, we implemented a dynamic degradation system via `Autoloads/web_optimizer.gd`.

1. **Environment Detection:** Upon game initialization, the engine detects if the environment is a browser (`OS.has_feature("web")`).
2. **Automated Shader Fallbacks:** The `web_optimizer.gd` singleton connects to the SceneTree's `node_added` signal. Every time a new scene loads, it recursively scans all `CanvasItem` nodes.
3. **Low-Quality Flags:** If it detects a `ShaderMaterial` utilizing our heavy `CRT.gdshader`, it dynamically forces the `low_quality = true` parameter.
4. **Shader Branching:** Inside the shader, this flag disables the most expensive mathematical operations (like multi-layered `sin()` film-grain noise), reducing the GPU instruction count per pixel drastically while preserving the core aesthetic.
5. **Zero Desktop Overhead:** If the game is running natively, `web_optimizer.gd` immediately calls `queue_free()` on itself during `_ready()`, ensuring absolutely zero overhead or recursive tree-scanning for desktop players.

## Mobile Export Architecture & Optimization

When compiling for Android or iOS, ADVAD encounters specific hardware quirks regarding touch inputs, extremely high-resolution displays, high-refresh-rate screens (e.g., 90Hz or 120Hz), and modern Ultrawide aspect ratios (20:9 or 21:9).

### How we mitigate this (The `MobileOptimizer` Autoload)
To ensure the mobile experience remains smooth and responsive without draining the device's battery, we use the `Autoloads/mobile_optimizer.gd` singleton:

1. **Environment Detection:** Upon startup, it checks if `OS.get_name()` is "Android" or "iOS". If so, it automatically forces `GameManager.mobile_mode_active = true`, initializing the Virtual Joystick on the HUD.
2. **Frame Pacing & FPS Capping:** On modern phones with 90Hz+ screens, running Godot's physics and rendering loops unrestrained can cause severe frame pacing issues. The game may run at irregular rates like 70-80 FPS, which leads to desynced frame intervals and noticeable micro-stuttering during virtual joystick movement. To fix this, the optimizer strictly limits the engine to 60 FPS (`Engine.max_fps = 60`), stabilizing the physics interpolation and ensuring smooth touch movement.
3. **Automated Extreme Shader Downgrades:** It hooks into the `node_added` signal to dynamically inject the `low_quality = true` parameter into any active CRT `ShaderMaterial`. Inside the shader itself, the mobile execution path entirely disables `SCREEN_TEXTURE` mipmapping (`filter_linear_mipmap`), completely skips the drawing math for CRT scanlines and grilles, and replaces heavy trigonometric/exponential math (`smoothstep`, `pow`) with lightweight hardware equivalents (`step`, `clamp`).
4. **Wake Lock:** Forces `DisplayServer.screen_set_keep_on(true)` to prevent the device from sleeping when the player holds a single finger on the joystick for extended periods.
5. **Global Particle Optimization:** To prevent Garbage Collection (GC) spikes and visual clutter during intense combat on mobile devices, all particle emitters (asteroids, enemy explosions, lasers, dash trails) dynamically reduce their `lifetime` to 0.4s when mobile mode is active, freeing up memory rapidly.
6. **Death Glitch Fallback:** The player's death sequence triggers a global screen glitch. On PC, this leverages heavy shader noise. On Mobile, it maintains the `low_quality` profile but aggressively sweeps the `aberration` parameter to simulate a crash without dropping frames.
7. **Touch Event Delegation:** Cinematic cutscenes dynamically swap out Keyboard instruction labels for "TAP TO SKIP" and replace `InputEventKey` listeners with `InputEventScreenTouch` delegation.
8. **Constant Rotation Caching:** Heavy mathematical functions like `randf_range()` are often abused inside the `_process` loop, causing them to execute 60+ times per second per entity. We refactored all asteroid generation scripts to cache their rotation speeds inside `_ready()`, drastically reducing CPU math cycles on mobile hardware during intense bullet-hell phases.
9. **Off-Screen Garbage Collection Tuning:** Invisible death zones placed outside the camera are used to delete objects that missed the player, preventing infinite memory leaks. We optimized these zones to strictly execute a silent `queue_free()` command, bypassing the instantiation of expensive particle systems (explosions) that would otherwise tax the mobile GPU while completely hidden from the player's view.

### Dynamic Ultrawide UI Adaptation
The original PC game UI was hardcoded via absolute coordinates for a 520x300 aspect ratio. Instead of maintaining separate `.tscn` layouts for Mobile and PC, we programmed a purely mathematical runtime approach:

1. **Aspect Expansion:** `mobile_optimizer.gd` dynamically changes the window stretch mode to `CONTENT_SCALE_ASPECT_EXPAND` at runtime. This removes the engine's black bars and allows the camera to natively render the expanded ultrawide dimensions on mobile devices.
2. **Mathematical Re-anchoring:** Rather than manually overriding Godot anchors, individual UI scripts (`hud.gd`, `main_menu.gd`, `skin_selector.gd`, and the pause menu) connect to the `size_changed` signal. When the ultrawide expansion happens, a script algorithm calculates the new absolute center (`size / 2.0`) and perfectly shifts all floating elements (Text labels, Resume buttons, Main Menu groupings) using their original relative offsets.
3. **Smart Exclusions:** Certain background elements (like the `SkinPanel` in the skin selector) are excluded from the re-centering algorithm so they naturally stretch across the entire viewport, covering the extra horizontal space without leaving black voids.
4. **Platform Pruning:** Elements irrelevant to mobile devices are dynamically hidden (`hide()`) via code during `_ready` if `mobile_mode_active` is true.

## Memory Management & Object Pooling

To maintain a stable frame rate (especially important in a bullet-hell environment and on lower-end/web platforms), the game uses an **Object Pooling** pattern for high-frequency objects, most notably the enemy lasers.

### How it works (`Autoloads/enemy_laser_pool.gd`)
Instead of calling `instantiate()` every time an enemy fires and `queue_free()` every time a laser hits a wall or player, the game uses a pre-allocated pool:
1. **Pre-warming:** During startup (`_ready`), the `enemy_laser_pool.gd` singleton instantiates a set number of lasers (`PREWARM_COUNT = 40`) and immediately deactivates them, storing them in an `_available` array.
2. **Acquisition:** When an enemy shoots, it calls `EnemyLaserPool.acquire()`. The pool pops an inactive laser from the array, moves it to the desired position, and calls `activate()` on it. If the pool is empty, it dynamically instantiates a new one to prevent breaking the game.
3. **Deactivation & Recycling:** In the `enemy_laser.gd` script, when a bullet hits an object, it triggers `EnemyLaserPool.release(self)` instead of destroying itself. The `activate()` and `deactivate()` methods toggle the physics processing (`set_physics_process`), collision monitoring, and visibility. The pool then pushes the bullet back into the `_available` array for reuse.

### Why is this important?
- **Prevents GC Spikes:** Continuously creating and deleting nodes forces the engine's memory allocator to work overtime. In Godot, frequent `queue_free()` calls during intense combat can trigger garbage collection spikes, causing micro-stutters.
- **CPU Efficiency:** Toggling a node's physics processing boolean (`set_physics_process(false)`) is magnitudes faster than removing it from the SceneTree and parsing a new PackedScene from disk/memory.

## Development

If you are setting up the project for development and contributing to the AI integrations, you will need to configure the Model Context Protocol (MCP) connection via the `godot-ai` plugin.

### Prerequisites
- **Godot 4.5+** (4.6 Engine Version)
- **uv** (for the Python server dependencies)
- **An MCP client** (Claude Code | Codex | Antigravity)

### Installing `uv`
We use `uv` to manage the Python dependencies required for the MCP connection. You can install it using the standalone scripts or your preferred package manager:

**Standalone Installers:**
- **macOS / Linux:** `curl -LsSf https://astral.sh/uv/install.sh | sh`
- **Windows (PowerShell):** `powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"`

**Package Managers:**
- **Arch:** `sudo pacman -S uv`
- **Debian / Ubuntu:** `sudo apt install uv`
- **Fedora:** `sudo dnf install uv`
- **macOS (Homebrew):** `brew install uv`

### Installing the Plugin (From Source)
If the plugin is missing from your local repository or you want to update to the latest version, install it from source:
```bash
git clone https://github.com/hi-godot/godot-ai.git
cp -r godot-ai/plugin/addons/godot_ai your-project/addons/
```

## Generative AI

### My stance

Yes, this project contains AI-generated code. I don't think that's a bad thing at all, and I will ignore any criticism about it that has no real basis.

ADVAD started out being developed entirely without AI, and I can say for sure that I know every part of how it works and every connection that makes the game run.

### How AI was used in ADVAD

- AI was used for parts outside the gameplay core and the base mechanics, such as achievements and skins.
- Every design and architecture decision in the game flow was made and programmed by hand.

### Art

All of the game's pixel art was drawn entirely by hand. The drawings and illustrations may not look very professional, but I preferred to do it this way to keep my vision and the artistic value.

### AI in mods

Modders are completely free to use vibe coding to build their mods. What matters is that you understand what you are doing:

- Understand the code the AI writes for you: what it does and which scenes and scripts it touches.
- Don't just give it vague, general prompts like "add a new boss". Say which scene, script or mechanic you want to change and how it should behave.

## Agent Rules & Boundaries

The following rules apply to any LLM, AI coding assistant, or Agent operating within this repository:
1. **No Git Commands:** Agents are strictly prohibited from executing Git commands (commit, push, pull, etc.). Version control is exclusively managed by the developer.
2. **Ask Permission for Commands:** Agents must ALWAYS ask for explicit permission before executing ANY terminal command on the system.
3. **No Unauthorized Scripting:** Agents must ask for permission before creating or running any Python scripts, utility scripts, or node search scripts.

## Credits

-   **Development and Design:** ANGELUS11 and Cro128
-   **Music by:** [Psychronic Games](https://pixabay.com/es/users/psychronic-13092015/)
-   **Engine:** [Godot Engine](https://godotengine.org/)

## License

Copyright (C) 2024-2026 ANGELUS11 and Cro128

This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License along with this program. If not, see <https://www.gnu.org/licenses/>. The full text is in the `LICENSE` file.

The **source code** is GPL v3. The **original assets** (art, sprites, sound and music made for ADVAD) are licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/): see `LICENSE-ASSETS.md`.

**Mods and community content are welcome.** You may use this source code and the game's original assets for any kind of mod, fan game, translation, video or other community content, as long as it is **not for profit** (no selling it, no paid or paywalled downloads). Credit "ADVAD by ANGELUS11 and Cro128" and share your changes under the same licenses. For commercial use of the assets, the names or the logos, ask the authors first.

Third-party assets and code keep their own licenses: the plugins in `addons/` (each with its own license), the music (Pixabay Content License) and the other assets credited in the game's credits.
