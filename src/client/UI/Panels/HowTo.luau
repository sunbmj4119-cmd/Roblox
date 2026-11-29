--[[
	❓ How to play: the whole loop on one page (also on the village board).
]]
local HowTo = { Title = "❓ HOW TO PLAY", Color = Color3.fromRGB(70, 150, 255) }

local PAGES = {
	{
		"☀️ DAY: go out and gather",
		"🪓 Chop trees, ⛏️ mine rocks, 🍓 pick berries, 🦌 hunt animals, 💧 drink at ponds. Tap something to walk there and work on it, or hold the big button.",
	},
	{
		"🏠 HOME: build and craft",
		"Build a 🛠️ Workbench first, then open 📖 Craft for better tools, weapons and armor. Every recipe shows what it needs - tap an ingredient to see where to get it (📍 Show me).",
	},
	{
		"🌙 NIGHT: raiders attack!",
		"Bandits come for your 🔥 heart. Walls slow them, 🏹 towers and 📌 traps hurt them. If the heart goes out you lose some food and materials and things break. Fix them with 🔨 Repair.",
	},
	{
		"🗺️ The farther, the harder",
		"🌳 Woods → ⛰️ Hills (iron) → 🏜️ Canyon (gold) → 🏔️ Peaks (diamonds). Better tools open better ore. Bandit camps and ruins guard treasure chests.",
	},
	{
		"🤖 Make the work do itself",
		"Build a 🤖 Machine Lab, then Gather Bots, Auto Drills and Pumps. They keep working while you're away (up to an hour).",
	},
	{
		"🏭 Build a factory",
		"Sawmill, Kiln, Smelter, Gold Furnace, Gear Press, Circuit Lab: each turns raw materials into refined ones by itself. Open 🏭 Factory to upgrade a machine type again and again (+50% each level).",
	},
	{
		"🧑‍🤝‍🧑 Free the villagers",
		"Bandits locked 6 villagers in cages out in the wild. Beat the guards, hold the prompt on the cage, and they live at your home forever: they chop, farm, mine, shoot raiders and heal your fire.",
	},
	{
		"🤝 Help your neighbours",
		"When someone's heart fire is in danger (or the Warlord comes) you get a 🆘 button. Go and fight: you keep all the loot and get bonus XP.",
	},
	{
		"⬆️ Get stronger",
		"Level up from everything you do. ❤️ Health and 👟 Speed upgrades at the shrine (⬆️). Expand your house for more land and a tougher heart.",
	},
}

function HowTo.Build(content, ctx)
	local Lib = ctx.Lib
	local New, C = Lib.New, Lib.Colors
	local scroll = Lib.Scroll({ Size = UDim2.fromScale(1, 1), Parent = content })
	Lib.List(Enum.FillDirection.Vertical, 8).Parent = scroll
	Lib.Padding(4).Parent = scroll
	for order, page in PAGES do
		local card = New("Frame", {
			BackgroundColor3 = C.PanelLight,
			Size = UDim2.new(1, -12, 0, 92),
			LayoutOrder = order,
			Parent = scroll,
		}, { Lib.Corner(12) })
		Lib.Text({
			Text = page[1],
			Size = UDim2.new(1, -20, 0, 28),
			Position = UDim2.fromOffset(10, 6),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 22,
			TextColor3 = C.Gold,
			Parent = card,
		})
		Lib.Text({
			Text = page[2],
			Font = Lib.BodyFont,
			Size = UDim2.new(1, -20, 0, 52),
			Position = UDim2.fromOffset(10, 36),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			MaxTextSize = 15,
			Parent = card,
		})
	end
	return {}
end

return HowTo
