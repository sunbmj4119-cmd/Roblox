--[[
	VillagerService: 🧑‍🤝‍🧑 people the bandits locked up (Config.Villagers).

	Every villager sits in a cage at a place out in the wild. Beat the
	guards there, open the cage (hold the prompt) and they come to live on
	your porch - one of each, kept forever:
	  producers (Lumberjack, Farmer, Miner) bring goods every minute, also
	  while you're away (AutomationService asks Villager:Production)
	  guards (Archer, Knight) shoot raiders (DefenseService asks Villager:Guards)
	  the Healer heals your heart fire, and you at home
	Each player rescues their own: the cage is never empty for anyone else.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Villager = {}
local Services
local Data
local Base
local World
local Enemy

local CAGE_REACH = 16
local cages = {} -- [villagerId] = { Model, Position, POI }
local homes = {} -- [player] = { [villagerId] = { Model, Position } }

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- a person standing at `cf` (feet on the ground), facing its look vector
local function person(id: string, cf: CFrame, parent: Instance, label: boolean): Model?
	local def = Config.Villagers[id]
	local model = Enemy and Enemy:BuildPerson(def.Shirt)
	if not model then
		return nil
	end
	model.Name = id
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local lift = (if humanoid then humanoid.HipHeight else 2) + (if root then root.Size.Y / 2 else 1)
	model:PivotTo(cf + Vector3.new(0, lift, 0))
	model:SetAttribute("Villager", id)
	if label and root then
		World.Billboard(root, "%s %s", Color3.fromRGB(200, 255, 210), 3.2, 7, 1.3, def.Icon, def.Name)
	end
	model.Parent = parent
	Enemy:PlayIdle(model)
	return model
end

---------------------------------------------------------------------------
-- 🔒 the cages out in the wild
---------------------------------------------------------------------------
local function buildCage(id: string)
	local def = Config.Villagers[id]
	local poi = World.POIs[def.POI]
	if not poi then
		return
	end
	local face = poi.Def.Angle + 180
	local cf = CFrame.new(poi.Position) * CFrame.Angles(0, math.rad(face), 0) * CFrame.new(11, 0, -9)
	local p = World.Ground(cf.Position)
	cf = CFrame.new(p) * cf.Rotation
	local model = Instance.new("Model")
	model.Name = "Cage_" .. id
	local wood = Color3.fromRGB(95, 65, 40)
	World.NewPart({
		Name = "Floor",
		Size = Vector3.new(6, 0.6, 6),
		CFrame = cf * CFrame.new(0, 0.3, 0),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
	}, model)
	local roof = World.NewPart({
		Name = "Roof",
		Size = Vector3.new(6.4, 0.6, 6.4),
		CFrame = cf * CFrame.new(0, 7.3, 0),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
	}, model)
	for i = 0, 3 do
		local side = cf * CFrame.Angles(0, i * math.pi / 2, 0)
		for b = -2, 2 do
			World.NewPart({
				Name = "Bar",
				Size = Vector3.new(0.35, 6.4, 0.35),
				CFrame = side * CFrame.new(b * 1.25, 3.8, -2.9),
				Color = Color3.fromRGB(70, 70, 75),
				Material = Enum.Material.Metal,
			}, model)
		end
	end
	local lock = World.NewPart({
		Name = "Lock",
		Size = Vector3.new(1, 1.2, 0.4),
		CFrame = cf * CFrame.new(0, 3, -3.2),
		Color = Color3.fromRGB(200, 170, 60),
		Material = Enum.Material.Metal,
	}, model)
	World.Billboard(roof, "🆘 %s %s\n🔒 Lv %d", Color3.fromRGB(255, 220, 160), 3.5, 9, 2.2, def.Icon, def.Name, def.Level)
	World.Prompt(lock, "Free", def.Name, 1.5, function(player)
		Villager:Rescue(player, id)
	end, 10)
	model:SetAttribute("Cage", id)
	model.Parent = World:Folder("Places")
	cages[id] = { Model = model, Position = p, POI = def.POI }
	-- the captive (built off the main thread: avatars take a moment)
	task.spawn(function()
		person(id, cf * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, math.pi, 0), model, false)
	end)
end

---------------------------------------------------------------------------
-- 🏠 villagers at home
---------------------------------------------------------------------------
function Villager:Has(player: Player, id: string): boolean
	local data = Data:Get(player)
	return data ~= nil and data.Villagers ~= nil and data.Villagers[id] ~= nil
end

function Villager:Count(player: Player): number
	local data = Data:Get(player)
	local n = 0
	for _ in data and data.Villagers or {} do
		n += 1
	end
	return n
end

-- (re)place everyone you rescued on your porch
function Villager:PlaceHome(player: Player)
	local data = Data:Get(player)
	local plot = Base:PlotOf(player)
	if not data or not plot then
		return
	end
	local old = plot.Model:FindFirstChild("Villagers")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Villagers"
	folder.Parent = plot.Model
	local list = {}
	for _, id in Config.VillagerOrder do
		if data.Villagers[id] then
			table.insert(list, id)
		end
	end
	local spots = Base:PorchCFrames(plot, #Config.VillagerOrder)
	local mine = {}
	homes[player] = mine
	for i, id in list do
		local cf = spots[i]
		mine[id] = { Model = nil, Position = cf.Position }
		task.spawn(function()
			local model = person(id, cf, folder, true)
			if model and mine[id] and homes[player] == mine then
				mine[id].Model = model
			elseif model then
				model:Destroy()
			end
		end)
	end
end

-- 🔓 open a cage: returns ok, message (a format), argument
function Villager:Rescue(player: Player, id: string): (boolean, string?, any)
	local data = Data:Get(player)
	local def = type(id) == "string" and Config.Villagers[id]
	local cage = def and cages[id]
	local root = rootOf(player)
	local function no(message: string, arg: any)
		Net:Notify(player, message, Color3.fromRGB(255, 160, 120), arg)
		return false, message, arg
	end
	if not data or not def or not cage or not root then
		return false
	end
	if Util.FlatDistance(root.Position, cage.Position) > CAGE_REACH then
		return false
	end
	if data.Villagers[id] then
		return no("%s already lives at your home.", def.Name)
	end
	if not Util.LevelOk(data, def.Level) then
		return no("Reach level %d first!", def.Level)
	end
	local guards = Enemy:CampAlive(def.POI)
	if guards > 0 then
		return no("🏴 Beat the %d guards first!", guards)
	end
	data.Villagers[id] = os.time()
	data.Stats.Rescued = (data.Stats.Rescued or 0) + 1
	Services.ProgressionService:AddXP(player, Config.VillagerXP)
	Data:MarkDirty(player)
	Net:Notify(player, "🎉 You freed the %s %s! They're going to live at your home.", Color3.fromRGB(140, 255, 170), def.Icon, def.Name)
	Net:Send(player, "Rescued", id)
	Services.Analytics:Custom(player, "Rescue_" .. id, 1)
	self:PlaceHome(player)
	return true
end

-- goods a producer villager makes per cycle: { { Id, Produce, Every } }
function Villager:Production(player: Player)
	local data = Data:Get(player)
	local list = {}
	for _, id in Config.VillagerOrder do
		local def = Config.Villagers[id]
		if data and data.Villagers[id] and def.Produce then
			table.insert(list, { Id = id, Produce = def.Produce, Every = def.Every or 60 })
		end
	end
	return list
end

-- guards on a plot's porch: { { Key, Position, Tower, Model } }
function Villager:Guards(plot)
	local owner = plot.Owner
	local mine = owner and homes[owner]
	local list = {}
	if not mine then
		return list
	end
	for id, home in mine do
		local def = Config.Villagers[id]
		if def.Tower then
			table.insert(list, { Key = tostring(owner.UserId) .. id, Position = home.Position, Tower = def.Tower, Model = home.Model })
		end
	end
	return list
end

function Villager:HomeRegen(player: Player): number
	local total = 0
	for id, def in Config.Villagers do
		if def.HomeRegen and self:Has(player, id) then
			total += def.HomeRegen
		end
	end
	return total
end

function Villager:CagesForTest()
	return cages
end

function Villager:Init(services)
	Services = services
	Data = services.DataService
	Base = services.BaseService
	World = services.WorldService
	Enemy = services.EnemyService
end

-- 🛒 the people behind the village stalls (trader, shrine keeper)
local function placeKeepers()
	local map = workspace:FindFirstChild("Map")
	local plaza = map and map:FindFirstChild("Plaza")
	for i, keeper in World.Keepers or {} do
		local model = Enemy and Enemy:BuildPerson(keeper.Shirt)
		if model and plaza then
			model.Name = "Keeper" .. i
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local lift = (if humanoid then humanoid.HipHeight else 2) + (if root then root.Size.Y / 2 else 1)
			model:PivotTo(keeper.CFrame + Vector3.new(0, lift, 0))
			model:SetAttribute("Keeper", keeper.Name)
			model.Parent = plaza
			Enemy:PlayIdle(model)
		end
	end
end

function Villager:Start()
	for _, id in Config.VillagerOrder do
		local ok, err = pcall(buildCage, id)
		if not ok then
			warn("[Villager] cage " .. id .. " failed: " .. tostring(err))
		end
	end
	task.spawn(function()
		local ok, err = pcall(placeKeepers)
		if not ok then
			warn("[Villager] stall keepers failed: " .. tostring(err))
		end
	end)
	Data:OnLoaded(function(player)
		self:PlaceHome(player)
	end)
	Data:OnLeaving(function(player)
		homes[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		homes[player] = nil
	end)
	-- 💗 the healer
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Data:LoadedPlayers() do
				for id, def in Config.Villagers do
					if def.Heal and self:Has(player, id) then
						pcall(Base.HealHearth, Base, player, def.Heal)
					end
				end
			end
		end
	end)
end

return Villager
