--[[
	LeaderboardService: 🌙 the "most nights survived" board in the village
	plaza (a global OrderedDataStore, top 10). Players in this server are
	always shown with their live best, even if the DataStore is down.
	The game owner's score is left off while Config.OwnerTestMode is on
	(DEV buttons can skip nights).
]]
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Leaderboard = {}
local Services
local Data
local World

local STORE_NAME = "NightRaid_BestNight_v1"
local REFRESH = 120
local ROWS = 10

local store = nil
local submitted = {} -- [userId] = best already written
local names = {} -- [userId] = display name
local rows = {} -- the board's TextLabels
local globalTop = {} -- { { UserId, Best } }

local function excluded(player: Player): boolean
	return Config.OwnerTestMode == true and Util.IsOwner(player)
end

function Leaderboard:Submit(player: Player)
	local data = Data:Get(player)
	if not data or excluded(player) or not store then
		return
	end
	local best = data.BestNight or 0
	if best <= (submitted[player.UserId] or 0) then
		return
	end
	submitted[player.UserId] = best
	names[player.UserId] = player.DisplayName
	task.spawn(function()
		local ok, err = pcall(store.SetAsync, store, tostring(player.UserId), best)
		if not ok then
			warn("[Leaderboard] save failed: " .. tostring(err))
		end
	end)
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		names[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	names[userId] = if ok and name then name else "?"
	return names[userId]
end

-- global top + everyone here, best first
function Leaderboard:Entries(): { { UserId: number, Name: string, Best: number } }
	local best = {}
	for _, entry in globalTop do
		best[entry.UserId] = math.max(best[entry.UserId] or 0, entry.Best)
	end
	for _, player in Data:LoadedPlayers() do
		local data = Data:Get(player)
		if data and typeof(player) == "Instance" and not excluded(player) and (data.BestNight or 0) > 0 then
			best[player.UserId] = math.max(best[player.UserId] or 0, data.BestNight)
			names[player.UserId] = player.DisplayName
		end
	end
	local list = {}
	for userId, nights in best do
		table.insert(list, { UserId = userId, Best = nights })
	end
	table.sort(list, function(a, b)
		if a.Best ~= b.Best then
			return a.Best > b.Best
		end
		return a.UserId < b.UserId
	end)
	local out = {}
	for i = 1, math.min(ROWS, #list) do
		local entry = list[i]
		table.insert(out, { UserId = entry.UserId, Name = nameOf(entry.UserId), Best = entry.Best })
	end
	return out
end

local function render()
	local entries = Leaderboard:Entries()
	for i, label in rows do
		local entry = entries[i]
		if entry then
			World.SetText(label, "%d. %s  -  🌙 %d", i, entry.Name, entry.Best)
		else
			World.SetText(label, "%d. -", i)
		end
	end
end

local function fetch()
	if not store then
		return
	end
	local ok, pages = pcall(store.GetSortedAsync, store, false, ROWS)
	if not ok or not pages then
		return
	end
	local okPage, page = pcall(pages.GetCurrentPage, pages)
	if not okPage or type(page) ~= "table" then
		return
	end
	local top = {}
	for _, item in page do
		local userId = tonumber(item.key)
		if userId and type(item.value) == "number" then
			table.insert(top, { UserId = userId, Best = item.value })
		end
	end
	globalTop = top
end

local function buildBoard()
	local plaza = World:Folder("Plaza")
	local board = World.NewPart({
		Name = "NightsBoard",
		Size = Vector3.new(11, 8, 0.6),
		CFrame = CFrame.new(16, 5, 34) * CFrame.Angles(0, math.rad(25), 0),
		Color = Color3.fromRGB(35, 30, 45),
		Material = Enum.Material.Wood,
	}, plaza)
	for _, x in { -5.2, 5.2 } do
		World.NewPart({
			Name = "Post",
			Size = Vector3.new(0.6, 9, 0.6),
			CFrame = board.CFrame * CFrame.new(x, -0.5, 0.4),
			Color = Color3.fromRGB(90, 65, 40),
			Material = Enum.Material.Wood,
		}, plaza)
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = gui
	local function line(order: number, height: number, color: Color3): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(0.94, 0, 0, height)
		label.LayoutOrder = order
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = color
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = ""
		label.Parent = gui
		return label
	end
	local title = line(0, 46, Color3.fromRGB(255, 220, 120))
	title.TextXAlignment = Enum.TextXAlignment.Center
	World.SetText(title, "🌙 Most nights survived")
	for i = 1, ROWS do
		rows[i] = line(i, 24, if i <= 3 then Color3.fromRGB(255, 240, 200) else Color3.fromRGB(220, 220, 235))
	end
	gui.Parent = board
	-- a lantern so you can read it at night
	local light = Instance.new("SurfaceLight")
	light.Color = Color3.fromRGB(255, 210, 150)
	light.Range = 10
	light.Angle = 100
	light.Brightness = 0.8
	light.Face = Enum.NormalId.Front
	light.Parent = board
end

function Leaderboard:Init(services)
	Services = services
	Data = services.DataService
	World = services.WorldService
end

function Leaderboard:Start()
	local ok, result = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, STORE_NAME)
	store = if ok then result else nil
	pcall(buildBoard)
	Data:OnLoaded(function(player, data)
		submitted[player.UserId] = data.BestNight or 0
		names[player.UserId] = player.DisplayName
		task.defer(render)
	end)
	Data:OnLeaving(function(player)
		pcall(self.Submit, self, player)
	end)
	task.spawn(function()
		while true do
			pcall(fetch)
			pcall(render)
			task.wait(REFRESH)
		end
	end)
	local _ = Services
end

return Leaderboard
