--[[
	Balance report - run with Lune:
	    lune run tests/Balance.luau            (prints the report)
	    lune run tests/Balance.luau -- --check (exits 1 if a level is off)

	Plays the game on paper from Config: how fast you gather with the best
	tool you can have at each level, how long each level takes, how strong
	the night raid is against the defenses a normal player has by then
	(a reference base per level, see BUILDS), and how long the things you
	need take to gather. A second-by-second raid fight decides each night:

	  - raiders walk in from 95 studs, towers shoot once they are in range
	  - they hit the wall in front of them (two pieces), then the heart fire
	  - you (half the time at the fight) and your villagers shoot too

	Verdicts: 🟢 easy (cleared, walls hardly scratched), 🟡 fair (walls hurt),
	🟠 hard (wall broken, heart hit), 🔴 lost (the heart fire went out).
	Aims: early nights 🟢/🟡, mid game 🟡 with some 🟠 on boss / blood moon
	nights, a base that is behind on defenses should lose.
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
	return luau.load(fs.readFile(path), { debugName = path, environment = table.clone(env) })()
end
local Config = load("src/shared/Config.luau")
local Util = load("src/shared/Util.luau")

local CHECK = table.find(process.args, "--check") ~= nil
local problems = {}
local function problem(text: string)
	table.insert(problems, text)
end

---------------------------------------------------------------------------
-- 1. gathering: units per minute with the best tool you can craft
---------------------------------------------------------------------------
-- walking from one node to the next (and to the zone and back, averaged)
local WALK = { Wood = 5, Stone = 7, Iron = 10, Gold = 12, Diamond = 14, Obsidian = 16, Berries = 6 }
-- time really spent hitting things (the rest: eating, animals, walking home)
local FOCUS = 0.75
-- the zone each ore grows in: walking there and back from home (studs from
-- your plot) eats into a 3-minute trip
local ZONE_OF = { Wood = 1, Stone = 1, Iron = 2, Gold = 3, Diamond = 4, Obsidian = 5 }
local TRIP = 180
local function commute(drop: string): number
	local zone = Config.World.Zones[ZONE_OF[drop]]
	local inner = Config.World.Zones[ZONE_OF[drop] - 1] or Config.World.Zones[0]
	local distance = (zone.Outer + inner.Outer) / 2 - Config.Base.Ring
	local seconds = 2 * distance / Config.Player.WalkSpeed
	return TRIP / (TRIP + seconds)
end
local NODE_FOR = { Wood = "Tree", Stone = "Rock", Iron = "Iron", Gold = "Gold", Diamond = "Diamond", Obsidian = "Obsidian" }

local function bestTool(kind: string, level: number)
	local best = nil
	for _, def in Config.Items do
		if def.Kind == "Tool" and def.ToolKind == kind then
			local need = if def.Craft then def.Craft.Level or 1 else 1
			if need <= level and (not best or def.Tier > best.Tier) then
				best = def
			end
		end
	end
	return best
end

-- units / minute of `drop` at `level` (0 if no tool can mine it yet)
local function gatherRate(drop: string, level: number): number
	local node = Config.Nodes[NODE_FOR[drop]]
	local tool = bestTool(node.Tool, level)
	if not tool or tool.Tier < node.Tier then
		return 0
	end
	local per = Util.NodeYield(Config, node, tool)
	local swings = math.ceil(node.Amount / per)
	local seconds = swings * tool.Cooldown + WALK[drop]
	return node.Amount / seconds * 60 * FOCUS * commute(drop)
end

-- the whole server's nodes shared by 6 busy players: a node is gone until
-- it grows back, so rare ore runs out when everyone mines it
local function serverShare(drop: string): number
	local nodeId = NODE_FOR[drop]
	local nodes = 0
	for _, list in Config.ZoneNodes do
		for _, entry in list do
			if entry[1] == nodeId or (drop == "Wood" and entry[1] == "Pine") then
				nodes += entry[2]
			end
		end
	end
	local node = Config.Nodes[nodeId]
	return nodes * node.Amount / node.Respawn * 60 / 6
end

local function rate(drop: string, level: number): number
	return math.min(gatherRate(drop, level), serverShare(drop))
end

---------------------------------------------------------------------------
-- 2. the reference base: what a normal player has built at each level
---------------------------------------------------------------------------
-- { level, structures = { id = count }, wall = id, villagers = {...} }
local BUILDS = {
	{ From = 1, Wall = "WoodWall", Build = { WoodWall = 8, WoodGate = 1 } },
	{ From = 2, Wall = "WoodWall", Build = { WoodWall = 10, WoodGate = 1, ArrowTower = 1, SpikeTrap = 2 } },
	{ From = 3, Wall = "StoneWall", Build = { StoneWall = 10, WoodGate = 1, ArrowTower = 2, SpikeTrap = 2 } },
	{ From = 5, Wall = "StoneWall", Build = { StoneWall = 12, WoodGate = 1, ArrowTower = 3, SpikeTrap = 3 } },
	{ From = 6, Wall = "IronWall", Build = { IronWall = 12, WoodGate = 1, ArrowTower = 2, StoneTower = 2, SpikeTrap = 3 } },
	{ From = 8, Wall = "IronWall", Build = { IronWall = 14, WoodGate = 1, ArrowTower = 2, StoneTower = 3, SpikeTrap = 4 } },
	{ From = 10, Wall = "BrickWall", Build = { BrickWall = 14, WoodGate = 1, StoneTower = 3, Ballista = 1, Cannon = 1, SpikeTrap = 4 } },
	{ From = 12, Wall = "BrickWall", Build = { BrickWall = 16, WoodGate = 1, StoneTower = 2, Ballista = 2, Cannon = 2, SpikeTrap = 4 } },
	{ From = 14, Wall = "DiamondWall", Build = { DiamondWall = 16, WoodGate = 1, Ballista = 2, Cannon = 2, TeslaCoil = 1, SpikeTrap = 4 } },
	{
		From = 16,
		Wall = "DiamondWall",
		Build = { DiamondWall = 18, WoodGate = 1, Ballista = 3, Cannon = 2, TeslaCoil = 2, CrystalSpire = 1, SpikeTrap = 5 },
	},
	{
		From = 20,
		Wall = "DiamondWall",
		Build = { DiamondWall = 20, WoodGate = 1, Ballista = 3, Cannon = 3, TeslaCoil = 3, CrystalSpire = 2, SpikeTrap = 6 },
	},
	{
		From = 28,
		Wall = "ObsidianWall",
		Build = { ObsidianWall = 20, WoodGate = 1, Ballista = 3, Cannon = 3, TeslaCoil = 4, CrystalSpire = 3, SpikeTrap = 6 },
	},
	{
		From = 36,
		Wall = "ObsidianWall",
		Build = { ObsidianWall = 22, WoodGate = 1, Ballista = 4, Cannon = 3, TeslaCoil = 5, CrystalSpire = 4, SpikeTrap = 6 },
	},
	{
		From = 44,
		Wall = "ObsidianWall",
		Build = { ObsidianWall = 24, WoodGate = 1, Ballista = 4, Cannon = 4, TeslaCoil = 6, CrystalSpire = 5, SpikeTrap = 8 },
	},
}

-- how far a normal player has levelled their defense types and gear by now
-- (well under the caps: the costs grow fast)
local function defenseLevelAt(level: number): number
	return math.min(Util.UpgradeCap(Config, { Level = level }), 1 + math.floor(level * 0.3))
end
local function enhanceAt(level: number): number
	return math.min(Util.EnhanceCap(Config, { Level = level }), math.floor(level / 6))
end
local function buildAt(level: number)
	local pick = BUILDS[1]
	for _, build in BUILDS do
		if build.From <= level then
			pick = build
		end
	end
	return pick
end

-- the villagers you have rescued by this level (the guards get harder)
local function villagersAt(level: number): { string }
	local list = {}
	for _, id in Config.VillagerOrder do
		if Config.Villagers[id].Level + 1 <= level then
			table.insert(list, id)
		end
	end
	return list
end

local function bestWeapon(slot: string, level: number)
	local best = nil
	for _, def in Config.Items do
		if def.Kind == "Weapon" and def.Slot == slot then
			local need = if def.Craft then def.Craft.Level or 1 else 1
			if need <= level and (not best or def.Damage / def.Cooldown > best.Damage / best.Cooldown) then
				best = def
			end
		end
	end
	return best
end

local function baseLevelAt(level: number): number
	local best = 1
	for i, def in Config.Base.Levels do
		if (def.Level or 1) <= level then
			best = i
		end
	end
	return best
end

---------------------------------------------------------------------------
-- 3. one night, second by second
---------------------------------------------------------------------------
-- a tiny seeded random (Lune has no Random)
local rng = {}
do
	local seed = 7
	local function next01(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	function rng:NextNumber(): number
		return next01()
	end
	function rng:NextInteger(a: number, b: number): number
		return a + math.floor(next01() * (b - a + 1))
	end
end

local function compose(level: number, nights: number, boss: boolean, blood: boolean): { string }
	local budget = Util.RaidBudget(Config, level, nights)
	if blood then
		budget = math.floor(budget * Config.Raids.BloodMoon.Budget)
	end
	local list = {}
	if boss then
		table.insert(list, "Warlord")
		budget = math.max(2, budget - Config.Enemies.Warlord.Cost)
	end
	local pool = {}
	for _, kind in Config.RaiderOrder do
		if Config.Enemies[kind].Level <= level then
			table.insert(pool, kind)
		end
	end
	if nights <= 0 then
		pool = { "Scout" }
	end
	local guard = 0
	while budget > 0 and guard < 200 do
		guard += 1
		local kind = pool[rng:NextInteger(1, #pool)]
		local cost = Config.Enemies[kind].Cost
		if cost > budget then
			kind = "Scout"
			cost = 1
		end
		table.insert(list, kind)
		budget -= cost
	end
	return list
end

type Raider = { Kind: string, Def: any, HP: number, Wave: number, Arrive: number, InRange: number, Elite: boolean }

-- returns verdict, details
local function night(level: number, nights: number, opts)
	opts = opts or {}
	local boss = opts.Boss == true
	local kinds = opts.Kinds or compose(level, nights, boss, opts.Blood == true)
	local build = opts.Build or buildAt(level)
	local hpMult = Util.RaidHPMult(Config, level)
	local hitMult = Util.RaidDamageMult(Config, level)
	local defMult = Util.DefenseMult(Config, opts.DefenseLevel or defenseLevelAt(level))
	local eliteChance = math.min(Config.Raids.EliteMax or 1, Config.Raids.EliteChancePerLevel * level)

	-- defenses
	local towers = {}
	for id, n in build.Build do
		local def = Config.Structures[id]
		if def.Tower then
			for _ = 1, n do
				table.insert(towers, { Def = def.Tower, Next = 0, Mult = defMult })
			end
		end
	end
	local trapDps = 0
	for id, n in build.Build do
		local def = Config.Structures[id]
		if def.Trap then
			-- a raider stands on a trap a third of the time it is at the wall
			trapDps += def.Trap.Damage * defMult / def.Trap.Every * math.min(n, 2) * 0.33
		end
	end
	for _, id in opts.Villagers or villagersAt(level) do
		local def = Config.Villagers[id]
		if def.Tower then
			table.insert(towers, { Def = def.Tower, Next = 0 })
		end
	end
	local melee = bestWeapon("Melee", level)
	local ranged = bestWeapon("Ranged", level)
	local might = 1 + (if level >= 10 then 0.3 * 0.5 else 0) -- a feast half the time
	-- your gear's +steps and your level make every hit bigger
	local me = { Level = level, Enhance = {} }
	for _, def in { melee, ranged } do
		for id, item in Config.Items do
			if item == def then
				me.Enhance[id] = enhanceAt(level)
			end
		end
	end
	local function hit(def): number
		for id, item in Config.Items do
			if item == def then
				return Util.WeaponDamage(Config, me, id, def)
			end
		end
		return def.Damage
	end
	local playerDps = (hit(melee) / melee.Cooldown) * might * (opts.PlayerShare or 0.5)
	local playerRanged = if ranged then hit(ranged) / ranged.Cooldown * (opts.PlayerShare or 0.5) * 0.5 else 0

	local wallDef = Config.Structures[build.Wall]
	local front = wallDef.HP * defMult * 2 -- the two pieces they gather at
	local frontMax = front
	local baseLevel = baseLevelAt(level)
	local heart = Config.Base.Levels[baseLevel].HearthHP
	local heartMax = heart

	-- the raiders, split over the waves like RaidService does
	local raiders: { Raider } = {}
	local count = #Config.Raids.Waves
	for i, kind in kinds do
		local def = Config.Enemies[kind]
		local wave = if kind == "Warlord" then count else ((i - 1) % count) + 1
		local elite = not def.Boss and rng:NextNumber() < eliteChance
		local hp = def.HP * hpMult * (if elite then Config.Raids.EliteHP else 1)
		local start = Config.Raids.Waves[wave]
		local walk = Config.Raids.SpawnDistance - 22 - (if def.Ranged then def.Range * 0.6 else 0)
		table.insert(raiders, {
			Kind = kind,
			Def = def,
			HP = hp,
			Elite = elite,
			Arrive = start + walk / def.Speed,
			InRange = start + (Config.Raids.SpawnDistance - 50) / def.Speed,
			Next = 0,
			Slam = 0,
			Summon = 0,
		})
	end
	local totalHP = 0
	for _, r in raiders do
		totalHP += r.HP
	end

	local t = 0
	local dt = 0.25
	local killed = 0
	local lastKill = 0
	while t < Config.Day.NightSeconds and heart > 0 do
		t += dt
		local alive = {}
		for _, r in raiders do
			if r.HP > 0 and t >= r.InRange then
				table.insert(alive, r)
			end
		end
		table.sort(alive, function(a, b)
			return a.Arrive < b.Arrive
		end)
		-- towers
		for _, tower in towers do
			if t >= tower.Next and #alive > 0 then
				tower.Next = t + tower.Def.Every
				local hits = math.min(#alive, tower.Def.Chain or (if tower.Def.Splash then 2 else 1))
				for i = 1, hits do
					local r = alive[i]
					local dmg = tower.Def.Damage * (tower.Mult or 1)
					if r.Def.ArrowResist then
						dmg *= 1 - r.Def.ArrowResist
					end
					r.HP -= dmg
				end
			end
		end
		-- you (melee at the wall, bow before) + traps
		local atWall = {}
		for _, r in alive do
			if r.HP > 0 and t >= r.Arrive then
				table.insert(atWall, r)
			end
		end
		if atWall[1] then
			atWall[1].HP -= (playerDps + trapDps) * dt
		elseif alive[1] then
			alive[1].HP -= playerRanged * dt
		end
		-- raiders hit the wall, then the heart
		for _, r in atWall do
			if r.HP > 0 then
				local def = r.Def
				local mult = (if r.Elite then Config.Raids.EliteDamage else 1) * hitMult
				local dmg = 0
				if def.Explode then
					dmg = def.Explode.StructureDamage * mult
					r.HP = 0 -- boom
				elseif t >= r.Next then
					r.Next = t + def.Cooldown
					dmg = def.StructureDamage * mult
				end
				if def.Slam and t >= r.Slam then
					r.Slam = t + def.Slam.Every
					dmg += def.Slam.StructureDamage * mult
				end
				if def.Summon and t >= r.Summon and r.Summon > 0 then
					for _ = 1, def.Summon.Count do
						local scout = Config.Enemies[def.Summon.Kind]
						table.insert(raiders, {
							Kind = def.Summon.Kind,
							Def = scout,
							HP = scout.HP * hpMult,
							Elite = false,
							Arrive = t + 2,
							InRange = t,
							Next = 0,
							Slam = 0,
							Summon = 0,
						})
					end
				end
				if def.Summon and t >= r.Summon then
					r.Summon = t + def.Summon.Every
				end
				if front > 0 then
					front -= dmg
				else
					heart -= dmg
				end
			end
		end
		for _, r in raiders do
			if r.HP <= 0 and not r.Dead then
				r.Dead = true
				killed += 1
				lastKill = t
			end
		end
	end
	local left = 0
	for _, r in raiders do
		if not r.Dead then
			left += 1
		end
	end
	local verdict
	if heart <= 0 then
		verdict = "🔴"
	elseif front <= 0 then
		verdict = "🟠"
	elseif front < frontMax * 0.5 or left > 0 then
		verdict = "🟡"
	else
		verdict = "🟢"
	end
	local dps = 0
	for _, tower in towers do
		dps += tower.Def.Damage * (tower.Mult or 1) / tower.Def.Every * (tower.Def.Chain or (if tower.Def.Splash then 2 else 1))
	end
	return verdict,
		{
			Raiders = #kinds,
			HP = totalHP,
			DefenseDps = dps + playerDps,
			Wall = math.max(0, front) / frontMax,
			Heart = math.max(0, heart) / heartMax,
			Cleared = left == 0,
			ClearAt = if left == 0 then lastKill else nil,
			Left = left,
		}
end

-- the most common verdict over a few tries (the composition is random)
local ORDER = { ["🟢"] = 1, ["🟡"] = 2, ["🟠"] = 3, ["🔴"] = 4 }
local function nightAvg(level: number, nights: number, opts, tries: number?)
	local worst, sumWall, sumHeart, sumHP, sumN, sumDps, clears = "🟢", 0, 0, 0, 0, 0, 0
	local tally = {}
	tries = tries or 12
	for _ = 1, tries do
		local verdict, info = night(level, nights, opts)
		tally[verdict] = (tally[verdict] or 0) + 1
		if ORDER[verdict] > ORDER[worst] then
			worst = verdict
		end
		sumWall += info.Wall
		sumHeart += info.Heart
		sumHP += info.HP
		sumN += info.Raiders
		sumDps = info.DefenseDps
		clears += if info.Cleared then 1 else 0
	end
	local common, best = "🟢", -1
	for verdict, n in tally do
		if n > best or (n == best and ORDER[verdict] > ORDER[common]) then
			common, best = verdict, n
		end
	end
	return common,
		{
			Worst = worst,
			Wall = sumWall / tries,
			Heart = sumHeart / tries,
			HP = sumHP / tries,
			Raiders = sumN / tries,
			Dps = sumDps,
			Clear = clears / tries,
		}
end

---------------------------------------------------------------------------
-- 4. how long each level takes
---------------------------------------------------------------------------
-- XP in one 8-minute day: gathering in the day (with the best ore you can
-- mine), the night's kills + win XP, building / crafting a little
local CYCLE = Config.Day.DaySeconds + Config.Day.DuskSeconds + Config.Day.NightSeconds + Config.Day.DawnSeconds
local function xpPerCycle(level: number, nights: number): number
	-- the day: split between wood/stone (building) and the best ore
	local gatherMinutes = Config.Day.DaySeconds / 60
	local xp = 0
	local ore = nil
	for _, drop in { "Diamond", "Gold", "Iron" } do
		if rate(drop, level) > 0 then
			ore = drop
			break
		end
	end
	local nodeXP = { Wood = 1, Stone = 1, Iron = 3, Gold = 6, Diamond = 12 }
	if ore then
		xp += rate(ore, level) * nodeXP[ore] * gatherMinutes * 0.4
		xp += rate("Wood", level) * gatherMinutes * 0.3
		xp += rate("Stone", level) * gatherMinutes * 0.3
	else
		xp += rate("Wood", level) * gatherMinutes * 0.5
		xp += rate("Stone", level) * gatherMinutes * 0.5
	end
	-- the night
	local kinds = compose(level, nights, false, false)
	for _, kind in kinds do
		xp += Config.Enemies[kind].XP
	end
	xp += Config.Raids.WinXP + Config.Raids.WinXPPerLevel * level
	-- building, crafting, a chest / supply now and then
	xp += 40 + level * 6
	return xp
end

local timeline = {} -- [level] = { Minutes, Nights }
do
	local minutes, nights = 0, 0
	for level = 1, Config.Levels.Max do
		timeline[level] = { Minutes = minutes, Nights = nights }
		if level == Config.Levels.Max then
			break
		end
		local need = Util.XPForLevel(Config, level)
		local got = 0
		while got < need do
			local per = xpPerCycle(level, nights)
			local share = math.min(1, (need - got) / per)
			got += per * share
			minutes += CYCLE / 60 * share
			nights += share
		end
	end
end

---------------------------------------------------------------------------
-- 5. what things cost in minutes of gathering
---------------------------------------------------------------------------
local REFINED = {
	Planks = { Wood = 2 },
	Bricks = { Stone = 2 },
	IronBar = { Iron = 2 },
	GoldBar = { Gold = 2 },
	Gear = { Iron = 4 },
	Circuit = { Gold = 2, Iron = 4 },
}
local function rawCost(cost): { [string]: number }
	local out = {}
	local function add(id, n)
		if REFINED[id] then
			for raw, m in REFINED[id] do
				add(raw, m * n)
			end
		else
			out[id] = (out[id] or 0) + n
		end
	end
	for id, n in cost do
		add(id, n)
	end
	return out
end
-- minutes of gathering (Leather / Water / food: a small fixed time)
local function minutesFor(cost, level: number): number
	local total = 0
	for id, n in rawCost(cost) do
		local per = if NODE_FOR[id] then rate(id, level) else 0
		if per > 0 then
			total += n / per
		elseif id == "Leather" then
			total += n * 0.5 -- a boar / wolf every half minute
		elseif id == "Obsidian" then
			total += n * 1.2 -- a golem (1-3 each) every few minutes, or the trader
		elseif id == "CookedMeat" or id == "RawMeat" then
			total += n * 0.3 -- hunting + the campfire
		elseif id == "Water" or id == "Berries" then
			total += n * 0.1
		else
			total += 999 -- can't be gathered yet at this level
		end
	end
	return total
end
local function buildCost(build): { [string]: number }
	local cost = {}
	for id, n in build.Build do
		for item, m in Config.Structures[id].Cost do
			cost[item] = (cost[item] or 0) + m * n
		end
	end
	return cost
end

---------------------------------------------------------------------------
-- the report
---------------------------------------------------------------------------
local function f(n: number, digits: number?): string
	return string.format("%." .. (digits or 0) .. "f", n)
end

print("# 🏕️ Night Raid Survival - balance report\n")
print("## 1. Gathering (units per minute, best tool you can have)\n")
print("| Lv | 🌲 Wood | ⛰️ Stone | ⛓️ Iron | 🟨 Gold | 💎 Diamond |")
print("|---|---|---|---|---|---|")
for _, level in { 1, 4, 8, 13, 20 } do
	print(
		string.format(
			"| %d | %s | %s | %s | %s | %s |",
			level,
			f(rate("Wood", level)),
			f(rate("Stone", level)),
			f(rate("Iron", level)),
			f(rate("Gold", level)),
			f(rate("Diamond", level), 1)
		)
	)
end
print(
	string.format(
		"\nServer cap (6 players mining the same ore): iron %s/min, gold %s/min, diamond %s/min each.",
		f(serverShare("Iron")),
		f(serverShare("Gold")),
		f(serverShare("Diamond"), 1)
	)
)

print("\n## 2. Levels and nights\n")
print(
	"| Lv | XP for next | play time to reach | nights | budget | raiders | raid HP | defense DPS | night | wall left | heart | boss night | blood moon |"
)
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
local verdicts = {}
for level = 1, Config.Levels.Max do
	local at = timeline[level]
	local nights = math.floor(at.Nights)
	local verdict, info = nightAvg(level, nights)
	local bossVerdict = if nights >= Config.Raids.BossEvery - 1 then nightAvg(level, nights, { Boss = true }, 6) else "-"
	local bloodVerdict = if nights >= Config.Raids.BloodMoon.FromNight then nightAvg(level, nights, { Blood = true }, 6) else "-"
	verdicts[level] = { Normal = verdict, Boss = bossVerdict, Blood = bloodVerdict, Info = info }
	print(
		string.format(
			"| %d | %s | %s min | %d | %d | %s | %s | %s | %s | %s%% | %s%% | %s | %s |",
			level,
			Util.Format and Util.Format(Util.XPForLevel(Config, level)) or tostring(Util.XPForLevel(Config, level)),
			f(at.Minutes),
			nights,
			Util.RaidBudget(Config, level, nights),
			f(info.Raiders, 1),
			f(info.HP),
			f(info.Dps),
			verdict,
			f(info.Wall * 100),
			f(info.Heart * 100),
			bossVerdict,
			bloodVerdict
		)
	)
end

print("\n## 3. Falling behind: the base from 3 levels ago\n")
print("| Lv | night with an old base |")
print("|---|---|")
local behind = {}
for _, level in { 6, 9, 12, 15, 18, 22, 30, 40, 48 } do
	local nights = math.floor(timeline[level].Nights)
	local verdict, info = nightAvg(
		level,
		nights,
		{ Build = buildAt(level - 3), Villagers = villagersAt(level - 3), DefenseLevel = defenseLevelAt(level - 3) }
	)
	behind[level] = verdict
	print(string.format("| %d | %s (wall %s%%, heart %s%%) |", level, verdict, f(info.Wall * 100), f(info.Heart * 100)))
end

print("\n## 4. Building the reference base (minutes of gathering)\n")
print("| from Lv | base | cost | minutes to gather | minutes of play in that bracket |")
print("|---|---|---|---|---|")
local buildIssues = {}
for i, build in BUILDS do
	local nextFrom = if BUILDS[i + 1] then BUILDS[i + 1].From else Config.Levels.Max
	local cost = buildCost(build)
	local parts = {}
	for item, n in cost do
		table.insert(parts, n .. " " .. item)
	end
	table.sort(parts)
	-- the new part only: what the previous base didn't have
	local prev = BUILDS[i - 1]
	local delta = table.clone(cost)
	if prev then
		for item, n in buildCost(prev) do
			delta[item] = math.max(0, (delta[item] or 0) - n * 0.5) -- half comes back when you replace
		end
	end
	local need = minutesFor(delta, build.From)
	local have = timeline[nextFrom].Minutes - timeline[build.From].Minutes
	local names = {}
	for id, n in build.Build do
		table.insert(names, n .. "×" .. id)
	end
	table.sort(names)
	print(string.format("| %d | %s | %s | %s | %s |", build.From, table.concat(names, " "), table.concat(parts, ", "), f(need), f(have)))
	if need > have * Config.Day.DaySeconds / CYCLE * 0.8 + 6 then
		table.insert(buildIssues, build.From)
	end
end

print("\n## 5. Key items: minutes of gathering at the level they open\n")
print("| item | level | minutes |")
print("|---|---|---|")
local KEY = {
	"StoneAxe",
	"StonePickaxe",
	"WoodBow",
	"LeatherArmor",
	"IronPickaxe",
	"IronSword",
	"IronArmor",
	"GoldPickaxe",
	"GoldSword",
	"GoldArmor",
	"DiamondPickaxe",
	"DiamondSword",
	"DiamondArmor",
}
for _, id in KEY do
	local def = Config.Items[id]
	local level = def.Craft.Level or 1
	print(string.format("| %s | %d | %s |", def.Name, level, f(minutesFor(def.Craft.Cost, level), 1)))
end
for index, def in Config.Base.Levels do
	if index > 1 then
		local level = def.Level or 1
		print(string.format("| 🏠 %s | %d | %s |", def.Name, level, f(minutesFor(def.Cost, level), 1)))
	end
end

print("\n## 6. Factory: machine level vs cost\n")
print("| machine | Lv2 cost | Lv5 cost | Lv10 cost | Lv10 output/min |")
print("|---|---|---|---|---|")
local function costText(cost): string
	if not cost then
		return "max"
	end
	local parts = {}
	for item, n in cost do
		table.insert(parts, n .. " " .. item)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end
for _, id in { "GatherBot", "Sawmill", "Smelter", "MegaDrill" } do
	local def = Config.Structures[id]
	print(
		string.format(
			"| %s | %s | %s | %s | %s |",
			id,
			costText(Util.MachineUpgradeCost(Config, id, 1)),
			costText(Util.MachineUpgradeCost(Config, id, 4)),
			costText(Util.MachineUpgradeCost(Config, id, 9)),
			f(Util.MachineRate(Config, def, 10), 1)
		)
	)
end

print("\n## 7. Robux crates: minutes of play they save\n")
print("| product | R$ | at Lv5 | at Lv12 | at Lv20 |")
print("|---|---|---|---|---|")
for _, key in Config.ProductOrder do
	local def = Config.Products[key]
	if def.Give then
		local cells = {}
		for _, level in { 5, 12, 20 } do
			local mult = if def.Flat then 1 else 1 + level * Config.CrateLevelBonus
			local give = {}
			for item, n in def.Give do
				give[item] = math.floor(n * mult)
			end
			local m = minutesFor(give, math.max(level, 13))
			table.insert(cells, f(m) .. " min")
		end
		print(string.format("| %s | %d | %s |", def.Name, def.Price, table.concat(cells, " | ")))
	end
end

---------------------------------------------------------------------------
-- the checks (what "balanced" means here)
---------------------------------------------------------------------------
for level = 1, 4 do
	if ORDER[verdicts[level].Normal] > 2 then
		problem(string.format("Lv%d: the early nights should be easy, got %s", level, verdicts[level].Normal))
	end
end
for level = 5, Config.Levels.Max do
	if ORDER[verdicts[level].Normal] > 3 then
		problem(string.format("Lv%d: a normal night is lost with the reference base", level))
	end
end
local easy = 0
for level = 8, Config.Levels.Max do
	if verdicts[level].Normal == "🟢" and verdicts[level].Boss == "🟢" then
		easy += 1
	end
end
if easy > (Config.Levels.Max - 7) * 0.35 then
	problem(string.format("%d late levels are 🟢 even on boss nights: raids are too weak late", easy))
end
local punished = 0
for _, verdict in behind do
	if ORDER[verdict] >= 3 then
		punished += 1
	end
end
if punished < 3 then
	problem("falling 3 levels behind on defenses barely matters: raids are too weak")
end
-- (what similar games ask: see docs/PROGRESSION.md - about 40-80 hours to
-- the top, with the core game seen in the first 10-15 hours)
local toMax = timeline[Config.Levels.Max].Minutes / 60
if toMax < 40 or toMax > 80 then
	problem(string.format("max level takes %.0f hours (aim: 40-80)", toMax))
end
local toMid = timeline[math.min(25, Config.Levels.Max)].Minutes / 60
if toMid < 8 or toMid > 16 then
	problem(string.format("level 25 takes %.0f hours (aim: 8-16)", toMid))
end
if timeline[5].Minutes > 60 then
	problem(string.format("level 5 takes %d minutes: too slow a start", timeline[5].Minutes))
end
for _, from in buildIssues do
	problem(string.format("the Lv%d base takes longer to gather than the time in that bracket", from))
end

print("\n## Checks\n")
if #problems == 0 then
	print("✅ balanced by these rules")
else
	for _, text in problems do
		print("⚠️ " .. text)
	end
end
if CHECK and #problems > 0 then
	process.exit(1)
end
