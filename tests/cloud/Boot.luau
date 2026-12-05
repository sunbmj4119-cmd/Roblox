-- Cloud test: boot the real server services (like Main.server.luau) on a
-- Roblox server, then check the world: terrain, plaza, zones, resource
-- nodes, POIs + chests, the 8 home plots, every structure model, the free
-- art packs, and every enemy / animal look.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local results = { errors = {}, passed = 0 }
local function fail(message)
	table.insert(results.errors, message)
end
local function check(ok, message)
	if ok then
		results.passed += 1
	else
		fail(message)
	end
end

-- boot (same order as Main.server.luau)
local folder = ServerScriptService.Server.Services
local ORDER = {
	"Analytics",
	"DataService",
	"WorldService",
	"ArtService",
	"InventoryService",
	"ProgressionService",
	"CharacterService",
	"BaseService",
	"ResourceService",
	"CraftingService",
	"EnemyService",
	"VillagerService",
	"CombatService",
	"DefenseService",
	"AutomationService",
	"SurvivalService",
	"RaidService",
	"LeaderboardService",
	"DailyService",
	"CoopService",
	"MonetizationService",
	"DevService",
}
local S = {}
local started = os.clock()
for _, name in ORDER do
	local ok, mod = pcall(require, folder[name])
	if ok then
		S[name] = mod
	else
		fail("require " .. name .. ": " .. tostring(mod))
	end
end
for _, name in ORDER do
	if S[name] and S[name].Init then
		local ok, err = pcall(S[name].Init, S[name], S)
		if not ok then
			fail("init " .. name .. ": " .. tostring(err))
		end
	end
end
for _, name in ORDER do
	if S[name] and name ~= "DataService" and S[name].Start then
		local t = os.clock()
		local ok, err = pcall(S[name].Start, S[name])
		if not ok then
			fail("start " .. name .. ": " .. tostring(err))
		end
		local took = os.clock() - t
		if took > 1 then
			results["start_" .. name] = math.floor(took * 10) / 10
		end
	end
end
pcall(S.DataService.Start, S.DataService)
results.bootSeconds = math.floor((os.clock() - started) * 10) / 10

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local StructureModel = require(Shared.StructureModel)
local World = S.WorldService

-- wait for the art packs and the enemy looks (they load in the background)
local requiredPacks = 0
for _, pack in Config.Art.Packs do
	if not pack.Optional then
		requiredPacks += 1
	end
end
local deadline = os.clock() + 60
while os.clock() < deadline do
	local ready = (S.ArtService.Loaded or 0) >= requiredPacks and S.ArtService.Ready == true
	for kind, def in Config.Enemies do
		if def.Human and not S.EnemyService:TemplateReady(kind) then
			ready = false
		end
	end
	if ready then
		break
	end
	task.wait(1)
end
task.wait(2)

---------------------------------------------------------------------------
-- the world
---------------------------------------------------------------------------
local map = workspace:FindFirstChild("Map")
check(map ~= nil, "no Map folder")
for _, name in { "Nodes", "Enemies", "Drops", "Bases", "Plaza" } do
	check(map and map:FindFirstChild(name) ~= nil, "Map." .. name .. " missing")
end
local spawnLocation = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
check(spawnLocation ~= nil, "no SpawnLocation")
local spawnGround = World.GroundY(Config.World.SpawnPosition.X, Config.World.SpawnPosition.Z)
results.spawnGround = math.floor(spawnGround * 10) / 10
check(spawnGround > -6 and spawnGround < 12, "spawn ground height looks wrong: " .. spawnGround)
check(World.TraderPosition ~= nil, "no trader")
check(workspace:FindFirstChild("TraderCounter", true) ~= nil, "the client can't find the trader counter")
-- 🌋 the Ember Wastes: lava pools, obsidian veins, the forge
check(#World.LavaPools >= 6, "few lava pools: " .. #World.LavaPools)
check(World.POIs.EmberForge ~= nil, "no Ember Forge")
results.lavaPools = #World.LavaPools
local water, waterDistance = World:NearestWater(Vector3.new(0, 0, 0))
check(water ~= nil and waterDistance < 300, "no water near the village")

-- zones get harder outward
for zone = 0, #Config.World.Zones do
	local def = Config.World.Zones[zone]
	local inner = if zone == 0 then 0 else Config.World.Zones[zone - 1].Outer
	local mid = (inner + def.Outer) / 2
	local at = World:ZoneAt(Util.Polar(37, mid))
	check(at == zone, string.format("ZoneAt(%d) gave %s for zone %d", mid, tostring(at), zone))
end

-- the map's parts (performance)
local parts = 0
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
results.mapParts = parts
check(parts < 30000, "the map has too many parts: " .. parts)

---------------------------------------------------------------------------
-- resource nodes
---------------------------------------------------------------------------
local nodes = S.ResourceService:NodesForTest()
local byKind, byZone = {}, {}
local list = {}
for _, node in nodes do
	byKind[node.Kind] = (byKind[node.Kind] or 0) + 1
	byZone[node.Zone] = (byZone[node.Zone] or 0) + 1
	table.insert(list, node)
end
results.nodes = #list
results.nodeKinds = byKind
results.nodeZones = byZone
check(#list > 300, "too few resource nodes: " .. #list)
for kind in Config.Nodes do
	check((byKind[kind] or 0) > 0, "no " .. kind .. " nodes")
end
for zone = 1, #Config.World.Zones do
	check((byZone[zone] or 0) > 20, "zone " .. zone .. " has few nodes: " .. tostring(byZone[zone]))
end
-- ores live in their own zones; nothing grows in the plaza or on a plot
local layout = Util.PlotLayout(Config)
local half = Config.Base.PlotSize / 2
local badPlot, badPlaza, tooClose, floating = 0, 0, 0, 0
for i, node in list do
	local p = node.Position
	if Util.FlatDistance(p, Vector3.zero) < Config.World.Plaza + 2 then
		badPlaza += 1
	end
	for _, spot in layout do
		local cf = CFrame.lookAt(spot.Center, spot.Center + spot.Facing)
		local l = cf:PointToObjectSpace(p)
		if math.abs(l.X) < half + 2 and math.abs(l.Z) < half + 2 then
			badPlot += 1
		end
	end
	for j = i + 1, math.min(#list, i + 40) do
		if Util.FlatDistance(p, list[j].Position) < 2.5 then
			tooClose += 1
		end
	end
	local ground = World.GroundY(p.X, p.Z)
	if math.abs(ground - p.Y) > 4 then
		floating += 1
		results.floatSamples = results.floatSamples or {}
		if #results.floatSamples < 10 then
			table.insert(
				results.floatSamples,
				string.format("%s z%d (%d,%d) y%.1f ground%.1f", node.Kind, node.Zone, p.X, p.Z, p.Y, ground)
			)
		end
	end
	if not node.Model.Parent or not node.Model.PrimaryPart then
		fail("node without a model / hitbox: " .. node.Kind)
		break
	end
end
check(badPlaza == 0, badPlaza .. " nodes in the plaza")
check(badPlot == 0, badPlot .. " nodes on home plots")
check(tooClose < 10, tooClose .. " nodes on top of each other")
results.floatingNodes = floating
check(floating < #list * 0.05, floating .. " nodes float or are buried")
for _, kind in { "Iron", "Gold", "Diamond" } do
	for _, node in list do
		if node.Kind == kind then
			local need = Config.Nodes[kind].Tier or 1
			check(node.Zone >= 1, kind .. " in the village")
			local _ = need
			break
		end
	end
end
-- the "📍 show me" arrow can find every material from the village
for id, def in Config.Items do
	if def.Find and def.Find ~= "Animal" and def.Find ~= "Water" then
		check(S.ResourceService:NearestNode(def.Find, Vector3.new(0, 0, 0)) ~= nil, "show me can't find " .. id)
	end
end

---------------------------------------------------------------------------
-- POIs and chests
---------------------------------------------------------------------------
local poiCount, chestCount = 0, 0
for _ in World.POIs do
	poiCount += 1
end
for _, chest in World.Chests do
	chestCount += 1
	check(chest.Model and chest.Model.Parent ~= nil, "chest model missing")
end
results.pois = poiCount
results.chests = chestCount
check(poiCount == #Config.POIs, "POIs built: " .. poiCount)
check(chestCount >= 6, "few chests: " .. chestCount)

---------------------------------------------------------------------------
-- home plots
---------------------------------------------------------------------------
local bases = map:FindFirstChild("Bases")
check(bases and #bases:GetChildren() == Config.Base.Plots, "plots built: " .. (if bases then #bases:GetChildren() else 0))
local diag = half * math.sqrt(2)
for i, spot in layout do
	local d = Util.FlatDistance(spot.Center, Vector3.zero)
	check(d - diag > Config.World.Plaza - 6, "plot " .. i .. " overlaps the plaza")
	check(d + diag < Config.World.Zones[0].Outer + 10, "plot " .. i .. " reaches out of the village")
	for j = i + 1, #layout do
		check(Util.FlatDistance(spot.Center, layout[j].Center) > Config.Base.PlotSize, "plots " .. i .. " and " .. j .. " overlap")
	end
	local plot = bases and bases:FindFirstChild("Plot_" .. i)
	check(plot and plot:FindFirstChild("Sign") ~= nil, "plot " .. i .. " has no sign")
	check(plot and plot:FindFirstChild("Structures") ~= nil, "plot " .. i .. " has no structures folder")
	local ground = World.GroundY(spot.Center.X, spot.Center.Z)
	check(ground > -6 and ground < 14, "plot " .. i .. " ground height " .. ground)
end

---------------------------------------------------------------------------
-- every structure builds into a real model
---------------------------------------------------------------------------
local built = 0
for id, def in Config.Structures do
	local ok, model = pcall(StructureModel.Build, id)
	if not ok then
		fail("structure " .. id .. ": " .. tostring(model))
	else
		local n = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		check(n >= 2, "structure " .. id .. " has " .. n .. " parts")
		check(model.PrimaryPart ~= nil, "structure " .. id .. " has no PrimaryPart")
		local _, size = model:GetBoundingBox()
		local footprint = def.Size
		check(
			size.X <= math.max(footprint.X, footprint.Y) + 6 and size.Z <= math.max(footprint.X, footprint.Y) + 6,
			"structure " .. id .. " is much bigger than its footprint"
		)
		model:Destroy()
		built += 1
		local okR, rubble = pcall(StructureModel.Rubble, id)
		check(okR, "rubble " .. id .. ": " .. tostring(rubble))
		if okR then
			rubble:Destroy()
		end
	end
end
results.structuresBuilt = built
for level = 1, #Config.Base.Levels do
	local ok, house = pcall(StructureModel.House, level)
	check(ok, "house " .. level .. ": " .. tostring(house))
	if ok then
		house:Destroy()
	end
end

for level = 1, #Config.Base.Levels do
	local ok, hearth = pcall(StructureModel.Hearth, level)
	check(ok and hearth.PrimaryPart ~= nil, "hearth " .. level .. ": " .. tostring(hearth))
	if ok then
		hearth:Destroy()
	end
end

---------------------------------------------------------------------------
-- villager cages (each at a guarded place, a captive inside) + the board
---------------------------------------------------------------------------
local places = map:FindFirstChild("Places")
for _, id in Config.VillagerOrder do
	local cage = places and places:FindFirstChild("Cage_" .. id)
	check(cage ~= nil, "no cage for " .. id)
	if cage then
		local captive = cage:FindFirstChild(id)
		check(captive ~= nil and captive:FindFirstChildOfClass("Humanoid") ~= nil, id .. " is not in the cage")
		check(cage:FindFirstChildWhichIsA("ProximityPrompt", true) ~= nil, id .. "'s cage has no prompt")
	end
	local def = Config.Villagers[id]
	check(S.EnemyService:CampAlive(def.POI) > 0, id .. "'s cage is not guarded")
end
check(map.Plaza:FindFirstChild("NightsBoard") ~= nil, "no nights leaderboard in the plaza")

---------------------------------------------------------------------------
-- art packs
---------------------------------------------------------------------------
results.artLoaded = S.ArtService.Loaded
results.artSwapped = S.ArtService.Swapped
check((S.ArtService.Loaded or 0) >= requiredPacks - 1, "art packs loaded: " .. tostring(S.ArtService.Loaded))
-- optional props (village / camp models) have spots waiting for them
local OPTIONAL = {}
for _, pack in Config.Art.Packs do
	if pack.Optional then
		OPTIONAL[pack.Kind] = true
	end
end
local spots, optionalArt = 0, 0
for _, d in map:GetDescendants() do
	if d.Name:sub(1, 8) == "ArtSpot_" or (d:GetAttribute("Decor") and d:GetAttribute("KeepLabel")) then
		spots += 1 -- (still waiting: that pack isn't in the owner's inventory)
	elseif d:IsA("Model") and OPTIONAL[d:GetAttribute("Art") or ""] then
		optionalArt += 1
	end
end
results.artSpots = spots
results.optionalArt = optionalArt
check(spots + optionalArt >= 20, "few places for optional art: " .. spots + optionalArt)
local counter = workspace:FindFirstChild("TraderCounter", true)
local prompt = counter and counter:FindFirstChildWhichIsA("ProximityPrompt", true)
check(prompt ~= nil and (optionalArt == 0 or prompt.RequiresLineOfSight == false), "the trader prompt is not reachable")
check(#map.Plaza:GetChildren() > 10 and map.Plaza:FindFirstChild("Lamp") ~= nil, "plaza lamps are not grouped for art")
-- 🛒 the stalls are built from parts (no art swap that can break them)
local stallModel = map.Plaza:FindFirstChild("TraderStall")
check(stallModel ~= nil and stallModel:GetAttribute("Decor") == nil, "the trader stall is missing or still swapped for art")
check(stallModel ~= nil and #stallModel:GetChildren() > 40, "the trader stall looks bare")
local sign = stallModel and stallModel:FindFirstChild("Sign")
check(sign ~= nil and sign:FindFirstChildWhichIsA("SurfaceGui") ~= nil, "the trader stall has no sign")
check(map.Plaza:FindFirstChild("Shrine") ~= nil, "no shrine stall")
local keepers = 0
for _ = 1, 20 do
	keepers = 0
	for _, child in map.Plaza:GetChildren() do
		if child:GetAttribute("Keeper") then
			keepers += 1
		end
	end
	if keepers >= 2 then
		break
	end
	task.wait(0.5)
end
results.keepers = keepers
check(keepers >= 2, "the stall keepers are missing: " .. keepers)
check((S.ArtService.Swapped or 0) > 100, "few placeholders swapped for art: " .. tostring(S.ArtService.Swapped))

---------------------------------------------------------------------------
-- every enemy and animal spawns with a body, a health bar and a weapon
---------------------------------------------------------------------------
local far = Util.Polar(200, 640)
far = World.Ground(far)
for kind, def in Config.Enemies do
	if def.Human then
		check(S.EnemyService:TemplateReady(kind), kind .. " look did not load")
	end
	local ok, record = pcall(
		S.EnemyService.Spawn,
		S.EnemyService,
		kind,
		far + Vector3.new(math.random(-20, 20), 0, math.random(-20, 20)),
		{ Mode = "Wild" }
	)
	if not ok or not record then
		fail("spawn " .. kind .. ": " .. tostring(record))
	else
		local model = record.Model
		check(model and model.Parent ~= nil, kind .. " model not in the world")
		check(record.Root ~= nil, kind .. " has no root")
		check(model and model:GetAttribute("Enemy") ~= nil, kind .. " model not tagged")
		local _, size = model:GetBoundingBox()
		check(size.Y > 1.5 and size.Y < 30, kind .. " height looks wrong: " .. size.Y)
		-- every piece of its body is with it (not left behind where it was built)
		local strays = 0
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and (part.Position - record.Root.Position).Magnitude > 12 * (def.Scale or 1) + (def.Size or 0) * 2 then
				strays += 1
			end
		end
		check(strays == 0, kind .. " has " .. strays .. " body parts far from it")
		if not def.Human then
			-- (feet on the ground: not floating, not sunk)
			local feet = S.EnemyService:FeetForTest(kind) or 0
			check(math.abs(feet) < 0.8, kind .. " floats or sinks: " .. math.floor(feet * 10) / 10)
		end
		pcall(S.EnemyService.Remove, S.EnemyService, record)
	end
end

-- 🔊 every sound, music track and ambient loop is a real audio asset
-- (a wrong number would just be silent in game, so catch it here)
do
	local MarketplaceService = game:GetService("MarketplaceService")
	local ids = {}
	local function add(id, name)
		local number = tonumber(string.match(tostring(id), "%d+"))
		if number then
			ids[number] = ids[number] or name
		end
	end
	for name, sound in Config.Sounds do
		for _, id in if type(sound) == "table" then sound.Ids or {} else { sound } do
			add(id, "sound " .. name)
		end
	end
	for name, id in Config.Music do
		if type(id) == "string" then
			add(id, "music " .. name)
		end
	end
	for name, loop in Config.AmbientLoops or {} do
		add(loop.Id, "ambient " .. name)
	end
	for id, name in ids do
		local ok, info
		for _ = 1, 3 do
			ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, Enum.InfoType.Asset)
			if ok then
				break
			end
			task.wait(1)
		end
		if ok and info then
			check(info.AssetTypeId == 3, name .. " (" .. id .. ") is not an audio asset")
		else
			fail(name .. " (" .. id .. ") could not be looked up: " .. tostring(info))
		end
	end
end

if #results.errors > 0 then
	-- fail the task so tools/release.sh refuses to go live
	error("BOOT TEST FAILED: " .. HttpService:JSONEncode(results))
end
return HttpService:JSONEncode(results)
