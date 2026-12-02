--[[
	🏭 Factory: every machine type you can own, what it makes per minute,
	and its level. Upgrading a type makes EVERY machine of that type better
	(+50% each level) - the costs keep growing and soon ask for refined
	goods (planks, bricks, bars, gears, circuits), so there's always a next
	step: build the chain, feed it, upgrade it, repeat.
]]
local Factory = { Title = "🏭 FACTORY", Color = Color3.fromRGB(230, 150, 50) }

function Factory.Build(content, ctx)
	local Lib, State, Net, Config, Util = ctx.Lib, ctx.State, ctx.Net, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	local header = Lib.Text({
		Text = "",
		Size = UDim2.new(1, 0, 0, 24),
		MaxTextSize = 19,
		Parent = content,
	})
	local hint = Lib.Text({
		Text = "Upgrade a machine type: every one you own gets +50% output.",
		Font = Lib.BodyFont,
		TextColor3 = C.Sub,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(0, 24),
		MaxTextSize = 14,
		Parent = content,
	})
	local _ = hint
	local list = Lib.Scroll({ Size = UDim2.new(1, 0, 1, -48), Position = UDim2.fromOffset(0, 48), Parent = content })
	Lib.List(Enum.FillDirection.Vertical, 6).Parent = list
	Lib.Padding(2).Parent = list

	local function icons(items, perMinute: number?): string
		local parts = {}
		local order = {}
		for i, id in Config.ItemOrder do
			order[id] = i
		end
		local ids = {}
		for id in items do
			table.insert(ids, id)
		end
		table.sort(ids, function(a, b)
			return (order[a] or 99) < (order[b] or 99)
		end)
		for _, id in ids do
			local def = Config.Items[id]
			local n = items[id]
			local amount = if perMinute then Util.Format(math.floor(n * perMinute * 10 + 0.5) / 10) else tostring(n)
			table.insert(parts, amount .. (if def then def.Icon else id))
		end
		return table.concat(parts, " ")
	end

	local function builtCount(data, id: string): number
		local n = 0
		for _, entry in data.Base.Structures do
			if entry.Id == id then
				n += 1
			end
		end
		return n
	end

	local function refresh()
		local data = State.Data
		if not data then
			return
		end
		Lib.Clear(list)
		local fast = Util.HasPass(data, "FastFactory")
		local working, totalLevel = 0, 0
		local order = 0
		for _, id in Config.StructureOrder do
			local def = Config.Structures[id]
			if Util.IsMachine(def) then
				order += 1
				local count = builtCount(data, id)
				local level = Util.MachineLevel(data, id)
				working += count
				if count > 0 then
					totalLevel += level
				end
				local locked = not Util.LevelOk(data, def.Level)
				local row = New("Frame", {
					BackgroundColor3 = if count > 0 then Color3.fromRGB(70, 60, 45) else C.Card,
					Size = UDim2.new(1, -10, 0, 82),
					LayoutOrder = order,
					Parent = list,
				}, { Lib.Corner(12) })
				Lib.Text({
					Text = T("%s %s  Lv %d", def.Icon, T(def.Name), level) .. (if count > 0 then "  ×" .. count else ""),
					Size = UDim2.new(0.55, -10, 0, 26),
					Position = UDim2.fromOffset(10, 4),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 20,
					Parent = row,
				})
				-- what it does, per minute for everything of this type you own
				local rate = Util.MachineRate(Config, def, level, fast) * math.max(1, count)
				local what
				if def.Produce then
					what = T("makes %s / min", icons(def.Produce, rate))
				else
					what = icons(def.Convert.From, nil)
						.. " → "
						.. icons(def.Convert.To, nil)
						.. "   "
						.. T("(%s / min)", icons(def.Convert.To, rate))
				end
				Lib.Text({
					Text = what .. (if count == 0 then "  " .. T("(if you build one)") else ""),
					Font = Lib.BodyFont,
					TextColor3 = if count > 0 then Color3.fromRGB(255, 225, 170) else C.Sub,
					Size = UDim2.new(0.6, -10, 0, 22),
					Position = UDim2.fromOffset(10, 32),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 15,
					Parent = row,
				})
				Lib.Text({
					Text = T(def.Desc or ""),
					Font = Lib.BodyFont,
					TextColor3 = C.Sub,
					Size = UDim2.new(0.6, -10, 0, 18),
					Position = UDim2.fromOffset(10, 56),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 13,
					Parent = row,
				})
				-- the right side: upgrade / build first / locked
				local cost = Util.MachineUpgradeCost(Config, id, level)
				if locked then
					Lib.Text({
						Text = T("🔒 Lv %d", def.Level or 1),
						Size = UDim2.new(0.38, 0, 0, 40),
						Position = UDim2.new(0.6, 0, 0.5, -20),
						MaxTextSize = 20,
						Parent = row,
					})
				elseif count == 0 then
					Lib.Button({
						Text = T("🏠 Build one"),
						Color = C.Green,
						Size = UDim2.new(0.36, 0, 0, 52),
						Position = UDim2.new(0.62, 0, 0.5, -26),
						TextSize = 18,
						Parent = row,
						OnClick = function()
							ctx.Panels.Open("Build", id)
						end,
					})
				elseif cost and level + 1 > Util.UpgradeCap(Config, data) then
					-- (your level opens higher machine levels)
					local need = data.Level
					while need < Config.Levels.Max and level + 1 > Util.UpgradeCap(Config, { Level = need }) do
						need += 1
					end
					Lib.Text({
						Text = T("🔒 Lv %d", need),
						Size = UDim2.new(0.38, 0, 0, 40),
						Position = UDim2.new(0.6, 0, 0.5, -20),
						MaxTextSize = 20,
						Parent = row,
					})
				elseif not cost then
					Lib.Text({
						Text = "✨ MAX",
						Size = UDim2.new(0.38, 0, 0, 40),
						Position = UDim2.new(0.6, 0, 0.5, -20),
						MaxTextSize = 24,
						TextColor3 = C.Gold,
						Parent = row,
					})
				else
					local can = Util.CanPay(data, cost)
					Lib.Text({
						Text = Util.CostText(Config, cost),
						Font = Lib.BodyFont,
						TextColor3 = if can then Color3.fromRGB(170, 255, 190) else Color3.fromRGB(255, 160, 160),
						TextWrapped = true,
						Size = UDim2.new(0.38, 0, 0, 30),
						Position = UDim2.new(0.6, 0, 0, 4),
						MaxTextSize = 14,
						Parent = row,
					})
					Lib.Button({
						Text = T("⬆️ Lv %d", level + 1),
						Color = if can then C.Gold else C.Gray,
						Size = UDim2.new(0.36, 0, 0, 44),
						Position = UDim2.new(0.62, 0, 1, -50),
						TextSize = 20,
						Parent = row,
						OnClick = function()
							if not Net.Invoke("UpgradeMachine", id) then
								Lib.PlaySound("Error")
								-- (what's missing and where to get it: the crafting book knows)
								for _, entry in Util.CostList(Config, data, cost) do
									if entry.Have < entry.Need then
										ctx.Panels.Open("Craft", entry.Id)
										break
									end
								end
							end
						end,
					})
				end
			end
		end
		header.Text = T("🏭 %d machines working • factory level %d", working, totalLevel) .. (if fast then "  •  🏭×2" else "")
	end

	return { Refresh = refresh }
end

return Factory
