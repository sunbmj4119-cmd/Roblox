--[[
	Machines: makes the factory look alive.
	  - every part named "Spin" in a base turns (saw blades, gears, drills);
	    its child parts (gear teeth) turn with it. Attribute Axis "Y" turns it
	    like a drill, else around its own X axis; Speed = radians / second.
	  - when a machine makes something, little blocks of that material hop
	    from the machine to your heart fire (where your goods "go").
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Client = script.Parent.Parent
local Net = require(Client.Net)

local player = Players.LocalPlayer
local RANGE = 160

---------------------------------------------------------------------------
-- spinning parts
---------------------------------------------------------------------------
local spinners = {} -- [part] = { Base, Kids = { {Part, Offset} }, Axis, Speed, Phase }

local function track(part: Instance)
	if not part:IsA("BasePart") or part.Name ~= "Spin" or spinners[part] or not part:IsDescendantOf(workspace) then
		return
	end
	local kids = {}
	for _, child in part:GetDescendants() do
		if child:IsA("BasePart") then
			table.insert(kids, { Part = child, Offset = part.CFrame:ToObjectSpace(child.CFrame) })
		end
	end
	spinners[part] = {
		Base = part.CFrame,
		Kids = kids,
		Axis = part:GetAttribute("Axis") or "X",
		Speed = part:GetAttribute("Speed") or 3,
		Phase = math.random() * 6,
	}
	part.AncestryChanged:Connect(function(_, parent)
		if not parent then
			spinners[part] = nil
		end
	end)
	-- (teeth can replicate a moment after the wheel)
	part.ChildAdded:Connect(function(child)
		local spin = spinners[part]
		if spin and child:IsA("BasePart") then
			-- the wheel may already be turned: store the offset from its unturned frame
			table.insert(spin.Kids, { Part = child, Offset = spin.Base:ToObjectSpace(child.CFrame) })
		end
	end)
end

task.spawn(function()
	local map = workspace:WaitForChild("Map", 60)
	local bases = map and map:WaitForChild("Bases", 60)
	if not bases then
		return
	end
	for _, d in bases:GetDescendants() do
		track(d)
	end
	bases.DescendantAdded:Connect(function(d)
		-- (children of a new spinner arrive right after it)
		task.defer(track, d)
	end)
end)

---------------------------------------------------------------------------
-- heart fire flames: flicker, and burn lower when the heart is hurt
---------------------------------------------------------------------------
local flames = {} -- [part] = { Mesh, Phase, Alpha, Hearth }

local function trackFlame(part: Instance)
	if not part:IsA("BasePart") or part.Name ~= "Flame" or flames[part] then
		return
	end
	local mesh = part:FindFirstChildOfClass("SpecialMesh") or part:WaitForChild("Mesh", 5)
	local hearth = part.Parent
	if not mesh or not hearth or not part:IsDescendantOf(workspace) then
		return
	end
	flames[part] = { Mesh = mesh, Phase = part:GetAttribute("Phase") or 0, Alpha = part:GetAttribute("Alpha") or 0.3, Hearth = hearth }
	part.AncestryChanged:Connect(function(_, parent)
		if not parent then
			flames[part] = nil
		end
	end)
end

task.spawn(function()
	local map = workspace:WaitForChild("Map", 60)
	local bases = map and map:WaitForChild("Bases", 60)
	if not bases then
		return
	end
	for _, d in bases:GetDescendants() do
		task.spawn(trackFlame, d)
	end
	bases.DescendantAdded:Connect(function(d)
		task.defer(trackFlame, d)
	end)
end)

RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local clock = os.clock()
	for part, flame in flames do
		if (part.Position - eye).Magnitude < RANGE then
			local life = flame.Hearth:GetAttribute("Life")
			life = if type(life) == "number" then life else 1
			local wave = math.sin(clock * 9 + flame.Phase) * 0.5 + math.sin(clock * 15.3 + flame.Phase * 2) * 0.3
			local height = (0.35 + 0.65 * life) * (1 + wave * 0.12)
			local width = 0.55 + 0.45 * life
			flame.Mesh.Scale = Vector3.new(width * (1 - wave * 0.05), height, width * (1 - wave * 0.05))
			flame.Mesh.Offset = Vector3.new(0, (height - 1) * part.Size.Y * 0.5, 0)
			part.Transparency = if life <= 0 then 1 else flame.Alpha
		end
	end
	for part, spin in spinners do
		if (part.Position - eye).Magnitude < RANGE then
			local angle = spin.Phase + clock * spin.Speed
			local cf = spin.Base * (if spin.Axis == "Y" then CFrame.Angles(0, angle, 0) else CFrame.Angles(angle, 0, 0))
			part.CFrame = cf
			for _, kid in spin.Kids do
				kid.Part.CFrame = cf * kid.Offset
			end
		end
	end
end)

---------------------------------------------------------------------------
-- goods hop home
---------------------------------------------------------------------------
local function hearthPosition(): Vector3?
	local index = player:GetAttribute("PlotIndex")
	local map = workspace:FindFirstChild("Map")
	local plot = map and index and map.Bases:FindFirstChild("Plot_" .. tostring(index))
	local hearth = plot and plot:FindFirstChild("Hearth")
	return if hearth and hearth:IsA("Model") and hearth.PrimaryPart then hearth.PrimaryPart.Position else nil
end

local function hop(from: Vector3, to: Vector3, color: Color3, delay: number)
	task.delay(delay, function()
		local block = Instance.new("Part")
		block.Anchored = true
		block.CanCollide = false
		block.CanQuery = false
		block.CanTouch = false
		block.Size = Vector3.one * 0.7
		block.Color = color
		block.Material = Enum.Material.SmoothPlastic
		block.Parent = workspace
		local start = os.clock()
		local duration = math.clamp((to - from).Magnitude / 30, 0.5, 1.4)
		local height = 4 + (to - from).Magnitude * 0.15
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.min(1, (os.clock() - start) / duration)
			local p = from:Lerp(to, t) + Vector3.new(0, math.sin(t * math.pi) * height, 0)
			block.CFrame = CFrame.new(p) * CFrame.Angles(t * 6, t * 4, 0)
			if t >= 1 then
				connection:Disconnect()
				TweenService:Create(block, TweenInfo.new(0.15), { Size = Vector3.zero }):Play()
				Debris:AddItem(block, 0.2)
			end
		end)
	end)
end

Net.On("Produced", function(model, items)
	local base = typeof(model) == "Instance" and model:IsA("Model") and model.PrimaryPart
	local home = hearthPosition()
	if not base or not home or type(items) ~= "table" then
		return
	end
	local camera = workspace.CurrentCamera
	if camera and (base.Position - camera.CFrame.Position).Magnitude > RANGE then
		return
	end
	local from = base.Position + Vector3.new(0, base.Size.Y / 2 + 1, 0)
	local n = 0
	for id, amount in items do
		local def = Config.Items[id]
		if def and amount > 0 then
			for _ = 1, math.min(3, amount) do
				hop(from, home + Vector3.new(0, 3, 0), def.Color, n * 0.12)
				n += 1
			end
		end
	end
end)

return {}
