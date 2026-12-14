# ANON PANEL

Config-driven Roblox control panel for Solara. One script, one config file, one hotkey.

**Page:** https://corbinplayz.github.io/anon-panel/

## Install

Open the page above and press copy, or paste this into the Solara console while a game is running:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/install.lua"))()
```

The installer downloads `panel.lua`, `panel_config.lua` and `car_tp.lua` into the executor workspace, then loads the panel. Run the same line again any time to pull the latest build.

### Autoexec

Drop the line in your Solara `autoexec` folder and the panel comes up with every join.

## Hotkeys

| Key | Action |
| --- | --- |
| `F6` | open / close the panel |
| `F5` | toggle fly, works with the panel closed and the mouse locked |
| `Insert` | hand the mouse back to Windows, only in games that set `cursor = true` |

Both keys are configurable. `keys = { "F6" }` and `fly_key = "F5"` at the top of `panel_config.lua`.

## What it does

**Universal tab** (`GENERIC`): fly, speed, jump, noclip, god, health hold, AFK, player ESP, fullbright, player roster with teleport, script dump, stop all, reload, unload.

**Player ESP**: real avatar skeleton, name tag, head ring. Team colors read the player's `Team` attribute — allies blue, enemies red, tagged `ALLY` / `ENEMY` with health percent and distance. Performance mode drops the bone rig and draws only the head marker plus tags; REALISTIC HOOD starts in it.

**Game sections**: a `games["place_id"]` block in `panel_config.lua` adds rows for that place only. Unlisted games get the universal tab titled with the real game name.

## Config

`panel_config.lua` in the executor workspace. Edit it, then click **SYSTEM > Reload config** — no reinject.

```lua
return {
	keys = { "F6" },
	fly_key = "F5",
	default = GENERIC,             -- fallback for unlisted places
	games = {
		["134689611039242"] = {
			title = "SHOOT POOP",
			cursor = true,             -- this game only: Insert frees the mouse
			rows = {
				{ group = "MOVEMENT", items = { "fly", "speed", "noclip", "god" } },
				{ group = "ESP", items = { "esp_mobs", "esp_players", "esp_clear" } },
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},
	},
}
```

A section accepts `title`, `keys`, `theme`, `ui`, `cursor`, `esp_perf` and `rows`. Rows are buttons, toggles, sliders, pickers, expandable groups, or live lists (`source = "players"` / `"zones"`).

## Files

| File | Role |
| --- | --- |
| `install.lua` | downloader and loader |
| `panel.lua` | the panel itself |
| `panel_config.lua` | layout, keybinds, per-game sections |
| `car_tp.lua` | whole-vehicle teleport module used by the SHELDON section |

## Notes

- Panel visibility is written to `anon_panel_state.txt` in the workspace, so it comes back the way you left it across joins.
- `Insert` does nothing unless that game's section sets `cursor = true`. Most games never need it.
- Reloading without a rejoin: run `clean4.lua` first, or click **SYSTEM > unload** then re-run the installer.
