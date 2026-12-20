# Modciv — Core Mechanics, Feature Standpoint & Competitive Moat Specification

> **Status:** Architecture & Mechanics Baseline (`v0.2` → `v0.5`, Mechanics-First before Visual Art Overhaul)  
> **Companion Docs:** [MOBILE_4X_MARKET_AND_GAP_ANALYSIS.md](MOBILE_4X_MARKET_AND_GAP_ANALYSIS.md) · [ARCHITECTURE_AND_MOD_SCHEMA.md](ARCHITECTURE_AND_MOD_SCHEMA.md)  
> **Design Mandate:** Every basic and advanced mechanism below is **100% data-driven and mod-overhaulable** (preserving total-conversion capability across historical, colonial, sci-fi, and fantasy rulesets).

---

## 1. The 5-Pillar Competitive Moat (Why Modciv Stands Out)

No existing mobile 4X combines deep systemic strategy, phone-native ergonomics, fair AI, and total-overhaul modding. Modciv carves out an unclaimed blue-ocean category through **five interlocking moats**:

### Moat 1 — Semantic Zoom ("Micro ↔ Macro Natural Flow")
Pinch-zooming on a phone shouldn't just scale pixels up and down—it should **continuously transform information density and management scope** (inspired by *Google Maps* and *Supreme Commander*):
* **Zoom In (Tactical Micro):** Inspect tile yields, rivers, roads, builder actions, worked citizens, and individual unit slots inside an Army.
* **Mid Zoom (Operational Regional):** Clean maneuver map—Army strength banners, city build progress & stability dots, borders, active trade routes, and strategic resources.
* **Zoom Out (Strategic Atlas):** Zero "colored soup"—bold political shading, war/ally/vassal borders, trade corridors, stability heatmaps, and frontlines, allowing high-level imperial decisions in one gesture.

*Strategic Impact:* Solves mobile 4X's biggest paradox—**unlocks deep advanced systems (Stability, Trade, Vassals, Logistics) without ever overcrowding a 6-inch phone screen.**

### Moat 2 — Small Tactical Armies / Commanders (3–4 Units per Map Token)
Instead of dragging 30 individual hex tokens through narrow chokepoints on a touchscreen (Civ V/Unciv's late-game traffic jam) or spamming single overpowered units (Polytopia):
* **1 to 4 units travel and fight together as a single Tactical Army token** (capacity scales by era/tech/commander: e.g., `2 → 3 → 4`, 100% mod-configurable down to `1` for classic 1UPT mods).
* **Combined-Arms Synergy Inside the Army:** Frontline Melee shields Ranged/Siege units from counter-fire; Cavalry flanks; Anti-Cavalry counters Cavalry; Siege breaks city walls.
* **70% Fewer Late-Game Taps:** Escalates military scale and tactical depth while keeping the hex map clean, readable, and fast to command with one thumb.

### Moat 3 — Total-Overhaul Mobile Platform (Play-Store-Safe `.modciv`)
Not cosmetic skins or number tweaks—**complete systemic overhauls** (custom yields, species biology, army stack limits, worker modes, trade chains, diplomacy rules, victory engines, dilemmas, map generators, and semantic-zoom themes) delivered via safe declarative JSON + Abilities DSL (`0` executable mod code, `0` shady modded APKs).

### Moat 4 — Fair, Fog-Honest Tactical AI & Diplomacy With Memory
Directly fixes the #1 gameplay grievance across *Unciv*, *Civ*, and *Polytopia*:
* **Skill ≠ Cheating:** AI intelligence tiers (tactical combat evaluation, combined-arms recruitment, city-site scoring, wounded retreat, siege coordination) are cleanly separated from an explicit optional **Rival Yield Handicap** slider.
* **Provable Fog-of-War Honesty:** AI decisions only inspect tiles explored/visible to that AI nation (enforced by automated tests).
* **Diplomacy With Memory & Escrow:** Visible opinion ledger, trust reputation, escrow trade deals (no "take gold then declare war"), loyal allies (no artificial *Polytopia* "dominating" instant-betrayal), truces, border ceding, and **AI Capitulation / Tributary Vassals** to end won wars cleanly.

### Moat 5 — Offline Permanence, Adaptive Pacing & Zero-Server Async MP
* **Dynamic Pacing:** Match duration scales organically from the player's New Game setup (**Map Size × AI Count × Difficulty × Speed**), paired with a **"Previously On..." Session-Resume Recap** built for 10-minute phone sessions across days.
* **Deterministic Command Core:** Enables **1-Tap Safe Undo**, **Pass-and-Play (Hotseat)**, and **Serverless PBEM Turn-File Sharing** (exchange tiny 20 KB turn files over any messenger—never dies when a studio shuts down).

---

## 2. Firm Feature Standpoint (What Modciv Commits To vs. Rejects)

| Modciv Firmly Commits To (YES) | Modciv Explicitly Rejects (HARD NO) |
| :--- | :--- |
| **100% Offline-First, `<100 MB`, Zero Permissions** | Always-online DRM, account walls, telemetry, or subscription lock-outs |
| **Zero P2W, Zero Timers, Zero Gacha, Zero Ads** | Wait timers, energy bars, loot chests, paid combat boosts |
| **Touch-Native Safety & Transparency** (2-Tap Confirm, Exact Combat Preview, 1-Tap Undo, Nested Tooltips) | Single-tap suicide moves, hidden combat math, cramped shrunk desktop UIs |
| **Semantic Zoom Micro-to-Macro Flow** | Permanent UI clutter or forcing players through 5 nested ledgers to read empire health |
| **Combined-Arms Small Armies & Anti-Tedium Macro** | 40-unit hex traffic jams, manual worker herding, 50-turn won-game mop-ups |
| **Fair Fog-Honest AI + Transparent Diplomacy** | Suicidal AI propped up by infinite free units/happiness cheats and random betrayals |
| **Total-Overhaul Data-Driven Engine** | Hard-coding historical `base_empire` rules into GDScript simulation logic |

---

## 3. Semantic Zoom Specification (3-Tier Information & Control Flow)

Information density—icons, color shades, border styles, and HUD controls—adapts smoothly to camera zoom (`TouchCamera2D.zoom`), with optional manual tier-lock buttons for players who prefer a fixed lens.

| Zoom Tier | Zoom Range | What Is SHOWN on Each Tile / Map | What Is HIDDEN (De-Cluttered) | Active Context Controls |
| :--- | :--- | :--- | :--- | :--- |
| **Tier 1: Tactical (Micro)** | `zoom >= 1.35` | • Full terrain shading, elevation, **Rivers**, **Roads**<br>• **Tile Yield Pips** (Food/Prod/Gold/Sci/Culture)<br>• Worked-citizen highlight ring when city selected<br>• Detailed **Resource**, **Improvement** & **Ancient Ruin** icons<br>• **Army Unit-Slot Chips** (e.g., `[🛡][🛡][🏹][💣]`), individual HP/XP/Fortify icons<br>• Exact path cost & terrain defense badges | • Macro political fill opacity reduced to soft tint (keeps terrain crisp)<br>• Macro theater/diplomacy heat overlays | • Tile inspection & Builder improvement actions<br>• Army Split / Merge / Promote / Upgrade / Stance<br>• Manual City Citizen Tile Lock & Gold Tile Buy<br>• Exact 2-Tap Tactical Move & Combat Preview |
| **Tier 2: Operational (Regional)** *(Default Play Zoom)* | `0.70 <= zoom < 1.35` | • Crisp **Nation Outer Borders** (color-coded)<br>• **Army Banners** (Faction emblem, aggregate STR, unit-count pips `•••`, combined HP bar, active/idle dot, Stance icon)<br>• **City Banners** (Name, Pop, Defense, active build progress bar, **Stability status dot**)<br>• **Strategic & Luxury Resource** badges + **Ruins**<br>• Animated **Trade Route lines** (toggleable) & siege ring indicators | • Individual tile yield pips (unless Yield Lens toggled ON)<br>• Small improvement sub-labels & per-unit slot icons | • Fast Army maneuver, attack & siege commands<br>• City Production Queue, Rush-Buy & Governor Focus<br>• Trade Route assignment & Frontier management<br>• Smart Primary FAB turn cycling |
| **Tier 3: Strategic (Macro Atlas)** | `zoom < 0.70` | • **Bold Political Territory Shading** & thick Nation Borders<br>• **Diplomatic Border Coding:** Solid Crimson (At War), Solid Blue (Allied), Dashed Gold (Vassal/Tributary), Neutral White/Grey<br>• **Major Capitals & City Dots** (size scaled by Pop)<br>• **Empire Trade Corridors** & **Regional Army Threat Markers**<br>• Optional **Macro Lenses** (Political / Stability Heatmap / Resource Control / Victory Progress) | • All tile yields, improvements, roads, individual unit icons, and minor terrain noise | • Tap any rival territory → **Diplomacy Screen**<br>• Tap own region/city dot → **Empire Ledger / Governor Bulk Focus**<br>• Tap any flashing war/crisis hotspot → smoothly zooms straight to Tier 2/1 |

> **Mod Hook:** Mods can define custom `theme.zoom_tiers` thresholds and custom Macro Lens color ramps (e.g., `example_star_frontiers` can map Macro Lens to *Hyperlanes & Energy Grid* instead of *Trade & Stability*).

---

## 4. Basic Mechanisms Specification (Engine Tier 1)

All core loop mechanics required so Turns 1–80 feel tight, readable, strategic, and deeply rewarding.

### 4.1 Map, Terrain, Rivers, Roads & Exploration
* **Hex World (`odd-r`):** Terrain base yields, movement cost, defense bonus (`terrains.json`), plus features (`features.json`), luxury/strategic resources (`resources.json`), and impassable barriers.
* **Rivers (Hex-Edge Geometry):**
  * Stored deterministically on hex edges (`tile.river_edges` bitmask `0..5`).
  * **Economic Benefit:** Adjacent tiles gain `+1 Food` (or mod-defined yield) and grant **Fresh Water** to cities (+2 Population stability cap / +15% growth).
  * **Tactical Penalty:** Crossing a river edge consumes remaining movement (unless connected by a Road/Bridge tech) and applies **`-20%` Combat Penalty** when attacking directly across a river.
* **Roads / Infrastructure:** Built by Builders (or auto-laid by Trade Routes!). Halves movement cost (`0.5` move per hex), ignores river crossing penalty once Engineering/Bridge tech is unlocked, and links cities to the Capital for a **City Connection Gold/Stability bonus**.
* **Ancient Ruins / Anomalies (Exploration Dopamine):** Scattered neutral discovery sites revealed while exploring. Stepping on one grants an immediate reward (Treasury Gold, Tech Eureka Boost, +1 Pop to nearest city, Free Scout/Supply, Map Reveal, or Unit XP)—making early scouting genuinely exciting.
* **Visibility & Fog of War:** Unexplored → Explored (last-known terrain/cities, units hidden) → Active Sight (elevated tiles like Hills boost sight +1; Forests/Mountains block line-of-sight unless unit is elevated).
* **Zone of Control (ZoC):** Hostile combat armies exert ZoC onto all 6 adjacent land/coastal hexes. Moving from one enemy-ZoC hex directly into another enemy-ZoC hex immediately ends movement (preventing enemies from casually walking past defensive choke lines!).

### 4.2 Small Tactical Armies & Combined-Arms Combat
* **Army Container Model (`GameState.armies` + `GameState.units`):**
  * Each combat unit belongs to an **Army** on a hex (`1` Combat Army + `1` Civilian unit allowed per hex).
  * **Army Capacity:** Starts at `config.base_army_capacity` (`2` in Ancient Era) and expands via Tech/Policies/Commanders to **`3` (Classical) → `4` (Medieval+)**. *(Mods can set `base_army_capacity = 1` and `max_army_capacity = 1` for pure 1UPT!)*
  * **Army Movement:** An Army moves at the speed of its slowest member (or gains `+1 Move` if led by a promoted Commander/Logistics perk).
  * **1-Tap Split / Merge / Transfer:** Moving a friendly Army onto another friendly Army with spare slots merges them (up to capacity); tapping an Army at Tactical/Operational zoom lets you detach 1+ units onto an adjacent empty hex in 1 tap.
* **Combined-Arms Roles (Anti-Unit-Spam):**
  * **`melee` (Frontline):** Absorbs incoming melee hits, protects backline units in the same Army, can capture cities, exerts ZoC, gains Fortify bonus.
  * **`anti_cavalry` (Counter):** `+40%` combat bonus vs. `cavalry` units inside the opposing Army.
  * **`cavalry` (Flanker):** High movement (`3–4`), `+20%` flanking bonus when engaging an enemy already adjacent to another friendly Army, can move after attacking (`hit_and_run` flag).
  * **`ranged` (Support):** Fires from Range `2` OR fires a **Support Volley** from behind friendly `melee` units inside the same Army without taking melee counter-damage (unless frontline collapses!).
  * **`siege` (Breacher):** `+75%` vs. Cities/Walls, strips City Defense/Fortifications rapidly, fragile if caught without `melee` screening.
  * **`naval` / `embarked`:** Naval armies control coastal/ocean hexes, bombard coastal cities, and escort embarked land armies (embarked armies are vulnerable if unescorted).
* **Army Tactical Stances (1-Tap Toggle, Zero Sub-Battle Drag):**
  * **Balanced** (default): Standard offense/defense.
  * **Fortify / Entrench** (costs turn): Ramps `+15%` Defense turn 1 → `+25%` turn 2+, +5 extra HP healing.
  * **Assault / Charge:** `+15%` Attack, `-15%` Defense (for decisive breakthroughs).
  * **Skirmish / Screen:** Ranged units fire at full efficiency while taking reduced return damage, cannot capture cities.
* **Deterministic-Leaning Combat Formula & Exact Preview:**
  * Every engagement computes **Frontline Clash + Support Fire + Counter-Role Bonuses + Terrain/River + Flanking (+10% per adjacent friendly Army) + Stance + Promotions + Wounded Penalty** with minimal RNG (`±5%` max or deterministic `0%` option in settings) so players win by positioning, never RNG frustration.
  * **Pre-Combat Preview Card** shows: Predicted HP lost on both sides, which unit slots are at lethal risk (`☠`), and every modifier line-item BEFORE confirming!
* **Unit Lifecycle:**
  * **XP & Branching Promotions:** Surviving units earn XP and unlock meaningful perks (`Shock`, `Cover`, `Siegecraft`, `March`, `Logistics`, `Field Medic`) + instant `+25 HP` heal.
  * **Gold Unit Upgrades:** In friendly territory, upgrade an obsolete veteran unit (e.g., `Warrior → Swordsman`) for Gold while keeping all XP & Promotions—so veterans feel precious across eras!
  * **Healing:** Passive end-of-turn healing (`+10` neutral, `+15` friendly territory, `+25` garrisoned in city, `0` when a city is under Siege).

### 4.3 Hybrid Builders, Cities & Core Economy
* **Hybrid & Moddable Improvement System (`config.improvement_mode`):**
  * **`builder_charges` (Default in `base_empire`):** Builders have `3` Charges (upgradeable to `4–5` via policies/techs) and build improvements **instantly** on tap (eliminating 6-turn waiting boredom!). Consumed when charges hit `0`. Includes a **Guarded Auto-Build** button (`Auto-Improve: Prioritize Resources & Food; Never Clear Forests`).
  * **`classic_worker` (Mod Option):** Infinite-charge Workers taking multi-turn build progress.
  * **`city_direct` (Mod Option):** No worker units—tap owned tiles in Tactical Zoom to construct improvements with Gold or City Production.
* **Cities & Citizen Tile Working:**
  * A city works **`1` (City Center) + `Population`** hexes within its owned borders (up to `max_city_work_radius: 2` or `3`).
  * **Smart Auto-Assign by Default** (zero phone micro!) governed by a 1-tap **City Focus Preset** (`Balanced / Growth / Production / Gold / Science / Culture`), plus optional **Manual Tile Pin/Lock** in Tactical Zoom.
* **Culture Border Growth & Gold Tile Purchase:**
  * Cities accumulate Culture to organically claim the highest-value adjacent unowned hex (prioritizing Resources & Rivers), visibly showing `"Next Border Tile in X turns"`.
  * Players can also spend Treasury Gold to buy any adjacent border hex immediately in Tactical Zoom.
* **Production Queue, Gold Rush-Buy & Upkeep:**
  * **Queue up to 5 items** (units, buildings, wonders, repeatable city projects) so cities never demand attention every 2 turns.
  * **Gold Rush-Buy:** Instantly purchase units or buildings in emergencies (scales with remaining production cost).
  * **Maintenance & Deficit Rule:** Buildings & Military Units incur per-turn Gold upkeep; if Treasury hits `0` with negative income, deficit is deducted from Science first and units suffer `-10%` Combat Strength ("Unpaid Troops")—cleanly capping infinite army spam.
* **City Defense, Siege State & Capture Choices:**
  * Cities have scaling Defense, HP, and Ranged Bombardment (enhanced by Walls & Garrisoned Army).
  * **Siege State:** When all passable adjacent hexes around a city are under enemy ZoC (or occupied), the city enters **Besieged** state—halting its end-of-turn HP regeneration until the ring is broken!
  * **Capture Choice Modal:** Upon taking a city, choose:
    1. **Annex** (full control, temporary Unrest stability penalty),
    2. **Puppet / Autonomous** (zero micromanagement! Runs on AI Governor, feeds 75% Gold/Science, lower stability penalty), or
    3. **Raze** (destroys non-capital settlement over 2 turns to avoid overextension).

### 4.4 Dynamic Match Pacing, Tech Tree & Victories
* **Customizable Match Scaling (`MatchSetupConfig`):**
  * Player chooses: **Map Size** (`Tiny 16×12`, `Small 22×16`, `Medium 28×20`, `Large 36×24`), **AI Opponents** (`1–7`), **AI Skill Tier** (`Novice / Standard / Tactical / Grandmaster`), **Optional AI Yield Handicap** (`None / +15% / +30% / +50%`), **Game Speed** (`Blitz 0.55×`, `Standard 1.0×`, `Marathon 1.75×`), and **Optional Turn Limit** (`Off / 50 / 100 / 150`).
  * Engine scales Tech costs, Policy costs, Production costs, Growth curves, and Victory thresholds smoothly from `speed_multiplier` × `map_scale_factor` so every combination feels balanced—never rushing past units in 3 turns and never dragging forever.
* **Era-Gated Tech Tree With Eureka Boosts:**
  * 4 rich eras in `base_empire` (**Ancient → Classical → Medieval → Renaissance**) with prerequisite graph, unlock badges, and a **Search Bar**.
  * **Optional Eureka Boosts** (`25–30%` cost discount from gameplay feats, e.g., *"Build a Mine → Boost Bronze Working"*, *"Kill an enemy with an Archer → Boost Archery"*) reward active play over passive clicking.
* **Branching Policies & Asymmetric Factions:**
  * Culture fills Policy threshold; each Policy card previews its **live empire delta** (`"+8 Gold/turn, +2 Stability"`) before adopting.
  * Every Civilization/Species has a distinct playstyle (unique passive ability, unique unit, unique building/improvement, optional biological/terrain overrides).
* **4 Viable Victory Conditions (All Data-Driven in `victories.json`):**
  1. **Domination:** Control all original Capitals (or force remaining rivals into **Capitulation/Vassalage**!).
  2. **Science:** Research capstone era techs & complete the **Grand Project** (e.g., *Grand Observatory* / *Starship Launch*).
  3. **Culture / Wonder:** Reach scaled Culture threshold OR construct Capstone Wonders + Cultural Dominance.
  4. **Economic / Hegemony (or Score on Turn Limit):** Dominate Trade/Treasury reserves & Diplomatic Alliances/Vassals.

### 4.5 Touch-First Core Controls & Session Respect
* **2-Tap Preview → Confirm:** Tap 1 shows movement path / remaining moves OR opens the **Combat Preview Card**; Tap 2 confirms. Zero accidental fat-finger disasters.
* **1-Tap Safe Undo Stack:** Reverts the last command(s) in the current turn whenever no hidden fog-of-war or random combat roll was revealed (plus an optional *"Casual Full Undo"* toggle for relaxed solo play).
* **Complete Smart Primary FAB:** Priority cycle: `Ready Promotions → Actionable Armies → Actionable Civilians → Idle Cities → Pick Tech → Affordable Policy → Pending Diplomacy → End Turn`.
* **Actionable Turn Feed & "Previously On..." Resume Recap:**
  * Every turn collects structured events (combats, completed builds, city growth, border expansion, war declarations, wonders, ruins) into clickable icons that pan/zoom straight to the location.
  * Reopening a saved match shows a clean 4-line **Resume Recap Card** (*Turn, Active Wars, Current Research, Top Threat/Goal*) so 10-minute phone sessions feel effortless.

---

## 5. Advanced Mechanisms Specification (Engine Tier 2)

Every system below is designed to live at its natural **Semantic Zoom tier** and be individually toggleable via `config.enabled_mechanics`.

### 5.1 Local City Stability (Transparent Alternative to Global Happiness)
* **Why:** Replaces *Civ V/Unciv*'s opaque global happiness cliff with intuitive, city-level cause and effect.
* **Scale:** Each city has Stability from **`-10` to `+10`** (visualized as a crisp dot on Operational City Banners and a Heatmap in Macro Atlas Zoom):
  * **Positive Drivers:** Luxury resources (empire-wide distribution), Fresh Water/Rivers, Garrisoned Army (`+2`), Civic buildings (Monument, Amphitheater, Temple), Policies, Capital proximity.
  * **Negative Drivers:** Starvation, Overpopulation without housing/granary, Recent Conquest Unrest (`-5`, decays `+1/turn`), War Exhaustion, Severe Overextension (many distant cities).
  * **Effects:** High Stability (`+4+`) grants `+10%` Yields; Low Stability (`-3` to `-6`) reduces Yields `-20%`; Critical Unrest (`<= -7`) risks spawning a Rebel Raider or flipping to a Free City (warned 3 turns ahead!).

### 5.2 Trade Routes & Moddable Goods Chains
* **Trade Route Slots:** Unlocked via Techs/Markets/Harbors (e.g., 1 base + 1 per Market/Harbor). Assigned cleanly from a **Trade Planner** sorted by best yield with routes rendered as gentle animated paths at Operational/Macro zoom.
* **Domestic Trade Routes:** Send Food & Production from an established core city to bootstrap a brand-new frontier settlement (solves *"new late-game cities are useless"*!).
* **International Trade Routes:** Generate Gold + Science + `+10 Diplomatic Trust` for both empires—and can be **plundered** by enemy Cavalry or Privateers during war!
* **Optional Goods Chains (`enabled_mechanics.goods_chains`):** Raw goods harvested on tiles (`Sugar`, `Cotton`, `Ore`) convert via city buildings (`Distillery → Rum`, `Weaver → Cloth`) for high-margin Home Market or international export—used by `example_colony_trade` or toggleable in any overhaul mod!

### 5.3 Diplomacy With Memory, Trust, Escrow & Vassalage
* **Transparent Opinion Ledger:** Tapping any leader shows the exact numeric breakdown (`+20 Active Trade`, `+15 Shared Foe`, `-15 Border Friction`, `-30 Surprise War`)—never mysterious AI rage.
* **Trust / Reputation (`0–100`) & Escrow Deals:**
  * Per-turn Gold/Resource leases draw from **escrowed treasury commitments**; declaring surprise war on a trade partner or breaking a 10-turn Truce inflicts a global **Treacherous** penalty that all nations remember.
  * **Loyal Allies:** Long-standing Allies do **not** randomly backstab the player solely for leading in score (fixing *Polytopia*'s #1 diplomacy complaint); rivals instead form logical defensive coalitions if threatened militarily.
* **Treaty Toolkit:** Open Borders, 10-Turn Non-Aggression Truce, Trade Deal (Gold / Strategic Resources / Luxuries / City Ceding), Research Agreement, Defensive Pact, Full Alliance, Demand Tribute.
* **AI Capitulation & Tributary Vassalage (Anti-Mop-Up Closer!):**
  * When an AI empire loses its military power and ≥50% of its cities (or faces overwhelming odds), it can offer—or accept—**Capitulation as a Tributary Vassal**.
  * A Vassal keeps autonomous AI governance (zero extra micro for you!), pays `25%` Gold/Science tribute, grants Open Borders + Military Support, and counts as conquered for Domination Victory!

### 5.4 Independent Free Cities, Raiders & Lightweight Narrative Dilemmas
* **Neutral Raiders / Barbarians:** Spawn in dark Fog-of-War camps during early/mid game; clearing camps gives Gold + Army XP + prevents stagnant early turns.
* **Independent Free Cities (City-States):** Minor neutral settlements on the map offering simple quests (*"Clear nearby Raider camp"*, *"Send a Trade Route"*) for **Patronage Bonuses** (bonus Food/Science/Gold/Mercenaries) or diplomatic Annexation.
* **Lightweight Narrative Dilemmas (`dilemmas.json`, 100% Moddable):**
  * Rare, crisp 2-tap events every ~12–18 turns triggered by real game state (e.g., *Bumper Harvest*, *Frontier Guild Charter*, *Plague Outbreak*, *Defector General*) offering 2–3 meaningful trade-offs—giving every run memorable emergent stories without walls of text.

### 5.5 Macro Automation & Governance Guardrails
* **City Governor Focus:** Toggle any city to `Manual` or `Governor: Growth / Industry / Science / Treasury / Military` (automatically queues smart buildings/projects while letting you override anytime).
* **Reusable Build Templates:** Save a 3–5 item starter build order (e.g., *Granary → Monument → Walls*) and apply it to any new city with 1 tap.
* **Repeatable City Projects:** Once key infrastructure is built, assign `Commercial Investment`, `Research Grant`, or `Cultural Festival` so late-game cities never nag you every turn.
* **Auto-Explore & Guarded Auto-Builder:** 1-tap unit toggles with clear guardrails (scouts chase fog & ruins, flee lethal threats; builders improve resources/yields without bulldozing protected terrain).
* **Empire Ledger Drawer:** Accessible in 1 tap (especially at Macro Zoom)—sortable table of all Cities (Pop, Stability, Build, Yields) and Armies (Strength, Status, Location) with instant jump-to-hex.

### 5.6 Fair, Fog-Honest Tactical AI Architecture
* **Hard Separation:**
  * **AI Skill Tier (`Novice / Standard / Tactical / Grandmaster`):** Controls lookahead depth, city-site scoring accuracy, combat-odds simulation, siege preparation, focus-fire targeting, retreat thresholds, and victory focus.
  * **Rival Handicap (`0%` default, optional `+15% / +30% / +50%`):** Explicitly labeled resource bonus for players who want Deity-style uphill challenges.
* **Fog-Honest Visibility Filter:** All AI planning functions read through a filtered view (`GameState.get_visible_snapshot(ai_nid)`)—automated unit tests assert that changing hidden tiles/units outside AI sight **never** alters AI commands!
* **Tactical & Strategic Heuristics:**
  1. **Smart City-Site Scoring:** Evaluates 2-ring yields, Rivers/Fresh Water, Strategic/Luxury resources, defensibility, and border spacing before settling.
  2. **Combined-Arms Army Assembly:** Builds balanced armies (Frontline Melee + Ranged + Siege when targeting walled cities) instead of single-unit spam.
  3. **Tactical Combat Search:** Previews combat outcomes before attacking; focuses fire to finish wounded targets; retreats crippled veterans (`<35% HP`) to heal; avoids suiciding across rivers into fortified hills.
  4. **Committed Victory Planning:** Picks a coherent victory path (Domination / Science / Culture / Economic) based on faction traits & map position, and coordinates diplomacy accordingly.

---

## 6. Total-Overhaul Mod Compatibility Contract

Every new mechanic extends our existing `Ruleset` + `AbilitiesDSL` architecture cleanly so **zero assumptions are hardcoded**:

| System | Mod Override Hook | Example Total-Conversion Override (`example_star_frontiers`) |
| :--- | :--- | :--- |
| **Army Stacking** | `config.base_army_capacity`, `config.max_army_capacity`, ability `army_capacity:+1` | Space Fleets (`4` ships per Fleet by default, `6` with Flagship Commander!) |
| **Worker Mode** | `config.improvement_mode` (`builder_charges` / `classic_worker` / `city_direct`) | `city_direct` Orbital Infrastructure built straight from Starbases |
| **Rivers & Roads** | `config.enable_rivers`, `config.road_move_multiplier`, `terrains.json` | Space Warp Lanes & Nebula Dust Belts instead of Rivers & Roads |
| **Stability** | `config.enable_stability`, `config.stability_rules` | *Network Coherence* for machine empires, *Morale* for human fleets |
| **Trade & Goods** | `config.enabled_mechanics.trade_routes`, `goods_chains`, `goods.json` | Interstellar Freighters trading Helium-3 → Antimatter Cells |
| **Diplomacy & Vassals** | `config.enabled_mechanics.diplomacy_memory`, `vassals`, `capitulation` | Hegemony Protectorates & Galactic Federation Treaties |
| **Dilemmas & Ruins** | `dilemmas.json`, `ruins_rewards.json` | Derelict Precursor Relics & Deep-Space Anomalies |
| **Semantic Zoom** | `theme.zoom_tiers`, `theme.macro_lenses` | Tactical Sector Grid → System Operations → Galactic Star-Map |

---

## 7. Locked Scope Razor & Staged Execution Plan (`v0.2` → `v0.5`)

> **Strategy (Agreed Scope Razor):** Nail the **Core Loop + 5-Pillar Moat** first (tested end-to-end headlessly and on real Android phones) before adding secondary economic/narrative layers or final art assets. Every milestone must keep wireframes legible on a 6-inch screen.

### Core Safeguards Locked Into Design
1. **Small Army Early-Game Cap:** Base game starts at `base_army_capacity: 2` (preventing an empty early map while still enabling basic melee+ranged pairs) and scales to `3` → `4` via Classical/Medieval tech—never stuffing the entire Turn-10 force into one blob. Combat Preview & logs always itemize each role's contribution (*Frontline, Support Volley, Anti-Cavalry, Flanking*).
2. **Smooth Semantic Zoom + Explicit Tier Pill:** Smooth fade transitions across `Tactical | Regional | Atlas` paired with a clickable HUD tier indicator so players never feel disoriented or lose track of buttons while pinching.
3. **Role-Tagged Fair AI:** Every mod unit/yield carries semantic tags (`combat_class`, `ai_role`, `role`) so the fog-honest AI stays genuinely competent across both `base_empire` and Total Conversions (`example_star_frontiers`), validated via automated fog-isolation tests.
4. **Keep `base_empire` Tight:** Goods Processing Chains (`Sugar → Rum`) remain cleanly modular inside `example_colony_trade`; Local Stability heatmaps, Trade Route networks, Free Cities/Quests, Narrative Dilemmas, and Build Templates are explicitly deferred to `v0.4` until the core 100-turn loop is rock-solid.

---

### Milestone 1 (`v0.2` — Core Mechanics, Touch Safety, Fair AI, Diplomacy & Semantic Zoom) — *ACTIVE BUILD*
1. **World & Tactical Map Depth:** Procedural hex-edge **Rivers** (fresh water + crossing & attack penalties), **Roads** (`0.5` move cost + bridge crossing), **Zone of Control (ZoC)**, **Ancient Ruins / Anomalies**, **Gold Unit Upgrades**, and **City Siege State**.
2. **Small Tactical Armies & Combined-Arms Combat:** Multi-unit hex Armies (`base_army_capacity: 2` → `3`/`4` via tech; `1` for classic 1UPT mods), 1-tap **Split / Merge / Move Army**, **Army Stances** (`Balanced / Fortify / Assault / Skirmish`), Frontline screening + Ranged/Siege Support Volley + Anti-Cavalry/Flanking counters, and shared **Exact Combat Preview API**.
3. **Hybrid Builders & Full City Economy:** `config.improvement_mode` (`builder_charges` default with 3 charges + `classic_worker` + `city_direct`), **Citizen Tile Working** (Smart Auto + Focus Presets + Manual Pin), **Culture Border Growth + Gold Tile Purchase**, **Production Queue (up to 5)** + **Gold Rush-Buy** + Repeatable City Projects, Upkeep/Deficit rule, and **City Capture Choices (Annex / Puppet / Raze)**.
4. **Dynamic Match Setup & Touch-Safe Flow:** Customizable **Map Size × AI Count × AI Skill × AI Handicap × Speed × Turn Limit**, **2-Tap Preview → Confirm** + **Combat Preview Card**, **1-Tap Safe Undo Stack**, **Complete Smart Primary FAB**, **Turn Event Feed**, **"Previously On..." Resume Recap**, and **3-Tier Semantic Zoom** (`Tactical | Regional | Atlas`).
5. **Fair Fog-Honest AI & Diplomacy With Memory:** Visibility-filtered AI (provably fog-honest), city-site fertility scoring, combined-arms recruitment, combat-preview search & wounded retreat; Diplomacy with visible **Opinion Ledger**, **Trust**, **10-Turn Truces**, **Alliances**, and **AI Capitulation / Tributary Vassalage**.

### Milestone 2 (`v0.3` — Tech Tree Graph, Eurekas & Macro Polish)
1. **Visual Scrollable Tech Tree Graph** with prerequisite connectors, unlock previews, and keyword Search + **Eureka Boosts**.
2. **Empire Ledger Drawer**, **Auto-Explore** & **Guarded Auto-Builder**, **Nested Tap-to-Inspect Tooltips**, and **Auto-Generated Cross-Linked Codex**.

### Milestone 3 (`v0.4` — Modular Advanced Systems)
1. **Local City Stability** (city banner dot + Macro heatmap + unrest warnings).
2. **Trade Routes (Domestic & International)** + Trade Planner + Plundering.
3. **Independent Free Cities, Neutral Raiders & Moddable Narrative Dilemmas (`dilemmas.json`)**.

### Milestone 4 (`v0.5` — Dedicated Visual Art, Juice & Ecosystem Pass)
1. **Stylized Cartographic Visuals & Non-Blocking Animations** across all 3 Semantic Zoom tiers + layered tactile SFX.
2. **Official In-App Mod Hub + Conflict Diff Inspector**, **Touch Map/Scenario Editor**, **Interactive Tutorial**, and **Hotseat + Serverless PBEM Async Multiplayer**.

