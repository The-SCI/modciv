---
description: Mandatory Modciv project rules, including keeping the in-game Tutorial & Icon Codex synchronized with every UI, mechanic, or balance change.
---

# Modciv Project Rules

## 1. Mandatory Tutorial & Icon Codex Synchronization (ALWAYS ENFORCED)

Whenever **any** gameplay mechanic, UI element, icon, stat, setting, zoom tier, tech/policy rule, diplomacy rule, victory condition, or main menu option is added, renamed, rebalanced, or removed in Modciv:

1. **You MUST update [`src/ui/tutorial_codex.gd`](src/ui/tutorial_codex.gd)** in the same change set so that every section of the in-game **Tutorial & Icon Guide** (accessible from both the Main Menu and in-game `☰ System Menu`) accurately reflects:
   - Every Top Bar icon, Zoom button icon, Context Drawer action icon, and temporary emoji/symbol icon.
   - Every Unit stat, City stat, Yield icon, Combat modifier, Siege rule, and Balance rule.
   - Every Zoom Tier (including `🏙 City Grandeur` sub-hex interaction), Tech Tree / Research Path mechanic, Policy rule, Diplomacy rule, Victory condition, and Rival Threat alert.
   - Every Settings option (including UI Scale, Sound Effects, 2-Tap Move Confirm, and Strict Ironman Undo) and Main Menu match setup option.
2. **You MUST keep the automated Tutorial Coverage Guard test in [`tests/run_tests.gd`](tests/run_tests.gd) up to date and passing** so stale or missing tutorial entries fail headless CI immediately.
3. **Never ship a feature, icon change, or balance change without updating [`src/ui/tutorial_codex.gd`](src/ui/tutorial_codex.gd).**

## 2. Data-Driven Modding Invariant

- Never hardcode faction names, yield names, unit types, building lists, or tech IDs into UI or simulation logic without reading dynamically from `Ruleset` with safe fallbacks so Total Conversion mods (such as *Star Frontiers* and *New World Trade & Colonies*) continue to work cleanly.
- Centralize all temporary UI icons in helper lookup tables so custom hand-inked sprites/icons can replace them cleanly later.

## 3. Verification Discipline

- Run `/home/antigravity/.local/bin/godot4 --headless --path /home/antigravity/modciv --import --quit` and `--script res://tests/run_tests.gd` after changes and verify **0 test failures and 0 bytes stderr**.
