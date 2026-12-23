# Modciv — Next-Phase Roadmap (`v0.2.13-alpha` → `v0.4-beta`)

> **Baseline:** Modciv `v0.2.12-alpha` + Compact Modal Off-Screen Fix (`400` automated tests passing, `0` failures, `0` stderr bytes).
> **Purpose:** Concrete, prioritized plan for what to build next to take Modciv from a strong playable alpha into a standout, Play-Store-ready Android 4X game.

---

## 1. Where Modciv Stands Today (Honest Baseline)

Before choosing what to build next, here is an honest audit of what is already strong versus where the biggest player-felt gaps remain:

| Layer | Current Status | Remaining Gaps |
| :--- | :--- | :--- |
| **Core 4X Engine** | ✅ Strong — Headless `SimulationEngine`, Tactical Armies (2→4), Combined-Arms combat, Rivers/Roads/ZoC, Trade Routes, Raiders & Ruins, Vassalage, Hidden Unmet Civs, Fog-Honest AI, Save/Load + Undo. | Late-game depth (Local Stability, City-States, Narrative Dilemmas, Tier II–III Promotion branches, Diplomacy treaties). |
| **Map & Sprite Art** | ✅ ~92% Complete — 3-variant seamless hex terrain + skirts + rivers/roads, 24 animated hand-inked units, 6 evolving multi-pop cities, 4 tile improvements, 24 buildings & World Wonders. | **3 procedural holdouts** on the map: 6 Resource badges (still colored circles), Ancient Ruins, and Raider Camps — plus Faction Crests & Main Menu splash art. |
| **UI, HUD & Mobile Ergonomics** | ✅ Strong — Patinated Verdigris & Royal Bookcloth 9-patch theme, Vollkorn font, 50+ minimalist icons, Split Corner Top Bar, zero-scrollbar dynamic drawer & compact modals, docked Combat Versus card, Yield Popovers, Alert Rail, Haptics, Live Guided Tutorial + Codex. | Remaining **P1** screens still open full modals: Tech/Policy tree (needs inline inspector + pinch-zoom), Diplomacy layout, Match Setup tabs, and Manage City half-sheet + Map Lenses. |
| **Audio & Atmosphere** | ⚠️ **Weakest Layer** — Only 6 simple sine-wave/noise beeps in `sfx_synth.gd`, zero music, zero ambient soundscape. | Layered tactile SFX (steel, bows, cannons, parchment, fanfare), zoom-adaptive ambience, optional era music + separate Music/SFX sliders. |
| **Modding & Replayability** | ✅ Strong Core — `Ruleset` + `AbilitiesDSL`, ZIP importer, 3 working mods (`base_empire`, `example_colony_trade`, `example_star_frontiers`). | Saves don't yet pin/warn on active mod list; no Touch Map/Scenario Editor; no Hotseat / PBEM pass-and-play multiplayer. |
| **Android Release Readiness** | 🟡 Alpha APK CI Working — GitHub Actions builds signed/debug APKs cleanly. | Adaptive hand-inked app icon, late-game large-map performance/battery profiling, Colorblind pattern mode, `.aab` Play Store pipeline. |

---

## 2. Recommended Execution Order (6 Prioritized Waves)

### Wave 1 — Complete 100% Hand-Inked Visual Parity & Map Life *(Recommended Next!)*
**Goal:** Eliminate the last remaining placeholder visuals on the map and title screen so every single pixel looks cohesive and alive.
**Effort:** Medium (1–2 focused sessions) · **Player Impact:** Very High

1. **Hand-Inked Resource Sprites (6 assets):** Replace the procedural colored-circle badges (`WH`, `IR`, `HO`, `GO`, `TI`, `SP`) in `HexMapView` with matching hand-inked sprites for **Wheat, Iron, Horses, Gold Ore, Timber, and Spices** (plus clean circular brass rims so they pop clearly on dense forests/hills).
2. **Hand-Inked Map Landmarks (2–3 assets):** Replace procedural shapes for **Ancient Ruins** (weathered overgrown temple stones) and **Raider Camps** (spiked palisade + glowing firepit) — plus optional **Natural Wonders** (`Mount Solis`, `Emerald Barrier`, `Great Oasis`).
3. **Heraldic Faction Crests (8+ nations):** Replace 2-letter text badges (`AU`, `KA`, `VE`) in Diplomacy, City Banners, Unit Badges, and Victory Screens with crisp hand-inked faction emblems (Sunburst, Crescent Lance, Laurel Eagle, Anvil Crown, etc.).
4. **Main Menu Illustrated Backdrop & Adaptive App Icon:** Replace the plain title screen background with an atmospheric painted cartographic atlas illustration + matching Android adaptive launcher icon.
5. **Living Map Micro-VFX:** Gentle water shimmer on Coast/Ocean, animated trade-caravan tokens gliding along active Trade Routes, subtle campfire smoke on Raider Camps, and celebratory banner/sparkle feedback when a Building or World Wonder finishes.

---

### Wave 2 — Tactile Audio & Atmospheric Soundscape *(Biggest Sensory Upgrade)*
**Goal:** Upgrade Modciv from 6 placeholder beeps to rich, satisfying strategy audio while keeping APK size lean and 100% offline.
**Effort:** Small–Medium · **Player Impact:** Very High

1. **Categorized Tactile SFX Palette:** Replace generic `"combat"` / `"tap"` beeps with distinct, crisp sounds for:
   - UI stone/brass click, parchment page turn, gold coin clink, error thud.
   - Unit class combat: sword/shield steel clash, bow release + hit, cavalry charge hooves, catapult/cannon boom, naval broadside, city capture fanfare.
   - Empire progression: promotion chime, tech discovery chord, policy seal stamp, Wonder completed brass fanfare, war declaration horn, First Contact chime.
2. **Zoom-Adaptive Ambient Bed:** Subtle, low-volume looping ambient layers that crossfade smoothly with Semantic Zoom (wind/distant waves at **Atlas**, quiet nature at **Regional**, gentle hearth/smithy bustle at **City Grandeur**).
3. **Lightweight Era Music & Audio Controls:** Optional calm acoustic/orchestral loop per era bucket (Ancient/Classical vs Medieval/Renaissance) with independent **Master / Music / SFX** sliders in Settings and clean Android background focus pause/resume.

---

### Wave 3 — Remaining P1 Mobile UX Polish (Zero-Interruption Flow)
**Goal:** Finish the highest-value UX items still open from `docs/UI_HUD_AND_MENU_IMPROVEMENTS.md` so managing mid/late-game empires feels effortless on a 6-inch screen.
**Effort:** Medium–Large · **Player Impact:** High

1. **Tech & Policy Trees (`P1.2`):**
   - 1-tap any node to inspect it in a compact **bottom strip inside the tree** (name, turns left, unlocks, `Research` / `Queue Path`) without popping a separate modal over the graph.
   - Add **pinch-zoom (`0.7×–1.4×`)** and **Era Jump Chips** along the top edge.
2. **Compact Diplomacy Overhaul (`P1.4`):**
   - Visual leader header (heraldic crest, empire color strip, `-100..+100` relation gauge), single row of clean action pills, icon resource trade chips, and collapsible `▾ History`.
   - Add missing high-value treaty tools: **Open Borders**, **Research Pact**, **Gift Gold/Resource**, and **Demand Tribute / Peace Terms**.
3. **Match Setup Tabs (`P1.5`):**
   - Split the long Match Setup scroll into 3 clean tabs — **Empire** (Civ + Trait + Unique preview), **World** (Map Size, Landmass, Climate, Ruins/Raiders), **Advanced** (AI Skill, Handicap, Speed, Victory toggles, Seed) — with a permanently pinned **▶ Start Campaign** footer.
4. **Manage City Half-Sheet & Empire Automation (`P1.3`):**
   - Keep the selected city visible in the top ~40% of the screen while browsing the building/unit icon grid below.
   - Add **City Governor Focus** (auto-queues sensible infrastructure) + **Reusable Starter Build Templates** (*Granary → Monument → Walls*) to kill late-game micromanagement.
5. **Map Lenses Popover (`P2.3`):**
   - Compact `👁` lens menu toggling **Resource Highlights**, **Enemy Threat Range**, **Trade Network**, and **Border/Stability Heatmap**.

---

### Wave 4 — Mid/Late-Game 4X Gameplay Depth (Replayability & Stories)
**Goal:** Deepen turns 40–150 so every campaign tells a memorable story instead of turning into pure unit-pushing. All mechanics remain 100% data-driven and toggleable in `config.enabled_mechanics`.
**Effort:** Large · **Player Impact:** High

1. **Local City Stability (`-10..+10`):**
   - Transparent per-city stability driven by Luxuries, Rivers, Garrisons, Civic Buildings, Overextension, and recent Conquest Unrest — shown via a color dot on City Banners and an Atlas Heatmap. High stability (`+4+`) grants `+10%` yields; severe unrest (`<= -7`) warns 3 turns before spawning rebels.
2. **Moddable Narrative Dilemmas (`dilemmas.json`):**
   - Crisp 2-tap empire events every ~12–16 turns tied to real game state (*Bumper Harvest, Plague Outbreak, Frontier Guild Charter, Defector Captain, Maritime Discovery*) with 2–3 meaningful trade-offs.
3. **Independent Free Cities (City-States) & Quests:**
   - Neutral settlements offering lightweight quests (*Clear Raider Camp*, *Establish Trade Route*, *Gift Gold*) for Patronage bonuses (Food, Science, Gold, Mercenaries) or peaceful Annexation.
4. **Tier II & Tier III Branching Promotions:**
   - Expand the 5 starter promotions into meaningful veteran paths (*Shock I → Shock II → Blitz*, *Drill I → Fortification Master*, *Field Medic → March [heal every turn even after moving]*, *Siege Craft → Range +1*), plus custom Veteran Medals so high-level units feel irreplaceable.
5. **AI & Tactical Polish:**
   - Smarter naval invasions & coastal embarkation staging, coordinated siege-before-assault timing, and diplomatic coalition responses to runaway conquerors.

---

### Wave 5 — Modding Ecosystem, Map Editor & Async Multiplayer *(Modciv's Long-Term Moat)*
**Goal:** Turn Modciv's clean modular architecture into a creator & community flywheel that no other mobile 4X matches.
**Effort:** Large · **Player Impact:** Medium–High (Huge Retention & Community Growth)

1. **Mod-Pinned Saves & Safe Mod Switching:**
   - Record enabled mod IDs + versions inside `_save_meta` on save; warn or offer 1-tap mod-profile restore on load so switching between *Base Empire*, *Colony Trade*, and *Star Frontiers* never breaks old saves.
2. **Touch Map & Scenario Editor:**
   - Paint terrains, features, rivers, resources, starting locations, pre-placed cities/units, and ruins directly on a hex canvas; save/export shareable `.json` scenarios.
3. **Pass-and-Play Hotseat Multiplayer + Serverless PBEM:**
   - **Hotseat:** 2–6 human players on one device with a clean turn-handoff privacy curtain (zero servers needed!).
   - **PBEM (Play By Email / Chat):** Export a compact turn-handoff `.modcivturn` file via Android's native Share sheet (WhatsApp/Telegram/Discord/Drive) so friends can play async campaigns offline.
4. **Mod Conflict Diff Inspector & Theme Manifest (`theme.json`):**
   - Let modders inspect load-order overrides cleanly in `ModsScreen`, and expose full UI color/font/asset overrides in `theme.json`.

---

### Wave 6 — Performance, Accessibility & Beta / Play Store Release Readiness
**Goal:** Lock down rock-solid stability, battery efficiency, and polish for a public `v0.3-beta` / Google Play launch.
**Effort:** Medium · **Player Impact:** High (Device Quality & Retention)

1. **Large-Map Performance & Battery Profiling:**
   - Audit frame times on 48×32 maps at Turn 120+; cache static border/terrain chunks and throttle off-screen VFX so mid-range Android phones stay cool and smooth at 60fps.
2. **Accessibility & Input Polish:**
   - **Colorblind Pattern Mode (`P2.8`):** Distinct border hatching + shape indicators alongside color.
   - **Desktop Keyboard Shortcuts (`P2.10`):** `Enter`/`Space` (Smart FAB), `F` (Fortify), `Tab` (Next Unit), `Esc` (Close/Back) for fast desktop testing & PC builds.
3. **CI Visual Regression Guard & Play Store Pipeline:**
   - Run automated headless + `xvfb-run` screenshot checks in GitHub Actions (catching visual layout regressions like blank/clipped dialogs automatically!).
   - Signed `.aab` build workflow, versioned save-migration test suite, and store listing screenshots/trailer assets.

---

## 3. Recommended Immediate Next Sprint

If we pick the **highest bang-for-buck next milestone (`v0.2.13-alpha` / `v0.3.0-alpha`)**, here are three clean options depending on what you want to feel most when playing on your phone next:

| Option | Scope | Why Choose It |
| :--- | :--- | :--- |
| **Option 1 (Recommended): Complete World Polish Pack** | **Wave 1** (6 Resource sprites + Ruins/Raider Camps + Faction Crests + Living Map VFX) **+ Wave 2** (Layered Tactile SFX + Zoom Ambience + Audio Settings) | Finishes 100% of the visual art on the map AND gives the game real audio/atmosphere in one cohesive jump — biggest immediate "feels like a finished game" leap! |
| **Option 2: Mobile UX & Management Mastery** | **Wave 3** (`P1.2` Tech/Policy inline inspector & pinch-zoom + `P1.4` Compact Diplomacy + `P1.5` Tabbed Match Setup + `P2.3` Map Lenses) | Removes the last remaining full-screen UI friction points and speeds up every turn on Android. |
| **Option 3: Gameplay Depth Expansion** | **Wave 4** (Local City Stability + Narrative Dilemmas + Tier II/III Promotions + City-States) | Adds the richest new strategic choices and mid/late-game replayability. |
| **Quick Patch First (`v0.2.13-alpha`)** | Release the **Blank Promotion / Compact Modal Fix** immediately right now, then start Option 1, 2, or 3 cleanly on top! | Gets the blank promotion dialog fix onto your phone right away while you decide which wave to tackle next. |
