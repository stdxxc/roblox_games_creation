-- Внешний вид Садовника: сглаживание позиции, походка, шаги, дыхание, скример.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sounds = require(script.Parent.Sounds)

local View = {}
type Piece = { part: BasePart, limb: string, joint: CFrame, offset: CFrame }
local pieces: { Piece } = {}
local parts: { BasePart } = {}
local model: Model
local root: BasePart
local pos, look = Vector3.zero, Vector3.new(0, 0, 1)
local lastPos = Vector3.zero
local phase, speed, headYaw = 0, 0, 0
local squeeze, reach = 0, 0 -- 0..1: насколько повёрнут боком и насколько тянется к игроку
local stepSide = 1
local lastDig = 0
local eyeLight: SpotLight
local eyeBeams: { Beam } = {}
-- темп шагов зависит только от того, заметил ли он игрока, а не от расстояния до вас
local CALM_STEP, CHASE_STEP = 0.8, 0.36
local breath: Sound, chase: Sound
local audio: BasePart
local scare: { cam: CFrame, start: number }? = nil

View.position = Vector3.new(0, -999, 0)
View.state = "Idle"

function View.start()
	root = workspace:WaitForChild("GardenerRoot") :: BasePart
	model = ReplicatedStorage:WaitForChild("Props"):WaitForChild("Gardener"):Clone() :: Model
	for _, limb in model:GetChildren() do
		local j = (limb :: any).Joint.CFrame
		for _, p in limb:GetChildren() do
			if p.Name ~= "Joint" and p:IsA("BasePart") then
				table.insert(pieces, { part = p, limb = limb.Name, joint = j, offset = j:ToObjectSpace(p.CFrame) })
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
	breath, chase = Sounds.make("Breath", audio), Sounds.make("Chase")
	breath.RollOffMaxDistance = 45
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
end

-- опасен ли он сейчас; в мирную ночь он занят грядками, и свечи с фонариком его не боятся
function View.awake(): boolean
	return View.state ~= "Idle" and View.state ~= "Garden" and View.state ~= "Work"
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
	local act = root:GetAttribute("Pose")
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
	elseif View.state == "Work" then
		want = 0
	elseif walk < 0.2 or View.state == "Search" then
		want = math.sin(t * 0.9) * 0.9
	end
	want += (-1.35 - want) * squeeze -- тело боком, а смотрит вперёд, куда лезет
	headYaw += (want - headYaw) * math.min(1, dt * 4)

	local lean = chasing and -0.24 or -0.1
	local arm = chasing and 1.1 or 0
	lean += (-0.5 - lean) * reach
	arm += (1.75 - arm) * reach
	lean += (0.05 - lean) * squeeze
	arm += (0.25 - arm) * squeeze
	base *= CFrame.Angles(0, squeeze * math.pi / 2, 0)
	local shake = 0
	local digL, digR = 0, 0
	if View.state == "Work" then -- склонился над грядкой и подрезает
		local d = math.sin(t * 2.4)
		lean, digL, digR = -0.62 + d * 0.05, 0.9, 1 + d * 0.35
		if d > 0.95 and t - lastDig > 1 then
			lastDig = t
			Sounds.play("Rustle", audio, 0.8, 0.8 + math.random() * 0.3)
		end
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
		lean, arm, headYaw, walk = 0, 2.2, 0, 0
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
	local bob = CFrame.new(0, math.abs(math.cos(phase)) * 0.22 * walk, 0)
	local torso = bob * CFrame.Angles(lean + math.sin(t * 1.7) * 0.02, 0, s * 0.05 * walk)
	local pose: { [string]: CFrame } = {
		LegL = CFrame.Angles(s * 0.62 * walk * (1 - squeeze), 0, -math.max(0, s) * 0.3 * squeeze),
		LegR = CFrame.Angles(-s * 0.62 * walk * (1 - squeeze), 0, math.max(0, -s) * 0.3 * squeeze),
		Torso = torso,
	}
	local jt = pieces[1] and CFrame.new(0, 4, 0)
	local cfs = table.create(#pieces)
	local r = function()
		return (math.random() - 0.5) * 2 * shake
	end
	local headA = CFrame.Angles(-lean * 0.7 + r(), headYaw + r(), math.sin(t * 0.7) * 0.12 + r())
	local swing = walk * (1 - squeeze)
	local armL = CFrame.Angles(-s * 0.45 * swing + arm + digL, 0, -0.06)
	local armR = CFrame.Angles(s * 0.35 * swing + arm * 1.25 + digR, 0, 0.06)
	for i, p in pieces do
		local c: CFrame
		if p.limb == "Head" or p.limb == "ArmL" or p.limb == "ArmR" then
			-- голова и руки едут вместе с корпусом
			local a = p.limb == "Head" and headA or p.limb == "ArmL" and armL or armR
			c = jt * torso * jt:ToObjectSpace(p.joint) * a * p.offset
		else
			c = p.joint * pose[p.limb] * p.offset
		end
		cfs[i] = base * c
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)

	local d = (pos - cam).Magnitude
	local wantV = chasing and d < 80 and Sounds and 0.5 or 0
	chase.Volume += (wantV - chase.Volume) * math.min(1, dt * 1.5)
end

return View
