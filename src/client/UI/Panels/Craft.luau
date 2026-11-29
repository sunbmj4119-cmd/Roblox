--[[
	📖 Crafting book: every recipe, what it needs, and where to get it.

	  left:  the recipes of a tab (✅ can make / ❌ missing / 🔒 level)
	  right: the chosen one - stats, the station it needs, a chip per
	         ingredient (have / need). Tap a chip: how to get it, and
	         "📍 Show me" draws an arrow to the nearest one.
	  📦 Materials: the same "how to get" for every material.
	  🛒 Trader: swap surplus for rare stuff (at the village stall).
]]
local Craft = { Title = "📖 CRAFTING BOOK", Color = Color3.fromRGB(205, 140, 70) }

local TABS = {
	{ Id = "Ready", Label = "✅ Ready" },
	{ Id = "Tool", Label = "🪓 Tools" },
	{ Id = "Weapon", Label = "⚔️ Weapons" },
	{ Id = "Armor", Label = "🛡️ Armor" },
	{ Id = "Food", Label = "🍖 Food" },
	{ Id = "Material", Label = "📦 Materials" },
	{ Id = "Trader", Label = "🛒 Trader" },
}

function Craft.Build(content, ctx)
	local Lib, State, Net, Config, Util = ctx.Lib, ctx.State, ctx.Net, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T
	local Players = game:GetService("Players")
	local player = Players.LocalPlayer

	local tab = "Tool"
	local selected = nil -- item id or trade id
	local chosenIngredient = nil

	-- tabs
	local tabRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = content }, {
		Lib.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center),
	})
	local tabButtons = {}
	local refresh -- forward

	for order, def in TABS do
		tabButtons[def.Id] = Lib.Button({
			Text = def.Label,
			Color = C.Gray,
			Size = UDim2.fromOffset(90, 38),
			LayoutOrder = order,
			TextSize = 15,
			Parent = tabRow,
			OnClick = function()
				tab = def.Id
				selected = nil
				chosenIngredient = nil
				refresh()
			end,
		})
	end

	local list = Lib.Scroll({ Size = UDim2.new(0, 262, 1, -48), Position = UDim2.fromOffset(0, 48), Parent = content })
	Lib.List(Enum.FillDirection.Vertical, 6).Parent = list
	Lib.Padding(2).Parent = list

	local detail = New("Frame", {
		BackgroundColor3 = C.PanelLight,
		Size = UDim2.new(1, -274, 1, -48),
		Position = UDim2.new(0, 274, 0, 48),
		Parent = content,
	}, { Lib.Corner(14) })

	---------------------------------------------------------------------------
	-- helpers
	---------------------------------------------------------------------------
	local function data()
		return State.Data
	end

	local function hasStation(station: string?): boolean
		local d = data()
		if not station then
			return true
		end
		for _, entry in d and d.Base.Structures or {} do
			local def = Config.Structures[entry.Id]
			if def and def.Station == station and (entry.HP or 1) > 0 then
				return true
			end
		end
		return false
	end

	local function isGear(def): boolean
		return def.Kind == "Tool" or def.Kind == "Weapon" or def.Kind == "Armor"
	end

	-- "✅" can make now, "❌" missing something, "🔒" level, "✔️" owned
	local function recipeState(id: string): string
		local d = data()
		local def = Config.Items[id]
		local recipe = def and def.Craft
		if not d or not recipe then
			return "❌"
		end
		if isGear(def) and Util.Owns(d, id) then
			return "✔️"
		end
		if not Util.LevelOk(d, recipe.Level) then
			return "🔒"
		end
		if Util.CanPay(d, recipe.Cost) and hasStation(recipe.Station) then
			return "✅"
		end
		return "❌"
	end

	local function statsText(def): string
		if def.Kind == "Tool" then
			if def.ToolKind == "Bucket" then
				return T("💧 Carry water home from ponds")
			end
			return T("Tier %d %s • power %d", def.Tier or 1, if def.ToolKind == "Axe" then "🪓" else "⛏️", def.Power or 1)
		elseif def.Kind == "Weapon" then
			return T(
				"⚔️ damage %d • range %d • %s",
				def.Damage or 0,
				def.Range or 0,
				if def.Slot == "Ranged" then T("🏹 shoots far") else T("👊 melee")
			)
		elseif def.Kind == "Armor" then
			return T("❤️ +%d health • 🛡️ -%d%% damage", def.Health or 0, math.floor((def.Reduce or 0) * 100 + 0.5))
		elseif def.Kind == "Food" then
			local parts = {}
			if def.Hunger then
				table.insert(parts, T("🍖 +%d food", def.Hunger))
			end
			if def.Thirst then
				table.insert(parts, T("💧 +%d water", def.Thirst))
			end
			local buff = def.Buff and Config.Buffs[def.Buff]
			if buff then
				table.insert(parts, buff.Icon .. " " .. T(buff.Name))
			end
			return table.concat(parts, " • ")
		end
		return ""
	end

	local function traderPosition(): Vector3?
		local counter = workspace:FindFirstChild("TraderCounter", true)
		return if counter and counter:IsA("BasePart") then counter.Position else nil
	end

	local function showMe(id: string)
		local def = Config.Items[id]
		local position = Net.Invoke("FindSource", id)
		if typeof(position) == "Vector3" and ctx.Guide then
			ctx.Guide.ShowMe(position, "📍 " .. (def and def.Icon or "") .. " " .. (def and T(def.Name) or ""))
			ctx.Panels.Close()
			if ctx.HUD then
				ctx.HUD.Toast(T("📍 Follow the glowing line!"), C.Gold)
			end
		elseif ctx.HUD then
			ctx.HUD.Toast(T("None nearby right now - try farther from home."), C.Sub)
		end
	end

	---------------------------------------------------------------------------
	-- the right side
	---------------------------------------------------------------------------
	local function sourceBox(parent: Instance, id: string, y: number)
		local def = Config.Items[id]
		if not def then
			return
		end
		local box = New("Frame", {
			BackgroundColor3 = C.Card,
			Size = UDim2.new(1, -20, 0, 84),
			Position = UDim2.fromOffset(10, y),
			Parent = parent,
		}, { Lib.Corner(10) })
		local text = def.Source or ""
		if def.Craft then
			local station = def.Craft.Station and Config.Stations[def.Craft.Station]
			text = T("Craft it: %s", if station then station.Icon .. " " .. T(station.Name) else "")
		end
		Lib.Text({
			Text = T("%s %s - how to get:", def.Icon, T(def.Name)),
			Size = UDim2.new(1, -16, 0, 22),
			Position = UDim2.fromOffset(8, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 18,
			TextColor3 = C.Gold,
			Parent = box,
		})
		Lib.Text({
			Text = T(text),
			Font = Lib.BodyFont,
			Size = UDim2.new(1, -150, 0, 50),
			Position = UDim2.fromOffset(8, 28),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			MaxTextSize = 15,
			Parent = box,
		})
		if def.Craft then
			Lib.Button({
				Text = "📖 Recipe",
				Color = C.Blue,
				Size = UDim2.fromOffset(126, 44),
				Position = UDim2.new(1, -134, 0, 32),
				TextSize = 18,
				Parent = box,
				OnClick = function()
					tab = def.Kind
					selected = id
					chosenIngredient = nil
					refresh()
				end,
			})
		elseif def.Find then
			Lib.Button({
				Text = "📍 Show me",
				Color = C.Gold,
				Size = UDim2.fromOffset(126, 44),
				Position = UDim2.new(1, -134, 0, 32),
				TextSize = 18,
				Parent = box,
				OnClick = function()
					showMe(id)
				end,
			})
		end
	end

	local function costChips(parent: Instance, cost, y: number)
		local d = data()
		local row = New("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -20, 0, 52),
			Position = UDim2.fromOffset(10, y),
			Parent = parent,
		}, { Lib.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })
		for order, entry in Util.CostList(Config, d, cost) do
			local def = Config.Items[entry.Id]
			local enough = entry.Have >= entry.Need
			local chip = Lib.Button({
				Text = string.format("%s %s/%s", def and def.Icon or "?", Util.Format(entry.Have), Util.Format(entry.Need)),
				Color = if chosenIngredient == entry.Id then C.Gold elseif enough then C.Green else C.Red,
				Size = UDim2.fromOffset(96, 46),
				LayoutOrder = order,
				TextSize = 18,
				Parent = row,
				OnClick = function()
					chosenIngredient = entry.Id
					refresh()
				end,
			})
			local _ = chip
		end
	end

	local function showItem(id: string)
		Lib.Clear(detail)
		local d = data()
		local def = Config.Items[id]
		if not def or not d then
			return
		end
		local recipe = def.Craft
		if recipe then
			-- 📌 pin it: its materials stay on screen while you gather
			local pinned = d.Settings and d.Settings.Pin == id
			Lib.Button({
				Text = if pinned then "📌 ✓" else "📌",
				Color = if pinned then C.Gold else C.Gray,
				Size = UDim2.fromOffset(64, 34),
				Position = UDim2.new(1, -72, 0, 8),
				TextSize = 18,
				Parent = detail,
				OnClick = function()
					local live = State.Data
					local isPinned = live ~= nil and live.Settings.Pin == id
					local now = if isPinned then "" else id
					Net.Fire("SetPin", now)
					if live then
						live.Settings.Pin = now
					end
					pinned = isPinned
					if ctx.HUD and ctx.HUD.RefreshPin then
						ctx.HUD.RefreshPin()
					end
					if not pinned and ctx.HUD then
						ctx.HUD.Toast(T("📌 Pinned: its materials stay on screen."), C.Gold)
					end
					refresh()
				end,
			})
		end
		Lib.Text({
			Text = def.Icon .. " " .. T(def.Name),
			Size = UDim2.new(1, -90, 0, 34),
			Position = UDim2.fromOffset(10, 8),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 28,
			Parent = detail,
		})
		Lib.Text({
			Text = statsText(def),
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			Size = UDim2.new(1, -20, 0, 22),
			Position = UDim2.fromOffset(10, 44),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 16,
			Parent = detail,
		})
		if not recipe then
			-- a material: just where to get it
			Lib.Text({
				Text = T("You have: %s", Util.Format(Util.Count(d, id))),
				Size = UDim2.new(1, -20, 0, 26),
				Position = UDim2.fromOffset(10, 72),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 20,
				Parent = detail,
			})
			sourceBox(detail, id, 108)
			return
		end
		-- station
		local station = recipe.Station and Config.Stations[recipe.Station]
		local stationOk = hasStation(recipe.Station)
		local stationText
		if not station then
			stationText = T("🙌 No station needed")
		elseif stationOk then
			stationText = T("%s %s ✅ (craft at home)", station.Icon, T(station.Name))
		else
			stationText = T("%s %s ❌ build one at home (🏠 Build)", station.Icon, T(station.Name))
		end
		Lib.Text({
			Text = stationText,
			Font = Lib.BodyFont,
			TextColor3 = if stationOk then Color3.fromRGB(170, 255, 190) else Color3.fromRGB(255, 160, 160),
			Size = UDim2.new(1, -20, 0, 22),
			Position = UDim2.fromOffset(10, 68),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 16,
			Parent = detail,
		})
		Lib.Text({
			Text = T("Needs (tap one to see how to get it):"),
			Size = UDim2.new(1, -20, 0, 20),
			Position = UDim2.fromOffset(10, 94),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 16,
			Parent = detail,
		})
		costChips(detail, recipe.Cost, 116)
		if chosenIngredient and recipe.Cost[chosenIngredient] then
			sourceBox(detail, chosenIngredient, 172)
		else
			-- first missing ingredient: show where to get it right away
			for _, entry in Util.CostList(Config, d, recipe.Cost) do
				if entry.Have < entry.Need then
					sourceBox(detail, entry.Id, 172)
					break
				end
			end
		end
		-- the craft buttons
		local state = recipeState(id)
		local buttonRow = New("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -20, 0, 56),
			Position = UDim2.new(0, 10, 1, -64),
			Parent = detail,
		}, { Lib.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
		local function craft(times: number)
			-- (success sounds come with the server's "Crafted" message)
			if not Net.Invoke("Craft", id, times) then
				Lib.PlaySound("Error")
			end
		end
		if state == "✔️" then
			Lib.Text({
				Text = T("✔️ You have it (best gear is used automatically)"),
				Size = UDim2.new(1, 0, 0, 40),
				MaxTextSize = 18,
				Parent = buttonRow,
			})
		elseif state == "🔒" then
			Lib.Text({
				Text = T("🔒 Reach level %d to make this", recipe.Level or 1),
				Size = UDim2.new(1, 0, 0, 40),
				MaxTextSize = 20,
				Parent = buttonRow,
			})
		else
			Lib.Button({
				Text = T("🔨 Craft"),
				Color = if state == "✅" then C.Green else C.Gray,
				Size = UDim2.fromOffset(170, 52),
				LayoutOrder = 1,
				TextSize = 24,
				Parent = buttonRow,
				OnClick = function()
					craft(1)
				end,
			})
			if not isGear(def) then
				-- as many as you can afford right now (the server allows 20 at once)
				local most = 20
				for item, n in recipe.Cost do
					most = math.min(most, math.floor(Util.Count(d, item) / n))
				end
				Lib.Button({
					Text = if most > 1 then T("Max x%d", most) else T("Max"),
					Color = if most > 1 then C.Blue else C.Gray,
					Size = UDim2.fromOffset(110, 52),
					LayoutOrder = 2,
					TextSize = 20,
					Parent = buttonRow,
					OnClick = function()
						craft(math.max(1, most))
					end,
				})
			end
		end
	end

	local function showTrade(trade)
		Lib.Clear(detail)
		local d = data()
		local get = Config.Items[trade.Get]
		if not d or not get then
			return
		end
		Lib.Text({
			Text = T("🛒 %d x %s %s", trade.Count, get.Icon, T(get.Name)),
			Size = UDim2.new(1, -20, 0, 34),
			Position = UDim2.fromOffset(10, 8),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 28,
			Parent = detail,
		})
		local position = traderPosition()
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		local near = position ~= nil and rootPart ~= nil and Util.FlatDistance(position, rootPart.Position) <= 22
		Lib.Text({
			Text = if near then T("✅ You're at the trader") else T("❌ Go to the 🛒 trader in the village square"),
			Font = Lib.BodyFont,
			TextColor3 = if near then Color3.fromRGB(170, 255, 190) else Color3.fromRGB(255, 160, 160),
			Size = UDim2.new(1, -20, 0, 22),
			Position = UDim2.fromOffset(10, 48),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 16,
			Parent = detail,
		})
		Lib.Text({
			Text = T("You give:"),
			Size = UDim2.new(1, -20, 0, 20),
			Position = UDim2.fromOffset(10, 80),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 16,
			Parent = detail,
		})
		costChips(detail, trade.Give, 102)
		if chosenIngredient and trade.Give[chosenIngredient] then
			sourceBox(detail, chosenIngredient, 160)
		end
		local buttonRow = New("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -20, 0, 56),
			Position = UDim2.new(0, 10, 1, -64),
			Parent = detail,
		}, { Lib.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
		if not Util.LevelOk(d, trade.Level) then
			Lib.Text({
				Text = T("🔒 Reach level %d to trade this", trade.Level or 1),
				Size = UDim2.new(1, 0, 0, 40),
				MaxTextSize = 20,
				Parent = buttonRow,
			})
		elseif near then
			Lib.Button({
				Text = T("🤝 Trade"),
				Color = if Util.CanPay(d, trade.Give) then C.Green else C.Gray,
				Size = UDim2.fromOffset(170, 52),
				TextSize = 24,
				Parent = buttonRow,
				OnClick = function()
					local ok = Net.Invoke("Trade", trade.Id)
					Lib.PlaySound(if ok then "Coin" else "Error")
				end,
			})
		elseif position then
			Lib.Button({
				Text = "📍 Show me",
				Color = C.Gold,
				Size = UDim2.fromOffset(170, 52),
				TextSize = 22,
				Parent = buttonRow,
				OnClick = function()
					if ctx.Guide then
						ctx.Guide.ShowMe(position, T("🛒 Trader"))
					end
					ctx.Panels.Close()
				end,
			})
		end
	end

	---------------------------------------------------------------------------
	-- the list
	---------------------------------------------------------------------------
	local function entries()
		local out = {}
		if tab == "Trader" then
			for _, trade in Config.Trades do
				table.insert(out, { Id = trade.Id, Trade = trade, Level = trade.Level or 1 })
			end
			return out
		end
		for id, def in Config.Items do
			if tab == "Ready" then
				-- ✅ everything you could make right now, all in one place
				if def.Craft and recipeState(id) == "✅" then
					table.insert(out, { Id = id, Level = def.Craft.Level or 1 })
				end
			elseif tab == "Material" then
				if def.Kind == "Material" or (def.Kind == "Food" and not def.Craft) then
					table.insert(out, { Id = id, Level = 0 })
				end
			elseif def.Kind == tab and def.Craft then
				table.insert(out, { Id = id, Level = def.Craft.Level or 1 })
			end
		end
		local order = {}
		for i, id in Config.ItemOrder do
			order[id] = i
		end
		table.sort(out, function(a, b)
			if a.Level ~= b.Level then
				return a.Level < b.Level
			end
			local oa, ob = order[a.Id] or 999, order[b.Id] or 999
			if oa ~= ob then
				return oa < ob
			end
			return a.Id < b.Id
		end)
		return out
	end

	local function row(entry, order: number)
		local d = data()
		local icon, name, mark
		if entry.Trade then
			local get = Config.Items[entry.Trade.Get]
			icon, name = get.Icon, T("%d x %s", entry.Trade.Count, T(get.Name))
			mark = if not Util.LevelOk(d, entry.Trade.Level) then "🔒" elseif Util.CanPay(d, entry.Trade.Give) then "✅" else "❌"
		else
			local def = Config.Items[entry.Id]
			icon, name = def.Icon, T(def.Name)
			if def.Craft then
				mark = recipeState(entry.Id)
			else
				mark = Util.Format(Util.Count(d, entry.Id))
			end
		end
		local level = if entry.Trade then entry.Trade.Level else (Config.Items[entry.Id].Craft and Config.Items[entry.Id].Craft.Level)
		local isSelected = selected == entry.Id
		local button = Lib.Button({
			Text = "",
			Color = if isSelected then C.Gold elseif mark == "✅" then Color3.fromRGB(70, 140, 90) else C.Card,
			Size = UDim2.new(1, -10, 0, 48),
			LayoutOrder = order,
			Parent = list,
			OnClick = function()
				selected = entry.Id
				chosenIngredient = nil
				refresh()
			end,
		})
		Lib.Text({
			Text = icon .. " " .. name,
			Size = UDim2.new(1, -86, 1, -10),
			Position = UDim2.fromOffset(10, 5),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 19,
			ZIndex = 3,
			Parent = button,
		})
		Lib.Text({
			Text = (if level and level > 1 then T("Lv%d ", level) else "") .. mark,
			Size = UDim2.new(0, 74, 1, -10),
			Position = UDim2.new(1, -80, 0, 5),
			TextXAlignment = Enum.TextXAlignment.Right,
			MaxTextSize = 17,
			ZIndex = 3,
			Parent = button,
		})
	end

	refresh = function()
		for id, button in tabButtons do
			Lib.SetButton(button, nil, if id == tab then C.Gold else C.Gray)
		end
		Lib.Clear(list)
		local all = entries()
		if not selected and all[1] then
			-- first thing you can make, else the first one
			selected = all[1].Id
			for _, entry in all do
				if not entry.Trade and Config.Items[entry.Id].Craft and recipeState(entry.Id) == "✅" then
					selected = entry.Id
					break
				end
			end
		end
		for order, entry in all do
			row(entry, order)
		end
		if #all == 0 then
			Lib.Clear(detail)
			Lib.Text({
				Text = if tab == "Ready" then T("Nothing ready yet - gather more!") else T("Nothing here yet."),
				Size = UDim2.new(1, -10, 0, 40),
				MaxTextSize = 18,
				Parent = list,
			})
		end
		local shown = false
		for _, entry in all do
			if entry.Id == selected then
				shown = true
			end
		end
		if not shown and all[1] then
			selected = all[1].Id
		end
		for _, entry in all do
			if entry.Id == selected then
				if entry.Trade then
					showTrade(entry.Trade)
				else
					showItem(entry.Id)
				end
			end
		end
	end

	return {
		OnOpen = function(arg)
			if arg == "Trader" then
				tab = "Trader"
				selected = nil
			elseif type(arg) == "string" and Config.Items[arg] then
				local def = Config.Items[arg]
				tab = if def.Craft then def.Kind else "Material"
				selected = arg
			end
			chosenIngredient = nil
		end,
		Refresh = function()
			refresh()
		end,
	}
end

return Craft
