# Modciv — 4X Empire Strategy (Godot 4)

Offline turn-based hex 4X strategy game built on **Godot 4.4+ (Typed GDScript)** with a strictly headless simulation core, **100% total-conversion & granular-overhaul JSON modding**, a declarative **Abilities ("Uniques") DSL**, and **zero-permission Android SAF `.zip` mod import**.

## Quick Start

1. Open `/home/antigravity/modciv/project.godot` in **Godot 4.4+**.
2. Press **Play (F5)** to launch `MainMenu` (`res://src/ui/main_menu.tscn`).
3. Click **Mods Manager & ZIP Import** to:
   - Play the default **Base Empire 4X** (`mods/base_empire/`),
   - Layer the **New World Trade & Colonies** extension mod (`mods/example_colony_trade/`),
   - Toggle the **Star Frontiers** Sci-Fi Total Conversion (`mods/example_star_frontiers/`) to overhaul every single yield, species, terrain, mapgen profile, Starbase, ship, technology, victory, and UI theme, OR
   - Import your own `.zip` / `.modciv` archive via Android SAF / Desktop file picker.

## Run Automated Headless Tests

```bash
godot4 --headless --path /home/antigravity/modciv --script res://tests/run_tests.gd
```

## Full-Overhaul Modding Architecture

- **Everything Is Data-Driven:** `yields.json`, `species.json`, `city_types.json`, `terrains.json`, `features.json`, `resources.json`, `goods.json`, `improvements.json`, `units.json`, `buildings.json`, `promotions.json`, `policies.json`, `technologies.json`, `eras.json`, `nations.json`, `victories.json`, `map_gen.json`, `theme.json`, and `assets/`.
- **Granular Patching & Total Conversions:** Extension mods can patch any stat with `_add`, `_mul`, `_min`, `_max`, `_append`, `_remove_items`, or `_replace`; `"type": "total_conversion"` cleanly replaces the entire game.
- **Play-Store Compliant:** Zero storage permissions on Android (native SAF `FileDialog`) and strict blocking of executable/script files (`.gd`, `.pck`, `.dex`, `.so`, `.jar`, etc.), Zip Slip, and Zip Bombs.

See [docs/ARCHITECTURE_AND_MOD_SCHEMA.md](docs/ARCHITECTURE_AND_MOD_SCHEMA.md) for the complete schema and Abilities DSL guide.
