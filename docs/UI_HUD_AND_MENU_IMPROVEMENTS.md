# Modciv — HUD, UI & Menu Improvement Backlog

> **Scope:** UX/HUD/menu work for the Android-first client (`GameHUD`, `HexMapView`, `MainMenu`, `UITheme`, tech/policy/city/diplomacy modals).
> **Baseline:** `v0.2.8-alpha` (§2 + all of P0 + P2.1 + P2.6 Custom Vollkorn Atlas Font + P2.7 Thin Sample 4 Textured UI + 2× HD Hand-Inked Terrain/River/Road/Bridge Tiles).
> **Last reviewed:** 2026-12-23 — statuses, file/function references, and acceptance checks synced for `v0.2.8-alpha`.
>
> **Legend** — Status: ✅ Done · 🟡 Partial · ⬜ Not started. Effort: **S** ≤ ½ day · **M** 1–2 days · **L** 3+ days.

---

## 1. Design Rules

Every new HUD element must satisfy these, in priority order:

1. **Map first.** Persistent chrome (top bar + bottom drawer + floating rails) ≤ ~30% of screen height on a 16:9 phone in landscape.
2. **Icon-first, but never mystery-meat.** Frequent actions are icon buttons (min 48 dp touch target). Every icon must be explainable **on touch**, not only on mouse hover (satisfied by `TouchTooltip`).
3. **One thumb.** Smart FAB / End Turn, context actions and Cancel live in the bottom-right arc.
4. **One modal at a time, Back always goes up one level.** No modal stacks the player can get lost in.
5. **Simulation stays UI-agnostic.** UI changes must not touch `src/core/` except to expose read-only data; update **BOTH** `src/ui/tutorial_codex.gd` AND `src/ui/guided_tutorial.gd` whenever a visible control, icon, text, setting, or mechanic changes (`AGENTS.md` Rule #1, enforced by both automated Sync Guard tests).

---

## 2. Shipped in `v0.2.8-alpha`, `v0.2.7-alpha` & `v0.2.6-alpha` (headless suite passing)

| Change | Where |
| :--- | :--- |
| **Ultra-Thin Patinated Bronze UI Borders & Crisp Micro-Corners (`v0.2.8`)**: Rebuilt Sample 4 9-patch textures with razor-thin 2px button borders, 6px micro-corners, and `8×6px` texture margins (`<= 12×6px` content margins) so zero border ever overlaps button text | `mods/base_empire/assets/ui/`, `src/ui/ui_theme.gd` |
| **Custom Illuminated-Atlas Font Family (`v0.2.8`, P2.6 ✅)**: Bundled OFL **Vollkorn** (`Medium` body, `SemiBold` buttons, `Bold` display headings & map labels) with lining tabular numerals (`lnum`/`tnum`) and automatic emoji/symbol fallbacks (mod-overridable under `assets/fonts/`) | `mods/base_empire/assets/fonts/`, `src/ui/ui_theme.gd`, `main_menu.gd`, `game_hud.gd`, `guided_tutorial.gd`, `hex_map_view.gd` |
| **2× HD Hand-Inked Terrain Tiles + River & Road Variants + Stone Bridges (`v0.2.8`)**: 31 lossless mipmapped `192×224` tile assets (8 base biomes, 6 `_river` bank/floodplain variants, 5 `_road` cobblestone variants, 5 `_river_road` variants, 3 transparent features, plus modular `river_channel`, `road_segment`, `road_hub` & `road_bridge` overlays) with clean *Star Frontiers* procedural fallback | `mods/base_empire/assets/tiles/`, `src/render/hex_tileset_builder.gd`, `src/render/hex_map_view.gd` |
| **Sample 4 Textured HUD & Menus (`v0.2.7`)**: 9-patch Royal Bookcloth Leather & Patinated Verdigris Bronze panels, top bar, buttons, hammered gold primary CTA & sculpted bronze slots (`8` mod-overridable PNGs under `assets/ui/`, clean `StyleBoxFlat` fallback on sprite-less mods) | `src/ui/ui_theme.gd`, `mods/base_empire/assets/ui/`, `game_hud.gd`, `main_menu.gd/.tscn`, `guided_tutorial.gd` |
| **Live Customizable HUD Primary Color (`v0.2.7`)**: 2-layer CPU compositor recolors woven bookcloth while keeping patinated verdigris bronze borders untouched; 8 presets (including *Match Civ*) + custom `#RRGGBB` hex picker in Settings (Main Menu & in-game) | `src/ui/ui_theme.gd` (`HUD_COLOR_PRESETS`, `get_layered_ui_texture`), `app_state.gd`, `game_hud.gd`, `game_scene.gd`, `main_menu.gd` |
| **Broad Zero-Padding Top Bar & Minimap Plaques (`v0.2.7`)**: All 7 Top Bar icons + new `btn_minimap` re-rendered at broad `216×136` landscape ratio (37 standard icons); icons themselves ARE the buttons with zero padding and overlaid corner badges (`PlaqueBadge`) | `src/render/icon_library.gd` (`apply_plaque_button`), `game_hud.gd/.tscn`, `mods/base_empire/assets/icons/btn_*.png` |
| **2-Column Context Drawer with Large Right-Side Icon Grid (`v0.2.7`)**: `DrawerSplit` pairs unit/city info + StackStrip on the left with a 3-column `GridContainer` of large sculpted bronze-slot action tiles on the right (keeping ≤ 5 direct actions + `⋯` overflow) | `src/ui/game_hud.tscn` (`DrawerSplit`), `src/ui/game_hud.gd` (`_create_action_btn_node`) |
| **Removed Redundant `🌾` Grain Toggle (`v0.2.7`)**: Slimmed Zoom Rail to 3 buttons (`+ / Tier / −`) since Tactical & City zoom render tile yields automatically; synced both tutorials & tests | `src/ui/game_hud.tscn/.gd`, `game_scene.gd`, `guided_tutorial.gd`, `tutorial_codex.gd` |
| **Interactive Live-Game Guided Tutorial (`v0.2.6`, synced `v0.2.7`)**: 16-step live spotlight cutout + pulsing highlight ring + auto-docked Coach Card covering every icon, text, zoom tier, setting & mechanic one by one, with live interactive completion detection & permanent `AGENTS.md` Rule #1 Sync Guard | `src/ui/guided_tutorial.gd`, `app_state.gd`, `game_hud.gd`, `game_scene.gd`, `main_menu.gd/.tscn`, `AGENTS.md` |
| Smaller unit sprites on tiles; 37 custom icons with mipmaps + bloom | `hex_map_view.gd`, `icon_library.gd`, `assets/icons/` |
| AI turns step one civ at a time; color-badged **AI Turn Banner** with `1× / ⚡2× / ⏩ Instant` speed pill + event ticker | `game_scene.gd` (`_step_ai_turn_sequence`), `game_hud.gd` (`_ai_turn_banner`, `_ai_speed_btn`), `simulation_engine.gd`, `app_state.gd` |
| Alert strip hides while AI Turn Banner is active and restores cleanly on human turn | `game_hud.gd` (`show_ai_turn_banner`, `hide_ai_turn_banner`, `populate_turn_alerts`) |
| Slower attack animations (melee 1.05 s, counter 0.90 s, projectile 0.68 s) + staggered combat/XP/kill/level-up/promotion/plunder floating text | `hex_map_view.gd` (`_unit_attack_anims`, `spawn_floating_text`), `game_scene.gd`, `command_processor.gd` |
| Civ color badges in Diplomacy and Victory screens | `game_hud.gd` |
| Removed city green-hex overlay and the `toggle_city_tile_lock` command | `command_processor.gd`, `hex_map_view.gd` |
| Decluttered buttons: icon-only drawer capped at ≤ 5 direct buttons + upward `⋯` overflow tray + Builder Build Ribbon + StackStrip; 2-column System Menu; shorter Save/Load, Settings & Main Menu | `game_hud.gd`, `main_menu.gd/.tscn` |
| Global press-and-hold **TouchTooltip** (`≥ 350 ms` hold, suppresses release click) across HUD & Main Menu; every HUD button has `tooltip_text` | `src/ui/touch_tooltip.gd`, `game_hud.gd`, `main_menu.gd` |
| Android display cutout / safe-area insets on Top Bar, Bottom Dock, Zoom Rail, Minimap, Modals & Main Menu | `game_hud.gd` (`apply_safe_area_insets`), `main_menu.gd` |
| Modal back-stack walking up detail → parent (Tech/Policy tree scroll restored; City/System Menu back) + Back on clean map opens System Menu (`quit_on_go_back(false)`) | `game_hud.gd` (`close_or_step_back_modal`), `game_scene.gd`, `main_menu.gd` |

---

## 3. P0 — Touch Usability & Ergonomics (ALL COMPLETED ✅)

### P0.1 — Long-press tooltips for touch · ✅ Done · **M**
- **Implemented:** [`TouchTooltip`](../src/ui/touch_tooltip.gd) attached to `GameHUD` and `MainMenu`. Press-and-hold `≥ 350 ms` shows a gold-rimmed pill above the control (flipping below near the top edge), cancels drags `> 16 px` so scrolling is untouched, and suppresses the button click on release. Every HUD button (Top Bar, Zoom Rail, Minimap, Drawer, Overflow, FAB, AI Speed, System Menu) carries non-empty `tooltip_text` (verified by headless audit).

### P0.2 — AI Turn Banner must not overlap the alert strip · ✅ Done · **S**
- **Implemented:** `show_ai_turn_banner()` hides `_alert_strip`, `populate_turn_alerts()` respects `_ai_turn_active`, and `hide_ai_turn_banner()` restores `_alert_strip` when alerts remain. Verified at 85% and 130% UI scale.

### P0.3 — AI turn speed toggle · ✅ Done · **S**
- **Implemented:** `1× / ⚡2× / ⏩` pill on the AI Turn Banner + 3-preset `AI Turn Speed` row in both in-game and Main Menu Settings, persisted via `AppState` (`ai_turn_speed`). `Instant` executes all peaceful AI turns in one pass with `0` timer delay and skips non-player animations while always animating combat involving the player's own units or cities; banner also displays a 1-line event ticker.

### P0.4 — Android safe area (camera cutout / gesture bar) · ✅ Done · **S**
- **Implemented:** `GameHUD.apply_safe_area_insets()` and `MainMenu._apply_safe_area_insets()` read `DisplayServer.get_display_safe_area()` on `_ready` and viewport resize, offsetting Top Bar, Bottom Dock, Zoom Rail, Minimap Dock, Alerts, Modals, and `TouchTooltip`. No-op on desktop; verified with synthetic cutout insets in headless tests.

### P0.5 — Back button walks up the modal hierarchy · ✅ Done · **S**
- **Implemented:** `_modal_back_stack` + `close_or_step_back_modal()` wired to Back / `ui_cancel` and the header `←` button (outside-backdrop tap still dismisses cleanly to the map). Tech Detail → Tech Tree and Policy Detail → Policy Tree capture and restore scroll offsets; City Item Detail → Manage City restores vertical scroll; Save/Load, Settings, Tutorial, and Recap return to System Menu. Both `GameScene` and `MainMenu` call `get_tree().set_quit_on_go_back(false)`, and Back on a clean map opens System Menu instead of exiting.

### P0.6 — Bottom drawer: max 5 buttons + `⋯` overflow · ✅ Done · **M**
- **Implemented:** `_populate_drawer_actions()` caps `drawer_actions` at ≤ 5 direct buttons across every unit/city/mod state (4 primary actions + upward `⋯` popover tray `_overflow_popover` for secondary actions like Sleep, Skip, Split/Army, Upgrade, Cancel Waypoint, extra city actions, Deselect). Builder tile improvements + Road live in the dedicated floating `_builder_ribbon` above the drawer, and stacked army selector pills live in `_stack_strip`. `TutorialCodex` updated.

---

## 4. P1 — Next Milestone (fewer full-screen interruptions)

### P1.1 — Top-bar yield breakdown popovers · ⬜ · **M**
- **Current:** The yield labels (🌾⚒🪙🔬🎭) can't be tapped at all. Only the 💎/🏛/🌐 buttons open hubs. Today you can't see *why* a yield changed without digging through the Empire Hub tabs.
- **Proposal:** Make each yield tappable. Tapping opens a small popover under the top bar: per-source breakdown (cities / trade / policies / upkeep), plus a `Details →` button that opens the matching Empire Hub tab. Needs a read-only breakdown getter on `SimulationEngine`.
- **Acceptance:** Popover totals match the top-bar value exactly (test asserts sum == displayed). Tapping outside it closes it.

### P1.2 — Tech / Policy tree: in-tree inspector + pinch-zoom · ⬜ · **M–L**
- **Current:** Tapping a node calls `open_tech_detail_modal` / `open_policy_detail_modal`, which replaces the tree. The tree canvases have no pinch-zoom.
- **Proposal:** (a) Tapping a node selects it and fills a bottom strip inside the tree (name, turns, unlocks, `Research` / `Queue Path`). The full detail modal stays available through `ℹ`. (b) Pinch-zoom 0.7×–1.4× on the tree canvas. (c) Era jump chips across the top of the tech tree. (d) Show mutually exclusive policy forks visually.
- **Acceptance:** You can research a tech without leaving the tree view. Pinch works on device, and mouse wheel works on desktop.

### P1.3 — Manage City as a half-sheet · ⬜ · **L**
- **Current:** `open_city_production_modal` is full-screen, so the city disappears from view.
- **Proposal:** Frame the city in the top ~40% of the viewport and slide up a ~60% sheet. Production list becomes an icon card grid (icon, short name, turns badge, yield pills). Tapping a card shows an inline Build / Rush / Info bar instead of a nested modal.
- **Risk:** Largest refactor in this doc. It touches the modal system that every screen shares.
- **Acceptance:** You can queue, rush and inspect without a second modal. The city tile stays visible in landscape and portrait.

### P1.4 — Diplomacy: compact deal layout · ⬜ · **M**
- **Current:** Color badges are done (v0.2.6). Each resource buy/sell is still its own text button, and opinion history is always expanded.
- **Proposal:** Header with crest, name and a relation meter (−100…+100). One row of action pills (War/Truce, Ally, Vassal, Gift). Import/Export as two rows of resource icon pills. Opinion history collapsed behind `▾ History`.
- **Acceptance:** 4 rivals fit on a 720p landscape screen with ≤ 1 scroll. Existing lock reasons (`🔒 Vassal: …`, `🔒 Ally needs Op ≥ -15`) are still shown.

### P1.5 — Match Setup tabs · ⬜ · **M**
- **Current:** One long list of ~12 dropdowns plus victory chips.
- **Proposal:** 3 tabs: **Empire** (civ cards: color badge, unique unit, short pros), **World** (map type, size, rivals, speed), **Advanced** (AI level, handicap, turn limit, resources, wrap, ruins, raiders, seed, victories). `Start` pinned in the footer on every tab. Defaults let someone start in 2 taps.
- **Acceptance:** Every existing option is still reachable. Defaults are unchanged. Seed/settings round-trip into `GameState` the same way as before (existing setup tests pass).

---

## 5. P2 — Polish (after P1, or when final art lands)

| ID | Item | Status | Effort | Notes |
| :--- | :--- | :--- | :--- | :--- |
| P2.1 | **Extend floating text** to damage, counter-damage, kills, XP, gold, level-up, promotions, captures | ✅ Done | S | `HexMapView.spawn_floating_text` now auto-staggers same-cell popups (delay + vertical offset); `command_processor.gd` & `game_scene.gd` emit `-N`, `☠ SLAIN!`, `+XP`, `★ LEVEL UP!`, `★ Promotion!`, `🏛 CAPTURED!`, and `+N 🪙`. |
| P2.2 | Combat preview as a docked versus card | ⬜ | M | Today: `GameHUD.open_combat_preview_modal` (a modal with itemized lines). Proposal: attacker/defender columns, HP bar with predicted-damage chunk, modifier chips, `⚔` / `✕`. Wait for final unit art so it doesn't get redone. |
| P2.3 | Map lens popover | ⬜ | M | Redundant `🌾` grain toggle removed in `v0.2.7` (Tactical & City zoom render tile yields automatically). Future `👁` lens popover can cover Resources / Threat range / Political. |
| P2.4 | Notification rail on the right edge | ⬜ | M | Replace `_alert_strip` chips with round icon buttons (tap = jump camera, swipe = dismiss). |
| P2.5 | Haptics + camera micro-shake | ⬜ | S | `Input.vibrate_handheld()` is not used anywhere. Needs the Android export `VIBRATE` permission and a Settings toggle (default on, short pulses only). |
| P2.6 | Custom UI font in `UITheme` | ✅ Done | S | Shipped in `v0.2.8-alpha`: bundled OFL **Vollkorn** (`ui_body.ttf`, `ui_semibold.ttf`, `ui_display.ttf`) with lining tabular numerals (`lnum`/`tnum`) and automatic emoji/symbol fallbacks (mod-overridable via `assets/fonts/`). |
| P2.7 | `UITheme` panel restyle | ✅ Done | M | Shipped in `v0.2.7-alpha` & refined in `v0.2.8-alpha` with ultra-thin 2px Patinated Verdigris Bronze button hairlines, 6px micro-corners, live 2-layer CPU color customizer (8 presets incl. *Match Civ* + `#RRGGBB` hex input), hammered gold CTAs, sculpted bronze slots, and broad zero-padding Top Bar & Minimap plaques. |
| P2.8 | Colorblind pattern mode | ⬜ | M | Hatching for borders and badges so civs aren't identified by hue alone. Pairs with the existing two-tone crests and emblems. |
| P2.9 | Moddable theme manifest (`theme.json`) | 🟡 Partial | M | `v0.2.8-alpha` resolves all `assets/ui/*.png`, `assets/fonts/*.ttf`, and `assets/tiles/*.png` overrides via `ruleset.resolve_asset()` with clean fallbacks for sprite-less mods (*Star Frontiers*); adding a declarative `theme.json` for palette defaults remains future work. |
| P2.10 | Desktop keyboard shortcuts | ⬜ | S | None in `game_scene.gd` today. Enter = End Turn, Space = Next unit, F = Fortify, Esc = Back. Low priority for Android-first, cheap for desktop testers. |

---

## 6. Considered & Rejected

| Idea | Why not |
| :--- | :--- |
| Manual city tile locking / green-hex overlay | Removed on purpose in v0.2.6. Cities work all tiles inside their borders automatically, and larger cities take over tiles. |
| Separate `🌾` grain yield-toggle button below `+ / −` | Removed in `v0.2.7-alpha` because Tactical & City zoom tiers already render tile yields automatically. |
| "You have unmoved units" confirm on End Turn | The Smart FAB already cycles through idle units before it offers End Turn. A confirm would add a tap every turn. |
| Continuous UI-scale slider | Settings already has 85/100/115/130% presets. A slider adds layout edge cases for little gain. Revisit only if testers ask. |
| Live animated map behind the title screen | Costs battery and GPU on the first screen of a mobile game. A static painted backdrop from the art wave gives most of the effect. |
| Auto-dim HUD while panning | Flickering chrome during constant panning is more distracting than helpful on small screens. |
| Auto-collapse the minimap whenever the drawer opens | The minimap already has a manual collapse toggle (`_minimap_toggle_btn`). Auto-collapsing fights the player's choice. Revisit after P0.4 if space is still tight. |

---

## 7. Remaining Order

| Batch | Items | Why this order |
| :--- | :--- | :--- |
| **Shipped in `v0.2.8-alpha`** | ✅ **P2.6** (OFL Vollkorn custom atlas font + emoji fallbacks), **Ultra-thin 2px bronze button borders & corners**, **31 2× HD hand-inked terrain/river/road/feature/bridge tiles** | Fixes button legibility, completes visual typography & hand-inked hex terrain/river/road art on top of `v0.2.7-alpha`. |
| **Next Milestone (P1)** | P1.1 → P1.2 → P1.4 → P1.5 → P1.3 | Ordered by effort and risk. P1.3 (half-sheet city) goes last because it reworks the shared modal system. |
| **With final art** | P2.2, P2.9 (`theme.json`) | Visual styling follows the hand-inked art direction. |
| **Anytime / filler** | P2.3, P2.4, P2.5, P2.8, P2.10 | Independent and good for small sessions. |
