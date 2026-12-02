--[[
	AutomationService: 🤖 things that work for you (Config.Structures[].Produce / .Convert).

	  Water Barrel, Berry Garden, Gather Bot, Auto Drill, Water Pump: add their
	  goods to your bag every `Every` seconds while you're in the game.
	  Auto Cooker: turns your raw meat into cooked meat by itself.
	While you're away they keep working for up to an hour (collected when
	you come back).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Automation = {}
local Services
local Data
local Base

local progress = {} -- [player] = { [uid] = seconds collected }

local function producers(player: Player)
	local plot = Base:PlotOf(player)
	if not plot then
		return {}
	end
	return Base:Records(plot, function(record)
		return record.Def.Produce ~= nil or record.Def.Convert ~= nil
	end)
end

-- run every machine for `seconds`; returns { item = amount } made
--   Produce machines make goods out of nothing (x their type's level),
--   Convert machines take inputs from your bag and turn them into refined
--   goods - as many batches as the inputs allow (x their type's level).
--   The 🏭 Fast Factory pass doubles the time everything works.
function Automation:Run(player: Player, seconds: number, silent: boolean?)
	local data = Data:Get(player)
	local made = {}
	local mine = progress[player]
	if not mine then
		mine = {}
		progress[player] = mine
	end
	if Util.HasPass(data, "FastFactory") then
		seconds *= 2
	end
	local inventory = Services.InventoryService
	for _, record in producers(player) do
		local def = record.Def
		local uid = record.Entry.Uid
		mine[uid] = (mine[uid] or 0) + seconds
		local cycles = math.floor(mine[uid] / def.Every)
		if cycles > 0 then
			mine[uid] -= cycles * def.Every
			local mult = Util.MachineMult(Config, Util.MachineLevel(data, record.Entry.Id))
			local out = {}
			if def.Produce then
				for item, n in def.Produce do
					out[item] = math.floor(n * cycles * mult + 0.5)
				end
			elseif def.Convert then
				-- batches: what the level allows, limited by what's in the bag
				local batches = math.floor(cycles * mult + 0.5)
				for item, n in def.Convert.From do
					batches = math.min(batches, math.floor(inventory:Count(player, item) / n))
				end
				if batches > 0 then
					local take = {}
					for item, n in def.Convert.From do
						take[item] = n * batches
					end
					if inventory:Pay(player, take) then
						for item, n in def.Convert.To do
							out[item] = n * batches
						end
					end
				end
			end
			local any = false
			for item, n in out do
				if n > 0 then
					made[item] = (made[item] or 0) + n
					any = true
				end
			end
			if any and not silent and record.Model then
				Net:Send(player, "Produced", record.Model, out)
			end
		end
	end
	-- 👨‍🌾 villagers work too (keys "V_<id>" so they never clash with structure uids)
	if Services.VillagerService then
		for _, worker in Services.VillagerService:Production(player) do
			local key = "V_" .. worker.Id
			mine[key] = (mine[key] or 0) + seconds
			local cycles = math.floor(mine[key] / worker.Every)
			if cycles > 0 then
				mine[key] -= cycles * worker.Every
				for item, n in worker.Produce do
					made[item] = (made[item] or 0) + n * cycles
				end
			end
		end
	end
	for item, n in made do
		if n > 0 then
			inventory:Add(player, item, n, true)
		end
	end
	if data and next(made) then
		data.Stats.Produced = (data.Stats.Produced or 0) + 1
	end
	return made
end

-- ⬆️ upgrade a machine type (all of that kind you own get better)
function Automation:Upgrade(player: Player, id: string): (boolean, string?, any)
	local data = Data:Get(player)
	local def = type(id) == "string" and Config.Structures[id]
	if not data or not Util.IsUpgradable(def) then
		return false, "You can't upgrade that."
	end
	local plot = Base:PlotOf(player)
	local owned = plot and #Base:Records(plot, function(record)
		return record.Entry.Id == id
	end) or 0
	if owned == 0 then
		return false, "Build a %s first!", def.Name
	end
	local level = Util.MachineLevel(data, id)
	local cost = Util.MachineUpgradeCost(Config, id, level)
	if not cost then
		return false, "Already maxed out!"
	end
	-- your level opens higher steps
	if level + 1 > Util.UpgradeCap(Config, data) then
		local need = data.Level
		while need < Config.Levels.Max and level + 1 > Util.UpgradeCap(Config, { Level = need }) do
			need += 1
		end
		return false, "Reach level %d to upgrade further!", need
	end
	if not Services.InventoryService:Pay(player, cost) then
		return false, "Not enough materials!"
	end
	data.Factory[id] = level + 1
	if Util.IsDefense(def) then
		Base:RescaleType(player, id, Util.DefenseMult(Config, level), Util.DefenseMult(Config, level + 1))
	end
	Services.ProgressionService:AddXP(player, 15 + level * 5)
	Data:MarkDirty(player)
	Net:Send(player, "MachineUpgraded", id, level + 1)
	return true
end

function Automation:OfflineCap(player: Player): number
	local data = Data:Get(player)
	local hours = if Util.HasPass(data, "NightShift") then 8 else Config.Factory.OfflineHours
	return hours * 3600
end

function Automation:Init(services)
	Services = services
	Data = services.DataService
	Base = services.BaseService
end

function Automation:Start()
	-- welcome back: what your machines made while you were gone
	Data:OnLoaded(function(player, data)
		task.delay(4, function()
			if not player.Parent then
				return
			end
			local last = data.Base.LastOnline or 0
			local away = if last > 0 then math.clamp(os.time() - last, 0, self:OfflineCap(player)) else 0
			if away >= 60 then
				local made = self:Run(player, away, true)
				if next(made) then
					local parts = {}
					for item, n in made do
						table.insert(parts, Config.Items[item].Icon .. " " .. Util.Format(n))
					end
					Net:Notify(
						player,
						"🤖 While you were away your machines made: %s",
						Color3.fromRGB(150, 230, 255),
						table.concat(parts, "  ")
					)
				end
			end
		end)
	end)
	Data:OnLeaving(function(player)
		progress[player] = nil
	end)
	Net:OnRequest("UpgradeMachine", 0.3, function(player, id)
		local ok, message, arg = self:Upgrade(player, id)
		if not ok and message then
			Net:Notify(player, message, Color3.fromRGB(255, 110, 110), arg)
		end
		return ok
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Data:LoadedPlayers() do
				pcall(self.Run, self, player, 5)
			end
		end
	end)
	local _ = RunService
end

return Automation
