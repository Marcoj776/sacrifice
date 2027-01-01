# Sacrifice

A **3D third-person real-time strategy (RTS)** prototype with magic, soul harvesting, mana fountains, and army-building mechanics — built with **Godot 4.8** and strictly-typed **GDScript**.

## Live Phone Demo

Play the single-threaded WebGL2 greybox prototype right from your phone or desktop browser:

- **https://marcoj776.github.io/sacrifice/**

> Works on mobile Safari / Chrome (landscape or portrait) with zero server setup.

## Implemented Core Mechanics

- **Third-Person Wizard & Camera:** Smooth orbital third-person camera with a soft-locking ground aim reticle so casting feels effortless on touchscreens.
- **Magic Spells:**
  - **Arcane Bolt** (`10 MP`) — fast directed energy projectile.
  - **Fireball Nova** (`25 MP`) — arcing AoE explosion with knockback.
- **Soul Economy:** Scattered neutral **Soul Orbs** and souls dropped by fallen creatures can be claimed with the **Harvest** beam (`13m` range).
- **Army Building & Orders:** **Summon** greybox warriors (`30 MP + 1 Soul`) and command them in real time with **FOLLOW**, **ATTACK** (marches on enemies & Enemy Altar), or **GUARD** (holds a placed ground ring).
- **Mana Fountains:** 3 capturable midfield obelisks that grant `+5 Mana/s` each while held.
- **Rival Enemy Wizard & Objective:** Crimson AI wizard harvests souls, summons guards, fires bolts, and defends the **Enemy Altar**. Shatter the Enemy Altar to win!

## Controls

### Mobile (Touch)
- **Left virtual joystick:** Move your wizard.
- **Drag anywhere on empty screen:** Rotate the third-person camera.
- **Bottom-right buttons:** `BOLT`, `NOVA` (Fireball AoE), `HARVEST` (glows bright gold when a soul is in range), `SUMMON`.
- **Bottom-center strip:** `FOLLOW`, `ATTACK`, `GUARD`.
- **Top-right:** `?` Controls overlay / `RST` Restart match.

### PC (Keyboard & Mouse)
- `WASD` / Arrow keys: Move
- `Q` / `E` or **Right-Click Drag:** Rotate camera
- `1` / **Left-Click:** Arcane Bolt
- `2`: Fireball Nova
- `3`: Summon Warrior
- `4` / `F`: Harvest nearest Soul
- `Z` / `X` / `C`: Army **Follow** / **Attack** / **Guard**

## Project Structure

```text
sacrifice/
├── project.godot
├── export_presets.cfg          # Single-threaded WebGL2 preset (no COOP/COEP needed)
├── shaders/
│   └── arena_grid.gdshader     # Procedural greybox stone grid floor
├── scenes/
│   ├── main.tscn
│   ├── entities/               # wizard, enemy_wizard, creature, soul, altar, mana_fountain
│   ├── spells/                 # arcane_bolt, fireball
│   └── ui/                     # hud
├── scripts/
│   ├── core/                   # game_constants.gd, game_manager.gd
│   ├── data/                   # spell_data.gd, unit_data.gd (Resources)
│   ├── entities/               # wizard, enemy AI, creature AI, altar, fountain, soul
│   ├── spells/                 # arcane_bolt, fireball, procedural VFX burst
│   ├── ui/                     # virtual_joystick.gd, hud_controller.gd
│   └── deploy-web.sh
└── tests/
    └── run_headless_tests.gd   # Automated SceneTree gameplay tests
```

## Opening Locally in Godot 4.8

1. Install **Godot 4.8** (standard GDScript build — no .NET needed).
2. Clone this repo:
   ```bash
   git clone https://github.com/Marcoj776/sacrifice.git
   ```
3. Open `project.godot` in Godot and press **F5**.

## Headless Validation & Web Export

Run the automated gameplay tests from the command line:

```bash
godot --headless --path . --import
godot --headless --path . -s res://tests/run_headless_tests.gd
```

Rebuild the WebGL2 demo (with Godot `4.8.stable` Web export templates installed):

```bash
chmod +x scripts/deploy-web.sh
./scripts/deploy-web.sh
```
