-- Внешний вид Садовника: сглаживание позиции, походка, шаги, дыхание, скример.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rig = require(script.Parent.GardenerRig)
local Acts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Acts"))
local Sounds = require(script.Parent.Sounds)

local View = {}
type Piece = { part: BasePart, limb: string, joint: CFrame, offset: CFrame, blade: number? }
local pieces: { Piece } = {}
local parts: { BasePart } = {}
local model: Model
local root: BasePart
local pos, look = Vector3.zero, Vector3.new(0, 0, 1)
local lastPos = Vector3.zero
local phase, speed, headYaw = 0, 0, 0
local squeeze, reach = 0, 0 -- 0..1: насколько повёрнут боком и насколько тянется к игроку
local stepSide = 1
local nextRustle = 0
local actName, actStart, spin = "", 0, 0
local body = Acts.pose("", 0, false) -- текущие углы тела, плавно идут к нужным
local rig: any = nil -- скелет новой модели; пока её нет, двигается фигура из деталей
local bones: { Bone } = {}
local lit: boolean? = nil -- светили ли глаза до сцены
local HAND = CFrame.new(1.42, 2.1, -0.2) -- пальцы правой руки: вокруг них крутятся ножницы
local eyeLight: SpotLight
local eyeBeams: { Beam } = {}
-- темп шагов зависит только от того, заметил ли он игрока, а не от расстояния до вас
local CALM_STEP, CHASE_STEP = 0.8, 0.36
local breath: Sound, chase: Sound
local breathSpeed = 1
local audio: BasePart
local scare: { cam: CFrame, start: number }? = nil

-- меняет фигуру из деталей на модель со скелетом
local function wear(source: Model)
	local mesh = source:WaitForChild("Mesh", 30) :: MeshPart?
	if not mesh then
		return
	end
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync({ mesh })
	end)
	local function count(): number
		local n = 0
		for _, b in mesh:GetDescendants() do
			n += b:IsA("Bone") and 1 or 0
		end
		return n
	end
	for _ = 1, 40 do
		if count() >= (source:GetAttribute("Bones") or 1) then
			break
		end
		task.wait(0.25)
	end
	local new = mesh:Clone()
	local list, found = {}, {}
	local function walk(at: Instance, parent: number?)
		for _, b in at:GetChildren() do
			if b:IsA("Bone") then
				table.insert(list, { name = b.Name, parent = parent, cf = b.CFrame })
				table.insert(found, b)
				walk(b, #list)
			end
		end
	end
	walk(new, nil)
	local made, why = Rig.new(list)
	if not made or math.abs(made.size - 1) > 0.05 then
		warn("Новая модель Садовника не подошла, остаётся прежняя:", why or `размер {made.size}, костей {#list}`)
		new:Destroy()
		return
	end
	if not new:FindFirstChildOfClass("SurfaceAppearance") then
		new.Material = Enum.Material.Fabric -- без карт шероховатости пластик блестел бы
	end
	local head = (model :: any).Head
	local gaze, glow = head.Gaze :: BasePart, (head.Eye :: BasePart).Color
	local eyes = {}
	for i = 1, 2 do
		local e = Instance.new("Part")
		e.Name = "RigEye"
		e.Shape = Enum.PartType.Ball
		e.Size = Vector3.one * 0.11
		e.Material = Enum.Material.Neon
		e.Color = glow
		e.Anchored, e.CanCollide, e.CanQuery, e.CanTouch, e.CastShadow = true, false, false, false, false
		e.Parent = head
		eyes[i] = e
	end
	for _, p in parts do
		if p ~= gaze then
			p:Destroy()
		end
	end
	new.Parent = model
	table.clear(pieces)
	parts = { new, gaze, eyes[1], eyes[2] }
	bones, rig = found, made
	print("Садовник: новая модель, костей", #found) -- в лог
end

View.position = Vector3.new(0, -999, 0)
View.stage = nil :: any -- кадр сцены вытаскивания (Pull.luau): пока он есть, тело стоит по нему
View.face = nil :: CFrame?
View.state = "Idle"

function View.start()
	root = workspace:WaitForChild("GardenerRoot") :: BasePart
	model = ReplicatedStorage:WaitForChild("Props"):WaitForChild("Gardener"):Clone() :: Model
	for _, limb in model:GetChildren() do
		local j = (limb :: any).Joint.CFrame
		for _, p in limb:GetChildren() do
			if p.Name ~= "Joint" and p:IsA("BasePart") then
				-- ножницы — единственное дерево и ржавое железо в правой руке; половинки: -1 и 1
				local tool = limb.Name == "ArmR" and (p.Material == Enum.Material.Wood or p.Material == Enum.Material.CorrodedMetal)
				table.insert(pieces, { part = p, limb = limb.Name, joint = j, offset = j:ToObjectSpace(p.CFrame), blade = tool and (p.Position.X < HAND.X and -1 or 1) or nil })
				table.insert(parts, p)
			end
		end
	end
	-- глаза светят туда, куда повёрнута голова
	local gaze = (model :: any).Head.Gaze :: BasePart
	eyeLight = Instance.new("SpotLight")
	eyeLight.Face = Enum.NormalId.Front
	eyeLight.Angle = 46
	eyeLight.Range = 48
	eyeLight.Brightness = 5
	eyeLight.Color = Color3.fromRGB(235, 242, 255)
	eyeLight.Shadows = true
	eyeLight.Parent = gaze
	for _, s in { -1, 1 } do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position = Vector3.new(s * 0.28, 0, 0.08)
		b.Position = Vector3.new(s * 1.5, -1.2, -15)
		a.Parent, b.Parent = gaze, gaze
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a, b
		beam.Width0, beam.Width1 = 0.16, 4.5
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(eyeLight.Color)
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.35, 0.86), NumberSequenceKeypoint.new(1, 1) })
		beam.Parent = gaze
		table.insert(eyeBeams, beam)
	end
	model.Parent = workspace
	audio = Instance.new("Part")
	audio.Name = "GardenerAudio"
	audio.Anchored = true
	audio.CanCollide = false
	audio.CanQuery = false
	audio.Transparency = 1
	audio.Size = Vector3.one
	audio.Parent = workspace
	breath, chase = Sounds.make("Breath", audio), Sounds.make("Chase", nil, "Pursuit")
	breath.RollOffMaxDistance = 45
	breathSpeed = breath.PlaybackSpeed
	chase.Volume = 0
	breath:Play()
	chase:Play()
	pos, lastPos = root.Position, root.Position
	root:GetAttributeChangedSignal("State"):Connect(function()
		local s = root:GetAttribute("State") :: string
		if s == "Chase" and View.state ~= "Chase" and (pos - workspace.CurrentCamera.CFrame.Position).Magnitude < 90 then
			Sounds.play("Alert", audio)
		end
		View.state = s
	end)
	View.state = root:GetAttribute("State") :: string
	task.spawn(function()
		local source = ReplicatedStorage:WaitForChild("GardenerRig", 90)
		if source then
			wear(source :: Model)
		end
	end)
end

-- опасен ли он сейчас; в мирную ночь он занят грядками, и свечи с фонариком его не боятся
function View.awake(): boolean
	return View.state ~= "Idle" and View.state ~= "Garden" and View.state ~= "Work"
end

function View.rigged(): boolean
	return rig ~= nil
end

function View.jumpscare(cam: CFrame)
	scare = { cam = cam, start = os.clock() }
end
function View.endScare()
	scare = nil
end

function View.update(dt: number)
	if not root then
		return
	end
	local target = root.Position
	if (target - pos).Magnitude > 25 then
		pos, lastPos = target, target
	end
	local k = 1 - math.exp(-dt * 11)
	pos = pos:Lerp(target, k)
	-- сглаживаем угол, а не вектор: иначе при развороте ровно назад вектор гаснет и он пятится спиной
	local facing = root.CFrame.LookVector
	local have = math.atan2(look.X, look.Z)
	local turn = (math.atan2(facing.X, facing.Z) - have + math.pi) % (2 * math.pi) - math.pi
	local yaw = have + turn * (1 - math.exp(-dt * 14))
	look = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	local act = root:GetAttribute("Pose") or ""
	if act == "" and root:GetAttribute("Grab") then
		act = "Reach" -- кого-то вытаскивает: так это видят остальные
	end
	if act ~= actName then
		actName, actStart = act, os.clock()
	end
	local since = os.clock() - actStart
	local busy = Acts.Time[act] ~= nil
	squeeze += ((act == "Squeeze" and 1 or 0) - squeeze) * math.min(1, dt * 6)
	reach += ((act == "Reach" and 1 or 0) - reach) * math.min(1, dt * 9)
	local v = (pos - lastPos).Magnitude / math.max(dt, 1e-3)
	lastPos = pos
	speed += (v - speed) * math.min(1, dt * 8)
	View.position = pos
	audio.CFrame = CFrame.new(pos + Vector3.new(0, 5, 0))

	local chasing = View.state == "Chase"
	local base = CFrame.lookAt(pos, pos + look)
	local t = os.clock()
	if speed > 1.5 or math.abs(turn) > 0.15 then -- на месте поворачивается, переступая ногами
		phase += dt * math.pi / (chasing and CHASE_STEP or CALM_STEP)
	end
	local walk = math.max(math.clamp(speed / 8, 0, 1), math.min(0.4, math.abs(turn) * 0.8))
	local s = math.sin(phase)
	if walk > 0.3 and math.sign(s) ~= stepSide then
		stepSide = math.sign(s)
		Sounds.play("Step", audio, chasing and 1.25 or 1, 0.94 + math.random() * 0.1)
	end

	-- голова следит за вами, если вы рядом
	local want = 0
	local cam = workspace.CurrentCamera.CFrame.Position
	local rel = base:PointToObjectSpace(cam)
	if rel.Magnitude < 40 and not Players.LocalPlayer:GetAttribute("Hidden") and chasing then
		want = math.clamp(math.atan2(-rel.X, -rel.Z), -1.1, 1.1)
	elseif busy then
		want = Acts.gaze(act, since) -- ровно туда, куда он сейчас видит на сервере
	elseif walk < 0.2 or View.state == "Search" then
		want = math.sin(t * 0.9) * 0.9
	end
	want += ((rig and 0 or -1.35) - want) * squeeze -- тело боком, а смотрит вперёд, куда лезет
	headYaw += (want - headYaw) * math.min(1, dt * (busy and 9 or 4))

	local goal: any = Acts.pose(act, since, chasing)
	for name, angle in goal do
		(body :: any)[name] += (angle - (body :: any)[name]) * math.min(1, dt * (name == "snip" and 22 or 7))
	end
	local lean, armL0, armR0 = body.lean, body.armL, body.armR
	lean += (-0.5 - lean) * reach
	armL0 += (1.75 - armL0) * reach
	armR0 += (2.2 - armR0) * reach
	lean += (0.05 - lean) * squeeze
	armL0 += (0.25 - armL0) * squeeze
	armR0 += (0.3 - armR0) * squeeze
	if act == "Twirl" then
		spin = Acts.spin(act, since)
	else
		spin = spin % (2 * math.pi) * math.exp(-dt * 8)
	end
	if act == "Rise" then -- лезет из-под земли
		base *= CFrame.new(0, -7.5 * (1 - math.min(1, since / 2.1)) ^ 1.5, 0)
	end
	base *= CFrame.Angles(0, squeeze * math.pi / 2 * (rig and -1 or 1), 0) -- у модели со скелетом впереди свободная левая рука
	local shake = 0
	if (act == "Dig" or act == "Flowers" or act == "Trim") and t > nextRustle then
		nextRustle = t + 1.5 + math.random() * 1.8
		Sounds.play("Rustle", audio, act == "Trim" and 1 or 0.7, 0.8 + math.random() * 0.35, "Shears")
	end
	if scare then
		-- вплотную к камере, лицом к игроку
		local e = os.clock() - scare.start
		local c = scare.cam
		local flat = Vector3.new(c.LookVector.X, 0, c.LookVector.Z)
		flat = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 0, -1)
		local dist = 5.5 - 3.4 * math.min(1, e / 0.22)
		local p = c.Position + flat * dist
		base = CFrame.lookAt(p, p - flat) * CFrame.new(0, -7.35, 0)
		lean, armL0, armR0, headYaw, walk = 0, 2.2, 2.75, 0, 0
		body, spin = Acts.pose("", 0, false), 0
		shake = 0.09
	end
	eyeLight.Brightness = scare and 0 or View.state == "Work" and 1.5 or 5 -- в скримере не слепим, лицо должно быть видно
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, b in eyeBeams do
		-- камера рядом с лучом видела бы его плоской полосой во весь экран: остаётся только сам свет
		local from, to = (b.Attachment0 :: Attachment).WorldPosition, (b.Attachment1 :: Attachment).WorldPosition
		local line = to - from
		local along = math.clamp((eye - from):Dot(line) / math.max(line:Dot(line), 0.01), 0, 1)
		b.Enabled = scare == nil and (from + line * along - eye).Magnitude > 7
	end
	if act == "Stun" then
		eyeLight.Brightness = 0 -- ослеплён: глаза погасли
	end
	local bob = CFrame.new(0, math.abs(math.cos(phase)) * 0.22 * walk, 0)
	local torso = bob * CFrame.Angles(lean + math.sin(t * 1.7) * 0.02, body.twist, s * 0.05 * walk)
	local pose: { [string]: CFrame } = {
		LegL = CFrame.Angles(s * 0.62 * walk * (1 - squeeze), 0, -math.max(0, s) * 0.3 * squeeze),
		LegR = CFrame.Angles(-s * 0.62 * walk * (1 - squeeze), 0, math.max(0, -s) * 0.3 * squeeze),
		Torso = torso,
	}
	if rig then
		-- вдогонку без погони шаги реже, зато шире
		local gait = (scare or squeeze > 0.5) and 0 or chasing and walk or math.max(walk, math.min(1.3, speed / 8))
		local stage = View.stage
		if stage then
			base = stage.base
		end
		local turned, lift, eyes = rig:step(stage and { act = stage.act, t = stage.t, clock = stage.t, phase = 0, walk = 0, chase = false, yaw = 0, k = stage.k, grab = stage.grab, hands = stage.hands } or { act = act, t = scare and os.clock() - scare.start or since, clock = t, phase = phase, walk = gait, chase = chasing, yaw = headYaw, scare = scare ~= nil }, dt)
		for i, b in bones do
			b.Transform = turned[i]
		end
		local face = eyes[1]:Lerp(eyes[2], 0.5)
		View.face = base * face
		if stage and lit == nil then
			lit, eyeLight.Enabled = eyeLight.Enabled, false -- вплотную не слепим
		elseif not stage and lit ~= nil then
			eyeLight.Enabled, lit = lit, nil
		end
		if scare and not stage then -- глаза ровно напротив камеры
			base = base * CFrame.new(0, 7.35, 0) * CFrame.new(-face.Position) * CFrame.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, -0.8)
		end
		workspace:BulkMoveTo(parts, { base * CFrame.new(0, lift, 0) * rig.back, base * face * CFrame.new(0, 0, -0.25), base * eyes[1], base * eyes[2] }, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local jt = pieces[1] and CFrame.new(0, 4, 0)
	local cfs = table.create(#pieces)
	local r = function()
		return (math.random() - 0.5) * 2 * shake
	end
	local headA = CFrame.Angles(0, headYaw + r(), 0) * CFrame.Angles(-lean * 0.7 + body.pitch + r(), 0, body.tilt + math.sin(t * 0.7) * 0.06 + r())
	local swing = walk * (1 - squeeze)
	local armL = CFrame.Angles(-s * 0.45 * swing + armL0, 0, body.zL)
	local armR = CFrame.Angles(s * 0.35 * swing + armR0, 0, body.zR)
	for i, p in pieces do
		local c: CFrame
		if p.limb == "Head" or p.limb == "ArmL" or p.limb == "ArmR" then
			-- голова и руки едут вместе с корпусом
			local a = p.limb == "Head" and headA or p.limb == "ArmL" and armL or armR
			local offset = p.offset
			if p.blade then
				local hand = p.joint:ToObjectSpace(HAND)
				offset = hand * CFrame.Angles(spin, 0, 0) * CFrame.Angles(0, 0, p.blade * body.snip) * hand:Inverse() * offset
			end
			c = jt * torso * jt:ToObjectSpace(p.joint) * a * offset
		else
			c = p.joint * pose[p.limb] * p.offset
		end
		cfs[i] = base * c
	end
	if not rig then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end

	breath.PlaybackSpeed = breathSpeed * (act == "Loom" and 0.86 or 1) -- у шкафа дышит медленно и тяжело
	local d = (pos - cam).Magnitude
	local wantV = chasing and d < 80 and Sounds and not Sounds.has("Pursuit") and 0.5 or 0 -- с музыкой погоню играет Music
	chase.Volume += (wantV - chase.Volume) * math.min(1, dt * 1.5)
end

return View
