# Modciv — Next-Phase Roadmap (`v0.2.13-alpha` → `v0.4-beta`)

> **Baseline:** `v0.2.13-alpha` (commit `a87c830`) · **400** automated tests passing · `0` failures · `0` stderr bytes · Godot 4.4.1 typed GDScript · Android-first, fully offline.
> **Revision 2:** Checked against the code. Fixes claims about features that already exist, adds a definition of done, effort, dependencies, risks and tests for each wave, plus a release train, budgets, a Quality track and a "Not Doing" list.

---

## 0. TL;DR

1. **Next up: `v0.2.14` (Wave 1, map art) → `v0.2.15` (Wave 2, audio).** These are the two remaining layers that still look or sound like a prototype.
2. **Run a small Quality & Safety track alongside every release.** It starts with **mod-pinned saves + a save schema version** (cheap, and stops saves from breaking when the active mods change, and lets us tell "old save" problems apart from real bugs).
3. **Don't rebuild what already exists.** Truce, capitulation, gold gifts, resource trading, city focus, tech boosts, `theme.json` merging, embarkation and AI handicaps are **already in the code** (see §2).
4. **Get to `v0.3.0` by finishing the mobile UX (Wave 3), then add depth (Wave 4).** Beta (`v0.4`) is the editor, hotseat, performance, accessibility and a Play Store build.

---

## 1. Honest Baseline Audit

| Layer | Status | Biggest Remaining Gaps |
| :--- | :--- | :--- |
| **Core 4X Engine** | ✅ Strong. Headless `SimulationEngine`, Tactical Armies (2→4), combined-arms combat, rivers/roads/ZoC, trade routes, raiders & ruins, vassals/capitulation, truces, hidden unmet civs, AI that only sees what its fog allows, Save/Load + Undo. | Late-game depth: stability, city-states, dilemmas, Tier II–III promotions (only **5** starter promotions today), richer treaties. |
| **Map & Sprite Art** | ✅ ~92%. 3-variant seamless terrain + skirts, rivers/roads, 24 animated units, 6 city population tiers, 4 improvements, 24 buildings & wonders. | Still procedural: **6 resource badges**, **ruins**, **raider camps**, **2-letter faction crests** (8 nations in `base_empire`), plain menu backdrop and app icon. |
| **UI / HUD / Mobile UX** | ✅ Strong. Verdigris & Bookcloth 9-patch theme, Vollkorn font, 50+ icons, split corner top bars, drawer and compact modals with no scrollbars, Versus card, yield popovers, alert rail, haptics, guided tutorial + Codex. | Tech/Policy tree has **no pinch-zoom or inline inspector**. Diplomacy, Match Setup and Manage City are still dense. No map lenses. |
| **Audio** | ⚠️ **Weakest layer.** `sfx_synth.gd` makes 6 procedural clips (tap, move, combat, found, turn, victory). The only audio setting is an on/off `sfx_enabled` toggle. | No music, no ambience, no per-event sounds, no volume buses or sliders. |
| **Modding** | ✅ Strong core. `Ruleset` + `AbilitiesDSL`, ZIP importer, validator, `theme.json` merge, 3 playable mods. | Saves don't record which mods were active. No map/scenario editor. No conflict diff viewer. |
| **Code Health** | 🟡 Tests are good (400) but the HUD is one huge file: `game_hud.gd` ≈ **6,800 lines**, `hex_map_view.gd` ≈ 2,700. | Visual regressions are only caught by hand. The blank-modal bug needed a manual xvfb investigation. |
| **Release Readiness** | 🟡 CI runs the tests (`ci.yml`) and builds APKs on tags (`release-apk.yml`). | No `.aab`, no adaptive icon, no profiling on large maps, colorblind support is partial, and almost all UI text is hard-coded (`strings/en.json` exists but most HUD text doesn't use it). |

---

## 2. Reality Check — Already Exists vs. Genuinely Missing

> [!IMPORTANT]
> The first draft listed several items as "new" that are already in the code. Extend these instead of rebuilding them.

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
| Colorblind | 🟡 Per-nation unit badge patterns only | Border hatching + palette option (W6) |
| Open Borders · Research Pact · Defensive Pact | ❌ | New (W3/W4) |
| Stability · Dilemmas · City-States | ❌ | New (W4) |
| Music · Ambience · Volume sliders | ❌ | New (W2) |
| Mod-pinned saves · Save schema version | ❌ (`_save_meta` only stores label + saved_at) | **New, Quality track Q1** |
| Map Editor · Hotseat · PBEM | ❌ | New (W5) |
| Localization (`tr()`) | ❌ (only `strings/en.json` is loaded by mods) | New (W6) |

---

## 3. Ground Rules for Every Wave

* **Offline-first and mod-agnostic.** Every feature must work in *Star Frontiers* and *Colony Trade* too. If a mod doesn't supply a sprite or sound, fall back to the procedural version.
* **Mobile UX rules (from your feedback):** icon + one-word caption on buttons, **no scrollbars** in small panels/menus, no ⋯/3-dot menus, top bars split into left and right corners, deselect/collapse buttons on the right, unmet civs stay hidden everywhere.
* **AGENTS.md Rule #1:** any change to mechanics, UI or icons also updates `tutorial_codex.gd`, `guided_tutorial.gd` and the Sync Guards in `tests/run_tests.gd`.
* **Definition of Done for every release:** the full suite passes with **0 stderr bytes**; new behavior has headless tests; any screen whose layout changed gets an **xvfb screenshot check** (phone 1280×580 and tall 1080×2400); release notes and the version string are bumped; the tag is pushed.
* **Optional mechanics** are switched by `config.enabled_mechanics`, so old saves and mods keep working.

---

## 4. Release Train

```mermaid
flowchart LR
    Q["Quality & Safety track (runs alongside every release)"]
    R14["v0.2.14 · Wave 1 Map Art"] --> R15["v0.2.15 · Wave 2 Audio"]
    R15 --> R30["v0.3.0 · Wave 3 Mobile UX"]
    R30 --> R31["v0.3.x · Wave 4 Depth"]
    R31 --> B40["v0.4.0-beta · Waves 5 + 6"]
    Q -.-> R14
    Q -.-> R15
    Q -.-> R30
    Q -.-> R31
    Q -.-> B40
```

| Release | Content | Effort* | Ships when… |
| :--- | :--- | :--- | :--- |
| `v0.2.14-alpha` | Wave 1 + Q1 (mod-pinned saves, save schema v1) | M | Nothing procedural is left on the map |
| `v0.2.15-alpha` | Wave 2 + Q2 (start splitting the HUD) | M | Every core action has its own sound; sliders persist |
| `v0.3.0-alpha` | Wave 3 + Q3 (visual CI) | L | No full-screen modal left in the normal turn loop |
| `v0.3.1–0.3.3` | Wave 4, one mechanic per release | L | Each mechanic can be toggled and the AI understands it |
| `v0.4.0-beta` | Waves 5 + 6 | L | `.aab` passes the Play pre-launch report |

\* S ≈ 1 working session · M ≈ 2–3 · L ≈ 4+

---

## 5. Quality & Safety Track (runs alongside every release)

| ID | Item | Why | Touchpoints | Done when |
| :--- | :--- | :--- | :--- | :--- |
| **Q1** | **Mod-pinned saves + `save_version`** | Loading a save with different mods active can silently break state | `AppState.save_current_game` / `_save_meta` (`app_state.gd`), Load screen | Save stores `save_version`, the mod IDs and their versions. On load, a mismatch shows a 1-tap "Switch to saved mod profile" prompt. Old saves load as v0 with a migration step. Tests cover round-trip + mismatch |
| **Q2** | **Split `game_hud.gd`** into modal builders (`hud_promotion.gd`, `hud_city.gd`, `hud_diplomacy.gd`, `hud_modal_layout.gd`) | A 6.8k-line file slows every UI change and invites regressions | `src/ui/` | No behavior change. All tests pass. No file > ~2,500 lines |
| **Q3** | **Visual regression CI** | Catch layout bugs like the blank modal automatically | `.github/workflows/ci.yml`, new `tests/visual/*.gd` | CI renders about 12 key screens under xvfb at 2 resolutions and checks bounds: every modal stays inside the viewport and every header/button is visible |
| **Q4** | **Local crash/error log** (no telemetry) | Reproduce phone-only bugs | `user://logs/`, Settings → "Copy debug log" | The last N errors plus the version can be copied to the clipboard and shared |
| **Q5** | **Determinism hash** | Needed for PBEM (W5) and to catch desync | `SimulationEngine` | Same seed + commands produce the same state hash (test) |

---

## 6. Waves

### Wave 1 — Finish the Hand-Inked Map Art & Make the Map Feel Alive · `v0.2.14` *(Recommended next)*
**Goal:** No procedural placeholder is left on the map or title screen. **Effort:** M · **Impact:** Very High

| ID | Deliverable | Touchpoints |
| :--- | :--- | :--- |
| W1.1 | **6 resource sprites** (Wheat, Iron, Horses, Gold Ore, Timber, Spices) in small brass medallions that stay readable on forest and hills | `hex_map_view.gd` resource badge (~L1003), `mods/base_empire/resources.json` (`sprite` field) |
| W1.2 | **Ancient Ruins + Raider Camp sprites** (camp shows an ember glow while active) | `hex_map_view.gd` (~L964 / ~L971) |
| W1.3 | **8 heraldic faction crests** replacing the 2-letter badges on city banners, unit shields, Diplomacy and Victory screens. **Unmet civs show a neutral "?" crest** | `_draw_faction_crest` (~L2487), `nations.json` (`crest`) |
| W1.4 | **Menu cartographic splash + adaptive app icon** (foreground/background layers) | `main_menu.tscn`, `icon.svg`, export preset |
| W1.5 | **Living-map VFX:** water shimmer (shader), caravan tokens moving along trade routes, wonder/building completion sparkle. Respects a **"Reduce motion"** setting | `hex_map_view.gd`, Settings |

* **Done when:** a screenshot of a late-game map has no circle/letter placeholders. Star Frontiers still renders (falls back to procedural). Heavy VFX scenes still hold 60fps on desktop xvfb and don't noticeably cost battery on the phone. The Codex resource/crest entries are updated.
* **Risks:** crests must stay readable at 16 px → design a silhouette-first version for small sizes. Total asset size limit: **≤ 1.5 MB** for this wave.

### Wave 2 — Tactile Audio & Ambience · `v0.2.15`
**Goal:** Every action has its own sound, and the world sounds alive. **Effort:** S–M · **Impact:** Very High

| ID | Deliverable | Touchpoints |
| :--- | :--- | :--- |
| W2.1 | **Audio bus layout:** Master / Music / SFX / Ambience + an `AudioDirector` autoload. Sounds are triggered by sim events, with a cap on overlapping sounds | new `src/autoload/audio_director.gd`, `default_bus_layout.tres` |
| W2.2 | **About 18 event sounds:** UI tap, parchment turn, steel clash, bow, cavalry, siege, coin, promotion, tech seal, policy seal, war horn, first contact, city founded, city grows, wonder fanfare, defeat, victory, error. Uses short **OGG** files, with `sfx_synth.gd` as the fallback | `sfx_synth.gd`, `mods/*/assets/audio/` |
| W2.3 | **Ambience that changes with zoom:** sea wind (Atlas) → nature (Regional) → town bustle (City), crossfaded | `game_scene.gd` zoom callbacks |
| W2.4 | **Era music** (2–3 short loops, off by default on first launch) | AudioDirector |
| W2.5 | **Settings:** 4 sliders replace the on/off toggle (the old `sfx_enabled` value migrates over). Audio pauses/resumes with the Android app lifecycle. Sounds sync with haptics | Settings UI, `app_state.gd` |

* **Done when:** sliders persist across restarts; audio stops when the app is in the background; mods can override any sound ID; all audio licenses (CC0/CC-BY) are listed in `ASSETS_LICENSES.md`.
* **Budget:** total audio **≤ 8 MB** (OGG q4, mono SFX). **Risk:** licensing → use CC0 or procedurally generated audio only.

### Wave 3 — Finish the Mobile UX · `v0.3.0`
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
