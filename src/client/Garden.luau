-- Что видно и слышно от побочных дел: колокол, шкатулка, брошенная бутылка, норы, мотыльки, указатели, названия мест.
-- Решает всё сервер (server/Errands), здесь только показ.
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Places = require(Shared:WaitForChild("Places")) :: any
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)
local T = Lang.t

local Garden = {}
local plr = Players.LocalPlayer
Garden.shake = 0 -- дрожь камеры, когда рядом шевелится земля

local function part(size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Size, p.Color, p.Material = size, color, material
	p.Shape = shape or Enum.PartType.Block
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	return p
end
-- звук, который слышно дальше обычного
local function loud(name: string, pos: Vector3, volume: number, pitch: number, far: number)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = Sounds.play(name, a, volume, pitch)
	s.RollOffMinDistance, s.RollOffMaxDistance = far * 0.12, far
	Debris:AddItem(a, name == "BoxTune" and 38 or 16)
end
local function crumbs(pos: Vector3, color: Color3, material: Enum.Material, count: number, size: number, up: number)
	for _ = 1, count do
		local s = size * (0.5 + math.random())
		local p = part(Vector3.new(s, s * 0.6, s), color, material)
		p.Anchored = false
		p.CFrame = CFrame.new(pos + Vector3.new(math.random() - 0.5, 0.2, math.random() - 0.5) * 2) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		p.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 16, up * (0.6 + math.random() * 0.8), (math.random() - 0.5) * 16)
		p.Parent = workspace
		Debris:AddItem(p, 1.1) -- без столкновений: просто падают под землю
	end
end

---------------------------------------------------------------- события
local handlers: { [string]: (...any) -> () } = {}
Garden.handlers = handlers
function handlers.Bell(pos)
	if Sounds.has("Toll") then
		for i = 0, 4 do
			task.delay(i * 2.6, function()
				loud("Toll", pos + Vector3.new(0, 14, 0), 1, 1 - (i % 2) * 0.004, 460)
			end)
		end
		return
	end
	for i = 0, 5 do
		task.delay(i * 1.35, function()
			loud("Key", pos + Vector3.new(0, 14, 0), 3.4, 0.24 + (i % 2) * 0.02, 420)
			loud("Knock", pos + Vector3.new(0, 14, 0), 1.2, 0.5, 300)
		end)
	end
end
local TUNE = { 0, 4, 7, 12, 11, 7, 4, 2, 0, 4, 7, 9, 7, 4, 2, -5, 0, 4, 7, 12, 11, 7, 4, 0 }
function handlers.Box(pos)
	if Sounds.has("BoxTune") then
		loud("BoxTune", pos, 1, 1, 150)
		return
	end
	for i, n in TUNE do
		task.delay(i * 0.42 * (1 + i * 0.012), function() -- завод кончается, мелодия замедляется
			loud("Key", pos, 0.8, 1.9 * 2 ^ (n / 12), 130)
		end)
	end
end
function handlers.Took(kind)
	Sounds.play(kind == "Scrap" and "Rustle" or "Key", nil, 0.5, kind == "Bottle" and 1.7 or 1.2)
end
function handlers.Bottle(from, vel, time, at)
	local b = part(Vector3.new(1, 0.45, 0.45), Color3.fromRGB(78, 112, 72), Enum.Material.Glass, Enum.PartType.Cylinder)
	b.CFrame = CFrame.new(from)
	b.Parent = workspace
	Sounds.at("Gust", from, 0.4, 2)
	local t = 0
	local c
	c = RunService.Heartbeat:Connect(function(dt)
		t += dt
		if t < time then
			b.CFrame = CFrame.new(from + vel * t + Vector3.new(0, -35, 0) * t * t) * CFrame.Angles(t * 13, 0, t * 9)
			return
		end
		c:Disconnect()
		b:Destroy()
		loud("Key", at, 1.6, 2.4, 160)
		loud("Knock", at, 1, 1.8, 120)
		crumbs(at, Color3.fromRGB(78, 112, 72), Enum.Material.Glass, 9, 0.22, 10)
	end)
end
local warned = false
function handlers.Burrow(at)
	local d = (workspace.CurrentCamera.CFrame.Position - at).Magnitude
	loud("Groan", at, 2.2, 0.62, 150)
	for i = 0, 7 do
		task.delay(i * 0.28, function()
			loud("Rustle", at, 1.6, 0.5 + math.random() * 0.2, 120)
			crumbs(at, Color3.fromRGB(74, 54, 40), Enum.Material.Mud, 5, 0.5, 18)
		end)
	end
	if d < 90 then
		Garden.shake = math.clamp(1 - d / 90, 0, 1)
		if not warned then
			warned = true
			UI.toast(T("The earth is moving. He uses burrows, and you can fill them in."), 6)
		end
	end
end
function handlers.Filled(at)
	Sounds.at("Rustle", at, 1.4, 0.5)
	crumbs(at, Color3.fromRGB(74, 54, 40), Enum.Material.Mud, 8, 0.5, 8)
end
function handlers.Flashed(who, at)
	Sounds.at("Thunder", at + Vector3.new(0, 5, 0), 0.5, 2.6)
	Sounds.at("Alert", at + Vector3.new(0, 5, 0), 1, 0.7)
	local d = (workspace.CurrentCamera.CFrame.Position - at).Magnitude
	if who == plr or d < 40 then
		UI.flash(who == plr and 1 or 0.4)
	end
	if who == plr then
		UI.toast(T("The flash blinded him. Run!"), 4)
	end
end
function handlers.Mark(id)
	for _, m in Config.Marks do
		if m.Id == id then
			Sounds.play("Key", nil, 0.5, 0.8)
			UI.mark(T("Achievement"), Lang.of(m.Name), Lang.of(m.Text))
		end
	end
end

---------------------------------------------------------------- мотыльки
-- Летят по пути чуть впереди и ждут, если игрок отстал. Видны вблизи и в луче, сад не освещают.
local swarm: { any } = {}
local flight: { points: { Vector3 }, i: number, pos: Vector3, till: number }? = nil
local function stopMoths()
	flight = nil
	for _, m in swarm do
		m.l:Destroy()
		m.r:Destroy()
	end
	table.clear(swarm)
end
function handlers.Moths(points)
	stopMoths()
	if #points < 2 then
		return
	end
	flight = { points = points, i = 1, pos = points[1] + Vector3.new(0, 4.4, 0), till = os.clock() + 32 }
	for i = 1, 5 do
		local function wing()
			local w = part(Vector3.new(0.34, 0.03, 0.42), Color3.fromRGB(206, 198, 170), Enum.Material.Neon)
			w.Transparency = 0.25
			w.Parent = workspace
			return w
		end
		table.insert(swarm, { l = wing(), r = wing(), seed = i * 7.3 })
	end
	Sounds.play("Rustle", nil, 0.35, 1.9)
end
local function flyMoths(dt: number, eye: Vector3)
	local f = flight
	if not f then
		return
	end
	local goal = f.points[f.i + 1]
	if not goal and os.clock() < f.till - 3 then
		f.till = os.clock() + 3 -- долетели: кружат и пропадают
	end
	if os.clock() > f.till or not plr:GetAttribute("InRun") then
		stopMoths()
		return
	end
	local gap = Vector3.new(f.pos.X - eye.X, (f.pos.Y - eye.Y) * 0.5, f.pos.Z - eye.Z).Magnitude
	if goal and gap < 20 then
		local to = goal + Vector3.new(0, 4.4, 0) - f.pos
		local step = (gap < 9 and 19 or 12) * dt
		if to.Magnitude <= step then
			f.pos += to
			f.i += 1
		else
			f.pos += to.Unit * step
		end
	end
	local t = os.clock()
	for _, m in swarm do
		local s = m.seed
		local at = f.pos + Vector3.new(math.noise(t * 0.9, s) * 2.6, math.noise(t * 1.1, s, 5) * 1.8, math.noise(t * 0.9, s, 9) * 2.6)
		local face = CFrame.new(at) * CFrame.Angles(0.5, t * 0.7 + s, 0)
		local flap = math.sin(t * 26 + s) * 0.9
		m.l.CFrame = face * CFrame.Angles(0, 0, flap) * CFrame.new(-0.18, 0, 0)
		m.r.CFrame = face * CFrame.Angles(0, 0, -flap) * CFrame.new(0.18, 0, 0)
	end
end

---------------------------------------------------------------- бросок
local canThrow: () -> boolean = function()
	return true
end
local bound = false
local function bindThrow(touch: boolean, act: RemoteEvent, fitButton: (string, number, number) -> ())
	local want = (plr:GetAttribute("Bottles") or 0) > 0 and plr:GetAttribute("InRun") == true
	if want == bound then
		return
	end
	bound = want
	if not want then
		ContextActionService:UnbindAction("Throw")
		return
	end
	ContextActionService:BindAction("Throw", function(_, st)
		if st == Enum.UserInputState.Begin and canThrow() then
			act:FireServer("Throw", workspace.CurrentCamera.CFrame.LookVector)
		end
		return Enum.ContextActionResult.Pass
	end, touch, Enum.KeyCode.Q, Enum.KeyCode.ButtonR1)
	ContextActionService:SetTitle("Throw", T("Throw"))
	fitButton("Throw", -160, -150)
end

---------------------------------------------------------------- указатели
local function signs(extras: Instance)
	local hold = Instance.new("Folder")
	hold.Name = "Signs"
	hold.Parent = plr:WaitForChild("PlayerGui")
	for _, p in extras:GetDescendants() do
		local to = p:GetAttribute("To")
		if to and p:IsA("BasePart") then
			for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
				local g = Instance.new("SurfaceGui")
				g.Adornee, g.Face, g.ResetOnSpawn = p, face, false
				g.SizingMode, g.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 50
				g.LightInfluence, g.MaxDistance = 1, 60
				g.Parent = hold
				UI.make("TextLabel", {
					Size = UDim2.fromScale(1, 1), TextScaled = true, FontFace = UI.FACES.Scrawl, TextColor3 = Color3.fromRGB(226, 218, 196), TextStrokeTransparency = 1,
					Text = face == Enum.NormalId.Front and "← " .. T(to) or T(to) .. " →", -- доска вытянута к цели своей осью X
				}, g)
			end
		end
	end
end

---------------------------------------------------------------- каждый кадр
function Garden.update(dt: number, eye: Vector3)
	Garden.shake = math.max(0, Garden.shake - dt * 0.4)
	flyMoths(dt, eye)
end

function Garden.start(state: any, act: RemoteEvent, touch: boolean, fitButton: (string, number, number) -> (), can: () -> boolean)
	canThrow = can
	local function sync()
		bindThrow(touch, act, fitButton)
		UI.items(plr:GetAttribute("Bottles") or 0, (plr:GetAttribute("Flashes") or 0) > 0, touch)
	end
	for _, a in { "Bottles", "Flashes", "InRun" } do
		plr:GetAttributeChangedSignal(a):Connect(sync)
	end
	sync()
	local extras = workspace:FindFirstChild("Extras")
	if extras then
		signs(extras)
	end
	local told = false
	state:GetAttributeChangedSignal("Phase"):Connect(function() -- один раз за игру: где взять план и список дел
		if not told and state:GetAttribute("Phase") == "Playing" and plr:GetAttribute("InRun") and state:GetAttribute("Night") <= 2 then
			told = true
			task.wait(30)
			if plr:GetAttribute("InRun") and not plr:GetAttribute("Caught") then
				UI.toast(T(touch and "The journal has a garden plan and tasks." or "J is the journal: garden plan and tasks."), 6)
			end
		end
	end)
	task.spawn(function() -- имя места, когда входишь
		local last, shown = nil, {}
		while true do
			task.wait(0.4)
			local ch = plr.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			local name = root and plr:GetAttribute("InRun") and state:GetAttribute("Phase") == "Playing" and not plr:GetAttribute("Caught") and Places.at(root.Position) or nil
			if name ~= last then
				last = name
				if name and os.clock() - (shown[name] or -99) > 45 then
					shown[name] = os.clock()
					UI.place(T(name))
				end
			end
		end
	end)
end

return Garden
