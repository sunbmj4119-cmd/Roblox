--[[
	Hotbar (like Minecraft's): six slots along the bottom, always showing
	what you carry and letting you use it with one tap.

	  🪓 axe   ⛏️ pickaxe   ⚔️ melee   🏹 bow   🍖 food   💧 water

	  - the slot the big action button is using lights up (chopping = axe)
	  - tools / weapons: tap to see the next upgrade in the crafting book
	  - food: eat the best thing (pulses red when you're hungry)
	  - water: fill your bucket at a pond, drink water you carry, or get an
	    arrow to the nearest water
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local State = require(Client.State)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local ItemIcon = require(Client.UI.ItemIcon)
local Panels = require(Client.UI.Panels)
local HUD = require(Client.Controllers.HUD)
local Guide = require(Client.Controllers.Guide)
local Action = require(Client.Controllers.Action)

local New, C, T = Lib.New, Lib.Colors, Lib.T
local player = Players.LocalPlayer

local SLOT = 62
local GAP = 6
local KEYS = { "Axe", "Pickaxe", "Melee", "Ranged", "Food", "Water" }
local WIDTH = #KEYS * SLOT + (#KEYS - 1) * GAP

local cluster = Root.Cluster("Hotbar", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -10), UDim2.fromOffset(WIDTH, HUD.HotbarHeight))
New("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	Padding = UDim.new(0, GAP),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = cluster,
})

local function place()
	cluster.Position = UDim2.new(0.5, -HUD.BottomShift(WIDTH), 1, -10)
end
HUD.PlaceExtras = function()
	place()
end
place()

-- the next thing to craft for a tool / weapon slot: the cheapest one you
-- don't own that is better than what you have (better = power > 0)
local function nextUpgrade(data, test, power): string?
	local best, bestLevel = nil, math.huge
	for id, def in Config.Items do
		if def.Craft and test(def) and not Util.Owns(data, id) and power(def) > 0 and (def.Craft.Level or 1) < bestLevel then
			best, bestLevel = id, def.Craft.Level or 1
		end
	end
	return best
end
local function always()
	return 1
end

local function foodCount(data): (number, string?)
	local total, best, bestHunger = 0, nil, -1
	for id, def in Config.Items do
		if def.Kind == "Food" and (def.Hunger or 0) > 0 then
			local n = Util.Count(data, id)
			total += n
			if n > 0 and def.Hunger > bestHunger then
				best, bestHunger = id, def.Hunger
			end
		end
	end
	return total, best
end

local slots = {}
local SLOT_INFO = {
	Axe = { Empty = "🪓", Accent = Color3.fromRGB(200, 150, 90) },
	Pickaxe = { Empty = "⛏️", Accent = Color3.fromRGB(170, 170, 185) },
	Melee = { Empty = "⚔️", Accent = Color3.fromRGB(235, 90, 90) },
	Ranged = { Empty = "🏹", Accent = Color3.fromRGB(120, 200, 110) },
	Food = { Empty = "🍖", Accent = Color3.fromRGB(255, 160, 60) },
	Water = { Empty = "💧", Accent = Color3.fromRGB(90, 170, 255) },
}

local function onTap(key: string)
	local data = State.Data
	if not data then
		return
	end
	if key == "Food" then
		local _, best = foodCount(data)
		if best then
			Net.Invoke("Eat", best)
		else
			Action.EatBest() -- (no food: it explains where to get some)
		end
	elseif key == "Water" then
		local hasBucket = Util.BestTool(Config, data, "Bucket") ~= nil
		if player:GetAttribute("NearWater") == true and hasBucket then
			Action.FillBucket()
		elseif Util.Count(data, "Water") > 0 then
			if not Net.Invoke("Eat", "Water") then
				Lib.PlaySound("Error")
			end
		elseif player:GetAttribute("NearWater") == true then
			Net.Invoke("Drink")
		else
			local at = Net.Invoke("FindSource", "Water")
			if typeof(at) == "Vector3" then
				Guide.ShowMe(at, T("💧 Water"))
				HUD.Toast(T("💧 No water with you - follow the line to a pond."), C.Blue)
			end
		end
	elseif key == "Axe" or key == "Pickaxe" then
		local _, have = Util.BestTool(Config, data, key)
		local id = nextUpgrade(data, function(def)
			return def.Kind == "Tool" and def.ToolKind == key
		end, function(def)
			return def.Tier - (if have then have.Tier else 0)
		end)
		Panels.Open("Craft", id)
	elseif key == "Melee" or key == "Ranged" then
		local owned = Util.Weapon(Config, data, key)
		if owned then
			Panels.Open("Bag")
		else
			Panels.Open(
				"Craft",
				nextUpgrade(data, function(def)
					return def.Kind == "Weapon" and def.Slot == key
				end, always)
			)
		end
	end
end

for order, key in KEYS do
	local info = SLOT_INFO[key]
	local button = New("TextButton", {
		Name = key,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(16, 18, 28),
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(SLOT, SLOT),
		LayoutOrder = order,
		Parent = cluster,
	}, { Lib.Corner(10), Lib.Gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 175, 195)) })
	local stroke = Lib.Stroke(info.Accent, 2, 0.45)
	stroke.Parent = button
	local icon = ItemIcon.New(nil, UDim2.new(1, -8, 1, -8))
	icon.Position = UDim2.fromOffset(4, 2)
	icon.Parent = button
	local empty = Lib.Text({
		Text = info.Empty,
		Size = UDim2.new(1, -16, 1, -16),
		Position = UDim2.fromOffset(8, 8),
		MaxTextSize = 30,
		Parent = button,
	})
	empty.TextTransparency = 0.55
	local count = Lib.Text({
		Text = "",
		Size = UDim2.new(1, -6, 0, 18),
		Position = UDim2.new(0, 3, 1, -20),
		TextXAlignment = Enum.TextXAlignment.Right,
		MaxTextSize = 16,
		Parent = button,
	})
	local scale = New("UIScale", { Parent = button })
	button.Activated:Connect(function()
		scale.Scale = 0.88
		task.delay(0.08, function()
			scale.Scale = 1
		end)
		Lib.PlaySound("UI")
		onTap(key)
	end)
	slots[key] = { Button = button, Icon = icon, Empty = empty, Count = count, Stroke = stroke, Accent = info.Accent }
end

local function show(key: string, id: string?, n: number?)
	local slot = slots[key]
	ItemIcon.Set(slot.Icon, id)
	slot.Empty.Visible = id == nil
	slot.Count.Text = if n and n > 0 then Util.Format(n) elseif n then "0" else ""
	slot.Count.TextColor3 = if n == 0 then Color3.fromRGB(255, 140, 140) else Color3.new(1, 1, 1)
end

local function refresh()
	local data = State.Data
	if not data then
		return
	end
	show("Axe", (Util.BestTool(Config, data, "Axe")))
	show("Pickaxe", (Util.BestTool(Config, data, "Pickaxe")))
	show("Melee", (Util.Weapon(Config, data, "Melee")))
	show("Ranged", (Util.Weapon(Config, data, "Ranged")))
	local food, best = foodCount(data)
	show("Food", best or "Berries", food)
	show("Water", "Water", Util.Count(data, "Water"))
end
State.OnChanged(refresh)

-- light up what's in use; pulse food / water when you need them
local lastCheck = 0
RunService.Heartbeat:Connect(function()
	local clock = os.clock()
	if clock - lastCheck < 0.15 then
		return
	end
	lastCheck = clock
	cluster.Visible = State.Data ~= nil and not State.Building
	local data = State.Data
	local using = {
		Axe = State.ActionTool == "Axe",
		Pickaxe = State.ActionTool == "Pickaxe",
		Melee = State.ActionKind == "Attack" and State.ActionIcon ~= "🏹",
		Ranged = State.ActionKind == "Attack" and State.ActionIcon == "🏹",
		Water = State.ActionKind == "Drink",
	}
	local pulse = (math.sin(clock * 6) + 1) / 2
	for key, slot in slots do
		local need = data and ((key == "Food" and data.Hunger < 30) or (key == "Water" and data.Thirst < 30))
		if using[key] then
			slot.Stroke.Color = Color3.fromRGB(255, 230, 120)
			slot.Stroke.Transparency = 0
			slot.Stroke.Thickness = 3
		elseif need then
			slot.Stroke.Color = C.Red
			slot.Stroke.Transparency = 0.6 - pulse * 0.6
			slot.Stroke.Thickness = 3
		else
			slot.Stroke.Color = slot.Accent
			slot.Stroke.Transparency = 0.45
			slot.Stroke.Thickness = 2
		end
	end
end)

return {}
