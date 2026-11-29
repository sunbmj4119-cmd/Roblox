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

local OFFLINE_CAP = 3600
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
function Automation:Run(player: Player, seconds: number, silent: boolean?)
	local made = {}
	local mine = progress[player]
	if not mine then
		mine = {}
		progress[player] = mine
	end
	for _, record in producers(player) do
		local def = record.Def
		local uid = record.Entry.Uid
		mine[uid] = (mine[uid] or 0) + seconds
		local cycles = math.floor(mine[uid] / def.Every)
		if cycles > 0 then
			mine[uid] -= cycles * def.Every
			if def.Produce then
				for item, n in def.Produce do
					made[item] = (made[item] or 0) + n * cycles
				end
			elseif def.Convert then
				local have = Services.InventoryService:Count(player, def.Convert.From)
				local count = math.min(have, cycles)
				if count > 0 and Services.InventoryService:Take(player, def.Convert.From, count) then
					made[def.Convert.To] = (made[def.Convert.To] or 0) + count
				end
			end
			if not silent and record.Model then
				Net:Send(player, "Produced", record.Model, def.Produce or { [def.Convert.To] = 1 })
			end
		end
	end
	-- 🧑‍🌾 villagers work too (keys "V_<id>" so they never clash with structure uids)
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
		Services.InventoryService:Add(player, item, n, true)
	end
	return made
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
			local away = if last > 0 then math.clamp(os.time() - last, 0, OFFLINE_CAP) else 0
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
