-- Скелет Садовника: позы и движения модели из Blender (tools/blender/anim.py — тот же расчёт, tests/rig.luau их сверяет).
-- Угол кости задан вокруг осей тела в исходной стойке, в градусах: { вперёд/назад, вбок, поворот }.
-- X+ — наклон вперёд, рука или нога назад; Z+ — поворот влево.
local Rig = {}
Rig.__index = Rig

type Pose = { [string]: { number } }
export type State = { act: string, t: number, clock: number, phase: number, walk: number, chase: boolean, yaw: number, scare: boolean?, k: number?, grab: boolean?, hands: { [string]: { at: Vector3, w: number } }? }

local sin, cos, abs, max, min, pi = math.sin, math.cos, math.abs, math.max, math.min, math.pi
local SIDES = { L = 1, R = -1 }

---------------------------------------------------------------- позы
local function add(p: Pose, bone: string, x: number, y: number, z: number)
	local o = p[bone]
	if o then
		o[1] += x
		o[2] += y
		o[3] += z
	else
		p[bone] = { x, y, z }
	end
end
local function curl(p: Pose, side: string, a: number, b: number)
	local s = SIDES[side]
	for i, f in { "Index", "Middle", "Ring", "Pinky" } do
		add(p, f .. "1" .. side, 0, s * a * (1 + (i - 1) * 0.08), 0)
		add(p, f .. "2" .. side, 0, s * b * 1.2, 0)
	end
	add(p, "Thumb1" .. side, -a * 0.15, s * a * 0.25, 0)
	add(p, "Thumb2" .. side, 0, s * b * 0.3, 0)
end
local function blades(p: Pose, a: number)
	add(p, "BladeA", 0, a, 0)
	add(p, "BladeB", 0, -a, 0)
end
local function stance(t: number, h: number): Pose
	local b = sin(t * 1.7)
	local p: Pose = {}
	add(p, "Spine1", 9 * h + b * 0.8, 0, 0)
	add(p, "Spine2", 13 * h + b * 1.2, 0, 0)
	add(p, "Neck", 9 * h, 0, 0)
	add(p, "Head", -23 * h - b, 0, 0)
	for n, s in SIDES do
		add(p, "Arm" .. n, 9 * h, -8 * s, 0)
		add(p, "Fore" .. n, -24, 0, 0)
		add(p, "Hand" .. n, n == "L" and -6 or 4, 0, 0)
		add(p, "Thigh" .. n, -5, 0, 0)
		add(p, "Shin" .. n, 10, 0, 0)
		add(p, "Foot" .. n, -5, 0, 0)
	end
	curl(p, "L", 14, 20)
	curl(p, "R", 38, 45)
	return p
end
-- w — насколько он сейчас идёт: 0 стоит, 1 полный шаг
local function legs(p: Pose, ph: number, stride: number, knee: number, lift: number, w: number)
	for n, side in SIDES do
		local a = ph + (side == 1 and 0 or pi)
		local s, c = sin(a), cos(a)
		local hip = -stride * s - lift * max(0, c)
		local k = knee * max(0, c) ^ 1.2 + 6 + 9 * max(0, -c) * max(0, s)
		local roll = 16 * max(0, -s) * max(0, -cos(a - 0.9))
		add(p, "Thigh" .. n, hip * w, 0, 0)
		add(p, "Shin" .. n, k * w, 0, 0)
		add(p, "Foot" .. n, (-hip * 0.75 - k * 0.7 + roll - 8 * max(0, s)) * w, 0, 0)
	end
end
local function tails(p: Pose, ph: number, amt: number, back: number)
	for n, side in SIDES do
		local a = ph + (side == 1 and 0 or pi)
		local w = sin(a)
		add(p, "TailFront1" .. n, -amt * max(0, w) * 1.3, 0, 0)
		add(p, "TailFront2" .. n, amt * 0.5 * sin(a - 0.9), 0, 0)
		add(p, "TailBack1" .. n, amt * max(0, -w) + back, 0, 0)
		add(p, "TailBack2" .. n, amt * 0.7 * sin(a - 2.2) + back * 0.7, 0, 0)
	end
	add(p, "Apron1", -amt * abs(sin(ph)) * 0.9, 0, 0)
	add(p, "Apron2", amt * 0.5 * sin(2 * ph - 1), 0, 0)
end

local function walking(t: number, ph: number, w: number): Pose
	local p = stance(t, 1)
	legs(p, ph, 30, 46, 0, w)
	local s, c, a = sin(ph) * w, cos(ph) * w, abs(cos(ph)) * w
	add(p, "Pelvis", 2 * w, 3 * c, 5 * s)
	add(p, "Spine1", 0, -3 * c, -5 * s)
	add(p, "Spine2", 1.5 * a, -2 * c, -6 * s)
	add(p, "Neck", 0, w, 3 * s)
	add(p, "Head", 1.5 * sin(2 * ph) * w, 2 * c, 3 * s)
	add(p, "ArmL", 19 * s, 0, 0)
	add(p, "ArmR", -13 * s, 0, 0)
	add(p, "ForeL", -8 * w - 8 * s, 0, 0)
	add(p, "ForeR", -5 * w + 5 * s, 0, 0)
	add(p, "HandL", 5 * sin(ph - 0.8) * w, 0, 0)
	add(p, "Shears", 7 * sin(ph - 1) * w, 0, 0)
	tails(p, ph, 13 * w, 0)
	return p
end
local function chasing(t: number, ph: number, w: number): Pose
	local p = stance(t, 1.25)
	legs(p, ph, 42, 74, 10, w)
	local s, c = sin(ph) * w, cos(ph) * w
	add(p, "Pelvis", 9 * w, 2 * c, 8 * s)
	add(p, "Spine1", 9, -2 * c, -7 * s)
	add(p, "Spine2", 6, 0, -9 * s)
	add(p, "Neck", 4, 0, 4 * s)
	add(p, "Head", -10 - 9 * w, 3 * c, 4 * s)
	add(p, "ArmL", -84 + 14 * s, -9, 0)
	add(p, "ForeL", -8 - 8 * s, 0, 0)
	add(p, "HandL", -24, 0, 0)
	add(p, "ArmR", -138 - 9 * s, -26, 0)
	add(p, "ForeR", -48 + 8 * s, 0, 0)
	add(p, "HandR", 26, 0, 0)
	add(p, "Shears", 18, 0, 0)
	curl(p, "L", -14 + 8 * c, 8)
	blades(p, 11 + 9 * s)
	tails(p, ph, 20 * w, 16 * w)
	return p
end

-- k — насколько он уже склонился, grab — схватил
local function pull(p: Pose, t: number, k: number, grab: boolean?)
	add(p, "ArmR", -40 - 62 * k, 6 - 34 * k, 0)
	add(p, "ForeR", -52, 0, 0)
	add(p, "HandR", 24, 0, 0)
	add(p, "Shears", 26, 0, 0)
	curl(p, "L", grab and 34 or -20, grab and 40 or 4)
	blades(p, grab and 8 + 12 * abs(sin(t * 11)) or 16)
end

local ACTS: { [string]: (number, State) -> Pose } = {
	-- вытаскивает из укрытия: стоя (шкаф, куст), из-под кровати, склонившись над крышкой (саркофаг, бочка)
	PullStand = function(t, s)
		local p, k = stance(t, 1.15), s.k or 0
		add(p, "Spine1", 7 * k, 0, 0)
		add(p, "Spine2", 6 * k, 0, 0)
		add(p, "Neck", 3 * k, 0, 0)
		add(p, "Head", -13 * k, 13 * k, 0)
		pull(p, t, k, s.grab)
		return p
	end,
	PullLow = function(t, s)
		local p, k = stance(t, 1), s.k or 0
		add(p, "Pelvis", 62 * k, 0, 0)
		add(p, "Spine1", 24 * k, 0, 0)
		add(p, "Spine2", 10 * k, 0, 0)
		add(p, "Neck", -26 * k, 0, 0)
		add(p, "Head", -72 * k, 20 * k, 0)
		for n in SIDES do
			add(p, "Thigh" .. n, -58 * k + (n == "L" and -6 or 6) * k, 0, 0)
			add(p, "Shin" .. n, 82 * k, 0, 0)
			add(p, "Foot" .. n, 24 * k, 0, 0)
		end
		pull(p, t, k * 0.35, s.grab)
		return p
	end,
	PullOver = function(t, s)
		local p, k = stance(t, 1.1), s.k or 0
		add(p, "Pelvis", 16 * k, 0, 0)
		add(p, "Spine1", 18 * k, 0, 0)
		add(p, "Spine2", 16 * k, 0, 0)
		add(p, "Neck", 8 * k, 0, 0)
		add(p, "Head", 6 * k, 12 * k, 0)
		add(p, "ThighL", -26 * k, 0, 0)
		add(p, "ThighR", -12 * k, 0, 0)
		add(p, "ShinL", 16 * k, 0, 0)
		pull(p, t, k, s.grab)
		return p
	end,
	Twirl = function(t)
		local p = stance(t, 0.8)
		local u = math.clamp((t % 3.2 - 0.5) / 2, 0, 1)
		add(p, "ArmR", -34, 10, 0)
		add(p, "ForeR", -58, 0, 12)
		add(p, "HandR", 10, 0, 0)
		add(p, "Head", 13, -6, 9)
		add(p, "Neck", 4, 0, 3)
		add(p, "ArmL", 4, 0, 0)
		add(p, "Shears", -360 * 3 * u * u * (3 - 2 * u) + 4 * sin(t * 3), 0, 0)
		curl(p, "R", 14, 10)
		add(p, "Index1R", -6, -34, 0)
		add(p, "Index2R", 0, -30, 0)
		return p
	end,
	Flowers = function(t)
		local p, w = stance(t, 1.2), sin(t * 0.55)
		add(p, "Spine1", 10, 0, 4 * w)
		add(p, "Spine2", 5, 0, 5 * w)
		add(p, "Head", 14, 9 * sin(t * 0.8), -8)
		add(p, "Neck", 6, 0, 0)
		add(p, "ArmL", -52 + 7 * sin(t * 1.9), 4, 0)
		add(p, "ForeL", -46 + 9 * sin(t * 1.3), 0, 10)
		add(p, "HandL", 18 + 10 * sin(t * 2.3), 0, 0)
		add(p, "ArmR", 6, 0, 0)
		add(p, "ForeR", -8, 0, 0)
		curl(p, "L", 14 + 12 * sin(t * 2.3), 18)
		return p
	end,
	Trim = function(t)
		local p, w = stance(t, 0.7), 11 * sin(t * 0.6)
		local k = sin(t * 0.9) > -0.4 and max(0, sin(t * 6)) or 0.15 -- несколько щелчков, пауза, снова
		add(p, "Spine1", 0, 0, w)
		add(p, "Spine2", 2, 0, w)
		add(p, "Head", 4, 0, -w * 0.6)
		add(p, "ArmR", -66 + 9 * sin(t * 0.9), 4, 10)
		add(p, "ForeR", -26, 0, 8)
		add(p, "Shears", -14, 0, 0)
		add(p, "ArmL", -58, 0, -14)
		add(p, "ForeL", -44, 0, -10)
		add(p, "HandL", 12, 0, 0)
		curl(p, "L", 18, 22)
		blades(p, 24 * k)
		return p
	end,
	Look = function(t)
		return stance(t, 0.85)
	end,
	Inspect = function(t)
		local p = stance(t, 1.1)
		add(p, "Head", -2, 0, 0)
		add(p, "ArmR", -16, 4, 0)
		add(p, "ForeR", -24, 0, 0)
		blades(p, 14 * max(0, sin(t * 1.6)))
		return p
	end,
	Stun = function(t) -- ослеплён: свободная рука у глаз, корпус качает
		local p, w = stance(t, 0.4), sin(t * 5.2)
		add(p, "Spine1", -8, 4 * w, 0)
		add(p, "Spine2", -6, 3 * w, 9 * sin(t * 3.1))
		add(p, "Head", 20, 8 * w, 12 * sin(t * 3.1))
		add(p, "ArmL", -118, 14, 0)
		add(p, "ForeL", -92, 0, 30)
		add(p, "ArmR", -34 + 22 * sin(t * 6.3), -24, 0)
		add(p, "ForeR", -30, 0, 0)
		blades(p, 16 * max(0, sin(t * 9)))
		return p
	end,
	Rise = function(t) -- вылезает из норы: руки впереди, потом распрямляется
		local p, u = stance(t, 1.2), max(0, 1 - t / 2.2)
		add(p, "Spine1", 26 * u, 0, 0)
		add(p, "Spine2", 18 * u, 0, 8 * sin(t * 4) * u)
		add(p, "Head", -30 * u, 0, 0)
		add(p, "ArmL", -120 * u, -10, 0)
		add(p, "ForeL", -30 * u, 0, 0)
		add(p, "ArmR", -96 * u, 10, 0)
		add(p, "ForeR", -26 * u, 0, 0)
		return p
	end,
	Loom = function(t)
		local p, w = stance(t, 1.5), sin(t * 0.9)
		add(p, "Head", 4, 17 * w, 5 * w)
		add(p, "Neck", 4, 6 * w, 0)
		add(p, "Spine2", 4, 3 * w, 0)
		add(p, "ArmL", -46, -10, 0)
		add(p, "ForeL", -58, 0, 6)
		add(p, "HandL", -26, 0, 0)
		add(p, "ArmR", -20, 6, 0)
		add(p, "ForeR", -34, 0, 0)
		curl(p, "L", -26 + 6 * sin(t * 1.4), 6)
		blades(p, 20 * max(0, sin(t * 1.3)))
		return p
	end,
	Listen = function(t)
		local p = stance(t, 1.1)
		add(p, "Head", 2, 23, 14)
		add(p, "Neck", 0, 9, 8)
		add(p, "Spine2", 2, 5, 6)
		add(p, "ArmL", -6, 0, 0)
		add(p, "ForeL", -16, 0, 0)
		add(p, "ArmR", -6, 0, 0)
		return p
	end,
	Dig = function(t)
		local p, d = stance(t, 1.3), sin(t * 2.4)
		add(p, "Pelvis", 16, 0, 0)
		add(p, "Spine1", 20, 0, 0)
		add(p, "Spine2", 14 + 2 * d, 0, 0)
		add(p, "Head", -26, 0, 0)
		add(p, "ThighL", -62, 0, 0)
		add(p, "ShinL", 84, 0, 0)
		add(p, "FootL", -38, 0, 0)
		add(p, "ThighR", -24, 0, 0)
		add(p, "ShinR", 96, 0, 0)
		add(p, "FootR", -16, 0, 0)
		add(p, "ArmL", -34, 0, 0)
		add(p, "ForeL", -20 + 6 * d, 0, 0)
		add(p, "ArmR", -52 + 9 * d, 0, 0)
		add(p, "ForeR", -14 - 9 * d, 0, 0)
		blades(p, 12 * max(0, d))
		return p
	end,
	Squeeze = function(t)
		local p, s = stance(t, 0.5), sin(t * pi / 0.9)
		add(p, "Head", 0, 6, 52)
		add(p, "Neck", 0, 0, 24)
		add(p, "Spine2", -4, 0, 6)
		add(p, "ArmL", -8, -48 - 8 * s, 0)
		add(p, "ForeL", 8, -22, 0)
		add(p, "HandL", 0, -12, 0)
		add(p, "ArmR", -4, 26 - 7 * s, 0)
		add(p, "ForeR", 6, 4, 0)
		add(p, "ThighL", 0, -9 - 9 * s, 0)
		add(p, "ShinL", 0, 6 + 5 * s, 0)
		add(p, "ThighR", 0, 9 - 9 * s, 0)
		add(p, "ShinR", 0, -6 + 5 * s, 0)
		return p
	end,
	Reach = function(t)
		local p, u = stance(t, 1.5), min(1, t / 0.45)
		add(p, "Pelvis", 14 * u, 0, 0)
		add(p, "Spine1", 13 * u, 0, -9 * u)
		add(p, "Spine2", 12 * u, 0, -16 * u)
		add(p, "Head", -30 * u, 0, 16 * u)
		add(p, "Neck", -4 * u, 0, 6 * u)
		add(p, "ArmL", -132 * u, -4, 0)
		add(p, "ForeL", 18 * u, 0, 0)
		add(p, "HandL", -14 * u, 0, 0)
		add(p, "ArmR", 20 * u, 14 * u, 0)
		add(p, "ForeR", -50 * u, 0, 0)
		add(p, "ThighL", -34 * u, 0, 0)
		add(p, "ShinL", 34 * u, 0, 0)
		add(p, "FootL", -10 * u, 0, 0)
		add(p, "ThighR", 20 * u, 0, 0)
		add(p, "ShinR", 8 * u, 0, 0)
		add(p, "FootR", -18 * u, 0, 0)
		curl(p, "L", -14 * u, 4)
		return p
	end,
	-- скример: обе руки на вас, лезвия раскрыты
	Scare = function(t)
		local p = stance(t, 0.6)
		add(p, "Head", 6, 8 * sin(t * 21), 0)
		add(p, "ArmL", -112, -14, 0)
		add(p, "ForeL", -16, 0, 8)
		add(p, "HandL", -40, 0, 0)
		add(p, "ArmR", -128, -20, 0)
		add(p, "ForeR", -34, 0, 0)
		add(p, "Shears", 30, 0, 0)
		curl(p, "L", -12, 26)
		blades(p, 16 + 14 * sin(t * 16))
		return p
	end,
}
-- фартук и передние полы ложатся на поднятое бедро
local function cloth(p: Pose)
	local l, r = p.ThighL[1], p.ThighR[1]
	local up = min(0, min(l, r) + 6)
	add(p, "Apron1", 0, 0, 0)
	add(p, "Apron2", -up * 0.7, 0, 0)
	p.Apron1[1] = min(p.Apron1[1], up * 1.05)
	for n, x in { L = l, R = r } do
		local tail = "TailFront1" .. n
		add(p, tail, 0, 0, 0)
		p[tail][1] = min(p[tail][1], min(0, x + 6) * 0.95)
	end
end

function Rig.goal(s: State): Pose
	local act = s.scare and ACTS.Scare or ACTS[s.act]
	local p = act and act(s.t, s) or (s.chase and chasing or walking)(s.clock, s.phase, s.walk)
	if s.walk > 0.05 and act and s.act ~= "Squeeze" and s.act ~= "Reach" and not s.scare then
		legs(p, s.phase, 25, 42, 0, s.walk) -- занят, но ещё переступает на месте
	end
	local yaw = s.act == "Squeeze" and 0 or math.deg(s.yaw)
	add(p, "Spine1", 0, 0, yaw * 0.12)
	add(p, "Spine2", 0, 0, yaw * 0.2)
	add(p, "Neck", 0, 0, yaw * 0.28)
	add(p, "Head", 0, abs(yaw) * 0.05, yaw * 0.4)
	cloth(p)
	return p
end

---------------------------------------------------------------- скелет
-- опорные точки исходной стойки: вправо X, вверх Y, вперёд -Z
local PELVIS, ARML, ARMR = Vector3.new(0, 4, 0.03), Vector3.new(-0.86, 6.4, 0.12), Vector3.new(0.86, 6.4, 0.12)
local EYES = { Vector3.new(0.289, 7.44, -0.771), Vector3.new(-0.291, 7.457, -0.799) }
local SOLES = {}
for n, s in SIDES do
	SOLES["Foot" .. n] = { Vector3.new(-s * 0.42, 0, 0.4), Vector3.new(-s * 0.42, 0, -0.9) }
end
local function frame(p: Vector3, l: Vector3, r: Vector3): CFrame
	local x = (r - l).Unit
	local y = (l + r) / 2 - p
	y = (y - x * y:Dot(x)).Unit
	return CFrame.fromMatrix(p, x, y, x:Cross(y))
end

-- list: { name, parent (номер в списке), cf (в осях родителя) }; родитель всегда раньше ребёнка.
-- Размер и поворот сетки после загрузки не важны: и то и другое находим по самим костям.
function Rig.new(list: { { name: string, parent: number?, cf: CFrame } }): any
	local rest, at = {}, {}
	for i, b in list do
		rest[i] = b.parent and rest[b.parent] * b.cf or b.cf
		at[b.name] = i
	end
	for _, n in { "Pelvis", "ArmL", "ArmR", "Head", "FootL", "FootR", "ThighL", "ThighR" } do
		if not at[n] then
			return nil, `нет кости {n}` -- в лог
		end
	end
	local size = (rest[at.ArmL].Position - rest[at.Pelvis].Position).Magnitude / (ARML - PELVIS).Magnitude
	-- тело -> сетка
	local fit = frame(rest[at.Pelvis].Position / size, rest[at.ArmL].Position / size, rest[at.ArmR].Position / size) * frame(PELVIS, ARML, ARMR):Inverse()
	local self = setmetatable({ list = list, at = at, size = size, fit = fit, back = fit:Inverse(), turn = {}, spot = {}, cur = {}, from = {}, mix = 1, key = "" }, Rig)
	for i in list do
		local c = self.back * CFrame.new(rest[i].Position / size) * rest[i].Rotation
		self.turn[i], self.spot[i] = c.Rotation, c.Position
	end
	return self
end

-- кратчайший поворот от одного направления к другому
local function arc(a: Vector3, b: Vector3): CFrame
	local u, v = a.Unit, b.Unit
	local axis = u:Cross(v)
	if axis.Magnitude < 1e-4 then
		return CFrame.new()
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(u:Dot(v), -1, 1)))
end

-- Возвращает сдвиги костей, подъём тела и глаза. dt = nil — сразу в позу, без перехода.
function Rig.step(self: any, s: State, dt: number?): ({ CFrame }, number, { CFrame })
	local goal = Rig.goal(s)
	local key = s.scare and "Scare" or ACTS[s.act] and s.act or s.chase and "chase" or "walk"
	if key ~= self.key then
		self.key, self.mix, self.from = key, dt and not s.scare and 0 or 1, self.cur
		for _, a in self.from do
			a[1] = (a[1] + 180) % 360 - 180 -- ножницы могли не докрутиться
		end
	end
	self.mix = min(1, self.mix + (dt or 1) / (s.hands and 0.05 or key == "Reach" and 0.12 or key == "chase" and 0.22 or 0.38))
	local k = self.mix * self.mix * (3 - 2 * self.mix)
	local cur: Pose = {}
	local out, spin, pos = table.create(#self.list), table.create(#self.list), table.create(#self.list)
	local bend: { [number]: CFrame } = {} -- повороты, заданные не позой, а целью для кисти
	for i, b in self.list do
		local g, f = goal[b.name], k < 1 and self.from[b.name] or nil
		local x, y, z = 0, 0, 0
		if g then
			x, y, z = g[1], g[2], g[3]
		end
		if k < 1 then
			local fx, fy, fz = 0, 0, 0
			if f then
				fx, fy, fz = f[1], f[2], f[3]
			end
			x, y, z = fx + (x - fx) * k, fy + (y - fy) * k, fz + (z - fz) * k
		end
		cur[b.name] = { x, y, z }
		local r = CFrame.Angles(0, math.rad(z), 0) * CFrame.Angles(0, 0, math.rad(y)) * CFrame.Angles(math.rad(-x), 0, 0)
		local m = self.turn[i]
		out[i] = m:Inverse() * r * m
		-- где кость окажется: нужно для ступней, глаз и головы
		if b.parent then
			spin[i] = spin[b.parent] * r
			pos[i] = pos[b.parent] + spin[b.parent] * (self.spot[i] - self.spot[b.parent])
		else
			spin[i], pos[i] = r, self.spot[i]
		end
	end
	self.cur = cur
	local function point(name: string, p: Vector3): Vector3
		local i = self.at[name]
		return pos[i] + spin[i] * (p - self.spot[i])
	end
	local low = math.huge
	for foot, ends in SOLES do
		for _, p in ends do
			low = min(low, point(foot, p).Y)
		end
	end
	if s.act == "PullLow" then -- стоит на коленях
		for n, side in SIDES do
			low = min(low, point("Shin" .. n, Vector3.new(-side * 0.4, 2.2, -0.32)).Y)
		end
	end
	if s.hands then
		for n, h in s.hands do
			local a, f, w = self.at["Arm" .. n], self.at["Fore" .. n], self.at["Hand" .. n]
			local from = pos[a]
			local to = pos[w]:Lerp(h.at + Vector3.yAxis * low, h.w) - from
			local l1, l2 = (self.spot[f] - self.spot[a]).Magnitude, (self.spot[w] - self.spot[f]).Magnitude
			local d = math.clamp(to.Magnitude, abs(l1 - l2) + 0.1, (l1 + l2) * 0.995)
			local dir = to.Unit
			-- локоть смотрит вниз и наружу
			local pole = Vector3.new(-SIDES[n] * 0.7, -1, 0.15)
			pole = (pole - dir * pole:Dot(dir)).Unit
			local x = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
			local elbow = dir * x + pole * math.sqrt(max(0, l1 * l1 - x * x))
			local up = arc(self.spot[f] - self.spot[a], elbow) :: CFrame
			local fore = arc(self.spot[w] - self.spot[f], dir * d - elbow) :: CFrame
			bend[a] = spin[self.list[a].parent]:Inverse() * up
			bend[f] = up:Inverse() * fore
		end
		for i, b in self.list do
			local up = b.parent
			if up then
				local m = self.turn[i]
				local r = bend[i] or m * out[i] * m:Inverse()
				if bend[i] then
					out[i] = m:Inverse() * r * m
				end
				spin[i] = spin[up] * r
				pos[i] = pos[up] + spin[up] * (self.spot[i] - self.spot[up])
			end
		end
	end
	local eyes = {}
	for i, p in EYES do
		eyes[i] = CFrame.new(point("Head", p) - Vector3.yAxis * low) * spin[self.at.Head]
	end
	return out, -low, eyes, pos
end

return Rig
