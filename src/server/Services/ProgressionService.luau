--[[
	ProgressionService: ⭐ levels (XP from everything you do) and the 🎓
	first-day tutorial (Config.Tutorial.Steps, one step at a time).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Progression = {}
local Services
local Data

function Progression:AddXP(player: Player, amount: number)
	local data = Data:Get(player)
	if not data or amount <= 0 then
		return
	end
	if Util.HasPass(data, "VIP") then
		amount *= 1.1
	end
	-- ✨ a cozy home: +0.5% XP per comfort point
	amount *= 1 + Util.Comfort(Config, data) * Config.Comfort.XPPer
	data.XP += math.floor(amount)
	local leveled = false
	while data.Level < Config.Levels.Max and data.XP >= Util.XPForLevel(Config, data.Level) do
		data.XP -= Util.XPForLevel(Config, data.Level)
		data.Level += 1
		leveled = true
		Services.InventoryService:Give(player, Config.Levels.Rewards, data.Level, true)
		Net:Send(player, "LevelUp", data.Level)
		Net:Notify(player, "⭐ Level %d! New recipes may be open.", Color3.fromRGB(255, 220, 90), data.Level)
		Services.Analytics:Custom(player, "LevelUp", data.Level)
	end
	if data.Level >= Config.Levels.Max then
		data.XP = math.min(data.XP, Util.XPForLevel(Config, data.Level))
	end
	if leveled then
		player:SetAttribute("Level", data.Level)
	end
	Data:MarkDirty(player)
end

-- something happened that a tutorial step may be waiting for
function Progression:Tutorial(player: Player, id: string, amount: number?)
	local data = Data:Get(player)
	local tutorial = data and data.Tutorial
	if not tutorial or tutorial.Done then
		return
	end
	local step = Config.Tutorial.Steps[tutorial.Step]
	if not step or step.Id ~= id then
		return
	end
	tutorial.Progress += amount or 1
	if tutorial.Progress >= step.Target then
		Services.InventoryService:Give(player, step.Reward or {})
		tutorial.Step += 1
		tutorial.Progress = 0
		Net:Send(player, "TutorialStep", tutorial.Step)
		Services.Analytics:Funnel(player, tutorial.Step, step.Id)
		if tutorial.Step > #Config.Tutorial.Steps then
			tutorial.Done = true
			Net:Notify(player, "🎓 You know everything now - survive as many nights as you can!", Color3.fromRGB(120, 255, 160))
		end
		self:AddXP(player, Config.Tutorial.XP)
	end
	Data:MarkDirty(player)
end

-- tutorial steps that count what you already have (wood / stone you carry)
function Progression:CheckHoldings(player: Player)
	local data = Data:Get(player)
	local tutorial = data and data.Tutorial
	if not tutorial or tutorial.Done then
		return
	end
	local step = Config.Tutorial.Steps[tutorial.Step]
	if step and (step.Id == "Wood" or step.Id == "Stone") then
		local have = Util.Count(data, step.Id)
		if have >= step.Target then
			tutorial.Progress = step.Target - 1
			self:Tutorial(player, step.Id, 1)
		end
	end
end

-- 🏆 claim the next tier of an achievement you've reached
function Progression:ClaimAchievement(player: Player, id: string): (boolean, string?)
	local data = Data:Get(player)
	local def = nil
	for _, entry in Config.Achievements do
		if entry.Id == id then
			def = entry
		end
	end
	if not data or not def then
		return false, "You can't claim that."
	end
	data.Achieved = data.Achieved or {}
	local claimed = tonumber(data.Achieved[id]) or 0
	local goal = def.Tiers[claimed + 1]
	if not goal then
		return false, "Already maxed out!"
	end
	if Util.AchievementValue(data, def.Stat, Config) < goal then
		return false, "Not done yet!"
	end
	data.Achieved[id] = claimed + 1
	local items, xp = Util.AchievementReward(Config, claimed + 1)
	Services.InventoryService:Give(player, items)
	self:AddXP(player, xp)
	Net:Notify(player, "🏆 %s %s - tier %d!", Color3.fromRGB(255, 220, 90), def.Icon, Net:L(player, def.Name), claimed + 1)
	Net:Send(player, "Trophy", id, claimed + 1)
	Services.Analytics:Custom(player, "Achievement_" .. id, claimed + 1)
	if Services.BaseService then
		Services.BaseService:RefreshSign(player)
	end
	Data:MarkDirty(player)
	return true
end

function Progression:Init(services)
	Services = services
	Data = services.DataService
end

function Progression:Start()
	Data:OnLoaded(function(player, data)
		player:SetAttribute("Level", data.Level)
		player:SetAttribute("Lang", data.Settings.Lang or "auto")
	end)
	-- ⚙️ settings
	Net:On("SetLanguage", 1, function(player, lang)
		local data = Data:Get(player)
		if data and (lang == "auto" or lang == "ko" or lang == "en") then
			data.Settings.Lang = lang
			player:SetAttribute("Lang", lang)
			Data:MarkDirty(player)
			Data:Save(player)
		end
	end)
	Net:On("SetAudio", 0.5, function(player, sfx, music)
		local data = Data:Get(player)
		if data then
			data.Settings.Sfx = sfx == true
			data.Settings.Music = music == true
			Data:MarkDirty(player)
		end
	end)
	-- 📌 the recipe / building you track on screen (an item or structure id, "" = none)
	Net:On("SetPin", 0.3, function(player, id)
		local data = Data:Get(player)
		if not data or type(id) ~= "string" then
			return
		end
		if id == "" or (Config.Items[id] and Config.Items[id].Craft) or Config.Structures[id] then
			data.Settings.Pin = id
			Data:MarkDirty(player)
		end
	end)
	Net:On("SetAutoEat", 0.5, function(player, on)
		local data = Data:Get(player)
		if data then
			data.Settings.AutoEat = on == true
			Data:MarkDirty(player)
		end
	end)
	-- (skip the tutorial: a button on the tutorial card)
	Net:OnRequest("ClaimAchievement", 0.2, function(player, id)
		local ok, message = self:ClaimAchievement(player, id)
		if not ok and message then
			Net:Notify(player, message, Color3.fromRGB(255, 110, 110))
		end
		return ok
	end)
	Net:On("SkipTutorial", 2, function(player)
		local data = Data:Get(player)
		if data and not data.Tutorial.Done then
			data.Tutorial.Done = true
			data.Tutorial.Step = #Config.Tutorial.Steps + 1
			Data:MarkDirty(player)
		end
	end)
end

return Progression
