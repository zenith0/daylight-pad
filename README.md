# DaylightPad (DaylightUI plugin)

> **Alpha (v0.1.0-alpha).** Personal project, expect rough edges. Tested with a PlayStation DualSense on macOS.

Controller additions for **DaylightUI** in **WoW Forever** (interface 16001): a compact controller bar in Daylight's look, extra combos on shoulders / sticks / Create / Options, a controller-driven bind window, and a smarter Square button.

## Requirements

- WoW Forever with the game's controller mode on (gamepad enabled).
- DaylightUI installed and enabled.
- Turn off other controller addons that rebind the pad (e.g. Controller Forever).

## Install

1. Download the [latest release](https://github.com/zenith0/daylight-pad/releases) (Source code zip) or clone:
   ```
   git clone https://github.com/zenith0/daylight-pad.git
   ```
2. Put the folder into `World of Warcraft/_forever_/Interface/AddOns/` and name it **`DaylightPad`** (the folder name must match `DaylightPad.toc`).
3. Restart the game (a new addon folder or new image files are only seen after a full restart, not `/reload`) and enable "DaylightPad (DaylightUI Plugin)" in the AddOns list.

## Use

### Controller bar
- One row in Daylight action-bar style: `L1 L3 | D-pad | face buttons | R3 R1`, with cooldowns, range and procs.
- Shows the layer you hold: nothing, L2, R2, L2+R2 — and the game's L1 / R1 target bar while you hold L1 / R1. The game's own controller bars are hidden.
- **Move:** `/dui unlock`, drag "Controller bar", lock again.
- **Size:** Daylight options → Compact controller bar → Size, or `/dpad size 130`.

### Bind window
- Open with **L2+R2+Triangle** (placed there automatically if that slot is free), `/dpad binds`, or a key in Key Bindings → AddOns.
- Tabs: Spells, Items, Mounts, Windows. Controls are shown at the bottom: Cross = place, L1/R1 = tabs, D-pad left/right = page, Circle = close.
- **Place:** pick an entry with Cross, then within 10 s hold any mix of L1 / R1 / L2 / R2 and press the button you want. The map shows what every button does for the mix you hold.
- What can go where:
  - D-pad / face buttons: alone, with L2, R2 or L2+R2 (the game's bar slots).
  - L1, R1, L3, R3, Create, Options, touchpad press: with any mix of L1 / R1 / L2 / R2.
  - Game commands (Autorun, Game menu) only on a button pressed alone.
  - L1 / R1 + D-pad / face stay the game's targeting.

### L1 / R1
- Out of combat: the game's own hold-to-target (target bar with pet, self, target of target, party).
- In combat: tap L1 = target next friend, tap R1 = target next enemy, so combos like R2+L1 work in a fight.
- Used as a hold button for another combo, L1 / R1 alone fire on release.

### Square
- Enemy targeted: wand Shoot (wand equipped), Auto Shot (hunter with a ranged weapon) or melee attack.
- No enemy, out of combat: the game's Interact (NPCs, herbs, fishing bobber).
- L2 / R2 / L2+R2 + Square: that layer's bar button.
- One-button fishing: with Glowey's Fishing (DaylightFishing), set its fishing key to Square; Fishing Mode then gets Square for cast and hook.

### Triangle
- Friendly player targeted, out of combat: opens that player's menu (Inspect, Trade, Invite…) (replaces Triangle's own action there).

### More
- **Options pressed 3 times quickly** (out of combat): reload UI.
- **Party picker:** key in Key Bindings → AddOns, or `/dpad party`: the D-pad then cycles party members (up/left previous, down/right next).

## Commands

| Command | What it does |
|---|---|
| `/dpad binds` | open the bind window |
| `/dpad listkey` | put the bind window on L2+R2+Triangle |
| `/dpad size <n>` | controller bar size in percent |
| `/dpad compact` | compact bar on/off |
| `/dpad square` | Square attack on/off (toggles) |
| `/dpad party` | D-pad party picker on/off |
| `/dpad combo [last\|clear]` | list combos / clear them |
| `/dpad keys` | which action each controller key fires now |
| `/dpad fixbinds` | put D-pad, face buttons and L2/R2 back to the game's defaults |
| `/dpad blocked` | what the game blocked |
| `/dpad perf` | measure 5 s of DaylightPad work |

## Known issues

- Pressing R2+R1 can briefly flash the wrong cells on the bar (cosmetic).
- New image files need a full game restart.

## License

MIT, see [LICENSE](LICENSE).
