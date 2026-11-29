-- Cloud test: boot the real server services (like Main.server.luau) on a
-- Roblox server, then check the world, decorations, plots and guardians.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local results = { errors = {} }
local function fail(message)
	table.insert(results.errors, message)
end

-- boot (same order as Main.server.luau)
local folder = ServerScriptService.Server.Services
local ORDER = {
	"Analytics",
	"DataService",
	"StatsService",
	"MonetizationService",
	"BoostService",
	"EventService",
	"WorldService",
	"ArtService",
	"CharacterService",
	"EconomyService",
	"PetService",
	"MiningService",
	"BaseService",
	"ShardService",
	"TradeService",
	"MeteorService",
	"LuckyService",
	"RivalService",
	"RivalHomes",
	"IncubatorService",
	"ProgressionService",
	"LeaderboardService",
	"DevService",
}
local Services = {}
for _, name in ORDER do
	local ok, mod = pcall(require, folder[name])
	if ok then
		Services[name] = mod
	else
		fail("require " .. name .. ": " .. tostring(mod))
	end
end
for _, name in ORDER do
	local service = Services[name]
	if service and service.Init then
		local ok, err = pcall(service.Init, service, Services)
		if not ok then
			fail("init " .. name .. ": " .. tostring(err))
		end
	end
end
for _, name in ORDER do
	local service = Services[name]
	if service and name ~= "DataService" and service.Start then
		local ok, err = pcall(service.Start, service)
		if not ok then
			fail("start " .. name .. ": " .. tostring(err))
		end
	end
end
pcall(Services.DataService.Start, Services.DataService)
task.wait(2)

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local DecorModel = require(Shared.DecorModel)

-- world
local map = workspace:FindFirstChild("Map")
results.map = map ~= nil
if map then
	results.ores = #map.Ores:GetChildren()
	results.plots = #map.Bases:GetChildren()
	local parts = 0
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	results.mapParts = parts
end

-- every decoration builds into real parts
local decorParts = {}
for id in Config.Decor do
	local ok, model = pcall(DecorModel.Build, Config, id)
	if not ok then
		fail("decor " .. id .. ": " .. tostring(model))
	else
		local n = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		decorParts[id] = n
		if n < 2 then
			fail("decor " .. id .. " has no visible parts")
		end
		model:Destroy()
	end
end
results.decorBuilt = 0
for _ in decorParts do
	results.decorBuilt += 1
end

-- territories: a ring around the crater, inside the district, apart from each other
local Util = require(ReplicatedStorage.Shared.Util)
local layout = Util.PlotLayout(Config)
local half = Config.Base.PlotSize / 2
local village = Config.World.Village
for i, a in layout do
	local c = a.Center
	if not Util.InVillage(Config, c + Vector3.new(0, 3, 0)) then
		fail("plot " .. i .. " outside district")
	end
	local gate = c + a.Facing * half
	if math.abs(((gate - village.Center) * Vector3.new(1, 0, 1)).Magnitude - village.Bowl) > 1 then
		fail("plot " .. i .. " gate is not on the crater rim")
	end
	for j, b in layout do
		if j > i and (a.Center - b.Center).Magnitude < half * 2 * math.sqrt(2) + 10 then
			fail(string.format("plots %d and %d are too close", i, j))
		end
	end
end
-- the crater was carved: its middle is lower than the rim
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }
local function groundAt(p: Vector3): number?
	local hit = workspace:Raycast(Vector3.new(p.X, 60, p.Z), Vector3.new(0, -120, 0), rayParams)
	return hit and hit.Position.Y
end
-- nothing (like an invisible floor) may sit over the crater: people walk on its terrain
local firstHit = workspace:Raycast(village.Center + Vector3.new(20, 60, 20), Vector3.new(0, -120, 0))
if not firstHit or firstHit.Instance ~= workspace.Terrain then
	fail("something covers the crater floor: " .. (if firstHit then firstHit.Instance:GetFullName() else "nothing"))
end
local middle = groundAt(village.Center)
local rim = groundAt(village.Center + Vector3.new(village.Crater + 8, 0, 0))
results.craterDepth = if middle and rim then rim - middle else -1
if not middle or not rim or rim - middle < village.Depth * 0.5 then
	fail("the crater is not carved (middle " .. tostring(middle) .. ", rim " .. tostring(rim) .. ")")
end
local plotModels = map and map:FindFirstChild("Bases") and map.Bases:GetChildren() or {}
results.plots = #plotModels

-- 🎨 the free art packs load (the place owner has them) and replace the decor
local Art = Services.ArtService
for _ = 1, 120 do
	if Art.Ready then
		break
	end
	task.wait(0.5)
end
results.art = { Loaded = Art.Loaded, Swapped = Art.Swapped, Trees = Art:Count("Tree"), Rocks = Art:Count("Rock") }
if not Art.Ready then
	fail("art packs never finished loading")
elseif Art.Loaded < #Config.Art.Packs then
	fail(string.format("only %d of %d art packs loaded", Art.Loaded, #Config.Art.Packs))
end
if Art:Count("Tree") < 10 or Art:Count("Rock") < 5 then
	fail("art kits look empty: " .. Art:Count("Tree") .. " trees, " .. Art:Count("Rock") .. " rocks")
end
local leftover = 0
for _, d in map:GetDescendants() do
	if d:GetAttribute("Decor") then
		leftover += 1
	end
end
results.art.Leftover = leftover
if Art.Swapped < 100 or leftover > 0 then
	fail(string.format("decor not swapped: %d swapped, %d placeholders left", Art.Swapped, leftover))
end
-- nothing from a pack may run code
for _, d in game:GetService("ServerStorage"):GetDescendants() do
	if d:IsA("LuaSourceContainer") then
		fail("a script came in with the art: " .. d:GetFullName())
	end
end
if #plotModels ~= Config.Base.Plots then
	fail("expected " .. Config.Base.Plots .. " plots, got " .. #plotModels)
end
-- every house style builds (walls, gate, border) without errors
results.styles = 0
for styleId in Config.HouseStyles do
	local okStyle, errStyle = pcall(function()
		local fake = { Base = { Level = 3, Skin = styleId } }
		local _, style = Util.HouseStyle(Config, fake)
		assert(style.Wall and style.Trim and style.Ground and style.Pillar, "style fields")
	end)
	if okStyle then
		results.styles += 1
	else
		fail("style " .. styleId .. ": " .. tostring(errStyle))
	end
end
-- lucky blocks spawn (and drop from the sky)
local okLucky, luckyBlock = pcall(Services.LuckyService.Spawn, Services.LuckyService, nil)
if not okLucky or not luckyBlock then
	fail("lucky block: " .. tostring(luckyBlock))
end
-- hall of fame plinths exist
if not (Services.WorldService.StatueSpots and #Services.WorldService.StatueSpots == 3) then
	fail("hall of fame statue spots missing")
end
local okStatue, errStatue = pcall(Services.LeaderboardService.UpdateStatues)
if not okStatue then
	fail("statues: " .. tostring(errStatue))
end

-- shards + guardian: spawn an Epic star with a guardian in the hub
local shards = Services.ShardService
local spot = Vector3.new(-30, 0, 10)
local ok, err = pcall(function()
	shards:SpawnGround({ Kind = "Egg", Rarity = "Epic", Egg = "Meadow" }, spot, nil, { Beacon = true, WithGuardian = true })
end)
if not ok then
	fail("spawn star: " .. tostring(err))
end
task.wait(0.5)
local guardian = map and map.Shards:FindFirstChild("StarGuardian")
results.guardianSpawned = guardian ~= nil
if guardian then
	-- push it 30 studs away from its star: it must walk back on its own
	local record = shards:GuardiansForTest()[guardian]
	record.Position = record.Home + Vector3.new(36, 0, 0)
	local startGap = (record.Position - record.Home).Magnitude
	task.wait(1.5)
	local root = guardian:FindFirstChild("HumanoidRootPart")
	local endGap = ((root.Position - record.Home) * Vector3.new(1, 0, 1)).Magnitude
	results.guardianWalked = math.floor((startGap - endGap) * 10) / 10
	results.guardianY = math.floor(root.Position.Y * 10) / 10
	if results.guardianWalked < 15 then
		fail("guardian did not walk home: " .. results.guardianWalked)
	end
	if root.Position.Y < 0.5 or root.Position.Y > 4 then
		fail("guardian height looks wrong: " .. root.Position.Y)
	end
	-- a bonk stuns it: it must stand still
	record.StunnedUntil = os.clock() + 1
	local before = record.Position
	record.Position = record.Home + Vector3.new(30, 0, 0)
	before = record.Position
	task.wait(0.6)
	results.guardianStunMoved = math.floor((record.Position - before).Magnitude * 10) / 10
	if results.guardianStunMoved > 0.1 then
		fail("stunned guardian kept moving")
	end
end

-- a falling star picks a valid spot and lands
local ok2, err2 = pcall(function()
	shards:FallingStar(1)
end)
if not ok2 then
	fail("falling star: " .. tostring(err2))
end
task.wait(2.5)
results.groundShards = 0
for _, child in map.Shards:GetChildren() do
	if child.Name:sub(1, 6) == "Shard_" then
		results.groundShards += 1
	end
end
if #results.errors > 0 then
	-- fail the task so tools/release.sh refuses to go live
	error("BOOT TEST FAILED: " .. HttpService:JSONEncode(results))
end
return HttpService:JSONEncode(results)
