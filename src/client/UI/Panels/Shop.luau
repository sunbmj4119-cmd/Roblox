--[[
	🛒 Shop (Robux): forever passes on top, one-time goods below. Every card
	says exactly what you get - nothing random. Prices come live from Roblox
	once a product exists there; until then (Id 0) the owner can test-buy
	in OwnerTestMode, everyone else sees "coming soon".
]]
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shop = { Title = "🛒 SHOP", Color = Color3.fromRGB(60, 190, 110) }

function Shop.Build(content, ctx)
	local Lib, State, Net, Config, Util = ctx.Lib, ctx.State, ctx.Net, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T
	local player = Players.LocalPlayer
	local canTest = false
	task.spawn(function()
		canTest = Util.CanTest(Config, player)
	end)

	local scroll = Lib.Scroll({ Size = UDim2.fromScale(1, 1), Parent = content })
	Lib.List(Enum.FillDirection.Vertical, 8).Parent = scroll
	Lib.Padding(2).Parent = scroll

	local prices = {} -- ["Pass:VIP"] = robux (live from Roblox)
	local function livePrice(kind: string, key: string, def)
		local cacheKey = kind .. ":" .. key
		if prices[cacheKey] ~= nil then
			return prices[cacheKey] or def.Price -- (false = asked already / not for sale)
		end
		if def.Id ~= 0 then
			prices[cacheKey] = false
			task.spawn(function()
				local ok, info = pcall(
					MarketplaceService.GetProductInfo,
					MarketplaceService,
					def.Id,
					if kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
				)
				if ok and info and info.PriceInRobux then
					prices[cacheKey] = info.PriceInRobux
					if ctx.Panels.Current == "Shop" then
						ctx.Panels.RefreshCurrent()
					end
				end
			end)
		end
		return def.Price
	end

	local function buy(kind: string, key: string, def)
		if def.Id ~= 0 then
			if kind == "Pass" then
				MarketplaceService:PromptGamePassPurchase(player, def.Id)
			else
				MarketplaceService:PromptProductPurchase(player, def.Id)
			end
		elseif canTest then
			if Net.Invoke("TestBuy", kind, key) then
				Lib.PlaySound("Fanfare")
			end
		elseif ctx.HUD then
			ctx.HUD.Toast(T("Coming soon!"), C.Sub)
		end
	end

	local function section(title: string, order: number)
		Lib.Text({
			Text = title,
			Size = UDim2.new(1, -10, 0, 28),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 22,
			LayoutOrder = order,
			Parent = scroll,
		})
		return New("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order + 1,
			Parent = scroll,
		}, { Lib.Grid(UDim2.new(0.5, -5, 0, 92), 8) })
	end

	local function card(parent: Instance, order: number, kind: string, key: string, def, desc: string, owned: boolean)
		local frame = New("Frame", {
			BackgroundColor3 = if owned then Color3.fromRGB(45, 90, 60) else C.Card,
			LayoutOrder = order,
			Parent = parent,
		}, { Lib.Corner(12), Lib.Stroke(if owned then C.Green else Color3.new(0, 0, 0), 2, 0.3) })
		Lib.Text({
			Text = def.Icon .. " " .. T(def.Name),
			Size = UDim2.new(1, -130, 0, 26),
			Position = UDim2.fromOffset(10, 6),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 20,
			Parent = frame,
		})
		Lib.Text({
			Text = desc,
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -130, 0, 52),
			Position = UDim2.fromOffset(10, 34),
			MaxTextSize = 13,
			Parent = frame,
		})
		if owned then
			Lib.Text({
				Text = T("✅ Owned"),
				Size = UDim2.fromOffset(110, 40),
				Position = UDim2.new(1, -118, 0.5, -20),
				MaxTextSize = 20,
				Parent = frame,
			})
		else
			local soon = def.Id == 0 and not canTest
			Lib.Button({
				Text = if soon then T("Soon") else "R$ " .. tostring(livePrice(kind, key, def)),
				Color = if soon then C.Gray else Color3.fromRGB(60, 190, 110),
				Size = UDim2.fromOffset(110, 52),
				Position = UDim2.new(1, -118, 0.5, -26),
				TextSize = 22,
				Parent = frame,
				OnClick = function()
					buy(kind, key, def)
				end,
			})
		end
	end

	local function refresh()
		local data = State.Data
		if not data then
			return
		end
		Lib.Clear(scroll)
		local passes = section(T("⭐ Forever passes"), 1)
		for order, key in Config.GamePassOrder do
			local def = Config.GamePasses[key]
			card(passes, order, "Pass", key, def, T(def.Desc), Util.HasPass(data, key))
		end
		local goods = section(T("📦 One-time goods (nothing random)"), 3)
		local mult = 1 + (data.Level or 1) * Config.CrateLevelBonus
		for order, key in Config.ProductOrder do
			local def = Config.Products[key]
			local bought = def.Once and data.Bought and data.Bought[key]
			if not bought then
				local desc
				if def.Give and def.Flat then
					desc = T("One time only! You get: %s", Util.CostText(Config, def.Give))
				elseif def.Give then
					local items = {}
					for item, n in def.Give do
						items[item] = math.floor(n * mult)
					end
					desc = T("You get: %s (more at higher levels)", Util.CostText(Config, items))
				else
					desc = T(def.Desc or "")
				end
				card(goods, order, "Product", key, def, desc, false)
			end
		end
		if canTest then
			Lib.Text({
				Text = T("🧪 Owner test mode: products not on Roblox yet are free for you."),
				Font = Lib.BodyFont,
				TextColor3 = C.Gold,
				Size = UDim2.new(1, -10, 0, 22),
				LayoutOrder = 9,
				MaxTextSize = 14,
				Parent = scroll,
			})
		end
	end

	return {
		Refresh = refresh,
		OnOpen = function()
			task.delay(0.6, function()
				if ctx.Panels.Current == "Shop" then
					refresh()
				end
			end)
		end,
	}
end

return Shop
