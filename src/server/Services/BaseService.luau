--[[
	BaseService: 🏠 home plots (docs/NIGHT_RAID.md §5).

	8 plots in a ring around the plaza; the gate side (local -Z) faces the
	wild where raiders come from. Each plot: your house (grows with the
	base level), the 🔥 hearth (the heart: if it goes out at night, the raid
	is lost) and whatever you build (data.Base.Structures, plot space).

	Raiders ask Base:Blocker() whether a structure is in their way; towers /
	traps / machines are read by DefenseService / AutomationService.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)
local StructureModel = require(Shared.StructureModel)
local Net = require(script.Parent.Net)

local Base = {}
local Services
local Data
local World

local SETTINGS = Config.Base
local HALF = SETTINGS.PlotSize / 2
local HEARTH_RADIUS = 3.6
local PORCH = 3
local RED = Color3.fromRGB(255, 110, 110)

local plots = {} -- [index] = plot
local plotOf = {} -- [player] = plot

---------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------
local function toWorld(plot, x: number, z: number, y: number?): Vector3
	return (plot.CFrame * CFrame.new(x, y or 0, z)).Position
end

local function structureCFrame(plot, entry): CFrame
	local position = toWorld(plot, entry.X, entry.Z)
	local ground = World.GroundY(position.X, position.Z)
	return plot.CFrame.Rotation + Vector3.new(position.X, ground, position.Z)
end

-- (which structure id a definition belongs to)
local ID_OF = {}
for id, def in Config.Structures do
	ID_OF[def] = id
end

-- full health: defenses get +15% for each level of their type
local function maxHP(def, plot): number
	local hp = def and def.HP or 100
	if plot and Util.IsDefense(def) then
		local data = plot.Owner and Data:Get(plot.Owner)
		hp *= Util.DefenseMult(Config, Util.MachineLevel(data, ID_OF[def]))
	end
	return math.floor(hp)
end

local function hearthMax(plot): number
	local data = plot.Owner and Data:Get(plot.Owner)
	return Util.BaseDef(Config, Util.BaseLevel(Config, data)).HearthHP
end

-- a little health bar over damaged things
local function healthBar(part: BasePart, height: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	gui.Size = UDim2.new(5, 0, 0.7, 0)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height + 1.5, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 90
	gui.Enabled = false
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(30, 20, 20)
	back.BorderSizePixel = 0
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(120, 230, 110)
	fill.BorderSizePixel = 0
	fill.Parent = back
	back.Parent = gui
	gui.Parent = part
	return gui
end

local function setBar(gui: BillboardGui?, ratio: number)
	if not gui then
		return
	end
	gui.Enabled = ratio < 0.999
	local fill = gui:FindFirstChild("Back") and gui.Back:FindFirstChild("Fill")
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
		fill.BackgroundColor3 = if ratio > 0.5
			then Color3.fromRGB(120, 230, 110)
			elseif ratio > 0.25 then Color3.fromRGB(255, 200, 60)
			else Color3.fromRGB(255, 80, 70)
	end
end

---------------------------------------------------------------------------
-- plots
---------------------------------------------------------------------------
local function buildPlot(index: number, spot)
	local cf = CFrame.lookAt(spot.Center, spot.Center + spot.Facing)
	local model = Instance.new("Model")
	model.Name = "Plot_" .. index
	model:SetAttribute("OwnerId", 0)
	model:SetAttribute("OwnerName", "")
	model.Parent = World:Folder("Bases")
	local structures = Instance.new("Folder")
	structures.Name = "Structures"
	structures.Parent = model
	-- the corner posts of your land + a name board at the front
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local p = (cf * CFrame.new(c[1] * HALF, 0, c[2] * HALF)).Position
		local ground = World.GroundY(p.X, p.Z)
		World.NewPart({
			Name = "CornerPost",
			Size = Vector3.new(0.8, 5, 0.8),
			CFrame = CFrame.new(p.X, ground + 2.5, p.Z),
			Color = Color3.fromRGB(130, 95, 60),
			Material = Enum.Material.Wood,
		}, model)
		-- a little lantern on top: a ring of warm lights marks every home at night
		local lantern = World.NewPart({
			Name = "Lantern",
			Size = Vector3.new(1, 1.2, 1),
			CFrame = CFrame.new(p.X, ground + 5.6, p.Z),
			Color = Color3.fromRGB(255, 200, 120),
			Material = Enum.Material.Neon,
			Transparency = 0.15,
		}, model)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 110)
		light.Range = 16
		light.Brightness = 0.9
		light.Parent = lantern
	end
	local signPos = (cf * CFrame.new(-HALF + 6, 0, -HALF - 2)).Position
	local sign = World.NewPart({
		Name = "Sign",
		Size = Vector3.new(0.6, 6, 0.6),
		CFrame = CFrame.new(signPos.X, World.GroundY(signPos.X, signPos.Z) + 3, signPos.Z),
		Color = Color3.fromRGB(110, 75, 45),
		Material = Enum.Material.Wood,
	}, model)
	local label = World.Billboard(sign, "🏕️ Free land", Color3.fromRGB(255, 240, 200), 4, 9, 1.8)
	label.Parent.MaxDistance = 70
	local plot = {
		Index = index,
		CFrame = cf,
		Model = model,
		Folder = structures,
		Label = label,
		Owner = nil,
		Records = {}, -- [uid] = { Entry, Def, Model, Bar, Broken, BurnUntil, BurnDps }
		Hearth = nil,
		HearthHP = 0,
		HouseLevel = 0,
	}
	plots[index] = plot
	return plot
end

-- the dashed line around the land you may build on
local function drawArea(plot, level: number)
	local old = plot.Model:FindFirstChild("Area")
	if old then
		old:Destroy()
	end
	local area = Instance.new("Folder")
	area.Name = "Area"
	area.Parent = plot.Model
	local size = Util.BaseDef(Config, level).Area
	local half = size / 2
	-- a low wooden border (posts + a rail): you see your land without a glowing line
	local wood = Color3.fromRGB(125, 90, 55)
	for _, side in { { 0, -half, size, 0.18 }, { 0, half, size, 0.18 }, { -half, 0, 0.18, size }, { half, 0, 0.18, size } } do
		local p = toWorld(plot, side[1], side[2])
		World.NewPart({
			Name = "Line",
			Size = Vector3.new(side[3], 0.18, side[4]),
			CFrame = plot.CFrame.Rotation + Vector3.new(p.X, World.GroundY(p.X, p.Z) + 0.9, p.Z),
			Color = wood,
			Material = Enum.Material.Wood,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		}, area)
	end
	local steps = math.max(2, math.floor(size / 8))
	for i = 0, steps do
		local t = -half + size * i / steps
		for _, corner in { { t, -half }, { t, half }, { -half, t }, { half, t } } do
			local p = toWorld(plot, corner[1], corner[2])
			World.NewPart({
				Name = "Post",
				Size = Vector3.new(0.45, 1.3, 0.45),
				CFrame = plot.CFrame.Rotation + Vector3.new(p.X, World.GroundY(p.X, p.Z) + 0.6, p.Z),
				Color = wood:Lerp(Color3.new(0, 0, 0), 0.15),
				Material = Enum.Material.Wood,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			}, area)
		end
	end
end

local function houseCFrame(plot, level: number): CFrame
	local size = StructureModel.HouseSize(level)
	local z = HALF - 4 - size.Y / 2
	local p = toWorld(plot, 0, z)
	return plot.CFrame.Rotation + Vector3.new(p.X, World.GroundY(p.X, p.Z), p.Z)
end

local function buildHouse(plot, level: number)
	local old = plot.Model:FindFirstChild("House")
	if old then
		old:Destroy()
	end
	local house = StructureModel.House(level)
	house:PivotTo(houseCFrame(plot, level) * CFrame.new(0, 0, 0))
	house.Parent = plot.Model
	plot.HouseLevel = level
	drawArea(plot, level)
end

local function hearthPosition(plot): Vector3
	local offset = SETTINGS.HearthOffset
	return toWorld(plot, offset.X, offset.Z, 0)
end

local function buildHearth(plot)
	if plot.Hearth then
		plot.Hearth:Destroy()
	end
	local data = plot.Owner and Data:Get(plot.Owner)
	local hearth = StructureModel.Hearth(Util.BaseLevel(Config, data))
	local p = hearthPosition(plot)
	hearth:PivotTo(plot.CFrame.Rotation + Vector3.new(p.X, World.GroundY(p.X, p.Z), p.Z))
	hearth.Parent = plot.Model
	plot.Hearth = hearth
	plot.HearthBar = healthBar(hearth.PrimaryPart, 5)
	plot.HearthBar.AlwaysOnTop = true
	plot.HearthBar.MaxDistance = 250
end

-- a defense type levelled up: its structures keep the same share of health
function Base:RescaleType(player: Player, id: string, oldMult: number, _newMult: number)
	local plot = plotOf[player]
	if not plot or oldMult <= 0 then
		return
	end
	for _, record in plot.Records do
		if record.Entry.Id == id and not record.Broken then
			-- (against the real max values: full health stays full, no drift)
			local oldMax = math.floor((record.Def.HP or 100) * oldMult)
			local newMax = maxHP(record.Def, plot)
			record.Entry.HP = if record.Entry.HP >= oldMax
				then newMax
				else math.min(newMax, math.floor(record.Entry.HP / oldMax * newMax + 0.5))
			setBar(record.Bar, record.Entry.HP / newMax)
		end
	end
	Data:MarkDirty(player)
end

function Base:HearthRatio(plot): number
	local max = hearthMax(plot)
	return if max > 0 then plot.HearthHP / max else 0
end

local function refreshHearth(plot)
	local ratio = Base:HearthRatio(plot)
	setBar(plot.HearthBar, ratio)
	plot.Model:SetAttribute("Hearth", ratio)
	local heart = plot.Hearth and plot.Hearth:FindFirstChild("Heart")
	if heart then
		heart.Color = Color3.fromRGB(80, 60, 60):Lerp(Color3.fromRGB(255, 120, 60), math.clamp(ratio * 1.5, 0, 1))
		local flame = heart:FindFirstChildOfClass("Fire")
		if flame then
			flame.Enabled = ratio > 0
		end
		-- the flame tongues shrink with the heart's health (the client reads Life)
		plot.Hearth:SetAttribute("Life", math.clamp(ratio, 0, 1))
	end
end

---------------------------------------------------------------------------
-- structures
---------------------------------------------------------------------------
local function buildRecordModel(plot, record)
	if record.Model then
		record.Model:Destroy()
	end
	local model = if record.Broken then StructureModel.Rubble(record.Entry.Id) else StructureModel.Build(record.Entry.Id)
	model:PivotTo(structureCFrame(plot, record.Entry) * CFrame.Angles(0, (record.Entry.R or 0) * math.pi / 2, 0))
	model:SetAttribute("Uid", record.Entry.Uid)
	model:SetAttribute("Structure", record.Entry.Id)
	model:SetAttribute("OwnerId", if plot.Owner then plot.Owner.UserId else 0)
	model:SetAttribute("Broken", record.Broken == true)
	local _, size = model:GetBoundingBox()
	record.Bar = healthBar(model.PrimaryPart, size.Y)
	model.Parent = plot.Folder
	record.Model = model
	setBar(record.Bar, record.Entry.HP / maxHP(record.Def, plot))
end

local function addRecord(plot, entry)
	local def = Config.Structures[entry.Id]
	if not def then
		return nil
	end
	if entry.HP == nil or entry.HP > maxHP(def, plot) then
		entry.HP = maxHP(def, plot)
	end
	local record = { Entry = entry, Def = def, Broken = entry.HP <= 0 }
	plot.Records[entry.Uid] = record
	buildRecordModel(plot, record)
	return record
end

local function clearPlot(plot)
	for _, record in plot.Records do
		if record.Model then
			record.Model:Destroy()
		end
	end
	plot.Records = {}
	plot.Folder:ClearAllChildren()
	local house = plot.Model:FindFirstChild("House")
	if house then
		house:Destroy()
	end
	if plot.Hearth then
		plot.Hearth:Destroy()
		plot.Hearth = nil
	end
	for _, name in { "Area", "Villagers" } do
		local child = plot.Model:FindFirstChild(name)
		if child then
			child:Destroy()
		end
	end
	plot.Owner = nil
	plot.Model:SetAttribute("OwnerId", 0)
	plot.Model:SetAttribute("OwnerName", "")
	World.SetText(plot.Label, "🏕️ Free land")
end

local function refreshSign(plot)
	local data = plot.Owner and Data:Get(plot.Owner)
	if data then
		local def = Util.BaseDef(Config, Util.BaseLevel(Config, data))
		World.SetText(
			plot.Label,
			"🏠 %s's %s\n🌙 %s  🏆 %s",
			plot.Owner.DisplayName,
			def.Name,
			tostring(data.Nights),
			tostring(Util.Trophies(data))
		)
	end
end

local function assign(player: Player, data)
	if plotOf[player] then
		return plotOf[player]
	end
	local plot = nil
	for _, candidate in plots do
		if not candidate.Owner then
			plot = candidate
			break
		end
	end
	if not plot then
		warn("[Base] no free plot for " .. player.Name)
		return nil
	end
	plot.Owner = player
	plotOf[player] = plot
	plot.Model:SetAttribute("OwnerId", player.UserId)
	plot.Model:SetAttribute("OwnerName", player.DisplayName)
	player:SetAttribute("PlotIndex", plot.Index)
	local level = Util.BaseLevel(Config, data)
	buildHouse(plot, level)
	buildHearth(plot)
	local max = Util.BaseDef(Config, level).HearthHP
	plot.HearthHP = if data.Base.HearthHP and data.Base.HearthHP >= 0 then math.min(data.Base.HearthHP, max) else max
	refreshHearth(plot)
	for _, entry in data.Base.Structures do
		local ok, err = pcall(addRecord, plot, entry)
		if not ok then
			warn("[Base] structure failed: " .. tostring(err))
		end
	end
	refreshSign(plot)
	return plot
end

---------------------------------------------------------------------------
-- public: queries
---------------------------------------------------------------------------
function Base:PlotOf(player: Player)
	return plotOf[player]
end

function Base:Plots()
	return plots
end

function Base:HearthPosition(player: Player): Vector3?
	local plot = plotOf[player]
	return plot and hearthPosition(plot)
end

-- a world position in plot space
function Base:ToPlot(plot, position: Vector3): Vector3
	return plot.CFrame:PointToObjectSpace(position)
end

function Base:InPlot(plot, position: Vector3, margin: number?): boolean
	local p = plot.CFrame:PointToObjectSpace(position)
	local m = HALF + (margin or 0)
	return math.abs(p.X) <= m and math.abs(p.Z) <= m
end

function Base:InOwnBase(player: Player, position: Vector3): boolean
	local plot = plotOf[player]
	return plot ~= nil and self:InPlot(plot, position, 2)
end

-- the structure (or "Hearth") a circle at `position` (radius r) runs into
function Base:Blocker(plot, position: Vector3, r: number)
	local p = plot.CFrame:PointToObjectSpace(position)
	if math.abs(p.X) > HALF + 12 or math.abs(p.Z) > HALF + 12 then
		return nil
	end
	local offset = SETTINGS.HearthOffset
	if Vector2.new(p.X - offset.X, p.Z - offset.Z).Magnitude <= HEARTH_RADIUS + r then
		return "Hearth"
	end
	for _, record in plot.Records do
		if record.Def.Block and not record.Broken then
			local size = Util.Footprint(record.Def, record.Entry.R)
			if math.abs(p.X - record.Entry.X) <= size.X / 2 + r and math.abs(p.Z - record.Entry.Z) <= size.Y / 2 + r then
				return record
			end
		end
	end
	return nil
end

-- things enemies walk around instead of through: the house (+ porch) and
-- every standing structure that doesn't block (traps and rugs are walked over)
local WALK_OVER = { Rug = true }
function Base:Obstacle(plot, position: Vector3, r: number): boolean
	if not plot or not plot.Owner then
		return false
	end
	local p = plot.CFrame:PointToObjectSpace(position)
	if math.abs(p.X) > HALF + 12 or math.abs(p.Z) > HALF + 12 then
		return false
	end
	local data = Data:Get(plot.Owner)
	local house = StructureModel.HouseSize(Util.BaseLevel(Config, data))
	local houseZ = HALF - 4 - house.Y / 2 - PORCH / 2
	if math.abs(p.X) <= house.X / 2 + r and math.abs(p.Z - houseZ) <= (house.Y + PORCH) / 2 + r then
		return true
	end
	for _, record in plot.Records do
		if not record.Broken and not record.Def.Trap and not WALK_OVER[record.Entry.Id] then
			local size = Util.Footprint(record.Def, record.Entry.R)
			if math.abs(p.X - record.Entry.X) <= size.X / 2 + r * 0.8 and math.abs(p.Z - record.Entry.Z) <= size.Y / 2 + r * 0.8 then
				return true
			end
		end
	end
	return false
end

-- the plot whose land a position is on (nil = none)
function Base:PlotAt(position: Vector3)
	for _, plot in plots do
		local p = plot.CFrame:PointToObjectSpace(position)
		if math.abs(p.X) <= HALF + 4 and math.abs(p.Z) <= HALF + 4 then
			return plot
		end
	end
	return nil
end

-- the closest standing structure (for a raider that got stuck: it smashes that)
function Base:NearestRecord(plot, position: Vector3, range: number)
	local best, bestDistance = nil, range
	for _, record in plot.Records do
		if not record.Broken and not record.Def.Trap then
			local d = Util.FlatDistance(self:RecordPosition(plot, record), position)
			if d < bestDistance then
				best, bestDistance = record, d
			end
		end
	end
	return best
end

-- every standing structure of a plot matching filter(record)
function Base:Records(plot, filter)
	local list = {}
	for _, record in plot.Records do
		if not record.Broken and (not filter or filter(record)) then
			table.insert(list, record)
		end
	end
	return list
end

function Base:RecordPosition(plot, record): Vector3
	return toWorld(plot, record.Entry.X, record.Entry.Z)
end

-- is a working station of this kind at home, and are you near it?
function Base:NearStation(player: Player, station: string): boolean
	local plot = plotOf[player]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not plot or not root then
		return false
	end
	for _, record in plot.Records do
		if record.Def.Station == station and not record.Broken then
			local at = self:RecordPosition(plot, record)
			if self:InPlot(plot, root.Position, 6) or Util.FlatDistance(at, root.Position) <= Config.StationReach then
				return true
			end
		end
	end
	return false
end

function Base:HasStation(player: Player, station: string): boolean
	local plot = plotOf[player]
	if not plot then
		return false
	end
	for _, record in plot.Records do
		if record.Def.Station == station and not record.Broken then
			return true
		end
	end
	return false
end

-- where you come back after falling: your bed, else by the hearth
function Base:SpawnCFrame(player: Player): CFrame?
	local plot = plotOf[player]
	if not plot then
		return nil
	end
	for _, record in plot.Records do
		if record.Entry.Id == "Bed" and not record.Broken then
			local p = self:RecordPosition(plot, record)
			return CFrame.new(p + Vector3.new(0, 4, 0)) * plot.CFrame.Rotation
		end
	end
	local hearth = hearthPosition(plot)
	local spot = hearth + plot.CFrame.LookVector * -6
	return CFrame.lookAt(spot + Vector3.new(0, 4, 0), spot + Vector3.new(0, 4, 0) + plot.CFrame.LookVector)
end

---------------------------------------------------------------------------
-- damage
---------------------------------------------------------------------------
function Base:DamageHearth(plot, amount: number, source: string?)
	if plot.HearthHP <= 0 or amount <= 0 or os.clock() < (plot.ShieldUntil or 0) then
		return
	end
	plot.HearthHP = math.max(0, plot.HearthHP - amount)
	refreshHearth(plot)
	if plot.Owner then
		local data = Data:Get(plot.Owner)
		if data then
			data.Base.HearthHP = plot.HearthHP
		end
		local ratio = self:HearthRatio(plot)
		Net:Send(plot.Owner, "HearthHit", ratio)
		-- 🆘 under half: call the neighbours (once per night)
		if ratio < Config.Coop.HelpCallBelow and ratio > 0 and not plot.HelpCalled then
			plot.HelpCalled = true
			Net:Broadcast("HelpCall", plot.Owner.UserId, plot.Owner.DisplayName, plot.Index, ratio)
		end
		if plot.HearthHP <= 0 then
			Services.RaidService:HearthOut(plot.Owner)
		end
	end
	local _ = source
end

local function breakRecord(plot, record)
	record.Broken = true
	record.Entry.HP = 0
	record.BurnUntil = nil
	buildRecordModel(plot, record)
	if plot.Owner then
		Net:Send(plot.Owner, "StructureBroken", record.Entry.Id)
	end
end

function Base:DamageStructure(plot, record, amount: number)
	if record == "Hearth" then
		self:DamageHearth(plot, amount)
		return
	end
	if not record or record.Broken or amount <= 0 then
		return
	end
	record.Entry.HP = math.max(0, record.Entry.HP - amount)
	if record.Entry.HP <= 0 then
		breakRecord(plot, record)
	else
		setBar(record.Bar, record.Entry.HP / maxHP(record.Def, plot))
	end
	if plot.Owner then
		Data:MarkDirty(plot.Owner)
	end
end

-- 🔥 set on fire: damage every second for a while
function Base:Ignite(_plot, record, dps: number, seconds: number)
	if record == "Hearth" or not record or record.Broken then
		return
	end
	record.BurnUntil = os.clock() + seconds
	record.BurnDps = dps
	if record.Model and record.Model.PrimaryPart and not record.Model.PrimaryPart:FindFirstChild("Burning") then
		local flame = Instance.new("Fire")
		flame.Name = "Burning"
		flame.Size = 6
		flame.Heat = 12
		flame.Parent = record.Model.PrimaryPart
	end
end

-- 🌙 raid lost: everything gets hurt
function Base:RaidDamage(player: Player, share: number)
	local plot = plotOf[player]
	if not plot then
		return
	end
	for _, record in plot.Records do
		if not record.Broken then
			self:DamageStructure(plot, record, maxHP(record.Def, plot) * share)
		end
	end
end

-- 🛡️ the heart can't be hurt for `seconds` (a glowing bubble shows it)
function Base:ShieldHearth(player: Player, seconds: number): boolean
	local plot = plotOf[player]
	if not plot or not plot.Hearth or not plot.Hearth.PrimaryPart then
		return false
	end
	plot.ShieldUntil = math.max(os.clock(), plot.ShieldUntil or 0) + seconds
	local old = plot.Hearth:FindFirstChild("ShieldBubble")
	if old then
		old:Destroy()
	end
	local bubble = Instance.new("Part")
	bubble.Name = "ShieldBubble"
	bubble.Shape = Enum.PartType.Ball
	bubble.Size = Vector3.one * 16
	bubble.CFrame = plot.Hearth.PrimaryPart.CFrame
	bubble.Anchored = true
	bubble.CanCollide = false
	bubble.CanQuery = false
	bubble.CanTouch = false
	bubble.Material = Enum.Material.ForceField
	bubble.Color = Color3.fromRGB(120, 200, 255)
	bubble.Transparency = 0.2
	bubble.Parent = plot.Hearth
	local until_ = plot.ShieldUntil
	task.delay(seconds + 0.1, function()
		if plot.ShieldUntil == until_ and bubble.Parent then
			bubble:Destroy()
		end
	end)
	return true
end

-- 💗 the healer villager: the heart fire slowly comes back
function Base:HealHearth(player: Player, amount: number)
	local plot = plotOf[player]
	if not plot or plot.HearthHP <= 0 or amount <= 0 then
		return
	end
	local max = hearthMax(plot)
	if plot.HearthHP >= max then
		return
	end
	plot.HearthHP = math.min(max, plot.HearthHP + amount)
	local data = Data:Get(player)
	if data then
		data.Base.HearthHP = plot.HearthHP
	end
	refreshHearth(plot)
end

-- where villagers stand: a row on the porch in front of the house, facing the land
function Base:PorchCFrames(plot, count: number): { CFrame }
	local data = plot.Owner and Data:Get(plot.Owner)
	local house = StructureModel.HouseSize(Util.BaseLevel(Config, data))
	local z = HALF - 4 - house.Y - PORCH / 2
	local list = {}
	local spacing = math.min(2.4, (house.X - 1) / math.max(1, count))
	for i = 1, count do
		local x = (i - (count + 1) / 2) * spacing
		local p = toWorld(plot, x, z)
		table.insert(list, plot.CFrame.Rotation + Vector3.new(p.X, World.GroundY(p.X, p.Z), p.Z))
	end
	return list
end

function Base:SetHearth(player: Player, ratio: number)
	local plot = plotOf[player]
	if not plot then
		return
	end
	plot.HearthHP = math.floor(hearthMax(plot) * ratio)
	local data = Data:Get(player)
	if data then
		data.Base.HearthHP = plot.HearthHP
	end
	refreshHearth(plot)
end

---------------------------------------------------------------------------
-- building
---------------------------------------------------------------------------
local function overlaps(plot, x: number, z: number, size: Vector2, level: number, ignoreUid: number?): string?
	local area = Util.BaseDef(Config, level).Area / 2
	if math.abs(x) + size.X / 2 > area + 0.01 or math.abs(z) + size.Y / 2 > area + 0.01 then
		return "Build inside your land!"
	end
	local offset = SETTINGS.HearthOffset
	if math.abs(x - offset.X) < size.X / 2 + HEARTH_RADIUS and math.abs(z - offset.Z) < size.Y / 2 + HEARTH_RADIUS then
		return "Too close to the heart!"
	end
	local house = StructureModel.HouseSize(level)
	-- (the house + a 3-stud porch on the land side, where villagers stand)
	local houseZ = HALF - 4 - house.Y / 2 - PORCH / 2
	if math.abs(x) < size.X / 2 + house.X / 2 + 0.5 and math.abs(z - houseZ) < size.Y / 2 + (house.Y + PORCH) / 2 + 0.5 then
		return "That's your house!"
	end
	for uid, record in plot.Records do
		if uid ~= ignoreUid then
			local other = Util.Footprint(record.Def, record.Entry.R)
			if
				math.abs(x - record.Entry.X) < (size.X + other.X) / 2 - 0.05
				and math.abs(z - record.Entry.Z) < (size.Y + other.Y) / 2 - 0.05
			then
				return "Something is already there."
			end
		end
	end
	return nil
end

-- returns ok, message (a format), argument
function Base:Build(player: Player, id: string, x: number, z: number, r: number): (boolean, string?, any)
	local data = Data:Get(player)
	local plot = plotOf[player]
	local def = type(id) == "string" and Config.Structures[id]
	if not data or not plot or not def then
		return false, "You can't build that."
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" or x ~= x or z ~= z then
		return false, "You can't build that."
	end
	r = tonumber(r) or 0
	if r ~= r or math.abs(r) == math.huge then
		r = 0
	end
	r = math.floor(r) % 4
	local grid = SETTINGS.Grid / 2
	x = math.floor(x / grid + 0.5) * grid
	z = math.floor(z / grid + 0.5) * grid
	if not Util.LevelOk(data, def.Level) then
		return false, "Reach level %d first!", def.Level
	end
	if def.NeedStation and not self:HasStation(player, def.NeedStation) then
		return false, "Build a %s first!", Config.Stations[def.NeedStation].Name
	end
	local count = 0
	for _ in plot.Records do
		count += 1
	end
	if count >= SETTINGS.MaxStructures then
		return false, "Your land is full!"
	end
	local level = Util.BaseLevel(Config, data)
	local problem = overlaps(plot, x, z, Util.Footprint(def, r), level)
	if problem then
		return false, problem
	end
	if not Services.InventoryService:Pay(player, def.Cost) then
		return false, "Not enough materials!"
	end
	local entry = { Uid = data.Base.NextUid, Id = id, X = x, Z = z, R = r, HP = maxHP(def, plot) }
	data.Base.NextUid += 1
	table.insert(data.Base.Structures, entry)
	local record = addRecord(plot, entry)
	data.Stats.Built += 1
	Data:MarkDirty(player)
	Services.ProgressionService:AddXP(player, 4 + (def.Level or 1) * 2)
	if Services.DailyService then
		Services.DailyService.Report(player, "Build", 1)
	end
	local progression = Services.ProgressionService
	if id == "Workbench" then
		progression:Tutorial(player, "Workbench", 1)
	elseif def.Wall then
		progression:Tutorial(player, "Walls", 1)
	elseif id == "ArrowTower" then
		progression:Tutorial(player, "Tower", 1)
	end
	local model = record and record.Model
	Net:Send(player, "Built", id, if model and model.PrimaryPart then model.PrimaryPart.Position else nil)
	return true, nil
end

-- ✋ move one of your structures somewhere else on your land (free; not
-- while raiders are attacking, so walls can't dodge a raid)
function Base:Move(player: Player, uid: number, x: number, z: number, r: number): (boolean, string?, any)
	local data = Data:Get(player)
	local plot = plotOf[player]
	local record = plot and plot.Records[uid]
	if not data or not record then
		return false, "You can't move that."
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" or x ~= x or z ~= z then
		return false, "You can't move that."
	end
	if workspace:GetAttribute("Phase") == "Night" then
		return false, "Not during a raid!"
	end
	r = tonumber(r) or 0
	if r ~= r or math.abs(r) == math.huge then
		r = 0
	end
	r = math.floor(r) % 4
	local grid = SETTINGS.Grid / 2
	x = math.floor(x / grid + 0.5) * grid
	z = math.floor(z / grid + 0.5) * grid
	local problem = overlaps(plot, x, z, Util.Footprint(record.Def, r), Util.BaseLevel(Config, data), uid)
	if problem then
		return false, problem
	end
	record.Entry.X, record.Entry.Z, record.Entry.R = x, z, r
	buildRecordModel(plot, record)
	Data:MarkDirty(player)
	Net:Send(player, "Moved", uid)
	return true
end

function Base:Remove(player: Player, uid: number): (boolean, string?)
	local data = Data:Get(player)
	local plot = plotOf[player]
	local record = plot and plot.Records[uid]
	if not data or not record then
		return false, "Nothing there."
	end
	local ratio = if record.Broken then 0 else record.Entry.HP / maxHP(record.Def, plot)
	plot.Records[uid] = nil
	if record.Model then
		record.Model:Destroy()
	end
	for i, entry in data.Base.Structures do
		if entry.Uid == uid then
			table.remove(data.Base.Structures, i)
			break
		end
	end
	local refund = {}
	for item, n in record.Def.Cost do
		refund[item] = math.floor(n * SETTINGS.RemoveRefund * ratio)
	end
	Services.InventoryService:Give(player, refund)
	Data:MarkDirty(player)
	return true, nil
end

-- what fixing everything would cost: cost table, anything damaged?
function Base:RepairCost(player: Player)
	local data = Data:Get(player)
	local plot = plotOf[player]
	local cost = {}
	local damaged = false
	if not data or not plot then
		return cost, false
	end
	for _, record in plot.Records do
		local missing = 1 - record.Entry.HP / maxHP(record.Def, plot)
		if missing > 0.001 then
			damaged = true
			for item, n in record.Def.Cost do
				cost[item] = (cost[item] or 0) + n * SETTINGS.RepairCost * missing
			end
		end
	end
	local max = hearthMax(plot)
	if plot.HearthHP < max then
		damaged = true
		local chunks = math.ceil((max - plot.HearthHP) / 25)
		local level = Util.BaseLevel(Config, data)
		for item, n in SETTINGS.HearthRepair do
			cost[item] = (cost[item] or 0) + n * chunks * level
		end
	end
	for item, n in cost do
		cost[item] = math.max(1, math.ceil(n))
	end
	return cost, damaged
end

function Base:RepairAll(player: Player, free: boolean?): (boolean, string?)
	local plot = plotOf[player]
	local cost, damaged = self:RepairCost(player)
	if not plot or not damaged then
		return false, "Nothing needs fixing."
	end
	if not free and not Services.InventoryService:Pay(player, cost) then
		return false, "Not enough materials to repair!"
	end
	for _, record in plot.Records do
		local wasBroken = record.Broken
		record.Entry.HP = maxHP(record.Def, plot)
		record.Broken = false
		record.BurnUntil = nil
		if wasBroken then
			buildRecordModel(plot, record)
		else
			setBar(record.Bar, 1)
			local flame = record.Model and record.Model.PrimaryPart and record.Model.PrimaryPart:FindFirstChild("Burning")
			if flame then
				flame:Destroy()
			end
		end
	end
	self:SetHearth(player, 1)
	Data:MarkDirty(player)
	Net:Send(player, "Repaired")
	return true, nil
end

-- 🏗️ a bigger house: more land, a tougher heart
function Base:Expand(player: Player): (boolean, string?, any)
	local data = Data:Get(player)
	local plot = plotOf[player]
	if not data or not plot then
		return false, "You need a home first!"
	end
	local level = Util.BaseLevel(Config, data)
	local nextDef = SETTINGS.Levels[level + 1]
	if not nextDef then
		return false, "Your home is as big as it gets!"
	end
	if not Util.LevelOk(data, nextDef.Level) then
		return false, "Reach level %d first!", nextDef.Level
	end
	if not Services.InventoryService:Pay(player, nextDef.Cost) then
		return false, "Not enough materials!"
	end
	local ratio = self:HearthRatio(plot)
	data.Base.Level = level + 1
	buildHouse(plot, level + 1)
	buildHearth(plot) -- (the heart fire grows with the house)
	if Services.VillagerService then
		pcall(Services.VillagerService.PlaceHome, Services.VillagerService, player) -- (a bigger porch)
	end
	plot.HearthHP = math.floor(nextDef.HearthHP * math.max(ratio, 0.5))
	data.Base.HearthHP = plot.HearthHP
	refreshHearth(plot)
	refreshSign(plot)
	Services.ProgressionService:AddXP(player, 40 * level)
	Net:Notify(player, "🏗️ Your home is now a %s!", Color3.fromRGB(255, 220, 120), nextDef.Name)
	Net:Send(player, "Expanded", level + 1)
	Data:MarkDirty(player)
	return true, nil
end

function Base:RefreshSign(player: Player)
	local plot = plotOf[player]
	if plot then
		refreshSign(plot)
	end
end

---------------------------------------------------------------------------
-- cloud tests: remove every structure (a clean slate)
function Base:ClearForTest(player: Player)
	assert(not RunService:IsRunning(), "test hook used on a live server")
	local data = Data:Get(player)
	local plot = plotOf[player]
	if data and plot then
		for uid in table.clone(plot.Records) do
			self:Remove(player, uid)
		end
	end
end

function Base:Init(services)
	Services = services
	Data = services.DataService
	World = services.WorldService
end

function Base:Start()
	for index, spot in Util.PlotLayout(Config) do
		buildPlot(index, spot)
	end
	Data:OnLoaded(function(player, data)
		assign(player, data)
	end)
	Data:OnLeaving(function(player, data)
		local plot = plotOf[player]
		if plot then
			data.Base.HearthHP = plot.HearthHP
			data.Base.LastOnline = os.time()
			clearPlot(plot)
		end
		plotOf[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		plotOf[player] = nil
	end)

	-- 🔥 burning structures
	task.spawn(function()
		while true do
			task.wait(1)
			local clock = os.clock()
			for _, plot in plots do
				for _, record in plot.Records do
					if record.BurnUntil then
						if clock < record.BurnUntil and not record.Broken then
							self:DamageStructure(plot, record, record.BurnDps or 5)
						else
							record.BurnUntil = nil
							local flame = record.Model and record.Model.PrimaryPart and record.Model.PrimaryPart:FindFirstChild("Burning")
							if flame then
								flame:Destroy()
							end
						end
					end
				end
			end
		end
	end)

	Net:OnRequest("Build", 0.15, function(player, id, x, z, r)
		local ok, message, arg = self:Build(player, id, x, z, r)
		if not ok and message then
			Net:Notify(player, message, RED, arg)
		end
		return ok
	end)
	Net:OnRequest("RemoveStructure", 0.2, function(player, uid)
		local ok, message = self:Remove(player, tonumber(uid) or -1)
		if not ok and message then
			Net:Notify(player, message, RED)
		end
		return ok
	end)
	Net:OnRequest("MoveStructure", 0.2, function(player, uid, x, z, r)
		local ok, message, arg = self:Move(player, tonumber(uid) or -1, x, z, r)
		if not ok and message then
			Net:Notify(player, message, RED, arg)
		end
		return ok
	end)
	Net:OnRequest("RepairCost", 0.5, function(player)
		local cost, damaged = self:RepairCost(player)
		return cost, damaged
	end)
	Net:OnRequest("RepairAll", 1, function(player)
		local ok, message = self:RepairAll(player)
		if not ok and message then
			Net:Notify(player, message, RED)
		end
		return ok
	end)
	Net:OnRequest("ExpandBase", 1, function(player)
		local ok, message, arg = self:Expand(player)
		if not ok and message then
			Net:Notify(player, message, RED, arg)
		end
		return ok
	end)
end

return Base
