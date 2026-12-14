-- panel_config.lua -- editable panel layout, one section per place id.
-- edit this file, then click SYSTEM > Reload config (no reinject needed).
-- lives at: Downloads\Agents\workspace\panel_config.lua
--
-- schema
--   keys           top-level or per-section keybind, e.g. keys = { "F6" }
--   fly_key        hotkey that toggles fly anywhere, panel closed, mouse locked
--   esp_perf       per-section: true starts player ESP in head-only mode (no
--                  bone rig, just the head ring + name). toggle row flips it.
--   whitelist      top-level list of names or numeric user ids the aimbot
--                  never targets. seeds anon_whitelist.txt once; after that
--                  the file wins, so in-game adds/removes stick.
--   cursor         per-game, inside a games[...] section: true = Insert hands
--                  the mouse back in that game. off unless a game asks for it.
--   theme          accent / accent2 / bg / card / text / dim, hex strings
--   ui             width height scale x y  (window geometry)
--   section.title  string, shown in the header
--   section.rows   ordered list, each entry is one of:
--     "action_id"                          plain button
--     { group = "NAME", items = { ... } }   expandable group
--     { group = "Player", source = "players" }  live roster of the server
--     { group = "Zone", source = "zones" }      live list of workspace map pieces
--     { group = "Target", source = "players_targets" }  per-player go/yank/jail/nuke
--     { action = "id", label = "text" }     rename an action
--     { toggle = "id", label = "text" }     rename a toggle
--     { slider = "id", min = 0, max = 100 } slider row
--     { choice = "id", options = { ... } }  click-to-cycle picker
--     { label = "text", hint = "note" }     small dim caption
--
-- widget kinds come from the action registry: kind = toggle / slider / choice / action
--
-- GENERIC is universal by design: movement, vision, players, system.
-- nothing game-specific belongs in GENERIC. put those in that place's section.

local GENERIC = {
	title = "GENERIC",
	rows = {
		{
			group = "MOVEMENT",
			items = {
				"fly", "fly_speed", "speed_val", "speed",
				"jump_val", "noclip", "invis", "god", "health_hold", "afk",
				"fling", "fling_burst",
			},
		},
		{ group = "VISION", items = { "esp_players", "esp_entities", "fullbright", "esp_clear" } },
		{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
		{
			group = "PLAYERS",
			items = {
				{ group = "Player", source = "players" },
				"tp_nearest_player",
			},
		},
		{ group = "SYSTEM", items = { "dump_scripts", "stop_all", "reload", "unload" } },
	},
}

return {
	-- global keybind default; a game section can override with its own `keys`
	keys = { "F6" },

	-- fly hotkey. fires even while the panel is hidden and the game holds the
	-- cursor. omit or set "" to disable.
	fly_key = "F5",

	-- combat whitelist: names you never want the aimbot to lock onto, e.g.
	-- whitelist = { "Friend1", "Friend2" }. numeric user ids work too.
	-- only used to seed anon_whitelist.txt on first boot; edit the panel or the
	-- PLAYERS menu afterwards and the file keeps your changes.
	whitelist = {},

	-- panel look. hex strings, no #. every one of these is optional.
	theme = {
		accent = "68EEB0",   -- switches, sliders, carets
		accent2 = "729EFF",  -- gradient partner in the header bar
		bg = "0C0E14",
		card = "1C202B",
		text = "F2F6FD",
		dim = "98A1B6",
		line = "303748",
	},

	-- window geometry. scale = 1 keeps it at these exact pixels.
	ui = { width = 432, height = 664, scale = 1, x = "right", y = 24 },

	-- anything unlisted gets the universal tab, titled with the real game name
	default = GENERIC,

	games = {

		-- Don't Let Sheldon Be Late
		-- Don't Let Sheldon Be Late -- road/car map (cars, bikes, money pickups)
		["94479384469367"] = {
			title = "SHELDON",
			rows = {
				{
					group = "MOVEMENT",
					items = {
						"fly", "fly_speed", "speed_val", "speed",
						"jump_val", "noclip", "god", "health_hold", "afk", "fling", "fling_burst",
					},
				},
				{
					group = "VEHICLE",
					items = {
						"car_to_player", "car_waypoint", "car_marker",
						"car_save", "car_recall", "car_flip", "car_stop", "car_info",
					},
				},
				{ group = "TELEPORT", items = { "tp_school", "tp_nearest_player" } },
				{ group = "VISION", items = { "esp_players", "fullbright", "esp_clear" } },
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "dump_scripts", "stop_all", "reload", "unload" } },
			},
		},

		-- SHELDON -- the old block for this key was mislabelled; keep it here until
		-- the real "Don't Let Sheldon Be Late" place id is confirmed, then re-key.
		-- ["<sheldon_place_id>"] = { title = "SHELDON", rows = { ... } },

		-- REALISTIC HOOD TESTING
		["12673840215"] = {
			title = "REALISTIC HOOD",
			-- aimbot game: start the ESP in perf mode (head marker only) so the
			-- rig never eats frames while aiming. toggle row switches it back.
			esp_perf = true,
			rows = {
				{ group = "COMBAT", items = { "aim", "aim_fire", "aim_fov", "aim_speed", "aim_los", "aim_hold", "aim_part" } },
				{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
				{ group = "ESP", items = { "esp_players", "esp_perf", "esp_clear" } },
				{ group = "MOVE", items = { "speed_val", "fly", "speed", "noclip", "god", "afk", "fling", "fling_burst" } },
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players_targets" },
					},
				},
				{
					group = "TELEPORT",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- Prison Life (old, mostly client-side wins)
		["155615604"] = {
			title = "PRISON LIFE",
			rows = {
				{ group = "ESP", items = { "esp_players", "esp_items", "esp_clear" } },
				{ group = "MOVE", items = { "speed_val", "fly", "speed", "jump_val", "noclip", "god", "afk", "fling", "fling_burst" } },
				{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- Murder Mystery 2: role tags come from the round tools (knife / gun)
		["142823291"] = {
			title = "MURDER MYSTERY 2",
			rows = {
				{ group = "ESP", items = { "esp_players", "esp_roles", "esp_clear" } },
				{ group = "MOVE", items = { "speed_val", "fly", "speed", "noclip", "god", "afk", "fling", "fling_burst" } },
				{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- The Rake (horror): the monster is a plain workspace model with a
		-- Humanoid, so entity ESP sees it the same way it sees a player.
		["2413927524"] = {
			title = "THE RAKE",
			rows = {
				{ group = "ESP", items = { "esp_entities", "esp_players", "esp_items", "esp_clear" } },
				{ group = "MOVE", items = { "speed_val", "fly", "speed", "jump_val", "noclip", "god", "afk", "fling", "fling_burst" } },
				{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- Brookhaven RP: roleplay sandbox. money, houses and admin commands are
		-- server-owned, so the wins here are movement, sight and teleporting.
		["4924922222"] = {
			title = "BROOKHAVEN",
			rows = {
				{ group = "ESP", items = { "esp_players", "esp_entities", "esp_items", "esp_clear" } },
				{ group = "MOVE", items = { "speed_val", "fly", "speed", "jump_val", "noclip", "invis", "god", "afk", "fling", "fling_burst" } },
				{
					group = "TELEPORT",
					items = {
						"tp_nearest_player",
						{ group = "Place", source = "zones" },
						{ group = "Player", source = "players" },
					},
				},
				{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- Da Hood: movement is server validated, so no speed and no fly. the
		-- wins here are hitbox expansion, teleport, and aim, in that order.
		["2788229376"] = {
			title = "DA HOOD",
			rows = {
				{ group = "AIM", items = { "aim", "aim_part", "aim_fov", "aim_speed", "aim_los", "aim_hold", "aim_fire", "dh_autoshoot" } },
				{ group = "HITBOX", items = { "dh_hitbox", "dh_hit_size" } },
				{ group = "MOVE", items = { "fly", "fly_speed", "dh_speed", "dh_speed_val", "jump_val", "noclip", "invis", "fling", "fling_burst" } },
				{ group = "ESP", items = { "esp_players", "esp_entities", "esp_clear", "esp_perf" } },
				{
					group = "TELEPORT",
					items = {
						"tp_nearest_player",
						{ group = "Player", source = "players" },
					},
				},
				{ group = "SURVIVE", items = { "dh_iframe", "dh_anti", "god", "health_hold", "noclip", "invis", "afk" } },
				{ group = "WHITELIST", items = { { group = "Users in game", source = "players_whitelist" }, "wl_allies", "wl_clear" } },
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- Ugc / West Corner (social hangout): generic + this place's attributes
		["82814036384122"] = {
			title = "UGC",
			rows = {
				{
					group = "MOVEMENT",
					items = {
						"fly", "fly_speed", "flight_access", "speed_val", "speed",
						"jump_val", "noclip", "god", "health_hold", "afk", "fling", "fling_burst",
					},
				},
				{ group = "VISION", items = { "esp_players", "fullbright", "no_shadows", "drunk", "esp_clear" } },
				{
					group = "AUDIO",
					items = {
						"mute_music", "mute_weather", "mute_emotes",
						"mute_tools", "mute_pets", "mute_instruments",
					},
				},
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "dump_scripts", "stop_all", "reload", "unload" } },
			},
		},

		-- Snipe For Animals
		["134649509355224"] = {
			title = "SNIPE FOR ANIMALS",
			rows = {
				{ group = "MOVE", items = { "fly", "speed", "noclip", "god", "afk", "fling", "fling_burst" } },
				{ group = "ESP", items = { "esp_animals", "esp_players", "esp_clear" } },
				{
					group = "TELEPORT",
					items = {
						{ group = "Player", source = "players" },
						{ group = "Zone", source = "zones" },
						"tp_nearest_player",
					},
				},
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},

		-- Shoot Poop for Monsters: generic + mobs, bags, gym, squat/fart
		["134689611039242"] = {
			title = "SHOOT POOP",
			rows = {
				{
					group = "MOVEMENT",
					items = {
						"fly", "fly_speed", "speed_val", "speed",
						"jump_val", "noclip", "god", "health_hold", "afk", "fling", "fling_burst",
					},
				},
				{ group = "VISION", items = { "esp_players", "esp_mobs", "esp_bags", "fullbright", "esp_clear" } },
				{ group = "FARM", items = { "squat", "fart" } },
				{
					group = "PLAYERS",
					items = {
						{ group = "Player", source = "players" },
						"tp_nearest_player",
						"tp_gym",
					},
				},
				{ group = "SYSTEM", items = { "dump_scripts", "stop_all", "reload", "unload" } },
			},
		},
	},
}