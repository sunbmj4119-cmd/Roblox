--[[
	🧑‍🤝‍🧑 Village: the people bandits locked up, what each one does for you,
	and where their cage is (📍 Show me). Rescued ones live on your porch.
]]
local Village = { Title = "🧑‍🤝‍🧑 VILLAGERS", Color = Color3.fromRGB(80, 170, 140) }

function Village.Build(content, ctx)
	local Lib, State, Config, Util = ctx.Lib, ctx.State, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	local header = Lib.Text({
		Text = "",
		Size = UDim2.new(1, 0, 0, 26),
		MaxTextSize = 20,
		Parent = content,
	})
	local grid = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -32),
		Position = UDim2.fromOffset(0, 32),
		Parent = content,
	}, { Lib.Grid(UDim2.new(1 / 4, -6, 0.5, -5), 8) })

	local function poiOf(id: string)
		local def = Config.Villagers[id]
		for _, poi in Config.POIs do
			if poi.Id == def.POI then
				return poi
			end
		end
		return nil
	end

	local function cagePosition(id: string): Vector3?
		local map = workspace:FindFirstChild("Map")
		local places = map and map:FindFirstChild("Places")
		local cage = places and places:FindFirstChild("Cage_" .. id)
		return if cage and cage:IsA("Model") then cage:GetPivot().Position else nil
	end

	local function effectText(def): string
		if def.Produce then
			local parts = {}
			for item, n in def.Produce do
				local item_ = Config.Items[item]
				table.insert(parts, "+" .. n .. " " .. (if item_ then item_.Icon else item))
			end
			return T("⏱️ %s every %ds (even offline)", table.concat(parts, " "), def.Every or 60)
		elseif def.Tower then
			return T("🎯 %d damage every %ss • range %d", def.Tower.Damage, tostring(def.Tower.Every), def.Tower.Range)
		elseif def.Heal then
			return T("💗 heart fire +%d/s, you +%d/s at home", def.Heal, def.HomeRegen or 0)
		end
		return ""
	end

	local function refresh()
		local data = State.Data
		if not data then
			return
		end
		Lib.Clear(grid)
		local rescued = 0
		for order, id in Config.VillagerOrder do
			local def = Config.Villagers[id]
			local home = data.Villagers and data.Villagers[id] ~= nil
			if home then
				rescued += 1
			end
			local card = New("Frame", {
				BackgroundColor3 = if home then Color3.fromRGB(50, 95, 70) else C.Card,
				LayoutOrder = order,
				Parent = grid,
			}, { Lib.Corner(12), Lib.Stroke(if home then C.Green else Color3.new(0, 0, 0), 2, 0.3) })
			Lib.Text({
				Text = def.Icon .. " " .. T(def.Name),
				Size = UDim2.new(1, -12, 0, 26),
				Position = UDim2.fromOffset(6, 4),
				MaxTextSize = 20,
				Parent = card,
			})
			Lib.Text({
				Text = T(def.Desc) .. "\n" .. effectText(def),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				TextWrapped = true,
				Size = UDim2.new(1, -12, 0, 46),
				Position = UDim2.fromOffset(6, 30),
				MaxTextSize = 13,
				Parent = card,
			})
			local poi = poiOf(id)
			if home then
				Lib.Text({
					Text = T("✅ Lives at your home"),
					TextColor3 = Color3.fromRGB(170, 255, 190),
					Size = UDim2.new(1, -12, 0, 30),
					Position = UDim2.new(0, 6, 1, -40),
					MaxTextSize = 18,
					Parent = card,
				})
			else
				local zone = poi and Config.World.Zones[Util.ZoneAt(Config, Util.Polar(poi.Angle, poi.Distance))]
				Lib.Text({
					Text = T("🔒 Cage at %s %s", poi and poi.Icon or "", poi and T(poi.Name) or "?") .. (if zone
						then " (" .. zone.Icon .. ")"
						else "") .. (if Util.LevelOk(data, def.Level) then "" else "  " .. T("🔒 Lv %d", def.Level)),
					Font = Lib.BodyFont,
					TextColor3 = Color3.fromRGB(255, 220, 160),
					TextWrapped = true,
					Size = UDim2.new(1, -12, 0, 30),
					Position = UDim2.new(0, 6, 1, -84),
					MaxTextSize = 13,
					Parent = card,
				})
				Lib.Button({
					Text = "📍 Show me",
					Color = C.Gold,
					Size = UDim2.new(1, -16, 0, 40),
					Position = UDim2.new(0, 8, 1, -48),
					TextSize = 18,
					Parent = card,
					OnClick = function()
						local at = cagePosition(id)
						if at and ctx.Guide then
							ctx.Guide.ShowMe(at, "🆘 " .. def.Icon .. " " .. T(def.Name))
							ctx.Panels.Close()
							if ctx.HUD then
								ctx.HUD.Toast(T("🏴 Beat the guards, then hold the prompt on the cage!"), C.Gold)
							end
						end
					end,
				})
			end
		end
		header.Text = T("Rescued %d / %d - each one works for you forever", rescued, #Config.VillagerOrder)
	end

	return { Refresh = refresh }
end

return Village
