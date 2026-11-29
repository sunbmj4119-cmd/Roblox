--[[
	Guide: a glowing line from you to where you should go + a 📍 marker.

	  1. "📍 show me" from the crafting book (90 s, or until you're there)
	  2. dusk / night and you're not home -> your home
	  3. the tutorial step: the nearest tree / rock / bush, or home
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local State = require(Client.State)
local Lib = require(Client.UI.Lib)

local T = Lib.T
local player = Players.LocalPlayer
local Guide = {}

local holder = Instance.new("Part")
holder.Name = "GuideTarget"
holder.Anchored = true
holder.CanCollide = false
holder.CanQuery = false
holder.CanTouch = false
holder.Transparency = 1
holder.Size = Vector3.one
local targetAttachment = Instance.new("Attachment")
targetAttachment.Parent = holder
local marker = Instance.new("BillboardGui")
marker.Size = UDim2.fromOffset(200, 60)
marker.StudsOffsetWorldSpace = Vector3.new(0, 6, 0)
marker.AlwaysOnTop = true
marker.LightInfluence = 0
marker.Parent = holder
local markerText =
	Lib.Text({ Text = "", Size = UDim2.fromScale(1, 1), MaxTextSize = 24, TextColor3 = Color3.fromRGB(255, 235, 140), Parent = marker })
local beam = Instance.new("Beam")
beam.Attachment1 = targetAttachment
beam.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110))
beam.Transparency = NumberSequence.new(0.3, 0.8)
beam.Width0 = 0.6
beam.Width1 = 0.6
beam.FaceCamera = true
beam.LightEmission = 1
beam.TextureMode = Enum.TextureMode.Wrap
beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
beam.TextureSpeed = 2
beam.Parent = holder

local showMe = nil -- { Position, Label, Until }

function Guide.ShowMe(position: Vector3, label: string?)
	showMe = { Position = position, Label = label or T("📍 Here!"), Until = os.clock() + 90 }
end

local function root(): BasePart?
	local character = player.Character
	local r = character and character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function homePosition(): Vector3?
	local index = player:GetAttribute("PlotIndex")
	local map = workspace:FindFirstChild("Map")
	local plot = map and index and map.Bases:FindFirstChild("Plot_" .. tostring(index))
	local hearth = plot and plot:FindFirstChild("Hearth")
	return if hearth and hearth:IsA("Model") and hearth.PrimaryPart then hearth.PrimaryPart.Position else nil
end

local function nearestNode(kinds: { [string]: boolean }, from: Vector3): Vector3?
	local map = workspace:FindFirstChild("Map")
	local nodes = map and map:FindFirstChild("Nodes")
	local best, bestDistance = nil, math.huge
	for _, model in if nodes then nodes:GetChildren() else {} do
		if kinds[model:GetAttribute("Node") or ""] and not model:GetAttribute("Depleted") and model.PrimaryPart then
			local d = Util.FlatDistance(model.PrimaryPart.Position, from)
			if d < bestDistance then
				best, bestDistance = model.PrimaryPart.Position, d
			end
		end
	end
	return best
end

local function pickTarget(r: BasePart): (Vector3?, string?)
	if showMe then
		if os.clock() > showMe.Until or Util.FlatDistance(showMe.Position, r.Position) < 10 then
			showMe = nil
		else
			return showMe.Position, showMe.Label
		end
	end
	local phase = workspace:GetAttribute("Phase")
	local atHome = player:GetAttribute("AtHome") == true
	local home = homePosition()
	if (phase == "Dusk" or phase == "Night") and not atHome and home then
		return home, T("🏠 Go home and defend!")
	end
	local data = State.Data
	local tutorial = data and data.Tutorial
	local step = tutorial and not tutorial.Done and Config.Tutorial.Steps[tutorial.Step]
	if not step then
		return nil
	end
	if step.Id == "Wood" then
		return nearestNode({ Tree = true, Pine = true }, r.Position), T("🪓 Chop!")
	elseif step.Id == "Stone" then
		return nearestNode({ Rock = true }, r.Position), T("⛏️ Mine!")
	elseif step.Id == "Eat" then
		if Util.Count(data, "Berries") > 0 then
			return nil
		end
		return nearestNode({ Bush = true }, r.Position), T("🍓 Berries!")
	elseif not atHome and home then
		return home, T("🏠 Home")
	end
	return nil
end

local lastPick = 0
local target, label = nil, nil
RunService.Heartbeat:Connect(function()
	local r = root()
	if not r then
		holder.Parent = nil
		return
	end
	if os.clock() - lastPick > 0.3 then
		lastPick = os.clock()
		target, label = pickTarget(r)
	end
	if not target then
		holder.Parent = nil
		return
	end
	local attachment = r:FindFirstChild("GuideFrom") or Instance.new("Attachment")
	attachment.Name = "GuideFrom"
	attachment.Position = Vector3.new(0, -2, 0)
	attachment.Parent = r
	beam.Attachment0 = attachment
	holder.Position = target + Vector3.new(0, 1, 0)
	markerText.Text = (label or "") .. "\n" .. math.floor(Util.FlatDistance(target, r.Position)) .. "m"
	holder.Parent = workspace
end)

return Guide
