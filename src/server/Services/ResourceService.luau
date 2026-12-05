--[[
	ResourceService: everything you collect out there (docs/NIGHT_RAID.md §2-3).

	  🌳 nodes: trees, rocks, iron / gold / diamond ore, berry bushes. Hit them
	     with the right tool (the best one you own is used); they run out and
	     grow back. Ore needs a good enough pickaxe.
	  💧 water: drink at a pond / the well, or fill a bucket
	  📦 chests at the places to explore (every 20 min), supply drops
	  🎒 the bag you drop when you fall in the wild
	  📍 "show me": the nearest place to get an item
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Resource = {}
local Services
local Data
local World
local Art

local rng = Random.new(77001)
local nodes = {} -- [Model] = node record
local lastGather = {} -- [player] = os.clock()
local bags = {} -- [Model] = { Owner, Items, Expires }
local supply = nil -- { Model, Zone, Position, Expires, Opened }
local CHEST_COOLDOWN = 20 * 60

local NODE_LOOK = {
	Tree = { Art = "Tree", Tint = nil, Radius = 3 },
	Pine = { Art = "Tree", Tint = Color3.fromRGB(60, 115, 75), Radius = 3 },
	Rock = { Art = "Rock", Tint = Color3.fromRGB(150, 148, 145), Radius = 3.2 },
	Iron = { Art = "Rock", Tint = Color3.fromRGB(125, 105, 95), Crystal = Color3.fromRGB(205, 120, 80), Radius = 3.2 },
	Gold = { Art = "Rock", Tint = Color3.fromRGB(190, 160, 115), Crystal = Color3.fromRGB(255, 200, 50), Radius = 3.2 },
	Diamond = { Art = "Rock", Tint = Color3.fromRGB(120, 130, 150), Cluster = true, Radius = 3.4 },
	Obsidian = { Art = "Rock", Tint = Color3.fromRGB(45, 38, 55), Crystal = Color3.fromRGB(170, 90, 255), Radius = 3.2 },
	Bush = { Art = "Flower", Tint = nil, Berries = true, Radius = 2.6 },
}

---------------------------------------------------------------------------
-- node looks
---------------------------------------------------------------------------
local function placeholder(kind: string, base: Vector3, height: number, tint: Color3?, parent: Instance)
	-- plain parts now; ArtService swaps them for real models once loaded
	local model = Instance.new("Model")
	model.Name = kind
	model:SetAttribute("Decor", kind)
	model:SetAttribute("Height", height)
	model:SetAttribute("Base", base)
	if tint then
		model:SetAttribute("Tint", tint)
	end
	if kind == "Tree" then
		World.NewPart({
			Name = "Trunk",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height * 0.55, 1.6, 1.6),
			CFrame = CFrame.new(base + Vector3.new(0, height * 0.275, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(105, 72, 48),
			Material = Enum.Material.Wood,
			CanQuery = false,
		}, model)
		for i = 1, 3 do
			World.NewPart({
				Name = "Leaves",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * height * 0.42,
				CFrame = CFrame.new(base + Vector3.new(math.cos(i * 2.1) * 1.5, height * 0.68 + i * 0.4, math.sin(i * 2.1) * 1.5)),
				Color = tint or Color3.fromRGB(80, 160, 70),
				Material = Enum.Material.Grass,
				CanCollide = false,
				CanQuery = false,
			}, model)
		end
	elseif kind == "Rock" then
		World.NewPart({
			Name = "Stone",
			Size = Vector3.new(height * 1.2, height, height * 1.1),
			CFrame = CFrame.new(base + Vector3.new(0, height * 0.45, 0)) * CFrame.Angles(0.2, rng:NextNumber(0, 6), 0.15),
			Color = tint or Color3.fromRGB(140, 140, 145),
			Material = Enum.Material.Slate,
			CanQuery = false,
		}, model)
	elseif kind == "Crystal" or kind == "Cluster" then
		World.NewPart({
			Name = "Crystal",
			Size = Vector3.new(height * 0.35, height, height * 0.35),
			CFrame = CFrame.new(base + Vector3.new(0, height * 0.5, 0)) * CFrame.Angles(0.3, rng:NextNumber(0, 6), 0.2),
			Color = tint or Color3.fromRGB(120, 230, 255),
			Material = Enum.Material.Glass,
			CanCollide = false,
			CanQuery = false,
		}, model)
	else
		World.NewPart({
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(height * 1.3, height, height * 1.3),
			CFrame = CFrame.new(base + Vector3.new(0, height * 0.45, 0)),
			Color = Color3.fromRGB(80, 150, 70),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CanQuery = false,
		}, model)
	end
	model.Parent = parent
	return model
end

-- a real model if the art pack is in, else a placeholder
local function visual(kind: string, base: Vector3, height: number, tint: Color3?, parent: Instance)
	local model = Art and Art:Make(kind, base, height, tint)
	if model then
		model.Parent = parent
		return model
	end
	return placeholder(kind, base, height, tint, parent)
end

local function buildLook(node)
	local look = NODE_LOOK[node.Kind]
	local holder = node.Model:FindFirstChild("Look")
	if holder then
		holder:Destroy()
	end
	holder = Instance.new("Folder")
	holder.Name = "Look"
	holder.Parent = node.Model
	local base = node.Position
	local height = node.Def.Height * node.Scale
	visual(look.Art, base, height, look.Tint, holder)
	if look.Crystal then
		for i = 1, 3 do
			local a = (i / 3) * math.pi * 2 + node.Seed
			visual("Crystal", base + Vector3.new(math.cos(a) * 1.4, height * 0.55, math.sin(a) * 1.4), 2.4, look.Crystal, holder)
		end
	elseif look.Cluster then
		visual("Cluster", base + Vector3.new(0, height * 0.5, 0), 5, nil, holder)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(120, 230, 255)
		light.Range = 12
		light.Brightness = 0.8
		light.Parent = node.Hitbox
	end
	if look.Berries then
		for i = 1, 6 do
			local a = i * 1.05 + node.Seed
			World.NewPart({
				Name = "Berry",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.7,
				CFrame = CFrame.new(base + Vector3.new(math.cos(a) * 1.6, height * 0.55 + (i % 3) * 0.5, math.sin(a) * 1.6)),
				Color = Color3.fromRGB(230, 40, 70),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
			}, holder)
		end
	end
end

local function makeNode(kind: string, position: Vector3, zone: number)
	local def = Config.Nodes[kind]
	local look = NODE_LOOK[kind]
	local model = Instance.new("Model")
	model.Name = "Node_" .. kind
	model:SetAttribute("Node", kind)
	model:SetAttribute("Drop", def.Drop)
	model:SetAttribute("Tier", def.Tier)
	model:SetAttribute("Tool", def.Tool or "")
	model:SetAttribute("Zone", zone)
	local scale = rng:NextNumber(0.85, 1.2)
	local height = def.Height * scale
	local hitbox = World.NewPart({
		Name = "Hitbox",
		Size = Vector3.new(look.Radius * 2, math.max(5, height), look.Radius * 2),
		CFrame = CFrame.new(position + Vector3.new(0, math.max(5, height) / 2, 0)),
		Transparency = 1,
		CanCollide = false,
		CanTouch = false,
		CanQuery = true,
	}, model)
	model.PrimaryPart = hitbox
	model.Parent = World:Folder("Nodes")
	local node = {
		Kind = kind,
		Def = def,
		Model = model,
		Hitbox = hitbox,
		Position = position,
		Zone = zone,
		Scale = scale,
		Seed = rng:NextNumber(0, 6),
		Left = def.Amount,
		RespawnAt = nil,
	}
	nodes[model] = node
	buildLook(node)
	-- (enemies walk around trunks and rocks, not through them)
	local look = NODE_LOOK[kind]
	if look then
		World.AddObstacle(
			position,
			look.Radius * (if kind == "Tree" or kind == "Pine" then 0.45 elseif kind == "Bush" then 0.5 else 0.75) * (scale or 1)
		)
	end
	model:SetAttribute("Left", node.Left)
	return node
end

local function deplete(node)
	local look = node.Model:FindFirstChild("Look")
	if look then
		look:Destroy()
	end
	node.Hitbox.CanQuery = false
	node.Model:SetAttribute("Depleted", true)
	node.RespawnAt = os.clock() + node.Def.Respawn * rng:NextNumber(0.85, 1.15)
end

local function regrow(node)
	node.Left = node.Def.Amount
	node.RespawnAt = nil
	node.Hitbox.CanQuery = true
	node.Model:SetAttribute("Depleted", false)
	node.Model:SetAttribute("Left", node.Left)
	buildLook(node)
end

---------------------------------------------------------------------------
-- spawning
---------------------------------------------------------------------------
local occupied = {} -- spatial hash of node spots
local CELL = 8
local function cellKey(x: number, z: number): string
	return math.floor(x / CELL) .. "," .. math.floor(z / CELL)
end

local function spotFree(position: Vector3, spacing: number): boolean
	local cx, cz = math.floor(position.X / CELL), math.floor(position.Z / CELL)
	for dx = -1, 1 do
		for dz = -1, 1 do
			local other = occupied[(cx + dx) .. "," .. (cz + dz)]
			if other and Util.FlatDistance(other, position) < spacing then
				return false
			end
		end
	end
	return true
end

local function claim(position: Vector3)
	occupied[cellKey(position.X, position.Z)] = position
end

local function spawnZone(zone: number)
	local zones = Config.World.Zones
	local inner = if zone == 0 then Config.World.Plaza + 12 else zones[zone - 1].Outer + 6
	local outer = zones[zone].Outer - 6
	for _, entry in Config.ZoneNodes[zone] or {} do
		local kind, count = entry[1], entry[2]
		local made = 0
		for _ = 1, count * 25 do
			if made >= count then
				break
			end
			local spot = Util.Polar(rng:NextNumber(0, 360), math.sqrt(rng:NextNumber(inner * inner, outer * outer)))
			if World.IsClear(spot, 3) and spotFree(spot, 7) then
				local ground = World.Ground(spot)
				if ground.Y > -6 and ground.Y < 30 then
					claim(spot)
					makeNode(kind, ground, zone)
					made += 1
				end
			end
		end
	end
end

local function spawnPOINodes()
	for _, poi in Config.POIs do
		if poi.Nodes then
			local record = World.POIs[poi.Id]
			local center = record and record.Position or Util.Polar(poi.Angle, poi.Distance)
			local kind, count = poi.Nodes[1], poi.Nodes[2]
			for i = 1, count do
				local spot = center + Util.Polar(i * 360 / count + rng:NextNumber(-10, 10), rng:NextNumber(8, 15))
				makeNode(kind, World.Ground(spot), Util.ZoneAt(Config, spot))
			end
		end
	end
end

---------------------------------------------------------------------------
-- gathering
---------------------------------------------------------------------------
local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- the weakest tool of a kind that can do tier (for "needs a Stone Pickaxe")
local function toolNameFor(toolKind: string, tier: number): string
	local bestId, best = nil, nil
	for id, def in Config.Items do
		if def.Kind == "Tool" and def.ToolKind == toolKind and def.Tier >= tier then
			if not best or def.Tier < best.Tier then
				bestId, best = id, def
			end
		end
	end
	return if best then best.Name else (bestId or toolKind)
end

-- one swing at a node; returns the amount you got
function Resource:Gather(player: Player, target: Instance?): number
	local data = Data:Get(player)
	local root = rootOf(player)
	local model = target and (if target:IsA("Model") then target else target:FindFirstAncestorOfClass("Model"))
	local node = model and nodes[model]
	if not data or not root or not node or node.RespawnAt then
		return 0
	end
	local look = NODE_LOOK[node.Kind]
	if Util.FlatDistance(root.Position, node.Position) > Config.Player.ReachNode + look.Radius then
		return 0
	end
	local def = node.Def
	local tool, toolId = nil, nil
	if def.Tool then
		local bestId, best = Util.BestTool(Config, data, def.Tool)
		toolId = bestId
		if not best or best.Tier < def.Tier then
			Net:Notify(player, "🔒 You need a %s for this!", Color3.fromRGB(255, 170, 90), toolNameFor(def.Tool, def.Tier))
			Net:Send(player, "NeedTool", def.Tool, def.Tier)
			return 0
		end
		tool = best
	end
	local cooldown = if tool then tool.Cooldown else 0.5
	local clock = os.clock()
	if clock - (lastGather[player] or 0) < cooldown * 0.8 then
		return 0
	end
	lastGather[player] = clock
	local power = if tool then Util.ToolPower(Config, data, toolId, tool) else nil
	local amount = math.min(node.Left, Util.NodeYield(Config, def, tool, power))
	node.Left -= amount
	node.Model:SetAttribute("Left", node.Left)
	local inventory = Services.InventoryService
	inventory:Add(player, def.Drop, amount, true)
	-- 👑 VIP: +25% (the extra doesn't empty the node)
	if Util.HasPass(data, "VIP") then
		local bonus = amount * 0.25
		local extra = math.floor(bonus) + (if rng:NextNumber() < bonus % 1 then 1 else 0)
		if extra > 0 then
			inventory:Add(player, def.Drop, extra, true)
			amount += extra
		end
	end
	for item, n in def.Bonus or {} do
		if rng:NextNumber() < 0.5 then
			inventory:Add(player, item, n, true)
		end
	end
	data.Stats.Gathered += amount
	Services.ProgressionService:AddXP(player, def.XP * amount)
	if Services.DailyService then
		Services.DailyService.Report(player, "Gather:" .. def.Drop, amount)
	end
	if def.Drop == "Wood" or def.Drop == "Stone" then
		Services.ProgressionService:Tutorial(player, def.Drop, amount)
	end
	Net:Send(player, "Gathered", node.Model, def.Drop, amount, node.Left / def.Amount)
	if node.Left <= 0 then
		deplete(node)
	end
	if Services.CharacterService then
		Services.CharacterService:Swing(player, def.Tool or "Hand")
	end
	return amount
end

---------------------------------------------------------------------------
-- water
---------------------------------------------------------------------------
function Resource:NearWater(player: Player): boolean
	local root = rootOf(player)
	if not root then
		return false
	end
	local _, distance = World:NearestWater(root.Position)
	return distance <= Config.Player.ReachWater
end

function Resource:Drink(player: Player): boolean
	local data = Data:Get(player)
	if not data or not self:NearWater(player) then
		return false
	end
	data.Thirst = math.min(Config.Player.Thirst, data.Thirst + Config.Player.DrinkThirst)
	Data:MarkDirty(player)
	Net:Send(player, "Drank")
	return true
end

function Resource:FillBucket(player: Player): boolean
	local data = Data:Get(player)
	if not data or not self:NearWater(player) then
		return false
	end
	if not Util.BestTool(Config, data, "Bucket") then
		Net:Notify(player, "🧺 Craft a Bucket at your Workbench to carry water!", Color3.fromRGB(255, 200, 120))
		return false
	end
	Services.InventoryService:Add(player, "Water", Config.Player.BucketFill)
	return true
end

---------------------------------------------------------------------------
-- 📦 chests, supply drops, bags
---------------------------------------------------------------------------
function Resource:Discover(player: Player, poiId: string)
	local data = Data:Get(player)
	local poi = World.POIs[poiId]
	if not data or not poi or data.Discovered[poiId] then
		return
	end
	data.Discovered[poiId] = true
	Services.ProgressionService:AddXP(player, 50)
	Net:Notify(player, "🗺️ Discovered: %s %s!", Color3.fromRGB(150, 230, 255), poi.Def.Icon, poi.Def.Name)
	Net:Send(player, "Discovered", poiId)
	Data:MarkDirty(player)
end

function Resource:OpenChest(player: Player, poiId: string): boolean
	local data = Data:Get(player)
	local chest = World.Chests[poiId]
	local root = rootOf(player)
	if not data or not chest or not root or Util.FlatDistance(root.Position, chest.Position) > 14 then
		return false
	end
	local guards = Services.EnemyService and Services.EnemyService:CampAlive(poiId) or 0
	if guards > 0 then
		Net:Notify(player, "🏴 Beat the %d guards first!", Color3.fromRGB(255, 140, 110), guards)
		return false
	end
	local last = data.Chests[poiId] or 0
	local wait = last + CHEST_COOLDOWN - os.time()
	if wait > 0 then
		Net:Notify(player, "📦 Empty - it refills in %s.", Color3.fromRGB(200, 200, 210), Util.FormatTime(wait))
		return false
	end
	data.Chests[poiId] = os.time()
	self:Discover(player, poiId)
	local mult = 1 + (data.Level - 1) * 0.06
	Services.InventoryService:Give(player, chest.POI.Loot, mult)
	Services.ProgressionService:AddXP(player, 30 + 10 * Util.ZoneAt(Config, chest.Position))
	Net:Send(player, "ChestOpened", poiId)
	Data:MarkDirty(player)
	return true
end

local function crateModel(position: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "SupplyDrop"
	local box = World.NewPart({
		Name = "Crate",
		Size = Vector3.new(5, 5, 5),
		CFrame = CFrame.new(position + Vector3.new(0, 2.5, 0)),
		Color = Color3.fromRGB(150, 110, 60),
		Material = Enum.Material.WoodPlanks,
	}, model)
	for _, y in { 0.8, 4.2 } do
		World.NewPart({
			Name = "Band",
			Size = Vector3.new(5.2, 0.4, 5.2),
			CFrame = CFrame.new(position + Vector3.new(0, y, 0)),
			Color = Color3.fromRGB(80, 80, 90),
			Material = Enum.Material.Metal,
		}, model)
	end
	World.NewPart({
		Name = "Chute",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(12, 6, 12),
		CFrame = CFrame.new(position + Vector3.new(0, 12, 0)),
		Color = Color3.fromRGB(230, 70, 70),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CanQuery = false,
	}, model)
	local beam = World.NewPart({
		Name = "Beacon",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(160, 2, 2),
		CFrame = CFrame.new(position + Vector3.new(0, 80, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 200, 80),
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		CanCollide = false,
		CanQuery = false,
	}, model)
	beam.CastShadow = false
	model.PrimaryPart = box
	return model
end

function Resource:SpawnSupply(zone: number?): Vector3?
	if supply and supply.Model then
		supply.Model:Destroy()
	end
	local zones = Config.Events.SupplyDrop.Zones
	zone = zone or zones[rng:NextInteger(1, #zones)]
	local inner = Config.World.Zones[zone - 1].Outer + 20
	local outer = Config.World.Zones[zone].Outer - 20
	local position = nil
	for _ = 1, 200 do
		local spot = Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(inner, outer))
		if World.IsClear(spot, 6) then
			position = World.Ground(spot)
			break
		end
	end
	if not position then
		return nil
	end
	local model = crateModel(position)
	model.Parent = World:Folder("Drops")
	supply = { Model = model, Zone = zone, Position = position, Expires = os.clock() + 240 }
	workspace:SetAttribute("SupplyPos", position)
	workspace:SetAttribute("SupplyZone", zone)
	World.Prompt(model.PrimaryPart, "Open", "Supply Drop", Config.Events.SupplyDrop.OpenSeconds, function(player)
		self:OpenSupply(player)
	end, 12)
	local guards = Config.Events.SupplyDrop.Guards[zone]
	if guards and Services.EnemyService then
		Services.EnemyService:SpawnGuards("Supply", position, guards, false)
	end
	Net:Announce(
		"📦 A supply drop is falling in the %s! First to open it wins.",
		Color3.fromRGB(255, 210, 90),
		Config.World.Zones[zone].Name
	)
	Net:Broadcast("SupplyDrop", position, zone)
	return position
end

function Resource:OpenSupply(player: Player): boolean
	local root = rootOf(player)
	if not supply or supply.Opened or not root or Util.FlatDistance(root.Position, supply.Position) > 14 then
		return false
	end
	local guards = Services.EnemyService and Services.EnemyService:CampAlive("Supply") or 0
	if guards > 0 then
		Net:Notify(player, "📦 Guards are watching it - beat the %d guards first!", Color3.fromRGB(255, 140, 110), guards)
		return false
	end
	supply.Opened = true
	Services.InventoryService:Give(player, Config.Events.SupplyDrop.Loot[supply.Zone] or {})
	Services.ProgressionService:AddXP(player, 80 * supply.Zone)
	Net:Announce("📦 %s opened the supply drop!", Color3.fromRGB(255, 210, 90), player.DisplayName)
	supply.Model:Destroy()
	supply = nil
	workspace:SetAttribute("SupplyPos", nil)
	return true
end

function Resource:SupplyForTest()
	assert(not RunService:IsRunning(), "test hook used on a live server")
	return supply
end

-- 🎒 the bag you drop when you fall in the wild (only you can pick it up)
function Resource:DropBag(player: Player, position: Vector3, items)
	local any = false
	for _, n in items do
		if n > 0 then
			any = true
		end
	end
	if not any then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "LootBag"
	local sack = World.NewPart({
		Name = "Sack",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.6, 2.2, 2.6),
		CFrame = CFrame.new(World.Ground(position) + Vector3.new(0, 1.1, 0)),
		Color = Color3.fromRGB(150, 110, 70),
		Material = Enum.Material.Fabric,
	}, model)
	World.Billboard(sack, "🎒 %s", Color3.fromRGB(255, 230, 170), 3, 8, 1.6, player.DisplayName)
	model.PrimaryPart = sack
	model:SetAttribute("OwnerId", player.UserId)
	model.Parent = World:Folder("Drops")
	bags[model] = { Owner = player, Items = items, Expires = os.clock() + Config.Player.DropSeconds }
	World.Prompt(sack, "Pick up", "Your bag", 0.3, function(who)
		local bag = bags[model]
		if bag and who == bag.Owner then
			bags[model] = nil
			Services.InventoryService:Give(who, bag.Items)
			Net:Notify(who, "🎒 You got your things back!", Color3.fromRGB(120, 255, 160))
			model:Destroy()
		end
	end, 10)
	return model
end

---------------------------------------------------------------------------
-- 📍 where do I get this?
---------------------------------------------------------------------------
function Resource:NearestNode(findKind: string, position: Vector3): Vector3?
	local best, bestDistance = nil, math.huge
	for _, node in nodes do
		local kind = node.Def.Find or node.Kind
		if kind == findKind and not node.RespawnAt then
			local d = Util.FlatDistance(node.Position, position)
			if d < bestDistance then
				best, bestDistance = node.Position, d
			end
		end
	end
	return best
end

function Resource:FindSource(player: Player, itemId: string): Vector3?
	local def = Config.Items[itemId]
	local root = rootOf(player)
	if not def or not def.Find or not root then
		return nil
	end
	if def.Find == "Water" then
		local water = World:NearestWater(root.Position)
		return water and water.Position
	elseif def.Find == "Animal" then
		return Services.EnemyService and Services.EnemyService:NearestAnimal(root.Position, itemId)
	end
	return self:NearestNode(def.Find, root.Position)
end

function Resource:NodesForTest()
	assert(not RunService:IsRunning(), "test hook used on a live server")
	return nodes
end

function Resource:Init(services)
	Services = services
	Data = services.DataService
	World = services.WorldService
	Art = services.ArtService
end

function Resource:Start()
	if not World:WaitForTerrain() then
		warn("[Resource] terrain was not ready - some nodes may sit low")
	end
	for zone = 0, #Config.World.Zones do
		local ok, err = pcall(spawnZone, zone)
		if not ok then
			warn("[Resource] zone " .. zone .. " failed: " .. tostring(err))
		end
	end
	pcall(spawnPOINodes)

	-- regrow, bags expire, supply drops expire
	task.spawn(function()
		while true do
			task.wait(2)
			local clock = os.clock()
			for _, node in nodes do
				if node.RespawnAt and clock >= node.RespawnAt then
					pcall(regrow, node)
				end
			end
			for model, bag in bags do
				if clock >= bag.Expires or not bag.Owner.Parent then
					bags[model] = nil
					model:Destroy()
				end
			end
			if supply and clock >= supply.Expires then
				supply.Model:Destroy()
				supply = nil
				workspace:SetAttribute("SupplyPos", nil)
			end
		end
	end)

	Net:On("Gather", 0.1, function(player, target)
		if typeof(target) == "Instance" then
			self:Gather(player, target)
		end
	end)
	Net:OnRequest("Drink", 0.4, function(player)
		return self:Drink(player)
	end)
	Net:OnRequest("FillBucket", 0.6, function(player)
		return self:FillBucket(player)
	end)
	Net:OnRequest("FindSource", 0.3, function(player, itemId)
		return self:FindSource(player, itemId)
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastGather[player] = nil
	end)
end

return Resource
