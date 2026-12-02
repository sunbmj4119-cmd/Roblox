--[[
	Build mode: a see-through ghost of the structure on your land.

	  phone: tap the ground to move it, ↻ turns it, ✅ builds it
	  PC:    it follows the mouse, click builds, R turns, Esc / X stops

	Green = OK, red = it can't go there (the reason is written under it).
	You stay in build mode after placing, so a row of walls is quick, and
	the last things you placed sit above the bar (tap one to switch) with
	how many more you can afford.

	🛠️ edit mode: tap one of your structures, then ✋ Move it (free, by day)
	or 🗑️ Remove it (half back).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local StructureModel = require(Shared.StructureModel)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local State = require(Client.State)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local HUD = require(Client.Controllers.HUD)
local Guide = require(Client.Controllers.Guide)

local New, C, T = Lib.New, Lib.Colors, Lib.T
local player = Players.LocalPlayer
local SETTINGS = Config.Base
local HALF = SETTINGS.PlotSize / 2
local HEARTH_RADIUS = 3.6
local GOOD = Color3.fromRGB(90, 255, 140)
local BAD = Color3.fromRGB(255, 80, 80)

local Build = {}
Build.Active = nil -- the structure id being placed
Build.Removing = false -- (edit mode: move / remove)
Build.Moving = nil -- the uid of the structure being moved
Build.Recent = {} -- the last structure ids you placed (newest first)

---------------------------------------------------------------------------
-- the plot you own (client copy of BaseService's math)
---------------------------------------------------------------------------
local layout = Util.PlotLayout(Config)

local function plotCFrame(): CFrame?
	local index = player:GetAttribute("PlotIndex")
	local spot = index and layout[index]
	return if spot then CFrame.lookAt(spot.Center, spot.Center + spot.Facing) else nil
end

local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }

local function groundY(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), terrainParams)
	return if hit then hit.Position.Y else 0
end

local function baseLevel(): number
	return Util.BaseLevel(Config, State.Data)
end

-- how many more of this you can pay for right now
local function affordable(def): number
	local data = State.Data
	local n = math.huge
	for item, need in def.Cost do
		if need > 0 then
			n = math.min(n, math.floor(Util.Count(data, item) / need))
		end
	end
	return if n == math.huge then 99 else n
end

-- why it can't go there (nil = fine). ignoreUid: the one you're moving
local function problem(id: string, x: number, z: number, r: number, ignoreUid: number?): string?
	local data = State.Data
	local def = Config.Structures[id]
	if not data or not def then
		return "You can't build that."
	end
	if not ignoreUid and not Util.LevelOk(data, def.Level) then
		return T("Reach level %d first!", def.Level or 1)
	end
	if def.NeedStation and not ignoreUid then
		local has = false
		for _, entry in data.Base.Structures do
			local other = Config.Structures[entry.Id]
			if other and other.Station == def.NeedStation and (entry.HP or 1) > 0 then
				has = true
			end
		end
		if not has then
			return T("Build a %s first!", T(Config.Stations[def.NeedStation].Name))
		end
	end
	if not ignoreUid and #data.Base.Structures >= SETTINGS.MaxStructures then
		return "Your land is full!"
	end
	local size = Util.Footprint(def, r)
	local level = baseLevel()
	local area = Util.BaseDef(Config, level).Area / 2
	if math.abs(x) + size.X / 2 > area + 0.01 or math.abs(z) + size.Y / 2 > area + 0.01 then
		return "Build inside your land!"
	end
	local offset = SETTINGS.HearthOffset
	if math.abs(x - offset.X) < size.X / 2 + HEARTH_RADIUS and math.abs(z - offset.Z) < size.Y / 2 + HEARTH_RADIUS then
		return "Too close to the heart!"
	end
	local house = StructureModel.HouseSize(level)
	-- (the house + its 3-stud porch, same as BaseService)
	local houseZ = HALF - 4 - house.Y / 2 - 1.5
	if math.abs(x) < size.X / 2 + house.X / 2 + 0.5 and math.abs(z - houseZ) < size.Y / 2 + (house.Y + 3) / 2 + 0.5 then
		return "That's your house!"
	end
	for _, entry in data.Base.Structures do
		local other = Config.Structures[entry.Id]
		if other and entry.Uid ~= ignoreUid then
			local footprint = Util.Footprint(other, entry.R)
			if math.abs(x - entry.X) < (size.X + footprint.X) / 2 - 0.05 and math.abs(z - entry.Z) < (size.Y + footprint.Y) / 2 - 0.05 then
				return "Something is already there."
			end
		end
	end
	if not ignoreUid and not Util.CanPay(data, def.Cost) then
		return "Not enough materials!"
	end
	return nil
end

---------------------------------------------------------------------------
-- the bar at the bottom
---------------------------------------------------------------------------
local bar = Root.Cluster("BuildBar", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -12), UDim2.fromOffset(560, 150))
bar.Visible = false
local card = New("Frame", {
	BackgroundColor3 = C.Panel,
	BackgroundTransparency = 0.1,
	Size = UDim2.new(1, 0, 0, 62),
	Parent = bar,
}, { Lib.Corner(14), Lib.Stroke(Color3.new(0, 0, 0), 2, 0.3) })
local title = Lib.Text({ Text = "", Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 4), MaxTextSize = 24, Parent = card })
local status = Lib.Text({
	Text = "",
	Font = Lib.BodyFont,
	Size = UDim2.new(1, -20, 0, 22),
	Position = UDim2.fromOffset(10, 35),
	MaxTextSize = 17,
	Parent = card,
})
local row = New("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 72),
	Position = UDim2.fromOffset(0, 72),
	Parent = bar,
}, { Lib.List(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
-- 🕘 the last things you placed: one tap switches to it
local recentRow = New("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 46),
	Position = UDim2.fromOffset(0, -52),
	Visible = false,
	Parent = bar,
}, { Lib.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })

local ghost: Model? = nil
local footprintPart: BasePart? = nil
-- one Highlight that lives in the workspace; only its Adornee moves (parenting it
-- under the ghost / a structure would destroy it with them)
local highlight = New("Highlight", {
	Name = "BuildHighlight",
	FillTransparency = 0.55,
	OutlineTransparency = 0,
	DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	Enabled = false,
	Parent = workspace,
})
local spot = { X = 0, Z = 0, R = 0 }
local placing = false
local selected: Model? = nil

local stop -- forward declared
local lastBarKey = "" -- (what the recent strip shows now)

local rotateButton = Lib.Button({
	Text = "↻ Turn",
	Color = C.Blue,
	Size = UDim2.fromOffset(120, 64),
	LayoutOrder = 1,
	TextSize = 24,
	Parent = row,
	OnClick = function()
		Build.Turn()
	end,
})
local placeButton = Lib.Button({
	Text = "✅ Build",
	Color = C.Green,
	Size = UDim2.fromOffset(170, 64),
	LayoutOrder = 2,
	TextSize = 26,
	Parent = row,
})
local moveButton = Lib.Button({
	Text = "✋ Move",
	Color = C.Blue,
	Size = UDim2.fromOffset(120, 64),
	LayoutOrder = 3,
	TextSize = 22,
	Parent = row,
})
moveButton.Visible = false
local moreButton = Lib.Button({
	Text = "🏗️ More",
	Color = C.Purple,
	Size = UDim2.fromOffset(120, 64),
	LayoutOrder = 3,
	TextSize = 22,
	Parent = row,
	OnClick = function()
		stop()
		local Panels = require(Client.UI.Panels)
		Panels.Open("Build")
	end,
})
Lib.Button({
	Text = "✖ Done",
	Color = C.Red,
	Size = UDim2.fromOffset(110, 64),
	LayoutOrder = 4,
	TextSize = 22,
	Parent = row,
	OnClick = function()
		stop()
	end,
})

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	if footprintPart then
		footprintPart:Destroy()
		footprintPart = nil
	end
	highlight.Adornee = nil
	highlight.Enabled = false
end

local function makeGhost(id: string)
	clearGhost()
	local model = StructureModel.Build(id)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			d.Transparency = math.max(d.Transparency, 0.35)
		elseif d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("Script") then
			d:Destroy()
		elseif d:IsA("ParticleEmitter") or d:IsA("Fire") or d:IsA("Smoke") then
			d.Enabled = false
		end
	end
	model.Name = "BuildGhost"
	model.Parent = workspace
	ghost = model
	local plate = Instance.new("Part")
	plate.Name = "BuildFootprint"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.Material = Enum.Material.Neon
	plate.Transparency = 0.55
	plate.Parent = workspace
	footprintPart = plate
	highlight.Adornee = model
	highlight.Enabled = true
end

-- put the ghost where `world` is (snapped to the grid, kept on your land)
local lastWorld: Vector3? = nil
local function moveTo(world: Vector3)
	lastWorld = world
	local cf = plotCFrame()
	local def = Build.Active and Config.Structures[Build.Active]
	if not cf or not def then
		return
	end
	local p = cf:PointToObjectSpace(world)
	local size = Util.Footprint(def, spot.R)
	local area = Util.BaseDef(Config, baseLevel()).Area / 2
	local grid = SETTINGS.Grid
	local function snap(v: number, half: number): number
		local limit = math.max(0, area - half)
		v = math.clamp(v, -limit, limit)
		-- odd sizes sit on the half grid so their edges line up
		local shift = if (half * 2) % (grid * 2) == grid then grid / 2 else 0
		local snapped = math.floor((v - shift) / grid + 0.5) * grid + shift
		while math.abs(snapped) > limit + 0.001 and math.abs(snapped) >= grid do
			snapped -= math.sign(snapped) * grid
		end
		return snapped
	end
	spot.X = snap(p.X, size.X / 2)
	spot.Z = snap(p.Z, size.Y / 2)
end

local function startSpot()
	local cf = plotCFrame()
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if cf and rootPart and rootPart:IsA("BasePart") then
		moveTo(rootPart.Position + rootPart.CFrame.LookVector * 8)
	elseif cf then
		moveTo(cf.Position)
	end
end

local function render()
	local id = Build.Active
	local def = id and Config.Structures[id]
	local cf = plotCFrame()
	if not def or not ghost or not cf or not footprintPart then
		return
	end
	if UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
		local camera = workspace.CurrentCamera
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, terrainParams)
		if hit then
			moveTo(hit.Position)
		end
	end
	local world = (cf * CFrame.new(spot.X, 0, spot.Z)).Position
	local y = groundY(world.X, world.Z)
	local placed = cf.Rotation + Vector3.new(world.X, y, world.Z)
	ghost:PivotTo(placed * CFrame.Angles(0, spot.R * math.pi / 2, 0))
	local size = Util.Footprint(def, spot.R)
	footprintPart.Size = Vector3.new(size.X, 0.2, size.Y)
	footprintPart.CFrame = placed + Vector3.new(0, 0.15, 0)
	local why = problem(id, spot.X, spot.Z, spot.R, Build.Moving)
	local color = if why then BAD else GOOD
	highlight.FillColor = color
	highlight.OutlineColor = color
	footprintPart.Color = color
	local okText
	if Build.Moving then
		okText = T("✋ Moving it here is free")
	else
		okText = T("Cost: %s", Util.CostText(Config, def.Cost))
		-- (a machine says what it does)
		if def.Convert and def.Every then
			local function icons(items)
				local parts = {}
				for item, n in items do
					local itemDef = Config.Items[item]
					table.insert(parts, n .. (if itemDef then itemDef.Icon else item))
				end
				return table.concat(parts, " ")
			end
			okText ..= "  •  " .. T("⏱️ %s → %s every %ds", icons(def.Convert.From), icons(def.Convert.To), def.Every)
		end
	end
	status.Text = if why then "❌ " .. T(why) else okText
	status.TextColor3 = if why then Color3.fromRGB(255, 150, 150) else Color3.fromRGB(190, 255, 200)
	Lib.SetButton(placeButton, nil, if why then C.Gray else C.Green)
end

local function place()
	local id = Build.Active
	if not id or placing then
		return
	end
	local why = problem(id, spot.X, spot.Z, spot.R, Build.Moving)
	if why then
		HUD.Toast("❌ " .. T(why), C.Red)
		Lib.PlaySound("Error")
		return
	end
	placing = true
	if Build.Moving then
		local ok = Net.Invoke("MoveStructure", Build.Moving, spot.X, spot.Z, spot.R)
		placing = false
		if ok then
			Lib.PlaySound("Build", 0.8)
			Build.StartRemove() -- (back to edit mode: move / remove another)
		else
			Lib.PlaySound("Error")
		end
		return
	end
	local ok = Net.Invoke("Build", id, spot.X, spot.Z, spot.R)
	placing = false
	if ok then
		-- remember it at the front of the recent list
		local index = table.find(Build.Recent, id)
		if index then
			table.remove(Build.Recent, index)
		end
		table.insert(Build.Recent, 1, id)
		while #Build.Recent > 5 do
			table.remove(Build.Recent)
		end
		Build.RefreshBar()
	else
		Lib.PlaySound("Error") -- (success: the server's "Built" plays the sound)
	end
end
placeButton.Activated:Connect(place)

---------------------------------------------------------------------------
-- remove mode
---------------------------------------------------------------------------
local function selectStructure(model: Model?)
	selected = model
	if model then
		highlight.FillColor = BAD
		highlight.OutlineColor = BAD
		highlight.Adornee = model
		highlight.Enabled = true
		local def = Config.Structures[model:GetAttribute("Structure") or ""]
		local refund = {}
		for item, n in if def then def.Cost else {} do
			refund[item] = math.floor(n * SETTINGS.RemoveRefund)
		end
		title.Text = T("%s %s: move or remove?", def and def.Icon or "", def and T(def.Name) or "")
		status.Text = T("🗑️ Remove gives back: %s", Util.CostText(Config, refund))
		Lib.SetButton(placeButton, "🗑️ Remove", C.Red)
		Lib.SetButton(moveButton, nil, C.Blue)
	else
		highlight.Adornee = nil
		highlight.Enabled = false
		title.Text = T("🛠️ Tap something you built")
		status.Text = T("✋ Move it (free) or 🗑️ remove it (half back).")
		Lib.SetButton(placeButton, "🗑️ Remove", C.Gray)
		Lib.SetButton(moveButton, nil, C.Gray)
	end
end

local function structureAt(screen: Vector2): Model?
	local camera = workspace.CurrentCamera
	local ray = camera:ScreenPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	local node = hit and hit.Instance
	while node and node ~= workspace do
		if node:IsA("Model") and node:GetAttribute("Uid") and node:GetAttribute("OwnerId") == player.UserId then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function removeSelected()
	local model = selected
	local uid = model and model:GetAttribute("Uid")
	if not uid or placing then
		return
	end
	placing = true
	local ok = Net.Invoke("RemoveStructure", uid)
	placing = false
	if ok then
		Lib.PlaySound("Build", 0.8)
		selectStructure(nil)
	end
end

---------------------------------------------------------------------------
-- start / stop
---------------------------------------------------------------------------
local function atHomeOrGuide(): boolean
	if player:GetAttribute("AtHome") == true then
		return true
	end
	local cf = plotCFrame()
	HUD.Toast(T("🏠 Go home to build! Follow the arrow."), C.Gold)
	if cf then
		Guide.ShowMe(cf.Position, T("🏠 Home"))
	end
	return false
end

stop = function()
	Build.Active = nil
	Build.Removing = false
	Build.Moving = nil
	recentRow.Visible = false
	lastBarKey = ""
	State.Building = false
	selected = nil
	clearGhost()
	bar.Visible = false
	HUD.HideTutorial(false)
end

function Build.Start(id: string)
	local def = Config.Structures[id]
	if not def or not State.Data or not atHomeOrGuide() then
		return
	end
	stop()
	Build.Active = id
	State.Building = true
	spot.R = 0
	makeGhost(id)
	startSpot()
	title.Text = T("%s %s", def.Icon, T(def.Name))
	rotateButton.Visible = true
	moreButton.Visible = true
	moveButton.Visible = false
	Build.RefreshBar()
	Lib.SetButton(placeButton, "✅ Build", C.Green)
	bar.Position = UDim2.new(0.5, -HUD.BottomShift(560), 1, -12)
	bar.Visible = true
	Lib.Pop(card)
	HUD.HideTutorial(true)
	if UserInputService.TouchEnabled then
		HUD.Toast(T("👆 Tap the ground to move it, then ✅ Build"), C.Cyan)
	else
		HUD.Toast(T("🖱️ Click to build • R to turn • X to stop"), C.Cyan)
	end
end

function Build.StartRemove()
	if not State.Data or not atHomeOrGuide() then
		return
	end
	stop()
	Build.Removing = true
	State.Building = true
	rotateButton.Visible = false
	moreButton.Visible = false
	moveButton.Visible = true
	selectStructure(nil)
	bar.Position = UDim2.new(0.5, -HUD.BottomShift(560), 1, -12)
	bar.Visible = true
	Lib.Pop(card)
	HUD.HideTutorial(true)
end

function Build.Stop()
	stop()
end

-- the title (×how many you can afford) and the recent strip
function Build.RefreshBar()
	local id = Build.Active
	local def = id and Config.Structures[id]
	if not def then
		return
	end
	if Build.Moving then
		title.Text = T("✋ Move %s %s", def.Icon, T(def.Name))
	else
		title.Text = T("%s %s", def.Icon, T(def.Name)) .. "  " .. T("(you can build ×%d)", affordable(def))
	end
	-- (only rebuild the chips when something changed: no lost taps)
	local key = tostring(Build.Moving) .. id
	for _, other in Build.Recent do
		local otherDef = Config.Structures[other]
		key ..= other .. (if otherDef then affordable(otherDef) else 0)
	end
	if key == lastBarKey then
		return
	end
	lastBarKey = key
	Lib.Clear(recentRow)
	local shown = 0
	for order, other in Build.Recent do
		local otherDef = Config.Structures[other]
		if otherDef and not Build.Moving then
			shown += 1
			local chip = Lib.Button({
				Text = otherDef.Icon .. " ×" .. affordable(otherDef),
				Color = if other == id then C.Gold else C.Gray,
				Size = UDim2.fromOffset(92, 42),
				LayoutOrder = order,
				TextSize = 18,
				Parent = recentRow,
				OnClick = function()
					if other ~= Build.Active then
						Build.Start(other)
					end
				end,
			})
			local _ = chip
		end
	end
	recentRow.Visible = shown > 1
end

-- ✋ pick up one of your structures and put it somewhere else
function Build.StartMove(model: Model)
	local uid = model:GetAttribute("Uid")
	local id = model:GetAttribute("Structure")
	local def = id and Config.Structures[id]
	local entry = nil
	for _, e in State.Data and State.Data.Base.Structures or {} do
		if e.Uid == uid then
			entry = e
		end
	end
	if not def or not entry then
		return
	end
	if workspace:GetAttribute("Phase") == "Night" then
		HUD.Toast(T("Not during a raid!"), C.Red)
		Lib.PlaySound("Error")
		return
	end
	local keep = Build.Recent
	stop()
	Build.Recent = keep
	Build.Active = id
	Build.Moving = uid
	State.Building = true
	spot.X, spot.Z, spot.R = entry.X, entry.Z, entry.R or 0
	makeGhost(id)
	local cf = plotCFrame()
	if cf then
		lastWorld = (cf * CFrame.new(spot.X, 0, spot.Z)).Position
	end
	rotateButton.Visible = true
	moreButton.Visible = false
	moveButton.Visible = false
	Lib.SetButton(placeButton, "✅ Here", C.Green)
	Build.RefreshBar()
	bar.Position = UDim2.new(0.5, -HUD.BottomShift(560), 1, -12)
	bar.Visible = true
	Lib.Pop(card)
	HUD.HideTutorial(true)
	HUD.Toast(T("👆 Tap where it should go, then ✅"), C.Cyan)
end

-- (counts change as materials come in)
State.OnChanged(function()
	if Build.Active then
		Build.RefreshBar()
	end
end)

moveButton.Activated:Connect(function()
	if Build.Removing and selected then
		Build.StartMove(selected)
	else
		Lib.PlaySound("Error")
	end
end)

-- a quarter turn, then snap again so the turned footprint stays on your land
function Build.Turn()
	spot.R = (spot.R + 1) % 4
	local cf = plotCFrame()
	if cf then
		moveTo(lastWorld or (cf * CFrame.new(spot.X, 0, spot.Z)).Position)
	end
end

placeButton.Activated:Connect(function()
	if Build.Removing then
		removeSelected()
	end
end)

local function onWorldTap(screen: Vector2)
	if Build.Removing then
		selectStructure(structureAt(screen))
	elseif Build.Active then
		local camera = workspace.CurrentCamera
		local ray = camera:ScreenPointToRay(screen.X, screen.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, terrainParams)
		if hit then
			moveTo(hit.Position)
		end
	end
end

UserInputService.TouchTapInWorld:Connect(function(position, processed)
	if not processed and State.Building then
		onWorldTap(position)
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not State.Building then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if Build.Active then
			place()
		else
			onWorldTap(Vector2.new(input.Position.X, input.Position.Y))
		end
	elseif input.KeyCode == Enum.KeyCode.R and Build.Active then
		Build.Turn()
	elseif input.KeyCode == Enum.KeyCode.X then
		stop()
	end
end)

RunService.RenderStepped:Connect(function()
	if Build.Active then
		render()
	elseif Build.Removing and selected and not selected.Parent then
		selectStructure(nil)
	end
end)

-- leave build mode when night falls on you away from home, or you die
player.CharacterAdded:Connect(function()
	stop()
end)
player:GetAttributeChangedSignal("AtHome"):Connect(function()
	if State.Building and player:GetAttribute("AtHome") ~= true then
		stop()
		HUD.Toast(T("You left home - build mode off."), C.Sub)
	end
end)

return Build
