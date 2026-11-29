--[[
	Action: one big button that does the right thing (phone first).

	It looks around you: a raider / wolf in reach -> ⚔️ (🏹 if it's far and
	you have a bow), a tree -> 🪓, a rock / ore -> ⛏️ (🔒 if your pickaxe is
	too weak), a berry bush -> 🍓, water -> 💧. Hold it to keep going.
	Tap something in the world: you walk there and keep at it until it's done.
	Small buttons: 🍖 eat the best food, 🪣 fill a bucket at the water.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local State = require(Client.State)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local HUD = require(Client.Controllers.HUD)

local New, C, T = Lib.New, Lib.Colors, Lib.T
local player = Players.LocalPlayer
local Action = {}

local SLASH = "rbxassetid://522635514"
local NODE_RADIUS = 2.6 -- the smallest node radius the server allows (bushes)
local FISTS = { Damage = 5, Cooldown = 0.6, Range = 6 }

---------------------------------------------------------------------------
-- buttons
---------------------------------------------------------------------------
-- (on touch screens it sits left of Roblox's jump button, which owns the corner)
local cluster = Root.Cluster(
	"Action",
	Vector2.new(1, 1),
	if UserInputService.TouchEnabled then UDim2.new(1, -135, 1, -12) else UDim2.new(1, -18, 1, -18),
	UDim2.fromOffset(300, 230)
)
local actionButton = New("TextButton", {
	Name = "ActionButton",
	Text = "",
	AutoButtonColor = false,
	BackgroundColor3 = Color3.fromRGB(240, 150, 60),
	Size = UDim2.fromOffset(150, 150),
	Position = UDim2.new(1, -150, 1, -150),
	Parent = cluster,
}, { Lib.Corner(75), Lib.Stroke(Color3.new(1, 1, 1), 4, 0.1), Lib.Gradient(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)) })
local actionIcon =
	Lib.Text({ Text = "✋", Size = UDim2.new(1, 0, 0.6, 0), Position = UDim2.fromScale(0, 0.08), MaxTextSize = 64, Parent = actionButton })
local actionLabel =
	Lib.Text({ Text = "", Size = UDim2.new(1, -10, 0.24, 0), Position = UDim2.new(0, 5, 0.66, 0), MaxTextSize = 20, Parent = actionButton })
Lib.Button({
	Text = "🍖",
	Color = Color3.fromRGB(200, 110, 70),
	Size = UDim2.fromOffset(74, 74),
	Position = UDim2.new(1, -236, 1, -84),
	Radius = 37,
	TextSize = 34,
	Parent = cluster,
	OnClick = function()
		Action.EatBest()
	end,
})
local bucketButton = Lib.Button({
	Text = "🪣",
	Color = Color3.fromRGB(70, 140, 220),
	Size = UDim2.fromOffset(74, 74),
	Position = UDim2.new(1, -236, 1, -166),
	Radius = 37,
	TextSize = 34,
	Parent = cluster,
	OnClick = function()
		Net.Invoke("FillBucket")
		Lib.PlaySound("Drink")
	end,
})
bucketButton.Visible = false

---------------------------------------------------------------------------
-- what's around
---------------------------------------------------------------------------
local function root(): BasePart?
	local character = player.Character
	local r = character and character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function mapFolder(name: string): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild(name)
end

local function enemyRoot(model: Instance): BasePart?
	local r = model:FindFirstChild("HumanoidRootPart") or (model:IsA("Model") and model.PrimaryPart)
	return if r and r:IsA("BasePart") then r else nil
end

local function weapons()
	local data = State.Data
	local _, melee = Util.Weapon(Config, data, "Melee")
	local _, ranged = Util.Weapon(Config, data, "Ranged")
	return melee or FISTS, ranged
end

-- can my tools work this node? (true, tool) / (false, toolKind, tier)
local function canWork(node: Instance)
	local toolKind = node:GetAttribute("Tool")
	if not toolKind or toolKind == "" then
		return true, nil
	end
	local _, tool = Util.BestTool(Config, State.Data, toolKind)
	local tier = node:GetAttribute("Tier") or 1
	if not tool or tool.Tier < tier then
		return false, toolKind, tier
	end
	return true, tool
end

-- the best thing to do right here: { Kind, Target, Icon, Label, Cooldown }
local function scan(): any
	local r = root()
	local data = State.Data
	if not r or not data then
		return nil
	end
	local position = r.Position
	local melee, ranged = weapons()
	-- enemies
	local enemies = mapFolder("Enemies")
	local bestEnemy, bestEnemyDistance = nil, math.huge
	for _, model in if enemies then enemies:GetChildren() else {} do
		local er = enemyRoot(model)
		if er then
			local d = Util.FlatDistance(er.Position, position)
			local hostile = model:GetAttribute("Hostile") ~= false
			local reach = if hostile then (if ranged then ranged.Range else melee.Range + 2) else 14
			if d <= reach and d < bestEnemyDistance then
				bestEnemy, bestEnemyDistance = model, d
			end
		end
	end
	if bestEnemy then
		local far = bestEnemyDistance > melee.Range + 2
		return {
			Kind = "Attack",
			Target = bestEnemy,
			Icon = if far then "🏹" else "⚔️",
			Label = T("Attack"),
			Cooldown = if far and ranged then ranged.Cooldown else melee.Cooldown,
		}
	end
	-- resource nodes
	local nodes = mapFolder("Nodes")
	local bestNode, bestNodeDistance = nil, Config.Player.ReachNode + NODE_RADIUS
	for _, model in if nodes then nodes:GetChildren() else {} do
		if not model:GetAttribute("Depleted") and model.PrimaryPart then
			local d = Util.FlatDistance(model.PrimaryPart.Position, position)
			if d <= bestNodeDistance then
				bestNode, bestNodeDistance = model, d
			end
		end
	end
	if bestNode then
		local ok, tool = canWork(bestNode)
		local kind = bestNode:GetAttribute("Node")
		local icon = if kind == "Bush" then "🍓" elseif kind == "Tree" or kind == "Pine" then "🪓" else "⛏️"
		if not ok then
			return { Kind = "Locked", Target = bestNode, Icon = "🔒", Label = T("Better tool!"), Cooldown = 1 }
		end
		local drop = Config.Items[bestNode:GetAttribute("Drop") or ""]
		return {
			Kind = "Gather",
			Target = bestNode,
			Icon = icon,
			Label = if drop then T(drop.Name) else "",
			Cooldown = if tool then tool.Cooldown else 0.5,
		}
	end
	if player:GetAttribute("NearWater") then
		return { Kind = "Drink", Icon = "💧", Label = T("Drink"), Cooldown = 0.8 }
	end
	return nil
end

---------------------------------------------------------------------------
-- doing it
---------------------------------------------------------------------------
local slashTrack: AnimationTrack? = nil
local slashAnimator: Animator? = nil
local function swing()
	local h = humanoid()
	if not h then
		return
	end
	local animator = h:FindFirstChildOfClass("Animator")
	if animator and (not slashTrack or slashAnimator ~= animator) then
		slashAnimator = animator
		do
			local animation = Instance.new("Animation")
			animation.AnimationId = SLASH
			local ok, track = pcall(animator.LoadAnimation, animator, animation)
			if ok then
				slashTrack = track
				track.Priority = Enum.AnimationPriority.Action
			end
		end
	end
	if slashTrack then
		pcall(slashTrack.Play, slashTrack, 0.05)
	end
end

local function faceTarget(target: Instance?)
	local r = root()
	local tr = target and (enemyRoot(target) or (target:IsA("Model") and target.PrimaryPart))
	if r and tr then
		local look = Vector3.new(tr.Position.X, r.Position.Y, tr.Position.Z)
		if (look - r.Position).Magnitude > 0.5 then
			r.CFrame = CFrame.lookAt(r.Position, look)
		end
	end
end

local lastAct = 0
local lockedToast = 0
local function act(entry)
	if not entry then
		return
	end
	local clock = os.clock()
	if clock - lastAct < (entry.Cooldown or 0.5) then
		return
	end
	lastAct = clock
	if entry.Kind == "Attack" then
		faceTarget(entry.Target)
		swing()
		Lib.PlaySound("Swing")
		Net.Fire("Attack", entry.Target)
	elseif entry.Kind == "Gather" then
		faceTarget(entry.Target)
		swing()
		Net.Fire("Gather", entry.Target)
	elseif entry.Kind == "Drink" then
		Net.Invoke("Drink") -- (the server's "Drank" plays the sound)
	elseif entry.Kind == "Locked" and clock - lockedToast > 3 then
		lockedToast = clock
		Lib.PlaySound("Error")
		local _, toolKind, tier = canWork(entry.Target)
		local name = toolKind
		for _, def in Config.Items do
			if def.Kind == "Tool" and def.ToolKind == toolKind and def.Tier == tier then
				name = def.Name
			end
		end
		HUD.Toast(T("🔒 You need a %s for this! (📖 Craft)", T(name)), C.Gold)
	end
end

-- 🍖 the food that fits best: thirsty -> drinks first, else the biggest meal
function Action.EatBest()
	local data = State.Data
	if not data then
		return
	end
	local thirsty = data.Thirst < data.Hunger
	local best, bestScore = nil, 0
	for id, def in Config.Items do
		if def.Kind == "Food" and Util.Count(data, id) > 0 then
			local score = (def.Hunger or 0) * (if thirsty then 0.5 else 1) + (def.Thirst or 0) * (if thirsty then 1.5 else 0.6)
			if score > bestScore then
				best, bestScore = id, score
			end
		end
	end
	if best then
		Net.Invoke("Eat", best) -- (the server's "Ate" plays the sound)
	else
		HUD.Toast(T("🍓 No food! Pick berries or hunt."), C.Gold)
		Lib.PlaySound("Error")
	end
end

---------------------------------------------------------------------------
-- tap a thing in the world: walk there and keep at it
---------------------------------------------------------------------------
local chosen = nil -- { Target, Kind }
local walking = false
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function classify(part: Instance?)
	local node = part
	while node and node ~= workspace do
		if node:IsA("Model") and node:GetAttribute("Node") then
			return node, "Gather"
		elseif node:IsA("Model") and node:GetAttribute("Enemy") then
			return node, "Attack"
		end
		node = node.Parent
	end
	return nil, nil
end

local function onTap(screen: Vector2)
	local camera = workspace.CurrentCamera
	if not camera or not State.Data or State.Building then
		return
	end
	local ray = camera:ScreenPointToRay(screen.X, screen.Y)
	rayParams.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 400, rayParams)
	local target, kind = classify(hit and hit.Instance)
	if target then
		chosen = { Target = target, Kind = kind }
		walking = true
	end
end

UserInputService.TouchTapInWorld:Connect(function(position, processed)
	if not processed then
		onTap(position)
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		onTap(Vector2.new(input.Position.X, input.Position.Y))
	elseif input.KeyCode == Enum.KeyCode.E then
		act(scan())
	elseif input.KeyCode == Enum.KeyCode.Q then
		Action.EatBest()
	end
end)

local holding = false
actionButton.MouseButton1Down:Connect(function()
	holding = true
	act(scan())
end)
actionButton.MouseButton1Up:Connect(function()
	holding = false
end)
actionButton.MouseLeave:Connect(function()
	holding = false
end)
-- (a finger sliding off the button may not send MouseButton1Up)
actionButton.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		holding = false
	end
end)

local current = nil
local lastScan = 0
local lastMoveTo = 0
RunService.Heartbeat:Connect(function()
	local clock = os.clock()
	if clock - lastScan > 0.12 then
		lastScan = clock
		current = scan()
		actionIcon.Text = if current then current.Icon else "✋"
		actionLabel.Text = if current then current.Label else ""
		actionButton.BackgroundColor3 = if not current
			then Color3.fromRGB(130, 130, 145)
			elseif current.Kind == "Attack" then Color3.fromRGB(230, 70, 70)
			elseif current.Kind == "Locked" then Color3.fromRGB(120, 120, 130)
			elseif current.Kind == "Drink" then Color3.fromRGB(70, 150, 230)
			else Color3.fromRGB(240, 150, 60)
		local data = State.Data
		bucketButton.Visible = player:GetAttribute("NearWater") == true and data ~= nil and Util.BestTool(Config, data, "Bucket") ~= nil
	end
	if holding then
		act(current)
	end
	-- a tapped target: walk up, then keep working it
	if chosen then
		local target = chosen.Target
		local alive = target.Parent ~= nil and not target:GetAttribute("Depleted")
		local h, r = humanoid(), root()
		if not alive or not h or not r or (h.MoveDirection.Magnitude > 0.1 and not walking) then
			chosen = nil
			walking = false
			return
		end
		local tr = enemyRoot(target) or target.PrimaryPart
		if not tr then
			chosen = nil
			return
		end
		local reach = if chosen.Kind == "Attack" then (weapons()).Range + 1 else Config.Player.ReachNode + NODE_RADIUS - 2
		local d = Util.FlatDistance(tr.Position, r.Position)
		if d > reach then
			walking = true
			if clock - lastMoveTo > 0.3 then
				lastMoveTo = clock
				h:MoveTo(tr.Position)
			end
		else
			if walking then
				walking = false
				h:MoveTo(r.Position)
			end
			if current and current.Target == target then
				act(current)
			elseif chosen.Kind == "Gather" then
				local ok = canWork(target)
				act({ Kind = if ok then "Gather" else "Locked", Target = target, Cooldown = 0.5 })
			end
		end
	end
end)

Net.On("NeedTool", function()
	-- (the server said the tool is too weak: the toast is shown by Notify)
	chosen = nil
end)

return Action
