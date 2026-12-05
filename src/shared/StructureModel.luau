--[[
	StructureModel: the 3D look of everything you build (server: the real
	thing, client: the placement ghost). Built from parts, anchored.

	StructureModel.Build(id) -> Model, PrimaryPart "Base" = an invisible box
	the size of the footprint, its bottom at y = 0; front faces -Z.
	StructureModel.House(level), .Hearth(), .Rubble(size)
]]
local Config = require(script.Parent.Config)

local StructureModel = {}

local WOOD = Color3.fromRGB(150, 105, 62)
local DARK_WOOD = Color3.fromRGB(105, 72, 45)
local STONE = Color3.fromRGB(150, 148, 145)
local DARK_STONE = Color3.fromRGB(105, 102, 100)
local IRON = Color3.fromRGB(165, 165, 175)
local GOLD = Color3.fromRGB(255, 200, 60)
local DIAMOND = Color3.fromRGB(120, 230, 255)
local FIRE = Color3.fromRGB(255, 150, 50)

local function P(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function W(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = model
	return p
end

-- a vertical cylinder standing on y = 0 at x, z
local function post(model, name, x: number, z: number, h: number, r: number, color, material, y0: number?)
	return P(
		model,
		name,
		Vector3.new(h, r * 2, r * 2),
		CFrame.new(x, (y0 or 0) + h / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		Enum.PartType.Cylinder
	)
end

local function fire(part: BasePart, size: number, range: number)
	local f = Instance.new("Fire")
	f.Size = size
	f.Heat = 9
	f.Parent = part
	local light = Instance.new("PointLight")
	light.Color = FIRE
	light.Range = range
	light.Brightness = 1.6
	light.Parent = part
end

local function glow(part: BasePart, color: Color3, range: number, brightness: number?)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 1.2
	light.Parent = part
end

local BUILDERS = {}

BUILDERS.Workbench = function(m)
	P(m, "Top", Vector3.new(6, 0.5, 4), CFrame.new(0, 3, 0), WOOD, Enum.Material.WoodPlanks)
	for _, p in { { -2.6, -1.6 }, { 2.6, -1.6 }, { -2.6, 1.6 }, { 2.6, 1.6 } } do
		P(m, "Leg", Vector3.new(0.5, 3, 0.5), CFrame.new(p[1], 1.5, p[2]), DARK_WOOD, Enum.Material.Wood)
	end
	P(m, "Shelf", Vector3.new(5.4, 0.3, 3.4), CFrame.new(0, 1, 0), DARK_WOOD, Enum.Material.WoodPlanks)
	P(m, "Saw", Vector3.new(2.2, 0.1, 0.8), CFrame.new(-1.3, 3.3, -0.6) * CFrame.Angles(0, 0.4, 0), IRON, Enum.Material.Metal)
	P(m, "HammerHead", Vector3.new(0.5, 0.5, 1.1), CFrame.new(1.4, 3.5, 0.4), IRON, Enum.Material.Metal)
	P(m, "HammerGrip", Vector3.new(1.6, 0.25, 0.25), CFrame.new(1.4, 3.4, 0.4), DARK_WOOD, Enum.Material.Wood)
	P(m, "Planks", Vector3.new(2, 0.4, 1.4), CFrame.new(0.6, 1.3, 0.2), WOOD, Enum.Material.WoodPlanks)
end

BUILDERS.Campfire = function(m)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		P(
			m,
			"Stone",
			Vector3.new(1.1, 0.8, 1.1),
			CFrame.new(math.cos(a) * 1.6, 0.4, math.sin(a) * 1.6) * CFrame.Angles(0, a, 0.2),
			DARK_STONE,
			Enum.Material.Slate
		)
	end
	local logs = P(m, "Logs", Vector3.new(2.6, 0.6, 0.6), CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0.6, 0), DARK_WOOD, Enum.Material.Wood)
	P(m, "Logs2", Vector3.new(2.6, 0.6, 0.6), CFrame.new(0, 0.7, 0) * CFrame.Angles(0, -0.7, 0), DARK_WOOD, Enum.Material.Wood)
	fire(logs, 3.5, 18)
	P(m, "Spit", Vector3.new(0.2, 0.2, 4), CFrame.new(0, 2.4, 0), DARK_WOOD, Enum.Material.Wood)
end

BUILDERS.Bed = function(m)
	P(m, "Frame", Vector3.new(4, 1, 7), CFrame.new(0, 0.5, 0), DARK_WOOD, Enum.Material.WoodPlanks)
	P(m, "Mattress", Vector3.new(3.6, 0.6, 6.6), CFrame.new(0, 1.3, 0), Color3.fromRGB(235, 230, 220), Enum.Material.Fabric)
	P(m, "Blanket", Vector3.new(3.7, 0.3, 4.2), CFrame.new(0, 1.65, 1.1), Color3.fromRGB(190, 70, 70), Enum.Material.Fabric)
	P(m, "Pillow", Vector3.new(2.6, 0.5, 1.2), CFrame.new(0, 1.85, -2.5), Color3.new(1, 1, 1), Enum.Material.Fabric)
	P(m, "Headboard", Vector3.new(4, 2.4, 0.4), CFrame.new(0, 1.7, -3.4), WOOD, Enum.Material.WoodPlanks)
end

BUILDERS.WaterBarrel = function(m)
	post(m, "Barrel", 0, 0, 3.6, 1.4, WOOD, Enum.Material.WoodPlanks)
	for _, y in { 0.7, 2.9 } do
		post(m, "Band", 0, 0, 0.3, 1.45, IRON, Enum.Material.Metal, y)
	end
	post(m, "Water", 0, 0, 0.1, 1.3, Color3.fromRGB(80, 170, 255), Enum.Material.Glass, 3.5).Transparency = 0.2
end

BUILDERS.Garden = function(m)
	P(m, "Soil", Vector3.new(6, 0.6, 6), CFrame.new(0, 0.3, 0), Color3.fromRGB(110, 75, 50), Enum.Material.Ground)
	P(m, "Edge", Vector3.new(6.4, 0.8, 0.4), CFrame.new(0, 0.4, -3.1), WOOD, Enum.Material.WoodPlanks)
	P(m, "Edge2", Vector3.new(6.4, 0.8, 0.4), CFrame.new(0, 0.4, 3.1), WOOD, Enum.Material.WoodPlanks)
	for x = -2, 2, 2 do
		for z = -2, 2, 2 do
			P(
				m,
				"Bush",
				Vector3.new(1.4, 1.2, 1.4),
				CFrame.new(x, 1.2, z),
				Color3.fromRGB(80, 150, 70),
				Enum.Material.Grass,
				Enum.PartType.Ball
			)
			P(
				m,
				"Berry",
				Vector3.one * 0.4,
				CFrame.new(x + 0.4, 1.6, z - 0.3),
				Color3.fromRGB(230, 50, 80),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
	end
end

BUILDERS.Forge = function(m)
	P(m, "Furnace", Vector3.new(4.4, 4, 4), CFrame.new(-0.6, 2, 0.6), DARK_STONE, Enum.Material.Cobblestone)
	local mouth = P(m, "Mouth", Vector3.new(2.2, 1.6, 0.3), CFrame.new(-0.6, 1.4, -1.45), FIRE, Enum.Material.Neon)
	glow(mouth, FIRE, 16, 1.8)
	P(m, "Chimney", Vector3.new(1.4, 4, 1.4), CFrame.new(-0.6, 6, 1.4), DARK_STONE, Enum.Material.Cobblestone)
	local smoke = Instance.new("Smoke")
	smoke.Size = 2
	smoke.Opacity = 0.15
	smoke.RiseVelocity = 3
	smoke.Parent = P(m, "Top", Vector3.new(1, 0.2, 1), CFrame.new(-0.6, 8.1, 1.4), DARK_STONE)
	P(m, "AnvilBase", Vector3.new(0.8, 1.6, 0.8), CFrame.new(2.2, 0.8, -1.6), DARK_STONE, Enum.Material.Slate)
	P(m, "Anvil", Vector3.new(1.8, 0.7, 0.9), CFrame.new(2.2, 1.95, -1.6), IRON, Enum.Material.Metal)
end

BUILDERS.Kitchen = function(m)
	P(m, "Counter", Vector3.new(6, 3, 2.4), CFrame.new(0, 1.5, 1), STONE, Enum.Material.Cobblestone)
	P(m, "Top", Vector3.new(6.2, 0.3, 2.6), CFrame.new(0, 3.15, 1), WOOD, Enum.Material.WoodPlanks)
	local pot = post(m, "Pot", -1.5, 0.8, 1.4, 0.8, Color3.fromRGB(60, 60, 65), Enum.Material.Metal, 3.3)
	local steam = Instance.new("Smoke")
	steam.Color = Color3.new(1, 1, 1)
	steam.Size = 1
	steam.Opacity = 0.12
	steam.RiseVelocity = 2
	steam.Parent = pot
	P(m, "Shelf", Vector3.new(5, 0.3, 1), CFrame.new(0, 5, 2.1), WOOD, Enum.Material.WoodPlanks)
	for i = -2, 2 do
		P(m, "Jar", Vector3.new(0.5, 0.8, 0.5), CFrame.new(i, 5.55, 2.1), Color3.fromHSV((i + 2) / 5, 0.5, 0.9), Enum.Material.Glass)
	end
	P(m, "Back", Vector3.new(6, 6, 0.3), CFrame.new(0, 3, 2.35), WOOD, Enum.Material.WoodPlanks)
end

BUILDERS.Lab = function(m)
	P(m, "Table", Vector3.new(7, 0.4, 3), CFrame.new(0, 3, 0.8), IRON, Enum.Material.DiamondPlate)
	for _, x in { -3.2, 3.2 } do
		P(m, "Leg", Vector3.new(0.4, 3, 2.6), CFrame.new(x, 1.5, 0.8), DARK_STONE, Enum.Material.Metal)
	end
	local screen = P(m, "Screen", Vector3.new(3, 2, 0.2), CFrame.new(-1.6, 4.6, 2), Color3.fromRGB(60, 200, 255), Enum.Material.Neon)
	glow(screen, Color3.fromRGB(80, 200, 255), 12)
	P(
		m,
		"Arm",
		Vector3.new(0.4, 3, 0.4),
		CFrame.new(2, 4.6, 1) * CFrame.Angles(0, 0, 0.5),
		Color3.fromRGB(255, 170, 40),
		Enum.Material.Metal
	)
	P(m, "Claw", Vector3.new(0.9, 0.5, 0.9), CFrame.new(2.8, 5.8, 1), DARK_STONE, Enum.Material.Metal)
	P(
		m,
		"Gear",
		Vector3.new(0.4, 1.6, 1.6),
		CFrame.new(1, 3.4, -0.2) * CFrame.Angles(0, 0, math.rad(90)),
		GOLD,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	P(
		m,
		"Tank",
		Vector3.new(1.6, 3.4, 1.6),
		CFrame.new(-3.2, 1.7, -2),
		Color3.fromRGB(80, 220, 160),
		Enum.Material.Glass,
		Enum.PartType.Block
	).Transparency =
		0.3
end

local function palisade(m, size: Vector2, color: Color3, height: number)
	local count = math.max(3, math.floor(size.X / 1.1))
	local step = size.X / count
	for i = 0, count - 1 do
		local x = -size.X / 2 + step * (i + 0.5)
		local h = height + ((i * 37) % 5) * 0.15
		post(m, "Log", x, 0, h, step * 0.55, color, Enum.Material.Wood)
		local tip = W(m, "Tip", Vector3.new(step * 0.9, 1.1, step * 0.9), CFrame.new(x, h + 0.55, 0), color, Enum.Material.Wood)
		tip.CFrame = CFrame.new(x, h + 0.55, 0) * CFrame.Angles(0, 0, 0)
	end
	P(m, "Rail", Vector3.new(size.X, 0.5, 0.4), CFrame.new(0, height * 0.35, -size.Y / 2 + 0.2), DARK_WOOD, Enum.Material.Wood)
	P(m, "Rail2", Vector3.new(size.X, 0.5, 0.4), CFrame.new(0, height * 0.75, -size.Y / 2 + 0.2), DARK_WOOD, Enum.Material.Wood)
end

BUILDERS.WoodWall = function(m, def)
	palisade(m, def.Size, WOOD, 7)
end

BUILDERS.WoodGate = function(m, def)
	local s = def.Size
	for _, x in { -s.X / 2 + 0.4, s.X / 2 - 0.4 } do
		post(m, "GatePost", x, 0, 9, 0.5, DARK_WOOD, Enum.Material.Wood)
	end
	P(m, "Beam", Vector3.new(s.X, 0.7, 0.7), CFrame.new(0, 8.6, 0), DARK_WOOD, Enum.Material.Wood)
	for _, side in { -1, 1 } do
		local door =
			P(m, "Door", Vector3.new(s.X / 2 - 1, 6.5, 0.4), CFrame.new(side * (s.X / 4 - 0.1), 3.4, 0), WOOD, Enum.Material.WoodPlanks)
		door.CanCollide = false -- (you walk through your gate)
		door.Transparency = 0.15
		P(
			m,
			"Brace",
			Vector3.new(s.X / 2 - 1.2, 0.4, 0.5),
			CFrame.new(side * (s.X / 4 - 0.1), 3.4, 0) * CFrame.Angles(0, 0, side * 0.7),
			DARK_WOOD,
			Enum.Material.Wood
		).CanCollide =
			false
	end
end

local function blockWall(m, size: Vector2, color: Color3, material, height: number)
	P(m, "Wall", Vector3.new(size.X, height, size.Y), CFrame.new(0, height / 2, 0), color, material)
	for i = 0, 3 do
		local x = -size.X / 2 + size.X / 4 * (i + 0.5)
		P(m, "Merlon", Vector3.new(size.X / 8, 1.2, size.Y), CFrame.new(x, height + 0.6, 0), color, material)
	end
end

BUILDERS.StoneWall = function(m, def)
	blockWall(m, def.Size, STONE, Enum.Material.Cobblestone, 7)
end

BUILDERS.IronWall = function(m, def)
	blockWall(m, def.Size, IRON, Enum.Material.DiamondPlate, 8)
	for x = -3, 3, 2 do
		for _, y in { 2, 6 } do
			P(m, "Rivet", Vector3.one * 0.4, CFrame.new(x, y, -def.Size.Y / 2 - 0.1), DARK_STONE, Enum.Material.Metal, Enum.PartType.Ball)
		end
	end
end

BUILDERS.DiamondWall = function(m, def)
	blockWall(m, def.Size, DIAMOND, Enum.Material.Glass, 9)
	for _, part in m:GetChildren() do
		if part:IsA("BasePart") then
			part.Transparency = 0.2
		end
	end
	glow(m:FindFirstChild("Wall") :: BasePart, DIAMOND, 14, 0.8)
end

BUILDERS.ObsidianWall = function(m, def)
	-- black volcanic glass with glowing violet veins
	blockWall(m, def.Size, Color3.fromRGB(35, 25, 50), Enum.Material.Basalt, 9.5)
	for i, x in { -2.6, 0.4, 2.8 } do
		local vein = P(
			m,
			"Vein",
			Vector3.new(0.25, 6 + (i % 2), def.Size.Y + 0.1),
			CFrame.new(x, 4.4, 0) * CFrame.Angles(0, 0, math.rad(if i % 2 == 0 then 14 else -11)),
			Color3.fromRGB(170, 90, 255),
			Enum.Material.Neon
		)
		vein.Transparency = 0.25
	end
	glow(m:FindFirstChild("Wall") :: BasePart, Color3.fromRGB(150, 80, 255), 12, 0.7)
end

BUILDERS.SpikeTrap = function(m, def)
	P(m, "Plate", Vector3.new(def.Size.X, 0.3, def.Size.Y), CFrame.new(0, 0.15, 0), DARK_WOOD, Enum.Material.WoodPlanks)
	for x = -1.4, 1.4, 1.4 do
		for z = -1.4, 1.4, 1.4 do
			local spike = W(m, "Spike", Vector3.new(0.4, 1.4, 0.7), CFrame.new(x, 1, z), IRON, Enum.Material.Metal)
			spike.CanCollide = false
		end
	end
end

local function towerTop(m, y: number, color: Color3)
	P(m, "Deck", Vector3.new(5.4, 0.6, 5.4), CFrame.new(0, y, 0), color, Enum.Material.WoodPlanks)
	for _, p in { { -2.5, 0 }, { 2.5, 0 }, { 0, -2.5 }, { 0, 2.5 } } do
		local wide = p[1] == 0
		P(
			m,
			"Rail",
			Vector3.new(if wide then 5.4 else 0.4, 1.2, if wide then 0.4 else 5.4),
			CFrame.new(p[1], y + 0.9, p[2]),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
end

BUILDERS.ArrowTower = function(m)
	for _, p in { { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } } do
		post(m, "Leg", p[1], p[2], 9, 0.35, DARK_WOOD, Enum.Material.Wood)
	end
	towerTop(m, 9, WOOD)
	P(m, "Bow", Vector3.new(2.6, 0.3, 0.3), CFrame.new(0, 10.6, -1.6), DARK_WOOD, Enum.Material.Wood)
	P(m, "Bolt", Vector3.new(0.15, 0.15, 2.2), CFrame.new(0, 10.7, -1.8), IRON, Enum.Material.Metal)
	W(m, "Roof", Vector3.new(6, 2.4, 6), CFrame.new(0, 13.2, 0), Color3.fromRGB(150, 60, 50), Enum.Material.WoodPlanks)
	for _, p in { { -2.4, -2.4 }, { 2.4, -2.4 }, { -2.4, 2.4 }, { 2.4, 2.4 } } do
		post(m, "RoofPost", p[1], p[2], 2.6, 0.2, DARK_WOOD, Enum.Material.Wood, 9.3)
	end
end

BUILDERS.StoneTower = function(m)
	P(
		m,
		"Tower",
		Vector3.new(12, 4.6, 4.6),
		CFrame.new(0, 6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		STONE,
		Enum.Material.Cobblestone,
		Enum.PartType.Cylinder
	)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		P(m, "Merlon", Vector3.new(1.2, 1.4, 1.2), CFrame.new(math.cos(a) * 2, 12.7, math.sin(a) * 2), STONE, Enum.Material.Cobblestone)
	end
	P(m, "Slit", Vector3.new(0.6, 2, 0.3), CFrame.new(0, 8, -2.3), Color3.fromRGB(20, 20, 20))
	P(m, "Bolt", Vector3.new(2.6, 0.4, 0.4), CFrame.new(0, 12.4, -1.2), IRON, Enum.Material.Metal)
	local flag = P(m, "Flag", Vector3.new(0.1, 1.4, 2.2), CFrame.new(0, 15.2, 1.1), Color3.fromRGB(70, 120, 220), Enum.Material.Fabric)
	flag.CanCollide = false
	post(m, "Pole", 0, 0, 3.2, 0.1, DARK_WOOD, Enum.Material.Wood, 12)
end

BUILDERS.Cannon = function(m)
	P(m, "Platform", Vector3.new(6, 1, 6), CFrame.new(0, 0.5, 0), DARK_STONE, Enum.Material.Cobblestone)
	P(m, "Carriage", Vector3.new(3, 1.6, 3.4), CFrame.new(0, 1.8, 0), DARK_WOOD, Enum.Material.WoodPlanks)
	P(
		m,
		"Barrel",
		Vector3.new(5, 1.6, 1.6),
		CFrame.new(0, 3, -1) * CFrame.Angles(0, math.rad(90), math.rad(15)),
		Color3.fromRGB(50, 50, 55),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for _, x in { -1.7, 1.7 } do
		P(
			m,
			"Wheel",
			Vector3.new(0.4, 2.2, 2.2),
			CFrame.new(x, 1.6, 0.4) * CFrame.Angles(0, 0, 0),
			DARK_WOOD,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end
	for i = 0, 2 do
		P(m, "Ball", Vector3.one * 0.9, CFrame.new(2.2, 1.5, 1.8 - i), Color3.fromRGB(40, 40, 45), Enum.Material.Metal, Enum.PartType.Ball)
	end
end

BUILDERS.CrystalSpire = function(m)
	P(m, "Pedestal", Vector3.new(5, 1.4, 5), CFrame.new(0, 0.7, 0), DARK_STONE, Enum.Material.Marble)
	P(m, "Pillar", Vector3.new(2, 7, 2), CFrame.new(0, 4.9, 0), Color3.fromRGB(80, 70, 110), Enum.Material.Marble)
	local crystal =
		P(m, "Crystal", Vector3.new(2.4, 5, 2.4), CFrame.new(0, 11, 0) * CFrame.Angles(0, math.rad(45), 0), DIAMOND, Enum.Material.Neon)
	crystal.Transparency = 0.15
	glow(crystal, DIAMOND, 22, 2)
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2
		P(
			m,
			"Shard",
			Vector3.new(0.8, 2.4, 0.8),
			CFrame.new(math.cos(a) * 1.8, 9, math.sin(a) * 1.8) * CFrame.Angles(0.4 * math.cos(a), 0, 0.4 * math.sin(a)),
			DIAMOND,
			Enum.Material.Glass
		).Transparency =
			0.25
	end
end

BUILDERS.GatherBot = function(m)
	P(m, "Treads", Vector3.new(2.8, 0.8, 2.6), CFrame.new(0, 0.4, 0), Color3.fromRGB(50, 50, 55), Enum.Material.Metal)
	P(m, "Body", Vector3.new(2.2, 1.8, 2), CFrame.new(0, 1.7, 0), Color3.fromRGB(255, 190, 50), Enum.Material.Metal)
	P(m, "Head", Vector3.new(1.6, 1.1, 1.4), CFrame.new(0, 3.2, 0), Color3.fromRGB(235, 235, 240), Enum.Material.Metal)
	for _, x in { -0.35, 0.35 } do
		glow(
			P(m, "Eye", Vector3.new(0.35, 0.35, 0.1), CFrame.new(x, 3.25, -0.72), Color3.fromRGB(80, 220, 255), Enum.Material.Neon),
			Color3.fromRGB(80, 220, 255),
			4,
			0.6
		)
	end
	P(m, "Antenna", Vector3.new(0.12, 1, 0.12), CFrame.new(0, 4.2, 0), IRON, Enum.Material.Metal)
	P(m, "Tip", Vector3.one * 0.35, CFrame.new(0, 4.8, 0), Color3.fromRGB(255, 70, 70), Enum.Material.Neon, Enum.PartType.Ball)
	P(m, "Basket", Vector3.new(1.6, 0.8, 1.2), CFrame.new(0, 2.2, 1.4), WOOD, Enum.Material.WoodPlanks)
	P(m, "Log", Vector3.new(1.4, 0.4, 0.4), CFrame.new(0, 2.8, 1.4), DARK_WOOD, Enum.Material.Wood)
end

BUILDERS.AutoDrill = function(m)
	for _, p in { { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } } do
		P(m, "Leg", Vector3.new(0.5, 6, 0.5), CFrame.new(p[1], 3, p[2]), IRON, Enum.Material.Metal)
	end
	P(m, "Frame", Vector3.new(5, 0.6, 5), CFrame.new(0, 6, 0), Color3.fromRGB(255, 170, 40), Enum.Material.Metal)
	P(m, "Motor", Vector3.new(2, 2, 2), CFrame.new(0, 7.2, 0), Color3.fromRGB(60, 60, 65), Enum.Material.Metal)
	W(m, "Bit", Vector3.new(1.4, 3, 1.4), CFrame.new(0, 1.8, 0) * CFrame.Angles(math.rad(180), 0, 0), IRON, Enum.Material.Metal)
	P(m, "Shaft", Vector3.new(0.5, 3, 0.5), CFrame.new(0, 4.6, 0), IRON, Enum.Material.Metal)
	P(m, "Pile", Vector3.new(2.4, 0.8, 2.4), CFrame.new(1.4, 0.4, 1.4), DARK_STONE, Enum.Material.Slate, Enum.PartType.Ball)
end

BUILDERS.WaterPump = function(m)
	post(m, "Tank", 0, 0.4, 4, 1.2, Color3.fromRGB(90, 150, 220), Enum.Material.Metal)
	P(m, "Pipe", Vector3.new(0.5, 0.5, 2.4), CFrame.new(0, 1, -1.2), IRON, Enum.Material.Metal)
	P(m, "Handle", Vector3.new(0.3, 2, 0.3), CFrame.new(1.2, 4.2, 0.4) * CFrame.Angles(0, 0, 0.5), DARK_STONE, Enum.Material.Metal)
	P(m, "Drop", Vector3.one * 0.5, CFrame.new(0, 0.6, -2.3), Color3.fromRGB(90, 180, 255), Enum.Material.Glass, Enum.PartType.Ball)
end

BUILDERS.AutoCooker = function(m)
	P(m, "Box", Vector3.new(3.6, 2.8, 3.6), CFrame.new(0, 1.4, 0), Color3.fromRGB(120, 120, 130), Enum.Material.DiamondPlate)
	local window = P(m, "Window", Vector3.new(2, 1.2, 0.2), CFrame.new(0, 1.6, -1.85), FIRE, Enum.Material.Neon)
	glow(window, FIRE, 10, 0.9)
	P(m, "Stack", Vector3.new(0.8, 2.2, 0.8), CFrame.new(1, 3.9, 1), DARK_STONE, Enum.Material.Metal)
	local smoke = Instance.new("Smoke")
	smoke.Size = 1.2
	smoke.Opacity = 0.1
	smoke.Parent = m:FindFirstChild("Stack")
end

---------------------------------------------------------------------------
-- 🏭 factory machines: parts named "Spin" turn (client: Controllers/Machines),
-- chimneys smoke, furnaces glow
---------------------------------------------------------------------------
local function chimney(m: Model, x: number, z: number, h: number, color: Color3)
	local stack = post(m, "Chimney", x, z, h, 0.45, color, Enum.Material.Metal)
	local puff = Instance.new("Smoke")
	puff.Size = 1.4
	puff.Opacity = 0.12
	puff.RiseVelocity = 4
	puff.Parent = stack
	return stack
end

local function cog(m: Model, cf: CFrame, radius: number, color: Color3)
	-- an upright wheel that turns around its X axis; its teeth are parented to
	-- it so the client turns them along (Controllers/Machines)
	local wheel = P(m, "Spin", Vector3.new(0.4, radius * 2, radius * 2), cf, color, Enum.Material.Metal, Enum.PartType.Cylinder)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local tooth = P(
			m,
			"Tooth",
			Vector3.new(0.45, 0.5, 0.5),
			cf * CFrame.new(0, math.cos(a) * radius, math.sin(a) * radius),
			color,
			Enum.Material.Metal
		)
		tooth.Parent = wheel
	end
	return wheel
end

local function furnaceGlow(m: Model, cf: CFrame, color: Color3)
	local mouth = P(m, "Glow", Vector3.new(1.6, 1.2, 0.2), cf, color, Enum.Material.Neon)
	glow(mouth, color, 12, 1.1)
	return mouth
end

BUILDERS.Sawmill = function(m)
	P(m, "Bed", Vector3.new(6, 1.6, 3.2), CFrame.new(0, 0.8, 0), WOOD, Enum.Material.WoodPlanks)
	for _, x in { -2.6, 2.6 } do
		P(m, "Post", Vector3.new(0.6, 4, 0.6), CFrame.new(x, 2, 1.4), DARK_WOOD, Enum.Material.Wood)
	end
	P(
		m,
		"Roof",
		Vector3.new(6.4, 0.4, 3.8),
		CFrame.new(0, 4.2, 0.4) * CFrame.Angles(math.rad(-8), 0, 0),
		DARK_WOOD,
		Enum.Material.WoodPlanks
	)
	local blade = cog(m, CFrame.new(0, 2.2, 0), 1.3, IRON)
	blade:SetAttribute("Speed", 9)
	P(
		m,
		"Log",
		Vector3.new(4, 0.9, 0.9),
		CFrame.new(-1.2, 2, -0.6) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(120, 80, 45),
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	for i = 0, 2 do
		P(
			m,
			"Plank",
			Vector3.new(2.4, 0.2, 0.7),
			CFrame.new(2.2, 1.7 + i * 0.22, -0.8),
			Color3.fromRGB(205, 160, 105),
			Enum.Material.WoodPlanks
		)
	end
end

BUILDERS.Kiln = function(m)
	P(m, "Dome", Vector3.new(4.6, 4.6, 4.6), CFrame.new(0, 1.6, 0), Color3.fromRGB(170, 90, 65), Enum.Material.Brick, Enum.PartType.Ball)
	P(m, "Base", Vector3.new(5, 0.8, 5), CFrame.new(0, 0.4, 0), DARK_STONE, Enum.Material.Cobblestone)
	furnaceGlow(m, CFrame.new(0, 1.4, -2.2), FIRE)
	chimney(m, 0, 0.6, 5.6, Color3.fromRGB(120, 70, 55))
	for i = 0, 2 do
		P(
			m,
			"Brick",
			Vector3.new(1, 0.5, 0.5),
			CFrame.new(-2.6 + i * 0.2, 0.25 + i * 0.5, -2.2),
			Color3.fromRGB(190, 95, 70),
			Enum.Material.Brick
		)
	end
end

BUILDERS.Smelter = function(m)
	P(m, "Body", Vector3.new(4.2, 4, 4.2), CFrame.new(0, 2, 0), Color3.fromRGB(95, 95, 105), Enum.Material.Brick)
	P(m, "Hopper", Vector3.new(3, 1.4, 3), CFrame.new(0, 4.7, 0), IRON, Enum.Material.DiamondPlate)
	furnaceGlow(m, CFrame.new(0, 1.3, -2.15), Color3.fromRGB(255, 120, 40))
	chimney(m, 1.3, 1.3, 7, DARK_STONE)
	local trough = P(m, "Trough", Vector3.new(0.8, 0.3, 2), CFrame.new(-1.4, 0.9, -2.8), IRON, Enum.Material.Metal)
	local melt = P(m, "Melt", Vector3.new(0.6, 0.12, 1.8), CFrame.new(-1.4, 1.08, -2.8), Color3.fromRGB(255, 150, 60), Enum.Material.Neon)
	local _ = trough
	glow(melt, FIRE, 8, 0.8)
end

BUILDERS.GoldFurnace = function(m)
	P(m, "Body", Vector3.new(4.2, 3.6, 4.2), CFrame.new(0, 1.8, 0), Color3.fromRGB(120, 85, 60), Enum.Material.Brick)
	P(m, "Rim", Vector3.new(4.6, 0.5, 4.6), CFrame.new(0, 3.85, 0), GOLD, Enum.Material.Metal)
	furnaceGlow(m, CFrame.new(0, 1.3, -2.15), Color3.fromRGB(255, 200, 70))
	chimney(m, -1.3, 1.3, 6.4, Color3.fromRGB(120, 85, 60))
	for i = 0, 2 do
		P(m, "Bar", Vector3.new(1, 0.35, 0.5), CFrame.new(2.6, 0.2 + i * 0.36, -1.6 + i * 0.1), GOLD, Enum.Material.Metal)
	end
end

BUILDERS.GearPress = function(m)
	P(m, "Base", Vector3.new(5, 1, 4), CFrame.new(0, 0.5, 0), Color3.fromRGB(70, 70, 80), Enum.Material.DiamondPlate)
	for _, x in { -2, 2 } do
		P(m, "Pillar", Vector3.new(0.7, 4.6, 0.7), CFrame.new(x, 3.3, 0), IRON, Enum.Material.Metal)
	end
	P(m, "Top", Vector3.new(5, 0.9, 1.6), CFrame.new(0, 5.6, 0), Color3.fromRGB(230, 170, 40), Enum.Material.Metal)
	P(m, "Ram", Vector3.new(1.8, 1.6, 1.4), CFrame.new(0, 3.4, 0), Color3.fromRGB(60, 60, 65), Enum.Material.Metal)
	cog(m, CFrame.new(-2.6, 4.4, -0.6), 1.1, IRON)
	cog(m, CFrame.new(2.6, 4.4, -0.6), 0.8, Color3.fromRGB(230, 170, 40))
end

BUILDERS.CircuitLab = function(m)
	P(m, "Desk", Vector3.new(6, 2.4, 3.4), CFrame.new(0, 1.2, 0.6), Color3.fromRGB(60, 65, 80), Enum.Material.Metal)
	local screen = P(m, "Screen", Vector3.new(3.4, 2.2, 0.2), CFrame.new(-0.8, 3.6, 1.6), Color3.fromRGB(70, 220, 140), Enum.Material.Neon)
	glow(screen, Color3.fromRGB(70, 220, 140), 10, 0.9)
	P(m, "Board", Vector3.new(2, 0.15, 1.4), CFrame.new(1.6, 2.5, 0), Color3.fromRGB(40, 140, 70), Enum.Material.SmoothPlastic)
	for i = 0, 3 do
		local led = P(
			m,
			"Led",
			Vector3.one * 0.3,
			CFrame.new(-2.6 + i * 0.5, 2.55, -0.9),
			if i % 2 == 0 then Color3.fromRGB(255, 80, 80) else Color3.fromRGB(80, 200, 255),
			Enum.Material.Neon
		)
		local _ = led
	end
	cog(m, CFrame.new(2.6, 3.2, 1.2), 0.7, IRON)
end

BUILDERS.MegaDrill = function(m)
	for _, p in { { -2.4, -2.4 }, { 2.4, -2.4 }, { -2.4, 2.4 }, { 2.4, 2.4 } } do
		P(m, "Leg", Vector3.new(0.8, 9, 0.8), CFrame.new(p[1], 4.5, p[2]), Color3.fromRGB(230, 170, 40), Enum.Material.Metal)
	end
	P(m, "Frame", Vector3.new(6, 0.8, 6), CFrame.new(0, 9, 0), Color3.fromRGB(60, 60, 70), Enum.Material.DiamondPlate)
	P(m, "Engine", Vector3.new(3, 2.4, 3), CFrame.new(0, 10.6, 0), Color3.fromRGB(70, 75, 90), Enum.Material.Metal)
	local core = P(m, "Core", Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 10.6, -1.6), Color3.fromRGB(90, 220, 140), Enum.Material.Neon)
	glow(core, Color3.fromRGB(90, 220, 140), 14, 1.2)
	local bit = P(m, "Spin", Vector3.new(1.6, 7, 1.6), CFrame.new(0, 4.6, 0), IRON, Enum.Material.Metal)
	bit:SetAttribute("Axis", "Y")
	bit:SetAttribute("Speed", 4)
	W(m, "Tip", Vector3.new(1.6, 1.6, 1.6), CFrame.new(0, 0.6, 0) * CFrame.Angles(math.rad(180), 0, 0), IRON, Enum.Material.Metal)
	chimney(m, 2, 2, 12.5, DARK_STONE)
	for i, color in { Color3.fromRGB(125, 105, 95), GOLD, DIAMOND } do
		P(m, "Ore", Vector3.one * 0.9, CFrame.new(-2.4 + i * 0.9, 0.45, -2.8), color, Enum.Material.Slate, Enum.PartType.Ball)
	end
end

BUILDERS.BrickWall = function(m, def)
	blockWall(m, def.Size, Color3.fromRGB(175, 90, 65), Enum.Material.Brick, 7.5)
end

BUILDERS.Ballista = function(m)
	P(m, "Base", Vector3.new(6, 1.2, 6), CFrame.new(0, 0.6, 0), DARK_STONE, Enum.Material.Cobblestone)
	P(m, "Turn", Vector3.new(3, 2.4, 3), CFrame.new(0, 2.4, 0), DARK_WOOD, Enum.Material.WoodPlanks)
	P(m, "Stock", Vector3.new(1, 0.8, 6), CFrame.new(0, 4, -0.5), WOOD, Enum.Material.Wood)
	P(m, "Bow", Vector3.new(6.4, 0.5, 0.5), CFrame.new(0, 4.2, -3), DARK_WOOD, Enum.Material.Wood)
	P(m, "String", Vector3.new(6, 0.08, 0.08), CFrame.new(0, 4.2, -1.4), Color3.fromRGB(230, 230, 220), Enum.Material.Fabric)
	P(m, "Bolt", Vector3.new(0.3, 0.3, 4.6), CFrame.new(0, 4.6, -1.6), IRON, Enum.Material.Metal)
	cog(m, CFrame.new(-0.9, 3.2, 1.4), 0.6, IRON)
end

BUILDERS.TeslaCoil = function(m)
	P(m, "Base", Vector3.new(5, 1.2, 5), CFrame.new(0, 0.6, 0), Color3.fromRGB(60, 60, 75), Enum.Material.DiamondPlate)
	post(m, "Coil", 0, 0, 8, 1, Color3.fromRGB(190, 120, 70), Enum.Material.Metal, 1.2)
	for i = 0, 4 do
		post(m, "Ring", 0, 0, 0.35, 1.35, IRON, Enum.Material.Metal, 2.2 + i * 1.4)
	end
	local orb =
		P(m, "Orb", Vector3.one * 2.6, CFrame.new(0, 10.4, 0), Color3.fromRGB(140, 230, 255), Enum.Material.Neon, Enum.PartType.Ball)
	orb.Transparency = 0.2
	glow(orb, Color3.fromRGB(140, 230, 255), 20, 1.6)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(170, 240, 255))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.3, 0)
	sparks.Lifetime = NumberRange.new(0.2, 0.4)
	sparks.Speed = NumberRange.new(6, 10)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 12
	sparks.Parent = orb
end

BUILDERS.Torch = function(m)
	post(m, "Pole", 0, 0, 5, 0.2, DARK_WOOD, Enum.Material.Wood)
	local head = P(m, "Head", Vector3.new(0.6, 0.8, 0.6), CFrame.new(0, 5.3, 0), Color3.fromRGB(70, 50, 30), Enum.Material.Wood)
	fire(head, 1.6, 20)
end

BUILDERS.FlowerPot = function(m)
	post(m, "Pot", 0, 0, 1.2, 0.8, Color3.fromRGB(190, 100, 60), Enum.Material.Slate)
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		P(
			m,
			"Flower",
			Vector3.one * 0.5,
			CFrame.new(math.cos(a) * 0.4, 1.8, math.sin(a) * 0.4),
			Color3.fromHSV(i / 5, 0.6, 1),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	P(m, "Leaves", Vector3.new(1.4, 0.6, 1.4), CFrame.new(0, 1.4, 0), Color3.fromRGB(80, 160, 70), Enum.Material.Grass, Enum.PartType.Ball)
end

BUILDERS.Bench = function(m, def)
	P(m, "Seat", Vector3.new(def.Size.X, 0.4, 1.4), CFrame.new(0, 1.4, 0), WOOD, Enum.Material.WoodPlanks)
	P(m, "Back", Vector3.new(def.Size.X, 1.4, 0.3), CFrame.new(0, 2.4, 0.6), WOOD, Enum.Material.WoodPlanks)
	for _, x in { -def.Size.X / 2 + 0.4, def.Size.X / 2 - 0.4 } do
		P(m, "Leg", Vector3.new(0.3, 1.4, 1.2), CFrame.new(x, 0.7, 0), DARK_WOOD, Enum.Material.Wood)
	end
end

BUILDERS.Banner = function(m)
	post(m, "Pole", 0, 0, 7, 0.15, DARK_WOOD, Enum.Material.Wood)
	P(m, "Cloth", Vector3.new(1.6, 3, 0.1), CFrame.new(0.9, 5, 0), Color3.fromRGB(200, 50, 50), Enum.Material.Fabric).CanCollide = false
	P(m, "Emblem", Vector3.new(0.7, 0.7, 0.12), CFrame.new(0.9, 5.3, 0), GOLD, Enum.Material.Neon).CanCollide = false
end

BUILDERS.Lantern = function(m)
	post(m, "Pole", 0, 0, 4.6, 0.15, Color3.fromRGB(40, 40, 45), Enum.Material.Metal)
	local lamp = P(m, "Lamp", Vector3.new(0.9, 1.1, 0.9), CFrame.new(0, 5.1, 0), Color3.fromRGB(255, 200, 120), Enum.Material.Neon)
	glow(lamp, Color3.fromRGB(255, 200, 130), 18, 1.2)
	P(m, "Cap", Vector3.new(1.2, 0.3, 1.2), CFrame.new(0, 5.8, 0), Color3.fromRGB(40, 40, 45), Enum.Material.Metal)
end

BUILDERS.Rug = function(m, def)
	P(m, "Rug", Vector3.new(def.Size.X, 0.12, def.Size.Y), CFrame.new(0, 0.06, 0), Color3.fromRGB(170, 50, 60), Enum.Material.Fabric).CanCollide =
		false
	P(
		m,
		"Pattern",
		Vector3.new(def.Size.X - 1.4, 0.14, def.Size.Y - 1.4),
		CFrame.new(0, 0.07, 0),
		Color3.fromRGB(230, 190, 90),
		Enum.Material.Fabric
	).CanCollide =
		false
end

BUILDERS.Statue = function(m)
	P(m, "Pedestal", Vector3.new(3.4, 1.6, 3.4), CFrame.new(0, 0.8, 0), Color3.fromRGB(200, 195, 185), Enum.Material.Marble)
	P(m, "Legs", Vector3.new(1.6, 2.4, 0.9), CFrame.new(0, 2.8, 0), Color3.fromRGB(220, 215, 200), Enum.Material.Marble)
	P(m, "Body", Vector3.new(2.2, 2.4, 1.1), CFrame.new(0, 5.2, 0), Color3.fromRGB(220, 215, 200), Enum.Material.Marble)
	P(m, "Head", Vector3.one * 1.3, CFrame.new(0, 7, 0), Color3.fromRGB(220, 215, 200), Enum.Material.Marble, Enum.PartType.Ball)
	P(m, "Sword", Vector3.new(0.3, 3.4, 0.2), CFrame.new(1.4, 6, -0.3), GOLD, Enum.Material.Metal)
end

-- a squashed / stretched sphere (a Ball part is always round)
local function blob(m, name, size: Vector3, cf: CFrame, color: Color3, material)
	local part = P(m, name, size, cf, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local WATER = Color3.fromRGB(70, 160, 220)

BUILDERS.Fountain = function(m, def)
	local r = def.Size.X / 2
	post(m, "Basin", 0, 0, 1.4, r, STONE, Enum.Material.Cobblestone)
	local pool = post(m, "Water", 0, 0, 0.2, r - 0.5, WATER, Enum.Material.Glass, 1.32)
	pool.Transparency = 0.25
	post(m, "Pillar", 0, 0, 2.6, 0.5, Color3.fromRGB(210, 205, 195), Enum.Material.Marble, 1.4)
	post(m, "Bowl", 0, 0, 0.5, 1.3, Color3.fromRGB(210, 205, 195), Enum.Material.Marble, 3.8)
	local top = post(m, "TopWater", 0, 0, 0.15, 1.05, WATER, Enum.Material.Glass, 4.25)
	top.Transparency = 0.2
	local spray = Instance.new("ParticleEmitter")
	spray.Name = "Spray"
	spray.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spray.Color = ColorSequence.new(Color3.fromRGB(200, 235, 255))
	spray.Size = NumberSequence.new(0.25, 0.05)
	spray.Lifetime = NumberRange.new(0.6, 1)
	spray.Speed = NumberRange.new(5, 7)
	spray.SpreadAngle = Vector2.new(18, 18)
	spray.Acceleration = Vector3.new(0, -14, 0)
	spray.Rate = 40
	spray.EmissionDirection = Enum.NormalId.Top
	spray.Parent = top
end

BUILDERS.Hedge = function(m, def)
	P(m, "Hedge", Vector3.new(def.Size.X, 2.4, def.Size.Y), CFrame.new(0, 1.2, 0), Color3.fromRGB(70, 140, 65), Enum.Material.Grass)
	for x = -def.Size.X / 2 + 0.7, def.Size.X / 2 - 0.6, 1.3 do
		blob(m, "Bump", Vector3.new(1.5, 1, def.Size.Y + 0.2), CFrame.new(x, 2.4, 0), Color3.fromRGB(80, 155, 70), Enum.Material.Grass)
	end
end

BUILDERS.FlowerBed = function(m, def)
	P(m, "Edge", Vector3.new(def.Size.X, 0.5, def.Size.Y), CFrame.new(0, 0.25, 0), DARK_WOOD, Enum.Material.WoodPlanks)
	P(
		m,
		"Soil",
		Vector3.new(def.Size.X - 0.4, 0.2, def.Size.Y - 0.4),
		CFrame.new(0, 0.52, 0),
		Color3.fromRGB(95, 65, 45),
		Enum.Material.Ground
	)
	local i = 0
	for x = -def.Size.X / 2 + 0.6, def.Size.X / 2 - 0.5, 0.7 do
		for z = -def.Size.Y / 2 + 0.6, def.Size.Y / 2 - 0.5, 0.7 do
			i += 1
			post(m, "Stem", x, z, 0.6, 0.06, Color3.fromRGB(70, 150, 60), Enum.Material.Grass, 0.6)
			P(
				m,
				"Bloom",
				Vector3.one * 0.42,
				CFrame.new(x, 1.3, z),
				Color3.fromHSV((i * 0.17) % 1, 0.55, 1),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
	end
end

BUILDERS.YardTree = function(m)
	post(m, "Trunk", 0, 0, 5, 0.6, Color3.fromRGB(105, 72, 48), Enum.Material.Wood)
	for i, at in { Vector3.new(0, 6.2, 0), Vector3.new(1.2, 5.4, 0.6), Vector3.new(-1.1, 5.6, -0.7), Vector3.new(0.2, 5.2, 1.3) } do
		P(
			m,
			"Leaves",
			Vector3.one * (3.6 - i * 0.3),
			CFrame.new(at),
			Color3.fromRGB(85, 160 + i * 8, 75),
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	end
end

BUILDERS.Windmill = function(m)
	post(m, "Tower", 0, 0, 7, 1.4, Color3.fromRGB(235, 225, 205), Enum.Material.WoodPlanks)
	P(
		m,
		"Roof",
		Vector3.new(3.2, 1.6, 3.2),
		CFrame.new(0, 7.8, 0) * CFrame.Angles(0, math.rad(45), 0),
		Color3.fromRGB(170, 70, 55),
		Enum.Material.WoodPlanks
	)
	-- the sails turn (the client spins parts named Spin around their X axis)
	local hub = P(
		m,
		"Spin",
		Vector3.new(0.6, 0.8, 0.8),
		CFrame.new(0, 6.4, -2.7) * CFrame.Angles(0, math.rad(90), 0),
		DARK_WOOD,
		Enum.Material.Wood
	)
	hub:SetAttribute("Speed", 1.2)
	for k = 0, 3 do
		local sail = P(
			m,
			"Sail",
			Vector3.new(0.15, 4, 0.9),
			hub.CFrame * CFrame.Angles(k * math.pi / 2, 0, 0) * CFrame.new(0, 2.2, 0),
			Color3.fromRGB(245, 240, 225),
			Enum.Material.Fabric
		)
		sail.Parent = hub
	end
end

BUILDERS.Scarecrow = function(m)
	post(m, "Pole", 0, 0, 5, 0.15, DARK_WOOD, Enum.Material.Wood)
	P(m, "Arms", Vector3.new(3.4, 0.25, 0.25), CFrame.new(0, 3.6, 0), DARK_WOOD, Enum.Material.Wood)
	P(m, "Shirt", Vector3.new(1.6, 1.8, 0.8), CFrame.new(0, 3.2, 0), Color3.fromRGB(170, 70, 60), Enum.Material.Fabric)
	P(m, "Head", Vector3.one * 1.2, CFrame.new(0, 4.8, 0), Color3.fromRGB(230, 130, 40), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	P(m, "Hat", Vector3.new(1.8, 0.2, 1.8), CFrame.new(0, 5.4, 0), Color3.fromRGB(200, 170, 90), Enum.Material.Fabric)
	P(m, "HatTop", Vector3.new(0.9, 0.6, 0.9), CFrame.new(0, 5.7, 0), Color3.fromRGB(200, 170, 90), Enum.Material.Fabric)
end

BUILDERS.CrystalLamp = function(m)
	post(m, "Stand", 0, 0, 3.6, 0.25, GOLD, Enum.Material.Metal)
	P(m, "Foot", Vector3.new(1.4, 0.3, 1.4), CFrame.new(0, 0.15, 0), GOLD, Enum.Material.Metal)
	local crystal =
		P(m, "Crystal", Vector3.new(0.9, 1.6, 0.9), CFrame.new(0, 4.4, 0) * CFrame.Angles(0, math.rad(45), 0), DIAMOND, Enum.Material.Glass)
	crystal.Transparency = 0.1
	glow(crystal, DIAMOND, 20, 1.3)
end

BUILDERS.KoiPond = function(m, def)
	P(m, "Rim", Vector3.new(def.Size.X, 0.6, def.Size.Y), CFrame.new(0, 0.3, 0), STONE, Enum.Material.Cobblestone)
	local water = P(m, "Water", Vector3.new(def.Size.X - 1, 0.2, def.Size.Y - 1), CFrame.new(0, 0.62, 0), WATER, Enum.Material.Glass)
	water.Transparency = 0.3
	for i, at in { Vector3.new(-1, 0.6, 0.4), Vector3.new(1.1, 0.6, -0.6), Vector3.new(0.2, 0.6, 1) } do
		blob(
			m,
			"Fish",
			Vector3.new(0.35, 0.2, 0.8),
			CFrame.new(at) * CFrame.Angles(0, i * 1.3, 0),
			if i == 2 then Color3.fromRGB(250, 250, 245) else Color3.fromRGB(255, 120, 40),
			Enum.Material.SmoothPlastic
		)
	end
	for _, at in { Vector3.new(-2, 0.75, -1.4), Vector3.new(2.1, 0.75, 1.3) } do
		blob(m, "LilyPad", Vector3.new(1, 0.08, 1), CFrame.new(at), Color3.fromRGB(80, 170, 80), Enum.Material.Grass)
	end
end

BUILDERS.MushroomLamp = function(m)
	post(m, "Stalk", 0, 0, 1.6, 0.3, Color3.fromRGB(240, 230, 210), Enum.Material.SmoothPlastic)
	local cap = blob(m, "Cap", Vector3.new(2, 1, 2), CFrame.new(0, 1.8, 0), Color3.fromRGB(230, 70, 80), Enum.Material.SmoothPlastic)
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		P(
			m,
			"Spot",
			Vector3.one * 0.3,
			CFrame.new(math.cos(a) * 0.55, 2.15, math.sin(a) * 0.55),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	glow(cap, Color3.fromRGB(255, 160, 170), 12, 0.8)
end

BUILDERS.StoneArch = function(m, def)
	for _, x in { -def.Size.X / 2 + 0.8, def.Size.X / 2 - 0.8 } do
		P(m, "Pillar", Vector3.new(1.4, 6.5, 1.4), CFrame.new(x, 3.25, 0), Color3.fromRGB(205, 198, 185), Enum.Material.Limestone)
	end
	P(m, "Beam", Vector3.new(def.Size.X, 1.1, 1.8), CFrame.new(0, 7, 0), Color3.fromRGB(190, 182, 168), Enum.Material.Limestone)
	P(m, "Keystone", Vector3.new(1.2, 1.4, 2), CFrame.new(0, 7.1, 0), GOLD, Enum.Material.Metal)
	for _, x in { -2.2, 2.2 } do
		local vine = P(m, "Vine", Vector3.new(0.25, 2.4, 0.25), CFrame.new(x, 5.3, -0.95), Color3.fromRGB(70, 150, 70), Enum.Material.Grass)
		vine.CanCollide = false
	end
end

local function finish(model: Model, def, height: number)
	local size = def.Size or Vector2.new(4, 4)
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Anchored = true
	base.Transparency = 1
	base.CanCollide = false
	base.CanTouch = false
	base.Size = Vector3.new(size.X, height, size.Y)
	base.CFrame = CFrame.new(0, height / 2, 0)
	base.Parent = model
	model.PrimaryPart = base
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= base then
			d.CastShadow = true
			if not def.Block then
				d.CanCollide = false
			end
		end
	end
end

-- the model of a structure id, at the origin
function StructureModel.Build(id: string): Model
	local def = Config.Structures[id]
	local model = Instance.new("Model")
	model.Name = id
	local builder = BUILDERS[id]
	if def and builder then
		builder(model, def)
	else
		P(model, "Box", Vector3.new(4, 3, 4), CFrame.new(0, 1.5, 0), WOOD, Enum.Material.WoodPlanks)
	end
	local _, size = model:GetBoundingBox()
	finish(model, def or { Size = Vector2.new(4, 4), Block = true }, math.max(1, size.Y))
	return model
end

-- broken: a pile of boards / stones where it stood
function StructureModel.Rubble(id: string): Model
	local def = Config.Structures[id] or { Size = Vector2.new(4, 4) }
	local model = Instance.new("Model")
	model.Name = id .. "_Broken"
	local rng = Random.new(#id)
	local count = math.clamp(math.floor(def.Size.X * def.Size.Y / 4), 3, 10)
	for _ = 1, count do
		local piece = P(
			model,
			"Rubble",
			Vector3.new(rng:NextNumber(0.6, 1.6), rng:NextNumber(0.3, 0.7), rng:NextNumber(0.6, 1.6)),
			CFrame.new(rng:NextNumber(-def.Size.X / 2, def.Size.X / 2), 0.3, rng:NextNumber(-def.Size.Y / 2, def.Size.Y / 2))
				* CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6), rng:NextNumber(-0.4, 0.4)),
			if rng:NextNumber() < 0.5 then DARK_WOOD else DARK_STONE,
			Enum.Material.Wood
		)
		piece.CanCollide = false
	end
	finish(model, { Size = def.Size, Block = false }, 1)
	return model
end

-- 🔥 the heart of your base: if it goes out, the raiders win
function StructureModel.Hearth(level: number?): Model
	-- the heart fire grows with your house: bigger flames, more light, a
	-- stone ring, braziers, iron, then a golden crown (level 1..5)
	local lv = math.clamp(level or 1, 1, 5)
	local model = Instance.new("Model")
	model.Name = "Hearth"
	local ringSize = 7 + (lv - 1) * 0.8
	P(
		model,
		"Ring",
		Vector3.new(1.4, ringSize, ringSize),
		CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)),
		if lv >= 4 then IRON:Lerp(DARK_STONE, 0.4) else DARK_STONE,
		if lv >= 4 then Enum.Material.DiamondPlate else Enum.Material.Cobblestone,
		Enum.PartType.Cylinder
	)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		P(
			model,
			"Log",
			Vector3.new(3, 0.7, 0.7),
			CFrame.new(math.cos(a) * 1, 1.6, math.sin(a) * 1) * CFrame.Angles(0, -a, 0.5),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
	-- the heart: a glowing ember in the logs with soft flame tongues rising
	-- out of it (the client makes them flicker; they die down when hurt)
	local s = 1 + (lv - 1) * 0.12
	local heart = P(
		model,
		"Heart",
		Vector3.new(2, 2, 2) * s,
		CFrame.new(0, 1.6, 0),
		Color3.fromRGB(255, 120, 60),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	heart.Transparency = 0.2
	fire(heart, 2.5 + lv * 1.2, 30 + lv * 8)
	for i, t in
		{
			{ Size = Vector3.new(1.7, 3.4, 1.7), Y = 3.0, Color = Color3.fromRGB(255, 100, 35), T = 0.35 },
			{ Size = Vector3.new(1.15, 2.6, 1.15), Y = 3.6, Color = Color3.fromRGB(255, 160, 55), T = 0.3 },
			{ Size = Vector3.new(0.6, 1.6, 0.6), Y = 4.1, Color = Color3.fromRGB(255, 235, 150), T = 0.2 },
		}
	do
		local flame = P(model, "Flame", t.Size * s, CFrame.new(0, 1.6 + (t.Y - 1.6) * s, 0), t.Color, Enum.Material.Neon)
		flame.Transparency = t.T
		flame.CastShadow = false
		flame:SetAttribute("Alpha", t.T)
		flame:SetAttribute("Phase", i * 1.7)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = flame
	end
	-- glowing coals around it
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2
		-- (on top of the stone ring; a squashed sphere mesh)
		local coal = P(
			model,
			"Coal",
			Vector3.new(0.9, 0.5, 0.9),
			CFrame.new(math.cos(a) * 1.9 * s, 1.4 + 0.2, math.sin(a) * 1.9 * s) * CFrame.Angles(0, a, 0),
			if i % 2 == 0 then Color3.fromRGB(200, 60, 25) else Color3.fromRGB(60, 40, 35),
			if i % 2 == 0 then Enum.Material.Neon else Enum.Material.Slate
		)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = coal
	end
	-- embers rising into the night sky
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90), Color3.fromRGB(255, 90, 40))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new(0.25, 0)
	embers.Lifetime = NumberRange.new(1.5, 3)
	embers.Speed = NumberRange.new(4, 8)
	embers.SpreadAngle = Vector2.new(25, 25)
	embers.Acceleration = Vector3.new(0, 2, 0)
	embers.Rate = 6 + lv * 4
	embers.Parent = heart
	if lv >= 2 then
		-- standing stones around the fire
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local r = ringSize / 2 + 1.2
			P(
				model,
				"Stone",
				Vector3.new(1.1, 1.4 + (i % 2) * 0.5, 1.1),
				CFrame.new(math.cos(a) * r, 0.7, math.sin(a) * r) * CFrame.Angles(0, a, 0.1),
				STONE,
				Enum.Material.Slate
			)
		end
	end
	if lv >= 3 then
		-- four torches on posts
		for i = 0, 3 do
			local a = i / 4 * math.pi * 2 + math.pi / 4
			local r = ringSize / 2 + 2.6
			P(model, "TorchPost", Vector3.new(0.5, 4, 0.5), CFrame.new(math.cos(a) * r, 2, math.sin(a) * r), DARK_WOOD, Enum.Material.Wood)
			local cup = P(
				model,
				"TorchCup",
				Vector3.new(0.9, 0.6, 0.9),
				CFrame.new(math.cos(a) * r, 4.2, math.sin(a) * r),
				IRON,
				Enum.Material.Metal
			)
			local f = Instance.new("Fire")
			f.Size = 2
			f.Heat = 6
			f.Parent = cup
			glow(cup, FIRE, 14, 0.8)
		end
	end
	if lv >= 4 then
		-- an iron brazier frame over the fire
		for i = 0, 3 do
			local a = i / 4 * math.pi * 2
			P(
				model,
				"Brazier",
				Vector3.new(0.4, 6, 0.4),
				CFrame.new(math.cos(a) * 2.6, 3, math.sin(a) * 2.6) * CFrame.Angles(math.cos(a) * 0.25, 0, -math.sin(a) * 0.25),
				IRON,
				Enum.Material.Metal
			)
		end
	end
	if lv >= 5 then
		-- a golden crown floating over a pillar of flame
		local crown = P(
			model,
			"Crown",
			Vector3.new(0.6, 3.4, 3.4),
			CFrame.new(0, 8.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
			GOLD,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		crown.Transparency = 0.3
		glow(crown, GOLD, 20, 1)
		local pillar = Instance.new("ParticleEmitter")
		pillar.Name = "Pillar"
		pillar.Texture = "rbxasset://textures/particles/fire_main.dds"
		pillar.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 90, 30))
		pillar.LightEmission = 1
		pillar.Size = NumberSequence.new(2.5, 0.2)
		pillar.Transparency = NumberSequence.new(0.2, 1)
		pillar.Lifetime = NumberRange.new(0.8, 1.2)
		pillar.Speed = NumberRange.new(8, 12)
		pillar.SpreadAngle = Vector2.new(5, 5)
		pillar.Rate = 30
		pillar.Parent = heart
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
		end
	end
	finish(model, { Size = Vector2.new(ringSize, ringSize), Block = false }, 5)
	-- (glowing bits don't throw shadows: finish() turns shadows on for all)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and (d.Name == "Flame" or d.Name == "Coal" or d.Name == "Heart") then
			d.CastShadow = false
		end
	end
	model:SetAttribute("Level", lv)
	return model
end

-- 🏠 your house (gets bigger and better with every level), front = -Z
function StructureModel.House(level: number): Model
	local model = Instance.new("Model")
	model.Name = "House"
	local styles = {
		{
			W = 12,
			D = 10,
			H = 8,
			Wall = Color3.fromRGB(140, 110, 80),
			Mat = Enum.Material.WoodPlanks,
			Roof = Color3.fromRGB(110, 95, 80),
			Crooked = true,
		},
		{ W = 16, D = 12, H = 9, Wall = WOOD, Mat = Enum.Material.Wood, Roof = Color3.fromRGB(150, 60, 50) },
		{ W = 18, D = 14, H = 10, Wall = STONE, Mat = Enum.Material.Cobblestone, Roof = Color3.fromRGB(70, 90, 130) },
		{ W = 22, D = 16, H = 12, Wall = DARK_STONE, Mat = Enum.Material.Brick, Roof = Color3.fromRGB(60, 60, 70), Towers = true },
		{
			W = 26,
			D = 18,
			H = 14,
			Wall = Color3.fromRGB(225, 220, 210),
			Mat = Enum.Material.Marble,
			Roof = Color3.fromRGB(60, 80, 160),
			Towers = true,
			Gold = true,
		},
	}
	local s = styles[math.clamp(level, 1, #styles)]
	local t = 1
	local function wall(name, size: Vector3, cf: CFrame)
		local part = P(model, name, size, cf, s.Wall, s.Mat)
		if s.Crooked then
			part.CFrame = cf * CFrame.Angles(0, 0, math.rad(((#name * 7) % 5) - 2))
		end
		return part
	end
	wall("Back", Vector3.new(s.W, s.H, t), CFrame.new(0, s.H / 2, s.D / 2))
	wall("Left", Vector3.new(t, s.H, s.D), CFrame.new(-s.W / 2, s.H / 2, 0))
	wall("Right", Vector3.new(t, s.H, s.D), CFrame.new(s.W / 2, s.H / 2, 0))
	local side = (s.W - 6) / 2
	wall("FrontL", Vector3.new(side, s.H, t), CFrame.new(-(s.W / 2 - side / 2), s.H / 2, -s.D / 2))
	wall("FrontR", Vector3.new(side, s.H, t), CFrame.new(s.W / 2 - side / 2, s.H / 2, -s.D / 2))
	wall("Lintel", Vector3.new(6, s.H - 7, t), CFrame.new(0, 7 + (s.H - 7) / 2, -s.D / 2))
	P(model, "Floor", Vector3.new(s.W, 0.3, s.D), CFrame.new(0, 0.15, 0), Color3.fromRGB(130, 95, 60), Enum.Material.WoodPlanks)
	for _, side2 in { -1, 1 } do
		P(
			model,
			"Roof",
			Vector3.new(s.W / 2 / math.cos(math.rad(28)) + 1.4, 0.7, s.D + 2),
			CFrame.new(side2 * s.W / 4, s.H + s.W / 4 * math.tan(math.rad(28)), 0) * CFrame.Angles(0, 0, math.rad(-side2 * 28)),
			s.Roof,
			Enum.Material.Slate
		)
		-- windows
		local window = P(
			model,
			"Window",
			Vector3.new(2.2, 2.2, 0.3),
			CFrame.new(side2 * s.W / 4 + side2 * 0.5, s.H * 0.55, -s.D / 2 - 0.2),
			Color3.fromRGB(255, 220, 140),
			Enum.Material.Neon
		)
		window.Transparency = 0.3
	end
	if s.Crooked then
		-- patches and a hole: it's shabby
		P(
			model,
			"Patch",
			Vector3.new(2, 1.6, 0.2),
			CFrame.new(-3, 3, s.D / 2 + 0.5) * CFrame.Angles(0, 0, 0.3),
			Color3.fromRGB(170, 140, 100),
			Enum.Material.WoodPlanks
		)
		P(
			model,
			"Patch2",
			Vector3.new(1.6, 2, 0.2),
			CFrame.new(s.W / 2 + 0.6, 4, 2) * CFrame.Angles(0, math.rad(90), -0.2),
			Color3.fromRGB(120, 95, 70),
			Enum.Material.WoodPlanks
		)
	end
	if s.Towers then
		for _, x in { -s.W / 2, s.W / 2 } do
			P(
				model,
				"Tower",
				Vector3.new(s.H + 6, 4, 4),
				CFrame.new(x, (s.H + 6) / 2, -s.D / 2) * CFrame.Angles(0, 0, math.rad(90)),
				s.Wall,
				s.Mat,
				Enum.PartType.Cylinder
			)
			W(model, "Spire", Vector3.new(4.4, 4, 4.4), CFrame.new(x, s.H + 8, -s.D / 2), s.Roof, Enum.Material.Slate)
		end
	end
	if s.Gold then
		local flag = P(
			model,
			"Flag",
			Vector3.new(0.2, 2, 3),
			CFrame.new(0, s.H + s.W / 4 * math.tan(math.rad(28)) + 4, 1.5),
			GOLD,
			Enum.Material.Fabric
		)
		flag.CanCollide = false
	end
	local chimney = P(model, "Chimney", Vector3.new(1.6, 4, 1.6), CFrame.new(s.W / 4, s.H + 3, s.D / 4), DARK_STONE, Enum.Material.Brick)
	local smoke = Instance.new("Smoke")
	smoke.Size = 1.5
	smoke.Opacity = 0.12
	smoke.RiseVelocity = 3
	smoke.Parent = chimney
	finish(model, { Size = Vector2.new(s.W, s.D), Block = true }, s.H)
	model:SetAttribute("Width", s.W)
	model:SetAttribute("Depth", s.D)
	return model
end

-- how big the house is at a level (for keeping builds out of it)
function StructureModel.HouseSize(level: number): Vector2
	local sizes = { Vector2.new(12, 10), Vector2.new(16, 12), Vector2.new(18, 14), Vector2.new(22, 16), Vector2.new(26, 18) }
	return sizes[math.clamp(level, 1, #sizes)]
end

return StructureModel
