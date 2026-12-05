--[[
	EnemyService: 👹 raiders, camp bandits and wild animals (docs/NIGHT_RAID.md §7).

	Every enemy is moved by the server (anchored root, ~10 steps a second):
	  Raid   - walks at the owner's hearth; walls / towers in the way get hit
	           (Base:Blocker). Archers shoot towers / you from afar, Bombers
	           blow up the first wall, Torchers set things on fire, the
	           Warlord slams and calls scouts.
	  Camp   - bandits guarding a place (or a supply drop): they chase you
	           when you come close, then go back.
	  Wild   - rabbits / deer run away, boars fight back, wolves / bears hunt.
	Humans are R15 characters made from official Roblox catalog items with a
	look per type (build, mask colour, weapon); animals are built from parts.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Enemy = {}
local Services
local Data
local World
local Base

local rng = Random.new()
local records = {} -- [Model] = record
local nextId = 0
local templates = {} -- [kind] = Model
local kits: Folder? = nil
local STEP = 0.1
local SLEEP_RANGE = 240

local ANIMS = {
	Idle = "rbxassetid://507766388",
	Run = "rbxassetid://913376220",
	Walk = "rbxassetid://913402848",
	Slash = "rbxassetid://522635514",
}

-- official Roblox catalog clothes / hair (checked in game)
local LOOK = {
	Skins = {
		Color3.fromRGB(234, 184, 146),
		Color3.fromRGB(255, 204, 153),
		Color3.fromRGB(204, 142, 105),
		Color3.fromRGB(124, 92, 70),
	},
	Hair = { 63690008, 2956239660, 451221329, 376526888, 376524487, 62234425 },
	Shirts = { 144076358, 607785314, 398633584, 144076436, 398634295, 382538059 },
	Pants = { 144076760, 398634487, 398633812, 398635338, 382537806, 382538503 },
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

---------------------------------------------------------------------------
-- looks
---------------------------------------------------------------------------
local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function gear(parent: Model, anchor: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = anchor.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	weld(anchor, p)
	return p
end

-- a weapon in the right hand
local function weapon(model: Model, def)
	local hand = model:FindFirstChild("RightHand") :: BasePart
	if not hand then
		return
	end
	local down = CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	local w = def.Weapon
	local wood = Color3.fromRGB(110, 75, 45)
	if w == "Knife" then
		gear(
			model,
			hand,
			"Knife",
			Vector3.new(0.15, 1.6, 0.35),
			down * CFrame.new(0, -0.9, 0),
			Color3.fromRGB(200, 200, 210),
			Enum.Material.Metal
		)
	elseif w == "Bow" then
		gear(model, hand, "Bow", Vector3.new(0.2, 4, 0.3), down * CFrame.new(0, -0.6, -0.3), wood, Enum.Material.Wood)
	elseif w == "Club" then
		gear(model, hand, "Club", Vector3.new(0.9, 3.4, 0.9), down * CFrame.new(0, -1.8, 0), Color3.fromRGB(90, 60, 40), Enum.Material.Wood)
		gear(
			model,
			hand,
			"Spikes",
			Vector3.new(1.2, 0.8, 1.2),
			down * CFrame.new(0, -3.2, 0),
			Color3.fromRGB(150, 150, 155),
			Enum.Material.Metal
		)
	elseif w == "Torch" then
		gear(model, hand, "Stick", Vector3.new(0.3, 2.2, 0.3), down * CFrame.new(0, -1, 0), wood, Enum.Material.Wood)
		local head = gear(
			model,
			hand,
			"Flame",
			Vector3.new(0.6, 0.7, 0.6),
			down * CFrame.new(0, -2.2, 0),
			Color3.fromRGB(255, 140, 40),
			Enum.Material.Neon
		)
		local fire = Instance.new("Fire")
		fire.Size = 2
		fire.Parent = head
	elseif w == "Bomb" then
		local bomb = gear(
			model,
			hand,
			"Bomb",
			Vector3.one * 1.6,
			down * CFrame.new(0, -0.9, 0),
			Color3.fromRGB(30, 30, 35),
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		local fuse = Instance.new("Sparkles")
		fuse.SparkleColor = Color3.fromRGB(255, 200, 60)
		fuse.Parent = bomb
		local torso = model:FindFirstChild("UpperTorso") :: BasePart
		if torso then
			for i = -1, 1 do
				gear(
					model,
					torso,
					"Barrel",
					Vector3.new(0.7, 1.4, 0.7),
					CFrame.new(i * 0.7, 0, 0.8),
					Color3.fromRGB(170, 60, 40),
					Enum.Material.Wood
				)
			end
		end
	elseif w == "Shield" then
		gear(
			model,
			hand,
			"Mace",
			Vector3.new(0.3, 2.6, 0.3),
			down * CFrame.new(0, -1.2, 0),
			Color3.fromRGB(150, 150, 155),
			Enum.Material.Metal
		)
		local left = model:FindFirstChild("LeftLowerArm") :: BasePart
		if left then
			gear(
				model,
				left,
				"Shield",
				Vector3.new(0.4, 3.6, 2.8),
				CFrame.new(-0.4, 0, 0),
				Color3.fromRGB(110, 120, 150),
				Enum.Material.Metal
			)
		end
	elseif w == "GreatAxe" then
		gear(model, hand, "Haft", Vector3.new(0.4, 5.5, 0.4), down * CFrame.new(0, -2.4, 0), wood, Enum.Material.Wood)
		gear(
			model,
			hand,
			"AxeHead",
			Vector3.new(0.3, 2.4, 2.4),
			down * CFrame.new(0, -4.6, -0.8),
			Color3.fromRGB(180, 40, 40),
			Enum.Material.Metal
		)
	end
end

-- a mask / bandana / helmet in the type's colour (+ a crown for the boss)
local function headgear(model: Model, def, elite: boolean)
	local head = model:FindFirstChild("Head") :: BasePart
	if not head then
		return
	end
	gear(
		model,
		head,
		"Mask",
		Vector3.new(head.Size.X * 1.04, head.Size.Y * 0.32, head.Size.Z * 1.04),
		CFrame.new(0, -head.Size.Y * 0.12, 0),
		def.Mask
	)
	if def.Boss then
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			gear(
				model,
				head,
				"Crown",
				Vector3.new(0.3, 0.8, 0.3),
				CFrame.new(math.cos(a) * 0.55, head.Size.Y * 0.7, math.sin(a) * 0.55),
				Color3.fromRGB(255, 200, 60),
				Enum.Material.Neon
			)
		end
		local torso = model:FindFirstChild("UpperTorso") :: BasePart
		if torso then
			gear(
				model,
				torso,
				"Cape",
				Vector3.new(torso.Size.X * 1.1, torso.Size.Y * 2.2, 0.2),
				CFrame.new(0, -torso.Size.Y * 0.4, torso.Size.Z / 2 + 0.15),
				Color3.fromRGB(150, 20, 20),
				Enum.Material.Fabric
			)
		end
	end
	if elite then
		gear(
			model,
			head,
			"Helmet",
			Vector3.new(head.Size.X * 1.12, head.Size.Y * 0.5, head.Size.Z * 1.12),
			CFrame.new(0, head.Size.Y * 0.32, 0),
			Color3.fromRGB(160, 160, 170),
			Enum.Material.Metal
		)
		for _, side in { "LeftUpperArm", "RightUpperArm" } do
			local arm = model:FindFirstChild(side) :: BasePart
			if arm then
				gear(
					model,
					arm,
					"Pad",
					arm.Size * Vector3.new(1.3, 0.5, 1.3),
					CFrame.new(0, arm.Size.Y * 0.3, 0),
					Color3.fromRGB(160, 160, 170),
					Enum.Material.Metal
				)
			end
		end
	end
end

local function describe(def)
	local desc = Instance.new("HumanoidDescription")
	local skin = pick(LOOK.Skins)
	desc.HeadColor = skin
	desc.TorsoColor = def.Color
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = def.Color:Lerp(Color3.new(0, 0, 0), 0.3)
	desc.RightLegColor = def.Color:Lerp(Color3.new(0, 0, 0), 0.3)
	desc.HairAccessory = tostring(pick(LOOK.Hair))
	desc.Shirt = pick(LOOK.Shirts)
	desc.Pants = pick(LOOK.Pants)
	local scale = def.Scale or 1
	desc.HeightScale = scale
	desc.WidthScale = scale * (if def.Weapon == "Club" or def.Boss then 1.25 else 1)
	desc.DepthScale = scale
	desc.HeadScale = math.min(scale, 1.2)
	return desc
end

local function plainRig(def): Model
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = Color3.fromRGB(234, 184, 146)
	desc.TorsoColor = def.Color
	desc.LeftArmColor = def.Color
	desc.RightArmColor = def.Color
	desc.LeftLegColor = def.Color
	desc.RightLegColor = def.Color
	return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
end

local function humanTemplate(kind: string): Model?
	if templates[kind] then
		return templates[kind]
	end
	local def = Config.Enemies[kind]
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, describe(def), Enum.HumanoidRigType.R15)
	if not ok or not model then
		ok, model = pcall(plainRig, def)
	end
	if not ok or not model then
		return nil
	end
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	model.Name = kind
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = true
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	if root then
		root.Anchored = true
	end
	weapon(model, def)
	model.Parent = kits
	templates[kind] = model
	return model
end

-- a friendly person (villagers): an R15 body with colours + an idle loop,
-- anchored, scripts removed. nil if Roblox can't build one right now.
function Enemy:BuildPerson(shirt: Color3): Model?
	local desc = Instance.new("HumanoidDescription")
	local skin = pick(LOOK.Skins)
	desc.HeadColor = skin
	desc.TorsoColor = shirt
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = Color3.fromRGB(90, 70, 55)
	desc.RightLegColor = Color3.fromRGB(90, 70, 55)
	desc.HairAccessory = tostring(pick(LOOK.Hair))
	desc.Pants = pick(LOOK.Pants)
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		ok, model = pcall(plainRig, { Color = shirt })
	end
	if not ok or not model then
		return nil
	end
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	if root then
		root.Anchored = true
	end
	return model
end

-- loop a person's idle animation (villagers)
function Enemy:PlayIdle(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid))
	if not animator then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = ANIMS.Idle
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	if ok and track then
		track.Looped = true
		track:Play(0.2)
	end
end

-- 🐺 animals from parts, welded to an anchored body (front = -Z)
local function animalModel(kind: string): Model
	local def = Config.Enemies[kind]
	local s = def.Size or 2
	local model = Instance.new("Model")
	model.Name = kind
	local colors = {
		Rabbit = Color3.fromRGB(235, 225, 210),
		Boar = Color3.fromRGB(110, 75, 55),
		Deer = Color3.fromRGB(180, 120, 70),
		Wolf = Color3.fromRGB(120, 120, 130),
		Bear = Color3.fromRGB(235, 240, 245),
		Elk = Color3.fromRGB(105, 75, 50),
		LavaHound = Color3.fromRGB(55, 38, 34),
	}
	local color = colors[kind] or Color3.fromRGB(150, 120, 90)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(s * 0.7, s * 0.6, s * 1.2)
	body.CFrame = CFrame.new(0, s * 0.55, 0)
	body.Color = color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanTouch = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = body
	body.Parent = model
	model.PrimaryPart = body
	local function add(name, size, offset, partColor, material, sphere)
		local p = gear(model, body, name, size, offset, partColor or color, material)
		if sphere then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = p
		end
		p.CanQuery = true
		return p
	end
	local head = add("Head", Vector3.new(s * 0.42, s * 0.42, s * 0.45), CFrame.new(0, s * 0.2, -s * 0.62), nil, nil, true)
	for _, x in { -1, 1 } do
		add("Eye", Vector3.one * s * 0.08, CFrame.new(x * s * 0.1, s * 0.27, -s * 0.84), Color3.new(0.05, 0.05, 0.05), nil, true)
		for _, z in { -1, 1 } do
			add(
				"Leg",
				Vector3.new(s * 0.14, s * 0.4, s * 0.14),
				CFrame.new(x * s * 0.2, -s * 0.38, z * s * 0.35),
				color:Lerp(Color3.new(0, 0, 0), 0.25)
			)
		end
	end
	if kind == "Rabbit" then
		for _, x in { -1, 1 } do
			add("Ear", Vector3.new(s * 0.1, s * 0.45, s * 0.06), CFrame.new(x * s * 0.08, s * 0.55, -s * 0.6), nil, nil, true)
		end
		add("Tail", Vector3.one * s * 0.2, CFrame.new(0, s * 0.1, s * 0.6), Color3.new(1, 1, 1), nil, true)
	elseif kind == "Deer" then
		for _, x in { -1, 1 } do
			add(
				"Antler",
				Vector3.new(s * 0.05, s * 0.5, s * 0.05),
				CFrame.new(x * s * 0.12, s * 0.55, -s * 0.55) * CFrame.Angles(0, 0, x * 0.4),
				Color3.fromRGB(230, 215, 180)
			)
		end
		body.Size = Vector3.new(s * 0.55, s * 0.55, s * 1.1)
	elseif kind == "Elk" then
		-- a great rack of antlers and a pale mane
		body.Size = Vector3.new(s * 0.6, s * 0.6, s * 1.2)
		for _, x in { -1, 1 } do
			local beam = add(
				"Antler",
				Vector3.new(s * 0.06, s * 0.55, s * 0.06),
				CFrame.new(x * s * 0.14, s * 0.6, -s * 0.55) * CFrame.Angles(-0.3, 0, x * 0.55),
				Color3.fromRGB(235, 220, 185)
			)
			for k = 1, 3 do
				add(
					"Tine",
					Vector3.new(s * 0.04, s * 0.22, s * 0.04),
					beam.CFrame:ToObjectSpace(body.CFrame):Inverse()
						* CFrame.new(x * s * 0.03, s * (k * 0.13 - 0.15), -s * 0.04)
						* CFrame.Angles(-0.6, 0, x * 0.2),
					Color3.fromRGB(235, 220, 185)
				)
			end
		end
		add("Mane", Vector3.new(s * 0.36, s * 0.3, s * 0.4), CFrame.new(0, s * 0.08, -s * 0.42), Color3.fromRGB(190, 170, 140), nil, true)
	elseif kind == "Boar" then
		for _, x in { -1, 1 } do
			add(
				"Tusk",
				Vector3.new(s * 0.05, s * 0.18, s * 0.05),
				CFrame.new(x * s * 0.12, s * 0.08, -s * 0.85) * CFrame.Angles(0.5, 0, 0),
				Color3.new(1, 1, 0.9)
			)
		end
		add("Snout", Vector3.new(s * 0.2, s * 0.15, s * 0.12), CFrame.new(0, s * 0.12, -s * 0.86), Color3.fromRGB(220, 150, 150), nil, true)
	elseif kind == "Wolf" or kind == "Bear" or kind == "LavaHound" then
		add(
			"Snout",
			Vector3.new(s * 0.18, s * 0.15, s * 0.25),
			CFrame.new(0, s * 0.12, -s * 0.85),
			color:Lerp(Color3.new(0, 0, 0), 0.2),
			nil,
			true
		)
		for _, x in { -1, 1 } do
			add("Ear", Vector3.new(s * 0.1, s * 0.16, s * 0.06), CFrame.new(x * s * 0.13, s * 0.42, -s * 0.58), nil, nil, true)
		end
		if kind == "Wolf" or kind == "LavaHound" then
			add(
				"Tail",
				Vector3.new(s * 0.1, s * 0.1, s * 0.5),
				CFrame.new(0, s * 0.15, s * 0.75) * CFrame.Angles(0.5, 0, 0),
				nil,
				nil,
				true
			)
			for _, x in { -1, 1 } do
				add(
					"Glow",
					Vector3.one * s * 0.06,
					CFrame.new(x * s * 0.1, s * 0.27, -s * 0.86),
					if kind == "LavaHound" then Color3.fromRGB(255, 120, 30) else Color3.fromRGB(255, 220, 60),
					Enum.Material.Neon,
					true
				)
			end
			if kind == "LavaHound" then
				-- glowing cracks of lava along its back
				for crack = -1, 1 do
					add(
						"Crack",
						Vector3.new(s * 0.08, s * 0.05, s * 0.32),
						CFrame.new(crack * s * 0.12, s * 0.3, crack * s * 0.15) * CFrame.Angles(0, crack * 0.4, 0),
						Color3.fromRGB(255, 110, 30),
						Enum.Material.Neon
					)
				end
				local light = Instance.new("PointLight")
				light.Color = Color3.fromRGB(255, 120, 50)
				light.Range = 10
				light.Brightness = 0.8
				light.Parent = body
			end
		end
	end
	local _ = head
	return model
end

local yOffsetFor -- (defined with Spawn)

-- 🗿 golems: big rock giants built from blocks (stone / crystal), welded to
-- an anchored torso like the animals (front = -Z). They're neutral: they
-- only fight back.
local function golemModel(kind: string): Model
	local def = Config.Enemies[kind]
	local s = def.Size or 4
	local crystal = kind == "CrystalGolem"
	local magma = kind == "MagmaGolem"
	local titan = def.Titan == true
	local model = Instance.new("Model")
	model.Name = kind
	local rock = if crystal
		then Color3.fromRGB(95, 110, 140)
		elseif magma then Color3.fromRGB(55, 45, 48)
		elseif titan then Color3.fromRGB(110, 105, 95)
		else Color3.fromRGB(125, 118, 105)
	local dark = rock:Lerp(Color3.new(0, 0, 0), 0.3)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(s * 0.85, s * 0.75, s * 0.55)
	body.CFrame = CFrame.new(0, s, 0)
	body.Color = rock
	body.Material = Enum.Material.Slate
	body.Anchored = true
	body.CanCollide = false
	body.CanTouch = false
	body.Parent = model
	model.PrimaryPart = body
	local function add(name, size, offset, color, material)
		local p = gear(model, body, name, size, offset, color or rock, material or Enum.Material.Slate)
		p.CanQuery = true
		return p
	end
	add("Head", Vector3.new(s * 0.42, s * 0.38, s * 0.4), CFrame.new(0, s * 0.55, -s * 0.05), rock)
	for _, x in { -1, 1 } do
		add(
			"Eye",
			Vector3.new(s * 0.09, s * 0.06, s * 0.04),
			CFrame.new(x * s * 0.1, s * 0.58, -s * 0.26),
			if crystal then Color3.fromRGB(120, 230, 255) elseif titan then Color3.fromRGB(120, 255, 170) else Color3.fromRGB(255, 160, 60),
			Enum.Material.Neon
		)
		add("Shoulder", Vector3.new(s * 0.36, s * 0.3, s * 0.42), CFrame.new(x * s * 0.55, s * 0.28, 0), dark)
		add("Arm", Vector3.new(s * 0.28, s * 0.75, s * 0.3), CFrame.new(x * s * 0.6, -s * 0.15, 0), rock)
		add("Fist", Vector3.new(s * 0.36, s * 0.32, s * 0.36), CFrame.new(x * s * 0.6, -s * 0.6, -s * 0.03), dark)
		-- (the legs reach the ground: the torso floats 0.925 x size up)
		add("Leg", Vector3.new(s * 0.3, s * 0.55, s * 0.32), CFrame.new(x * s * 0.22, -s * 0.65, 0), dark)
	end
	if magma or titan then
		-- glowing cracks (lava / ancient runes) across the body
		local glowColor = if magma then Color3.fromRGB(255, 110, 30) else Color3.fromRGB(120, 255, 170)
		for i, at in
			{
				CFrame.new(-s * 0.2, s * 0.1, -s * 0.28) * CFrame.Angles(0, 0, 0.6),
				CFrame.new(s * 0.18, -s * 0.1, -s * 0.28) * CFrame.Angles(0, 0, -0.4),
				CFrame.new(0, s * 0.25, -s * 0.28) * CFrame.Angles(0, 0, 1.4),
				CFrame.new(-s * 0.6, -s * 0.2, -s * 0.16),
				CFrame.new(s * 0.6, -s * 0.2, -s * 0.16),
			}
		do
			add("Glow", Vector3.new(s * 0.05, s * (0.28 + (i % 2) * 0.1), s * 0.03), at, glowColor, Enum.Material.Neon)
		end
		local light = Instance.new("PointLight")
		light.Color = glowColor
		light.Range = if titan then 30 else 16
		light.Brightness = 1.1
		light.Parent = body
		if titan then
			-- standing stones on its shoulders
			for _, x in { -1, 1 } do
				add(
					"Spire",
					Vector3.new(s * 0.14, s * 0.4, s * 0.14),
					CFrame.new(x * s * 0.55, s * 0.6, 0) * CFrame.Angles(0, 0, x * -0.3),
					dark
				)
			end
		end
	elseif crystal then
		-- crystals growing out of its back and shoulders
		for i, at in
			{
				CFrame.new(-s * 0.2, s * 0.35, s * 0.25) * CFrame.Angles(-0.5, 0, 0.3),
				CFrame.new(s * 0.15, s * 0.45, s * 0.25) * CFrame.Angles(-0.4, 0, -0.2),
				CFrame.new(0, s * 0.2, s * 0.3) * CFrame.Angles(-0.7, 0, 0),
				CFrame.new(-s * 0.55, s * 0.5, 0) * CFrame.Angles(0, 0, 0.5),
				CFrame.new(s * 0.55, s * 0.5, 0) * CFrame.Angles(0, 0, -0.5),
			}
		do
			local shard = add(
				"Crystal",
				Vector3.new(s * 0.14, s * (0.35 + (i % 3) * 0.1), s * 0.14),
				at,
				Color3.fromRGB(120, 230, 255),
				Enum.Material.Glass
			)
			shard.Transparency = 0.15
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(120, 220, 255)
		light.Range = 14
		light.Brightness = 0.9
		light.Parent = body
	else
		-- moss on its shoulders and head
		for _, at in
			{
				CFrame.new(-s * 0.55, s * 0.44, 0),
				CFrame.new(s * 0.55, s * 0.44, 0),
				CFrame.new(0, s * 0.75, -s * 0.05),
			}
		do
			add("Moss", Vector3.new(s * 0.32, s * 0.06, s * 0.36), at, Color3.fromRGB(90, 140, 70), Enum.Material.Grass)
		end
	end
	return model
end

---------------------------------------------------------------------------
-- spawning
---------------------------------------------------------------------------
local function overhead(record)
	local def = record.Def
	local anchor = record.Model:FindFirstChild("Head") or record.Root
	local gui = Instance.new("BillboardGui")
	gui.Name = "Overhead"
	gui.Size = UDim2.new(5, 0, 1.5, 0)
	gui.StudsOffsetWorldSpace = Vector3.new(0, (if def.Animal then 1.6 else 2.4) * (def.Scale or 1), 0)
	gui.MaxDistance = if def.Boss or def.Titan then 300 else 110
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.6)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = if def.Boss
		then Color3.fromRGB(255, 210, 70)
		elseif def.Animal and def.Passive then Color3.fromRGB(220, 230, 220)
		elseif def.Neutral then Color3.fromRGB(255, 220, 120)
		else Color3.fromRGB(255, 120, 110)
	World.SetText(label, if record.Elite then "⚔️ Elite %s" else "%s", def.Name)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	label.Parent = gui
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(0.8, 0.22)
	back.Position = UDim2.fromScale(0.1, 0.7)
	back.BackgroundColor3 = Color3.fromRGB(30, 20, 20)
	back.BorderSizePixel = 0
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 80, 70)
	fill.BorderSizePixel = 0
	fill.Parent = back
	back.Parent = gui
	gui.Parent = anchor
	record.Bar = fill
end

local function loadTracks(record)
	local humanoid = record.Model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid))
	if not animator then
		return
	end
	for name, id in ANIMS do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(animator.LoadAnimation, animator, animation)
		if ok and track then
			track.Priority = if name == "Slash" then Enum.AnimationPriority.Action else Enum.AnimationPriority.Movement
			track.Looped = name ~= "Slash"
			record.Tracks[name] = track
		end
	end
end

local function play(record, name: string)
	local track = record.Tracks[name]
	if not track then
		return
	end
	if name == "Slash" then
		track:Play(0.05)
		return
	end
	if record.Playing ~= name then
		local old = record.Playing and record.Tracks[record.Playing]
		if old then
			old:Stop(0.2)
		end
		record.Playing = name
		track:Play(0.2)
	end
end

local function place(record)
	local ground = World.GroundY(record.Pos.X, record.Pos.Z)
	local at = Vector3.new(record.Pos.X, ground + record.YOffset, record.Pos.Z)
	record.Root.CFrame = CFrame.lookAt(at, at + record.Facing)
end

-- how high the root sits over the ground (feet on the ground)
yOffsetFor = function(def, model: Model, root: BasePart): number
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		return humanoid.HipHeight + root.Size.Y / 2
	elseif def.Golem then
		return (def.Size or 4) * 0.925
	end
	return root.Size.Y / 2 + (def.Size or 2) * 0.35
end

-- neutral giants are only fair game once angry (someone hit them)
function Enemy:Provoked(record): boolean
	return record.HurtBy ~= nil and os.clock() < (record.HurtUntil or 0)
end

-- (test) a fresh animal / golem body: how far its lowest point is from the
-- ground once placed (0 = standing on it). No physics needed.
function Enemy:FeetForTest(kind: string): number?
	local def = Config.Enemies[kind]
	if not def or def.Human then
		return nil
	end
	local model = if def.Golem then golemModel(kind) else animalModel(kind)
	local body = model.PrimaryPart :: BasePart
	local cf, size = model:GetBoundingBox()
	local bottom = cf.Position.Y - size.Y / 2 - body.Position.Y
	local feet = yOffsetFor(def, model, body) + bottom
	model:Destroy()
	return feet
end

-- opts: { Mode = "Raid" | "Camp" | "Wild", Owner, Camp, Home, HPMult, DamageMult, Elite }
function Enemy:Spawn(kind: string, position: Vector3, opts)
	opts = opts or {}
	local def = Config.Enemies[kind]
	if not def then
		return nil
	end
	local model
	if def.Human then
		local template = humanTemplate(kind)
		if not template then
			return nil
		end
		model = template:Clone()
	elseif def.Golem then
		model = golemModel(kind)
	else
		model = animalModel(kind)
	end
	local root = (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart
	root.Anchored = true
	local yOffset = yOffsetFor(def, model, root)
	nextId += 1
	local elite = opts.Elite == true
	if elite then
		headgear(model, def, true)
	elseif def.Human then
		headgear(model, def, false)
	end
	local hp = math.floor(def.HP * (opts.HPMult or 1) * (if elite then Config.Raids.EliteHP else 1))
	local record = {
		Id = nextId,
		Kind = kind,
		Def = def,
		Model = model,
		Root = root,
		YOffset = yOffset,
		Pos = flat(position),
		Facing = Vector3.new(0, 0, -1),
		HP = hp,
		MaxHP = hp,
		DamageMult = (opts.DamageMult or 1) * (if elite then Config.Raids.EliteDamage else 1),
		Mode = opts.Mode or "Wild",
		Owner = opts.Owner,
		Camp = opts.Camp,
		Home = flat(opts.Home or position),
		Elite = elite,
		NextAttack = 0,
		NextSpecial = os.clock() + 4,
		NextSummon = os.clock() + 8,
		Tracks = {},
		WanderAt = 0,
		Wander = nil,
		HurtBy = nil,
		HurtUntil = 0,
		Dead = false,
	}
	if record.Mode == "Raid" then
		-- raiders carry torchlight: at night you see the glow coming through the trees
		local light = Instance.new("PointLight")
		light.Name = "Torchlight"
		light.Color = if def.Boss
			then Color3.fromRGB(255, 60, 40)
			elseif elite then Color3.fromRGB(255, 90, 70)
			else Color3.fromRGB(255, 140, 60)
		light.Range = if def.Boss then 26 else 13
		light.Brightness = if def.Boss then 2 else 1.3
		light.Shadows = def.Boss == true
		light.Parent = root
	end
	model:SetAttribute("Enemy", kind)
	model:SetAttribute("EnemyId", record.Id)
	-- (neutral giants only count as hostile while they're angry at someone)
	model:SetAttribute("Hostile", not def.Passive and not def.Neutral)
	-- the first placement moves the WHOLE model: welds only hold once it is
	-- in the world, so moving just the root here would leave the legs, head
	-- and armour behind where the model was built (the village centre)
	if model.PrimaryPart ~= root then
		model.PrimaryPart = root
	end
	local ground = World.GroundY(record.Pos.X, record.Pos.Z)
	local at = Vector3.new(record.Pos.X, ground + record.YOffset, record.Pos.Z)
	model:PivotTo(CFrame.lookAt(at, at + record.Facing))
	model.Parent = World:Folder("Enemies")
	records[model] = record
	overhead(record)
	if def.Human then
		loadTracks(record)
		play(record, "Idle")
	end
	return record
end

function Enemy:FromInstance(inst: Instance?)
	local node = inst
	while node and node ~= workspace do
		if records[node] then
			return records[node]
		end
		node = node.Parent
	end
	return nil
end

function Enemy:All()
	return records
end

---------------------------------------------------------------------------
-- damage & death
---------------------------------------------------------------------------
local function updateBar(record)
	if record.Bar then
		record.Bar.Size = UDim2.fromScale(math.clamp(record.HP / record.MaxHP, 0, 1), 1)
	end
end

local thanked = {} -- [helper] = os.clock() of the last "you're helping" message
local function die(record, attacker: Player?)
	record.Dead = true
	records[record.Model] = nil
	local def = record.Def
	-- loot goes to whoever finished it (a tower's kill: to the base owner)
	local receiver = if attacker and attacker.Parent then attacker elseif record.Owner and record.Owner.Parent then record.Owner else nil
	if receiver and Data:Get(receiver) then
		local mult = 1
		if record.Mode == "Raid" and Services.RaidService and Services.RaidService.LootMult then
			mult = Services.RaidService:LootMult()
		end
		if record.Elite then
			mult *= 1.5
		end
		-- 🤝 a neighbour came to help: they get the loot and bonus XP
		local helping = record.Mode == "Raid" and record.Owner ~= nil and receiver ~= record.Owner
		Services.InventoryService:Give(receiver, def.Loot or {}, mult)
		Services.ProgressionService:AddXP(receiver, (def.XP or 5) * (if helping then Config.Coop.HelperXP else 1))
		if Services.DailyService and not def.Titan then
			Services.DailyService.Report(
				receiver,
				if record.Mode == "Raid" then "KillRaider" elseif def.Animal then "KillAnimal" else "Kill",
				1
			)
		end
		local data = Data:Get(receiver)
		if data then
			data.Stats.Kills += 1
			if def.Boss then
				data.Stats.BossKills += 1
			end
			if def.Golem and not def.Titan then
				data.Stats.Golems = (data.Stats.Golems or 0) + 1
			end
			if helping then
				data.Stats.Helped += 1
				local clock = os.clock()
				if clock - (thanked[receiver] or 0) > 12 then
					thanked[receiver] = clock
					Net:Notify(
						receiver,
						"🤝 You're helping %s! Bonus XP for every raider.",
						Color3.fromRGB(120, 230, 255),
						record.Owner.DisplayName
					)
					Net:Notify(record.Owner, "🤝 %s came to help you!", Color3.fromRGB(120, 230, 255), receiver.DisplayName)
				end
			end
		end
	end
	if def.Titan and Services.CoopService then
		pcall(Services.CoopService.TitanDefeated, Services.CoopService, record)
	end
	Net:Broadcast("EnemyDied", record.Model, record.Root.Position, def.Boss == true or def.Titan == true)
	if Services.RaidService then
		pcall(Services.RaidService.OnRaiderDied, Services.RaidService, record)
	end
	-- topple over, then go
	local root = record.Root
	local start = root.CFrame
	task.spawn(function()
		for i = 1, 8 do
			if not root.Parent then
				return
			end
			root.CFrame = start * CFrame.new(0, -i * 0.15, 0) * CFrame.Angles(math.rad(i * 11), 0, 0)
			task.wait(0.04)
		end
		task.wait(0.8)
		record.Model:Destroy()
	end)
end

-- returns true when it died
function Enemy:Damage(record, amount: number, attacker: Player?, source: string?): boolean
	if not record or record.Dead or amount <= 0 then
		return false
	end
	if source == "Tower" and record.Def.ArrowResist then
		amount *= 1 - record.Def.ArrowResist
	end
	local before = record.HP
	record.HP -= amount
	updateBar(record)
	if attacker and record.Def.Titan then
		-- (🗿 the titan remembers who fought it: everyone gets a share)
		record.Contrib = record.Contrib or {}
		record.Contrib[attacker] = (record.Contrib[attacker] or 0) + math.min(amount, math.max(0, before))
	end
	if attacker then
		record.HurtBy = attacker
		record.HurtUntil = os.clock() + (if record.Def.Passive then 4 else 10)
		if record.Def.Neutral then
			record.Model:SetAttribute("Hostile", true)
		end
	end
	Net:Broadcast("EnemyHit", record.Model, math.floor(amount + 0.5), source == "Crit")
	if record.HP <= 0 then
		die(record, attacker)
		return true
	end
	return false
end

function Enemy:Remove(record)
	if record and not record.Dead then
		record.Dead = true
		records[record.Model] = nil
		record.Model:Destroy()
	end
end

function Enemy:Nearest(position: Vector3, range: number, filter)
	local best, bestDistance = nil, range
	for _, record in records do
		if not record.Dead and (not filter or filter(record)) then
			local d = Util.FlatDistance(record.Pos, position)
			if d <= bestDistance then
				best, bestDistance = record, d
			end
		end
	end
	return best, bestDistance
end

function Enemy:InRadius(position: Vector3, radius: number, filter)
	local list = {}
	for _, record in records do
		if not record.Dead and (not filter or filter(record)) and Util.FlatDistance(record.Pos, position) <= radius then
			table.insert(list, record)
		end
	end
	return list
end

function Enemy:Count(filter): number
	local n = 0
	for _, record in records do
		if not record.Dead and (not filter or filter(record)) then
			n += 1
		end
	end
	return n
end

-- 📍 the nearest animal whose loot includes this item
function Enemy:NearestAnimal(position: Vector3, itemId: string): Vector3?
	local record = self:Nearest(position, 2000, function(r)
		return r.Def.Animal == true and r.Def.Loot ~= nil and r.Def.Loot[itemId] ~= nil
	end)
	return record and record.Root.Position
end

function Enemy:CampAlive(camp: string): number
	return self:Count(function(r)
		return r.Camp == camp
	end)
end

function Enemy:RaidersOf(owner: Player)
	local list = {}
	for _, record in records do
		if not record.Dead and record.Mode == "Raid" and record.Owner == owner then
			table.insert(list, record)
		end
	end
	return list
end

-- the raid is over: the rest run off
function Enemy:EndRaid(owner: Player)
	for _, record in self:RaidersOf(owner) do
		self:Remove(record)
	end
end

-- a spot near `around` where nothing stands (tents, huts, trees, cages)
function Enemy:FreeSpot(around: Vector3, angle: number, radius: number): Vector3
	for _, extra in { 0, 3, 6, 9, 12 } do
		for _, turnBy in { 0, 25, -25, 50, -50 } do
			local spot = around + Util.Polar(angle + turnBy, radius + extra)
			if not World.Blocked(spot, 1.6) then
				return spot
			end
		end
	end
	return around + Util.Polar(angle, radius)
end

function Enemy:SpawnGuards(camp: string, center: Vector3, kinds, elite: boolean)
	for i, kind in kinds do
		local spot = self:FreeSpot(center, i * 360 / #kinds, 7)
		self:Spawn(kind, spot, { Mode = "Camp", Camp = camp, Home = spot, Elite = elite, HPMult = 1 + Util.ZoneAt(Config, center) * 0.35 })
	end
end

-- 🏴 every morning the camps have fresh guards
function Enemy:RefreshCamps()
	for _, poi in Config.POIs do
		if poi.Guards and self:CampAlive(poi.Id) == 0 then
			local record = World.POIs[poi.Id]
			if record then
				self:SpawnGuards(poi.Id, record.Position, poi.Guards, poi.Elite == true)
			end
		end
	end
end

---------------------------------------------------------------------------
-- brains
---------------------------------------------------------------------------
local function characterRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function nearestPlayer(position: Vector3, range: number): (Player?, BasePart?, number)
	local best, bestRoot, bestDistance = nil, nil, range
	for _, player in Data:LoadedPlayers() do
		local root = characterRoot(player)
		if root then
			local d = Util.FlatDistance(root.Position, position)
			if d <= bestDistance then
				best, bestRoot, bestDistance = player, root, d
			end
		end
	end
	return best, bestRoot, bestDistance
end

local function anyPlayerNear(position: Vector3, range: number): boolean
	local player = nearestPlayer(position, range)
	return player ~= nil
end

-- step toward a goal; returns what blocks the way (raids only) or nil
-- how wide an enemy is (for walking around things and each other)
local function radiusOf(record): number
	local def = record.Def
	return if def.Human then 1.2 * (def.Scale or 1) else math.max(1, (def.Size or 2) * 0.45)
end

-- what's at pos: a wall / the heart to smash (raiders), or just something to walk around
local function obstacleAt(record, pos: Vector3)
	local r = radiusOf(record)
	if record.Mode == "Raid" and record.Plot then
		local blocker = Base:Blocker(record.Plot, pos, r)
		if blocker then
			return blocker, true
		end
		if Base:Obstacle(record.Plot, pos, r) then
			return nil, true
		end
	else
		local plot = Base:PlotAt(pos)
		if plot and Base:Obstacle(plot, pos, r) then
			return nil, true
		end
	end
	if World.Blocked(pos, r * 0.8) then
		return nil, true
	end
	return nil, false
end

local STEER = { 35, 70, 105, 140 }
local function turn(dir: Vector3, degrees: number): Vector3
	local a = math.rad(degrees)
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
end

-- one step toward goal; walks around obstacles; returns a wall / the heart
-- a raider runs into (to smash it)
local function move(record, goal: Vector3, dt: number, speedMult: number?)
	local offset = flat(goal) - record.Pos
	local distance = offset.Magnitude
	if distance < 0.5 then
		play(record, "Idle")
		return nil
	end
	local dir = offset / distance
	record.Facing = dir
	local step = math.min(distance, record.Def.Speed * (speedMult or 1) * dt)
	local blocker, blocked = obstacleAt(record, record.Pos + dir * step)
	if blocker then
		record.StuckSince = nil
		place(record)
		return blocker
	end
	if blocked then
		-- steer around it, keeping to one side so it doesn't jitter
		local side = record.Side or (if rng:NextNumber() < 0.5 then 1 else -1)
		for _, degrees in STEER do
			for _, s in { side, -side } do
				local try = turn(dir, s * degrees)
				local _, tryBlocked = obstacleAt(record, record.Pos + try * step)
				if not tryBlocked then
					record.Side = s
					record.Pos += try * step
					record.Facing = try
					record.StuckSince = nil
					place(record)
					play(record, if record.Def.Speed >= 14 then "Run" else "Walk")
					return nil
				end
			end
		end
		-- boxed in: a raider smashes whatever is closest after a moment
		record.StuckSince = record.StuckSince or os.clock()
		place(record)
		play(record, "Idle")
		if record.Mode == "Raid" and record.Plot and os.clock() - record.StuckSince > 2.5 then
			return Base:NearestRecord(record.Plot, record.Root.Position, radiusOf(record) + 8)
		end
		return nil
	end
	record.StuckSince = nil
	record.Pos += dir * step
	place(record)
	play(record, if record.Def.Speed >= 14 then "Run" else "Walk")
	return nil
end

-- enemies push gently apart instead of standing inside each other
local function separate()
	local cell = 6
	local grid = {}
	for _, record in records do
		if not record.Dead then
			local key = math.floor(record.Pos.X / cell) .. "," .. math.floor(record.Pos.Z / cell)
			grid[key] = grid[key] or {}
			table.insert(grid[key], record)
		end
	end
	for _, record in records do
		if not record.Dead then
			local cx, cz = math.floor(record.Pos.X / cell), math.floor(record.Pos.Z / cell)
			local push = Vector3.zero
			for dx = -1, 1 do
				for dz = -1, 1 do
					for _, other in grid[(cx + dx) .. "," .. (cz + dz)] or {} do
						if other ~= record then
							local away = record.Pos - other.Pos
							local gap = radiusOf(record) + radiusOf(other)
							local d = away.Magnitude
							if d < gap * 0.85 then
								push += (if d > 0.01 then away / d else Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))) * (gap * 0.85 - d) * 0.5
							end
						end
					end
				end
			end
			if push.Magnitude > 0.01 then
				local nextPos = record.Pos + push
				local _, blocked = obstacleAt(record, nextPos)
				if not blocked then
					record.Pos = nextPos
					place(record)
				end
			end
		end
	end
end
Enemy.ObstacleAtForTest = function(record, pos)
	return obstacleAt(record, pos)
end

local function face(record, target: Vector3)
	local offset = flat(target) - record.Pos
	if offset.Magnitude > 0.1 then
		record.Facing = offset.Unit
		place(record)
	end
end

local function hitPlayer(record, player: Player)
	Services.CombatService:DamagePlayer(player, (record.Def.Damage or 5) * record.DamageMult, record.Def.Name)
end

local function hitStructure(record, blocker)
	local def = record.Def
	if def.Burn and blocker ~= "Hearth" then
		Base:Ignite(record.Plot, blocker, def.Burn.Damage, def.Burn.Seconds)
	end
	Base:DamageStructure(record.Plot, blocker, (def.StructureDamage or 5) * record.DamageMult)
end

local function ready(record, clock: number): boolean
	if clock < record.NextAttack then
		return false
	end
	record.NextAttack = clock + (record.Def.Cooldown or 1.2) * rng:NextNumber(0.9, 1.15)
	play(record, "Slash")
	return true
end

local function explode(record)
	local def = record.Def
	local blast = def.Explode
	local at = record.Root.Position
	if record.Plot then
		local plot = record.Plot
		for _, other in Base:Records(plot) do
			if Util.FlatDistance(Base:RecordPosition(plot, other), at) <= blast.Radius then
				Base:DamageStructure(plot, other, blast.StructureDamage * record.DamageMult)
			end
		end
		local hearth = record.Owner and Base:HearthPosition(record.Owner)
		if hearth and Util.FlatDistance(hearth, at) <= blast.Radius then
			Base:DamageHearth(plot, blast.StructureDamage * 0.5 * record.DamageMult)
		end
	end
	for _, player in Data:LoadedPlayers() do
		local root = characterRoot(player)
		if root and Util.FlatDistance(root.Position, at) <= blast.Radius then
			Services.CombatService:DamagePlayer(player, blast.PlayerDamage * record.DamageMult, def.Name)
		end
	end
	Net:Broadcast("Explosion", at, blast.Radius)
	record.HP = 0
	die(record, nil)
end

local function shoot(record, targetPosition: Vector3)
	Net:Broadcast("Shot", record.Root.Position + Vector3.new(0, 1.5, 0), targetPosition, "Arrow")
end

-- 🌙 raiders
local function raidBrain(record, dt: number, clock: number)
	local owner = record.Owner
	local plot = owner and owner.Parent and Base:PlotOf(owner)
	if not plot then
		Enemy:Remove(record)
		return
	end
	record.Plot = plot
	local def = record.Def
	local hearth = Base:HearthPosition(owner) :: Vector3

	-- 👑 the boss: slams the ground, calls scouts
	if def.Slam and clock >= record.NextSpecial then
		record.NextSpecial = clock + def.Slam.Every
		play(record, "Slash")
		local at = record.Root.Position
		for _, player in Data:LoadedPlayers() do
			local root = characterRoot(player)
			if root and Util.FlatDistance(root.Position, at) <= def.Slam.Radius then
				Services.CombatService:DamagePlayer(player, def.Slam.Damage * record.DamageMult, def.Name)
			end
		end
		for _, other in Base:Records(plot) do
			if Util.FlatDistance(Base:RecordPosition(plot, other), at) <= def.Slam.Radius then
				Base:DamageStructure(plot, other, def.Slam.StructureDamage * record.DamageMult)
			end
		end
		Net:Broadcast("Slam", at, def.Slam.Radius)
	end
	if def.Summon and clock >= record.NextSummon then
		record.NextSummon = clock + def.Summon.Every
		for i = 1, def.Summon.Count do
			local spot = record.Pos + Util.Polar(i * 120, 5)
			local minion = Enemy:Spawn(def.Summon.Kind, spot, { Mode = "Raid", Owner = owner, HPMult = record.HPMult or 1 })
			if minion and Services.RaidService then
				Services.RaidService:CountRaider(owner, minion)
			end
		end
	end

	-- 🏹 archers keep their distance
	if def.Ranged then
		local target, targetPos = nil, nil
		local tower = nil
		local bestD = 45
		for _, other in
			Base:Records(plot, function(r)
				return r.Def.Tower ~= nil
			end)
		do
			local p = Base:RecordPosition(plot, other)
			local d = Util.FlatDistance(p, record.Pos)
			if d < bestD then
				tower, bestD, targetPos = other, d, p
			end
		end
		local player, playerRoot, pd = nearestPlayer(record.Root.Position, def.Range + 6)
		if player and playerRoot and pd < bestD then
			target, targetPos = player, playerRoot.Position
		elseif tower then
			target = tower
		else
			target, targetPos = "Hearth", hearth
		end
		local d = Util.FlatDistance(targetPos, record.Pos)
		if d > def.Range * 0.9 then
			local blocker = move(record, targetPos, dt)
			if blocker and ready(record, clock) then
				hitStructure(record, blocker)
			end
		else
			face(record, targetPos)
			play(record, "Idle")
			if ready(record, clock) then
				shoot(record, targetPos + Vector3.new(0, 2, 0))
				if typeof(target) == "Instance" then
					hitPlayer(record, target :: Player)
				elseif target == "Hearth" then
					Base:DamageHearth(plot, def.StructureDamage * record.DamageMult)
				else
					Base:DamageStructure(plot, target, def.StructureDamage * record.DamageMult)
				end
			end
		end
		return
	end

	-- players close by get attacked (not by bombers)
	if (def.Aggro or 0) > 0 then
		local player, playerRoot, pd = nearestPlayer(record.Root.Position, def.Aggro)
		if player and playerRoot then
			if pd > def.Range then
				local blocker = move(record, playerRoot.Position, dt)
				if blocker and ready(record, clock) then
					hitStructure(record, blocker)
				end
			else
				face(record, playerRoot.Position)
				if ready(record, clock) then
					hitPlayer(record, player)
				end
			end
			return
		end
	end

	-- 🔥 torchers go for something to burn
	local goal = hearth
	if def.Burn then
		local best, bestD = nil, 60
		for _, other in
			Base:Records(plot, function(r)
				return not r.BurnUntil
			end)
		do
			local p = Base:RecordPosition(plot, other)
			local d = Util.FlatDistance(p, record.Pos)
			if d < bestD then
				best, bestD = p, d
			end
		end
		goal = best or hearth
	end
	local blocker = move(record, goal, dt)
	if not blocker and Util.FlatDistance(record.Pos, hearth) <= 4.5 then
		blocker = "Hearth"
	end
	if blocker then
		if def.Explode then
			explode(record)
		elseif ready(record, clock) then
			hitStructure(record, blocker)
		end
	end
end

-- 🏴 bandits at a camp / supply drop
local function campBrain(record, dt: number, clock: number)
	local def = record.Def
	local aggro = math.max(def.Aggro or 0, 26)
	local player, playerRoot, pd = nearestPlayer(record.Root.Position, aggro)
	if player and playerRoot and Util.FlatDistance(record.Home, playerRoot.Position) < 55 then
		local reach = def.Range or 5
		if pd > reach then
			move(record, playerRoot.Position, dt)
		else
			face(record, playerRoot.Position)
			if ready(record, clock) then
				if def.Ranged then
					shoot(record, playerRoot.Position)
				end
				hitPlayer(record, player)
			end
		end
	elseif Util.FlatDistance(record.Pos, record.Home) > 2 then
		move(record, record.Home, dt, 0.6)
	else
		play(record, "Idle")
	end
end

-- 🐺 animals
local function wildBrain(record, dt: number, clock: number)
	local def = record.Def
	local hurt = record.HurtBy and clock < record.HurtUntil and record.HurtBy.Parent and characterRoot(record.HurtBy)
	if def.Neutral and not hurt and record.Model:GetAttribute("Hostile") then
		record.Model:SetAttribute("Hostile", false) -- (calmed down)
	end
	if def.Passive then
		if hurt then
			local away = record.Pos - flat(hurt.Position)
			if away.Magnitude > 0.1 then
				move(record, record.Pos + away.Unit * 10, dt, 1.2)
			end
			return
		end
	else
		local target, targetRoot, pd = nil, nil, math.huge
		if hurt then
			target, targetRoot = record.HurtBy, hurt
			pd = Util.FlatDistance(hurt.Position, record.Root.Position)
		elseif not def.Neutral then
			target, targetRoot, pd = nearestPlayer(record.Root.Position, def.Aggro or 20)
		end
		if target and targetRoot and Util.FlatDistance(record.Home, targetRoot.Position) < (def.Leash or 70) then
			-- (a boulder for anyone hitting it from afar)
			if def.Throw and pd > (def.Range or 4) * 2 and pd <= def.Throw.Range and clock >= (record.NextThrow or 0) then
				record.NextThrow = clock + def.Throw.Every
				Net:Broadcast("Shot", record.Root.Position + Vector3.new(0, 6, 0), targetRoot.Position, "Cannonball")
				Services.CombatService:DamagePlayer(target, def.Throw.Damage * record.DamageMult, def.Name)
			end
			-- (big ones slam the ground around them now and then)
			if def.Slam and pd <= def.Slam.Radius and clock >= record.NextSpecial then
				record.NextSpecial = clock + def.Slam.Every
				local at = record.Root.Position
				for _, player in Data:LoadedPlayers() do
					local root = characterRoot(player)
					if root and Util.FlatDistance(root.Position, at) <= def.Slam.Radius then
						Services.CombatService:DamagePlayer(player, def.Slam.Damage * record.DamageMult, def.Name)
					end
				end
				Net:Broadcast("Slam", at, def.Slam.Radius)
			end
			if pd > (def.Range or 4) then
				move(record, targetRoot.Position, dt)
			else
				face(record, targetRoot.Position)
				if ready(record, clock) then
					hitPlayer(record, target)
				end
			end
			return
		end
	end
	-- wander around home
	if not record.Wander or clock >= record.WanderAt or Util.FlatDistance(record.Pos, record.Wander) < 1 then
		record.Wander = record.Home + Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(0, 18))
		record.WanderAt = clock + rng:NextNumber(3, 7)
	end
	move(record, record.Wander, dt, 0.35)
end

local function step(dt: number)
	local clock = os.clock()
	for _, record in records do
		if not record.Dead and record.Root.Parent then
			if record.Mode ~= "Raid" and not anyPlayerNear(record.Root.Position, SLEEP_RANGE) then
				continue
			end
			local ok, err = pcall(function()
				if record.Mode == "Raid" then
					raidBrain(record, dt, clock)
				elseif record.Mode == "Camp" then
					campBrain(record, dt, clock)
				else
					wildBrain(record, dt, clock)
				end
			end)
			if not ok then
				warn("[Enemy] " .. record.Kind .. " brain: " .. tostring(err))
			end
		elseif not record.Dead then
			records[record.Model] = nil
		end
	end
	pcall(separate)
end

-- 🐇 animals live in their zones; dead ones come back after a while
local function populate()
	for zone = 0, #Config.World.Zones do
		for _, entry in Config.ZoneAnimals[zone] or {} do
			local kind, count = entry[1], entry[2]
			local alive = Enemy:Count(function(r)
				return r.Kind == kind and r.Zone == zone and r.Mode == "Wild"
			end)
			for _ = alive + 1, count do
				local inner = if zone == 0 then 60 else Config.World.Zones[zone - 1].Outer + 10
				local outer = Config.World.Zones[zone].Outer - 10
				for _ = 1, 30 do
					local spot = Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(inner, outer))
					if World.IsClear(spot, 2) and not World.Blocked(spot, 2) then
						local record = Enemy:Spawn(kind, spot, { Mode = "Wild", Home = spot })
						if record then
							record.Zone = zone
						end
						break
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------
function Enemy:StepForTest(dt: number)
	assert(not RunService:IsRunning(), "test hook used on a live server")
	step(dt)
end

function Enemy:TemplateReady(kind: string): boolean
	return templates[kind] ~= nil
end

function Enemy:Init(services)
	Services = services
	Data = services.DataService
	World = services.WorldService
	Base = services.BaseService
end

function Enemy:Start()
	kits = Instance.new("Folder")
	kits.Name = "EnemyKits"
	kits.Parent = ServerStorage
	task.spawn(function()
		-- characters download their clothes: build the looks off the main loop
		for kind, def in Config.Enemies do
			if def.Human then
				pcall(humanTemplate, kind)
			end
		end
		pcall(populate)
		pcall(self.RefreshCamps, self)
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < STEP then
			return
		end
		local elapsed = math.min(accumulator, 0.3)
		accumulator = 0
		step(elapsed)
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			pcall(populate)
		end
	end)
end

return Enemy
