--[[
	🎁 Daily: the 7-day login streak (claim today's gift) and today's three
	quests with their progress. A quest pays the moment it's done; all three
	done = a bonus. (Server: DailyService.)
]]
local Daily = { Title = "🎁 DAILY", Color = Color3.fromRGB(230, 150, 60) }

function Daily.Build(content, ctx)
	local Lib, State, Config, Util = ctx.Lib, ctx.State, ctx.Config, ctx.Util
	local New, C, T = Lib.New, Lib.Colors, Lib.T
	local DAILY = Config.Daily

	local function today(): number
		return math.floor(workspace:GetServerTimeNow() / 86400)
	end
	local function scaled(data, items)
		local mult = 1 + (data.Level or 1) * DAILY.LevelBonus
		local out = {}
		for item, n in items do
			out[item] = math.max(1, math.floor(n * mult))
		end
		return out
	end
	local function nextStreak(d): number
		local now = today()
		if d.Day == now then
			return d.Streak
		elseif d.Day == now - 1 then
			return d.Streak + 1
		end
		return 1
	end

	-- the streak: 7 day tiles + the claim button
	local streakTitle = Lib.Text({
		Text = "",
		Size = UDim2.new(1, 0, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 20,
		Parent = content,
	})
	local days = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -150, 0, 80),
		Position = UDim2.fromOffset(0, 30),
		Parent = content,
	}, { Lib.Grid(UDim2.new(1 / 7, -6, 1, 0), 6) })
	local claim = Lib.Button({
		Text = "",
		Color = C.Green,
		Size = UDim2.fromOffset(140, 80),
		Position = UDim2.new(1, -140, 0, 30),
		TextSize = 22,
		Parent = content,
		OnClick = function()
			local ok = ctx.Net.Invoke("ClaimDaily")
			if ok then
				Lib.PlaySound("Fanfare")
			else
				Lib.PlaySound("Error")
			end
			task.delay(0.3, function()
				if ctx.Panels.Current == "Daily" then
					ctx.Panels.RefreshCurrent()
				end
			end)
		end,
	})

	-- today's quests
	Lib.Text({
		Text = T("📜 Today's quests"),
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 116),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 20,
		Parent = content,
	})
	local quests = New("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 170),
		Position = UDim2.fromOffset(0, 142),
		Parent = content,
	}, { Lib.List(Enum.FillDirection.Vertical, 6) })
	local bonus = Lib.Text({
		Text = "",
		Font = Lib.BodyFont,
		TextColor3 = C.Gold,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -26),
		MaxTextSize = 15,
		Parent = content,
	})

	-- 🏗️ the server's village project (everyone fills it together)
	local projectText = Lib.Text({
		Text = "",
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 318),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 17,
		Parent = content,
	})
	local projectBar, setProject = Lib.Bar({
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 344),
		Color = C.Blue,
		TextSize = 14,
		Parent = content,
	})

	local QUESTS = {}
	for _, quest in DAILY.Quests do
		QUESTS[quest.Id] = quest
	end

	local function refresh()
		local data = State.Data
		if not data then
			return
		end
		local d = data.Daily or { Day = 0, Streak = 0, Quests = {} }
		local canClaim = d.Day ~= today()
		local streak = nextStreak(d)
		local current = ((streak - 1) % #DAILY.Rewards) + 1
		streakTitle.Text = T("🔥 Login streak: %d days", if canClaim then math.max(0, streak - 1) else streak)
		Lib.Clear(days)
		for i, items in DAILY.Rewards do
			local claimed = i < current or (i == current and not canClaim)
			local isToday = i == current and canClaim
			local tile = New("Frame", {
				BackgroundColor3 = if isToday then Color3.fromRGB(120, 90, 30) elseif claimed then Color3.fromRGB(45, 90, 60) else C.Card,
				LayoutOrder = i,
				Parent = days,
			}, { Lib.Corner(10), Lib.Stroke(if isToday then C.Gold else Color3.new(0, 0, 0), if isToday then 3 else 2, 0.2) })
			Lib.Text({
				Text = T("Day %d", i),
				Size = UDim2.new(1, -4, 0, 20),
				Position = UDim2.fromOffset(2, 3),
				MaxTextSize = 14,
				Parent = tile,
			})
			local icons = {}
			for item in items do
				local def = Config.Items[item]
				table.insert(icons, if def then def.Icon else "?")
			end
			table.sort(icons)
			Lib.Text({
				Text = if claimed then "✅" else table.concat(icons, ""),
				Size = UDim2.new(1, -6, 0, 30),
				Position = UDim2.fromOffset(3, 22),
				MaxTextSize = 26,
				Parent = tile,
			})
			Lib.Text({
				Text = if i == #DAILY.Rewards then "⭐" else "",
				Size = UDim2.new(1, -6, 0, 22),
				Position = UDim2.new(0, 3, 1, -24),
				MaxTextSize = 18,
				Parent = tile,
			})
		end
		local reward = scaled(data, DAILY.Rewards[current])
		Lib.SetButton(
			claim,
			if canClaim then T("🎁 Claim!") .. "\n" .. Util.CostText(Config, reward) else T("✅ Come back\ntomorrow!"),
			if canClaim then C.Green else C.Gray
		)

		-- quests
		Lib.Clear(quests)
		local tutorialDone = data.Tutorial and data.Tutorial.Done == true
		if not tutorialDone then
			Lib.Text({
				Text = T("Finish the tutorial first - then daily quests open up!"),
				Font = Lib.BodyFont,
				TextColor3 = C.Sub,
				Size = UDim2.new(1, 0, 0, 40),
				MaxTextSize = 16,
				Parent = quests,
			})
		end
		local fresh = (d.QuestDay or 0) == today()
		local allDone = fresh and tutorialDone and #(d.Quests or {}) > 0
		for order, entry in if fresh and tutorialDone then d.Quests or {} else {} do
			local quest = QUESTS[entry.Id]
			if quest then
				allDone = allDone and entry.Done
				local row = New("Frame", {
					BackgroundColor3 = if entry.Done then Color3.fromRGB(45, 90, 60) else C.Card,
					Size = UDim2.new(1, 0, 0, 52),
					LayoutOrder = order,
					Parent = quests,
				}, { Lib.Corner(10) })
				Lib.Text({
					Text = (if entry.Done then "✅ " else "• ") .. T(quest.Text, quest.Target),
					Size = UDim2.new(0.55, -10, 0, 24),
					Position = UDim2.fromOffset(10, 2),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 18,
					Parent = row,
				})
				Lib.Text({
					Text = T("Reward: %s + %d XP", Util.CostText(Config, scaled(data, quest.Reward)), quest.XP),
					Font = Lib.BodyFont,
					TextColor3 = C.Sub,
					Size = UDim2.new(0.55, -10, 0, 18),
					Position = UDim2.fromOffset(10, 28),
					TextXAlignment = Enum.TextXAlignment.Left,
					MaxTextSize = 13,
					Parent = row,
				})
				local _, set = Lib.Bar({
					Size = UDim2.new(0.45, -12, 0, 26),
					Position = UDim2.new(0.55, 0, 0.5, -13),
					Color = if entry.Done then C.Green else C.Gold,
					TextSize = 15,
					Parent = row,
				})
				set(entry.Progress / quest.Target, string.format("%d / %d", entry.Progress, quest.Target))
			end
		end
		-- 🏗️ village project
		local text = workspace:GetAttribute("ProjectText")
		local goal = tonumber(workspace:GetAttribute("ProjectGoal"))
		local progress = tonumber(workspace:GetAttribute("ProjectProgress")) or 0
		if type(text) == "string" and goal and goal > 0 then
			projectText.Text = T("🤝 Village project: %s", T(text, goal)) .. "  " .. T("(everyone who helps gets a reward)")
			projectBar.Visible = true
			setProject(progress / goal, Util.Format(progress) .. " / " .. Util.Format(goal))
		else
			projectText.Text = T("🤝 The next village project starts soon...")
			projectBar.Visible = false
		end
		bonus.Text = if allDone
			then T("🏆 All done today! See you tomorrow.")
			else T("🏆 Finish all 3: %s bonus", Util.CostText(Config, scaled(data, DAILY.AllBonus)))
	end

	-- (the project bar moves while the panel is open)
	local refreshQueued = false
	local function projectChanged()
		if refreshQueued then
			return
		end
		refreshQueued = true
		-- (at most once a second, and always once after the last change)
		task.delay(1, function()
			refreshQueued = false
			if ctx.Panels.Current == "Daily" then
				pcall(refresh)
			end
		end)
	end
	workspace:GetAttributeChangedSignal("ProjectProgress"):Connect(projectChanged)
	workspace:GetAttributeChangedSignal("ProjectText"):Connect(projectChanged)

	return {
		Refresh = refresh,
	}
end

return Daily
