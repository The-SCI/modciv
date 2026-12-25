# Modciv — Next-Phase Roadmap (`v0.3.7-alpha` → `v0.4-beta`)

> **Baseline:** `v0.3.7-alpha` · **509** automated tests passing · `0` failures · `0` stderr bytes · **55/55** Visual QA checks passing at `1280×580` & `1280×720` · 100-Turn AI Balance Sim + 25T Archipelago Amphibious Smoke passing · Godot 4.4.1 typed GDScript · Android-first, fully offline.
> **Progress Update (`v0.3.7-alpha`):** Shipped **Production Queue UX, Zero Black-Box Icon Fixes, City Offensive Tech Path & Complete 94-Icon Hand-Drawn Cartographic Pack**: (1) **Production Queue UX** — instant item-specific confirmation toasts rendered strictly above `Manage City` and all modals (`z_index = 120`), distinct Antique Gold (Active) vs. Burnished Verdigris-Teal (Queued) card highlights, live `x1`/`x2`/`x3` queued unit badges on cards & `+Q` buttons, and `#1`/`#2` building order badges; (2) **Eliminated All Black-Box & Squished Icon Bugs** — replaced dark opaque plaque icons inside circular buttons (`Auto`, locked `Auto`, `Prios`, Smart FAB `Tech`/`Policy`/`Event`/`Envoy`/`AI`/`Victory`, `Settings`, `Diplo`, System Menu) with frameless `128×128` transparent icons, preserved full hand-drawn icon color on golden primary buttons, and Lanczos-scaled icon+text buttons so icons never collapse in auto-sized containers; (3) **City Offensive Capabilities Tech Path & Artillery Buildings** — 3 new Military technologies (`31` total techs, `19` Eurekas) and 4 bespoke `192×192` hand-inked artillery buildings (`36` total buildings: *Archer Watchtower* `+4 ATK`, *Ballista Bastion* `Range 3`, *Trebuchet Keep* `35%` adjacent splash damage, and *Artillery Battery* `2×` volleys/turn + `45%` splash); (4) **Complete 94-Icon Hand-Drawn Cartographic Icon Pack** — replaced raw emojis & generic symbols across HUD, Main Menu, modals, Tech & Policy Trees, Diplomacy/City-States, Empire Hub, Tutorials, and Hex Map banners/waypoints with cohesive hand-inked gold-and-ink icons.

---

## 0. TL;DR

1. **Shipped in `v0.2.14`–`v0.3.7-alpha`:** **Q1–Q3**, **Wave 1** (hand-inked map art), **Wave 2** (Option B orchestral music + Option D City Founded bell), **Wave 3** (enlarged branching zoomable Tech/Policy trees, Diplomacy Treaties + Closed Borders, Tabbed Match Setup + 6 Difficulty Presets incl. Adaptive, Manage City Half-Sheet + Tech-Gated 6-Personality Governors + Build Templates + 1-Tap Quick-Build + Scroll Preservation, Map Lenses), **Wave 4 + v0.3.4** (Tier I–III Promotions, City Stability & Golden Ages, Full-Page Cinematic Dilemmas with 8 unique Rulers & 16 Event Actors, 19 Eureka Tech Boosts, 8 Independent City-States with unique Personalities & 8 unique Landmark Buildings, Smart Coalition/Siege-First/Amphibious AI, Defensive Pacts, single-tap Android input hardening), **v0.3.5 Anti-Monotony & Replayability** (Army Waypoints, Rally Points, Tech-Gated P1/P2/P3 Auto-Improve Workers, Encirclement Siege, Active AI Surrender Offers, 8 Terrain-Aware Natural Wonders, 6 Hand-Inked Great Heroes with Powers & VFX, Adaptive World Events + Main Menu Chronicle Gallery, Living Leader Agendas, 4 Campaign Twists, and 30-step Guided Tutorial), **v0.3.6 Unified Cartographer Art (`E4`+`H4`+`M2`), Pre-Spawn Hero Arrivals, Strict Z-Index & 24 Pop-Wise City-State City Sprites**, and **v0.3.7 Production Queue UX, City Offensive Artillery Path & 94-Icon Hand-Drawn Cartographic Overhaul**.
2. **Next up: `v0.4.0-beta` (Wave 5 & Wave 6 — Touch Map Editor, Hotseat/PBEM Multiplayer, Performance/Atlas Pass, Accessibility, Localization & Play Store `.aab`).**
3. **Don't rebuild what already exists.** Truce, capitulation, gold gifts, resource trading, city focus, tech boosts, `theme.json` merging, embarkation, defensive pacts, city-states, dilemmas, governors, natural wonders, heroes, surrender offers and AI handicaps are **already in the code** (see §2).
4. **Release cadence:** `v0.3.x` feature alpha cycle is complete; next milestone begins the **`v0.4-beta`** polish, multiplayer & editor phase.

---

## 1. Honest Baseline Audit

| Layer | Status | Biggest Remaining Gaps |
| :--- | :--- | :--- |
| **Core 4X Engine** | ✅ Strong. Headless `SimulationEngine`, decisive Tactical Armies (2→4) & HP-weighted Combined Arms combat, rivers/roads/ZoC, trade routes, raiders & ruins, vassals/capitulation, truces, hidden unmet civs, AI that only sees what its fog allows, Mod-Pinned Save/Load (Schema v1) + Undo. | Late-game depth: stability, city-states, dilemmas, Tier II–III promotions (only **5** starter promotions today), richer treaties. |
| **Map & Sprite Art** | ✅ **100% Hand-Inked (Wave 1 shipped).** 3-variant seamless terrain + skirts, rivers/roads, 24 animated units, 6 city population tiers, 4 improvements, 24 buildings & wonders, 6 resource medallions, Ancient Ruins & Raider Camp, 8 heraldic crests + `?` unmet seal, cartographic splash, adaptive app icon, and 60fps Living Map VFX. | Optional Natural Wonders / late-game visual polish; sprite atlasing in W6. |
| **UI / HUD / Mobile UX** | ✅ Strong. Verdigris & Bookcloth 9-patch theme, Vollkorn font, 50+ icons, split corner top bars, drawer and compact modals with no scrollbars, Versus card, yield popovers, alert rail, haptics, +15% enlarged 22-step Guided Tutorial + Codex. | Tech/Policy tree has **no pinch-zoom or inline inspector**. Diplomacy, Match Setup and Manage City are still dense. No map lenses. |
| **Audio** | ✅ **Curated studio offline audio (`v0.2.15-alpha`).** 4-bus `AudioDirector`, Option B Grand Imperial Orchestra OGG loops (Main Menu + 3 Eras), Option D City Founded bronze bell (`found.ogg`) only (all harsh synthetic SFX & ambience removed), 3 Settings sliders, Android pause/resume mute, mod `.ogg`/`.wav` override support, and `ASSETS_LICENSES.md`. | Optional curated studio audio packs per future expansion mod. |
| **Modding** | ✅ Strong core. `Ruleset` + `AbilitiesDSL`, ZIP importer, validator, `theme.json` merge, 3 playable mods, **Mod-Pinned Saves (Q1)** with 1-tap `Switch Mods & Load`. | No map/scenario editor yet. No conflict diff viewer. |
| **Code Health** | 🟡 Tests are strong (**409 passed, 0 stderr**), but the HUD is still one large file: `game_hud.gd` ≈ **6,950 lines**, `hex_map_view.gd` ≈ 2,850. | Split `game_hud.gd` (**Q2**) and automate headless xvfb bounds CI (**Q3**) before Wave 3. |
| **Release Readiness** | 🟡 CI runs tests (`ci.yml`) and builds signed APKs with adaptive icons (`release-apk.yml`). | No `.aab`, no profiling on 48×32 late game, colorblind hatching is partial, and UI text still needs `tr()` localization groundwork. |

---

## 2. Reality Check — Already Exists vs. Genuinely Missing

> [!IMPORTANT]
> Extend existing systems instead of rebuilding them.

| Feature | In code today | Roadmap action |
| :--- | :--- | :--- |
| Truce / Peace | ✅ `_cmd_propose_truce`, `is_truce_active` | Polish in the Diplomacy UI (W3) |
| Capitulation / Vassals | ✅ `_cmd_demand_capitulation` | Polish only |
| Gift Gold, Buy/Sell Resource, Trade Goods | ✅ `_cmd_diplomacy_trade` (`gift_gold`, `buy_resource`, `sell_resource`), `_cmd_trade_goods` | Compact chips UI only (W3) |
| City Focus (governor-lite) | ✅ `_cmd_set_city_focus` (`balanced`, …) | Build the Governor **on top of** focus (W3) |
| Production Queue | ✅ queue / remove queued | Templates = saved queues (W3) |
| Tech boosts / Eurekas | 🟡 Policies/techs give % boosts. No trigger-based "eureka" | Optional W4 item |
| Embarkation | ✅ `can_embark` | AI amphibious use (W4). **No transport units** (deliberately) |
| AI skill / handicap / turn limit / victories | ✅ Match setup + `command_processor` | Group into **difficulty presets** (W3, P1.5) |
| `theme.json` | ✅ `ruleset.merge_theme()` | Widen coverage (HUD colors, fonts) instead of "adding support" (W5) |
| Colorblind | 🟡 Per-nation unit badge patterns + Reduce Motion (`v0.2.14`) | Border hatching + palette option (W6) |
| Music · Ambience · Volume sliders | ✅ **Shipped in `v0.2.14-alpha` (W2)** | Optional mod audio packs |
| Mod-pinned saves · Save schema version | ✅ **Shipped in `v0.2.14-alpha` (Q1)** | Extend for PBEM turn bundles (W5) |
| Open Borders · Research Pact · Defensive Pact | ❌ | New (W3/W4) |
| Stability · Dilemmas · City-States | ❌ | New (W4) |
| Map Editor · Hotseat · PBEM | ❌ | New (W5) |
| Localization (`tr()`) | ❌ (only `strings/en.json` is loaded by mods) | New (W6) |

---

## 3. Ground Rules for Every Wave

* **Offline-first and mod-agnostic.** Every feature must work in *Star Frontiers* and *Colony Trade* too. If a mod doesn't supply a sprite or sound, fall back to the procedural version.
* **Mobile UX rules (from your feedback):** icon + one-word caption on buttons, **no scrollbars** in small panels/menus, no ⋯/3-dot menus, top bars split into left and right corners, deselect/collapse buttons on the right, unmet civs stay hidden everywhere.
* **AGENTS.md Rule #1:** any change to mechanics, UI or icons also updates `tutorial_codex.gd`, `guided_tutorial.gd` and the Sync Guards in `tests/run_tests.gd`.
* **Definition of Done for every release:** the full suite passes with **0 stderr bytes**; new behavior has headless tests; any screen whose layout changed gets an **xvfb screenshot check**; release notes and the version string are bumped; the tag is pushed.
* **Optional mechanics** are switched by `config.enabled_mechanics`, so old saves and mods keep working.

---

## 4. Release Train

```mermaid
flowchart LR
    Q["Quality & Safety track (runs alongside every release)"]
    R14["v0.2.14 · Q1 + Waves 1 & 2 (SHIPPED)"] --> R30["v0.3.0 · Q2 + Q3 + Wave 3 Mobile UX"]
    R30 --> R31["v0.3.x · Wave 4 Depth"]
    R31 --> B40["v0.4.0-beta · Waves 5 + 6"]
    Q -.-> R14
    Q -.-> R30
    Q -.-> R31
    Q -.-> B40
```

| Release | Content | Effort* | Status / Ships when… |
| :--- | :--- | :--- | :--- |
| `v0.2.14-alpha` | **Q1 + Wave 1 + Wave 2 + Army Combat Rebalance** | M–L | ✅ **Shipped!** 100% hand-inked world art, 4-bus audio, mod-pinned saves, decisive combined-arms combat |
| `v0.3.0-alpha` | Wave 3 + Q2 (HUD split) + Q3 (visual CI) | L | Next up — no full-screen modal left in the normal turn loop |
| `v0.3.1–0.3.3` | Wave 4, one mechanic per release | L | Each mechanic can be toggled and the AI understands it |
| `v0.4.0-beta` | Waves 5 + 6 | L | `.aab` passes the Play pre-launch report |

\* S ≈ 1 working session · M ≈ 2–3 · L ≈ 4+

---

## 5. Quality & Safety Track (runs alongside every release)

| ID | Item | Why | Touchpoints | Status / Done when |
| :--- | :--- | :--- | :--- | :--- |
| **Q1** | **Mod-pinned saves + `save_version`** | Loading a save with different mods active can silently break state | `AppState.save_current_game` / `_save_meta` (`app_state.gd`), Load screen | ✅ **Shipped in `v0.2.14-alpha`** (Schema v1, v0 legacy migration, 1-tap `Switch Mods & Load`, full tests) |
| **Q2** | **Split `game_hud.gd`** into modal builders (`hud_promotion.gd`, `hud_city.gd`, `hud_diplomacy.gd`, `hud_modal_layout.gd`) | A 6.9k-line file slows every UI change and invites regressions | `src/ui/` | Next up (`v0.3.0`). No behavior change. All tests pass. No file > ~2,500 lines |
| **Q3** | **Visual regression CI** | Catch layout bugs like the blank modal automatically | `.github/workflows/ci.yml`, new `tests/visual/*.gd` | Next up (`v0.3.0`). CI renders ~12 key screens under xvfb at 2 resolutions and asserts viewport bounds |
| **Q4** | **Local crash/error log** (no telemetry) | Reproduce phone-only bugs | `user://logs/`, Settings → "Copy debug log" | Last N errors + version can be copied to clipboard |
| **Q5** | **Determinism hash** | Needed for PBEM (W5) and to catch desync | `SimulationEngine` | Same seed + commands produce the same state hash (test) |

---

## 6. Waves

### Wave 1 — Finish the Hand-Inked Map Art & Make the Map Feel Alive · ✅ Shipped in `v0.2.14-alpha`
**Goal:** No procedural placeholder is left on the map or title screen. **Status:** ✅ Complete (~1.16 MB total art delta, under 1.5 MB budget).

| ID | Deliverable | Touchpoints |
| :--- | :--- | :--- |
| W1.1 ✅ | **6 resource sprites** (Wheat, Iron, Horses, Gold Ore, Timber, Spices) in brass medallions | `structure_sprite_library.gd`, `hex_map_view.gd`, `mods/base_empire/assets/resources/` |
| W1.2 ✅ | **Ancient Ruins + Raider Camp sprites** (camp shows flickering campfire embers & rising sparks) | `structure_sprite_library.gd`, `hex_map_view.gd`, `mods/base_empire/assets/landmarks/` |
| W1.3 ✅ | **8 heraldic faction crests + neutral `?` crest** on unit shields, city banners, nation picker, Diplomacy & Victory screens | `structure_sprite_library.gd`, `hex_map_view.gd`, `game_hud.gd`, `main_menu.gd` |
| W1.4 ✅ | **Menu cartographic splash + adaptive app icon** (foreground/background layers) | `main_menu.tscn`, `icon.png`, `assets/app_icon_*.png`, `release-apk.yml` |
| W1.5 ✅ | **Living-map VFX:** Coast/Ocean shimmer, campfire embers, gliding trade caravans, celebration bursts + **`Reduce Motion`** toggle (0 extra world redraws) | `hex_map_view.gd`, `game_scene.gd`, Settings |

### Wave 2 — Tactile Audio & Ambience · ✅ Shipped in `v0.2.14-alpha`
**Goal:** Every action has its own sound, and the world sounds alive. **Status:** ✅ Complete (100% offline synthesized PCM + mod `.ogg`/`.wav` overrides + `ASSETS_LICENSES.md`).

| ID | Deliverable | Touchpoints |
| :--- | :--- | :--- |
| W2.1 ✅ | **4-bus Audio Layout** (`Master`/`SFX`/`Ambience`/`Music`) + `AudioDirector` autoload with 6-voice SFX pool & 38ms rate-limit | `src/autoload/audio_director.gd`, `default_bus_layout.tres` |
| W2.2 ✅ | **20 contextual event SFX** (tap, land/naval move, melee/ranged/siege/cavalry combat, coin, found, grow, promotion, tech, policy, war horn, first contact, wonder, turn, victory, defeat, error) + mod overrides | `src/render/sfx_synth.gd`, `src/ui/game_scene.gd` |
| W2.3 ✅ | **Zoom-adaptive ambience:** Atlas sea wind → Regional nature → City bustle (seamless loops) | `audio_director.gd`, `game_scene.gd` |
| W2.4 ✅ | **3 Era Music loops** (Ancient, Medieval, Renaissance — off by default on first launch) | `sfx_synth.gd`, `audio_director.gd` |
| W2.5 ✅ | **4 Audio Mixer sliders** in Settings + legacy `sfx_enabled` migration + Android lifecycle pause/resume mute | `game_hud.gd`, `main_menu.gd`, `app_state.gd` |

### Wave 3 — Finish the Mobile UX · `v0.3.0` *(Recommended next)*
**Goal:** No full-screen interruption in the normal turn loop. **Effort:** L · **Impact:** High

| ID | Deliverable | Notes |
| :--- | :--- | :--- |
| W3.1 (P1.2) | **Tech/Policy tree:** inline bottom inspector strip (Research / Queue Path), **pinch-zoom 0.7–1.4×**, era jump chips | `tech_tree_canvas.gd` |
| W3.2 (P1.4) | **Compact Diplomacy:** crest header, −100…+100 relation meter, one row of action buttons, icon trade chips for the **existing** truce/gift/buy/sell deals, collapsible history. **New:** Open Borders, Research Pact | Requires the W1.3 crests. New deals need AI evaluation + tests |
| W3.3 (P1.5) | **Tabbed Match Setup:** Empire / World / Advanced tabs + pinned Start button + **difficulty presets** (Settler → Deity) that set the existing AI skill/handicap values | `main_menu.gd` |
| W3.4 (P1.3) | **Manage City half-sheet** (city stays visible in the top ~40% of the screen) + **Governor** (automatic production based on the existing City Focus) + **saved build templates** (named queues) | Builds on `set_city_focus` and the production queue |
| W3.5 (P2.3) | **Map Lenses popover:** Resources, Threat Range, Trade Network, (Stability arrives with W4) | `hex_map_view.gd` overlay pass |

* **Done when:** the xvfb walkthrough at 1280×580 shows no scrollbars and no clipped buttons. Thumb reach: main actions sit in the bottom 45% of the screen. Codex + guided tutorial cover the lenses, presets and governor.
* **Risk:** pinch-zoom conflicts with drag-pan → use a gesture state machine with tests.

### Wave 4 — Mid/Late-Game Depth · `v0.3.1–0.3.3`
**Goal:** Interesting decisions after turn 40. **Effort:** L · **Impact:** High · Every mechanic can be toggled in `enabled_mechanics`.

| ID | Mechanic | Must include |
| :--- | :--- | :--- |
| W4.1 | **City Stability (−10…+10):** luxuries, rivers, garrison, civic buildings, overextension, conquest unrest | Banner pip, Stability lens, AI weighting, Codex page |
| W4.2 | **Narrative Dilemmas** (`dilemmas.json`, moddable): 2-choice events every ~12–16 turns, based on the actual game state | Validator schema, a compact modal with no scroll, AI picks automatically |
| W4.3 | **Free Cities (city-states) + quests:** patronage bonuses, peaceful annexation | Map-gen placement, fog-respecting reveal, hidden until met |
| W4.4 | **Tier II/III promotions:** extends the 5 starter promotions into branches (Shock II → Blitz, Medic → March, Siege → Range +1) | Must fit the responsive `PromotionGrid` with no scroll on a 580 px-tall screen |
| W4.5 | **AI upgrades:** amphibious raids using embarkation, siege-first attacks, coalitions against a runaway leader, Defensive Pact | Pacts need diplomacy logic + tests |
| W4.6 *(optional)* | **Eureka triggers:** a tech gets 25–40% cheaper after a matching in-game action | Data-driven `boost_trigger` in `technologies.json` |

* **Done when:** a 100-turn AI-only simulation runs headless without errors and the balance numbers stay within targets (§7). Each mechanic ships in its own minor release.

### Wave 5 — Creation & Multiplayer · `v0.4-beta`
**Effort:** L · **Impact:** Medium–High (long-term advantage)
* **W5.1 Touch Map & Scenario Editor:** paint terrain/rivers/resources/cities/ruins/start positions; export `.json` scenarios that the mod validator accepts.
* **W5.2 Hotseat:** pass-and-play with a "pass the device" curtain between players and **fog per player** (no peeking).
* **W5.3 Serverless PBEM:** `.modcivturn` files shared via any messaging app. Each file includes the Q5 state hash and the mod list from Q1, and is refused if they don't match.
* **W5.4 Mod Conflict Diff Inspector** + wider `theme.json` coverage.
* **Requires:** Q1 (mod pinning) + Q5 (determinism hash).

### Wave 6 — Performance, Accessibility & Play Store · `v0.4-beta`
**Effort:** M · **Impact:** High
* **W6.1 Performance:** sprite atlasing, redraw only changed parts of the map, profile the 48×32 late game on mid-range Android.
* **W6.2 Accessibility:** colorblind border hatching + palette (P2.8), Reduce Motion, text-size scale (0.9–1.3×), desktop keyboard shortcuts (P2.10).
* **W6.3 Localization groundwork:** move HUD text into `strings/en.json` and translate it through `tr()`. Add a pseudo-locale test to catch overflow (keeping the no-scrollbar rule with longer text).
* **W6.4 Play Store:** signed `.aab`, target the current SDK, store listing art from the W1 assets, a privacy statement (no data collected), and a clean pre-launch report.

---

## 7. Budgets & Success Metrics

| Metric | Target |
| :--- | :--- |
| Frame time (48×32, turn 150, 8 civs, mid-range phone) | ≤ 16.7 ms avg, ≤ 33 ms p99 |
| AI end-turn time (8 civs, late game) | ≤ 1.5 s |
| Cold start to main menu | ≤ 4 s |
| Asset growth | Art ≤ 1.5 MB (W1), Audio ≤ 8 MB (W2). Track APK size in release notes |
| Tests | +15–30 per wave · 0 failures · **0 stderr bytes** |
| UX invariants | 0 scrollbars in small panels · 0 modals off-screen (Q3 enforced) |
| Balance (100-turn AI sims) | No civ eliminated before turn 60 in > 20% of runs. Victory types spread with no single type > 50% |

---

## 8. Risk Register

| Risk | Likelihood | Mitigation |
| :--- | :--- | :--- |
| Godot 4.4 autowrap/layout quirks (like the blank modal) | Medium | Q3 visual CI + the shared `_configure_modal_layout` settle-frames pattern for every new modal |
| Old saves break with new mechanics | High | Q1 `save_version` + migrations. New mechanics default to off for v0 saves |
| Mods without the new assets | Medium | Fall back to the procedural sprite/sound everywhere |
| HUD monolith slows Wave 3 | High | Do Q2 **before** W3 |
| AI ignores new mechanics | Medium | Each W4 mechanic ships with AI weighting + a simulation test |
| APK bloat | Low–Medium | Budgets in §7, OGG/WebP, atlasing |

---

## 9. Deferred / Not Doing (for now)

| Idea | Decision | Why |
| :--- | :--- | :--- |
| Religion system | Deferred | Overlaps with Culture/Stability. Revisit after W4 |
| Espionage | Deferred | Adds a lot of UI for little value in a short mobile session |
| Great People | Deferred | Could later be added as a dilemma/quest reward |
| Real-time online multiplayer | **Not doing** | Breaks the offline-first, serverless promise. Hotseat/PBEM cover the need |
| Naval transport units | **Not doing** | Embarkation already exists and is simpler on mobile |
| Natural Wonders | Optional (W1 stretch / W5 editor) | Needs map-gen + yield rules. Nice-to-have |
| Achievements / stats screen | Optional (post-beta) | Easy to add later as offline local data |

---

## 10. Next Sprint Options

| Option | What We Build | Best If You Want… |
| :--- | :--- | :--- |
| **Option 1 (Recommended): World Art + Audio** | **Q1** (mod-pinned saves) → **Wave 1** (`v0.2.14`) → **Wave 2** (`v0.2.15`) | The biggest "feels like a finished game" leap, plus safe saves |
| **Option 2: Mobile UX Mastery** | **Q2** (HUD split) → **Wave 3** (`v0.3.0`) | Faster, smoother thumb navigation on every management screen |
| **Option 3: Depth Pack** | **Q1** → **W4.1 Stability** + **W4.4 Tier II/III Promotions** first | Deeper strategy and replayability past turn 40 |
| **Option 4: Safety First** | **Q1 + Q2 + Q3** only (`v0.2.14`) | A rock-solid base before any new content |
