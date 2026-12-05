--[[
	WorldService: builds the map (docs/NIGHT_RAID.md §2).

	  🏘️ the village plaza in the middle (spawn, trader, upgrade shrine, well)
	  rings outward: 🌳 woods -> ⛰️ hills -> 🏜️ canyon -> 🏔️ peaks (harder)
	  4 dirt roads lead out (between the homes), ponds in the woods,
	  places to explore (cabin, mine, camps, ruins, cave ...), a wall of
	  mountains at the edge.

	Home plots are BaseService's, resource nodes ResourceService's, chests at
	the places are opened through ResourceService:OpenChest.
]]
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local World = {}
local Services
local map: Folder
local rng = Random.new(20261129)

World.Water = {} -- { { Position, Radius } }
World.POIs = {} -- [id] = { Def, Position, Chest = Model }
World.Chests = {} -- [chestId] = { Model, POI, Position }
World.Roads = { 0, 90, 180, 270 } -- road angles (degrees)
World.Spawn = CFrame.new(Config.World.SpawnPosition)

local function folder(name: string, parent: Instance): Folder
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f :: Folder
end

local function newPart(props, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent or map
	return p
end
World.NewPart = newPart

-- marks a world TextLabel for client-side translation (LangFmt + JSON args)
function World.SetText(label: TextLabel, fmt: string, ...)
	local args = { ... }
	for i, v in args do
		if type(v) ~= "string" then
			args[i] = tostring(v)
		end
	end
	label:SetAttribute("LangFmt", fmt)
	label:SetAttribute("LangArgs", HttpService:JSONEncode(args))
	local ok, text = pcall(string.format, fmt, table.unpack(args))
	label.Text = if ok then text else fmt
end

-- a floating sign (studs-sized so it shrinks with distance)
function World.Billboard(adornee: BasePart, fmt: string, color: Color3, offsetY: number, width: number?, height: number?, ...)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.new(width or 12, 0, height or 3, 0)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 100 -- (close up only: far labels clutter a phone screen)
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.RichText = true
	World.SetText(label, fmt, ...)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Parent = label
	label.Parent = gui
	gui.Parent = adornee
	return label
end

-- a ProximityPrompt that runs handler(player)
function World.Prompt(parent: Instance, action: string, object: string, hold: number?, handler, distance: number?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold or 0
	prompt.MaxActivationDistance = distance or 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	prompt.Triggered:Connect(function(player)
		local ok, err = pcall(handler, player)
		if not ok then
			warn("[World] prompt failed: " .. tostring(err))
		end
	end)
	return prompt
end

---------------------------------------------------------------------------
-- terrain
---------------------------------------------------------------------------
local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }

-- the ground height at x, z (terrain only)
function World.GroundY(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), terrainParams)
	return if hit then hit.Position.Y else 0
end

function World.Ground(position: Vector3): Vector3
	return Vector3.new(position.X, World.GroundY(position.X, position.Z), position.Z)
end

local ZONE_MATERIAL = {
	[0] = Enum.Material.Grass,
	Enum.Material.Grass,
	Enum.Material.LeafyGrass,
	Enum.Material.Sandstone,
	Enum.Material.Snow,
	Enum.Material.Basalt,
}

-- keep clear: roads, ponds, places, the village plots
local function nearRoad(position: Vector3, margin: number): boolean
	local d = Vector3.new(position.X, 0, position.Z).Magnitude
	if d < Config.World.Plaza then
		return true
	end
	for _, angle in World.Roads do
		local dir = Util.Polar(angle, 1)
		local along = position.X * dir.X + position.Z * dir.Z
		local side = math.abs(position.X * dir.Z - position.Z * dir.X)
		if along > 0 and side < margin then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- 🧱 obstacles: circles on a grid that enemies walk around (huts, tents,
-- cages, statues, the art models; trees and rocks add their own)
---------------------------------------------------------------------------
local OBSTACLE_CELL = 16
local scanned = {} -- [cellKey] = { {Position, Radius} } (from scanning the map)
local fixed = {} -- [cellKey] = { ... } (added one by one: resource nodes)
local function obstacleKey(x: number, z: number): string
	return math.floor(x / OBSTACLE_CELL) .. "," .. math.floor(z / OBSTACLE_CELL)
end
local function addTo(grid, position: Vector3, radius: number)
	local key = obstacleKey(position.X, position.Z)
	local list = grid[key]
	if not list then
		list = {}
		grid[key] = list
	end
	table.insert(list, { Position = Vector3.new(position.X, 0, position.Z), Radius = radius })
end

function World.AddObstacle(position: Vector3, radius: number)
	addTo(fixed, position, radius)
end

-- would something of radius r standing at position bump into an obstacle?
function World.Blocked(position: Vector3, r: number): boolean
	local cx, cz = math.floor(position.X / OBSTACLE_CELL), math.floor(position.Z / OBSTACLE_CELL)
	local flatPos = Vector3.new(position.X, 0, position.Z)
	for dx = -1, 1 do
		for dz = -1, 1 do
			local key = (cx + dx) .. "," .. (cz + dz)
			for _, grid in { scanned, fixed } do
				for _, o in grid[key] or {} do
					if (o.Position - flatPos).Magnitude < o.Radius + r then
						return true
					end
				end
			end
		end
	end
	return false
end

-- (re)read every solid, standing thing in the places + plaza (after art swaps)
function World:ScanObstacles()
	table.clear(scanned)
	local count = 0
	for _, name in { "Places", "Plaza" } do
		local root = map and map:FindFirstChild(name)
		for _, d in if root then root:GetDescendants() else {} do
			if d:IsA("BasePart") and d.CanCollide and d.Transparency < 1 and not d:IsA("SpawnLocation") then
				local size = d.Size
				local across = math.max(size.X, size.Z)
				if size.Y >= 1.5 and across <= 40 then
					addTo(scanned, d.Position, math.min(across / 2, 12) * 0.85)
					count += 1
				end
			end
		end
	end
	World.ObstacleCount = count
	return count
end

-- an invisible spot where a free Creator Store model goes (ArtService swaps
-- it in when that pack is in the owner's inventory; until then: nothing)
World.Spots = {} -- { { Position, Radius } } kept clear of trees and rocks
local function artSpot(kind: string, position: Vector3, height: number, yaw: number?, parent: Instance, clear: number?)
	local spot = newPart({
		Name = "ArtSpot_" .. kind,
		Size = Vector3.one,
		CFrame = CFrame.new(position),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, parent)
	spot:SetAttribute("Decor", kind)
	spot:SetAttribute("Height", height)
	spot:SetAttribute("Base", position)
	if yaw then
		spot:SetAttribute("Yaw", yaw)
	end
	if clear then
		table.insert(World.Spots, { Position = position, Radius = clear })
	end
	return spot
end
World.ArtSpot = artSpot

function World.IsClear(position: Vector3, margin: number): boolean
	if nearRoad(position, 7 + margin) then
		return false
	end
	for _, spot in World.Spots do
		if Util.FlatDistance(spot.Position, position) < spot.Radius + margin then
			return false
		end
	end
	for _, water in World.Water do
		if Util.FlatDistance(water.Position, position) < water.Radius + margin + 4 then
			return false
		end
	end
	for _, poi in World.POIs do
		if Util.FlatDistance(poi.Position, position) < (poi.Clear or 30) + margin then
			return false
		end
	end
	local d = Vector3.new(position.X, 0, position.Z).Magnitude
	local ring = Config.Base.Ring
	local half = Config.Base.PlotSize / 2
	if d > ring - half - 14 - margin and d < ring + half + 14 + margin then
		return false -- (the ring of home plots)
	end
	return d < Config.World.Radius - 40
end

-- a hilltop: new terrain only blocks raycasts a moment after it is written
local terrainProbe: Vector3? = nil

World.LavaPools = {} -- { Position, Radius }: stepping in burns (SurvivalService)

local function landscape()
	local terrain = workspace.Terrain
	pcall(function()
		terrain.Decoration = true
		terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(106, 172, 82))
		terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(110, 150, 80))
		terrain:SetMaterialColor(Enum.Material.Sandstone, Color3.fromRGB(214, 160, 105))
		terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(150, 118, 84))
		terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(120, 116, 110))
		terrain:SetMaterialColor(Enum.Material.Cobblestone, Color3.fromRGB(176, 166, 150))
		terrain:SetMaterialColor(Enum.Material.Snow, Color3.fromRGB(235, 242, 250))
		terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(110, 115, 125))
		terrain:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(62, 55, 60))
		terrain:SetMaterialColor(Enum.Material.CrackedLava, Color3.fromRGB(215, 85, 35))
	end)
	-- clear blue-green ponds that ripple and reflect the sky
	pcall(function()
		terrain.WaterColor = Color3.fromRGB(45, 120, 135)
		terrain.WaterTransparency = 0.55
		terrain.WaterReflectance = 0.6
		terrain.WaterWaveSize = 0.12
		terrain.WaterWaveSpeed = 9
	end)
	if not terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.5
		clouds.Density = 0.55
		clouds.Parent = terrain
	end
	local radius = Config.World.Radius
	-- bedrock, then each ring from the outside in (top at y = 0)
	terrain:FillCylinder(CFrame.new(0, -10, 0), 12, radius + 60, Enum.Material.Rock)
	for index = #Config.World.Zones, 0, -1 do
		local zone = Config.World.Zones[index]
		terrain:FillCylinder(
			CFrame.new(0, -2, 0),
			4,
			if index == #Config.World.Zones then radius + 60 else zone.Outer,
			ZONE_MATERIAL[index]
		)
	end
	-- the plaza
	terrain:FillCylinder(CFrame.new(0, -1.9, 0), 4, Config.World.Plaza, Enum.Material.Cobblestone)
	-- dirt roads out of the village (between the homes)
	for _, angle in World.Roads do
		local mid = Util.Polar(angle, (Config.World.Plaza + radius) / 2)
		local length = radius - Config.World.Plaza
		terrain:FillBlock(
			CFrame.new(mid + Vector3.new(0, -0.6, 0)) * CFrame.Angles(0, math.rad(angle), 0),
			Vector3.new(9, 2, length),
			Enum.Material.Ground
		)
	end

	-- ponds in the woods (and the fishing hut's)
	local ponds = {}
	for _, poi in Config.POIs do
		if poi.Kind == "Pond" then
			table.insert(ponds, { poi.Angle + 6, poi.Distance - 6, 22 })
		end
	end
	for _, extra in Config.PondsExtra do
		table.insert(ponds, { extra[1], extra[2], 16 })
	end
	for _, pond in ponds do
		local center = Util.Polar(pond[1], pond[2])
		local r = pond[3]
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -2.5, 0)), 5, r + 3, Enum.Material.Ground)
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -2, 0)), 4, r, Enum.Material.Air)
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -2.6, 0)), 3.2, r, Enum.Material.Water)
		table.insert(World.Water, { Position = center, Radius = r })
	end
	-- the village well counts as water too
	table.insert(World.Water, { Position = Vector3.new(-22, 0, -14), Radius = 3, Well = true })

	-- ⛰️ hills: soft mounds (never on roads / places)
	local placed = 0
	for _ = 1, 600 do
		if placed >= 55 then
			break
		end
		local angle = rng:NextNumber(0, 360)
		local zone = Config.World.Zones
		local d = rng:NextNumber(zone[1].Outer + 10, zone[2].Outer - 10)
		local spot = Util.Polar(angle, d)
		local r = rng:NextNumber(16, 30)
		if World.IsClear(spot, r * 0.6) then
			terrain:FillBall(spot + Vector3.new(0, -r * 0.6, 0), r, Enum.Material.LeafyGrass)
			terrainProbe = terrainProbe or spot
			if rng:NextNumber() < 0.4 then
				terrain:FillBall(spot + Vector3.new(rng:NextNumber(-6, 6), -r * 0.45, rng:NextNumber(-6, 6)), r * 0.55, Enum.Material.Rock)
			end
			placed += 1
		end
	end
	-- 🏜️ canyon: tall sandstone mesas
	placed = 0
	for _ = 1, 600 do
		if placed >= 34 then
			break
		end
		local zone = Config.World.Zones
		local spot = Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(zone[2].Outer + 15, zone[3].Outer - 15))
		local w, h = rng:NextNumber(14, 30), rng:NextNumber(16, 34)
		if World.IsClear(spot, w * 0.7) then
			terrain:FillBlock(
				CFrame.new(spot + Vector3.new(0, h / 2 - 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
				Vector3.new(w, h, w * rng:NextNumber(0.7, 1.3)),
				Enum.Material.Sandstone
			)
			terrain:FillBall(spot + Vector3.new(0, h - 2, 0), w * 0.45, Enum.Material.Sandstone)
			placed += 1
		end
	end
	-- 🏔️ peaks: snowy mountains, bigger toward the edge
	placed = 0
	for _ = 1, 800 do
		if placed >= 40 then
			break
		end
		local zone = Config.World.Zones
		local d = rng:NextNumber(zone[3].Outer + 15, zone[4].Outer - 30)
		local spot = Util.Polar(rng:NextNumber(0, 360), d)
		local r = rng:NextNumber(18, 36)
		if World.IsClear(spot, r * 0.7) then
			terrain:FillBall(spot + Vector3.new(0, -r * 0.3, 0), r, Enum.Material.Rock)
			terrain:FillBall(spot + Vector3.new(0, r * 0.35, 0), r * 0.62, Enum.Material.Snow)
			placed += 1
		end
	end
	-- 🌋 ember wastes: black basalt spires and glowing lava pools
	local lava = folder("Lava", map)
	placed = 0
	for _ = 1, 800 do
		if placed >= 36 then
			break
		end
		local zone = Config.World.Zones
		local spot = Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(zone[4].Outer + 20, radius - 70))
		local w, h = rng:NextNumber(8, 16), rng:NextNumber(14, 34)
		if World.IsClear(spot, w) then
			terrain:FillBlock(
				CFrame.new(spot + Vector3.new(0, h / 2 - 2, 0)) * CFrame.Angles(rng:NextNumber(-0.15, 0.15), rng:NextNumber(0, 3), 0),
				Vector3.new(w, h, w * rng:NextNumber(0.7, 1.2)),
				Enum.Material.Basalt
			)
			table.insert(World.Spots, { Position = spot, Radius = w * 0.7 }) -- (nothing grows on a spire)
			placed += 1
		end
	end
	placed = 0
	for _ = 1, 600 do
		if placed >= 14 then
			break
		end
		local zone = Config.World.Zones
		local spot = Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(zone[4].Outer + 25, radius - 80))
		local r = rng:NextNumber(7, 13)
		if World.IsClear(spot, r + 4) then
			terrain:FillCylinder(CFrame.new(spot + Vector3.new(0, -1.9, 0)), 4.2, r + 3, Enum.Material.CrackedLava)
			-- (a glowing surface you can see from afar at night)
			local pool = newPart({
				Name = "LavaPool",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.3, r * 2, r * 2),
				CFrame = CFrame.new(spot + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(255, 110, 30),
				Material = Enum.Material.Neon,
				Transparency = 0.15,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}, lava)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 120, 50)
			light.Range = r * 2.4
			light.Brightness = 1.2
			light.Parent = pool
			table.insert(World.LavaPools, { Position = spot, Radius = r, Y = World.GroundY(spot.X, spot.Z) })
			table.insert(World.Spots, { Position = spot, Radius = r + 4 }) -- (no nodes / animals in lava)
			placed += 1
		end
	end
	-- the wall of mountains around the world
	for i = 0, 71 do
		local angle = i * 5
		local spot = Util.Polar(angle, radius + 30)
		local r = rng:NextNumber(55, 80)
		terrain:FillBall(spot + Vector3.new(0, rng:NextNumber(-10, 10), 0), r, Enum.Material.Rock)
		terrain:FillBall(spot + Vector3.new(0, r * 0.55, 0), r * 0.5, Enum.Material.Snow)
	end
	-- (an invisible fence just inside, in case someone climbs)
	local fences = folder("Fences", map)
	for i = 0, 47 do
		local angle = i * 7.5
		local spot = Util.Polar(angle, radius + 4)
		newPart({
			Name = "Fence",
			Size = Vector3.new(2, 200, 2 * math.pi * (radius + 4) / 48 + 2),
			CFrame = CFrame.lookAt(spot + Vector3.new(0, 90, 0), Vector3.new(0, 90, 0)) * CFrame.Angles(0, math.rad(90), 0),
			Transparency = 1,
			CanQuery = false,
		}, fences)
	end
end

---------------------------------------------------------------------------
-- the village plaza
---------------------------------------------------------------------------
local function lamp(position: Vector3, parent)
	local group = Instance.new("Model")
	group.Name = "Lamp"
	group:SetAttribute("Decor", "Lantern")
	group:SetAttribute("Height", 11)
	group:SetAttribute("KeepLabel", true)
	group:SetAttribute("Base", position)
	group:SetAttribute("Yaw", math.atan2(position.X, position.Z) + math.pi)
	group.Parent = parent
	parent = group
	newPart({
		Name = "LampPost",
		Size = Vector3.new(0.7, 10, 0.7),
		CFrame = CFrame.new(position + Vector3.new(0, 5, 0)),
		Color = Color3.fromRGB(50, 45, 40),
		Material = Enum.Material.Wood,
	}, parent)
	local bulb = newPart({
		Name = "Bulb",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.6,
		CFrame = CFrame.new(position + Vector3.new(0, 10.3, 0)),
		Color = Color3.fromRGB(255, 220, 150),
		Material = Enum.Material.Glass,
		Transparency = 0.15,
		CanCollide = false,
	}, parent)
	local light = Instance.new("PointLight")
	light.Color = bulb.Color
	light.Range = 26
	light.Brightness = 1.4
	light.Parent = bulb
end
World.Lamp = lamp

-- 🛒 a market stall (trader / shrine), built from parts so it never
-- breaks: a wooden deck, a counter with a cloth front, a striped awning
-- with a valance, a shelf of goods, barrels and crates, two lanterns, a
-- hanging sign - and a keeper standing behind the counter (VillagerService
-- puts a person at World.Keepers). Front (+Z) faces the customers.
World.Keepers = {} -- { { CFrame, Shirt, Name } }
local function stall(position: Vector3, facing: number, title: string, color: Color3, parent, style: string?): BasePart
	local shrine = style == "Shrine"
	local model = Instance.new("Model")
	model.Name = if shrine then "Shrine" else "TraderStall"
	local cf = CFrame.new(position) * CFrame.Angles(0, math.rad(facing), 0)
	local W, FRONT, BACK = 12, 2.8, -4.4
	local wood = Color3.fromRGB(140, 95, 60)
	local darkWood = Color3.fromRGB(95, 62, 38)
	local stone = Color3.fromRGB(150, 145, 140)
	local cream = Color3.fromRGB(245, 235, 212)
	local function part(name, size, at, partColor, material, shape, collide)
		return newPart({
			Name = name,
			Size = size,
			CFrame = cf * at,
			Color = partColor,
			Material = material,
			Shape = shape or Enum.PartType.Block,
			CanCollide = collide ~= false,
			CastShadow = collide ~= false,
		}, model)
	end
	-- the deck
	part(
		"Deck",
		Vector3.new(W + 1.2, 0.6, FRONT - BACK + 1.4),
		CFrame.new(0, 0.3, (FRONT + BACK) / 2),
		if shrine then stone else darkWood,
		if shrine then Enum.Material.Slate else Enum.Material.WoodPlanks
	)
	-- the counter (an altar at the shrine)
	local counter = part(
		"Counter",
		Vector3.new(W - 1.5, 3.2, 2),
		CFrame.new(0, 2.2, 1.6),
		if shrine then Color3.fromRGB(200, 195, 190) else wood,
		if shrine then Enum.Material.Marble else Enum.Material.WoodPlanks
	)
	part(
		"CounterTop",
		Vector3.new(W - 1, 0.4, 2.6),
		CFrame.new(0, 4, 1.6),
		if shrine then Color3.fromRGB(120, 110, 130) else darkWood,
		if shrine then Enum.Material.Slate else Enum.Material.Wood
	)
	part("Cloth", Vector3.new(W - 2, 1.4, 0.12), CFrame.new(0, 2.8, 2.66), color, Enum.Material.Fabric, nil, false)
	part("ClothTrim", Vector3.new(W - 2, 0.25, 0.14), CFrame.new(0, 2.05, 2.67), cream, Enum.Material.Fabric, nil, false)
	-- four posts (taller at the back: the awning slopes to the front)
	local frontH, backH = 8.6, 10.2
	for _, x in { -(W / 2 - 0.4), W / 2 - 0.4 } do
		part(
			"Post",
			Vector3.new(0.7, frontH, 0.7),
			CFrame.new(x, 0.6 + frontH / 2, FRONT),
			if shrine then stone else darkWood,
			if shrine then Enum.Material.Cobblestone else Enum.Material.Wood
		)
		part(
			"Post",
			Vector3.new(0.7, backH, 0.7),
			CFrame.new(x, 0.6 + backH / 2, BACK),
			if shrine then stone else darkWood,
			if shrine then Enum.Material.Cobblestone else Enum.Material.Wood
		)
	end
	-- the striped awning + its valance
	local rise = backH - frontH
	local run = FRONT - BACK
	local tilt = math.atan(rise / run)
	local length = math.sqrt(rise * rise + run * run) + 2.4
	-- (the awning's underside rests on the post tops; it is pushed 0.6 forward)
	local midY = 0.6 + (frontH + backH) / 2 + 0.125 / math.cos(tilt) - 0.6 * math.tan(tilt)
	local midZ = (FRONT + BACK) / 2 + 0.6
	local stripes = 6
	local stripeW = (W + 1.6) / stripes
	for i = 1, stripes do
		local x = -(W + 1.6) / 2 + stripeW * (i - 0.5)
		part(
			"Awning",
			Vector3.new(stripeW, 0.25, length),
			CFrame.new(x, midY, midZ) * CFrame.Angles(tilt, 0, 0),
			if i % 2 == 1 then color else cream,
			Enum.Material.Fabric,
			nil,
			false
		)
	end
	-- (the awning's front edge, in stall space)
	local edge = (CFrame.new(0, midY, midZ) * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, 0, length / 2)).Position
	for i = 1, stripes * 2 do
		local x = -(W + 1.6) / 2 + stripeW / 2 * (i - 0.5)
		part(
			"Valance",
			Vector3.new(stripeW / 2 - 0.08, 0.9, 0.12),
			CFrame.new(x, edge.Y - 0.45, edge.Z),
			if math.ceil(i / 2) % 2 == 1 then color else cream,
			Enum.Material.Fabric,
			nil,
			false
		)
	end
	-- the back wall with two shelves of goods
	part(
		"BackWall",
		Vector3.new(W - 1, 6, 0.4),
		CFrame.new(0, 3.6, BACK + 0.3),
		if shrine then stone else wood,
		if shrine then Enum.Material.Cobblestone else Enum.Material.WoodPlanks
	)
	for _, y in { 3, 5.2 } do
		part("Shelf", Vector3.new(W - 1.6, 0.3, 1.3), CFrame.new(0, y, BACK + 1.1), darkWood, Enum.Material.Wood, nil, false)
	end
	local goods = if shrine
		then {
			{ Color3.fromRGB(190, 120, 255), Enum.Material.Glass, Enum.PartType.Ball, 0.9 },
			{ Color3.fromRGB(255, 120, 160), Enum.Material.Glass, Enum.PartType.Ball, 0.8 },
			{ Color3.fromRGB(120, 230, 255), Enum.Material.Glass, Enum.PartType.Ball, 0.8 },
			{ Color3.fromRGB(255, 230, 150), Enum.Material.Neon, Enum.PartType.Cylinder, 0.5 },
		}
		else {
			{ Color3.fromRGB(150, 100, 55), Enum.Material.Wood, Enum.PartType.Cylinder, 0.8 }, -- logs
			{ Color3.fromRGB(140, 140, 145), Enum.Material.Slate, Enum.PartType.Block, 0.8 }, -- stone
			{ Color3.fromRGB(205, 205, 215), Enum.Material.Metal, Enum.PartType.Block, 0.6 }, -- iron bars
			{ Color3.fromRGB(255, 200, 60), Enum.Material.Metal, Enum.PartType.Block, 0.6 }, -- gold bars
			{ Color3.fromRGB(110, 230, 255), Enum.Material.Glass, Enum.PartType.Ball, 0.7 }, -- gems
			{ Color3.fromRGB(170, 110, 70), Enum.Material.Fabric, Enum.PartType.Block, 0.7 }, -- leather
		}
	for row, y in { 3.15, 5.35 } do
		for i = 1, 5 do
			local good = goods[((i + row * 2) % #goods) + 1]
			local size = good[4]
			local x = -(W - 3) / 2 + (i - 1) * (W - 3) / 4
			for k = 0, 1 do
				local itemSize = if good[3] == Enum.PartType.Cylinder
					then Vector3.new(size * 1.6, size, size)
					elseif good[3] == Enum.PartType.Ball then Vector3.one * size
					else Vector3.new(size * 1.4, size * 0.5, size * 0.8)
				local item = part(
					"Goods",
					itemSize,
					CFrame.new(x + (k - 0.5) * size * 1.1, y + itemSize.Y / 2, BACK + 1.1),
					good[1],
					good[2],
					good[3],
					false
				)
				if good[2] == Enum.Material.Glass then
					item.Transparency = 0.2
				end
			end
		end
	end
	-- on the counter: a sack and a stack of coins (a glowing orb at the shrine)
	if shrine then
		local orb = part(
			"Orb",
			Vector3.one * 1.6,
			CFrame.new(0, 5.1, 1.6),
			Color3.fromRGB(200, 140, 255),
			Enum.Material.Neon,
			Enum.PartType.Ball,
			false
		)
		orb.Transparency = 0.25
		local light = Instance.new("PointLight")
		light.Color = orb.Color
		light.Range = 16
		light.Brightness = 1.2
		light.Parent = orb
		part(
			"OrbStand",
			Vector3.new(0.6, 1.6, 1.6),
			CFrame.new(0, 4.4, 1.6) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(255, 205, 90),
			Enum.Material.Metal,
			Enum.PartType.Cylinder,
			false
		)
	else
		part(
			"Sack",
			Vector3.new(1.6, 1.4, 1.4),
			CFrame.new(-3.4, 4.9, 1.6),
			Color3.fromRGB(215, 190, 140),
			Enum.Material.Fabric,
			Enum.PartType.Ball,
			false
		)
		for k = 0, 3 do
			part(
				"Coin",
				Vector3.new(0.16, 0.9, 0.9),
				CFrame.new(3.2 + (k % 2) * 0.25, 4.28 + k * 0.17, 1.4) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(255, 205, 60),
				Enum.Material.Metal,
				Enum.PartType.Cylinder,
				false
			)
		end
	end
	-- barrels on one side, crates on the other
	for k, z in { 1.2, -0.6 } do
		part(
			"Barrel",
			Vector3.new(2.4, 2, 2),
			CFrame.new(W / 2 + 1.6, 1.2, z) * CFrame.Angles(0, 0, math.rad(90)),
			if k == 1 then Color3.fromRGB(120, 80, 50) else Color3.fromRGB(105, 70, 45),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end
	part("Crate", Vector3.new(2, 2, 2), CFrame.new(-(W / 2 + 1.6), 1, 1) * CFrame.Angles(0, 0.2, 0), wood, Enum.Material.WoodPlanks)
	part(
		"Crate",
		Vector3.new(1.5, 1.5, 1.5),
		CFrame.new(-(W / 2 + 1.5), 2.75, 0.9) * CFrame.Angles(0, -0.3, 0),
		darkWood,
		Enum.Material.WoodPlanks
	)
	-- two lanterns on the front posts
	for _, x in { -(W / 2 - 0.4), W / 2 - 0.4 } do
		part("LanternArm", Vector3.new(0.2, 0.2, 1.2), CFrame.new(x, 7.6, FRONT + 0.6), darkWood, Enum.Material.Wood, nil, false)
		local lamp = part(
			"Lantern",
			Vector3.new(0.7, 1, 0.7),
			CFrame.new(x, 7, FRONT + 1.1),
			Color3.fromRGB(255, 210, 130),
			Enum.Material.Neon,
			nil,
			false
		)
		lamp.Transparency = 0.15
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 130)
		light.Range = 14
		light.Brightness = 1.1
		light.Parent = lamp
	end
	-- a wooden sign board standing on the awning's front edge
	local sign =
		part("Sign", Vector3.new(7, 1.8, 0.3), CFrame.new(0, edge.Y + 0.75, edge.Z + 0.15), darkWood, Enum.Material.WoodPlanks, nil, false)
	for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		gui.MaxDistance = 150
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 240, 205)
		World.SetText(label, title)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromRGB(50, 30, 15)
		stroke.Parent = label
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.1, 0)
		pad.PaddingBottom = UDim.new(0.1, 0)
		pad.Parent = label
		label.Parent = gui
		gui.Parent = sign
	end
	-- the keeper (behind the counter, looking at you)
	table.insert(World.Keepers, {
		CFrame = cf * CFrame.new(0, 0.6, -1.4) * CFrame.Angles(0, math.pi, 0),
		Shirt = color,
		Name = title,
	})
	model.Parent = parent
	return counter
end

local function buildPlaza()
	local plaza = folder("Plaza", map)
	-- spawn
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(10, 0.6, 10)
	spawn.CFrame = CFrame.new(Config.World.SpawnPosition - Vector3.new(0, 3.7, 0))
	spawn.Color = Color3.fromRGB(150, 140, 120)
	spawn.Material = Enum.Material.Cobblestone
	spawn.Duration = 0
	spawn.Parent = plaza
	-- the village bonfire in the middle
	newPart({
		Name = "FirePit",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 8, 8),
		CFrame = CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(110, 105, 100),
		Material = Enum.Material.Cobblestone,
	}, plaza)
	local logs = newPart({
		Name = "Logs",
		Size = Vector3.new(5, 1, 1),
		CFrame = CFrame.new(0, 1.6, 0),
		Color = Color3.fromRGB(90, 60, 35),
		Material = Enum.Material.Wood,
	}, plaza)
	local fire = Instance.new("Fire")
	fire.Size = 6
	fire.Heat = 10
	fire.Parent = logs
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 170, 90)
	glow.Range = 30
	glow.Brightness = 2
	glow.Parent = logs
	-- the well (drink!)
	local well = newPart({
		Name = "Well",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(3, 6, 6),
		CFrame = CFrame.new(-22, 1.5, -14) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(150, 145, 140),
		Material = Enum.Material.Cobblestone,
	}, plaza)
	newPart({
		Name = "WellWater",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 4.6, 4.6),
		CFrame = CFrame.new(-22, 2.85, -14) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(70, 150, 230),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
	}, plaza)
	World.Billboard(well, "💧 Well", Color3.fromRGB(150, 210, 255), 4.5, 6, 1.6)
	well:SetAttribute("Decor", "Well")
	well:SetAttribute("Height", 9)
	well:SetAttribute("KeepLabel", true)
	well:SetAttribute("Base", Vector3.new(-22, 0, -14))
	-- 🏠 village houses between the roads, around the plaza (art only)
	for i = 0, 3 do
		local angle = 45 + i * 90
		local spot = Util.Polar(angle, Config.World.Plaza + 17)
		artSpot("House", spot, 17, math.rad(angle) + math.pi, plaza, 13)
	end
	-- a wagon by the trader
	artSpot("Wagon", Vector3.new(33, 0, -20), 5, math.rad(30), plaza, 5)
	-- trader + upgrade shrine + guide board
	local trader = stall(Vector3.new(24, 0, -10), -60, "🛒 Trader", Color3.fromRGB(70, 140, 220), plaza)
	trader.Name = "TraderCounter"
	World.TraderPosition = trader.Position
	World.Prompt(trader, "Trade", "Trader", 0, function(player)
		Net:Send(player, "OpenPanel", "Craft", "Trader")
	end, 14)
	local shrine = stall(Vector3.new(-26, 0, 14), 120, "⬆️ Upgrade Shrine", Color3.fromRGB(150, 90, 210), plaza, "Shrine")
	shrine.Name = "ShrineCounter"
	World.Prompt(shrine, "Upgrade", "Shrine", 0, function(player)
		Net:Send(player, "OpenPanel", "Upgrade")
	end, 14)
	local board = newPart({
		Name = "GuideBoard",
		Size = Vector3.new(9, 6, 0.6),
		CFrame = CFrame.new(16, 4.5, 22) * CFrame.Angles(0, math.rad(200), 0),
		Color = Color3.fromRGB(90, 60, 40),
		Material = Enum.Material.WoodPlanks,
	}, plaza)
	World.Billboard(
		board,
		"☀️ Gather by day  •  🔨 Build at home\n🌙 Raiders attack at night!",
		Color3.fromRGB(255, 235, 190),
		0,
		9,
		4
	)
	World.Prompt(board, "How to play", "Guide", 0, function(player)
		Net:Send(player, "OpenPanel", "HowTo")
	end, 12)
	-- lamps around the plaza, signposts on the roads
	for i = 0, 7 do
		lamp(Util.Polar(i * 45 + 22.5, Config.World.Plaza - 4), plaza)
	end
	for _, angle in World.Roads do
		for index = 1, #Config.World.Zones do
			local zone = Config.World.Zones[index]
			local inner = Config.World.Zones[index - 1].Outer
			local spot = Util.Polar(angle + 1.8, inner + 4)
			local y = World.GroundY(spot.X, spot.Z)
			local post = newPart({
				Name = "Signpost",
				Size = Vector3.new(0.6, 7, 0.6),
				CFrame = CFrame.new(spot.X, y + 3.5, spot.Z),
				Color = Color3.fromRGB(110, 75, 45),
				Material = Enum.Material.Wood,
			}, plaza)
			local sign = World.Billboard(post, "%s %s", zone.Color, 4.6, 8, 1.8, zone.Icon, zone.Name)
			sign.Parent.MaxDistance = 60
		end
	end
end

---------------------------------------------------------------------------
-- 🗺️ places to explore
---------------------------------------------------------------------------
local function chest(poi, position: Vector3, facing: number, parent): Model
	local model = Instance.new("Model")
	model.Name = "Chest"
	local cf = CFrame.new(position) * CFrame.Angles(0, math.rad(facing), 0)
	local box = newPart({
		Name = "Box",
		Size = Vector3.new(4, 2.4, 2.6),
		CFrame = cf * CFrame.new(0, 1.2, 0),
		Color = Color3.fromRGB(130, 85, 45),
		Material = Enum.Material.WoodPlanks,
	}, model)
	newPart({
		Name = "Lid",
		Size = Vector3.new(4.1, 0.8, 2.7),
		CFrame = cf * CFrame.new(0, 2.8, 0),
		Color = Color3.fromRGB(110, 70, 40),
		Material = Enum.Material.WoodPlanks,
	}, model)
	for _, x in { -1.6, 1.6 } do
		newPart({
			Name = "Band",
			Size = Vector3.new(0.3, 3.3, 2.8),
			CFrame = cf * CFrame.new(x, 1.6, 0),
			Color = Color3.fromRGB(255, 205, 60),
			Material = Enum.Material.Metal,
		}, model)
	end
	local sparkle = Instance.new("Sparkles")
	sparkle.SparkleColor = Color3.fromRGB(255, 230, 120)
	sparkle.Parent = box
	model.PrimaryPart = box
	model:SetAttribute("ChestId", poi.Id)
	model.Parent = parent
	World.Chests[poi.Id] = { Model = model, POI = poi, Position = box.Position }
	World.Prompt(box, "Open", "Chest", Config.ChestOpenSeconds, function(player)
		Services.ResourceService:OpenChest(player, poi.Id)
	end, 10)
	return model
end

local function hut(cf: CFrame, w: number, d: number, h: number, wallColor: Color3, roofColor: Color3, parent)
	-- 4 walls with a door gap at the front (-Z), a pitched roof
	local t = 0.8
	newPart({
		Name = "Wall",
		Size = Vector3.new(w, h, t),
		CFrame = cf * CFrame.new(0, h / 2, d / 2),
		Color = wallColor,
		Material = Enum.Material.WoodPlanks,
	}, parent)
	newPart({
		Name = "Wall",
		Size = Vector3.new(t, h, d),
		CFrame = cf * CFrame.new(-w / 2, h / 2, 0),
		Color = wallColor,
		Material = Enum.Material.WoodPlanks,
	}, parent)
	newPart({
		Name = "Wall",
		Size = Vector3.new(t, h, d),
		CFrame = cf * CFrame.new(w / 2, h / 2, 0),
		Color = wallColor,
		Material = Enum.Material.WoodPlanks,
	}, parent)
	local side = (w - 5) / 2
	for _, x in { -(w / 2 - side / 2), w / 2 - side / 2 } do
		newPart({
			Name = "Wall",
			Size = Vector3.new(side, h, t),
			CFrame = cf * CFrame.new(x, h / 2, -d / 2),
			Color = wallColor,
			Material = Enum.Material.WoodPlanks,
		}, parent)
	end
	newPart({
		Name = "Lintel",
		Size = Vector3.new(5, h - 6, t),
		CFrame = cf * CFrame.new(0, 6 + (h - 6) / 2, -d / 2),
		Color = wallColor,
		Material = Enum.Material.WoodPlanks,
	}, parent)
	for _, s in { -1, 1 } do
		newPart({
			Name = "Roof",
			Size = Vector3.new(w / 2 / math.cos(math.rad(30)) + 1.2, 0.6, d + 2),
			CFrame = cf * CFrame.new(s * w / 4, h + w / 4 * math.tan(math.rad(30)), 0) * CFrame.Angles(0, 0, math.rad(-s * 30)),
			Color = roofColor,
			Material = Enum.Material.Slate,
		}, parent)
	end
end

local function buildPOI(poi)
	local places = folder("Places", map)
	local center = Util.Polar(poi.Angle, poi.Distance)
	center = World.Ground(center)
	local model = Instance.new("Model")
	model.Name = poi.Id
	model:SetAttribute("POI", poi.Id)
	model.Parent = places
	local record = { Def = poi, Position = center, Clear = 34 }
	World.POIs[poi.Id] = record
	local face = poi.Angle + 180 -- toward the village
	local cf = CFrame.new(center) * CFrame.Angles(0, math.rad(face), 0)
	if poi.Kind == "Pond" then
		-- a dock and a little hut by the water
		hut(cf * CFrame.new(-12, 0, -4), 10, 8, 8, Color3.fromRGB(150, 110, 70), Color3.fromRGB(90, 120, 150), model)
		for i = 0, 3 do
			newPart({
				Name = "Dock",
				Size = Vector3.new(4, 0.6, 3),
				CFrame = cf * CFrame.new(4, 0.6, 6 + i * 3),
				Color = Color3.fromRGB(140, 100, 60),
				Material = Enum.Material.WoodPlanks,
			}, model)
		end
		chest(poi, (cf * CFrame.new(-12, 0.5, -2)).Position, face, model)
	elseif poi.Kind == "Tower" then
		-- a tall wooden watchtower (climb the ladder!)
		for _, p in { { -3, -3 }, { 3, -3 }, { -3, 3 }, { 3, 3 } } do
			newPart({
				Name = "Leg",
				Size = Vector3.new(1, 26, 1),
				CFrame = cf * CFrame.new(p[1], 13, p[2]),
				Color = Color3.fromRGB(120, 85, 50),
				Material = Enum.Material.Wood,
			}, model)
		end
		newPart({
			Name = "Deck",
			Size = Vector3.new(9, 1, 9),
			CFrame = cf * CFrame.new(0, 26, 0),
			Color = Color3.fromRGB(140, 100, 60),
			Material = Enum.Material.WoodPlanks,
		}, model)
		newPart({
			Name = "Roof",
			Size = Vector3.new(10, 1, 10),
			CFrame = cf * CFrame.new(0, 33, 0),
			Color = Color3.fromRGB(150, 60, 50),
			Material = Enum.Material.Slate,
		}, model)
		local ladder = Instance.new("TrussPart")
		ladder.Name = "Ladder"
		ladder.Anchored = true
		ladder.Size = Vector3.new(2, 26, 2)
		ladder.CFrame = cf * CFrame.new(0, 13, -4.6)
		ladder.Color = Color3.fromRGB(110, 75, 45)
		ladder.Parent = model
		chest(poi, (cf * CFrame.new(0, 26.5, 1.5)).Position, face, model)
	elseif poi.Kind == "Cabin" then
		hut(cf, 16, 12, 9, Color3.fromRGB(120, 85, 55), Color3.fromRGB(70, 70, 80), model)
		chest(poi, (cf * CFrame.new(0, 0.4, 3)).Position, face, model)
		newPart({
			Name = "Barrel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 2.4, 2.4),
			CFrame = cf * CFrame.new(10, 1.5, -6) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(120, 80, 45),
			Material = Enum.Material.Wood,
		}, model)
	elseif poi.Kind == "Mine" then
		-- a rocky entrance with timber beams, rails and a cart
		workspace.Terrain:FillBall(center + Vector3.new(0, -2, 0) + (cf.LookVector * -14), 18, Enum.Material.Rock)
		for _, x in { -4, 4 } do
			newPart({
				Name = "Beam",
				Size = Vector3.new(1.2, 9, 1.2),
				CFrame = cf * CFrame.new(x, 4.5, 6),
				Color = Color3.fromRGB(110, 75, 45),
				Material = Enum.Material.Wood,
			}, model)
		end
		newPart({
			Name = "Beam",
			Size = Vector3.new(10, 1.2, 1.2),
			CFrame = cf * CFrame.new(0, 9, 6),
			Color = Color3.fromRGB(110, 75, 45),
			Material = Enum.Material.Wood,
		}, model)
		for _, x in { -1.2, 1.2 } do
			newPart({
				Name = "Rail",
				Size = Vector3.new(0.3, 0.3, 18),
				CFrame = cf * CFrame.new(x, 0.3, -3),
				Color = Color3.fromRGB(90, 90, 95),
				Material = Enum.Material.Metal,
			}, model)
		end
		newPart({
			Name = "Cart",
			Size = Vector3.new(3, 2, 4),
			CFrame = cf * CFrame.new(0, 1.4, -6),
			Color = Color3.fromRGB(100, 80, 60),
			Material = Enum.Material.Metal,
		}, model)
		chest(poi, (cf * CFrame.new(5, 0.4, -10)).Position, face, model)
		record.Clear = 40
	elseif poi.Kind == "Camp" then
		-- tents, a fire, crates and a flag: bandits guard the chest
		local elite = poi.Elite == true
		local fabric = if elite then Color3.fromRGB(70, 90, 140) else Color3.fromRGB(150, 50, 45)
		for i, p in { { -10, 6 }, { 10, 6 }, { 0, -10 } } do
			local tent = Instance.new("WedgePart")
			tent.Name = "Tent"
			tent.Anchored = true
			tent.Size = Vector3.new(7, 6, 6)
			tent.CFrame = cf * CFrame.new(p[1], 3, p[2]) * CFrame.Angles(0, math.rad(i * 70), 0)
			tent.Color = fabric
			tent.Material = Enum.Material.Fabric
			tent:SetAttribute("Decor", "Tent")
			tent:SetAttribute("Height", 7)
			tent:SetAttribute("Base", World.Ground((cf * CFrame.new(p[1], 0, p[2])).Position))
			tent:SetAttribute("Yaw", math.rad(face + i * 70))
			tent.Parent = model
		end
		local logs = newPart({
			Name = "Campfire",
			Size = Vector3.new(3, 0.8, 3),
			CFrame = cf * CFrame.new(0, 0.4, 0),
			Color = Color3.fromRGB(80, 55, 35),
			Material = Enum.Material.Wood,
		}, model)
		local fire = Instance.new("Fire")
		fire.Size = 4
		fire.Parent = logs
		-- the camp fire glows at night: you can spot camps from far away
		local campLight = Instance.new("PointLight")
		campLight.Color = Color3.fromRGB(255, 150, 70)
		campLight.Range = 26
		campLight.Brightness = 1.6
		campLight.Parent = logs
		logs:SetAttribute("Decor", "Firepit")
		logs:SetAttribute("Height", 3.4)
		logs:SetAttribute("Width", 4.5) -- (scale by the ring of stones, not the flame)
		logs:SetAttribute("Base", World.Ground(logs.Position))
		if not elite then
			-- a ring of fences (art) with gaps
			for k = 0, 7 do
				if k % 4 ~= 0 then
					local a = k * 45 + 22.5
					local at = World.Ground(center + Util.Polar(a + face, 19))
					artSpot("Fence", at, 3.2, math.rad(a + face) + math.pi / 2, model)
				end
			end
		else
			for _, side in { -1, 1 } do
				local at = World.Ground(center + Util.Polar(face + side * 55, 23))
				artSpot("Watchtower", at, 16, math.rad(face), model)
			end
		end
		artSpot("Wagon", World.Ground((cf * CFrame.new(12, 0, -12)).Position), 5, math.rad(face + 40), model)
		newPart({
			Name = "Pole",
			Size = Vector3.new(0.5, 14, 0.5),
			CFrame = cf * CFrame.new(-14, 7, -6),
			Color = Color3.fromRGB(70, 60, 50),
			Material = Enum.Material.Wood,
		}, model)
		newPart({
			Name = "Flag",
			Size = Vector3.new(0.2, 3, 5),
			CFrame = cf * CFrame.new(-14, 12.5, -3.4),
			Color = Color3.fromRGB(30, 30, 30),
			Material = Enum.Material.Fabric,
		}, model)
		if elite then
			-- a wooden palisade around the outpost
			for i = 0, 11 do
				if i ~= 0 then
					local a = i * 30
					local spot = center + Util.Polar(a + face, 20)
					newPart({
						Name = "Stake",
						Size = Vector3.new(1.6, 9, 9),
						CFrame = CFrame.lookAt(spot + Vector3.new(0, 4.5, 0), center + Vector3.new(0, 4.5, 0)),
						Color = Color3.fromRGB(110, 80, 50),
						Material = Enum.Material.Wood,
					}, model)
				end
			end
		end
		chest(poi, (cf * CFrame.new(6, 0.4, -4)).Position, face, model)
		record.Clear = 36
	elseif poi.Kind == "Ruins" then
		-- broken pillars in a circle and a glowing statue (a blessing)
		for i = 0, 7 do
			local h = rng:NextNumber(6, 16)
			local spot = center + Util.Polar(i * 45, 15)
			newPart({
				Name = "Pillar",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(h, 3, 3),
				CFrame = CFrame.new(spot + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(210, 200, 180),
				Material = Enum.Material.Marble,
			}, model)
		end
		local statue = newPart({
			Name = "Statue",
			Size = Vector3.new(4, 9, 4),
			CFrame = cf * CFrame.new(0, 4.5, 0),
			Color = Color3.fromRGB(235, 220, 170),
			Material = Enum.Material.Marble,
		}, model)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 220, 120)
		glow.Range = 18
		glow.Parent = statue
		World.Billboard(statue, "🏛️ Ancient Statue\nTouch for a blessing", Color3.fromRGB(255, 230, 150), 7, 10, 2.6)
		World.Prompt(statue, "Pray", "Statue", 1.5, function(player)
			Services.SurvivalService:Bless(player, poi.Blessing or "Might", poi.Id)
		end, 12)
		chest(poi, (cf * CFrame.new(0, 0.4, -8)).Position, face, model)
	elseif poi.Kind == "Forge" then
		-- an old forge in the ash: basalt walls, a great anvil, a lava trough
		workspace.Terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -1.9, 0)), 4.2, 22, Enum.Material.Basalt)
		for i = 0, 5 do
			local spot = center + Util.Polar(i * 60 + 30, 17)
			local h = rng:NextNumber(7, 12)
			newPart({
				Name = "Wall",
				Size = Vector3.new(9, h, 3),
				CFrame = CFrame.lookAt(spot + Vector3.new(0, h / 2, 0), center + Vector3.new(0, h / 2, 0)),
				Color = Color3.fromRGB(55, 48, 52),
				Material = Enum.Material.Basalt,
			}, model)
		end
		newPart({
			Name = "AnvilBase",
			Size = Vector3.new(3, 3, 2.4),
			CFrame = cf * CFrame.new(0, 1.5, 0),
			Color = Color3.fromRGB(60, 55, 60),
			Material = Enum.Material.Slate,
		}, model)
		newPart({
			Name = "Anvil",
			Size = Vector3.new(6, 1.6, 2.6),
			CFrame = cf * CFrame.new(0, 3.8, 0),
			Color = Color3.fromRGB(70, 70, 80),
			Material = Enum.Material.Metal,
		}, model)
		local trough = newPart({
			Name = "LavaTrough",
			Size = Vector3.new(10, 0.6, 3),
			CFrame = cf * CFrame.new(0, 0.5, 6),
			Color = Color3.fromRGB(255, 110, 30),
			Material = Enum.Material.Neon,
			CanCollide = false,
		}, model)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 120, 50)
		glow.Range = 24
		glow.Brightness = 1.5
		glow.Parent = trough
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(60, 50, 50)
		smoke.Opacity = 0.15
		smoke.RiseVelocity = 6
		smoke.Size = 6
		smoke.Parent = trough
		chest(poi, (cf * CFrame.new(0, 0.4, -9)).Position, face, model)
		record.Clear = 26
	elseif poi.Kind == "Cave" then
		-- a crystal-studded rock dome with an opening toward the village
		workspace.Terrain:FillBall(center + Vector3.new(0, 4, 0), 24, Enum.Material.Rock)
		workspace.Terrain:FillBall(center + Vector3.new(0, 4, 0), 18, Enum.Material.Air)
		workspace.Terrain:FillBlock(cf * CFrame.new(0, 6, -20), Vector3.new(12, 12, 14), Enum.Material.Air)
		workspace.Terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -2, 0)), 4, 18, Enum.Material.Slate)
		for i = 0, 9 do
			local spot = center + Util.Polar(i * 36, 15) + Vector3.new(0, rng:NextNumber(1, 6), 0)
			local crystal = newPart({
				Name = "Crystal",
				Size = Vector3.new(2, rng:NextNumber(4, 8), 2),
				CFrame = CFrame.new(spot) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), rng:NextNumber(-0.5, 0.5)),
				Color = Color3.fromRGB(120, 220, 255),
				Material = Enum.Material.Glass,
				Transparency = 0.15,
				CanCollide = false,
			}, model)
			if i % 3 == 0 then
				local light = Instance.new("PointLight")
				light.Color = crystal.Color
				light.Range = 16
				light.Parent = crystal
			end
		end
		chest(poi, (cf * CFrame.new(0, 0.4, 8)).Position, face, model)
		record.Clear = 30
	end
	-- a beacon name over every place (seen from afar)
	local marker = newPart({
		Name = "Marker",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(center + Vector3.new(0, 30, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, model)
	-- (red over bandit camps; the 🗺️ map shows every place from anywhere)
	local danger = poi.Guards ~= nil or poi.Kind == "Camp"
	local label = World.Billboard(
		marker,
		"%s %s",
		if danger then Color3.fromRGB(255, 140, 120) else Color3.fromRGB(255, 240, 200),
		0,
		12,
		2.4,
		poi.Icon,
		poi.Name
	)
	label.Parent.MaxDistance = 220
end

---------------------------------------------------------------------------
-- light
---------------------------------------------------------------------------
local function setupLighting()
	Lighting.ClockTime = 13
	Lighting.Brightness = 2
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.Ambient = Color3.fromRGB(90, 90, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(130, 130, 140)
	Lighting.GlobalShadows = true
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.28
	atmosphere.Haze = 1.2
	atmosphere.Color = Color3.fromRGB(200, 215, 230)
	atmosphere.Decay = Color3.fromRGB(110, 120, 140)
	atmosphere.Parent = Lighting
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
	bloom.Intensity = 0.25
	bloom.Size = 18
	bloom.Threshold = 2
	bloom.Parent = Lighting
	local grade = Lighting:FindFirstChild("Grade") or Instance.new("ColorCorrectionEffect")
	grade.Name = "Grade"
	grade.Saturation = 0.12
	grade.Contrast = 0.05
	grade.Parent = Lighting
	local sky = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
	sky.StarCount = 5000
	sky.MoonAngularSize = 16 -- a big moon over raid nights
	sky.SunAngularSize = 18
	sky.Parent = Lighting
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect") or Instance.new("SunRaysEffect")
	rays.Intensity = 0.06
	rays.Spread = 0.8
	rays.Parent = Lighting
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.7
	Lighting.ShadowSoftness = 0.25
end

function World:Init(services)
	Services = services
	local old = workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = workspace
	folder("Nodes", map)
	folder("Enemies", map)
	folder("Drops", map)
	folder("Bases", map)
	-- places first (the terrain keeps clear of them)
	for _, poi in Config.POIs do
		World.POIs[poi.Id] = { Def = poi, Position = Util.Polar(poi.Angle, poi.Distance), Clear = 34 }
	end
	setupLighting()
	local ok, err = pcall(landscape)
	if not ok then
		warn("[World] landscape failed: " .. tostring(err))
	end
	buildPlaza()
	for _, poi in Config.POIs do
		local built, problem = pcall(buildPOI, poi)
		if not built then
			warn("[World] place " .. poi.Id .. " failed: " .. tostring(problem))
		end
	end
	pcall(World.ScanObstacles, World)
end

-- wait (briefly) until the hills are solid, so things placed on the ground
-- land on top of them instead of at their foot
function World:WaitForTerrain(timeout: number?): boolean
	if not terrainProbe then
		return true
	end
	local deadline = os.clock() + (timeout or 6)
	while os.clock() < deadline do
		if World.GroundY(terrainProbe.X, terrainProbe.Z) > 1 then
			return true
		end
		task.wait()
	end
	return false
end

function World:Folder(name: string): Folder
	return folder(name, map)
end

-- the zone a position is in (0 village .. 4 peaks)
function World:ZoneAt(position: Vector3): number
	return Util.ZoneAt(Config, position)
end

-- the nearest water (pond / well) to a position: record, distance
function World:NearestWater(position: Vector3)
	local best, bestDistance = nil, math.huge
	for _, water in World.Water do
		local d = Util.FlatDistance(water.Position, position) - water.Radius
		if d < bestDistance then
			best, bestDistance = water, d
		end
	end
	return best, bestDistance
end

return World
