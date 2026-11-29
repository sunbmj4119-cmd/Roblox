--[[
	🗺️ Map: the whole world from above.
	  rings = zones (the farther, the harder), roads, the 8 homes (yours 🏠),
	  places (❓ until you've been there), cages of villagers still locked
	  up (🆘), the supply drop (📦) and you (▲, pointing where you look).
	Tap anything to get the glowing line to it.
]]
local Players = game:GetService("Players")

local MapPanel = { Name = "Map", Title = "🗺️ MAP", Color = Color3.fromRGB(70, 150, 200) }

function MapPanel.Build(content, ctx)
	local Lib, State, Config, Util = ctx.Lib, ctx.State, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T
	local player = Players.LocalPlayer

	local SIZE = 410
	local WORLD = Config.World.Radius
	local mapFrame = New("Frame", {
		BackgroundColor3 = Color3.fromRGB(40, 70, 50),
		Size = UDim2.fromOffset(SIZE, SIZE),
		ClipsDescendants = true,
		Parent = content,
	}, { Lib.Corner(SIZE / 2), Lib.Stroke(Color3.fromRGB(230, 220, 190), 3, 0.2) })

	-- world X / Z -> a point on the map (north = -Z = up)
	local function toMap(x: number, z: number): UDim2
		return UDim2.fromOffset(SIZE / 2 + x / WORLD * SIZE / 2, SIZE / 2 + z / WORLD * SIZE / 2)
	end

	local function ring(radius: number, color: Color3, transparency: number)
		local d = radius / WORLD * SIZE
		New("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(d, d),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency,
			Parent = mapFrame,
		}, { Lib.Corner(math.floor(d / 2)) })
	end
	for zone = #Config.World.Zones, 0, -1 do
		local def = Config.World.Zones[zone]
		ring(def.Outer, def.Color:Lerp(Color3.new(0, 0, 0), 0.25), 0)
	end
	ring(Config.World.Plaza, Color3.fromRGB(180, 170, 150), 0)
	-- roads
	for _, angle in { 0, 90, 180, 270 } do
		local a = math.rad(angle)
		local length = (WORLD - Config.World.Plaza) / WORLD * SIZE / 2
		local mid = (WORLD + Config.World.Plaza) / 2
		New("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap(math.sin(a) * mid, math.cos(a) * mid),
			Size = UDim2.fromOffset(4, length),
			Rotation = -angle,
			BackgroundColor3 = Color3.fromRGB(150, 118, 84),
			BorderSizePixel = 0,
			Parent = mapFrame,
		})
	end

	local markers = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = mapFrame })

	local function showMe(position: Vector3, label: string)
		if ctx.Guide then
			ctx.Guide.ShowMe(position, label)
		end
		ctx.Panels.Close()
		if ctx.HUD then
			ctx.HUD.Toast(T("📍 Follow the glowing line!"), C.Gold)
		end
	end

	local function marker(text: string, position: Vector3, label: string, size: number?, color: Color3?)
		local s = size or 26
		local button = New("TextButton", {
			Text = "",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = toMap(position.X, position.Z),
			Size = UDim2.fromOffset(s, s),
			BackgroundColor3 = color or Color3.fromRGB(20, 22, 34),
			BackgroundTransparency = 0.25,
			ZIndex = 6,
			Parent = markers,
		}, { Lib.Corner(math.floor(s / 2)) })
		Lib.Text({ Text = text, Size = UDim2.fromScale(1, 1), MaxTextSize = s - 6, ZIndex = 7, Parent = button })
		button.Activated:Connect(function()
			Lib.PlaySound("UI")
			showMe(position, label)
		end)
		return button
	end

	local you = Lib.Text({
		Text = "▲",
		Size = UDim2.fromOffset(24, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
		MaxTextSize = 22,
		TextColor3 = Color3.fromRGB(255, 240, 120),
		ZIndex = 9,
		Parent = mapFrame,
	})

	-- the side: legend + quick buttons
	local side = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -SIZE - 14, 1, 0),
		Position = UDim2.fromOffset(SIZE + 14, 0),
		Parent = content,
	}, { Lib.List(Enum.FillDirection.Vertical, 6) })
	local legend = Lib.Text({
		Text = "",
		Font = Lib.BodyFont,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 150),
		MaxTextSize = 15,
		LayoutOrder = 1,
		Parent = side,
	})
	local function homePosition(): Vector3?
		local index = player:GetAttribute("PlotIndex")
		local map = workspace:FindFirstChild("Map")
		local plot = map and index and map.Bases:FindFirstChild("Plot_" .. tostring(index))
		local hearth = plot and plot:FindFirstChild("Hearth")
		return if hearth and hearth:IsA("Model") and hearth.PrimaryPart then hearth.PrimaryPart.Position else nil
	end
	Lib.Button({
		Text = "🏠 Home",
		Color = C.Green,
		Size = UDim2.new(1, -4, 0, 48),
		LayoutOrder = 2,
		TextSize = 20,
		Parent = side,
		OnClick = function()
			local at = homePosition()
			if at then
				showMe(at, T("🏠 Home"))
			end
		end,
	})
	Lib.Button({
		Text = "💧 Water",
		Color = C.Blue,
		Size = UDim2.new(1, -4, 0, 48),
		LayoutOrder = 3,
		TextSize = 20,
		Parent = side,
		OnClick = function()
			local at = ctx.Net.Invoke("FindSource", "Water")
			if typeof(at) == "Vector3" then
				showMe(at, T("💧 Water"))
			end
		end,
	})

	local function refresh()
		local data = State.Data
		if not data then
			return
		end
		Lib.Clear(markers)
		-- homes
		local myIndex = player:GetAttribute("PlotIndex")
		for i, spot in Util.PlotLayout(Config) do
			local mine = i == myIndex
			marker(if mine then "🏠" else "▪", spot.Center, T("🏠 Home"), if mine then 30 else 14, if mine then C.Gold else nil)
		end
		-- places (❓ until discovered)
		for _, poi in Config.POIs do
			local at = Util.Polar(poi.Angle, poi.Distance)
			local known = data.Discovered and data.Discovered[poi.Id]
			marker(if known then poi.Icon else "❓", at, (if known then poi.Icon .. " " .. T(poi.Name) else "❓"), 28)
		end
		-- villagers still locked up
		for _, id in Config.VillagerOrder do
			local def = Config.Villagers[id]
			if not (data.Villagers and data.Villagers[id]) then
				for _, poi in Config.POIs do
					if poi.Id == def.POI then
						local at = Util.Polar(poi.Angle, poi.Distance) + Vector3.new(30, 0, 30)
						marker("🆘", at, "🆘 " .. def.Icon .. " " .. T(def.Name), 22, C.Red)
					end
				end
			end
		end
		-- the supply drop
		local supply = workspace:GetAttribute("SupplyPos")
		if typeof(supply) == "Vector3" then
			marker("📦", supply, T("📦 Supply drop"), 30, C.Gold)
		end
		local found = 0
		for _ in data.Discovered or {} do
			found += 1
		end
		legend.Text = T(
			"🏠 your home   ❓ not found yet\n🆘 a locked-up villager   📦 supply drop\n▲ you\n\nPlaces found: %d / %d\nTap anything for the glowing line.",
			found,
			#Config.POIs
		)
	end

	local function tick()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if root and root:IsA("BasePart") then
			you.Position = toMap(root.Position.X, root.Position.Z)
			if camera then
				local look = camera.CFrame.LookVector
				you.Rotation = math.deg(math.atan2(look.X, -look.Z))
			end
		end
	end

	return {
		Refresh = function()
			refresh()
			tick()
		end,
		Tick = tick,
	}
end

return MapPanel
