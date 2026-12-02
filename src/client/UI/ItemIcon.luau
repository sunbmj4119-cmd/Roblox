--[[
	ItemIcon: a little 3D model of an item in a ViewportFrame (like the
	item slots in Minecraft) - wood is a log, stone a rough block, gold a
	nugget, diamonds a gem, tools and swords look like tools and swords.

	  ItemIcon.New(id, size?) -> Frame (an icon you can parent anywhere)
	  ItemIcon.Set(icon, id)  -> show another item in the same frame
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ItemIcon = {}
local templates = {} -- [id] = Model (built once, cloned into each icon)

local rgb = Color3.fromRGB
local M = Enum.Material

local function part(model: Model, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape == Enum.PartType.Ball and (size.X ~= size.Y or size.Y ~= size.Z) then
		-- (a Ball part is always round: a sphere mesh stretches to the size)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	elseif shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function cyl(model, length: number, radius: number, cf: CFrame, color, material)
	-- a cylinder along the part's X axis
	return part(model, Vector3.new(length, radius * 2, radius * 2), cf, color, material, Enum.PartType.Cylinder)
end

local function tool(model, headColor: Color3, kind: string)
	cyl(model, 3.2, 0.16, CFrame.Angles(0, 0, math.rad(90)), rgb(120, 80, 45), M.Wood)
	if kind == "Axe" then
		part(model, Vector3.new(0.3, 0.9, 1.3), CFrame.new(0, 1.2, -0.45), headColor, M.Metal)
	elseif kind == "Pickaxe" then
		part(model, Vector3.new(0.3, 0.4, 2.4), CFrame.new(0, 1.4, 0) * CFrame.Angles(math.rad(8), 0, 0), headColor, M.Metal)
	end
end

local function ingot(model, color: Color3)
	part(model, Vector3.new(2.2, 0.7, 1.1), CFrame.new(0, 0, 0), color, M.Metal)
	part(model, Vector3.new(1.8, 0.25, 0.8), CFrame.new(0, 0.45, 0), color:Lerp(rgb(255, 255, 255), 0.25), M.Metal)
end

local BUILD = {}
BUILD.Wood = function(m)
	-- a log: bark all round, light rings on the cut end
	local turn = CFrame.Angles(0, math.rad(30), 0)
	cyl(m, 2.6, 0.75, turn, rgb(120, 82, 48), M.Wood)
	cyl(m, 0.1, 0.62, turn * CFrame.new(1.31, 0, 0), rgb(220, 180, 120), M.Wood)
end
BUILD.Stone = function(m)
	part(m, Vector3.new(1.8, 1.4, 1.6), CFrame.Angles(0.1, 0.4, 0.05), rgb(140, 140, 145), M.Slate)
	part(m, Vector3.new(1, 0.9, 1), CFrame.new(0.5, 0.7, 0.2) * CFrame.Angles(0.3, 0.8, 0.2), rgb(165, 165, 170), M.Slate)
end
BUILD.Iron = function(m)
	part(m, Vector3.new(1.8, 1.4, 1.6), CFrame.Angles(0.1, 0.4, 0.05), rgb(110, 100, 95), M.Slate)
	for _, p in { { 0.6, 0.5, -0.5 }, { -0.5, 0.3, 0.6 }, { 0.2, -0.2, 0.8 } } do
		part(m, Vector3.one * 0.45, CFrame.new(p[1], p[2], p[3]), rgb(215, 140, 95), M.Metal)
	end
end
BUILD.Gold = function(m)
	part(m, Vector3.new(1.2, 0.9, 1.1), CFrame.Angles(0.2, 0.5, 0.1), rgb(255, 200, 50), M.Metal)
	part(m, Vector3.new(0.8, 0.7, 0.7), CFrame.new(0.6, 0.4, 0.3) * CFrame.Angles(0.5, 0.2, 0.3), rgb(255, 215, 90), M.Metal)
	part(m, Vector3.new(0.6, 0.5, 0.6), CFrame.new(-0.5, 0.2, -0.4) * CFrame.Angles(0.1, 0.9, 0.4), rgb(240, 180, 40), M.Metal)
end
BUILD.Diamond = function(m)
	local gem = part(m, Vector3.one * 1.3, CFrame.Angles(math.rad(45), 0, math.rad(45)), rgb(110, 230, 255), M.Glass)
	gem.Transparency = 0.1
	part(m, Vector3.one * 0.8, CFrame.new(0.3, 0.3, 0.3) * CFrame.Angles(math.rad(45), 0, math.rad(45)), rgb(200, 250, 255), M.Neon)
end
BUILD.Leather = function(m)
	part(m, Vector3.new(2, 0.3, 1.6), CFrame.Angles(0, 0.3, 0.05), rgb(150, 95, 60), M.Fabric)
	part(m, Vector3.new(1.6, 0.3, 1.2), CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0.6, -0.05), rgb(175, 115, 75), M.Fabric)
end
BUILD.Planks = function(m)
	for i = 0, 2 do
		part(
			m,
			Vector3.new(2.6, 0.32, 0.8),
			CFrame.new(0, i * 0.36, (i - 1) * 0.1) * CFrame.Angles(0, (i - 1) * 0.08, 0),
			rgb(205, 160, 105),
			M.WoodPlanks
		)
	end
end
BUILD.Bricks = function(m)
	part(m, Vector3.new(1.8, 1.2, 1.2), CFrame.Angles(0, 0.4, 0), rgb(185, 90, 65), M.Brick)
end
BUILD.IronBar = function(m)
	ingot(m, rgb(190, 195, 205))
end
BUILD.GoldBar = function(m)
	ingot(m, rgb(255, 200, 60))
end
BUILD.Gear = function(m)
	cyl(m, 0.4, 0.9, CFrame.Angles(0, math.rad(90), 0), rgb(150, 155, 165), M.Metal)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		part(
			m,
			Vector3.new(0.35, 0.4, 0.4),
			CFrame.new(math.cos(a) * 1.05, math.sin(a) * 1.05, 0) * CFrame.Angles(0, 0, a),
			rgb(150, 155, 165),
			M.Metal
		)
	end
end
BUILD.Circuit = function(m)
	part(m, Vector3.new(2, 0.15, 1.5), CFrame.new(), rgb(40, 140, 70), M.SmoothPlastic)
	part(m, Vector3.new(0.7, 0.2, 0.5), CFrame.new(-0.3, 0.17, 0), rgb(30, 30, 35), M.SmoothPlastic)
	part(m, Vector3.new(0.3, 0.2, 0.3), CFrame.new(0.6, 0.17, 0.4), rgb(255, 200, 60), M.Metal)
	part(m, Vector3.new(0.2, 0.25, 0.2), CFrame.new(0.6, 0.18, -0.4), rgb(90, 220, 140), M.Neon)
end
BUILD.Berries = function(m)
	for _, p in { { 0, 0, 0 }, { 0.55, 0.1, 0.3 }, { -0.4, 0.05, 0.45 }, { 0.15, 0.45, 0.2 } } do
		part(m, Vector3.one * 0.7, CFrame.new(p[1], p[2], p[3]), rgb(210, 40, 60), M.SmoothPlastic, Enum.PartType.Ball)
	end
	part(m, Vector3.new(0.6, 0.1, 0.35), CFrame.new(0.1, 0.75, 0.1) * CFrame.Angles(0, 0.6, 0.3), rgb(80, 170, 70), M.Grass)
end
local function meat(m, color: Color3)
	part(m, Vector3.new(1.7, 0.7, 1.2), CFrame.Angles(0, 0.3, 0), color, M.SmoothPlastic, Enum.PartType.Ball)
	cyl(m, 1.1, 0.12, CFrame.new(1.05, 0, -0.3) * CFrame.Angles(0, 0.3, 0), rgb(245, 240, 225))
	part(m, Vector3.one * 0.35, CFrame.new(1.6, 0, -0.5), rgb(245, 240, 225), M.SmoothPlastic, Enum.PartType.Ball)
end
BUILD.RawMeat = function(m)
	meat(m, rgb(230, 110, 120))
end
BUILD.CookedMeat = function(m)
	meat(m, rgb(150, 85, 45))
end
local function cup(m, liquid: Color3)
	local glass = cyl(m, 1.6, 0.6, CFrame.Angles(0, 0, math.rad(90)), rgb(230, 240, 255), M.Glass)
	glass.Transparency = 0.5
	cyl(m, 1.1, 0.5, CFrame.new(0, -0.2, 0) * CFrame.Angles(0, 0, math.rad(90)), liquid, M.SmoothPlastic)
end
BUILD.BerryJuice = function(m)
	cup(m, rgb(170, 50, 140))
end
BUILD.Water = function(m)
	part(m, Vector3.new(1.1, 1.3, 1.1), CFrame.new(0, -0.1, 0), rgb(80, 170, 255), M.Glass, Enum.PartType.Ball).Transparency = 0.1
	part(m, Vector3.new(0.55, 0.8, 0.55), CFrame.new(0, 0.6, 0), rgb(80, 170, 255), M.Glass, Enum.PartType.Ball).Transparency = 0.1
end
local function bowl(m, food: Color3)
	part(m, Vector3.new(1.8, 0.6, 1.8), CFrame.new(0, -0.1, 0), rgb(150, 100, 60), M.Wood, Enum.PartType.Ball)
	cyl(m, 0.1, 0.75, CFrame.new(0, 0.18, 0) * CFrame.Angles(0, 0, math.rad(90)), food)
end
BUILD.Stew = function(m)
	bowl(m, rgb(200, 110, 50))
end
BUILD.Feast = function(m)
	cyl(m, 0.12, 1.2, CFrame.Angles(0, 0, math.rad(90)), rgb(235, 235, 240))
	meat(m, rgb(150, 85, 45))
	part(m, Vector3.one * 0.45, CFrame.new(-0.8, 0.3, 0.5), rgb(210, 40, 60), M.SmoothPlastic, Enum.PartType.Ball)
end

local TIER_COLORS = {
	Wood = rgb(160, 115, 65),
	Stone = rgb(150, 150, 155),
	Iron = rgb(200, 205, 215),
	Gold = rgb(255, 200, 60),
	Diamond = rgb(110, 230, 255),
	Leather = rgb(150, 95, 60),
}
local function prefix(id: string): string?
	for name in TIER_COLORS do
		if string.sub(id, 1, #name) == name then
			return name
		end
	end
	return nil
end

local function generic(m: Model, id: string, def)
	local tier = prefix(id)
	local color = (tier and TIER_COLORS[tier]) or def.Color or rgb(200, 200, 200)
	if def.Kind == "Tool" then
		if def.ToolKind == "Bucket" then
			cyl(m, 1.4, 0.7, CFrame.Angles(0, 0, math.rad(90)), rgb(150, 110, 70), M.WoodPlanks)
			cyl(m, 0.1, 0.62, CFrame.new(0, 0.72, 0) * CFrame.Angles(0, 0, math.rad(90)), rgb(80, 170, 255), M.Glass)
		else
			tool(m, color, def.ToolKind)
		end
	elseif def.Kind == "Weapon" then
		if def.Slot == "Ranged" then
			for i = -1, 1 do
				part(
					m,
					Vector3.new(0.25, 1.2, 0.25),
					CFrame.new(0, i * 1.05, -math.abs(i) * 0.35) * CFrame.Angles(i * 0.5, 0, 0),
					color,
					M.Wood
				)
			end
			part(m, Vector3.new(0.06, 3, 0.06), CFrame.new(0, 0, 0.1), rgb(240, 240, 230))
		elseif string.find(id, "Club") then
			cyl(m, 3, 0.25, CFrame.Angles(0, 0, math.rad(80)), color, M.Wood)
			part(m, Vector3.new(0.8, 1.2, 0.8), CFrame.new(0.2, 1.3, 0), color, M.Wood, Enum.PartType.Ball)
		else
			part(m, Vector3.new(0.18, 2.6, 0.5), CFrame.new(0, 0.6, 0), color, M.Metal)
			part(m, Vector3.new(0.25, 0.2, 1.4), CFrame.new(0, -0.75, 0), rgb(90, 70, 50), M.Wood)
			part(m, Vector3.new(0.22, 0.8, 0.22), CFrame.new(0, -1.2, 0), rgb(110, 80, 50), M.Wood)
		end
	elseif def.Kind == "Armor" then
		part(m, Vector3.new(2, 2, 0.8), CFrame.new(), color, M.Metal)
		part(m, Vector3.new(0.7, 0.6, 0.85), CFrame.new(-1.2, 0.6, 0), color, M.Metal)
		part(m, Vector3.new(0.7, 0.6, 0.85), CFrame.new(1.2, 0.6, 0), color, M.Metal)
	else
		part(m, Vector3.one * 1.4, CFrame.Angles(0, 0.4, 0), color, M.SmoothPlastic)
	end
end

local function template(id: string): Model?
	if templates[id] then
		return templates[id]
	end
	local def = Config.Items[id]
	if not def then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = id
	local build = BUILD[id]
	if build then
		pcall(build, model)
	end
	if #model:GetChildren() == 0 then
		generic(model, id, def)
	end
	templates[id] = model
	return model
end

local function fill(frame: Frame, id: string?)
	local viewport = frame:FindFirstChild("View") :: ViewportFrame
	for _, child in viewport:GetChildren() do
		if not child:IsA("Camera") then
			child:Destroy()
		end
	end
	frame:SetAttribute("Item", id)
	local source = id and template(id)
	if not source then
		return
	end
	local model = source:Clone()
	model.Parent = viewport
	local cf, size = model:GetBoundingBox()
	local reach = math.max(size.X, size.Y, size.Z)
	local camera = viewport:FindFirstChildOfClass("Camera") :: Camera
	local direction = Vector3.new(0.9, 0.7, 1.2).Unit
	camera.CFrame = CFrame.lookAt(cf.Position + direction * reach * 2.4, cf.Position)
end

function ItemIcon.New(id: string?, size: UDim2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = "ItemIcon"
	frame.BackgroundTransparency = 1
	frame.Size = size or UDim2.fromOffset(40, 40)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "View"
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	-- (bright: viewport models look dull on a dark glass HUD otherwise)
	viewport.Ambient = rgb(215, 215, 225)
	viewport.LightColor = rgb(255, 255, 245)
	viewport.LightDirection = Vector3.new(-0.5, -1, -0.7)
	viewport.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	fill(frame, id)
	return frame
end

function ItemIcon.Set(frame: Frame, id: string?)
	if frame:GetAttribute("Item") ~= id then
		fill(frame, id)
	end
end

return ItemIcon
