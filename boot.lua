-- boot.lua -- the only line he needs.
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/boot.lua"))()
--
-- why this exists: the old one-liner pointed straight at install.lua, which is
-- served by raw.githubusercontent and caches at the edge for 300 seconds. this
-- file is tiny and almost never changes, so the 5 minute cache costs nothing.
-- everything that actually changes -- the installer, the panel, the config --
-- is pulled through the github contents api below, which has no cdn and is
-- current within seconds.
--
-- it also refuses to fail quietly. every exit path says something on screen, so
-- "nothing happened" cannot be mistaken for "it worked".

local REPO = "CorbinPlayz/anon-panel"
local BRANCH = "main"
local API = "https://api.github.com/repos/" .. REPO .. "/contents/install.lua?ref=" .. BRANCH
local RAW = "https://raw.githubusercontent.com/" .. REPO .. "/" .. BRANCH .. "/install.lua"

local function notify(text, urgent)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = urgent and "ANON PANEL -- problem" or "ANON PANEL",
			Text = tostring(text),
			Duration = urgent and 12 or 5,
		})
	end)
	print("[anon] " .. tostring(text))
end

-- what this executor can actually do. checked before downloading, so the
-- message names the missing feature instead of blaming the network.
local missing = {}
if type(game.HttpGet) ~= "function" then
	missing[#missing + 1] = "HttpGet"
end
if type(writefile) ~= "function" then
	missing[#missing + 1] = "writefile"
end
if type(loadstring) ~= "function" then
	missing[#missing + 1] = "loadstring"
end
if #missing > 0 then
	notify("this executor is missing " .. table.concat(missing, ", ") .. " -- the panel cannot install here", true)
	return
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

local function from_api()
	local ok, body = pcall(function()
		return game:HttpGet(API)
	end)
	if not ok or type(body) ~= "string" then
		return nil
	end
	local content = body:match('"content"%s*:%s*"([^"]*)"')
	if not content then
		return nil
	end
	content = content:gsub("\\n", "")
	local data = b64decode(content)
	if #data > 40 then
		return data
	end
	return nil
end

local function from_raw()
	local ok, data = pcall(function()
		return game:HttpGet(RAW)
	end)
	if ok and type(data) == "string" and #data > 40 then
		return data
	end
	return nil
end

notify("starting...")

-- the game may still be streaming in when the executor attaches. give it a
-- moment rather than downloading against a half-loaded client.
local waited = 0
while not game:IsLoaded() and waited < 20 do
	task.wait(0.5)
	waited += 0.5
end

local src = from_api()
local via = "api"
if not src then
	src = from_raw()
	via = "raw"
end

if not src then
	notify("could not download the installer -- check the internet and run the line again", true)
	return
end

if not src:find("install.lua", 1, true) and not src:find("ANON PANEL", 1, true) then
	notify("downloaded something that is not the installer -- run the line again", true)
	return
end

local chunk = loadstring(src)
if type(chunk) ~= "function" then
	notify("the installer would not compile -- run the line again", true)
	return
end

-- the installer handles its own errors and never kills a working panel, so a
-- plain call is safe. if it throws anyway, say so.
local ok, err = pcall(chunk)
if not ok then
	notify("installer stopped: " .. tostring(err), true)
	return
end

if getgenv and type(getgenv().anon_panel_debug) == "function" then
	local got, d = pcall(getgenv().anon_panel_debug)
	if got and d then
		-- make it appear by itself. F6 is a keybind, and a keybind fails
		-- silently when it collides or when the executor eats the key.
		local function on_screen()
			local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
			local p = pg and pg:FindFirstChild("AnonPanel")
			if not p or not p.Enabled then
				return false
			end
			for _, child in ipairs(p:GetChildren()) do
				if child:IsA("Frame") and child.Visible then
					return true
				end
			end
			return false
		end
		local function reveal()
			if type(getgenv().anon_panel_set_visible) == "function" then
				pcall(getgenv().anon_panel_set_visible, true)
			end
		end
		reveal()
		task.wait(0.3)
		if not on_screen() and type(getgenv().anon_panel_minimize) == "function" then
			pcall(getgenv().anon_panel_minimize)
			task.wait(0.2)
			reveal()
		end
		if on_screen() then
			notify("ready -- " .. tostring(d.ver) .. " -- panel is on screen")
		elseif getgenv().anon_panel_loaded == true then
			notify("loaded " .. tostring(d.ver) .. " but the window is hidden -- press F6", true)
		else
			notify("panel did not finish building -- run the line once more", true)
		end
	else
		notify("installer finished but the panel did not report in -- rerun the line", true)
	end
else
	notify("installer finished but no panel is running -- rerun the line", true)
end
