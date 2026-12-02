--[[
	ArtService: 🎨 free Creator Store models (in the game owner's inventory)
	replace the plain-part placeholders WorldService builds:

	  Decor = "Tree"      -> one of Yasu's stylized trees, leaves tinted
	  Decor = "Rock"      -> a low-poly rock
	  Decor = "Crystal"   -> a crystal tinted with the placeholder's Tint
	  Decor = "Bush" / "Flower" / "Mushroom" / "Grass"

	Packs load at server start (InsertService:LoadAsset). Every script in them
	is removed, every part is anchored and kept out of taps / touches. If a
	pack can't load, its placeholders simply stay as they are.
]]
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Art = {}
local kits = {} -- [kind] = { Model }
local storage: Folder? = nil
Art.Loaded = 0
Art.Swapped = 0
Art.Ready = false

local SAFE_CLASSES = {
	Model = true,
	Folder = true,
	Part = true,
	MeshPart = true,
	UnionOperation = true,
	WedgePart = true,
	SpecialMesh = true,
	SurfaceAppearance = true,
	Texture = true,
	Decal = true,
	Attachment = true,
	WeldConstraint = true,
	Weld = true,
	PointLight = true,
	SpotLight = true,
	ParticleEmitter = true,
}

-- only shapes, looks and lights survive (no scripts, sounds, guis, ...)
local function sanitize(root: Instance)
	for _, d in root:GetDescendants() do
		if not SAFE_CLASSES[d.ClassName] and d.Parent then
			d:Destroy()
		end
	end
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = true
			d.Locked = true
		end
	end
end

local function asModel(item: Instance): Model?
	if item:IsA("Model") then
		return item
	elseif item:IsA("BasePart") then
		local model = Instance.new("Model")
		model.Name = item.Name
		item.Parent = model
		return model
	end
	return nil
end

local function add(kind: string, item: Instance)
	local model = asModel(item)
	if not model then
		return
	end
	local _, size = model:GetBoundingBox()
	if size.Y < 0.3 or size.Y > 400 then
		return
	end
	kits[kind] = kits[kind] or {}
	model.Parent = storage
	table.insert(kits[kind], model)
end

-- the one object in a pack (descend through single-child wrappers)
local function core(asset: Instance): Instance
	local node = asset
	while #node:GetChildren() == 1 and (node:GetChildren()[1]:IsA("Model") or node:GetChildren()[1]:IsA("Folder")) do
		node = node:GetChildren()[1]
	end
	if #node:GetChildren() == 1 then
		return node:GetChildren()[1]
	end
	return node
end

local function usePack(pack, asset: Instance)
	sanitize(asset)
	if pack.Kind == "Yasu" then
		local root = asset:FindFirstChildWhichIsA("Folder", true)
		local trees = root and root:FindFirstChild("Models_Trees")
		local bushes = root and root:FindFirstChild("Models_Bushes")
		for _, item in (trees and trees:FindFirstChild("Models") or Instance.new("Folder")):GetChildren() do
			add("Tree", item)
		end
		for _, item in (bushes and bushes:FindFirstChild("Models") or Instance.new("Folder")):GetChildren() do
			add("Bush", item)
		end
	elseif pack.Kind == "Rock" then
		local node = core(asset)
		for _, item in node:GetChildren() do
			add("Rock", item)
		end
	else
		add(pack.Kind, core(asset))
	end
	asset:Destroy()
	Art.Loaded += 1
end

-- Roblox sometimes times out on an asset: try a pack 3 times before giving up
local function loadPack(pack): boolean
	for attempt = 1, 3 do
		local ok, asset = pcall(function()
			return InsertService:LoadAsset(pack.Id)
		end)
		if ok and asset then
			usePack(pack, asset)
			return true
		end
		warn(string.format("[Art] pack %d (%s) didn't load (try %d): %s", pack.Id, pack.Kind, attempt, tostring(asset)))
		local text = tostring(asset)
		if string.find(text, "not authorized", 1, true) or string.find(text, "403", 1, true) then
			return false -- (not in the owner's inventory: retrying won't help)
		end
		task.wait(attempt * 2)
	end
	return false
end

---------------------------------------------------------------------------
-- placing
---------------------------------------------------------------------------
local function hash(position: Vector3): number
	return math.abs(math.floor(position.X * 7.13 + position.Z * 3.71 + position.Y * 1.3))
end

-- a copy of a template: `height` tall (or `width` wide), standing on `base`, turned by `yaw`
local function place(template: Model, base: Vector3, height: number, yaw: number, width: number?): Model
	local model = template:Clone()
	local _, size = model:GetBoundingBox()
	local across = math.max(size.X, size.Z)
	local factor = if width and across > 0 then width / across elseif size.Y > 0 then height / size.Y else 1
	pcall(function()
		model:ScaleTo(model:GetScale() * factor)
	end)
	model:PivotTo(CFrame.new(model:GetPivot().Position) * CFrame.Angles(0, yaw, 0))
	local cf, box = model:GetBoundingBox()
	local bottom = Vector3.new(cf.Position.X, cf.Position.Y - box.Y / 2, cf.Position.Z)
	model:PivotTo(model:GetPivot() + (base - bottom) - Vector3.new(0, 0.35, 0))
	return model
end

local function tintLeaves(model: Model, color: Color3)
	for _, d in model:GetDescendants() do
		if d:IsA("SurfaceAppearance") and d.Parent and string.find(d.Parent.Name, "Canopy") then
			pcall(function()
				(d :: any).Color = color
			end)
		elseif d:IsA("BasePart") and string.find(d.Name, "Canopy") then
			d.Color = color
		end
	end
end

local function tint(model: Model, color: Color3)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Color = color
			if d:IsA("UnionOperation") then
				d.UsePartColor = true
			end
		end
	end
end

local function treeColor(n: number): Color3
	local colors = Config.Art.TreeColors
	if (n % 100) / 100 < Config.Art.CandyShare then
		return colors[5 + (n % (#colors - 4))]
	end
	return colors[1 + (n % 4)]
end

local COLLIDE = {
	Tree = true,
	Rock = true,
	Fence = true,
	House = true,
	Well = true,
	Stall = true,
	Wagon = true,
	Tent = true,
	Lantern = true,
	Watchtower = true,
}
-- (the real trees stand a bit taller than the old ball trees: grander)
local HEIGHT_SCALE = { Tree = 1 }

-- a finished art model: `height` tall standing on `base` (nil if that kit
-- isn't loaded). tint: leaves (trees) / the whole thing (rocks, crystals)
local function make(kind: string, base: Vector3, height: number, tintColor: Color3?, yaw: number?, width: number?): Model?
	if kind == "Crystal" and not kits.Crystal then
		kind = "Cluster"
	end
	local list = kits[kind]
	if not list or #list == 0 then
		return nil
	end
	local n = hash(base)
	local model = place(
		list[(n % #list) + 1],
		base,
		height * (HEIGHT_SCALE[kind] or 1),
		if typeof(yaw) == "number" then yaw else (n % 628) / 100,
		if typeof(width) == "number" then width else nil
	)
	model.Name = tostring(kind)
	model:SetAttribute("Art", kind)
	if kind == "Tree" then
		tintLeaves(model, if typeof(tintColor) == "Color3" then tintColor else treeColor(n))
	elseif typeof(tintColor) == "Color3" and (kind == "Crystal" or kind == "Rock") then
		tint(model, tintColor)
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			-- trunks and rocks are solid, leaves / plants are not
			d.CanCollide = COLLIDE[kind] == true and not string.find(d.Name, "Canopy")
		end
	end
	return model
end

-- a real model for a resource node / decor right now (nil = not loaded yet)
function Art:Make(kind: string, base: Vector3, height: number, tintColor: Color3?): Model?
	local ok, model = pcall(make, kind, base, height, tintColor)
	return if ok then model else nil
end

-- swap one placeholder (a Model or a BasePart with a Decor attribute)
local function swap(placeholder: Instance): boolean
	local kind = placeholder:GetAttribute("Decor")
	local base = placeholder:GetAttribute("Base")
	if typeof(base) ~= "Vector3" then
		local pivot = if placeholder:IsA("Model")
			then placeholder:GetPivot().Position
			elseif placeholder:IsA("BasePart") then placeholder.Position
			else nil
		if not pivot then
			return false
		end
		base = pivot
	end
	local model = make(
		kind,
		base,
		placeholder:GetAttribute("Height") or 6,
		placeholder:GetAttribute("Tint"),
		placeholder:GetAttribute("Yaw"),
		placeholder:GetAttribute("Width")
	)
	if not model then
		return false
	end
	model.Parent = placeholder.Parent
	if placeholder:GetAttribute("KeepLabel") then
		-- the old shape goes invisible but its labels, prompts and lights stay
		local parts = if placeholder:IsA("BasePart") then { placeholder } else {}
		for _, d in placeholder:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		-- (prompts inside the new model must still be reachable)
		for _, d in placeholder:GetDescendants() do
			if d:IsA("ProximityPrompt") then
				d.RequiresLineOfSight = false
			end
		end
		for _, part in parts do
			part.Transparency = 1
			part.CanCollide = false
			for _, child in part:GetChildren() do
				if child:IsA("Decal") or child:IsA("Texture") or child:IsA("Fire") or child:IsA("Smoke") then
					child:Destroy()
				end
			end
		end
		placeholder:SetAttribute("Decor", nil)
		return true
	end
	-- (keep any glow the placeholder had)
	local firstPart = model:FindFirstChildWhichIsA("BasePart", true)
	for _, light in placeholder:GetDescendants() do
		if light:IsA("PointLight") and firstPart then
			light.Parent = firstPart
		end
	end
	placeholder:Destroy()
	return true
end

function Art:SwapAll(root: Instance)
	local list = {}
	for _, d in root:GetDescendants() do
		if d:GetAttribute("Decor") and (d:IsA("Model") or d:IsA("BasePart")) then
			table.insert(list, d)
		end
	end
	local swapped = 0
	for i, placeholder in list do
		if placeholder.Parent then
			local ok, done = pcall(swap, placeholder)
			if ok and done then
				swapped += 1
			elseif not ok then
				warn("[Art] swap failed: " .. tostring(done))
			end
		end
		if i % 40 == 0 then
			task.wait() -- (spread the work over a few frames)
		end
	end
	self.Swapped += swapped
	return swapped
end

function Art:Count(kind: string): number
	return if kits[kind] then #kits[kind] else 0
end

-- a credits sign by the spawn (the rock pack asks for credit)
local function credits()
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Plaza")
	if not hub or hub:FindFirstChild("ArtCredits") then
		return
	end
	local board = Instance.new("Part")
	board.Name = "ArtCredits"
	board.Anchored = true
	board.Size = Vector3.new(10, 3.2, 0.4)
	board.CFrame = CFrame.new(-14, 2.2, 34) * CFrame.Angles(0, math.rad(-25), 0)
	board.Color = Color3.fromRGB(40, 34, 30)
	board.Material = Enum.Material.Wood
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 60
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextWrapped = true
	label.TextScaled = true
	label.Font = Enum.Font.GothamMedium
	label.TextColor3 = Color3.fromRGB(240, 230, 210)
	label.Text = Config.Art.Credits
	label.Parent = gui
	gui.Parent = board
	board.Parent = hub
end

local ServicesRef = nil
function Art:Init(services)
	ServicesRef = services
end

function Art:Start()
	storage = Instance.new("Folder")
	storage.Name = "ArtKits"
	storage.Parent = ServerStorage
	task.spawn(function()
		-- all packs at once (one slow pack doesn't hold up the rest)
		local pending = #Config.Art.Packs
		for _, pack in Config.Art.Packs do
			task.spawn(function()
				pcall(loadPack, pack)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 60
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
		local function swapNow()
			local map = workspace:FindFirstChild("Map")
			if map then
				local swapped = self:SwapAll(map)
				-- (the new models are obstacles enemies must walk around)
				if ServicesRef and ServicesRef.WorldService then
					pcall(ServicesRef.WorldService.ScanObstacles, ServicesRef.WorldService)
				end
				print(string.format("[Art] %d/%d packs loaded, %d decor swapped", Art.Loaded, #Config.Art.Packs, swapped))
			end
		end
		swapNow()
		if Art.Loaded > 0 then
			pcall(credits)
		end
		Art.Ready = true
		-- a pack that came in late: swap its placeholders when it arrives
		if pending > 0 then
			while pending > 0 and os.clock() < deadline + 240 do
				task.wait(1)
			end
			swapNow()
		end
	end)
end

return Art
