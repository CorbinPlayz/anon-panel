-- install.lua -- fetch ANON PANEL into the executor workspace, then load it.
-- usage: loadstring(game:HttpGet("https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/install.lua"))()

local BASE = "https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/"
local FILES = { "panel_config.lua", "car_tp.lua", "panel.lua" }
-- a real build must contain this. if it is missing, the CDN served something
-- older than the push and the download is thrown away.
local MARKER = "anon_panel_debug"

local function notify(text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "ANON PANEL",
			Text = tostring(text),
			Duration = 4,
		})
	end)
	print("[anon] " .. tostring(text))
end

local function fetch(name, stamp)
	-- cache buster first: raw.githubusercontent can hand back a panel from
	-- before the last push for a few minutes, and a stale panel is worse than
	-- a slow start
	local tries = { BASE .. name .. "?v=" .. stamp, BASE .. name .. "?v=" .. stamp .. "b", BASE .. name }
	for _, url in ipairs(tries) do
		local ok, data = pcall(function()
			return game:HttpGet(url)
		end)
		if ok and type(data) == "string" and #data > 40 then
			return data
		end
	end
	return nil
end

local function cached(name)
	if type(readfile) ~= "function" then
		return nil
	end
	local ok, data = pcall(readfile, name)
	if ok and type(data) == "string" and #data > 40 then
		return data
	end
	return nil
end

if type(writefile) ~= "function" then
	notify("executor has no writefile -- cannot install")
	return
end

local panel_src
local failed = {}
local stamp = tostring(math.floor(os.clock() * 100000))

-- two passes: a bad first download gets one clean retry with a new stamp
for attempt = 1, 2 do
	panel_src = nil
	failed = {}
	for _, name in ipairs(FILES) do
		local data = fetch(name, stamp .. attempt)
		if data then
			local ok = pcall(writefile, name, data)
			if not ok then
				failed[#failed + 1] = name
			end
			if name == "panel.lua" then
				panel_src = data
			end
		elseif name == "panel.lua" then
			panel_src = cached(name)
		end
	end
	if panel_src and panel_src:find(MARKER, 1, true) then
		break
	end
	if attempt == 1 then
		notify("link served an old build, retrying fresh")
		task.wait(0.5)
	end
end

if #failed > 0 then
	notify("could not write " .. table.concat(failed, ", "))
end

if not panel_src then
	notify("download failed -- check the connection and rerun")
	return
end

if not panel_src:find(MARKER, 1, true) then
	notify("downloaded file is not the panel -- aborting")
	return
end

local chunk = loadstring(panel_src)
if type(chunk) ~= "function" then
	notify("panel.lua did not compile")
	return
end

chunk()

if getgenv and type(getgenv().anon_panel_debug) == "function" then
	local ok, d = pcall(getgenv().anon_panel_debug)
	if ok and d then
		notify("panel " .. tostring(d.ver) .. " loaded")
	end
end
