# Modciv — Offline Hex 4X Empire Strategy (`v0.4.4-beta`)

**Modciv** is an offline-first, turn-based hex 4X strategy game built in **Godot 4.7.2 (Typed GDScript)** for **Android** and **Desktop (Windows / Linux / macOS)** featuring a hand-inked cartographer's aesthetic, a strictly headless simulation core, **100% data-driven total-conversion & granular-patch JSON modding**, a declarative **Abilities ("Uniques") DSL**, and **zero-permission Android SAF `.zip` mod import** with live loading feedback.

---

## Quick Start

### Android (Signed APK)
1. Download the latest signed **`Modciv-v0.4.4-beta.apk`** from [GitHub Releases](https://github.com/The-SCI/modciv/releases).
2. Install on Android (`arm64-v8a` / `armeabi-v7a`, `VIBRATE` permission only — zero storage or network permissions).
3. Existing `v0.2.4-alpha` through `v0.4.3-beta` installs upgrade in-place without losing saves, Hall of Fame records, or unlocked Event Chronicles.

### Windows Laptop / Desktop (`play_modciv.bat`)
1. Clone this repository and double-click **[`play_modciv.bat`](play_modciv.bat)** at the project root.
2. The launcher automatically locates (or downloads portable) **Godot 4.7.2** and lets you pick:
   - **1280×720** Laptop / Desktop window
   - **1280×580** Android 20:9 ultrawide preview
   - Fullscreen, Godot Editor, Automated Test Suite, or 1-click `git pull` update

### Linux / macOS / Godot Editor
```bash
godot4 --path /path/to/modciv
```
Or open `project.godot` in **Godot 4.7.2+** and press **F5**.

---

## Controls & Desktop Keyboard Shortcuts

Modciv supports full **Android touch** (1-finger pan, 2-finger pinch zoom, tap cycling through stacked units/cities, `0.55s` press-and-hold tooltips) **and** native **Desktop / Laptop** ergonomics:

| Input | Action |
| :--- | :--- |
| **`W` `A` `S` `D`** / **Arrow Keys** | Smooth map camera panning across the spherical X+Y world (hold **`Shift`** to sprint) |
| **Mouse Drag** / **Scroll Wheel** / **`+` `-`** | Pan map & smooth 4-tier semantic zoom (`Atlas` ↔ `Operational` ↔ `Tactical` ↔ `City Grandeur`) |
| **Mouse Hover (`0.25s`)** / **Touch Hold (`0.55s`)** | Non-blocking desktop hover tooltips / click-safe touch tooltips |
| **`Space`** / **`Enter`** | Trigger Smart Action FAB (Event → Tech → Policy → Idle City → Ready Unit → End Turn) |
| **`Tab`** | Cycle through ready units |
| **`C`** | Center camera on selected unit/city (or Capital) |
| **`F`** / **`E`** / **`Z`** / **`K` (`.`)** | Selected unit: Fortify toggle / Auto-Explore toggle / Sleep toggle / Skip turn |
| **`T`** / **`P`** / **`M`** | Toggle Imperial Folio Tech Tree / Policy Tree / Rectangular Minimap |
| **`Esc`** | Close modal / collapse drawer / clear selection / open System Menu |

---

## Core Gameplay Highlights (`base_empire`)

- **Spherical World & Hand-Inked Atlas:** Seamless X+Y spherical world wrap, 3-variant hand-inked watercolor/gouache terrains, rivers, roads, 4-tier semantic zoom (down to 19-sub-hex City Grandeur precincts), numbered waypoint turn medallions, burning siege plumes, 8 terrain-aware **Natural Wonders**, Ancient Ruins, and Raider Camps.
- **Tactical Armies, Wartime Caravan Raiding & City Warfare:** Stackable combined-arms armies (`2 → 4` capacity), Tier I–III unit promotions, encirclement sieges with defender hit-flash & breach shockwaves, live plunderable hostile Trade Caravans, a 4-tier **City Offensive Artillery** building path (*Archer Watchtower*, *Ballista Bastion*, *Trebuchet Keep*, *Artillery Battery*), and **6 hand-inked Great Heroes** with bespoke arrival dilemmas, passive auras, and unique active powers.
- **Mid-to-Late Game Depth — Royal Covert Ops, Council of Sovereigns & Global Crises:** Deploy Royal Agents into met rival capitals (*Gather Intel*, *Steal Eureka*, *Sabotage Defenses*, *Incite Unrest*), vote every 14 turns on 12-turn **Council of Sovereigns** global Decrees (weighted by Suzerain City-States & Golden Ages), and weather Turn-42+ **Global Crises** (*Great Plague*, *Crimson Raider Horde*, *Imperial Tax Revolt*).
- **Deep Anti-Tedium Empire Management:** Decluttered **Manage City** half-sheet with build-first cards, 1-tap quick-queue with `x1/x2/x3` badges and non-blocking left-map toasts, collapsible Focus/Governor/Template drawer, **6-personality tech-gated Governors**, **P1/P2/P3 tech-gated Auto-Workers** (strictly inside borders), City Rally Points, and Army Waypoints.
- **Imperial Folio Trees, Translucent Parchment Dilemmas, Post-Match Chronicle & Hall of Fame:** Zoomable fire-aged parchment **Tech Tree** (`31` techs, `19` Eurekas) and **Policy Tree** (`23` policies), **66 collectible full-screen diagonal-split moral dilemmas** with translucent woodcut backdrops and deckled parchment option cards, a 3-tab **Post-Match Chronicle** (Proclamation + vellum **Empire Graphs** + animated **Border Ownership Timelapse**), and a persistent **Hall of Fame** inside the Main Menu Royal Archives.
- **4 Curated 1-Tap Scenarios & In-Game Custom Civilization Studio:** Jump straight into *Shattered Archipelago*, *Siege of the Iron Pass*, *The Golden Metropolis*, or *Twilight of Empires* from Match Setup's `Scenarios` tab, or craft your own playable Civilization in **Mods → ⚒ Create Civ** as a validated data-only Extension mod in `user://mods/`.
- **Living Diplomacy & Tactical AI:** `8` playable civilizations with unique leaders & agendas, `8` **Independent City-States** with unique personalities, 24 pop-wise city sprites, and Suzerain landmark buildings; Truces, Open Borders, Research & Defensive Pacts, Tributary Vassalage, Active AI Surrender Offers, Anti-Runaway Coalitions, and a fog-honest tactical AI (`Novice`, `Standard`, `Tactical`, plus 6 difficulty presets including **Adaptive**).

---

## Modular Architecture & 100% Data-Driven Modding

- **Headless Simulation Core (`src/core/`):** Strictly decoupled from Godot UI/rendering. Command execution delegates from the slim [`CommandProcessor`](src/core/command_processor.gd) facade into focused domain modules under `src/core/processors/` (`CombatProcessor`, `CityProcessor`, `DiplomacyProcessor`, `EventProcessor`, `TurnProcessor`, `EspionageCouncilProcessor`), alongside [`ScenarioCatalog`](src/core/scenario_catalog.gd), [`AIController`](src/core/ai_controller.gd), [`CombatResolver`](src/core/combat_resolver.gd), [`WorldSystems`](src/core/world_systems.gd), and [`AbilitiesDSL`](src/core/abilities_dsl.gd).
- **Modular Map & HUD Layers:** [`HexMapView`](src/render/hex_map_view.gd) delegates City Grandeur precincts to [`MapCityGrandeur`](src/render/map_city_grandeur.gd) and banners/VFX/lenses to [`MapBannerRenderer`](src/render/map_banner_renderer.gd); [`GameHUD`](src/ui/game_hud.gd) delegates modals to `src/ui/hud/` (`HudCity`, `HudTechPolicy`, `HudDrawer`, `HudDiplomacy`, `HudModalLayout`, `E4DilemmaStage`, `CampaignChronicleView`).
- **Bundled Mods (`mods/`):**
  - `mods/base_empire/` — Full hand-inked historical/fantasy 4X ruleset (`26` JSONs, `399` bespoke assets).
  - `mods/example_colony_trade/` — Extension mod layering New World colonial goods, hidden-nationality Privateers, and Home Market trading via `_add`/`_mul`/`_append`/`_replace` patches.
  - `mods/example_star_frontiers/` — Complete Sci-Fi Total Conversion replacing yields, species, terrain, Starbases, ships, technologies, victories, and theme with zero base-empire leakage.
- **Play-Store Safe ZIP Import:** Native Android SAF / Desktop picker with Zip-Slip, Zip-Bomb, and executable-file blocking, plus live Mod Validator and Mod-Pinned Saves.

See [`docs/ARCHITECTURE_AND_MOD_SCHEMA.md`](docs/ARCHITECTURE_AND_MOD_SCHEMA.md) for the complete modding schema and Abilities DSL reference.

---

## Automated Verification & QA Suites

```bash
# 1. Import resources & register global script classes
godot4 --headless --path . --import --quit

# 2. Run all 5 modular headless test suites (529 assertions, 0 stderr bytes)
godot4 --headless --path . --script res://tests/run_tests.gd

# Run a single suite quickly (core_4x | ui_and_hud | v03_waves | v03_depth | v04_beta)
godot4 --headless --path . --script res://tests/run_tests.gd -- --suite=v04_beta

# 3. Run the 5-seed 100-Turn AI Balance Simulation + Archipelago + Mod Smokes
godot4 --headless --path . --script res://tests/sim/run_ai_sim.gd

# 4. Run Dual-Resolution Visual QA (1280x580 phone & 1280x720 laptop under xvfb)
MODCIV_VISUAL_QA_DIR=/tmp/modciv_qa_phone xvfb-run -a -s "-screen 0 1280x580x24" \
  godot4 --audio-driver Dummy --rendering-driver opengl3 --windowed --resolution 1280x580 --path . --script res://tests/visual/run_visual_qa.gd
MODCIV_VISUAL_QA_DIR=/tmp/modciv_qa_laptop xvfb-run -a -s "-screen 0 1280x720x24" \
  godot4 --audio-driver Dummy --rendering-driver opengl3 --windowed --resolution 1280x720 --path . --script res://tests/visual/run_visual_qa.gd
```
