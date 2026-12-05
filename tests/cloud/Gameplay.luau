-- Cloud gameplay test: boots the real server services on a Roblox server and
-- plays the survival loop with stand-in players (no real clients needed):
--   Alice (new player): the whole first-day tutorial - chop, mine, build a
--     workbench, craft a stone axe, walls, a tower, eat, survive the night -
--     plus tool tiers, build rules, "📍 show me", and a lost raid (the heart
--     goes out: food taken, structures hurt).
--   Bob (veteran): machines (offline catch-up + a live run), stations and
--     recipes, armor, upgrades, expanding the house, water, the trader,
--     chests, supply drops, combat, towers, traps, bombers, the warlord,
--     wild wolves, a won raid, repairs and removing a structure.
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
		local ok, err = pcall(S[name].Start, S[name])
		if not ok then
			fail("start " .. name .. ": " .. tostring(err))
		end
	end
end
pcall(S.DataService.Start, S.DataService)

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(folder.Net)
local Data = S.DataService
local Base = S.BaseService
local Resource = S.ResourceService
local Enemy = S.EnemyService
local Raid = S.RaidService
local World = S.WorldService
local Inventory = S.InventoryService

-- wait for the bandit looks (they load in the background)
local deadline = os.clock() + 45
while os.clock() < deadline and not Enemy:TemplateReady("Warlord") do
	task.wait(1)
end

---------------------------------------------------------------------------
-- stand-in players
---------------------------------------------------------------------------
local function fakePlayer(id: number, name: string)
	local attrs = {}
	local character = Instance.new("Model")
	character.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.CFrame = CFrame.new(0, 6, 20)
	root.Parent = character
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = character
	character.PrimaryPart = root
	character.Parent = workspace
	local fake = {
		UserId = id,
		Name = name,
		DisplayName = name,
		Parent = game:GetService("Players"),
		Character = character,
		MembershipType = Enum.MembershipType.None,
		LocaleId = "en-us",
	}
	function fake:GetAttribute(key)
		return attrs[key]
	end
	function fake:SetAttribute(key, value)
		attrs[key] = value
	end
	function fake:FindFirstChildOfClass()
		return nil
	end
	function fake:FindFirstChild()
		return nil -- no leaderstats folder for stand-ins
	end
	return fake, root, humanoid
end

local A, rootA = fakePlayer(2001, "Alice")
local B, rootB, humB = fakePlayer(2002, "Bob")

-- Alice: brand new
local dataA = Util.DeepCopy(Data.Template)
-- Bob: a veteran with a workbench, a lab and a gather bot, away for 10 minutes
local dataB = Util.DeepCopy(Data.Template)
dataB.Level = 12
dataB.Tutorial.Done = true
dataB.Tutorial.Step = #Config.Tutorial.Steps + 1
dataB.Flags.HowToSeen = true
dataB.Nights = 2
dataB.Items = { Wood = 600, Stone = 600, Iron = 300, Gold = 120, Diamond = 30, Leather = 60, RawMeat = 10, Berries = 10, Water = 10 }
dataB.Base.Structures = {
	{ Uid = 1, Id = "Workbench", X = -4, Z = 4, R = 0, HP = 200 },
	{ Uid = 2, Id = "Lab", X = -12, Z = -8, R = 0, HP = Config.Structures.Lab.HP },
	{ Uid = 3, Id = "GatherBot", X = -4, Z = -8, R = 0, HP = Config.Structures.GatherBot.HP },
}
dataB.Base.NextUid = 4
dataB.Base.LastOnline = os.time() - 600
for _, pair in { { A, dataA }, { B, dataB } } do
	local errors = Data:InjectForTest(pair[1], pair[2])
	for _, err in errors do
		fail("OnLoaded for " .. pair[1].Name .. ": " .. err)
	end
end
task.wait(0.5)
dataA, dataB = Data:Get(A), Data:Get(B)
local plotA, plotB = Base:PlotOf(A), Base:PlotOf(B)

-- plot space <-> world
local function home(plot, x: number, z: number): CFrame
	local p = (plot.CFrame * CFrame.new(x, 0, z)).Position
	return CFrame.new(p.X, World.GroundY(p.X, p.Z) + 3, p.Z)
end
local function goTo(root: BasePart, position: Vector3)
	root.CFrame = CFrame.new(position.X, World.GroundY(position.X, position.Z) + 3, position.Z)
end
local function count(data, id: string): number
	return Util.Count(data, id)
end
local function nearestNode(kind: string, from: Vector3)
	local best, bestDistance = nil, math.huge
	for _, node in Resource:NodesForTest() do
		if node.Kind == kind and not node.RespawnAt then
			local d = Util.FlatDistance(node.Position, from)
			if d < bestDistance then
				best, bestDistance = node, d
			end
		end
	end
	return best
end
local function gatherUntil(player, root, data, kind: string, item: string, target: number)
	local tries = 0
	while count(data, item) < target and tries < 60 do
		local node = nearestNode(kind, root.Position)
		if not node then
			break
		end
		goTo(root, node.Position + Vector3.new(3, 0, 0))
		Net:CallForTest("Gather", player, node.Model)
		tries += 1
		task.wait(0.5)
	end
	return count(data, item) >= target
end

---------------------------------------------------------------------------
-- 1) both have a home and the starter kit
---------------------------------------------------------------------------
check(plotA ~= nil and plotB ~= nil and plotA ~= plotB, "players got no (separate) plots")
check(A:GetAttribute("PlotIndex") ~= nil, "no PlotIndex attribute")
check(plotA and plotA.Model:FindFirstChild("Hearth") ~= nil, "Alice's plot has no hearth")
check(plotA and plotA.HearthHP == Config.Base.Levels[1].HearthHP, "the heart should start full")
check(Util.Owns(dataA, "WoodAxe") and Util.Owns(dataA, "WoodPickaxe") and Util.Owns(dataA, "WoodClub"), "starter tools / club missing")
check(count(dataA, "Berries") >= 3 and count(dataA, "Water") >= 2, "starter food missing")
check(dataA.Tutorial.Step == 1, "Alice should start at tutorial step 1")
-- Bob's saved structures were rebuilt
local bobModels = 0
for _, model in plotB.Folder:GetChildren() do
	if model:GetAttribute("Uid") then
		bobModels += 1
	end
end
check(bobModels == 3, "Bob's saved structures were not rebuilt: " .. bobModels)

---------------------------------------------------------------------------
-- 2) Alice: chop + mine (tutorial steps 1-2), tool tiers
---------------------------------------------------------------------------
check(gatherUntil(A, rootA, dataA, "Tree", "Wood", 6), "Alice could not chop 6 wood")
check(dataA.Tutorial.Step >= 2, "tutorial step Wood did not finish (step " .. dataA.Tutorial.Step .. ")")
check(gatherUntil(A, rootA, dataA, "Rock", "Stone", 6), "Alice could not mine 6 stone")
check(dataA.Tutorial.Step >= 3, "tutorial step Stone did not finish")
check(dataA.XP > 0 or dataA.Level > 1, "gathering gave no XP")
-- an iron node needs a stone pickaxe
local iron = nearestNode("Iron", rootA.Position)
check(iron ~= nil, "no iron node")
if iron then
	goTo(rootA, iron.Position + Vector3.new(3, 0, 0))
	task.wait(0.5)
	local got = Net:CallForTest("Gather", A, iron.Model)
	check(got == nil or got == 0, "a wooden pickaxe mined iron")
	check(count(dataA, "Iron") == 0, "Alice got iron with a wooden pickaxe")
end
-- too far away = nothing
local tree = nearestNode("Tree", Vector3.new(0, 0, 0))
goTo(rootA, tree.Position + Vector3.new(60, 0, 0))
task.wait(0.5)
local woodBefore = count(dataA, "Wood")
Net:CallForTest("Gather", A, tree.Model)
check(count(dataA, "Wood") == woodBefore, "gathered from 60 studs away")
-- 📍 show me
local spot = Net:CallForTest("FindSource", A, "Iron")
check(typeof(spot) == "Vector3" and Util.ZoneAt(Config, spot) >= 2, "show me (iron) gave " .. tostring(spot))
check(typeof(Net:CallForTest("FindSource", A, "Water")) == "Vector3", "show me (water) failed")

---------------------------------------------------------------------------
-- 3) Alice builds (tutorial 3, 5, 6) and crafts (tutorial 4)
---------------------------------------------------------------------------
rootA.CFrame = home(plotA, 0, 0)
Inventory:Give(A, { Wood = 80, Stone = 60 })
check(Net:CallForTest("Build", A, "Workbench", 30, 0, 0) == false, "built outside the land")
check(Net:CallForTest("Build", A, "Workbench", 0, 12, 0) == false, "built on the heart")
check(Net:CallForTest("Build", A, "Workbench", -10, 0, 0) == true, "Workbench build failed")
check(Net:CallForTest("Build", A, "Campfire", -10, 0, 0) == false, "built on top of the workbench")
check(Net:CallForTest("Build", A, "Lab", 10, -10, 0) == false, "built a level 8 Lab at level 1")
check(#dataA.Base.Structures == 1, "the workbench was not saved")
check(dataA.Tutorial.Step >= 4, "tutorial step Workbench did not finish")
local benchModel = nil
for _, model in plotA.Folder:GetChildren() do
	if model:GetAttribute("Structure") == "Workbench" then
		benchModel = model
	end
end
check(benchModel ~= nil and benchModel:GetAttribute("OwnerId") == A.UserId, "workbench model missing / not tagged")
-- craft away from home: refused
goTo(rootA, Util.Polar(10, 300))
check(Net:CallForTest("Craft", A, "StoneAxe", 1) == false, "crafted at a workbench from far away")
rootA.CFrame = home(plotA, 0, 0)
check(Net:CallForTest("Craft", A, "StoneAxe", 1) == true, "Stone Axe craft failed")
check(Util.Owns(dataA, "StoneAxe"), "Stone Axe not owned")
check(Net:CallForTest("Craft", A, "StoneAxe", 1) == false, "crafted a second Stone Axe")
check(Net:CallForTest("Craft", A, "IronAxe", 1) == false, "crafted a level-locked Iron Axe")
check(dataA.Tutorial.Step >= 5, "tutorial step StoneAxe did not finish")
local axeId = Util.BestTool(Config, dataA, "Axe")
check(axeId == "StoneAxe", "the best axe should be the stone axe")
for i, x in { -12, -4, 4, 12 } do
	check(Net:CallForTest("Build", A, "WoodWall", x, -16, 0) == true, "wall " .. i .. " failed")
end
check(dataA.Tutorial.Step >= 6, "tutorial step Walls did not finish")
if dataA.Level < 2 then
	dataA.Level = 2
end
check(Net:CallForTest("Build", A, "ArrowTower", 10, 2, 0) == true, "Arrow Tower build failed")
check(dataA.Tutorial.Step >= 7, "tutorial step Tower did not finish")
dataA.Hunger = 50
check(Net:CallForTest("Eat", A, "Berries") == true, "eating berries failed")
check(dataA.Hunger > 50, "eating did not fill hunger")
check(dataA.Tutorial.Step >= 8, "tutorial step Eat did not finish")
check(Net:CallForTest("Eat", A, "Stone") == false, "ate a stone")

---------------------------------------------------------------------------
-- 4) Alice's first night: a scout comes, the tower shoots it, she wins
---------------------------------------------------------------------------
local raidA = Raid:StartRaid(A, { "Scout" })
check(raidA ~= nil and raidA.Total == 1, "Alice's raid did not spawn a scout")
local scout = nil
for _, record in Enemy:RaidersOf(A) do
	scout = record
end
check(scout ~= nil and scout.Mode == "Raid" and scout.Owner == A, "raider not owned by Alice")
if scout then
	local startDistance = Util.FlatDistance(scout.Root.Position, plotA.CFrame.Position)
	results.raiderStart = math.floor(startDistance)
	for _ = 1, 30 do
		Enemy:StepForTest(0.1)
	end
	local walked = startDistance - Util.FlatDistance(scout.Root.Position, plotA.CFrame.Position)
	results.raiderWalked = math.floor(walked * 10) / 10
	check(walked > 20, "the raider did not walk toward the base: " .. walked)
	-- in range of the tower: it shoots
	local towerAt = (plotA.CFrame * CFrame.new(10, 0, -14)).Position
	scout.Pos = Vector3.new(towerAt.X, 0, towerAt.Z)
	local hp = scout.HP
	for _ = 1, 15 do
		S.DefenseService:StepForTest()
		task.wait(0.1)
	end
	check(scout.HP < hp or scout.Dead, "the arrow tower did not shoot the scout")
	if not scout.Dead then
		Enemy:Damage(scout, 9999, A)
	end
	check(raidA.Killed == 1, "the kill was not counted for the raid")
end
Raid:FinishForTest(A)
check(dataA.Nights == 1, "Alice's night was not counted")
check(dataA.Tutorial.Done == true, "the tutorial did not finish after the first night")

---------------------------------------------------------------------------
-- 5) Alice's second night goes wrong: the heart goes out
---------------------------------------------------------------------------
dataA.Items.Berries = 10
dataA.Items.CookedMeat = 6
local foodBefore = count(dataA, "Berries") + count(dataA, "CookedMeat")
local woodBeforeLoss = count(dataA, "Wood")
Raid:StartRaid(A, { "Scout" })
Base:DamageHearth(plotA, 999999, "Test")
check(dataA.Stats.RaidsLost == 1, "a lost raid was not counted")
check(count(dataA, "Berries") + count(dataA, "CookedMeat") < foodBefore, "losing took no food")
check(count(dataA, "Wood") <= woodBeforeLoss, "losing gave materials")
local hurt = 0
for _, entry in dataA.Base.Structures do
	if entry.HP < (Config.Structures[entry.Id].HP or 0) then
		hurt += 1
	end
end
check(hurt > 0, "losing did not damage structures")
check(#Enemy:RaidersOf(A) == 0, "raiders stayed after the heart went out")
Raid:FinishForTest(A)
check(plotA.HearthHP > 0, "the heart was not relit after the loss")
local cost, damaged = Net:CallForTest("RepairCost", A)
check(damaged == true and next(cost) ~= nil, "repair cost after a loss is empty")

---------------------------------------------------------------------------
-- 6) Bob: the machines worked while he was away, and keep working
---------------------------------------------------------------------------
task.wait(4.5)
results.bobOfflineWood = count(dataB, "Wood") - 600
check(count(dataB, "Wood") >= 600 + 30, "offline gather bot made too little wood: " .. results.bobOfflineWood)
local woodNow = count(dataB, "Wood")
S.AutomationService:Run(B, 125, true)
check(count(dataB, "Wood") >= woodNow + 8, "the gather bot did not produce in a live run")

---------------------------------------------------------------------------
-- 7) Bob: stations, cooking, armor, gear, upgrades, the house
---------------------------------------------------------------------------
rootB.CFrame = home(plotB, 0, 0)
check(Net:CallForTest("Build", B, "Campfire", 12, 4, 0) == true, "Bob's campfire failed")
check(Net:CallForTest("Craft", B, "CookedMeat", 2) == true, "cooking meat failed")
check(count(dataB, "CookedMeat") == 2, "cooked meat count")
check(Net:CallForTest("Craft", B, "IronArmor", 1) == false, "crafted iron armor without a forge")
check(Net:CallForTest("Build", B, "Forge", -12, 4, 0) == true, "Bob's forge failed")
local hpBefore = Util.MaxHealth(Config, dataB)
check(Net:CallForTest("Craft", B, "IronArmor", 1) == true, "iron armor craft failed")
check(Util.MaxHealth(Config, dataB) == hpBefore + Config.Items.IronArmor.Health, "armor did not add health")
check(Net:CallForTest("Craft", B, "IronSword", 1) == true, "iron sword craft failed")
check(Net:CallForTest("Craft", B, "StoneSpear", 1) == true, "stone spear craft failed")
Net:CallForTest("Equip", B, "Melee", "StoneSpear")
check(dataB.Equip.Melee == "StoneSpear", "equip did not pick the spear")
check(Util.Weapon(Config, dataB, "Melee") == "StoneSpear", "the chosen weapon is not used")
Net:CallForTest("Equip", B, "Melee", "DiamondSword")
check(dataB.Equip.Melee == "StoneSpear", "equipped a sword Bob does not own")
Net:CallForTest("Equip", B, "Melee", "IronSword")
local healthLevel = dataB.Upgrades.Health
check(Net:CallForTest("Upgrade", B, "Health") == true, "health upgrade failed")
check(dataB.Upgrades.Health == healthLevel + 1, "health upgrade not saved")
check(Net:CallForTest("Upgrade", B, "Speed") == true, "speed upgrade failed")
check(Util.WalkSpeed(Config, dataB) > Config.Player.WalkSpeed, "speed upgrade did nothing")
check(Net:CallForTest("ExpandBase", B) == true, "expanding the house failed")
check(dataB.Base.Level == 2, "the house did not grow")
check(plotB.HearthHP == Config.Base.Levels[2].HearthHP, "the bigger house did not get a tougher heart")
check(Net:CallForTest("Build", B, "Torch", 23, -23, 0) == true, "could not build on the new land")

---------------------------------------------------------------------------
-- 8) Bob: water, the trader, chests, a supply drop
---------------------------------------------------------------------------
local water = World:NearestWater(rootB.Position)
check(water ~= nil, "no water")
if water then
	goTo(rootB, water.Position + Vector3.new(4, 0, 0))
	dataB.Thirst = 40
	check(Net:CallForTest("Drink", B) == true, "drinking at a pond failed")
	check(dataB.Thirst > 40, "drinking did not help")
	check(Net:CallForTest("FillBucket", B) == false, "filled a bucket without one")
	rootB.CFrame = home(plotB, 0, 0)
	check(Net:CallForTest("Craft", B, "Bucket", 1) == true, "bucket craft failed")
	goTo(rootB, water.Position + Vector3.new(4, 0, 0))
	local waterBefore = count(dataB, "Water")
	check(Net:CallForTest("FillBucket", B) == true, "filling the bucket failed")
	check(count(dataB, "Water") == waterBefore + Config.Player.BucketFill, "bucket water amount")
end
goTo(rootB, World.TraderPosition + Vector3.new(3, 0, 3))
local ironBefore = count(dataB, "Iron")
check(Net:CallForTest("Trade", B, "IronTrade") == true, "trading failed")
check(count(dataB, "Iron") == ironBefore + 3, "the trade gave the wrong amount")
goTo(rootB, Util.Polar(10, 300))
check(Net:CallForTest("Trade", B, "IronTrade") == false, "traded far from the trader")
-- a chest at the fishing hut (no guards)
local chest = World.Chests.FishingHut
check(chest ~= nil, "no fishing hut chest")
if chest then
	goTo(rootB, chest.Position + Vector3.new(3, 0, 0))
	local berries = count(dataB, "Berries")
	check(Resource:OpenChest(B, "FishingHut") == true, "opening the chest failed")
	check(count(dataB, "Berries") > berries, "the chest gave nothing")
	check(Resource:OpenChest(B, "FishingHut") == false, "the chest opened twice")
	check(dataB.Discovered.FishingHut == true, "opening did not discover the place")
end
-- a camp chest is guarded
local campAlive = Enemy:CampAlive("CampEast")
results.campGuards = campAlive
check(campAlive > 0, "the east bandit camp has no guards")
local campChest = World.Chests.CampEast
if campChest and campAlive > 0 then
	goTo(rootB, campChest.Position + Vector3.new(3, 0, 0))
	check(Resource:OpenChest(B, "CampEast") == false, "opened a guarded camp chest")
end
local dropAt = Resource:SpawnSupply(2)
check(typeof(dropAt) == "Vector3", "supply drop did not spawn")
if typeof(dropAt) == "Vector3" then
	goTo(rootB, dropAt + Vector3.new(3, 0, 0))
	local ironSupply = count(dataB, "Iron")
	check(Resource:OpenSupply(B) == true, "opening the supply drop failed")
	check(count(dataB, "Iron") > ironSupply, "the supply drop gave no iron")
	check(Resource:OpenSupply(B) == false, "the supply drop opened twice")
end
local bag = Resource:DropBag(B, rootB.Position, { Wood = 5 })
check(bag ~= nil and bag.Parent ~= nil and bag:GetAttribute("OwnerId") == B.UserId, "death bag not dropped")

---------------------------------------------------------------------------
-- 8a) the factory: a production chain, machine levels, passes, products
---------------------------------------------------------------------------
local Automation = S.AutomationService
local Money = S.MonetizationService
rootB.CFrame = home(plotB, 0, 0)
dataB.Items.Wood = (dataB.Items.Wood or 0) + 400
dataB.Items.Stone = (dataB.Items.Stone or 0) + 400
dataB.Items.Iron = (dataB.Items.Iron or 0) + 200
check(Net:CallForTest("Build", B, "Sawmill", 12, -4, 0) == true, "sawmill build failed")
check(Net:CallForTest("Build", B, "Kiln", -12, -18, 0) == true, "kiln build failed")
check(Net:CallForTest("Build", B, "Smelter", 18, 10, 0) == false, "built a smelter without bricks")
Automation:Run(B, 0.001, true) -- (start the clocks)
local woodBefore2 = count(dataB, "Wood")
local made1 = Automation:Run(B, 20, true)
check((made1.Planks or 0) == 2, "a level 1 sawmill should make 2 planks in 20 s, made " .. tostring(made1.Planks))
check((made1.Bricks or 0) == 2, "a level 1 kiln should make 2 bricks in 20 s, made " .. tostring(made1.Bricks))
check(count(dataB, "Wood") < woodBefore2 + (made1.Wood or 0), "the sawmill took no wood")
-- the chain: bricks -> a smelter -> iron bars
dataB.Items.Bricks = (dataB.Items.Bricks or 0) + 20
check(Net:CallForTest("Build", B, "Smelter", 18, 10, 0) == true, "smelter build failed")
local made2 = Automation:Run(B, 20, true)
check((made2.IronBar or 0) >= 1, "the smelter made no iron bars")
-- upgrading a machine type
check(Net:CallForTest("UpgradeMachine", B, "MegaDrill") == false, "upgraded a machine Bob doesn't have")
local cost = Util.MachineUpgradeCost(Config, "Sawmill", 1)
for item, n in cost do
	dataB.Items[item] = (dataB.Items[item] or 0) + n
end
check(Net:CallForTest("UpgradeMachine", B, "Sawmill") == true, "sawmill upgrade failed")
check(Util.MachineLevel(dataB, "Sawmill") == 2, "the sawmill level was not saved")
local made3 = Automation:Run(B, 20, true)
check((made3.Planks or 0) > (made1.Planks or 0), "a level 2 sawmill should make more planks")
-- ⏩ products and 🏭 passes (granted directly: stand-ins can't open Roblox purchase prompts)
local woodCrate = count(dataB, "Wood")
check(Money:GrantProduct(B, "BuilderCrate") == true, "builder crate failed")
check(count(dataB, "Wood") >= woodCrate + 300, "the builder crate gave too little wood")
local shift = count(dataB, "Planks")
check(Money:GrantProduct(B, "OvertimeShift") == true, "overtime shift failed")
check(count(dataB, "Planks") > shift, "the overtime shift made no planks")
check(Money:GrantProduct(B, "HeartShield") == true, "heart shield failed")
local shielded = plotB.HearthHP
Base:DamageHearth(plotB, 500, "Test")
check(plotB.HearthHP == shielded, "the heart shield did not block damage")
plotB.ShieldUntil = 0
local speedBefore = Util.WalkSpeed(Config, dataB)
check(Money:GrantPass(B, "SwiftBoots") == true and Util.WalkSpeed(Config, dataB) == speedBefore + 4, "swift boots did nothing")
check(Money:GrantPass(B, "FastFactory") == true, "fast factory failed")
local made4 = Automation:Run(B, 20, true)
check((made4.Planks or 0) > (made3.Planks or 0), "fast factory should make more")
results.planksL2, results.planksFast = made3.Planks, made4.Planks
dataB.Passes.FastFactory = nil
check(Automation:OfflineCap(B) == 3600, "the offline cap should be 1 hour without Night Shift")
check(Money:GrantPass(B, "NightShift") == true and Automation:OfflineCap(B) == 8 * 3600, "night shift should allow 8 hours")
check(Money:TestBuy(B, "Product", "BuilderCrate") == false, "a non-owner test-bought a product")

---------------------------------------------------------------------------
-- 8b) villagers: guarded cages, rescue, work, guard, heal
---------------------------------------------------------------------------
local Villager = S.VillagerService
local cages = Villager:CagesForTest()
local function killGuards(poiId: string)
	for _, record in Enemy:All() do
		if record.Camp == poiId and not record.Dead then
			Enemy:Damage(record, 999999, B)
		end
	end
end
local function rescue(player, root, id: string)
	local cage = cages[id]
	goTo(root, cage.Position + Vector3.new(3, 0, 0))
	return Villager:Rescue(player, id)
end
check(cages.Lumberjack ~= nil, "no lumberjack cage")
if cages.Lumberjack then
	check(Enemy:CampAlive("Watchtower") > 0, "the watchtower cage has no guards")
	check(rescue(B, rootB, "Lumberjack") == false, "opened a guarded cage")
	killGuards("Watchtower")
	check(Enemy:CampAlive("Watchtower") == 0, "watchtower guards still alive")
	check(rescue(B, rootB, "Lumberjack") == true, "rescuing the lumberjack failed")
	check(dataB.Villagers.Lumberjack ~= nil, "the lumberjack was not saved")
	check(rescue(B, rootB, "Lumberjack") == false, "rescued the same villager twice")
	-- Alice is too low for the knight (and far away from his cage first)
	check(Villager:Rescue(A, "Knight") == false, "rescued from far away")
	killGuards("Outpost")
	check(rescue(A, rootA, "Knight") == false, "a level 3 player freed the level 12 knight")
	local made = S.AutomationService:Run(B, 61, true)
	check((made.Wood or 0) >= Config.Villagers.Lumberjack.Produce.Wood, "the lumberjack chopped nothing")
	task.wait(3)
	local folderV = plotB.Model:FindFirstChild("Villagers")
	results.homeVillagers = folderV and #folderV:GetChildren() or 0
	check(folderV ~= nil and #folderV:GetChildren() >= 1, "the lumberjack is not standing at Bob's home")
end
-- the archer shoots raiders from the porch (Bob has no towers yet)
killGuards("CampEast")
check(rescue(B, rootB, "Archer") == true, "rescuing the archer failed")
local guards = Villager:Guards(plotB)
check(#guards == 1, "Bob should have 1 porch guard, has " .. #guards)
if guards[1] then
	local raider = Enemy:Spawn("Scout", guards[1].Position + plotB.CFrame.LookVector * 20, { Mode = "Raid", Owner = B })
	local hp = raider and raider.HP or 0
	for _ = 1, 8 do
		S.DefenseService:StepForTest()
		task.wait(0.1)
	end
	check(raider ~= nil and (raider.HP < hp or raider.Dead), "the archer villager did not shoot")
	if raider and not raider.Dead then
		Enemy:Remove(raider)
	end
end
-- the healer brings the heart fire back
killGuards("CampWest")
check(rescue(B, rootB, "Healer") == true, "rescuing the healer failed")
Base:SetHearth(B, 0.5)
local hearthBefore = plotB.HearthHP
task.wait(2.2)
check(plotB.HearthHP > hearthBefore, "the healer did not heal the heart fire")
rootB.CFrame = home(plotB, 0, 0)
-- nothing can be built on the porch where villagers stand
local houseSize = require(Shared.StructureModel).HouseSize(dataB.Base.Level)
local porchZ = Config.Base.PlotSize / 2 - 4 - houseSize.Y - 1.5
check(Net:CallForTest("Build", B, "Torch", 0, porchZ, 0) == false, "built on the villagers' porch")

---------------------------------------------------------------------------
-- 9) Bob fights: a wolf bites him, he hits back
---------------------------------------------------------------------------
local wild = Util.Polar(70, 330)
goTo(rootB, wild)
humB.MaxHealth = 200
humB.Health = 200
local wolf = Enemy:Spawn("Wolf", World.Ground(wild + Vector3.new(6, 0, 0)), { Mode = "Wild" })
check(wolf ~= nil, "wolf spawn failed")
if wolf then
	for _ = 1, 30 do
		Enemy:StepForTest(0.1)
		task.wait(0.1)
	end
	check(humB.Health < 200, "the wolf did not bite Bob")
	wolf.Pos = Vector3.new(rootB.Position.X + 4, 0, rootB.Position.Z)
	Enemy:StepForTest(0.05)
	local hp = wolf.HP
	task.wait(1)
	check(Net:CallForTest("Attack", B, wolf.Model) ~= false, "Bob could not attack")
	check(wolf.HP < hp or wolf.Dead, "Bob's hit did nothing")
	local leather = count(dataB, "Leather")
	if not wolf.Dead then
		Enemy:Damage(wolf, 9999, B)
	end
	check(count(dataB, "Leather") > leather, "the wolf dropped no leather")
	check(dataB.Stats.Kills >= 1, "kill not counted")
end

---------------------------------------------------------------------------
-- 10) Bob's raid: walls block, a bomber blows a wall, a trap bites,
--     the warlord summons, Bob wins and repairs
---------------------------------------------------------------------------
rootB.CFrame = home(plotB, 0, 0)
humB.Health = humB.MaxHealth
check(Net:CallForTest("Build", B, "StoneWall", 0, -20, 0) == true, "Bob's wall failed")
check(Net:CallForTest("Build", B, "SpikeTrap", 0, -15, 0) == true, "Bob's trap failed")
check(Net:CallForTest("Build", B, "ArrowTower", 14, -12, 0) == true, "Bob's tower failed")
local raidB = Raid:StartRaid(B, { "Scout", "Bomber", "Brute", "Scout", "Archer" })
check(raidB ~= nil and raidB.Total >= 2, "Bob's raid did not spawn")
local wallRecord, trapRecord = nil, nil
for _, record in plotB.Records do
	if record.Entry.Id == "StoneWall" then
		wallRecord = record
	elseif record.Entry.Id == "SpikeTrap" then
		trapRecord = record
	end
end
-- a bomber right in front of the wall
local bomber = Enemy:Spawn("Bomber", (plotB.CFrame * CFrame.new(0, 0, -26)).Position, { Mode = "Raid", Owner = B })
Raid:CountRaider(B, bomber)
local wallHP = wallRecord and wallRecord.Entry.HP or 0
for _ = 1, 40 do
	Enemy:StepForTest(0.1)
	S.DefenseService:StepForTest()
	task.wait(0.05)
end
check(bomber == nil or bomber.Dead, "the bomber did not blow up")
check(wallRecord ~= nil and wallRecord.Entry.HP < wallHP, "the bomber did not hurt the wall")
-- a brute standing on the spike trap
local brute = Enemy:Spawn("Brute", (plotB.CFrame * CFrame.new(0, 0, -15)).Position, { Mode = "Raid", Owner = B })
Raid:CountRaider(B, brute)
local bruteHP = brute and brute.HP or 0
for _ = 1, 12 do
	S.DefenseService:StepForTest()
	task.wait(0.1)
end
check(brute ~= nil and brute.HP < bruteHP, "the spike trap / tower did not hurt the brute")
check(trapRecord ~= nil and trapRecord.Entry.HP < Config.Structures.SpikeTrap.HP, "the trap did not wear down")
-- the warlord calls for help
local warlord = Enemy:Spawn("Warlord", (plotB.CFrame * CFrame.new(0, 0, -60)).Position, { Mode = "Raid", Owner = B })
Raid:CountRaider(B, warlord)
check(warlord ~= nil and warlord.Def.Boss, "warlord spawn failed")
local totalBefore = raidB and raidB.Total or 0
for _ = 1, 50 do
	Enemy:StepForTest(0.2)
	task.wait(0.2)
end
check(raidB ~= nil and raidB.Total >= totalBefore + Config.Enemies.Warlord.Summon.Count, "the warlord did not summon")
results.raidersAfterWarlord = #Enemy:RaidersOf(B)
-- 🤝 Alice comes over and kills one of Bob's raiders
local mine = {}
for _, record in Enemy:RaidersOf(B) do
	if not record.Def.Boss then
		table.insert(mine, record) -- (Bob keeps the warlord for himself)
	end
end
check(#mine > 0, "no raiders left for Alice to help with")
if mine[1] then
	local helpedBefore = dataA.Stats.Helped
	local xpBefore = dataA.XP + dataA.Level * 100000
	Enemy:Damage(mine[1], 999999, A)
	check(dataA.Stats.Helped == helpedBefore + 1, "helping was not counted")
	check(dataA.XP + dataA.Level * 100000 > xpBefore, "the helper got no XP")
end
-- a heart under half calls the neighbours
plotB.HelpCalled = nil
Base:SetHearth(B, 0.6)
Base:DamageHearth(plotB, plotB.HearthHP * 0.3, "Test")
check(plotB.HelpCalled == true, "a heart under half did not call for help")
-- Bob wins
local stoneBefore = count(dataB, "Stone")
for _, record in Enemy:RaidersOf(B) do
	Enemy:Damage(record, 999999, B)
end
check(#Enemy:RaidersOf(B) == 0, "raiders still alive")
check(dataB.Stats.BossKills >= 1, "the boss kill was not counted")
Raid:FinishForTest(B)
check(dataB.Nights == 3, "Bob's night was not counted")
local okBoard, entries = pcall(S.LeaderboardService.Entries, S.LeaderboardService)
check(okBoard and type(entries) == "table", "leaderboard entries failed: " .. tostring(entries))
check(count(dataB, "Stone") > stoneBefore, "winning gave no loot")
-- repair everything
local repairCost, isDamaged = Base:RepairCost(B)
check(isDamaged, "nothing to repair after a bomber")
check(Net:CallForTest("RepairAll", B) == true, "repair failed")
local _, stillDamaged = Base:RepairCost(B)
check(not stillDamaged, "still damaged after repairing")
local _ = repairCost
-- remove the torch: half back
local torchUid = nil
for _, entry in dataB.Base.Structures do
	if entry.Id == "Torch" then
		torchUid = entry.Uid
	end
end
local structures = #dataB.Base.Structures
check(torchUid ~= nil and Net:CallForTest("RemoveStructure", B, torchUid) == true, "removing the torch failed")
check(#dataB.Base.Structures == structures - 1, "the torch is still saved")

---------------------------------------------------------------------------
-- 10a) enemies walk around houses, structures, huts, trees and each other
---------------------------------------------------------------------------
check((World.ObstacleCount or 0) > 50, "few world obstacles: " .. tostring(World.ObstacleCount))
local campTent = nil
for _, d in workspace.Map.Places.CampEast:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Tent" then
		campTent = d
	end
end
if campTent then
	check(World.Blocked(campTent.Position, 1), "a camp tent is not an obstacle")
end
-- a raider heading for Bob's heart never stands inside the house or a structure
local houseSize = require(Shared.StructureModel).HouseSize(dataB.Base.Level)
local walker = Enemy:Spawn("Scout", (plotB.CFrame * CFrame.new(18, 0, 30)).Position, { Mode = "Raid", Owner = B })
local inside = 0
if walker then
	Raid:CountRaider(B, walker)
	check(
		select(
			2,
			Enemy.ObstacleAtForTest(walker, (plotB.CFrame * CFrame.new(0, 0, Config.Base.PlotSize / 2 - 4 - houseSize.Y / 2)).Position)
		) == true,
		"the house is not an obstacle"
	)
	for _ = 1, 60 do
		Enemy:StepForTest(0.1)
		if walker.Dead then
			break
		end
		if Base:Obstacle(plotB, walker.Root.Position, 0.2) then
			inside += 1
		end
	end
	check(inside == 0, "a raider walked inside a house / structure " .. inside .. " times")
	if not walker.Dead then
		Enemy:Remove(walker)
	end
end
-- three wolves dropped on one spot spread out
local pack = {}
local packAt = World.Ground(Util.Polar(120, 420))
for _ = 1, 3 do
	table.insert(pack, Enemy:Spawn("Wolf", packAt, { Mode = "Wild", Home = packAt }))
end
goTo(rootB, packAt + Vector3.new(60, 0, 0)) -- (close enough that they wake up, too far to chase)
for _ = 1, 8 do
	Enemy:StepForTest(0.1)
end
local closest = math.huge
for i = 1, 3 do
	for j = i + 1, 3 do
		if pack[i] and pack[j] then
			closest = math.min(closest, Util.FlatDistance(pack[i].Pos, pack[j].Pos))
		end
	end
end
results.packSpread = math.floor(closest * 10) / 10
check(closest > 1.2, "wolves stand inside each other: " .. closest)
for _, wolf in pack do
	if wolf and not wolf.Dead then
		Enemy:Remove(wolf)
	end
end
rootB.CFrame = home(plotB, 0, 0)

---------------------------------------------------------------------------
-- 10b) convenience: auto-eat (a setting, on by default) and the pinned recipe
---------------------------------------------------------------------------
dataA.Items.Berries = 5
dataA.Hunger = 10
dataA.Settings.AutoEat = true
task.wait(1.6)
-- (it picks the most filling food Alice has - cooked meat before berries)
check(dataA.Hunger > 10, "auto-eat did not eat (hunger " .. math.floor(dataA.Hunger) .. ")")
Net:CallForTest("SetAutoEat", A, false)
check(dataA.Settings.AutoEat == false, "auto-eat could not be turned off")
dataA.Hunger = 10
task.wait(1.6)
check(dataA.Hunger <= 10, "ate with auto-eat off")
Net:CallForTest("SetAutoEat", A, true)
Net:CallForTest("SetPin", A, "IronPickaxe")
check(dataA.Settings.Pin == "IronPickaxe", "pinning a recipe failed")
Net:CallForTest("SetPin", A, "NotARealThing")
check(dataA.Settings.Pin == "IronPickaxe", "pinned something that doesn't exist")
Net:CallForTest("SetPin", A, "Ballista")
check(dataA.Settings.Pin == "Ballista", "pinning a building failed")
Net:CallForTest("SetPin", A, "")
check(dataA.Settings.Pin == "", "unpinning failed")

---------------------------------------------------------------------------
-- 10c) growing stronger: gear steps, defense levels, moving, trophies, golems
---------------------------------------------------------------------------
for _, item in { "Wood", "Stone", "Iron", "Gold", "Diamond", "Planks", "Bricks", "IronBar", "Gear", "Circuit" } do
	dataB.Items[item] = (dataB.Items[item] or 0) + 500
end
-- ⚒️ +1 on Bob's sword: more damage, up to his level's cap, never for gear he lacks
dataB.Owned.IronSword = true
local swordBefore = Util.WeaponDamage(Config, dataB, "IronSword", Config.Items.IronSword)
check(Net:CallForTest("Enhance", B, "IronSword") == true, "enhancing the iron sword failed")
check(Util.EnhanceLevel(dataB, "IronSword") == 1, "the sword is not +1")
check(Util.WeaponDamage(Config, dataB, "IronSword", Config.Items.IronSword) > swordBefore, "+1 did not add damage")
check(Net:CallForTest("Enhance", B, "ObsidianBlade") ~= true, "enhanced a blade Bob doesn't have")
dataB.Enhance.IronSword = Util.EnhanceCap(Config, dataB)
check(Net:CallForTest("Enhance", B, "IronSword") ~= true, "enhanced past the level cap")
local hpBefore = Util.MaxHealth(Config, dataB)
dataB.Level += 1
check(Util.MaxHealth(Config, dataB) == hpBefore + Config.Levels.HealthPerLevel, "a level did not add max health")
dataB.Level -= 1

-- 🛡️ levelling the wood wall type: every wood wall gets tougher, health share kept
local wallUid = nil
for _, z in { -16, -12, -8, -4 } do
	for x = -16, 16, 4 do
		if not wallUid and Net:CallForTest("Build", B, "WoodWall", x, z, 0) == true then
			wallUid = dataB.Base.NextUid - 1
		end
	end
end
check(wallUid ~= nil, "Bob could not place a wood wall")
local plotB = Base:PlotOf(B)
local wallRecord = plotB and plotB.Records[wallUid]
if wallRecord then
	local before = wallRecord.Entry.HP
	check(Net:CallForTest("UpgradeMachine", B, "WoodWall") == true, "levelling wood walls failed")
	check(Util.MachineLevel(dataB, "WoodWall") == 2, "wood walls are not level 2")
	check(wallRecord.Entry.HP > before, "the wall's health did not grow with its level")
	dataB.Factory.WoodWall = Util.UpgradeCap(Config, dataB)
	check(Net:CallForTest("UpgradeMachine", B, "WoodWall") ~= true, "levelled walls past the level cap")
	dataB.Factory.WoodWall = 2

	-- ✋ moving it: free, onto free ground only, never during a raid
	local oldX, oldZ = wallRecord.Entry.X, wallRecord.Entry.Z
	local moved = false
	for _, z in { -16, -12, -8, -4 } do
		for x = -16, 16, 4 do
			if not moved and (x ~= oldX or z ~= oldZ) and Net:CallForTest("MoveStructure", B, wallUid, x, z, 1) == true then
				moved = true
			end
		end
	end
	check(moved, "moving the wall failed")
	check(wallRecord.Entry.R == 1, "the moved wall did not turn")
	check(wallRecord.Model and wallRecord.Model.Parent ~= nil, "the moved wall has no model")
	check(Net:CallForTest("MoveStructure", B, wallUid, 0, 12, 0) ~= true, "moved a wall onto the heart")
	Raid:SkipTo("Night")
	check(Net:CallForTest("MoveStructure", B, wallUid, oldX, oldZ, 0) ~= true, "moved a wall during a raid")
	Raid:SkipTo("Day")
end

-- 🏆 trophies: claim a reached tier once, not an unreached one
dataB.Stats.Kills = math.max(dataB.Stats.Kills, 60)
local goldBefore = dataB.Items.Gold or 0
check(Net:CallForTest("ClaimAchievement", B, "Slayer") == true, "claiming an achievement failed")
check((dataB.Items.Gold or 0) > goldBefore, "the achievement paid nothing")
check(Util.Trophies(dataB) >= 1, "no trophy counted")
check(Net:CallForTest("ClaimAchievement", B, "Slayer") ~= true, "claimed a tier that isn't reached")
check(Net:CallForTest("ClaimAchievement", B, "NotReal") ~= true, "claimed an unknown achievement")

-- 🗿 a golem leaves you alone until you hit it, then fights back
local golemSpot = World.Ground(rootB.Position + Vector3.new(14, 0, 0))
local golem = Enemy:Spawn("StoneGolem", golemSpot, { Mode = "Wild", Home = golemSpot })
check(golem ~= nil, "no stone golem")
if golem then
	local health = humB.Health
	for _ = 1, 30 do
		Enemy:StepForTest(0.1)
	end
	check(humB.Health >= health, "a neutral golem attacked first")
	Enemy:Damage(golem, 10, B, "Melee")
	check(golem.HurtBy == B, "the golem did not notice the hit")
	local killsBefore = dataB.Stats.Golems or 0
	Enemy:Damage(golem, golem.HP + 10, B, "Melee")
	check((dataB.Stats.Golems or 0) == killsBefore + 1, "golem kills are not counted")
	results.golemObsidian = dataB.Items.Obsidian or 0
	check((dataB.Items.Obsidian or 0) > 0, "the golem dropped no obsidian")
end

---------------------------------------------------------------------------
-- 10d) together: the Ancient Titan, village projects; ✨ comfort at home
---------------------------------------------------------------------------
local Coop = S.CoopService
check(Coop ~= nil, "no CoopService")
if Coop then
	-- 🗿 a titan near Bob: Bob does most of the damage, Alice a bit
	if Coop.Titan then
		Enemy:Remove(Coop.Titan)
		Coop.Titan = nil
	end
	Raid:SkipTo("Day")
	local titan = Coop:WakeTitan(World.Ground(rootB.Position + Vector3.new(30, 0, 0)))
	check(titan ~= nil, "the titan did not wake up")
	check(typeof(workspace:GetAttribute("TitanAt")) == "Vector3", "the titan is not on the map")
	if titan then
		check(titan.MaxHP > Config.Coop.Titan.BaseHP, "the titan's health does not grow with players")
		local goldA, goldB = dataA.Items.Gold or 0, dataB.Items.Gold or 0
		local titansB = dataB.Stats.Titans or 0
		Enemy:Damage(titan, titan.HP * 0.1, A, "Melee")
		Enemy:Damage(titan, titan.HP + 50, B, "Melee")
		check(titan.Dead, "the titan did not fall")
		check(Coop.Titan == nil and workspace:GetAttribute("TitanAt") == nil, "the titan is still on the map")
		check((dataB.Items.Gold or 0) > goldB, "the top fighter got no reward")
		check((dataA.Items.Gold or 0) > goldA, "a helper with a fair share got no reward")
		check((dataB.Items.Gold or 0) - goldB > (dataA.Items.Gold or 0) - goldA, "the top fighter did not get more")
		check((dataB.Stats.Titans or 0) == titansB + 1, "titan wins are not counted")
	end

	-- 🏗️ a village project: everyone's chopping counts, done = rewards
	local project = Coop:StartProject("Lumber")
	check(project ~= nil and project.Def.Id == "Lumber", "no village project")
	if project then
		check(workspace:GetAttribute("ProjectGoal") == project.Goal, "the project goal is not shown")
		local projectsB = dataB.Stats.Projects or 0
		Coop:Contribute(B, "Gather:Stone", 999999)
		check(project.Progress == 0, "the wrong event counted for the project")
		Coop:Contribute(A, "Gather:Wood", 10)
		Coop:Contribute(B, "Gather:Wood", project.Goal)
		check(Coop.Project == nil, "the finished project did not end")
		check((dataB.Stats.Projects or 0) == projectsB + 1, "project helpers are not counted")
	end
end

-- ✨ comfort: decorations make home cozier (more XP)
local comfortBefore = Util.Comfort(Config, dataB)
local placedDecor = false
for _, z in { -16, -12, -8, -4, 0 } do
	for x = -16, 16, 4 do
		if not placedDecor and Net:CallForTest("Build", B, "FlowerBed", x, z, 0) == true then
			placedDecor = true
		end
	end
end
check(placedDecor, "Bob could not place a flower bed")
check(Util.Comfort(Config, dataB) == comfortBefore + Config.Structures.FlowerBed.Comfort, "decor added no comfort")

---------------------------------------------------------------------------
-- 10b) 🎁 daily: the login streak, today's quests, the one-time starter pack
---------------------------------------------------------------------------
local Daily = S.DailyService
check(Daily ~= nil, "no DailyService")
if Daily then
	Daily.Offset = 0
	local woodBefore = dataB.Items.Wood or 0
	check(Net:CallForTest("ClaimDaily", B) == true, "claiming the daily gift failed")
	check((dataB.Items.Wood or 0) > woodBefore, "the day 1 gift gave no wood")
	check(dataB.Daily.Streak == 1, "the streak should be 1, is " .. tostring(dataB.Daily.Streak))
	check(Net:CallForTest("ClaimDaily", B) ~= true, "claimed the daily gift twice in one day")
	Daily.Offset = 86400 -- tomorrow: the streak goes on
	check(Net:CallForTest("ClaimDaily", B) == true, "the next day's gift failed")
	check(dataB.Daily.Streak == 2, "the streak did not grow")
	Daily.Offset = 86400 * 3 -- a day missed: it starts again
	check(Net:CallForTest("ClaimDaily", B) == true, "the gift after a gap failed")
	check(dataB.Daily.Streak == 1, "the streak did not reset after a missed day")

	local quests = Daily:Quests(B)
	check(#quests == Config.Daily.QuestCount, "expected 3 daily quests, got " .. #quests)
	local byId = {}
	for _, quest in Config.Daily.Quests do
		byId[quest.Id] = quest
	end
	local seen = {}
	for _, entry in quests do
		check(not seen[entry.Id], "the same daily quest twice: " .. entry.Id)
		seen[entry.Id] = true
		check(entry.Progress == 0 and not entry.Done, "a new day's quest is not fresh")
	end
	check(Daily:Quests(B) == quests, "today's quests were picked again")
	local first = quests[1]
	local quest = byId[first.Id]
	Daily:Event(B, quest.Event, quest.Target - 1)
	check(first.Progress == quest.Target - 1 and not first.Done, "daily quest progress is wrong")
	Daily:Event(B, "Gather:NotAThing", 5)
	check(first.Progress == quest.Target - 1, "an unrelated event counted")
	local itemsBefore = 0
	for _, n in dataB.Items do
		itemsBefore += n
	end
	Daily:Event(B, quest.Event, 1)
	check(first.Done == true, "a daily quest did not finish")
	local itemsAfter = 0
	for _, n in dataB.Items do
		itemsAfter += n
	end
	check(itemsAfter > itemsBefore, "a finished daily quest paid nothing")
	for i = 2, #quests do
		Daily:Event(B, byId[quests[i].Id].Event, byId[quests[i].Id].Target)
	end
	check(dataB.Daily.AllDone == true, "the all-done bonus did not come")
	Daily.Offset = 0

	-- 🚀 the starter pack: exactly what it says (no level bonus), once
	local ironBefore = dataB.Items.Iron or 0
	check(S.MonetizationService:GrantProduct(B, "StarterPack") == true, "granting the starter pack failed")
	check((dataB.Items.Iron or 0) - ironBefore == Config.Products.StarterPack.Give.Iron, "the starter pack gave the wrong iron")
	check(dataB.Bought and dataB.Bought.StarterPack == true, "the starter pack was not marked as bought")
	results.dailyQuests = #quests
end

---------------------------------------------------------------------------
-- 11) the day cycle moves
---------------------------------------------------------------------------
Raid:SkipTo("Dusk")
check(workspace:GetAttribute("Phase") == "Dusk", "dusk did not start")
Raid:SkipTo("Night")
check(workspace:GetAttribute("Phase") == "Night", "night did not start")
Raid:SkipTo("Day")
check(workspace:GetAttribute("Phase") == "Day", "day did not start")

-- hunger and thirst go down over time
local hunger = dataB.Hunger
task.wait(2.2)
check(dataB.Hunger < hunger, "hunger does not go down")

results.levelA = dataA.Level
results.levelB = dataB.Level
if #results.errors > 0 then
	error("GAMEPLAY TEST FAILED: " .. HttpService:JSONEncode(results))
end
return HttpService:JSONEncode(results)
