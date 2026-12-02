--[[
	🏆 Trophies: every achievement, its tiers (★), how far you are, and a
	Claim button when a tier is reached. Each claimed tier pays (more every
	tier) and adds a trophy to your home sign.
]]
local Trophies = { Title = "🏆 ACHIEVEMENTS", Color = Color3.fromRGB(220, 170, 50) }

function Trophies.Build(content, ctx)
	local Lib, State, Config, Util = ctx.Lib, ctx.State, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	local header = Lib.Text({
		Text = "",
		Size = UDim2.new(1, 0, 0, 26),
		MaxTextSize = 20,
		Parent = content,
	})
	local list = Lib.Scroll({ Size = UDim2.new(1, 0, 1, -32), Position = UDim2.fromOffset(0, 32), Parent = content })
	Lib.List(Enum.FillDirection.Vertical, 6).Parent = list
	Lib.Padding(2).Parent = list

	local function refresh()
		local d = State.Data
		if not d then
			return
		end
		Lib.Clear(list)
		local ready = 0
		-- ready-to-claim first, then the rest in config order
		local rows = {}
		for order, def in Config.Achievements do
			local claimed = tonumber(d.Achieved and d.Achieved[def.Id]) or 0
			local goal = def.Tiers[claimed + 1]
			local value = Util.AchievementValue(d, def.Stat, Config)
			local canClaim = goal ~= nil and value >= goal
			if canClaim then
				ready += 1
			end
			table.insert(rows, { Def = def, Claimed = claimed, Goal = goal, Value = value, Ready = canClaim, Order = order })
		end
		table.sort(rows, function(a, b)
			if a.Ready ~= b.Ready then
				return a.Ready
			end
			return a.Order < b.Order
		end)
		for order, entry in rows do
			local def = entry.Def
			local row = New("Frame", {
				BackgroundColor3 = if entry.Ready then Color3.fromRGB(95, 80, 30) else C.PanelLight,
				Size = UDim2.new(1, -10, 0, 78),
				LayoutOrder = order,
				Parent = list,
			}, { Lib.Corner(12), Lib.Stroke(if entry.Ready then C.Gold else Color3.new(0, 0, 0), 2, 0.3) })
			local stars = string.rep("★", entry.Claimed) .. string.rep("☆", #def.Tiers - entry.Claimed)
			Lib.Text({
				Text = def.Icon .. " " .. T(def.Name) .. "  " .. stars,
				Size = UDim2.new(1, -200, 0, 26),
				Position = UDim2.fromOffset(12, 4),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxTextSize = 20,
				Parent = row,
			})
			if entry.Goal then
				local items, xp = Util.AchievementReward(Config, entry.Claimed + 1)
				Lib.Text({
					Text = T(def.Text, entry.Goal) .. "  •  " .. T("Reward: %s + %d XP", Util.CostText(Config, items), xp),
					Font = Lib.BodyFont,
					TextColor3 = C.Sub,
					Size = UDim2.new(1, -200, 0, 18),
					Position = UDim2.fromOffset(12, 30),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 13,
					Parent = row,
				})
				local _, set = Lib.Bar({
					Size = UDim2.new(1, -200, 0, 20),
					Position = UDim2.fromOffset(12, 52),
					Color = if entry.Ready then C.Gold else C.Green,
					TextSize = 13,
					Parent = row,
				})
				set(
					math.min(1, entry.Value / entry.Goal),
					Util.Format(math.min(entry.Value, entry.Goal)) .. " / " .. Util.Format(entry.Goal)
				)
				Lib.Button({
					Text = if entry.Ready then T("🏆 Claim!") else T("🔒 Not yet"),
					Color = if entry.Ready then C.Gold else C.Gray,
					Size = UDim2.fromOffset(170, 56),
					Position = UDim2.new(1, -180, 0.5, -28),
					TextSize = 20,
					Parent = row,
					OnClick = function()
						if not entry.Ready then
							Lib.PlaySound("Error")
							return
						end
						if ctx.Net.Invoke("ClaimAchievement", def.Id) then
							Lib.PlaySound("Fanfare")
						else
							Lib.PlaySound("Error")
						end
					end,
				})
			else
				Lib.Text({
					Text = T("✨ All tiers done!"),
					TextColor3 = C.Gold,
					Size = UDim2.new(1, -24, 0, 30),
					Position = UDim2.fromOffset(12, 36),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 18,
					Parent = row,
				})
			end
		end
		header.Text = T("🏆 %d trophies", Util.Trophies(d)) .. (if ready > 0 then "  •  " .. T("%d ready to claim!", ready) else "")
	end

	return { Refresh = refresh }
end

return Trophies
