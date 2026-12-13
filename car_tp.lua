-- car_tp.lua -- whole-vehicle teleport for the UGC hangout (place 94479384469367)
-- moves the car you are driving, or the nearest one, and everyone seated in it.
-- usage:
--   getgenv().car.to_nearest_player()
--   getgenv().car.to_marker("ParkingLot")
--   getgenv().car.waypoint()            -- where the camera is looking
--   getgenv().car.save("home") / .recall("home")
--   getgenv().car.flip() / .stop() / .status()

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer
local SPOTS = "car_spots.json"

local car = {}
getgenv().car = car

local function log(s)
	car.last = tostring(s)
	if type(writefile) == "function" then
		pcall(writefile, "car_tp_status.txt", tostring(s))
	end
end

local function say(s)
	local ok = pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "CAR",
			Text = tostring(s),
			Duration = 2.5,
		})
	end)
	if getgenv().anon_panel_toast then
		pcall(getgenv().anon_panel_toast, tostring(s))
	end
	log(s)
end

-- ---------------------------------------------------------------- discovery
local function root_of(model)
	if not model then return nil end
	return model.PrimaryPart or model:FindFirstChild("Chassis", true) or model:FindFirstChildWhichIsA("BasePart", true)
end

-- the model that owns the seat the local character is sitting on
local function model_of_seat(seat)
	if not seat then return nil end
	local node = seat.Parent
	while node and node.Parent ~= workspace do
		node = node.Parent
	end
	if node and node:IsA("Model") then
		return node
	end
	return seat.Parent
end

local function seated_model()
	local char = lp.Character
	if not char then return nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not seat then
		-- older/hinged seats sometimes drop SeatPart; fall back to the weld
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("Weld") and d.Name == "SeatWeld" then
				if d.Part0 and d.Part0:IsDescendantOf(workspace) then
					seat = d.Part0
				elseif d.Part1 and d.Part1:IsDescendantOf(workspace) then
					seat = d.Part1
				end
				if seat then break end
			end
		end
	end
	if not seat then return nil, nil end
	return model_of_seat(seat), seat
end

local function is_car(model)
	if not model or not model:IsA("Model") then return false end
	if model:FindFirstChild("Chassis", true) then return true end
	if model:FindFirstChild("DriverSeat", true) then return true end
	return false
end

local function nearest_car(radius)
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local from = hrp and hrp.Position or workspace.CurrentCamera.CFrame.Position
	local best, best_d
	for _, m in ipairs(workspace:GetChildren()) do
		if is_car(m) then
			local root = root_of(m)
			if root and not root.Anchored then
				local d = (root.Position - from).Magnitude
				if d <= (radius or 400) and (not best_d or d < best_d) then
					best, best_d = m, d
				end
			end
		end
	end
	return best
end

function car.current()
	local model, seat = seated_model()
	if model then
		return model, seat
	end
	return nil
end

function car.nearest(radius)
	return nearest_car(radius or 400)
end

function car.driver_seat(model)
	return model and model:FindFirstChild("DriverSeat", true)
end

-- seats can pop on a hard jump; put anyone still standing next to a seat back in
function car.reseat(model)
	local list = model or car.current()
	if not list then return 0 end
	local put = 0
	for _, d in ipairs(list:GetDescendants()) do
		if (d:IsA("Seat") or d:IsA("VehicleSeat")) and not d.Occupant then
			for _, p in ipairs(Players:GetPlayers()) do
				local char = p.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if hum and hrp and hum.Health > 0 and not hum.SeatPart then
					if (hrp.Position - d.Position).Magnitude <= 18 then
						local ok = pcall(function()
							d:Sit(hum)
						end)
						if ok then put += 1 end
					end
				end
			end
		end
	end
	return put
end

function car.occupants(model)
	local list = {}
	if not model then return list end
	for _, d in ipairs(model:GetDescendants()) do
		if (d:IsA("VehicleSeat") or d:IsA("Seat")) and d.Occupant then
			local plr = Players:GetPlayerFromCharacter(d.Occupant.Parent)
			list[#list + 1] = {
				seat = d.Name,
				humanoid = d.Occupant,
				player = plr and plr.Name or d.Occupant.Parent.Name,
			}
		end
	end
	return list
end

-- ---------------------------------------------------------------- movement
local MAX_STEP = 220

local function ground_at(pos, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local hit = workspace:Raycast(pos + Vector3.new(0, 10, 0), Vector3.new(0, -140, 0), params)
	if hit then
		return Vector3.new(pos.X, hit.Position.Y + 2.5, pos.Z)
	end
	local high = workspace:Raycast(pos + Vector3.new(0, 300, 0), Vector3.new(0, -700, 0), params)
	if high then
		return Vector3.new(pos.X, high.Position.Y + 2.5, pos.Z)
	end
	return pos + Vector3.new(0, 6, 0)
end

-- pivot the whole assembly to pos, keep yaw, kill momentum so it lands clean.
-- long jumps hop while anchored: this map streams, and an unanchored car
-- dropped over a region the client has not loaded yet falls through the world.
function car.move(pos, model)
	model = model or car.current()
	if not model then
		return false, "not in a vehicle -- sit in one first"
	end
	local root = root_of(model)
	if not root then
		return false, "car has no root part"
	end
	if root.Anchored then
		return false, "that car is anchored (static prop)"
	end

	local pivot = model:GetPivot()
	local spin = pivot - pivot.Position
	local dist = (pos - pivot.Position).Magnitude

	pcall(function()
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)

	local function riders_now()
		local list = {}
		for _, d in ipairs(model:GetDescendants()) do
			if (d:IsA("Seat") or d:IsA("VehicleSeat")) and d.Occupant then
				local char = d.Occupant.Parent
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if hrp then
					list[#list + 1] = { hrp = hrp, seat = d, off = d.CFrame:ToObjectSpace(hrp.CFrame) }
				end
			end
		end
		return list
	end

	local function carry(list)
		for _, r in ipairs(list) do
			if r.hrp.Parent and r.seat.Parent then
				pcall(function()
					r.hrp.CFrame = r.seat.CFrame * r.off
				end)
			end
		end
	end

	local riders = riders_now()
	local up = Vector3.new(0, 1, 0)

	if dist <= MAX_STEP then
		root.CFrame = CFrame.new(pos) * spin
		carry(riders)
		task.defer(function()
			if root.Parent then
				pcall(function()
					root.AssemblyLinearVelocity = up * 0
					root.AssemblyAngularVelocity = up * 0
				end)
			end
		end)
		task.wait(0.15)
		local back = car.reseat(model)
		return true, string.format("moved %.0f%s", dist, back > 0 and (" +" .. back .. " back in") or "")
	end

	pcall(function() root.Anchored = true end)
	-- failsafe: never leave a car pinned if something dies mid-flight
	task.delay(10, function()
		pcall(function()
			if root.Parent then root.Anchored = false end
		end)
	end)

	local steps = math.clamp(math.ceil(dist / MAX_STEP), 2, 40)
	local origin = pivot.Position
	for i = 1, steps do
		local p = origin:Lerp(pos, i / steps)
		local now = model:GetPivot()
		local r = now - now.Position
		root.CFrame = CFrame.new(p) * r
		carry(riders)
		if i < steps then
			task.wait(0.12)
		end
	end
	task.wait(0.45)
	pcall(function() root.Anchored = false end)
	pcall(function()
		root.AssemblyLinearVelocity = up * 0
		root.AssemblyAngularVelocity = up * 0
	end)
	local back = car.reseat(model)
	return true, string.format("moved %.0f in %d hops%s", dist, steps, back > 0 and (" +" .. back .. " back in") or "")
end

-- ---------------------------------------------------------------- targets
local function other_players()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and p.Character then
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			local hrp = p.Character:FindFirstChild("HumanoidRootPart")
			if hum and hrp and hum.Health > 0 then
				list[#list + 1] = { player = p, hrp = hrp }
			end
		end
	end
	return list
end

function car.nearest_player()
	local my_hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local from = my_hrp and my_hrp.Position or Vector3.zero
	local best, best_d
	for _, rec in ipairs(other_players()) do
		local d = (rec.hrp.Position - from).Magnitude
		if not best_d or d < best_d then
			best, best_d = rec, d
		end
	end
	return best, best_d
end

function car.to_nearest_player()
	local model = car.current()
	local rec = car.nearest_player()
	if not rec then
		return false, "no other player"
	end
	local p = rec.hrp.Position
	local look = rec.hrp.CFrame.LookVector
	local dest = ground_at(p + look * 10, { lp.Character, model })
	local ok, msg = car.move(dest, model)
	if ok then
		say("car -> " .. rec.player.Name)
	end
	return ok, msg
end

-- where the camera is pointing, dropped on the floor
function car.waypoint(max_dist)
	local cam = workspace.CurrentCamera
	local model = car.current()
	local origin = cam.CFrame.Position
	local dir = cam.CFrame.LookVector * (max_dist or 180)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { lp.Character, model }
	local hit = workspace:Raycast(origin, dir, params)
	local dest = hit and hit.Position or (origin + dir)
	dest = ground_at(dest, { lp.Character, model })
	local ok, msg = car.move(dest, model)
	if ok then say("car -> waypoint") end
	return ok, msg
end

function car.to_position(x, y, z)
	return car.move(ground_at(Vector3.new(x, y, z), { lp.Character, car.current() }))
end

-- any named zone or big flat part in the map
local function find_anchor(name)
	local needle = string.lower(tostring(name or ""))
	if needle == "" then return nil end
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local from = hrp and hrp.Position or Vector3.zero
	-- a zone model wins: School, Town, House, Garage
	local best_model, best_d
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and string.find(string.lower(d.Name), needle, 1, true) then
			local p = d:GetPivot().Position
			local dist = (p - from).Magnitude
			if not best_d or dist < best_d then
				best_model, best_d = p, dist
			end
		end
	end
	if best_model then
		return best_model, "zone"
	end
	-- otherwise the biggest flat surface with that name, never a road sign
	local best, best_score, best_name
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and string.find(string.lower(d.Name), needle, 1, true) then
			local flat = d.Size.X >= 14 and d.Size.Z >= 14
			local score = (flat and 5000 or 0) + d.Size.X * d.Size.Z
			if not best_score or score > best_score then
				best, best_score, best_name = d.Position, score, d.Name
			end
		end
	end
	if best and best_score and best_score >= 5000 then
		return best, best_name
	end
	return nil
end

-- the campus entrance, not the road sign: doors sit at the -X face of the
-- entrance block, so the driveway out front is a short offset back from them
-- measured on the live map: doors at x=12770, entrance block behind them at
-- 12776, so the driveway in front is ~16 studs back on -X
local SCHOOL_FRONT = Vector3.new(12754, 4, 80)

function car.school_front()
	local school = workspace:FindFirstChild("School")
	if not school then
		return SCHOOL_FRONT
	end
	local entrance = school:FindFirstChild("Entrance", true)
	local door = entrance and entrance:FindFirstChild("DoorFrame", true)
	local base = door and door.Position
	if not base and entrance then
		local ok, cf = pcall(function() return entrance:GetBoundingBox() end)
		base = ok and cf and cf.Position or nil
	end
	if not base then
		local portico = school:FindFirstChild("Portico", true)
		local ok, cf = pcall(function() return portico:GetBoundingBox() end)
		base = ok and cf and cf.Position or nil
	end
	if not base then
		return SCHOOL_FRONT
	end
	return Vector3.new(base.X - 16, base.Y + 2, base.Z)
end

function car.to_school()
	local model = car.current()
	if not model then
		return false, "not in a vehicle"
	end
	local front = car.school_front()
	if not front then
		return false, "school not loaded"
	end
	local ok, msg = car.move(ground_at(front, { lp.Character, model }), model)
	if ok then
		say("car -> school front")
	end
	return ok, msg
end

function car.to_marker(name)
	local needle = string.lower(tostring(name or ""))
	if string.find(needle, "school", 1, true) then
		return car.to_school()
	end
	local pos, found = find_anchor(name)
	if not pos then
		return false, "no '" .. tostring(name) .. "' on this map"
	end
	local model = car.current()
	local ok, msg = car.move(ground_at(pos, { lp.Character, model }), model)
	if ok then
		say("car -> " .. tostring(found))
	end
	return ok, msg
end

-- every map variant this game loads has different zones, so the destination
-- list is read off the live workspace instead of being hardcoded
function car.landmarks()
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local from = hrp and hrp.Position or Vector3.zero
	local list = {}
	for _, d in ipairs(workspace:GetChildren()) do
		if d:IsA("Model") and d ~= lp.Character then
			local ok, cf, size = pcall(function()
				return d:GetBoundingBox()
			end)
			if ok and cf and size and math.max(size.X, size.Z) >= 180 then
				list[#list + 1] = {
					name = d.Name,
					pos = cf.Position,
					size = size,
					dist = (cf.Position - from).Magnitude,
				}
			end
		end
	end
	table.sort(list, function(a, b)
		return a.dist < b.dist
	end)
	return list
end

-- step through the biggest loaded zones, nearest first
function car.cycle_landmark(dir)
	local list = car.landmarks()
	if #list == 0 then
		return false, "no landmark loaded"
	end
	car._idx = ((car._idx or 0) + (dir or 1) - 1) % #list + 1
	local pick = list[car._idx]
	local model = car.current()
	local ok, msg = car.move(ground_at(pick.pos, { lp.Character, model }), model)
	if ok then
		say(string.format("car -> %s (%.0f)", pick.name, pick.dist))
	end
	return ok, msg, pick.name
end

-- ---------------------------------------------------------------- spots
local function read_spots()
	if type(readfile) ~= "function" or type(isfile) ~= "function" then
		return {}
	end
	if not isfile(SPOTS) then
		return {}
	end
	local ok, raw = pcall(readfile, SPOTS)
	if not ok or type(raw) ~= "string" or #raw < 2 then
		return {}
	end
	local fine, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if fine and type(data) == "table" then
		return data
	end
	return {}
end

local function write_spots(tbl)
	if type(writefile) ~= "function" then return end
	pcall(function()
		writefile(SPOTS, HttpService:JSONEncode(tbl))
	end)
end

function car.save(slot)
	local model = car.current()
	local root = root_of(model)
	if not root then return false, "not in a vehicle" end
	slot = tostring(slot or "spot1")
	local spots = read_spots()
	local p = root.Position
	spots[slot] = { x = p.X, y = p.Y, z = p.Z }
	write_spots(spots)
	say("saved " .. slot)
	return true, slot
end

function car.recall(slot)
	slot = tostring(slot or "spot1")
	local spots = read_spots()
	local rec = spots[slot]
	if not rec then
		return false, "no saved spot '" .. slot .. "'"
	end
	local model = car.current()
	local ok, msg = car.move(ground_at(Vector3.new(rec.x, rec.y, rec.z), { lp.Character, model }), model)
	if ok then say("car -> " .. slot) end
	return ok, msg
end

function car.spot_list()
	local spots = read_spots()
	local names = {}
	for k in pairs(spots) do
		names[#names + 1] = k
	end
	table.sort(names)
	return names
end

-- ---------------------------------------------------------------- extras
function car.flip()
	local model = car.current()
	local root = root_of(model)
	if not root then return false, "not in a vehicle" end
	root.CFrame = root.CFrame * CFrame.Angles(0, 0, math.pi) + Vector3.new(0, 3, 0)
	task.defer(function()
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end)
	end)
	say("car flipped upright")
	return true
end

function car.stop()
	local model = car.current()
	local root = root_of(model)
	if not root then return false, "not in a vehicle" end
	pcall(function()
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
	say("car stopped")
	return true
end

function car.status()
	local model, seat = car.current()
	if not model then
		return "no car"
	end
	local root = root_of(model)
	local who = {}
	for _, rec in ipairs(car.occupants(model)) do
		who[#who + 1] = rec.player .. "@" .. rec.seat
	end
	local line = string.format("%s pos=%.0f,%.0f,%.0f riders=%s",
		model.Name, root.Position.X, root.Position.Y, root.Position.Z,
		#who > 0 and table.concat(who, ",") or "none")
	log(line)
	return line
end

-- keep the status fresh while a car exists, cheap and only for this client
if not car._tick then
	car._tick = true
	task.spawn(function()
		while getgenv().car == car do
			task.wait(1.5)
			pcall(function()
				local model = car.current()
				if model then
					car.status()
				end
			end)
		end
	end)
end

log("car module armed -- " .. car.status())
