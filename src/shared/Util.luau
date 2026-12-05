local Util = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- 1234567 -> "1.23M"
function Util.Format(n: number?): string
	local value = tonumber(n) or 0
	local negative = value < 0
	value = math.abs(value)
	local text
	if value < 1000 then
		if value == math.floor(value) then
			text = tostring(math.floor(value))
		else
			text = string.format("%.1f", value)
		end
	else
		local index = 1
		while value >= 1000 and index < #SUFFIXES do
			value /= 1000
			index += 1
		end
		local pattern = if value >= 100 then "%.0f%s" elseif value >= 10 then "%.1f%s" else "%.2f%s"
		text = string.format(pattern, value, SUFFIXES[index])
	end
	return if negative then "-" .. text else text
end

-- 1234567 -> "1,234,567"
function Util.Comma(n: number?): string
	local s = tostring(math.floor(tonumber(n) or 0))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

-- 3725 -> "1h 02m", 125 -> "2:05"
function Util.FormatTime(seconds: number?): string
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	local days = math.floor(s / 86400)
	local hours = math.floor((s % 86400) / 3600)
	local minutes = math.floor((s % 3600) / 60)
	local secs = s % 60
	if days > 0 then
		return string.format("%dd %02dh", days, hours)
	elseif hours > 0 then
		return string.format("%dh %02dm", hours, minutes)
	end
	return string.format("%d:%02d", minutes, secs)
end

function Util.DeepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = Util.DeepCopy(v)
	end
	return copy
end

-- Fills keys missing from target with copies of template values (in place).
function Util.Reconcile(target, template)
	for key, value in template do
		if target[key] == nil then
			target[key] = Util.DeepCopy(value)
		elseif type(value) == "table" and type(target[key]) == "table" and next(value) ~= nil then
			-- only recurse into dictionaries that define structure
			if #value == 0 then
				Util.Reconcile(target[key], value)
			end
		end
	end
	return target
end

-- entries = { {key, weight}, ... }; weightFn(key, weight) can modify weights (luck)
function Util.WeightedPick(entries, weightFn, rng)
	local total = 0
	local weights = table.create(#entries)
	for i, entry in entries do
		local w = entry[2]
		if weightFn then
			w = weightFn(entry[1], w)
		end
		weights[i] = w
		total += w
	end
	local roll = (if rng then rng:NextNumber() else math.random()) * total
	for i, entry in entries do
		roll -= weights[i]
		if roll <= 0 then
			return entry[1]
		end
	end
	return entries[#entries][1]
end

function Util.DayNumber(t: number?): number
	return math.floor((t or os.time()) / 86400)
end

-- true for the experience owner (user-owned) or the group owner (rank 255)
function Util.IsOwner(player: Player): boolean
	if game.CreatorId == 0 then
		return false
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	elseif game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
		return ok and rank == 255
	end
	return false
end

-- test features (DEV panel) are allowed in Studio, or for the owner in
-- live servers while Config.OwnerTestMode is on
function Util.CanTest(config, player: Player): boolean
	if game:GetService("RunService"):IsStudio() then
		return true
	end
	return config.OwnerTestMode == true and Util.IsOwner(player)
end

---------------------------------------------------------------------------
-- 🏕️ survival helpers (shared by server and client)
---------------------------------------------------------------------------
-- a point at an angle (degrees, 0 = +Z) and distance from the middle
function Util.Polar(angle: number, distance: number, y: number?): Vector3
	local a = math.rad(angle)
	return Vector3.new(math.sin(a) * distance, y or 0, math.cos(a) * distance)
end

function Util.FlatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- 0 = village, 1 woods, 2 hills, 3 canyon, 4 peaks (by distance from the middle)
function Util.ZoneAt(config, position: Vector3): number
	local d = Vector3.new(position.X, 0, position.Z).Magnitude
	local zones = config.World.Zones
	if d <= zones[0].Outer then
		return 0
	end
	for index = 1, #zones do
		if d <= zones[index].Outer then
			return index
		end
	end
	return #zones
end

-- XP needed to go from `level` to `level + 1`
function Util.XPForLevel(config, level: number): number
	return math.max(1, math.floor(config.Levels.XPBase * level ^ config.Levels.XPExponent))
end

-- any item / structure definition by id
function Util.Def(config, id: string)
	return config.Items[id] or config.Structures[id]
end

function Util.Count(data, id: string): number
	return (data and data.Items and data.Items[id]) or 0
end

-- does `data` have everything in `cost`?
function Util.CanPay(data, cost): boolean
	for id, n in cost or {} do
		if Util.Count(data, id) < n then
			return false
		end
	end
	return true
end

-- { { Id, Need, Have }, ... } in a stable order
function Util.CostList(config, data, cost)
	local list = {}
	for id, n in cost or {} do
		table.insert(list, { Id = id, Need = n, Have = Util.Count(data, id) })
	end
	local order = {}
	for i, id in config.ItemOrder do
		order[id] = i
	end
	table.sort(list, function(a, b)
		return (order[a.Id] or 99) < (order[b.Id] or 99)
	end)
	return list
end

function Util.Owns(data, id: string): boolean
	return data ~= nil and data.Owned ~= nil and data.Owned[id] == true
end

-- the best tool of a kind you own ("Axe" / "Pickaxe" / "Bucket"): id, def
function Util.BestTool(config, data, toolKind: string)
	local bestId, best = nil, nil
	for id, def in config.Items do
		if def.Kind == "Tool" and def.ToolKind == toolKind and Util.Owns(data, id) then
			if not best or def.Tier > best.Tier then
				bestId, best = id, def
			end
		end
	end
	return bestId, best
end

-- your weapon for a slot ("Melee" / "Ranged"): the chosen one if owned, else the best
function Util.Weapon(config, data, slot: string)
	local chosen = data and data.Equip and data.Equip[slot]
	if chosen and Util.Owns(data, chosen) and config.Items[chosen] then
		return chosen, config.Items[chosen]
	end
	local bestId, best = nil, nil
	for id, def in config.Items do
		if def.Kind == "Weapon" and def.Slot == slot and Util.Owns(data, id) then
			if not best or def.Damage > best.Damage then
				bestId, best = id, def
			end
		end
	end
	return bestId, best
end

-- the armor you wear (chosen, else the best you own)
function Util.Armor(config, data)
	local chosen = data and data.Equip and data.Equip.Armor
	if chosen == "None" then
		return nil, nil
	end
	if chosen and Util.Owns(data, chosen) and config.Items[chosen] then
		return chosen, config.Items[chosen]
	end
	local bestId, best = nil, nil
	for id, def in config.Items do
		if def.Kind == "Armor" and Util.Owns(data, id) then
			if not best or def.Health > best.Health then
				bestId, best = id, def
			end
		end
	end
	return bestId, best
end

function Util.MaxHealth(config, data): number
	local hp = config.Player.Health + (data and data.Upgrades and data.Upgrades.Health or 0) * config.Upgrades.Health.PerLevel
	hp += ((data and data.Level or 1) - 1) * (config.Levels.HealthPerLevel or 0)
	local armorId, armor = Util.Armor(config, data)
	if armor then
		hp += armor.Health * (1 + config.Enhance.ArmorHealth * Util.EnhanceLevel(data, armorId))
	end
	return math.floor(hp)
end

---------------------------------------------------------------------------
-- ⚒️ gear enhancement (+1 .. +10) and the level perks
---------------------------------------------------------------------------
function Util.EnhanceLevel(data, id: string?): number
	return if id and data and data.Enhance then math.max(0, tonumber(data.Enhance[id]) or 0) else 0
end

-- the highest step your level allows
function Util.EnhanceCap(config, data): number
	local e = config.Enhance
	return math.clamp(e.CapBase + math.floor((data and data.Level or 1) / e.CapEvery), 1, e.Max)
end

-- what going from `level` to `level + 1` costs (nil = maxed)
function Util.EnhanceCost(config, id: string, level: number)
	local e = config.Enhance
	local def = config.Items[id]
	if not def or level >= e.Max then
		return nil
	end
	local base = if def.Craft then def.Craft.Cost else e.Base
	local grow = e.Growth ^ level
	local cost = {}
	for item, n in base do
		cost[item] = math.max(1, math.ceil(n * e.Share * grow))
	end
	for _, extra in e.Extra do
		if level + 1 >= extra.Level then
			cost[extra.Item] = (cost[extra.Item] or 0) + math.ceil(extra.Base * e.Growth ^ (level + 1 - extra.Level))
		end
	end
	return cost
end

-- every level: +1% damage
function Util.LevelDamageMult(config, data): number
	return 1 + (config.Levels.DamagePerLevel or 0) * ((data and data.Level or 1) - 1)
end

-- a weapon's damage for you (its +steps and your level)
function Util.WeaponDamage(config, data, id: string?, def): number
	return def.Damage * (1 + config.Enhance.Weapon * Util.EnhanceLevel(data, id)) * Util.LevelDamageMult(config, data)
end

-- the share of damage your armor takes away
function Util.ArmorReduce(config, data): number
	local id, armor = Util.Armor(config, data)
	if not armor then
		return 0
	end
	return math.min(0.6, armor.Reduce + config.Enhance.ArmorReduce * Util.EnhanceLevel(data, id))
end

-- a tool's gathering power for you
function Util.ToolPower(config, data, id: string?, def): number
	return def.Power * (1 + config.Enhance.Tool * Util.EnhanceLevel(data, id))
end

---------------------------------------------------------------------------
-- ✨ comfort: how cozy your home is (decorations that are standing)
---------------------------------------------------------------------------
function Util.Comfort(config, data): number
	local total = 0
	for _, entry in data and data.Base and data.Base.Structures or {} do
		local def = config.Structures[entry.Id]
		if def and def.Comfort and (entry.HP or 1) > 0 then
			total += def.Comfort
		end
	end
	return math.min(total, config.Comfort.Max)
end

---------------------------------------------------------------------------
-- 🏆 achievements
---------------------------------------------------------------------------
function Util.AchievementValue(data, stat: string, config): number
	if not data then
		return 0
	end
	if stat == "BestNight" then
		return tonumber(data.BestNight) or 0
	elseif stat == "Level" then
		return tonumber(data.Level) or 1
	elseif stat == "FactoryLevel" then
		-- (machine levels only: defense levels share data.Factory)
		local total = 0
		for id, level in data.Factory or {} do
			local def = config and config.Structures[id]
			if not config or Util.IsMachine(def) then
				total += math.max(0, (tonumber(level) or 1) - 1)
			end
		end
		return total
	elseif stat == "Comfort" then
		return if config then Util.Comfort(config, data) else 0
	elseif stat == "BestEnhance" then
		local best = 0
		for _, level in data.Enhance or {} do
			best = math.max(best, tonumber(level) or 0)
		end
		return best
	end
	return tonumber(data.Stats and data.Stats[stat]) or 0
end

-- what claiming tier `tier` (1..) pays: items, xp
function Util.AchievementReward(config, tier: number)
	local r = config.AchievementReward
	local items = { Gold = r.Gold * tier }
	if tier > 1 then
		items.Diamond = r.Diamond * (tier - 1)
	end
	if tier >= r.ObsidianFrom then
		items.Obsidian = r.Obsidian * (tier - r.ObsidianFrom + 1)
	end
	return items, r.XP * tier
end

-- how many tiers you've claimed in all (= your trophies)
function Util.Trophies(data): number
	local n = 0
	for _, claimed in data and data.Achieved or {} do
		n += tonumber(claimed) or 0
	end
	return n
end

---------------------------------------------------------------------------
-- 🛡️ defense levels (walls, gates, traps, towers): like machine levels
---------------------------------------------------------------------------
function Util.IsDefense(def): boolean
	return def ~= nil and def.Category == "Defense"
end

function Util.IsUpgradable(def): boolean
	return Util.IsMachine(def) or Util.IsDefense(def)
end

function Util.DefenseMult(config, level: number): number
	return 1 + config.Factory.DefensePerLevel * (math.max(1, level) - 1)
end

-- how far you can level a machine / defense type at your level
function Util.UpgradeCap(config, data): number
	local f = config.Factory
	return math.clamp(f.CapBase + math.floor((data and data.Level or 1) * f.CapPerLevel), 1, f.MaxLevel)
end

function Util.WalkSpeed(config, data): number
	local speed = config.Player.WalkSpeed + (data and data.Upgrades and data.Upgrades.Speed or 0) * config.Upgrades.Speed.PerLevel
	if Util.HasPass(data, "SwiftBoots") then
		speed += 4
	end
	return speed
end

-- 💰 a game pass the player owns (cached in data.Passes by MonetizationService)
function Util.HasPass(data, key: string): boolean
	return data ~= nil and data.Passes ~= nil and data.Passes[key] == true
end

-- 🏭 machine levels (per machine type, 1 = just built)
function Util.IsMachine(def): boolean
	return def ~= nil and (def.Produce ~= nil or def.Convert ~= nil)
end

function Util.MachineLevel(data, id: string): number
	return math.max(1, data and data.Factory and data.Factory[id] or 1)
end

function Util.MachineMult(config, level: number): number
	return 1 + config.Factory.OutputPerLevel * (math.max(1, level) - 1)
end

-- what going from `level` to `level + 1` costs (nil = maxed)
function Util.MachineUpgradeCost(config, id: string, level: number)
	local factory = config.Factory
	local def = config.Structures[id]
	if not Util.IsUpgradable(def) or level >= factory.MaxLevel then
		return nil
	end
	local grow = factory.Growth ^ (level - 1)
	local cost = {}
	for item, n in def.Cost do
		cost[item] = math.max(1, math.ceil(n * factory.BaseShare * grow))
	end
	for _, extra in factory.Extra do
		if level + 1 >= extra.Level then
			cost[extra.Item] = (cost[extra.Item] or 0) + math.ceil(extra.Base * factory.Growth ^ (level + 1 - extra.Level))
		end
	end
	return cost
end

-- goods per minute of one machine at a level (fast = the Fast Factory pass)
function Util.MachineRate(config, def, level: number, fast: boolean?): number
	local perMinute = 60 / (def.Every or 60)
	return perMinute * Util.MachineMult(config, level) * (if fast then 2 else 1)
end

-- the next upgrade step for "Health" / "Speed" (nil = maxed)
function Util.NextUpgrade(config, data, key: string)
	local current = data and data.Upgrades and data.Upgrades[key] or 0
	return config.Upgrades[key].Levels[current + 1], current
end

-- one hit on a node: how much it gives with this tool
function Util.NodeYield(config, node, tool, power: number?): number
	local per = config.NodeYield[node.Drop] or 1
	power = power or (if tool then tool.Power else 1)
	return math.max(1, math.floor(power * per + 0.5))
end

-- the house you live in (level 1..5)
function Util.BaseLevel(config, data): number
	local level = data and data.Base and tonumber(data.Base.Level) or 1
	return math.clamp(math.floor(level), 1, #config.Base.Levels)
end

function Util.BaseDef(config, level: number)
	return config.Base.Levels[math.clamp(level, 1, #config.Base.Levels)]
end

-- 8 home plots in a ring around the plaza; local -Z (the gate) faces the wild
function Util.PlotLayout(config): { { Center: Vector3, Facing: Vector3, Angle: number } }
	local list = {}
	local count = config.Base.Plots
	for i = 0, count - 1 do
		local angle = (i + 0.5) * 360 / count
		local center = Util.Polar(angle, config.Base.Ring)
		local facing = Vector3.new(center.X, 0, center.Z).Unit -- outward
		table.insert(list, { Center = center, Facing = facing, Angle = angle })
	end
	return list
end

-- a structure's footprint after turning it r quarter-turns
function Util.Footprint(def, r: number?): Vector2
	local size = def.Size or Vector2.new(4, 4)
	if (r or 0) % 2 == 1 then
		return Vector2.new(size.Y, size.X)
	end
	return size
end

-- how many raid points tonight (player level + nights survived)
-- how tough raiders are at your level (the growth slows after LateFrom)
function Util.RaidHPMult(config, level: number): number
	local raids = config.Raids
	local early = math.min(level, raids.LateFrom or level) - 1
	local late = math.max(0, level - (raids.LateFrom or level))
	return 1 + raids.HPPerLevel * early + (raids.HPPerLevelLate or raids.HPPerLevel) * late
end

function Util.RaidDamageMult(config, level: number): number
	local raids = config.Raids
	local early = math.min(level, raids.LateFrom or level) - 1
	local late = math.max(0, level - (raids.LateFrom or level))
	return 1 + (raids.DamagePerLevel or 0) * early + (raids.DamagePerLevelLate or raids.DamagePerLevel or 0) * late
end

-- do raiders come for you tonight? (not while you're still learning)
function Util.RaidEligible(config, data): boolean
	if not data or not data.Tutorial then
		return false
	end
	return data.Tutorial.Done == true or data.Tutorial.Step >= config.Raids.EligibleStep or (data.Level or 1) >= 3
end

function Util.RaidBudget(config, level: number, nights: number): number
	local raids = config.Raids
	if nights <= 0 then
		return raids.FirstBudget
	end
	return math.min(raids.MaxBudget, math.floor(raids.Budget + raids.PerLevel * level + raids.PerNight * nights))
end

-- is this recipe open to you? (level only - the station is checked where you craft)
function Util.LevelOk(data, level: number?): boolean
	return (data and data.Level or 1) >= (level or 1)
end

-- "🌲 12  ⛰️ 8"
function Util.CostText(config, cost): string
	local parts = {}
	for _, entry in Util.CostList(config, nil, cost) do
		local def = config.Items[entry.Id]
		table.insert(parts, (if def then def.Icon else entry.Id) .. " " .. Util.Format(entry.Need))
	end
	return table.concat(parts, "  ")
end

return Util
