-- install.lua -- fetch ANON PANEL into the executor workspace, then load it.
-- usage: loadstring(game:HttpGet("https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/install.lua"))()
--
-- two sources on purpose. raw.githubusercontent caches every file at the edge
-- for 300 seconds after a push, so a friend rerunning the link can still get
-- the previous build. the contents API is served straight from git with no
-- CDN, so it is current within seconds. API first, raw as the fallback for
-- rate limits and offline edges.
--
-- ordering rule, learned the hard way: the live panel is the last thing to go.
-- nothing is unloaded until the replacement has already compiled, and the
-- previous build is kept on disk so a bad update can be rolled back instead of
-- leaving the player with no panel at all.

local REPO = "CorbinPlayz/anon-panel"
local BRANCH = "main"
local BASE = "https://raw.githubusercontent.com/" .. REPO .. "/" .. BRANCH .. "/"
local API = "https://api.github.com/repos/" .. REPO .. "/contents/"
local FILES = { "panel_config.lua", "car_tp.lua", "panel.lua" }
-- a real build must contain this. if it is missing the download is thrown away.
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

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function b64decode(s)
	local out, acc, bits = {}, 0, 0
	for i = 1, #s do
		local v = B64:find(s:sub(i, i), 1, true)
		if v then
			acc = acc * 64 + (v - 1)
			bits += 6
			if bits >= 8 then
				bits -= 8
				local div = 2 ^ bits
				out[#out + 1] = string.char(math.floor(acc / div) % 256)
				acc = acc % div
			end
		end
	end
	return table.concat(out)
end

local function from_api(name)
	local ok, body = pcall(function()
		return game:HttpGet(API .. name .. "?ref=" .. BRANCH)
	end)
	if not ok or type(body) ~= "string" then
		return nil
	end
	local content = body:match('"content"%s*:%s*"([^"]*)"')
	if not content then
		return nil
	end
	-- github wraps the base64 in newlines, escaped in json
	content = content:gsub("\\n", "")
	local data = b64decode(content)
	if #data > 40 then
		return data
	end
	return nil
end

local function from_raw(name)
	local stamp = tostring(math.floor(os.clock() * 100000))
	local tries = { BASE .. name, BASE .. name .. "?v=" .. stamp }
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

-- keep the build that is working right now, before anything overwrites it
local prev_panel
do
	local data = cached("panel.lua")
	if data and data:find(MARKER, 1, true) then
		prev_panel = data
	end
end

local panel_src
local source
local failed = {}

for _, name in ipairs(FILES) do
	local data = from_api(name)
	local via = "api"
	if not data then
		data = from_raw(name)
		via = "raw"
	end
	if data then
		if name == "panel.lua" then
			-- held in memory only. it does not touch the disk until it has
			-- proven it compiles, so a broken download cannot overwrite the
			-- build that is currently working.
			panel_src = data
			source = via
		elseif not pcall(writefile, name, data) then
			failed[#failed + 1] = name
		end
	elseif name == "panel.lua" and not panel_src then
		panel_src = cached(name)
		source = "cached"
	end
end

if #failed > 0 then
	notify("could not write " .. table.concat(failed, ", "))
end

if not panel_src then
	notify("download failed -- your current panel is untouched")
	return
end

if not panel_src:find(MARKER, 1, true) then
	notify("downloaded file is not the panel -- your current panel is untouched")
	return
end

-- compile before touching anything live. a build that will not parse is a
-- reason to do nothing, not a reason to leave the player with an empty screen.
local chunk, compile_err = loadstring(panel_src)
local rolled_back = false

if type(chunk) ~= "function" then
	if prev_panel then
		chunk = loadstring(prev_panel)
		rolled_back = true
		notify("new build would not compile -- keeping the one you have")
	else
		notify("panel.lua did not compile and nothing older is cached -- left alone")
		return
	end
end

if type(chunk) ~= "function" then
	notify("no usable build -- your current panel is untouched")
	return
end

-- retire the old instance, then wait until it has actually let go. building a
-- new panel into a half-retired one is what produced "it loaded but nothing
-- appeared": the dying generation's cleanup destroyed the new gui on its way
-- out. waiting for the gui to be gone and the loaded flag to drop costs a few
-- frames and removes the race entirely.
if getgenv and type(getgenv().anon_panel_do) == "function" then
	pcall(getgenv().anon_panel_do, "unload")
	local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
	local deadline = os.clock() + 3
	while os.clock() < deadline do
		task.wait(0.05)
		local gui_gone = not (pg and pg:FindFirstChild("AnonPanel"))
		if getgenv().anon_panel_loaded ~= true and gui_gone then
			break
		end
	end
end

local ok, run_err = pcall(chunk)

-- a run that returns without setting the loaded flag is a panel that built
-- nothing. clean the slate and build once more rather than leaving a dead gui.
if ok and getgenv and getgenv().anon_panel_loaded ~= true then
	if type(getgenv().anon_panel_do) == "function" then
		pcall(getgenv().anon_panel_do, "unload")
	end
	task.wait(0.4)
	ok = pcall(chunk)
end

-- compiled but blew up while building: put the previous build back rather than
-- leaving a half-built gui or none at all.
if not ok and not rolled_back and prev_panel then
	rolled_back = true
	pcall(writefile, "panel.lua", prev_panel)
	local again = loadstring(prev_panel)
	if type(again) == "function" then
		local ok2 = pcall(again)
		if ok2 then
			notify("new build failed to start -- rolled back to the previous one")
		else
			notify("new build failed and the rollback failed too -- rerun the link")
		end
	else
		notify("new build failed and the rollback would not compile -- rerun the link")
	end
elseif not ok and rolled_back then
	notify("that build failed to start -- rerun in a moment")
end

if getgenv and type(getgenv().anon_panel_debug) == "function" then
	local got, d = pcall(getgenv().anon_panel_debug)
	if got and d then
		local tag = source
		if rolled_back then
			tag = "rolled back"
		end
		notify("panel " .. tostring(d.ver) .. " loaded (" .. tostring(tag) .. ")")
	end
end
