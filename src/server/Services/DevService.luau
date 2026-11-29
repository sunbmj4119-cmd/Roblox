--[[
	DevService: owner test commands (DEV buttons; Studio, or the owner while
	Config.OwnerTestMode is on). Every command is checked here again.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Dev = {}
local Services
local Data

local COMMANDS = {}

COMMANDS.Give = function(player)
	Services.InventoryService:Give(
		player,
		{ Wood = 200, Stone = 200, Iron = 60, Gold = 30, Diamond = 10, Leather = 20, RawMeat = 5, Berries = 10, Water = 10 }
	)
end

COMMANDS.Level = function(player)
	local data = Data:Get(player)
	if data then
		for _ = 1, 3 do
			Services.ProgressionService:AddXP(player, Util.XPForLevel(Config, data.Level))
		end
	end
end

COMMANDS.Night = function()
	Services.RaidService:SkipTo("Dusk")
end

COMMANDS.Day = function()
	Services.RaidService:SkipTo("Day")
end

COMMANDS.Boss = function(player)
	Services.RaidService:StartRaid(player, { "Warlord", "Scout", "Archer" })
end

COMMANDS.Raid = function(player)
	local data = Data:Get(player)
	if data then
		Services.RaidService:StartRaid(player)
	end
end

COMMANDS.Supply = function()
	Services.ResourceService:SpawnSupply()
end

COMMANDS.Heal = function(player)
	local data = Data:Get(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if data then
		data.Hunger, data.Thirst = 100, 100
		Data:MarkDirty(player)
	end
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
	end
end

COMMANDS.Skip = function(player)
	local data = Data:Get(player)
	if data then
		data.Tutorial.Done = true
		data.Tutorial.Step = #Config.Tutorial.Steps + 1
		Data:MarkDirty(player)
	end
end

function Dev:Init(services)
	Services = services
	Data = services.DataService
end

function Dev:Start()
	Net:On("Dev", 0.3, function(player, command)
		if not Util.CanTest(Config, player) then
			return
		end
		local fn = type(command) == "string" and COMMANDS[command]
		if fn then
			local ok, err = pcall(fn, player)
			Net:Notify(player, if ok then "🛠 " .. command else "🛠 failed: " .. tostring(err), Color3.fromRGB(180, 180, 200))
		end
	end)
end

Dev.Commands = { "Give", "Level", "Night", "Day", "Raid", "Boss", "Supply", "Heal", "Skip" }

return Dev
