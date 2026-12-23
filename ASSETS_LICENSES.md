# Modciv — Asset & Audio Licensing Registry

All bundled artwork, typography, and audio in **Modciv** are offline, self-contained, and cleared for free redistribution and commercial store packaging (Android APK / Play Store `.aab`).

## 1. Audio (Wave 2 — 100% Procedurally Synthesized Offline PCM)
- **Source:** [`src/render/sfx_synth.gd`](src/render/sfx_synth.gd) orchestrated by [`src/autoload/audio_director.gd`](src/autoload/audio_director.gd)
- **License:** Project-original procedural synthesis (CC0 / MIT-compatible with the Modciv codebase; zero third-party audio samples).
- **Contents:**
  - **20 Tactile SFX clips:** `tap`, `move`, `move_naval`, `combat_melee`, `combat_ranged`, `combat_siege`, `combat_cavalry`, `coin`, `found`, `grow`, `promotion`, `tech`, `policy`, `war_horn`, `first_contact`, `wonder`, `turn`, `victory`, `defeat`, `error`
  - **3 Seamless Zoom-Adaptive Ambience Loops:** `ambience_atlas`, `ambience_regional`, `ambience_city`
  - **3 Optional Era Music Loops:** `music_ancient`, `music_medieval`, `music_renaissance`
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
