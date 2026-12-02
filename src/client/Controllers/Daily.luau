--[[
	Daily: when to show the 🎁 daily panel and the 🚀 Starter Pack offer
	without getting in the way.

	  🎁  today's gift is waiting -> open the panel once, a few seconds after
	      you join (not during the tutorial, not at night, not over another
	      panel)
	  🚀  after Config.Daily.OfferAfterNights nights, by day, at most
	      OfferTimes times ever (the server counts), only if it can be bought
	  ✅  a daily quest done -> a little fanfare (the server sends the toast)
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local State = require(Client.State)
local Lib = require(Client.UI.Lib)
local Panels = require(Client.UI.Panels)
local HUD = require(Client.Controllers.HUD)

local T = Lib.T
local player = Players.LocalPlayer
local DAILY = Config.Daily

local function today(): number
	return math.floor(workspace:GetServerTimeNow() / 86400)
end

local function calm(data): boolean
	local phase = workspace:GetAttribute("Phase")
	return Panels.Current == nil
		and not State.Building
		and phase ~= "Night"
		and phase ~= "Dusk"
		and data.Tutorial ~= nil
		and data.Tutorial.Done == true
end

local canTest = false
task.spawn(function()
	canTest = Util.CanTest(Config, player)
end)

local joinedAt = os.clock()
local giftShown = false
local offerShown = false

task.spawn(function()
	while true do
		task.wait(3)
		local data = State.Data
		if data and calm(data) then
			local daily = data.Daily
			if not giftShown and daily and daily.Day ~= today() and os.clock() - joinedAt > 5 then
				giftShown = true
				Panels.Open("Daily")
			elseif not offerShown and os.clock() - joinedAt > 120 then
				local def = Config.Products.StarterPack
				local bought = data.Bought and data.Bought.StarterPack
				local shown = tonumber(data.Flags and data.Flags.StarterOffers) or 0
				if
					def
					and not bought
					and (data.Nights or 0) >= DAILY.OfferAfterNights
					and shown < DAILY.OfferTimes
					and (def.Id ~= 0 or canTest)
				then
					offerShown = true
					Net.Fire("OfferSeen")
					Panels.Open("Offer")
				end
			end
		end
	end
end)

Net.On("QuestDone", function(id)
	Lib.PlaySound("Fanfare", 0.6)
	if id == "All" then
		HUD.Banner(T("🏆 All daily quests done!"), T("Come back tomorrow for new ones"), Color3.fromRGB(255, 210, 90), 3)
	end
end)

return {}
