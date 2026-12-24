-- Дождь (частицы только под открытым небом), молнии и гром.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Sounds = require(script.Parent.Sounds)

local Weather = { onStrike = nil :: (() -> ())? }
type Zone = { part: BasePart, drop: ParticleEmitter, splash: ParticleEmitter, on: boolean }
local zones: { Zone } = {}
local rain: Sound, roofRain: Sound, wind: Sound
local roof = RaycastParams.new()

local function emitter(parent: BasePart, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter") :: any
	for k, v in props do
		e[k] = v
	end
	e.Enabled = false
	e.Parent = parent
	return e
end

function Weather.start(map: Instance, hub: Instance)
	roof.FilterType = Enum.RaycastFilterType.Include
	roof.FilterDescendantsInstances = { map, hub }
	local areas = (map :: any).RainZones:GetChildren()
	table.move((hub :: any).RainZones:GetChildren(), 1, 1e3, #areas + 1, areas)
	for _, p in areas do
		local area = p.Size.X * p.Size.Z
		local ground = Instance.new("Part")
		ground.Name = "Splash"
		ground.Size = Vector3.new(p.Size.X, 0.1, p.Size.Z)
		ground.CFrame = CFrame.new(p.Position.X, 0.15, p.Position.Z)
		ground.Anchored = true
		ground.CanCollide = false
		ground.CanQuery = false
		ground.CanTouch = false
		ground.Transparency = 1
		ground.Parent = p
		table.insert(zones, {
			part = p,
			on = false,
			drop = emitter(p, {
				Texture = "rbxasset://textures/particles/sparkles_main.dds",
				EmissionDirection = Enum.NormalId.Bottom,
				Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
				Speed = NumberRange.new(78, 88),
				Lifetime = NumberRange.new(0.5, 0.52),
				Rate = area * 0.85 * Config.RainAmount,
				SpreadAngle = Vector2.new(1, 1),
				Size = NumberSequence.new(1.35),
				Squash = NumberSequence.new(3),
				Transparency = NumberSequence.new(0.38),
				Color = ColorSequence.new(Color3.fromRGB(150, 168, 195)),
				LightInfluence = 0.75,
				LightEmission = 0.1,
			}),
			splash = emitter(ground, {
				Texture = "rbxasset://textures/particles/sparkles_main.dds",
				EmissionDirection = Enum.NormalId.Top,
				Speed = NumberRange.new(2, 5),
				Acceleration = Vector3.new(0, -30, 0),
				Lifetime = NumberRange.new(0.12, 0.22),
				Rate = area * 0.6 * Config.RainAmount,
				SpreadAngle = Vector2.new(50, 50),
				Size = NumberSequence.new(0.3),
				Transparency = NumberSequence.new(0.3),
				Color = ColorSequence.new(Color3.fromRGB(160, 178, 200)),
				LightInfluence = 0.8,
			}),
		})
	end
	rain, roofRain, wind = Sounds.make("Rain"), Sounds.make("RoofRain"), Sounds.make("Wind")
	local rainV, roofV, windV = rain.Volume, roofRain.Volume, wind.Volume
	roofRain.Volume = 0
	for _, s in { rain, roofRain, wind, Sounds.make("Drone") } do
		s:Play()
	end
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Name = "Muffle"
	eq.HighGain, eq.MidGain, eq.LowGain = 0, 0, 0
	eq.Parent = rain

	-- включаем только ближние участки
	task.spawn(function()
		while true do
			local cam = workspace.CurrentCamera.CFrame.Position
			for _, z in zones do
				local d = z.part.Position - cam
				local h = z.part.Size / 2
				local dx, dz = math.max(math.abs(d.X) - h.X, 0), math.max(math.abs(d.Z) - h.Z, 0)
				local dist = math.sqrt(dx * dx + dz * dz)
				local on = dist < 42
				if on ~= z.on then
					z.on = on
					z.drop.Enabled = on
				end
				z.splash.Enabled = dist < 18
			end
			local inside = workspace:Raycast(cam, Vector3.new(0, 60, 0), roof) ~= nil
			local k = inside and 1 or 0
			-- снаружи шумит ливень, внутри он глохнет и слышна дробь по крыше
			rain.Volume += (rainV * (inside and 0.35 or 1) - rain.Volume) * 0.35
			roofRain.Volume += (roofV * k - roofRain.Volume) * 0.35
			local gust = 0.65 + 0.7 * math.abs(math.noise(os.clock() * 0.11, 7.7)) * 2
			wind.Volume += (windV * gust * (inside and 0.6 or 1) - wind.Volume) * 0.2
			eq.HighGain += (-22 * k - eq.HighGain) * 0.35
			eq.MidGain += (-7 * k - eq.MidGain) * 0.35
			task.wait(0.25)
		end
	end)

	-- молнии
	local base, amb = Lighting.Brightness, Lighting.OutdoorAmbient
	local function flash(k: number, t: number)
		Lighting.Brightness = base + 5 * k
		Lighting.OutdoorAmbient = amb:Lerp(Color3.fromRGB(150, 165, 205), k)
		task.wait(t)
		Lighting.Brightness, Lighting.OutdoorAmbient = base, amb
	end
	function Weather.strike(near: boolean?)
		if Weather.onStrike then
			Weather.onStrike()
		end
		if Config.LightningFlashes then
			flash(0.55, 0.07)
			task.wait(0.09)
			flash(1, 0.12)
			flash(0.35, 0.1)
		end
		-- близкий удар трещит почти сразу, далёкий докатывается позже
		task.wait(near and 0.12 or math.random() * 1.8 + 0.9)
		if near then
			Sounds.play("Thunder", nil, 1, 0.92 + math.random() * 0.16)
			task.wait(0.7)
		end
		Sounds.play("ThunderFar", nil, near and 1.2 or 1, 0.85 + math.random() * 0.3)
	end
	task.spawn(function()
		task.wait(6)
		while true do
			Weather.strike(math.random() < 0.45)
			task.wait(math.random(14, 34))
		end
	end)
end

function Weather.strike(_near: boolean?) end

return Weather
