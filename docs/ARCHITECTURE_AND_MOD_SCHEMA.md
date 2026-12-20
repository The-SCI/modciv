# Modciv — Full-Overhaul Architecture & JSON Mod Schema

> **Brand:** `Modciv` | **Play Store Title:** `Modciv: 4X Empire Strategy`  
> **Engine:** Godot 4.4+ (Typed GDScript, GL Compatibility renderer)  
> **Modding Philosophy:** **100% Data-Driven & Total-Conversion Ready.** Every game rule—yields, species, civilizations, unit stats, city tiers & combat, terrains, features, resources, goods, improvements, buildings, promotions, policies, technologies, eras, victory conditions, map generation, and UI theme/terminology—is loaded from JSON + static assets via `ModManager`.

---

## 1. Overhaul Capabilities (What Any Mod Can Replace or Patch)

| File | What It Overhauls |
|---|---|
| `mod.json` | Manifest (`id`, `name`, `version`, `schema_version: 1`, `type`: `"base"` \| `"extension"` \| `"total_conversion"`, `dependencies`, `conflicts`, `load_order`) |
| `config.json` | Global formulas: growth curves, starting treasury, `xp_per_level`, `default_city_type_id`, `capital_building_id`, `enabled_mechanics` (`home_market`, `goods_chains`, `embarkation_tech`, `deep_water_tech`) |
| `yields.json` | Define, rename, or add arbitrary yields (e.g. `food`/`gold`/`science` → `biomass`/`credits`/`research`/`energy`/`mana`), map roles (`growth`, `production`, `currency`, `research`, `expansion`, `custom`), pop upkeep, and top-bar visibility |
| `species.json` | Species / Races: `growth_yield_id` override (e.g. Synthetics grow on `energy`), `pop_upkeep`, `preferred_terrains`, `habitable_terrains`, `default_city_type_id`, `base_unit_stat_mods` (`strength_pct`, `max_hp_add`, `moves_add`, `sight_add`), `city_stat_mods`, and DSL `abilities` |
| `city_types.json` | Settlement archetypes (`City`, `Starbase`, `Synthetic Nexus`, `Citadel`): `max_hp`, `base_defense`, `defense_per_pop`, `ranged_strength`, `attack_range`, `border_radius`, `min_distance`, `base_yields`, `abilities` |
| `terrains.json` | Base tiles: `domain`, `passable`, `settleable`, `render_style` (`flat`, `water`, `hills`, `mountain`, `space`, `nebula`), `move_cost`, `defense_bonus`, `color`, `yields`, `abilities` |
| `features.json` | Tile overlays (`forest`, `jungle`, `asteroid_field`, `ion_storm`) |
| `resources.json` | Strategic, luxury, and bonus map resources (`wheat`, `iron`, `helium3`, `dark_matter`) |
| `goods.json` | Trade & crafting chains (`raw` → `refined`, `base_buy_price`, `base_sell_price`) |
| `improvements.json` | Worker-built tile improvements (`farm`, `sugar_plantation`, `plasma_harvester`, `hyper_relay`) with optional `produces_good` |
| `units.json` | Every unit stat (`domain`, `role`, `tags`, `cost`, `strength`, `ranged_strength`, `range`, `moves`, `sight`, `cargo_capacity`, `required_tech`, `symbol`, `abilities`) |
| `buildings.json` | Buildings & Wonders (`cost`, `maintenance`, `required_tech`, `yields`, `abilities` such as `city_defense:+8`, `good_conversion`, `city_yield_modifier`) |
| `promotions.json` | Unit XP level-up perks (`required_tags`, `abilities`) |
| `policies.json` | Empire-wide doctrines unlocked with expansion yield (`cost`, `prerequisites`, `abilities`) |
| `technologies.json` | Tech tree graph (`era`, `cost`, `prerequisites`, `abilities`) |
| `eras.json` | Era progression ordering & colors |
| `nations.json` | Civilizations / Star Empires (`leader`, `species_id`, `color`, `city_names`, `starting_units`, `starting_techs`, `abilities`) |
| `victories.json` | Data-driven win conditions: `domination`, `tech_era`, `tech_id`, `building_built`, `yield_threshold`, `turn_limit_score` |
| `map_gen.json` | Procedural map noise settings, `terrain_rules` (elevation/moisture/latitude bands), `adjacency_replacements`, `feature_rules`, `resource_chance`, `start_preferred_domains` |
| `theme.json` | UI `title`, `subtitle`, palette `colors` (`background`, `accent`, `fog_unexplored`, `selection`, `reachable`, `attackable`), and `terms` (`city`, `turn`, `tech`, `policy`, `nation`, `found_city`) |
| `assets/` | Drop-in PNG/WebP/OGG overrides (e.g. `assets/tiles/terrain_<id>.png`, `assets/tiles/feature_<id>.png`) |

---

## 2. Patching & Total Conversion Semantics

### Total Conversions (`"type": "total_conversion"`)
Enabling a Total Conversion (such as the bundled `mods/example_star_frontiers/`) cleanly clears all base collections (`Ruleset.clear_all()`) and replaces every system with zero base-game bleed-through.

### Granular Overhaul Patch Operators (for Extension / Balance Mods)
Any extension mod can tweak any existing unit, building, species, terrain, tech, or config value without duplicating the whole object:

```json
{
  "replace_all": false,
  "remove": ["horseman"],
  "items": [
    {
      "id": "warrior",
      "strength": { "_mul": 1.5, "_add": 2 },
      "cost": { "_add": -5, "_min": 10 },
      "abilities": { "_append": ["combat_bonus:on_terrain=hills:+20%"] }
    }
  ]
}
```
Supported operators:
- `"_add"`, `"_mul"`, `"_min"`, `"_max"` for numeric fields
- `"_append"`, `"_remove_items"` for array fields (like `abilities` or `tags`)
- `"_set"` to force-overwrite a value
- `"_replace": true` on an entry to replace it wholly
- `"replace_all": true` at collection top level to replace an entire collection

---

## 3. Declarative Abilities ("Uniques") DSL

Works on **any** mod-defined yield, terrain, feature, tag, or stat—zero executable code:

- **Flags:** `can_found_city`, `can_build_improvements`, `ignore_terrain_cost`, `can_embark`, `hidden_nationality`, `ocean_capable`, `coastal_only`, `heals_every_turn`, `road_speed`, `impassable`
- **Combat:** `combat_bonus:attacking:+20%`, `combat_bonus:defending:+20%`, `combat_bonus:vs_city:+35%`, `combat_bonus:vs_tag=<tag>:+<N>%`, `combat_bonus:on_terrain=<t>:+<N>%`, `combat_bonus:on_feature=<f>:+<N>%`
- **Dynamic Yields:** `yield_bonus:on_terrain=<t>:+<N>_<yield>`, `yield_bonus:on_feature=<f>:+<N>_<yield>`, `city_yield_modifier:<yield>:+<N>%`, `yield_per_pop:<yield>:+<N>`
- **Unit & City Stat Overhauls:** `unit_stat_mod:<stat>:+<N>`, `unit_stat_mod:<stat>:+<N>%`, `unit_stat_mod:tag=<tag>:<stat>:+<N>%`, `city_defense:+<N>`, `city_hp:+<N>`, `city_ranged:+<N>`, `build_cost_mod:<unit|building|all>:-<N>%`, `new_unit_xp:+<N>`
- **Terrain & Habitability:** `allow_settle_terrain:<terrain>`, `terrain_passable:<terrain>`
- **Trade & Combat Triggers:** `good_conversion:<in>-><out>:<in_qty>:<out_qty>`, `on_win:steal_cargo`, `on_win:<yield>:+<N>`, `on_turn_start:heal:+<N>`, `unlock_mechanic:<name>`
- **Structured JSON Objects:** `{"kind": "combat_bonus", "trigger": "on_combat", "conditions": [...], "params": {...}}`

---

## 4. Play-Compliant Zero-Permission Android Modding

- `ModsScreen` uses Godot 4's native `FileDialog` (`use_native_dialog = true`), triggering Android's **Storage Access Framework (SAF)** picker with **zero storage permissions**.
- `ModZipImporter` enforces Zip Slip rejection, Zip Bomb caps (2,000 files / 10 MB per file / 50 MB total), executable/script blocklist (`.gd`, `.pck`, `.dex`, `.so`, `.jar`, `.dll`, `.exe`, `.tscn`, etc.), GitHub root-folder unwrapping, and atomic staged validation before moving into `user://mods/<mod_id>/`.
