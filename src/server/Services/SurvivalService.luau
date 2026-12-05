--[[
	SurvivalService: ❤️ health, 🍖 hunger, 💧 thirst, buffs, upgrades, death.

	  * hunger / thirst slowly drop; at 0 you lose health (gently)
	  * health comes back after a few calm seconds (faster at home)
	  * eat / drink from your bag (food: Config.Items[].Hunger / Thirst / Buff)
	  * ⬆️ upgrades: max health and move speed (Config.Upgrades)
	  * falling in the wild drops a share of your materials in a bag; you come
	    back at your bed (or by your hearth)
	  * walking near a place discovers it
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Survival = {}
local Services
local Data

local PLAYER = Config.Player
local MATERIALS = { "Wood", "Stone", "Iron", "Gold", "Diamond", "Leather" }
local starveAt = {} -- [player] = os.clock()
local syncAt = {} -- [player] = os.clock() (hunger / thirst sync every few seconds)

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- max health + speed from upgrades, armor, buffs
function Survival:ApplyStats(player: Player)
	local data = Data:Get(player)
	local humanoid = humanoidOf(player)
	if not data or not humanoid then
		return
	end
	local max = Util.MaxHealth(Config, data)
	if math.abs(humanoid.MaxHealth - max) > 0.5 then
		local ratio = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
		humanoid.MaxHealth = max
		humanoid.Health = math.clamp(max * ratio, 1, max)
	end
	humanoid.WalkSpeed = Util.WalkSpeed(Config, data)
end

function Survival:Eat(player: Player, id: string): boolean
	local data = Data:Get(player)
	local def = type(id) == "string" and Config.Items[id]
	if not data or not def or def.Kind ~= "Food" then
		return false
	end
	if not Services.InventoryService:Take(player, id, 1) then
		return false
	end
	data.Hunger = math.min(PLAYER.Hunger, data.Hunger + (def.Hunger or 0))
	data.Thirst = math.min(PLAYER.Thirst, data.Thirst + (def.Thirst or 0))
	if def.Buff and Config.Buffs[def.Buff] then
		data.Buffs[def.Buff] = Config.Buffs[def.Buff].Seconds
		Net:Notify(player, "%s %s!", Color3.fromRGB(255, 200, 120), Config.Buffs[def.Buff].Icon, Config.Buffs[def.Buff].Name)
	end
	Data:MarkDirty(player)
	Net:Send(player, "Ate", id)
	if def.Thirst and not def.Hunger then
		Services.ProgressionService:Tutorial(player, "Drink", 1)
	else
		Services.ProgressionService:Tutorial(player, "Eat", 1)
	end
	return true
end

-- ⬆️ "Health" / "Speed"
function Survival:Upgrade(player: Player, key: string): (boolean, string?, any)
	local data = Data:Get(player)
	if not data or not Config.Upgrades[key] then
		return false, "Unknown upgrade."
	end
	local step = Util.NextUpgrade(Config, data, key)
	if not step then
		return false, "Already maxed out!"
	end
	if not Util.LevelOk(data, step.Level) then
		return false, "Reach level %d first!", step.Level
	end
	if not Services.InventoryService:Pay(player, step.Cost) then
		return false, "Not enough materials!"
	end
	data.Upgrades[key] = (data.Upgrades[key] or 0) + 1
	Data:MarkDirty(player)
	self:ApplyStats(player)
	Services.ProgressionService:AddXP(player, 20 * data.Upgrades[key])
	Net:Send(player, "Upgraded", key, data.Upgrades[key])
	return true, nil
end

-- 🏛️ the ruins statue: a blessing once every 20 minutes
function Survival:Bless(player: Player, buffId: string, poiId: string)
	local data = Data:Get(player)
	local buff = Config.Buffs[buffId]
	if not data or not buff then
		return
	end
	local key = "Bless_" .. poiId
	local last = data.Chests[key] or 0
	if os.time() - last < 1200 then
		Net:Notify(player, "🏛️ The statue is resting - come back later.", Color3.fromRGB(200, 200, 210))
		return
	end
	data.Chests[key] = os.time()
	data.Buffs[buffId] = buff.Seconds
	Services.ResourceService:Discover(player, poiId)
	Net:Notify(player, "%s %s! (%s)", Color3.fromRGB(255, 220, 120), buff.Icon, buff.Name, Util.FormatTime(buff.Seconds))
	Data:MarkDirty(player)
end

---------------------------------------------------------------------------
-- dying and coming back
---------------------------------------------------------------------------
local function onDied(player: Player)
	local data = Data:Get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not data or not root then
		return
	end
	data.Stats.Deaths += 1
	local position = root.Position
	-- 🎒 out in the wild you drop some of what you carry
	if not Services.BaseService:InOwnBase(player, position) and Util.ZoneAt(Config, position) > 0 then
		local dropped = {}
		for _, id in MATERIALS do
			local n = math.floor(Util.Count(data, id) * PLAYER.DeathDrop)
			if n > 0 then
				data.Items[id] -= n
				dropped[id] = n
			end
		end
		if next(dropped) then
			Services.ResourceService:DropBag(player, position, dropped)
			Net:Notify(player, "🎒 You dropped some materials - get them back within 3 minutes!", Color3.fromRGB(255, 170, 90))
		end
	end
	-- (a little food so you don't starve right away)
	data.Hunger = math.max(data.Hunger, 30)
	data.Thirst = math.max(data.Thirst, 30)
	Data:MarkDirty(player)
	Net:Send(player, "Died")
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		pcall(onDied, player)
	end)
	-- come back at home (bed / hearth)
	task.defer(function()
		local spawn = Services.BaseService:SpawnCFrame(player)
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if spawn and root and character.Parent then
			character:PivotTo(spawn)
		end
		local field = Instance.new("ForceField")
		field.Visible = true
		field.Parent = character
		task.delay(4, function()
			field:Destroy()
		end)
		Survival:ApplyStats(player)
	end)
end

---------------------------------------------------------------------------
local autoEatAt = {} -- [player] = os.clock() of the next allowed auto-eat
local function tick(player: Player, dt: number)
	local data = Data:Get(player)
	local humanoid = humanoidOf(player)
	if not data then
		return
	end
	data.Stats.PlaySeconds += dt
	-- hunger / thirst (slower while the tutorial teaches the basics)
	local soft = if data.Tutorial.Done then 1 else 0.5
	data.Hunger = math.max(0, data.Hunger - PLAYER.HungerPerSecond * dt * soft)
	data.Thirst = math.max(0, data.Thirst - PLAYER.ThirstPerSecond * dt * soft)
	-- 🍖 auto-eat (setting): something to eat / drink before it gets bad
	local clock0 = os.clock()
	if data.Settings.AutoEat ~= false and clock0 >= (autoEatAt[player] or 0) then
		local need = if data.Thirst < PLAYER.AutoEatBelow then "Thirst" elseif data.Hunger < PLAYER.AutoEatBelow then "Hunger" else nil
		if need then
			local best, bestValue = nil, 0
			for id, def in Config.Items do
				if def.Kind == "Food" and (def[need] or 0) > bestValue and Util.Count(data, id) > 0 then
					best, bestValue = id, def[need]
				end
			end
			if best then
				autoEatAt[player] = clock0 + 2.5
				Survival:Eat(player, best)
			end
		end
	end
	-- buffs count down
	for id, left in data.Buffs do
		left -= dt
		data.Buffs[id] = if left > 0 then left else nil
	end
	if humanoid and humanoid.Health > 0 then
		local clock = os.clock()
		if (data.Hunger <= 0 or data.Thirst <= 0) and clock >= (starveAt[player] or 0) then
			starveAt[player] = clock + PLAYER.StarveEvery
			humanoid:TakeDamage(PLAYER.StarveDamage)
			Net:Send(player, "Starving", data.Hunger <= 0, data.Thirst <= 0)
		end
		local calm = clock - Services.CombatService:LastHurt(player) >= PLAYER.RegenDelay
		if calm and humanoid.Health < humanoid.MaxHealth and data.Hunger > 0 and data.Thirst > 0 then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local home = root and Services.BaseService:InOwnBase(player, root.Position)
			local regen = if home then PLAYER.HomeRegen else PLAYER.Regen
			if home and Services.VillagerService then
				regen += Services.VillagerService:HomeRegen(player)
			end
			if home then
				regen += Util.Comfort(Config, data) * Config.Comfort.RegenPer -- (✨ a cozy home)
			end
			if (data.Buffs.Regen or 0) > 0 then
				regen += Config.Buffs.Regen.Regen
			end
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + regen * dt)
		end
		-- 🗺️ walking up to a place discovers it
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		-- 🔥 lava pools in the Ember Wastes burn
		if root then
			for _, pool in Services.WorldService.LavaPools or {} do
				if
					Util.FlatDistance(pool.Position, root.Position) < pool.Radius - 0.5
					and root.Position.Y - (pool.Y or root.Position.Y) < 6
				then
					Services.CombatService:DamagePlayer(player, Config.Player.LavaDamage * dt, "Lava")
					break
				end
			end
		end
		if root then
			for id, poi in Services.WorldService.POIs do
				if not data.Discovered[id] and Util.FlatDistance(poi.Position, root.Position) < 40 then
					Services.ResourceService:Discover(player, id)
				end
			end
			player:SetAttribute("Zone", Util.ZoneAt(Config, root.Position))
			local _, waterDistance = Services.WorldService:NearestWater(root.Position)
			player:SetAttribute("NearWater", waterDistance <= PLAYER.ReachWater)
			player:SetAttribute("AtHome", Services.BaseService:InOwnBase(player, root.Position))
		end
	end
	if os.clock() >= (syncAt[player] or 0) then
		syncAt[player] = os.clock() + 3
		Data:MarkDirty(player)
	end
end

function Survival:Init(services)
	Services = services
	Data = services.DataService
end

function Survival:Start()
	Players.RespawnTime = PLAYER.RespawnSeconds
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		starveAt[player] = nil
		syncAt[player] = nil
	end)
	-- derived numbers the client shows
	Data.BuildDerived = function(player)
		local data = Data:Get(player)
		return {
			MaxHealth = Util.MaxHealth(Config, data),
			Speed = Util.WalkSpeed(Config, data),
			XPNeed = Util.XPForLevel(Config, data.Level),
		}
	end
	task.spawn(function()
		while true do
			local dt = task.wait(1)
			for _, player in Data:LoadedPlayers() do
				local ok, err = pcall(tick, player, dt)
				if not ok then
					warn("[Survival] tick: " .. tostring(err))
				end
			end
		end
	end)
	Net:OnRequest("Eat", 0.25, function(player, id)
		return self:Eat(player, id)
	end)
	Net:OnRequest("Upgrade", 0.4, function(player, key)
		local ok, message, arg = self:Upgrade(player, key)
		if not ok and message then
			Net:Notify(player, message, Color3.fromRGB(255, 110, 110), arg)
		end
		return ok
	end)
end

return Survival
