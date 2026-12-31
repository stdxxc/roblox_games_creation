-- Садовник вытаскивает игрока из укрытия: шкаф, кровать, саркофаг, бочка, куст. Всё видно глазами игрока.
-- Расчёт кадра (Pull.frame) не трогает мир: tests/pull.luau прогоняет его без Studio.
-- Местные оси укрытия: точка на полу, -Z смотрит наружу.
local Den = require(script.Parent:WaitForChild("Den")) :: any

local Pull = {}

export type Frame = { t: number, cam: CFrame, base: CFrame, act: string, k: number, grab: boolean, hands: { [string]: { at: Vector3, w: number } }, move: { [string]: CFrame }, lamp: CFrame, dark: boolean }

local rad, sin, max, min = math.rad, math.sin, math.max, math.min
local function ease(t: number, a: number, b: number): number
	local u = math.clamp((t - a) / (b - a), 0, 1)
	return u * u * (3 - 2 * u)
end
-- рывок: резко с места, в конце мягко
local function yank(t: number, a: number, b: number): number
	local u = math.clamp((t - a) / (b - a), 0, 1)
	return 1 - (1 - u) ^ 2.6
end
local function about(p: Vector3, r: CFrame): CFrame
	return CFrame.new(p) * r * CFrame.new(-p)
end
-- то же, что CFrame.lookAt; своя, потому что в Lune (тесты) та смотрит в обратную сторону
local function toward(from: Vector3, to: Vector3): CFrame
	local back = (from - to).Unit
	local right = Vector3.yAxis:Cross(back).Unit
	return CFrame.fromMatrix(from, right, back:Cross(right), back)
end

-- open — укрытие начинает открываться, hand — тянется рука, grab — схватил, out — вытащил, stop — конец сцены.
-- far — где он стоит, near — ближе этого не подойдёт; eye и aim — откуда и куда смотрит игрок.
Pull.Kinds = {
	Closet = {
		act = "PullStand", open = 0.42, hand = 0.78, grab = 1.08, out = 1.6, stop = 2.1, far = 5.9, near = 4.4,
		eye = Vector3.new(0, 5.2, -0.5), aim = Vector3.new(0, 5.3, -6),
		move = function(t: number)
			local shake = t < 0.42 and rad(1.6) * math.abs(sin(t * 38)) * ease(t, 0.05, 0.3) or 0
			local a = shake + rad(112) * yank(t, 0.42, 0.72)
			return { left = about(Vector3.new(-2.15, 0, -1.4), CFrame.Angles(0, a, 0)), right = about(Vector3.new(2.15, 0, -1.4), CFrame.Angles(0, -a, 0)) }
		end,
		sounds = { { 0.02, "Knock", 1.2, 1.1 }, { 0.2, "Knock", 1.4, 0.95 }, { 0.42, "Door", 1.8, 1.3 }, { 1.08, "Scream", 1, 1 }, { 1.1, "Rustle", 1.4, 0.8 } },
	},
	Bed = {
		act = "PullLow", open = 0.4, hand = 1.05, grab = 1.32, out = 1.9, stop = 2.35, far = 4.7, near = 4.2,
		eye = Vector3.new(0, 0.95, 0.75), aim = Vector3.new(0, 1.0, -5), -- eye.Z и расстояния считаются от края кровати
		move = function(t: number, edge: number) -- край покрывала он задирает, чтобы заглянуть
			return { hem = about(Vector3.new(0, 1.56, 0.12 - edge), CFrame.Angles(rad(115) * yank(t, 0.4, 0.8), 0, 0)) }
		end,
		sounds = { { 0.02, "Creak", 1.3, 0.9 }, { 0.45, "Groan", 1.2, 1.1 }, { 1.32, "Scream", 1, 1 }, { 1.34, "Rustle", 1.6, 0.7 } },
	},
	Tomb = {
		act = "PullOver", open = 0.35, hand = 1.12, grab = 1.42, out = 1.98, stop = 2.45, far = 3.7, near = 3.5,
		eye = Vector3.new(0, 1.35, 0.5), aim = Vector3.new(0, 6, -1.6),
		move = function(t: number)
			local s = ease(t, 0.35, 1.0)
			local tip = ease(t, 0.85, 1.25)
			return { lid = CFrame.new(0, 0.05, s * 3.6 + tip * 0.5) * about(Vector3.new(0, 2.6, 0), CFrame.Angles(0, s * -0.16, 0)) * about(Vector3.new(0, 2.6, -1.4), CFrame.Angles(rad(38) * tip, 0, 0)) }
		end,
		sounds = { { 0.02, "Knock", 1.3, 0.6 }, { 0.32, "Groan", 2, 0.75 }, { 1.2, "Knock", 2, 0.45 }, { 1.42, "Scream", 1, 1 }, { 1.44, "Rustle", 1.4, 0.8 } },
	},
	Barrel = {
		act = "PullOver", open = 0.4, hand = 0.95, grab = 1.22, out = 1.8, stop = 2.25, far = 3.6, near = 3.2,
		eye = Vector3.new(0, 2.5, 0.35), aim = Vector3.new(0, 7.2, -1.7),
		move = function(t: number)
			local shake = t < 0.4 and math.abs(sin(t * 34)) * 0.05 * ease(t, 0.05, 0.3) or 0
			local u = yank(t, 0.4, 0.95)
			return { lid = CFrame.new(u * 3.4, shake + 1.5 * sin(u * 2.4), u * 0.9) * about(Vector3.new(0, 5.1, 0), CFrame.Angles(0, 0, -rad(100) * u)) }
		end,
		sounds = { { 0.02, "Knock", 1.3, 1.2 }, { 0.22, "Knock", 1.5, 1 }, { 0.4, "Creak", 1.6, 1.2 }, { 1.22, "Scream", 1, 1 }, { 1.24, "Rustle", 1.4, 0.8 } },
	},
	Bush = {
		act = "PullStand", open = 0.3, hand = 0.8, grab = 1.05, out = 1.5, stop = 1.95, far = 5.9, near = 4.4,
		eye = Vector3.new(0, 3.9, -0.6), aim = Vector3.new(0, 5, -6),
		move = function(t: number)
			local w = sin(t * 26) * 0.05 * (1 - ease(t, 0.3, 0.6))
			local u = yank(t, 0.3, 0.7)
			return { left = CFrame.new(w - u * 1.9, 0, u * 0.5), right = CFrame.new(w + u * 1.9, 0, u * 0.5) }
		end,
		sounds = { { 0.02, "Rustle", 1.4, 1 }, { 0.3, "Rustle", 2, 0.75 }, { 1.05, "Scream", 1, 1 }, { 1.07, "Rustle", 1.6, 0.6 } },
	},
} :: { [string]: any }

-- Кадр в местных осях. edge — расстояние от середины укрытия до края, room — сколько места перед ним,
-- face и eye — голова (глаза) Садовника и камера в прошлом кадре.
function Pull.frame(kind: string, t: number, edge: number, room: number, face: CFrame?, eye: Vector3?): Frame
	local s = Pull.Kinds[kind]
	local off = (kind == "Bed" or kind == "Barrel") and edge or 0
	local stand = off + math.clamp(room - off, s.near - 1, s.far)
	if kind == "Barrel" then
		stand = off + math.clamp(room - off, 1.4, s.far - 1.8)
	end
	local base = toward(Vector3.new(0, 0, -stand), Vector3.zero)
	local from = s.eye - Vector3.new(0, 0, kind == "Bed" and off or 0)
	local aim = s.aim - Vector3.new(0, 0, kind == "Bed" and off or 0)
	local look = face and face.Position or aim
	-- в конце лицо вплотную: камера перед ним там, куда повёрнута голова, иначе её закроют поля шляпы
	local close = (face or toward(aim, from)) * Vector3.new(0, -0.12, -1.45 + 0.25 * ease(t, s.out, s.stop))
	local k = yank(t, s.grab + 0.06, s.out)
	local at = from:Lerp(close, k)
	at += Vector3.new(0.16 * sin(k * math.pi), kind == "Bed" and 0 or -0.35 * sin(k * math.pi), 0) -- тащит не по линейке
	local watch = aim:Lerp(look, ease(t, s.open + 0.1, s.grab))
	local jolt = t > s.grab and math.exp(-(t - s.grab) * 5) or 0
	local cam = toward(at, watch) * CFrame.Angles(0.05 * jolt * sin(t * 47), 0.05 * jolt * sin(t * 39), rad(kind == "Bed" and 26 or 13) * sin(k * math.pi) + 0.05 * jolt * sin(t * 31))
	-- рука держит чуть ниже лица игрока
	local grip = (eye or from) + Vector3.new(0.1, -0.75 - 0.5 * k, -0.55 + 0.25 * k)
	local hands: { [string]: { at: Vector3, w: number } } = { L = { at = grip, w = ease(t, s.hand, s.grab) } }
	if kind == "Bush" and t < s.grab then -- сначала раздвигает ветки обеими руками
		local u = ease(t, 0.3, 0.7)
		local part = ease(t, 0.05, 0.3) * (1 - ease(t, 0.7, 0.95))
		local reach = -stand + 3.3
		hands.L.at = grip:Lerp(Vector3.new(0.3 + 1.3 * u, 4.6, reach), part)
		hands.L.w = max(hands.L.w, part)
		hands.R = { at = Vector3.new(-0.3 - 1.4 * u, 4.7, reach), w = part }
	end
	-- фонарик светит с двух шагов от лица: из глубины мебели луч упёрся бы в её стенку, а сбоку — в руку
	local back = at - look
	local lamp = toward(look + back.Unit * min(back.Magnitude, kind == "Bed" and 1.6 or 2.1) + Vector3.new(0.35, -0.1, 0), look)
	return { t = t, cam = cam, lamp = lamp, base = base, act = s.act, k = ease(t, kind == "Closet" and 0.6 or s.open + 0.1, s.grab), grab = t >= s.grab, hands = hands, move = s.move(t, edge), dark = t < s.open + 0.05 }
end

---------------------------------------------------------------- мир
local now: any = nil
Pull.face = nil :: CFrame? -- голова Садовника в мире, её каждый кадр сообщает GardenerView

-- hide — точка на полу укрытия, map — карта; play(имя, громкость, высота); from — откуда камера уходит к началу сцены
function Pull.start(kind: string, hide: CFrame, map: Instance, play: (string, number, number) -> (), from: CFrame?): boolean
	if not Pull.Kinds[kind] then
		return false
	end
	now = nil
	local edge = Den.open(kind, hide, map).edge
	-- сколько места, чтобы встать перед укрытием и не войти в стену
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true
	local out = (kind == "Bed" or kind == "Barrel") and edge + 0.3 or kind == "Tomb" and 2.6 or 1.9
	local hit = workspace:Raycast(hide * Vector3.new(0, 3.2, -out), hide:VectorToWorldSpace(Vector3.new(0, 0, -8)), params)
	local room = hit and out + hit.Distance - 0.9 or 99
	now = { kind = kind, hide = hide, inv = hide:Inverse(), edge = edge, room = room, play = play, t = 0, heard = 0, eye = nil, from = from, was = Den.places() }
	Pull.face = nil
	return true
end

-- продвигает сцену; nil — закончилась
function Pull.step(dt: number): Frame?
	local n = now
	if not n then
		return nil
	end
	n.t += dt
	local s = Pull.Kinds[n.kind]
	local f = Pull.frame(n.kind, min(n.t, s.stop), n.edge, n.room, Pull.face and n.inv * Pull.face, n.eye)
	n.eye = f.cam.Position
	local k = ease(n.t, 0, 0.28) -- пригибается с того места, где сидел
	Den.pose(f.move, true, n.was, k)
	for i, e in s.sounds do
		if i > n.heard and n.t >= e[1] then
			n.heard = i
			n.play(e[2], e[3], e[4])
		end
	end
	f.cam, f.base, f.lamp = n.hide * f.cam, n.hide * f.base, n.hide * f.lamp
	if n.from and k < 1 then
		f.cam = n.from:Lerp(f.cam, k)
	end
	for _, h in f.hands do
		h.at = f.base:PointToObjectSpace(n.hide * h.at)
	end
	return f
end

-- сколько длится
function Pull.length(kind: string): number
	return Pull.Kinds[kind].stop
end

-- возвращает мебель на место
function Pull.stop()
	if now then
		Den.close()
		now = nil
	end
end

return Pull
