-- install.lua -- fetch ANON PANEL into the executor workspace, then load it.
-- usage: loadstring(game:HttpGet("https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/install.lua"))()
--
-- two sources on purpose. raw.githubusercontent caches every file at the edge
-- for 300 seconds after a push, so a friend rerunning the link can still get
-- the previous build. the contents API is served straight from git with no
-- CDN, so it is current within seconds. API first, raw as the fallback for
-- rate limits and offline edges.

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
		if not pcall(writefile, name, data) then
			failed[#failed + 1] = name
		end
		if name == "panel.lua" then
			panel_src = data
			source = via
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
	notify("download failed -- check the connection and rerun")
	return
end

if not panel_src:find(MARKER, 1, true) then
	notify("downloaded file is not the panel -- aborting")
	return
end

-- a running panel refuses to be replaced twice over: retire it first so the
-- new chunk actually builds. works on old builds too, they all expose this.
if getgenv and type(getgenv().anon_panel_do) == "function" then
	pcall(getgenv().anon_panel_do, "unload")
	task.wait(0.2)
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
		notify("panel " .. tostring(d.ver) .. " loaded (" .. tostring(source) .. ")")
	end
end
