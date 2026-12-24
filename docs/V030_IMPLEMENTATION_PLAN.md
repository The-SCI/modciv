# Modciv — Implementation Plan `v0.2.16` → `v0.3.3` (Reviewed v2)
## Sample A Zoomable Trees · HUD Split · Wave 3 Mobile UX · Wave 4 Strategy Depth

> **Baseline:** `v0.2.15-alpha` (`4ce00e5`) + uncommitted local fixes · **410 passed / 0 failed / 0 stderr bytes** · Godot 4.4.1 typed GDScript · offline-first Android.
> **Repo copy:** [docs/V030_IMPLEMENTATION_PLAN.md](V030_IMPLEMENTATION_PLAN.md) (kept in sync with this artifact).

### What changed in this review
| # | Fix / Improvement |
| :- | :--- |
| 1 | **Fact fixes against the code:** `ai_handicap_pct` only works for values > 0 (no "−15% AI" possible today) → presets remapped. `SAVE_SCHEMA_VERSION` is `1` → new mechanics bump it to `2`. The pathfinder does **not** block entry into foreign territory at peace, so "Open Borders" needs a new rule to mean anything → added as an open decision. 5 promotions exist today; there is no AI simulation harness yet → added. |
| 2 | **Release cadence:** the built fixes ship now as `v0.2.16`, the tree redesign ships alone as `v0.2.17`, and Wave 3 becomes `v0.3.0`. Smaller releases mean less risk and users get fixes sooner. |
| 3 | **Numbering:** the tree work is now **W3.1**, matching [NEXT_PHASE_ROADMAP.md](NEXT_PHASE_ROADMAP.md). |
| 4 | **Q2 split made safe:** one module per commit, thin delegate wrappers keep every public method name, and tests run after each step. |
| 5 | **Sample A made concrete:** a pure, testable layout engine (works for any mod's tree, with cycle protection); a gesture state machine for pinch vs pan (the roadmap's #1 UX risk); fast preview scaling during a pinch, then a crisp re-layout when the fingers lift; less detail at low zoom; the existing test APIs are kept. |
| 6 | Every work item now lists **effort, acceptance criteria, test count, tutorial updates, and visual-QA screenshots**. Wave 4 now has **data schemas**, AI hooks, save migration, and a **sim harness**. |
| 7 | Added a **risk register**, **open decisions**, a **deferred** list, and the user's **UX rules** in the Definition of Done. |

**Effort scale:** S = under one work session · M = 1–2 sessions · L = 3+ sessions.

---

## 0. Release Train

```mermaid
flowchart LR
    R16["v0.2.16-alpha<br/>Stack Cycling + Visual Tech Unlocks<br/>(already built)"] --> P0["Phase 0<br/>Q2 HUD Split + Q3 Visual CI<br/>(internal, no release)"]
    P0 --> R17["v0.2.17-alpha<br/>W3.1 Sample A Trees + Zoom<br/>Tech and Policy"]
    R17 --> R30["v0.3.0-alpha<br/>W3.2 Diplomacy, W3.3 Setup,<br/>W3.4 City Sheet, W3.5 Lenses"]
    R30 --> R31["v0.3.1<br/>W4.4 Promotions + W4.1 Stability"]
    R31 --> R32["v0.3.2<br/>W4.2 Dilemmas + W4.6 Eureka"]
    R32 --> R33["v0.3.3<br/>W4.3 City-States + W4.5 AI and Pacts"]
```

| Release | Contents | Effort | Ship gate (tests) |
| :--- | :--- | :- | :- |
| `v0.2.16-alpha` | §1 already-built fixes | S | 410+ |
| *(internal)* | Q2 + Q3 | M + M | 410+ unchanged, visual CI green |
| `v0.2.17-alpha` | W3.1 Sample A Tech + Policy trees with zoom | L | ~428+ |
| `v0.3.0-alpha` | W3.2–W3.5 | L | ~455+ |
| `v0.3.1`–`v0.3.3` | Wave 4, two mechanics per release | L each | +15–25 each, plus the 100-turn sim |

> [!IMPORTANT]
> **Decision needed:** ship `v0.2.16` now (recommended), or fold everything into one big `v0.3.0` as the previous draft said?

---

## 1. Already Built Locally → `v0.2.16-alpha`

| Item | What changed | Files |
| :--- | :--- | :--- |
| **Continuous stack and city cycling** | Each tap on a stacked hex moves to the next entity: `Unit 1 → Unit 2 → … → City → Unit 1`. On a hex with a single entity, a second tap deselects. The bottom-right `✕` always deselects. | [game_scene.gd](../src/ui/game_scene.gd) |
| **Clear tech unlocks** | Sprite pills on each tech card (Units, ⭐ Unique, Buildings, 🌟 Wonders, Improvements, 🏆 Victory, → Leads to). The first tap selects a tech and fills a docked `TechInlineInspector`; the second tap opens details. The detail modal shows sprite cards. Fixed: the List View showed rival civs' Unique Units. | [tech_tree_canvas.gd](../src/ui/tech_tree_canvas.gd), [game_hud.gd](../src/ui/game_hud.gd), [guided_tutorial.gd](../src/ui/guided_tutorial.gd), [tutorial_codex.gd](../src/ui/tutorial_codex.gd), [run_tests.gd](../tests/run_tests.gd) |

**Steps:** bump `APP_VERSION`, the `main_menu.tscn` subtitle, version code 17 in `export_presets.cfg.template`, and the `release-apk.yml` notes (escape every backtick). Then run tests (0 failed / 0 stderr) and xvfb QA at 1280×580, commit, push `main`, and push the tag.

---

## 2. Phase 0 — Code Health (`Q2` + `Q3`, internal)

### Q2 — Split `game_hud.gd` (7,209 lines) · M
**Mechanism:** each module is a `RefCounted` helper class (`class_name HudTechPolicy` and so on) holding a `hud: GameHUD` reference. `GameHUD` keeps **one-line delegate wrappers** for every method that tests or `game_scene.gd` call, so no call site changes:
`open_tech_modal`, `open_tech_detail_modal`, `open_policies_modal`, `_describe_tech_unlocks`, `_configure_modal_layout`, `modal_list`, and the drawer/promotion entry points.

| Step (one commit each) | Module | Moves | Target size |
| :- | :--- | :--- | :- |
| 1 | `src/ui/hud/hud_modal_layout.gd` | `_configure_modal_layout`, auto-fit and clamping, card/chip/thumb builders | ~550 |
| 2 | `src/ui/hud/hud_tech_policy.gd` | tech/policy modals, inline inspectors, unlock cards *(Phase 1 builds on this)* | ~950 |
| 3 | `src/ui/hud/hud_promotion.gd` | Promotion dialog, Unit Inspector, Empire Hub | ~900 |
| 4 | `src/ui/hud/hud_diplomacy.gd` | World Hub diplomacy, trade, victory race, turn log | ~950 |
| 5 | `src/ui/hud/hud_city.gd` | Manage City, queue rows, item detail | ~1,300 |
| — | `game_hud.gd` (what remains) | top bar, Context Drawer, Builder Ribbon, alert rail, versus card, popovers, signals | ≤ 2,500 |

* **Rules:** move code only, with no logic changes in the same commit. Run the full suite after every step.
* **Done when:** 410+ tests pass, 0 stderr bytes, no UI file is over 2,500 lines, and xvfb screenshots show no visible changes.

### Q3 — Visual Regression CI · M
* `tests/visual/run_visual_qa.gd` (`extends SceneTree`): loads real scenes, opens each screen, saves PNGs to `user://visual_qa/`, and asserts the following:
  * every visible `Control` stays inside the viewport and inside its parent modal (**no clipping or off-screen content**);
  * no `ScrollBar` is visible inside small panels (`ContextDrawer`, `TopBar`, `BuilderRibbon`, inline inspectors, `PromotionDialog`, `CombatVersusCard`, coach cards);
  * coach-card spotlights don't overlap their cards; each `Label` fits its own rect (no visible overflow).
* **Screens (v1):** Main Menu · Match Setup · HUD with a unit selected · HUD with a city selected · Builder Ribbon · Tech Tree + Inspector · Tech Detail · Policy Tree · Promotion · Versus Card · Settings Mixer · Codex · all 22 Guided coach cards. Later features add their screens here (listed per item below).
* **Resolutions:** 1280×580 (tight landscape phone) and 1280×720.
* **CI:** a new job in [ci.yml](../.github/workflows/ci.yml) reuses the Godot 4.4.1 download, runs `apt-get install xvfb`, then `xvfb-run -a godot4 --rendering-driver opengl3 …`, and uploads the PNGs with `actions/upload-artifact` for review.
* **Done when:** the job is green on `main`, and a deliberately broken layout (a test-only fixture) makes it fail.

---

## 3. W3.1 — Sample A Organic Trees + Zoom → `v0.2.17-alpha` · L

Replaces the grid layout and vertical bus connectors with **Sample A (left→right Bezier limbs)** on **both** trees, with zoom in and out.

### 3.1 Pure layout engine — `src/ui/hud/tree_graph_layout.gd`
A `RefCounted` class with a static `compute(nodes: Array[Dictionary], opts: Dictionary) -> Dictionary`. It uses no Node APIs, so it can be unit-tested headless.
* **Input** for each node: `{id, prereqs[], branch, column_hint}`. For techs, `column_hint` is the era index (keeps the era chips meaningful). For policies, the column is the depth (all policy JSON `tier` values are 1).
* **Output:** `{positions: {id: Vector2}, columns: {id: int}, primary_edges[], secondary_edges[], roots[], size: Vector2}` in **unscaled units**.
* **Algorithm:**
  1. **Topological sort (Kahn).** Nodes caught in a cycle or with a missing prereq go into a trailing "Unsorted" column with a `push_warning`; the layout never crashes on a bad mod.
  2. **Column:** `max(column_hint, longest_path_depth)`, so a child is always to the right of its parents.
  3. **Primary parent:** prefer a prereq in the same branch, then the prereq in the right-most column (shortest limb), then the lowest `id`. This keeps results deterministic. Every other prereq becomes a secondary cross-link.
  4. **DFS slotting:** leaves take evenly spaced rows. A parent sits at the vertical midpoint of its children. Separate root trunks get a `+0.75 row` gap.
  5. **Collision pass:** in each column, sort by y and push nodes down to keep a minimum gap, then re-center parents once more. Total cost is `O(n log n)`.
* Works with multiple roots, mods with no branches (*Star Frontiers*, *Colony Trade*), and nodes with no prereqs.
* **Budget:** ≤ 2 ms for 60 nodes on desktop. The CI test asserts ≤ 20 ms so it isn't flaky.

### 3.2 Rendering (`TechTreeCanvas` / `PolicyTreeCanvas` `_draw()`)
* **Primary limbs:** cubic Bezier from the parent's right port to the child's left port, `dx = max(42, Δx·0.52)`, sampled in 16 steps with `draw_polyline(antialiased)`. Width 3.4 px × zoom, branch color, ending in a bud dot.
* **Cross-links:** 1.6 px, dashed 6/5, alpha 0.40. A **`Links`** toggle chip in the header (icon + one word) shows or hides them.
* **Branch colors** come from data first (`branch` → `ui_theme` palette, with a hash-based color for unknown mod branches): Civic emerald, Maritime azure, Scholarship amethyst, Military crimson, Commerce gold, Ideology rose.
* **Policy forks:** a crimson dashed tie with a centered `✕` badge between `mutually_exclusive` pairs. The 3-way ideology group is drawn as a triangle of ties around a single shared `✕` hub.
* **Lineage highlight:** tapping a node turns its ancestors and descendants gold (4.2 px) and dims everything else to `modulate.a = 0.25` over 120 ms. Tapping empty background clears it. A second tap on the selected node opens Details (as today).

### 3.3 Zoom and pan — `ZoomableTreeView` (wraps the existing `TouchScrollContainer`)
* **Range:** 0.55×–1.45× (supersedes the roadmap's 0.7–1.4). Steps: 0.55 · 0.70 · 0.85 · 1.00 · 1.20 · 1.45. The effective scale is `ui_scale × zoom`, so the player's UI Scale setting still applies.
* **Gesture state machine** (unit-tested with synthetic `InputEventScreenTouch` / `InputEventScreenDrag` events):

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Press: finger 1 down
    Press --> Pan: moved more than 10 px
    Press --> Idle: up within 350 ms (tap)
    Press --> Pinch: finger 2 down
    Pan --> Pinch: finger 2 down
    Pan --> Idle: finger up (fling inertia)
    Pinch --> Settle: one finger up
    Settle --> Idle: all fingers up
```

  * A tap is sent to a card **only** from `Press`. Starting a pan or pinch cancels the pending tap, so you never open a tech by accident while zooming.
  * `Settle` ignores the remaining finger, so the view doesn't jump after a pinch.
  * Also handles `InputEventMagnifyGesture` and `InputEventPanGesture` (trackpads, some Android builds) and Ctrl/plain mouse wheel, anchored at the cursor.
* **Two-stage rendering (smooth and sharp):**
  1. **During a pinch:** only the canvas `scale` transform changes. It is cheap, about 60 fps, and stays anchored at the pinch midpoint.
  2. **When the gesture ends** (or on a button step): the canvas is rebuilt at the new `_zoom_scale` (rects, fonts, sprite sizes). The transform resets to 1, and the scroll position is corrected so the anchor point stays put. Text and sprites stay sharp, and hit-testing and `ScrollContainer` sizes stay correct.
* **Level of detail:**
  * **< 0.75×:** compact cards (name, status icon, branch bar). Pills are hidden and the summary moves to the tooltip.
  * **0.75–1.2×:** standard cards.
  * **≥ 1.2×:** full cards with pill captions.
  * At 0.55× a card is still 56 px tall, which keeps the 44 px minimum touch target.
* **Floating zoom pill** (bottom-right inside the tree frame; never covers the selected card): `−` · `100%` · `+` · `Fit`.
  * `Fit` = `clamp(min(view_w/tree_w, view_h/tree_h), 0.55, 1.0)`.
  * `100%` re-centers on the selected node.
* **Jump chips:** era chips (built from `eras.json`, so mods get their own) or tier chips (`T1…Tn` derived from depth) pan smoothly to that column.
* **Session memory:** zoom, scroll, and selection are remembered per tree in `GameHUD._tree_view_state`, reusing `restore_scroll`. Not written to saves.

### 3.4 Policy tree parity
Same cards as the tech tree:
* branch bar, status badge (`✅` `🔓` `🔒` `✕`), cost `15🎭`;
* **bonus pills** generated from the policy's effect data (no truncated `+20% Fo…`);
* `PolicyInlineInspector` with full bonuses, `Locks out: …`, prereqs, and **`📜 Adopt`** + **`ℹ Details`** buttons.

### 3.5 Tests (~18 new) — keep existing APIs
* **Kept:**
  * `get_node_count()==28`, `get_edge_count()>=30` (primary + secondary);
  * `_node_rects`, `_node_buttons`, tooltip text (`⭐Praetorian`);
  * Maritime filter ≥ 5 nodes, inline inspector card names.
* **Replaced:** `_node_rects["agriculture"].position.y <= 80` → "every root is in column 0, and the focus scroll keeps the current tech fully visible". In Sample A, roots are centered on their subtrees, so the old check no longer holds.
* **New:**
  * Layout: deterministic, no overlaps, parent to the left of children, cycle/missing-prereq fallback, Star Frontiers + Colony Trade trees, budget check.
  * Gestures: state machine transitions, and no tap firing after a pinch.
  * Zoom: clamp limits, Fit math, LOD switch at 0.75×, anchor stays stable after re-layout.
  * Policy: ✕ badges for every exclusive pair, and Adopt works through the inspector.
* **Visual QA:** Tech and Policy trees at 0.55×, 1.0×, and 1.45×, plus with a lineage selected.
* **Tutorials:**
  * Codex: tree card covering pinch/`Fit`/Links and the lineage glow.
  * Guided: `tech_btn` step mentions zooming and lineage.
  * Sync Guards updated.

---

## 4. Wave 3 Remainder → `v0.3.0-alpha`

### W3.2 — Compact Diplomacy + new treaties · L
* **UI** (`hud_diplomacy.gd`):
  * crest header, leader, status badge, `−100…+100` relation meter;
  * one action row (icon + one word): `Peace` `Borders` `Pact` `Ally` `War`;
  * icon trade chips for the existing `_cmd_diplomacy_trade` deals;
  * collapsible history.
  * **Unmet civs are not listed at all.**
* **Treaty data:** `state.treaties: Array[Dictionary]` with entries `{type, a, b, start_turn, expires_turn}`. Serialized from save **v2**; v1 saves load with `[]`. War cancels all treaties between the two sides.
* **Open Borders (20 turns, +10 relation):** see **Open decision D2.** Recommended: add a `closed_borders` mechanic (on for new games, off for migrated saves). With it, military units can't enter the territory of a met civ you are at peace with unless you have Open Borders or an Alliance; civilians and scouts are exempt. Changes go in `hex_pathfinder.gd` (passability) and in the AI's move goals.
* **Research Pact (25 turns):** each side pays 40 🪙 and gets +15% 🔬 while at peace. Hooks into the yield step of `simulation_engine.gd`.
* **AI:** accepts a pact if opinion ≥ threshold, the partner isn't the science leader by more than 25%, and it can afford it. Proposes Borders to neighbours it likes.
* **Tests (~8):** create/expire/war-cancel, pathing with and without Borders, science bonus, AI accept/refuse, v1 save migration.
* **Visual QA:** Diplomacy with 1 met civ and with 7 met civs.

### W3.3 — Tabbed Match Setup + Difficulty Presets · M
* Three tabs, **Empire · World · Rules**, plus a pinned bottom **`⚔ Start`** button. No scrollbar at 1280×580; overflow becomes more tabs or a wider layout.
* **Presets mapped to existing values only** (`ai_handicap_pct` only supports bonuses > 0):

| Preset | `ai_skill` | `ai_handicap_pct` |
| :--- | :--- | :- |
| Explorer | novice | 0 |
| Strategist | standard | 0 |
| Commander | tactical | 0 |
| Sovereign | tactical | 20 |
| Deity | tactical | 40 |

  Editing either value by hand shows a **Custom** chip. The last preset used is saved in settings.
* **Rules tab:** speed, turn limit, victory toggles, and `enabled_mechanics` toggles (each Wave 4 mechanic adds itself here).
* **Tests (~5):** each preset sets the config correctly, Custom is detected, Start stays visible. **Visual QA:** all 3 tabs.

### W3.4 — Manage City Half-Sheet + Governor + Templates · L
* **Half-sheet:** the bottom ~58% of the screen (or the right half when the aspect ratio is ≥ 2.0). The camera pans so the city sits in the free area, and the camera returns when the sheet closes.
* **Governor:** a toggle next to City Focus. When the queue empties, it picks the best item for the city's focus, using the existing AI production scoring.
  * Governed cities never trigger the `🏛 City` End-Turn prompt.
  * The Smart Action button skips governed cities.
  * Stored as `city.governor: bool` (save v2, default false).
* **Build templates:**
  * 3 built-in: *Growth* (Granary → Monument → Builder), *Fortress* (Walls → Barracks → Archer), *Scholar* (Library → Amphitheater → University).
  * Up to 5 custom templates saved in settings.
  * Applying a template appends only the steps that can be built now and skips the rest, with a toast that says why.
* **Tests (~6):** governor fills the queue, skipping of unbuildable steps, templates, End-Turn prompt suppression. **Visual QA:** half-sheet at both resolutions.

### W3.5 — Map Lenses · M
* A **`👁 Lens`** button on the right rail opens a 4-chip popover: `Normal` `Resources` `Threat` `Trade`. A Stability slot appears in W4.1.
* **Rendering:** a separate `LensOverlay` layer (one batched draw over visible hexes) is redrawn only when the lens, turn, or fog changes, never every frame. Budget: ≤ 1 ms extra per frame on a 48×32 map.
* **Threat** uses only **visible** enemy units and cities. **Trade** shows routes and capacity, for met partners only.
* **Tests (~4):** fog respected, unmet civs hidden, overlay toggles cleanly. **Visual QA:** each lens.

> **Ship gate `v0.3.0-alpha`:** ~455+ tests · 0 failed · 0 stderr · Q3 green at both resolutions · Codex + Guided cover Diplomacy treaties, Presets, Governor/Templates, and Lenses (text +15%, no clipped coach cards) · `SAVE_SCHEMA_VERSION = 2` with migration tests.

---

## 5. Wave 4 → `v0.3.1`–`v0.3.3`

**Shared requirements for every mechanic:**
* data-driven, with a key in `config.enabled_mechanics` (off for migrated saves; mods opt in or out);
* checked by `ModValidator`;
* the AI uses it;
* has a Codex page and a Rules-tab toggle;
* covered by `tests/sim/run_ai_sim.gd`.

**Sim harness (built in `v0.3.1`):** AI-only, 100 turns, 4 civs, small map, 5 fixed seeds. It prints victory types, eliminations, and the average end-turn time, and fails on any script error or on breaking §7 roadmap targets (no civ eliminated before turn 60 in more than 20% of runs; no victory type above 50%). Runs as a separate CI job (≤ 5 min).

### `v0.3.1` — W4.4 Promotions + W4.1 Stability
* **W4.4 (M):** 5 → 14 promotions.
  * Schema adds `tier: 1–3`, `classes: [melee, anti_cav, ranged, siege, cavalry, recon, naval]`, `requires_promotion: [ids]`, and `effects` using the existing abilities DSL.
  * Chains:
    * Shock I → II → Blitz
    * Drill I → II → March
    * Volley I → II → Range +1
    * Siege Craft → City Breaker → Logistics
    * Raider, Medic, Boarding Party
  * Existing veterans keep their promotions. The AI picks with class weights.
  * Must fit `PromotionGrid` with no scroll at 580 px tall (Q3 screenshot).
* **W4.1 (L):** Stability `−10…+10` per city, computed in `SimulationEngine` and shown with a breakdown tooltip.
  * **Raises it:** unique luxuries +2 each, garrison +2, Amphitheater/Forum, food surplus.
  * **Lowers it:** overextension (per city above the map-size threshold), conquest unrest (decays −1 per turn), war weariness, starvation.
  * **Bands:**

| Band | Range | Effect |
| :--- | :- | :--- |
| Golden | ≥ +6 | +15% yields |
| Stable | −3…+5 | normal output |
| Unrest | ≤ −4 | −20% 🔨 and 🪙 |

  * **Golden Age:** empire average ≥ +5 for 3 turns gives a 10-turn Golden Age (+1 🎭 per city).
  * The AI weighs stability buildings after a conquest.
  * Adds the Stability lens chip and a banner pip.
  * All numbers live in `config.json` so they can be tuned in sims.

### `v0.3.2` — W4.2 Dilemmas + W4.6 Eureka
* **W4.2 (L):** `mods/<mod>/dilemmas.json` entries look like `{id, title, flavor, era?, trigger: {type: era_entered|wonder_built|first_war|pop_reached|city_count, value}, cooldown_turns, choices: [{label, effects: [{type: yield|unit|stability|relation|gold, …}]}]}`.
  * 18 dilemmas in base, with a global gap of 12–16 turns and no repeats. Mods without the file get no dilemmas (no fallback text).
  * The modal shows exact outcomes before you choose, has no scroll, and has 2–3 choices. The AI picks using personality weights.
* **W4.6 (M):** optional tech field `boost_trigger: {type: found_coastal_city|build_improvement|clear_camp|improve_resource|trade_route|kill_unit, target?}` gives −30% cost (configurable 25–40%).
  * Shown as a `⚡ −30%` badge on the Sample A card and in the inspector.
  * Applies to the AI too. Stored as `nation.boosted_techs` (save v2 field, default `[]`).

### `v0.3.3` — W4.3 City-States + W4.5 AI
* **W4.3 (L):** `city_states.json` entries look like `{id, name, type: mercantile|scholarly|militaristic|maritime, suzerain_bonus, quest_pool}`.
  * Placed by map-gen (count scales with map size; `enable_city_states` toggle). Hidden until met; first contact gives +15 🪙.
  * Influence comes from gifts and quests (clear a camp, send a trade route, build a wonder).
  * **Suzerain:** empire-wide bonus plus the city-state as a war ally. Peaceful annexation once a long-term suzerain; conquest also possible.
  * The AI competes for influence.
* **W4.5 (L):**
  * **Amphibious ops:** the AI groups units, embarks them with an escort, and lands next to the target.
  * **Siege first:** siege units bombard walled cities before melee units attack.
  * **Coalitions:** formed against a runaway leader (victory progress ≥ 70%).
  * **Defensive Pact:** a new treaty type in `state.treaties`; an attack on one partner pulls the other into the war.
  * Sim checks: at least one overseas landing in 5 seeds, no deadlocked AI turns.

---

## 6. Risks & Mitigations

| Risk | L | Mitigation |
| :--- | :- | :--- |
| Pinch vs pan vs tap conflicts on Android | High | Gesture state machine + synthetic-event tests + on-device APK check before tagging `v0.2.17` |
| Re-layout on zoom is slow or janky | Med | Transform preview during the gesture, one rebuild at the end, LOD cuts nodes at low zoom |
| The split breaks private-member access or signals | Med | Move-only commits, delegate wrappers, tests after every step |
| Closed Borders changes AI pathing and stalls AI turns | Med | Mechanic flag, AI move goals respect borders, sim check, off for old saves |
| Save v1 → v2 regressions | High | One migration function, fixture tests that load v0 and v1 saves |
| Mods with odd trees (cycles, no branches, 60+ nodes) | Med | Pure layout tests on all 3 mods + synthetic 60-node and cycle fixtures |
| Wave 4 balance drift | Med | Tunables in `config.json`, 5-seed sim gate |
| Godot autowrap quirks in new modals | Med | Shared `_configure_modal_layout` settle frames + Q3 |

## 7. Open Decisions
| ID | Question | Recommendation |
| :- | :--- | :--- |
| D1 | Ship `v0.2.16` now and trees as `v0.2.17`, or one big `v0.3.0`? | **Ship now** |
| D2 | Open Borders needs a new **Closed Borders** rule (military units can't enter a peaceful civ's land without a treaty). Add it? | **Yes**, on for new games only |
| D3 | Should zoom level persist across sessions (saved in settings)? | No, per match session only |

## 8. Deferred (unchanged from roadmap §9)
Religion · Espionage · Great People (possible dilemma rewards) · real-time online multiplayer (not doing) · naval transports (not doing) · Natural Wonders (W5 editor).

---

## 9. Definition of Done (every release)
1. **Tests:** full headless suite passes with **0 failed and 0 stderr bytes**. New tests for every item, per the counts above.
2. **Visual:** the Q3 xvfb job is green at **1280×580 and 1280×720**, and the screenshots have been reviewed.
3. **AGENTS.md Rule #1:** [tutorial_codex.gd](../src/ui/tutorial_codex.gd), [guided_tutorial.gd](../src/ui/guided_tutorial.gd), and the Sync Guards in [run_tests.gd](../tests/run_tests.gd) are updated. Tutorial text stays at the +15% size, with extra steps instead of smaller text and no clipped coach cards.
4. **User UX rules:** no `⋯` menus · buttons are icon + one-word caption · no scrollbars in small panels (sized dynamically) · split top-bar corners with an empty center · collapse/deselect on the right · **unmet civs and city-states hidden everywhere** · separate unit/city grids with continuous cycling · audio limited to Option B orchestral music + the City Founded bell (no new SFX).
5. **Mod safety:** base, *Star Frontiers*, and *Colony Trade* all load and play 20 AI turns cleanly. New sprites and data are optional, with fallbacks.
6. **Saves:** older saves load. New mechanics default to off for migrated saves.
7. **Budgets:** layout ≤ 2 ms, lens ≤ 1 ms per frame, AI end turn ≤ 1.5 s. APK size change is noted in the release notes.
8. **Release:** bump `AppState.APP_VERSION`, `main_menu.tscn`, `export_presets.cfg.template` (version code + 1), `release-apk.yml` notes (escape backticks), and [NEXT_PHASE_ROADMAP.md](NEXT_PHASE_ROADMAP.md). Then commit, push `main`, push the tag, and add a release URL artifact.
