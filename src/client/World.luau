-- Живой мир: двери, мерцание свечей, скрипы дома, кресло-качалка, пугало, ключи.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Sounds = require(script.Parent.Sounds)
local Gardener = require(script.Parent.GardenerView)

local World = {}

---------------------------------------------------------------- двери
type Door = { parts: { BasePart }, offsets: { CFrame }, hinge: CFrame, angle: number, goal: number, dir: number }
local doors: { Door } = {}
local function addDoor(m: any)
	local d: Door = { parts = {}, offsets = {}, hinge = m.Hinge.CFrame, angle = 0, goal = 0, dir = 1 }
	for _, p in m:GetChildren() do
		if p.Name == "Panel" or p.Name == "Detail" then
			table.insert(d.parts, p)
			table.insert(d.offsets, d.hinge:ToObjectSpace(p.CFrame))
		end
	end
	local function sync(sound: boolean)
		local open = m:GetAttribute("Open")
		if open then
			-- распахивается от того, кто ближе: от игрока или от Садовника
			local cam = workspace.CurrentCamera.CFrame.Position
			local who = (Gardener.position - d.hinge.Position).Magnitude < (cam - d.hinge.Position).Magnitude and Gardener.position or cam
			d.dir = d.hinge:PointToObjectSpace(who).Z > 0 and 1 or -1
		end
		d.goal = open and math.rad(100) * d.dir or 0
		if sound then
			Sounds.at("Door", d.hinge.Position + Vector3.new(0, 4, 0), 1, 0.85 + math.random() * 0.3)
		end
	end
	m:GetAttributeChangedSignal("Open"):Connect(function()
		sync(true)
	end)
	sync(false)
	table.insert(doors, d)
end

---------------------------------------------------------------- свечи
type Flame = { light: PointLight, part: BasePart, base: number, t: number, k: number, seed: number }
local flames: { Flame } = {}

---------------------------------------------------------------- качающиеся предметы и пугало
type Rock = { model: Model, pivot: CFrame, swing: boolean }
local rocks: { Rock } = {}
local scarecrows: { { model: Model, pivot: CFrame } } = {}

local INSIDE = { "Creak", "Creak", "Creak", "Groan", "Groan", "Knock", "Drip", "Drip", "Gust" }
local OUTSIDE = { "Rustle", "Rustle", "Rustle", "Owl", "Gust", "Gust", "Drip", "Creak" }
local function inHouse(p: Vector3): boolean
	return math.abs(p.X) < 36 and math.abs(p.Z) < 24
end

function World.start()
	for _, m in CollectionService:GetTagged("Door") do
		if m:IsDescendantOf(workspace) then
			addDoor(m)
		end
	end
	for _, l in CollectionService:GetTagged("Flicker") do
		if l:IsDescendantOf(workspace) then
			local part = l.Parent :: BasePart
			table.insert(flames, { light = l, part = part, base = l.Brightness, t = part.Transparency, k = 1, seed = math.random() * 100 })
		end
	end
	for _, tag in { "Rocking", "Scarecrow" } do
		for _, m in CollectionService:GetTagged(tag) do
			if m:IsDescendantOf(workspace) then
				local pv = (m :: any).Pivot
				m.PrimaryPart = pv
				if tag == "Rocking" then
					table.insert(rocks, { model = m, pivot = pv.CFrame, swing = m.Name == "Swing" })
				else
					table.insert(scarecrows, { model = m, pivot = pv.CFrame })
				end
			end
		end
	end

	RunService.RenderStepped:Connect(function(dt)
		for _, d in doors do
			if math.abs(d.goal - d.angle) > 0.002 then
				d.angle += (d.goal - d.angle) * (1 - math.exp(-dt * 4.5))
				local h = d.hinge * CFrame.Angles(0, d.angle, 0)
				for i, p in d.parts do
					p.CFrame = h * d.offsets[i]
				end
			end
		end
		local cam = workspace.CurrentCamera.CFrame.Position
		local t = os.clock()
		for _, r in rocks do
			if (r.pivot.Position - cam).Magnitude < 70 then
				r.model:PivotTo(r.pivot * CFrame.Angles(math.sin(t * 1.5) * (r.swing and 0.16 or 0.09), 0, 0))
			end
		end
		local keys = workspace:FindFirstChild("Keys")
		if keys then
			for _, k in keys:GetChildren() do
				if k:IsA("Model") then
					local p = k:GetPivot().Position
					k:PivotTo(CFrame.new(p) * CFrame.Angles(0, t * 1.4, 0))
				end
			end
		end
	end)

	-- тени: у ближайших ламп и лунных окон. Луна без тени светила бы сквозь стены, поэтому дальняя гаснет
	type Caster = { light: Light, pos: Vector3, d: number }
	local lamps: { Caster }, moons: { Caster } = {}, {}
	for _, l in CollectionService:GetTagged("NearShadow") do
		if l:IsDescendantOf(workspace) then
			table.insert(l.Name == "Moon" and moons or lamps, { light = l, pos = l.Parent.Position, d = 0 })
		end
	end
	local function pickNearest(list: { Caster }, count: number, eye: Vector3, each: (Light, boolean) -> ())
		for _, s in list do
			local v = s.pos - eye
			s.d = Vector3.new(v.X, v.Y * 1.8, v.Z).Magnitude -- свой этаж важнее соседнего
		end
		table.sort(list, function(a, b)
			return a.d < b.d
		end)
		for i, s in list do
			each(s.light, i <= count and s.d < 60)
		end
	end
	local moonCount = math.ceil(Config.ShadowLights / 3)
	task.spawn(function()
		while true do
			local cam = workspace.CurrentCamera.CFrame
			local eye = cam.Position + cam.LookVector * 8
			pickNearest(lamps, Config.ShadowLights - moonCount, eye, function(l, on)
				l.Shadows = on
			end)
			pickNearest(moons, moonCount, eye, function(l, on)
				l.Shadows, l.Enabled = on, on
			end)
			task.wait(0.4)
		end
	end)

	-- свечи: дрожат, а рядом с Садовником гаснут
	task.spawn(function()
		while true do
			local cam = workspace.CurrentCamera.CFrame.Position
			local g = Gardener.position
			local awake = Gardener.state ~= "Idle"
			local t = os.clock()
			for _, f in flames do
				local p = f.part.Position
				-- лампа без тени просвечивает пол и потолок: на чужом этаже дома её не зажигаем
				local leak = not f.light.Shadows and inHouse(p) and inHouse(cam) and math.abs(p.Y - cam.Y) > 8
				local near = (p - cam).Magnitude < 105 and not leak
				f.light.Enabled = near
				if near then
					local v = p - g
					local snuff = awake and math.abs(v.Y) < 9 and v.Magnitude < 16
					f.k += ((snuff and 0.12 or 1) - f.k) * (snuff and 0.35 or 0.06)
					f.light.Brightness = f.base * f.k * (0.86 + 0.28 * math.noise(t * 3.1, f.seed))
					f.part.Transparency = f.t + (1 - f.t) * (1 - f.k)
				end
			end
			task.wait(0.06)
		end
	end)

	-- пугало поворачивается к вам, пока вы на него не смотрите
	task.spawn(function()
		while true do
			task.wait(0.5)
			local cam = workspace.CurrentCamera.CFrame
			for _, s in scarecrows do
				local d = s.pivot.Position + Vector3.new(0, 5, 0) - cam.Position
				if d.Magnitude < 90 and d.Magnitude > 3 and d.Unit:Dot(cam.LookVector) < 0.35 then
					local at = Vector3.new(cam.Position.X, s.pivot.Position.Y, cam.Position.Z)
					s.model:PivotTo(CFrame.lookAt(s.pivot.Position, at))
				end
			end
		end
	end)

	-- дом и сад живут своей жизнью: повтор в списке = звучит чаще
	task.spawn(function()
		while true do
			task.wait(math.random() * 6 + 3)
			local ch = Players.LocalPlayer.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local off = Vector3.new(math.random(-18, 18), math.random(0, 12), math.random(-18, 18))
				local list = inHouse(root.Position) and INSIDE or OUTSIDE
				Sounds.at(list[math.random(#list)], root.Position + off * 1.4, 0.7 + math.random() * 0.4, 0.85 + math.random() * 0.3)
			end
		end
	end)
end

World.inHouse = inHouse
return World
