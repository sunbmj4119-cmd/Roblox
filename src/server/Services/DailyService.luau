--[[
	DailyService: 🎁 reasons to come back tomorrow.

	  login streak  one reward a day (Config.Daily.Rewards, a 7-day cycle);
	                claim it in the 🎁 panel. Missing a day starts it again.
	  daily quests  3 a day, picked for your level (same 3 all day). Other
	                services report what you do with Daily:Event(player,
	                "Gather:Wood" | "KillRaider" | "KillAnimal" | "Night" |
	                "Craft" | "Build", amount). A finished quest pays at once;
	                all 3 done = a bonus.

	Days are UTC days (os.time() // 86400), the same on every server.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(script.Parent.Net)

local Daily = {}
local Services
local Data

local DAILY = Config.Daily
local GOLD = Color3.fromRGB(255, 220, 90)

local QUESTS = {}
for _, quest in DAILY.Quests do
	QUESTS[quest.Id] = quest
end

-- (tests move the clock)
Daily.Offset = 0
function Daily:Today(): number
	return (os.time() + self.Offset) // 86400
end

local function state(data)
	data.Daily = data.Daily or {}
	local d = data.Daily
	d.Day = tonumber(d.Day) or 0 -- the last day you claimed the login reward
	d.Streak = tonumber(d.Streak) or 0
	d.QuestDay = tonumber(d.QuestDay) or 0
	d.Quests = if type(d.Quests) == "table" then d.Quests else {}
	return d
end

local function scaled(data, items)
	local mult = 1 + (data.Level or 1) * DAILY.LevelBonus
	local out = {}
	for item, n in items do
		out[item] = math.max(1, math.floor(n * mult))
	end
	return out
end

-- the streak you'd be on if you claimed today (1..)
function Daily:NextStreak(data): number
	local d = state(data)
	local today = self:Today()
	if d.Day == today then
		return d.Streak
	elseif d.Day == today - 1 then
		return d.Streak + 1
	end
	return 1
end

function Daily:CanClaim(data): boolean
	return state(data).Day ~= self:Today()
end

-- what today's login reward is for this player
function Daily:RewardFor(data, streak: number)
	local index = ((streak - 1) % #DAILY.Rewards) + 1
	return scaled(data, DAILY.Rewards[index]), index
end

function Daily:Claim(player: Player): (boolean, any)
	local data = Data:Get(player)
	if not data or not self:CanClaim(data) then
		return false, nil
	end
	local d = state(data)
	local streak = self:NextStreak(data)
	local items, index = self:RewardFor(data, streak)
	d.Day = self:Today()
	d.Streak = streak
	Services.InventoryService:Give(player, items)
	Net:Notify(player, "🎁 Day %d reward!", GOLD, index)
	Services.Analytics:Custom(player, "DailyClaim", streak)
	Data:MarkDirty(player)
	return true, items
end

-- today's 3 quests (picked again when the day changes)
function Daily:Quests(player: Player)
	local data = Data:Get(player)
	if not data then
		return {}
	end
	local d = state(data)
	local today = self:Today()
	if d.QuestDay ~= today then
		d.QuestDay = today
		d.AllDone = false
		local pool = {}
		for _, quest in DAILY.Quests do
			if (quest.Level or 1) <= (data.Level or 1) then
				table.insert(pool, quest.Id)
			end
		end
		-- the same picks all day for this player (rejoining doesn't reroll)
		local rng = Random.new(today * 7919 + (player.UserId % 100000))
		local picked = {}
		while #picked < DAILY.QuestCount and #pool > 0 do
			local id = table.remove(pool, rng:NextInteger(1, #pool))
			table.insert(picked, { Id = id, Progress = 0, Done = false })
		end
		d.Quests = picked
		Data:MarkDirty(player)
	end
	return d.Quests
end

-- something happened that a daily quest may count
function Daily:Event(player: Player, event: string, amount: number?)
	local data = Data:Get(player)
	if not data or not data.Tutorial or (data.Tutorial.Done ~= true) then
		return -- (quests start after the tutorial)
	end
	local list = self:Quests(player)
	local changed = false
	for _, entry in list do
		local quest = QUESTS[entry.Id]
		if quest and not entry.Done and quest.Event == event then
			entry.Progress = math.min(quest.Target, entry.Progress + (amount or 1))
			changed = true
			if entry.Progress >= quest.Target then
				entry.Done = true
				Services.InventoryService:Give(player, scaled(data, quest.Reward))
				Services.ProgressionService:AddXP(player, quest.XP)
				Net:Send(player, "QuestDone", entry.Id)
				Net:Notify(player, "✅ Daily quest done: %s", GOLD, Net:L(player, quest.Text, quest.Target))
				Services.Analytics:Custom(player, "DailyQuest_" .. entry.Id, 1)
			end
		end
	end
	if changed then
		local d = state(data)
		local all = #list > 0
		for _, entry in list do
			all = all and entry.Done
		end
		if all and not d.AllDone then
			d.AllDone = true
			Services.InventoryService:Give(player, scaled(data, DAILY.AllBonus))
			Services.ProgressionService:AddXP(player, DAILY.AllXP)
			Net:Send(player, "QuestDone", "All")
			Net:Notify(player, "🏆 All daily quests done! Bonus reward!", GOLD)
		end
		Data:MarkDirty(player)
	end
end

-- safe to call from anywhere (a quest must never break gathering)
function Daily.Report(player: Player, event: string, amount: number?)
	-- (🏗️ the server's village project counts the same events)
	if Services and Services.CoopService then
		pcall(Services.CoopService.Contribute, Services.CoopService, player, event, amount)
	end
	local ok, err = pcall(Daily.Event, Daily, player, event, amount)
	if not ok then
		warn("[Daily] " .. tostring(err))
	end
end

function Daily:Init(services)
	Services = services
	Data = services.DataService
end

function Daily:Start()
	Net:OnRequest("ClaimDaily", 1, function(player)
		return self:Claim(player)
	end)
	-- the 🚀 offer was shown (counted so it doesn't nag)
	Net:On("OfferSeen", 5, function(player)
		local data = Data:Get(player)
		if data then
			data.Flags.StarterOffers = (tonumber(data.Flags.StarterOffers) or 0) + 1
			Data:MarkDirty(player)
		end
	end)
	Data:OnLoaded(function(player)
		self:Quests(player) -- (today's quests are ready when the panel opens)
	end)
	-- a new day while you're playing: fresh quests
	task.spawn(function()
		local day = self:Today()
		while true do
			task.wait(30)
			if self:Today() ~= day then
				day = self:Today()
				for _, player in Data:LoadedPlayers() do
					pcall(self.Quests, self, player)
				end
			end
		end
	end)
end

return Daily
