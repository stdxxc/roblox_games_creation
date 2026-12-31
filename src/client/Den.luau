-- Укрытие изнутри: настоящие стенки, дверцы, клёпки и листья вместо рисунка на экране.
-- Всё ставится только у этого игрока и только пока он внутри: у остальных мебель прежняя.
-- Местные оси укрытия: точка на полу, -Z смотрит наружу. Den.group, Den.extras и Den.hidden не трогают мир.
local Den = {}

-- when: "in" — видна только когда игрок уже внутри. paint — взять цвет и материал у настоящей детали этой группы.
-- tone — темнее или светлее неё. mesh и s — модель из набора и её растяжение; size — чем заменить, если набор не загрузился.
export type Extra = { size: Vector3, cf: CFrame, color: Color3, mat: string, shape: string?, group: string?, when: string?, paint: string?, tone: number?, mesh: string?, s: Vector3? }

local rad, sin, cos, pi, max, min, abs = math.rad, math.sin, math.cos, math.pi, math.max, math.min, math.abs
local V, C = Vector3.new, CFrame.new
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local function mix(i: number, k: number): number -- число от 0 до 1, всегда одно и то же
	return (i * k) % 1
end
Den.FLIES = 16 -- листьев, которые взлетают при прыжке в куст

---------------------------------------------------------------- настоящая мебель
-- left, right — дверцы, lid — плита, body — корпус; p — место детали в местных осях
function Den.group(kind: string, p: Vector3, size: Vector3): string?
	local big, small = max(size.X, size.Y, size.Z), min(size.X, size.Y, size.Z)
	local axis = abs(p.X) < 0.45 and abs(p.Z) < 0.45
	if kind == "Closet" then
		if abs(p.X) < 2.4 and p.Y > 0.6 and p.Y < 8.3 and p.Z < -1.25 and p.Z > -1.95 and big < 8 and big > 0.3 then
			return p.X < 0 and "left" or "right"
		elseif axis and p.Y > 3.8 and p.Y < 9.2 and big > 4.6 and big < 10 and small > 0.4 and small < 3.5 then
			return "body"
		end
	elseif kind == "Tomb" then
		if abs(p.X) < 4.3 and abs(p.Z) < 2.4 and p.Y > 2.55 and p.Y < 5 and big < 9 then
			return "lid"
		elseif axis and p.Y > 1 and p.Y < 1.6 and big > 7 and big < 9 then
			return "body"
		end
	elseif kind == "Barrel" then
		local tall = min(abs(size.X - 5.2), abs(size.Y - 5.2), abs(size.Z - 5.2)) < 0.04
		if axis and p.Y > 0.5 and p.Y < 5 and big > 3 and big < 6 and (small < 0.6 or tall) then
			return "body"
		end
	elseif kind == "Bush" then
		if axis and p.Y > 2 and p.Y < 3.6 and big > 4.5 and big < 7 then
			return "body"
		end
	end
	return nil
end
-- какие настоящие детали прячутся
function Den.hidden(kind: string, group: string, inside: boolean): boolean
	return group == "body" and kind ~= "Bush" or kind == "Closet" and inside and group ~= "body"
end

---------------------------------------------------------------- то, чего на карте нет
local WOOD, STONE, LEAF = rgb(66, 47, 33), rgb(96, 98, 106), rgb(40, 62, 32)
-- edge — расстояние от середины укрытия до края (у кровати и бочки)
function Den.extras(kind: string, edge: number): { Extra }
	local out: { Extra } = {}
	local function add(sx: number, sy: number, sz: number, cf: CFrame, color: Color3, mat: string, o: any?): any
		local e: any = o or {}
		e.size, e.cf, e.color, e.mat = V(sx, sy, sz), cf, color, mat
		table.insert(out, e)
		return e
	end
	if kind == "Closet" then
		local function body(sx: number, sy: number, sz: number, x: number, y: number, z: number)
			add(sx, sy, sz, C(x, y, z), WOOD, "Wood", { paint = "body" })
		end
		for _, s in { -1, 1 } do
			body(0.16, 7.7, 2.74, s * 2.32, 4.55, 0.03)
			body(0.36, 7.3, 0.22, s * 2.3, 4.5, -1.42)
			for _, z in { -1.1, 1.1 } do
				body(0.36, 0.36, 0.36, s * 2.15, 0.18, z)
			end
		end
		body(4.8, 7.7, 0.14, 0, 4.55, 1.33)
		body(5, 0.55, 2.9, 0, 0.6, 0)
		body(4.6, 0.3, 0.2, 0, 8.22, -1.3)
		body(5.1, 0.22, 3, 0, 8.42, 0)
		body(5.34, 0.26, 3.24, 0, 8.68, 0)
		body(4.6, 0.2, 2.6, 0, 8.9, 0)
		for i = 0, 9 do -- резной верх
			local h = 0.1 + 0.62 * sin((i + 0.5) / 10 * pi) ^ 1.5
			body(0.44, h, 0.22, -1.98 + i * 0.44, 8.85 + h / 2, -1.31)
		end
		for x = -1.8, 1.8, 0.9 do -- стыки досок задней стенки
			add(0.05, 7.4, 0.03, C(x, 4.5, 1.25), rgb(20, 14, 10), "Wood")
		end
		add(4.5, 0.13, 0.13, C(0, 7.75, 0.35), rgb(92, 80, 58), "CorrodedMetal", { shape = "Cylinder" })
		-- одежда по бокам
		for i, q in { { -1.98, 0.3, 4.3, rgb(52, 56, 42) }, { -1.66, 0.42, 3.7, rgb(70, 36, 34) }, { -1.36, 0.36, 4.6, rgb(44, 42, 48) }, { 1.52, 0.34, 4.4, rgb(78, 62, 44) }, { 1.94, 0.4, 3.9, rgb(40, 48, 56) } } :: { any } do
			local at = C(q[1], 7.55, q[2]) * CFrame.Angles(0, (mix(i, 0.618) - 0.5) * 0.24, 0)
			local g = q[1] < 0 and "coatL" or "coatR"
			local dark = q[4]:Lerp(Color3.new(), 0.25)
			add(0.2, 0.24, 1.3, at * C(0, -0.3, 0), q[4], "Fabric", { group = g })
			for k, z in { -0.44, 0.02, 0.46 } do -- складки
				add(0.24 + 0.05 * (k % 2), q[3], 0.5, at * C(0.05 * (k - 2), -0.4 - q[3] / 2, z) * CFrame.Angles(0, (k - 2) * 0.3, 0), k == 2 and dark or q[4], "Fabric", { group = g })
			end
			add(0.05, 0.4, 0.05, at * C(0, 0, 0), rgb(120, 116, 104), "Metal", { group = g })
		end
		-- дверцы: рама, внизу филёнка, сверху планки со щелями
		for _, s in { -1, 1 } do
			local function door(sx: number, sy: number, sz: number, x: number, y: number, tilt: number?)
				add(sx, sy, sz, C(s * x, y, -1.46) * CFrame.Angles(tilt or 0, 0, 0), WOOD, "Wood", { paint = "left", group = s < 0 and "left" or "right", when = "in" })
			end
			door(0.26, 7.3, 0.2, 2.02, 4.4)
			door(0.2, 7.3, 0.2, 0.2, 4.4)
			door(1.66, 0.4, 0.18, 1.1, 0.95)
			door(1.66, 0.34, 0.18, 1.1, 4.42)
			door(1.66, 0.36, 0.18, 1.1, 7.87)
			door(1.66, 3.2, 0.08, 1.1, 2.7)
			for i = 0, 6 do
				door(1.68, 0.055, 0.24, 1.1, 4.83 + i * 0.43, 0.3)
			end
		end
	elseif kind == "Bed" then
		for i = 0, 8 do -- поперечины и просевший между ними матрас
			local x = -4 + i
			add(0.42, 0.1, edge * 2 - 0.5, C(x, 1.62, 0), rgb(74, 54, 36), "Wood", { when = "in" })
			if i < 8 then
				local sag = 0.1 + 0.12 * mix(i + 1, 0.618)
				add(0.62, sag, edge * 2 - 0.8, C(x + 0.5, 1.7 - sag / 2, 0), rgb(92, 86, 74), "Fabric", { when = "in" })
			end
		end
		for i = 0, 43 do -- рваный край покрывала
			local h = 0.26 + 0.14 * sin(i * 0.7) + 0.2 * mix(i + 3, 0.618) + (i % 9 == 4 and 0.14 or 0)
			local c = 0.85 + 0.3 * mix(i, 0.377)
			add(0.21 + 0.05 * mix(i, 0.271), h, 0.04, C(-4.4 + i * 0.205, 1.56 - h / 2, -edge + 0.12 + 0.05 * (i % 2)) * CFrame.Angles(0, 0, (mix(i, 0.731) - 0.5) * 0.16), rgb(58 * c, 30 * c, 30 * c), "Fabric", { group = "hem", when = "in" })
		end
		add(2, 0.8, 1.2, C(2.9, 0.41, 0.2) * CFrame.Angles(0, 0.35, 0), rgb(76, 50, 34), "Fabric", { when = "in" }) -- чемодан
		for _, x in { -0.6, 0.6 } do
			add(0.16, 0.84, 1.24, C(2.9, 0.41, 0.2) * CFrame.Angles(0, 0.35, 0) * C(x, 0, 0), rgb(44, 30, 22), "Fabric", { when = "in" })
		end
		add(0.62, 0.62, 0.62, C(-2.5, 0.31, -edge + 0.9), rgb(112, 40, 36), "Fabric", { shape = "Ball", when = "in" })
		for i, x in { -1.75, -1.35 } do -- ботинки
			local at = C(x, 0, 0.5 + i * 0.12) * CFrame.Angles(0, 0.3 - i * 0.2, 0)
			add(0.32, 0.22, 0.95, at * C(0, 0.11, 0), rgb(34, 26, 22), "Fabric", { when = "in" })
			add(0.3, 0.42, 0.4, at * C(0, 0.4, 0.26), rgb(34, 26, 22), "Fabric", { when = "in" })
		end
	elseif kind == "Barrel" then
		local d, n = edge * 2, 16
		local prof = { { 0, 0.5 }, { 1.3, 0.55 }, { 2.6, 0.565 }, { 3.9, 0.55 }, { 5.2, 0.5 } }
		for k = 1, 4 do -- клёпки повторяют бочку снаружи
			local a, b = prof[k], prof[k + 1]
			local r0, r1 = a[2] * d * cos(pi / n), b[2] * d * cos(pi / n)
			local tilt = math.atan((r1 - r0) / 1.3)
			for i = 1, n do
				add(2 * max(a[2], b[2]) * d * sin(pi / n) + 0.02, 1.3 / cos(tilt) + 0.02, 0.12, CFrame.Angles(0, (i + 0.5) / n * 2 * pi, 0) * C(0, (a[1] + b[1]) / 2, -(r0 + r1) / 2 + 0.06) * CFrame.Angles(-tilt, 0, 0), WOOD, "WoodPlanks", { paint = "body", tone = 0.7 + 0.35 * mix(i, 0.618) })
			end
		end
		add(0.1, d * 0.96, d * 0.96, C(0, 0.1, 0) * CFrame.Angles(0, 0, rad(90)), rgb(34, 25, 18), "WoodPlanks", { shape = "Cylinder" })
		add(0.2, d * 0.91, d * 0.91, C(0, 4.88, 0) * CFrame.Angles(0, 0, rad(90)), WOOD, "WoodPlanks", { shape = "Cylinder", paint = "body", group = "lid" })
		for _, z in { -0.24, 0.24 } do -- бруски снизу крышки
			add(d * 0.74, 0.12, 0.3, C(0, 4.73, z * d), rgb(50, 35, 24), "Wood", { group = "lid" })
		end
	elseif kind == "Tomb" then
		local function stone(sx: number, sy: number, sz: number, x: number, y: number, z: number)
			add(sx, sy, sz, C(x, y, z), STONE, "Marble", { paint = "body" })
		end
		stone(8.3, 0.4, 4.3, 0, 0.2, 0)
		for _, s in { -1, 1 } do
			stone(7.6, 1.9, 0.24, 0, 1.3, s * 1.68)
			stone(0.24, 1.9, 3.2, s * 3.68, 1.3, 0)
			stone(8.1, 0.28, 0.3, 0, 2.42, s * 1.9)
			stone(0.3, 0.28, 3.6, s * 3.9, 2.42, 0)
			stone(0.2, 1.1, 2.4, s * 3.82, 1.35, 0)
			for x = -3.72, 3.72, 1.86 do
				stone(0.4, 1.75, 0.26, x, 1.35, s * 1.82)
			end
		end
		-- прежний хозяин
		add(3.2, 0.12, 2.6, C(-1.9, 0.46, 0.1) * CFrame.Angles(0, 0.08, 0), rgb(88, 82, 70), "Fabric")
		add(0.66, 0.7, 0.62, C(-2.9, 0.86, 0.3), rgb(150, 142, 120), "SmoothPlastic", { shape = "Ball" })
		add(0.4, 0.3, 0.42, C(-2.68, 0.62, 0.3), rgb(138, 130, 108), "SmoothPlastic")
		for i = 0, 4 do
			add(0.1, 0.1, 1.2 - i * 0.1, C(-2.1 + i * 0.26, 0.72 + 0.1 * sin(i), 0.3), rgb(140, 132, 110), "SmoothPlastic")
		end
	elseif kind == "Bush" then
		local function leaf(name: string, cf: CFrame, s: Vector3, i: number, group: string?, fallback: Vector3)
			local c = 0.75 + 0.5 * mix(i, 0.377)
			add(fallback.X, fallback.Y, fallback.Z, cf, rgb(LEAF.R * 255 * c, LEAF.G * 255 * c, LEAF.B * 255 * c), "LeafyGrass", { mesh = name, s = s, group = group, when = "in" })
		end
		-- листва сзади, по бокам и сверху: ковёр из листьев лицом внутрь
		for i, a in { 180, 128, -128, 84, -84 } do
			local g = i > 1 and (i % 2 == 0 and "left" or "right") or nil
			leaf("Ivy", CFrame.Angles(0, rad(a), 0) * C(0, 0.6, -1.75) * CFrame.Angles(0, pi, 0) * CFrame.Angles(rad(-6), 0, 0), V(0.52, 0.66, 1.2), i, g, V(2.6, 6, 0.1))
		end
		leaf("Ivy", C(0, 5.95, 1.9) * CFrame.Angles(rad(-82), 0, 0), V(0.75, 0.38, 1), 6, nil, V(4, 0.1, 3.4))
		-- ветки вокруг просвета перед лицом
		for i = 1, 22 do
			local side = i % 2 == 0 and 1 or -1
			local u = (i - 0.5) / 22
			local a = rad(18 + 150 * u) -- от верха к низу
			local r = 1.25 + 0.55 * mix(i, 0.618)
			local at = V(side * r * sin(a) * 1.15, 3.95 + r * cos(a) * 0.95, -1.35 - 0.5 * mix(i, 0.731))
			local s = 0.42 + 0.3 * mix(i, 0.271)
			leaf("Fern", C(at) * CFrame.Angles(0, 0, side * -a) * CFrame.Angles(rad(150 + 50 * mix(i, 0.447)), mix(i, 0.831) * 6, 0), V(s, s, s), i + 7, side < 0 and "left" or "right", V(0.9, 0.06, 0.5))
		end
		for i = 1, Den.FLIES do
			local c = 0.8 + 0.5 * mix(i, 0.377)
			add(0.3, 0.03, 0.17, C(0, -40, 0), rgb(44 * c, 68 * c, 34 * c), "Fabric", { group = "fly" .. i })
		end
	end
	return out
end

---------------------------------------------------------------- мир
type Moved = { part: any, cf: CFrame, at: CFrame, group: string, last: CFrame? }
type Open = { kind: string, hide: CFrame, moved: { Moved }, shell: { { part: any, group: string } }, late: { any }, folder: any, edge: number, inside: boolean, light: any }
local cur: Open? = nil
Den.kit = nil :: any -- () -> модели набора и функция расстановки: её даёт init, набор грузит Decor

-- настоящие детали укрытия и расстояние до его края
function Den.scan(kind: string, hide: CFrame, map: Instance): ({ Moved }, number)
	local inv, edge, found = hide:Inverse(), 2, {}
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and (d.Position - hide.Position).Magnitude < 9 then
			local p = inv * d.Position
			if d.Transparency < 0.95 then
				local g = Den.group(kind, p, d.Size)
				if g then
					table.insert(found, { part = d, cf = d.CFrame, at = inv * d.CFrame, group = g })
				end
			end
			if abs(p.X) < 0.4 and abs(p.Z) < 0.4 then
				if kind == "Bed" and p.Y > 1.7 and p.Y < 2.3 and d.Size.X > 8 then
					edge = d.Size.Z / 2
				elseif kind == "Barrel" and d.Size.X > 5 and d.Size.Y < 4.3 then
					edge = d.Size.Y / 2
				end
			end
		end
	end
	return found, edge
end

local function dress(o: Open, inside: boolean)
	o.inside = inside
	for _, r in o.shell do
		r.part.LocalTransparencyModifier = Den.hidden(o.kind, r.group, inside) and 1 or 0
	end
	for _, p in o.late do
		p.Transparency = inside and 0 or 1
	end
end

function Den.close()
	local o = cur
	cur = nil
	if o then
		for _, m in o.moved do
			m.part.CFrame = m.cf
		end
		for _, r in o.shell do
			r.part.LocalTransparencyModifier = 0
		end
		o.folder:Destroy()
	end
end

-- открывает укрытие для этого игрока; то же самое второй раз не строит
function Den.open(kind: string, hide: CFrame, map: Instance): Open
	local was = cur
	if was and was.kind == kind and (was.hide.Position - hide.Position).Magnitude < 0.5 then
		return was
	end
	Den.close()
	local found, edge = Den.scan(kind, hide, map)
	local o: Open = { kind = kind, hide = hide, moved = found, shell = {}, late = {}, folder = Instance.new("Folder"), edge = edge, inside = false, light = nil }
	local paint: { [string]: any } = {}
	for _, m in found do
		table.insert(o.shell, { part = m.part, group = m.group })
		local best = paint[m.group]
		if not best or m.part.Size.Magnitude > best.Size.Magnitude then -- у дверцы есть ещё и ручка
			paint[m.group] = m.part
		end
	end
	local kit, fit = nil, nil
	if Den.kit then
		kit, fit = Den.kit()
	end
	o.folder.Name = "Den"
	for _, e in Den.extras(kind, edge) do
		local q = e.mesh and kit and kit[e.mesh]
		local p, cf, size = nil, e.cf, e.size
		if q then
			p = q.part:Clone()
			cf, size = fit(q, e.cf, e.s)
		else
			p = Instance.new("Part")
			if e.shape then
				p.Shape = (Enum.PartType :: any)[e.shape]
			end
		end
		local like = e.paint and paint[e.paint]
		p.Name = "Den"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.Color, p.Material = size, like and like.Color or e.color, like and like.Material or (Enum.Material :: any)[e.mat]
		if e.tone then
			p.Color = p.Color:Lerp(Color3.new(), 1 - math.min(1, e.tone))
		end
		p.CFrame = hide * cf
		p.Parent = o.folder
		if e.when == "in" then
			table.insert(o.late, p)
		end
		if e.group then
			table.insert(o.moved, { part = p, cf = p.CFrame, at = cf, group = e.group })
		end
	end
	local spot = Instance.new("Attachment") -- чтобы стенки вокруг не были чёрной дырой
	local holder = Instance.new("Part")
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow, holder.Transparency = true, false, false, false, false, 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Parent, spot.Parent = o.folder, holder
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = Color3.fromRGB(186, 190, 204), 5, 0, false
	l.Parent = spot
	o.light = { part = holder, lamp = l }
	o.folder.Parent = workspace
	cur = o
	dress(o, false)
	return o
end

-- ставит дверцы, крышку и ветки; was — где они были и k — насколько уже отпустили старое место (0..1)
function Den.pose(move: { [string]: CFrame }, inside: boolean, was: { [any]: CFrame }?, k: number?)
	local o = cur
	if not o then
		return
	end
	if o.inside ~= inside then
		dress(o, inside)
	end
	for _, m in o.moved do
		local t = move[m.group]
		local cf = t and o.hide * t * m.at or m.cf
		if was and k and k < 1 and was[m.part] then
			cf = was[m.part]:Lerp(cf, k)
		end
		if m.last ~= cf then
			m.part.CFrame, m.last = cf, cf
		end
	end
end
-- где сейчас всё, что двигается
function Den.places(): { [any]: CFrame }
	local out = {}
	for _, m in cur and cur.moved or {} do
		out[m.part] = m.part.CFrame
	end
	return out
end
-- слабый свет внутри, рядом с лицом
function Den.glow(at: Vector3, k: number)
	local o = cur
	if o then
		o.light.part.Position, o.light.lamp.Brightness = o.hide * at, k
	end
end

return Den
