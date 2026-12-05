--[[
	🏠 Build: everything you can put on your land, by group.
	  🏠 Home (stations, bed, water, garden)  🛡️ Defense (walls, traps,
	  towers)  🤖 Machines (work for you)  🌸 Decor
	Tap one to see what it does and costs, then 🔨 Place -> build mode.
]]
local BuildPanel = { Name = "Build", Title = "🏠 BUILD", Color = Color3.fromRGB(90, 160, 110) }

local CATEGORIES = {
	{ Id = "Home", Label = "🏠 Home" },
	{ Id = "Defense", Label = "🛡️ Defense" },
	{ Id = "Machine", Label = "🤖 Machines" },
	{ Id = "Factory", Label = "🏭 Factory" },
	{ Id = "Decor", Label = "🌸 Decor" },
}

function BuildPanel.Build(content, ctx)
	local Lib, State, Config, Util = ctx.Lib, ctx.State, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	local category = "Home"
	local selected = nil

	local tabRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = content }, {
		Lib.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center),
	})
	local tabButtons = {}
	local refresh -- forward
	for order, def in CATEGORIES do
		tabButtons[def.Id] = Lib.Button({
			Text = def.Label,
			Color = C.Gray,
			Size = UDim2.fromOffset(104, 38),
			LayoutOrder = order,
			TextSize = 16,
			Parent = tabRow,
			OnClick = function()
				category = def.Id
				selected = nil
				refresh()
			end,
		})
	end
	Lib.Button({
		Text = "🛠️ Edit",
		Color = C.Blue,
		Size = UDim2.fromOffset(110, 38),
		LayoutOrder = 9,
		TextSize = 16,
		Parent = tabRow,
		OnClick = function()
			ctx.Panels.Close()
			if ctx.Build then
				ctx.Build.StartRemove()
			end
		end,
	})

	local grid = Lib.Scroll({ Size = UDim2.new(0, 372, 1, -48), Position = UDim2.fromOffset(0, 48), Parent = content })
	Lib.Grid(UDim2.fromOffset(116, 104), 6).Parent = grid
	Lib.Padding(2).Parent = grid

	local detail = New("Frame", {
		BackgroundColor3 = C.PanelLight,
		Size = UDim2.new(1, -384, 1, -48),
		Position = UDim2.new(0, 384, 0, 48),
		Parent = content,
	}, { Lib.Corner(14) })

	local function hasStation(station: string): boolean
		for _, entry in State.Data and State.Data.Base.Structures or {} do
			local def = Config.Structures[entry.Id]
			if def and def.Station == station then
				return true
			end
		end
		return false
	end

	local function count(id: string): number
		local n = 0
		for _, entry in State.Data and State.Data.Base.Structures or {} do
			if entry.Id == id then
				n += 1
			end
		end
		return n
	end

	local function statLines(def): { string }
		local lines = { T("❤️ %s health", Util.Format(def.HP or 0)) .. (if def.Block then T(" • blocks raiders") else "") }
		if def.Tower then
			local tower = def.Tower
			local line = T("🎯 %d damage every %ss • range %d", tower.Damage, tostring(tower.Every), tower.Range)
			if tower.Splash then
				line ..= T(" • 💥 splash")
			end
			if tower.Chain then
				line ..= T(" • ⚡ hits %d", tower.Chain)
			end
			table.insert(lines, line)
		end
		if def.Trap then
			table.insert(lines, T("📌 %d damage to raiders on it", def.Trap.Damage))
		end
		if def.Produce and def.Every then
			local parts = {}
			for id, n in def.Produce do
				local item = Config.Items[id]
				table.insert(parts, "+" .. n .. " " .. (if item then item.Icon else id))
			end
			table.insert(lines, T("⏱️ %s every %ds (even offline)", table.concat(parts, " "), def.Every))
		end
		if def.Convert and def.Every then
			local function list(items)
				local parts = {}
				for id, n in items do
					local item = Config.Items[id]
					table.insert(parts, n .. (if item then item.Icon else id))
				end
				return table.concat(parts, " ")
			end
			table.insert(lines, T("⏱️ %s → %s every %ds", list(def.Convert.From), list(def.Convert.To), def.Every))
		end
		if Util.IsMachine(def) then
			table.insert(lines, T("🏭 Upgrade it again and again in the Factory"))
		end
		if def.Station then
			table.insert(lines, T("📖 Unlocks recipes in the crafting book"))
		end
		if def.Comfort then
			local comfort = Util.Comfort(Config, State.Data)
			table.insert(lines, T("✨ +%d comfort: more XP and healing at home", def.Comfort))
			table.insert(
				lines,
				T(
					"Your home: %d/%d comfort = +%d%% XP, +%s ❤️/s",
					comfort,
					Config.Comfort.Max,
					math.floor(comfort * Config.Comfort.XPPer * 100 + 0.5),
					tostring(math.floor(comfort * Config.Comfort.RegenPer * 10 + 0.5) / 10)
				)
			)
		end
		return lines
	end

	local showDetail
	function showDetail(id: string)
		Lib.Clear(detail)
		local d = State.Data
		local def = Config.Structures[id]
		if not d or not def then
			return
		end
		Lib.Text({
			Text = def.Icon .. " " .. T(def.Name),
			Size = UDim2.new(1, -86, 0, 32),
			Position = UDim2.fromOffset(10, 8),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 26,
			Parent = detail,
		})
		-- 📌 pin it: its cost stays on screen while you gather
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
				local now = if live and live.Settings.Pin == id then "" else id
				ctx.Net.Fire("SetPin", now)
				if live then
					live.Settings.Pin = now
				end
				if ctx.HUD and ctx.HUD.RefreshPin then
					ctx.HUD.RefreshPin()
				end
				showDetail(id)
			end,
		})
		Lib.Text({
			Text = T(def.Desc or ""),
			Font = Lib.BodyFont,
			Size = UDim2.new(1, -20, 0, 40),
			Position = UDim2.fromOffset(10, 42),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			MaxTextSize = 16,
			Parent = detail,
		})
		local y = 86
		for _, line in statLines(def) do
			Lib.Text({
				Text = line,
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -20, 0, 20),
				Position = UDim2.fromOffset(10, y),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 14,
				Parent = detail,
			})
			y += 22
		end
		y += 4
		Lib.Text({
			Text = "Cost (tap to see how to get it):",
			Size = UDim2.new(1, -20, 0, 18),
			Position = UDim2.fromOffset(10, y),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 15,
			Parent = detail,
		})
		y += 20
		local chips = New("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -20, 0, 92),
			Position = UDim2.fromOffset(10, y),
			Parent = detail,
		}, { Lib.Grid(UDim2.fromOffset(84, 42), 6) })
		for order, entry in Util.CostList(Config, d, def.Cost) do
			local item = Config.Items[entry.Id]
			Lib.Button({
				Text = string.format("%s %s/%s", item and item.Icon or "?", Util.Format(entry.Have), Util.Format(entry.Need)),
				Color = if entry.Have >= entry.Need then C.Green else C.Red,
				Size = UDim2.fromOffset(84, 42),
				LayoutOrder = order,
				TextSize = 16,
				Parent = chips,
				OnClick = function()
					-- the crafting book knows how to get everything
					ctx.Panels.Open("Craft", entry.Id)
				end,
			})
		end
		-- the place button (or why not)
		local why = nil
		if not Util.LevelOk(d, def.Level) then
			why = T("🔒 Reach level %d", def.Level or 1)
		elseif def.NeedStation and not hasStation(def.NeedStation) then
			local station = Config.Stations[def.NeedStation]
			why = T("Build a %s %s first", station.Icon, T(station.Name))
		end
		if why then
			Lib.Text({
				Text = why,
				TextColor3 = Color3.fromRGB(255, 170, 170),
				Size = UDim2.new(1, -20, 0, 40),
				Position = UDim2.new(0, 10, 1, -52),
				MaxTextSize = 20,
				Parent = detail,
			})
		else
			Lib.Button({
				Text = T("🔨 Place"),
				Color = if Util.CanPay(d, def.Cost) then C.Green else C.Gray,
				Size = UDim2.new(1, -20, 0, 54),
				Position = UDim2.new(0, 10, 1, -62),
				TextSize = 26,
				Parent = detail,
				OnClick = function()
					if not Util.CanPay(d, def.Cost) then
						Lib.PlaySound("Error")
						if ctx.HUD then
							ctx.HUD.Toast(T("Not enough materials! Tap a red cost to see how to get it."), C.Red)
						end
						return
					end
					ctx.Panels.Close()
					if ctx.Build then
						ctx.Build.Start(id)
					end
				end,
			})
		end
	end

	refresh = function()
		local d = State.Data
		if not d then
			return
		end
		for id, button in tabButtons do
			Lib.SetButton(button, nil, if id == category then C.Gold else C.Gray)
		end
		Lib.Clear(grid)
		local first = nil
		for order, id in Config.StructureOrder do
			local def = Config.Structures[id]
			if def and def.Category == category then
				first = first or id
				local locked = not Util.LevelOk(d, def.Level)
				local affordable = Util.CanPay(d, def.Cost)
				local card = Lib.Button({
					Text = "",
					Color = if selected == id
						then C.Gold
						elseif locked then C.Gray
						elseif affordable then Color3.fromRGB(70, 140, 90)
						else C.Card,
					Size = UDim2.fromOffset(116, 104),
					LayoutOrder = order,
					Parent = grid,
					OnClick = function()
						selected = id
						refresh()
					end,
				})
				Lib.Text({
					Text = def.Icon,
					Size = UDim2.new(1, 0, 0, 40),
					Position = UDim2.fromOffset(0, 4),
					MaxTextSize = 36,
					ZIndex = 3,
					Parent = card,
				})
				Lib.Text({
					Text = T(def.Name),
					Size = UDim2.new(1, -8, 0, 22),
					Position = UDim2.fromOffset(4, 46),
					MaxTextSize = 16,
					ZIndex = 3,
					Parent = card,
				})
				local built = count(id)
				Lib.Text({
					Text = if locked
						then T("🔒 Lv%d", def.Level or 1)
						else Util.CostText(Config, def.Cost) .. (if built > 0 then "  ×" .. built else ""),
					Font = Lib.BodyFont,
					TextColor3 = if locked then C.Sub else Color3.fromRGB(255, 240, 200),
					Size = UDim2.new(1, -8, 0, 26),
					Position = UDim2.fromOffset(4, 72),
					MaxTextSize = 13,
					ZIndex = 3,
					Parent = card,
				})
			end
		end
		selected = selected or first
		if selected then
			showDetail(selected)
		end
	end

	return {
		OnOpen = function(arg)
			if type(arg) == "string" and Config.Structures[arg] then
				category = Config.Structures[arg].Category
				selected = arg
			end
		end,
		Refresh = function()
			refresh()
		end,
	}
end

return BuildPanel
