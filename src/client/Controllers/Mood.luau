--[[
	Mood: how the world looks right now (each client sets its own lighting).

	  ☀️ day      bright, clear
	  🌇 dusk     warm orange haze
	  🌙 night    dark blue fog - fires, lanterns and raider torches glow
	  🌅 dawn     soft pink
	  🩸 blood moon  red fog
	+ the zone you're in: 🏔️ cold white haze, 🏜️ warm dusty air
	+ at night everyone carries a little warm light (so phones stay playable)
	+ weather around you: ❄️ snow on the peaks, 🏜️ dust in the canyon,
	  ✨ fireflies in the woods at night, 🔥 ash under a blood moon
]]
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

---------------------------------------------------------------------------
-- lighting presets
---------------------------------------------------------------------------
local rgb = Color3.fromRGB
local PRESETS = {
	Day = {
		Ambient = rgb(90, 90, 100),
		Outdoor = rgb(130, 130, 140),
		Brightness = 2.2,
		Exposure = 0,
		Density = 0.28,
		Haze = 1.2,
		Color = rgb(200, 215, 230),
		Decay = rgb(110, 120, 140),
		Glare = 0,
		Tint = rgb(255, 255, 255),
		Saturation = 0.12,
		Contrast = 0.05,
		Bloom = 0.25,
	},
	Dusk = {
		Ambient = rgb(110, 80, 80),
		Outdoor = rgb(150, 110, 100),
		Brightness = 1.8,
		Exposure = 0,
		Density = 0.34,
		Haze = 1.8,
		Color = rgb(255, 170, 130),
		Decay = rgb(150, 80, 90),
		Glare = 0.3,
		Tint = rgb(255, 228, 210),
		Saturation = 0.16,
		Contrast = 0.08,
		Bloom = 0.35,
	},
	Night = {
		Ambient = rgb(38, 40, 64),
		Outdoor = rgb(62, 68, 108),
		Brightness = 1,
		Exposure = -0.1,
		Density = 0.42,
		Haze = 1,
		Color = rgb(70, 80, 120),
		Decay = rgb(25, 30, 60),
		Glare = 0,
		Tint = rgb(212, 222, 255),
		Saturation = -0.05,
		Contrast = 0.12,
		Bloom = 0.5,
	},
	Dawn = {
		Ambient = rgb(95, 85, 100),
		Outdoor = rgb(140, 125, 140),
		Brightness = 1.6,
		Exposure = 0,
		Density = 0.32,
		Haze = 1.6,
		Color = rgb(255, 200, 175),
		Decay = rgb(150, 110, 125),
		Glare = 0.2,
		Tint = rgb(255, 238, 235),
		Saturation = 0.1,
		Contrast = 0.05,
		Bloom = 0.3,
	},
}
local BLOOD = {
	Outdoor = rgb(95, 50, 60),
	Color = rgb(125, 40, 40),
	Decay = rgb(60, 10, 15),
	Tint = rgb(255, 172, 165),
	Density = 0.46,
}
-- each zone's air: { colour, how much of it, extra fog }
local ZONE_AIR = {
	[3] = { rgb(255, 205, 150), 0.4, 0.04 },
	[4] = { rgb(225, 235, 255), 0.55, 0.09 },
	[5] = { rgb(255, 140, 100), 0.5, 0.08 },
}

local function effect(className: string, name: string?)
	local found = if name then Lighting:FindFirstChild(name) else Lighting:FindFirstChildOfClass(className)
	if found and found:IsA(className) then
		return found
	end
	local made = Instance.new(className)
	if name then
		made.Name = name
	end
	made.Parent = Lighting
	return made
end

local lastKey = ""
local function apply(force: boolean?)
	local phase = workspace:GetAttribute("Phase") or "Day"
	local blood = workspace:GetAttribute("BloodMoon") == true and (phase == "Night" or phase == "Dusk")
	local zone = player:GetAttribute("Zone") or 0
	local key = string.format("%s|%s|%s", phase, tostring(blood), tostring(zone))
	if key == lastKey and not force then
		return
	end
	lastKey = key
	local preset = table.clone(PRESETS[phase] or PRESETS.Day)
	if blood then
		for k, v in BLOOD do
			preset[k] = v
		end
	end
	local air = ZONE_AIR[zone]
	if air then
		local share = if phase == "Night" then air[2] * 0.4 else air[2]
		preset.Color = preset.Color:Lerp(air[1], share)
		preset.Density += air[3]
		preset.Haze += 0.4
	end
	local info = TweenInfo.new(if force then 0 else 3, Enum.EasingStyle.Sine)
	TweenService:Create(Lighting, info, {
		Ambient = preset.Ambient,
		OutdoorAmbient = preset.Outdoor,
		Brightness = preset.Brightness,
		ExposureCompensation = preset.Exposure,
	}):Play()
	local atmosphere = effect("Atmosphere") :: Atmosphere
	TweenService:Create(atmosphere, info, {
		Density = preset.Density,
		Haze = preset.Haze,
		Color = preset.Color,
		Decay = preset.Decay,
		Glare = preset.Glare,
	}):Play()
	local grade = effect("ColorCorrectionEffect", "Grade") :: ColorCorrectionEffect
	TweenService:Create(grade, info, { TintColor = preset.Tint, Saturation = preset.Saturation, Contrast = preset.Contrast }):Play()
	local bloom = effect("BloomEffect") :: BloomEffect
	TweenService:Create(bloom, info, { Intensity = preset.Bloom }):Play()
end

---------------------------------------------------------------------------
-- a small warm light on every character at dusk / night
---------------------------------------------------------------------------
local function nightNow(): boolean
	local phase = workspace:GetAttribute("Phase")
	return phase == "Night" or phase == "Dusk"
end

local function glowFor(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or root:FindFirstChild("NightGlow") then
		return
	end
	local light = Instance.new("PointLight")
	light.Name = "NightGlow"
	light.Color = rgb(255, 215, 170)
	light.Range = if character == player.Character then 18 else 12
	light.Brightness = 0.75
	light.Shadows = false
	light.Enabled = nightNow()
	light.Parent = root
end

local function hookPlayer(other: Player)
	other.CharacterAdded:Connect(function(character)
		task.spawn(glowFor, character)
	end)
	if other.Character then
		task.spawn(glowFor, other.Character)
	end
end
Players.PlayerAdded:Connect(hookPlayer)
for _, other in Players:GetPlayers() do
	hookPlayer(other)
end

local function refreshGlows()
	local on = nightNow()
	for _, other in Players:GetPlayers() do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		local light = root and root:FindFirstChild("NightGlow")
		if light and light:IsA("PointLight") then
			light.Enabled = on
		end
	end
end

---------------------------------------------------------------------------
-- weather around you
---------------------------------------------------------------------------
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local sky = Instance.new("Part")
sky.Name = "WeatherSky"
sky.Anchored = true
sky.CanCollide = false
sky.CanQuery = false
sky.CanTouch = false
sky.Transparency = 1
sky.Size = Vector3.new(90, 1, 90)
local ground = sky:Clone()
ground.Name = "WeatherGround"
ground.Size = Vector3.new(60, 6, 60)

local function emitter(parent: BasePart, props)
	local e = Instance.new("ParticleEmitter")
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Enabled = false
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

local snow = emitter(sky, {
	Texture = SPARKLE,
	Color = ColorSequence.new(rgb(255, 255, 255)),
	Size = NumberSequence.new(0.3),
	Transparency = NumberSequence.new(0.1, 0.6),
	Lifetime = NumberRange.new(6, 8),
	Speed = NumberRange.new(3, 5),
	EmissionDirection = Enum.NormalId.Bottom,
	SpreadAngle = Vector2.new(20, 20),
	Acceleration = Vector3.new(1.5, 0, 0.5),
	Rate = 70,
})
local dust = emitter(sky, {
	Texture = SMOKE,
	Color = ColorSequence.new(rgb(215, 170, 120)),
	Size = NumberSequence.new(3, 6),
	Transparency = NumberSequence.new(0.88, 1),
	Lifetime = NumberRange.new(5, 7),
	Speed = NumberRange.new(1, 2),
	EmissionDirection = Enum.NormalId.Bottom,
	Acceleration = Vector3.new(4, 0, 1),
	Rate = 10,
})
local ash = emitter(sky, {
	Texture = SPARKLE,
	Color = ColorSequence.new(rgb(255, 110, 70), rgb(120, 30, 20)),
	LightEmission = 0.8,
	Size = NumberSequence.new(0.22),
	Lifetime = NumberRange.new(5, 7),
	Speed = NumberRange.new(2, 3),
	EmissionDirection = Enum.NormalId.Bottom,
	Acceleration = Vector3.new(1, 0, 0),
	Rate = 25,
})
local fireflies = emitter(ground, {
	Texture = SPARKLE,
	Color = ColorSequence.new(rgb(220, 255, 140)),
	LightEmission = 1,
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.28), NumberSequenceKeypoint.new(1, 0) }),
	Lifetime = NumberRange.new(4, 7),
	Speed = NumberRange.new(0.3, 0.8),
	SpreadAngle = Vector2.new(180, 180),
	Acceleration = Vector3.new(0, 0.15, 0),
	Rate = 12,
})
sky.Parent = workspace
ground.Parent = workspace

local function refreshWeather()
	local phase = workspace:GetAttribute("Phase") or "Day"
	local night = phase == "Night" or phase == "Dusk"
	local zone = player:GetAttribute("Zone") or 0
	local blood = workspace:GetAttribute("BloodMoon") == true and night
	snow.Enabled = zone == 4
	dust.Enabled = zone == 3 and not night
	ash.Enabled = blood or zone == 5 -- (embers drift over the Ember Wastes)
	fireflies.Enabled = night and zone <= 2 and not blood
end

RunService.RenderStepped:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local p = root.Position
		sky.CFrame = CFrame.new(p.X, p.Y + 22, p.Z)
		ground.CFrame = CFrame.new(p.X, p.Y + 1, p.Z)
	end
end)

local function update(force: boolean?)
	apply(force)
	refreshGlows()
	refreshWeather()
end
for _, name in { "Phase", "BloodMoon" } do
	workspace:GetAttributeChangedSignal(name):Connect(function()
		update()
	end)
end
player:GetAttributeChangedSignal("Zone"):Connect(function()
	update()
end)
update(true)

return {}
