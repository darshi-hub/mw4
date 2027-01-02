# MW4: BREACH // BODYCAM

A hyperrealistic bodycam tactical CQB first-person shooter built in **Godot 4.8** (`GL Compatibility` / WebGL2), featuring real scanned **CC0 photogrammetry PBR textures** from ambientCG, custom **procedural `.glb` weapons & tactical operators**, synthesized layered combat audio, and a custom **AXON-style bodycam lens post-processing shader**.

> **Live Web Export**: Exported single-threaded HTML5/WebGL2 build files will be published under [`docs/`](docs/) (ready for GitHub Pages with no COOP/COEP headers required).

## Features
- **Hyperrealistic Bodycam Optics (`bodycam_post.gdshader`)**: Wide-angle fisheye barrel distortion, dynamic radial chromatic aberration, CMOS high-ISO grain (shadow-boosted), lens dirt/rain smudges, ACES filmic gritty military color grading, micro-bloom, auto-exposure adaptation when moving between daylight courtyard and dark warehouse interiors, suppression tunnel vision, and flashbang white-out.
- **Chest-Rig Tactical Controller**: Lower shoulder/chest bodycam mounting, organic head/chest bob, `Q`/`E` corner leaning with horizon roll, crouch/sprint inertia, landing impact shake, suppression flinch, and CQB wall-clearance barrel tuck.
- **Weapons & Attachments**:
  - **M4A1 SOPMOD Block III** (5.56x45mm): Holographic EOTech optic with real aligned reticle, reciprocating bolt, detachable PMAG reload animations, spinning brass shell ejection, green raycast laser (`L`), SureFire shadow-casting flashlight (`F`), selectable `AUTO`/`SEMI` (`V`), and toggleable suppressor (`U`).
  - **M17 P320 Tactical Sidearm** (9x19mm): Coyote frame, reciprocating slide with lock-back on empty, micro red-dot sight, compact weapon light.
  - **M84 Stun / Flashbang (`G`)**: Bouncing physics projectile, concussive light flash, ear-ringing tinnitus audio ducking, scorch decal, and AI stun.
- **Operation: Concrete Dawn**:
  - **Zone A — Rain-Slicked Courtyard**: Wet asphalt puddle reflections, shipping containers, Jersey barriers, sandbags, oil drums, floodlight masts, falling rain streaks.
  - **Zone B — Breached Warehouse**: Brick/concrete bays, broken skylight volumetric god-rays, flickering fluorescent tubes, mezzanine steel walkway, drifting dust motes.
  - **Zone C — Security Command Room**: Emergency red beacon and ruggedized Intel Laptop decryption objective.
  - **Zone D — Extraction LZ**: Billowing green smoke flare pad with final ambush.
- **Tactical Enemy AI**: Articulated PMC operators with limb-aware hitboxes (`head` / `torso` / `limb`), line-of-sight combat, gunfire hearing radius, cover strafing, suppression bursts, tracers, supersonic bullet whiz, reload state, flashbang stun, and collapse animations.
- **Procedural Combat Audio**: 35 synthesized 44.1 kHz WAV assets covering supersonic muzzle cracks with CQB concrete reverb tails, suppressed puffs, brass clinks, reload foley, wet footsteps, surface impacts, seamless rain ambience, radio chirps, heartbeat pulse, and tinnitus.
- **Mobile & Multi-Touch Controls**: Auto-detected on Android, iOS, and touchscreens (plus a manual `TOUCH: ON/OFF` toggle). Includes a left virtual joystick (push far forward to sprint), right-side drag-to-aim look pad, `FIRE`, `ADS` toggle, `RLD`, `JMP`, `CRH` toggle, `Q`/`E` lean buttons, `M84` flashbang, `SWAP` weapon button, and a compact `FL`/`LSR`/`SUP`/`MOD` attachment strip.

## Controls
| Key | Action |
|---|---|
| `WASD` / Arrows | Move |
| `Mouse` | Aim (Free-aim weapon lag) |
| `RMB` | Aim Down Sights (ADS) |
| `LMB` | Fire |
| `Q` / `E` | Lean Left / Right |
| `Shift` | Sprint |
| `C` / `Ctrl` | Crouch |
| `Space` | Jump |
| `R` | Reload |
| `1` / `2` | M4A1 SOPMOD / M17 Sidearm |
| `G` | Throw M84 Flashbang |
| `F` | Toggle Flashlight |
| `L` | Toggle Tactical Laser |
| `V` | Toggle Fire Mode (`AUTO`/`SEMI`) |
| `U` | Toggle Suppressor |
| `Esc` / `Tab` | Pause |

## Project Structure
- `godot_project/` — Complete Godot 4.8 source project (`scenes/`, `scripts/`, `shaders/`, `assets/`).
- `docs/` — Exported single-threaded HTML5/WebGL2 build (published after verification).

## Opening Locally
Open `godot_project/project.godot` in **Godot 4.8+** and press **F5**.
