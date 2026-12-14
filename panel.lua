-- panel.lua -- config-driven control panel. F6 toggles (F5 kept, override with keys = {"F6"}).
-- layout comes from panel_config.lua (Downloads\Agents\workspace\), edit that,
-- then SYSTEM > Reload config. falls back to a built-in layout if the file is missing.
-- engines: fly, speed, noclip, godmode, esp, teleports, shoot-poop farm, probes.

local Players = game:GetService("Players")

-- the loaded flag lives in the executor env, which outlives the game session.
-- after a kick or rejoin the old ScreenGui and its loops are gone with the old
-- VM, so a leftover flag must not block a clean load. skip only when the
-- previous panel is genuinely still up.
local prev_panel = false
if getgenv and getgenv().anon_panel_loaded then
	pcall(function()
		local pl = Players.LocalPlayer
		local pg = pl and pl:FindFirstChild("PlayerGui")
		local old = pg and pg:FindFirstChild("AnonPanel")
		if old then
			-- a rerun is an upgrade, not a conflict. drop the stale gui so the
			-- new instance can build, then let the generation bump below retire
			-- every loop the old one left running.
			prev_panel = true
			old:Destroy()
		end
	end)
end
if getgenv then
	getgenv().anon_panel_loaded = true
end
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

-- older builds registered a cursor step under this name; it outlives the
-- script that made it, so clear it before anything else binds
pcall(function()
	RunService:UnbindFromRenderStep("anon_panel_cursor")
end)

local lp = Players.LocalPlayer
local POOP = game.PlaceId == 134689611039242
local SHELDON = game.PlaceId == 94479384469367

local BUILD = "b37"

-- keybind: overridable per game with `keys = { "F6" }` in the config section.
-- first entry is what the title shows; every valid entry toggles.
local KEYBIND_DEFAULT = { "F6", "F5" }
local KEY_LABEL = "F6"
local KEY_SET = { [Enum.KeyCode.F6] = true, [Enum.KeyCode.F5] = true }

local CONFIG_ROOTS = {
	"",
}

local GAME_FILES = {
	["94479384469367"] = "panel_config_sheldon.lua",
	["134689611039242"] = "panel_config_shootpoop.lua",
	["134649509355224"] = "panel_config_snipe.lua",
	["12673840215"] = "panel_config_hood.lua",
	["82814036384122"] = "panel_config_ugc.lua",
}

local function join_path(root, name)
	if root == "" then
		return name
	end
	return root .. "\\" .. name
end

local R
if POOP then
	local ok, r = pcall(function()
		return RS:WaitForChild("Remotes", 10)
	end)
	R = ok and r or nil
end

local S = {
	fly = false,
	fly_want = false,
	fly_key = Enum.KeyCode.F5,
	cursor = false,
	noclip = false,
	god = false,
	esp_mobs = false,
	esp_bags = false,
	esp_players = false,
	esp_perf = false,
	esp_roles = false,
	esp_items = false,
	esp_entities = false,
	invis = false,
	dh_hitbox = false,
	dh_hit_size = 6,
	dh_iframe = false,
	dh_anti = false,
	dh_autoshoot = false,
	dh_speed = false,
	dh_speed_val = 60,
	fling = false,
	esp_animals = false,
	aim = false,
	aim_fire = false,
	aim_fov = 140,
	aim_speed = 6,
	aim_los = true,
	aim_hold = false,
	aim_part = "Head",
	afk = true,
	fly_speed = 70,
	jump = 50,
	fullbright = false,
	health_hold = false,
	mute_music = false,
	mute_weather = false,
	mute_emotes = false,
	mute_tools = false,
	mute_pets = false,
	mute_instruments = false,
	no_shadows = false,
	drunk = 0,
	flight_access = false,
	squat = false,
	fart = false,
	speed_idx = 1,
}

-- generation guard: a reloaded panel retires every loop from an older instance
local GEN = 1
if getgenv then
	GEN = (getgenv().anon_panel_gen or 0) + 1
	getgenv().anon_panel_gen = GEN
end

local function alive()
	return not getgenv or getgenv().anon_panel_gen == GEN
end

local SPEEDS = { 16, 45, 90, 150 }

local function humanoid()
	local c = lp.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function root()
	local c = lp.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local probe_results = {}

local function say(...)
	print("[panel]", ...)
end

local function note(text)
	probe_results[#probe_results + 1] = text
	if #probe_results > 4 then
		table.remove(probe_results, 1)
	end
	say(text)
end

-- =========================================================================
-- fly
-- =========================================================================
local fly_bv, fly_bg, fly_hb
local fly_toggle

local function fly_detach()
	if fly_hb then
		fly_hb:Disconnect()
		fly_hb = nil
	end
	if fly_bv then
		fly_bv:Destroy()
		fly_bv = nil
	end
	if fly_bg then
		fly_bg:Destroy()
		fly_bg = nil
	end
	local h = humanoid()
	if h then
		h.PlatformStand = false
	end
end

-- S.fly_want is the intent, the movers are just the hardware. death takes the
-- hardware; the intent stays set so the next spawn goes straight back up.
local function fly_stop()
	S.fly = false
	S.fly_want = false
	fly_detach()
end

local function fly_start()
	local r, h = root(), humanoid()
	if not (r and h) then
		return false
	end
	fly_detach()
	S.fly = true
	S.fly_want = true
	h.PlatformStand = true

	fly_bv = Instance.new("BodyVelocity")
	fly_bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
	fly_bv.Velocity = Vector3.zero
	fly_bv.Parent = r

	fly_bg = Instance.new("BodyGyro")
	fly_bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
	fly_bg.P = 9000
	fly_bg.D = 500
	fly_bg.CFrame = workspace.CurrentCamera.CFrame
	fly_bg.Parent = r

	fly_hb = RunService.Heartbeat:Connect(function()
		if not S.fly then
			return
		end
		local r2 = root()
		if not r2 or not fly_bv or not fly_bg then
			fly_stop()
			return
		end
		local cam = workspace.CurrentCamera
		local move = Vector3.zero
		if UIS:IsKeyDown(Enum.KeyCode.W) then
			move += cam.CFrame.LookVector
		end
		if UIS:IsKeyDown(Enum.KeyCode.S) then
			move -= cam.CFrame.LookVector
		end
		if UIS:IsKeyDown(Enum.KeyCode.A) then
			move -= cam.CFrame.RightVector
		end
		if UIS:IsKeyDown(Enum.KeyCode.D) then
			move += cam.CFrame.RightVector
		end
		if UIS:IsKeyDown(Enum.KeyCode.Space) then
			move += Vector3.yAxis
		end
		if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then
			move -= Vector3.yAxis
		end
		local base = math.clamp(tonumber(S.fly_speed) or 70, 10, 400)
		local sp = UIS:IsKeyDown(Enum.KeyCode.LeftShift) and base * 2 or base
		fly_bv.Velocity = move.Magnitude > 0 and move.Unit * sp or Vector3.zero
		fly_bg.CFrame = cam.CFrame
	end)
	return true
end

-- =========================================================================
-- speed / noclip / god
-- =========================================================================
local function apply_jump()
	local h = humanoid()
	if h then
		h.UseJumpPower = true
		h.JumpPower = S.jump
	end
end

local fullbright_saved = nil

local function fullbright_on()
	if fullbright_saved then
		return
	end
	fullbright_saved = {
		Brightness = Lighting.Brightness,
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		ClockTime = Lighting.ClockTime,
		FogEnd = Lighting.FogEnd,
		GlobalShadows = Lighting.GlobalShadows,
	}
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(160, 160, 160)
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 160, 160)
	Lighting.ClockTime = 14
	Lighting.FogEnd = 100000
	Lighting.GlobalShadows = false
end

local function fullbright_off()
	if not fullbright_saved then
		return
	end
	for k, v in pairs(fullbright_saved) do
		pcall(function()
			Lighting[k] = v
		end)
	end
	fullbright_saved = nil
end

local function apply_speed()
	local h = humanoid()
	if h then
		h.WalkSpeed = SPEEDS[S.speed_idx]
	end
end

local function noclip_apply()
	local c = lp.Character
	if not c then
		return
	end
	for _, p in ipairs(c:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then
			p.CanCollide = false
		end
	end
end

-- invisibility is client-side by nature. LocalTransparencyModifier only changes
-- how this machine draws the character, so the server still sees us, still
-- collides, and other players still render us normally. what this does is make
-- the body and its shadows vanish from your own camera, which is what the
-- "filming" use wants. there is no client-side path to real invisibility.
local function invis_set(on)
	local c = lp.Character
	if not c then
		return
	end
	for _, p in ipairs(c:GetDescendants()) do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = on and 1 or 0
			p.CastShadow = not on
		end
	end
end

-- =========================================================================
-- da hood
-- =========================================================================
-- measured in this game before building any of it:
--   walkspeed 16 -> set 100 -> reads 16 one frame later. jumppower 50 -> set
--   120 -> reads 50. movement is validated server side, so speed and fly are
--   not options here and are not offered.
--   teleport holds: an 1100 stud hop stayed where it landed.
--   hitbox resize holds, and gun hits resolve on the client. a fatter target
--   part is a bigger thing to hit. that is the lever that matters.
--   the character carries an IFrame BoolValue; setting it sticks locally.
-- one table, because the main chunk sits on luau's 200 register ceiling.
-- kept as a global so the declaration itself costs no register, and every
-- helper below lives inside the do block where its locals are freed again.
ANON_DH = ANON_DH or {}
ANON_DH.orig = setmetatable({}, { __mode = "k" })

do
	local DH = ANON_DH
	-- a previous generation may have left a speed loop running; retire it
	if DH.speed_conn then
		pcall(function()
			DH.speed_conn:Disconnect()
		end)
		DH.speed_conn = nil
	end
	local parts = {
		Head = true,
		Torso = true,
		UpperTorso = true,
		LowerTorso = true,
		HumanoidRootPart = true,
	}

	local function touch(p, on)
		local o = DH.orig[p]
		local n = S.dh_hit_size or 6
		if on then
			if not o then
				DH.orig[p] = { size = p.Size, ltm = p.LocalTransparencyModifier }
			end
			local want = Vector3.new(n, n, n)
			if p.Size ~= want then
				p.Size = want
			end
			if p.LocalTransparencyModifier ~= 1 then
				p.LocalTransparencyModifier = 1
			end
		elseif o then
			p.Size = o.size
			p.LocalTransparencyModifier = o.ltm
			DH.orig[p] = nil
		end
	end

	function ANON_DH.hit_sweep()
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= lp then
				local c = plr.Character
				local h = c and c:FindFirstChildOfClass("Humanoid")
				if c and h and h.Health > 0 then
					for _, p in ipairs(c:GetDescendants()) do
						if p:IsA("BasePart") and parts[p.Name] then
							touch(p, true)
						end
					end
				end
			end
		end
	end

	function ANON_DH.hit_clear()
		for _, plr in ipairs(Players:GetPlayers()) do
			local c = plr.Character
			if c then
				for _, p in ipairs(c:GetDescendants()) do
					if p:IsA("BasePart") and DH.orig[p] then
						touch(p, false)
					end
				end
			end
		end
		DH.orig = setmetatable({}, { __mode = "k" })
	end

	function ANON_DH.iframe_hold()
		local c = lp.Character
		local f = c and c:FindFirstChild("IFrame")
		if f and f:IsA("BoolValue") and not f.Value then
			f.Value = true
		end
	end

	function ANON_DH.iframe_off()
		local c = lp.Character
		local f = c and c:FindFirstChild("IFrame")
		if f and f:IsA("BoolValue") then
			f.Value = false
		end
	end

	function ANON_DH.antifling()
		local c = lp.Character
		if not c then
			return
		end
		local h = c:FindFirstChildOfClass("Humanoid")
		if h and h.PlatformStand then
			h.PlatformStand = false
		end
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") and p.AssemblyLinearVelocity.Magnitude > 150 then
				p.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
				p.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
			end
		end
	end

	function ANON_DH.autoshoot(on)
		pcall(function()
			lp:SetAttribute("AutoShoot", on)
		end)
	end

	-- walkspeed is written back by the server every frame, so ground speed has
	-- to move the part directly instead of asking the humanoid to walk faster.
	-- teleport holds in this game (1100 studs measured), so stepping the root a
	-- little each frame lands where it was aimed.
	function ANON_DH.speed_start()
		local DH2 = ANON_DH
		if DH2.speed_conn then
			return
		end
		DH2.speed_conn = RunService.RenderStepped:Connect(function(dt)
			if not S.dh_speed then
				return
			end
			local c = lp.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			local hrp = c and c:FindFirstChild("HumanoidRootPart")
			if not (h and hrp and h.Health > 0) then
				return
			end
			local cam = workspace.CurrentCamera
			local dir = Vector3.zero
			if UIS:IsKeyDown(Enum.KeyCode.W) then
				dir += cam.CFrame.LookVector
			end
			if UIS:IsKeyDown(Enum.KeyCode.S) then
				dir -= cam.CFrame.LookVector
			end
			if UIS:IsKeyDown(Enum.KeyCode.A) then
				dir -= cam.CFrame.RightVector
			end
			if UIS:IsKeyDown(Enum.KeyCode.D) then
				dir += cam.CFrame.RightVector
			end
			if dir.Magnitude > 0.05 then
				local flat = Vector3.new(dir.X, 0, dir.Z)
				if flat.Magnitude > 0.05 then
					hrp.CFrame = hrp.CFrame + flat.Unit * ((S.dh_speed_val or 60) * dt)
				end
			end
		end)
	end

	function ANON_DH.speed_stop()
		if ANON_DH.speed_conn then
			pcall(function()
				ANON_DH.speed_conn:Disconnect()
			end)
			ANON_DH.speed_conn = nil
		end
	end

	-- fling: the engine gives the client authority over its own character's
	-- assembly, so a very large angular force on the root is replicated. anyone
	-- who touches the spinning body gets the separation solved at that speed and
	-- leaves at whatever the solver throws them at.
	function ANON_DH.fling_hold()
		local c = lp.Character
		local hrp = c and c:FindFirstChild("HumanoidRootPart")
		if not hrp then
			return
		end
		local h = c:FindFirstChildOfClass("Humanoid")
		if h and not h.PlatformStand then
			h.PlatformStand = true
		end
		if ANON_DH.fling_bav and ANON_DH.fling_bav.Parent ~= hrp then
			pcall(function()
				ANON_DH.fling_bav:Destroy()
			end)
			ANON_DH.fling_bav = nil
		end
		if not ANON_DH.fling_bav then
			local bav = Instance.new("BodyAngularVelocity")
			bav.AngularVelocity = Vector3.new(0, 9e4, 0)
			bav.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
			bav.Parent = hrp
			ANON_DH.fling_bav = bav
		end
	end

	function ANON_DH.fling_stop()
		if ANON_DH.fling_bav then
			pcall(function()
				ANON_DH.fling_bav:Destroy()
			end)
			ANON_DH.fling_bav = nil
		end
		local c = lp.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if h then
			h.PlatformStand = false
		end
		if c then
			for _, p in ipairs(c:GetDescendants()) do
				if p:IsA("BasePart") then
					p.AssemblyAngularVelocity = Vector3.zero
					p.AssemblyLinearVelocity = Vector3.zero
				end
			end
		end
	end

	function ANON_DH.fling_nearest()
		local c = lp.Character
		local hrp = c and c:FindFirstChild("HumanoidRootPart")
		if not hrp then
			return false
		end
		local target, best
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= lp then
				local t = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if t then
					local d = (t.Position - hrp.Position).Magnitude
					if not best or d < best then
						best, target = d, t
					end
				end
			end
		end
		if not target then
			return false
		end
		hrp.CFrame = target.CFrame * CFrame.new(0, 0, 1.5)
		task.wait(0.08)
		ANON_DH.fling_hold()
		task.delay(1.4, function()
			if not S.fling then
				ANON_DH.fling_stop()
			end
		end)
		return true
	end
end

-- god
-- health on this game is server owned: a client write to MaxHealth/Health is
-- stomped back to 100 within a couple of seconds. so god here is not "one big
-- number", it is three layers that have to hold every frame:
--   1. parts go CanQuery = false and CanTouch = false -> raycast and touch based
--      hit registration cannot see us
--   2. MaxHealth/Health are re-asserted continuously, so damage lands on a huge
--      pool instead of the 100 the server keeps resetting us to
--   3. HealthChanged and Died snap us back the same frame, and the Dead state is
--      disabled so a lethal hit does not put us into the ragdoll
-- layer 3 is the one that matters for headshots: a 100+ damage hit tries to set
-- Health to 0 in a single replication step, and only an event handler is fast
-- enough to catch it.
local GOD_HP = 1e9
local god_parts = {}
local god_bind_h = nil
local god_health_conn = nil
local god_died_conn = nil
local god_guard = false
local god_stats = { hits = 0, saves = 0, deaths = 0 }

local function god_normalize(h)
	if not h then
		return
	end
	if S.god then
		return
	end
	if h.MaxHealth > 1e6 then
		h.MaxHealth = 100
		if h.Health > 100 then
			h.Health = 100
		end
	end
end

local function god_blind()
	local char = lp.Character
	if not char then
		return 0
	end
	local n = 0
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.CanQuery then
				god_parts[d] = true
				d.CanQuery = false
			end
			if d.CanTouch then
				god_parts[d] = true
				d.CanTouch = false
			end
			n += 1
		end
	end
	return n
end

local function god_restore_parts()
	for part in pairs(god_parts) do
		if part and part.Parent then
			pcall(function()
				part.CanQuery = true
				part.CanTouch = true
			end)
		end
		god_parts[part] = nil
	end
end

local function god_hold(h)
	if not h or god_guard then
		return
	end
	god_guard = true
	pcall(function()
		if h.MaxHealth < GOD_HP then
			h.MaxHealth = GOD_HP
		end
		if h.Health < GOD_HP then
			h.Health = GOD_HP
		end
	end)
	god_guard = false
end

local function god_unbind()
	if god_health_conn then
		god_health_conn:Disconnect()
		god_health_conn = nil
	end
	if god_died_conn then
		god_died_conn:Disconnect()
		god_died_conn = nil
	end
	god_bind_h = nil
end

local function god_bind(h)
	if not h or god_bind_h == h then
		return
	end
	god_unbind()
	god_bind_h = h
	pcall(function()
		h:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end)
	god_health_conn = h.HealthChanged:Connect(function(hp)
		if not S.god or god_guard then
			return
		end
		if hp < h.MaxHealth then
			god_stats.hits += 1
			if hp <= 0 then
				god_stats.saves += 1
			end
			god_hold(h)
		end
	end)
	god_died_conn = h.Died:Connect(function()
		if not S.god then
			return
		end
		-- reaching here means the kill was decided on the server, not applied to
		-- the health pool. say so out loud instead of dying silently.
		god_stats.deaths += 1
		if getgenv and getgenv().anon_panel_toast then
			pcall(getgenv().anon_panel_toast, "server kill #" .. tostring(god_stats.deaths) .. " -- god restored", true)
		end
		note("server kill " .. tostring(god_stats.deaths))
		god_hold(h)
		task.defer(function()
			if S.god and h.Parent and h.Health < h.MaxHealth then
				god_hold(h)
			end
		end)
	end)
	god_hold(h)
end

local function god_on()
	local h = humanoid()
	if not h then
		return false
	end
	god_blind()
	god_bind(h)
	god_hold(h)
	return true
end

local function god_off()
	god_unbind()
	god_restore_parts()
	local h = humanoid()
	if h then
		pcall(function()
			h:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
		end)
	end
	god_normalize(h)
end

if getgenv then
	getgenv().anon_god_status = function()
		return {
			on = S.god,
			hits = god_stats.hits,
			saves = god_stats.saves,
			deaths = god_stats.deaths,
			hp = humanoid() and humanoid().Health or -1,
			max = humanoid() and humanoid().MaxHealth or -1,
		}
	end
end

-- 60 hz re-assert: the server corrects health every few seconds, so the pool has
-- to be rebuilt faster than it is corrected or a headshot lands on 100 hp again
task.spawn(function()
	while alive() do
		task.wait(0.016)
		if S.god then
			local h = humanoid()
			if h then
				if god_bind_h ~= h then
					god_bind(h)
				end
				god_hold(h)
			end
		end
	end
end)

-- slower sweep: parts can be added after the first pass (hats, tools, ragdoll)
task.spawn(function()
	while alive() do
		task.wait(0.2)
		if S.noclip then
			pcall(noclip_apply)
		end
		if S.invis then
			pcall(invis_set, true)
		end
		if S.dh_hitbox then
			pcall(ANON_DH.hit_sweep)
		end
		if S.dh_iframe then
			pcall(ANON_DH.iframe_hold)
		end
		if S.dh_anti then
			pcall(ANON_DH.antifling)
		end
		if S.fling then
			pcall(ANON_DH.fling_hold)
		end
		if S.god then
			god_blind()
		end
		if S.health_hold then
			local h = humanoid()
			if h and h.Health < h.MaxHealth then
				h.Health = h.MaxHealth
			end
		end
	end
end)

-- =========================================================================
-- esp
-- =========================================================================
local esp = {}

-- strip tags left behind by an older build so two ESP systems never stack
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BillboardGui") and (d.Name == "AnonESP" or d.Name == "AnonSkel") then
		d:Destroy()
	end
end

local function esp_remove(part)
	local rec = esp[part]
	if rec then
		if rec.gui then
			rec.gui:Destroy()
		end
		esp[part] = nil
	end
end

local skel_clear = function() end

local function esp_clear()
	for part in pairs(esp) do
		esp_remove(part)
	end
	skel_clear()
end

-- esp tag: a small card so the text reads against any map instead of glowing
-- letters floating in the air. name on top, detail under it, health along the bottom.
local esp_bg = Color3.fromRGB(10, 11, 15)
local esp_dim = Color3.fromRGB(150, 159, 178)

local function esp_target(part, color, name, detail, frac)
	if not part or not part.Parent then
		return
	end
	local rec = esp[part]
	if not rec then
		local gui = Instance.new("BillboardGui")
		gui.Name = "AnonESP"
		gui.Size = UDim2.fromOffset(172, 40)
		gui.AlwaysOnTop = true
		gui.Adornee = part
		gui.Parent = part

		local card = Instance.new("Frame")
		card.BackgroundColor3 = esp_bg
		card.BackgroundTransparency = 0.18
		card.BorderSizePixel = 0
		card.Size = UDim2.fromScale(1, 1)
		card.Parent = gui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = card

		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Transparency = 0.55
		stroke.Thickness = 1
		stroke.Parent = card

		local strip = Instance.new("Frame")
		strip.BackgroundColor3 = color
		strip.BorderSizePixel = 0
		strip.Position = UDim2.fromOffset(0, 6)
		strip.Size = UDim2.new(0, 3, 1, -12)
		strip.Parent = card

		local strip_corner = Instance.new("UICorner")
		strip_corner.CornerRadius = UDim.new(1, 0)
		strip_corner.Parent = strip

		local name_label = Instance.new("TextLabel")
		name_label.BackgroundTransparency = 1
		name_label.Font = Enum.Font.GothamBold
		name_label.TextSize = 12
		name_label.TextColor3 = color
		name_label.TextXAlignment = Enum.TextXAlignment.Left
		name_label.TextTruncate = Enum.TextTruncate.AtEnd
		name_label.Position = UDim2.fromOffset(11, 4)
		name_label.Size = UDim2.new(1, -20, 0, 14)
		name_label.Parent = card

		local detail_label = Instance.new("TextLabel")
		detail_label.BackgroundTransparency = 1
		detail_label.Font = Enum.Font.Code
		detail_label.TextSize = 9
		detail_label.TextColor3 = esp_dim
		detail_label.TextXAlignment = Enum.TextXAlignment.Left
		detail_label.Position = UDim2.fromOffset(11, 19)
		detail_label.Size = UDim2.new(1, -20, 0, 11)
		detail_label.Parent = card

		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = Color3.fromRGB(46, 51, 65)
		bar.BorderSizePixel = 0
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.new(0, 11, 1, -6)
		bar.Size = UDim2.new(1, -22, 0, 3)
		bar.Parent = card

		local bar_corner = Instance.new("UICorner")
		bar_corner.CornerRadius = UDim.new(1, 0)
		bar_corner.Parent = bar

		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = color
		fill.BorderSizePixel = 0
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = bar

		local fill_corner = Instance.new("UICorner")
		fill_corner.CornerRadius = UDim.new(1, 0)
		fill_corner.Parent = fill

		rec = {
			gui = gui,
			label = name_label,
			detail = detail_label,
			fill = fill,
			stroke = stroke,
			strip = strip,
		}
		esp[part] = rec
	end
	rec.label.Text = tostring(name)
	rec.label.TextColor3 = color
	rec.detail.Text = tostring(detail or "")
	rec.stroke.Color = color
	rec.strip.BackgroundColor3 = color
	rec.fill.BackgroundColor3 = color
	if frac then
		rec.fill.Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1)
	else
		rec.fill.Size = UDim2.fromScale(1, 1)
	end
end

-- ---------------------------------------------------------------- skeletons
-- players get a live bone rig instead of a billboard card: one Drawing line
-- per Motor6D joint, so what you see is the avatar's own limbs. the name is a
-- fixed 13px tag above the head and never grows with distance.
-- WL is bound later; declaring it here lets the rig read the whitelist color.
local WL
do
local has_drawing = (type(Drawing) == "table" and type(Drawing.new) == "function")

local skel = setmetatable({}, { __mode = "k" })

local function new_line()
	if not has_drawing then
		return nil
	end
	local ok, l = pcall(function()
		return Drawing.new("Line")
	end)
	if not ok or not l then
		return nil
	end
	l.Thickness = 1.4
	l.Transparency = 0.9
	l.Visible = false
	return l
end

local function new_text(size)
	if not has_drawing then
		return nil
	end
	local ok, t = pcall(function()
		return Drawing.new("Text")
	end)
	if not ok or not t then
		return nil
	end
	t.Size = size
	t.Center = true
	t.Outline = true
	t.OutlineColor = Color3.fromRGB(0, 0, 0)
	t.Font = 2
	t.Transparency = 1
	t.Visible = false
	return t
end

local function skel_free(rec)
	if not rec then
		return
	end
	if rec.lines then
		for _, l in ipairs(rec.lines) do
			if l then
				pcall(function()
					l:Remove()
				end)
			end
		end
	end
	if rec.circle then
		pcall(function()
			rec.circle:Remove()
		end)
	end
	for _, t in ipairs({ rec.name, rec.dist }) do
		if t then
			pcall(function()
				t:Remove()
			end)
		end
	end
	if rec.gui then
		rec.gui:Destroy()
	end
end

skel_clear = function()
	for plr, rec in pairs(skel) do
		skel_free(rec)
		skel[plr] = nil
	end
end

local function hp_color(frac)
	frac = math.clamp(frac or 1, 0, 1)
	local low = Color3.fromRGB(255, 92, 92)
	local mid = Color3.fromRGB(255, 214, 92)
	local high = Color3.fromRGB(122, 255, 150)
	if frac < 0.5 then
		return low:Lerp(mid, frac / 0.5)
	end
	return mid:Lerp(high, (frac - 0.5) / 0.5)
end

-- the game stamps a numeric "Team" attribute on every player (1/2) and does
-- not use the Teams service, so ally vs enemy is a straight attribute compare.
local ally_color = Color3.fromRGB(86, 186, 255)
local enemy_color = Color3.fromRGB(255, 84, 92)
-- whitelisted players get their own color so a friendly is never mistaken for
-- a target: soft violet, same everywhere
local wl_color = Color3.fromRGB(198, 140, 255)

local function team_of(plr)
	local t = plr:GetAttribute("Team")
	if t == nil then
		return nil
	end
	return tostring(t)
end

-- murder-mystery roles: the server never replicates a role, but it does hand
-- the round tool to its owner. knife in Backpack/Character = murderer, gun =
-- sheriff, neither = innocent. read-only, about ten children per player.
local function role_of(plr)
	local function holds(name)
		local char = plr.Character
		if char then
			for _, c in ipairs(char:GetChildren()) do
				if c:IsA("Tool") and c.Name == name then
					return true
				end
			end
		end
		local bp = plr:FindFirstChild("Backpack")
		if bp then
			for _, c in ipairs(bp:GetChildren()) do
				if c:IsA("Tool") and c.Name == name then
					return true
				end
			end
		end
		return false
	end
	if holds("Knife") then
		return "MURDERER", Color3.fromRGB(255, 72, 72)
	end
	if holds("Gun") then
		return "SHERIFF", Color3.fromRGB(86, 160, 255)
	end
	return "INNOCENT", Color3.fromRGB(120, 216, 142)
end

if getgenv then
	getgenv().anon_role_of = function(plr)
		local tag = role_of(plr)
		return tag
	end
end

local function project(cam, p)
	local v, on = cam:WorldToViewportPoint(p)
	if not on or v.Z <= 0.2 then
		return nil
	end
	return Vector2.new(v.X, v.Y)
end

local function build_rig(plr, char)
	-- perf mode skips the bone scan entirely: no Motor6D walk, no line objects,
	-- only the head circle and the two tags. ~17 joints per player saved.
	local perf = S.esp_perf == true
	local rec = {
		char = char,
		perf = perf,
		joints = {},
		lines = {},
		name = new_text(13),
		dist = new_text(11),
	}
	if has_drawing then
		if not perf then
			for _, d in ipairs(char:GetDescendants()) do
				if d:IsA("Motor6D") and d.Part0 and d.Part1 then
					rec.joints[#rec.joints + 1] = { d.Part0, d.Part1 }
					rec.lines[#rec.lines + 1] = new_line()
				end
			end
		end
		local okc, circ = pcall(function()
			return Drawing.new("Circle")
		end)
		if okc and circ then
			circ.Thickness = 1.4
			circ.Filled = false
			circ.NumSides = 24
			circ.Transparency = 0.9
			circ.Visible = false
			rec.circle = circ
		end
	else
		-- no Drawing in this executor: one small name tag, no card
		local head = char:FindFirstChild("Head")
		if head then
			local gui = Instance.new("BillboardGui")
			gui.Name = "AnonSkel"
			gui.Size = UDim2.fromOffset(150, 28)
			gui.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
			gui.AlwaysOnTop = true
			gui.MaxDistance = 3000
			gui.Adornee = head
			gui.Parent = head

			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.Code
			label.TextSize = 13
			label.TextColor3 = Color3.fromRGB(122, 255, 150)
			label.TextStrokeTransparency = 0.2
			label.TextStrokeColor3 = Color3.new(0, 0, 0)
			label.Size = UDim2.fromScale(1, 0.6)
			label.Parent = gui

			local sub = Instance.new("TextLabel")
			sub.BackgroundTransparency = 1
			sub.Font = Enum.Font.Code
			sub.TextSize = 11
			sub.TextColor3 = Color3.fromRGB(190, 198, 214)
			sub.TextStrokeTransparency = 0.4
			sub.TextStrokeColor3 = Color3.new(0, 0, 0)
			sub.Position = UDim2.fromScale(0, 0.55)
			sub.Size = UDim2.fromScale(1, 0.45)
			sub.Parent = gui

			rec.gui, rec.label, rec.sub = gui, label, sub
		end
	end
	skel[plr] = rec
	return rec
end

local function get_rig(plr, char)
	local rec = skel[plr]
	local perf = S.esp_perf == true
	if rec and rec.char == char and rec.perf == perf then
		if not has_drawing then
			return rec
		end
		if perf then
			-- no joints to validate in perf mode; char identity is enough
			return rec
		end
		if #rec.joints == 0 then
			-- custom avatars (murder-mystery rigs, weld-based models) have no
			-- Motor6D to track. without this a zero-joint rig rebuilt every
			-- frame, churning Drawing objects.
			return rec
		end
		local ok = true
		for i = 1, #rec.joints do
			local j = rec.joints[i]
			if j[1].Parent ~= char or j[2].Parent ~= char then
				ok = false
				break
			end
		end
		if ok then
			return rec
		end
	end
	if rec then
		skel_free(rec)
		skel[plr] = nil
	end
	return build_rig(plr, char)
end

local function skel_tick()
	if not S.esp_players then
		if next(skel) then
			skel_clear()
		end
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye = cam.CFrame.Position
	local live = {}
	local my_team = team_of(lp)

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local head = char and char:FindFirstChild("Head")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hrp and head and hum and hum.Health > 0 then
				local dist = (hrp.Position - eye).Magnitude
				if dist <= 2500 then
					live[plr] = true
					local rec = get_rig(plr, char)
					local frac = (hum.MaxHealth > 0) and (hum.Health / hum.MaxHealth) or 1
					local color = hp_color(frac)
					local tag = nil
					local their_team = team_of(plr)
					if my_team and their_team then
						if their_team == my_team then
							color = ally_color
							tag = "ALLY"
						else
							color = enemy_color
							tag = "ENEMY"
						end
					end
					-- roles win over team colors when the toggle is on
					if S.esp_roles then
						local rt, rc = role_of(plr)
						if rt then
							tag = rt
							color = rc
						end
					end
					-- whitelist outranks both: this is someone not to shoot
					if WL and WL.has(plr) then
						color = wl_color
						tag = "WL"
					end

					if has_drawing then
						local thick = math.clamp(2.4 - dist / 2000, 1.2, 2.4)
						for i = 1, #rec.joints do
							local j = rec.joints[i]
							local a = project(cam, j[1].Position)
							local b = project(cam, j[2].Position)
							local line = rec.lines[i]
							if a and b and line then
								line.From = a
								line.To = b
								line.Color = color
								line.Thickness = thick
								line.Visible = true
							elseif line then
								line.Visible = false
							end
						end
						local hc = project(cam, head.Position)
						local ht = project(cam, head.Position + Vector3.new(0, head.Size.Y * 0.5, 0))
						local hb = project(cam, head.Position - Vector3.new(0, head.Size.Y * 0.5, 0))
						local circle = rec.circle
						if circle then
							if hc and ht and hb then
								circle.Position = hc
								circle.Radius = math.clamp(math.abs(hb.Y - ht.Y) * 0.5, 2.5, 34)
								circle.Color = color
								circle.Visible = true
							else
								circle.Visible = false
							end
						end
						local top = project(cam, head.Position + Vector3.new(0, head.Size.Y * 0.5 + 0.55, 0))
						if top and rec.name and rec.dist then
							rec.name.Text = string.sub(plr.Name, 1, 18)
							rec.name.Color = color
							rec.name.Position = Vector2.new(top.X, top.Y - 26)
							rec.name.Visible = true
							local label = string.format("%d%%  %dm", math.floor(frac * 100), math.floor(dist))
							if tag then
								label = tag .. "  " .. label
							end
							rec.dist.Text = label
							rec.dist.Color = (tag == "ENEMY") and Color3.fromRGB(255, 170, 170) or Color3.fromRGB(200, 208, 224)
							rec.dist.Position = Vector2.new(top.X, top.Y - 12)
							rec.dist.Visible = true
						else
							if rec.name then
								rec.name.Visible = false
							end
							if rec.dist then
								rec.dist.Visible = false
							end
						end
					else
						rec.label.Text = string.sub(plr.Name, 1, 18)
						rec.label.TextColor3 = color
						local label = string.format("%d%%  %dm", math.floor(frac * 100), math.floor(dist))
						if tag then
							label = tag .. "  " .. label
						end
						rec.sub.Text = label
					end
				end
			end
		end
	end

	for plr, rec in pairs(skel) do
		if not live[plr] then
			skel_free(rec)
			skel[plr] = nil
		end
	end
end

-- one owner only: when a newer panel instance loads it calls the previous stop,
-- which disconnects this loop and wipes its Drawing objects. without this a
-- reload left the old green rig drawing over the new team-colored one.
local skel_conn
skel_conn = game:GetService("RunService").RenderStepped:Connect(function()
	if not alive() then
		pcall(skel_clear)
		pcall(function()
			skel_conn:Disconnect()
		end)
		return
	end
	if S.esp_players or next(skel) then
		pcall(skel_tick)
	end
end)

if getgenv then
	if getgenv().anon_skel_stop then
		pcall(getgenv().anon_skel_stop)
	end
	getgenv().anon_skel_stop = function()
		pcall(function()
			skel_conn:Disconnect()
		end)
		pcall(skel_clear)
	end
	-- read-only counters so a live check can prove perf mode dropped the rig
	getgenv().anon_skel_stats = function()
		local n, joints, lines, heads = 0, 0, 0, 0
		for _, rec in pairs(skel) do
			n += 1
			joints += #rec.joints
			lines += #rec.lines
			if rec.circle and rec.circle.Visible then
				heads += 1
			end
		end
		return { players = n, joints = joints, lines = lines, heads = heads, perf = S.esp_perf }
	end
end
end

local function match_bag(name)
	local n = string.lower(name)
	return n:find("money") or n:find("bag") or n:find("cash")
end

-- name is the only public signal for what a non-player humanoid is. the word
-- lists live inside the block so they close over as upvalues instead of eating
-- chunk registers, which are already at the ceiling.
local entity_kind
do
	local hostile = {
		"rake", "monster", "boss", "sheldon", "meemaw", "george", "demon",
		"entity", "zombie", "killer", "beast", "stalker", "wendigo", "siren",
		"ghost", "horror", "mimic", "infected", "hound", "spider", "mutant",
		"predator", "anomaly",
	}
	local friendly = {
		"merchant", "vendor", "trader", "shop", "npc", "guide", "quest",
		"friendly", "ally", "pet", "dog", "cat", "deer", "rabbit", "bird",
	}

	entity_kind = function(model)
		local n = string.lower(model.Name)
		for _, w in ipairs(hostile) do
			if n:find(w) then
				return "HOSTILE", Color3.fromRGB(255, 64, 72)
			end
		end
		for _, w in ipairs(friendly) do
			if n:find(w) then
				return "FRIENDLY", Color3.fromRGB(120, 220, 160)
			end
		end
		return "NPC", Color3.fromRGB(210, 200, 255)
	end
end

local function esp_tick()
	local cam = workspace.CurrentCamera
	local cam_pos = cam.CFrame.Position
	local seen = {}

	local function tag(part, color, name, detail, frac)
		seen[part] = true
		esp_target(part, color, name, detail, frac)
	end

	if S.esp_mobs or S.esp_bags then
		local mob_hits, bag_hits = 0, 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") then
				if S.esp_mobs and mob_hits < 40 and entity_kind(d) == "HOSTILE" then
					mob_hits += 1
					tag(d, Color3.fromRGB(255, 90, 90), d.Name, math.floor((d.Position - cam_pos).Magnitude) .. "m")
				elseif S.esp_bags and bag_hits < 40 and match_bag(d.Name) then
					bag_hits += 1
					tag(d, Color3.fromRGB(255, 215, 90), d.Name, math.floor((d.Position - cam_pos).Magnitude) .. "m")
				end
			end
		end
	end

	if S.esp_items then
		-- loot: prison-life keycards, cash, armor, gun spawns. capped and cheap,
		-- one card per part, same renderer as the mob cards.
		local hit = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if hit >= 40 then
				break
			end
			if d:IsA("BasePart") then
				local n = string.lower(d.Name)
				if n:find("keycard") or n:find("cash") or n:find("armor") or n:find("taser") or n:find("c4") or (n:find("gun") and not n:find("gunstore")) then
					hit += 1
					tag(d, Color3.fromRGB(120, 230, 255), d.Name, math.floor((d.Position - cam_pos).Magnitude) .. "m")
				end
			end
		end
	end

	if S.esp_entities then
		-- non-player humanoids: monsters, animals, merchants. one card on the
		-- head, classified by name, health along the bottom.
		local player_chars = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then
				player_chars[plr.Character] = true
			end
		end
		local hits = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if hits >= 40 then
				break
			end
			if d:IsA("Model") and not player_chars[d] then
				local hum = d:FindFirstChildOfClass("Humanoid")
				local part = hum and (d:FindFirstChild("Head") or d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart"))
				if part then
					local dist = (part.Position - cam_pos).Magnitude
					if dist < 4000 then
						hits += 1
						local kind, color = entity_kind(d)
						local detail = ""
						local frac = nil
						if hum.MaxHealth > 0 and hum.MaxHealth < 1e9 then
							frac = hum.Health / hum.MaxHealth
							detail = math.floor(frac * 100) .. "% "
						end
						detail = detail .. math.floor(dist) .. "m"
						if kind == "HOSTILE" and dist < 90 then
							detail = detail .. "  << HERE"
						end
						tag(part, color, kind .. "  " .. d.Name, detail, frac)
					end
				end
			end
		end
	end

	if S.esp_animals then
		local player_chars = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then
				player_chars[plr.Character] = true
			end
		end
		local hits = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if hits >= 60 then
				break
			end
			if d:IsA("Model") and not player_chars[d] and d:FindFirstChildOfClass("Humanoid") then
				local part = d.PrimaryPart or d:FindFirstChild("Head") or d:FindFirstChildWhichIsA("BasePart")
				if part and (part.Position - cam_pos).Magnitude < 3000 then
					hits += 1
					tag(part, Color3.fromRGB(120, 255, 140), d.Name, math.floor((part.Position - cam_pos).Magnitude) .. "m")
				end
			end
		end
	end

	-- players are drawn by skel_tick every frame, not as cards here

	for part in pairs(esp) do
		if not seen[part] then
			esp_remove(part)
		end
	end
end

task.spawn(function()
	while alive() do
		-- hostile tracking wants a faster beat than loot; the scan is one
		-- descendant walk either way, so this is the only cost
		task.wait(S.esp_entities and 0.8 or 1.5)
		if S.esp_mobs or S.esp_bags or S.esp_items or S.esp_animals or S.esp_entities then
			pcall(esp_tick)
		elseif next(esp) then
			pcall(esp_clear)
		end
	end
end)

-- =========================================================================
-- combat whitelist: names or user ids the aimbot never picks up. seeded from
-- the config once, then anon_whitelist.txt is the source of truth so adds and
-- removes made in-game survive reloads.
-- =========================================================================
do
	local FILE = "anon_whitelist.txt"
	local names, ids = {}, {}

	local function clean(s)
		return (string.lower(tostring(s or "")):gsub("^%s+", ""):gsub("%s+$", ""))
	end

	local function is_player(v)
		local t = type(v)
		return (t == "table" or t == "userdata") and v.Name ~= nil and v.UserId ~= nil
	end

	local function has(plr)
		if not is_player(plr) then
			return false
		end
		if plr.UserId and ids[plr.UserId] then
			return true
		end
		return names[clean(plr.Name)] == true
	end

	local function has_name(s)
		local k = clean(s)
		if #k > 0 and names[k] then
			return true
		end
		local num = tonumber(s)
		return num ~= nil and ids[num] == true
	end

	local function count()
		local n = 0
		for _ in pairs(names) do
			n += 1
		end
		for _ in pairs(ids) do
			n += 1
		end
		return n
	end

	local function save()
		if type(writefile) ~= "function" then
			return
		end
		local lines = {}
		for n in pairs(names) do
			lines[#lines + 1] = n
		end
		for id in pairs(ids) do
			lines[#lines + 1] = "id:" .. tostring(id)
		end
		table.sort(lines)
		pcall(writefile, FILE, table.concat(lines, "\n"))
	end

	local function add(v)
		if is_player(v) then
			ids[v.UserId] = true
		elseif type(v) == "number" then
			ids[v] = true
		elseif type(v) == "string" and #v > 0 then
			local num = tonumber(v)
			if num then
				ids[num] = true
			else
				names[clean(v)] = true
			end
		else
			return false
		end
		save()
		return true
	end

	local function remove(v)
		if is_player(v) then
			local hit = false
			if ids[v.UserId] then
				ids[v.UserId] = nil
				hit = true
			end
			if names[clean(v.Name)] then
				names[clean(v.Name)] = nil
				hit = true
			end
			if hit then
				save()
			end
			return hit
		end
		if type(v) == "string" and not tonumber(v) then
			local k = clean(v)
			if names[k] then
				names[k] = nil
				save()
				return true
			end
			return false
		end
		local id = tonumber(v)
		if id and ids[id] then
			ids[id] = nil
			save()
			return true
		end
		return false
	end

	local function clear()
		names, ids = {}, {}
		save()
	end

	local function list()
		local out = {}
		for n in pairs(names) do
			out[#out + 1] = n
		end
		for id in pairs(ids) do
			out[#out + 1] = "id:" .. tostring(id)
		end
		table.sort(out)
		return out
	end

	local function load()
		if type(isfile) ~= "function" or type(readfile) ~= "function" then
			return false
		end
		local ok, raw = pcall(function()
			if isfile(FILE) then
				return readfile(FILE)
			end
			return nil
		end)
		if not ok or type(raw) ~= "string" then
			return false
		end
		names, ids = {}, {}
		for line in string.gmatch(raw, "[^\r\n]+") do
			local id = string.match(line, "^id:(%d+)$")
			if id then
				ids[tonumber(id)] = true
			else
				local n = clean(line)
				if #n > 0 then
					names[n] = true
				end
			end
		end
		return true
	end

	-- seed from a config list without paying a save per entry, and without
	-- burning main-chunk registers on the loop
	local function seed(list)
		if type(list) ~= "table" then
			return 0
		end
		local n = 0
		for _, v in ipairs(list) do
			if type(v) == "number" then
				ids[v] = true
				n += 1
			elseif type(v) == "string" and #v > 0 then
				local num = tonumber(v)
				if num then
					ids[num] = true
				else
					names[clean(v)] = true
				end
				n += 1
			end
		end
		if n > 0 then
			save()
		end
		return n
	end

	WL = {
		has = has,
		has_name = has_name,
		add = add,
		remove = remove,
		clear = clear,
		list = list,
		count = count,
		save = save,
		load = load,
		seed = seed,
		file = FILE,
	}
end

-- =========================================================================
-- aimbot: camera-only, no hooks, no remotes touched
-- =========================================================================
local aim_at = nil
local aim_at_time = 0
local aim_locked = nil
local last_click = 0

-- one-time click gate. any stale panel instance that survived a reload can no
-- longer click, because the global is now armed only around our own call.
do
	local g = getgenv and getgenv()
	if g then
		if type(g.anon_real_mouse1click) ~= "function" and type(mouse1click) == "function" then
			g.anon_real_mouse1click = mouse1click
		end
		g.anon_click_armed = false
		if type(g.anon_real_mouse1click) == "function" then
			mouse1click = function()
				if g.anon_click_armed then
					return g.anon_real_mouse1click()
				end
			end
		end
	end
end

local function real_click()
	local g = getgenv and getgenv()
	if g and type(g.anon_real_mouse1click) == "function" then
		g.anon_click_armed = true
		local ok, err = pcall(g.anon_real_mouse1click)
		g.anon_click_armed = false
		return ok, err
	end
	if type(mouse1click) == "function" then
		return pcall(mouse1click)
	end
	return false, "no click function"
end

local function click_gate_open()
	local char = lp.Character
	if not char then
		return false
	end
	local tool = char:FindFirstChildWhichIsA("Tool")
	if not tool then
		return false
	end
	if typeof(isrbxactive) == "function" and not isrbxactive() then
		return false
	end
	return true
end

local function aim_part_of(character)
	if not character then
		return nil
	end
	local part = character:FindFirstChild(S.aim_part) or character:FindFirstChild("Head")
		or character:FindFirstChild("HumanoidRootPart")
	return part
end

local function aim_candidate(plr, cam, center)
	if WL.has(plr) then
		return nil
	end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local part = aim_part_of(char)
	if not hum or not part or hum.Health <= 0 then
		return nil
	end
	local ok, screen, on_screen = pcall(function()
		return cam:WorldToViewportPoint(part.Position)
	end)
	if not ok or not on_screen or screen.Z <= 0 then
		return nil
	end
	local dist = (Vector2.new(screen.X, screen.Y) - center).Magnitude
	if dist > S.aim_fov then
		return nil
	end
	return { plr = plr, part = part, dist = dist, hum = hum }
end

local function aim_visible(part, cam)
	if not S.aim_los then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	if lp.Character then
		ignore[#ignore + 1] = lp.Character
	end
	if part.Parent then
		ignore[#ignore + 1] = part.Parent
	end
	params.FilterDescendantsInstances = ignore
	local origin = cam.CFrame.Position
	local ok, hit = pcall(function()
		return workspace:Raycast(origin, part.Position - origin, params)
	end)
	if not ok then
		return true
	end
	return hit == nil
end

local function aim_scan()
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local center = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
	local best, best_dist = nil, math.huge
	local held = nil

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local cand = aim_candidate(plr, cam, center)
			if cand and aim_visible(cand.part, cam) then
				if aim_locked == plr then
					held = cand
				end
				if cand.dist < best_dist then
					best, best_dist = cand, cand.dist
				end
			end
		end
	end

	-- stickiness: keep the current target unless another is decisively closer.
	-- without this it re-picks every frame and flickers between two players.
	if held then
		if best and best.plr ~= held.plr and best.dist < held.dist * 0.55 then
			aim_locked = best.plr
			return best.part
		end
		return held.part
	end

	aim_locked = best and best.plr or nil
	return best and best.part or nil
end

pcall(function()
	RunService:UnbindFromRenderStep("anon_aim")
end)
RunService:BindToRenderStep("anon_aim", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if not S.aim or not alive() then
		aim_at = nil
		return
	end
	if S.aim_hold and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		aim_at = nil
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local target = aim_scan()
	if target then
		aim_at = target
		aim_at_time = os.clock()
		local goal = CFrame.new(cam.CFrame.Position, target.Position)
		-- frame-rate independent: speed 4 is a slow glide, 40 is nearly instant
		local speed = math.clamp(tonumber(S.aim_speed) or 6, 0.5, 60)
		local alpha = 1 - math.exp(-speed * math.max(dt, 0.001))
		cam.CFrame = cam.CFrame:Lerp(goal, alpha)
	else
		aim_at = nil
		aim_locked = nil
	end
end)

task.spawn(function()
	while alive() do
		task.wait(0.1)
		if S.aim and S.aim_fire then
			local now = os.clock()
			if now - last_click > 0.12 and aim_at and (now - aim_at_time) < 0.4 and click_gate_open() then
				last_click = now
				real_click()
			end
		end
	end
end)

if getgenv then
	getgenv().anon_aim_status = function()
		local target, dist = aim_scan()
		return {
			on = S.aim,
			fire = S.aim_fire,
			fov = S.aim_fov,
			part = S.aim_part,
			locked = aim_at ~= nil,
			target = target and target.Parent and target.Parent.Name or nil,
			screen_dist = dist,
		}
	end
end

-- =========================================================================
-- anti-afk
-- =========================================================================
lp.Idled:Connect(function()
	if not S.afk then
		return
	end
	pcall(function()
		game:GetService("VirtualUser"):CaptureController()
		game:GetService("VirtualUser"):ClickButton2(Vector2.new())
	end)
end)

-- =========================================================================
-- teleport
-- =========================================================================
local function tp_position(pos)
	local r = root()
	if not r then
		return false
	end
	r.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
	r.AssemblyLinearVelocity = Vector3.zero
	return true
end

local function tp_model(model)
	if not model then
		return false
	end
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok and cf and size then
		return tp_position(cf.Position + Vector3.new(0, size.Y * 0.5, 0))
	end
	local ok2, pivot = pcall(function()
		return model:GetPivot()
	end)
	if ok2 and pivot then
		return tp_position(pivot.Position)
	end
	return false
end

local function tp_named(name)
	return tp_model(workspace:FindFirstChild(name))
end

-- the school sits far out on the road map and is usually streamed out, so the
-- bounding box comes back empty -- fall back to the pivot, then to any child part
local SCHOOL_FRONT = Vector3.new(12757, 6, 80)

local function school_anchor()
	local m = workspace:FindFirstChild("School")
	if m then
		local entrance = m:FindFirstChild("Entrance", true)
		local door = entrance and entrance:FindFirstChild("DoorFrame", true)
		if door then
			return Vector3.new(door.Position.X - 16, door.Position.Y + 6, door.Position.Z)
		end
		if entrance then
			local ok, cf = pcall(function()
				return entrance:GetBoundingBox()
			end)
			if ok and cf then
				return Vector3.new(cf.Position.X - 16, cf.Position.Y + 6, cf.Position.Z)
			end
		end
	end
	if not m then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("Model") and string.find(string.lower(d.Name), "school", 1, true) then
				m = d
				break
			end
		end
	end
	if not m then
		return SCHOOL_FRONT
	end
	local ok, cf, size = pcall(function()
		return m:GetBoundingBox()
	end)
	if ok and cf and size and size.Magnitude > 1 and cf.Position.Magnitude > 100 then
		return cf.Position + Vector3.new(0, size.Y * 0.5 + 4, 0)
	end
	local ok2, pivot = pcall(function()
		return m:GetPivot()
	end)
	if ok2 and pivot and pivot.Position.Magnitude > 100 then
		return pivot.Position + Vector3.new(0, 8, 0)
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Position.Magnitude > 100 then
			return d.Position + Vector3.new(0, 8, 0)
		end
	end
	return nil
end

-- teleport the player, not the car: step out of the seat, drop in, hold a beat
-- so the destination streams around the new position, then let go
local function tp_school_now()
	local dest = school_anchor()
	if not dest then
		return false, "school not loaded"
	end
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp then
		return false, "no character"
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(dest)
	task.wait(0.12)
	hrp.CFrame = CFrame.new(dest)
	local was = hrp.Anchored
	hrp.Anchored = true
	task.delay(4, function()
		pcall(function()
			if hrp.Parent then
				hrp.Anchored = was
			end
		end)
	end)
	task.wait(0.8)
	hrp.Anchored = was
	return true, "you -> school"
end

local function tp_to_player(plr)
	local c = plr and plr.Character
	local pr = c and c:FindFirstChild("HumanoidRootPart")
	if pr then
		return tp_position(pr.Position)
	end
	return false
end

local function tp_nearest_player()
	local r = root()
	if not r then
		return false
	end
	local best, best_d
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local c = plr.Character
			local pr = c and c:FindFirstChild("HumanoidRootPart")
			if pr then
				local d = (pr.Position - r.Position).Magnitude
				if not best_d or d < best_d then
					best, best_d = pr, d
				end
			end
		end
	end
	if best then
		return tp_position(best.Position)
	end
	return false
end

local function tp_nearest_bag()
	local r = root()
	if not r then
		return false
	end
	local best, best_d
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and match_bag(d.Name) then
			local dist = (d.Position - r.Position).Magnitude
			if not best_d or dist < best_d then
				best, best_d = d, dist
			end
		end
	end
	if best then
		return tp_position(best.Position)
	end
	return false
end

-- =========================================================================
-- shoot poop engines
-- =========================================================================
local GYM, SQUAT, SHOT, SHOOT
if POOP and R then
	GYM = R:WaitForChild("Gym", 10)
	SQUAT = R:WaitForChild("Squat", 10)
	SHOT = R:WaitForChild("ShotStrength", 10)
	SHOOT = R:WaitForChild("Shoot", 10)
end

local function poop_coin()
	local ls = lp:FindFirstChild("leaderstats")
	local c = ls and ls:FindFirstChild("Coins")
	return c and c.Value or 0
end

local function poop_xp()
	return lp:GetAttribute("XP") or 0
end

local function poop_ring()
	local id = lp:GetAttribute("Plot")
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local plot = id and plots and plots:FindFirstChild("Plot" .. tostring(id))
	local rack = plot and plot:FindFirstChild("Rack")
	return rack and rack:FindFirstChild("Ring")
end

local squat_reps = 0

local function squat_cycle()
	if not (GYM and SQUAT) then
		return 0
	end
	pcall(function()
		GYM:FireServer("stop")
	end)
	task.wait(0.06)

	local ring = poop_ring()
	local r = root()
	if not (ring and r) then
		return 0
	end
	local pos = ring:GetPivot().Position
	r.CFrame = CFrame.new(pos + Vector3.new(math.random(-2, 2), 3, math.random(-2, 2)))
	pcall(function()
		GYM:FireServer("start")
	end)
	task.wait(0.10)

	local before = poop_xp()
	local t0 = os.clock()
	while os.clock() - t0 < 4.0 and S.squat do
		pcall(function()
			SQUAT:FireServer()
		end)
		task.wait(0.22)
	end
	task.wait(0.9)
	return math.max(0, (poop_xp() - before) // 16384)
end

task.spawn(function()
	while alive() do
		if S.squat then
			local ok, reps = pcall(squat_cycle)
			if ok then
				squat_reps += reps
			end
			if SHOT then
				pcall(function()
					SHOT:InvokeServer(0)
				end)
			end
		else
			task.wait(0.2)
		end
	end
end)

local fart_shots, fart_refused, fart_ok, fart_rej = 0, 0, 0, 0
local fart_reason = ""
local fart_listening = false
local fart_streak = 0

local function poop_shoot()
	local remotes = RS:FindFirstChild("Remotes")
	return remotes and remotes:FindFirstChild("Shoot")
end

local function fart_use_click()
	local g = getgenv and getgenv()
	return g ~= nil and g.poop_fart_click == true and type(mouse1click) == "function"
end

-- listen for ShotFailed whenever it appears, not just at load
task.spawn(function()
	while alive() do
		if not fart_listening then
			local shoot = poop_shoot()
			local parent = shoot and shoot.Parent
			local failed = parent and parent:FindFirstChild("ShotFailed")
			if failed and failed:IsA("RemoteEvent") then
				fart_listening = true
				failed.OnClientEvent:Connect(function(reason)
					fart_refused += 1
					fart_reason = tostring(reason)
				end)
			end
		end
		task.wait(1)
	end
end)

local function fart_line_up()
	local r = root()
	if not r then
		return false
	end
	local cfg
	pcall(function()
		cfg = require(RS:WaitForChild("PoopConfig"))
	end)
	local z = ((cfg and cfg.LineZ) or 0) + ((cfg and cfg.ShooterZ) or 3)
	local target = Vector3.new(0, r.Position.Y, z)
	r.CFrame = CFrame.lookAt(target, target - Vector3.new(0, 0, 1))
	r.AssemblyLinearVelocity = Vector3.zero
	return true
end

task.spawn(function()
	while alive() do
		if S.fart then
			local shoot = poop_shoot()
			if not shoot then
				note("fart: Shoot remote missing")
				task.wait(2)
			else
				fart_line_up()
				task.wait(1.2)
				while S.fart do
					local before = fart_refused
					if fart_use_click() then
						pcall(mouse1click)
					else
						pcall(function()
							shoot:FireServer(1)
						end)
					end
					fart_shots += 1
					task.wait(0.35)
					if fart_refused > before then
						fart_rej += 1
						fart_streak += 1
						note("fart refused: " .. tostring(fart_reason))
						if fart_streak >= 3 then
							S.fart = false
							note("fart off -- " .. tostring(fart_reason))
							break
						end
						break
					end
					fart_ok += 1
					fart_streak = 0
					task.wait(1.05)
				end
			end
		else
			task.wait(0.2)
		end
	end
end)

-- =========================================================================
-- probes
-- =========================================================================
local function probe_one(name, fn)
	local ok, a, b = pcall(fn)
	local text
	if ok then
		text = tostring(a) .. (b ~= nil and (" | " .. tostring(b)) or "")
	else
		text = "ERR " .. tostring(a)
	end
	note(name .. ": " .. text)
end

local function probe_remote(name, mode, arg)
	local remote = RS:FindFirstChild(name)
	if not remote then
		note(name .. ": missing")
		return
	end
	probe_one(name, function()
		if mode == "invoke" then
			return remote:InvokeServer(arg)
		end
		return remote:FireServer(arg)
	end)
end

-- =========================================================================
-- action registry
-- =========================================================================
local reload_fn

local function shop_buy(remote_name, attr_name, pretty)
	local remote = RS:FindFirstChild(remote_name)
	if not remote then
		note(remote_name .. ": missing")
		return
	end
	local have = lp:GetAttribute(attr_name) or 0
	local price = remote:GetAttribute("Price")
	local money = lp:GetAttribute("Money") or 0
	if type(price) == "number" and money < price then
		note(string.format("%s: money %d, price %d -- short %d", pretty, money, price, price - money))
		return
	end
	local ok, bought, msg = pcall(function()
		return remote:InvokeServer("Buy")
	end)
	note(string.format("%s: sent=%s bought=%s msg=%s  had %d, money now %s",
		pretty, tostring(ok), tostring(bought), tostring(msg), have, tostring(lp:GetAttribute("Money"))))
end

-- ---------------------------------------------------------------- client flags
-- local attribute overrides on the Player object. the game's own scripts read
-- them, so these change what this client hears and sees. they do not replicate.
-- originals are captured once so turning a toggle off puts the account setting
-- back instead of forcing a default.
local flag_orig, flag_seen = {}, {}

local function set_flag(key, value)
	if not flag_seen[key] then
		flag_seen[key] = true
		flag_orig[key] = lp:GetAttribute(key)
	end
	pcall(function()
		lp:SetAttribute(key, value)
	end)
end

local function release_flag(key)
	if not flag_seen[key] then
		return
	end
	local orig = flag_orig[key]
	if orig == nil then
		-- the game's audio script reads a nil mute flag as muted, so the only
		-- value that actually restores a sound group is false
		orig = false
	end
	pcall(function()
		lp:SetAttribute(key, orig)
	end)
	flag_seen[key] = nil
	flag_orig[key] = nil
end

local function mute_action(label, field, attr)
	return {
		label = label,
		kind = "toggle",
		get = function()
			return S[field]
		end,
		set = function()
			S[field] = not S[field]
			if S[field] then
				set_flag(attr, true)
			else
				release_flag(attr)
			end
			note(string.lower(label) .. " " .. tostring(S[field]))
		end,
	}
end
local function car_mod()
	if getgenv().car then
		return getgenv().car
	end
	local ok, src = pcall(function()
		return readfile("car_tp.lua")
	end)
	if not ok or type(src) ~= "string" or #src < 40 then
		return nil
	end
	local fn = loadstring and loadstring(src)
	if not fn then
		return nil
	end
	local ran = pcall(fn)
	if not ran then
		return nil
	end
	return getgenv().car
end

local function car_note(ok, msg)
	note(tostring(msg or (ok and "done" or "failed")))
end

local ACTIONS = {
	-- ---------------------------------------------------------------- vehicle
	-- the car module lives in car_tp.lua next to the panel; load it on first use
	car_to_player = {
		label = "Car -> nearest player",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			car_note(c.to_nearest_player())
		end,
	},
	car_waypoint = {
		label = "Car -> aim point",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			car_note(c.waypoint())
		end,
	},
	car_marker = {
		label = "Car -> place",
		kind = "choice",
		options = { "ParkingLot", "Driveway", "Garage", "Town" },
		get = function()
			return S.car_marker or "ParkingLot"
		end,
		set = function(v)
			S.car_marker = tostring(v)
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			car_note(c.to_marker(v))
		end,
	},
	car_save = {
		label = "Save car spot",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			local ok, slot = c.save("slot1")
			note(ok and ("saved " .. tostring(slot)) or tostring(slot))
		end,
	},
	car_recall = {
		label = "Car -> saved spot",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			car_note(c.recall("slot1"))
		end,
	},
	car_flip = {
		label = "Flip car upright",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			car_note(c.flip())
		end,
	},
	car_stop = {
		label = "Stop car",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			car_note(c.stop())
		end,
	},
	car_info = {
		label = "Car status",
		kind = "action",
		run = function()
			local c = car_mod()
			if not c then
				note("car module missing")
				return
			end
			local model = c.current()
			if not model then
				note("not in a vehicle")
				return
			end
			local occ = c.occupants(model)
			note(string.format("%s | %d aboard", model.Name, #occ))
		end,
	},
	fly = {
		label = "Fly",
		kind = "toggle",
		get = function()
			return S.fly
		end,
		set = function()
			if fly_toggle then
				fly_toggle()
			end
		end,
	},
	speed = {
		label = "Speed cycle",
		kind = "action",
		run = function()
			S.speed_idx = (S.speed_idx % #SPEEDS) + 1
			apply_speed()
			note("speed " .. SPEEDS[S.speed_idx])
		end,
	},
	noclip = {
		label = "Noclip",
		kind = "toggle",
		get = function()
			return S.noclip
		end,
		set = function()
			S.noclip = not S.noclip
			if not S.noclip then
				local c = lp.Character
				if c then
					for _, p in ipairs(c:GetDescendants()) do
						if p:IsA("BasePart") then
							p.CanCollide = true
						end
					end
				end
			end
		end,
	},
	invis = {
		label = "Invisible (local)",
		kind = "toggle",
		get = function()
			return S.invis
		end,
		set = function()
			S.invis = not S.invis
			invis_set(S.invis)
			note("invisible " .. tostring(S.invis))
		end,
	},
	dh_hitbox = {
		label = "Hitbox expand",
		kind = "toggle",
		get = function()
			return S.dh_hitbox
		end,
		set = function()
			S.dh_hitbox = not S.dh_hitbox
			if S.dh_hitbox then
				ANON_DH.hit_sweep()
				note("hitboxes " .. tostring(S.dh_hit_size) .. "x")
			else
				ANON_DH.hit_clear()
				note("hitboxes normal")
			end
		end,
	},
	dh_hit_size = {
		label = "Hitbox size",
		kind = "slider",
		min = 2,
		max = 20,
		step = 1,
		suffix = "x",
		get = function()
			return S.dh_hit_size
		end,
		set = function(v)
			S.dh_hit_size = v
			if S.dh_hitbox then
				ANON_DH.hit_sweep()
			end
		end,
	},
	dh_iframe = {
		label = "IFrame hold",
		kind = "toggle",
		get = function()
			return S.dh_iframe
		end,
		set = function()
			S.dh_iframe = not S.dh_iframe
			if S.dh_iframe then
				ANON_DH.iframe_hold()
			else
				ANON_DH.iframe_off()
			end
			note("iframe " .. tostring(S.dh_iframe))
		end,
	},
	dh_anti = {
		label = "Anti-fling",
		kind = "toggle",
		get = function()
			return S.dh_anti
		end,
		set = function()
			S.dh_anti = not S.dh_anti
			note("anti-fling " .. tostring(S.dh_anti))
		end,
	},
	dh_autoshoot = {
		label = "Auto-shoot (game)",
		kind = "toggle",
		get = function()
			return S.dh_autoshoot
		end,
		set = function()
			S.dh_autoshoot = not S.dh_autoshoot
			ANON_DH.autoshoot(S.dh_autoshoot)
			note("autoshoot " .. tostring(S.dh_autoshoot))
		end,
	},
	dh_speed = {
		label = "Ground speed",
		kind = "toggle",
		get = function()
			return S.dh_speed
		end,
		set = function()
			S.dh_speed = not S.dh_speed
			if S.dh_speed then
				ANON_DH.speed_start()
				note("speed " .. tostring(S.dh_speed_val) .. " studs/s")
			else
				ANON_DH.speed_stop()
				note("speed off")
			end
		end,
	},
	dh_speed_val = {
		label = "Speed rate",
		kind = "slider",
		min = 20,
		max = 250,
		step = 10,
		suffix = "studs/s",
		get = function()
			return S.dh_speed_val
		end,
		set = function(v)
			S.dh_speed_val = v
		end,
	},
	fling = {
		label = "Fling (spin)",
		kind = "toggle",
		get = function()
			return S.fling
		end,
		set = function()
			S.fling = not S.fling
			if S.fling then
				ANON_DH.fling_hold()
				note("fling on -- touch to launch")
			else
				ANON_DH.fling_stop()
				note("fling off")
			end
		end,
	},
	fling_burst = {
		label = "Fling nearest",
		kind = "action",
		run = function()
			local ok = ANON_DH.fling_nearest()
			note(ok and "fling -> nearest" or "nobody close")
		end,
	},
	god = {
		label = "Godmode",
		kind = "toggle",
		get = function()
			return S.god
		end,
		set = function()
			S.god = not S.god
			if S.god then
				local ok = god_on()
				note(ok and "god on (3 layers)" or "god on -- no character")
			else
				god_off()
				note("god off")
			end
		end,
	},

	afk = {
		label = "Anti-AFK",
		kind = "toggle",
		get = function()
			return S.afk
		end,
		set = function()
			S.afk = not S.afk
		end,
	},
	esp_mobs = {
		label = "Mobs / Sheldon",
		kind = "toggle",
		get = function()
			return S.esp_mobs
		end,
		set = function()
			S.esp_mobs = not S.esp_mobs
		end,
	},
	esp_bags = {
		label = "Money bags",
		kind = "toggle",
		get = function()
			return S.esp_bags
		end,
		set = function()
			S.esp_bags = not S.esp_bags
		end,
	},
	esp_players = {
		label = "Players",
		kind = "toggle",
		get = function()
			return S.esp_players
		end,
		set = function()
			S.esp_players = not S.esp_players
		end,
	},
	esp_perf = {
		label = "Perf: head only",
		kind = "toggle",
		get = function()
			return S.esp_perf
		end,
		set = function()
			S.esp_perf = not S.esp_perf
			note("esp perf " .. tostring(S.esp_perf))
		end,
	},
	esp_animals = {
		label = "Animals",
		kind = "toggle",
		get = function()
			return S.esp_animals
		end,
		set = function()
			S.esp_animals = not S.esp_animals
		end,
	},
	esp_roles = {
		label = "Roles (MM)",
		kind = "toggle",
		get = function()
			return S.esp_roles
		end,
		set = function()
			S.esp_roles = not S.esp_roles
			note("role esp " .. tostring(S.esp_roles))
		end,
	},
	esp_items = {
		label = "Items / loot",
		kind = "toggle",
		get = function()
			return S.esp_items
		end,
		set = function()
			S.esp_items = not S.esp_items
			note("item esp " .. tostring(S.esp_items))
		end,
	},
	esp_entities = {
		label = "Entities / monsters",
		kind = "toggle",
		get = function()
			return S.esp_entities
		end,
		set = function()
			S.esp_entities = not S.esp_entities
			note("entity esp " .. tostring(S.esp_entities))
			if S.esp_entities then
				pcall(esp_tick)
			end
		end,
	},
	esp_clear = {
		label = "Clear ESP",
		kind = "action",
		run = function()
			S.esp_mobs = false
			S.esp_bags = false
			S.esp_players = false
			S.esp_animals = false
			S.esp_items = false
			S.esp_entities = false
			esp_clear()
		end,
	},
	wl_allies = {
		label = "Whitelist allies (Team)",
		kind = "action",
		run = function()
			local my = lp:GetAttribute("Team")
			if my == nil then
				note("no team attribute in this game")
				return
			end
			local n = 0
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= lp and plr:GetAttribute("Team") == my and not WL.has(plr) then
					WL.add(plr)
					n += 1
				end
			end
			note("whitelisted " .. tostring(n) .. " allies")
		end,
	},
	wl_clear = {
		label = "Clear whitelist",
		kind = "action",
		run = function()
			WL.clear()
			note("whitelist cleared")
		end,
	},
	aim = {
		label = "Aimbot",
		kind = "toggle",
		get = function()
			return S.aim
		end,
		set = function()
			S.aim = not S.aim
			if not S.aim then
				aim_at = nil
			end
			note("aimbot " .. (S.aim and ("on fov " .. S.aim_fov) or "off"))
		end,
	},
	aim_fire = {
		label = "Auto fire",
		kind = "toggle",
		get = function()
			return S.aim_fire
		end,
		set = function()
			S.aim_fire = not S.aim_fire
			note("autofire " .. (S.aim_fire and "on" or "off"))
		end,
	},
	aim_fov = {
		label = "Aim FOV",
		kind = "slider",
		min = 20,
		max = 600,
		step = 10,
		suffix = "px",
		get = function()
			return S.aim_fov
		end,
		set = function(v)
			S.aim_fov = v
		end,
	},
	aim_speed = {
		label = "Aim speed",
		kind = "slider",
		min = 1,
		max = 40,
		step = 1,
		get = function()
			return S.aim_speed
		end,
		set = function(v)
			S.aim_speed = v
		end,
	},
	aim_los = {
		label = "Visible only",
		kind = "toggle",
		get = function()
			return S.aim_los
		end,
		set = function()
			S.aim_los = not S.aim_los
			note("aim los " .. tostring(S.aim_los))
		end,
	},
	aim_hold = {
		label = "Hold RMB",
		kind = "toggle",
		get = function()
			return S.aim_hold
		end,
		set = function()
			S.aim_hold = not S.aim_hold
			note("aim hold " .. tostring(S.aim_hold))
		end,
	},
	aim_part = {
		label = "Aim part",
		kind = "choice",
		options = { "Head", "HumanoidRootPart", "UpperTorso", "LowerTorso" },
		get = function()
			return S.aim_part
		end,
		set = function(v)
			S.aim_part = v
		end,
	},
	fly_speed = {
		label = "Fly speed",
		kind = "slider",
		min = 10,
		max = 300,
		step = 5,
		get = function()
			return S.fly_speed
		end,
		set = function(v)
			S.fly_speed = v
		end,
	},
	jump_val = {
		label = "Jump power",
		kind = "slider",
		min = 50,
		max = 300,
		step = 5,
		get = function()
			return S.jump
		end,
		set = function(v)
			S.jump = v
			apply_jump()
		end,
	},
	fullbright = {
		label = "Fullbright",
		kind = "toggle",
		get = function()
			return S.fullbright
		end,
		set = function()
			S.fullbright = not S.fullbright
			if S.fullbright then
				fullbright_on()
			else
				fullbright_off()
			end
			note("fullbright " .. tostring(S.fullbright))
		end,
	},
	health_hold = {
		label = "Health hold",
		kind = "toggle",
		get = function()
			return S.health_hold
		end,
		set = function()
			S.health_hold = not S.health_hold
			note("health hold " .. tostring(S.health_hold))
		end,
	},
	flight_access = {
		label = "Flight access (E)",
		kind = "toggle",
		get = function()
			return S.flight_access
		end,
		set = function()
			S.flight_access = not S.flight_access
			if S.flight_access then
				set_flag("FlightEnabled", true)
			else
				release_flag("FlightEnabled")
			end
			note("flight access " .. tostring(S.flight_access) .. (S.flight_access and " -- press E" or ""))
		end,
	},
	no_shadows = {
		label = "No shadows",
		kind = "toggle",
		get = function()
			return S.no_shadows
		end,
		set = function()
			S.no_shadows = not S.no_shadows
			if S.no_shadows then
				set_flag("DisableShadows", true)
			else
				release_flag("DisableShadows")
			end
			note("shadows " .. tostring(not S.no_shadows))
		end,
	},
	drunk = {
		label = "Drunk",
		kind = "slider",
		min = 0,
		max = 100,
		step = 5,
		get = function()
			return S.drunk
		end,
		set = function(v)
			S.drunk = v
			if v > 0 then
				set_flag("Intoxication", v)
			else
				release_flag("Intoxication")
			end
		end,
	},
	mute_music = mute_action("Music", "mute_music", "MuteMusic"),
	mute_weather = mute_action("Weather", "mute_weather", "MuteWeather"),
	mute_emotes = mute_action("Emotes", "mute_emotes", "MuteEmoteSounds"),
	mute_tools = mute_action("Tools", "mute_tools", "MuteToolSounds"),
	mute_pets = mute_action("Pets", "mute_pets", "MutePetSounds"),
	mute_instruments = mute_action("Instruments", "mute_instruments", "MuteInstrumentSounds"),
	dump_scripts = {
		label = "Dump client scripts",
		kind = "action",
		run = function()
			local decomp = (getgenv and getgenv().decompile) or decompile
			if type(decomp) ~= "function" then
				note("no decompiler in this client")
				return
			end
			if type(writefile) ~= "function" then
				note("no writefile in this client")
				return
			end
			local folder = "anon_scripts"
			pcall(function()
				if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(folder) then
					makefolder(folder)
				end
			end)
			local n, locked = 0, 0
			local seen = {}
			local function scan(root)
				if not root then
					return
				end
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("LocalScript") and not seen[d] then
						seen[d] = true
						if n + locked < 140 then
							local settled = false
							task.spawn(function()
								local ok, src = pcall(decomp, d)
								if ok and type(src) == "string" and #src > 0 then
									local name = string.gsub(d:GetFullName(), "[^%w_%-%.]", "_")
									name = string.sub(name, 1, 100)
									pcall(function()
										writefile(folder .. "/" .. name .. ".lua", src)
									end)
									n += 1
								else
									locked += 1
								end
								settled = true
							end)
							-- decompile can sit on a protected script forever; give
							-- each one a short window and move on
							local waited = 0
							while not settled and waited < 0.5 do
								task.wait(0.05)
								waited += 0.05
							end
							if not settled then
								locked += 1
							end
						end
					end
				end
			end
			scan(lp:FindFirstChild("PlayerGui"))
			scan(lp:FindFirstChild("PlayerScripts"))
			scan(lp.Character)
			note("scripts " .. n .. " -> " .. folder .. (locked > 0 and (" | " .. locked .. " locked") or ""))
		end,
	},
	speed_val = {
		label = "Walk speed",
		kind = "slider",
		min = 16,
		max = 260,
		step = 2,
		get = function()
			local h = humanoid()
			return h and h.WalkSpeed or 16
		end,
		set = function(v)
			local h = humanoid()
			if h then
				h.WalkSpeed = v
			end
		end,
	},
	tp_school = {
		label = "Teleport -> School",
		kind = "action",
		run = function()
			-- car first: it takes the driver and everyone riding along
			local c = car_mod()
			if c then
				local ok = c.to_school()
				if ok then
					note("car -> school front")
					return
				end
			end
			local ok, why = tp_school_now()
			note(ok and "you -> school front" or tostring(why))
		end,
	},
	tp_nearest_player = {
		label = "Nearest player",
		kind = "action",
		run = function()
			tp_nearest_player()
		end,
	},
	tp_nearest_bag = {
		label = "Nearest bag",
		kind = "action",
		run = function()
			tp_nearest_bag()
		end,
	},
	tp_gym = {
		label = "Gym ring",
		kind = "action",
		run = function()
			tp_model(poop_ring())
		end,
	},
	probe_all = {
		label = "All remotes",
		kind = "action",
		run = function()
			probe_remote("DailyGift", "invoke")
			probe_remote("GroupReward", "invoke")
			probe_remote("CodeRemote", "invoke", "")
			probe_remote("PotionRemote", "invoke", "")
			probe_remote("PlayerFling", "fire")
			probe_remote("MoneyBagGrabbed", "fire")
		end,
	},
	probe_daily = {
		label = "DailyGift",
		kind = "action",
		run = function()
			probe_remote("DailyGift", "invoke")
		end,
	},
	probe_group = {
		label = "GroupReward",
		kind = "action",
		run = function()
			probe_remote("GroupReward", "invoke")
		end,
	},
	probe_code = {
		label = "Code ''",
		kind = "action",
		run = function()
			probe_remote("CodeRemote", "invoke", "")
		end,
	},
	probe_fling = {
		label = "Fling",
		kind = "action",
		run = function()
			probe_remote("PlayerFling", "fire")
		end,
	},
	probe_bag = {
		label = "Bag grab",
		kind = "action",
		run = function()
			probe_remote("MoneyBagGrabbed", "fire")
		end,
	},
	buy_nuke = {
		label = "Buy nuke",
		kind = "action",
		run = function()
			shop_buy("PlayerNukeRemote", "Nukes", "nuke")
		end,
	},
	buy_jail = {
		label = "Buy jail",
		kind = "action",
		run = function()
			shop_buy("PlayerJailRemote", "Jails", "jail")
		end,
	},
	squat = {
		label = "Squat engine",
		kind = "toggle",
		get = function()
			return S.squat
		end,
		set = function()
			S.squat = not S.squat
			if S.squat then
				S.fart = false
				fly_stop()
				squat_reps = 0
			elseif GYM then
				pcall(function()
					GYM:FireServer("stop")
				end)
			end
		end,
	},
	fart = {
		label = "AutoFart 20/20",
		kind = "toggle",
		get = function()
			return S.fart
		end,
		set = function()
			S.fart = not S.fart
			if S.fart then
				S.squat = false
				fly_stop()
				fart_shots = 0
				fart_ok = 0
				fart_rej = 0
				fart_streak = 0
				note("fart on -- " .. (fart_use_click() and "real click" or "Shoot(1)") .. ", lining up")
			end
		end,
	},
	stop_all = {
		label = "Stop all",
		kind = "action",
		run = function()
			fly_stop()
			S.noclip = false
			S.invis = false
			invis_set(false)
			S.dh_hitbox = false
			ANON_DH.hit_clear()
			S.dh_iframe = false
			ANON_DH.iframe_off()
			S.dh_anti = false
			S.dh_autoshoot = false
			ANON_DH.autoshoot(false)
			S.dh_speed = false
			ANON_DH.speed_stop()
			S.fling = false
			ANON_DH.fling_stop()
			S.god = false
			S.esp_mobs = false
			S.esp_bags = false
			S.esp_players = false
			S.esp_animals = false
			S.esp_items = false
			S.esp_entities = false
			S.squat = false
			S.fart = false
			S.flight_access = false
			S.no_shadows = false
			S.drunk = 0
			S.mute_music = false
			S.mute_weather = false
			S.mute_emotes = false
			S.mute_tools = false
			S.mute_pets = false
			S.mute_instruments = false
			release_flag("FlightEnabled")
			release_flag("DisableShadows")
			release_flag("Intoxication")
			release_flag("MuteMusic")
			release_flag("MuteWeather")
			release_flag("MuteEmoteSounds")
			release_flag("MuteToolSounds")
			release_flag("MutePetSounds")
			release_flag("MuteInstrumentSounds")
			if GYM then
				pcall(function()
					GYM:FireServer("stop")
				end)
			end
			esp_clear()
			note("stopped")
		end,
	},
	reload = {
		label = "Reload config",
		kind = "action",
		run = function()
			if reload_fn then
				reload_fn()
			end
		end,
	},
	unload = {
		label = "Unload panel",
		kind = "action",
		run = function()
			S.squat = false
			S.fart = false
			S.flight_access = false
			S.no_shadows = false
			S.drunk = 0
			release_flag("FlightEnabled")
			release_flag("DisableShadows")
			release_flag("Intoxication")
			release_flag("MuteMusic")
			release_flag("MuteWeather")
			release_flag("MuteEmoteSounds")
			release_flag("MuteToolSounds")
			release_flag("MutePetSounds")
			release_flag("MuteInstrumentSounds")
			fly_stop()
			esp_clear()
			if getgenv then
				getgenv().anon_panel_loaded = false
				getgenv().anon_panel_nodes = nil
			end
			local g = lp:FindFirstChild("PlayerGui")
			local gui = g and g:FindFirstChild("AnonPanel")
			if gui then
				gui:Destroy()
			end
		end,
	},
}

-- =========================================================================
-- config
-- =========================================================================

local BUILTIN = {
	title = "GENERIC",
	rows = {
		{
			group = "MOVEMENT",
			items = {
				"fly", "fly_speed", "speed_val", "speed",
				"jump_val", "noclip", "god", "health_hold", "afk",
			},
		},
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
}

-- same two game layouts live inside this file, so a rejoin always rebuilds
-- the right tree even if every config file on disk is gone.
local EMBEDDED = {
	default = BUILTIN,
	games = {
		["94479384469367"] = {
			title = "SHELDON",
			rows = {
				{
					group = "MOVEMENT",
					items = {
						"fly", "fly_speed", "speed_val", "speed",
						"jump_val", "noclip", "god", "health_hold", "afk",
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
		["134649509355224"] = {
			title = "SNIPE FOR ANIMALS",
			rows = {
				{ group = "MOVE", items = { "fly", "speed", "noclip", "god", "afk" } },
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
		["12673840215"] = {
			title = "REALISTIC HOOD",
			rows = {
				{ group = "COMBAT", items = { "aim", "aim_fire", "aim_fov", "aim_speed", "aim_los", "aim_hold", "aim_part" } },
				{ group = "ESP", items = { "esp_players", "esp_clear" } },
				{ group = "MOVE", items = { "speed_val", "fly", "speed", "noclip", "god", "afk" } },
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
		["134689611039242"] = {
			title = "SHOOT POOP",
			rows = {
				{ group = "MOVE", items = { "fly", "speed", "noclip", "god", "afk" } },
				{ group = "ESP", items = { "esp_mobs", "esp_bags", "esp_players", "esp_clear" } },
				{ group = "TELEPORT", items = { { group = "Player", source = "players" }, "tp_gym" } },
				{ group = "FARM", items = { "squat", "fart" } },
				{ group = "SYSTEM", items = { "stop_all", "reload", "unload" } },
			},
		},
	},
}

local BOM = string.char(239, 187, 191)

local function try_chunk(path)
	local ok, src = pcall(readfile, path)
	if not ok or type(src) ~= "string" or #src <= 20 then
		return nil
	end
	src = src:gsub("^" .. BOM, "")
	local loader = loadstring or load
	local ok2, chunk = pcall(loader, src, "@" .. tostring(path))
	if not ok2 or type(chunk) ~= "function" then
		say("config parse " .. path .. ": " .. tostring(chunk))
		return nil
	end
	local ok3, tbl = pcall(chunk)
	if not ok3 or type(tbl) ~= "table" then
		say("config error " .. path .. ": " .. tostring(tbl))
		return nil
	end
	return tbl
end

local function load_config()
	if getgenv and getgenv().anon_panel_force_embedded then
		return EMBEDDED, "embedded (forced)"
	end
	if type(readfile) ~= "function" then
		return EMBEDDED, "embedded (no readfile)"
	end
	-- master config wins
	for _, root in ipairs(CONFIG_ROOTS) do
		local path = join_path(root, "panel_config.lua")
		local tbl = try_chunk(path)
		if tbl then
			if tbl.rows then
				return { games = { [tostring(game.PlaceId)] = tbl } }, path
			end
			if tbl.games or tbl.default then
				return tbl, path
			end
		end
	end
	-- per-game backup next
	local place = tostring(game.PlaceId)
	local game_file = GAME_FILES[place]
	if game_file then
		for _, root in ipairs(CONFIG_ROOTS) do
			local path = join_path(root, game_file)
			local tbl = try_chunk(path)
			if tbl and tbl.rows then
				return { games = { [place] = tbl } }, path
			end
		end
	end
	return EMBEDDED, "embedded"
end

local function section_from(cfg)
	if type(cfg) ~= "table" then
		return BUILTIN
	end
	local sec
	local by_place = cfg.games and cfg.games[tostring(game.PlaceId)]
	if type(by_place) == "table" then
		sec = by_place
	elseif type(cfg.default) == "table" then
		sec = cfg.default
	else
		if type(cfg.games) == "table" then
			say("config has no section for place " .. tostring(game.PlaceId) .. " -- falling back")
		end
		sec = BUILTIN
	end
	-- top-level `keys`, `theme` and `ui` are the global defaults; a section can
	-- override any of them by declaring its own.
	if type(cfg.keys) == "table" and type(sec.keys) ~= "table" and type(sec.key) ~= "string" then
		local copy = {}
		for i, v in ipairs(cfg.keys) do
			copy[i] = v
		end
		sec.keys = copy
	end
	if type(cfg.fly_key) == "string" and type(sec.fly_key) ~= "string" then
		sec.fly_key = cfg.fly_key
	end
	if type(cfg.theme) == "table" and type(sec.theme) ~= "table" then
		local copy = {}
		for k, v in pairs(cfg.theme) do
			copy[k] = v
		end
		sec.theme = copy
	end
	if type(cfg.ui) == "table" and type(sec.ui) ~= "table" then
		local copy = {}
		for k, v in pairs(cfg.ui) do
			copy[k] = v
		end
		sec.ui = copy
	end
	-- combat whitelist: top-level entries first, then the section's own. kept on
	-- `wl` (not `sec.whitelist`) so repeated section_from calls do not stack.
	local merged = {}
	if type(cfg.whitelist) == "table" then
		for _, v in ipairs(cfg.whitelist) do
			merged[#merged + 1] = v
		end
	end
	if type(sec.whitelist) == "table" then
		for _, v in ipairs(sec.whitelist) do
			merged[#merged + 1] = v
		end
	end
	sec.wl = merged
	return sec
end

-- =========================================================================
-- dynamic child lists
-- =========================================================================
local function player_children()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local p = plr
			out[#out + 1] = {
				label = p.Name,
				key = "go_player_" .. tostring(p.UserId),
				kind = "action",
				fn = function()
					tp_to_player(p)
					note("tp " .. p.Name)
				end,
			}
		end
	end
	if #out == 0 then
		out[1] = { label = "(nobody else here)", kind = "action", fn = function() end }
	end
	return out
end

local function zone_children()
	local out = {}
	local n = 0
	for _, child in ipairs(workspace:GetChildren()) do
		if (child:IsA("Model") or child:IsA("BasePart")) and child.Name ~= "Camera" and child.Name ~= "Terrain" then
			n += 1
			if n > 24 then
				break
			end
			local c = child
			out[#out + 1] = {
				label = c.Name,
				key = "zone_" .. tostring(n) .. "_" .. c.Name,
				kind = "action",
				fn = function()
					tp_model(c)
					note("tp " .. c.Name)
				end,
			}
		end
	end
	if #out == 0 then
		out[1] = { label = "(nothing named)", kind = "action", fn = function() end }
	end
	return out
end

-- per-player target menu: go to / yank / jail / nuke
local function target_fire(remote_name, plr)
	local remote = RS:FindFirstChild(remote_name)
	if not remote then
		note(remote_name .. ": missing")
		return
	end
	local ok, a, b = pcall(function()
		return remote:InvokeServer("Fire", plr.UserId)
	end)
	local extra = ""
	if a == false then
		local price = remote:GetAttribute("Price")
		if price ~= nil then
			extra = "  [price " .. tostring(price) .. "]"
		end
	end
	note(remote_name .. " " .. plr.Name .. ": " .. tostring(ok and a or "err") .. (b ~= nil and (" | " .. tostring(b)) or "") .. extra)
end

local function yank_player(plr)
	local remote = RS:FindFirstChild("PlayerFling")
	if not remote then
		note("fling: missing")
		return
	end
	local me = root()
	if not me then
		return
	end
	local tries = 0
	for _ = 1, 6 do
		local c = plr.Character
		local tr = c and c:FindFirstChild("HumanoidRootPart")
		if not tr then
			break
		end
		local dir = me.Position - tr.Position
		dir = Vector3.new(dir.X, 0, dir.Z)
		if dir.Magnitude < 2 then
			break
		end
		dir = dir.Unit
		pcall(function()
			remote:FireServer("Hit", plr, dir.X * 150, 80, dir.Z * 150)
		end)
		tries += 1
		task.wait(0.25)
	end
	note("yanked " .. plr.Name .. " x" .. tries)
end

local function player_target_children(plr)
	local p = plr
	return {
		{
			label = WL.has(p) and "Whitelisted -- click to remove" or "Add to combat whitelist",
			kind = "action",
			fn = function()
				if WL.has(p) then
					WL.remove(p)
					note("whitelist -" .. p.Name)
				else
					WL.add(p)
					note("whitelist +" .. p.Name)
				end
			end,
		},
		{
			label = "Go to",
			kind = "action",
			fn = function()
				tp_to_player(p)
				note("went to " .. p.Name)
			end,
		},
		{
			label = "Fling (nudge)",
			kind = "action",
			fn = function()
				yank_player(p)
			end,
		},
		{
			label = "Jail",
			kind = "action",
			fn = function()
				target_fire("PlayerJailRemote", p)
			end,
		},
		{
			label = "Nuke",
			kind = "action",
			fn = function()
				target_fire("PlayerNukeRemote", p)
			end,
		},
	}
end

local function players_targets()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			out[#out + 1] = {
				label = plr.Name,
				key = "target_" .. tostring(plr.UserId),
				kind = "group",
				children = player_target_children(plr),
			}
		end
	end
	if #out == 0 then
		out[1] = { label = "(nobody else here)", kind = "action", fn = function() end }
	end
	return out
end

-- live roster for the whitelist: every user in the server, tap to add or drop.
-- a name that starts with "x" is on the list; "+" adds.
local function players_whitelist()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local p = plr
			local on = WL.has(p)
			out[#out + 1] = {
				label = (on and "x  " or "+  ") .. p.Name,
				key = "wl_" .. tostring(p.UserId),
				kind = "action",
				fn = function()
					if WL.has(p) then
						WL.remove(p)
						note("whitelist -" .. p.Name)
					else
						WL.add(p)
						note("whitelist +" .. p.Name)
					end
				end,
			}
		end
	end
	if #out == 0 then
		out[1] = { label = "(nobody else here)", kind = "action", fn = function() end }
	end
	return out
end

-- =========================================================================
-- build nodes from config
-- =========================================================================
local function build_nodes(list)
	local out = {}
	for _, item in ipairs(list or {}) do
		if type(item) == "string" then
			local a = ACTIONS[item]
			if a then
				out[#out + 1] = {
					label = a.label,
					kind = a.kind,
					get = a.get,
					set = a.set,
					fn = a.run,
					min = a.min,
					max = a.max,
					step = a.step,
					suffix = a.suffix,
					options = a.options,
					hint = a.hint,
					icon = a.icon,
				}
			else
				say("unknown action: " .. item)
			end
		elseif type(item) == "table" then
			if item.group then
				local kids
				if item.source == "players" then
					kids = player_children
				elseif item.source == "zones" then
					kids = zone_children
				elseif item.source == "players_targets" then
					kids = players_targets
				elseif item.source == "players_whitelist" then
					kids = players_whitelist
				else
					kids = build_nodes(item.items)
				end
				out[#out + 1] = {
					label = item.group,
					kind = "group",
					children = kids,
					icon = item.icon,
					open = item.open,
				}
			elseif item.action then
				local a = ACTIONS[item.action]
				if a then
					out[#out + 1] = { label = item.label or a.label, kind = "action", fn = a.run, hint = item.hint or a.hint }
				end
			elseif item.toggle then
				local a = ACTIONS[item.toggle]
				if a then
					out[#out + 1] = { label = item.label or a.label, kind = "toggle", get = a.get, set = a.set, hint = item.hint or a.hint }
				end
			elseif item.slider then
				local a = ACTIONS[item.slider]
				if a then
					out[#out + 1] = {
						label = item.label or a.label,
						kind = "slider",
						get = a.get,
						set = a.set,
						min = item.min or a.min,
						max = item.max or a.max,
						step = item.step or a.step,
						suffix = item.suffix or a.suffix,
					}
				end
			elseif item.choice then
				local a = ACTIONS[item.choice]
				if a then
					out[#out + 1] = {
						label = item.label or a.label,
						kind = "choice",
						get = a.get,
						set = a.set,
						options = item.options or a.options,
					}
				end
			elseif item.label then
				out[#out + 1] = { label = item.label, kind = "text", hint = item.hint }
			end
		end
	end
	return out
end

-- =========================================================================
-- ui
-- =========================================================================
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local pg = lp:WaitForChild("PlayerGui")
local oldgui = pg:FindFirstChild("AnonPanel")
if oldgui then
	oldgui:Destroy()
end

local STATE_FILE = "anon_panel_state2.json"

-- newest fonts when the client has them, Gotham otherwise
local F_MAIN, F_BOLD, F_MONO = Enum.Font.GothamMedium, Enum.Font.GothamBold, Enum.Font.Code
pcall(function()
	if Enum.Font.BuilderSansMedium then
		F_MAIN = Enum.Font.BuilderSansMedium
		F_BOLD = Enum.Font.BuilderSansBold
		F_MONO = Enum.Font.RobotoMono
	end
end)

local P = {
	accent = Color3.fromRGB(104, 238, 176),
	accent2 = Color3.fromRGB(114, 158, 255),
	bg = Color3.fromRGB(12, 14, 20),
	panel = Color3.fromRGB(18, 21, 28),
	card = Color3.fromRGB(28, 32, 43),
	card_hi = Color3.fromRGB(50, 58, 76),
	switch_off = Color3.fromRGB(40, 46, 60),
	text = Color3.fromRGB(242, 246, 253),
	dim = Color3.fromRGB(152, 161, 182),
	line = Color3.fromRGB(48, 55, 71),
	rail = Color3.fromRGB(38, 44, 58),
	danger = Color3.fromRGB(255, 106, 122),
	hover = Color3.fromRGB(35, 41, 54),
	amber = Color3.fromRGB(255, 190, 92),
}

local UI = { width = 432, height = 664, scale = 1, x = 28, y = 24 }

local expanded = {}
local pending_open = {}
local ui_ready_at = os.clock() + 0.7
local minimized = false
local nodes = {}
local rendered = {}
local filter = ""
local dragging_slider = nil

local function hexcolor(s, fallback)
	if type(s) ~= "string" then
		return fallback
	end
	s = s:gsub("#", "")
	if #s ~= 6 then
		return fallback
	end
	local n = tonumber(s, 16)
	if not n then
		return fallback
	end
	return Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

local function mix(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

local function apply_look(sec)
	if type(sec) ~= "table" then
		return
	end
	local th = sec.theme
	if type(th) == "table" then
		P.accent = hexcolor(th.accent, P.accent)
		P.accent2 = hexcolor(th.accent2, P.accent2)
		P.bg = hexcolor(th.bg, P.bg)
		P.card = hexcolor(th.card, P.card)
		P.text = hexcolor(th.text, P.text)
		P.dim = hexcolor(th.dim, P.dim)
		P.line = hexcolor(th.line, P.line)
		P.rail = hexcolor(th.rail, P.line)
	end
	local u = sec.ui
	if type(u) == "table" then
		UI.width = tonumber(u.width) or UI.width
		UI.height = tonumber(u.height) or UI.height
		UI.scale = tonumber(u.scale) or UI.scale
		UI.y = tonumber(u.y) or UI.y
		-- x = "right" parks the panel opposite Roblox chat. CoreGui always paints
		-- over PlayerGui, so a top-left default sits under the chat log.
		if u.x == "right" then
			UI.right = true
		elseif u.x == "center" then
			UI.right = false
			UI.center = true
		else
			UI.right = false
			UI.x = tonumber(u.x) or UI.x
		end
	end
end

local function place_window()
	local cam = workspace.CurrentCamera
	local vx = cam and cam.ViewportSize.X or 1280
	local vy = cam and cam.ViewportSize.Y or 720
	if UI.right then
		UI.x = math.max(12, vx - UI.width - 24)
	elseif UI.center then
		UI.x = math.max(12, (vx - UI.width) * 0.5)
	end
	UI.x = math.clamp(UI.x, 0, math.max(0, vx - UI.width))
	UI.y = math.clamp(UI.y, 0, math.max(0, vy - 60))
end

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function round(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
	return c
end

local function edge(inst, color, alpha)
	local s = Instance.new("UIStroke")
	s.Color = color or P.line
	s.Transparency = alpha or 0.4
	s.Thickness = 1
	s.Parent = inst
	return s
end

local function glide(inst, props, time)
	local info = TweenInfo.new(time or 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local t = TweenService:Create(inst, info, props)
	t:Play()
	return t
end

local function save_state()
	if type(writefile) ~= "function" then
		return
	end
	local payload = {
		x = UI.x, y = UI.y, width = UI.width, height = UI.height,
		scale = UI.scale, expanded = expanded, key = KEY_LABEL,
	}
	pcall(function()
		writefile(STATE_FILE, HttpService:JSONEncode(payload))
	end)
end

local function load_state()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return
	end
	local ok, raw = pcall(function()
		if isfile(STATE_FILE) then
			return readfile(STATE_FILE)
		end
		return nil
	end)
	if not ok or type(raw) ~= "string" or #raw < 2 then
		return
	end
	local dec_ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not dec_ok or type(data) ~= "table" then
		return
	end
	if not UI.right and not UI.center then
		UI.x = tonumber(data.x) or UI.x
	end
	UI.y = tonumber(data.y) or UI.y
	UI.width = tonumber(data.width) or UI.width
	UI.height = tonumber(data.height) or UI.height
	UI.scale = tonumber(data.scale) or UI.scale
	if type(data.expanded) == "table" then
		for k, v in pairs(data.expanded) do
			if v == true then
				expanded[k] = true
			end
		end
	end
end

-- ---------------------------------------------------------------- window
local gui = make("ScreenGui", {
	Name = "AnonPanel",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 900,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, pg)

-- window visibility is a preference, not a session detail. the executor env
-- resets on some joins, so the real save is a one-line file.
local function open_state(value)
	local want
	if value == nil then
		local ok, txt = pcall(function()
			return readfile("anon_panel_state.txt")
		end)
		want = (ok and type(txt) == "string" and string.find(txt, "open=1", 1, true) ~= nil) and true or false
	else
		want = value and true or false
		pcall(function()
			writefile("anon_panel_state.txt", want and "open=1" or "open=0")
		end)
	end
	if getgenv then
		getgenv().anon_panel_open = want
	end
	return want
end

local shadow = make("Frame", {
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.72,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(UI.x - 10, UI.y - 8),
	Size = UDim2.fromOffset(UI.width + 20, UI.height + 22),
	ZIndex = 0,
}, gui)
round(shadow, 26)

local frame = make("Frame", {
	Name = "Window",
	BackgroundColor3 = P.bg,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(UI.x, UI.y),
	Size = UDim2.fromOffset(UI.width, UI.height),
	ClipsDescendants = true,
	ZIndex = 1,
}, gui)
round(frame, 16)
-- closed on load unless the last session left it open. the save lives in the
-- executor env, which survives rejoins, so the window follows you between games.
frame.Visible = false
shadow.Visible = false
local frame_stroke = edge(frame, P.line, 0.25)
frame_stroke.Thickness = 1

-- a faint top-light and bottom-cool gradient stops the window reading as one
-- flat rectangle without adding another visible frame
local bg_grad = Instance.new("UIGradient")
bg_grad.Rotation = 90
bg_grad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, mix(P.bg, P.text, 0.04)),
	ColorSequenceKeypoint.new(0.45, P.bg),
	ColorSequenceKeypoint.new(1, mix(P.bg, P.accent2, 0.03)),
})
bg_grad.Parent = frame

local glint = make("Frame", {
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.93,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, 1),
	ZIndex = 3,
}, frame)

local scale_obj = Instance.new("UIScale")
scale_obj.Scale = UI.scale
scale_obj.Parent = frame

local HEADER_H = 68
local sheen = make("Frame", {
	BackgroundColor3 = P.accent,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 20, 0, HEADER_H - 1),
	Size = UDim2.new(1, -40, 0, 1),
	ZIndex = 5,
}, frame)
local sheenGrad = Instance.new("UIGradient")
sheenGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, P.accent),
	ColorSequenceKeypoint.new(0.5, P.accent2),
	ColorSequenceKeypoint.new(1, P.accent),
})
sheenGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.38),
	NumberSequenceKeypoint.new(1, 1),
})
sheenGrad.Parent = sheen

local header = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, HEADER_H),
	ZIndex = 2,
}, frame)

local brand = make("Frame", {
	BackgroundColor3 = mix(P.card_hi, P.accent, 0.16),
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(16, 16),
	Size = UDim2.fromOffset(28, 28),
	ZIndex = 4,
}, header)
round(brand, 9)
local brand_stroke = edge(brand, P.accent, 0.72)

local brand_t = make("TextLabel", {
	BackgroundTransparency = 1,
	Font = F_BOLD,
	TextSize = 14,
	TextColor3 = P.accent,
	Text = "A",
	Size = UDim2.new(1, 0, 1, -1),
	ZIndex = 5,
}, brand)

local title = make("TextLabel", {
	BackgroundTransparency = 1,
	Font = F_BOLD,
	TextSize = 16,
	TextColor3 = P.text,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "PANEL",
	TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(54, 12),
	Size = UDim2.new(1, -176, 0, 20),
	ZIndex = 4,
}, header)

local subtitle = make("TextLabel", {
	BackgroundTransparency = 1,
	Font = F_MAIN,
	TextSize = 10,
	TextColor3 = P.dim,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
	TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(54, 33),
	Size = UDim2.new(1, -176, 0, 14),
	ZIndex = 4,
}, header)

local function chip(text, color)
	local w = math.max(30, #tostring(text) * 6 + 14)
	local c = make("Frame", {
		BackgroundColor3 = mix(P.card_hi, color, 0.10),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 44),
		Size = UDim2.fromOffset(w, 18),
		ZIndex = 5,
	}, header)
	round(c, 6)
	local s = edge(c, color, 0.8)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = F_MONO,
		TextSize = 9,
		TextColor3 = color,
		Text = text,
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 6,
	}, c)
	return c, t, s
end

local build_chip, build_chip_text, build_stroke = chip(BUILD, P.dim)
build_chip.Position = UDim2.new(1, -68, 0, 16)
local key_chip, key_chip_text, key_stroke = chip(KEY_LABEL, P.accent)
key_chip.Position = UDim2.new(1, -(74 + build_chip.Size.X.Offset), 0, 16)

local function icon_button(text, x, color)
	local b = make("TextButton", {
		BackgroundColor3 = P.card_hi,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = F_BOLD,
		TextSize = 12,
		TextColor3 = color,
		Text = text,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, x, 0, 16),
		Size = UDim2.fromOffset(20, 20),
		ZIndex = 6,
	}, header)
	round(b, 10)
	b.MouseEnter:Connect(function()
		glide(b, { BackgroundTransparency = 0.1 }, 0.1)
	end)
	b.MouseLeave:Connect(function()
		glide(b, { BackgroundTransparency = 0.35 }, 0.14)
	end)
	return b
end

local min_btn = icon_button("-", -42, P.dim)
local close_btn = icon_button("x", -16, P.danger)

local searchWrap = make("Frame", {
	BackgroundColor3 = P.panel,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(14, HEADER_H + 10),
	Size = UDim2.new(1, -28, 0, 34),
	ZIndex = 2,
}, frame)
round(searchWrap, 10)
local searchStroke = edge(searchWrap, P.line, 0.6)

local searchBox = make("TextBox", {
	BackgroundTransparency = 1,
	Font = F_MAIN,
	TextSize = 12,
	TextColor3 = P.text,
	PlaceholderText = "Search actions, toggles, players",
	PlaceholderColor3 = P.dim,
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
	Position = UDim2.fromOffset(32, 0),
	Size = UDim2.new(1, -66, 1, 0),
	ZIndex = 3,
}, searchWrap)

local magnet = make("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(13, 12),
	Size = UDim2.fromOffset(9, 9),
	ZIndex = 3,
}, searchWrap)
round(magnet, 99)
local magnet_stroke = Instance.new("UIStroke")
magnet_stroke.Color = P.dim
magnet_stroke.Thickness = 1.4
magnet_stroke.Parent = magnet
local magnet_handle = make("Frame", {
	BackgroundColor3 = P.dim,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(8, 8),
	Size = UDim2.fromOffset(2, 6),
	Rotation = -45,
	ZIndex = 3,
}, magnet)
round(magnet_handle, 99)

local slash = make("TextLabel", {
	BackgroundColor3 = P.card_hi,
	BackgroundTransparency = 0.4,
	Font = F_MONO,
	TextSize = 9,
	TextColor3 = P.dim,
	Text = "/",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -9, 0.5, 0),
	Size = UDim2.fromOffset(16, 16),
	ZIndex = 3,
}, searchWrap)
round(slash, 5)

local scroll = make("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(0, HEADER_H + 54),
	Size = UDim2.new(1, 0, 1, -(HEADER_H + 54) - 50),
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = mix(P.line, P.dim, 0.35),
	ScrollBarImageTransparency = 0.58,
	CanvasSize = UDim2.fromOffset(0, 0),
	ZIndex = 2,
}, frame)

local list = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -28, 0, 0),
	Position = UDim2.fromOffset(14, 0),
	ZIndex = 2,
}, scroll)

local FOOT_H = 48
local footerWrap = make("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 0, 1, -FOOT_H),
	Size = UDim2.new(1, 0, 0, FOOT_H),
	ZIndex = 3,
}, frame)

local footer_line = make("Frame", {
	BackgroundColor3 = P.line,
	BorderSizePixel = 0,
	Size = UDim2.new(1, -28, 0, 1),
	Position = UDim2.fromOffset(14, 0),
	ZIndex = 4,
}, footerWrap)

local dot_glow = make("Frame", {
	BackgroundColor3 = P.accent,
	BackgroundTransparency = 0.82,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(12, 17),
	Size = UDim2.fromOffset(14, 14),
	ZIndex = 3,
}, footerWrap)
round(dot_glow, 99)

local footer_dot = make("Frame", {
	BackgroundColor3 = P.accent,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(16, 21),
	Size = UDim2.fromOffset(6, 6),
	ZIndex = 4,
}, footerWrap)
round(footer_dot, 99)

local footer = make("TextLabel", {
	BackgroundTransparency = 1,
	Font = F_MONO,
	TextSize = 10,
	TextColor3 = P.dim,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(32, 0),
	Size = UDim2.new(1, -184, 1, 0),
	Text = "ready",
	ZIndex = 4,
}, footerWrap)

local last_result = make("TextLabel", {
	BackgroundTransparency = 1,
	Font = F_MONO,
	TextSize = 9,
	TextColor3 = mix(P.accent, P.text, 0.3),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.new(1, -158, 0, 0),
	Size = UDim2.fromOffset(146, FOOT_H),
	Text = "",
	ZIndex = 4,
}, footerWrap)

-- fov ring
local fov_ring = make("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(0, 0),
	Visible = false,
	ZIndex = 60,
}, gui)
local ring_stroke = Instance.new("UIStroke")
ring_stroke.Color = P.accent
ring_stroke.Thickness = 1
ring_stroke.Transparency = 0.6
ring_stroke.Parent = fov_ring
round(fov_ring, 9999)

-- toasts
local toastHolder = make("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(UI.x, UI.y + UI.height + 8),
	Size = UDim2.fromOffset(UI.width, 0),
	ZIndex = 10,
}, gui)

local function toast(msg, danger)
	local card = make("Frame", {
		BackgroundColor3 = mix(P.panel, danger and P.danger or P.accent, 0.1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 1, 0),
		ZIndex = 11,
	}, toastHolder)
	round(card, 10)
	edge(card, danger and P.danger or P.accent, 0.75)

	make("Frame", {
		BackgroundColor3 = danger and P.danger or P.accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.fromOffset(2, 14),
		ZIndex = 12,
	}, card)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Font = F_MAIN,
		TextSize = 11,
		TextColor3 = P.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = tostring(msg),
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -20, 1, 0),
		ZIndex = 12,
	}, card)
	glide(card, { BackgroundTransparency = 0.03, Position = UDim2.new(0, 0, 1, -34) }, 0.16)
	task.delay(2.6, function()
		if card.Parent then
			glide(card, { BackgroundTransparency = 1 }, 0.28)
			task.wait(0.3)
			card:Destroy()
		end
	end)
end

-- fly toggle is shared by the panel row and the hotkey, so it lives here where
-- toast exists. both closures point at this same local.
fly_toggle = function()
	if S.fly or S.fly_want then
		fly_stop()
		toast("fly off")
		return
	end
	if fly_start() then
		toast("fly on -- " .. tostring(S.fly_key.Name) .. " to land")
	else
		S.fly_want = true
		toast("fly armed -- starts on spawn")
	end
end

-- ---------------------------------------------------------------- widgets
local ROW = 38
local HEAD = 40

local function paint_switch(track, knob, on, stroke)
	glide(track, {
		BackgroundColor3 = on and P.accent or P.switch_off,
		BackgroundTransparency = on and 0 or 0.12,
	}, 0.12)
	glide(knob, {
		Position = on and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2),
		BackgroundColor3 = on and Color3.new(1, 1, 1) or mix(P.dim, P.card, 0.15),
	}, 0.15)
	if stroke then
		glide(stroke, {
			Transparency = on and 0.25 or 0.62,
			Color = on and P.accent or P.line,
		}, 0.12)
	end
end

local function new_switch(parent)
	local track = make("Frame", {
		BackgroundColor3 = P.switch_off,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(38, 20),
		ZIndex = 6,
	}, parent)
	round(track, 99)
	local track_stroke = edge(track, P.line, 0.62)
	local knob = make("Frame", {
		BackgroundColor3 = P.dim,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(16, 16),
		ZIndex = 7,
	}, track)
	round(knob, 99)
	return track, knob, track_stroke
end

local function divider(parent, y, inset)
	make("Frame", {
		BackgroundColor3 = P.line,
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(inset or 12, y),
		Size = UDim2.new(1, -(inset or 12) * 2, 0, 1),
		ZIndex = 8,
	}, parent)
end

local function hover_row(btn)
	btn.MouseEnter:Connect(function()
		glide(btn, { BackgroundTransparency = 0.04 }, 0.1)
	end)
	btn.MouseLeave:Connect(function()
		glide(btn, { BackgroundTransparency = 1 }, 0.15)
	end)
end

-- rows sit inset from the card edge so the hover pill reads as a pill, not a
-- slab touching both borders
local function text_row(parent, y, label, indent)
	local x = (indent or 0) + 6
	local btn = make("TextButton", {
		BackgroundColor3 = P.hover,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.new(1, -(x + 6), 0, ROW),
		ZIndex = 4,
	}, parent)
	round(btn, 8)
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = F_MAIN,
		TextSize = 12,
		TextColor3 = P.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = tostring(label),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -96, 1, 0),
		ZIndex = 5,
	}, btn)
	return btn, t
end

-- ---------------------------------------------------------------- rebuild
local function child_nodes(node)
	if type(node.children) == "function" then
		local ok, out = pcall(node.children)
		return (ok and out) or {}
	end
	return node.children or {}
end

local function matches(node, needle)
	if needle == "" then
		return true
	end
	return tostring(node.label or ""):lower():find(needle, 1, true) ~= nil
end

local function rebuild()
	for _, rec in ipairs(rendered) do
		if rec.root and rec.root.Parent then
			rec.root:Destroy()
		end
	end
	rendered = {}

	local y = 0
	local shown = 0
	local needle = filter:lower()

	local function label_matches(node)
		if needle == "" then
			return true
		end
		return tostring(node.label or ""):lower():find(needle, 1, true) ~= nil
	end

	local function subtree_matches(node)
		if label_matches(node) then
			return true
		end
		for _, kid in ipairs(child_nodes(node)) do
			if subtree_matches(kid) then
				return true
			end
		end
		return false
	end

	local function group_header(card, label, open, count, gy, height, x)
		local head = make("TextButton", {
			BackgroundColor3 = P.hover,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(x, gy),
			Size = UDim2.new(1, -(x + 6), 0, height),
			ZIndex = 4,
		}, card)
		round(head, 8)

		make("TextLabel", {
			BackgroundTransparency = 1,
			Font = F_BOLD,
			TextSize = 12,
			TextColor3 = open and P.accent or P.dim,
			Text = ">",
			Rotation = open and 90 or 0,
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.fromOffset(12, height),
			ZIndex = 5,
		}, head)

		make("TextLabel", {
			BackgroundTransparency = 1,
			Font = F_BOLD,
			TextSize = 11,
			TextColor3 = open and P.text or mix(P.text, P.dim, 0.3),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = string.upper(tostring(label)),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(24, 0),
			Size = UDim2.new(1, -66, 1, 0),
			ZIndex = 5,
		}, head)

		local pill = make("Frame", {
			BackgroundColor3 = P.card_hi,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(22, 16),
			ZIndex = 5,
		}, head)
		round(pill, 5)
		make("TextLabel", {
			BackgroundTransparency = 1,
			Font = F_MONO,
			TextSize = 9,
			TextColor3 = P.dim,
			Text = tostring(count),
			Size = UDim2.new(1, 0, 1, 0),
			ZIndex = 6,
		}, pill)

		if open then
			-- quiet accent rule under an expanded group: reads as "this one is open"
			-- without adding another box
			make("Frame", {
				BackgroundColor3 = P.accent,
				BackgroundTransparency = 0.62,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 10, 1, -1),
				Size = UDim2.new(1, -20, 0, 1),
				ZIndex = 5,
			}, head)
		end

		hover_row(head)
		return head
	end

	-- renders one node's children into an existing card, returns consumed height
	local function render_into(cards, items, start_y, indent)
		local cy = start_y
		local x = indent + 6
		for i, node in ipairs(items) do
			local kids = child_nodes(node)
			node.kids = kids
			local is_group = node.kind == "group"
			local visible = needle == ""
				or (is_group and subtree_matches(node))
				or (not is_group and label_matches(node))

			if visible then
				if is_group then
					local key = node.key or (tostring(indent) .. "/" .. tostring(node.label))
					node.key = key
					local open = expanded[key] or node.open or (needle ~= "" and subtree_matches(node))

					local head = group_header(cards, node.label, open, #kids, cy, ROW, x)
					head.MouseButton1Down:Connect(function()
						expanded[key] = not open
						pending_open[key] = expanded[key] and true or nil
						save_state()
						rebuild()
					end)

					rendered[#rendered + 1] = { root = head, node = node }
					cy += ROW
					shown += 1

					if open then
						cy += render_into(cards, kids, cy, indent + 10)
					end
				elseif node.kind == "toggle" then
					local row = text_row(cards, cy, node.label, indent)
					local track, knob, track_stroke = new_switch(row)
					local ok, on = pcall(node.get)
					paint_switch(track, knob, ok and on == true, track_stroke)

					hover_row(row)
					row.MouseButton1Down:Connect(function()
						local good, err = pcall(node.set)
						if not good then
							toast("error " .. tostring(err), true)
							return
						end
						local fine, now = pcall(node.get)
						paint_switch(track, knob, fine and now == true, track_stroke)
					end)

					rendered[#rendered + 1] = { root = row, node = node, switch = track, knob = knob, stroke = track_stroke }
					cy += ROW
					shown += 1
				elseif node.kind == "slider" then
					local row = make("TextButton", {
						BackgroundColor3 = P.hover,
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						AutoButtonColor = false,
						Text = "",
						Position = UDim2.fromOffset(x, cy),
						Size = UDim2.new(1, -(x + 6), 0, 54),
						ZIndex = 4,
					}, cards)
					round(row, 8)
					hover_row(row)

					make("TextLabel", {
						BackgroundTransparency = 1,
						Font = F_MAIN,
						TextSize = 12,
						TextColor3 = P.text,
						TextXAlignment = Enum.TextXAlignment.Left,
						Text = tostring(node.label),
						TextTruncate = Enum.TextTruncate.AtEnd,
						Position = UDim2.fromOffset(10, 4),
						Size = UDim2.new(1, -110, 0, 20),
						ZIndex = 5,
					}, row)

					local value_pill = make("Frame", {
						BackgroundColor3 = P.card_hi,
						BackgroundTransparency = 0.5,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.new(1, -10, 0, 4),
						Size = UDim2.fromOffset(62, 20),
						ZIndex = 5,
					}, row)
					round(value_pill, 6)
					local value = make("TextLabel", {
						BackgroundTransparency = 1,
						Font = F_MONO,
						TextSize = 10,
						TextColor3 = P.accent,
						TextXAlignment = Enum.TextXAlignment.Center,
						Size = UDim2.new(1, 0, 1, 0),
						ZIndex = 6,
					}, value_pill)

					local track = make("Frame", {
						BackgroundColor3 = P.rail,
						BorderSizePixel = 0,
						Position = UDim2.fromOffset(10, 36),
						Size = UDim2.new(1, -20, 0, 6),
						ZIndex = 5,
					}, row)
					round(track, 99)

					local fill = make("Frame", {
						BackgroundColor3 = P.accent,
						BorderSizePixel = 0,
						Size = UDim2.new(0, 0, 1, 0),
						ZIndex = 7,
					}, track)
					round(fill, 99)
					local fill_grad = Instance.new("UIGradient")
					fill_grad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, P.accent),
						ColorSequenceKeypoint.new(1, P.accent2),
					})
					fill_grad.Parent = fill

					local thumb = make("Frame", {
						BackgroundColor3 = Color3.new(1, 1, 1),
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new(0, 0, 0.5, 0),
						Size = UDim2.fromOffset(13, 13),
						ZIndex = 9,
					}, track)
					round(thumb, 99)
					edge(thumb, P.bg, 0.4)

					local halo = make("Frame", {
						BackgroundColor3 = P.accent,
						BackgroundTransparency = 0.75,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new(0, 0, 0.5, 0),
						Size = UDim2.fromOffset(22, 22),
						ZIndex = 8,
					}, track)
					round(halo, 99)

					local lo = tonumber(node.min) or 0
					local hi = tonumber(node.max) or 100
					local step = tonumber(node.step) or 1
					local span = math.max(0.0001, hi - lo)
					local decimals = step >= 1 and 0 or (step >= 0.1 and 1 or 2)

					local function refresh()
						local ok, v = pcall(node.get)
						v = ok and tonumber(v) or lo
						if not v then
							v = lo
						end
						local alpha = math.clamp((v - lo) / span, 0, 1)
						fill.Size = UDim2.new(alpha, 0, 1, 0)
						thumb.Position = UDim2.new(alpha, 0, 0.5, 0)
						halo.Position = UDim2.new(alpha, 0, 0.5, 0)
						value.Text = string.format("%." .. decimals .. "f", v) .. tostring(node.suffix or "")
					end

					refresh()
					rendered[#rendered + 1] = { root = row, node = node, refresh = refresh }

					local function set_from_x(ax)
						local rel = math.clamp((ax - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
						local raw = lo + span * rel
						if step > 0 then
							raw = math.floor((raw - lo) / step + 0.5) * step + lo
						end
						pcall(node.set, math.clamp(raw, lo, hi))
						refresh()
					end

					track.InputBegan:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							dragging_slider = set_from_x
							set_from_x(UIS:GetMouseLocation().X)
						end
					end)

					cy += 54
					shown += 1
				elseif node.kind == "choice" then
					local row, lab = text_row(cards, cy, node.label, indent)
					lab.Size = UDim2.new(1, -160, 1, 0)

					local pill = make("Frame", {
						BackgroundColor3 = P.panel,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -10, 0, ROW * 0.5),
						Size = UDim2.fromOffset(132, 24),
						ZIndex = 5,
					}, row)
					round(pill, 7)
					edge(pill, P.line, 0.5)

					local value = make("TextLabel", {
						BackgroundTransparency = 1,
						Font = F_MONO,
						TextSize = 10,
						TextColor3 = P.accent,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = Enum.TextXAlignment.Center,
						Position = UDim2.fromOffset(6, 0),
						Size = UDim2.new(1, -12, 1, 0),
						ZIndex = 6,
					}, pill)

					local function refresh()
						local ok, v = pcall(node.get)
						value.Text = tostring(ok and v or "-")
					end
					refresh()
					rendered[#rendered + 1] = { root = row, node = node, refresh = refresh }

					hover_row(row)
					row.MouseButton1Down:Connect(function()
						local opts = node.options or {}
						if #opts == 0 then
							return
						end
						local ok, cur = pcall(node.get)
						local idx = 1
						for i, opt in ipairs(opts) do
							if opt == cur then
								idx = (i % #opts) + 1
								break
							end
						end
						pcall(node.set, opts[idx])
						glide(pill, { BackgroundColor3 = mix(P.panel, P.accent, 0.16) }, 0.1)
						task.delay(0.4, function()
							if pill.Parent then
								glide(pill, { BackgroundColor3 = P.panel }, 0.2)
							end
						end)
						refresh()
					end)

					cy += ROW
					shown += 1
				elseif node.kind == "text" then
					make("TextLabel", {
						BackgroundTransparency = 1,
						Font = F_MAIN,
						TextSize = 10,
						TextColor3 = P.dim,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextWrapped = true,
						Text = tostring(node.label) .. (node.hint and ("  " .. tostring(node.hint)) or ""),
						Position = UDim2.fromOffset(x + 6, cy),
						Size = UDim2.new(1, -(x + 20), 0, 20),
						ZIndex = 4,
					}, cards)
					cy += 22
					shown += 1
				else
					local row = text_row(cards, cy, node.label, indent)
					make("TextLabel", {
						BackgroundTransparency = 1,
						Font = F_BOLD,
						TextSize = 11,
						TextColor3 = mix(P.dim, P.text, 0.18),
						Text = ">",
						TextXAlignment = Enum.TextXAlignment.Right,
						Position = UDim2.new(1, -22, 0, 0),
						Size = UDim2.fromOffset(14, ROW),
						ZIndex = 5,
					}, row)

					hover_row(row)
					row.MouseButton1Down:Connect(function()
						glide(row, { BackgroundColor3 = mix(P.hover, P.accent, 0.22), BackgroundTransparency = 0.1 }, 0.08)
						task.delay(0.18, function()
							if row.Parent then
								glide(row, { BackgroundColor3 = P.hover }, 0.22)
							end
						end)
						local ok, err = pcall(function()
							if node.fn then
								node.fn()
							end
						end)
						if not ok then
							toast("error " .. tostring(err), true)
						end
					end)

					rendered[#rendered + 1] = { root = row, node = node }
					cy += ROW
					shown += 1
				end

				if is_group and node.kind == "group" then
					-- nested groups carry their own spacing
				elseif i < #items and needle == "" then
					divider(cards, cy - 2, x + 10)
				end
			end
		end
		return cy - start_y
	end

	local default_open = next(expanded) == nil
	for _, node in ipairs(nodes) do
		local kids = child_nodes(node)
		node.kids = kids
		local is_group = node.kind == "group"
		local visible = needle == ""
			or (is_group and subtree_matches(node))
			or (not is_group and label_matches(node))

		if visible then
			if is_group then
				local key = node.key or ("root/" .. tostring(node.label))
				node.key = key
				local open = expanded[key] or node.open or (needle ~= "" and subtree_matches(node))
					or (default_open and node == nodes[1])

				local card = make("Frame", {
					BackgroundColor3 = P.card,
					BorderSizePixel = 0,
					Position = UDim2.fromOffset(0, y),
					Size = UDim2.new(1, 0, 0, HEAD),
					ClipsDescendants = true,
					ZIndex = 2,
				}, list)
				round(card, 12)
				edge(card, mix(P.line, P.text, 0.14), 0.32)

				local head = group_header(card, node.label, open, #kids, 0, HEAD, 0)
				head.MouseButton1Down:Connect(function()
					expanded[key] = not open
					pending_open[key] = expanded[key] and true or nil
					save_state()
					rebuild()
				end)

				local height = HEAD
				if open then
					height = HEAD + render_into(card, kids, HEAD + 4, 0) + 6
				end
				card.Size = UDim2.new(1, 0, 0, height)
				if pending_open[key] then
					pending_open[key] = nil
					card.Size = UDim2.new(1, 0, 0, HEAD)
					glide(card, { Size = UDim2.new(1, 0, 0, height) }, 0.18)
				end

				rendered[#rendered + 1] = { root = card, node = node }
				shown += 1
				y += height + 10
			else
				local card = make("Frame", {
					BackgroundColor3 = P.card,
					BorderSizePixel = 0,
					Position = UDim2.fromOffset(0, y),
					Size = UDim2.new(1, 0, 0, ROW),
					ClipsDescendants = true,
					ZIndex = 2,
				}, list)
				round(card, 12)
				edge(card, mix(P.line, P.text, 0.14), 0.32)
				render_into(card, { node }, 0, 0)
				rendered[#rendered + 1] = { root = card, node = node }
				shown += 1
				y += ROW + 10
			end
		end
	end

	if shown == 0 then
		make("TextLabel", {
			BackgroundTransparency = 1,
			Font = F_MAIN,
			TextSize = 11,
			TextColor3 = P.dim,
			Text = "no matches for \"" .. tostring(filter) .. "\"",
			Position = UDim2.fromOffset(0, 30),
			Size = UDim2.new(1, 0, 0, 24),
			ZIndex = 4,
		}, list)
		y = 84
	end

	list.Size = UDim2.new(1, -28, 0, y)
	scroll.CanvasSize = UDim2.fromOffset(0, y + 10)
	if not minimized then
		-- shrink to the content so a closed panel is a compact launcher, not a
		-- tall black slab with four rows at the top
		local want = math.max(300, y + HEADER_H + 54 + 50 + 8)
		want = math.min(UI.height, want)
		frame.Size = UDim2.fromOffset(UI.width, want)
		shadow.Size = UDim2.fromOffset(UI.width + 20, want + 22)
		toastHolder.Position = UDim2.fromOffset(UI.x, UI.y + want + 10)
	end
	if getgenv then
		getgenv().anon_panel_visible = shown
	end
end

local function safe_rebuild()
	local ok, err = pcall(rebuild)
	if not ok then
		toast("render error " .. tostring(err), true)
		say("render error " .. tostring(err))
	end
end

-- ---------------------------------------------------------------- hooks
if getgenv then
	getgenv().anon_panel_debug = function()
		return {
			ver = "1.5.2",
			gen = GEN,
			loaded = getgenv().anon_panel_loaded,
			fly_key = S.fly_key and S.fly_key.Name or "nil",
			fly = S.fly,
			fly_want = S.fly_want,
			cursor = S.cursor,
			perf = S.esp_perf,
			entities = S.esp_entities,
			wl = WL.count(),
		}
	end

	getgenv().anon_wl = {
		add = WL.add,
		remove = WL.remove,
		clear = WL.clear,
		list = WL.list,
		count = WL.count,
		has = WL.has_name,
		check = WL.has,
		file = WL.file,
	}

	getgenv().anon_panel_do = function(id)
		local act = ACTIONS[id]
		if not act then
			return false, "no action " .. tostring(id)
		end
		if act.kind == "toggle" and act.set then
			act.set()
			safe_rebuild()
			return true, "toggle " .. tostring(id)
		elseif act.run then
			act.run()
			safe_rebuild()
			return true, "ran " .. tostring(id)
		end
		return false, "inert " .. tostring(id)
	end

	getgenv().anon_panel_set = function(id, value)
		local act = ACTIONS[id]
		if not act then
			return false, "no action " .. tostring(id)
		end
		if act.kind == "slider" and act.set then
			act.set(value)
			safe_rebuild()
			return true, tostring(value)
		end
		return false, "not a slider: " .. tostring(id)
	end

	getgenv().anon_panel_expand = function(want)
		local found
		local function scan(items, prefix)
			for i, n in ipairs(items) do
				local key = n.key or (prefix .. "/" .. tostring(i) .. ":" .. tostring(n.label))
				n.key = key
				if key == want or tostring(n.label) == tostring(want) then
					found = key
				end
				local kids = child_nodes(n)
				if #kids > 0 then
					scan(kids, key)
				end
			end
		end
		scan(nodes, "root")
		if found then
			expanded[found] = true
			pending_open[found] = true
			save_state()
			safe_rebuild()
		end
		return found
	end

	getgenv().anon_panel_toast = toast

	getgenv().anon_panel_theme = function(tbl)
		if type(tbl) ~= "table" then
			return false
		end
		apply_look({ theme = tbl })
		safe_rebuild()
		return true
	end
end

-- ---------------------------------------------------------------- section
local function set_keybinds(sec)
	local wanted = (type(sec) == "table" and (sec.keys or sec.key)) or KEYBIND_DEFAULT
	if type(wanted) == "string" then
		wanted = { wanted }
	end
	local set, labels = {}, {}
	for _, name in ipairs(wanted) do
		local ok, code = pcall(function()
			return Enum.KeyCode[name]
		end)
		if ok and code then
			set[code] = true
			labels[#labels + 1] = tostring(name)
		end
	end
	if #labels == 0 then
		set[Enum.KeyCode.F6] = true
		labels = { "F6" }
	end
	-- the fly key owns its keycode. if the config also lists it for the panel,
	-- fly wins so one press never does two things.
	if set[S.fly_key] then
		set[S.fly_key] = nil
		local kept = {}
		for _, name in ipairs(labels) do
			local ok, code = pcall(function()
				return Enum.KeyCode[name]
			end)
			if not (ok and code and code == S.fly_key) then
				kept[#kept + 1] = name
			end
		end
		if #kept == 0 then
			kept = { "F6" }
			set[Enum.KeyCode.F6] = true
		end
		labels = kept
	end
	KEY_SET = set
	KEY_LABEL = table.concat(labels, "/")
end

local PLACE_NAME = tostring(game.Name or "")
do
	local ok, info = pcall(function()
		return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
	end)
	if ok and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" then
		PLACE_NAME = info.Name
	end
	if getgenv then
		getgenv().anon_place_name = PLACE_NAME
	end
end

local function apply_section(sec)
	-- whitelist: once anon_whitelist.txt exists it is the source of truth, so an
	-- in-game add or remove is not undone by the config. the config list only
	-- seeds a fresh workspace.
	if not WL.booted then
		WL.booted = true
		if not WL.load() then
			WL.seed(sec.wl)
		end
	end
	apply_look(sec)
	if type(sec.fly_key) == "string" then
		local ok, code = pcall(function()
			return Enum.KeyCode[sec.fly_key]
		end)
		if ok and code then
			S.fly_key = code
		end
	end
	-- cursor handoff is opt-in per game. most games do not pin the mouse, and
	-- toggling the lock there is pure noise.
	S.cursor = (sec.cursor == true)
	-- performance ESP: a game section can start with the bone rig off so only
	-- the head marker and tags draw. the row toggle still flips it at runtime.
	if sec.esp_perf ~= nil then
		S.esp_perf = (sec.esp_perf == true)
	end

	frame.BackgroundColor3 = P.bg
	bg_grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, mix(P.bg, P.text, 0.04)),
		ColorSequenceKeypoint.new(0.45, P.bg),
		ColorSequenceKeypoint.new(1, mix(P.bg, P.accent2, 0.03)),
	})
	frame_stroke.Color = mix(P.line, P.accent, 0.22)
	brand.BackgroundColor3 = mix(P.card_hi, P.accent, 0.16)
	brand_stroke.Color = P.accent
	brand_t.TextColor3 = P.accent
	searchWrap.BackgroundColor3 = P.panel
	searchStroke.Color = P.line
	searchBox.TextColor3 = P.text
	searchBox.PlaceholderColor3 = P.dim
	slash.BackgroundColor3 = P.card_hi
	footer_dot.BackgroundColor3 = P.accent
	dot_glow.BackgroundColor3 = P.accent
	footer_line.BackgroundColor3 = P.line
	title.TextColor3 = P.text
	subtitle.TextColor3 = P.dim
	footer.TextColor3 = P.dim
	last_result.TextColor3 = mix(P.accent, P.text, 0.3)
	key_chip.BackgroundColor3 = mix(P.card_hi, P.accent, 0.1)
	key_stroke.Color = P.accent
	key_chip_text.TextColor3 = P.accent
	build_chip.BackgroundColor3 = mix(P.card_hi, P.dim, 0.1)
	build_stroke.Color = P.dim
	build_chip_text.TextColor3 = P.dim

	local kw = math.max(30, #KEY_LABEL * 6 + 14)
	key_chip.Size = UDim2.fromOffset(kw, 18)
	key_chip.Position = UDim2.new(1, -(74 + build_chip.Size.X.Offset), 0, 16)
	last_result.Text = "ready"

	sheenGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, P.accent),
		ColorSequenceKeypoint.new(0.5, P.accent2),
		ColorSequenceKeypoint.new(1, P.accent),
	})

	nodes = build_nodes(sec.rows)
	set_keybinds(sec)
	local generic = sec.title == nil or tostring(sec.title) == "GENERIC"
	local game_name = PLACE_NAME ~= "" and PLACE_NAME or tostring(game.Name)
	title.Text = string.upper(tostring(generic and game_name or sec.title))
	if generic then
		subtitle.Text = "GENERIC / place " .. tostring(game.PlaceId)
	else
		subtitle.Text = game_name .. " / " .. tostring(game.PlaceId)
	end
	key_chip_text.Text = KEY_LABEL
	key_chip_text.TextColor3 = P.accent
	build_chip_text.Text = BUILD
	frame.Size = UDim2.fromOffset(UI.width, UI.height)
	shadow.Size = UDim2.fromOffset(UI.width + 20, UI.height + 22)
	if getgenv then
		getgenv().anon_panel_nodes = nodes
	end
end

local function restore_flags()
	if S.flight_access then
		set_flag("FlightEnabled", true)
	end
	if S.no_shadows then
		set_flag("DisableShadows", true)
	end
	if (tonumber(S.drunk) or 0) > 0 then
		set_flag("Intoxication", S.drunk)
	end
	if S.mute_music then
		set_flag("MuteMusic", true)
	end
	if S.mute_weather then
		set_flag("MuteWeather", true)
	end
	if S.mute_emotes then
		set_flag("MuteEmoteSounds", true)
	end
	if S.mute_tools then
		set_flag("MuteToolSounds", true)
	end
	if S.mute_pets then
		set_flag("MutePetSounds", true)
	end
	if S.mute_instruments then
		set_flag("MuteInstrumentSounds", true)
	end
end

-- ---------------------------------------------------------------- boot
-- config first, then saved state: the window you dragged last time outranks
-- the defaults in the config file, otherwise every reload snaps it back
local cfg, cfg_src = load_config()
apply_section(section_from(cfg))
load_state()
restore_flags()
place_window()
frame.Position = UDim2.fromOffset(UI.x, UI.y)
shadow.Position = UDim2.fromOffset(UI.x - 10, UI.y - 8)
toastHolder.Position = UDim2.fromOffset(UI.x, UI.y + UI.height + 10)
scale_obj.Scale = UI.scale
safe_rebuild()

local cfg_name = tostring(cfg_src or "nil"):match("[^\\/]+$") or tostring(cfg_src)
say(BUILD .. " config=" .. cfg_name .. " place=" .. tostring(game.PlaceId) .. " rows=" .. tostring(#nodes))

reload_fn = function()
	local c = load_config()
	local sec = section_from(c)
	expanded = {}
	pending_open = {}
	apply_section(sec)
	safe_rebuild()
	note("config reloaded")
end

-- ---------------------------------------------------------------- controls
local function toggle_minimized()
	minimized = not minimized
	scroll.Visible = not minimized
	searchWrap.Visible = not minimized
	footerWrap.Visible = not minimized
	last_result.Visible = not minimized
	min_btn.Text = minimized and "+" or "-"
	if minimized then
		frame.Size = UDim2.fromOffset(UI.width, HEADER_H)
		shadow.Size = UDim2.fromOffset(UI.width + 20, HEADER_H + 22)
		toastHolder.Position = UDim2.fromOffset(UI.x, UI.y + HEADER_H + 10)
	else
		safe_rebuild()
	end
	return minimized
end

min_btn.MouseButton1Down:Connect(function()
	-- a click already held when the panel spawns under the cursor must not
	-- minimize it on release
	if os.clock() < ui_ready_at then
		return
	end
	toggle_minimized()
end)

do
-- =========================================================================
-- cursor: fullscreen shooters pin the mouse to the center, which leaves the
-- panel visible but unclickable. that handoff is a per-game section flag
-- (cursor = true), never a universal panel feature.
-- =========================================================================
local cur = { free = false, manual = false }
if getgenv then
	getgenv().anon_mouse_free = false
end

cur.release = function() end

cur.set_visible = function(v)
	local shown = v and true or false
	frame.Visible = shown
	shadow.Visible = shown
	open_state(shown)
	if not shown then
		fov_ring.Visible = false
		cur.manual = false
		if getgenv then
			getgenv().anon_mouse_free = false
		end
		cur.release()
	end
	return shown
end

if getgenv then
	getgenv().anon_panel_minimize = toggle_minimized
	getgenv().anon_panel_set_visible = cur.set_visible
end

cur.restore = function()
	if not cur.free then
		return
	end
	cur.free = false
	pcall(function()
		UIS.MouseBehavior = cur.prev or Enum.MouseBehavior.LockCenter
		UIS.MouseIconEnabled = cur.icon ~= false
	end)
end

cur.unlock = function()
	if not cur.free then
		cur.free = true
		cur.prev = UIS.MouseBehavior
		cur.icon = UIS.MouseIconEnabled
	end
	pcall(function()
		UIS.MouseBehavior = Enum.MouseBehavior.Default
		UIS.MouseIconEnabled = true
	end)
end

cur.hold = function()
	if cur.manual then
		cur.unlock()
	elseif cur.free then
		cur.restore()
	end
end

-- only the Insert key moves the cursor, and only in a section that asked for
-- it. everywhere else this loop never writes a single mouse property.
RunService.PreRender:Connect(function()
	if not alive() then
		return
	end
	if not S.cursor then
		if cur.free then
			task.defer(cur.restore)
		end
		return
	end
	if cur.manual then
		task.defer(cur.unlock)
	elseif cur.free then
		task.defer(cur.restore)
	end
end)

if getgenv then
	getgenv().anon_panel_cursor = function(on)
		if not S.cursor then
			return false
		end
		cur.manual = on and true or false
		getgenv().anon_mouse_free = cur.manual
		cur.hold()
		return cur.manual
	end
end
close_btn.MouseButton1Down:Connect(function()
	if os.clock() < ui_ready_at then
		return
	end
	cur.set_visible(false)
	toast("hidden -- " .. KEY_LABEL .. " reopens")
end)

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	filter = searchBox.Text
	safe_rebuild()
	scroll.CanvasPosition = Vector2.new(0, 0)
end)

searchBox.Focused:Connect(function()
	glide(searchStroke, { Color = P.accent, Transparency = 0.25 }, 0.12)
end)
searchBox.FocusLost:Connect(function()
	glide(searchStroke, { Color = P.line, Transparency = 0.5 }, 0.12)
end)

-- drag
-- the old version keyed off input.Position and only cleared on InputEnded, so a
-- press that never delivered an end left `dragging` set and the next mouse move
-- teleported the panel onto the cursor. now it measures from GetMouseLocation,
-- bails the moment the button is not actually held, and clamps to the viewport.
-- one table instead of four locals: the chunk is at the 200-register ceiling
local drag = {}

-- handing focus back to the game: a focused search box swallows WASD and the
-- panel key, which reads as "stuck". this is the way out of every hide path.
cur.release = function()
	pcall(function()
		if searchBox:IsFocused() then
			searchBox:ReleaseFocus()
		end
	end)
	drag.on = false
	dragging_slider = nil
	pcall(cur.restore)
end
header.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	-- mouse locked means you are aiming, not dragging a window. without this
	-- guard every shot fired with the cursor over the header grabbed the panel
	-- and dragged it across the screen with your aim.
	if UIS.MouseBehavior == Enum.MouseBehavior.LockCenter then
		return
	end
	drag.on = true
	drag.armed = false
	drag.start = UIS:GetMouseLocation()
	drag.pos = frame.Position
end)

UIS.InputChanged:Connect(function(input)
	if drag.on then
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			drag.on = false
			return
		end
		local delta = UIS:GetMouseLocation() - drag.start
		if not drag.armed then
			-- a click in a menu is not a drag; require real travel first
			if delta.Magnitude < 6 then
				return
			end
			drag.armed = true
		end
		local cam = workspace.CurrentCamera
		local vx = cam and cam.ViewportSize.X or 1280
		local vy = cam and cam.ViewportSize.Y or 720
		local nx = math.clamp(drag.pos.X.Offset + delta.X, 0, math.max(0, vx - UI.width))
		local ny = math.clamp(drag.pos.Y.Offset + delta.Y, 0, math.max(0, vy - 60))
		frame.Position = UDim2.fromOffset(nx, ny)
		shadow.Position = UDim2.fromOffset(nx - 10, ny - 8)
		UI.x, UI.y = nx, ny
		-- you moved it by hand, so stop anchoring it to an edge
		UI.right = false
		UI.center = false
		toastHolder.Position = UDim2.fromOffset(nx, ny + frame.Size.Y.Offset + 10)
	elseif dragging_slider then
		if not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			dragging_slider = nil
			return
		end
		dragging_slider(UIS:GetMouseLocation().X)
	end
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if drag.on then
			save_state()
		end
		drag.on = false
		if dragging_slider then
			dragging_slider = nil
			save_state()
		end
	end
end)

UIS.InputBegan:Connect(function(input, processed)
	-- a retired instance must stop listening. without this every reload left
	-- its old key handlers alive and a key like F kept flying forever.
	if not alive() then
		return
	end
	-- Insert and the panel key must fire even while a search box has focus,
	-- otherwise the field traps WASD and the panel looks frozen
	if S.cursor and input.KeyCode == Enum.KeyCode.Insert then
		cur.manual = not cur.manual
		if getgenv then
			getgenv().anon_mouse_free = cur.manual
		end
		cur.hold()
		toast(cur.manual and "mouse free -- Insert to lock" or "mouse locked")
		return
	end
	if KEY_SET[input.KeyCode] then
		local shown = not frame.Visible
		if shown then
			frame.Visible = true
			shadow.Visible = true
			open_state(true)
			scale_obj.Scale = UI.scale * 0.965
			glide(scale_obj, { Scale = UI.scale }, 0.13)
		else
			cur.set_visible(false)
		end
		return
	end
	-- fly hotkey: works with the panel closed, the cursor locked and the game
	-- holding focus. a textbox swallows it so typing never launches you.
	if input.KeyCode == S.fly_key and not UIS:GetFocusedTextBox() then
		if fly_toggle then
			fly_toggle()
		end
		return
	end
	if processed then
		return
	end
end)

-- clicking the game area under an open panel drops text focus, so WASD moves
-- the character again instead of typing into the search field
UIS.InputBegan:Connect(function(input)
	if not alive() then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not frame.Visible then
		return
	end
	local m = UIS:GetMouseLocation()
	local pos = frame.AbsolutePosition
	local size = frame.AbsoluteSize
	local outside = m.X < pos.X - 4 or m.X > pos.X + size.X + 4 or m.Y < pos.Y - 36 or m.Y > pos.Y + size.Y + 4
	if outside then
		cur.release()
	end
end)

end

lp.CharacterAdded:Connect(function()
	if not alive() then
		return
	end
	task.wait(1)
	if not alive() then
		return
	end
	place_window()
	frame.Position = UDim2.fromOffset(UI.x, UI.y)
	local keep_fly = S.fly_want
	fly_detach()
	S.fly = false
	if keep_fly then
		task.spawn(function()
			for _ = 1, 40 do
				if root() and humanoid() then
					break
				end
				task.wait(0.1)
			end
			if S.fly_want and root() and humanoid() then
				fly_start()
			end
		end)
	end
	if S.speed_idx > 1 then
		apply_speed()
	end
	esp_clear()
	god_normalize(humanoid())
	task.defer(safe_rebuild)
end)

Players.PlayerAdded:Connect(function()
	task.defer(safe_rebuild)
end)
Players.PlayerRemoving:Connect(function()
	task.defer(safe_rebuild)
end)

apply_speed()
god_normalize(humanoid())

task.spawn(function()
	while gui.Parent and alive() do
		task.wait(0.35)
		for _, rec in ipairs(rendered) do
			if rec.node and rec.node.kind == "toggle" and rec.node.get and rec.switch then
				local ok, on = pcall(rec.node.get)
				paint_switch(rec.switch, rec.knob, ok and on == true, rec.stroke)
			elseif rec.refresh and not dragging_slider then
				pcall(rec.refresh)
			end
		end

		local h = humanoid()
		local function hpnum(v)
			if not v then
				return "0"
			end
			if v >= 1e6 then
				return "inf"
			end
			return tostring(math.floor(v))
		end
		local parts = {
			"hp " .. hpnum(h and h.Health) .. "/" .. hpnum(h and h.MaxHealth),
			string.format("spd %d", h and math.floor(h.WalkSpeed) or 0),
		}
		if S.god and getgenv().anon_god_status then
			local g = getgenv().anon_god_status()
			parts[#parts + 1] = string.format("god %d/%d", g.saves, g.deaths)
		end
		if POOP then
			parts[#parts + 1] = "fart " .. tostring(fart_ok) .. "/" .. tostring(fart_ok + fart_rej)
		end
		if SHELDON then
			parts[#parts + 1] = "money " .. tostring(lp:GetAttribute("Money") or 0)
		end
		if S.aim then
			parts[#parts + 1] = "aim " .. (aim_at and aim_at.Parent and aim_at.Parent.Name or "none")
			fov_ring.Visible = frame.Visible
			fov_ring.Size = UDim2.fromOffset(S.aim_fov * 2, S.aim_fov * 2)
			ring_stroke.Color = aim_at and P.accent or P.dim
		elseif fov_ring.Visible then
			fov_ring.Visible = false
		end
		footer.Text = table.concat(parts, "  ")

		if #probe_results > 0 then
			local line = probe_results[#probe_results]
			if #line > 46 then
				line = line:sub(1, 46)
			end
			last_result.Text = line
		end
	end
end)

if open_state() then
	frame.Visible = true
	shadow.Visible = true
end

say(string.format("%s loaded -- %s toggles the panel   [ui x=%d y=%d right=%s w=%d]", BUILD, KEY_LABEL, UI.x, UI.y, tostring(UI.right), UI.width))
if getgenv then
	getgenv().anon_ui_debug = function()
		return { x = UI.x, y = UI.y, right = UI.right, center = UI.center, w = UI.width, h = UI.height, scale = UI.scale }
	end
end
