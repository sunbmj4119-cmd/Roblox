--[[
	Config sanity test - run with Lune (https://lune-org.github.io/docs):
	    lune run tests/ConfigCheck.luau

	Loads src/shared/Config.luau + Util.luau outside Roblox (with Roblox
	datatypes from @lune/roblox) and checks that the survival game holds
	together: every recipe can actually be made (each ingredient has a way to
	get it, tools come before the ore that needs them), every structure,
	enemy, zone, POI and tutorial step points at things that exist, and the
	home plots fit around the plaza.
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local env = {
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
}

local function load(path: string)
	local source = fs.readFile(path)
	return luau.load(source, { debugName = path, environment = table.clone(env) })()
end

local Config = load("src/shared/Config.luau")
local Util = load("src/shared/Util.luau")
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local failures = 0
local function check(condition: any, message: string)
	if not condition then
		failures += 1
		print("❌ " .. message)
	end
end

local KINDS = { Material = true, Food = true, Tool = true, Weapon = true, Armor = true }
local CATEGORIES = { Home = true, Defense = true, Machine = true, Factory = true, Decor = true }
local FIND = { Bush = true, Animal = true, Water = true }
for kind in Config.Nodes do
	FIND[kind] = true -- (any node kind: "show me" walks to the nearest one)
end
local SHOTS = { Arrow = true, Cannonball = true, Lightning = true }

local function checkItems(cost, where: string)
	check(type(cost) == "table", where .. ": cost missing")
	for id, n in cost or {} do
		check(Config.Items[id] ~= nil, where .. ": unknown item " .. tostring(id))
		check(type(n) == "number" and n > 0 and n == math.floor(n), where .. ": bad amount for " .. tostring(id))
	end
end

---------------------------------------------------------------------------
-- where every item comes from
---------------------------------------------------------------------------
local nodeOf = {} -- [item] = lowest node tier that drops it
for kind, node in Config.Nodes do
	check(Config.Items[node.Drop] ~= nil, "node " .. kind .. " drops unknown " .. tostring(node.Drop))
	check(node.Amount > 0 and node.Respawn > 0, "node " .. kind .. " amount / respawn")
	check(node.Tool == nil or node.Tool == "Axe" or node.Tool == "Pickaxe", "node " .. kind .. " tool")
	nodeOf[node.Drop] = math.min(nodeOf[node.Drop] or 99, node.Tier or 0)
	for id in node.Bonus or {} do
		check(Config.Items[id] ~= nil, "node " .. kind .. " bonus " .. id)
	end
end
local lootOf = {} -- [item] = true when an animal / bandit drops it
for kind, def in Config.Enemies do
	checkItems(def.Loot or {}, "enemy " .. kind .. " loot")
	for id in def.Loot or {} do
		lootOf[id] = true
	end
end
local tradeOf = {}
local tradeIds = {}
for _, trade in Config.Trades do
	check(not tradeIds[trade.Id], "duplicate trade " .. trade.Id)
	tradeIds[trade.Id] = true
	checkItems(trade.Give, "trade " .. trade.Id)
	check(Config.Items[trade.Get] ~= nil, "trade " .. trade.Id .. " gives unknown " .. tostring(trade.Get))
	check(trade.Count > 0, "trade " .. trade.Id .. " count")
	tradeOf[trade.Get] = true
end
local producedBy = {}
for id, def in Config.Structures do
	for item in def.Produce or {} do
		producedBy[item] = id
	end
	for item in def.Convert and def.Convert.To or {} do
		producedBy[item] = id
	end
end

local function obtainable(id: string): boolean
	local def = Config.Items[id]
	return def ~= nil
		and (def.Craft ~= nil or nodeOf[id] ~= nil or lootOf[id] or tradeOf[id] or producedBy[id] ~= nil or def.Find == "Water")
end

---------------------------------------------------------------------------
-- items
---------------------------------------------------------------------------
local stationLevel = {} -- [station] = lowest level its structure can be built
for id, def in Config.Structures do
	if def.Station then
		stationLevel[def.Station] = math.min(stationLevel[def.Station] or 99, def.Level or 1)
		check(Config.Stations[def.Station] ~= nil, "structure " .. id .. " is an unknown station " .. def.Station)
	end
end
for station in Config.Stations do
	check(stationLevel[station] ~= nil, "no structure is the station " .. station)
end

local inOrder = {}
for _, id in Config.ItemOrder do
	check(Config.Items[id] ~= nil, "ItemOrder has unknown " .. id)
	inOrder[id] = true
end
for id, def in Config.Items do
	check(type(def.Name) == "string" and def.Name ~= "", id .. ": name")
	check(type(def.Icon) == "string" and def.Icon ~= "", id .. ": icon")
	check(KINDS[def.Kind], id .. ": unknown kind " .. tostring(def.Kind))
	check(typeof(def.Color) == "Color3", id .. ": color")
	if def.Kind == "Material" or def.Kind == "Food" then
		check(inOrder[id], id .. " is missing from ItemOrder (the HUD / bag won't show it)")
	end
	check(obtainable(id) or def.Starter, id .. " can't be obtained anywhere")
	if def.Find then
		check(FIND[def.Find], id .. ": unknown Find " .. def.Find)
	end
	if not def.Craft and not def.Starter then
		check(type(def.Source) == "string" and def.Source ~= "", id .. ": no 'how to get' text (Source)")
	end
	if def.Kind == "Food" then
		check((def.Hunger or 0) + (def.Thirst or 0) > 0, id .. " fills nothing")
		check(def.Buff == nil or Config.Buffs[def.Buff] ~= nil, id .. ": unknown buff")
	end
	if def.Kind == "Tool" then
		check(def.ToolKind == "Axe" or def.ToolKind == "Pickaxe" or def.ToolKind == "Bucket", id .. ": tool kind")
		check(def.Tier >= 1 and def.Power >= 1 and def.Cooldown > 0, id .. ": tier / power / cooldown")
	end
	if def.Kind == "Weapon" then
		check(def.Slot == "Melee" or def.Slot == "Ranged", id .. ": slot")
		check(def.Damage > 0 and def.Cooldown > 0 and def.Range > 0, id .. ": damage / cooldown / range")
	end
	if def.Kind == "Armor" then
		check(def.Health > 0 and def.Reduce > 0 and def.Reduce < 0.8, id .. ": health / reduce")
	end
	local recipe = def.Craft
	if recipe then
		checkItems(recipe.Cost, id .. " recipe")
		check((recipe.Level or 1) <= Config.Levels.Max, id .. ": recipe level above max")
		if recipe.Station then
			check(Config.Stations[recipe.Station] ~= nil, id .. ": unknown station " .. recipe.Station)
			check((stationLevel[recipe.Station] or 99) <= (recipe.Level or 1), id .. ": its station unlocks after the recipe")
		end
		for item in recipe.Cost do
			check(item ~= id, id .. " needs itself")
			check(obtainable(item), id .. " needs " .. item .. " which can't be obtained")
		end
	end
end

-- 🪓 / ⛏️ tiers: every node can be worked, and a tool never needs ore it is needed for
for kind, node in Config.Nodes do
	if node.Tool then
		local best = 0
		for _, def in Config.Items do
			if def.Kind == "Tool" and def.ToolKind == node.Tool then
				best = math.max(best, def.Tier)
			end
		end
		check(best >= node.Tier, kind .. " needs a tier " .. node.Tier .. " " .. node.Tool .. " that doesn't exist")
	end
end
for _, kind in { "Axe", "Pickaxe" } do
	local starter = false
	for id, def in Config.Items do
		if def.Kind == "Tool" and def.ToolKind == kind then
			starter = starter or def.Starter == true
			if def.Craft then
				for item in def.Craft.Cost do
					local tier = nodeOf[item]
					if tier and not tradeOf[item] then
						check(tier < def.Tier, id .. " needs " .. item .. " that only a tier " .. def.Tier .. " tool can mine")
					end
				end
			end
		end
	end
	check(starter, "no starter " .. kind)
end
local starterWeapon = false
for _, def in Config.Items do
	starterWeapon = starterWeapon or (def.Kind == "Weapon" and def.Starter == true)
end
check(starterWeapon, "no starter weapon")

---------------------------------------------------------------------------
-- structures
---------------------------------------------------------------------------
local ordered = {}
for _, id in Config.StructureOrder do
	check(Config.Structures[id] ~= nil, "StructureOrder has unknown " .. id)
	check(not ordered[id], "StructureOrder lists " .. id .. " twice")
	ordered[id] = true
end
local firstArea = Config.Base.Levels[1].Area
for id, def in Config.Structures do
	check(ordered[id], id .. " is missing from StructureOrder (the build menu won't show it)")
	check(type(def.Name) == "string" and type(def.Icon) == "string", id .. ": name / icon")
	check(CATEGORIES[def.Category], id .. ": unknown category " .. tostring(def.Category))
	check(typeof(def.Size) == "Vector2" and def.Size.X > 0 and def.Size.Y > 0, id .. ": size")
	check(def.Size.X <= firstArea and def.Size.Y <= firstArea, id .. " doesn't fit on the first land")
	check(type(def.HP) == "number" and def.HP > 0, id .. ": hp")
	check(type(def.Desc) == "string" and def.Desc ~= "", id .. ": description")
	checkItems(def.Cost, "structure " .. id)
	for item in def.Cost do
		check(obtainable(item), id .. " needs " .. item .. " which can't be obtained")
	end
	check((def.Level or 1) >= 1 and (def.Level or 1) <= Config.Levels.Max, id .. ": level")
	if def.NeedStation then
		check(Config.Stations[def.NeedStation] ~= nil, id .. ": unknown NeedStation")
		check((stationLevel[def.NeedStation] or 99) <= (def.Level or 1), id .. ": needs a station that unlocks later")
	end
	if def.Tower then
		local t = def.Tower
		check(t.Range > 10 and t.Damage > 0 and t.Every > 0, id .. ": tower stats")
		check(SHOTS[t.Shot], id .. ": unknown shot " .. tostring(t.Shot))
	end
	if def.Trap then
		check(def.Trap.Damage > 0 and def.Trap.Every > 0, id .. ": trap stats")
		check(def.Block == false, id .. ": traps must be walkable")
	end
	if def.Produce then
		checkItems(def.Produce, id .. " produce")
		check((def.Every or 0) > 0, id .. ": produce interval")
	end
	if def.Convert then
		check(type(def.Convert.From) == "table" and type(def.Convert.To) == "table", id .. ": convert must be { From = {..}, To = {..} }")
		checkItems(def.Convert.From or {}, id .. " convert from")
		checkItems(def.Convert.To or {}, id .. " convert to")
		check((def.Every or 0) > 0, id .. ": convert interval")
		-- a machine never needs what only a later machine makes
		for item in def.Convert.From or {} do
			local gatherable = nodeOf[item] ~= nil or lootOf[item] or tradeOf[item]
			local maker = not gatherable and producedBy[item]
			local makerDef = maker and Config.Structures[maker]
			check(not makerDef or (makerDef.Level or 1) <= (def.Level or 1), id .. " needs " .. item .. " that unlocks later")
		end
	end
end
check(Config.Structures.Workbench.Level == 1, "the Workbench must be buildable from level 1")

---------------------------------------------------------------------------
-- base levels and upgrades
---------------------------------------------------------------------------
local lastArea, lastHP, lastLevel = 0, 0, 0
for i, level in Config.Base.Levels do
	check(level.Area > lastArea and level.HearthHP > lastHP, "base level " .. i .. " must grow")
	check(level.Area <= Config.Base.PlotSize, "base level " .. i .. " is bigger than the plot")
	check((level.Level or 1) >= lastLevel, "base level " .. i .. " unlocks before the previous one")
	checkItems(level.Cost, "base level " .. i)
	lastArea, lastHP, lastLevel = level.Area, level.HearthHP, level.Level or 1
end
for key, upgrade in Config.Upgrades do
	local last = 0
	check(upgrade.PerLevel > 0, key .. ": per level")
	for i, step in upgrade.Levels do
		check(step.Level >= last, key .. " step " .. i .. " unlocks before the previous one")
		checkItems(step.Cost, key .. " step " .. i)
		last = step.Level
	end
end

---------------------------------------------------------------------------
-- zones, nodes, animals
---------------------------------------------------------------------------
local lastOuter = 0
for zone = 0, #Config.World.Zones do
	local def = Config.World.Zones[zone]
	check(def ~= nil and def.Outer > lastOuter, "zone " .. zone .. " ring")
	lastOuter = def.Outer
	for _, entry in Config.ZoneNodes[zone] or {} do
		check(Config.Nodes[entry[1]] ~= nil, "zone " .. zone .. " grows unknown " .. tostring(entry[1]))
	end
	for _, entry in Config.ZoneAnimals[zone] or {} do
		local enemy = Config.Enemies[entry[1]]
		check(enemy ~= nil and enemy.Animal, "zone " .. zone .. " has unknown animal " .. tostring(entry[1]))
	end
end
check(lastOuter == Config.World.Radius, "the last zone must end at the map edge")
check(#Config.ZoneNodes[0] > 0, "the village needs a few trees and rocks for the first minute")
-- each ore grows in the zone that its pickaxe opens (deeper = better)
local oreZone = {}
for zone = 1, #Config.World.Zones do
	for _, entry in Config.ZoneNodes[zone] do
		oreZone[entry[1]] = oreZone[entry[1]] or zone
	end
end
check((oreZone.Iron or 0) < (oreZone.Gold or 0) and (oreZone.Gold or 0) < (oreZone.Diamond or 0), "ores must get rarer outward")

---------------------------------------------------------------------------
-- enemies and raids
---------------------------------------------------------------------------
for kind, def in Config.Enemies do
	check(def.HP > 0 and def.Speed > 0, kind .. ": hp / speed")
	check(type(def.Name) == "string", kind .. ": name")
	if def.Human then
		check(type(def.Weapon) == "string", kind .. ": weapon")
		check((def.Damage > 0 or def.Explode ~= nil) and def.Range > 0 and def.Cooldown > 0, kind .. ": damage / range / cooldown")
		check(def.Cost and def.Cost > 0, kind .. ": raid cost")
	end
	if def.Summon then
		check(Config.Enemies[def.Summon.Kind] ~= nil, kind .. ": unknown summon")
	end
end
local lastRaider = 0
for _, kind in Config.RaiderOrder do
	local def = Config.Enemies[kind]
	check(def ~= nil and def.Human and not def.Boss, "raider order: " .. kind)
	if def then
		check(def.Level >= lastRaider, "raider order must unlock by level: " .. kind)
		lastRaider = def.Level
	end
end
local raids = Config.Raids
for i = 2, #raids.Waves do
	check(raids.Waves[i] > raids.Waves[i - 1], "raid waves must be in order")
end
check(raids.Waves[#raids.Waves] < Config.Day.NightSeconds - 20, "the last wave comes too late in the night")
local lastBudget = 0
for level = 1, Config.Levels.Max do
	local budget = Util.RaidBudget(Config, level, level)
	check(budget >= lastBudget, "raid budget must grow with level")
	lastBudget = budget
end
check(Util.RaidBudget(Config, 1, 0) == raids.FirstBudget, "the first night must be gentle")
local supply = Config.Events.SupplyDrop
for zone, loot in supply.Loot do
	check(Config.World.Zones[zone] ~= nil, "supply loot for unknown zone " .. zone)
	checkItems(loot, "supply zone " .. zone)
end
for zone, guards in supply.Guards do
	for _, kind in guards do
		check(Config.Enemies[kind] ~= nil, "supply guard " .. kind .. " in zone " .. zone)
	end
end

---------------------------------------------------------------------------
-- POIs
---------------------------------------------------------------------------
local ids = {}
for i, poi in Config.POIs do
	check(not ids[poi.Id], "duplicate POI " .. poi.Id)
	ids[poi.Id] = true
	check(poi.Distance > Config.World.Zones[0].Outer + 30, poi.Id .. " is inside the village")
	check(poi.Distance < Config.World.Radius - 40, poi.Id .. " is at the map edge")
	checkItems(poi.Loot, "POI " .. poi.Id)
	if poi.Nodes then
		check(Config.Nodes[poi.Nodes[1]] ~= nil, poi.Id .. ": unknown nodes")
	end
	for _, kind in poi.Guards or {} do
		check(Config.Enemies[kind] ~= nil and Config.Enemies[kind].Human, poi.Id .. ": unknown guard " .. kind)
	end
	if poi.Blessing then
		check(Config.Buffs[poi.Blessing] ~= nil, poi.Id .. ": unknown blessing")
	end
	local p = Util.Polar(poi.Angle, poi.Distance)
	for j = i + 1, #Config.POIs do
		local other = Config.POIs[j]
		check(Util.FlatDistance(p, Util.Polar(other.Angle, other.Distance)) > 90, poi.Id .. " and " .. other.Id .. " are too close")
	end
	-- the 4 roads run at 0 / 90 / 180 / 270 degrees: keep POIs off them
	local off = poi.Angle % 90
	local gap = math.min(off, 90 - off)
	check(math.rad(gap) * poi.Distance > 25, poi.Id .. " sits on a road")
end

---------------------------------------------------------------------------
-- 🏭 machine levels: every upgrade costs things you can get, and costs grow
---------------------------------------------------------------------------
for _, extra in Config.Factory.Extra do
	check(Config.Items[extra.Item] ~= nil, "factory extra item " .. extra.Item)
	check(obtainable(extra.Item), "factory extra " .. extra.Item .. " can't be obtained")
end
for id, def in Config.Structures do
	if Util.IsMachine(def) then
		local last = 0
		for level = 1, Config.Factory.MaxLevel - 1 do
			local cost = Util.MachineUpgradeCost(Config, id, level)
			check(cost ~= nil, id .. " has no upgrade cost at level " .. level)
			local total = 0
			for item, n in cost or {} do
				check(Config.Items[item] ~= nil and n > 0, id .. " level " .. level .. " bad cost " .. item)
				total += n
			end
			check(total >= last, id .. " upgrades should get more expensive")
			last = total
		end
		check(Util.MachineUpgradeCost(Config, id, Config.Factory.MaxLevel) == nil, id .. " should stop at max level")
	end
end
check(Util.MachineMult(Config, 1) == 1 and Util.MachineMult(Config, 3) > Util.MachineMult(Config, 2), "machine output per level")

---------------------------------------------------------------------------
-- 💰 shop: every pass / product is well formed and gives real things
---------------------------------------------------------------------------
local passSeen = {}
for _, key in Config.GamePassOrder do
	local def = Config.GamePasses[key]
	check(def ~= nil, "GamePassOrder has unknown " .. key)
	passSeen[key] = true
	if def then
		check(
			type(def.Id) == "number" and def.Price > 0 and type(def.Name) == "string" and type(def.Desc) == "string",
			key .. ": pass fields"
		)
	end
end
for key in Config.GamePasses do
	check(passSeen[key], key .. " is missing from GamePassOrder")
end
local ACTIONS = { Repair = true, Shield = true, Shift = true }
local productSeen = {}
local productIds = {}
for _, key in Config.ProductOrder do
	local def = Config.Products[key]
	check(def ~= nil, "ProductOrder has unknown " .. key)
	productSeen[key] = true
	if def then
		check(type(def.Id) == "number" and def.Price > 0 and type(def.Name) == "string", key .. ": product fields")
		check((def.Give ~= nil) ~= (def.Action ~= nil), key .. " needs exactly one of Give / Action")
		if def.Give then
			checkItems(def.Give, "product " .. key)
		else
			check(ACTIONS[def.Action], key .. ": unknown action " .. tostring(def.Action))
			check(type(def.Desc) == "string", key .. ": description")
		end
		if def.Id ~= 0 then
			check(not productIds[def.Id], key .. " shares an id")
			productIds[def.Id] = true
		end
	end
end
for key in Config.Products do
	check(productSeen[key], key .. " is missing from ProductOrder")
end

---------------------------------------------------------------------------
-- villagers: each sits at a guarded place, does one useful thing
---------------------------------------------------------------------------
local villagerSeen = {}
local usedPOI = {}
for _, id in Config.VillagerOrder do
	check(Config.Villagers[id] ~= nil, "VillagerOrder has unknown " .. id)
	check(not villagerSeen[id], "VillagerOrder lists " .. id .. " twice")
	villagerSeen[id] = true
end
for id, def in Config.Villagers do
	check(villagerSeen[id], id .. " is missing from VillagerOrder")
	check(type(def.Name) == "string" and type(def.Icon) == "string" and type(def.Desc) == "string", id .. ": name / icon / desc")
	check(typeof(def.Shirt) == "Color3", id .. ": shirt colour")
	check(def.Level >= 1 and def.Level <= Config.Levels.Max, id .. ": level")
	local poi = nil
	for _, p in Config.POIs do
		if p.Id == def.POI then
			poi = p
		end
	end
	check(poi ~= nil, id .. ": unknown POI " .. tostring(def.POI))
	check(poi and poi.Guards ~= nil and #poi.Guards > 0, id .. ": its place has no guards to beat")
	check(not usedPOI[def.POI], id .. " shares a cage place with another villager")
	usedPOI[def.POI] = true
	local jobs = (if def.Produce then 1 else 0) + (if def.Tower then 1 else 0) + (if def.Heal then 1 else 0)
	check(jobs == 1, id .. " should have exactly one job (Produce / Tower / Heal)")
	if def.Produce then
		checkItems(def.Produce, id .. " produce")
		check((def.Every or 0) > 0, id .. ": produce interval")
	end
	if def.Tower then
		check(def.Tower.Range > 10 and def.Tower.Damage > 0 and def.Tower.Every > 0 and SHOTS[def.Tower.Shot], id .. ": guard stats")
	end
end
-- the deeper the cage, the higher the level
local lastVillagerLevel = 0
for _, id in Config.VillagerOrder do
	local def = Config.Villagers[id]
	check(def.Level >= lastVillagerLevel, "villagers should unlock in order: " .. id)
	lastVillagerLevel = def.Level
end
check(Config.Coop.HelpCallBelow > 0 and Config.Coop.HelpCallBelow < 1 and Config.Coop.HelperXP >= 1, "co-op settings")

---------------------------------------------------------------------------
-- home plots: a ring around the plaza, inside the village, apart
---------------------------------------------------------------------------
local layout = Util.PlotLayout(Config)
check(#layout == Config.Base.Plots, "plot count")
local half = Config.Base.PlotSize / 2
local diag = half * math.sqrt(2)
for i, spot in layout do
	local d = Util.FlatDistance(spot.Center, Vector3.new(0, 0, 0))
	check(d - diag > Config.World.Plaza - 6, "plot " .. i .. " overlaps the plaza")
	check(d + diag < Config.World.Zones[0].Outer + 10, "plot " .. i .. " sticks out of the village")
	for j = i + 1, #layout do
		check(Util.FlatDistance(spot.Center, layout[j].Center) > Config.Base.PlotSize, "plots " .. i .. " and " .. j .. " overlap")
	end
	local cf = CFrame.lookAt(spot.Center, spot.Center + spot.Facing)
	check(cf.LookVector:Dot(spot.Facing) > 0.99, "plot " .. i .. " faces the wild")
end
local hearth = Config.Base.HearthOffset
check(math.abs(hearth.X) + 4 < firstArea / 2 and math.abs(hearth.Z) + 4 < firstArea / 2, "the heart must sit on the first land")

---------------------------------------------------------------------------
-- tutorial, day, sounds
---------------------------------------------------------------------------
local TUTORIAL = { Wood = true, Stone = true, Workbench = true, StoneAxe = true, Walls = true, Tower = true, Eat = true, Night = true }
for i, step in Config.Tutorial.Steps do
	check(TUTORIAL[step.Id], "tutorial step " .. i .. ": nothing reports " .. tostring(step.Id))
	check(step.Target >= 1, "tutorial step " .. i .. " target")
	checkItems(step.Reward or {}, "tutorial step " .. i)
	check(type(step.Text) == "string", "tutorial step " .. i .. " text")
end
check(
	Config.Items.StoneAxe.Craft.Level == 1 and Config.Items.StoneAxe.Craft.Station == "Workbench",
	"the tutorial's Stone Axe must be a level 1 Workbench recipe"
)
check(Config.Structures.ArrowTower.Level <= 2, "the tutorial's Arrow Tower must unlock early")
check(raids.EligibleStep <= #Config.Tutorial.Steps, "raids would never start")
check(Config.Day.DaySeconds > 120 and Config.Day.NightSeconds > 60, "day / night lengths")

-- every sound the client plays exists
local used = {}
local function scan(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			scan(path)
		elseif name:match("%.luau$") then
			for sound in fs.readFile(path):gmatch('PlaySound%("([%w_]+)"') do
				used[sound] = path
			end
			for sound in fs.readFile(path):gmatch('then "([%w_]+)" else "([%w_]+)"') do
				local _ = sound
			end
		end
	end
end
scan("src/client")
for sound, path in used do
	check(Config.Sounds[sound] ~= nil, path .. " plays unknown sound " .. sound)
end
for _, sound in { "Chop", "HitStone", "Eat", "Error", "Coin", "Hurt" } do
	check(Config.Sounds[sound] ~= nil, "sound " .. sound .. " missing")
end
for _, key in { "Day", "Home", "Dusk", "Night", "Boss" } do
	check(type(Config.Music[key]) == "string", "music " .. key .. " missing")
end

-- pacing printout
local xp = {}
for level = 1, 10 do
	table.insert(xp, string.format("L%d %d", level, Util.XPForLevel(Config, level)))
end
print("XP per level: " .. table.concat(xp, "  "))
local budget = {}
for _, level in { 1, 3, 5, 8, 12, 16, 20, 25 } do
	table.insert(budget, string.format("L%d %d", level, Util.RaidBudget(Config, level, level * 2)))
end
print("Raid points: " .. table.concat(budget, "  "))

-- ☰ every menu entry opens a panel that exists
for _, entry in Config.Menu do
	check(fs.isFile("src/client/UI/Panels/" .. entry.Id .. ".luau"), "menu entry " .. entry.Id .. " has no panel")
	check(
		type(entry.Icon) == "string" and type(entry.Name) == "string" and type(entry.Desc) == "string",
		"menu entry " .. entry.Id .. " is incomplete"
	)
end

-- 🏆 achievements: known stats, rising tiers, real reward items
local STATS = { BestNight = true, Level = true, FactoryLevel = true, BestEnhance = true, Comfort = true }
for _, stat in { "Kills", "BossKills", "Golems", "Titans", "Projects", "Built", "Crafted", "Gathered", "Rescued", "Helped" } do
	STATS[stat] = true
end
local seenAchievements = {}
for _, def in Config.Achievements do
	check(STATS[def.Stat], "achievement " .. def.Id .. " uses an unknown stat " .. tostring(def.Stat))
	check(not seenAchievements[def.Id], "achievement id used twice: " .. def.Id)
	seenAchievements[def.Id] = true
	for i = 2, #def.Tiers do
		check(def.Tiers[i] > def.Tiers[i - 1], "achievement " .. def.Id .. " tiers must rise")
	end
	local items = Util.AchievementReward(Config, #def.Tiers)
	for item in items do
		check(Config.Items[item] ~= nil, "achievement reward " .. item .. " is not an item")
	end
end
-- ⚒️ enhancement: every gear piece has a cost for every step
for id, def in Config.Items do
	if def.Kind == "Weapon" or def.Kind == "Armor" or (def.Kind == "Tool" and def.ToolKind ~= "Bucket") then
		for level = 0, Config.Enhance.Max - 1 do
			local cost = Util.EnhanceCost(Config, id, level)
			check(cost ~= nil and next(cost) ~= nil, "no enhance cost for " .. id .. " +" .. level)
		end
	end
end
-- 🛡️ every defense can level up
for id, def in Config.Structures do
	if Util.IsDefense(def) then
		check(Util.MachineUpgradeCost(Config, id, 1) ~= nil, "defense " .. id .. " can't level up")
	end
end

-- 🎁 daily rewards / quests point at real items and real events
local EVENTS = { KillRaider = true, KillAnimal = true, Night = true, Craft = true, Build = true }
for _, quest in Config.Daily.Quests do
	local event = quest.Event
	local gather = string.match(event, "^Gather:(%w+)$")
	check(EVENTS[event] or (gather and Config.Items[gather]), "daily quest " .. quest.Id .. " has an unknown event " .. event)
	check(quest.Target > 0 and quest.XP > 0, "daily quest " .. quest.Id .. " needs a target and XP")
	for item in quest.Reward do
		check(Config.Items[item] ~= nil, "daily quest " .. quest.Id .. " rewards unknown " .. item)
	end
end
local level1 = 0
for _, quest in Config.Daily.Quests do
	if (quest.Level or 1) <= 1 then
		level1 += 1
	end
end
check(level1 >= Config.Daily.QuestCount, "a level 1 player can't get " .. Config.Daily.QuestCount .. " daily quests")
for day, items in Config.Daily.Rewards do
	for item in items do
		check(Config.Items[item] ~= nil, "daily reward day " .. day .. " gives unknown " .. item)
	end
end
for key, def in Config.Products do
	for item in def.Give or {} do
		check(Config.Items[item] ~= nil, "product " .. key .. " gives unknown " .. item)
	end
	check(table.find(Config.ProductOrder, key) ~= nil, "product " .. key .. " is not in ProductOrder")
end

if failures > 0 then
	print(string.format("\n%d config check(s) FAILED", failures))
	process.exit(1)
end
print("✅ All config checks passed")
