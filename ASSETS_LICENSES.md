# Modciv — Asset & Audio Licensing Registry

All bundled artwork, typography, and audio in **Modciv** are offline, self-contained, and cleared for free redistribution and commercial store packaging (Android APK / Play Store `.aab`).

## 1. Audio (`mods/base_empire/assets/audio/`)
Orchestrated by [`src/autoload/audio_director.gd`](src/autoload/audio_director.gd):
- **Orchestral Music (`music_menu.ogg`, `music_ancient.ogg`, `music_medieval.ogg`, `music_renaissance.ogg`):**
  - Original Modciv MIDI compositions rendered offline through **FluidR3_GM.sf2** (Frank Wen — **MIT License**).
  - Plays seamlessly on the Main Menu (`music_menu.ogg`) and across game eras.
- **City Founded Bell (`found.ogg`):**
  - Layered bronze settlement bell (`impactBell_heavy_000.ogg` from **Kenney Impact Sounds** — **CC0 1.0 Public Domain**, <https://kenney.nl/assets/impact-sounds>) + Taiko drum & cello fifth rendered via **FluidR3_GM.sf2** (**MIT License**).
- **Mod Audio Overrides:** External mods may optionally place custom `.ogg` or `.wav` files under `<mod>/assets/audio/<clip_id>.ogg|.wav` (authors remain responsible for licensing any custom files bundled in third-party mods).

## 2. Typography
- **Vollkorn** (`mods/base_empire/assets/fonts/ui_body.ttf`, `ui_semibold.ttf`, `ui_display.ttf`)
- **Author:** Friedrich Althausen
- **License:** SIL Open Font License 1.1 — full license text bundled at [`mods/base_empire/assets/fonts/LICENSE_VOLLKORN.txt`](mods/base_empire/assets/fonts/LICENSE_VOLLKORN.txt).

## 3. Hand-Inked Visual Assets
- **Scope:**
  - Seamless terrain tiles, transitions, rivers, and roads (`mods/base_empire/assets/tiles/`)
  - 24 animated unit sprites + faction masks (`mods/base_empire/assets/units/`, `mods/example_colony_trade/assets/units/`, `mods/example_star_frontiers/assets/units/`)
  - 6 multi-population city tiers + banner masks (`mods/base_empire/assets/cities/`)
  - 4 tile improvements (`mods/base_empire/assets/improvements/`)
  - 24 civic, knowledge, military, economy buildings & World Wonders (`mods/base_empire/assets/buildings/`)
  - 6 brass-rimmed resource medallions (`mods/base_empire/assets/resources/`)
  - 2 isometric map landmarks: Ancient Ruins & Raider Camp (`mods/base_empire/assets/landmarks/`)
  - 8 heraldic faction crests + neutral `?` undiscovered seal (`mods/base_empire/assets/crests/`)
  - 50+ minimalist HUD icons & Sample 4 UI chrome + cartographic menu backdrop (`mods/base_empire/assets/icons/`, `mods/base_empire/assets/ui/`)
  - Adaptive Android launcher icon layers (`icon.png`, `assets/app_icon.png`, `assets/app_icon_fg.png`, `assets/app_icon_bg.png`)
- **License:** Original project artwork generated and chroma-keyed specifically for Modciv.
