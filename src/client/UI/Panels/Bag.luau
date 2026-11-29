--[[
	🎒 Bag: everything you carry, eat food, pick your gear.
	  left:  materials and food (tap food to eat it)
	  right: ⚔️ melee / 🏹 bow / 🛡️ armor (tap to switch) + your best tools
]]
local Bag = { Title = "🎒 BAG", Color = Color3.fromRGB(120, 150, 90) }

local ItemIcon = require(script.Parent.Parent.ItemIcon)

function Bag.Build(content, ctx)
	local Lib, State, Net, Config, Util = ctx.Lib, ctx.State, ctx.Net, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	Lib.Text({
		Text = "📦 Items (tap food to eat)",
		Size = UDim2.new(0.55, -10, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 20,
		Parent = content,
	})
	local grid = Lib.Scroll({ Size = UDim2.new(0.55, -10, 1, -32), Position = UDim2.fromOffset(0, 32), Parent = content })
	Lib.Grid(UDim2.fromOffset(84, 92), 8).Parent = grid
	Lib.Padding(2).Parent = grid

	local gear = New("Frame", {
		BackgroundColor3 = C.PanelLight,
		Size = UDim2.new(0.45, 0, 1, 0),
		Position = UDim2.fromScale(0.55, 0),
		Parent = content,
	}, { Lib.Corner(14) })

	-- the next owned item of a slot after the current one
	local function cycle(slot: string)
		local d = State.Data
		if not d then
			return
		end
		local options = {}
		for id, def in Config.Items do
			if Util.Owns(d, id) and ((slot == "Armor" and def.Kind == "Armor") or (def.Kind == "Weapon" and def.Slot == slot)) then
				table.insert(options, { Id = id, Score = def.Damage or def.Health or 0 })
			end
		end
		table.sort(options, function(a, b)
			return a.Score < b.Score
		end)
		if slot == "Armor" then
			table.insert(options, 1, { Id = "None" })
		end
		if #options <= 1 then
			if ctx.HUD then
				ctx.HUD.Toast(T("Craft more gear in the 📖 crafting book!"), C.Sub)
			end
			return
		end
		local current = if slot == "Armor" then (Util.Armor(Config, d) or "None") else Util.Weapon(Config, d, slot)
		local index = 1
		for i, option in options do
			if option.Id == current then
				index = i
			end
		end
		local nextOption = options[index % #options + 1]
		Net.Fire("Equip", slot, nextOption.Id)
	end

	local function gearRow(parent: Instance, y: number, label: string, id: string?, slot: string?)
		local def = id and Config.Items[id]
		local button = Lib.Button({
			Text = "",
			Color = if def then C.Card else C.Gray,
			Size = UDim2.new(1, -20, 0, 54),
			Position = UDim2.fromOffset(10, y),
			Parent = parent,
			OnClick = function()
				if slot then
					cycle(slot)
				end
			end,
		})
		Lib.Text({
			Text = label,
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			Size = UDim2.new(1, -16, 0, 16),
			Position = UDim2.fromOffset(10, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 13,
			ZIndex = 3,
			Parent = button,
		})
		local stat = ""
		if def and def.Kind == "Weapon" then
			stat = T("⚔️ %d", def.Damage)
		elseif def and def.Kind == "Armor" then
			stat = T("❤️+%d 🛡️%d%%", def.Health, math.floor(def.Reduce * 100 + 0.5))
		elseif def and def.Kind == "Tool" then
			stat = T("power %d", def.Power or 1)
		end
		Lib.Text({
			Text = if def then def.Icon .. " " .. T(def.Name) else T("— none —"),
			Size = UDim2.new(1, -110, 0, 28),
			Position = UDim2.fromOffset(10, 21),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 19,
			ZIndex = 3,
			Parent = button,
		})
		Lib.Text({
			Text = stat .. (if slot then " 🔄" else ""),
			Size = UDim2.new(0, 96, 0, 28),
			Position = UDim2.new(1, -104, 0, 21),
			TextXAlignment = Enum.TextXAlignment.Right,
			MaxTextSize = 16,
			ZIndex = 3,
			Parent = button,
		})
	end

	local function refresh()
		local d = State.Data
		if not d then
			return
		end
		Lib.Clear(grid)
		local order = 0
		for _, id in Config.ItemOrder do
			local n = Util.Count(d, id)
			local def = Config.Items[id]
			if n > 0 and def then
				order += 1
				local food = def.Kind == "Food"
				local card = Lib.Button({
					Text = "",
					Color = if food then Color3.fromRGB(150, 90, 60) else C.Card,
					Size = UDim2.fromOffset(84, 92),
					LayoutOrder = order,
					Parent = grid,
					OnClick = function()
						if food then
							if not Net.Invoke("Eat", id) then
								Lib.PlaySound("Error")
							end
						end
					end,
				})
				-- a little 3D model of the item (like an inventory slot)
				local icon = ItemIcon.New(id, UDim2.fromOffset(44, 44))
				icon.AnchorPoint = Vector2.new(0.5, 0)
				icon.Position = UDim2.new(0.5, 0, 0, 0)
				icon.ZIndex = 3
				icon.Parent = card
				Lib.Text({
					Text = Util.Format(n),
					Size = UDim2.new(1, -6, 0, 22),
					Position = UDim2.fromOffset(3, 42),
					MaxTextSize = 20,
					ZIndex = 3,
					Parent = card,
				})
				Lib.Text({
					Text = if food then T("🍽️ Eat") else T(def.Name),
					Font = Lib.BodyFont,
					TextColor3 = if food then Color3.fromRGB(255, 230, 180) else C.Sub,
					Size = UDim2.new(1, -6, 0, 18),
					Position = UDim2.fromOffset(3, 68),
					MaxTextSize = 13,
					ZIndex = 3,
					Parent = card,
				})
			end
		end
		if order == 0 then
			Lib.Text({ Text = "Empty! Chop trees and mine rocks.", Size = UDim2.new(1, 0, 0, 40), MaxTextSize = 18, Parent = grid })
		end

		Lib.Clear(gear)
		Lib.Text({
			Text = "⚔️ Gear (tap to switch)",
			Size = UDim2.new(1, -20, 0, 26),
			Position = UDim2.fromOffset(10, 6),
			MaxTextSize = 20,
			Parent = gear,
		})
		local melee = Util.Weapon(Config, d, "Melee")
		local ranged = Util.Weapon(Config, d, "Ranged")
		local armor = Util.Armor(Config, d)
		gearRow(gear, 36, T("👊 Melee"), melee, "Melee")
		gearRow(gear, 94, T("🏹 Ranged (shoots far targets)"), ranged, "Ranged")
		gearRow(gear, 152, T("🛡️ Armor"), armor, "Armor")
		Lib.Text({
			Text = "🧰 Tools (the best is used)",
			Size = UDim2.new(1, -20, 0, 24),
			Position = UDim2.fromOffset(10, 214),
			MaxTextSize = 18,
			Parent = gear,
		})
		local axe = Util.BestTool(Config, d, "Axe")
		local pick = Util.BestTool(Config, d, "Pickaxe")
		local bucket = Util.BestTool(Config, d, "Bucket")
		gearRow(gear, 242, T("🪓 Axe"), axe, nil)
		gearRow(gear, 300, T("⛏️ Pickaxe"), pick, nil)
		if bucket then
			Lib.Text({
				Text = T("🧺 Bucket ✔️ - tap 🧺 by a pond to fill water"),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -20, 0, 20),
				Position = UDim2.fromOffset(10, 360),
				MaxTextSize = 14,
				Parent = gear,
			})
		end
	end

	return { Refresh = refresh }
end

return Bag
