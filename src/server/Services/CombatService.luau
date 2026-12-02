--[[
	CombatService: ⚔️ you fight back.

	"Attack" (optional target): the nearest enemy you can reach. Close by your
	melee weapon swings, farther away your bow shoots (if you have one).
	Hero's Might (feast / ruins blessing) adds damage, 10% of hits are crits.
	Enemies hurt you through CombatService:DamagePlayer (armor takes a share).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local Net = require(script.Parent.Net)

local Combat = {}
local Services
local Data

local lastAttack = {} -- [player] = os.clock()
local lastHurt = {} -- [player] = os.clock()
local FISTS = { Name = "Fists", Damage = 5, Cooldown = 0.6, Range = 6, Slot = "Melee" }
local CRIT_CHANCE = 0.1
local CRIT_MULT = 1.6

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function Combat:LastHurt(player: Player): number
	return lastHurt[player] or 0
end

-- an enemy hurts you (armor lowers it)
function Combat:DamagePlayer(player: Player, amount: number, source: string?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or amount <= 0 then
		return
	end
	local data = Data:Get(player)
	amount *= 1 - Util.ArmorReduce(Config, data)
	local field = character:FindFirstChildOfClass("ForceField")
	if field then
		return
	end
	humanoid:TakeDamage(amount)
	lastHurt[player] = os.clock()
	Net:Send(player, "Hurt", math.floor(amount + 0.5), source)
end

-- the weapon for a target this far away: def, slot
local function weaponFor(data, distance: number)
	local _, melee = Util.Weapon(Config, data, "Melee")
	melee = melee or FISTS
	if distance <= melee.Range + 2 then
		return melee, "Melee"
	end
	local _, ranged = Util.Weapon(Config, data, "Ranged")
	if ranged and distance <= ranged.Range then
		return ranged, "Ranged"
	end
	return nil, nil
end

-- returns true when a hit landed
function Combat:Attack(player: Player, target: Instance?): boolean
	local data = Data:Get(player)
	local root = rootOf(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not data or not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local enemies = Services.EnemyService
	local record = enemies:FromInstance(target)
	local _, ranged = Util.Weapon(Config, data, "Ranged")
	local maxRange = if ranged then ranged.Range else 12
	if record then
		if Util.FlatDistance(record.Root.Position, root.Position) > maxRange + 4 then
			record = nil
		end
	end
	if not record then
		record = enemies:Nearest(root.Position, maxRange, function(r)
			local calm = r.Def.Passive or (r.Def.Neutral and not enemies:Provoked(r))
			return not calm or Util.FlatDistance(r.Root.Position, root.Position) <= 14
		end)
	end
	if not record then
		return false
	end
	local distance = Util.FlatDistance(record.Root.Position, root.Position)
	local weapon, slot = weaponFor(data, distance)
	if not weapon then
		return false
	end
	local clock = os.clock()
	if clock - (lastAttack[player] or 0) < weapon.Cooldown * 0.8 then
		return false
	end
	lastAttack[player] = clock
	local weaponId = if weapon == FISTS then nil else Util.Weapon(Config, data, slot)
	local damage = Util.WeaponDamage(Config, data, weaponId, weapon)
	if (data.Buffs.Might or 0) > 0 then
		damage *= 1 + Config.Buffs.Might.Damage
	end
	local crit = math.random() < CRIT_CHANCE
	if crit then
		damage *= CRIT_MULT
	end
	if Services.CharacterService then
		Services.CharacterService:Swing(player, slot)
	end
	if slot == "Ranged" then
		Net:Broadcast("Shot", root.Position + Vector3.new(0, 1.5, 0), record.Root.Position, "Arrow")
	end
	enemies:Damage(record, damage, player, if crit then "Crit" else slot)
	return true
end

function Combat:Init(services)
	Services = services
	Data = services.DataService
end

function Combat:Start()
	Net:On("Attack", 0.1, function(player, target)
		self:Attack(player, if typeof(target) == "Instance" then target else nil)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastAttack[player] = nil
		lastHurt[player] = nil
	end)
end

return Combat
