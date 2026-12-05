--[[
	Ambience: music for every moment, and the big zone titles.

	  boss on your base > night > dusk > at home > out in the wild
	  walking into a new ring of the map shows its name ("⛰️ Rocky Hills")
	  and how dangerous it is.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Client = script.Parent.Parent
local Net = require(Client.Net)
local Lib = require(Client.UI.Lib)
local Root = require(Client.UI.Root)
local State = require(Client.State)

local T = Lib.T
local player = Players.LocalPlayer
local MUSIC = Config.Music

---------------------------------------------------------------------------
-- music: two players that crossfade
---------------------------------------------------------------------------
local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "Music"
musicGroup.Volume = 1
musicGroup.Parent = SoundService
local tracks = {}
for i = 1, 2 do
	local sound = Instance.new("Sound")
	sound.Name = "BGM" .. i
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = musicGroup
	sound.Parent = musicGroup
	tracks[i] = sound
end
local active = 1
local currentTrack = ""
local duckUntil = 0

local function targetVolume(): number
	if Lib.MusicOff then
		return 0
	end
	local volume = MUSIC.Volume or 0.3
	if os.clock() < duckUntil then
		volume *= 0.25
	end
	return volume
end

local function playTrack(id: string)
	if id == currentTrack then
		return
	end
	currentTrack = id
	local old = tracks[active]
	active = 3 - active
	local nextSound = tracks[active]
	TweenService:Create(old, TweenInfo.new(1.2), { Volume = 0 }):Play()
	task.delay(1.3, function()
		if tracks[active] ~= old then
			old:Stop()
		end
	end)
	if id == "" then
		return
	end
	nextSound.SoundId = id
	nextSound.TimePosition = 0
	nextSound.Volume = 0
	nextSound:Play()
	TweenService:Create(nextSound, TweenInfo.new(1.5), { Volume = targetVolume() }):Play()
end

Lib.DuckMusic = function(seconds: number)
	duckUntil = math.max(duckUntil, os.clock() + seconds)
	TweenService:Create(tracks[active], TweenInfo.new(0.25), { Volume = targetVolume() }):Play()
	task.delay(seconds + 0.05, function()
		if os.clock() >= duckUntil then
			TweenService:Create(tracks[active], TweenInfo.new(1), { Volume = targetVolume() }):Play()
		end
	end)
end

function Lib.SetMusic(on: boolean)
	Lib.MusicOff = not on
	TweenService:Create(tracks[active], TweenInfo.new(0.5), { Volume = targetVolume() }):Play()
end

local appliedSettings = false
State.OnChanged(function()
	local settings = State.Data and State.Data.Settings
	if settings and not appliedSettings then
		appliedSettings = true
		Lib.Muted = settings.Sfx == false
		Lib.SetMusic(settings.Music ~= false)
	end
end)

local bossNight = false
Net.On("RaidStart", function(_count, boss)
	bossNight = boss == true
end)
for _, kind in { "RaidWon", "RaidLost" } do
	Net.On(kind, function()
		bossNight = false
	end)
end

local function myRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- 🗿 the titan is close: its music
local function nearTitan(): boolean
	local at = workspace:GetAttribute("TitanAt")
	local root = myRoot()
	return typeof(at) == "Vector3" and root ~= nil and (root.Position - at).Magnitude < 260
end

local function pick(): string
	local phase = workspace:GetAttribute("Phase")
	if phase == "Night" then
		if bossNight then
			return MUSIC.Boss
		end
		-- (no raiders for you yet: a calmer night)
		return if Util.RaidEligible(Config, State.Data) then MUSIC.Night else MUSIC.Calm
	elseif nearTitan() then
		return MUSIC.Titan
	elseif phase == "Dusk" then
		return MUSIC.Dusk
	elseif player:GetAttribute("Zone") == 5 then
		return MUSIC.Ember
	elseif player:GetAttribute("AtHome") == true then
		return MUSIC.Home
	end
	return MUSIC.Day
end

---------------------------------------------------------------------------
-- ambient loops under the music (birds, crickets, the fire at home, lava)
---------------------------------------------------------------------------
local ambientGroup = Instance.new("SoundGroup")
ambientGroup.Name = "Ambient"
ambientGroup.Volume = 1
ambientGroup.Parent = SoundService
local ambient = {}
for i = 1, 2 do
	local sound = Instance.new("Sound")
	sound.Name = "Ambient" .. i
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = ambientGroup
	sound.Parent = ambientGroup
	ambient[i] = sound
end
local ambientActive = 1
local ambientKey = ""

local function pickAmbient(): string
	local phase = workspace:GetAttribute("Phase")
	if player:GetAttribute("Zone") == 5 then
		return "Ember"
	elseif player:GetAttribute("AtHome") == true and phase ~= "Night" then
		return "Home"
	elseif phase == "Night" or phase == "Dusk" then
		return "Night"
	end
	return "Day"
end

local function playAmbient(key: string)
	if key == ambientKey then
		return
	end
	ambientKey = key
	local def = Config.AmbientLoops[key]
	local old = ambient[ambientActive]
	ambientActive = 3 - ambientActive
	local nextSound = ambient[ambientActive]
	TweenService:Create(old, TweenInfo.new(2), { Volume = 0 }):Play()
	task.delay(2.1, function()
		if ambient[ambientActive] ~= old then
			old:Stop()
		end
	end)
	if not def or Lib.Muted then
		return
	end
	nextSound.SoundId = def.Id
	nextSound.PlaybackSpeed = def.Pitch or 1
	nextSound.Volume = 0
	nextSound:Play()
	TweenService:Create(nextSound, TweenInfo.new(2.5), { Volume = def.Volume or 0.25 }):Play()
end

---------------------------------------------------------------------------
-- zone titles
---------------------------------------------------------------------------
local cluster = Root.Cluster("ZoneTitle", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.3), UDim2.fromOffset(640, 110))
local title = Lib.Text({ Text = "", Size = UDim2.new(1, 0, 0, 64), MaxTextSize = 56, Visible = false, Parent = cluster })
local sub = Lib.Text({
	Text = "",
	Font = Lib.BodyFont,
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.fromOffset(0, 66),
	MaxTextSize = 22,
	Visible = false,
	Parent = cluster,
})
local DANGER = {
	[0] = "Safe - no raiders here",
	"Easy: rabbits and boars",
	"Careful: wolves and deer - iron ore",
	"Dangerous: bandit camps - gold ore",
	"Deadly: ice bears, elite bandits - diamonds!",
	"Inferno: lava hounds, magma golems - obsidian! Don't step in the lava.",
}
local titleToken = 0
local function showZone(zone: number)
	local def = Config.World.Zones[zone]
	if not def then
		return
	end
	titleToken += 1
	local token = titleToken
	title.Text = def.Icon .. " " .. T(def.Name)
	title.TextColor3 = def.Color
	sub.Text = T(DANGER[zone] or "")
	for _, label in { title, sub } do
		label.TextTransparency = 0
		label.Visible = true
	end
	Lib.Pop(title)
	task.delay(2.2, function()
		if token ~= titleToken then
			return
		end
		for _, label in { title, sub } do
			TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
		task.wait(0.65)
		if token == titleToken then
			title.Visible = false
			sub.Visible = false
		end
	end)
end

local lastZone = nil
player:GetAttributeChangedSignal("Zone"):Connect(function()
	local zone = player:GetAttribute("Zone")
	if typeof(zone) == "number" and zone ~= lastZone then
		local deeper = lastZone ~= nil and zone > lastZone
		lastZone = zone
		if deeper or zone == 0 then
			showZone(zone)
		end
	end
end)

task.spawn(function()
	while true do
		pcall(playTrack, pick())
		pcall(playAmbient, if Lib.Muted then "" else pickAmbient())
		task.wait(1)
	end
end)

return {}
