--[[
	CraftingService: 📖 make tools, weapons, armor and food from Config.Items[].Craft
	  { Cost = { Wood = 8, Stone = 12 }, Station = "Workbench", Level = 1 }
	A station recipe needs that station built (not broken) in YOUR base and
	you near it (BaseService:NearStation). The village 🛒 trader swaps
	surplus for rarer materials (Config.Trades) when you stand at the stall.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Crafting = {}
local Services
local Data

local RED = Color3.fromRGB(255, 110, 110)

-- returns ok, message (a format), argument
function Crafting:Craft(player: Player, id: string, times: number?): (boolean, string?, any)
	local data = Data:Get(player)
	local def = type(id) == "string" and Config.Items[id]
	local recipe = def and def.Craft
	if not data or not recipe then
		return false, "You can't craft that."
	end
	if not Util.LevelOk(data, recipe.Level) then
		return false, "Reach level %d first!", recipe.Level
	end
	local gear = def.Kind == "Tool" or def.Kind == "Weapon" or def.Kind == "Armor"
	if gear and Util.Owns(data, id) then
		return false, "You already have it."
	end
	if recipe.Station and not Services.BaseService:NearStation(player, recipe.Station) then
		local station = Config.Stations[recipe.Station]
		return false, "Needs a %s at home - go there!", station and station.Name or recipe.Station
	end
	times = if gear then 1 else math.clamp(math.floor(tonumber(times) or 1), 1, 20)
	local made = 0
	for _ = 1, times do
		if not Services.InventoryService:Pay(player, recipe.Cost) then
			break
		end
		made += 1
	end
	if made == 0 then
		return false, "Not enough materials!"
	end
	if gear then
		Services.InventoryService:Grant(player, id)
	else
		Services.InventoryService:Add(player, id, made * (recipe.Count or 1), true) -- ("Crafted" shows it)
	end
	data.Stats.Crafted += made
	local tier = math.max(def.Tier or 1, recipe.Level or 1)
	Services.ProgressionService:AddXP(player, (5 + tier * 3) * made)
	Services.ProgressionService:Tutorial(player, id, made)
	if Services.DailyService then
		Services.DailyService.Report(player, "Craft", made)
	end
	Services.Analytics:Custom(player, "Craft_" .. id, made)
	Net:Send(player, "Crafted", id, made)
	Data:MarkDirty(player)
	return true, nil
end

function Crafting:Trade(player: Player, tradeId: string): (boolean, string?, any)
	local data = Data:Get(player)
	local trade = nil
	for _, entry in Config.Trades do
		if entry.Id == tradeId then
			trade = entry
		end
	end
	if not data or not trade then
		return false, "Unknown trade."
	end
	if not Util.LevelOk(data, trade.Level) then
		return false, "Reach level %d first!", trade.Level
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = Services.WorldService.TraderPosition
	if not root or not at or Util.FlatDistance(root.Position, at) > 22 then
		return false, "Talk to the trader in the village!"
	end
	if not Services.InventoryService:Pay(player, trade.Give) then
		return false, "Not enough materials!"
	end
	Services.InventoryService:Add(player, trade.Get, trade.Count, true) -- ("Crafted" shows it)
	Net:Send(player, "Crafted", trade.Get, trade.Count)
	return true, nil
end

-- ⚒️ +1 on a weapon / armor / tool you own (no failing: it always works)
function Crafting:Enhance(player: Player, id: string): (boolean, string?, any)
	local data = Data:Get(player)
	local def = type(id) == "string" and Config.Items[id]
	if not data or not def or (def.Kind ~= "Weapon" and def.Kind ~= "Armor" and def.Kind ~= "Tool") then
		return false, "You can't enhance that."
	end
	if def.ToolKind == "Bucket" then
		return false, "You can't enhance that."
	end
	if not Util.Owns(data, id) then
		return false, "You don't have that yet!"
	end
	local level = Util.EnhanceLevel(data, id)
	local cost = Util.EnhanceCost(Config, id, level)
	if not cost then
		return false, "Already maxed out!"
	end
	if level + 1 > Util.EnhanceCap(Config, data) then
		local need = data.Level
		while need < Config.Levels.Max and level + 1 > Util.EnhanceCap(Config, { Level = need }) do
			need += 1
		end
		return false, "Reach level %d to enhance further!", need
	end
	if not Services.InventoryService:Pay(player, cost) then
		return false, "Not enough materials!"
	end
	data.Enhance = data.Enhance or {}
	data.Enhance[id] = level + 1
	Services.ProgressionService:AddXP(player, 20 + level * 10)
	Services.Analytics:Custom(player, "Enhance_" .. id, level + 1)
	if Services.CharacterService and Services.CharacterService.Refresh then
		pcall(Services.CharacterService.Refresh, Services.CharacterService, player)
	end
	Net:Send(player, "Enhanced", id, level + 1)
	Data:MarkDirty(player)
	return true
end

function Crafting:Init(services)
	Services = services
	Data = services.DataService
end

function Crafting:Start()
	Net:OnRequest("Craft", 0.15, function(player, id, times)
		local ok, message, arg = self:Craft(player, id, times)
		if not ok and message then
			Net:Notify(player, message, RED, arg)
		end
		return ok
	end)
	Net:OnRequest("Enhance", 0.25, function(player, id)
		local ok, message, arg = self:Enhance(player, id)
		if not ok and message then
			Net:Notify(player, message, RED, arg)
		end
		return ok
	end)
	Net:OnRequest("Trade", 0.2, function(player, tradeId)
		local ok, message, arg = self:Trade(player, tradeId)
		if not ok and message then
			Net:Notify(player, message, RED, arg)
		end
		return ok
	end)
end

return Crafting
