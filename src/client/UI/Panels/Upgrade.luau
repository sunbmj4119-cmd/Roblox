--[[
	⬆️ Upgrades - everything that makes you stronger, in three tabs:
	  ❤️ Me & home   health, speed, a bigger house, repair everything
	  ⚒️ Gear        +1 .. +10 on your weapons, armor and tools
	  🛡️ Defense     level up a wall / trap / tower TYPE: every one gets
	                 +15% health and damage
	Your level opens higher steps (shown on the button when it's locked).
]]
local Upgrade = { Title = "⬆️ UPGRADES", Color = Color3.fromRGB(150, 90, 255) }

function Upgrade.Build(content, ctx)
	local Lib, State, Net, Config, Util = ctx.Lib, ctx.State, ctx.Net, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	local function card(y: number, height: number)
		return New("Frame", {
			BackgroundColor3 = C.PanelLight,
			Size = UDim2.new(1, 0, 0, height),
			Position = UDim2.fromOffset(0, y),
			Parent = content,
		}, { Lib.Corner(14) })
	end

	local function costRow(parent: Instance, cost, y: number)
		-- (forward use from the Me tab)
		local d = State.Data
		local row = New("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -230, 0, 30),
			Position = UDim2.fromOffset(14, y),
			Parent = parent,
		}, { Lib.List(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })
		for order, entry in Util.CostList(Config, d, cost) do
			local def = Config.Items[entry.Id]
			local enough = entry.Have >= entry.Need
			Lib.Text({
				Text = string.format("%s %s/%s", def and def.Icon or "?", Util.Format(entry.Have), Util.Format(entry.Need)),
				TextColor3 = if enough then Color3.fromRGB(150, 255, 170) else Color3.fromRGB(255, 140, 140),
				Size = UDim2.fromOffset(100, 28),
				LayoutOrder = order,
				MaxTextSize = 20,
				Parent = row,
			})
		end
	end

	local cards = {}
	local repairQuote = nil -- { Cost, Damaged, At }
	local tab = "Me"
	local refresh -- forward

	-- the tabs
	local TABS = {
		{ Id = "Me", Label = "❤️ Me & home" },
		{ Id = "Gear", Label = "⚒️ Gear" },
		{ Id = "Defense", Label = "🛡️ Defense" },
	}
	local tabRow = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = content }, {
		Lib.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center),
	})
	local tabButtons = {}
	for order, def in TABS do
		tabButtons[def.Id] = Lib.Button({
			Text = T(def.Label),
			Color = C.Gray,
			Size = UDim2.fromOffset(170, 38),
			LayoutOrder = order,
			TextSize = 17,
			Parent = tabRow,
			OnClick = function()
				tab = def.Id
				refresh()
			end,
		})
	end
	local list = Lib.Scroll({ Size = UDim2.new(1, 0, 1, -48), Position = UDim2.fromOffset(0, 48), Parent = content })
	Lib.List(Enum.FillDirection.Vertical, 6).Parent = list
	Lib.Padding(2).Parent = list

	-- one row in the Gear / Defense lists
	local function row(order: number, title: string, line: string, cost, button)
		local frame = New("Frame", {
			BackgroundColor3 = C.PanelLight,
			Size = UDim2.new(1, -10, 0, 84),
			LayoutOrder = order,
			Parent = list,
		}, { Lib.Corner(12) })
		Lib.Text({
			Text = title,
			Size = UDim2.new(1, -230, 0, 28),
			Position = UDim2.fromOffset(12, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 21,
			Parent = frame,
		})
		Lib.Text({
			Text = line,
			Font = Lib.BodyFont,
			TextColor3 = Color3.fromRGB(255, 225, 170),
			Size = UDim2.new(1, -230, 0, 20),
			Position = UDim2.fromOffset(12, 32),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 15,
			Parent = frame,
		})
		if cost then
			Lib.Text({
				Text = Util.CostText(Config, cost),
				Font = Lib.BodyFont,
				TextColor3 = if Util.CanPay(State.Data, cost) then Color3.fromRGB(170, 255, 190) else Color3.fromRGB(255, 160, 160),
				Size = UDim2.new(1, -230, 0, 20),
				Position = UDim2.fromOffset(12, 56),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 14,
				Parent = frame,
			})
		end
		if button.Text then
			Lib.Button({
				Text = button.Text,
				Color = button.Color,
				Size = UDim2.fromOffset(200, 60),
				Position = UDim2.new(1, -210, 0.5, -30),
				TextSize = 22,
				Parent = frame,
				OnClick = button.OnClick,
			})
		end
		return frame
	end

	-- what's missing for a cost: open the crafting book on it
	local function showMissing(cost)
		for _, entry in Util.CostList(Config, State.Data, cost) do
			if entry.Have < entry.Need then
				ctx.Panels.Open("Craft", entry.Id)
				return
			end
		end
	end

	local GEAR_SLOTS = {
		{
			Label = "⚔️",
			Get = function(d)
				return Util.Weapon(Config, d, "Melee")
			end,
		},
		{
			Label = "🏹",
			Get = function(d)
				return Util.Weapon(Config, d, "Ranged")
			end,
		},
		{
			Label = "🛡️",
			Get = function(d)
				return Util.Armor(Config, d)
			end,
		},
		{
			Label = "🪓",
			Get = function(d)
				return Util.BestTool(Config, d, "Axe")
			end,
		},
		{
			Label = "⛏️",
			Get = function(d)
				return Util.BestTool(Config, d, "Pickaxe")
			end,
		},
	}

	local function gearTab(d)
		local cap = Util.EnhanceCap(Config, d)
		local order = 0
		for _, slot in GEAR_SLOTS do
			local id = slot.Get(d)
			local def = id and Config.Items[id]
			if def then
				order += 1
				local level = Util.EnhanceLevel(d, id)
				local line
				if def.Kind == "Weapon" then
					line = T(
						"⚔️ damage %s → %s",
						Util.Format(math.floor(Util.WeaponDamage(Config, d, id, def))),
						Util.Format(math.floor(def.Damage * (1 + Config.Enhance.Weapon * (level + 1)) * Util.LevelDamageMult(Config, d)))
					)
				elseif def.Kind == "Armor" then
					line = T(
						"❤️ +%d health, %d%% less damage",
						math.floor(def.Health * (1 + Config.Enhance.ArmorHealth * level)),
						math.floor(Util.ArmorReduce(Config, d) * 100 + 0.5)
					)
				else
					line = T(
						"⛏️ power %s → %s",
						tostring(math.floor(Util.ToolPower(Config, d, id, def) * 10) / 10),
						tostring(math.floor(def.Power * (1 + Config.Enhance.Tool * (level + 1)) * 10) / 10)
					)
				end
				local cost = Util.EnhanceCost(Config, id, level)
				local button
				if not cost then
					button = { Text = "✨ MAX", Color = C.Gold }
					line = T("✨ fully enhanced")
				elseif level + 1 > cap then
					local need = d.Level
					while need < Config.Levels.Max and level + 1 > Util.EnhanceCap(Config, { Level = need }) do
						need += 1
					end
					button = { Text = T("🔒 Lv %d", need), Color = C.Gray }
				else
					button = {
						Text = T("⚒️ +%d", level + 1),
						Color = if Util.CanPay(d, cost) then C.Purple else C.Gray,
						OnClick = function()
							if not Net.Invoke("Enhance", id) then -- (success: the "Enhanced" message brings the sparks)
								Lib.PlaySound("Error")
								showMissing(cost)
							end
						end,
					}
				end
				row(order, slot.Label .. " " .. T(def.Name) .. (if level > 0 then "  +" .. level else ""), line, cost, button)
			end
		end
		Lib.Text({
			Text = T("No luck involved: every step always works. Your level opens up to +%d.", cap),
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			Size = UDim2.new(1, -10, 0, 22),
			LayoutOrder = 99,
			MaxTextSize = 14,
			Parent = list,
		})
	end

	local function defenseTab(d)
		local cap = Util.UpgradeCap(Config, d)
		local counts = {}
		for _, entry in d.Base.Structures do
			if (entry.HP or 1) > 0 then -- (broken ones don't count: the server agrees)
				counts[entry.Id] = (counts[entry.Id] or 0) + 1
			end
		end
		local order = 0
		for _, id in Config.StructureOrder do
			local def = Config.Structures[id]
			if Util.IsDefense(def) and counts[id] then
				order += 1
				local level = Util.MachineLevel(d, id)
				local now = Util.DefenseMult(Config, level)
				local nextMult = Util.DefenseMult(Config, level + 1)
				local line = T("❤️ %s health", Util.Format(math.floor(def.HP * now)))
				if def.Tower then
					line ..= "  •  " .. T("🎯 %s damage", Util.Format(math.floor(def.Tower.Damage * now)))
				elseif def.Trap then
					line ..= "  •  " .. T("📌 %s damage", Util.Format(math.floor(def.Trap.Damage * now)))
				end
				local cost = Util.MachineUpgradeCost(Config, id, level)
				local button
				if not cost then
					button = { Text = "✨ MAX", Color = C.Gold }
				elseif level + 1 > cap then
					local need = d.Level
					while need < Config.Levels.Max and level + 1 > Util.UpgradeCap(Config, { Level = need }) do
						need += 1
					end
					button = { Text = T("🔒 Lv %d", need), Color = C.Gray }
				else
					line ..= "  →  ×" .. string.format("%.2f", nextMult)
					button = {
						Text = T("⬆️ Lv %d", level + 1),
						Color = if Util.CanPay(d, cost) then C.Gold else C.Gray,
						OnClick = function()
							if Net.Invoke("UpgradeMachine", id) then
								Lib.PlaySound("Fanfare", 0.5)
							else
								Lib.PlaySound("Error")
								showMissing(cost)
							end
						end,
					}
				end
				row(order, T("%s %s  Lv %d", def.Icon, T(def.Name), level) .. "  ×" .. counts[id], line, cost, button)
			end
		end
		if order == 0 then
			Lib.Text({
				Text = T("Build walls, traps or towers first - then level them up here."),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -10, 0, 40),
				LayoutOrder = 1,
				MaxTextSize = 16,
				Parent = list,
			})
		end
		Lib.Text({
			Text = T("Each level: +15%% health and damage for every one of that type. Your level opens up to Lv %d.", cap),
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			Size = UDim2.new(1, -10, 0, 22),
			LayoutOrder = 99,
			MaxTextSize = 14,
			Parent = list,
		})
	end

	refresh = function()
		local d = State.Data
		if not d then
			return
		end
		for id, button in tabButtons do
			Lib.SetButton(button, nil, if id == tab then C.Gold else C.Gray)
		end
		for _, frame in cards do
			frame:Destroy()
		end
		cards = {}
		Lib.Clear(list)
		list.Visible = tab ~= "Me"
		if tab == "Gear" then
			gearTab(d)
			return
		elseif tab == "Defense" then
			defenseTab(d)
			return
		end
		local y = 48
		-- ❤️ / 👟
		for _, key in { "Health", "Speed" } do
			local def = Config.Upgrades[key]
			local step, current = Util.NextUpgrade(Config, d, key)
			local frame = card(y, 84)
			table.insert(cards, frame)
			local now = if key == "Health" then Util.MaxHealth(Config, d) else Util.WalkSpeed(Config, d)
			Lib.Text({
				Text = T("%s %s  Lv %d", def.Icon, T(def.Name), current),
				Size = UDim2.new(1, -230, 0, 32),
				Position = UDim2.fromOffset(14, 4),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 26,
				Parent = frame,
			})
			Lib.Text({
				Text = T("now %s  →  +%s per level", Util.Format(math.floor(now)), tostring(def.PerLevel)),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -230, 0, 20),
				Position = UDim2.fromOffset(14, 32),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 15,
				Parent = frame,
			})
			if step then
				costRow(frame, step.Cost, 54)
				local levelOk = Util.LevelOk(d, step.Level)
				Lib.Button({
					Text = if levelOk then T("⬆️ Upgrade") else T("🔒 Lv %d", step.Level),
					Color = if levelOk and Util.CanPay(d, step.Cost) then C.Purple else C.Gray,
					Size = UDim2.fromOffset(200, 60),
					Position = UDim2.new(1, -214, 0.5, -32),
					TextSize = 24,
					Parent = frame,
					OnClick = function()
						local ok = Net.Invoke("Upgrade", key)
						if not ok then
							Lib.PlaySound("Error")
						end
					end,
				})
			else
				Lib.Text({
					Text = "✨ MAX",
					Size = UDim2.fromOffset(200, 40),
					Position = UDim2.new(1, -214, 0.5, -20),
					MaxTextSize = 28,
					TextColor3 = C.Gold,
					Parent = frame,
				})
			end
			y += 90
		end

		-- 🏗️ the house
		local level = Util.BaseLevel(Config, d)
		local here = Util.BaseDef(Config, level)
		local nextDef = Config.Base.Levels[level + 1]
		local house = card(y, 94)
		table.insert(cards, house)
		Lib.Text({
			Text = T("🏠 %s", T(here.Name)) .. (if nextDef then "  →  " .. T(nextDef.Name) else ""),
			Size = UDim2.new(1, -230, 0, 32),
			Position = UDim2.fromOffset(14, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 24,
			Parent = house,
		})
		if nextDef then
			Lib.Text({
				Text = T(
					"land %d → %d  •  ❤️ heart %s → %s",
					here.Area,
					nextDef.Area,
					Util.Format(here.HearthHP),
					Util.Format(nextDef.HearthHP)
				),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -230, 0, 20),
				Position = UDim2.fromOffset(14, 32),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 15,
				Parent = house,
			})
			costRow(house, nextDef.Cost, 58)
			local levelOk = Util.LevelOk(d, nextDef.Level)
			Lib.Button({
				Text = if levelOk then T("🏗️ Expand") else T("🔒 Lv %d", nextDef.Level or 1),
				Color = if levelOk and Util.CanPay(d, nextDef.Cost) then C.Gold else C.Gray,
				Size = UDim2.fromOffset(200, 60),
				Position = UDim2.new(1, -214, 0.5, -32),
				TextSize = 24,
				Parent = house,
				OnClick = function()
					local ok = Net.Invoke("ExpandBase")
					if not ok then
						Lib.PlaySound("Error")
					end
				end,
			})
		else
			Lib.Text({
				Text = "👑 The biggest house!",
				Size = UDim2.fromOffset(200, 40),
				Position = UDim2.new(1, -214, 0.5, -20),
				MaxTextSize = 24,
				TextColor3 = C.Gold,
				Parent = house,
			})
		end
		y += 100

		-- 🔨 repair
		local fix = card(y, 84)
		table.insert(cards, fix)
		Lib.Text({
			Text = "🔨 Repair everything",
			Size = UDim2.new(1, -230, 0, 32),
			Position = UDim2.fromOffset(14, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 24,
			Parent = fix,
		})
		local quote = repairQuote
		if quote and quote.Damaged then
			costRow(fix, quote.Cost, 46)
		else
			Lib.Text({
				Text = if quote then T("✅ Nothing is damaged") else T("checking..."),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -230, 0, 24),
				Position = UDim2.fromOffset(14, 44),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 16,
				Parent = fix,
			})
		end
		Lib.Button({
			Text = "🔨 Repair",
			Color = if quote and quote.Damaged and Util.CanPay(d, quote.Cost) then C.Green else C.Gray,
			Size = UDim2.fromOffset(200, 60),
			Position = UDim2.new(1, -214, 0.5, -32),
			TextSize = 24,
			Parent = fix,
			OnClick = function()
				local ok = Net.Invoke("RepairAll")
				if not ok then
					Lib.PlaySound("Error")
				end
				repairQuote = nil
			end,
		})
	end

	local asking = false
	local function askRepair()
		if asking then
			return
		end
		asking = true
		task.spawn(function()
			local cost, damaged = Net.Invoke("RepairCost")
			asking = false
			if type(cost) == "table" then
				local key = game:GetService("HttpService"):JSONEncode({ cost, damaged == true })
				local changed = repairQuote == nil or repairQuote.Key ~= key
				repairQuote = { Cost = cost, Damaged = damaged == true, At = os.clock(), Key = key }
				-- (only rebuild when the quote changed, so buttons aren't swapped mid-tap)
				if changed and ctx.Panels.Current == "Upgrade" then
					refresh()
				end
			end
		end)
	end

	return {
		OnOpen = function()
			repairQuote = nil
			askRepair()
		end,
		Refresh = refresh,
		Tick = function()
			if not repairQuote or os.clock() - repairQuote.At > 5 then
				askRepair()
			end
		end,
	}
end

return Upgrade
