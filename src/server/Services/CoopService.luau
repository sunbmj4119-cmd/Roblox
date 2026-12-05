--[[
	CoopService: 🤝 things the whole server does together.

	  🗿 the Ancient Titan  every Config.Coop.Titan.Every seconds (by day, once
	     someone is level MinLevel) a giant wakes up in the Rocky Hills. Its
	     health grows with the players online. Everyone who did at least
	     MinShare of the damage gets the reward (bigger for a bigger share,
	     +50% for the top fighter). Not beaten in Lasts seconds, or night
	     falls: it goes back to sleep.
	     workspace attributes: TitanAt (Vector3), TitanHP (0..1)

	  🏗️ village projects   one server-wide goal at a time ("together: chop
	     2500 wood"). DailyService.Report forwards every event here. Done:
	     every helper online gets the reward, then the next project starts.
	     workspace attributes: ProjectText, ProjectGoal, ProjectProgress
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Coop = {}
local Services
local Data

local COOP = Config.Coop
local TITAN = COOP.Titan
local GOLD = Color3.fromRGB(255, 220, 90)
local rng = Random.new()

Coop.Titan = nil -- the titan's enemy record while it's awake
Coop.TitanSince = 0
Coop.Project = nil -- { Def, Goal, Progress, Helpers = { [player] = amount } }

local function scaled(items, mult: number)
	local out = {}
	for item, n in items do
		out[item] = math.max(1, math.floor(n * mult))
	end
	return out
end

local function online()
	local list = {}
	for _, player in Data:LoadedPlayers() do
		table.insert(list, player)
	end
	return list
end

---------------------------------------------------------------------------
-- 🗿 the titan
---------------------------------------------------------------------------
local function setTitanAttributes()
	local titan = Coop.Titan
	if titan and not titan.Dead then
		workspace:SetAttribute("TitanAt", titan.Root.Position)
		workspace:SetAttribute("TitanHP", math.clamp(titan.HP / titan.MaxHP, 0, 1))
	else
		workspace:SetAttribute("TitanAt", nil)
		workspace:SetAttribute("TitanHP", nil)
	end
end

-- somewhere open in the Rocky Hills
local function titanSpot(): Vector3?
	local World = Services.WorldService
	local zones = Config.World.Zones
	for _ = 1, 60 do
		local spot = Util.Polar(rng:NextNumber(0, 360), rng:NextNumber(zones[1].Outer + 40, zones[2].Outer - 40))
		if World.IsClear(spot, 14) and not World.Blocked(spot, 6) then
			return World.Ground(spot)
		end
	end
	return nil
end

function Coop:WakeTitan(at: Vector3?): any
	if self.Titan and not self.Titan.Dead then
		return nil
	end
	local players = online()
	if #players == 0 then
		return nil
	end
	local levels = 0
	for _, player in players do
		local data = Data:Get(player)
		levels += data and data.Level or 1
	end
	local average = levels / #players
	local hp = (TITAN.BaseHP + TITAN.HPPerPlayer * #players) * (1 + TITAN.HPPerLevel * (average - 1))
	local spot = at or titanSpot()
	if not spot then
		return nil
	end
	local def = Config.Enemies.Titan
	local record = Services.EnemyService:Spawn("Titan", spot, {
		Mode = "Wild",
		Home = spot,
		HPMult = hp / def.HP,
		DamageMult = 1 + 0.03 * (average - 1),
	})
	if not record then
		return nil
	end
	record.Contrib = {}
	self.Titan = record
	self.TitanSince = os.clock()
	setTitanAttributes()
	Net:Announce("🗿 An Ancient Titan woke up in the Rocky Hills! Beat it together!", GOLD)
	Net:Broadcast("TitanAwake", spot)
	return record
end

-- the titan fell: everyone who helped gets their share
function Coop:TitanDefeated(record)
	if record ~= self.Titan then
		return
	end
	self.Titan = nil
	setTitanAttributes()
	local total = 0
	for _, amount in record.Contrib or {} do
		total += amount
	end
	if total <= 0 then
		return
	end
	-- (the top fighter must still be here)
	local top, topAmount = nil, 0
	for player, amount in record.Contrib do
		if amount > topAmount and Data:Get(player) then
			top, topAmount = player, amount
		end
	end
	local rewarded = 0
	for player, amount in record.Contrib do
		local share = amount / total
		local data = Data:Get(player)
		if data and share >= TITAN.MinShare then
			rewarded += 1
			-- the reward: x(1 + your share), +50% for the top fighter
			-- (one player's trouble must not cost the others their reward)
			local ok, err = pcall(function()
				local mult = (1 + share) * (if player == top then 1 + TITAN.TopBonus else 1)
				Services.InventoryService:Give(player, scaled(TITAN.Reward, mult))
				Services.ProgressionService:AddXP(player, TITAN.XP * mult)
				data.Stats.Titans = (data.Stats.Titans or 0) + 1
				Data:MarkDirty(player)
				Net:Notify(player, "🗿 Titan beaten! You did %d%% of the damage.", GOLD, math.floor(share * 100 + 0.5))
				Services.Analytics:Custom(player, "TitanBeaten", math.floor(share * 100))
			end)
			if not ok then
				warn("[Coop] titan reward: " .. tostring(err))
			end
		end
	end
	if top then
		Net:Announce("🗿 The Titan has fallen! %d heroes share the reward - top fighter: %s", GOLD, rewarded, top.DisplayName)
	end
end

local function titanTick()
	local titan = Coop.Titan
	if titan then
		if titan.Dead or not titan.Model.Parent then
			Coop.Titan = nil
		elseif os.clock() - Coop.TitanSince > TITAN.Lasts or workspace:GetAttribute("Phase") ~= "Day" then
			Services.EnemyService:Remove(titan)
			Coop.Titan = nil
			Net:Announce("🗿 The Titan went back to sleep...", Color3.fromRGB(200, 200, 210))
		end
		setTitanAttributes()
	end
end

---------------------------------------------------------------------------
-- 🏗️ village projects
---------------------------------------------------------------------------
local function setProjectAttributes()
	local project = Coop.Project
	workspace:SetAttribute("ProjectText", if project then project.Def.Text else nil)
	workspace:SetAttribute("ProjectGoal", if project then project.Goal else nil)
	workspace:SetAttribute("ProjectProgress", if project then project.Progress else nil)
end

function Coop:StartProject(id: string?)
	local list = COOP.Projects
	local def = list[rng:NextInteger(1, #list)]
	for _, entry in list do
		if entry.Id == id then
			def = entry
		end
	end
	local players = math.max(1, #online())
	self.Project = {
		Def = def,
		Goal = math.floor(def.Goal * (1 + COOP.ProjectPerPlayer * (players - 1))),
		Progress = 0,
		Helpers = {},
	}
	setProjectAttributes()
	return self.Project
end

local function finishProject()
	local project = Coop.Project
	if not project then
		return
	end
	Coop.Project = nil
	setProjectAttributes()
	-- (the next one is booked first: a reward error can't stop the projects)
	task.delay(COOP.ProjectBreak, function()
		if not Coop.Project then
			Coop:StartProject()
		end
	end)
	-- a real helper did at least MinShare of the goal (no last-second freebies)
	local need = math.max(1, math.floor(project.Goal * COOP.ProjectMinShare))
	local helpers = 0
	for player, amount in project.Helpers do
		local data = Data:Get(player)
		if data and amount >= need and player.Parent then
			helpers += 1
			local ok, err = pcall(function()
				local mult = 1 + (data.Level or 1) * 0.05
				Services.InventoryService:Give(player, scaled(COOP.ProjectReward, mult))
				Services.ProgressionService:AddXP(player, COOP.ProjectXP)
				data.Stats.Projects = (data.Stats.Projects or 0) + 1
				Data:MarkDirty(player)
			end)
			if not ok then
				warn("[Coop] project reward: " .. tostring(err))
			end
		end
	end
	Net:Announce("🏗️ Village project done! %d helpers got a reward.", GOLD, helpers)
	Net:Broadcast("ProjectDone", project.Def.Id)
end

-- something happened (same events as the daily quests)
function Coop:Contribute(player: Player, event: string, amount: number?)
	local project = self.Project
	if not project or project.Def.Event ~= event then
		return
	end
	local n = math.max(0, amount or 1)
	local before = project.Progress
	project.Progress = math.min(project.Goal, project.Progress + n)
	project.Helpers[player] = (project.Helpers[player] or 0) + n
	-- a toast at every quarter
	local quarter = math.floor(project.Progress / project.Goal * 4)
	if quarter > math.floor(before / project.Goal * 4) and quarter < 4 then
		Net:Announce("🏗️ Village project %d%% done!", GOLD, quarter * 25)
	end
	workspace:SetAttribute("ProjectProgress", project.Progress)
	if project.Progress >= project.Goal then
		finishProject()
	end
end

---------------------------------------------------------------------------
function Coop:Init(services)
	Services = services
	Data = services.DataService
end

function Coop:Start()
	self:StartProject()
	Players.PlayerRemoving:Connect(function(player)
		if self.Project then
			self.Project.Helpers[player] = nil
		end
	end)
	task.spawn(function()
		local nextTitan = os.clock() + TITAN.FirstAfter
		while true do
			task.wait(2)
			pcall(titanTick)
			local ends = tonumber(workspace:GetAttribute("PhaseEnds")) or 0
			local dayLeft = ends - workspace:GetServerTimeNow()
			if os.clock() >= nextTitan and workspace:GetAttribute("Phase") == "Day" and dayLeft >= TITAN.MinDayLeft and not self.Titan then
				local ready = false
				for _, player in online() do
					local data = Data:Get(player)
					if data and (data.Level or 1) >= TITAN.MinLevel then
						ready = true
					end
				end
				if ready then
					local ok = pcall(self.WakeTitan, self)
					if ok then
						nextTitan = os.clock() + TITAN.Every
					end
				end
			end
		end
	end)
end

return Coop
