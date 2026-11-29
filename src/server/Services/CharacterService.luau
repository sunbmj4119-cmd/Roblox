--[[
	CharacterService: what you hold in your hand (built from parts, welded to
	the right hand). Gathering shows the axe / pickaxe you're using, fighting
	shows your weapon; the colour tells the tier (wood -> diamond).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local CharacterService = {}
local Services
local Data

local holding = {} -- [player] = item id shown
local HANDLE = Color3.fromRGB(110, 75, 45)

local function part(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

-- the item model: grip at the origin, pointing up (+Y)
local function itemModel(id: string): Model
	local def = Config.Items[id]
	local model = Instance.new("Model")
	model.Name = "Held"
	local color = def and def.Color or Color3.fromRGB(200, 200, 200)
	local metal = if def and (def.Tier or 1) >= 2 then Enum.Material.Metal else Enum.Material.Wood
	local kind = def and (def.ToolKind or def.Slot) or "Melee"
	local grip = part(model, "Grip", Vector3.new(0.3, 3.4, 0.3), CFrame.new(0, 1.2, 0), HANDLE, Enum.Material.Wood)
	model.PrimaryPart = grip
	if kind == "Axe" then
		part(model, "Blade", Vector3.new(0.2, 1, 1.2), CFrame.new(0, 2.6, -0.55), color, metal)
	elseif kind == "Pickaxe" then
		part(model, "Head", Vector3.new(0.3, 0.35, 2.4), CFrame.new(0, 2.8, 0), color, metal)
	elseif kind == "Bucket" then
		part(model, "Pail", Vector3.new(1.2, 1, 1.2), CFrame.new(0, 0.2, 0), color, Enum.Material.WoodPlanks, Enum.PartType.Cylinder)
	elseif kind == "Ranged" then
		grip.Size = Vector3.new(0.25, 3.8, 0.25)
		part(model, "Limb", Vector3.new(0.2, 4, 0.3), CFrame.new(0, 1.2, -0.4) * CFrame.Angles(0.15, 0, 0), color, Enum.Material.Wood)
		part(model, "String", Vector3.new(0.05, 3.8, 0.05), CFrame.new(0, 1.2, 0.1), Color3.new(1, 1, 1))
	elseif id == "WoodClub" then
		part(model, "Club", Vector3.new(0.7, 1.6, 0.7), CFrame.new(0, 2.7, 0), color, Enum.Material.Wood)
	elseif id == "StoneSpear" then
		grip.Size = Vector3.new(0.25, 5.4, 0.25)
		grip.CFrame = CFrame.new(0, 1.8, 0)
		part(model, "Tip", Vector3.new(0.25, 1, 0.5), CFrame.new(0, 4.9, 0), color, Enum.Material.Slate)
	elseif kind == "Melee" then
		grip.Size = Vector3.new(0.3, 1.2, 0.3)
		grip.CFrame = CFrame.new(0, 0.2, 0)
		part(model, "Guard", Vector3.new(0.3, 0.25, 1.2), CFrame.new(0, 0.85, 0), Color3.fromRGB(90, 90, 100), Enum.Material.Metal)
		part(model, "Blade", Vector3.new(0.15, 3.2, 0.45), CFrame.new(0, 2.6, 0), color, metal)
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= grip then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = grip
			weld.Part1 = p
			weld.Parent = p
		end
	end
	return model
end

function CharacterService:Hold(player: Player, id: string?)
	local character = player.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if not hand or not hand:IsA("BasePart") then
		return
	end
	if holding[player] == id and character:FindFirstChild("Held") then
		return
	end
	holding[player] = id
	local old = character:FindFirstChild("Held")
	if old then
		old:Destroy()
	end
	if not id then
		return
	end
	local model = itemModel(id)
	model:PivotTo(hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, -0.6, 0))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = model.PrimaryPart
	weld.Parent = model.PrimaryPart
	model.Parent = character
end

-- the weapon you'd fight with right now
function CharacterService:Refresh(player: Player)
	local data = Data:Get(player)
	if not data then
		return
	end
	local id = Util.Weapon(Config, data, "Melee")
	holding[player] = nil
	self:Hold(player, id)
end

-- show the tool you're using for this swing ("Axe" / "Pickaxe" / "Melee" / "Ranged")
function CharacterService:Swing(player: Player, kind: string)
	local data = Data:Get(player)
	if not data then
		return
	end
	local id
	if kind == "Axe" or kind == "Pickaxe" or kind == "Bucket" then
		id = Util.BestTool(Config, data, kind)
	elseif kind == "Melee" or kind == "Ranged" then
		id = Util.Weapon(Config, data, kind)
	end
	self:Hold(player, id)
end

function CharacterService:Init(services)
	Services = services
	Data = services.DataService
end

function CharacterService:Start()
	local function onCharacter(player: Player)
		holding[player] = nil
		task.delay(0.5, function()
			if player.Parent then
				pcall(self.Refresh, self, player)
				if Services.SurvivalService then
					Services.SurvivalService:ApplyStats(player)
				end
			end
		end)
	end
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		holding[player] = nil
	end)
end

return CharacterService
