--[[
	DefenseService: 🏹 towers shoot, 📌 traps bite (Config.Structures[].Tower / .Trap).

	Every tower fires at the nearest hostile enemy in range (cannons splash,
	the crystal spire's lightning jumps to more raiders). Traps hurt raiders
	standing on them and wear down a little with every bite.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Defense = {}
local Services
local Base
local Enemy
local Data

local STEP = 0.2
local nextShot = {} -- [record] = os.clock()

local function hostile(record): boolean
	if record.Def.Neutral and not Enemy:Provoked(record) then
		return false -- (towers leave calm giants alone)
	end
	return not record.Def.Passive and not record.Dead
end

local function fireFrom(plot, key, origin: Vector3, tower, clock: number, height: number, mult: number?)
	local damage = tower.Damage * (mult or 1)
	if clock < (nextShot[key] or 0) then
		return
	end
	local target = Enemy:Nearest(origin, tower.Range, function(r)
		return hostile(r) and (r.Mode == "Raid" or Base:InPlot(plot, r.Root.Position, tower.Range))
	end)
	if not target then
		return
	end
	nextShot[key] = clock + tower.Every
	local top = origin + Vector3.new(0, height, 0)
	Net:Broadcast("Shot", top, target.Root.Position, tower.Shot)
	if tower.Splash then
		for _, other in Enemy:InRadius(target.Root.Position, tower.Splash, hostile) do
			Enemy:Damage(other, damage, nil, "Tower")
		end
		Net:Broadcast("Explosion", target.Root.Position, tower.Splash)
	elseif tower.Chain then
		local hit = { [target] = true }
		local from = target
		Enemy:Damage(target, damage, nil, "Tower")
		for _ = 2, tower.Chain do
			local nextTarget = Enemy:Nearest(from.Root.Position, 18, function(r)
				return hostile(r) and not hit[r]
			end)
			if not nextTarget then
				break
			end
			hit[nextTarget] = true
			Net:Broadcast("Shot", from.Root.Position, nextTarget.Root.Position, "Lightning")
			Enemy:Damage(nextTarget, damage * 0.7, nil, "Tower")
			from = nextTarget
		end
	else
		Enemy:Damage(target, damage, nil, "Tower")
	end
end

-- 🛡️ the level of this structure's type (+15% damage per level)
local function levelMult(plot, record): number
	local data = plot.Owner and Data:Get(plot.Owner)
	return Util.DefenseMult(Config, Util.MachineLevel(data, record.Entry.Id))
end

local function towerFire(plot, record, clock: number)
	fireFrom(plot, record, Base:RecordPosition(plot, record), record.Def.Tower, clock, 9, levelMult(plot, record))
end

local function trapBite(plot, record)
	local trap = record.Def.Trap
	local center = Base:RecordPosition(plot, record)
	local size = Util.Footprint(record.Def, record.Entry.R)
	local reach = math.max(size.X, size.Y) / 2 + 1
	for _, enemy in
		Enemy:InRadius(center, reach, function(r)
			return hostile(r) and r.Mode == "Raid"
		end)
	do
		Enemy:Damage(enemy, trap.Damage * levelMult(plot, record) * STEP / trap.Every, nil, "Trap")
		Base:DamageStructure(plot, record, 2 * STEP)
	end
end

local function step()
	local clock = os.clock()
	for _, plot in Base:Plots() do
		if plot.Owner then
			for _, record in Base:Records(plot) do
				if record.Def.Tower then
					towerFire(plot, record, clock)
				elseif record.Def.Trap then
					trapBite(plot, record)
				end
			end
			-- 🏹 villager guards on the porch
			if Services.VillagerService then
				for _, guard in Services.VillagerService:Guards(plot) do
					fireFrom(plot, guard.Key, guard.Position, guard.Tower, clock, 4)
				end
			end
		end
	end
end

function Defense:StepForTest()
	assert(not RunService:IsRunning(), "test hook used on a live server")
	for record in nextShot do
		nextShot[record] = 0
	end
	step()
end

function Defense:Init(services)
	Services = services
	Base = services.BaseService
	Enemy = services.EnemyService
	Data = services.DataService
end

function Defense:Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < STEP then
			return
		end
		accumulator = 0
		local ok, err = pcall(step)
		if not ok then
			warn("[Defense] " .. tostring(err))
		end
	end)
	local _ = Services
end

return Defense
