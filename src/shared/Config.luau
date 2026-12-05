--[[
	🏕️ NIGHT RAID SURVIVAL - every number of the game lives here (docs/NIGHT_RAID.md).

	Day: gather wood / stone / iron / gold / diamond, berries, meat, water,
	explore. Back home: cook, craft tools / weapons / armor, build walls,
	towers, traps, stations and machines. Night: raiders attack your base.
]]
local Config = {}

Config.DataStoreName = "NightRaid_PlayerData_v1"
Config.OwnerTestMode = true -- ⚠ the game owner gets DEV buttons on live servers (turn off before launch)
Config.GroupId = 0

---------------------------------------------------------------------------
-- day / night
---------------------------------------------------------------------------
Config.Day = {
	DaySeconds = 300,
	DuskSeconds = 20, -- "raiders are coming!" - run home
	NightSeconds = 150,
	DawnSeconds = 10,
	FirstDaySeconds = 360, -- a fresh server: a longer first day
}

---------------------------------------------------------------------------
-- the player
---------------------------------------------------------------------------
Config.Player = {
	Health = 100,
	WalkSpeed = 18,
	Hunger = 100,
	Thirst = 100,
	HungerPerSecond = 100 / 720, -- full -> empty in 12 minutes
	ThirstPerSecond = 100 / 540, -- 9 minutes
	StarveDamage = 3, -- every StarveEvery seconds while hungry or thirsty is 0
	StarveEvery = 4,
	RegenDelay = 8, -- seconds without damage before health comes back
	Regen = 1, -- hp / s in the wild
	HomeRegen = 4, -- hp / s inside your base
	RespawnSeconds = 4,
	DeathDrop = 0.25, -- share of carried materials dropped when you die outside your base
	DropSeconds = 180, -- your loot bag stays this long
	ReachNode = 11, -- studs to a resource node
	ReachWater = 12,
	DrinkThirst = 25, -- drinking straight from a pond
	BucketFill = 5, -- water units per bucket fill
	AutoEatBelow = 25, -- auto-eat (a setting, on by default): eat / drink when under this
	LavaDamage = 15, -- per second standing in a lava pool (🌋 Ember Wastes)
}

Config.Levels = {
	Max = 50,
	-- every level makes you a little stronger, forever
	HealthPerLevel = 2, -- +2 max health
	DamagePerLevel = 0.01, -- +1% weapon damage
	XPBase = 60,
	XPExponent = 1.7,
	Rewards = { Wood = 10, Stone = 10 }, -- every level-up (x level)
}

-- ⬆️ upgrades at the shrine (or from the menu): costs per level
Config.Upgrades = {
	Health = {
		Name = "Max Health",
		Icon = "❤️",
		PerLevel = 15,
		Levels = {
			{ Level = 1, Cost = { Wood = 30, Stone = 30 } },
			{ Level = 2, Cost = { Stone = 60 } },
			{ Level = 4, Cost = { Stone = 50, Iron = 10 } },
			{ Level = 5, Cost = { Iron = 25 } },
			{ Level = 7, Cost = { Iron = 30, Gold = 5 } },
			{ Level = 9, Cost = { Gold = 15 } },
			{ Level = 11, Cost = { Gold = 25, Iron = 30 } },
			{ Level = 13, Cost = { Gold = 30, Diamond = 3 } },
			{ Level = 15, Cost = { Diamond = 8 } },
			{ Level = 17, Cost = { Diamond = 15, Gold = 30 } },
		},
	},
	Speed = {
		Name = "Move Speed",
		Icon = "👟",
		PerLevel = 1.5,
		Levels = {
			{ Level = 1, Cost = { Wood = 25, Leather = 2 } },
			{ Level = 3, Cost = { Stone = 40, Leather = 4 } },
			{ Level = 5, Cost = { Iron = 15, Leather = 5 } },
			{ Level = 7, Cost = { Iron = 25, Leather = 6 } },
			{ Level = 9, Cost = { Gold = 12, Leather = 8 } },
			{ Level = 12, Cost = { Gold = 20, Leather = 10 } },
			{ Level = 15, Cost = { Diamond = 5, Leather = 12 } },
			{ Level = 18, Cost = { Diamond = 10, Leather = 15 } },
		},
	},
}

---------------------------------------------------------------------------
-- the world: rings around the village (the farther, the harder)
---------------------------------------------------------------------------
Config.World = {
	Radius = 1140, -- the edge of the map
	SpawnPosition = Vector3.new(0, 4, 18),
	Plaza = 52, -- the village square (safe)
	Zones = {
		[0] = { Id = "Village", Name = "Village", Icon = "🏘️", Outer = 190, Color = Color3.fromRGB(120, 200, 110) },
		{ Id = "Woods", Name = "Green Woods", Icon = "🌳", Outer = 380, Color = Color3.fromRGB(90, 170, 80) },
		{ Id = "Hills", Name = "Rocky Hills", Icon = "⛰️", Outer = 570, Color = Color3.fromRGB(150, 140, 120) },
		{ Id = "Canyon", Name = "Bandit Canyon", Icon = "🏜️", Outer = 760, Color = Color3.fromRGB(220, 150, 90) },
		{ Id = "Peaks", Name = "Crystal Peaks", Icon = "🏔️", Outer = 950, Color = Color3.fromRGB(170, 220, 255) },
		{ Id = "Ember", Name = "Ember Wastes", Icon = "🌋", Outer = 1140, Color = Color3.fromRGB(255, 120, 70) },
	},
}

-- 🏠 home plots: 8 in a ring around the plaza, the gate faces the wild
Config.Base = {
	Plots = 8,
	Ring = 130,
	PlotSize = 80,
	Grid = 2, -- placement grid (studs)
	HearthOffset = Vector3.new(0, 0, 12), -- plot space (+Z = toward the plaza)
	-- house levels: land you can build on + the heart's health
	Levels = {
		{ Name = "Shabby Hut", Area = 40, HearthHP = 600, Cost = {} },
		{ Name = "Log Cabin", Area = 50, HearthHP = 1000, Level = 3, Cost = { Wood = 80, Stone = 40 } },
		{ Name = "Stone House", Area = 60, HearthHP = 1600, Level = 6, Cost = { Stone = 150, Iron = 30 } },
		{ Name = "Fort", Area = 70, HearthHP = 2500, Level = 10, Cost = { Iron = 120, Gold = 30, Stone = 100 } },
		{ Name = "Castle", Area = 76, HearthHP = 4000, Level = 15, Cost = { Gold = 100, Diamond = 20, Iron = 100 } },
	},
	MaxStructures = 120,
	RemoveRefund = 0.5,
	RepairCost = 0.5, -- share of the build cost for a fully broken structure
	HearthRepair = { Wood = 1, Stone = 1 }, -- per 25 missing heart hp (x house level)
}

---------------------------------------------------------------------------
-- items: materials, food, tools, weapons, armor
--   Source = how to get it (shown in the crafting book) + Find = what the
--   "📍 show me" arrow looks for
---------------------------------------------------------------------------
Config.ItemOrder = {
	"Wood",
	"Stone",
	"Iron",
	"Gold",
	"Diamond",
	"Obsidian",
	"Leather",
	"Planks",
	"Bricks",
	"IronBar",
	"GoldBar",
	"Gear",
	"Circuit",
	"Berries",
	"RawMeat",
	"CookedMeat",
	"BerryJuice",
	"Stew",
	"Feast",
	"Water",
}

Config.Items = {
	-- materials
	Wood = {
		Name = "Wood",
		Icon = "🌲",
		Kind = "Material",
		Color = Color3.fromRGB(170, 120, 70),
		Source = "Chop trees with an axe (everywhere outside the village).",
		Find = "Tree",
	},
	Stone = {
		Name = "Stone",
		Icon = "⛰️",
		Kind = "Material",
		Color = Color3.fromRGB(150, 150, 155),
		Source = "Mine grey rocks with a pickaxe.",
		Find = "Rock",
	},
	Iron = {
		Name = "Iron",
		Icon = "⛓️",
		Kind = "Material",
		Color = Color3.fromRGB(200, 150, 120),
		Source = "Mine iron ore in the Rocky Hills (needs a Stone Pickaxe).",
		Find = "Iron",
	},
	Gold = {
		Name = "Gold",
		Icon = "🟨",
		Kind = "Material",
		Color = Color3.fromRGB(255, 205, 60),
		Source = "Mine gold ore in Bandit Canyon (needs an Iron Pickaxe).",
		Find = "Gold",
	},
	Diamond = {
		Name = "Diamond",
		Icon = "💎",
		Kind = "Material",
		Color = Color3.fromRGB(110, 230, 255),
		Source = "Mine diamond ore on the Crystal Peaks (needs a Gold Pickaxe).",
		Find = "Diamond",
	},
	Obsidian = {
		Name = "Obsidian",
		Icon = "🌑",
		Kind = "Material",
		Color = Color3.fromRGB(70, 40, 110),
		Source = "Mine obsidian veins in the Ember Wastes (needs a Diamond Pickaxe), beat the golems, or trade diamonds at the trader.",
		Find = "Obsidian",
	},
	Leather = {
		Name = "Leather",
		Icon = "🟫",
		Kind = "Material",
		Color = Color3.fromRGB(150, 95, 60),
		Source = "Hunt deer, boars and wolves (Woods and Hills).",
		Find = "Animal",
	},
	-- 🏭 refined materials (made by factory machines at home)
	Planks = {
		Name = "Planks",
		Icon = "🟧",
		Kind = "Material",
		Color = Color3.fromRGB(205, 160, 105),
		Source = "A 🪓 Sawmill at home turns wood into planks (🏭 Factory).",
	},
	Bricks = {
		Name = "Bricks",
		Icon = "🧱",
		Kind = "Material",
		Color = Color3.fromRGB(190, 95, 70),
		Source = "A 🏺 Kiln at home bakes stone into bricks (🏭 Factory).",
	},
	IronBar = {
		Name = "Iron Bar",
		Icon = "🔩",
		Kind = "Material",
		Color = Color3.fromRGB(185, 190, 200),
		Source = "A ♨️ Smelter at home melts iron into bars (🏭 Factory).",
	},
	GoldBar = {
		Name = "Gold Bar",
		Icon = "🥇",
		Kind = "Material",
		Color = Color3.fromRGB(255, 205, 70),
		Source = "A ✨ Gold Furnace at home melts gold into bars (🏭 Factory).",
	},
	Gear = {
		Name = "Gear",
		Icon = "🔧",
		Kind = "Material",
		Color = Color3.fromRGB(150, 155, 165),
		Source = "A 🗜️ Gear Press at home stamps iron bars into gears (🏭 Factory).",
	},
	Circuit = {
		Name = "Circuit",
		Icon = "🔌",
		Kind = "Material",
		Color = Color3.fromRGB(90, 220, 140),
		Source = "A 🖥️ Circuit Lab at home builds them from gold bars + gears (🏭 Factory).",
	},
	-- food & drink (Hunger / Thirst restored when eaten)
	Berries = {
		Name = "Berries",
		Icon = "🍓",
		Kind = "Food",
		Hunger = 8,
		Color = Color3.fromRGB(230, 60, 90),
		Source = "Pick red berry bushes in the Woods.",
		Find = "Bush",
	},
	RawMeat = {
		Name = "Raw Meat",
		Icon = "🥩",
		Kind = "Food",
		Hunger = 6,
		Color = Color3.fromRGB(220, 90, 90),
		Source = "Hunt rabbits, boars, deer and wolves (cook it at a Campfire!).",
		Find = "Animal",
	},
	CookedMeat = {
		Name = "Cooked Meat",
		Icon = "🍖",
		Kind = "Food",
		Hunger = 32,
		Color = Color3.fromRGB(190, 110, 60),
		Source = "Cook raw meat at your Campfire.",
	},
	BerryJuice = {
		Name = "Berry Juice",
		Icon = "🧃",
		Kind = "Food",
		Hunger = 6,
		Thirst = 30,
		Color = Color3.fromRGB(230, 80, 140),
		Source = "Make it at your Campfire.",
	},
	Stew = {
		Name = "Hearty Stew",
		Icon = "🍲",
		Kind = "Food",
		Hunger = 55,
		Thirst = 25,
		Buff = "Regen",
		Color = Color3.fromRGB(200, 140, 70),
		Source = "Cook it in your Kitchen.",
	},
	Feast = {
		Name = "Hero Feast",
		Icon = "🍗",
		Kind = "Food",
		Hunger = 80,
		Thirst = 20,
		Buff = "Might",
		Color = Color3.fromRGB(255, 180, 70),
		Source = "Cook it in your Kitchen (late game).",
	},
	Water = {
		Name = "Water",
		Icon = "💧",
		Kind = "Food",
		Thirst = 25,
		Color = Color3.fromRGB(90, 180, 255),
		Source = "Fill a Bucket at a pond, or build a Water Barrel / Pump.",
		Find = "Water",
	},

	-- tools (best one of each kind is used automatically)
	WoodAxe = {
		Name = "Wooden Axe",
		Icon = "🪓",
		Kind = "Tool",
		ToolKind = "Axe",
		Tier = 1,
		Power = 1,
		Cooldown = 0.55,
		Color = Color3.fromRGB(150, 105, 60),
		Starter = true,
	},
	StoneAxe = {
		Name = "Stone Axe",
		Icon = "🪓",
		Kind = "Tool",
		ToolKind = "Axe",
		Tier = 2,
		Power = 2,
		Cooldown = 0.5,
		Color = Color3.fromRGB(140, 140, 145),
		Craft = { Cost = { Wood = 8, Stone = 12 }, Station = "Workbench", Level = 1 },
	},
	IronAxe = {
		Name = "Iron Axe",
		Icon = "🪓",
		Kind = "Tool",
		ToolKind = "Axe",
		Tier = 3,
		Power = 3,
		Cooldown = 0.45,
		Color = Color3.fromRGB(210, 200, 190),
		Craft = { Cost = { Wood = 10, Iron = 12 }, Station = "Forge", Level = 4 },
	},
	GoldAxe = {
		Name = "Gold Axe",
		Icon = "🪓",
		Kind = "Tool",
		ToolKind = "Axe",
		Tier = 4,
		Power = 4,
		Cooldown = 0.42,
		Color = Color3.fromRGB(255, 205, 60),
		Craft = { Cost = { Iron = 12, Gold = 16 }, Station = "Forge", Level = 8 },
	},
	DiamondAxe = {
		Name = "Diamond Axe",
		Icon = "🪓",
		Kind = "Tool",
		ToolKind = "Axe",
		Tier = 5,
		Power = 6,
		Cooldown = 0.38,
		Color = Color3.fromRGB(110, 230, 255),
		Craft = { Cost = { Gold = 12, Diamond = 12 }, Station = "Forge", Level = 13 },
	},
	ObsidianAxe = {
		Name = "Obsidian Axe",
		Icon = "🪓",
		Kind = "Tool",
		ToolKind = "Axe",
		Tier = 6,
		Power = 8,
		Cooldown = 0.34,
		Color = Color3.fromRGB(80, 50, 120),
		Craft = { Cost = { Diamond = 10, Obsidian = 8 }, Station = "Forge", Level = 28 },
	},
	WoodPickaxe = {
		Name = "Wooden Pickaxe",
		Icon = "⛏️",
		Kind = "Tool",
		ToolKind = "Pickaxe",
		Tier = 1,
		Power = 1,
		Cooldown = 0.55,
		Color = Color3.fromRGB(150, 105, 60),
		Starter = true,
	},
	StonePickaxe = {
		Name = "Stone Pickaxe",
		Icon = "⛏️",
		Kind = "Tool",
		ToolKind = "Pickaxe",
		Tier = 2,
		Power = 2,
		Cooldown = 0.5,
		Color = Color3.fromRGB(140, 140, 145),
		Craft = { Cost = { Wood = 8, Stone = 12 }, Station = "Workbench", Level = 1 },
	},
	IronPickaxe = {
		Name = "Iron Pickaxe",
		Icon = "⛏️",
		Kind = "Tool",
		ToolKind = "Pickaxe",
		Tier = 3,
		Power = 3,
		Cooldown = 0.45,
		Color = Color3.fromRGB(210, 200, 190),
		Craft = { Cost = { Wood = 10, Iron = 12 }, Station = "Forge", Level = 4 },
	},
	GoldPickaxe = {
		Name = "Gold Pickaxe",
		Icon = "⛏️",
		Kind = "Tool",
		ToolKind = "Pickaxe",
		Tier = 4,
		Power = 4,
		Cooldown = 0.42,
		Color = Color3.fromRGB(255, 205, 60),
		Craft = { Cost = { Iron = 12, Gold = 16 }, Station = "Forge", Level = 8 },
	},
	DiamondPickaxe = {
		Name = "Diamond Pickaxe",
		Icon = "⛏️",
		Kind = "Tool",
		ToolKind = "Pickaxe",
		Tier = 5,
		Power = 6,
		Cooldown = 0.38,
		Color = Color3.fromRGB(110, 230, 255),
		Craft = { Cost = { Gold = 12, Diamond = 12 }, Station = "Forge", Level = 13 },
	},
	ObsidianPickaxe = {
		Name = "Obsidian Pickaxe",
		Icon = "⛏️",
		Kind = "Tool",
		ToolKind = "Pickaxe",
		Tier = 6,
		Power = 8,
		Cooldown = 0.34,
		Color = Color3.fromRGB(80, 50, 120),
		Craft = { Cost = { Diamond = 10, Obsidian = 8 }, Station = "Forge", Level = 28 },
	},
	Bucket = {
		Name = "Bucket",
		Icon = "🧺",
		Kind = "Tool",
		ToolKind = "Bucket",
		Tier = 1,
		Power = 1,
		Cooldown = 0.6,
		Color = Color3.fromRGB(160, 120, 80),
		Craft = { Cost = { Wood = 10 }, Station = "Workbench", Level = 1 },
	},

	-- weapons (Melee: the best one swings; Ranged: shoots far targets)
	WoodClub = {
		Name = "Wooden Club",
		Icon = "🏏",
		Kind = "Weapon",
		Slot = "Melee",
		Damage = 9,
		Cooldown = 0.6,
		Range = 8,
		Color = Color3.fromRGB(150, 105, 60),
		Starter = true,
	},
	StoneSpear = {
		Name = "Stone Spear",
		Icon = "🔱",
		Kind = "Weapon",
		Slot = "Melee",
		Damage = 15,
		Cooldown = 0.6,
		Range = 10,
		Color = Color3.fromRGB(140, 140, 145),
		Craft = { Cost = { Wood = 10, Stone = 10 }, Station = "Workbench", Level = 1 },
	},
	IronSword = {
		Name = "Iron Sword",
		Icon = "🗡️",
		Kind = "Weapon",
		Slot = "Melee",
		Damage = 26,
		Cooldown = 0.55,
		Range = 9,
		Color = Color3.fromRGB(210, 200, 190),
		Craft = { Cost = { Wood = 6, Iron = 15 }, Station = "Forge", Level = 4 },
	},
	GoldSword = {
		Name = "Gold Sword",
		Icon = "⚔️",
		Kind = "Weapon",
		Slot = "Melee",
		Damage = 40,
		Cooldown = 0.5,
		Range = 9,
		Color = Color3.fromRGB(255, 205, 60),
		Craft = { Cost = { Iron = 10, Gold = 15 }, Station = "Forge", Level = 8 },
	},
	DiamondSword = {
		Name = "Diamond Sword",
		Icon = "⚔️",
		Kind = "Weapon",
		Slot = "Melee",
		Damage = 62,
		Cooldown = 0.45,
		Range = 10,
		Color = Color3.fromRGB(110, 230, 255),
		Craft = { Cost = { Gold = 15, Diamond = 15 }, Station = "Forge", Level = 13 },
	},
	ObsidianBlade = {
		Name = "Obsidian Blade",
		Icon = "⚔️",
		Kind = "Weapon",
		Slot = "Melee",
		Damage = 92,
		Cooldown = 0.42,
		Range = 10,
		Color = Color3.fromRGB(80, 50, 120),
		Craft = { Cost = { Diamond = 12, Obsidian = 12 }, Station = "Forge", Level = 30 },
	},
	WoodBow = {
		Name = "Wooden Bow",
		Icon = "🏹",
		Kind = "Weapon",
		Slot = "Ranged",
		Damage = 10,
		Cooldown = 1,
		Range = 45,
		Color = Color3.fromRGB(150, 105, 60),
		Craft = { Cost = { Wood = 18, Leather = 2 }, Station = "Workbench", Level = 2 },
	},
	IronCrossbow = {
		Name = "Iron Crossbow",
		Icon = "🏹",
		Kind = "Weapon",
		Slot = "Ranged",
		Damage = 24,
		Cooldown = 1.1,
		Range = 55,
		Color = Color3.fromRGB(210, 200, 190),
		Craft = { Cost = { Wood = 15, Iron = 15, Leather = 3 }, Station = "Forge", Level = 6 },
	},
	GoldBow = {
		Name = "Golden Bow",
		Icon = "🏹",
		Kind = "Weapon",
		Slot = "Ranged",
		Damage = 38,
		Cooldown = 0.95,
		Range = 60,
		Color = Color3.fromRGB(255, 205, 60),
		Craft = { Cost = { Gold = 15, Iron = 10, Leather = 4 }, Station = "Forge", Level = 10 },
	},
	StormBow = {
		Name = "Storm Bow",
		Icon = "🏹",
		Kind = "Weapon",
		Slot = "Ranged",
		Damage = 62,
		Cooldown = 0.9,
		Range = 66,
		Color = Color3.fromRGB(120, 90, 200),
		Craft = { Cost = { Gold = 20, Obsidian = 10, Leather = 6 }, Station = "Forge", Level = 30 },
	},

	-- armor (one set at a time: extra health + less damage taken)
	LeatherArmor = {
		Name = "Leather Armor",
		Icon = "🦺",
		Kind = "Armor",
		Health = 25,
		Reduce = 0.1,
		Color = Color3.fromRGB(150, 95, 60),
		Craft = { Cost = { Leather = 8 }, Station = "Workbench", Level = 2 },
	},
	IronArmor = {
		Name = "Iron Armor",
		Icon = "🛡️",
		Kind = "Armor",
		Health = 60,
		Reduce = 0.2,
		Color = Color3.fromRGB(200, 200, 210),
		Craft = { Cost = { Iron = 25, Leather = 5 }, Station = "Forge", Level = 5 },
	},
	GoldArmor = {
		Name = "Gold Armor",
		Icon = "🛡️",
		Kind = "Armor",
		Health = 100,
		Reduce = 0.28,
		Color = Color3.fromRGB(255, 205, 60),
		Craft = { Cost = { Gold = 25, Iron = 10, Leather = 6 }, Station = "Forge", Level = 9 },
	},
	DiamondArmor = {
		Name = "Diamond Armor",
		Icon = "🛡️",
		Kind = "Armor",
		Health = 170,
		Reduce = 0.38,
		Color = Color3.fromRGB(110, 230, 255),
		Craft = { Cost = { Diamond = 25, Gold = 15, Leather = 8 }, Station = "Forge", Level = 14 },
	},
	ObsidianArmor = {
		Name = "Obsidian Armor",
		Icon = "🛡️",
		Kind = "Armor",
		Health = 260,
		Reduce = 0.45,
		Color = Color3.fromRGB(80, 50, 120),
		Craft = { Cost = { Obsidian = 25, Diamond = 15, Leather = 10 }, Station = "Forge", Level = 32 },
	},
}

-- food recipes (a count of the item each time)
Config.Items.CookedMeat.Craft = { Cost = { RawMeat = 1, Wood = 1 }, Station = "Campfire", Level = 1 }
Config.Items.BerryJuice.Craft = { Cost = { Berries = 3, Water = 1 }, Station = "Campfire", Level = 2 }
Config.Items.Stew.Craft = { Cost = { RawMeat = 2, Berries = 3, Water = 2 }, Station = "Kitchen", Level = 5 }
Config.Items.Feast.Craft = { Cost = { CookedMeat = 3, Stew = 1, Gold = 1 }, Station = "Kitchen", Level = 10 }
-- the village trader swaps surplus for rarer stuff
Config.Trades = {
	{ Id = "LeatherTrade", Give = { Wood = 40 }, Get = "Leather", Count = 3, Level = 2 },
	{ Id = "IronTrade", Give = { Stone = 40 }, Get = "Iron", Count = 3, Level = 3 },
	{ Id = "GoldTrade", Give = { Iron = 25 }, Get = "Gold", Count = 2, Level = 6 },
	{ Id = "DiamondTrade", Give = { Gold = 30 }, Get = "Diamond", Count = 1, Level = 10 },
	{ Id = "ObsidianTrade", Give = { Diamond = 12 }, Get = "Obsidian", Count = 2, Level = 26 },
}

Config.Buffs = {
	Regen = { Name = "Warm Belly", Icon = "💗", Seconds = 90, Regen = 3 },
	Might = { Name = "Hero's Might", Icon = "💪", Seconds = 180, Damage = 0.3 },
}

-- crafting stations (structures; you must be home to use them)
Config.Stations = {
	Workbench = { Name = "Workbench", Icon = "🛠️" },
	Campfire = { Name = "Campfire", Icon = "🔥" },
	Forge = { Name = "Forge", Icon = "⚒️" },
	Kitchen = { Name = "Kitchen", Icon = "🍳" },
	Lab = { Name = "Machine Lab", Icon = "🤖" },
}
Config.StationReach = 40 -- studs from the station (or anywhere on your land)

---------------------------------------------------------------------------
-- 🏠 structures you build at home
--   Size = footprint (X along the wall, Z depth), Block = raiders must break it
---------------------------------------------------------------------------
Config.StructureOrder = {
	"Workbench",
	"Campfire",
	"Bed",
	"WaterBarrel",
	"Garden",
	"Forge",
	"Kitchen",
	"Lab",
	"WoodWall",
	"WoodGate",
	"StoneWall",
	"IronWall",
	"DiamondWall",
	"ObsidianWall",
	"SpikeTrap",
	"ArrowTower",
	"StoneTower",
	"Cannon",
	"CrystalSpire",
	"GatherBot",
	"AutoDrill",
	"WaterPump",
	"AutoCooker",
	"Sawmill",
	"Kiln",
	"Smelter",
	"GoldFurnace",
	"GearPress",
	"CircuitLab",
	"MegaDrill",
	"BrickWall",
	"Ballista",
	"TeslaCoil",
	"Torch",
	"FlowerPot",
	"Bench",
	"Banner",
	"Lantern",
	"Rug",
	"Statue",
	"FlowerBed",
	"Hedge",
	"Scarecrow",
	"MushroomLamp",
	"YardTree",
	"KoiPond",
	"Windmill",
	"Fountain",
	"StoneArch",
	"CrystalLamp",
}

Config.Structures = {
	-- stations & home life
	Workbench = {
		Name = "Workbench",
		Icon = "🛠️",
		Category = "Home",
		Size = Vector2.new(6, 4),
		HP = 200,
		Block = true,
		Station = "Workbench",
		Cost = { Wood = 15 },
		Level = 1,
		Desc = "Craft stone tools, bows, armor.",
	},
	Campfire = {
		Name = "Campfire",
		Icon = "🔥",
		Category = "Home",
		Size = Vector2.new(4, 4),
		HP = 150,
		Block = false,
		Station = "Campfire",
		Cost = { Wood = 8, Stone = 6 },
		Level = 1,
		Desc = "Cook meat and juice.",
	},
	Bed = {
		Name = "Bed",
		Icon = "🛏️",
		Category = "Home",
		Size = Vector2.new(4, 7),
		HP = 180,
		Block = true,
		Cost = { Wood = 15, Leather = 4 },
		Level = 2,
		Desc = "You come back here when you fall.",
	},
	WaterBarrel = {
		Name = "Water Barrel",
		Icon = "🛢️",
		Category = "Home",
		Size = Vector2.new(3, 3),
		HP = 150,
		Block = true,
		Cost = { Wood = 14 },
		Level = 2,
		Produce = { Water = 1 },
		Every = 60,
		Desc = "Collects 1 water every minute.",
	},
	Garden = {
		Name = "Berry Garden",
		Icon = "🌱",
		Category = "Home",
		Size = Vector2.new(6, 6),
		HP = 150,
		Block = false,
		Cost = { Wood = 12, Water = 4 },
		Level = 3,
		Produce = { Berries = 1 },
		Every = 45,
		Desc = "Grows berries for you.",
	},
	Forge = {
		Name = "Forge",
		Icon = "⚒️",
		Category = "Home",
		Size = Vector2.new(6, 6),
		HP = 400,
		Block = true,
		Station = "Forge",
		Cost = { Stone = 35, Wood = 20, Iron = 5 },
		Level = 4,
		Desc = "Craft iron, gold and diamond gear.",
	},
	Kitchen = {
		Name = "Kitchen",
		Icon = "🍳",
		Category = "Home",
		Size = Vector2.new(6, 5),
		HP = 300,
		Block = true,
		Station = "Kitchen",
		Cost = { Stone = 25, Wood = 25, Iron = 6 },
		Level = 5,
		Desc = "Cook stew and feasts (buffs!).",
	},
	Lab = {
		Name = "Machine Lab",
		Icon = "🤖",
		Category = "Home",
		Size = Vector2.new(8, 6),
		HP = 500,
		Block = true,
		Station = "Lab",
		Cost = { Iron = 35, Gold = 8, Stone = 30 },
		Level = 8,
		Desc = "Unlocks robots and machines.",
	},
	-- defense
	WoodWall = {
		Name = "Wooden Wall",
		Icon = "🧱",
		Category = "Defense",
		Size = Vector2.new(8, 1.6),
		HP = 140,
		Block = true,
		Wall = true,
		Cost = { Wood = 6 },
		Level = 1,
		Desc = "Raiders have to break through.",
	},
	WoodGate = {
		Name = "Wooden Gate",
		Icon = "🚪",
		Category = "Defense",
		Size = Vector2.new(8, 1.6),
		HP = 160,
		Block = true,
		Wall = true,
		Gate = true,
		Cost = { Wood = 10 },
		Level = 1,
		Desc = "You can walk through, raiders can't.",
	},
	StoneWall = {
		Name = "Stone Wall",
		Icon = "🧱",
		Category = "Defense",
		Size = Vector2.new(8, 2),
		HP = 380,
		Block = true,
		Wall = true,
		Cost = { Stone = 10 },
		Level = 3,
		Desc = "Much tougher than wood.",
	},
	IronWall = {
		Name = "Iron Wall",
		Icon = "🧱",
		Category = "Defense",
		Size = Vector2.new(8, 2),
		HP = 850,
		Block = true,
		Wall = true,
		Cost = { Iron = 8, Stone = 4 },
		Level = 6,
		Desc = "Brutes struggle with it.",
	},
	DiamondWall = {
		Name = "Diamond Wall",
		Icon = "🧱",
		Category = "Defense",
		Size = Vector2.new(8, 2.2),
		HP = 2000,
		Block = true,
		Wall = true,
		Cost = { Diamond = 3, Iron = 6 },
		Level = 14,
		Desc = "Almost unbreakable.",
	},
	ObsidianWall = {
		Name = "Obsidian Wall",
		Icon = "🧱",
		Category = "Defense",
		Size = Vector2.new(8, 2.2),
		HP = 3600,
		Block = true,
		Wall = true,
		Cost = { Obsidian = 2, Bricks = 4 },
		Level = 28,
		Desc = "Volcanic glass from the golems. The toughest wall there is.",
	},
	SpikeTrap = {
		Name = "Spike Trap",
		Icon = "📌",
		Category = "Defense",
		Size = Vector2.new(4, 4),
		HP = 300,
		Block = false,
		Trap = { Damage = 10, Every = 1 },
		Cost = { Wood = 5, Stone = 4 },
		Level = 2,
		Desc = "Hurts raiders walking over it.",
	},
	ArrowTower = {
		Name = "Arrow Tower",
		Icon = "🏹",
		Category = "Defense",
		Size = Vector2.new(5, 5),
		HP = 260,
		Block = true,
		Tower = { Range = 42, Damage = 10, Every = 1.2, Shot = "Arrow" },
		Cost = { Wood = 25, Stone = 15 },
		Level = 2,
		Desc = "Shoots the nearest raider.",
	},
	StoneTower = {
		Name = "Stone Tower",
		Icon = "🗼",
		Category = "Defense",
		Size = Vector2.new(5, 5),
		HP = 650,
		Block = true,
		Tower = { Range = 48, Damage = 24, Every = 1.2, Shot = "Arrow" },
		Cost = { Stone = 40, Iron = 12 },
		Level = 6,
		Desc = "Stronger arrows, more health.",
	},
	Cannon = {
		Name = "Cannon",
		Icon = "💥",
		Category = "Defense",
		Size = Vector2.new(6, 6),
		HP = 900,
		Block = true,
		Tower = { Range = 55, Damage = 45, Every = 3, Splash = 9, Shot = "Cannonball" },
		Cost = { Iron = 35, Gold = 10, Stone = 20 },
		Level = 10,
		Desc = "Splash damage to groups.",
	},
	CrystalSpire = {
		Name = "Crystal Spire",
		Icon = "🔮",
		Category = "Defense",
		Size = Vector2.new(5, 5),
		HP = 1500,
		Block = true,
		Tower = { Range = 62, Damage = 70, Every = 2, Chain = 3, Shot = "Lightning" },
		Cost = { Diamond = 8, Gold = 20, Iron = 20 },
		Level = 15,
		Desc = "Lightning jumps to 3 raiders.",
	},
	-- 🤖 machines (need a Machine Lab): they work while you play (and 1h offline)
	GatherBot = {
		Name = "Gather Bot",
		Icon = "🤖",
		Category = "Machine",
		Size = Vector2.new(3, 3),
		HP = 300,
		Block = true,
		NeedStation = "Lab",
		Produce = { Wood = 4, Stone = 3 },
		Every = 60,
		Cost = { Iron = 20, Gold = 5 },
		Level = 8,
		Desc = "Brings wood and stone every minute.",
	},
	AutoDrill = {
		Name = "Auto Drill",
		Icon = "⚙️",
		Category = "Machine",
		Size = Vector2.new(5, 5),
		HP = 500,
		Block = true,
		NeedStation = "Lab",
		Produce = { Stone = 3, Iron = 2 },
		Every = 60,
		Cost = { Iron = 30, Gold = 10, Diamond = 1 },
		Level = 10,
		Desc = "Digs stone and iron every minute.",
	},
	WaterPump = {
		Name = "Water Pump",
		Icon = "🚰",
		Category = "Machine",
		Size = Vector2.new(3, 3),
		HP = 300,
		Block = true,
		NeedStation = "Lab",
		Produce = { Water = 5 },
		Every = 60,
		Cost = { Iron = 15, Stone = 10 },
		Level = 8,
		Desc = "Pumps 5 water every minute.",
	},
	AutoCooker = {
		Name = "Auto Cooker",
		Icon = "🍳",
		Category = "Machine",
		Size = Vector2.new(4, 4),
		HP = 300,
		Block = true,
		NeedStation = "Lab",
		Convert = { From = { RawMeat = 1 }, To = { CookedMeat = 1 } },
		Every = 15,
		Cost = { Iron = 15, Gold = 3 },
		Level = 9,
		Desc = "Cooks your raw meat by itself.",
	},
	-- 🏭 factory: turn raw materials into refined ones (a production chain)
	Sawmill = {
		Name = "Sawmill",
		Icon = "🪓",
		Category = "Factory",
		Size = Vector2.new(6, 4),
		HP = 300,
		Block = true,
		Convert = { From = { Wood = 4 }, To = { Planks = 2 } },
		Every = 20,
		Cost = { Wood = 40, Stone = 20, Iron = 4 },
		Level = 4,
		Desc = "Turns wood into planks by itself.",
	},
	Kiln = {
		Name = "Kiln",
		Icon = "🏺",
		Category = "Factory",
		Size = Vector2.new(5, 5),
		HP = 350,
		Block = true,
		Convert = { From = { Stone = 4 }, To = { Bricks = 2 } },
		Every = 20,
		Cost = { Stone = 50, Wood = 20, Iron = 5 },
		Level = 5,
		Desc = "Bakes stone into bricks.",
	},
	Smelter = {
		Name = "Smelter",
		Icon = "♨️",
		Category = "Factory",
		Size = Vector2.new(5, 5),
		HP = 400,
		Block = true,
		Convert = { From = { Iron = 2 }, To = { IronBar = 1 } },
		Every = 20,
		Cost = { Stone = 60, Iron = 15, Bricks = 10 },
		Level = 7,
		Desc = "Melts iron ore into iron bars.",
	},
	GoldFurnace = {
		Name = "Gold Furnace",
		Icon = "✨",
		Category = "Factory",
		Size = Vector2.new(5, 5),
		HP = 450,
		Block = true,
		Convert = { From = { Gold = 2 }, To = { GoldBar = 1 } },
		Every = 25,
		Cost = { Bricks = 20, IronBar = 10, Gold = 10 },
		Level = 9,
		Desc = "Melts gold into gold bars.",
	},
	GearPress = {
		Name = "Gear Press",
		Icon = "🗜️",
		Category = "Factory",
		Size = Vector2.new(5, 4),
		HP = 450,
		Block = true,
		Convert = { From = { IronBar = 2 }, To = { Gear = 1 } },
		Every = 30,
		Cost = { IronBar = 15, Planks = 20 },
		Level = 9,
		Desc = "Stamps iron bars into gears.",
	},
	CircuitLab = {
		Name = "Circuit Lab",
		Icon = "🖥️",
		Category = "Factory",
		Size = Vector2.new(6, 5),
		HP = 500,
		Block = true,
		Convert = { From = { GoldBar = 1, Gear = 1 }, To = { Circuit = 1 } },
		Every = 40,
		Cost = { GoldBar = 10, Gear = 10, Bricks = 20 },
		Level = 12,
		Desc = "Builds circuits from gold bars and gears.",
	},
	MegaDrill = {
		Name = "Mega Drill",
		Icon = "🦾",
		Category = "Factory",
		Size = Vector2.new(6, 6),
		HP = 900,
		Block = true,
		NeedStation = "Lab",
		Produce = { Iron = 4, Gold = 2, Diamond = 1 },
		Every = 90,
		Cost = { Circuit = 4, Gear = 8, IronBar = 20 },
		Level = 14,
		Desc = "Drills iron, gold and even diamonds.",
	},
	BrickWall = {
		Name = "Brick Wall",
		Icon = "🧱",
		Category = "Defense",
		Size = Vector2.new(8, 2),
		HP = 1100,
		Block = true,
		Wall = true,
		Cost = { Bricks = 8 },
		Level = 7,
		Desc = "Brick by brick: very tough.",
	},
	Ballista = {
		Name = "Ballista",
		Icon = "🎯",
		Category = "Defense",
		Size = Vector2.new(6, 6),
		HP = 1100,
		Block = true,
		Tower = { Range = 62, Damage = 42, Every = 1.8, Shot = "Arrow" },
		Cost = { Planks = 25, Gear = 4, IronBar = 8 },
		Level = 9,
		Desc = "A giant crossbow that shoots very far.",
	},
	TeslaCoil = {
		Name = "Tesla Coil",
		Icon = "⚡",
		Category = "Defense",
		Size = Vector2.new(5, 5),
		HP = 1600,
		Block = true,
		Tower = { Range = 55, Damage = 55, Every = 1.6, Chain = 5, Shot = "Lightning" },
		Cost = { Circuit = 5, GoldBar = 5, Gear = 5 },
		Level = 13,
		Desc = "Lightning that jumps through 5 raiders.",
	},
	-- decor
	Torch = {
		Name = "Torch",
		Icon = "🔦",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(1.4, 1.4),
		HP = 60,
		Block = false,
		Cost = { Wood = 2 },
		Level = 1,
		Desc = "Light for the night.",
	},
	FlowerPot = {
		Name = "Flower Pot",
		Icon = "🌷",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(2, 2),
		HP = 60,
		Block = false,
		Cost = { Wood = 2, Stone = 1 },
		Level = 1,
		Desc = "Pretty.",
	},
	Bench = {
		Name = "Bench",
		Icon = "🪑",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(5, 2),
		HP = 80,
		Block = false,
		Cost = { Wood = 6 },
		Level = 1,
		Desc = "Take a seat.",
	},
	Banner = {
		Name = "Banner",
		Icon = "🚩",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(2, 1),
		HP = 60,
		Block = false,
		Cost = { Wood = 4, Leather = 1 },
		Level = 2,
		Desc = "Show your colours.",
	},
	Lantern = {
		Name = "Lantern",
		Icon = "🏮",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(1.6, 1.6),
		HP = 80,
		Block = false,
		Cost = { Iron = 1, Wood = 2 },
		Level = 4,
		Desc = "A warm light.",
	},
	Rug = {
		Name = "Rug",
		Icon = "🟥",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(6, 4),
		HP = 40,
		Block = false,
		Cost = { Leather = 3 },
		Level = 3,
		Desc = "Cozy floor.",
	},
	Statue = {
		Name = "Hero Statue",
		Icon = "🗿",
		Category = "Decor",
		Comfort = 4,
		Size = Vector2.new(4, 4),
		HP = 400,
		Block = true,
		Cost = { Stone = 25, Gold = 3 },
		Level = 7,
		Desc = "Show off.",
	},
	FlowerBed = {
		Name = "Flower Bed",
		Icon = "🌼",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(4, 2),
		HP = 60,
		Block = false,
		Cost = { Wood = 3, Berries = 3 },
		Level = 1,
		Desc = "A splash of colour.",
	},
	Hedge = {
		Name = "Hedge",
		Icon = "🌿",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(4, 1.6),
		HP = 120,
		Block = false,
		Cost = { Wood = 4, Berries = 2 },
		Level = 2,
		Desc = "A neat green border.",
	},
	Scarecrow = {
		Name = "Scarecrow",
		Icon = "🎃",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(2, 2),
		HP = 80,
		Block = false,
		Cost = { Wood = 6, Berries = 2, Leather = 1 },
		Level = 2,
		Desc = "Guards the garden (from crows).",
	},
	MushroomLamp = {
		Name = "Mushroom Lamp",
		Icon = "🍄",
		Category = "Decor",
		Comfort = 1,
		Size = Vector2.new(2, 2),
		HP = 60,
		Block = false,
		Cost = { Wood = 2, Berries = 4 },
		Level = 3,
		Desc = "A soft pink glow.",
	},
	YardTree = {
		Name = "Yard Tree",
		Icon = "🌳",
		Category = "Decor",
		Comfort = 2,
		Size = Vector2.new(4, 4),
		HP = 150,
		Block = true,
		Cost = { Wood = 10, Water = 2 },
		Level = 3,
		Desc = "Shade for your home.",
	},
	KoiPond = {
		Name = "Koi Pond",
		Icon = "🐟",
		Category = "Decor",
		Comfort = 3,
		Size = Vector2.new(6, 5),
		HP = 200,
		Block = false,
		Cost = { Stone = 20, Water = 8 },
		Level = 4,
		Desc = "Calm water and lazy fish.",
	},
	Windmill = {
		Name = "Windmill",
		Icon = "🌬️",
		Category = "Decor",
		Comfort = 3,
		Size = Vector2.new(4, 4),
		HP = 250,
		Block = false, -- (the sails sweep past its footprint: nobody bumps into them)
		Cost = { Planks = 12, Wood = 10 },
		Level = 5,
		Desc = "Its sails turn all day.",
	},
	Fountain = {
		Name = "Fountain",
		Icon = "⛲",
		Category = "Decor",
		Comfort = 5,
		Size = Vector2.new(6, 6),
		HP = 300,
		Block = true,
		Cost = { Stone = 40, Bricks = 6, Water = 4 },
		Level = 6,
		Desc = "The pride of any camp.",
	},
	StoneArch = {
		Name = "Stone Arch",
		Icon = "🏛️",
		Category = "Decor",
		Comfort = 3,
		Size = Vector2.new(8, 2),
		HP = 400,
		Block = false,
		Cost = { Stone = 30, Bricks = 4 },
		Level = 6,
		Desc = "A grand way in.",
	},
	CrystalLamp = {
		Name = "Crystal Lamp",
		Icon = "💡",
		Category = "Decor",
		Comfort = 3,
		Size = Vector2.new(2, 2),
		HP = 120,
		Block = false,
		Cost = { Diamond = 1, Gold = 2 },
		Level = 13,
		Desc = "A crystal that glows all night.",
	},
}

---------------------------------------------------------------------------
-- 🌳 resource nodes in the world
---------------------------------------------------------------------------
Config.Nodes = {
	Tree = { Name = "Tree", Drop = "Wood", Tool = "Axe", Tier = 1, Amount = 16, Respawn = 70, XP = 1, Height = 18, Reach = 7 },
	Pine = {
		Name = "Pine Tree",
		Drop = "Wood",
		Tool = "Axe",
		Tier = 1,
		Amount = 22,
		Respawn = 80,
		XP = 1,
		Height = 24,
		Reach = 7,
		Find = "Tree",
	},
	Rock = { Name = "Rock", Drop = "Stone", Tool = "Pickaxe", Tier = 1, Amount = 14, Respawn = 70, XP = 1, Height = 5, Reach = 6 },
	Iron = {
		Name = "Iron Ore",
		Drop = "Iron",
		Tool = "Pickaxe",
		Tier = 2,
		Amount = 9,
		Respawn = 100,
		XP = 3,
		Height = 5,
		Reach = 6,
		Bonus = { Stone = 1 },
	},
	Gold = {
		Name = "Gold Ore",
		Drop = "Gold",
		Tool = "Pickaxe",
		Tier = 3,
		Amount = 7,
		Respawn = 130,
		XP = 6,
		Height = 5,
		Reach = 6,
		Bonus = { Stone = 1 },
	},
	Diamond = {
		Name = "Diamond Ore",
		Drop = "Diamond",
		Tool = "Pickaxe",
		Tier = 4,
		Amount = 4,
		Respawn = 180,
		XP = 12,
		Height = 6,
		Reach = 6,
	},
	Obsidian = {
		Name = "Obsidian Vein",
		Drop = "Obsidian",
		Tool = "Pickaxe",
		Tier = 5,
		Amount = 4,
		Respawn = 220,
		XP = 18,
		Height = 6,
		Reach = 6,
	},
	Bush = { Name = "Berry Bush", Drop = "Berries", Tool = nil, Tier = 0, Amount = 5, Respawn = 60, XP = 1, Height = 4, Reach = 6 },
}
-- how much one hit gives (x tool power, at least 1)
Config.NodeYield = { Wood = 1, Stone = 1, Iron = 0.5, Gold = 0.34, Diamond = 0.2, Obsidian = 0.15, Berries = 0.5 }

-- what grows in each zone: { node, count }
Config.ZoneNodes = {
	[0] = { { "Tree", 10 }, { "Rock", 8 }, { "Bush", 6 } },
	{ { "Tree", 130 }, { "Rock", 55 }, { "Bush", 45 } },
	{ { "Pine", 85 }, { "Rock", 70 }, { "Iron", 50 }, { "Bush", 12 } },
	{ { "Rock", 55 }, { "Gold", 38 }, { "Iron", 18 } },
	{ { "Rock", 40 }, { "Diamond", 26 }, { "Gold", 12 }, { "Pine", 25 } },
	{ { "Rock", 30 }, { "Obsidian", 24 }, { "Gold", 10 }, { "Diamond", 6 } },
}

---------------------------------------------------------------------------
-- 👹 enemies: raiders (night) + wild animals / camp bandits (day)
---------------------------------------------------------------------------
Config.Enemies = {
	Scout = {
		Name = "Bandit Scout",
		Human = true,
		Level = 1,
		Cost = 1,
		HP = 45,
		Speed = 15,
		Damage = 7,
		StructureDamage = 9,
		Range = 4.5,
		Cooldown = 1,
		Aggro = 14,
		Weapon = "Knife",
		Color = Color3.fromRGB(150, 120, 80),
		Mask = Color3.fromRGB(170, 40, 40),
		XP = 12,
		Loot = { Wood = 2, Stone = 2 },
	},
	Archer = {
		Name = "Bandit Archer",
		Human = true,
		Level = 3,
		Cost = 2,
		HP = 50,
		Speed = 13,
		Damage = 9,
		StructureDamage = 5,
		Range = 32,
		Cooldown = 1.6,
		Aggro = 32,
		Ranged = true,
		Weapon = "Bow",
		Color = Color3.fromRGB(80, 120, 70),
		Mask = Color3.fromRGB(50, 80, 40),
		XP = 18,
		Loot = { Wood = 3, Leather = 1 },
	},
	Brute = {
		Name = "Brute",
		Human = true,
		Level = 4,
		Cost = 3,
		HP = 200,
		Speed = 10,
		Damage = 18,
		StructureDamage = 42,
		Range = 5.5,
		Cooldown = 1.7,
		Aggro = 8,
		Scale = 1.35,
		Weapon = "Club",
		Color = Color3.fromRGB(110, 80, 60),
		Mask = Color3.fromRGB(60, 50, 50),
		XP = 30,
		Loot = { Stone = 6, Iron = 1 },
	},
	Torcher = {
		Name = "Torcher",
		Human = true,
		Level = 6,
		Cost = 3,
		HP = 70,
		Speed = 14,
		Damage = 8,
		StructureDamage = 6,
		Burn = { Damage = 9, Seconds = 6 },
		Range = 5,
		Cooldown = 1.3,
		Aggro = 10,
		Weapon = "Torch",
		Color = Color3.fromRGB(180, 90, 40),
		Mask = Color3.fromRGB(255, 140, 40),
		XP = 28,
		Loot = { Wood = 6, Iron = 1 },
	},
	Bomber = {
		Name = "Bomber",
		Human = true,
		Level = 8,
		Cost = 3,
		HP = 40,
		Speed = 17,
		Damage = 0,
		StructureDamage = 0,
		Explode = { StructureDamage = 170, PlayerDamage = 30, Radius = 11 },
		Range = 4,
		Cooldown = 1,
		Aggro = 0,
		Weapon = "Bomb",
		Color = Color3.fromRGB(60, 60, 70),
		Mask = Color3.fromRGB(240, 200, 40),
		XP = 26,
		Loot = { Iron = 2, Gold = 1 },
	},
	Shield = {
		Name = "Shieldbearer",
		Human = true,
		Level = 10,
		Cost = 4,
		HP = 260,
		Speed = 11,
		Damage = 14,
		StructureDamage = 22,
		ArrowResist = 0.7, -- towers deal 30%
		Range = 5,
		Cooldown = 1.4,
		Aggro = 12,
		Scale = 1.15,
		Weapon = "Shield",
		Color = Color3.fromRGB(90, 100, 130),
		Mask = Color3.fromRGB(200, 200, 210),
		XP = 40,
		Loot = { Iron = 3, Gold = 1 },
	},
	Ravager = {
		Name = "Ravager",
		Human = true,
		Level = 14,
		Cost = 6,
		HP = 480,
		Speed = 10,
		Damage = 24,
		StructureDamage = 80,
		Range = 6,
		Cooldown = 1.8,
		Aggro = 10,
		Scale = 1.5,
		Weapon = "GreatAxe",
		Color = Color3.fromRGB(95, 60, 50),
		Mask = Color3.fromRGB(150, 30, 30),
		XP = 60,
		Loot = { Iron = 4, Gold = 2 },
	},
	Sapper = {
		Name = "Sapper",
		Human = true,
		Level = 17,
		Cost = 5,
		HP = 120,
		Speed = 16,
		Damage = 0,
		StructureDamage = 0,
		Explode = { StructureDamage = 420, PlayerDamage = 45, Radius = 13 },
		Range = 4,
		Cooldown = 1,
		Aggro = 0,
		Scale = 1.1,
		Weapon = "Bomb",
		Color = Color3.fromRGB(70, 50, 40),
		Mask = Color3.fromRGB(255, 120, 30),
		XP = 50,
		Loot = { Gold = 3, Iron = 2 },
	},
	Juggernaut = {
		Name = "Juggernaut",
		Human = true,
		Level = 30,
		Cost = 9,
		HP = 1500,
		Speed = 9,
		Damage = 40,
		StructureDamage = 150,
		ArrowResist = 0.45, -- towers deal 55%
		Range = 6,
		Cooldown = 2,
		Aggro = 10,
		Scale = 1.7,
		Weapon = "Club",
		Color = Color3.fromRGB(80, 70, 70),
		Mask = Color3.fromRGB(120, 20, 20),
		XP = 140,
		Loot = { Gold = 4, Iron = 6, Obsidian = 1 },
	},
	DreadKnight = {
		Name = "Dread Knight",
		Human = true,
		Level = 40,
		Cost = 12,
		HP = 2400,
		Speed = 12,
		Damage = 55,
		StructureDamage = 120,
		ArrowResist = 0.6, -- towers deal 40%
		Range = 6,
		Cooldown = 1.6,
		Aggro = 16,
		Scale = 1.4,
		Weapon = "GreatAxe",
		Color = Color3.fromRGB(40, 35, 55),
		Mask = Color3.fromRGB(150, 90, 255),
		XP = 220,
		Loot = { Diamond = 1, Gold = 6, Obsidian = 2 },
	},
	Warlord = {
		Name = "Bandit Warlord",
		Human = true,
		Boss = true,
		Level = 1,
		Cost = 20,
		HP = 1600,
		Speed = 11,
		Damage = 30,
		StructureDamage = 90,
		Range = 7,
		Cooldown = 2.2,
		Aggro = 18,
		Scale = 1.8,
		Slam = { Radius = 14, Damage = 40, StructureDamage = 120, Every = 7 },
		Summon = { Kind = "Scout", Count = 3, Every = 14 },
		Weapon = "GreatAxe",
		Color = Color3.fromRGB(120, 30, 30),
		Mask = Color3.fromRGB(255, 200, 60),
		XP = 300,
		Loot = { Gold = 15, Diamond = 2, Iron = 10 },
	},
	-- neutral giants: they leave you alone unless you hit them first
	Elk = {
		Name = "Great Elk",
		Animal = true,
		Neutral = true,
		HP = 180,
		Speed = 16,
		Damage = 16,
		Range = 5,
		Cooldown = 1.4,
		Zone = 1,
		XP = 24,
		Loot = { RawMeat = 4, Leather = 3 },
		Size = 3.6,
	},
	StoneGolem = {
		Name = "Stone Golem",
		Animal = true,
		Golem = true,
		Neutral = true,
		HP = 700,
		Speed = 9,
		Damage = 30,
		Range = 6.5,
		Cooldown = 2,
		Zone = 2,
		XP = 90,
		Loot = { Stone = 30, Iron = 8, Obsidian = 1 },
		Size = 4,
	},
	CrystalGolem = {
		Name = "Crystal Golem",
		Animal = true,
		Golem = true,
		Neutral = true,
		HP = 1400,
		Speed = 10,
		Damage = 45,
		Range = 7,
		Cooldown = 2.2,
		Zone = 4,
		XP = 200,
		Loot = { Diamond = 3, Gold = 8, Obsidian = 3 },
		Size = 5,
	},
	MagmaGolem = {
		Name = "Magma Golem",
		Animal = true,
		Golem = true,
		Neutral = true,
		HP = 2200,
		Speed = 10,
		Damage = 60,
		Range = 7.5,
		Cooldown = 2.2,
		Zone = 5,
		XP = 320,
		Loot = { Obsidian = 5, Gold = 10, Diamond = 2 },
		Size = 5.5,
	},
	-- 🗿 the world boss (CoopService spawns it; health set by the server)
	Titan = {
		Name = "Ancient Titan",
		Animal = true,
		Golem = true,
		Titan = true,
		HP = 1000,
		Speed = 9,
		Damage = 50,
		Range = 10,
		Cooldown = 2.4,
		Aggro = 45,
		Zone = 2,
		XP = 0,
		Loot = {},
		Size = 9,
		Leash = 400, -- (chases far: no safe spot to shoot it from)
		Slam = { Radius = 18, Damage = 40, StructureDamage = 0, Every = 7 },
		Throw = { Range = 80, Damage = 30, Every = 4 }, -- hurls a boulder at far attackers
	},
	-- wild animals
	LavaHound = {
		Name = "Lava Hound",
		Animal = true,
		HP = 220,
		Speed = 19,
		Damage = 24,
		Range = 4.5,
		Cooldown = 1.1,
		Aggro = 30,
		Zone = 5,
		XP = 45,
		Loot = { Leather = 2, Gold = 2 },
		Size = 2.8,
	},
	Rabbit = { Name = "Rabbit", Animal = true, Passive = true, HP = 12, Speed = 16, Zone = 1, XP = 3, Loot = { RawMeat = 1 }, Size = 1.4 },
	Boar = {
		Name = "Boar",
		Animal = true,
		Neutral = true,
		HP = 70,
		Speed = 14,
		Damage = 9,
		Range = 4.5,
		Cooldown = 1.3,
		Zone = 1,
		XP = 10,
		Loot = { RawMeat = 3, Leather = 1 },
		Size = 2.6,
	},
	Deer = {
		Name = "Deer",
		Animal = true,
		Passive = true,
		HP = 35,
		Speed = 19,
		Zone = 2,
		XP = 6,
		Loot = { RawMeat = 2, Leather = 1 },
		Size = 3,
	},
	Wolf = {
		Name = "Wolf",
		Animal = true,
		HP = 45,
		Speed = 17,
		Damage = 7,
		Range = 4.5,
		Cooldown = 1.2,
		Aggro = 26,
		Zone = 2,
		XP = 12,
		Loot = { Leather = 2, RawMeat = 1 },
		Size = 2.4,
	},
	Bear = {
		Name = "Ice Bear",
		Animal = true,
		HP = 260,
		Speed = 13,
		Damage = 22,
		Range = 6,
		Cooldown = 1.6,
		Aggro = 22,
		Zone = 4,
		XP = 40,
		Loot = { RawMeat = 5, Leather = 4 },
		Size = 4.2,
	},
}
Config.RaiderOrder = { "Scout", "Archer", "Brute", "Torcher", "Bomber", "Shield", "Ravager", "Sapper", "Juggernaut", "DreadKnight" }

-- wild animals living in each zone: { kind, count }
Config.ZoneAnimals = {
	[0] = { { "Rabbit", 5 } }, -- (a little life right outside the village)
	{ { "Rabbit", 12 }, { "Boar", 6 }, { "Elk", 4 } },
	{ { "Deer", 10 }, { "Wolf", 9 }, { "Elk", 3 }, { "StoneGolem", 3 } },
	{ { "Wolf", 6 }, { "StoneGolem", 3 } },
	{ { "Bear", 6 }, { "Wolf", 4 }, { "CrystalGolem", 3 } },
	{ { "LavaHound", 8 }, { "MagmaGolem", 3 } },
}

---------------------------------------------------------------------------
-- 🌙 raids
---------------------------------------------------------------------------
Config.Raids = {
	Waves = { 0, 40, 85 }, -- seconds into the night
	Budget = 1, -- + PerLevel * level + PerNight * nights survived
	PerLevel = 2.2,
	PerNight = 0.7,
	MaxBudget = 100,
	FirstBudget = 2, -- your very first night: two scouts
	HPPerLevel = 0.16, -- raider health +16% per level of the player
	DamagePerLevel = 0.05, -- and they hit +5% harder per level
	LateFrom = 25, -- after this level they grow slower (you grow by gear steps + defense levels)
	HPPerLevelLate = 0.04,
	DamagePerLevelLate = 0.02,
	EliteChancePerLevel = 0.02, -- armored elites: +60% hp, +30% damage
	EliteMax = 0.45, -- never more than 45% elites
	EliteHP = 1.6,
	EliteDamage = 1.3,
	SpawnDistance = 95, -- from the base center, out in the wild
	SpawnSpread = 0.9, -- radians to each side
	ServerCap = 40, -- raiders alive in the whole server
	LossFood = 0.35, -- the heart went out: share of food taken
	LossMaterials = 0.12, -- share of wood / stone / iron / gold taken
	LossStructures = 0.25, -- every structure loses this share of its health
	HearthAfterLoss = 0.3,
	WinXP = 60,
	WinXPPerLevel = 15,
	WinLoot = { Wood = 15, Stone = 10 }, -- x (1 + level / 5)
	BossEvery = 5, -- 👑 every 5th night you survive is a boss night
	BloodMoon = { Chance = 0.12, FromNight = 3, Budget = 1.3, Loot = 2 },
	EligibleStep = 5, -- tutorial step before raids come (you have walls by then)
}

-- 🏭 machine levels: every machine type can be upgraded again and again
-- (each level: +50% output; the cost grows x1.5 and asks for refined goods)
Config.Factory = {
	MaxLevel = 30,
	OutputPerLevel = 0.5,
	Growth = 1.35,
	BaseShare = 0.8, -- level 1 -> 2 costs 80% of the machine's build cost
	Extra = { -- from this level on, the upgrade also needs refined goods
		{ Level = 3, Item = "Planks", Base = 8 },
		{ Level = 5, Item = "Bricks", Base = 8 },
		{ Level = 8, Item = "IronBar", Base = 5 },
		{ Level = 12, Item = "Gear", Base = 4 },
		{ Level = 16, Item = "Circuit", Base = 2 },
	},
	OfflineHours = 1, -- machines keep working while you're away (Night Shift pass: 8)
	-- 🛡️ defenses (walls, gates, traps, towers) level up the same way:
	-- +15% health and damage for every one of that type, each level
	DefensePerLevel = 0.15,
	-- how far you can upgrade a type: CapBase + your level x CapPerLevel
	CapBase = 2,
	CapPerLevel = 0.6,
}

-- ⚒️ gear enhancement: +1 .. +10 on a weapon, armor or tool (no failing,
-- no luck: you always know what it costs). Your level opens higher steps.
Config.Enhance = {
	Max = 10,
	CapBase = 2, -- +2 at level 1, one more step every CapEvery levels
	CapEvery = 5,
	Weapon = 0.1, -- +10% damage per step
	ArmorHealth = 0.1, -- +10% of the armor's health per step
	ArmorReduce = 0.01, -- and 1% less damage taken per step
	Tool = 0.1, -- +10% gathering power per step
	Share = 0.4, -- step 0 -> 1 costs 40% of the item's recipe
	Growth = 1.45,
	Base = { Wood = 10, Stone = 6 }, -- (starter gear has no recipe)
	Extra = { -- from this step on, refined goods too
		{ Level = 4, Item = "IronBar", Base = 2 },
		{ Level = 7, Item = "Gear", Base = 2 },
		{ Level = 9, Item = "Circuit", Base = 1 },
	},
}

-- 💰 Robux shop: the passes / developer products on Roblox (created
-- 2026-12-05 through Open Cloud; prices live on Roblox). A new one with
-- Id = 0 isn't on Roblox yet: the owner can test-buy it for free while
-- Config.OwnerTestMode is on, everyone else sees "soon".
-- Nothing here is random: you always know exactly what you get.
Config.GamePassOrder = { "VIP", "FastFactory", "NightShift", "SwiftBoots" }
Config.GamePasses = {
	VIP = {
		Id = 2111151735,
		Price = 299,
		Name = "VIP",
		Icon = "👑",
		Desc = "+25% gathering • +10% bonus XP • a [VIP] chat tag",
	},
	FastFactory = {
		Id = 2111089777,
		Price = 249,
		Name = "Fast Factory",
		Icon = "🏭",
		Desc = "All your machines and villagers work twice as fast",
	},
	NightShift = {
		Id = 2108952971,
		Price = 149,
		Name = "Night Shift",
		Icon = "⏰",
		Desc = "Machines keep working up to 8 hours while you're away (instead of 1)",
	},
	SwiftBoots = {
		Id = 2111419780,
		Price = 99,
		Name = "Swift Boots",
		Icon = "👟",
		Desc = "+4 move speed, forever",
	},
}
Config.ProductOrder =
	{ "StarterPack", "BuilderCrate", "IronCrate", "GoldCrate", "DiamondCrate", "InstantRepair", "HeartShield", "OvertimeShift" }
Config.Products = {
	-- one time only, a much better deal than the crates (no level bonus)
	StarterPack = {
		Id = 3739978260,
		Price = 99,
		Name = "Starter Pack",
		Icon = "🚀",
		Once = true,
		Flat = true,
		Give = { Wood = 1500, Stone = 1500, Iron = 300, Gold = 30, Leather = 20, CookedMeat = 15 },
	},
	BuilderCrate = { Id = 3739978341, Price = 49, Name = "Builder Crate", Icon = "🌲", Give = { Wood = 350, Stone = 350 } },
	IronCrate = { Id = 3739978361, Price = 99, Name = "Iron Crate", Icon = "⛓️", Give = { Iron = 400, IronBar = 40 } },
	GoldCrate = { Id = 3739978384, Price = 149, Name = "Gold Crate", Icon = "🟨", Give = { Gold = 200, GoldBar = 25 } },
	DiamondCrate = { Id = 3739978402, Price = 249, Name = "Diamond Crate", Icon = "💎", Give = { Diamond = 60 } },
	InstantRepair = {
		Id = 3739978417,
		Price = 25,
		Name = "Instant Repair",
		Icon = "🔨",
		Action = "Repair",
		Desc = "Fixes everything at home for free",
	},
	HeartShield = {
		Id = 3739978434,
		Price = 59,
		Name = "Heart Shield",
		Icon = "🛡️",
		Action = "Shield",
		Seconds = 90,
		Desc = "Your heart fire can't be hurt for 90 seconds",
	},
	OvertimeShift = {
		Id = 3739978456,
		Price = 79,
		Name = "Overtime Shift",
		Icon = "⏩",
		Action = "Shift",
		Seconds = 1800,
		Desc = "Every machine and villager instantly makes 30 minutes of goods",
	},
}
Config.CrateLevelBonus = 0.1 -- crates give +10% per player level

-- ☰ the menu: every feature in one place. A new feature = one more line
-- here (+ its panel). Level = when it opens; before that its tile shows 🔒
-- (a peek at what's coming). The screen itself keeps only Build / Craft /
-- Bag on the left and ☰ + 🛒 at the top.
Config.Menu = {
	{ Id = "Build", Icon = "🏠", Name = "Build", Desc = "Walls, towers, machines, decor", Level = 1 },
	{ Id = "Craft", Icon = "📖", Name = "Craft", Desc = "Tools, weapons, food, the trader", Level = 1 },
	{ Id = "Bag", Icon = "🎒", Name = "Bag", Desc = "Your items and gear", Level = 1 },
	{ Id = "Daily", Icon = "🎁", Name = "Daily", Desc = "Gift, quests, village project", Level = 1 },
	{ Id = "Upgrade", Icon = "⬆️", Name = "Upgrade", Desc = "Get stronger: body, gear, defenses", Level = 2 },
	{ Id = "Trophies", Icon = "🏆", Name = "Trophies", Desc = "Achievements and rewards", Level = 2 },
	{ Id = "Village", Icon = "🧑‍🤝‍🧑", Name = "People", Desc = "Villagers you rescued", Level = 3 },
	{ Id = "Factory", Icon = "🏭", Name = "Factory", Desc = "Machines that work for you", Level = 4 },
	{ Id = "Map", Icon = "🗺️", Name = "Map", Desc = "Places, villagers, the titan", Level = 1 },
	{ Id = "Shop", Icon = "🛒", Name = "Shop", Desc = "Passes and crates", Level = 1 },
	{ Id = "HowTo", Icon = "❓", Name = "How to play", Desc = "The basics in one page", Level = 1 },
	{ Id = "Settings", Icon = "⚙️", Name = "Settings", Desc = "Language, sound, auto-eat", Level = 1 },
}

-- ✨ comfort: decorations make your home cozy. Every point (up to Max):
-- +0.5% XP and +0.05 health / s while you're home. (Broken decor counts 0.)
Config.Comfort = { Max = 60, XPPer = 0.005, RegenPer = 0.05 }

-- 🏆 achievements: tiers of the same goal. Claim a tier for its reward
-- (bigger every tier) and a trophy - your trophies show on your home sign.
Config.Achievements = {
	{
		Id = "Nights",
		Icon = "🌙",
		Name = "Night Survivor",
		Text = "Survive %d nights",
		Stat = "BestNight",
		Tiers = { 5, 20, 50, 100, 250 },
	},
	{
		Id = "Slayer",
		Icon = "⚔️",
		Name = "Monster Slayer",
		Text = "Defeat %d enemies",
		Stat = "Kills",
		Tiers = { 50, 250, 1000, 3000, 10000 },
	},
	{ Id = "Bosses", Icon = "👑", Name = "Warlord Breaker", Text = "Defeat %d warlords", Stat = "BossKills", Tiers = { 1, 5, 20, 50 } },
	{ Id = "Golems", Icon = "🗿", Name = "Giant Slayer", Text = "Defeat %d golems", Stat = "Golems", Tiers = { 1, 10, 40 } },
	{ Id = "Builder", Icon = "🏗️", Name = "Master Builder", Text = "Build %d things", Stat = "Built", Tiers = { 25, 100, 300, 1000 } },
	{ Id = "Crafter", Icon = "🛠️", Name = "Crafter", Text = "Craft %d things", Stat = "Crafted", Tiers = { 25, 100, 500, 2000 } },
	{
		Id = "Gatherer",
		Icon = "🌲",
		Name = "Gatherer",
		Text = "Gather %d materials",
		Stat = "Gathered",
		Tiers = { 1000, 10000, 50000, 200000 },
	},
	{ Id = "Rescuer", Icon = "🆘", Name = "Rescuer", Text = "Free %d villagers", Stat = "Rescued", Tiers = { 1, 3, 6 } },
	{
		Id = "Neighbour",
		Icon = "🤝",
		Name = "Good Neighbour",
		Text = "Help neighbours %d times",
		Stat = "Helped",
		Tiers = { 5, 25, 100 },
	},
	{ Id = "Veteran", Icon = "⭐", Name = "Veteran", Text = "Reach level %d", Stat = "Level", Tiers = { 10, 20, 30, 40, 50 } },
	{
		Id = "Industry",
		Icon = "🏭",
		Name = "Industrialist",
		Text = "Reach factory level %d",
		Stat = "FactoryLevel",
		Tiers = { 10, 30, 75, 150 },
	},
	{ Id = "Smith", Icon = "⚒️", Name = "Blacksmith", Text = "Enhance gear to +%d", Stat = "BestEnhance", Tiers = { 3, 6, 10 } },
	{ Id = "Decorator", Icon = "✨", Name = "Decorator", Text = "Reach %d comfort at home", Stat = "Comfort", Tiers = { 10, 25, 45, 60 } },
	{
		Id = "TitanHunter",
		Icon = "🗿",
		Name = "Titan Hunter",
		Text = "Beat %d Ancient Titans together",
		Stat = "Titans",
		Tiers = { 1, 5, 20 },
	},
	{
		Id = "TeamPlayer",
		Icon = "🤝",
		Name = "Team Player",
		Text = "Finish %d village projects",
		Stat = "Projects",
		Tiers = { 1, 10, 50 },
	},
}
-- tier t pays: Gold x t*5, Diamond x (t-1)*2, Obsidian from tier 4, XP x t*120
Config.AchievementReward = { Gold = 5, Diamond = 2, Obsidian = 1, ObsidianFrom = 4, XP = 120 }

-- 🎁 come back every day: a 7-day login streak (miss a day and it starts
-- again) + 3 daily quests (done = rewards right away, all 3 = a bonus)
Config.Daily = {
	Rewards = {
		{ Wood = 40, Stone = 30 },
		{ CookedMeat = 4, Leather = 4 },
		{ Iron = 15, Stone = 40 },
		{ Wood = 80, Planks = 10 },
		{ Gold = 8, Iron = 15 },
		{ Bricks = 20, IronBar = 6 },
		{ Diamond = 3, Gold = 12 },
	},
	LevelBonus = 0.1, -- +10% per player level
	QuestCount = 3,
	Quests = {
		{ Id = "Wood", Event = "Gather:Wood", Text = "Chop %d wood", Target = 150, Reward = { Stone = 40 }, XP = 80 },
		{ Id = "Stone", Event = "Gather:Stone", Text = "Mine %d stone", Target = 120, Reward = { Wood = 40 }, XP = 80 },
		{ Id = "Iron", Event = "Gather:Iron", Text = "Mine %d iron", Target = 30, Level = 3, Reward = { Leather = 4 }, XP = 120 },
		{ Id = "Gold", Event = "Gather:Gold", Text = "Mine %d gold", Target = 15, Level = 7, Reward = { Iron = 20 }, XP = 160 },
		{ Id = "Raiders", Event = "KillRaider", Text = "Defeat %d raiders", Target = 15, Level = 3, Reward = { Iron = 10 }, XP = 150 },
		{ Id = "Hunt", Event = "KillAnimal", Text = "Hunt %d animals", Target = 6, Reward = { RawMeat = 4 }, XP = 80 },
		{ Id = "Nights", Event = "Night", Text = "Survive %d nights", Target = 2, Level = 2, Reward = { Gold = 4 }, XP = 200 },
		{ Id = "Craft", Event = "Craft", Text = "Craft %d things", Target = 5, Reward = { Planks = 10 }, XP = 80 },
		{ Id = "Build", Event = "Build", Text = "Build %d things", Target = 6, Reward = { Bricks = 10 }, XP = 80 },
	},
	AllBonus = { Diamond = 1, Gold = 5 },
	AllXP = 150,
	-- the one-time 🚀 Starter Pack offer pops up after this many nights
	-- (at most OfferTimes, never at night, never during the tutorial)
	OfferAfterNights = 2,
	OfferTimes = 2,
}

-- 🤝 playing together: help a neighbour whose heart fire is in danger
Config.Coop = {
	HelpCallBelow = 0.5, -- a neighbour's heart under 50%: everyone gets a 🆘 call
	HelperXP = 1.5, -- killing raiders at someone else's base: x1.5 XP (+ all the loot)
	ThanksXP = 20, -- the helped player's thanks (per raider)
	-- 🗿 the Ancient Titan: a world boss the whole server fights by day.
	-- Its health grows with the players online and their levels; everyone
	-- who did at least MinShare of the damage gets the reward (more for
	-- more damage, +50% for the top fighter).
	Titan = {
		Every = 900, -- seconds between titans (by day only)
		FirstAfter = 300, -- after a server starts
		Lasts = 280, -- it goes back to sleep if nobody beats it
		MinDayLeft = 200, -- only wakes when this much daylight is left
		MinLevel = 6, -- someone online must be this level
		BaseHP = 5000,
		HPPerPlayer = 3500,
		HPPerLevel = 0.05, -- x(1 + 5% per average level)
		MinShare = 0.03,
		Reward = { Gold = 25, Diamond = 4, Obsidian = 3 },
		XP = 500,
		TopBonus = 0.5,
	},
	-- 🏗️ village projects: one goal everyone on the server fills together;
	-- when it's done, every helper gets a reward. Then the next one starts.
	Projects = {
		{ Id = "Lumber", Event = "Gather:Wood", Text = "Together: chop %d wood", Goal = 2500 },
		{ Id = "Quarry", Event = "Gather:Stone", Text = "Together: mine %d stone", Goal = 2000 },
		{ Id = "Ironworks", Event = "Gather:Iron", Text = "Together: mine %d iron", Goal = 500 },
		{ Id = "Watch", Event = "KillRaider", Text = "Together: defeat %d raiders", Goal = 120 },
		{ Id = "Hunt", Event = "KillAnimal", Text = "Together: hunt %d animals", Goal = 60 },
		{ Id = "Workshop", Event = "Craft", Text = "Together: craft %d things", Goal = 80 },
	},
	ProjectPerPlayer = 0.5, -- the goal grows x(1 + 0.5 per extra player online)
	ProjectReward = { Gold = 10, Diamond = 2 },
	ProjectXP = 300,
	ProjectBreak = 90, -- seconds between projects
	ProjectMinShare = 0.03, -- do at least 3% of the goal to get the reward
}

-- 📦 supply drops and camps
Config.Events = {
	SupplyDrop = {
		AtDayShare = 0.45,
		Zones = { 2, 3, 4 },
		OpenSeconds = 3,
		Loot = {
			[2] = { Wood = 30, Stone = 30, Iron = 12, Leather = 4 },
			[3] = { Iron = 20, Gold = 12, Leather = 6 },
			[4] = { Gold = 20, Diamond = 4 },
		},
		Guards = { [3] = { "Scout", "Archer" }, [4] = { "Shield", "Archer", "Scout" } },
	},
}

---------------------------------------------------------------------------
-- 🗺️ places to explore (angle in degrees from north, distance from the middle)
---------------------------------------------------------------------------
Config.POIs = {
	{
		Id = "FishingHut",
		Name = "Fishing Hut",
		Icon = "🎣",
		Kind = "Pond",
		Angle = 40,
		Distance = 290,
		Loot = { Berries = 8, RawMeat = 3, Wood = 10 },
	},
	{
		Id = "Watchtower",
		Name = "Old Watchtower",
		Icon = "🗼",
		Kind = "Tower",
		Angle = 255,
		Distance = 270,
		Loot = { Wood = 15, Stone = 10, Leather = 2 },
		Guards = { "Scout", "Scout" },
	},
	{
		Id = "Cabin",
		Name = "Abandoned Cabin",
		Icon = "🏚️",
		Kind = "Cabin",
		Angle = 160,
		Distance = 470,
		Loot = { Wood = 20, Leather = 4, Iron = 6 },
		Guards = { "Scout", "Archer" },
	},
	{
		Id = "OldMine",
		Name = "Old Mine",
		Icon = "⛏️",
		Kind = "Mine",
		Angle = 295,
		Distance = 500,
		Loot = { Iron = 14, Stone = 20 },
		Nodes = { "Iron", 10 },
		Guards = { "Scout", "Brute" },
	},
	{
		Id = "CampEast",
		Name = "Bandit Camp",
		Icon = "🏴",
		Kind = "Camp",
		Angle = 100,
		Distance = 665,
		Loot = { Gold = 10, Iron = 10, Leather = 4 },
		Guards = { "Scout", "Scout", "Archer" },
	},
	{
		Id = "CampWest",
		Name = "Bandit Camp",
		Icon = "🏴",
		Kind = "Camp",
		Angle = 230,
		Distance = 680,
		Loot = { Gold = 10, Iron = 10, Leather = 4 },
		Guards = { "Scout", "Archer", "Brute" },
	},
	{
		Id = "Ruins",
		Name = "Ancient Ruins",
		Icon = "🏛️",
		Kind = "Ruins",
		Angle = 335,
		Distance = 650,
		Loot = { Gold = 14, Stone = 30 },
		Blessing = "Might",
	},
	{
		Id = "CrystalCave",
		Name = "Crystal Cave",
		Icon = "💠",
		Kind = "Cave",
		Angle = 20,
		Distance = 860,
		Loot = { Diamond = 4, Gold = 10 },
		Nodes = { "Diamond", 8 },
	},
	{
		Id = "Outpost",
		Name = "Frost Outpost",
		Icon = "🏰",
		Kind = "Camp",
		Angle = 200,
		Distance = 850,
		Loot = { Diamond = 5, Gold = 15 },
		Guards = { "Shield", "Archer", "Brute", "Scout" },
		Elite = true,
	},
	{
		Id = "EmberForge",
		Name = "Ember Forge",
		Icon = "🌋",
		Kind = "Forge",
		Angle = 110,
		Distance = 1045,
		Loot = { Obsidian = 6, Diamond = 4, Gold = 20 },
		Guards = { "Ravager", "Ravager", "Torcher", "Shield" },
		Elite = true,
	},
}
Config.ChestOpenSeconds = 2

---------------------------------------------------------------------------
-- 🧑‍🤝‍🧑 villagers the bandits locked up: beat the guards, open the cage,
-- and they come to live at your home (one of each, kept forever)
--   Produce = goods every `Every` seconds (also while you're away)
--   Tower = they shoot raiders from your porch    Heal = heart fire hp/s
---------------------------------------------------------------------------
Config.VillagerOrder = { "Lumberjack", "Farmer", "Miner", "Archer", "Healer", "Knight", "Smith" }
Config.Villagers = {
	Lumberjack = {
		Name = "Lumberjack",
		Icon = "🪓",
		POI = "Watchtower",
		Level = 1,
		Produce = { Wood = 5 },
		Every = 60,
		Desc = "Chops 5 wood every minute.",
		Shirt = Color3.fromRGB(190, 60, 50),
	},
	Farmer = {
		Name = "Farmer",
		Icon = "👨‍🌾",
		POI = "Cabin",
		Level = 3,
		Produce = { Berries = 3, RawMeat = 1 },
		Every = 60,
		Desc = "Brings berries and meat every minute.",
		Shirt = Color3.fromRGB(90, 150, 70),
	},
	Miner = {
		Name = "Miner",
		Icon = "⛏️",
		POI = "OldMine",
		Level = 4,
		Produce = { Stone = 4, Iron = 1 },
		Every = 60,
		Desc = "Digs stone and iron every minute.",
		Shirt = Color3.fromRGB(110, 110, 120),
	},
	Archer = {
		Name = "Archer",
		Icon = "🏹",
		POI = "CampEast",
		Level = 6,
		Tower = { Range = 46, Damage = 14, Every = 1.1, Shot = "Arrow" },
		Desc = "Shoots raiders from your porch.",
		Shirt = Color3.fromRGB(60, 110, 60),
	},
	Healer = {
		Name = "Healer",
		Icon = "💗",
		POI = "CampWest",
		Level = 8,
		Heal = 3,
		HomeRegen = 3,
		Desc = "Heals your heart fire (and you at home).",
		Shirt = Color3.fromRGB(230, 120, 170),
	},
	Knight = {
		Name = "Knight",
		Icon = "🛡️",
		POI = "Outpost",
		Level = 12,
		Tower = { Range = 32, Damage = 36, Every = 1.3, Shot = "Arrow" },
		Desc = "Throws heavy spears at raiders.",
		Shirt = Color3.fromRGB(170, 175, 190),
	},
	Smith = {
		Name = "Smith",
		Icon = "⚒️",
		POI = "EmberForge",
		Level = 28,
		Produce = { Obsidian = 1, IronBar = 2 },
		Every = 180,
		Desc = "Forges obsidian and iron bars at your home.",
		Shirt = Color3.fromRGB(150, 70, 40),
	},
}
Config.VillagerXP = 120 -- for each rescue
Config.PondsExtra = { { 150, 250 }, { 300, 230 } } -- more ponds in the woods: { angle, distance }

---------------------------------------------------------------------------
-- 🎓 the first day (one step at a time, an arrow shows where)
---------------------------------------------------------------------------
Config.Tutorial = {
	Steps = {
		{ Id = "Wood", Text = "Chop a tree: get %d wood", Target = 6, Reward = { Wood = 5 } },
		{ Id = "Stone", Text = "Mine a rock: get %d stone", Target = 6, Reward = { Stone = 5 } },
		{ Id = "Workbench", Text = "Build a Workbench at home (🏠 Build)", Target = 1, Reward = { Wood = 10 } },
		{ Id = "StoneAxe", Text = "Craft a Stone Axe (📖 Craft)", Target = 1, Reward = { Stone = 8 } },
		{ Id = "Walls", Text = "Build %d walls around your heart", Target = 4, Reward = { Wood = 15 } },
		{ Id = "Tower", Text = "Build an Arrow Tower", Target = 1, Reward = { Stone = 10 } },
		{ Id = "Eat", Text = "Pick berries and eat one", Target = 1, Reward = { Berries = 3 } },
		{ Id = "Night", Text = "Survive the night!", Target = 1, Reward = { Iron = 3 } },
	},
	XP = 25, -- per step
}

---------------------------------------------------------------------------
-- 🔊 sounds and music (Roblox built-ins + Roblox-licensed Creator Store)
---------------------------------------------------------------------------
-- 🔊 sounds: Roblox's own audio library (ProSoundEffects SFX + APM music,
-- free to use in any experience). Several Ids = a random pick each time.
local function ids(...)
	local list = {}
	for _, id in { ... } do
		table.insert(list, "rbxassetid://" .. id)
	end
	return list
end
Config.Sounds = {
	UI = { Ids = ids(9119717523), Volume = 0.35, Pitch = 1.15, Variance = 0.05 },
	Swing = { Ids = ids(9120972321), Volume = 0.3, Pitch = 1.1, Variance = 0.12 },
	Chop = { Ids = ids(9120808574, 9120811299, 9120809592), Volume = 0.55, Pitch = 1, Variance = 0.1 },
	HitStone = { Ids = ids(9125869504, 9125869495, 9125869138), Volume = 0.5, Pitch = 1, Variance = 0.12 },
	HitMetal = { Ids = ids(9119072660, 9119072674), Volume = 0.3, Pitch = 1.25, Variance = 0.12 },
	Hit = { Ids = ids(9117969687, 9117969717, 9117969878), Volume = 0.45, Pitch = 1.05, Variance = 0.15 },
	Crit = { Ids = ids(9119747138, 9119747120), Volume = 0.6, Pitch = 1, Variance = 0.08 },
	Kill = { Ids = ids(9116406610, 9125640290), Volume = 0.5, Pitch = 1, Variance = 0.1 },
	Hurt = { Ids = ids(9117970193), Volume = 0.45, Pitch = 0.85, Variance = 0.1 },
	Pickup = { Ids = ids(9126073001, 9126073318), Volume = 0.28, Pitch = 1.1, Variance = 0.08 },
	LevelUp = { Ids = ids(9041812129), Volume = 0.6, Pitch = 1, Variance = 0, Duck = 5 },
	Sparkle = { Ids = ids(9116384485), Volume = 0.5, Pitch = 1, Variance = 0.05 },
	Alarm = { Ids = ids(9114630316), Volume = 0.7, Pitch = 1, Variance = 0, Duck = 3 },
	Roar = { Ids = ids(9113980319, 9113980480), Volume = 0.75, Pitch = 0.9, Variance = 0.08 },
	Boom = { Ids = ids(9114224354), Volume = 0.55, Pitch = 1, Variance = 0.05 },
	Slam = { Ids = ids(9118617342), Volume = 0.75, Pitch = 0.85, Variance = 0.05 },
	Build = { Ids = ids(9114756916, 9114755635, 9114756004), Volume = 0.5, Pitch = 1, Variance = 0.08 },
	Craft = { Ids = ids(9116394545, 9116394876), Volume = 0.45, Pitch = 1, Variance = 0.05 },
	Error = { Ids = ids(9113085764), Volume = 0.18, Pitch = 1.6, Variance = 0 },
	Open = { Ids = ids(9113537815), Volume = 0.3, Pitch = 1.15, Variance = 0.04 },
	Close = { Ids = ids(9113537815), Volume = 0.2, Pitch = 0.85, Variance = 0.03 },
	Eat = { Ids = ids(9113263649), Volume = 0.45, Pitch = 0.9, Variance = 0.1 },
	Drink = { Ids = ids(9126229255), Volume = 0.35, Pitch = 1.3, Variance = 0.08 },
	Reward = { Ids = ids(9113849492, 9113849445), Volume = 0.5, Pitch = 1, Variance = 0.05 },
	Fanfare = { Ids = ids(1844584698), Volume = 0.55, Pitch = 1, Variance = 0, Duck = 4.5 },
	Victory = { Ids = ids(1836473422), Volume = 0.6, Pitch = 1, Variance = 0, Duck = 9 },
	Cheer = { Ids = ids(9120974911), Volume = 0.35, Pitch = 1, Variance = 0, Duck = 4 },
	Whoosh = { Ids = ids(9126229255), Volume = 0.35, Pitch = 1, Variance = 0.08 },
	Rise = { Ids = ids(9125805579), Volume = 0.4, Pitch = 1, Variance = 0 },
	Arrow = { Ids = ids(9126229255), Volume = 0.25, Pitch = 1.8, Variance = 0.1 },
	Coin = { Ids = ids(9113728049), Volume = 0.4, Pitch = 1, Variance = 0.04 },
	Heartbeat = { Ids = ids(9113042060), Volume = 0.55, Pitch = 0.7, Variance = 0 },
}

-- 🎵 music for every moment (Ambience picks: boss > titan > raid > quiet
-- night > dusk > Ember Wastes > home > day)
Config.Music = {
	Day = "rbxassetid://9047876673", -- Happy Adventure
	Home = "rbxassetid://9043887091", -- Lo-fi Chill A
	Dusk = "rbxassetid://1837467266", -- Sneaky Ghost
	Night = "rbxassetid://1838617399", -- Drums Of War (raiders are coming)
	Calm = "rbxassetid://1838643463", -- Enigmatic Tension (a quiet night)
	Boss = "rbxassetid://1845092181", -- Meltdown
	Titan = "rbxassetid://135791338543784", -- Chaos In The Sky
	Ember = "rbxassetid://1836031777", -- Volcano
	Volume = 0.3,
}

-- 🌲 ambient loops under the music (birds by day, crickets by night, a
-- crackling fire at home, a rumbling furnace in the Ember Wastes)
Config.AmbientLoops = {
	Day = { Id = "rbxassetid://9116971178", Volume = 0.22 },
	Night = { Id = "rbxassetid://9112764546", Volume = 0.25 },
	Home = { Id = "rbxassetid://9112780438", Volume = 0.2 },
	Ember = { Id = "rbxassetid://9112780438", Volume = 0.35, Pitch = 0.55 },
}

-- 🎨 free Creator Store art (in the owner's inventory, loaded by ArtService
-- at server start; simple part shapes stay if a pack can't load)
Config.Art = {
	Packs = {
		{ Id = 79689531752352, Kind = "Yasu" }, -- Yasu's Stylized Tree Pack (trees + bushes)
		{ Id = 2128776869, Kind = "Rock" }, -- Low Poly Rock Pack by FracturedSkies
		{ Id = 4740062139, Kind = "Crystal" }, -- Crystal by fujicre (tinted)
		{ Id = 157006174, Kind = "Cluster" }, -- Awesome Crystal Cluster Mesh by XenoSynthesis
		{ Id = 13411585468, Kind = "Mushroom" }, -- Low-Poly Mushroom V2 by DinosaurioLOCOOvd0s
		{ Id = 1353190583, Kind = "Flower" }, -- Low Poly Flower Bush by Catmen126
		{ Id = 14720410685, Kind = "Bush" }, -- Low poly big bush by Tanakob12345
		{ Id = 6447246239, Kind = "Grass" }, -- Low-Poly Grass by NotMEGA
		-- village & camp props (Optional: they show up once the owner has "Get" them
		-- on the Creator Store; until then the simple shapes stay)
		{ Id = 4845879207, Kind = "Fence", Optional = true }, -- Low-Poly Fence by Catherine858
		{ Id = 10829472497, Kind = "Firepit", Optional = true }, -- Low-Poly Firepit by doctorpepper129
		{ Id = 84393704354370, Kind = "Tent", Optional = true }, -- Low Poly Camping Tent by KoralCatcher39
		{ Id = 8990192177, Kind = "Lantern", Optional = true }, -- Low poly Street Lantern by I4supraa
		{ Id = 4886540151, Kind = "Well", Optional = true }, -- Low Poly Well by sweetgun22
		{ Id = 1486589794, Kind = "House", Optional = true }, -- Medieval House by detonador665
		{ Id = 85080183467284, Kind = "Wagon", Optional = true }, -- wagon by smoud2
		{ Id = 1232603902, Kind = "Watchtower", Optional = true }, -- Forest Tower by Armeraivis
	},
	TreeColors = {
		Color3.fromRGB(96, 170, 70),
		Color3.fromRGB(120, 190, 80),
		Color3.fromRGB(70, 145, 75),
		Color3.fromRGB(150, 200, 90),
		Color3.fromRGB(255, 160, 200),
		Color3.fromRGB(255, 170, 80),
		Color3.fromRGB(170, 130, 255),
		Color3.fromRGB(110, 220, 230),
	},
	CandyShare = 0.2,
	Credits = "🎨 Art: Yasu's Stylized Tree Pack (mvyasu) • Low Poly Rock Pack (FracturedSkies) • Crystal (fujicre) • Crystal Cluster (XenoSynthesis) • Mushroom (DinosaurioLOCOOvd0s) • Flower Bush (Catmen126) • Bush (Tanakob12345) • Grass (NotMEGA) • Fence (Catherine858) • Firepit (doctorpepper129) • Tent (KoralCatcher39) • Lantern (I4supraa) • Well (sweetgun22) • Medieval House (detonador665) • Wagon (smoud2) • Forest Tower (Armeraivis)",
}

Config.Analytics = { Enabled = true }

return Config
