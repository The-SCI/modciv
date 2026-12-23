# Modciv — HUD, UI & Menu Improvement Backlog

> **Scope:** UX/HUD/menu work for the Android-first client (`GameHUD`, `HexMapView`, `TouchCamera2D`, `MainMenu`, `UITheme`, tech/policy/city/diplomacy modals).
> **Baseline:** `v0.2.11-alpha` (§2 + Undiscovered Civ Identity Hiding / First Contact + 4 Distinct Refreshed Unit Silhouettes & UI Sprite Thumbnails + Compact 2-Column Viewport-Safe Promotion Dialog & Auto-Fit Modals + Minimalist Bottom Info Panel Stat/Yield Icons + Split Corner Top Bar + Right-Side Collapse/Deselect + Zero-Scrollbar Dynamic Panels + Unified 50-Icon Minimalist Pack + all of P0 + P1.1 + P2.1 + P2.2 + P2.4 + P2.5 + P2.6 + P2.7 + Seamless 3-Variant Terrain + Kinetic Camera + Lifecycle Background Autosave).
> **Last reviewed:** 2026-12-23 — statuses, file/function references, and acceptance checks synced for `v0.2.11-alpha`.
>
> **Legend** — Status: ✅ Done · 🟡 Partial · ⬜ Not started. Effort: **S** ≤ ½ day · **M** 1–2 days · **L** 3+ days.

---

## 1. Design Rules

Every new HUD element must satisfy these, in priority order:

1. **Map first, zero scrollbars on small bars/panels.** Split Top Corner Panels leave the open center sky pass-through for map viewing & panning. Bottom Context Drawer, Top Corner Panels, Builder Ribbon, Yield Popovers, Combat Versus Card, Alert Rail, Guided Coach Card, and compact menus dynamically auto-size to fit their content on every screen with **zero scrollbars** (clamping safely inside viewport bounds when taller than the screen).
2. **Icon-first, but never mystery-meat.** Frequent actions are icon buttons with crisp one-word captions (`min 44–48 dp` DPI-aware touch target). Every icon is explainable **on touch**, not only on mouse hover (satisfied by `TouchTooltip`).
3. **One thumb.** Smart FAB / End Turn, context actions, and the **Right-Side Utility Column** (Collapse top + permanent Deselect `✕` directly below it on the far right of `ContextDrawer`) all live in the right-hand thumb arc.
4. **One modal at a time, Back always goes up one level.** Unified back stack: Modals → Docked Combat Versus Card → Yield Breakdown Popover → Guided Tutorial → Active Mode → Preview → Selection → System Menu.
5. **Simulation stays UI-agnostic.** UI changes must not touch `src/core/` except to expose read-only data; update **BOTH** `src/ui/tutorial_codex.gd` AND `src/ui/guided_tutorial.gd` whenever a visible control, icon, text, setting, or mechanic changes (`AGENTS.md` Rule #1, enforced by both automated Sync Guard tests).

---

## 2. Shipped in `v0.2.11-alpha`, `v0.2.10-alpha`, `v0.2.9-alpha`, `v0.2.8-alpha`, `v0.2.7-alpha` & `v0.2.6-alpha` (headless suite passing)

| Change | Where |
| :--- | :--- |
| **Undiscovered Civilization Identity Hiding / First Contact (`v0.2.11`)**: Added serialized `GameState.met_pairs` + automatic vision-based `CommandProcessor.discover_nations_in_visibility()` (`"🧭 First Contact"`). Until discovered, unmet civilizations stay masked (`"Unmet Civilization"` / `"Unmet Civ #N"` / `#64748b` / `?`) across Diplomacy (consolidated `"🗺 Undiscovered Civilizations"` card), Victory Race, Threat Alerts, AI Turn Banner & ticker, Trade Route candidates, World Wonders, Elimination logs, Resume Recap, Strategic Atlas tap, Tile/Unit inspect, and Victory modal | `src/core/game_state.gd`, `src/core/command_processor.gd`, `src/core/simulation_engine.gd`, `src/ui/game_scene.gd`, `src/ui/game_hud.gd` |
| **Distinct 24-Unit Hand-Inked Silhouettes & UI Sprite Thumbnails (`v0.2.11`)**: Regenerated the 4 look-alike mobile-scale unit silhouettes (`scout`, `spearman`, `desert_lancer`, `thorn_ranger`) in exact Wave 1 hand-inked gouache style (idle + attack + team-color masks, zero ground haze), and rendered actual lossless hand-inked unit sprite portraits inside Manage City unit cards, Unit Detail, Unit Inspector, Empire Hub Units tab, and Promotion dialogs | `mods/base_empire/assets/units/`, `src/ui/game_hud.gd` |
| **Compact 2-Column Promotion Dialog + Viewport-Safe Auto-Fit Modals (`v0.2.11`)**: Converted Promotion dialog into a compact 2-column `PromotionGrid` with unit portrait, tightened modal padding/separations across `game_hud.tscn/.gd` and `main_menu.tscn/.gd`, applied bounded-width auto-fit sizing to World Hub, Empire Hub, Save/Load, Settings, Manage City, and Main Menu modals, and added deferred `_enforce_modal_viewport_bounds()` clamping so NO dialog can ever exceed screen bounds at any resolution or UI Scale | `src/ui/game_hud.tscn`, `src/ui/game_hud.gd`, `src/ui/main_menu.tscn`, `src/ui/main_menu.gd` |
| **Minimalist Bottom Info Panel Stat & Yield Icons (`v0.2.11`)**: Added `DrawerStatsFlow` inside `DrawerInfoCol` displaying crisp minimalist `IconLibrary` textures (`hp`, `moves`, `attack`, `ranged`, `defense`, `sight`, `star`, `food`, `production`, `gold`, `science`, `culture`) matching the Split Top Bar across Units, Cities, Enemies, Tiles, and Buy Tile mode, plus minimalist icons on `_builder_ribbon` and `_co_entity_btn` (zero raw OS yield emojis) | `src/ui/game_hud.gd` |
| **Split Corner Top Bar + Exact `512×88` `topbar_trim.png` (`v0.2.10`)**: Replaced the single top bar (whose `256×64` trim had caused an inconsistent half-frame) with two independent framed corner panels — `TopLeftPanel` (Turn + 5 Core Yields) and `TopRightPanel` (7 broad minimalist plaques with adaptive narrow-screen sizing) — leaving the center sky 100% open and map-interactive (`blocks_screen_point` returns `false` in the center gap), plus defensive `trim_src.resize()` parity guard in `UITheme.get_layered_ui_texture()` | `src/ui/game_hud.tscn`, `src/ui/game_hud.gd`, `src/ui/ui_theme.gd`, `mods/base_empire/assets/ui/topbar_trim.png` |
| **Right-Side Collapse & Deselect + Zero-Scrollbar Dynamic Panels & Compact Modals (`v0.2.10`)**: Moved `DrawerUtilCol` (**Collapse** top, permanent **`✕` Deselect** directly below) to the far **right** of `DrawerSplit`; completely removed `DrawerActionsScroll` from `ContextDrawer` and `_body_scroll` from `GuidedTutorial` Coach Card; dynamically sized `BottomDock`, `_alert_strip`, `_builder_ribbon`, `_yield_popover`, `_combat_versus_card`, and compact modals (`_configure_modal_layout(true)` on `☰ Menu` 2×4 grid, Capture Decision, Promotion, Victory, Recap, Market, Inspect, and Detail sheets) so no small panel or menu ever shows a scrollbar | `src/ui/game_hud.tscn`, `src/ui/game_hud.gd`, `src/ui/guided_tutorial.gd` |
| **Unified Minimalist Resource & Stat Icons + High-Contrast Gold Button Ink (`v0.2.10`)**: Rebuilt all 12 Pack-1 yield & stat icons (`food`, `production`, `gold`, `science`, `culture`, `hp`, `moves`, `sight`, `attack`, `defense`, `ranged`, `star`) at lossless `128×128` in crisp flat minimalist geometry matching Pack 2, and switched `UITheme.style_primary_button()` icon colors to deep espresso ink so icons on hammered-gold buttons (`Turn`, `Stop`, `Found`) pop at 10:1 contrast | `mods/base_empire/assets/icons/`, `src/ui/ui_theme.gd` |
| **Zero-Overflow Responsive Action Grid + Icon & One-Word Captions (`v0.2.9`)**: Completely eliminated the `⋯` overflow menu; every unit or city action renders directly in a widened responsive `GridContainer` with minimalist icons stacked above crisp 1-word captions, fixed slot order (`Inspect` always last; dimmed disabled states for `Fortify` / `Skip` / `Fire`), and Builder improvements kept in the separate floating `_builder_ribbon` | `src/ui/game_hud.gd`, `src/ui/game_hud.tscn`, `src/render/icon_library.gd` (`apply_grid_tile_button`) |
| **Separate Unit & City Grids + Obvious Selection (`v0.2.9`)**: When Unit and City share one hex, 1st tap selects Unit (Unit grid only, emerald `UNIT` badge, golden chevron + `▶ UnitName`), 2nd tap switches cleanly to City (City grid only, gold `CITY` badge, Gold+Cyan double hex ring + `★ CITY SELECTED` banner), 3rd tap deselects. Enlarged text (`22px` title / `17px` details / `20px` base), color-coded Selection Badge, and clickable co-entity chip | `src/ui/game_hud.tscn`, `src/ui/game_hud.gd`, `src/ui/game_scene.gd`, `src/render/hex_map_view.gd`, `src/ui/ui_theme.gd` |
| **50-Icon Minimalist Icon Pack & Distinct Dark Obsidian-Bronze UI Borders (`v0.2.9`–`v0.2.10`)**: All 8 broad `216×136` Top Bar/Minimap plaques, 30 minimalist `128×128` drawer/action/utility icons, and 12 minimalist `128×128` yield/stat icons unified in one geometric style, paired with darker obsidian-cased 9-patch panel/button/slot borders | `mods/base_empire/assets/icons/`, `mods/base_empire/assets/ui/`, `src/render/icon_library.gd` |
| **Seamless 3-Variant Hand-Inked Terrain + Cross-Biome Skirts + Directional River Banks + Dark-Cased Territory Borders (`v0.2.9`)**: 41 lossless tile assets — 3 mathematically lattice-periodic seamless variants per biome (`v0`/`_v1`/`_v2`, 50/25/25 deterministic spatial hash, zero seams), 10 feathered edge/shore/river-bank skirts rendered in fog-safe `TransitionLayer`, toggleable Map Hex Grid (`Off` / `Subtle` / `Crisp`), and bold 2-pass dark obsidian-cased civilization borders | `mods/base_empire/assets/tiles/`, `src/render/hex_tileset_builder.gd`, `src/render/hex_map_view.gd` |
| **Kinetic Mobile Camera, Haptics, Micro-Shake & Lifecycle Background Autosave (`v0.2.9`, P2.5 ✅)**: Kinetic pan inertia with touch braking, true midpoint-anchored 2-finger pinch + pan, smooth zoom interpolation, double-tap zoom on empty explored hexes, tactile `Input.vibrate_handheld` haptics (toggleable in Settings + Android `VIBRATE`), combat micro-shake, and automatic `NOTIFICATION_APPLICATION_PAUSED` / `FOCUS_OUT` background autosave | `src/render/touch_camera.gd`, `src/autoload/app_state.gd`, `src/ui/game_scene.gd`, `src/ui/game_hud.gd`, `src/ui/main_menu.gd` |
| **Docked Combat Versus Card (`v0.2.9`, P2.2 ✅), Tappable Yield Popovers (`v0.2.9`, P1.1 ✅) & Swipeable Alert Rail (`v0.2.9`, P2.4 ✅)**: Replaced full-screen combat preview modal with docked bottom-center `_combat_versus_card` (HP bars + red predicted damage + modifiers); made all Top Bar yields tappable (`_yield_popover`); moved Turn-Start alerts to a compact swipe-to-dismiss upper-right vertical rail | `src/ui/game_hud.gd`, `src/ui/game_scene.gd` |
| **Ultra-Thin Patinated Bronze UI Borders & Crisp Micro-Corners (`v0.2.8`)**: Rebuilt Sample 4 9-patch textures with clean 9-patch margins so zero border ever overlaps button text while preserving full live **HUD Primary Color** customization | `mods/base_empire/assets/ui/`, `src/ui/ui_theme.gd` |
| **Custom Illuminated-Atlas Font Family (`v0.2.8`, P2.6 ✅)**: Bundled OFL **Vollkorn** (`Medium` body, `SemiBold` buttons, `Bold` display headings & map labels) with lining tabular numerals (`lnum`/`tnum`) and automatic emoji/symbol fallbacks (mod-overridable under `assets/fonts/`) | `mods/base_empire/assets/fonts/`, `src/ui/ui_theme.gd`, `main_menu.gd`, `game_hud.gd`, `guided_tutorial.gd`, `hex_map_view.gd` |
| **Sample 4 Textured HUD & Menus + Live HUD Color Customizer (`v0.2.7`)**: 9-patch Royal Bookcloth Leather & Patinated Verdigris Bronze panels with 8 color presets (including *Match Civ*) + custom `#RRGGBB` hex picker in Settings | `src/ui/ui_theme.gd`, `mods/base_empire/assets/ui/`, `app_state.gd`, `game_hud.gd`, `main_menu.gd` |
| **Removed Redundant `🌾` Grain Toggle (`v0.2.7`)**: Slimmed Zoom Rail to 3 buttons (`+ / Tier / −`) since Tactical & City zoom render tile yields automatically | `src/ui/game_hud.tscn/.gd`, `game_scene.gd` |
| **Interactive Live-Game Guided Tutorial (`v0.2.6`, synced `v0.2.10`)**: 16-step live spotlight cutout + pulsing highlight ring + auto-docked dynamic scrollbar-free Coach Card covering every icon, text, zoom tier, setting & mechanic one by one, with live interactive completion detection & permanent `AGENTS.md` Rule #1 Sync Guard | `src/ui/guided_tutorial.gd`, `app_state.gd`, `game_hud.gd`, `game_scene.gd`, `main_menu.gd/.tscn`, `AGENTS.md` |
| AI turns step one civ at a time; color-badged **AI Turn Banner** with `1× / ⚡2× / ⏩ Instant` speed pill + event ticker; slower attack animations & staggered floating combat/XP/kill/level-up/promotion/plunder popups | `game_scene.gd`, `game_hud.gd`, `hex_map_view.gd`, `simulation_engine.gd`, `command_processor.gd` |
| Civ color badges in Diplomacy & Victory; removed city green-hex overlay; global press-and-hold **TouchTooltip** (`≥ 350 ms`); Android display cutout / safe-area insets; modal back-stack (`quit_on_go_back(false)`) | `src/ui/touch_tooltip.gd`, `game_hud.gd`, `game_scene.gd`, `main_menu.gd` |

---

## 3. P0 — Touch Usability & Ergonomics (ALL COMPLETED ✅)

### P0.1 — Long-press tooltips for touch · ✅ Done · **M**
- **Implemented:** [`TouchTooltip`](../src/ui/touch_tooltip.gd) attached to `GameHUD` and `MainMenu`. Press-and-hold `≥ 350 ms` shows a gold-rimmed pill above the control (flipping below near the top edge), cancels drags `> 16 px` so scrolling is untouched, and suppresses the button click on release. Every HUD button carries non-empty `tooltip_text`.

### P0.2 — AI Turn Banner must not overlap the alert strip · ✅ Done · **S**
- **Implemented:** `show_ai_turn_banner()` hides `_alert_strip`, `populate_turn_alerts()` respects `_ai_turn_active`, and `hide_ai_turn_banner()` restores `_alert_strip` when alerts remain.

### P0.3 — AI turn speed toggle · ✅ Done · **S**
- **Implemented:** `1× / ⚡2× / ⏩` pill on the AI Turn Banner + 3-preset `AI Turn Speed` row in both in-game and Main Menu Settings, persisted via `AppState` (`ai_turn_speed`).

### P0.4 — Android safe area (camera cutout / gesture bar) · ✅ Done · **S**
- **Implemented:** `GameHUD.apply_safe_area_insets()` and `MainMenu._apply_safe_area_insets()` read `DisplayServer.get_display_safe_area()` on `_ready` and viewport resize.

### P0.5 — Back button walks up the modal hierarchy · ✅ Done · **S**
- **Implemented:** Unified back stack across modals, Docked Combat Versus Card, Yield Breakdown Popover, Guided Tutorial, active modes, move previews, selection, and System Menu (`quit_on_go_back(false)`).

### P0.6 — Zero-Overflow Responsive Action Grid (Superseded `⋯` Overflow in `v0.2.9`) · ✅ Done · **M**
- **Implemented:** In `v0.2.9-alpha`–`v0.2.10-alpha`, eliminated the `⋯` overflow menu and `DrawerActionsScroll` entirely per player feedback. Every available unit or city action renders directly in the dynamically sized, scrollbar-free responsive grid with minimalist icons + 1-word captions, separate Unit & City grids (1st tap Unit → 2nd tap City), permanent right-side Deselect (`✕`) below Collapse, and Builder improvements kept in `_builder_ribbon` above the drawer.

---

## 4. P1 — Reduced Full-Screen Interruptions

### P1.1 — Top-bar yield breakdown popovers · ✅ Done (`v0.2.9-alpha`) · **M**
- **Implemented:** Every Core Yield in `yields_strip` (`🌾 Food`, `⚒ Production`, `🪙 Gold`, `🔬 Science`, `🎭 Culture`) is now wrapped in a tappable pill (`YieldBtn_<yid>`) opening `_yield_popover` directly beneath the Top Bar with live per-city breakdown, empire net total, and a 1-tap `Empire Details →` shortcut. Dismisses via Back or outside map tap.

### P1.2 — Tech / Policy tree: in-tree inspector + pinch-zoom · ⬜ · **M–L**
- **Proposal:** (a) Tapping a node selects it and fills a bottom strip inside the tree (name, turns, unlocks, `Research` / `Queue Path`). The full detail modal stays available through `ℹ`. (b) Pinch-zoom 0.7×–1.4× on the tree canvas. (c) Era jump chips across the top of the tech tree.

### P1.3 — Manage City as a half-sheet · ⬜ · **L**
- **Proposal:** Frame the city in the top ~40% of the viewport and slide up a ~60% sheet with an icon card grid and inline Build / Rush / Info bar.

### P1.4 — Diplomacy: compact deal layout · ⬜ · **M**
- **Proposal:** Header with crest, name and relation meter (−100…+100), one row of action pills, resource icon pills for Import/Export, and collapsible `▾ History`.

### P1.5 — Match Setup tabs · ⬜ · **M**
- **Proposal:** 3 tabs: **Empire**, **World**, **Advanced**, with `Start` pinned in the footer on every tab.

---

## 5. P2 — Polish & Mobile Tactility

| ID | Item | Status | Effort | Notes |
| :--- | :--- | :--- | :--- | :--- |
| P2.1 | **Extend floating text** to damage, counter-damage, kills, XP, gold, level-up, promotions, captures | ✅ Done | S | Shipped in `v0.2.6-alpha` (`HexMapView.spawn_floating_text`). |
| P2.2 | **Combat preview as a docked versus card** | ✅ Done | M | Shipped in `v0.2.9-alpha`: docked bottom-center `_combat_versus_card` with side-by-side attacker/defender HP bars, red predicted damage chunk, effective power, modifier chips, and `⚔ Attack` / `✕ Cancel` keeping the map visible. |
| P2.3 | Map lens popover | ⬜ | M | Future `👁` lens popover for Resources / Threat range / Political. |
| P2.4 | **Notification rail on the right edge** | ✅ Done | M | Shipped in `v0.2.9-alpha`: compact vertical upper-right `_alert_strip` (`AlertPill_*`) with 1-tap camera jump and touch swipe-right (`>36px`) dismissal. |
| P2.5 | **Haptics + camera micro-shake** | ✅ Done | S | Shipped in `v0.2.9-alpha`: `AppState.trigger_haptic()` (`Input.vibrate_handheld`) + `TouchCamera2D.add_combat_shake()`, Android `VIBRATE` permission, and `📳 Haptics` toggle in Settings (default ON). |
| P2.6 | Custom UI font in `UITheme` | ✅ Done | S | Shipped in `v0.2.8-alpha`: bundled OFL **Vollkorn** (`ui_body.ttf`, `ui_semibold.ttf`, `ui_display.ttf`) with enlarged `v0.2.9` legibility sizes. |
| P2.7 | `UITheme` panel restyle | ✅ Done | M | Shipped in `v0.2.7`–`v0.2.9`: high-contrast obsidian-cased Patinated Verdigris Bronze & Royal Bookcloth 9-patch UI, live 2-layer CPU color customizer, minimalist 50-icon pack. |
| P2.8 | Colorblind pattern mode | ⬜ | M | Hatching for borders and badges alongside existing two-tone crests and emblems. |
| P2.9 | Moddable theme manifest (`theme.json`) | 🟡 Partial | M | `v0.2.9-alpha` resolves all `assets/ui/*.png`, `assets/fonts/*.ttf`, `assets/tiles/*.png`, and `assets/icons/*.png` overrides via `ruleset.resolve_asset()` with clean fallbacks for sprite-less mods (*Star Frontiers*). |
| P2.10 | Desktop keyboard shortcuts | ⬜ | S | Optional desktop tester convenience (`Enter`, `Space`, `F`, `Esc`). |

---

## 6. Considered & Rejected

| Idea | Why not |
| :--- | :--- |
| `⋯` Overflow menu inside Context Drawer | Replaced in `v0.2.9-alpha` with Zero-Overflow Responsive Action Grid + separate Unit/City grids per player feedback. |
| Manual city tile locking / green-hex overlay | Removed on purpose in `v0.2.6-alpha`. Cities work all tiles inside their borders automatically, and larger cities take over tiles. |
| Separate `🌾` grain yield-toggle button below `+ / −` | Removed in `v0.2.7-alpha` because Tactical & City zoom tiers already render tile yields automatically. |
| "You have unmoved units" confirm on End Turn | The Smart FAB already cycles through idle units before it offers End Turn. |
| Continuous UI-scale slider | Settings already has 85/100/115/130% presets. |
| Live animated map behind the title screen | Costs battery and GPU on the first screen of a mobile game. |
| Auto-dim HUD while panning | Flickering chrome during constant panning is more distracting than helpful on small screens. |
| Auto-collapse the minimap whenever the drawer opens | The minimap already has a manual collapse toggle (`_minimap_toggle_btn`). |

---

## 7. Remaining Order

| Batch | Items | Why this order |
| :--- | :--- | :--- |
| **Shipped in `v0.2.10-alpha`** | ✅ **Split Corner Top Bar (`TopLeftPanel` + Open Sky + `TopRightPanel`), Right-Side Collapse & Deselect (`DrawerUtilCol`), Zero-Scrollbar Dynamic Panels & Compact Modals (`DrawerActionsScroll` & `_body_scroll` removed + `_configure_modal_layout`), Exact `512×88` `topbar_trim.png`, Unified 12 Minimalist Yield/Stat Icons, High-Contrast Gold Button Ink** | Direct real-device Android screenshot polish: eliminates scrollbar clutter, inconsistent top-bar framing, and right-thumb reach friction. |
| **Shipped in `v0.2.9-alpha`** | ✅ **Phase 1 + Phase 2 Bundled:** Zero-Overflow Minimalist Action Grid (icon + 1-word caption), Separate Unit/City Grids (1st tap Unit → 2nd tap City), 50-Icon Minimalist Pack, Distinct Dark Obsidian-Cased Borders (UI + Map), Seamless 3-Variant Terrain + Cross-Biome Skirts + River Banks + Map Hex Grid setting, Kinetic Camera (inertia + midpoint pinch + double-tap), **P1.1** Yield Popovers, **P2.2** Docked Combat Versus Card, **P2.4** Swipeable Alert Rail, **P2.5** Haptics + Combat Micro-Shake, Background Autosave | Complete mobile UX, readability, visual seamlessness, and tactical polish milestone. |
| **Next Milestone (Phase 3 / P1)** | P1.2 (in-tree Tech/Policy inspector + pinch-zoom) → P1.4 (compact Diplomacy) → P1.5 (Match Setup tabs) → P1.3 (half-sheet Manage City) | Ordered by effort and risk. |
| **Future Polish** | P2.3, P2.8, P2.9 (`theme.json`), P2.10 | Independent and good for small sessions. |
