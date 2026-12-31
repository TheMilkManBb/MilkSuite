# Animated Stream Dock buttons Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Animate the MilkSuite N4 buttons (idle motion and event animations) and add an XP-to-level button.

**Architecture:** The plugin (streamdock/.../plugin/index.js) gains a small animator: per button, a list of
frames played at FRAME_MS, started by an event or by an idle timer. Vector cards are drawn as SVG frames by
the plugin; icon buttons play PNG frames the app writes beside their picture (`<name>~1..5.png` glint,
`<name>~p.png` pressed).

**Tech Stack:** Node (plugin, node:test), C# .NET 4.8 (app, --docktest), Lua not touched.

**Spec:** docs/superpowers/specs/2026-12-31-dock-animations-design.md

## Global Constraints
- Our own drawings only; WoW icons are fetched at runtime by the app, never shipped.
- Idle motion about every 8 s per button, staggered; frames about 8 per second; nothing sent between animations.
- Timings overridable for tests: env MILKSUITE_DOCK_IDLE_MS, MILKSUITE_DOCK_FRAME_MS.
- Buttons stay in color; only "WoW not seen" and Hearthstone on cooldown stay dimmed. Mail always lit.
- Version stays 2.5.10 (not released yet); CHANGELOG entry under 2.5.10.

## Review Focus
- The app or WoW goes away mid-animation: the button must fall back to the "Open MilkSuite Log" / "WoW not seen" face, not stick on a frame.
- A button removed (willDisappear) mid-animation: its timers stop, no setImage for a gone context.
- Gold going down or the first reading after start: no "+" animation.
- Per-hour XP of zero or before two minutes: XP to level shows "earning...", never Infinity or NaN.
- Icon frames not written yet by the app: icon buttons skip the glint, no errors.

---

### Task 1: Plugin animator, vector cards and XP to level

**Files:** Modify streamdock/com.milksuite.streamdock.milksuite.sdPlugin/plugin/index.js, manifest.json and its
language files (new action `xptime`, icon static/xptime.svg); Test streamdock/test/plugin.test.js.

**Interfaces — Produces:** `frames(b, now) -> string[] | null` (the animation to play now, if any);
`anim(context, list)` plays a list; kinds: mail drawn as an envelope card.

- [ ] Write failing tests (in the main plugin test, started with MILKSUITE_DOCK_IDLE_MS=600, FRAME_MS=40):
  - "idle: a card moves now and then": an XP button gets ≥3 different images within 1.5 s with no data change, then settles back to its first image.
  - "mail: the envelope opens on new mail": mail false→true gives ≥4 different images within 1 s; the SVG holds the letter (id "letter"); with no mail the card is still in color (no grey label colour #b8a888 for the title).
  - "gold up: +amount floats up": copper +1200 shows "+12s" in a frame; copper down shows no "+".
  - "bags shake at 5 free or fewer"; "durability under 25% pulses red (#ff5a4a)".
  - "ding: Level up!": level 10→11 shows "Level up!".
  - "XP to level": appear `xptime` with xpLeft 18200, sessionXp 7000, sessionSecs 3600 → shows "18.2k" and "≈ 2h 36m"; sessionSecs 30 → "earning...".
  - "a removed button stops": willDisappear mid-animation, no setImage for it afterwards.
- [ ] Run `node --test test/plugin.test.js`; expect those to fail.
- [ ] Implement the animator and frames; add `xptime` to INFO, manifest, language files, static/xptime.svg.
- [ ] Run the plugin tests; all pass. Commit.

### Task 2: Icon buttons glint and flash on press (app frames)

**Files:** Modify app/src/DockIcons.cs (Draw gets a glint position and a pressed look; WriteAll writes
`~1..~5` and `~p`; mail Face always Lit); app/src/DockTests.cs; plugin index.js plays `picture(kind + '~' + i)`.

- [ ] Failing checks: WriteAll writes hearth.png, hearth~1.png..hearth~5.png and hearth~p.png, all different; mail is Lit with no mail. Plugin test: with those files present, an idle hearth button plays them; a keyUp shows the ~p frame then the base.
- [ ] Implement; run --docktest and plugin tests; commit.

### Task 3: Docs, changelog, zip
- [ ] CHANGELOG 2.5.10 lines, GUIDE Stream Dock paragraph, app page list (XP to level).
- [ ] `bash dev/run-tests.sh` all pass; build plugins and zip; install check; send zip.
