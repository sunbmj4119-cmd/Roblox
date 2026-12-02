--[[
	RaidService: ☀️ day -> 🌇 dusk -> 🌙 night -> 🌅 dawn (docs/NIGHT_RAID.md §1, §7, §8).

	At night every player who is ready (finished the first steps) gets their
	own raid: raiders walk out of the wild at THEIR base. How many and which
	depends on your level and the nights you survived; every 5th night is a
	👑 boss night, sometimes a 🩸 blood moon makes everyone's night harder
	(and the loot double). If your 🔥 hearth goes out the raid is lost: food
	and some materials are taken and your base gets hurt. Survive till dawn:
	loot + XP, one more night on your record.
	By day: 📦 a supply drop falls somewhere far; bandit camps get new guards.
]]
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Raid = {}
local Services
local Data
local Base
local Enemy

local DAY = Config.Day
local RAIDS = Config.Raids
local rng = Random.new()

local phase = "Day" -- Day | Dusk | Night | Dawn
local phaseEnds = 0
local dayNumber = 1
local bloodMoon = false
local supplyDone = false
local raids = {} -- [player] = { Waves = { {At, Kinds} }, Spawned, Alive, Lost, Boss, Total, Killed }

local CLOCK = { Day = { 7, 17 }, Dusk = { 17, 19 }, Night = { 19, 29 }, Dawn = { 29, 31 } }

local function now(): number
	return workspace:GetServerTimeNow()
end

local function publish()
	workspace:SetAttribute("Phase", phase)
	workspace:SetAttribute("PhaseEnds", phaseEnds)
	workspace:SetAttribute("DayNumber", dayNumber)
	workspace:SetAttribute("BloodMoon", bloodMoon)
end

local function lightFor(name: string, seconds: number)
	local range = CLOCK[name]
	Lighting.ClockTime = range[1] % 24
	local target = range[2]
	local value = Instance.new("NumberValue")
	value.Value = range[1]
	value.Changed:Connect(function(v)
		Lighting.ClockTime = v % 24
	end)
	local tween = TweenService:Create(value, TweenInfo.new(math.max(1, seconds), Enum.EasingStyle.Linear), { Value = target })
	tween.Completed:Connect(function()
		value:Destroy()
	end)
	tween:Play()
	-- (ambient light, fog and colour per phase are set by each client: Controllers/Mood)
end

function Raid:Phase(): string
	return phase
end

function Raid:LootMult(): number
	return if bloodMoon then RAIDS.BloodMoon.Loot else 1
end

function Raid:IsRaided(player: Player): boolean
	return raids[player] ~= nil and not raids[player].Lost
end

---------------------------------------------------------------------------
-- building a raid
---------------------------------------------------------------------------
local function eligible(player: Player, data): boolean
	if not Base:PlotOf(player) then
		return false
	end
	return data.Tutorial.Done or data.Tutorial.Step >= RAIDS.EligibleStep or data.Level >= 3
end

-- what comes tonight: { kind, ... } for this player
function Raid:Compose(level: number, nights: number, boss: boolean): { string }
	local budget = Util.RaidBudget(Config, level, nights)
	if bloodMoon and nights > 0 then
		budget = math.floor(budget * RAIDS.BloodMoon.Budget)
	end
	local list = {}
	if boss then
		table.insert(list, "Warlord")
		budget = math.max(2, budget - Config.Enemies.Warlord.Cost)
	end
	local pool = {}
	for _, kind in Config.RaiderOrder do
		local def = Config.Enemies[kind]
		if def.Level <= level then
			table.insert(pool, kind)
		end
	end
	if #pool == 0 then
		pool = { "Scout" }
	end
	if nights <= 0 then
		pool = { "Scout" }
	end
	local guard = 0
	while budget > 0 and guard < 200 do
		guard += 1
		local kind = pool[rng:NextInteger(1, #pool)]
		local cost = Config.Enemies[kind].Cost
		if cost <= budget then
			table.insert(list, kind)
			budget -= cost
		elseif budget < 1 then
			break
		elseif cost > budget and #pool > 0 then
			-- (fill the rest with cheap ones)
			local cheapest = "Scout"
			table.insert(list, cheapest)
			budget -= Config.Enemies[cheapest].Cost
		end
	end
	return list
end

local function spawnPoint(player: Player, index: number, count: number): Vector3?
	local plot = Base:PlotOf(player)
	if not plot then
		return nil
	end
	local outward = plot.CFrame.LookVector
	local base = Vector3.new(plot.CFrame.Position.X, 0, plot.CFrame.Position.Z)
	local spread = RAIDS.SpawnSpread
	local angle = if count > 1 then -spread + 2 * spread * (index - 1) / (count - 1) else 0
	angle += rng:NextNumber(-0.1, 0.1)
	local dir = CFrame.Angles(0, angle, 0):VectorToWorldSpace(outward)
	return base + Vector3.new(dir.X, 0, dir.Z).Unit * (RAIDS.SpawnDistance + rng:NextNumber(-6, 6))
end

local function spawnWave(player: Player, _raid, kinds)
	local data = Data:Get(player)
	if not data then
		return
	end
	local hpMult = 1 + RAIDS.HPPerLevel * (data.Level - 1)
	local damageMult = 1 + (RAIDS.DamagePerLevel or 0) * (data.Level - 1)
	local eliteChance = math.min(RAIDS.EliteMax or 1, RAIDS.EliteChancePerLevel * data.Level)
	for i, kind in kinds do
		if Enemy:Count(function(r)
			return r.Mode == "Raid"
		end) >= RAIDS.ServerCap then
			-- (too many in the server: the rest come stronger instead)
			hpMult *= 1.15
			continue
		end
		local spot = spawnPoint(player, i, #kinds)
		if spot then
			local def = Config.Enemies[kind]
			local record = Enemy:Spawn(kind, spot, {
				Mode = "Raid",
				Owner = player,
				HPMult = hpMult,
				DamageMult = damageMult,
				Elite = not def.Boss and rng:NextNumber() < eliteChance,
			})
			if record then
				record.HPMult = hpMult
				Raid:CountRaider(player, record)
			end
		end
	end
end

function Raid:CountRaider(player: Player, record)
	local raid = raids[player]
	if raid and record then
		raid.Total += 1
		raid.Alive[record] = true
	end
end

function Raid:StartRaid(player: Player, forcedKinds: { string }?)
	local data = Data:Get(player)
	if not data then
		return nil
	end
	local boss = data.Nights > 0 and (data.Nights + 1) % RAIDS.BossEvery == 0
	local kinds = forcedKinds or self:Compose(data.Level, data.Nights, boss)
	local waves = {}
	local count = #RAIDS.Waves
	for i = 1, count do
		waves[i] = { At = RAIDS.Waves[i], Kinds = {} }
	end
	for i, kind in kinds do
		local wave = if kind == "Warlord" then count else ((i - 1) % count) + 1
		table.insert(waves[wave].Kinds, kind)
	end
	local raid = { Waves = waves, Started = os.clock(), Alive = {}, Total = 0, Killed = 0, Lost = false, Boss = boss }
	raids[player] = raid
	local plot = Base:PlotOf(player)
	if plot then
		plot.HelpCalled = nil -- (a new night: neighbours can be called again)
	end
	-- the first wave right away
	spawnWave(player, raid, waves[1].Kinds)
	waves[1].Done = true
	Net:Send(player, "RaidStart", #kinds, boss, bloodMoon)
	if boss then
		Net:Notify(player, "👑 BOSS NIGHT! The Bandit Warlord is coming for your base!", Color3.fromRGB(255, 90, 80))
		-- 🤝 everyone else can come and fight the warlord too
		Net:Announce("👑 The Bandit Warlord is attacking %s's base - go help!", Color3.fromRGB(255, 120, 90), player.DisplayName)
		if plot then
			Net:Broadcast("HelpCall", player.UserId, player.DisplayName, plot.Index, 1)
		end
	end
	return raid
end

function Raid:OnRaiderDied(record)
	if record.Mode ~= "Raid" or not record.Owner then
		return
	end
	local raid = raids[record.Owner]
	if raid and raid.Alive[record] then
		raid.Alive[record] = nil
		raid.Killed += 1
		Net:Send(record.Owner, "RaidProgress", raid.Killed, raid.Total)
	end
end

-- 💔 the hearth went out
function Raid:HearthOut(player: Player)
	local raid = raids[player]
	local data = Data:Get(player)
	if not raid or raid.Lost or not data then
		return
	end
	raid.Lost = true
	data.Stats.RaidsLost += 1
	local taken = {}
	for id, def in Config.Items do
		local share = if def.Kind == "Food"
			then RAIDS.LossFood
			elseif id == "Wood" or id == "Stone" or id == "Iron" or id == "Gold" then RAIDS.LossMaterials
			else 0
		local n = math.floor(Util.Count(data, id) * share)
		if n > 0 then
			data.Items[id] -= n
			taken[id] = n
		end
	end
	Base:RaidDamage(player, RAIDS.LossStructures)
	Enemy:EndRaid(player)
	Data:MarkDirty(player)
	Net:Send(player, "RaidLost", taken)
	Net:Notify(player, "💔 Your heart fire went out - the raiders took some of your things!", Color3.fromRGB(255, 90, 90))
end

local function finishRaid(player: Player)
	local raid = raids[player]
	raids[player] = nil
	local data = Data:Get(player)
	if not raid or not data then
		return
	end
	Enemy:EndRaid(player)
	if raid.Lost then
		Base:SetHearth(player, RAIDS.HearthAfterLoss)
		return
	end
	data.Nights += 1
	data.BestNight = math.max(data.BestNight, data.Nights)
	if Services.LeaderboardService then
		pcall(Services.LeaderboardService.Submit, Services.LeaderboardService, player)
	end
	local mult = (1 + data.Level / 5) * (if bloodMoon then RAIDS.BloodMoon.Loot else 1)
	Services.InventoryService:Give(player, RAIDS.WinLoot, mult)
	Services.ProgressionService:AddXP(player, RAIDS.WinXP + RAIDS.WinXPPerLevel * data.Level)
	Services.ProgressionService:Tutorial(player, "Night", 1)
	if Services.DailyService then
		Services.DailyService.Report(player, "Night", 1)
	end
	Base:RefreshSign(player)
	Net:Send(player, "RaidWon", data.Nights, raid.Killed, raid.Boss)
	Net:Notify(player, "🌅 You survived night %d! (%d raiders beaten)", Color3.fromRGB(255, 220, 120), data.Nights, raid.Killed)
	Data:MarkDirty(player)
end

---------------------------------------------------------------------------
-- the cycle
---------------------------------------------------------------------------
local function setPhase(name: string, seconds: number)
	phase = name
	phaseEnds = now() + seconds
	lightFor(name, seconds)
	publish()
	Net:Broadcast("Phase", name, phaseEnds, dayNumber, bloodMoon)
end

local function startDay(seconds: number?)
	supplyDone = false
	setPhase("Day", seconds or DAY.DaySeconds)
	pcall(Enemy.RefreshCamps, Enemy)
end

local function startDusk()
	bloodMoon = dayNumber >= RAIDS.BloodMoon.FromNight and rng:NextNumber() < RAIDS.BloodMoon.Chance
	setPhase("Dusk", DAY.DuskSeconds)
	if bloodMoon then
		Net:Announce("🩸 A BLOOD MOON rises... tonight's raids are fierce - and the loot is doubled!", Color3.fromRGB(255, 80, 80))
	else
		Net:Announce("🌇 The sun is setting - raiders are coming! Get home and defend!", Color3.fromRGB(255, 170, 90))
	end
end

local function startNight()
	setPhase("Night", DAY.NightSeconds)
	for _, player in Data:LoadedPlayers() do
		local data = Data:Get(player)
		if data and typeof(player) == "Instance" and eligible(player, data) then
			local ok, err = pcall(Raid.StartRaid, Raid, player)
			if not ok then
				warn("[Raid] start failed: " .. tostring(err))
			end
		end
	end
end

local function startDawn()
	for player in table.clone(raids) do
		pcall(finishRaid, player)
	end
	setPhase("Dawn", DAY.DawnSeconds)
	dayNumber += 1
end

local function tick()
	local t = now()
	-- later waves
	if phase == "Night" then
		for player, raid in raids do
			if not raid.Lost and player.Parent then
				for _, wave in raid.Waves do
					if not wave.Done and os.clock() - raid.Started >= wave.At then
						wave.Done = true
						spawnWave(player, raid, wave.Kinds)
					end
				end
			elseif not player.Parent then
				raids[player] = nil
			end
		end
	end
	-- 📦 the supply drop in the middle of the day
	if phase == "Day" and not supplyDone then
		local total = DAY.DaySeconds
		if t >= phaseEnds - total * (1 - Config.Events.SupplyDrop.AtDayShare) then
			supplyDone = true
			pcall(Services.ResourceService.SpawnSupply, Services.ResourceService)
		end
	end
	if t < phaseEnds then
		return
	end
	if phase == "Day" then
		startDusk()
	elseif phase == "Dusk" then
		startNight()
	elseif phase == "Night" then
		startDawn()
	else
		startDay()
	end
end

---------------------------------------------------------------------------
-- cloud tests / DEV
function Raid:SkipTo(name: string)
	if name == "Dusk" then
		startDusk()
	elseif name == "Night" then
		startNight()
	elseif name == "Dawn" then
		startDawn()
	else
		startDay()
	end
end

function Raid:RaidForTest(player: Player)
	assert(not RunService:IsRunning(), "test hook used on a live server")
	return raids[player]
end

function Raid:FinishForTest(player: Player)
	assert(not RunService:IsRunning(), "test hook used on a live server")
	finishRaid(player)
end

function Raid:SetBloodMoonForTest(on: boolean)
	assert(not RunService:IsRunning(), "test hook used on a live server")
	bloodMoon = on
end

function Raid:Init(services)
	Services = services
	Data = services.DataService
	Base = services.BaseService
	Enemy = services.EnemyService
end

function Raid:Start()
	startDay(DAY.FirstDaySeconds)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(tick)
			if not ok then
				warn("[Raid] tick: " .. tostring(err))
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		if raids[player] then
			Enemy:EndRaid(player)
			raids[player] = nil
		end
	end)
	-- a sync for late joiners
	Data:OnLoaded(function(player)
		task.delay(2, function()
			if player.Parent then
				Net:Send(player, "Phase", phase, phaseEnds, dayNumber, bloodMoon)
			end
		end)
	end)
end

return Raid
