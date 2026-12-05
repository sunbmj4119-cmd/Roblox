--[[
	Juice: the small things that make hits and rewards feel good.

	  Juice.Shake(power, seconds)        the camera shakes (decays smoothly)
	  Juice.Flash(model, color)          a model flashes (a hit)
	  Juice.Burst(position, color, n, kind)  a burst of chips / sparks / dust
	  Juice.ScreenFlash(color, alpha)    the whole screen flashes
	  Juice.Punch(fov)                   the view kicks out and settles
	  Juice.Feed(itemId, amount)         the pickup feed on the right
	                                     ("🌲 +12 Wood", same items merge)
	  low health: the screen edges pulse red with a heartbeat
]]
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local ItemIcon = require(Client.UI.ItemIcon)

local New, T = Lib.New, Lib.T
local player = Players.LocalPlayer
local Juice = {}

---------------------------------------------------------------------------
-- 📳 camera shake (trauma: shake = trauma², fades out)
---------------------------------------------------------------------------
local trauma = 0
local shakeFade = 2
local shaking = false
function Juice.Shake(power: number, seconds: number?)
	trauma = math.min(1, trauma + power)
	shakeFade = 1 / math.max(0.1, seconds or 0.4)
end

-- (your own hits shake your view; towers and friends hitting next to you don't)
local myTarget, myAttackAt = nil, 0
function Juice.MarkAttack(target: Instance?)
	myTarget, myAttackAt = target, os.clock()
end
function Juice.IsMine(model: Instance?): boolean
	return model ~= nil and model == myTarget and os.clock() - myAttackAt < 1
end

---------------------------------------------------------------------------
-- 🔭 a quick field-of-view kick
---------------------------------------------------------------------------
local baseFov = nil
function Juice.Punch(amount: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	baseFov = baseFov or camera.FieldOfView
	camera.FieldOfView = baseFov + amount
	TweenService:Create(camera, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { FieldOfView = baseFov }):Play()
end

RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if trauma > 0 then
		shaking = true
		trauma = math.max(0, trauma - shakeFade * dt)
		local s = trauma * trauma * 2.2
		local t = os.clock() * 40
		humanoid.CameraOffset = Vector3.new(math.noise(t, 1) * s, math.noise(t, 2) * s, math.noise(t, 3) * s * 0.5)
	elseif shaking then
		shaking = false
		humanoid.CameraOffset = Vector3.zero
	end
end)

---------------------------------------------------------------------------
-- ✨ a model flashes when hit (one Highlight at a time per model)
---------------------------------------------------------------------------
local flashing = {}
function Juice.Flash(model: Instance?, color: Color3?)
	if not model or not model:IsA("Model") or model.Parent == nil or flashing[model] then
		return
	end
	local highlight = New("Highlight", {
		FillColor = color or Color3.new(1, 1, 1),
		FillTransparency = 0.35,
		OutlineTransparency = 1,
		DepthMode = Enum.HighlightDepthMode.Occluded,
		Adornee = model,
		Parent = model,
	})
	flashing[model] = true
	TweenService:Create(highlight, TweenInfo.new(0.16), { FillTransparency = 1 }):Play()
	task.delay(0.17, function()
		flashing[model] = nil
		highlight:Destroy()
	end)
end

---------------------------------------------------------------------------
-- 💥 particle bursts: chips (wood / stone), sparks (ore, crits), dust
---------------------------------------------------------------------------
local TEXTURE = {
	Chips = "rbxasset://textures/particles/sparkles_main.dds",
	Sparks = "rbxasset://textures/particles/sparkles_main.dds",
	Dust = "rbxasset://textures/particles/smoke_main.dds",
	Confetti = "rbxasset://textures/particles/sparkles_main.dds",
}
-- (a budget: a big raid with many towers firing can't flood the screen)
local budget, budgetAt = 30, os.clock()
function Juice.Burst(position: Vector3, color: Color3, count: number?, kind: string?)
	local now = os.clock()
	budget = math.min(30, budget + (now - budgetAt) * 30)
	budgetAt = now
	if budget < 1 then
		return
	end
	budget -= 1
	kind = kind or "Chips"
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.5
	holder.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEXTURE[kind] or TEXTURE.Chips
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(180, 180)
	if kind == "Dust" then
		emitter.Color = ColorSequence.new(color)
		emitter.Size = NumberSequence.new(1.2, 3.5)
		emitter.Transparency = NumberSequence.new(0.35, 1)
		emitter.Lifetime = NumberRange.new(0.5, 0.9)
		emitter.Speed = NumberRange.new(3, 7)
		emitter.Acceleration = Vector3.new(0, 2, 0)
	elseif kind == "Confetti" then
		emitter.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 80)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 220, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 255, 120)),
		})
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new(0.5, 0.2)
		emitter.Lifetime = NumberRange.new(1, 1.8)
		emitter.Speed = NumberRange.new(14, 24)
		emitter.Acceleration = Vector3.new(0, -22, 0)
		emitter.SpreadAngle = Vector2.new(50, 50)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.RotSpeed = NumberRange.new(-200, 200)
	else
		emitter.Color = ColorSequence.new(color)
		emitter.LightEmission = if kind == "Sparks" then 0.9 else 0.1
		emitter.Size = NumberSequence.new(if kind == "Sparks" then 0.35 else 0.45, 0)
		emitter.Lifetime = NumberRange.new(0.35, 0.7)
		emitter.Speed = NumberRange.new(10, 18)
		emitter.Acceleration = Vector3.new(0, -30, 0)
		emitter.Drag = 2
	end
	emitter.Parent = holder
	holder.Parent = workspace
	emitter:Emit(count or 10)
	Debris:AddItem(holder, 2.5)
end

---------------------------------------------------------------------------
-- 🟥 the whole screen flashes
---------------------------------------------------------------------------
local screen = New("Frame", {
	Name = "ScreenFlash",
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 0,
	Parent = Root.Overlay,
})
function Juice.ScreenFlash(color: Color3, alpha: number?)
	screen.BackgroundColor3 = color
	screen.BackgroundTransparency = 1 - (alpha or 0.35)
	TweenService:Create(screen, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
end

---------------------------------------------------------------------------
-- 🫀 low health: red edges pulse with a heartbeat
---------------------------------------------------------------------------
-- (two see-through frames: one fades in from the left / right edges, one
-- from the top / bottom - no image needed)
local edges = {}
for _, rotation in { 0, 90 } do
	table.insert(
		edges,
		New("Frame", {
			Name = "LowHealth",
			BackgroundColor3 = Color3.fromRGB(255, 20, 20),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 0,
			Parent = Root.Overlay,
		}, {
			New("UIGradient", {
				Rotation = rotation,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.16, 1),
					NumberSequenceKeypoint.new(0.84, 1),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
		})
	)
end
local function setEdges(transparency: number)
	for _, frame in edges do
		frame.BackgroundTransparency = transparency
	end
end
local nextBeat = 0
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local low = humanoid and humanoid.Health > 0 and humanoid.Health / math.max(1, humanoid.MaxHealth) < 0.3
	if not low then
		setEdges(1)
		return
	end
	local clock = os.clock()
	local pulse = (math.sin(clock * 7) + 1) / 2
	setEdges(0.45 + 0.4 * (1 - pulse))
	if clock >= nextBeat then
		nextBeat = clock + 0.9
		Lib.PlaySound("Heartbeat")
	end
end)

---------------------------------------------------------------------------
-- 📦 the pickup feed (right side): "🌲 +12 Wood", same items merge
---------------------------------------------------------------------------
local feed = Root.Cluster("Feed", Vector2.new(1, 1), UDim2.new(1, -12, 0.62, 0), UDim2.fromOffset(230, 220))
New("UIListLayout", {
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = feed,
})
local rows = {} -- [itemId] = { Frame, Label, Amount, Until }
local order = 0
local MAX_ROWS = 5

local function fade(id: string, row)
	local token = row.Until
	task.delay(row.Until - os.clock(), function()
		if rows[id] ~= row or row.Until ~= token then
			return -- (topped up since: it stays longer)
		end
		rows[id] = nil
		TweenService:Create(row.Frame, TweenInfo.new(0.35), { Position = UDim2.fromOffset(60, 0), BackgroundTransparency = 1 }):Play()
		TweenService:Create(row.Label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		task.wait(0.36)
		row.Frame:Destroy()
	end)
end

function Juice.Feed(id: string, amount: number)
	local def = Config.Items[id]
	if not def or amount <= 0 then
		return
	end
	local row = rows[id]
	if row then
		row.Amount += amount
		row.Label.Text = "+" .. Util.Format(row.Amount) .. "  " .. T(def.Name)
		row.Until = os.clock() + 2.8
		Lib.Pop(row.Frame)
		fade(id, row)
		return
	end
	order += 1
	local frame = New("Frame", {
		BackgroundColor3 = Color3.fromRGB(16, 18, 28),
		BackgroundTransparency = 0.25,
		Size = UDim2.fromOffset(220, 38),
		LayoutOrder = order,
		Parent = feed,
	}, { Lib.Corner(10), Lib.Stroke(def.Color, 1.5, 0.3) })
	local icon = ItemIcon.New(id, UDim2.fromOffset(34, 34))
	icon.Position = UDim2.fromOffset(4, 2)
	icon.Parent = frame
	local label = Lib.Text({
		Text = "+" .. Util.Format(amount) .. "  " .. T(def.Name),
		TextColor3 = def.Color:Lerp(Color3.new(1, 1, 1), 0.45),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -46, 1, -8),
		Position = UDim2.fromOffset(42, 4),
		MaxTextSize = 18,
		Parent = frame,
	})
	row = { Frame = frame, Label = label, Amount = amount, Until = os.clock() + 2.8 }
	rows[id] = row
	Lib.Pop(frame)
	fade(id, row)
	-- (never more than a few rows: the oldest goes first)
	local list = {}
	for key, other in rows do
		table.insert(list, { Key = key, Row = other })
	end
	if #list > MAX_ROWS then
		table.sort(list, function(a, b)
			return a.Row.Frame.LayoutOrder < b.Row.Frame.LayoutOrder
		end)
		for i = 1, #list - MAX_ROWS do
			rows[list[i].Key] = nil
			list[i].Row.Frame:Destroy()
		end
	end
end

return Juice
