--[[
	HUD (phone first):
	  top-left   ⭐ level + xp, ❤️ health, 🍖 hunger, 💧 thirst, buffs
	  top-middle ☀️/🌙 the clock (and raiders left at night)
	  top-right  🌲 ⛰️ ⛓️ 🟨 💎 🟫
	  left       📖 Craft  🏠 Build  🎒 Bag  ⬆️ Upgrade  ⚙️
	  bottom     🎓 the tutorial step
	  + toasts (server notices), big banners (night, level up, results)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local State = require(Client.State)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local Panels = require(Client.UI.Panels)
local Guide = require(Client.Controllers.Guide)
local ItemIcon = require(Client.UI.ItemIcon)
local Juice = require(Client.Controllers.Juice)

local New, C, T = Lib.New, Lib.Colors, Lib.T
local player = Players.LocalPlayer
local HUD = {}

-- a dark glass panel with a soft edge (the look of every HUD piece)
local function pill(parent, size: UDim2, position: UDim2, stroke: Color3)
	return New("Frame", {
		BackgroundColor3 = Color3.fromRGB(16, 18, 28),
		BackgroundTransparency = 0.22,
		Size = size,
		Position = position,
		Parent = parent,
	}, {
		Lib.Corner(12),
		Lib.Stroke(stroke:Lerp(Color3.new(1, 1, 1), 0.35), 1.5, 0.35),
		Lib.Gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(175, 180, 200)),
	})
end
HUD.Pill = pill

-- a square glass button with an emoji + a small label under it
local function tile(parent, size: UDim2, icon: string, label: string?, accent: Color3, onClick)
	local button = New("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(16, 18, 28),
		BackgroundTransparency = 0.2,
		Size = size,
		Parent = parent,
	}, {
		Lib.Corner(12),
		Lib.Stroke(accent, 1.5, 0.25),
		Lib.Gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 175, 195)),
	})
	New("Frame", {
		Name = "Accent",
		BackgroundColor3 = accent,
		Size = UDim2.new(1, -16, 0, 3),
		Position = UDim2.new(0, 8, 1, -5),
		BorderSizePixel = 0,
		Parent = button,
	}, { Lib.Corner(2) })
	Lib.Text({
		Name = "Icon",
		Text = icon,
		Size = if label then UDim2.new(1, 0, 0.56, 0) else UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0, if label then 0.04 else 0),
		MaxTextSize = 26,
		Parent = button,
	})
	if label then
		Lib.Text({
			Name = "Label",
			Text = label,
			Font = Lib.BodyFont,
			Size = UDim2.new(1, -4, 0.3, 0),
			Position = UDim2.new(0, 2, 0.6, -2),
			MaxTextSize = 13,
			Parent = button,
		})
	end
	local scale = New("UIScale", { Parent = button })
	button.Activated:Connect(function()
		scale.Scale = 0.9
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		Lib.PlaySound("UI")
		onClick()
	end)
	return button
end
HUD.Tile = tile

---------------------------------------------------------------------------
-- top-left: level, health, hunger, thirst
---------------------------------------------------------------------------
local stats = Root.Cluster("Stats", Vector2.new(0, 0), UDim2.fromOffset(12, 54), UDim2.fromOffset(310, 150))
local levelBadge = New("Frame", {
	BackgroundColor3 = C.Gold,
	Size = UDim2.fromOffset(46, 46),
	Parent = stats,
}, { Lib.Corner(23), Lib.Stroke(Color3.new(0, 0, 0), 2, 0.2) })
local levelText = Lib.Text({ Text = "1", Size = UDim2.fromScale(1, 1), MaxTextSize = 26, Parent = levelBadge })
local _, setXP =
	Lib.Bar({ Size = UDim2.fromOffset(250, 18), Position = UDim2.fromOffset(54, 14), Color = C.Gold, TextSize = 13, Parent = stats })
local _, setHP = Lib.Bar({
	Size = UDim2.fromOffset(304, 28),
	Position = UDim2.fromOffset(0, 54),
	Color = Color3.fromRGB(235, 70, 80),
	TextSize = 18,
	Parent = stats,
})
local _, setHunger = Lib.Bar({
	Size = UDim2.fromOffset(148, 22),
	Position = UDim2.fromOffset(0, 88),
	Color = Color3.fromRGB(255, 160, 60),
	TextSize = 14,
	Parent = stats,
})
local _, setThirst = Lib.Bar({
	Size = UDim2.fromOffset(148, 22),
	Position = UDim2.fromOffset(156, 88),
	Color = Color3.fromRGB(80, 170, 255),
	TextSize = 14,
	Parent = stats,
})
local buffs = Lib.Text({
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Left,
	Size = UDim2.new(1, 0, 0, 22),
	Position = UDim2.fromOffset(0, 116),
	MaxTextSize = 16,
	Parent = stats,
})

---------------------------------------------------------------------------
-- top-middle: the clock
---------------------------------------------------------------------------
local clockCluster = Root.Cluster("Clock", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 8), UDim2.fromOffset(440, 46))
local clockPill = pill(clockCluster, UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(255, 210, 120))
local clockText =
	Lib.Text({ Text = "", Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4), MaxTextSize = 24, Parent = clockPill })
HUD.RaidKilled, HUD.RaidTotal = 0, 0

-- ☰ menu (every feature, unlocked by level) and 🛒 shop: left of the clock
local topLeft = Root.Cluster("TopButtons", Vector2.new(1, 0), UDim2.new(0.5, -230, 0, 8), UDim2.fromOffset(202, 46))
New("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = topLeft,
})
local function labelled(button: GuiObject, text: string)
	local icon = button:FindFirstChild("Icon") :: TextLabel
	icon.Size = UDim2.new(0.4, 0, 1, 0)
	Lib.Text({
		Text = text,
		Size = UDim2.new(0.6, -6, 0.7, 0),
		Position = UDim2.new(0.4, 0, 0.15, 0),
		MaxTextSize = 20,
		Parent = button,
	})
end
local menuButton = tile(topLeft, UDim2.fromOffset(98, 46), "☰", nil, Color3.fromRGB(150, 170, 230), function()
	Panels.Toggle("Menu")
end)
menuButton.LayoutOrder = 1
labelled(menuButton, T("Menu"))
local menuDot = New("Frame", {
	BackgroundColor3 = C.Red,
	Size = UDim2.fromOffset(16, 16),
	Position = UDim2.new(1, -10, 0, -4),
	Visible = false,
	ZIndex = 5,
	Parent = menuButton,
}, { Lib.Corner(8) })
local shopButton = tile(topLeft, UDim2.fromOffset(98, 46), "🛒", nil, Color3.fromRGB(90, 220, 130), function()
	Panels.Toggle("Shop")
end)
shopButton.LayoutOrder = 2
labelled(shopButton, T("Shop"))
HUD.BadgeState = {} -- [menu id] = true: something waits there (☰ shows the dots)

-- 🆘 a neighbour's heart fire is in danger: tap to get an arrow to their base
local helpCluster = Root.Cluster("Help", Vector2.new(1, 0), UDim2.new(1, -12, 0, 90), UDim2.fromOffset(160, 46))
local helpTarget = nil -- { Index, Until }
local helpButton = Lib.Button({
	Text = "🆘 Help!",
	Color = C.Red,
	Size = UDim2.fromScale(1, 1),
	TextSize = 22,
	Parent = helpCluster,
	OnClick = function()
		local index = helpTarget and helpTarget.Index
		local map = workspace:FindFirstChild("Map")
		local plot = map and index and map.Bases:FindFirstChild("Plot_" .. tostring(index))
		local hearth = plot and plot:FindFirstChild("Hearth")
		if hearth and hearth:IsA("Model") and hearth.PrimaryPart then
			Guide.ShowMe(hearth.PrimaryPart.Position, T("🆘 Help %s!", helpTarget.Name))
			HUD.Toast(T("📍 Follow the glowing line!"), C.Gold)
		end
	end,
})
helpCluster.Visible = false
local _ = helpButton

-- 📌 the recipe / building you pinned: what it needs, live, under the materials
local pinCluster = Root.Cluster("Pin", Vector2.new(1, 0), UDim2.new(1, -12, 0, 90), UDim2.fromOffset(300, 62))
local pinCard = New("TextButton", {
	Text = "",
	AutoButtonColor = false,
	BackgroundColor3 = Color3.fromRGB(16, 18, 28),
	BackgroundTransparency = 0.22,
	Size = UDim2.fromScale(1, 1),
	Parent = pinCluster,
}, { Lib.Corner(12), Lib.Stroke(Color3.fromRGB(255, 210, 120), 1.5, 0.3) })
local pinTitle = Lib.Text({
	Text = "",
	Size = UDim2.new(1, -44, 0, 24),
	Position = UDim2.fromOffset(10, 4),
	TextXAlignment = Enum.TextXAlignment.Left,
	MaxTextSize = 18,
	Parent = pinCard,
})
local pinNeeds = Lib.Text({
	Text = "",
	Font = Lib.BodyFont,
	RichText = true,
	Size = UDim2.new(1, -16, 0, 26),
	Position = UDim2.fromOffset(10, 30),
	TextXAlignment = Enum.TextXAlignment.Left,
	MaxTextSize = 15,
	Parent = pinCard,
})
Lib.Button({
	Text = "✖",
	Color = C.Gray,
	Size = UDim2.fromOffset(30, 30),
	Position = UDim2.new(1, -36, 0, 4),
	TextSize = 14,
	Parent = pinCard,
	OnClick = function()
		Net.Fire("SetPin", "")
		if State.Data then
			State.Data.Settings.Pin = ""
		end
		pinCluster.Visible = false
	end,
})
pinCluster.Visible = false
local pinWasReady = nil
local function refreshPin()
	local data = State.Data
	local id = data and data.Settings and data.Settings.Pin or ""
	local item = Config.Items[id]
	local structure = Config.Structures[id]
	local cost = if item and item.Craft then item.Craft.Cost elseif structure then structure.Cost else nil
	if not data or not cost then
		pinCluster.Visible = false
		pinWasReady = nil
		return
	end
	local def = item or structure
	local parts, ready = {}, true
	for _, entry in Util.CostList(Config, data, cost) do
		local icon = Config.Items[entry.Id] and Config.Items[entry.Id].Icon or "?"
		local enough = entry.Have >= entry.Need
		ready = ready and enough
		table.insert(
			parts,
			string.format(
				'<font color="%s">%s %s/%s</font>',
				if enough then "#9CFFB4" else "#FF9C9C",
				icon,
				Util.Format(math.min(entry.Have, entry.Need)),
				Util.Format(entry.Need)
			)
		)
	end
	pinTitle.Text = "📌 " .. def.Icon .. " " .. T(def.Name) .. (if ready then "  ✅" else "")
	pinNeeds.Text = table.concat(parts, "  ")
	pinCluster.Visible = not HUD.BuildHidden
	if ready and pinWasReady == false then
		HUD.Toast(T("📌 Everything for %s %s is ready!", def.Icon, T(def.Name)), C.Green)
		Lib.PlaySound("Reward")
	end
	pinWasReady = ready
end
pinCard.Activated:Connect(function()
	local data = State.Data
	local id = data and data.Settings.Pin or ""
	if Config.Structures[id] then
		Panels.Open("Build", id)
	elseif Config.Items[id] then
		Panels.Open("Craft", id)
	end
end)
State.OnChanged(refreshPin)
HUD.RefreshPin = refreshPin

---------------------------------------------------------------------------
-- top-right: materials
---------------------------------------------------------------------------
local bag = Root.Cluster("Materials", Vector2.new(1, 0), UDim2.new(1, -12, 0, 8), UDim2.fromOffset(330, 76))
New("UIGridLayout", {
	CellSize = UDim2.fromOffset(104, 34),
	CellPadding = UDim2.fromOffset(6, 6),
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = bag,
})
local chips = {}
for order, id in { "Wood", "Stone", "Iron", "Gold", "Diamond", "Leather" } do
	local def = Config.Items[id]
	local chip = pill(bag, UDim2.new(), UDim2.new(), def.Color)
	chip.LayoutOrder = order
	-- a little 3D model of the material (like an item slot)
	local icon = ItemIcon.New(id, UDim2.fromOffset(32, 32))
	icon.Position = UDim2.fromOffset(2, 1)
	icon.Parent = chip
	local label = Lib.Text({
		Text = "0",
		Size = UDim2.new(1, -42, 1, -8),
		Position = UDim2.fromOffset(36, 4),
		TextXAlignment = Enum.TextXAlignment.Right,
		MaxTextSize = 20,
		Parent = chip,
	})
	chips[id] = { Frame = chip, Label = label }
end

---------------------------------------------------------------------------
-- left: the menu
---------------------------------------------------------------------------
local MENU_HEIGHT = 3 * 50 + 2 * 5
local menu = Root.Cluster("Menu", Vector2.new(0, 0), UDim2.fromOffset(12, 200), UDim2.fromOffset(92, MENU_HEIGHT))
New("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = menu })
local badges = {}
for order, entry in
	{
		-- (the three you use all the time; everything else is in ☰)
		{ "Build", "🏠", "Build", Color3.fromRGB(90, 170, 90) },
		{ "Craft", "📖", "Craft", Color3.fromRGB(230, 150, 60) },
		{ "Bag", "🎒", "Bag", Color3.fromRGB(80, 140, 230) },
	}
do
	local button = tile(menu, UDim2.fromOffset(74, 50), entry[2], T(entry[3]), entry[4], function()
		Panels.Toggle(entry[1])
	end)
	button.LayoutOrder = order
	local dot = New("Frame", {
		BackgroundColor3 = C.Red,
		Size = UDim2.fromOffset(16, 16),
		Position = UDim2.new(1, -10, 0, -4),
		Visible = false,
		ZIndex = 5,
		Parent = button,
	}, { Lib.Corner(8) })
	badges[entry[1]] = dot
end
HUD.Badges = badges

---------------------------------------------------------------------------
-- top: what to do next (the tutorial step, then the next villager to
-- free), right under the clock - the bottom edge belongs to the hotbar
---------------------------------------------------------------------------
local TUTORIAL_W, TUTORIAL_H = 440, 50
local tutorialHidden = false -- (hidden while building)
local tutorialCluster = Root.Cluster("Tutorial", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 60), UDim2.fromOffset(TUTORIAL_W, TUTORIAL_H))
local tutorialCard = pill(tutorialCluster, UDim2.fromScale(1, 1), UDim2.new(), C.Gold)
local tutorialText = Lib.Text({
	Text = "",
	Size = UDim2.new(1, -86, 1, -8),
	Position = UDim2.fromOffset(10, 4),
	TextXAlignment = Enum.TextXAlignment.Left,
	MaxTextSize = 19,
	Parent = tutorialCard,
})
local goal = nil -- after the tutorial: { Id, Position } of the next villager to free
local titanShown = false -- (the card is showing the 🗿 titan)
local skipButton = Lib.Button({
	Text = "Skip",
	Color = C.Gray,
	Size = UDim2.fromOffset(66, 36),
	Position = UDim2.new(1, -72, 0.5, -18),
	TextSize = 16,
	Parent = tutorialCard,
	OnClick = function()
		local titanAt = workspace:GetAttribute("TitanAt")
		if titanShown and typeof(titanAt) == "Vector3" then
			Guide.ShowMe(titanAt, T("🗿 Ancient Titan"))
		elseif goal then
			local def = Config.Villagers[goal.Id]
			local map = workspace:FindFirstChild("Map")
			local places = map and map:FindFirstChild("Places")
			local cage = places and places:FindFirstChild("Cage_" .. goal.Id)
			if cage and cage:IsA("Model") then
				Guide.ShowMe(cage:GetPivot().Position, "🆘 " .. def.Icon .. " " .. T(def.Name))
				HUD.Toast(T("🏴 Beat the guards, then hold the prompt on the cage!"), C.Gold)
			end
		else
			Net.Fire("SkipTutorial")
		end
	end,
})

function HUD.HideTutorial(hidden: boolean)
	tutorialHidden = hidden
	HUD.BuildHidden = hidden
	if hidden then
		pinCluster.Visible = false
	else
		refreshPin()
	end
	if hidden then
		tutorialCluster.Visible = false
	elseif HUD.Refresh then
		local ok, err = pcall(HUD.Refresh)
		if not ok then
			warn("[HUD] refresh failed: " .. tostring(err))
		end
	end
end

---------------------------------------------------------------------------
-- toasts + banners
---------------------------------------------------------------------------
local toastCluster = Root.Cluster("Toasts", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 62), UDim2.fromOffset(560, 150), Root.Overlay)

-- on touch screens the action buttons own the bottom-right corner: how far a
-- bottom-centred bar `width` (design px) must move left to stay clear of them
local UserInputService = game:GetService("UserInputService")
HUD.HotbarHeight = 64
HUD.ActionWidth = 160 -- (the big action button + its margin, design px)
function HUD.BottomShift(width: number): number
	local camera = workspace.CurrentCamera
	if not camera or not UserInputService.TouchEnabled then
		return 0
	end
	local scale = Root.Scale()
	-- (the width the HUD really lays out in: side notches are not part of it)
	local vw = if Root.Gui.AbsoluteSize.X > 0 then Root.Gui.AbsoluteSize.X else camera.ViewportSize.X
	local over = (vw / 2 + width / 2 * scale) - (vw - 135 - HUD.ActionWidth * scale) + 6
	-- (never further than the menu on the left)
	local room = vw / 2 - width / 2 * scale - (12 + 92 * scale + 6)
	return math.clamp(over, 0, math.max(0, room))
end

-- clusters scale but their positions don't: keep the menu under the stats
-- and the toasts under the clock on every screen size
local GuiService = game:GetService("GuiService")
local function placeClusters()
	local scale = Root.Scale()
	local menuTop = 54 + 140 * scale + 8
	menu.Position = UDim2.fromOffset(12, menuTop)
	-- (very short screens: shrink the menu so its last button stays on screen)
	local avail = Root.Gui.AbsoluteSize.Y - menuTop - 8
	local menuScale = menu:FindFirstChildOfClass("UIScale")
	if menuScale and avail > 0 then
		menuScale.Scale = math.min(scale, avail / MENU_HEIGHT)
	end
	local inset = 0
	pcall(function()
		inset = GuiService:GetGuiInset().Y
	end)
	-- under the clock: the next-step card, then the toasts
	local underClock = 8 + 46 * scale + 6
	tutorialCluster.Position = UDim2.new(0.5, 0, 0, underClock)
	local cardRoom = if tutorialCluster.Visible then TUTORIAL_H * scale + 6 else 0
	toastCluster.Position = UDim2.new(0.5, 0, 0, inset + underClock + cardRoom)
	helpCluster.Position = UDim2.new(1, -12, 0, 8 + 76 * scale + 6)
	pinCluster.Position = UDim2.new(1, -12, 0, 8 + 76 * scale + 6 + (if helpCluster.Visible then 52 * scale else 0))
	topLeft.Position = UDim2.new(0.5, -(220 * scale + 8), 0, 8)
	if HUD.PlaceExtras then
		HUD.PlaceExtras(scale)
	end
end
placeClusters()
local function hookViewport()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(placeClusters)
	end
	placeClusters()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookViewport)
hookViewport()
Root.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeClusters)
tutorialCluster:GetPropertyChangedSignal("Visible"):Connect(placeClusters) -- (the toasts move up / down)
New("UIListLayout", {
	Padding = UDim.new(0, 4),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = toastCluster,
})
local toastOrder = 0
function HUD.Toast(text: string, color: Color3?)
	toastOrder += 1
	local frame = pill(toastCluster, UDim2.fromOffset(560, 40), UDim2.new(), color or C.Gold)
	frame.LayoutOrder = toastOrder
	Lib.Text({
		Text = text,
		TextColor3 = color or C.Text,
		Size = UDim2.new(1, -16, 1, -6),
		Position = UDim2.fromOffset(8, 3),
		MaxTextSize = 19,
		Parent = frame,
	})
	Lib.Pop(frame)
	local list = {}
	for _, child in toastCluster:GetChildren() do
		if child:IsA("Frame") then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #list > 3 do
		table.remove(list, 1):Destroy()
	end
	task.delay(4, function()
		if frame.Parent then
			TweenService:Create(frame, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			task.wait(0.4)
			frame:Destroy()
		end
	end)
end

local bannerCluster = Root.Cluster("Banner", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.4), UDim2.fromOffset(760, 150), Root.Overlay)
local bannerTitle = Lib.Text({ Text = "", Size = UDim2.new(1, 0, 0, 80), MaxTextSize = 64, Visible = false, Parent = bannerCluster })
local bannerSub = Lib.Text({
	Text = "",
	Font = Lib.BodyFont,
	Size = UDim2.new(1, 0, 0, 52),
	Position = UDim2.fromOffset(0, 84),
	MaxTextSize = 24,
	Visible = false,
	Parent = bannerCluster,
})
local bannerSerial = 0
HUD.LastBannerAt = 0
function HUD.Banner(title: string, sub: string?, color: Color3?, seconds: number?)
	HUD.LastBannerAt = os.clock()
	bannerSerial += 1
	local serial = bannerSerial
	bannerTitle.Text = title
	bannerTitle.TextColor3 = color or C.Gold
	bannerSub.Text = sub or ""
	bannerTitle.Visible = true
	bannerSub.Visible = sub ~= nil
	Lib.Pop(bannerTitle)
	task.delay(seconds or 3.5, function()
		if bannerSerial == serial then
			bannerTitle.Visible = false
			bannerSub.Visible = false
		end
	end)
end

---------------------------------------------------------------------------
-- refresh
---------------------------------------------------------------------------
local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local shown = {}
local function refresh()
	local data, derived = State.Data, State.Derived
	if not data then
		return
	end
	levelText.Text = tostring(data.Level)
	local need = derived and derived.XPNeed or Util.XPForLevel(Config, data.Level)
	setXP(data.XP / need, T("Lv %d  •  %s / %s XP", data.Level, Util.Format(data.XP), Util.Format(need)))
	setHunger(
		data.Hunger / Config.Player.Hunger,
		"🍖 " .. math.floor(data.Hunger),
		if data.Hunger < 20 then C.Red else Color3.fromRGB(255, 160, 60)
	)
	setThirst(
		data.Thirst / Config.Player.Thirst,
		"💧 " .. math.floor(data.Thirst),
		if data.Thirst < 20 then C.Red else Color3.fromRGB(80, 170, 255)
	)
	local parts = {}
	for id, left in data.Buffs or {} do
		local def = Config.Buffs[id]
		if def then
			table.insert(parts, def.Icon .. " " .. Util.FormatTime(left))
		end
	end
	buffs.Text = table.concat(parts, "   ")
	for id, chip in chips do
		local n = Util.Count(data, id)
		if shown[id] and n > shown[id] then
			Lib.Pop(chip.Frame)
		end
		shown[id] = n
		chip.Label.Text = Util.Format(n)
		-- (only what you have: wood + stone always, the rest once you get some)
		chip.Frame.Visible = id == "Wood" or id == "Stone" or n > 0
	end
	local tutorial = data.Tutorial
	local step = if tutorial and not tutorial.Done then Config.Tutorial.Steps[tutorial.Step] else nil
	-- 🎯 after the tutorial: the next villager to free is your goal (by day)
	goal = nil
	if not step and workspace:GetAttribute("Phase") ~= "Night" and workspace:GetAttribute("Phase") ~= "Dusk" then
		for _, id in Config.VillagerOrder do
			if not (data.Villagers and data.Villagers[id]) then
				goal = { Id = id }
				break
			end
		end
	end
	-- 🗿 a titan is awake: everyone's goal for now
	local titanAt = workspace:GetAttribute("TitanAt")
	titanShown = typeof(titanAt) == "Vector3" and step == nil
	tutorialCluster.Visible = (step ~= nil or goal ~= nil or titanShown) and not tutorialHidden
	if titanShown then
		local hp = tonumber(workspace:GetAttribute("TitanHP")) or 1
		tutorialText.Text = T("🗿 Ancient Titan awake! Beat it together (%d%% left)", math.floor(hp * 100 + 0.5))
		Lib.SetButton(skipButton, "📍", C.Red)
	elseif step then
		local text = T(step.Text, step.Target)
		if step.Target > 1 then
			text ..= string.format("  (%d/%d)", tutorial.Progress, step.Target)
		end
		tutorialText.Text = "🎓 " .. text
		Lib.SetButton(skipButton, "Skip", C.Gray)
	elseif goal then
		local def = Config.Villagers[goal.Id]
		local poiName = def.POI
		for _, poi in Config.POIs do
			if poi.Id == def.POI then
				poiName = poi.Icon .. " " .. T(poi.Name)
			end
		end
		tutorialText.Text = if Util.LevelOk(data, def.Level)
			then T("🎯 Free the %s %s at %s", def.Icon, T(def.Name), poiName)
			else T("🎯 Reach level %d, then free the %s %s", def.Level, def.Icon, T(def.Name))
		Lib.SetButton(skipButton, "📍", C.Gold)
	end
	-- a dot on Build when a station / wall is the next step
	badges.Build.Visible = step ~= nil and (step.Id == "Workbench" or step.Id == "Walls" or step.Id == "Tower")
	badges.Craft.Visible = step ~= nil and step.Id == "StoneAxe"
	-- 🎁 today's gift is waiting
	local daily = data.Daily
	local giftWaiting = daily ~= nil
		and daily.Day ~= math.floor(workspace:GetServerTimeNow() / 86400)
		and (data.Tutorial and data.Tutorial.Done) == true
	-- 🏆 an achievement tier is ready to claim
	local ready = false
	for _, def in Config.Achievements do
		local claimed = tonumber(data.Achieved and data.Achieved[def.Id]) or 0
		local goal = def.Tiers[claimed + 1]
		if goal and Util.AchievementValue(data, def.Stat, Config) >= goal then
			ready = true
			break
		end
	end
	-- the ☰ menu shows where something waits
	local state = HUD.BadgeState
	state.Daily = giftWaiting
	state.Trophies = ready
	state.Build = badges.Build.Visible
	state.Craft = badges.Craft.Visible
	menuDot.Visible = giftWaiting or ready
	HUD.Refreshed = os.clock()
end
State.OnChanged(refresh)
HUD.Refresh = refresh
for _, attribute in { "TitanAt", "TitanHP" } do
	workspace:GetAttributeChangedSignal(attribute):Connect(function()
		pcall(refresh)
	end)
end
Net.On("TitanAwake", function(at)
	HUD.Banner(T("🗿 ANCIENT TITAN!"), T("Everyone: beat it together for a big reward"), C.Red, 4)
	Lib.PlaySound("Roar")
	Lib.PlaySound("Alarm", 0.5)
	Juice.Shake(0.7, 1.4)
	Juice.ScreenFlash(Color3.fromRGB(255, 90, 40), 0.25)
	-- (the arrow only for players past the tutorial and strong enough)
	local data = State.Data
	local ready = data and data.Tutorial and data.Tutorial.Done and (data.Level or 1) >= Config.Coop.Titan.MinLevel
	if typeof(at) == "Vector3" and ready then
		Guide.ShowMe(at, T("🗿 Ancient Titan"))
	end
end)
workspace:GetAttributeChangedSignal("Phase"):Connect(function()
	task.defer(refresh)
end)

local function clock()
	local phase = workspace:GetAttribute("Phase") or "Day"
	local ends = workspace:GetAttribute("PhaseEnds") or 0
	local day = workspace:GetAttribute("DayNumber") or 1
	local left = Util.FormatTime(math.max(0, ends - workspace:GetServerTimeNow()))
	local stroke = clockPill:FindFirstChildOfClass("UIStroke")
	if phase == "Night" then
		local text = T("🌙 Night %d  •  %s", day, left)
		if HUD.RaidTotal > 0 then
			text ..= "  •  👹 " .. (HUD.RaidTotal - HUD.RaidKilled) .. "/" .. HUD.RaidTotal
		end
		clockText.Text = text
		clockText.TextColor3 = if workspace:GetAttribute("BloodMoon") then Color3.fromRGB(255, 90, 90) else Color3.fromRGB(170, 190, 255)
		stroke.Color = clockText.TextColor3
	elseif phase == "Dusk" then
		clockText.Text = if Util.RaidEligible(Config, State.Data)
			then T("🌇 Raiders come in %s - get home!", left)
			else T("🌇 Night in %s (no raiders yet)", left)
		clockText.TextColor3 = if math.floor(os.clock() * 3) % 2 == 0 then C.Red else C.Gold
		stroke.Color = C.Red
	elseif phase == "Dawn" then
		clockText.Text = T("🌅 Dawn of day %d", day + 1)
		clockText.TextColor3 = C.Gold
		stroke.Color = C.Gold
	else
		clockText.Text = T("☀️ Day %d  •  night in %s", day, left)
		clockText.TextColor3 = Color3.fromRGB(255, 230, 150)
		stroke.Color = Color3.fromRGB(255, 210, 120)
	end
	local h = humanoid()
	if h then
		setHP(h.Health / math.max(1, h.MaxHealth), "❤️ " .. math.ceil(h.Health) .. " / " .. math.floor(h.MaxHealth))
	end
end
task.spawn(function()
	while true do
		task.wait(0.25)
		pcall(clock)
	end
end)

---------------------------------------------------------------------------
-- server messages
---------------------------------------------------------------------------
Net.On("Notify", function(text, color)
	HUD.Toast(text, color)
end)
Net.On("Announce", function(text, color)
	HUD.Toast(text, color)
end)
Net.On("HelpCall", function(userId, name, index, ratio)
	if userId == player.UserId or type(index) ~= "number" then
		return
	end
	helpTarget = { Index = index, Name = tostring(name), Until = os.clock() + 30 }
	helpCluster.Visible = true
	placeClusters()
	Lib.Pop(helpButton)
	if (ratio or 1) < 1 then
		HUD.Toast(
			T("🆘 %s's heart fire is at %d%% - go help! (all the loot + bonus XP)", tostring(name), math.floor((ratio or 0) * 100)),
			C.Red
		)
	end
	Lib.PlaySound("Alarm", 0.4)
	task.delay(30.5, function()
		if helpTarget and os.clock() >= helpTarget.Until then
			helpTarget = nil
			helpCluster.Visible = false
			placeClusters()
		end
	end)
end)
-- 📦 what you got goes to the pickup feed on the right (same items merge),
-- not the toasts in the middle: those stay for things you must read
local lastPickupSound = 0
Net.On("ItemGain", function(id, n)
	local def = Config.Items[id]
	if def and n > 0 then
		Juice.Feed(id, n)
		if os.clock() - lastPickupSound > 0.12 then
			lastPickupSound = os.clock()
			Lib.PlaySound("Pickup")
		end
	end
end)
Net.On("LevelUp", function(level)
	-- what this level gave you (every level makes you a bit stronger)
	local perks =
		T("+%d ❤️  +%d%% ⚔️", Config.Levels.HealthPerLevel or 0, math.floor((Config.Levels.DamagePerLevel or 0) * 100 + 0.5))
	local opened = Util.EnhanceCap(Config, { Level = level }) > Util.EnhanceCap(Config, { Level = level - 1 })
	local upgraded = Util.UpgradeCap(Config, { Level = level }) > Util.UpgradeCap(Config, { Level = level - 1 })
	if opened then
		perks ..= "  •  " .. T("⚒️ gear up to +%d", Util.EnhanceCap(Config, { Level = level }))
	elseif upgraded then
		perks ..= "  •  " .. T("🛡️ upgrades up to Lv %d", Util.UpgradeCap(Config, { Level = level }))
	end
	HUD.Banner(T("⭐ LEVEL %d!", level), perks, C.Gold, 3)
	Lib.PlaySound("LevelUp")
	Lib.PlaySound("Rise", 0.6)
	-- ✨ a burst of light around you, the screen glows gold, the view kicks
	Juice.ScreenFlash(C.Gold, 0.3)
	Juice.Punch(8)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		Juice.Burst(root.Position + Vector3.new(0, 2, 0), C.Gold, 40, "Confetti")
		Juice.Burst(root.Position, Color3.fromRGB(255, 240, 150), 30, "Sparks")
	end
end)
Net.On("Phase", function(phase, _ends, day, blood)
	if phase == "Dusk" then
		if not Util.RaidEligible(Config, State.Data) then
			-- (no raiders for you yet: say so, instead of a scary alarm)
			HUD.Banner(T("🌙 A QUIET NIGHT"), T("No raiders while you learn - finish the tutorial steps first"), C.Blue, 4)
			return
		end
		HUD.Banner(
			if blood then T("🩸 BLOOD MOON") else T("🌇 NIGHT IS COMING"),
			T("Get home and get ready to defend!"),
			if blood then C.Red else C.Gold,
			4
		)
		Lib.PlaySound("Alarm")
	elseif phase == "Day" then
		HUD.RaidKilled, HUD.RaidTotal = 0, 0
		HUD.Banner(T("☀️ DAY %d", day or 1), T("Gather, craft and build!"), Color3.fromRGB(255, 230, 150), 2.5)
	end
end)
Net.On("RaidStart", function(count, boss, blood)
	HUD.RaidKilled, HUD.RaidTotal = 0, count or 0
	local title = if boss then T("👑 BOSS NIGHT!") elseif blood then T("🩸 BLOOD MOON RAID!") else T("🌙 RAIDERS ATTACK!")
	HUD.Banner(
		title,
		T("%d raiders are coming for your base", count or 0),
		if boss or blood then C.Red else Color3.fromRGB(170, 190, 255),
		4
	)
	Lib.PlaySound("Alarm")
	-- 🚨 the night starts with a jolt
	Juice.ScreenFlash(if boss or blood then C.Red else Color3.fromRGB(120, 140, 255), 0.28)
	Juice.Shake(if boss then 0.6 else 0.35, 0.8)
	if boss then
		task.delay(0.6, Lib.PlaySound, "Roar")
	end
end)
Net.On("RaidProgress", function(killed, total)
	-- (the server counts raiders spawned so far; RaidStart told us the whole night)
	HUD.RaidKilled, HUD.RaidTotal = killed, math.max(HUD.RaidTotal, total or 0)
end)
Net.On("RaidWon", function(nights, killed, boss)
	HUD.Banner(
		T("🌅 YOU SURVIVED!"),
		T("Night %d survived  •  %d raiders beaten", nights, killed) .. (if boss then "  •  👑" else ""),
		C.Gold,
		5
	)
	Lib.PlaySound("Victory")
	Lib.PlaySound("Cheer", 0.5)
	Juice.ScreenFlash(C.Gold, 0.32)
	Juice.Punch(7)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		Juice.Burst(root.Position + Vector3.new(0, 3, 0), C.Gold, 90, "Confetti")
	end
	HUD.RaidKilled, HUD.RaidTotal = 0, 0
end)
Net.On("RaidLost", function(taken)
	local parts = {}
	for id, n in taken or {} do
		local def = Config.Items[id]
		if def then
			table.insert(parts, "-" .. Util.Format(n) .. " " .. def.Icon)
		end
	end
	HUD.Banner(T("💔 YOUR BASE WAS RAIDED"), table.concat(parts, "  "), C.Red, 5)
	Lib.PlaySound("Error")
	Juice.ScreenFlash(Color3.fromRGB(120, 0, 0), 0.4)
	Juice.Shake(0.4, 0.6)
end)
local lastHearthAlert = 0
Net.On("HearthHit", function(ratio)
	if os.clock() - lastHearthAlert > 6 then
		lastHearthAlert = os.clock()
		HUD.Toast(T("🔥 Your heart fire is under attack! (%d%%)", math.floor(ratio * 100)), C.Red)
		Lib.PlaySound("Alarm", 0.6)
	end
end)
Net.On("StructureBroken", function(id)
	local def = Config.Structures[id]
	if def then
		HUD.Toast(T("💥 Your %s broke! Repair it in ⬆️ Upgrade.", def.Name), Color3.fromRGB(255, 150, 90))
	end
end)
Net.On("Died", function()
	HUD.Banner(T("💀 You fell!"), T("You'll wake up at home"), C.Red, 3)
end)
Net.On("TutorialStep", function()
	Lib.PlaySound("Reward")
end)
Net.On("MachineUpgraded", function(id, level)
	local def = Config.Structures[id]
	if def then
		if Util.IsDefense(def) then
			HUD.Toast(T("🛡️ %s %s is now level %d! (+15%% health and damage)", def.Icon, T(def.Name), level), C.Gold)
		else
			HUD.Toast(T("🏭 %s %s is now level %d! (+50%% output)", def.Icon, T(def.Name), level), C.Gold)
		end
		Lib.PlaySound("Rise")
		Lib.PlaySound("Sparkle", 0.6)
	end
end)
Net.On("Rescued", function(id)
	local def = Config.Villagers[id]
	if def and os.clock() - HUD.LastBannerAt < 1 then
		task.wait(3) -- (let the level-up banner that came with the XP show first)
	end
	if def then
		HUD.Banner(
			T("🎉 %s %s FREED!", def.Icon, T(def.Name)),
			T("They live at your home now: %s", T(def.Desc)),
			Color3.fromRGB(140, 255, 170),
			4
		)
		Lib.PlaySound("Fanfare")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			Juice.Burst(root.Position + Vector3.new(0, 3, 0), C.Green, 60, "Confetti")
		end
	end
end)
Net.On("Crafted", function(id, n)
	local def = Config.Items[id]
	if def then
		HUD.Toast(T("✨ Made %s %s", def.Icon, def.Name) .. (if (n or 1) > 1 then " x" .. n else ""), C.Green)
		Lib.PlaySound("Craft")
		Lib.PlaySound("Sparkle", 0.5)
	end
end)
-- 🔨 a puff of dust where it went up, and it pops into place
Net.On("Built", function(_id, position)
	Lib.PlaySound("Build")
	if typeof(position) == "Vector3" then
		Juice.Burst(position, Color3.fromRGB(190, 170, 140), 14, "Dust")
		Juice.Burst(position + Vector3.new(0, 1, 0), Color3.fromRGB(220, 190, 140), 10, "Chips")
	end
end)

return HUD
