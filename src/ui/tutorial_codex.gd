class_name TutorialCodex
extends RefCounted
## Comprehensive, always-synchronized in-game Tutorial & Icon Codex for Modciv.
## Shared by BOTH the Main Menu ("📖 Tutorial & Guide") and the in-game System Menu ("☰ → 📖 Tutorial").
## RULE (AGENTS.md Rule #1): Update BOTH this file AND src/ui/guided_tutorial.gd whenever ANY UI icon, text,
## stat, setting, zoom tier, combat mechanic, tech/policy rule, diplomacy rule, victory condition, or main menu option changes!

const CHAPTERS: Array = [
	["basics", "🚀 Basics"],
	["icons", "🧭 UI & Icons"],
	["zoom", "🗺 Zoom & Cities"],
	["combat", "⚔ Units & Combat"],
	["tech", "🌳 Tech & Policies"],
	["economy", "💎 Resources & Trade"],
	["growth", "📈 Boost Speed"],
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
	var icons: IconLibrary = IconLibrary.new()
	if ruleset != null:
		icons.initialize(ruleset)
	var ch_icon_map: Dictionary = {
		"basics": "ic_play_continue",
		"icons": "btn_explore",
		"zoom": "btn_buy_tile",
		"combat": "attack",
		"tech": "ic_tech",
		"economy": "ic_gem",
		"growth": "ic_growth",
		"diplomacy": "ic_diplomacy",
		"victory": "ic_trophy",
	}

	# Horizontal wrapping chapter tabs (+15% enlarged typography with hand-drawn icons)
	var tab_flow: HFlowContainer = HFlowContainer.new()
	tab_flow.add_theme_constant_override("h_separation", int(roundf(8.0 * sc)))
	tab_flow.add_theme_constant_override("v_separation", int(roundf(6.0 * sc)))
	var tab_fs: int = clampi(int(roundf(18.5 * sc)), 15, 29)
	var tic_px: int = clampi(int(roundf(20.0 * sc)), 16, 26)
	for ch_def: Array in CHAPTERS:
		var cid: String = str(ch_def[0])
		var clbl: String = str(ch_def[1])
		var clean_clbl: String = icons.strip_emojis(clbl)
		var tb: Button = Button.new()
		var t_show: String = ("● " if active_tab == cid else "") + clean_clbl
		IconLibrary.apply_button_icon(tb, icons.get_icon(str(ch_icon_map.get(cid, "btn_tutorial"))), tic_px, t_show, ("● " if active_tab == cid else "") + clbl)
		tb.custom_minimum_size = Vector2(roundf(152.0 * sc), roundf(48.0 * sc))
		tb.add_theme_font_size_override("font_size", tab_fs)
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
			sc,
			icons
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
		var prev_lbl: String = icons.strip_emojis(str(CHAPTERS[cur_idx - 1][1]))
		var pb: Button = Button.new()
		IconLibrary.apply_button_icon(pb, icons.get_icon(str(ch_icon_map.get(prev_id, "btn_tutorial"))), tic_px, "◀ " + prev_lbl, "◀ " + str(CHAPTERS[cur_idx - 1][1]))
		pb.custom_minimum_size = Vector2(roundf(168.0 * sc), roundf(52.0 * sc))
		pb.add_theme_font_size_override("font_size", tab_fs)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func() -> void:
			if on_switch_tab.is_valid():
				on_switch_tab.call(prev_id)
		)
		footer.add_child(pb)
	if cur_idx + 1 < CHAPTERS.size():
		var next_id2: String = str(CHAPTERS[cur_idx + 1][0])
		var next_lbl2: String = icons.strip_emojis(str(CHAPTERS[cur_idx + 1][1]))
		var nb: Button = Button.new()
		IconLibrary.apply_button_icon(nb, icons.get_icon(str(ch_icon_map.get(next_id2, "btn_tutorial"))), tic_px, next_lbl2 + " ▶", str(CHAPTERS[cur_idx + 1][1]) + " ▶")
		nb.custom_minimum_size = Vector2(roundf(168.0 * sc), roundf(52.0 * sc))
		nb.add_theme_font_size_override("font_size", tab_fs)
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_primary_button(nb, accent)
		nb.pressed.connect(func() -> void:
			if on_switch_tab.is_valid():
				on_switch_tab.call(next_id2)
		)
		footer.add_child(nb)
	var cb: Button = Button.new()
	cb.text = "✕ Close"
	cb.custom_minimum_size = Vector2(roundf(124.0 * sc), roundf(52.0 * sc))
	cb.add_theme_font_size_override("font_size", tab_fs)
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


static func _format_yield_dict(ruleset: Ruleset, ydict: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var yids: Array[String] = ruleset.get_yield_ids() if ruleset != null else []
	for yid: String in yids:
		var v: int = int(ydict.get(yid, 0))
		if v != 0:
			var ydef: Dictionary = ruleset.get_yield(yid)
			var yshort: String = str(ydef.get("short_name", ydef.get("short", yid.capitalize())))
			parts.append("%+d %s" % [v, yshort])
	return ", ".join(parts)


static func get_chapter_cards(ruleset: Ruleset, chapter_id: String) -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	var city_term: String = ruleset.get_term("city", "City") if ruleset != null else "City"
	var city_plural: String = (city_term.substr(0, city_term.length() - 1) + "ies") if city_term.ends_with("y") else (city_term + "s")
	var turn_term: String = ruleset.get_term("turn", "Turn") if ruleset != null else "Turn"

	match chapter_id:
		"basics":
			cards.append({
				"title": "🚀 Core Turn Loop, 66-Event Chronicle Gallery, Live Guide & Smart Action Button",
				"body": "• Modciv is a turn-based hex 4X strategy game (Explore, Expand, Exploit, Exterminate).\n• Interactive Guided Tutorial (🎓 Guided Tutorial on Main Menu / ☰ → 🎓 Live Guide in-game): Spotlights every HUD icon, text badge, zoom tier, setting, and core 4X mechanism one by one directly on a live playable match!\n• Full-Page Cinematic Dilemmas, Post-Turn-20 Adaptive World Events, Mythic Hero Arrivals & Event Chronicle Gallery (⚖ Event / 📜 Chronicle): Every civilization has its own unique King/Legend with a hand-inked portrait and Unique Ruler Personalities. Across 66 collectible events (18 Era Moral Dilemmas + 42 Post-Turn-20 Random Adaptive World Events + 6 Mythic Hero Arrival Events across Common, Uncommon, Rare & Mythic tiers), full-screen woodcut scenes pit your Sovereign against petitioners across a tilted gold-leaf sash with real moral trade-offs and Moral Marks. Events scale to Difficulty, Map Type & AI Count — blending fortunes with adaptive threats that challenge without annihilating you! Open 📜 Chronicle on the Main Menu to view every event's mysterious locked name, then unlock its portrait and full-screen Chronicle recording how YOUR sovereign answered history!\n• Live AI Turn Banner & AI Turn Speed (1× / ⚡2× / ⏩ Instant): When you end your turn, a color-badged AI Turn Banner (⏳ CivName playing… 1/N) appears at the top-center (cleanly hiding Turn-Start Alert Chips while active) with a 1-tap speed toggle pill and event ticker. Switch between 1× Normal, ⚡ 2× Fast, or ⏩ Instant (skips non-player delays while always animating combat involving your own units or cities).\n• Bottom-right Sunburst Compass Smart Action Seal automatically guides your next required step:\n   🏳 Terms / ⚖ Event → Answer an AI Surrender Offer, Moral Dilemma, or Mythic Hero Arrival\n   ★ Promo → Promote a veteran combat unit\n   ▶ Unit → Jump to next ready unit (skips 💤 Sleeping, ⏭ Skipped, 🧭 Auto-Exploring, ⚙ Auto-Improving, and 🚩 Waypoint units)\n   🏛 City → Pick production for an idle %s\n   🔬 Tech → Choose a technology (never forced for Policies!)\n   ✓ Turn → End your turn and run AI rivals & Neutral Raiders" % [city_term],
				"bg": Color(0.10, 0.18, 0.28, 0.96),
				"border": Color(0.32, 0.64, 0.92, 0.92),
			})
			cards.append({
				"title": "👆 Touch & Desktop Keyboard Controls, Long-Press Touch Tooltips, Hover Tooltips, Back Navigation & Minimap",
				"body": "• Long-Press Touch Tooltips & Fast Desktop Hover Tooltips: On phones, press and hold any HUD icon for ~0.55 s to preview its label without activating it (quick taps register on the first touch). On laptop/desktop, simply hover your mouse for ~0.25 s to preview any HUD icon or city tooltip!\n• Desktop / Laptop Keyboard Shortcuts: Pan smoothly with WASD / Arrow keys (hold Shift to sprint), zoom with + / −, press Space / Enter for Smart Action / End Turn, Tab for Next Ready Unit, F to Fortify, E for Auto-Explore, Z for Sleep/Wake, K or . to Skip, T for Tech Tree, P for Policy Tree, M to toggle Minimap, C to Center on selection/capital, and Esc to step back or open Menu.\n• Kinetic Pan Inertia, Midpoint Pinch-Zoom & Double-Tap Zoom: Drag and flick to coast smoothly across the map (touch anytime to brake); pinch with two fingers anchored right under your fingertips (or tap + / − plaques on the right edge) to zoom across 4 tiers; double-tap any empty explored hex to zoom in smoothly.\n• Rectangular Walnut & Brass Cartographer's Minimap (🗺): Located top-left below the Top Bar — tap or drag anywhere on the spherical globe to jump the camera instantly, or tap its header plaque (or press M) to collapse.\n• Swipeable Turn-Start Alert Rail (Alert Chips): Compact color-coded pills stack cleanly in the upper-right below the Top Bar — tap any pill to jump straight to the combat, Wonder, Hero arrival, Natural Wonder discovery, overtaking threat, or paused scout, or swipe right to dismiss!\n• 2-Tap Move & Multi-Turn Waypoints (🚩): Tap a reachable hex to preview 1-turn movement, OR tap any distant explored hex to preview a cyan Multi-Turn Waypoint Path (~NT) — confirm to auto-march a solo unit OR a full stacked Army across turns (pauses safely if enemies appear!).\n• Unit Automation: Use 🧭 (Auto-Explore — multiple explorers automatically coordinate and fan out into distinct directions!), ⚙ (Auto-Improve Workers inside borders after Masonry), 💤 / ☀ (Sleep / Wake, auto-wakes near enemies), and ⏭ (Skip turn) directly in the bottom Zero-Overflow Action Grid — zero hidden menus!\n• Smart Back Navigation & Undo: Press Back / Escape or tap ← on detail screens to step back cleanly (closing modals, Docked Combat Versus Card, or Yield Breakdown Popover first, while preserving scroll position!). Back on a clean map opens the ☰ System Menu instead of quitting; tap ↶ for 1-tap safe undo.",
			})
			cards.append({
				"title": "💾 Mod-Pinned Save Slots, 6 Difficulty Presets, Curated Scenarios, Custom Civ Studio & Audio Mixer",
				"body": "• Mod-Pinned Saves, Rolling Autosaves & Background Autosave: Store up to 4 named Manual Save Slots plus a 3-Turn Rolling Autosave History (Latest, -1 Turn, -2 Turns) and automatic Background Autosave on mobile app switch. Every save pins its active mod list & save schema version — loading a save from another mod (like Star Frontiers or Colony Trade) offers a 1-tap Switch Mods & Load prompt! Open 📂 Load Game on the Main Menu or ☰ → 💾 Save / Load mid-match.\n• Tabbed Match Setup, 6 Difficulty Presets, Campaign Twists & Curated Scenarios: Main Menu setup is organized into 4 clean tabs — 🏛 Empire (Civilization with Heraldic Crests, AI Rivals, and 6 1-tap Difficulty Presets: upgraded Explorer, 🎭 Adaptive Dynamic Difficulty that eases in and adapts to your lead after Turn 18, Strategist, Commander, Sovereign, Deity + Custom), 🌍 World (Map Type, Map Size, Resource Density, World Wrap, Map Seed), ⚙ Rules (Fair AI Intelligence, AI Yield Handicap, Game Speed, Turn Limit, Ancient Ruins, Neutral Raiders ☠, Victory Condition toggles, 🚪 Borders, ⚖ Stability, 📜 Dilemmas, ⚡ Eurekas, 🏰 City-States, ✨ Natural Wonders, ★ Great Heroes, plus 4 optional Campaign Twists: 🔥 Raider Surge, 🏛 One-City Challenge, 🌟 Wonder Mania & ⚡ Blitz Warfare), and 📜 Scenarios (4 curated 1-tap starts: Shattered Archipelago, Siege of the Iron Pass, The Golden Metropolis & Twilight of Empires) — with ⚔ Start always pinned at the bottom!\n• Custom Civilization Studio, Zero-Permission Mod Import & Live Mod Validator (🧩 Mods → ⚒ Create Civ / 📦 Import .zip / 🩺 Validate Mods): Forge your own playable Civilization (name, leader, royal title, banner color, personality & balanced Abilities DSL doctrine) as a validated Extension mod right inside user://mods/, import third-party .zip / .modciv archives directly via Android SAF with zero storage permissions (complete with an animated Cartographer loading screen and instant Success/Error report), or scan every installed mod & Total Conversion for JSON syntax, Abilities DSL, file safety, and compiled cross-references.\n• Settings & Clean Audio Mixer: Adjust live UI Scale (85%–130%), HUD Primary Color (9 presets starting with Dark Walnut Leather + Match Civ + Custom Hex), AI Turn Speed (1× / ⚡ 2× / ⏩ Instant), Map Hex Grid (Off / Subtle / Crisp), 3-channel Audio Mixer (🔊 Master, 🎵 Grand Imperial Orchestra Main Menu & Era Music, and 🏰 City Founded Sound Effects — other SFX & ambient noise cleanly removed), ✨ Reduce Motion (freezes ocean shimmer, embers & gliding caravans), 📳 Haptics, 2-Tap Move Confirm, and Strict Ironman Undo.",
				"bg": Color(0.10, 0.16, 0.22, 0.96),
				"border": Color(0.42, 0.56, 0.74, 0.90),
			})

		"icons":
			cards.append({
				"title": "🎨 Gilded Cartographer's Chronicle UI, Candlelit War Table & Hand-Inked World Atlas",
				"body": "• Borderless Dark Walnut Leather & Gold-Leaf Cartouche HUD + Candlelit War Table Menu (recolorable over our layered Royal Bookcloth & Patinated Verdigris Bronze textures): Menus, Top Corner Washes, the Context Drawer, Rectangular Walnut & Brass Minimap, Sculpted Square Walnut-Brass Riveted Plaques, and the Royal Gold Square Smart Action Seal ditch harsh boxy frames for organic smoked-walnut textures, hammered-brass ribbons, and engraved antique-gold nameplates. Change your HUD Primary Color anytime in ⚙ Settings (9 presets including Dark Walnut, Match Civ & Custom Hex)!\n• Illuminated Atlas Typography: Custom Vollkorn serif font family (Medium body, SemiBold buttons, Bold titles) with enlarged readable sizes, lining tabular numbers, and automatic emoji/symbol fallbacks.\n• 100% Hand-Inked Map Visual Parity & Living Map VFX: All 6 map resources render in brass-rimmed medallions, 8 Terrain-Aware Natural Wonders & 6 legendary Great Heroes use bespoke hand-inked sprites (units & Heroes ALWAYS render at top z-index above cities & banners!), all 8 Independent City-States feature 24 unique pop-wise architectural city sprites (3 tiers each!), Ancient Ruins and Raider Camps use full hand-inked isometric landmarks, all 8 empires fly distinct Heraldic Shield Crests (with '?' for unmet civs!), and subtle Living Map VFX animate ocean shimmer, Raider Camp embers, gliding Trade Caravans, and Building sparkle bursts (toggleable via ✨ Reduce Motion).\n• Custom 94-Icon Hand-Drawn Cartographic 128×128 Mipmapped Bloom Icon Pack rendered lossless with mipmap filtering and luminous bloom across EVERY screen (HUD, Menus, Modals, Tech & Policy Trees, Diplomacy, Lenses, Codex & Map Banners — zero raw emoji icons!):\n   • Pack 1 — Frameless Minimalist Resource & Stat Icons: Crisp geometric emblems for all 5 Core Yields (🌾 Food, ⚒ Production, 🪙 Gold, 🔬 Science, 🎭 Culture) and combat stats (HP, Moves, Sight, Attack, Defense, Ranged, Star) used consistently across BOTH the Split Top Bar and the Bottom Info Panel stat/yield chip row.\n   • Pack 2 — Broad Zero-Padding Walnut-Brass Plaques & 74 Transparent Cartographic Icons: Top-Right & Minimap buttons use clean zero-padding dark espresso-walnut plaques, while every square riveted action plaque, Royal Square FAB state, drawer action, modal header, tree pill, and infographic renders a centered hand-drawn gold-and-ink emblem above an auto-fitted engraved nameplate (never a dark box or clipped label!). Press & hold any icon for Touch Tooltips (or hover with mouse on laptop).\n• Zero-Scrollbar Dynamic Panels & Viewport-Safe Auto-Fit Dialogs: The Bottom Context Drawer, Top Corner Washes, Builder Ribbon, Yield Popovers, Combat Versus Card, Guided Coach Card, 2-column Promotion Dialog, full-screen E4 Diagonal-Split Events, and compact menus auto-fit cleanly on every screen size and UI Scale.\n• 100% Mod-Overridable: Mods can override assets/ui/, assets/fonts/, assets/tiles/, assets/cities/, assets/events/, assets/resources/, assets/landmarks/, assets/wonders/, assets/heroes/, assets/crests/, assets/audio/, and assets/icons/ — sprite-less Total Conversions fall back cleanly.",
				"bg": Color(0.14, 0.13, 0.09, 0.96),
				"border": Color(0.95, 0.76, 0.12, 0.94),
			})
			cards.append({
				"title": "📊 Split Corner Top Bar, Tappable Yield Breakdown Popovers, AI Turn Banner, Minimap & Alert Rail",
				"body": "• Split Corner Top Bar: Two completely separate framed corner washes — Top-Left holds Turn & Core Yields, Top-Right holds your 7 action plaques, and the open middle sky between them stays 100% clear and interactive for panning the map!\n• T# — Current Turn number (plus Turn Limit if set, and 🌟GA #T during an active Golden Age).\n• Tappable Yield Breakdown Popovers: Tap ANY Core Yield in the Top-Left Panel (🌾 Food, ⚒ Production, 🪙 Gold, 🔬 Science, 🎭 Culture) to open an instant breakdown popover showing per-city & empire totals plus a 1-tap Empire Details shortcut!\n• 🌾 Food — Empire food per turn (drives city Population growth).\n• ⚒ Production — Empire hammers per turn (builds units, buildings & 🌟 World Wonders).\n• 🪙 Gold — Treasury stockpile & net (+N) income per turn after unit upkeep.\n• 🔬 Science — Research output per turn powering the Tech Tree.\n• 🎭 Culture — Policy Points bank & (+N) Culture/turn (expands borders & unlocks Policies).\n• 💎 Resources — Broad minimalist diamond plaque with resource count badge (opens Resources & Yields ledger).\n• Tech Icon (★ / #% / ✓) — Full-screen Visual Technology Tree (★ glows when research is idle; also inside ☰ Menu or hotkey T).\n• Policy Icon (★) — Full-screen Visual Policy Tree (★ glows when a policy is affordable; never blocks End Turn; also inside ☰ Menu or hotkey P).\n• 🏛 — Empire Hub (Cities | Units | Resources | 🐫 Trade Routes sub-menus).\n• 🌐 / ⚠ / ❗ — World Hub (Victory Race | Diplomacy & Resource Trading | 🏰 City-States | Turn Log); flashes ⚠/❗ ONLY when a rival is actively overtaking you toward Victory! Undiscovered civilizations & City-States stay hidden until First Contact.\n• ⏳ AI Turn Banner — Top-center crest-badged banner showing which rival is acting (masked as Unmet Civilization until discovered), with a 1× / ⚡2× / ⏩ speed pill and live event ticker.\n• 🗺 — Collapsible Rectangular Walnut & Brass Minimap (top-left) toggled by its broad zero-padding Map Scroll plaque (or hotkey M), showing terrain, fog, borders, cities, units, raider camps & live camera box.\n• Swipeable Turn-Start Alert Rail — Compact upper-right pills (⚔ Combat, ★ Hero, 🌟 Wonder, ✨ Discovery, ⚠ Overtaking Threat, 🧭 Scout Alert): tap to jump or swipe right to dismiss.\n• ↶ — 1-Tap Safe Undo; ☰ — System Menu (compact scrollbar-free 2×4 grid: Tech Tree, Policy Tree, Save / Load, Tutorial, Settings, Recap, 🎓 Live Guide, Main Menu).",
				"bg": Color(0.11, 0.16, 0.26, 0.96),
				"border": Color(0.95, 0.76, 0.12, 0.92),
			})
			cards.append({
				"title": "🔍 Seamless 3-Variant Terrain, Dark-Cased Borders & Zero-Overflow Action Grid",
				"body": "• Seamless 3-Variant Hand-Inked Terrain & Cross-Biome Transitions: All 8 biomes (Ocean, Coast, Grassland, Plains, Desert, Tundra, Hills, Mountain) ship with 3 seamless lattice-matched visual variants per biome (50%/25%/25% natural scatter) that merge invisibly side-by-side, plus feathered watercolor cross-biome transition skirts, sandy beaches with seafoam, directional Nile/meadow river-bank floodplains hugging only river edges, cobblestone roads, arched stone bridges, and toggleable Map Hex Grid (Off / Subtle / Crisp in Settings)!\n• Distinct Dark-Cased Territory Borders & Alternating Shared Borders: Every empire border renders with a crisp dark obsidian ink outer casing and subtle contour shadow so borders pop sharply over every biome; shared frontiers alternate cleanly between both empires' colors.\n• Hand-Inked Map Landmarks & Living Markers: Brass-rimmed Resource Medallions, 8 Terrain-Aware Natural Wonders, 24 Pop-Wise City-State Skylines, weathered Ancient Ruins, palisaded Raider Camps with flickering campfire embers, ⇄ Dashed Trade Routes with gliding Caravan tokens (Green = Domestic, Gold = International), ★# Veteran Promotion rank badge, 🚩 Multi-Turn Waypoint & City Rally lines, ⚙ Auto-Improving Builder badge, 🧭 Auto-Exploring, 💤 Sleeping.\n• Square Walnut-Brass Zoom Rail (👁 Lens / + / 🏙 🔍 🗺 🌍 / −): Switch map lenses, zoom smoothly, or cycle 4 Semantic Zoom Tiers (Tactical & City Grandeur display tile yields automatically).\n• Zero-Overflow Action Grid & Separate Unit / City Grids (Continuous Stack/City Cycling):\n   • Enlarged Info Column with Color-Coded Selection Badge (UNIT / ★ HERO / CITY / RIVAL / TILE), minimalist custom-icon stat & yield chip row (matching the Top Bar), Stacked Unit Selector Pills (▶ UnitName), and minimalist-icon clickable co-entity chip make it 100% obvious what is selected — on the map, Units & Heroes always render clearly ABOVE cities & banners!\n   • Separate Grids & Continuous Cycling: Keep tapping any hex with stacked Units and/or a City to cycle smoothly through every Unit and the City (Unit 1 → Unit 2 → … → City → Unit 1) with separate Unit-only and City-only action grids — tap the bottom-right ✕ Deselect square plaque anytime to clear selection!\n   • Right-Side Large Icon Grid (Sculpted Square Walnut-Brass Riveted Plaques with Centered Icon + Auto-Fit Engraved Nameplate, Zero ⋯ Overflow & Zero Scrollbars!): Every available action renders directly in a dynamically sized responsive grid on sculpted square walnut-and-brass riveted plaques — no hidden overflow menu, no clipped text, and never any scrollbar!\n   • Right-Side Utility Column: ▾ Collapse sits on the top-right of the drawer with permanent ✕ Deselect ALWAYS docked directly below it on the bottom-right!\n   • Builder Build Ribbon floats neatly above the drawer with minimalist icons whenever a Builder can build improvements (Farm, Mine, Mill, Post, 🛤 Road).\n   • Docked Combat Versus Card & Haptics: Tapping an attackable target opens a live docked bottom-center Combat Versus Card (visual HP bars with predicted damage, modifiers, Confirm / Cancel) keeping the battlefield visible, paired with tactile Haptics & combat micro-shake (toggleable in Settings).\n   • Direct Grid Icons: 🏛 City (Manager), 🏙 View (City Grandeur), 🚩 Rally (City Rally Point), 🗺 +Tile (Dynamic Tile Costs), 🎯 Fire (Bombard), ⚖ Market, 🔍 Inspect (Unit Inspector — fog-honest on enemies too), ★ Power (Great Hero Active Ability), ⚙ Auto / Prios (Tech-Gated Builder Auto-Improve), 🛡 Fortify, ⚔/🏹/⚖ Stances, 🧭 Explore, 💤/☀ Sleep/Wake, ⏭ Skip, 👤/👥 Split/Army, ⬆ Upgrade, ✕🚩 Stop Waypoint.",
			})

		"zoom":
			cards.append({
				"title": "🗺 4-Tier Semantic Zoom, 👁 Map Lenses, ✨ Natural Wonders & Evolving Empire + City-State Skylines",
				"body": "• Evolving Multi-Pop Hand-Inked Cities & Dedicated City-State Skylines: Empire settlements visibly grow across 6 architectural tiers (Frontier Hamlet Pop 1–2, Growing Town Pop 3–4, Walled City Pop 5–7, Grand Metropolis Pop 8–11, Regal Capital Citadel, Imperial Megacity Pop 12+) — AND all 8 Independent City-States grow in population over time and via Gifts/Quests across 24 bespoke hand-inked architectural sprites (3 Pop tiers each: Pop 1–2, Pop 3–5, Pop 6+), keeping their signature skyline even after Peaceful Annexation!\n• ✨ Terrain-Aware Natural Wonders (8 Hand-Inked Landmarks): Randomized counts scale dynamically with Map Size, AI Count, Difficulty & terrain (plus 🌟 Wonder Mania twist!). Discovering a Natural Wonder grants Gold, Culture & Hero momentum, and claiming its hex inside your borders grants rich permanent tile yields and unique empire bonuses!\n• 👁 Map Lenses (Top of Right Zoom Rail): Tap 👁 Lens for fog-honest strategic overlays — 💎 Resources (green = improved, gold = unimproved & Natural Wonders), ⚔ Threat (visible enemy unit & city attack ranges, strictly respecting fog), 🐫 Trade (active trade corridors & met partner cities), and ⚖ Stability (gold = Golden, green = Stable, red = Unrest).\n• 🏙 City Grandeur Zoom (2.25x – 4.20x): Reveals a smooth 19-slot concentric hex-inside-hex precinct inside every city! See your hand-inked Palace core, gleaming golden 🌟 World Wonders, all 36 custom building sprites (including Watchtowers & Artillery Batteries!), translucent in-progress construction blueprints with %, urban housing quarters, and fortified Stone Walls. Tap ANY building or Wonder sub-hex directly to inspect its stats & yields.\n• 🔍 Tactical Zoom (1.35x – 2.24x): Crisp combat view with organic-footprint hand-inked Tile Improvements (Farm, Mine, Lumber Mill, Trading Post), tile yield pips, and side-by-side fanned army stacks.\n• 🗺 Regional Zoom (0.68x – 1.34x): Balanced operational view for moving armies and expanding borders.\n• 🌍 Strategic Atlas Zoom (0.36x – 0.67x): Empire-wide political map with Alternating Shared Borders — tap any discovered rival nation's territory to open Diplomacy immediately.",
				"bg": Color(0.10, 0.18, 0.26, 0.96),
				"border": Color(0.28, 0.78, 0.96, 0.92),
			})
			cards.append({
				"title": "🏛 Manage City Half-Sheet, Queue Colors & Toasts, City Offense Buildings & Governors",
				"body": "• 🏛 Decluttered Manage City Half-Sheet (Build-First, Unit Sprite Thumbnails, Collapsible Focus & Plans, Zero Scroll-Reset): Opens docked on the right side with Unit Sprite Thumbnails while auto-framing your city cleanly on the live map — showing buildable Buildings & Units right away! Tap Focus & Plans ▼ to expand Citizen Focus, City Governor, and Build Plans anytime without crowding the screen. Queueing preserves exact scroll position and floats confirmation toasts cleanly over the open left map half! Active production glows in Antique Gold, while queued items glow in Burnished Verdigris-Teal with live x1/x2/x3 unit badges and #1/#2 building slots!\n• 🎯 City Offensive Capabilities & Siege Defense: Upgrade cities from passive targets into lethal artillery strongholds! Research Archery → Archer Watchtower (+4 City ATK), Siegecraft → Ballista Bastion (+6 ATK, Range 3 Bombardment), Fortress Ballistics → Trebuchet Keep (+8 ATK, 35% Adjacent Splash), and Bastion Artillery → Artillery Battery (+10 ATK, 2× Volleys/Turn & 45% Splash)!\n• 🏛 Tech-Gated City Governors with 6 Personalities (Unlocked at Writing): Research Writing (pre-mid-game) to appoint a City Governor from 6 distinct Personalities — 🌾 Agrarian Steward, 🪙 Guild Merchant, ⚒ Master Forgemaster, 🔬 Royal Archivist, 🎭 Patron of Arts, or 🛡 Frontier Castellan — each autonomously choosing matching buildings, improvements & units whenever the city is idle (never blocks ✓ Turn!). Also apply 1-tap 📋 Build Templates (🌱 Growth, 🏰 Fortress, 📚 Scholar) or press 💾 Save to store up to 5 custom build plans!\n• 🚩 City Rally Points: Tap 🚩 Rally in Manage City or the City Drawer and tap any passable hex on the map to draw a golden rally line — every newly trained combat unit automatically marches toward that hex!\n• ⚖ City Stability (−10…+10), Conquest Unrest & 🌟 Golden Ages: Cities gain Stability from Unique Luxuries (+2 each, cap +6), Garrison (+2), Fresh Water (+1), Food surplus (+1), and Civic Buildings (Monument +1, Amphitheater +2, Grand Forum +3, Hanging Gardens +2), and lose Stability from Overextension (cities above 4), Conquest Unrest (4T after annexing, decays faster with a garrison!), War Weariness, or Starvation. At +6+ (🌿 Golden) a city earns +15% yields; at −4 or below (⚠ Unrest) it suffers −20% Prod/Gold. Keep empire average Stability ≥ +5 for 3 consecutive turns to trigger a 10-turn Golden Age (+1 Culture/city & +10% Gold)!\n• ⚙ Auto-Worked Improvements, Automatic Focus Optimization & Metropolis Improvement Takeover: Every hand-inked Tile Improvement (Farm, Mine, Lumber Mill, Trading Post) inside your borders is worked AUTOMATICALLY by default and scales upward with controlling city Population (+25% yield per Pop above 1, plus at least +1⚒ per 3 Pop!). Pop 5+/8+ Metropolises automatically absorb bordering improvements from smaller cities.\n• ⚓ Coastal Buildings (Harbor): Harbors require a Coastal City (adjacent Coast/water hex) and cannot be built inland.\n• 🌟 World Wonders (1-Per-World Landmarks): Unique Wonders can only be built ONCE worldwide (50% Production refunded as Gold if beaten; unmet rival names stay hidden until First Contact).\n• Borders & Dynamic Tile Costs: City Culture claims tiles automatically, or tap 🗺+ Tile to inspect live Dynamic Costs (Gold = affordable, Red = need more Gold).\n• Captured Settlements: Choose Annex (direct control, 4T Conquest Unrest), Puppet (autonomous economy, zero Unrest), or Raze (destroy non-capital).",
			})

		"combat":
			cards.append({
				"title": "⚔ Unit Stats, ★ Great Heroes (Arrival Events), Heraldic Crests & Combined-Arms Armies",
				"body": "• Distinct Hand-Inked Units, High-Visibility Z-Order & Readable Animations: All 24 core, Unique & bundled Mod units render with unmistakable hand-inked silhouettes wearing live Team-Color livery (shading cleanly across vivid tones, Ivory-White Solis, and Charcoal-Black ☠ Raiders) ALWAYS layered strictly ABOVE cities, city banners, and map props, with matching unit portraits inside Manage City, Unit Inspector, Empire Hub, and Promotion dialogs. Units carry their empire's hand-inked Heraldic Shield Crest (or Two-Tone Faction Shield Crest fallback on sprite-less mods, with Automatic Jersey Collision Resolver for 4–8+ empires; unmet civs show '?'), animate ~1s clashes with Floating Combat Numbers (-N, ☠ SLAIN!, ⚔ COMBINED ARMS!, +XP, ★ LEVEL UP!, +🪙 plunder), and fan out neatly in 🔍 Tactical Zoom.\n• ★ Randomly-Arriving Great Heroes & Mythic Arrival Events (6 Legends): From Turn 12 onward, heroic deeds (battles, Wonders, Natural Wonders, Events) build Heroic Momentum for a rare chance to draw one of 6 unique Great Heroes — Aurelian Warlord (War Rally), Master Siegewright (Breach Walls), Grand Architect (Instant Masterwork), Master Merchant (Royal Charter), High Sage (Grand Revelation), and Sea Sovereign (Tempest Surge). BEFORE a Great Hero appears on the map, a full-screen Mythic Arrival Event fires explaining how and why they answered your banner AND their exact live spawn rarity (e.g., 1-in-N turns), letting you choose how to welcome them before they deploy above your capital with a golden aura ring and bespoke active Hero Power VFX!\n• ♥ HP (100 base): Combat effectiveness drops as units take damage (50%–100% power scaling).\n• ⚔ Melee Strength: Power for direct melee attacks and defense.\n• 🏹 Ranged Strength & 🎯 Range: Ranged & Siege units bombard from afar without taking melee counter-damage!\n• 🏃 Moves & 👁 Sight: Hexes moved per turn (Roads halve cost; Forests/Hills cost more) and fog-of-war vision radius.\n• ⚒ Charges: Builder construction uses before retiring (Civilians such as Builders & Settlers do not receive combat XP or promotions); 🪙 Upkeep: Gold cost per turn above free unit cap.\n• Inspecting Enemy Units: Tap any visible enemy or neutral raider tile to see its unit name, faction, diplomatic relation, minimalist stat chips, stance, and active Promotions right in the bottom drawer — tap 🔍 for the complete Unit Inspector (fog-honest).\n• Decisive Tactical Armies & Combined Arms (👥 Army vs 👤 Split Choice): Stack combat units on one hex (Base Cap 2, raised to 3–4 via Bronze Working & Iron Working). Moving or setting multi-turn waypoints as an Army stays your explicit choice (toggle Split 👤 anytime to command a single unit). Fighting as an Army adds strong HP-weighted support (+58% melee, +68% ranged support, +72% siege vs cities), Army Formation (+8%/+16%) or Combined Arms Synergy (+15% Frontline+Ranged/Siege, +20% Full 3-Arm with Cavalry), plus Coordinated Mass (+15% dmg/extra unit) and Counter-Fire Suppression (-15% counter-dmg/extra unit) while firing live supporting volleys!",
				"bg": Color(0.22, 0.11, 0.12, 0.96),
				"border": Color(0.92, 0.36, 0.36, 0.92),
			})
			cards.append({
				"title": "🛡 Tier I–III Promotions, City Artillery, Encirclement Siege & Surrender Offers",
				"body": "• Combat-Only Veteran Promotions (16 Class-Tagged Tier I–III Promotions in Compact 2-Column viewport-safe Dialog): Only military/combat units earn combat XP and ★ Veteran Promotions (Civilian Builders and Settlers never prompt for combat promotions). Unlock class-specialized Tier II upgrades and gold Tier III capstones: Shock I→II→Blitz (attack twice/turn), Drill I→II→March (+15 HP heal every turn), Volley I→II→Range +1 (+1 attack range), Siege Craft I→City Breaker→Logistics (double attack + move after attacking), plus specialists Field Medic (+10 HP/turn self & adjacent ally aura), Swift March (+1 move), Raider (+25% flanking for Cavalry/Recon), and Boarding Party (+25% naval attack).\n• 🎯 Offensive City Bombardment & Artillery Splash: Cities naturally bombard at Range 2 — build Archer Watchtower (+4 ATK), Ballista Bastion (Range 3), Trebuchet Keep (35% adjacent hex splash damage), and Artillery Battery (2× Volleys/Turn + 45% splash) to turn border cities into devastating fire-support bastions!\n• Transparent Pre-Combat Preview: Every attack shows exact predicted damage and itemizes every Promotion Name & bonus (e.g. +20% ★ Shock I, +20% ★ Drill I, +35% ★ Siege Craft I) before you commit.\n• Upgrades Retain Promotions: Upgrading a veteran unit (⬆ Upgrade) carries over all earned Promotions — their exact Promotion Names & active stat bonuses stay deployed on the upgraded unit across the Context Drawer, Unit Inspector, Empire Units tab, map ★ badge, and Combat Preview.\n• Strategic Supply Bonus: Units backed by their strategic resource (e.g., Iron for Swordsmen/Musketeers/Cannons, Horses for Horsemen/Knights) earn +15% Combat Strength and -20% Production Cost!\n• Neutral Raiders & Raider Camps (☠): Wildland Raiders (or Void Marauders in Star Frontiers) guard hand-inked palisaded camps with flickering campfire embers scattered across the frontier. Defeat the guard and step onto the Raider Camp to clear it for instant Gold + Veteran XP bounties!\n• Counter-Classes & Flanking: Anti-Cavalry (+40% vs Cavalry), Siege (+75% vs Cities), Flanking (+10% per adjacent ally, +20% for Cavalry), Rivers (-20% melee attack until Iron Working).\n• Stances: Assault (+15% attack / exposed), Skirmish (safer poke, cannot capture cities), Fortify (+15%→+25% defense).\n• 🔥 Encirclement Siege & 🏳 AI Surrender Offers: Surround a city on 3+ hostile sides (2+ on narrow coasts) to mark it [Besieged] 🔥 — cutting its +8 HP/turn healing AND reducing city Defense by −20% (3 sides) to −30% (4+ sides)! Once a warring AI empire is broken, it proactively opens a Royal Council Surrender Offer proposing Gold Tribute + Peace, City Cession + Peace, or Tributary Vassalage so victorious wars finish cleanly without tedious mop-up!",
			})

		"tech":
			cards.append({
				"title": "🌳 Branching Visual Tech Tree (31 Techs), City Offense Path, ⚡ Eurekas & Live Inspector",
				"body": "• Tap 🔬 in the top bar to open the interactive organic branching Technology Tree (drag to pan, two-finger pinch or use − | 100% | + | Fit to zoom 55%–145%, toggle 🔗 Links for secondary cross-links, jump straight to any Era chip, filter by Branching Tech Tracks: 🌾 Civic, ⛵ Maritime, 📜 Scholarship, ⚔ Military, or switch to 📋 List View).\n• ⚡ Eureka Tech Boosts (−30% Science): Complete gameplay milestones (e.g., Found a Coastal City for Sailing, Build a Farm for Pottery/Irrigation, Clear a Raider Camp for Archery, Improve Iron for Iron Working, Establish a Trade Route for Currency) to earn an instant −30% Science cost discount marked ⚡ on the tree & 💡 Eureka hints inside the inline inspector!\n• Crystal-Clear Visual Unlocks, Lineage Glow & Inline Preview Bar: Tapping any tech glows its full ancestor & downstream lineage in gold, dims unrelated branches, and previews every unlocked Unit, ⭐ Unique Unit, Building, 🌟 World Wonder, Improvement, 🏆 Victory milestone & Empire Bonus right below the tree (tap again or press ℹ Details for full breakdown!).\n• True Strategic Specialization & City Offense Branch: Beeline Sailing → Celestial Navigation → Compass → Astronomy for sea mastery; Pottery → Irrigation → Engineering → Architecture for mega-cities; Writing → Philosophy → Mathematics → Printing Press for research & culture; Mining → Bronze/Iron Working → Gunpowder → Military Science for field armies; OR Archery → Siegecraft → Fortress Ballistics → Bastion Artillery for Range-3, multi-volley splash-damage City Artillery!\n• Color Links & Unique Units: Green = Completed • Gold = Active • Cyan = Queued • Blue = Ready • ⭐ = Unlocks your Civilization's Unique Unit!\n• 1-Tap Path Queueing (🎯 Research Path): Tap ANY future locked technology (even 5 eras ahead!) and press 🎯 Research Path to queue every required prerequisite in order automatically.",
				"bg": Color(0.09, 0.19, 0.22, 0.96),
				"border": Color(0.22, 0.84, 0.94, 0.92),
			})
			cards.append({
				"title": "📜 Branching Policy Tree, Bonus Pills, Doctrinal Forks & 3-Way Ideologies",
				"body": "• Your empire's 🎭 Culture accumulates into Policy Points. Tap 📜 to open the zoomable organic 4-Tier Visual Policy Tree (pinch or use − | 100% | + | Fit, toggle 🔗 Links, use Tier Jump chips, and filter by 🏛 Civic, 🪙 Commerce, ⚔ Military, or ⚖ Ideology).\n• Color-Coded Bonus Pills & Inline Inspector: Every policy card displays clean bonus pills — tap any policy to highlight its lineage & rival forks in gold and press 📜 Adopt or ℹ Details right inside the docked bottom inspector!\n• Mutually Exclusive Doctrinal Forks (✕ Dashed Red): Each branch splits into Mutually Exclusive paths that reshape your civilization:\n   🏛 Civic Fork: Tall Urban Planning (+Prod, Builder) ✕ Wide Frontier Mandate (-Unit cost, +Culture).\n   🪙 Commerce Fork: Free-trade Mercantile Charter (+Gold, +Trade) ✕ State Royal Monopolies (+Prod, +Gold, -Food), plus Scholarly Patronage → Enlightenment.\n   ⚔ Military Fork: Offensive War Logistics (forking into Shock Corps ✕ Artillery Corps) ✕ Defensive Bastion Doctrine → Iron Ramparts.\n• 3-Way National Ideology Capstones: Choose ONE final government identity — Grand Republic (Culture/Trade), Imperial Autocracy (Total War, -Culture), or Technocratic Directorate (Hyper-Science, -Attack).\n• Zero Forced Picks: Unspent Policy Points NEVER block ✓ Turn — save freely while 📜★ signals affordable doctrines.",
			})

		"economy":
			var yield_lines: PackedStringArray = PackedStringArray()
			if ruleset != null:
				for yid: String in ruleset.get_yield_ids():
					var ydef: Dictionary = ruleset.get_yield(yid)
					var role: String = str(ydef.get("role", "custom"))
					var detail: String = ""
					match role:
						"growth":
							detail = "Feeds Pop (1/Pop upkeep) & fills Growth bar — higher Pop works more tiles AND gives +1 free Science/Pop!"
						"production":
							detail = "City hammers that build Units, Buildings, World Wonders & Projects (60% yield conversion)."
						"currency":
							detail = "Empire treasury for upkeep, Rush-Buying (2.2x cost), buying border tiles (🗺+ Tile), Unit Upgrades & Diplomacy."
						"research":
							detail = "Empire research fueling the Tech Tree & Science Victory (+1 base Science per Pop before multipliers)."
						"expansion":
							detail = "Dual role: expands each city's borders automatically AND fills empire Policy Points (and Cultural Victory)."
						_:
							detail = "Custom ruleset yield."
					yield_lines.append("• %s (%s) — %s" % [
						str(ydef.get("name", yid.capitalize())),
						role.capitalize(),
						detail,
					])
			cards.append({
				"title": "📊 Core Yields & Their Roles",
				"body": "\n".join(yield_lines),
				"bg": Color(0.11, 0.17, 0.13, 0.96),
				"border": Color(0.35, 0.78, 0.45, 0.90),
			})

			var res_lines: PackedStringArray = PackedStringArray([
				"Map resources fall into 3 categories — all give immediate tile yields when worked, while Strategic & Luxury resources unlock empire-wide bonuses once improved by a Builder, settled on, or imported via Diplomacy:",
				"• Bonus Resources: Supercharge local city tile yields (growth or hammers) — no empire-wide pool.",
				"• Strategic Resources: Grant Strategic Supply (-20% Production Cost & +15% Combat Strength) to every matching unit empire-wide!",
				"• Luxury Resources: Each UNIQUE accessible Luxury grants +2 Gold & +2 Culture/turn empire-wide. Duplicate copies don't stack — export spares to rivals for +60 Gold & +10 Opinion!",
			])
			if ruleset != null and not ruleset.resources.is_empty():
				res_lines.append("")
				res_lines.append("Active Ruleset Map Resources:")
				var r_list: Array = ruleset.resources.values()
				r_list.sort_custom(func(a: Variant, b: Variant) -> bool:
					var ca: String = str((a as Dictionary).get("category", "bonus"))
					var cb: String = str((b as Dictionary).get("category", "bonus"))
					if ca != cb:
						return ca < cb
					return str((a as Dictionary).get("name", "")) < str((b as Dictionary).get("name", ""))
				)
				for rv: Variant in r_list:
					var rd: Dictionary = rv as Dictionary
					var rid: String = str(rd.get("id", ""))
					var rname: String = str(rd.get("name", rid.capitalize()))
					var rcat: String = str(rd.get("category", "bonus")).capitalize()
					var ys: String = _format_yield_dict(ruleset, rd.get("yields", {}) as Dictionary)
					var extra: String = ""
					if rcat == "Strategic":
						var used_by: PackedStringArray = PackedStringArray()
						for uv2: Variant in ruleset.units.values():
							var u2: Dictionary = uv2 as Dictionary
							if str(u2.get("strategic_resource", "")) == rid:
								used_by.append(str(u2.get("name", u2.get("id", ""))))
						extra = " • Powers: %s (-20%% cost, +15%% Str)" % (", ".join(used_by) if not used_by.is_empty() else "Strategic units")
					elif rcat == "Luxury":
						extra = " • Empire: +2 Gold, +2 Culture (first unique copy)"
					res_lines.append("   ▪ %s [%s]: %s%s" % [rname, rcat, ys, extra])
			cards.append({
				"title": "💎 Map Resources: Bonus, Strategic & Luxury",
				"body": "\n".join(res_lines),
				"bg": Color(0.14, 0.15, 0.22, 0.96),
				"border": Color(0.95, 0.76, 0.12, 0.90),
			})

			cards.append({
				"title": "🐫 Trade Routes, Wartime Caravan Raiding, Dynamic Auto-Improve Workers & Ruins",
				"body": "• Trade Routes & Wartime Caravan Raiding (🏛 Empire Hub → 🐫 Trade): Send Domestic Trade Routes (+3 Food & +2 to +4 Prod directly to origin city) or International Trade Routes to peaceful rival cities (+5 to +8 Gold & +2 Science; Allies add +2 Gold & +1 Science!). Expand capacity via Currency, Compass, Banking, Mercantile Charter, Grand Republic, or the Colossus World Wonder. While at war, hostile trade caravans travel visibly across the hex map — move a combat unit onto or adjacent to a hostile caravan and tap the golden Raid plaque to plunder +40–75 Gold, heal +10 HP, and sever their supply line!\n• Builders, Auto-Worked Improvements & Tech-Gated Auto-Improve Workers (Unlocked at Masonry): Farm (+2 Food), Mine (+2 Prod, +1 Gold on Hills/Desert), Lumber Mill (+2 Prod on Forest), Trading Post (+3 Gold, +1 Science), and 🛤 Roads (0.5x movement cost). Research Masonry to unlock ⚙ Auto-Improve Workers — set your own Priority 1 / Priority 2 / Priority 3 improvement order, and Builders automatically improve unimproved tiles strictly inside your own borders (pausing safely near enemies!). ALL improvements inside borders are worked AUTOMATICALLY by default, AND their output scales with controlling city Population (+25% per Pop above 1, plus at least +1⚒ per 3 Pop!). Improving Strategic/Luxury hexes activates their empire bonuses!\n• Ancient Ruins (✦): Step onto glowing ruins for instant Gold, Tech/Culture boosts, Population, or Veteran XP.",
			})

			if ruleset != null and not ruleset.units.is_empty():
				var unit_lines: PackedStringArray = PackedStringArray()
				var u_list: Array = ruleset.units.values()
				u_list.sort_custom(func(a: Variant, b: Variant) -> bool:
					var ua: int = 1 if ruleset.is_unit_unique(str((a as Dictionary).get("id", ""))) else 0
					var ub: int = 1 if ruleset.is_unit_unique(str((b as Dictionary).get("id", ""))) else 0
					if ua != ub:
						return ua < ub
					return int((a as Dictionary).get("cost", 0)) < int((b as Dictionary).get("cost", 0))
				)
				for uv: Variant in u_list:
					var u: Dictionary = uv as Dictionary
					var uid_r: String = str(u.get("id", ""))
					var is_uu: bool = ruleset.is_unit_unique(uid_r)
					var rng_s: String = " • 🏹%d(R%d)" % [int(u.get("ranged_strength", 0)), int(u.get("range", 1))] if int(u.get("ranged_strength", 0)) > 0 else ""
					var sr_id: String = str(u.get("strategic_resource", ""))
					var sr_s: String = " • 💎%s" % str(ruleset.get_resource(sr_id).get("name", sr_id)) if not sr_id.is_empty() else ""
					var u_tag: String = ""
					if is_uu:
						var nids_u: Array = u.get("nation_ids", []) as Array
						var civ_n: String = str(ruleset.get_nation(str(nids_u[0])).get("name", str(nids_u[0]))) if not nids_u.is_empty() else "Unique"
						u_tag = " [⭐ %s]" % civ_n
					unit_lines.append("• %s%s%s — ⚔%d%s • 🏃%d • Cost %d⚒%s" % [
						"⭐ " if is_uu else "",
						str(u.get("name", uid_r)),
						u_tag,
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

		"growth":
			cards.append({
				"title": "⚒ Increasing Production Speed (With Example)",
				"body": "• Improve Hammer Tiles (Auto-Worked + Pop Scaling!): Build Mines (+2⚒ +1🪙 on Hills/Desert) and Lumber Mills (+2⚒ on Forest, especially on Timber). Every border improvement is worked AUTOMATICALLY and scales with controlling city Population (+25%/Pop above 1, plus +1⚒ per 3 Pop even on Farms!) — so growing a Metropolis (Pop 5+) supercharges every Mine, Mill & Farm AND lets it take over bordering improvements from smaller neighboring cities!\n• Grow Pop & Focus: Higher Population boosts every controlled improvement AND adds extra citizens who automatically work the best unimproved Hills/Forests according to your City Focus (Manage City → ⚒ Prod Focus).\n• Buildings: Build Watermill (+1⚒ +2🌾 on River), Barracks (+1⚒), Aqueduct (+1⚒), Harbor (+1⚒), and Workshop (+3⚒ AND +20% City Production at Guilds).\n• Policies & Discounts: Urban Planning (+15% Prod all cities, +1 Builder charge), Civic Craft (-15% Building cost), War Logistics (-15% Unit cost) — stacks with Iron/Horses Strategic Supply (-20% Unit cost) for -35% total unit cost!\n• Domestic Trade Route: Send a Domestic caravan from the city that needs hammers for +3 Food & +2 to +4 Production/turn (plus Gold Rush-Buy for instant standard items).\n• Worked Example: A Pop 1 Capital making 8⚒/turn takes 9 turns for a 70⚒ Swordsman. Grow to Pop 5 with an Iron Mine (base +2⚒ scaled to +4⚒ by Pop 5, auto-worked!), Workshop (+3⚒, +20%), Urban Planning (+15%), War Logistics (-15% cost), and a Domestic Trade Route (+2⚒): city output rockets past 24⚒/turn while Swordsman cost drops to 46⚒ (-35%) → finished in just 2 turns!",
				"bg": Color(0.20, 0.13, 0.08, 0.96),
				"border": Color(0.98, 0.57, 0.24, 0.92),
			})
			cards.append({
				"title": "🔬 Increasing Science Speed (With Example)",
				"body": "• Population Is Your Core Engine: Every single citizen generates +1 base Science automatically BEFORE building and policy % multipliers!\n• Stack Science Buildings & Wonders: Library (+3🔬, +20%), University (+5🔬, +25%), Observatory (+5🔬, +15%), Grand Academy (+8🔬, +25%), plus World Wonders Great Library (+4🔬, +20%) and Grand Observatory (+6🔬, +25%).\n• Enlightenment Policy (Commerce): Grants +15% Science in all cities AND +1 extra Science per Population (doubling every citizen's Science from 1 → 2!).\n• Tiles, Trade & Vassals: Work Jungle hexes (+1🔬) and Trading Posts (+3🪙 +1🔬), send International Trade Routes (+2🔬, or +3🔬 with Allies), and Vassalize beaten rivals (25% Science tribute).\n• Research Grant Project: Once key buildings are done, high-Production cities can run 🔬 Research Grant to convert 60% of their Production directly into Science every turn!\n• Worked Example: A Pop 6 Capital with Base City (+2), Palace (+3), 6 Pop (+6), Library (+3, +20%), University (+5, +25%), and Enlightenment (+6 Pop Sci, +15%) produces (2+3+6+6+3+5) × 1.60 = 40🔬/turn from ONE city — plus +3🔬 per Allied Trade Route!",
				"bg": Color(0.08, 0.17, 0.24, 0.96),
				"border": Color(0.22, 0.74, 0.97, 0.92),
			})
			cards.append({
				"title": "🗺 Increasing Expansion Speed (With Example)",
				"body": "• 1) Found New Cities Faster: Train (or Gold Rush-Buy) Settlers (55⚒; 47⚒ with War Logistics) and escort them past Raiders. Settle ≥3 hexes from existing cities, next to Rivers or Coast (Fresh Water = +15% faster Pop growth + River +1 Food) and within 2 hexes of Resources.\n• 2) Expand City Borders Faster: Culture automatically claims high-value tiles whenever stored Culture hits 18 + 10×radius (28🎭 at ring 1, 38🎭 at ring 2). Build an early Monument (+3🎭 for just 35⚒) in every new city, work Spices (+1🎭), build Wonders (+2–3🎭), or adopt Grand Republic (+20% Culture). For contested Iron/Gold/Wheat hexes, tap +Tile to buy them instantly with Gold!\n• 3) Grow New Colonies Rapidly: Build Farms (+2🌾, up to 7🌾 on River Wheat Grassland!), Granary (+3🌾, +15%), Aqueduct (+3🌾, +15%), Hanging Gardens (+5🌾, +20%), adopt Tradition (+20% Food), and send a Domestic Trade Route (+3🌾 +2⚒) straight into new cities.\n• Worked Example: Found a River Grassland colony (5🌾 base), assign a Domestic Trade Route (+3🌾 +2⚒), buy an adjacent Wheat hex with +Tile, and build a Farm (+2🌾) + Monument (+3🎭): net Food leaps from 4 → ~13/turn (Pop 2 in 2 turns, Pop 3 in 5 turns!), while Monument cuts border growth from 14 turns down to 5–6 turns!",
				"bg": Color(0.11, 0.19, 0.14, 0.96),
				"border": Color(0.30, 0.85, 0.52, 0.92),
			})

		"diplomacy":
			cards.append({
				"title": "🤝 First Contact, Living Leader Agendas, Closed/Open Borders & Pacts",
				"body": "• First Contact & Hidden Civ Identities: Undiscovered civilizations remain completely hidden (masked as Unmet Civilization / ? across Diplomacy, Victory Race, Threat Alerts, AI Turn Banner, Trade Routes, and Wonders) until your units or borders spot them!\n• Relation Meter, Living Leader Agendas & Compact Cards: Open 🌐 World Hub → 🤝 Diplomacy (or tap discovered rival borders in 🌍 Atlas zoom) to view every met empire's Diplomacy Color Badges, visual -100…+100 Relation Meter, active treaties strip, and collapsible ℹ Info breakdown showing each Ruler's Living Leader Agenda (evaluating your military, trade, wonders, peace, or tech!) — with scroll position cleanly preserved across deals.\n• 🚪 Closed Borders & Open Borders (20 Turns): By default in new matches (toggleable in Match Setup → ⚙ Rules), peaceful foreign borders block military units (Scouts & Civilians may still pass). Sign 🚪 Open Borders (+10 Opinion, 20T) or 🤝 Alliance to march freely across friendly lands!\n• 🔬 Research Pact (25T) & 🛡 Defensive Pact (25T): Research Pacts (40 Gold each) grant +15% Science while at peace (+12 Opinion); Defensive Pacts automatically pull your guarantor into war if an aggressor attacks either partner (AI partners even unite against runaway leaders!).\n• 🪙 Diplomatic Gifts & 💎 Resource Trade Deals (10T): Send 50 Gold (+15 Opinion), import Strategic/Luxury resources (60 Gold), or export surplus (+60 Gold, +10 Opinion).\n• 🕊 10-Turn Truce & 🤝 Alliance: Truce ends war for 10T (+5 Trust; breaking drops -25 Trust); Alliance (Opinion ≥ -15) grants peace, border passage, and boosted International Trade Routes!",
				"bg": Color(0.14, 0.13, 0.24, 0.96),
				"border": Color(0.62, 0.50, 0.94, 0.90),
			})
			cards.append({
				"title": "🏰 Unique City-State Personalities, Unique Buildings, 👑 Vassals & Smart Coalition AI",
				"body": "• 🏰 Unique City-States (🌐 World Hub → 🏰 City-States, 100% fog-honest): Discover Mercantile (+3 Gold/t & +1 Trade Route cap), Scholarly (+3 Science/t), Militaristic (+15% Unit XP & -10% Unit Cost), and Maritime (+2 Food Capital / +1 other cities) City-States (+15 Gold First Contact)! Every City-State has its own unique Personality (e.g. Carthago Shrewd Traders −10 Gold gifts, Alexandria +8 Inf per Tech, Athenae +10 Inf per Policy, Rhodos Suzerain at 50 Inf, Tyrus +35 Inf gifts, Sparta/Venetia/Valyria bonus Quest Inf) AND a Unique Building (buildable across your empire while Suzerain, and automatically pre-built on Peaceful Annexation at 100 Inf)!\n• 👑 Demand Vassal & 🏳 Proactive AI Surrender Offers: While at war with an overwhelmed rival, either demand capitulation in Diplomacy OR accept their proactive Royal Council Surrender Offer (Gold Tribute, City Cession, or Tributary Vassal paying 25% Gold & Science tribute every turn and counting toward Domination Victory).\n• Smart Fog-Honest & Adaptive AI: AI rivals NEVER peek through fog-of-war and receive ZERO hidden yield cheats (unless you opt into an AI Handicap or 🎭 Adaptive Dynamic Difficulty). Even Explorer AI upgrades its troops and engages lightly in diplomacy, while stronger AIs execute Siege-First attacks, launch Amphibious coastal landings, contest City-States, hunt Raider Camps, and form Anti-Runaway Coalitions!",
			})
			cards.append({
				"title": "🕵 Royal Covert Ops, ⚖ Council of Sovereigns & 🔥 Late-Game Global Crises",
				"body": "• Royal Covert Ops (🌐 World Hub → Covert): Deploy Royal Agents (1 Agent base, 2 Agents at 6+ Techs) into met rival capitals for 4 focused missions — Gather Intel (reveals city + 3-hex fog for 8T), Steal Eureka (discounts an unresearched rival tech), Sabotage Defenses (−25% City DEF & disables City Artillery for 4T before a siege!), or Incite Unrest (−3 Stability for 5T). Agents face a detection risk that carries a diplomatic penalty if caught!\n• Council of Sovereigns (🌐 World Hub → Council): Every 14 turns from the mid-game onward, all surviving empires vote on global 12-turn Decrees (Grand Market Charter, Scholars' Accord, Pax Imperialis, Naval Supremacy, or Builders' Concord). Voting Power = 1 base + 1 per Suzerain City-State + 1 during a Golden Age!\n• Global Crises (Turn 42+, or Turn 20+ in Twilight of Empires): Late-game storms shake up the endgame — Great Plague, Crimson Raider Horde, or Imperial Tax Revolt — creating dramatic final-stretch swings.",
			})
			if ruleset != null and not ruleset.nations.is_empty():
				var civ_lines: PackedStringArray = PackedStringArray()
				var n_keys: Array[String] = []
				for nk: Variant in ruleset.nations.keys():
					n_keys.append(str(nk))
				n_keys.sort()
				for nid_c: String in n_keys:
					var nd: Dictionary = ruleset.get_nation(nid_c)
					var ptitle_c: String = str(nd.get("personality_title", ""))
					var p_suf: String = (" — ★ " + ptitle_c) if not ptitle_c.is_empty() else ""
					var entry: String = "• %s (%s%s)" % [str(nd.get("name", nid_c)), str(nd.get("leader", "")), p_suf]
					var ps: Array = nd.get("pros", []) as Array
					var cs: Array = nd.get("cons", []) as Array
					if not ps.is_empty():
						entry += "\n   ✅ Pros: " + str(ps[0])
					if not cs.is_empty():
						entry += "\n   ⚠ Cons: " + str(cs[0])
					var uus: Array[Dictionary] = ruleset.get_nation_unique_units(nid_c)
					if not uus.is_empty():
						var u0: Dictionary = uus[0]
						entry += "\n   ⭐ Unique Unit: %s — %s" % [str(u0.get("name", "")), str(u0.get("unique_note", ""))]
					civ_lines.append(entry)
				cards.append({
					"title": "👑 Active Civilizations: Kings, Personalities, Pros, Cons & Unique Units",
					"body": "\n".join(civ_lines),
					"bg": Color(0.15, 0.13, 0.08, 0.96),
					"border": Color(0.95, 0.76, 0.12, 0.90),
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
				"title": "🏆 Active Victory & Defeat Conditions",
				"body": "\n".join(v_lines) + "\n• ⏱ Turn Limit Score Victory — If a Turn Limit is configured, highest Empire Score wins on the final turn.\n• ☠ Elimination & Defeat — If you lose all settlements AND have no Settlers (or founding ships) left on the map to rebuild, Defeat is declared immediately.",
				"bg": Color(0.20, 0.16, 0.08, 0.96),
				"border": Color(0.95, 0.76, 0.12, 0.94),
			})
			cards.append({
				"title": "🚨 Overtaking Rival Threat Monitor, 📈 Post-Match Chronicle & 🏆 Hall of Fame",
				"body": "• Open 🌐 World Hub → 🏆 Victory anytime to compare your progress bars side-by-side against EVERY rival across every Victory path (including full transitive Science tech-chain progress and Science/turn income).\n• Overtaking-Only Warnings: Warnings trigger ONLY when a rival is actively overtaking you in a Victory track (their progress exceeds yours)! If you lead the race, the HUD stays calm. When an overtaking rival passes 55%, the World Hub shows ⚠; at 75%+ or when researching a final Victory tech ahead of you, ❗ flashes red/gold with a Turn-Start Alert so you can race ahead or launch a strike!\n• Post-Match Chronicle & Persistent Hall of Fame: Every completed campaign opens a 3-tab Victory Chronicle — Aged Parchment Proclamation, vellum Empire Graphs (Score, Military, Science, Culture, Territory), and an animated Border Ownership Timelapse (Play/Pause, 1×/2×/4×) — and automatically enshrines your reign inside Main Menu → 📜 Chronicle → 🏆 Hall of Fame!",
			})

	return cards


static func _add_card(
	parent: VBoxContainer,
	title: String,
	body: String,
	bg_col: Color,
	border_col: Color,
	ui_scale: float,
	icons: IconLibrary = null
) -> void:
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	var warm_base: Color = Color(0.14, 0.095, 0.06, 0.94)
	sb.bg_color = warm_base.lerp(bg_col, 0.38)
	sb.bg_color.a = 0.94
	sb.border_color = border_col
	sb.set_border_width_all(0)
	sb.border_width_left = 4
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(int(roundf(12.0 * ui_scale)))
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(roundf(6.0 * ui_scale)))

	var title_fs: int = clampi(int(roundf(21.0 * ui_scale)), 17, 32)
	var tl: Label = Label.new()
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITheme.apply_display_font(tl)
	tl.add_theme_font_size_override("font_size", title_fs)
	tl.add_theme_color_override("font_color", Color(0.99, 0.97, 0.88))
	if icons != null and icons.get_loaded_icon_count() > 0:
		var tp: Dictionary = icons.extract_leading_icon(title)
		var ttex: Texture2D = tp.get("tex", null) as Texture2D
		tl.text = str(tp.get("text", title))
		if ttex != null:
			var thb: HBoxContainer = HBoxContainer.new()
			thb.add_theme_constant_override("separation", int(roundf(8.0 * ui_scale)))
			thb.add_child(IconLibrary.make_icon_rect(ttex, clampi(int(roundf(24.0 * ui_scale)), 19, 32)))
			thb.add_child(tl)
			vb.add_child(thb)
		else:
			vb.add_child(tl)
	else:
		tl.text = title
		vb.add_child(tl)

	var body_fs: int = clampi(int(roundf(18.5 * ui_scale)), 15, 29)
	var body_col: Color = Color(0.93, 0.89, 0.80)
	if icons != null and icons.has_mapped_emoji(body):
		var rtl: RichTextLabel = icons.make_rich_label(body, body_fs, body_col, clampi(int(roundf(float(body_fs) * 1.15)), 18, 30))
		rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(rtl)
	else:
		var bl: Label = Label.new()
		bl.text = body
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.add_theme_font_size_override("font_size", body_fs)
		bl.add_theme_color_override("font_color", body_col)
		vb.add_child(bl)

	card.add_child(vb)
	parent.add_child(card)
