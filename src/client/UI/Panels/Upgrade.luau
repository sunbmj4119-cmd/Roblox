--[[
	⬆️ Upgrades: your body (❤️ health, 👟 speed) and your home
	(🏗️ a bigger house = more land + a tougher heart, 🔨 fix everything).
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

	local function refresh()
		local d = State.Data
		if not d then
			return
		end
		for _, frame in cards do
			frame:Destroy()
		end
		cards = {}
		local y = 0
		-- ❤️ / 👟
		for _, key in { "Health", "Speed" } do
			local def = Config.Upgrades[key]
			local step, current = Util.NextUpgrade(Config, d, key)
			local frame = card(y, 96)
			table.insert(cards, frame)
			local now = if key == "Health" then Util.MaxHealth(Config, d) else Util.WalkSpeed(Config, d)
			Lib.Text({
				Text = T("%s %s  Lv %d", def.Icon, T(def.Name), current),
				Size = UDim2.new(1, -230, 0, 32),
				Position = UDim2.fromOffset(14, 8),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 26,
				Parent = frame,
			})
			Lib.Text({
				Text = T("now %s  →  +%s per level", Util.Format(math.floor(now)), tostring(def.PerLevel)),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -230, 0, 20),
				Position = UDim2.fromOffset(14, 40),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 15,
				Parent = frame,
			})
			if step then
				costRow(frame, step.Cost, 62)
				local levelOk = Util.LevelOk(d, step.Level)
				Lib.Button({
					Text = if levelOk then T("⬆️ Upgrade") else T("🔒 Lv %d", step.Level),
					Color = if levelOk and Util.CanPay(d, step.Cost) then C.Purple else C.Gray,
					Size = UDim2.fromOffset(200, 64),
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
			y += 104
		end

		-- 🏗️ the house
		local level = Util.BaseLevel(Config, d)
		local here = Util.BaseDef(Config, level)
		local nextDef = Config.Base.Levels[level + 1]
		local house = card(y, 104)
		table.insert(cards, house)
		Lib.Text({
			Text = T("🏠 %s", T(here.Name)) .. (if nextDef then "  →  " .. T(nextDef.Name) else ""),
			Size = UDim2.new(1, -230, 0, 32),
			Position = UDim2.fromOffset(14, 8),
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
				Position = UDim2.fromOffset(14, 40),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 15,
				Parent = house,
			})
			costRow(house, nextDef.Cost, 66)
			local levelOk = Util.LevelOk(d, nextDef.Level)
			Lib.Button({
				Text = if levelOk then T("🏗️ Expand") else T("🔒 Lv %d", nextDef.Level or 1),
				Color = if levelOk and Util.CanPay(d, nextDef.Cost) then C.Gold else C.Gray,
				Size = UDim2.fromOffset(200, 64),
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
		y += 112

		-- 🔨 repair
		local fix = card(y, 96)
		table.insert(cards, fix)
		Lib.Text({
			Text = "🔨 Repair everything",
			Size = UDim2.new(1, -230, 0, 32),
			Position = UDim2.fromOffset(14, 8),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 24,
			Parent = fix,
		})
		local quote = repairQuote
		if quote and quote.Damaged then
			costRow(fix, quote.Cost, 52)
		else
			Lib.Text({
				Text = if quote then T("✅ Nothing is damaged") else T("checking..."),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, -230, 0, 24),
				Position = UDim2.fromOffset(14, 50),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 16,
				Parent = fix,
			})
		end
		Lib.Button({
			Text = "🔨 Repair",
			Color = if quote and quote.Damaged and Util.CanPay(d, quote.Cost) then C.Green else C.Gray,
			Size = UDim2.fromOffset(200, 64),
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
