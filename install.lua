-- install.lua -- fetch ANON PANEL into the executor workspace, then load it.
-- usage: loadstring(game:HttpGet("https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/install.lua"))()

local BASE = "https://raw.githubusercontent.com/CorbinPlayz/anon-panel/main/"
local FILES = { "panel_config.lua", "car_tp.lua", "panel.lua" }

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

local function fetch(name)
	local url = BASE .. name
	local tries = { url, url .. "?t=" .. tostring(os.time()) }
	for _, target in ipairs(tries) do
		local ok, data = pcall(function()
			return game:HttpGet(target)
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
for _, name in ipairs(FILES) do
	local data = fetch(name)
	if data then
		local ok = pcall(writefile, name, data)
		if not ok then
			failed[#failed + 1] = name
		end
		if name == "panel.lua" then
			panel_src = data
		end
	else
		if name == "panel.lua" then
			panel_src = cached(name)
		end
	end
end

if #failed > 0 then
	notify("could not write " .. table.concat(failed, ", "))
end

if not panel_src then
	notify("download failed -- check the connection and rerun")
	return
end

local chunk = loadstring(panel_src)
if type(chunk) ~= "function" then
	notify("panel.lua did not compile")
	return
end
chunk()
