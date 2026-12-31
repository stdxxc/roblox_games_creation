-- Как игрок забирается в укрытие, сидит в нём и выбирается: всё его глазами.
-- Шкаф — распахнул дверцы, шагнул, повернулся, прикрыл; кровать — пригнулся и заполз; куст и бочка — запрыгнул; саркофаг — сдвинул плиту и лёг.
-- Hideout.frame не трогает мир: tests/hideout.luau прогоняет его без Studio. Сами стенки и листья — в Den.luau.
-- Местные оси укрытия: точка на полу, -Z смотрит наружу. Поворот 0 — наружу, 180 — внутрь.
local Den = require(script.Parent:WaitForChild("Den")) :: any

local Hideout = {}

export type Frame = { cam: CFrame, move: { [string]: CFrame }, inside: boolean, free: number }
export type From = { pos: Vector3, yaw: number, pitch: number }

local rad, sin, pi = math.rad, math.sin, math.pi
local V = Vector3.new
local function ease(t: number, a: number, b: number): number
	local u = math.clamp((t - a) / (b - a), 0, 1)
	return u * u * (3 - 2 * u)
end
local function about(p: Vector3, r: CFrame): CFrame
	return CFrame.new(p) * r * CFrame.new(-p)
end
-- плавная линия через точки { время, значение }: без рывков и без перелётов за крайние значения
local function track(keys: { { number } }, t: number): number
	local n = #keys
	if t <= keys[1][1] then
		return keys[1][2]
	elseif t >= keys[n][1] then
		return keys[n][2]
	end
	local i = 1
	while keys[i + 1][1] < t do
		i += 1
	end
	local function slope(j: number): number
		return (keys[j + 1][2] - keys[j][2]) / (keys[j + 1][1] - keys[j][1])
	end
	local function tangent(j: number): number
		if j == 1 or j == n then
			return 0
		end
		local a, b = slope(j - 1), slope(j)
		return a * b <= 0 and 0 or 2 * a * b / (a + b)
	end
	local a, b = keys[i], keys[i + 1]
	local h = b[1] - a[1]
	local u = (t - a[1]) / h
	return (2 * u ^ 3 - 3 * u ^ 2 + 1) * a[2] + (u ^ 3 - 2 * u ^ 2 + u) * h * tangent(i) + (3 * u ^ 2 - 2 * u ^ 3) * b[2] + (u ^ 3 - u ^ 2) * h * tangent(i + 1)
end

---------------------------------------------------------------- дверцы, крышки, ветки
local function doors(deg: number): { [string]: CFrame }
	return { left = about(V(-2.15, 0, -1.4), CFrame.Angles(0, rad(deg), 0)), right = about(V(2.15, 0, -1.4), CFrame.Angles(0, -rad(deg), 0)) }
end
local function coats(move: { [string]: CFrame }, push: number, clock: number)
	for i, g in { "coatL", "coatR" } do
		move[g] = about(V(0, 7.6, 0.35), CFrame.Angles(rad(9) * push + 0.012 * sin(clock * 1.1 + i), 0, rad(7) * push * (i == 1 and -1 or 1)))
	end
end
-- плита: open — отодвинута вглубь, up — приподнята с переднего края и держится на голове
local function slab(open: number, up: number): CFrame
	return CFrame.new(0, 0.04 * open, 2.9 * open) * about(V(0, 2.6, 0), CFrame.Angles(0, -0.16 * open, 0)) * about(V(0, 2.6, 2.2), CFrame.Angles(rad(12) * up, 0, 0))
end
-- крышка бочки: off — снята и прислонена к боку, up — приподнята головой; way — в какую сторону снимать
local function cover(off: number, up: number, way: Vector3, edge: number): CFrame
	local side = Vector3.yAxis:Cross(way)
	local lift = CFrame.new(0, 1.14 * up, 0) * about(V(0, 4.9, 0), CFrame.Angles(rad(9) * up, 0, 0))
	local away = CFrame.new(way * (edge + 0.55) * off + V(0, 1.5 * sin(off * pi) - 1.1 * off, 0)) * about(V(0, 4.9, 0), CFrame.fromAxisAngle(side, rad(76) * off))
	return away * lift
end
local function sway(move: { [string]: CFrame }, part: number, clock: number)
	local w = 0.035 * sin(clock * 0.9) + 0.015 * sin(clock * 2.3)
	move.left = CFrame.new(-1.1 * part + w, 0, 0) * about(V(-1, 0, 0), CFrame.Angles(0, 0, 0.35 * part + w * 0.4))
	move.right = CFrame.new(1.1 * part + w * 0.7, 0, 0) * about(V(1, 0, 0), CFrame.Angles(0, 0, -0.35 * part + w * 0.4))
end
-- листья, взлетевшие при прыжке: from — откуда, t — сколько прошло
local function flies(move: { [string]: CFrame }, from: Vector3, t: number)
	for i = 1, Den.FLIES do
		local a, b, c = (i * 0.618) % 1, (i * 0.377) % 1, (i * 0.831) % 1
		if t > 0 and t < 1.3 then
			local dir = CFrame.Angles(0, (a - 0.5) * 2.6, 0) * from
			local drag = (1 - math.exp(-t * 3.2)) / 3.2
			local p = from * 1.3 + V((c - 0.5) * 1.6, 3.4 + b * 1.8, 0) + dir * (2 + 4 * c) * drag + V(0, (3.5 + 4 * b) * drag - 2.6 * t * t, 0)
			move["fly" .. i] = CFrame.new(p) * CFrame.Angles(t * (5 + 6 * a), t * (4 - 9 * b), a * 6) * CFrame.new(0, 40, 0)
		end
	end
end

---------------------------------------------------------------- сцены
-- Точки пути: { время, x, y, z, поворот от «внутрь» (0) к «наружу» (1), наклон, крен }; ring — x значит расстояние от середины в ту сторону, откуда пришёл игрок.
-- seat — где сидит; swap — когда камера уже внутри и стенки меняются на внутренние; yaw и pitch — сколько можно крутить головой.
-- В out поворот везде наружу, последним идёт настоящая голова игрока.
Hideout.Kinds = {
	Closet = {
		length = 1.5, swap = 0.88, seat = V(0, 5.2, 0.4), yaw = 0.8, up = 0.3, down = 0.3, glow = 0.42,
		enter = function()
			return { { 0.45, 0, 5.05, -3.8, 0, -4, 0 }, { 0.85, 0, 4.85, -0.7, 0.05, -8, 2 }, { 1.12, 0, 5.1, 0.35, 0.5, -3, -2 }, { 1.44, 0, 5.2, 0.4, 1, 0, 0 } }
		end,
		out = 0.95, free = 0.62, tail = 1.35,
		leave = function()
			return { { 0.32, 0, 5.1, -0.5, -2, 0 }, { 0.6, 0, 5, -2.9, -2, 1.5 } }
		end,
		move = function(mode: string, t: number, _: any, clock: number)
			local ajar = 2.4 + 0.7 * sin(clock * 0.8)
			local a = mode == "in" and 106 * ease(t, 0.1, 0.52) + (ajar - 106) * ease(t, 0.98, 1.38) or mode == "out" and ajar + (106 - ajar) * ease(t, 0, 0.3) - 106 * ease(t, 0.85, 1.3) or ajar
			local m = doors(a)
			coats(m, mode == "in" and math.exp(-math.max(0, t - 0.8) * 3) * sin(math.max(0, t - 0.8) * 9) or mode == "out" and 0.5 * sin(t * 8) * math.exp(-t * 3) or 0, clock)
			return m
		end,
		sounds = { { 0.06, "Creak", 0.9, 1.25 }, { 0.62, "Rustle", 0.9, 0.9 }, { 0.98, "Creak", 0.7, 1.5 }, { 1.34, "Knock", 0.7, 1.3 } },
		outs = { { 0, "Creak", 0.9, 1.3 }, { 0.3, "Rustle", 0.6, 1 }, { 1.26, "Knock", 0.7, 1.2 } },
	},
	Bed = {
		length = 1.5, swap = 1, seat = V(0, 0.8, 1.45), yaw = 0.8, up = 0.12, down = 0.12, glow = 0.45, -- seat.Z считается от края кровати
		enter = function(e: number)
			return { { 0.42, 0, 2.9, -e - 2.7, 0, -26, 0 }, { 0.74, 0, 1.15, -e - 1.2, 0, -5, 7 }, { 1.02, 0, 0.8, -e + 1, 0.12, 0, 5 }, { 1.27, 0.1, 0.72, -e + 1.6, 0.65, 2, -3 }, { 1.48, 0, 0.8, -e + 1.45, 1, 0, 0 } }
		end,
		out = 0.9, free = 0.42, tail = 0.9,
		leave = function(e: number)
			return { { 0.3, 0, 0.85, -e + 0.2, 0, -5 }, { 0.52, 0, 1.5, -e - 1.4, 6, 3 } }
		end,
		move = function(mode: string, t: number, c: any, clock: number)
			local up = mode == "out" and ease(t, 0.02, 0.25) or mode == "in" and 1 - ease(t, 1.05, 1.35) or 0
			return { hem = about(V(0, 1.56, 0.12 - c.edge), CFrame.Angles(rad(80) * up + 0.03 * sin(clock * 1.3), 0, 0)) }
		end,
		sounds = { { 0.2, "Rustle", 0.7, 0.8 }, { 0.72, "Creak", 0.6, 0.8 }, { 0.9, "Rustle", 1, 0.7 } },
		outs = { { 0, "Rustle", 0.9, 0.75 }, { 0.45, "Creak", 0.5, 0.9 } },
	},
	Barrel = {
		length = 1.45, swap = 0.7, seat = V(0, 5.55, 0.12), yaw = 0.9, up = 0.14, down = 0.22, glow = 0.36, ring = true,
		enter = function(e: number)
			return { { 0.28, e + 1.8, 4.2, 0, 0, -8, 0 }, { 0.56, e * 0.6, 7.6, 0, 0, -48, 0 }, { 0.72, 0.15, 7.1, 0, 0.12, -56, 3 }, { 0.96, 0, 4.2, 0, 0.62, -14, -4 }, { 1.2, 0, 5.1, 0.1, 0.95, 2, 1 }, { 1.42, 0, 5.55, 0.12, 1, 0, 0 } }
		end,
		out = 1, free = 0.55, tail = 1.25,
		leave = function(e: number)
			return { { 0.2, 0, 5.2, 0.1, 4, 0 }, { 0.45, 0, 7.3, -e * 0.7, -10, 2 }, { 0.62, 0, 6.6, -e - 1.6, -6, 0 } }
		end,
		move = function(mode: string, t: number, c: any, clock: number)
			local off = mode == "in" and ease(t, 0.06, 0.42) * (1 - ease(t, 0.98, 1.36)) or mode == "out" and ease(t, 0, 0.26) * (1 - ease(t, 0.75, 1.2)) or 0
			local up = mode == "in" and ease(t, 0.9, 1.1) or mode == "out" and 1 - ease(t, 0.3, 0.5) or 1 + 0.02 * sin(clock * 1.6)
			return { lid = cover(off, up, c.way, c.edge) }
		end,
		sounds = { { 0.05, "Knock", 0.8, 1.3 }, { 0.5, "Rustle", 0.7, 1.1 }, { 0.94, "Knock", 1.3, 0.7 }, { 1.05, "Creak", 0.6, 1.2 }, { 1.34, "Knock", 0.6, 1.5 } },
		outs = { { 0, "Knock", 0.8, 1.3 }, { 0.3, "Creak", 0.7, 1.1 }, { 1.16, "Knock", 0.8, 1.1 } },
	},
	Bush = {
		length = 1.3, swap = 0.6, seat = V(0, 3.9, -0.3), yaw = 0.8, up = 0.3, down = 0.3, glow = 0.42, ring = true,
		enter = function()
			return { { 0.26, 3.6, 4, 0, 0, -6, 0 }, { 0.5, 2, 6.1, 0, 0, -20, 0 }, { 0.76, 0.3, 3.3, 0, 0.3, -18, 6 }, { 1, 0, 3.4, -0.1, 0.75, -4, -4 }, { 1.27, 0, 3.9, -0.3, 1, 0, 0 } }
		end,
		out = 0.85, free = 0.5, tail = 1.4,
		leave = function()
			return { { 0.16, 0, 3.6, -0.1, 2, 0 }, { 0.42, 0, 5.4, -2, -6, 2 } }
		end,
		move = function(mode: string, t: number, c: any, clock: number)
			local m: { [string]: CFrame } = {}
			local hit = mode == "in" and 0.52 or 0.24
			local since = mode == "in" and t - hit or mode == "out" and t - hit or 99
			local shake = since > 0 and math.exp(-since * 3.4) or 0
			local part = mode == "in" and ease(t, 0.4, 0.6) * (1 - ease(t, 0.95, 1.28)) or mode == "out" and ease(t, 0.02, 0.24) or 0
			sway(m, part, clock)
			m.body = about(V(0, 0, 0), CFrame.Angles(0.09 * shake * sin(since * 21), 0, 0.08 * shake * sin(since * 17)))
			if since < 90 then
				flies(m, mode == "in" and c.dir or V(0, 0, -1), since)
			end
			return m
		end,
		sounds = { { 0.22, "Rustle", 0.6, 1.2 }, { 0.5, "Rustle", 1.6, 0.85 }, { 0.95, "Rustle", 0.9, 1.05 } },
		outs = { { 0.02, "Rustle", 1.3, 0.95 }, { 0.4, "Rustle", 0.8, 1.2 } },
	},
	Tomb = {
		length = 1.75, swap = 0.9, seat = V(0, 2.78, 0.2), yaw = 0.8, up = 0.12, down = 0.16, glow = 0.34,
		enter = function()
			return { { 0.5, 0, 5.3, -4, 0, -30, 0 }, { 0.9, 0, 5.7, -2.2, 0, -50, 2 }, { 1.2, 0, 3.2, -0.6, 0.35, -30, 7 }, { 1.45, 0, 2.5, 0.2, 0.8, -5, -5 }, { 1.7, 0, 2.78, 0.2, 1, 0, 0 } }
		end,
		out = 1.05, free = 0.75, tail = 1.7,
		leave = function()
			return { { 0.38, 0, 3.6, 0, -4, -4 }, { 0.72, 0, 5.8, -2.4, -14, 3 } }
		end,
		move = function(mode: string, t: number, _: any, clock: number)
			local open = mode == "in" and ease(t, 0.12, 0.72) * (1 - ease(t, 1.2, 1.66)) or mode == "out" and ease(t, 0, 0.34) * (1 - ease(t, 0.95, 1.6)) or 0
			local up = mode == "in" and ease(t, 0.95, 1.2) or mode == "out" and 1 - ease(t, 0.6, 0.9) or 1 + 0.015 * sin(clock * 1.6)
			return { lid = slab(open, up) }
		end,
		sounds = { { 0.1, "Groan", 1.3, 0.8 }, { 0.95, "Rustle", 0.8, 0.8 }, { 1.2, "Groan", 0.9, 0.95 }, { 1.62, "Knock", 1, 0.5 } },
		outs = { { 0, "Groan", 1.2, 0.95 }, { 0.5, "Rustle", 0.7, 0.9 }, { 1.52, "Knock", 1.2, 0.5 } },
	},
} :: { [string]: any }

local function wrap(a: number): number
	return (a + pi) % (2 * pi) - pi
end
-- откуда пришёл игрок и как надо повернуться
local function route(s: any, from: From): (Vector3, number, number, number)
	local flat = V(from.pos.X, 0, from.pos.Z)
	local dir = s.ring and flat.Magnitude > 0.4 and flat.Unit or V(0, 0, -1)
	local inward = math.atan2(dir.X, dir.Z) % (2 * pi) -- лицом к середине
	local start = inward + wrap(from.yaw - inward)
	-- разворачиваемся в ту сторону, куда уже смотрим
	local last = inward + wrap(-inward)
	if math.abs(wrap(inward - pi)) < 0.6 then
		last = start > inward and 2 * pi or 0
	end
	return dir, inward, start, last
end

-- mode: "in" — забирается, "sit" — сидит, "out" — выбирается. t — время с начала, clock — общие часы для дыхания и ветра.
-- from — камера в начале (местные оси); head — где сейчас голова игрока, нужна при выходе.
function Hideout.frame(kind: string, mode: string, t: number, edge: number, from: From, head: Vector3?, clock: number): Frame
	local s = Hideout.Kinds[kind]
	local bed = kind == "Bed" and V(0, 0, -edge) or Vector3.zero
	local breath = V(0, 0.03 * sin(clock * 1.6), 0)
	local dir, inward, start, last = route(s, from)
	if mode == "out" then
		start = wrap(from.yaw) -- выбросило, пока ещё поворачивался
	end
	local ctx = { edge = edge, way = -dir, dir = dir }
	if mode == "sit" then
		return { cam = CFrame.new(s.seat + bed + breath), move = s.move(mode, t, ctx, clock), inside = true, free = 1 }
	end
	local rows = mode == "in" and s.enter(edge) or s.leave(edge)
	local keys: { { { number } } } = { {}, {}, {}, {}, {}, {} }
	local p0 = from.pos
	for i, v in { p0.X, p0.Y, p0.Z, start, from.pitch, 0 } do
		table.insert(keys[i], { 0, v })
	end
	for _, r in rows do
		local x, z = r[2], r[4]
		if s.ring and mode == "in" and r[4] == 0 then
			x, z = dir.X * r[2], dir.Z * r[2]
		end
		local vals = mode == "in" and { x, r[3], z, inward + (last - inward) * r[5], rad(r[6]), rad(r[7]) } or { x, r[3], z, 0, rad(r[5]), rad(r[6]) }
		for i, v in vals do
			table.insert(keys[i], { r[1], v })
		end
	end
	if mode == "out" then
		local e = rows[#rows]
		for i, v in { e[2], e[3], e[4], 0, 0, 0 } do
			table.insert(keys[i], { s.out, v })
		end
	end
	local v = {}
	for i = 1, 6 do
		v[i] = track(keys[i], t)
	end
	local at = V(v[1], v[2], v[3])
	if mode == "out" and head then -- дальше камера уже на плечах у игрока, даже если он побежал
		at = at:Lerp(head, ease(t, s.out * 0.45, s.out))
	elseif mode == "in" then
		at += breath * ease(t, s.length - 0.3, s.length)
	end
	local cam = CFrame.new(at) * CFrame.Angles(0, v[4], 0) * CFrame.Angles(v[5], 0, 0) * CFrame.Angles(0, 0, v[6])
	return { cam = cam, move = s.move(mode, t, ctx, clock), inside = mode == "in" and t >= s.swap or mode == "out" and t < s.free, free = mode == "in" and ease(t, s.length - 0.25, s.length) or 1 }
end

---------------------------------------------------------------- мир
local now: any = nil
local others: { any } = {}

local function angles(cf: CFrame): (number, number)
	local l = cf.LookVector
	return math.atan2(-l.X, -l.Z), math.asin(math.clamp(l.Y, -1, 1))
end

-- напарник ещё не закончил с этой же дверцей: сразу ставим её на место
local function settle(hide: CFrame)
	for i = #others, 1, -1 do
		if (others[i].hide.Position - hide.Position).Magnitude < 1 then
			for _, m in others[i].moved do
				m.part.CFrame = m.cf
			end
			table.remove(others, i)
		end
	end
end

-- hide — точка на полу укрытия, cam — камера сейчас, play(имя, громкость, высота)
function Hideout.enter(kind: string, hide: CFrame, map: Instance, cam: CFrame, play: (string, number, number) -> ())
	settle(hide)
	local o = Den.open(kind, hide, map)
	local at = hide:ToObjectSpace(cam)
	local yaw, pitch = angles(at)
	now = { kind = kind, mode = "in", hide = hide, edge = o.edge, from = { pos = at.Position, yaw = yaw, pitch = pitch }, t = 0, heard = 0, play = play }
end
-- выбраться
function Hideout.leave()
	local n = now
	if n and n.mode ~= "out" then
		local f = Hideout.frame(n.kind, n.mode, n.t, n.edge, n.from, nil, os.clock())
		local yaw, pitch = angles(f.cam)
		n.from, n.mode, n.t, n.heard = { pos = f.cam.Position, yaw = yaw, pitch = pitch }, "out", 0, 0
	end
end
function Hideout.length(kind: string): number
	return Hideout.Kinds[kind].length
end
-- сколько можно повернуть голову: вбок, вверх, вниз
function Hideout.limits(): (number, number, number)
	local s = now and Hideout.Kinds[now.kind]
	if not s then
		return 0.75, 0.3, 0.3
	end
	return s.yaw, s.up, s.down
end
-- "in", "sit", "out", "tail" (уже снаружи, дверца ещё закрывается) или nil
function Hideout.mode(): string?
	return now and (now.mode == "out" and now.t >= Hideout.Kinds[now.kind].out and "tail" or now.mode)
end
-- светит ли фонарик: внутри он погашен
function Hideout.lamp(): boolean
	if not now then
		return true
	end
	return now.mode == "in" and now.t < Hideout.Kinds[now.kind].swap + 0.2 or now.mode == "out" and now.t > 0.3
end
-- keep — мебель остаётся открытой: сейчас начнётся сцена вытаскивания
function Hideout.stop(keep: boolean?)
	now = nil
	if not keep then
		Den.close()
	end
end

-- напарник забирается или выбирается: у шкафа и саркофага видно дверцы, у куста — как он качнулся
function Hideout.witness(kind: string, hide: CFrame, map: Instance)
	settle(hide)
	if now and (now.hide.Position - hide.Position).Magnitude < 1 then
		Hideout.stop()
	end
	if #others < 4 then
		table.insert(others, { kind = kind, hide = hide, moved = Den.scan(kind, hide, map), t = 0 })
	end
end
local function watch(dt: number)
	for i = #others, 1, -1 do
		local w = others[i]
		w.t += dt
		local open = ease(w.t, 0.05, 0.45) * (1 - ease(w.t, 0.95, 1.4))
		local shake = math.exp(-w.t * 3) * sin(w.t * 19)
		local move = w.kind == "Closet" and doors(106 * open) or w.kind == "Tomb" and { lid = slab(open, 0) } or w.kind == "Bush" and { body = CFrame.Angles(0.08 * shake, 0, 0.06 * shake) } or {}
		for _, m in w.moved do
			if move[m.group] then
				m.part.CFrame = w.t < 1.5 and w.hide * move[m.group] * m.at or m.cf
			end
		end
		if w.t >= 1.5 then
			table.remove(others, i)
		end
	end
end

-- каждый кадр; head — голова игрока в мире. Возвращает камеру, пока она нужна, и насколько слушается мышь.
function Hideout.step(dt: number, head: Vector3?): (CFrame?, number)
	watch(dt)
	local n = now
	if not n then
		return nil, 1
	end
	n.t += dt
	local s = Hideout.Kinds[n.kind]
	if n.mode == "in" and n.t >= s.length then
		n.mode, n.t = "sit", 0
	end
	if n.mode == "out" and n.t >= s.tail then
		now = nil
		Den.close()
		return nil, 1
	end
	local clock = os.clock()
	local f = Hideout.frame(n.kind, n.mode, n.t, n.edge, n.from, head and n.hide:PointToObjectSpace(head), clock)
	Den.pose(f.move, f.inside)
	local k = n.mode == "in" and ease(n.t, s.swap, s.length) or n.mode == "out" and 1 - ease(n.t, 0.1, s.free) or 1
	Den.glow(f.cam.Position - V(0, 0.5, 0), s.glow * k)
	for i, e in n.mode == "in" and s.sounds or n.mode == "out" and s.outs or {} do
		if i > n.heard and n.t >= e[1] then
			n.heard = i
			n.play(e[2], e[3], e[4])
		end
	end
	if n.mode == "out" and n.t >= s.out then
		return nil, 1
	end
	return n.hide * f.cam, f.free
end

return Hideout
