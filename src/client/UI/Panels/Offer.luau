--[[
	🚀 Offer: the one-time Starter Pack, shown (at most twice) once you've
	survived a couple of nights. It says exactly what you get and how much
	more that is than a crate; closing it is always one tap away.
]]
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Offer = { Title = "🚀 STARTER PACK", Color = Color3.fromRGB(240, 120, 70) }

function Offer.Build(content, ctx)
	local Lib, State, Config, Util = ctx.Lib, ctx.State, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T
	local Net = ctx.Net
	local player = Players.LocalPlayer
	local KEY = "StarterPack"
	local def = Config.Products[KEY]

	local canTest = false
	task.spawn(function()
		canTest = Util.CanTest(Config, player)
	end)

	Lib.Text({
		Text = T("One time only - a head start for your camp!"),
		Size = UDim2.new(1, 0, 0, 30),
		MaxTextSize = 22,
		Parent = content,
	})
	local items = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 150),
		Position = UDim2.fromOffset(0, 40),
		Parent = content,
	}, { Lib.Grid(UDim2.new(1 / 6, -8, 1, 0), 8) })
	local order = 0
	local ids = {}
	for id in def.Give do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return def.Give[a] > def.Give[b]
	end)
	for _, id in ids do
		order += 1
		local item = Config.Items[id]
		local tile = New("Frame", {
			BackgroundColor3 = C.Card,
			LayoutOrder = order,
			Parent = items,
		}, { Lib.Corner(12), Lib.Stroke(C.Gold, 2, 0.4) })
		Lib.Text({
			Text = item and item.Icon or "?",
			Size = UDim2.new(1, 0, 0, 60),
			Position = UDim2.fromOffset(0, 14),
			MaxTextSize = 48,
			Parent = tile,
		})
		Lib.Text({
			Text = "×" .. Util.Format(def.Give[id]),
			Size = UDim2.new(1, -8, 0, 30),
			Position = UDim2.fromOffset(4, 80),
			MaxTextSize = 24,
			Parent = tile,
		})
		Lib.Text({
			Text = item and T(item.Name) or id,
			Font = Lib.BodyFont,
			TextColor3 = C.Sub,
			Size = UDim2.new(1, -8, 0, 20),
			Position = UDim2.fromOffset(4, 114),
			MaxTextSize = 13,
			Parent = tile,
		})
	end
	-- how good a deal it is next to the Builder Crate at your level (honest numbers)
	local note = Lib.Text({
		Text = "",
		Font = Lib.BodyFont,
		TextColor3 = C.Sub,
		TextWrapped = true,
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.fromOffset(10, 200),
		MaxTextSize = 15,
		Parent = content,
	})
	local function dealText(data): string
		local crate = Config.Products.BuilderCrate
		local mult = 1 + (data and data.Level or 1) * Config.CrateLevelBonus
		local crateTotal = math.floor(crate.Give.Wood * mult) + math.floor(crate.Give.Stone * mult)
		local crates = math.floor((def.Give.Wood + def.Give.Stone) / crateTotal)
		if crates < 2 then
			return T("Plus iron, gold, leather and food - one time only.")
		end
		return T(
			"Wood + stone alone are worth %d Builder Crates (R$ %d) - plus iron, gold, leather and food.",
			crates,
			crates * crate.Price
		)
	end
	local buyButton = Lib.Button({
		Text = "",
		Color = Color3.fromRGB(60, 190, 110),
		Size = UDim2.new(0.5, -10, 0, 64),
		Position = UDim2.new(0, 0, 1, -72),
		TextSize = 26,
		Parent = content,
		OnClick = function()
			if def.Id ~= 0 then
				MarketplaceService:PromptProductPurchase(player, def.Id)
			elseif canTest then
				if Net.Invoke("TestBuy", "Product", KEY) then
					Lib.PlaySound("Fanfare")
					ctx.Panels.Close()
				end
			elseif ctx.HUD then
				ctx.HUD.Toast(T("Coming soon!"), C.Sub)
			end
		end,
	})
	Lib.Button({
		Text = T("Maybe later"),
		Color = C.Gray,
		Size = UDim2.new(0.5, -10, 0, 64),
		Position = UDim2.new(0.5, 10, 1, -72),
		TextSize = 22,
		Parent = content,
		OnClick = function()
			ctx.Panels.Close()
		end,
	})

	return {
		Refresh = function()
			local data = State.Data
			note.Text = dealText(data)
			local bought = data and data.Bought and data.Bought[KEY]
			Lib.SetButton(
				buyButton,
				if bought then T("✅ Owned") else "R$ " .. tostring(def.Price),
				if bought then C.Gray else Color3.fromRGB(60, 190, 110)
			)
		end,
	}
end

return Offer
