--[[
	InventoryService: materials / food counts, owned gear, chosen gear.

	  data.Items  = { Wood = 12, Berries = 3, ... }
	  data.Owned  = { StoneAxe = true, ... }   (tools, weapons, armor)
	  data.Equip  = { Melee = "IronSword", Ranged = "WoodBow", Armor = "IronArmor" }
	New players start with a wooden axe, pickaxe and club, a few berries.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Inventory = {}
local Services
local Data

function Inventory:Count(player: Player, id: string): number
	return Util.Count(Data:Get(player), id)
end

-- add n of a material / food (silent = no "+3 🌲" popup)
function Inventory:Add(player: Player, id: string, n: number, silent: boolean?): number
	local data = Data:Get(player)
	if not data or n <= 0 or not Config.Items[id] then
		return 0
	end
	n = math.floor(n)
	data.Items[id] = (data.Items[id] or 0) + n
	Data:MarkDirty(player)
	if not silent then
		Net:Send(player, "ItemGain", id, n)
	end
	return data.Items[id]
end

-- add a whole table { Wood = 3, Stone = 2 } (x mult)
function Inventory:Give(player: Player, items, mult: number?, silent: boolean?)
	for id, n in items or {} do
		local amount = math.floor(n * (mult or 1) + 0.5)
		if amount > 0 then
			self:Add(player, id, amount, silent)
		end
	end
end

function Inventory:Take(player: Player, id: string, n: number): boolean
	local data = Data:Get(player)
	if not data or Util.Count(data, id) < n then
		return false
	end
	data.Items[id] -= n
	Data:MarkDirty(player)
	return true
end

function Inventory:CanPay(player: Player, cost): boolean
	return Util.CanPay(Data:Get(player), cost)
end

-- take a whole cost or nothing
function Inventory:Pay(player: Player, cost): boolean
	local data = Data:Get(player)
	if not data or not Util.CanPay(data, cost) then
		return false
	end
	for id, n in cost or {} do
		data.Items[id] -= n
	end
	Data:MarkDirty(player)
	return true
end

function Inventory:Owns(player: Player, id: string): boolean
	return Util.Owns(Data:Get(player), id)
end

-- a tool / weapon / armor piece is yours for good
function Inventory:Grant(player: Player, id: string)
	local data = Data:Get(player)
	local def = Config.Items[id]
	if not data or not def then
		return
	end
	data.Owned[id] = true
	-- new gear is better: wear / wield it right away
	if def.Kind == "Weapon" then
		data.Equip[def.Slot] = nil
	elseif def.Kind == "Armor" then
		data.Equip.Armor = nil
	end
	Data:MarkDirty(player)
	if Services.SurvivalService then
		Services.SurvivalService:ApplyStats(player)
	end
	if Services.CharacterService then
		Services.CharacterService:Refresh(player)
	end
end

-- the starter kit (once)
local function starter(player: Player, data)
	if data.Flags.Starter then
		return
	end
	data.Flags.Starter = true
	for id, def in Config.Items do
		if def.Starter then
			data.Owned[id] = true
		end
	end
	data.Items.Berries = (data.Items.Berries or 0) + 3
	data.Items.Water = (data.Items.Water or 0) + 2
	Data:MarkDirty(player)
end

function Inventory:Init(services)
	Services = services
	Data = services.DataService
end

function Inventory:Start()
	Data:OnLoaded(function(player, data)
		starter(player, data)
	end)
	-- choose gear: slot = Melee / Ranged / Armor, id = an owned item (or "None" armor)
	Net:On("Equip", 0.2, function(player, slot, id)
		local data = Data:Get(player)
		if not data or (slot ~= "Melee" and slot ~= "Ranged" and slot ~= "Armor") then
			return
		end
		if slot == "Armor" and id == "None" then
			data.Equip.Armor = "None"
		elseif type(id) == "string" and Util.Owns(data, id) then
			local def = Config.Items[id]
			if not def or (slot == "Armor" and def.Kind ~= "Armor") or (slot ~= "Armor" and def.Slot ~= slot) then
				return
			end
			data.Equip[slot] = id
		else
			return
		end
		Data:MarkDirty(player)
		Services.SurvivalService:ApplyStats(player)
		if Services.CharacterService then
			Services.CharacterService:Refresh(player)
		end
	end)
end

return Inventory
