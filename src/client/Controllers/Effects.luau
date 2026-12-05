--[[
	Effects: the juice. Damage numbers, arrows / cannonballs / lightning,
	explosions and boss slams, wobbling trees and rocks with "+3 🌲", a red
	flash when you get hurt, machine output popping up, discoveries.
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
local Net = require(Client.Net)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local HUD = require(Client.Controllers.HUD)
local Juice = require(Client.Controllers.Juice)

local New, C, T = Lib.New, Lib.Colors, Lib.T
local player = Players.LocalPlayer

local function myRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function near(position: Vector3, range: number): boolean
	local root = myRoot()
	return root ~= nil and (root.Position - position).Magnitude <= range
end

-- how hard something far away shakes you (1 right on top, 0 past range)
local function closeness(position: Vector3, range: number): number
	local root = myRoot()
	return if root then math.clamp(1 - (root.Position - position).Magnitude / range, 0, 1) else 0
end

-- floating text in the world
local function floatText(position: Vector3, text: string, color: Color3, size: number?)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.Position = position
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 50)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = part
	local label = Lib.Text({ Text = text, TextColor3 = color, Size = UDim2.fromScale(1, 1), MaxTextSize = size or 30, Parent = gui })
	part.Parent = workspace
	TweenService
		:Create(part, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = position + Vector3.new(0, 5, 0) })
		:Play()
	TweenService:Create(label, TweenInfo.new(0.9), { TextTransparency = 1 }):Play()
	Debris:AddItem(part, 1)
end

local function rootOf(model: Instance?): BasePart?
	if not model then
		return nil
	end
	local r = model:FindFirstChild("HumanoidRootPart") or (model:IsA("Model") and model.PrimaryPart)
	return if r and r:IsA("BasePart") then r else nil
end

-- 💥 damage numbers on enemies
-- (the server tells everyone; only your own hits shake your view)
Net.On("EnemyHit", function(model, amount, crit)
	local r = rootOf(model)
	if r and near(r.Position, 120) then
		floatText(
			r.Position + Vector3.new(math.random(-10, 10) / 10, 3, 0),
			(if crit then "💥" else "") .. tostring(amount),
			if crit then C.Gold else Color3.new(1, 1, 1),
			if crit then 40 else 28
		)
		Juice.Flash(model, if crit then Color3.fromRGB(255, 220, 90) else Color3.new(1, 1, 1))
		Juice.Burst(
			r.Position + Vector3.new(0, 1, 0),
			if crit then C.Gold else Color3.fromRGB(255, 240, 220),
			if crit then 16 else 7,
			"Sparks"
		)
		local mine = Juice.IsMine(model)
		if crit then
			Lib.PlaySound("Crit", if mine then 0.9 else 0.5)
			if mine then
				Juice.Shake(0.32, 0.3)
			end
		else
			Lib.PlaySound("Hit", if mine then 0.7 else 0.4)
			if mine then
				Juice.Shake(0.14, 0.2)
			end
		end
	end
end)

Net.On("EnemyDied", function(model, position, boss)
	if typeof(position) ~= "Vector3" or not near(position, 160) then
		return
	end
	local burst = Instance.new("Part")
	burst.Anchored = true
	burst.CanCollide = false
	burst.CanQuery = false
	burst.Transparency = 1
	burst.Size = Vector3.one
	burst.Position = position
	burst.Parent = workspace
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(200, 200, 200))
	smoke.Size = NumberSequence.new(2, 5)
	smoke.Transparency = NumberSequence.new(0.4, 1)
	smoke.Lifetime = NumberRange.new(0.6, 1)
	smoke.Speed = NumberRange.new(4, 8)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rate = 0
	smoke.Parent = burst
	smoke:Emit(if boss then 60 else 18)
	Debris:AddItem(burst, 2)
	Juice.Burst(position + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 210, 120), if boss then 50 else 14, "Sparks")
	Lib.PlaySound("Kill", if near(position, 40) then 0.8 else 0.45)
	if near(position, 18) then
		Juice.Shake(0.22, 0.3)
	end
	if boss then
		local titan = typeof(model) == "Instance" and model:GetAttribute("Enemy") == "Titan"
		HUD.Banner(if titan then T("🗿 THE TITAN FALLS!") else T("👑 THE WARLORD FALLS!"), nil, C.Gold, 3)
		Juice.Burst(position + Vector3.new(0, 3, 0), C.Gold, 80, "Confetti")
		Juice.Shake(0.6, 0.9)
		Juice.ScreenFlash(C.Gold, 0.3)
		Lib.PlaySound("Victory")
	end
end)

-- 🏹 shots: arrows, cannonballs, lightning
local SHOT_COLORS =
	{ Arrow = Color3.fromRGB(230, 220, 190), Cannonball = Color3.fromRGB(40, 40, 45), Lightning = Color3.fromRGB(140, 230, 255) }
Net.On("Shot", function(from, to, kind)
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" or not near(from, 220) then
		return
	end
	if kind == "Lightning" then
		local a0 = Instance.new("Attachment")
		local a1 = Instance.new("Attachment")
		local holder = workspace.Terrain
		a0.WorldPosition = from
		a1.WorldPosition = to
		a0.Parent = holder
		a1.Parent = holder
		local bolt = Instance.new("Beam")
		bolt.Attachment0 = a0
		bolt.Attachment1 = a1
		bolt.Color = ColorSequence.new(SHOT_COLORS.Lightning)
		bolt.LightEmission = 1
		bolt.Width0 = 0.8
		bolt.Width1 = 0.8
		bolt.Segments = 8
		bolt.CurveSize0 = math.random(-4, 4)
		bolt.CurveSize1 = math.random(-4, 4)
		bolt.FaceCamera = true
		bolt.Parent = holder
		Debris:AddItem(bolt, 0.18)
		Debris:AddItem(a0, 0.18)
		Debris:AddItem(a1, 0.18)
		return
	end
	local shot = Instance.new("Part")
	shot.Anchored = true
	shot.CanCollide = false
	shot.CanQuery = false
	shot.CanTouch = false
	shot.Color = SHOT_COLORS[kind] or SHOT_COLORS.Arrow
	shot.Material = if kind == "Cannonball" then Enum.Material.Metal else Enum.Material.Wood
	if kind == "Cannonball" then
		shot.Shape = Enum.PartType.Ball
		shot.Size = Vector3.one * 1.2
	else
		shot.Size = Vector3.new(0.15, 0.15, 2.4)
	end
	shot.CFrame = CFrame.lookAt(from, to)
	shot.Parent = workspace
	local trail0 = Instance.new("Attachment")
	trail0.Position = Vector3.new(0, 0.1, 0)
	trail0.Parent = shot
	local trail1 = Instance.new("Attachment")
	trail1.Position = Vector3.new(0, -0.1, 0)
	trail1.Parent = shot
	local trail = Instance.new("Trail")
	trail.Attachment0 = trail0
	trail.Attachment1 = trail1
	trail.Lifetime = 0.2
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Parent = shot
	local distance = (to - from).Magnitude
	local duration = math.clamp(distance / 120, 0.08, 0.5)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.min(1, (os.clock() - start) / duration)
		local at = from:Lerp(to, t) + Vector3.new(0, math.sin(t * math.pi) * distance * 0.06, 0)
		shot.CFrame = CFrame.lookAt(at, to)
		if t >= 1 then
			connection:Disconnect()
			shot:Destroy()
		end
	end)
	if kind == "Arrow" and math.random() < 0.5 then
		Lib.PlaySound("Arrow", 0.5)
	end
end)

local function ring(position: Vector3, radius: number, color: Color3)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.2
	part.Size = Vector3.new(0.3, 2, 2)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Parent = workspace
	TweenService
		:Create(part, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = Vector3.new(0.2, radius * 2, radius * 2), Transparency = 1 })
		:Play()
	Debris:AddItem(part, 0.6)
end

Net.On("Explosion", function(position, radius)
	if typeof(position) == "Vector3" and near(position, 200) then
		local blast = Instance.new("Explosion")
		blast.Position = position
		blast.BlastPressure = 0
		blast.BlastRadius = 0
		blast.DestroyJointRadiusPercent = 0
		blast.Parent = workspace
		ring(position, radius or 8, Color3.fromRGB(255, 160, 60))
		Juice.Burst(position, Color3.fromRGB(90, 80, 70), 12, "Dust")
		Juice.Shake(0.35 * closeness(position, 45), 0.4) -- (cannon towers fire a lot: only a little)
		Lib.PlaySound("Boom", 0.8)
	end
end)

Net.On("Slam", function(position, radius)
	if typeof(position) == "Vector3" and near(position, 200) then
		ring(position, radius or 12, Color3.fromRGB(255, 80, 60))
		Juice.Burst(position, Color3.fromRGB(120, 100, 80), 18, "Dust")
		local hit = closeness(position, 90)
		Juice.Shake(0.85 * hit, 0.7)
		if hit > 0.6 then
			Juice.ScreenFlash(Color3.fromRGB(255, 120, 60), 0.18)
		end
		Lib.PlaySound("Slam")
		Lib.PlaySound("Boom", 0.6)
	end
end)

-- 🪓 a wobble, chips flying and "+3 🌲" when you gather
local METAL = { Iron = true, Gold = true, Diamond = true, Crystal = true, Obsidian = true, Coal = true }
local gatherCombo, lastGather = 0, 0
Net.On("Gathered", function(model, drop, amount, left)
	local def = Config.Items[drop]
	local hitbox = model and model.PrimaryPart
	Juice.Feed(drop, amount)
	-- (quick swings in a row: the sound climbs a little, like a combo)
	gatherCombo = if os.clock() - lastGather < 1.6 then math.min(gatherCombo + 1, 8) else 0
	lastGather = os.clock()
	local node = model and model:GetAttribute("Node")
	local metal = METAL[drop] == true or METAL[node] == true
	if hitbox then
		local color = if def then def.Color else Color3.fromRGB(200, 170, 120)
		local at = hitbox.Position + Vector3.new(0, math.min(hitbox.Size.Y / 2, 3), 0)
		Juice.Burst(at, color, if metal then 9 else 7, if metal then "Sparks" else "Chips")
		Juice.Flash(model, Color3.new(1, 1, 1))
		if type(left) == "number" and left <= 0 then
			-- (it's used up: a bigger poof)
			Juice.Burst(hitbox.Position, color, 22, "Chips")
			Juice.Burst(hitbox.Position, Color3.fromRGB(150, 140, 120), 10, "Dust")
			Juice.Shake(0.18, 0.25)
		else
			Juice.Shake(0.15, 0.15)
		end
		floatText(
			hitbox.Position + Vector3.new(0, 2, 0),
			"+" .. tostring(amount) .. " " .. (if def then def.Icon else ""),
			if def then def.Color else C.Text
		)
		local look = model:FindFirstChild("Look")
		if look then
			local parts = {}
			for _, d in look:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, { d, d.CFrame })
				end
			end
			task.spawn(function()
				for i = 1, 4 do
					local angle = (if i % 2 == 0 then -1 else 1) * 0.03 * (5 - i)
					for _, entry in parts do
						entry[1].CFrame = entry[2] * CFrame.Angles(angle, 0, angle)
					end
					task.wait(0.04)
				end
				for _, entry in parts do
					entry[1].CFrame = entry[2]
				end
			end)
		end
	end
	Lib.PlaySound(
		if node == "Tree" or node == "Pine" then "Chop" elseif node == "Bush" then "Pickup" elseif metal then "HitMetal" else "HitStone",
		0.8,
		gatherCombo * 0.025
	)
end)

-- ❤️ getting hurt: a red flash at the screen edges
local vignette = New("Frame", {
	BackgroundColor3 = Color3.fromRGB(255, 30, 30),
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 0,
	Parent = Root.Overlay,
})
Net.On("Hurt", function(amount)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- (a big hit for your health shakes and flashes more)
	local share = if humanoid and type(amount) == "number" then math.clamp(amount / math.max(1, humanoid.MaxHealth), 0, 1) else 0.1
	vignette.BackgroundTransparency = 0.75 - share
	TweenService:Create(vignette, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	Juice.Shake(0.18 + share * 1.2, 0.35)
	Lib.PlaySound("Hurt", 0.5 + share)
end)
local lastStarve = 0
Net.On("Starving", function(hungry, thirsty)
	if os.clock() - lastStarve > 12 then
		lastStarve = os.clock()
		HUD.Toast(
			if hungry
				then T("🍖 You're starving! Eat something (🍖 button).")
				else T("💧 You're thirsty! Drink at a pond or the well."),
			C.Red
		)
	end
	local _ = thirsty
end)

-- 🤖 machines at work
Net.On("Produced", function(model, items)
	local base = model and model.PrimaryPart
	if base and near(base.Position, 120) and type(items) == "table" then
		local parts = {}
		for id, n in items do
			local def = Config.Items[id]
			if def then
				table.insert(parts, "+" .. Util.Format(n) .. " " .. def.Icon)
			end
		end
		floatText(base.Position + Vector3.new(0, base.Size.Y / 2 + 2, 0), table.concat(parts, " "), C.Cyan, 24)
	end
end)

Net.On("Discovered", function(poiId)
	for _, poi in Config.POIs do
		if poi.Id == poiId then
			HUD.Banner(T("🗺️ %s %s", poi.Icon, poi.Name), T("A new place discovered!"), Color3.fromRGB(150, 230, 255), 3)
			Lib.PlaySound("Reward")
			Lib.PlaySound("Sparkle", 0.6)
		end
	end
end)
Net.On("ChestOpened", function(position)
	Lib.PlaySound("Coin")
	Lib.PlaySound("Sparkle", 0.6)
	local root = myRoot()
	local at = if typeof(position) == "Vector3" then position elseif root then root.Position else nil
	if at then
		Juice.Burst(at + Vector3.new(0, 2, 0), C.Gold, 24, "Sparks")
	end
end)
Net.On("Ate", function()
	Lib.PlaySound("Eat")
end)
Net.On("Drank", function()
	Lib.PlaySound("Drink")
end)
Net.On("Repaired", function()
	HUD.Toast(T("🔨 Everything is fixed!"), C.Green)
	Lib.PlaySound("Build")
end)
Net.On("Expanded", function(level)
	local def = Config.Base.Levels[level]
	HUD.Banner(T("🏗️ %s!", def and def.Name or ""), T("More land to build on, a tougher heart"), C.Gold, 3.5)
	Lib.PlaySound("Fanfare")
	Juice.Punch(6)
	local root = myRoot()
	if root then
		Juice.Burst(root.Position + Vector3.new(0, 3, 0), C.Gold, 60, "Confetti")
	end
end)
Net.On("Upgraded", function(key, level)
	local def = Config.Upgrades[key]
	if def then
		HUD.Toast(T("⬆️ %s %s level %d!", def.Icon, def.Name, level), C.Purple)
		Lib.PlaySound("Rise")
		Lib.PlaySound("Sparkle", 0.7)
		local root = myRoot()
		if root then
			Juice.Burst(root.Position, Color3.fromRGB(190, 130, 255), 24, "Sparks")
		end
	end
end)
-- ⚒️ gear got stronger: sparks, a ring of light and a kick
Net.On("Enhanced", function(id, level)
	local def = Config.Items[id]
	local root = myRoot()
	if root then
		Juice.Burst(root.Position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 200, 90), 30, "Sparks")
		ring(root.Position - Vector3.new(0, 2.5, 0), 9, Color3.fromRGB(255, 200, 90))
	end
	Juice.Punch(5)
	Lib.PlaySound("Sparkle")
	Lib.PlaySound("Rise", 0.7)
	if def then
		HUD.Toast(T("⚒️ %s %s is now +%d!", def.Icon, T(def.Name), level or 1), C.Gold)
	end
end)

-- 🤝 the server's village project is done: everyone cheers
Net.On("ProjectDone", function()
	Lib.PlaySound("Fanfare", 0.7)
	local root = myRoot()
	if root then
		Juice.Burst(root.Position + Vector3.new(0, 3, 0), C.Gold, 50, "Confetti")
	end
end)

Net.On("SupplyDrop", function(_position, zone)
	local def = Config.World.Zones[zone]
	if def then
		Lib.PlaySound("Alarm", 0.5)
	end
end)

return {}
