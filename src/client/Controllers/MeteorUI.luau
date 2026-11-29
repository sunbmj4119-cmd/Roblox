--[[
	Meteor event UI: always-visible countdown (anticipation) with WHAT is
	falling ("🔥 Big Lava Meteor -> crater"), "GO" button during the warning,
	live top-5 pushers with your own place, camera shake on impact.
	⚽ While it rolls: an arrow from the ball to YOUR gate, your goal line
	pulses, a warning when it heads for someone else's gate, the GOAL!
	banner (eggs fly into the home), "grab the eggs!" after a crack and the
	result popup (+ meteor index).
]]
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local ShardModel = require(Shared.ShardModel)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local State = require(Client.State)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local HUD = require(Client.Controllers.HUD)

local New, C = Lib.New, Lib.Colors
local T = Lib.T
local player = Players.LocalPlayer
local MeteorUI = {}

-- countdown pill ---------------------------------------------------------
local top = Root.Cluster("Meteor", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 8), UDim2.fromOffset(380, 44))
local pill = New("Frame", {
	BackgroundColor3 = Color3.fromRGB(20, 22, 34),
	BackgroundTransparency = 0.15,
	Size = UDim2.fromOffset(250, 40),
	Position = UDim2.fromOffset(0, 2),
	Parent = top,
}, { Lib.Corner(20), Lib.Stroke(Color3.fromRGB(255, 150, 60), 2, 0) })
local pillText = Lib.Text({
	Text = "☄️ Meteor",
	TextColor3 = Color3.fromRGB(255, 190, 120),
	Size = UDim2.new(1, -16, 1, -8),
	Position = UDim2.fromOffset(8, 4),
	MaxTextSize = 20,
	Parent = pill,
})
local goButton = Lib.Button({
	Text = "GO ☄️",
	Color = Color3.fromRGB(255, 120, 40),
	Size = UDim2.fromOffset(120, 42),
	Position = UDim2.fromOffset(258, 1),
	Parent = top,
	OnClick = function()
		Net.Fire("GoToMeteor")
	end,
})
goButton.Visible = false
local summonButton = Lib.Button({
	Text = "☄️+",
	Color = Color3.fromRGB(150, 80, 40),
	Size = UDim2.fromOffset(56, 42),
	Position = UDim2.fromOffset(258, 1),
	TextSize = 18,
	Parent = top,
	OnClick = function()
		Net.Fire("BuyProduct", "SummonMeteor")
	end,
})

-- live ranking -------------------------------------------------------------
local rankFrame = New("Frame", {
	BackgroundColor3 = Color3.fromRGB(20, 22, 34),
	BackgroundTransparency = 0.1,
	Size = UDim2.fromOffset(240, 250),
	LayoutOrder = 10,
	Visible = false,
	Parent = HUD.RightColumn,
}, { Lib.Corner(14), Lib.Stroke(Color3.fromRGB(255, 150, 60), 2.5, 0) })
Lib.Text({
	Text = "☄️ LIVE RANKING",
	TextColor3 = Color3.fromRGB(255, 180, 100),
	Size = UDim2.new(1, -16, 0, 28),
	Position = UDim2.fromOffset(8, 6),
	MaxTextSize = 22,
	Parent = rankFrame,
})
local rankLines = {}
for i = 1, 5 do
	rankLines[i] = Lib.Text({
		Text = "",
		Size = UDim2.new(1, -16, 0, 26),
		Position = UDim2.fromOffset(8, 36 + (i - 1) * 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 19,
		TextColor3 = if i == 1
			then C.Gold
			elseif i == 2 then Color3.fromRGB(220, 225, 240)
			elseif i == 3 then Color3.fromRGB(230, 150, 80)
			else C.Text,
		Parent = rankFrame,
	})
end
local myLine = Lib.Text({
	Text = "",
	TextColor3 = C.Green,
	Size = UDim2.new(1, -16, 0, 30),
	Position = UDim2.fromOffset(8, 192),
	MaxTextSize = 22,
	Parent = rankFrame,
})
local hint = Lib.Text({
	Text = "Push the meteor into YOUR gate!",
	Font = Lib.BodyFont,
	TextColor3 = C.Sub,
	Size = UDim2.new(1, -16, 0, 18),
	Position = UDim2.fromOffset(8, 224),
	MaxTextSize = 13,
	Parent = rankFrame,
})

local MEDALS = { "🥇", "🥈", "🥉", "4.", "5." }
Net.On("MeteorRank", function(list, myPlace, myScore)
	local entries = if type(list) == "table" then list else {}
	for i = 1, 5 do
		local entry = entries[i]
		rankLines[i].Text = if entry
			then string.format("%s %s  <font color='#BBBBBB'>%d</font>", MEDALS[i], entry.Name, entry.Score)
			else ""
	end
	if myPlace then
		myLine.Text = T("You: #%d  •  %d pts", myPlace, myScore or 0)
		hint.Text = if myPlace <= 3 then T("Top 3 get the best eggs if it cracks!") else T("Push it into YOUR gate!")
	else
		myLine.Text = T("You: not participating")
		hint.Text = T("Push the meteor into YOUR gate!")
	end
end)

-- result popup ---------------------------------------------------------------
local resultCluster =
	Root.Cluster("MeteorResult", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.42), UDim2.fromOffset(460, 220), Root.Overlay)
local result = New("Frame", {
	BackgroundColor3 = C.Panel,
	Size = UDim2.fromScale(1, 1),
	Visible = false,
	Parent = resultCluster,
}, { Lib.Corner(20), Lib.Stroke(C.Gold, 3, 0) })
local resultTitle =
	Lib.Text({ Text = "", Size = UDim2.new(1, -20, 0, 50), Position = UDim2.fromOffset(10, 14), MaxTextSize = 40, Parent = result })
local resultBody = Lib.Text({
	Text = "",
	Size = UDim2.new(1, -20, 0, 70),
	Position = UDim2.fromOffset(10, 70),
	TextWrapped = true,
	MaxTextSize = 24,
	Parent = result,
})
Lib.Button({
	Text = "Awesome!",
	Size = UDim2.fromOffset(180, 46),
	Position = UDim2.new(0.5, -90, 1, -60),
	Parent = result,
	OnClick = function()
		result.Visible = false
	end,
})

Net.On("MeteorResult", function(info)
	if type(info) ~= "table" then
		return
	end
	local placeText = if info.GoalMine
		then T("⚽ GOAL! YOUR HOME!")
		elseif info.Place == 1 then T("🥇 1ST PLACE!")
		elseif info.Place == 2 then T("🥈 2ND PLACE!")
		elseif info.Place == 3 then T("🥉 3RD PLACE!")
		else T("#%d of %d", info.Place, info.Total)
	resultTitle.Text = placeText
	resultTitle.TextColor3 = if info.Place <= 3 then C.Gold else C.Text
	local parts = { "+" .. Util.Format(info.Stardust) .. " ✨" }
	if info.Gems > 0 then
		table.insert(parts, "+" .. Util.Format(info.Gems) .. " 💎")
	end
	table.insert(parts, T("+%d ranked pts", info.Points))
	local extra = ""
	if info.GoalMine then
		extra = "\n<font color='#8CFFA8'>" .. T("🥚 All its star eggs flew into your home!") .. "</font>"
	elseif info.FirstCrack and type(info.Kind) == "string" then
		extra = "\n<font color='#FFD25A'>" .. T("📖 NEW in your meteor index: %s %s!", info.Icon or "☄️", info.Kind) .. "</font>"
	elseif info.Goal then
		extra = "\n<font color='#FF9F7A'>" .. T("⚽ Someone else scored - guard your gate next time!") .. "</font>"
	else
		extra = "\n<font color='#9BE7FF'>" .. T("🥚 Now grab a star egg and run home!") .. "</font>"
	end
	resultBody.Text = table.concat(parts, "   ") .. extra
	result.Visible = true
	Lib.Pop(result)
	Lib.PlaySound(if info.Place <= 3 then "RankUp" else "Reward")
	task.delay(7, function()
		result.Visible = false
	end)
end)

-- hit feedback -------------------------------------------------------------------
local lastHitSound = 0
Net.On("MeteorHit", function(score)
	if os.clock() - lastHitSound > 0.15 then
		lastHitSound = os.clock()
		Lib.PlaySound("HitStone", 0.8)
	end
	if type(score) == "number" then
		myLine.Text = T("+%s pts!", string.format("%.1f", score))
	end
end)

-- camera shake on impact -------------------------------------------------------
-- 💥 impact: an expanding shockwave ring + a dust cloud where it hit
local function shockwave(position: Vector3)
	local ground = Vector3.new(position.X, 0.3, position.Z)
	local ring = Instance.new("Part")
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 170, 80)
	ring.Transparency = 0.2
	ring.Size = Vector3.new(0.4, 6, 6)
	ring.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, 90, 90),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.9)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(16, 1, 16)
	holder.CFrame = CFrame.new(ground + Vector3.new(0, 1, 0))
	holder.Parent = workspace
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(170, 150, 130), Color3.fromRGB(110, 95, 85))
	dust.Size = NumberSequence.new(4, 12)
	dust.Transparency = NumberSequence.new(0.3, 1)
	dust.Lifetime = NumberRange.new(1.5, 2.5)
	dust.Speed = NumberRange.new(18, 34)
	dust.SpreadAngle = Vector2.new(80, 10)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Drag = 3
	dust.Rate = 0
	dust.Parent = holder
	dust:Emit(40)
	Debris:AddItem(holder, 3)
end

Net.On("MeteorImpact", function(position)
	Lib.PlaySound("Impact")
	if typeof(position) == "Vector3" then
		shockwave(position)
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart
	if not humanoid or not root or typeof(position) ~= "Vector3" then
		return
	end
	local distance = (root.Position - position).Magnitude
	local strength = math.clamp(1 - distance / 300, 0.15, 1) * 1.6
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if t > 0.8 then
			humanoid.CameraOffset = Vector3.zero
			connection:Disconnect()
			return
		end
		local fade = 1 - t / 0.8
		humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * strength * fade
	end)
end)

-- countdown loop ---------------------------------------------------------------
local lastStateName = "Idle"
task.spawn(function()
	while true do
		task.wait(0.25)
		local stateName = workspace:GetAttribute("MeteorState") or "Idle"
		if stateName ~= lastStateName then
			if stateName == "Warning" then
				-- siren-like warning: three low hits
				for i = 0, 2 do
					task.delay(i * 0.45, function()
						Lib.PlaySound("MeteorWarn")
					end)
				end
			end
			lastStateName = stateName
		end
		local now = State.Now()
		local stroke = pill:FindFirstChildOfClass("UIStroke")
		if stateName == "Idle" then
			local nextAt = workspace:GetAttribute("MeteorNext") or now
			pillText.Text = T("☄️ Next meteor in %s", Util.FormatTime(nextAt - now))
			pillText.TextColor3 = Color3.fromRGB(255, 190, 120)
			stroke.Color = Color3.fromRGB(255, 150, 60)
			goButton.Visible = false
			summonButton.Visible = true
			rankFrame.Visible = false
		elseif stateName == "Warning" or stateName == "Falling" then
			local warnEnd = workspace:GetAttribute("MeteorWarnEnd") or now
			local blink = math.floor(os.clock() * 3) % 2 == 0
			local golden = workspace:GetAttribute("MeteorGolden") == true
			local icon = workspace:GetAttribute("MeteorIcon") or "☄️"
			local site = workspace:GetAttribute("MeteorSite") or ""
			local siteZone = workspace:GetAttribute("MeteorSiteZone") or 0
			local data = State.Data
			local locked = data ~= nil and siteZone > data.ZoneLevel
			pillText.Text = if stateName == "Falling"
				then T("☄️ IMPACT!")
				else T(
					"%s%s %s → %s  %s",
					if golden then "✨" else "",
					icon,
					workspace:GetAttribute("MeteorKind") or "",
					site,
					Util.FormatTime(warnEnd - now)
				)
			pillText.TextColor3 = if golden then C.Gold elseif blink then C.Red else Color3.fromRGB(255, 220, 120)
			stroke.Color = if golden then C.Gold else C.Red
			goButton.Visible = stateName == "Warning"
			local goLabel = goButton:FindFirstChild("Label") :: TextLabel
			local goText = if locked then "🔒" else T("GO ☄️")
			if goLabel and goLabel.Text ~= goText then
				goLabel.Text = goText
			end
			summonButton.Visible = false
			rankFrame.Visible = false
		elseif stateName == "Active" then
			local endsAt = workspace:GetAttribute("MeteorEnd") or now
			local danger = MeteorUI.Danger
			if danger then
				pillText.Text = T("⚠️ It's rolling to %s's gate! %s", danger, Util.FormatTime(endsAt - now))
				pillText.TextColor3 = if math.floor(os.clock() * 4) % 2 == 0 then C.Red else C.Gold
				stroke.Color = C.Red
			else
				pillText.Text = T("⚽ PUSH IT INTO YOUR GATE! %s", Util.FormatTime(endsAt - now))
				pillText.TextColor3 = C.Gold
				stroke.Color = C.Gold
			end
			goButton.Visible = false
			summonButton.Visible = false
			rankFrame.Visible = true
		else
			goButton.Visible = false
			rankFrame.Visible = false
		end
		-- right after the burst: everyone races for the eggs
		if stateName == "Idle" and (workspace:GetAttribute("MeteorLootUntil") or 0) > State.Now() then
			pillText.Text = T("🥚 GRAB THE STAR EGGS & RUN HOME!")
			pillText.TextColor3 = Color3.fromRGB(150, 230, 255)
			stroke.Color = Color3.fromRGB(150, 230, 255)
		end
	end
end)

-- ⚽ the rolling ball ------------------------------------------------------------
local function mapChild(...): Instance?
	local node: Instance? = workspace:FindFirstChild("Map")
	for _, name in { ... } do
		node = node and node:FindFirstChild(name)
	end
	return node
end

local function myPlot(): Model?
	local index = player:GetAttribute("BaseIndex")
	local plot = index and mapChild("Bases", "Plot_" .. tostring(index))
	return if plot and plot:IsA("Model") then plot else nil
end

-- a glowing arrow on the ground: from the ball toward YOUR gate
local arrow = Instance.new("Model")
arrow.Name = "PushArrow"
local function arrowPart(size: Vector3, offset: CFrame): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(120, 255, 160)
	p.Transparency = 0.25
	p.Size = size
	p:SetAttribute("Offset", offset)
	p.Parent = arrow
	return p
end
local arrowParts = {
	arrowPart(Vector3.new(1.4, 0.2, 7), CFrame.new(0, 0, -3.5)),
	arrowPart(Vector3.new(1.4, 0.2, 4), CFrame.new(-1.2, 0, -7.4) * CFrame.Angles(0, math.rad(-40), 0)),
	arrowPart(Vector3.new(1.4, 0.2, 4), CFrame.new(1.2, 0, -7.4) * CFrame.Angles(0, math.rad(40), 0)),
}
local arrowShown = false
local function showArrow(cf: CFrame?)
	if cf then
		for _, p in arrowParts do
			p.CFrame = cf * (p:GetAttribute("Offset") :: CFrame)
		end
		if not arrowShown then
			arrowShown = true
			arrow.Parent = workspace
		end
	elseif arrowShown then
		arrowShown = false
		arrow.Parent = nil
	end
end

local lastBall: Vector3? = nil
local lastBallAt = 0
local dangerCheck = 0
RunService.RenderStepped:Connect(function()
	local active = workspace:GetAttribute("MeteorState") == "Active"
	local ballPart = active and mapChild("Drops", "Meteor")
	local plot = myPlot()
	local line = plot and plot:FindFirstChild("GoalLine")
	if not (ballPart and ballPart:IsA("BasePart")) then
		showArrow(nil)
		MeteorUI.Danger = nil
		lastBall = nil
		if line and line:IsA("BasePart") and line.Transparency ~= 0.55 then
			line.Transparency = 0.55
		end
		return
	end
	local radius = ballPart:GetAttribute("Radius") or Config.Meteor.Radius
	local ballPos = ballPart.Position
	if line and line:IsA("BasePart") then
		-- your goal mouth pulses while the ball rolls
		line.Transparency = 0.15 + (math.sin(os.clock() * 6) + 1) * 0.2
		local toGoal = (line.Position - ballPos) * Vector3.new(1, 0, 1)
		if toGoal.Magnitude > radius + 8 then
			local dir = toGoal.Unit
			local ground = ballPos - Vector3.new(0, radius * 0.85 - 0.5, 0)
			local start = ground + dir * (radius + 2 + (os.clock() * 4) % 3)
			showArrow(CFrame.lookAt(start, start + dir))
		else
			showArrow(nil)
		end
	else
		showArrow(nil)
	end
	-- heading for someone else's gate?
	if os.clock() >= dangerCheck then
		local now = os.clock()
		local velocity = if lastBall and now > lastBallAt then (ballPos - lastBall) / (now - lastBallAt) else Vector3.zero
		lastBall, lastBallAt = ballPos, now
		dangerCheck = now + 0.2
		local danger = nil
		local bases = mapChild("Bases")
		for _, other in if bases then bases:GetChildren() else {} do
			local ownerId = other:GetAttribute("OwnerId")
			local goalLine = other:FindFirstChild("GoalLine")
			if other ~= plot and type(ownerId) == "number" and ownerId ~= 0 and goalLine and goalLine:IsA("BasePart") then
				local toward = (goalLine.Position - ballPos) * Vector3.new(1, 0, 1)
				if toward.Magnitude < radius + 30 and velocity:Dot(toward.Unit) > 3 then
					danger = other:GetAttribute("OwnerName") or "?"
				end
			end
		end
		MeteorUI.Danger = danger
	end
end)

-- ⚽ GOAL!: a banner, and the eggs fly over the gate into that home
local goalCluster = Root.Cluster("MeteorGoal", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.3), UDim2.fromOffset(520, 120), Root.Overlay)
local goalBanner = Lib.Text({
	Text = "",
	TextColor3 = Color3.fromRGB(120, 255, 160),
	Size = UDim2.fromScale(1, 0.6),
	MaxTextSize = 64,
	Visible = false,
	Parent = goalCluster,
})
local goalSub = Lib.Text({
	Text = "",
	TextColor3 = C.Text,
	Size = UDim2.fromScale(1, 0.35),
	Position = UDim2.fromScale(0, 0.62),
	MaxTextSize = 26,
	Visible = false,
	Parent = goalCluster,
})
local goalSerial = 0
Net.On("MeteorGoal", function(plotIndex, ownerName, gatePos, rarities, ownerUserId)
	local mine = ownerUserId == player.UserId
	goalSerial += 1
	local serial = goalSerial
	goalBanner.Text = if mine then T("⚽ GOAL! YOUR HOME!") else T("⚽ GOAL!")
	goalSub.Text = T("%s's home gets %d star eggs!", tostring(ownerName), if type(rarities) == "table" then #rarities else 0)
	goalBanner.Visible = true
	goalSub.Visible = true
	Lib.Pop(goalBanner)
	Lib.PlaySound(if mine then "RankUp" else "Reward")
	task.delay(3.5, function()
		if goalSerial == serial then
			goalBanner.Visible = false
			goalSub.Visible = false
		end
	end)
	local plot = mapChild("Bases", "Plot_" .. tostring(plotIndex))
	local floor = plot and plot:FindFirstChild("Floor")
	if typeof(gatePos) ~= "Vector3" or not (floor and floor:IsA("BasePart")) or type(rarities) ~= "table" then
		return
	end
	-- confetti over the gate
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(8, 1, 8)
	holder.CFrame = CFrame.new(gatePos + Vector3.new(0, 4, 0))
	holder.Parent = workspace
	local confetti = Instance.new("ParticleEmitter")
	confetti.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	confetti.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(120, 255, 200))
	confetti.LightEmission = 1
	confetti.Size = NumberSequence.new(0.9, 0)
	confetti.Lifetime = NumberRange.new(1, 2)
	confetti.Speed = NumberRange.new(20, 40)
	confetti.SpreadAngle = Vector2.new(60, 60)
	confetti.Acceleration = Vector3.new(0, -30, 0)
	confetti.Rate = 0
	confetti.Parent = holder
	confetti:Emit(80)
	Debris:AddItem(holder, 3)
	for i, rarity in rarities do
		task.delay(i * 0.12, function()
			local ok, egg = pcall(ShardModel.Build, Config, rarity, 0.45)
			if not ok or not egg then
				return
			end
			ShardModel.SetAnchored(egg, true)
			for _, d in egg:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
				end
			end
			local landing = floor.CFrame * CFrame.new(math.random(-14, 14), 2, math.random(-6, 18))
			local from = gatePos + Vector3.new(0, 2, 0)
			egg:PivotTo(CFrame.new(from))
			egg.Parent = workspace
			local start = os.clock()
			local connection
			connection = RunService.RenderStepped:Connect(function()
				local t = math.min(1, (os.clock() - start) / 0.9)
				local at = from:Lerp(landing.Position, t) + Vector3.new(0, math.sin(t * math.pi) * 14, 0)
				egg:PivotTo(CFrame.new(at) * CFrame.Angles(t * 6, t * 4, 0))
				if t >= 1 then
					connection:Disconnect()
					egg:Destroy()
				end
			end)
		end)
	end
end)

return MeteorUI
