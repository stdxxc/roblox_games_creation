-- Садовник вытаскивает игрока из укрытия: шкаф, кровать, саркофаг, бочка, куст. Всё видно глазами игрока.
-- Расчёт кадра (Pull.frame) не трогает мир: tests/pull.luau прогоняет его без Studio.
-- Местные оси укрытия: точка на полу, -Z смотрит наружу.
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
local ID = CFrame.new()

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
		move = function()
			return {}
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
			return { gone = CFrame.new(0, -300, 0), lid = CFrame.new(u * 3.4, shake + 1.5 * sin(u * 2.4), u * 0.9) * about(Vector3.new(0, 5.1, 0), CFrame.Angles(0, 0, -rad(100) * u)) }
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
	return { t = t, cam = cam, lamp = lamp, base = base, act = s.act, k = ease(t, kind == "Closet" and 0.6 or s.open + 0.1, s.grab), grab = t >= s.grab, hands = hands, move = s.move(t), dark = t < s.open + 0.05 }
end

-- какие детали мебели двигаются: имя группы по месту детали в местных осях
function Pull.group(kind: string, p: Vector3, size: Vector3): string?
	local big = max(size.X, size.Y, size.Z)
	if kind == "Closet" then
		if math.abs(p.X) < 2.4 and p.Y > 0.6 and p.Y < 8.3 and p.Z < -1.25 and p.Z > -1.95 and big < 8 and big > 0.3 then
			return p.X < 0 and "left" or "right"
		end
	elseif kind == "Tomb" then
		if math.abs(p.X) < 4.3 and math.abs(p.Z) < 2.4 and p.Y > 2.55 and p.Y < 5 and big < 9 then
			return "lid"
		end
	elseif kind == "Barrel" then
		-- обруч — сплошной диск, изнутри было бы видно его дно
		if math.abs(p.X) < 0.4 and math.abs(p.Z) < 0.4 and p.Y > 0.5 and p.Y < 5 and big > 3 and min(size.X, size.Y, size.Z) < 0.6 then
			return "gone"
		end
	end
	return nil
end

-- чего на карте нет, а изнутри видно: крышка и клёпки бочки, ветки перед лицом
export type Extra = { size: Vector3, cf: CFrame, color: Color3, mat: string, shape: string?, group: string? }
function Pull.extras(kind: string, edge: number): { Extra }
	local out: { Extra } = {}
	if kind == "Barrel" then
		local r = edge - 0.14
		table.insert(out, { size = Vector3.new(0.22, r * 2, r * 2), cf = CFrame.new(0, 5.06, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromRGB(58, 42, 28), mat = "WoodPlanks", shape = "Cylinder", group = "lid" })
		local n = 14
		for i = 1, n do
			local c = 0.85 + 0.3 * ((i * 7) % 5) / 5
			table.insert(out, { size = Vector3.new(2 * r * math.tan(math.pi / n) + 0.03, 5, 0.12), cf = CFrame.Angles(0, i / n * 2 * math.pi, 0) * CFrame.new(0, 2.6, r - 0.05), color = Color3.fromRGB(52 * c, 37 * c, 24 * c), mat = "Wood" })
		end
	elseif kind == "Bush" then
		for i = 1, 34 do
			local side = i % 2 == 0 and 1 or -1
			local a, b, c = (i * 0.618) % 1, (i * 0.377) % 1, (i * 0.731) % 1
			local g = 0.7 + 0.5 * b
			table.insert(out, {
				size = Vector3.new(0.7 + 0.5 * a, 0.12, 0.45 + 0.4 * b), cf = CFrame.new(side * (0.12 + 1.25 * a), 2.6 + 2.9 * b, -1.75 - 0.5 * c) * CFrame.Angles(a * 6, b * 6, c * 6),
				color = Color3.fromRGB(34 * g, 56 * g, 28 * g), mat = "LeafyGrass", group = side < 0 and "left" or "right",
			})
		end
	end
	return out
end

---------------------------------------------------------------- мир
local now: any = nil
Pull.face = nil :: CFrame? -- голова Садовника в мире, её каждый кадр сообщает GardenerView

-- hide — точка на полу укрытия, map — карта; play(имя, громкость, высота)
function Pull.start(kind: string, hide: CFrame, map: Instance, play: (string, number, number) -> ()): boolean
	if not Pull.Kinds[kind] then
		return false
	end
	Pull.stop()
	local inv = hide:Inverse()
	local edge, moved = 2, {}
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and (d.Position - hide.Position).Magnitude < 9 then
			local p = inv * d.Position
			if d.Transparency < 0.95 then
				local g = Pull.group(kind, p, d.Size)
				if g then
					table.insert(moved, { part = d, cf = d.CFrame, at = inv * d.CFrame, group = g })
				end
			end
			if math.abs(p.X) < 0.4 and math.abs(p.Z) < 0.4 then
				if kind == "Bed" and p.Y > 1.7 and p.Y < 2.3 and d.Size.X > 8 then
					edge = d.Size.Z / 2
				elseif kind == "Barrel" and d.Size.X > 5 and d.Size.Y < 4.3 then
					edge = d.Size.Y / 2
				end
			end
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "PullProps"
	for _, e in Pull.extras(kind, edge) do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.Color, p.Material = e.size, e.color, (Enum.Material :: any)[e.mat]
		if e.shape then
			p.Shape = (Enum.PartType :: any)[e.shape]
		end
		p.CFrame = hide * e.cf
		p.Parent = folder
		if e.group then
			table.insert(moved, { part = p, cf = p.CFrame, at = e.cf, group = e.group })
		end
	end
	folder.Parent = workspace
	-- сколько места, чтобы встать перед укрытием и не войти в стену
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true
	local out = (kind == "Bed" or kind == "Barrel") and edge + 0.3 or kind == "Tomb" and 2.6 or 1.9
	local hit = workspace:Raycast(hide * Vector3.new(0, 3.2, -out), hide:VectorToWorldSpace(Vector3.new(0, 0, -8)), params)
	local room = hit and out + hit.Distance - 0.9 or 99
	now = { kind = kind, hide = hide, inv = inv, moved = moved, folder = folder, edge = edge, room = room, play = play, t = 0, heard = 0, eye = nil }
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
	for _, m in n.moved do
		m.part.CFrame = n.hide * (f.move[m.group] or ID) * m.at
	end
	for i, e in s.sounds do
		if i > n.heard and n.t >= e[1] then
			n.heard = i
			n.play(e[2], e[3], e[4])
		end
	end
	f.cam, f.base, f.lamp = n.hide * f.cam, n.hide * f.base, n.hide * f.lamp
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
		for _, m in now.moved do
			m.part.CFrame = m.cf
		end
		now.folder:Destroy()
		now = nil
	end
end

return Pull
