class_name TutorialCodex
extends RefCounted
## Comprehensive, always-synchronized in-game Tutorial & Icon Codex for Modciv.
## Shared by BOTH the Main Menu ("📖 Tutorial & Guide") and the in-game System Menu ("☰ → 📖 Tutorial").
## RULE (AGENTS.md): Update this file whenever ANY UI icon, stat, setting, zoom tier,
## combat mechanic, tech/policy rule, diplomacy rule, victory condition, or main menu option changes!

const CHAPTERS: Array = [
	["basics", "🚀 Basics"],
	["icons", "🧭 UI & Icons"],
	["zoom", "🗺 Zoom & Cities"],
	["combat", "⚔ Units & Combat"],
	["tech", "🌳 Tech & Policies"],
	["economy", "💎 Economy & Map"],
	["diplomacy", "🤝 Diplomacy"],
	["victory", "🏆 Victories"],
]


static func populate_modal(
	container: VBoxContainer,
	ruleset: Ruleset,
	active_tab: String,
	ui_scale: float,
	on_switch_tab: Callable,
	on_close: Callable
) -> void:
	var accent: Color = ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if ruleset != null else Color(0.95, 0.76, 0.12)
	var sc: float = clampf(ui_scale, 0.80, 1.50)

	# Horizontal wrapping chapter tabs
	var tab_flow: HFlowContainer = HFlowContainer.new()
	tab_flow.add_theme_constant_override("h_separation", int(roundf(8.0 * sc)))
	tab_flow.add_theme_constant_override("v_separation", int(roundf(6.0 * sc)))
	for ch_def: Array in CHAPTERS:
		var cid: String = str(ch_def[0])
		var clbl: String = str(ch_def[1])
		var tb: Button = Button.new()
		tb.text = ("● " if active_tab == cid else "") + clbl
		tb.custom_minimum_size = Vector2(roundf(138.0 * sc), roundf(44.0 * sc))
		tb.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * sc)), 13, 25))
		if active_tab == cid:
			UITheme.style_primary_button(tb, accent)
		var next_id: String = cid
		tb.pressed.connect(func() -> void:
			if on_switch_tab.is_valid():
				on_switch_tab.call(next_id)
		)
		tab_flow.add_child(tb)
	container.add_child(tab_flow)

	for card_data: Dictionary in get_chapter_cards(ruleset, active_tab):
		_add_card(
			container,
			str(card_data["title"]),
			str(card_data["body"]),
			card_data.get("bg", Color(0.10, 0.15, 0.24, 0.96)) as Color,
			card_data.get("border", Color(0.32, 0.48, 0.70, 0.90)) as Color,
			sc
		)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	var cur_idx: int = 0
	for i: int in range(CHAPTERS.size()):
		if str(CHAPTERS[i][0]) == active_tab:
			cur_idx = i
			break
	if cur_idx > 0:
		var prev_id: String = str(CHAPTERS[cur_idx - 1][0])
		var pb: Button = Button.new()
		pb.text = "◀ " + str(CHAPTERS[cur_idx - 1][1])
		pb.custom_minimum_size = Vector2(roundf(160.0 * sc), roundf(48.0 * sc))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func() -> void:
			if on_switch_tab.is_valid():
				on_switch_tab.call(prev_id)
		)
		footer.add_child(pb)
	if cur_idx + 1 < CHAPTERS.size():
		var next_id2: String = str(CHAPTERS[cur_idx + 1][0])
		var nb: Button = Button.new()
		nb.text = str(CHAPTERS[cur_idx + 1][1]) + " ▶"
		nb.custom_minimum_size = Vector2(roundf(160.0 * sc), roundf(48.0 * sc))
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_primary_button(nb, accent)
		nb.pressed.connect(func() -> void:
			if on_switch_tab.is_valid():
				on_switch_tab.call(next_id2)
		)
		footer.add_child(nb)
	var cb: Button = Button.new()
	cb.text = "✕ Close"
	cb.custom_minimum_size = Vector2(roundf(116.0 * sc), roundf(48.0 * sc))
	cb.pressed.connect(func() -> void:
		if on_close.is_valid():
			on_close.call()
	)
	footer.add_child(cb)
	container.add_child(footer)


static func get_all_chapters_plain_text(ruleset: Ruleset) -> String:
	## Concatenates every tutorial chapter for automated coverage verification.
	var parts: PackedStringArray = PackedStringArray()
	for ch_def: Array in CHAPTERS:
		var cid: String = str(ch_def[0])
		for card: Dictionary in get_chapter_cards(ruleset, cid):
			parts.append(str(card["title"]))
			parts.append(str(card["body"]))
	return "\n".join(parts)


static func get_chapter_cards(ruleset: Ruleset, chapter_id: String) -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	var city_term: String = ruleset.get_term("city", "City") if ruleset != null else "City"
	var turn_term: String = ruleset.get_term("turn", "Turn") if ruleset != null else "Turn"

	match chapter_id:
		"basics":
			cards.append({
				"title": "🚀 Core Turn Loop & Smart Action Button",
				"body": "• Modciv is a turn-based hex 4X strategy game (Explore, Expand, Exploit, Exterminate).\n• On your %s, move units, manage %ss, choose Technology, manage Trade Routes, and negotiate Diplomacy.\n• Bottom-right Smart Action Button automatically guides your next required step:\n   ★ Promo → Promote a veteran unit\n   ▶ Unit → Jump to next unit with remaining moves\n   🏛 City → Pick production for an idle %s\n   🔬 Tech → Choose a technology (never forced for Policies!)\n   ✓ Turn → End your turn and run AI rivals & Neutral Raiders" % [turn_term, city_term, city_term],
				"bg": Color(0.10, 0.18, 0.28, 0.96),
				"border": Color(0.32, 0.64, 0.92, 0.92),
			})
			cards.append({
				"title": "👆 Touch Controls, Deselect & 1-Tap Undo",
				"body": "• Pan & Zoom: Drag anywhere on the map to pan; pinch with two fingers (or tap + / − on the right edge) to zoom across 4 tiers.\n• 2-Tap Move Confirm: Tap a reachable blue hex once to preview path & movement cost, then tap again (or ✓ Move) to confirm. Can be switched to 1-Tap Instant Move in Settings.\n• Unselect Anything: Tap ✕ in the bottom drawer, re-tap the same hex to cycle units → city → deselect, or press Android Back / Escape.\n• ↶ Undo: Reverses your last non-combat action safely (disable in Settings with Strict Ironman Undo).\n• Dismiss Modals: Tap ✕ or tap anywhere on the darkened backdrop outside a modal.\n• Collapse Bottom Drawer: Tap ▾ / ▴ on the drawer header for a wider map view.",
			})
			cards.append({
				"title": "💾 Save Slots, Rolling Autosaves, Setup & Live Mod Validator",
				"body": "• Save Slots & Rolling Autosaves: Store up to 4 named Manual Save Slots plus an automatic 3-Turn Rolling Autosave History (Latest, -1 Turn, -2 Turns). Open 📂 Load Game on the Main Menu or ☰ → 💾 Save / Load mid-match.\n• Main Menu Match Setup: Customize Civilization, Map Type (Continents, Pangaea, Archipelago, Highlands), Map Size, AI Rivals, Fair AI Intelligence (Novice / Standard / Tactical), optional AI Yield Handicap, Resource Density, World Wrap, Ancient Ruins, Neutral Raiders (☠), Map Seed, Game Speed (Blitz / Standard / Marathon), Turn Limit, and Victory Condition toggles.\n• Settings: Adjust live UI Scale (85% / 100% / 115% / 130%), Sound Effects, 2-Tap Move Confirm, and Strict Ironman Undo.\n• Live Mod Validator (🧩 Mods → 🩺 Validate Mods): Scans every installed mod & Total Conversion for JSON syntax, Abilities DSL, file safety, and compiled cross-references with an instant PASS/WARN/FAIL diagnostic report.",
				"bg": Color(0.10, 0.16, 0.22, 0.96),
				"border": Color(0.42, 0.56, 0.74, 0.90),
			})

		"icons":
			cards.append({
				"title": "📊 Top Bar Icons (Single-Row HUD)",
				"body": "• T# — Current Turn number (and Turn Limit if set).\n• 🌾 Food — Empire food per turn (drives city Population growth).\n• ⚒ Production — Empire hammers per turn (builds units & structures).\n• 🪙 Gold — Treasury stockpile & net (+N) income per turn after unit upkeep.\n• 🔬 Science — Research output per turn powering the Tech Tree.\n• 🎭 Culture — Policy Points bank & (+N) Culture/turn (expands borders & unlocks Policies).\n• 💎 Resources — Controlled map resources count (opens Resources & Yields ledger).\n• 🔬 / 🔬★ — Visual Technology Tree (★ highlights when research is idle).\n• 📜 / 📜★ — Visual Policy Tree (★ highlights when a policy is affordable; never blocks End Turn).\n• 🏛 — Empire Hub (Cities | Units | Resources | 🐫 Trade Routes sub-menus).\n• 🌐 / 🌐⚠ / 🌐❗ — World Hub (Victory Race | Diplomacy & Resource Trading | Turn Log); flashes ⚠/❗ when a rival nears Victory!\n• ↶ — 1-Tap Safe Undo for your latest action.\n• ☰ — System Menu (💾 Save / Load Slots, Settings, Tutorial & Icon Guide, Resume Recap, Main Menu).",
				"bg": Color(0.11, 0.16, 0.26, 0.96),
				"border": Color(0.95, 0.76, 0.12, 0.92),
			})
			cards.append({
				"title": "🔍 Map Markers, Right-Edge Zoom & Context Drawer Icons",
				"body": "• Map Markers: ✦ Ancient Ruin (bonus reward), ☠ Raider Camp (clear for Gold + XP bounty), ⇄ Dashed Trade Route (Green = Domestic, Gold = International).\n• + / − — Zoom in and out smoothly; 🏙 / 🔍 / 🗺 / 🌍 cycles 4 Semantic Zoom Tiers; 🌾 toggles tile yield pips.\n• Bottom Context Drawer Actions:\n   🏛 Manage — Open City Manager (production, queue, growth, focus).\n   🏙 View — Jump straight into City Grandeur sub-hex view.\n   🗺+ Tile — Buy an adjacent border hex with Gold.\n   🎯 Fire — City ranged bombardment against enemies within 2 hexes.\n   ⚖ Mkt — Open Home Market trade goods (in trade mods).\n   🛡 — Fortify unit (+15% to +25% Defense & faster healing).\n   ⚔ / 🏹 / ⚖ — Switch Army Stance (Assault / Skirmish / Balanced).\n   👥 Army / 👤 Split — Command stacked units together or move a single unit.\n   🛤 Road (0.5x) — Builder builds a road cutting movement cost in half.\n   ⬆ Upgrade — Upgrade veteran unit to its next era tier for Gold.\n   ✕ — Deselect current tile or unit.",
			})

		"zoom":
			cards.append({
				"title": "🗺 4-Tier Semantic Zoom System",
				"body": "• 🏙 City Grandeur Zoom (2.25x – 4.20x): Reveals a 19-slot concentric hex-inside-hex precinct inside every city! See your 👑 Palace core, every constructed building sub-hex, active construction scaffolding with %, urban housing quarters, and fortified Stone Walls. Tap ANY building sub-hex directly to inspect its stats & yields.\n• 🔍 Tactical Zoom (1.28x – 2.24x): Crisp combat view with citizen tile locking — select your city and tap owned tiles within radius 2 to lock/unlock citizens.\n• 🗺 Regional Zoom (0.68x – 1.27x): Balanced operational view for moving armies and expanding borders.\n• 🌍 Strategic Atlas Zoom (0.38x – 0.67x): Empire-wide political map — tap any rival nation's territory to open Diplomacy immediately.",
				"bg": Color(0.10, 0.18, 0.26, 0.96),
				"border": Color(0.28, 0.78, 0.96, 0.92),
			})
			cards.append({
				"title": "🏛 City Management, Growth & Capturing Cities",
				"body": "• Population (👥) & Growth: Surplus Food grows population; cities adjacent to Rivers (💧) or Coast get +15% faster growth.\n• Borders: City Culture automatically claims nearby high-value tiles (preferring resources & rivers), or buy border tiles directly with 🗺+ Tile.\n• Manage City (2-Row Top + Grid): Switch cities with ◀ ▶, choose Focus icons (⚖ Balanced, 🌾 Food, ⚒ Prod, 🪙 Gold, 🔬 Science, 🎭 Culture), monitor Production / Growth / Border progress bars, queue multiple builds, Rush-Buy with Gold, or tap any Building/Unit/Project card for full details.\n• Captured Settlements: Choose Annex (direct control), Puppet (autonomous economy), or Raze (destroy non-capital).",
			})

		"combat":
			cards.append({
				"title": "⚔ Unit Stats & Combined-Arms Stacking",
				"body": "• ♥ HP (100 base): Combat effectiveness drops as units take damage (50%–100% power scaling).\n• ⚔ Melee Strength: Power for direct melee attacks and defense.\n• 🏹 Ranged Strength & 🎯 Range: Ranged & Siege units bombard from afar without taking melee counter-damage!\n• 🏃 Moves & 👁 Sight: Hexes moved per turn (Roads halve cost; Forests/Hills cost more) and fog-of-war vision radius.\n• ⚒ Charges: Builder construction uses before retiring; 🪙 Upkeep: Gold cost per turn above free unit cap.\n• Small Tactical Armies (👥): Stack multiple combat units on one hex (Base Cap 2, raised to 3–4 via Bronze Working & Iron Working). Frontline units screen Ranged/Siege units so they deliver combined support volleys!",
				"bg": Color(0.22, 0.11, 0.12, 0.96),
				"border": Color(0.92, 0.36, 0.36, 0.92),
			})
			cards.append({
				"title": "🛡 Modifiers, Strategic Supply, Raiders & Sieges",
				"body": "• Transparent Pre-Combat Preview: Every attack shows exact predicted damage and every bonus before you commit.\n• Strategic Supply Bonus: Units backed by their strategic resource (e.g., Iron for Swordsmen/Musketeers/Cannons, Horses for Horsemen/Knights) earn +15% Combat Strength and -20% Production Cost!\n• Neutral Raiders & Raider Camps (☠): Wildland Raiders (or Void Marauders in Star Frontiers) guard fortified camps scattered across the frontier and spawn raiders periodically. Defeat the guard and step onto the ☠ Raider Camp to clear it for instant Gold + Veteran XP bounties!\n• Counter-Classes & Flanking: Anti-Cavalry (+40% vs Cavalry), Siege (+75% vs Cities), Flanking (+10% per adjacent ally, +20% for Cavalry), Rivers (-20% melee attack until Iron Working).\n• Stances: Assault (+15% attack / exposed), Skirmish (safer poke, cannot capture cities), Fortify (+15%→+25% defense).\n• Besieging Cities: Surround passable tiles around a city (or cover with ZoC) to mark it [Besieged], stopping its +8 HP/turn healing!",
			})

		"tech":
			cards.append({
				"title": "🌳 Visual Tech Tree & Auto Research Path",
				"body": "• Tap 🔬 in the top bar to open the interactive 2D Visual Technology Tree (drag horizontally or vertically with one finger, or switch to 📋 List View).\n• Era Columns & Color Links: Technologies flow left-to-right across Eras connected by directional arrows:\n   Green = Completed • Gold = Active Research • Cyan = Queued Path • Blue = Available • Slate = Locked.\n• 1-Tap Path Queueing (🎯 Research Path): Tap ANY future locked technology (even 5 eras ahead!) and press 🎯 Research Path to automatically research every required prerequisite in order turn-by-turn without interruption!",
				"bg": Color(0.09, 0.19, 0.22, 0.96),
				"border": Color(0.22, 0.84, 0.94, 0.92),
			})
			cards.append({
				"title": "📜 Visual Policy Tree, Branches & Mutually Exclusive Ideologies",
				"body": "• Your empire's 🎭 Culture accumulates into Policy Points.\n• Tap 📜 to open the interactive Visual Policy Tree organized across 3 Branches: 🏛 Civic, 🪙 Commerce, and ⚔ Military (plus All / Adopted / Avail / Locked list views).\n• Mutually Exclusive Ideologies (🚫): Late-tier capstones connected by a dashed red ✕ line (such as Republic vs. Imperial Autocracy) are Mutually Exclusive — adopting one permanently locks the rival doctrine, creating meaningful replayable builds!\n• Zero Forced Picks: Unspent Policy Points NEVER block ✓ Turn — freely save up for stronger doctrines while 📜★ signals when a policy is affordable.",
			})

		"economy":
			var yield_lines: PackedStringArray = PackedStringArray()
			if ruleset != null:
				for yid: String in ruleset.get_yield_ids():
					var ydef: Dictionary = ruleset.get_yield(yid)
					yield_lines.append("• %s (%s) — Role: %s" % [
						str(ydef.get("name", yid.capitalize())),
						str(ydef.get("short", yid.substr(0, 3).capitalize())),
						str(ydef.get("role", "custom")).capitalize(),
					])
			cards.append({
				"title": "🐫 Trade Routes, Strategic Supply & Luxury Bonuses",
				"body": ("%s\n• Trade Routes (🏛 Empire Hub → 🐫 Trade): Send Domestic caravans (+3 Food & +2+ Prod to origin city) or International caravans to peaceful rival cities (+5+ Gold & +2+ Science, extra with Allies). Expand Trade Route Capacity via Currency, Compass, Banking, Mercantile Charter, and Republic. Active routes draw dashed ⇄ paths on the map and sever automatically if war breaks out!\n• Strategic Resource Supply: Improving (or importing) Iron or Horses grants +15%% Combat Strength and -20%% Production Cost to matching units.\n• Luxury Resources: Each unique accessible Luxury (e.g., Gold Ore, Spices, Dark Matter) grants +2 Gold & +2 Culture per turn empire-wide.\n• Builders, Roads & Ruins (✦): Improve tiles, build 🛤 Roads (0.5x move cost), and explore Ancient Ruins for rewards." % "\n".join(yield_lines)),
				"bg": Color(0.11, 0.17, 0.13, 0.96),
				"border": Color(0.35, 0.78, 0.45, 0.90),
			})
			if ruleset != null and not ruleset.units.is_empty():
				var unit_lines: PackedStringArray = PackedStringArray()
				var u_list: Array = ruleset.units.values()
				u_list.sort_custom(func(a: Variant, b: Variant) -> bool:
					return int((a as Dictionary).get("cost", 0)) < int((b as Dictionary).get("cost", 0))
				)
				for uv: Variant in u_list:
					var u: Dictionary = uv as Dictionary
					var rng_s: String = " • 🏹%d(R%d)" % [int(u.get("ranged_strength", 0)), int(u.get("range", 1))] if int(u.get("ranged_strength", 0)) > 0 else ""
					var sr_id: String = str(u.get("strategic_resource", ""))
					var sr_s: String = " • 💎%s" % str(ruleset.get_resource(sr_id).get("name", sr_id)) if not sr_id.is_empty() else ""
					unit_lines.append("• %s — ⚔%d%s • 🏃%d • Cost %d⚒%s" % [
						str(u.get("name", u.get("id", ""))),
						int(u.get("strength", 0)),
						rng_s,
						int(u.get("moves", 2)),
						int(u.get("cost", 0)),
						sr_s,
					])
				cards.append({
					"title": "📋 Active Ruleset Unit Reference",
					"body": "\n".join(unit_lines),
				})

		"diplomacy":
			cards.append({
				"title": "🤝 Opinion Ledger, Global Trust & Gold/Resource Trading",
				"body": "• Open 🌐 World Hub → 🤝 Diplomacy (or tap rival borders in 🌍 Strategic Atlas zoom) to view every empire's Opinion score and itemized reasons.\n• 🪙 Diplomatic Gifts: Send 50 Gold to a peaceful rival for an instant +15 Opinion boost.\n• 💎 Resource Trade Deals (10 Turns): Import Strategic or Luxury resources from peaceful rivals (60 Gold) or export your improved surplus for instant Treasury +10 Opinion! Resource deals automatically grant Strategic Supply and Luxury bonuses until they expire or war breaks out.\n• 🕊 10-Turn Truce: Ends war for 10 turns and boosts Global Trust (+5). Attacking during a Truce drops Trust (-25).\n• 🤝 Alliance: Requires Opinion ≥ -15; allies share strategic peace and boost International Trade Route yields!",
				"bg": Color(0.14, 0.13, 0.24, 0.96),
				"border": Color(0.62, 0.50, 0.94, 0.90),
			})
			cards.append({
				"title": "👑 Tributary Vassals & Fog-Honest AI",
				"body": "• 👑 Demand Vassal: While at war with an overwhelmed rival, force them to capitulate as a Tributary Vassal instead of grinding through every minor town! Vassals pay 25% Gold & Science tribute every turn and count as conquered for Domination Victory.\n• Fair Fog-Honest AI: AI rivals NEVER peek through fog-of-war and receive ZERO hidden yield cheats unless you explicitly enable an AI Yield Handicap in New Game Setup.",
			})

		_:
			var v_lines: PackedStringArray = PackedStringArray()
			if ruleset != null:
				for vv: Variant in ruleset.victories.values():
					var v: Dictionary = vv as Dictionary
					if bool(v.get("enabled", true)):
						v_lines.append("• 🏆 %s — %s" % [str(v.get("name", "Victory")), str(v.get("description", ""))])
			if v_lines.is_empty():
				v_lines.append("• 🏆 Domination Victory — Conquer or vassalize all sovereign rivals.")
				v_lines.append("• 🏆 Science Victory — Research all final-era Enlightenment technologies.")
			cards.append({
				"title": "🏆 Active Victory Conditions",
				"body": "\n".join(v_lines) + "\n• ⏱ Turn Limit Score Victory — If a Turn Limit is configured, highest Empire Score wins on the final turn.",
				"bg": Color(0.20, 0.16, 0.08, 0.96),
				"border": Color(0.95, 0.76, 0.12, 0.94),
			})
			cards.append({
				"title": "🚨 Rival Threat Monitor (Never Lose by Surprise)",
				"body": "• Open 🌐 World Hub → 🏆 Victory anytime to compare your progress bars side-by-side against EVERY rival across every Victory path (including full transitive Science tech-chain progress and Science/turn income).\n• Automatic Warnings: When any rival passes 55% toward victory, the top bar shows 🌐⚠. At 75%+ or when a rival starts researching a final Victory tech, 🌐❗ flashes red/gold and a Turn-Start Alert toast + Turn Log warning fires immediately so you can race ahead or launch a strike!",
			})

	return cards


static func _add_card(
	parent: VBoxContainer,
	title: String,
	body: String,
	bg_col: Color,
	border_col: Color,
	ui_scale: float
) -> void:
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(int(roundf(12.0 * ui_scale)))
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(roundf(6.0 * ui_scale)))

	var tl: Label = Label.new()
	tl.text = title
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * ui_scale)), 14, 28))
	tl.add_theme_color_override("font_color", Color(0.99, 0.97, 0.88))
	vb.add_child(tl)

	var bl: Label = Label.new()
	bl.text = body
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * ui_scale)), 13, 25))
	bl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
	vb.add_child(bl)

	card.add_child(vb)
	parent.add_child(card)
