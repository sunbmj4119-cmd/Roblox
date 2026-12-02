--[[
	MonetizationService: 💰 game passes + developer products (Config.GamePasses
	/ Config.Products). Nothing is random: every product says exactly what it
	gives.

	  passes   checked with Roblox on join (+ when bought in game), cached in
	           data.Passes so Util.HasPass works everywhere (VIP, Fast Factory,
	           Night Shift, Swift Boots)
	  products ProcessReceipt grants once per PurchaseId (data.Receipts),
	           saves right away, and only then tells Roblox it's granted

	While a product's Id is 0 (not created on Roblox yet) the game owner can
	test-buy it for free when Config.OwnerTestMode is on.
]]
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Monetization = {}
local Services
local Data

local GREEN = Color3.fromRGB(120, 255, 160)
local MAX_RECEIPTS = 60

local function passKeyById(id: number): string?
	for key, def in Config.GamePasses do
		if def.Id ~= 0 and def.Id == id then
			return key
		end
	end
	return nil
end

local function productKeyById(id: number): string?
	for key, def in Config.Products do
		if def.Id ~= 0 and def.Id == id then
			return key
		end
	end
	return nil
end

-- what a crate gives this player (bigger at higher levels)
function Monetization:CrateItems(data, key: string)
	local def = Config.Products[key]
	if not def or not def.Give then
		return nil
	end
	local mult = if def.Flat then 1 else 1 + (data and data.Level or 1) * Config.CrateLevelBonus
	local items = {}
	for item, n in def.Give do
		items[item] = math.floor(n * mult)
	end
	return items
end

local function applyPasses(player: Player)
	local data = Data:Get(player)
	if not data then
		return
	end
	if typeof(player) == "Instance" then
		player:SetAttribute("VIP", Util.HasPass(data, "VIP"))
	end
	if Services.SurvivalService then
		pcall(Services.SurvivalService.ApplyStats, Services.SurvivalService, player)
	end
	Data:MarkDirty(player)
end

function Monetization:GrantPass(player: Player, key: string)
	local data = Data:Get(player)
	local def = Config.GamePasses[key]
	if not data or not def then
		return false
	end
	data.Passes[key] = true
	applyPasses(player)
	Net:Notify(player, "💰 Thank you! %s %s is yours forever.", GREEN, def.Icon, def.Name)
	Net:Send(player, "PassOwned", key)
	Services.Analytics:Custom(player, "Pass_" .. key, 1)
	return true
end

-- give what a developer product promises; returns ok
function Monetization:GrantProduct(player: Player, key: string): boolean
	local data = Data:Get(player)
	local def = Config.Products[key]
	if not data or not def then
		return false
	end
	if def.Give then
		Services.InventoryService:Give(player, self:CrateItems(data, key))
		if def.Once then
			data.Bought = data.Bought or {}
			data.Bought[key] = true
		end
	elseif def.Action == "Repair" then
		local ok = Services.BaseService:RepairAll(player, true)
		if not ok then
			-- nothing broken: give the materials a repair would roughly cost instead
			Services.InventoryService:Give(player, { Wood = 100, Stone = 100 })
		end
	elseif def.Action == "Shield" then
		if not Services.BaseService:ShieldHearth(player, def.Seconds) then
			return false
		end
	elseif def.Action == "Shift" then
		Services.AutomationService:Run(player, def.Seconds, true)
	else
		return false
	end
	Net:Notify(player, "💰 Thank you! %s %s", GREEN, def.Icon, def.Name)
	Net:Send(player, "ProductGranted", key)
	Services.Analytics:Custom(player, "Product_" .. key, 1)
	Data:MarkDirty(player)
	return true
end

-- Roblox calls this for every developer product purchase (maybe more than once)
local function processReceipt(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local data = player and Data:Get(player)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(info.PurchaseId)
	if data.Receipts[purchaseId] then
		-- already given (maybe the save failed last time: try it again now)
		if Data:Save(player) == false then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local key = productKeyById(info.ProductId)
	if not key then
		warn("[Monetization] unknown product " .. tostring(info.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local ok, granted = pcall(Monetization.GrantProduct, Monetization, player, key)
	if not ok or not granted then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	data.Receipts[purchaseId] = os.time()
	-- keep the receipt list short (oldest out)
	local list = {}
	for id, at in data.Receipts do
		table.insert(list, { Id = id, At = at })
	end
	if #list > MAX_RECEIPTS then
		table.sort(list, function(a, b)
			return a.At < b.At
		end)
		for i = 1, #list - MAX_RECEIPTS do
			data.Receipts[list[i].Id] = nil
		end
	end
	-- the purchase must be saved before Roblox hears "granted". If the save
	-- fails, the receipt stays in memory: Roblox asks again, this server sees
	-- the receipt (no double grant) and answers once a save has gone through.
	Data:MarkDirty(player)
	if Data:Save(player) == false then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- 🧪 the owner can try everything that isn't on Roblox yet (OwnerTestMode)
function Monetization:TestBuy(player: Player, kind: string, key: string): boolean
	if not Util.CanTest(Config, player) then
		return false
	end
	if kind == "Pass" and Config.GamePasses[key] then
		return self:GrantPass(player, key)
	elseif kind == "Product" and Config.Products[key] then
		return self:GrantProduct(player, key)
	end
	return false
end

function Monetization:Init(services)
	Services = services
	Data = services.DataService
end

function Monetization:Start()
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local key = passKeyById(passId)
		if purchased and key then
			self:GrantPass(player, key)
		end
	end)
	Data:OnLoaded(function(player, data)
		data.Passes = data.Passes or {}
		task.spawn(function()
			for key, def in Config.GamePasses do
				if def.Id ~= 0 and typeof(player) == "Instance" then
					local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, def.Id)
					if ok then
						data.Passes[key] = owns or nil
					end
				end
			end
			applyPasses(player)
		end)
	end)
	Net:OnRequest("TestBuy", 0.5, function(player, kind, key)
		return self:TestBuy(player, kind, key)
	end)
end

return Monetization
