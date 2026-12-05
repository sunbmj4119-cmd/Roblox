--[[
	☰ Menu: every feature as a big tile (Config.Menu). Locked ones show
	🔒 and the level that opens them - a peek at what's coming. A red dot
	means something is waiting there (a gift, a trophy, the next tutorial
	step). Adding a feature = one line in Config.Menu + its panel.
]]
local Menu = { Title = "☰ MENU", Color = Color3.fromRGB(70, 90, 140) }

function Menu.Build(content, ctx)
	local Lib, State, Config = ctx.Lib, ctx.State, ctx.Config
	local New, C, T = Lib.New, Lib.Colors, Lib.T

	local grid = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = content,
	}, { Lib.Grid(UDim2.new(0.25, -8, 0, 96), 8) })

	local function tile(order: number, icon: string, name: string, desc: string, locked: number?, dot: boolean, onClick)
		local button = New("TextButton", {
			Text = "",
			AutoButtonColor = true,
			BackgroundColor3 = if locked then Color3.fromRGB(40, 42, 52) else C.PanelLight,
			LayoutOrder = order,
			Parent = grid,
		}, { Lib.Corner(14), Lib.Stroke(if dot then C.Gold else Color3.new(0, 0, 0), if dot then 3 else 2, 0.3) })
		Lib.Text({
			Text = if locked then "🔒" else icon,
			Size = UDim2.new(1, 0, 0, 40),
			Position = UDim2.fromOffset(0, 6),
			MaxTextSize = 34,
			Parent = button,
		})
		Lib.Text({
			Text = name,
			TextColor3 = if locked then C.Sub else C.Text,
			Size = UDim2.new(1, -8, 0, 22),
			Position = UDim2.fromOffset(4, 46),
			MaxTextSize = 18,
			Parent = button,
		})
		Lib.Text({
			Text = if locked then T("Opens at level %d", locked) else desc,
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			TextWrapped = true,
			Size = UDim2.new(1, -10, 0, 24),
			Position = UDim2.fromOffset(5, 68),
			MaxTextSize = 11,
			Parent = button,
		})
		if dot then
			New("Frame", {
				BackgroundColor3 = C.Red,
				Size = UDim2.fromOffset(18, 18),
				Position = UDim2.new(1, -14, 0, -4),
				ZIndex = 5,
				Parent = button,
			}, { Lib.Corner(9) })
		end
		button.Activated:Connect(onClick)
	end

	local function refresh()
		local data = State.Data
		if not data then
			return
		end
		Lib.Clear(grid)
		local badges = ctx.HUD and ctx.HUD.BadgeState or {}
		for order, entry in Config.Menu do
			local need = entry.Level or 1
			local locked = (data.Level or 1) < need
			tile(
				order,
				entry.Icon,
				T(entry.Name),
				T(entry.Desc),
				if locked then need else nil,
				badges[entry.Id] == true and not locked,
				function()
					if locked then
						Lib.PlaySound("Error")
						if ctx.HUD then
							ctx.HUD.Toast(T("🔒 %s opens at level %d", T(entry.Name), need), C.Sub)
						end
						return
					end
					Lib.PlaySound("UI")
					ctx.Panels.Open(entry.Id)
				end
			)
		end
		-- 🛠️ the owner's test buttons (only while Config.OwnerTestMode is on)
		local dev = ctx.DevTools
		if dev and dev.Toggle then
			tile(99, "🛠️", "DEV", T("Test buttons (owner only)"), nil, false, function()
				ctx.Panels.Close()
				dev.Toggle()
			end)
		end
	end

	return { Refresh = refresh }
end

return Menu
