--[[
	Client entry point: wires state sync and loads every controller.
]]
local Client = script.Parent

local Net = require(Client:WaitForChild("Net"))
local State = require(Client:WaitForChild("State"))

Net.On("Data", function(payload)
	State.Set(payload)
end)

-- language: saved preference (Settings) or the player's Roblox language
local Players = game:GetService("Players")
local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lang = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Lang"))
local player = Players.LocalPlayer
local deadline = os.clock() + 15 -- (a session-lock retry after a rejoin can take a while)
while player:GetAttribute("Lang") == nil and os.clock() < deadline do
	task.wait(0.1)
end
local forced = player:GetAttribute("Lang")
if forced == "ko" or forced == "en" then
	Lang.SetLocale(forced)
else
	local ok, locale = pcall(function()
		return LocalizationService.RobloxLocaleId
	end)
	Lang.SetLocale(if ok then locale else player.LocaleId)
end

-- our own buttons replace the default tool bar
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local UI = Client:WaitForChild("UI")
local Controllers = Client:WaitForChild("Controllers")

local Panels = require(UI:WaitForChild("Panels"))
local HUD = require(Controllers:WaitForChild("HUD"))
Panels.Provide("HUD", HUD)
local Guide = require(Controllers:WaitForChild("Guide"))
Panels.Provide("Guide", Guide)
local Build = require(Controllers:WaitForChild("Build"))
Panels.Provide("Build", Build)
require(Controllers:WaitForChild("Action"))
require(Controllers:WaitForChild("Hotbar"))
require(Controllers:WaitForChild("Effects"))
require(Controllers:WaitForChild("WorldFX"))
require(Controllers:WaitForChild("Ambience"))
require(Controllers:WaitForChild("Mood"))
require(Controllers:WaitForChild("Machines"))
require(Controllers:WaitForChild("Daily"))
Panels.Provide("DevTools", require(Controllers:WaitForChild("DevTools")))

Net.On("OpenPanel", function(name, arg)
	if type(name) == "string" then
		Panels.Open(name, arg)
	end
end)

-- ask for a fresh snapshot in case the first one arrived before we listened
Net.Fire("Sync")
task.delay(3, function()
	if not State.Ready() then
		Net.Fire("Sync")
	end
end)
