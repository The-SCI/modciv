---
description: Mandatory Modciv project rules, including keeping BOTH the in-game Tutorial & Icon Codex AND the Interactive Live-Game Guided Tutorial synchronized with every UI, icon, text, setting, or mechanic change.
---

# Modciv Project Rules

## 1. Mandatory Tutorial Codex & Live Guided Tutorial Synchronization (ALWAYS ENFORCED)

Whenever **any** gameplay mechanic, UI element, icon, text label, stat, setting, zoom tier, tech/policy rule, diplomacy rule, victory condition, or main menu option is added, renamed, rebalanced, or removed in Modciv:

1. **You MUST update BOTH [`src/ui/tutorial_codex.gd`](src/ui/tutorial_codex.gd) AND [`src/ui/guided_tutorial.gd`](src/ui/guided_tutorial.gd)** in the same change set so that BOTH the reference **Tutorial & Icon Guide** AND the step-by-step **Live-Game Guided Tutorial** (`🎓 Guided Tutorial` on Main Menu and `☰ → 🎓 Live Guide` in-game) accurately reflect:
   - Every Top Bar icon, text readout, AI Turn Banner control, Minimap & Alert Chip, Zoom button icon, Context Drawer action/overflow/ribbon/stack icon, and temporary emoji/symbol icon.
   - Every Unit stat, City stat, Yield icon, Combat modifier, Floating Combat Number, Siege rule, Auto-Worked Improvement rule, Coastal Harbor rule, and Balance rule.
   - Every Zoom Tier (including `🏙 City Grandeur` sub-hex interaction), Tech Tree / Research Path mechanic, Policy Tree / Doctrinal Fork / Ideology rule, Diplomacy rule, Victory condition, and Overtaking-Only Rival Threat alert.
   - Every Settings option (including UI Scale, AI Turn Speed, Sound Effects, 2-Tap Move Confirm, and Strict Ironman Undo), Touch Tooltip behavior, Smart Back Navigation, and Main Menu match setup option.
2. **You MUST keep BOTH automated Coverage Guard tests in [`tests/run_tests.gd`](tests/run_tests.gd)** — for [`TutorialCodex.get_all_chapters_plain_text`](src/ui/tutorial_codex.gd) AND [`GuidedTutorial.get_all_steps_plain_text`](src/ui/guided_tutorial.gd) — up to date and passing so stale or missing tutorial coverage fails headless CI immediately.
3. **Never ship a feature, UI/text change, icon change, setting, or balance change without updating BOTH [`src/ui/tutorial_codex.gd`](src/ui/tutorial_codex.gd) AND [`src/ui/guided_tutorial.gd`](src/ui/guided_tutorial.gd).**

## 2. Data-Driven Modding Invariant

- Never hardcode faction names, yield names, unit types, building lists, or tech IDs into UI or simulation logic without reading dynamically from `Ruleset` with safe fallbacks so Total Conversion mods (such as *Star Frontiers* and *New World Trade & Colonies*) continue to work cleanly.
- Centralize all temporary UI icons in helper lookup tables so custom hand-inked sprites/icons can replace them cleanly later.

## 3. Verification Discipline

- Run `/home/antigravity/.local/bin/godot4 --headless --path /home/antigravity/modciv --import --quit` and `--script res://tests/run_tests.gd` after changes and verify **0 test failures and 0 bytes stderr**.
