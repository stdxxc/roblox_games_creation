--!nocheck
-- Генератор карты. Запуск: lune run tools/build_map.luau
-- Создаёт: assets/Map.rbxmx, assets/Extras.rbxmx, assets/Props.rbxmx, src/shared/NavData.luau, build/map.json (для проверок)
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Instance, Vector3, CFrame, Color3, Enum =
	roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum
local M = Enum.Material
local rgb = Color3.fromRGB
local rad = math.rad

-- CFrame.lookAt в Lune направлен в обратную сторону, чем в Roblox, поэтому своя версия
local function lookAt(from, to)
	local back = (from - to).Unit
	local right = Vector3.new(0, 1, 0):Cross(back).Unit
	return CFrame.fromMatrix(from, right, back:Cross(right), back)
end

---------------------------------------------------------------- случайность (фиксированное зерно)
local seed = 20261
local function rnd()
	seed = (seed * 16807) % 2147483647
	return seed / 2147483647
end
local function rr(a, b)
	return a + (b - a) * rnd()
end
local function ri(a, b)
	return math.floor(rr(a, b + 1 - 1e-6))
end
local function pick(t)
	return t[ri(1, #t)]
end
local function vary(c, k)
	local f = 1 + rr(-k, k)
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

---------------------------------------------------------------- базовые помощники
local function new(class, name, parent)
	local i = Instance.new(class)
	i.Name = name
	i.Parent = parent
	return i
end
local Map = Instance.new("Folder")
Map.Name = "Map"
local function folder(name, parent)
	return new("Folder", name, parent or Map)
end
local HouseF, FurnF, GroundF, MazeF, YardF, DoorsF, HideF, SpotsF, RainF, NotesF, GateF =
	folder("House"), folder("Furniture"), folder("Ground"), folder("Maze"), folder("Yard"), folder("Doors"),
	folder("HideSpots"), folder("KeySpots"), folder("RainZones"), folder("Notes"), folder("Gate")

local BRIGHT = true
local all = {} -- всё, что участвует в проверках
-- Что в игре заменят модели из набора (tools/blender/kit.py): детали с номера from по to, данные для расстановки.
-- Сами детали остаются на карте: по ним считаются столкновения, взгляд, тени; клиент их только прячет.
local jobs = {}
local function job(kind, from, data)
	data = data or {}
	data.kind, data.from, data.to = kind, from + 1, #all
	table.insert(jobs, data)
end
local cur = HouseF
-- o: name, t(ransparency), nc (без коллизии), nq (не мешает лучам), shape, class, parent, refl, shadow
local function P(size, cf, color, mat, o)
	o = o or {}
	if BRIGHT and mat ~= M.Neon and mat ~= M.Glass then
		-- осветляем палитру, не трогая чистый чёрный (глаза, щели)
		local g = (color.R + color.G + color.B) / 3
		local function lift(v)
			return (v + (g - v) * 0.15) ^ 0.96 -- почти исходный цвет: светлоту даёт луна, а не краска
		end
		color = Color3.new(lift(color.R), lift(color.G), lift(color.B))
	end
	local p = Instance.new(o.class or "Part")
	p.Name = o.name or "Part"
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Transparency = o.t or 0
	p.CanCollide = not o.nc
	p.CanTouch = false
	p.CanQuery = not o.nq
	if o.shape then
		p.Shape = Enum.PartType[o.shape]
	end
	if o.refl then
		p.Reflectance = o.refl
	end
	if o.shadow == false then
		p.CastShadow = false
	end
	p.Parent = o.parent or cur
	table.insert(all, { p = p, size = size, cf = cf, color = color, mat = mat, o = o })
	return p
end
local function V(x, y, z)
	return Vector3.new(x, y, z)
end
local function B(x0, x1, y0, y1, z0, z1, color, mat, o)
	return P(V(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, mat, o)
end
-- локальный строитель: at(cf)(sx,sy,sz, x,y,z, color, mat, o, rot)
local function at(cf)
	return function(sx, sy, sz, x, y, z, color, mat, o, rot)
		local c = cf * CFrame.new(x, y, z)
		if rot then
			c = c * rot
		end
		return P(V(sx, sy, sz), c, color, mat, o)
	end
end
local function pose(x, y, z, deg)
	return CFrame.new(x, y, z) * CFrame.Angles(0, rad(deg or 0), 0)
end
local UP = CFrame.Angles(0, 0, rad(90)) -- ставит цилиндр вертикально: Size = (высота, d, d)
local GHOST = { t = 1, nc = true, nq = true, shadow = false }
local function ghost(name, cf, parent, size)
	return P(size or V(1, 1, 1), cf, rgb(255, 0, 255), M.SmoothPlastic, {
		name = name, t = 1, nc = true, nq = true, shadow = false, parent = parent, ghost = true,
	})
end
local function light(part, color, range, bright, flicker)
	local l = new("PointLight", "Light", part)
	l.Color = color
	l.Range = range
	l.Brightness = bright
	l.Shadows = false -- движок сам включает и гасит живые тени ламп, поэтому они запечены ниже
	if flicker then
		l:AddTag("Flicker")
	end
	all[#all].light = { range = range, bright = bright, color = color }
	for _, e in all do
		if e.p == part then
			e.light = { range = range, bright = bright, color = color }
		end
	end
	return l
end

---------------------------------------------------------------- палитра
local C = {
	siding = rgb(74, 72, 70), wood = rgb(78, 56, 40), dark = rgb(48, 34, 26), floor = rgb(86, 62, 44),
	trim = rgb(58, 44, 34), roof = rgb(44, 44, 50), stone = rgb(96, 96, 98), brick = rgb(92, 62, 54),
	iron = rgb(42, 42, 46), hedge = rgb(38, 62, 34), bed = rgb(120, 112, 100), cloth = rgb(108, 34, 34),
	bark = rgb(58, 48, 42), candle = rgb(255, 158, 88), wax = rgb(214, 204, 176), soil = rgb(60, 44, 34),
}

---------------------------------------------------------------- проёмы и стены
-- середина дома x ±CX, по бокам крылья до ±HX, сзади одноэтажный бальный зал
local HX, HZ, CX = 64, 24, 36
local WX, WZ0, WZ1 = 150, -104, 42 -- ограда участка: x ±WX, z от WZ0 до WZ1, дальше лабиринт
local COLS, ROWS, PITCH = 11, 10, 10 -- лабиринт в клетках; число столбцов нечётное
local MC, MX, MZ = (COLS + 1) / 2, -COLS * PITCH / 2, 44
local MZ1 = MZ + ROWS * PITCH -- где кончается лабиринт
local GZ = MZ1 + 22 -- старая калитка
local BX, BZ = 22, -52 -- бальный зал: x ±BX, z от BZ до -HZ
local function inHouse(x, z, m) -- m — запас вокруг стен
	return math.abs(x) < HX + m and math.abs(z) < HZ + m or math.abs(x) < BX + m and z > BZ - m and z < 0
end
local F = { 1, 14, 27 } -- уровни пола
local openings = {}
local function open(axis, fixed, floorY, c, w, bot, top, kind)
	table.insert(openings, { axis = axis, fixed = fixed, c = c, w = w, y0 = floorY + bot, y1 = floorY + top, kind = kind, floor = floorY })
end
-- at: где реально стоит плоскость (для внутренней обшивки), fixed: линия стены с проёмами
local function wall(axis, fixed, a, b, y0, y1, thick, color, mat, o, place)
	place = place or fixed
	local function seg(s, e, ya, yb)
		if e - s < 0.02 or yb - ya < 0.02 then
			return
		end
		if axis == "x" then
			B(s, e, ya, yb, place - thick / 2, place + thick / 2, vary(color, 0.05), mat, o)
		else
			B(place - thick / 2, place + thick / 2, ya, yb, s, e, vary(color, 0.05), mat, o)
		end
	end
	local list = {}
	for _, op in openings do
		if op.axis == axis and op.fixed == fixed and op.y1 > y0 and op.y0 < y1 and op.c > a and op.c < b then
			table.insert(list, op)
		end
	end
	table.sort(list, function(l, r)
		return l.c < r.c
	end)
	local x = a
	for _, op in list do
		local s, e = op.c - op.w / 2, op.c + op.w / 2
		seg(x, s, y0, y1)
		seg(s, e, y0, math.min(op.y0, y1))
		seg(s, e, math.max(op.y1, y0), y1)
		x = e
	end
	seg(x, b, y0, y1)
end
-- плита с отверстиями
local function slab(x0, x1, z0, z1, y0, y1, holes, color, mat, o)
	local zs = { z0, z1 }
	for _, h in holes do
		table.insert(zs, math.clamp(h[3], z0, z1))
		table.insert(zs, math.clamp(h[4], z0, z1))
	end
	table.sort(zs)
	for i = 1, #zs - 1 do
		local a, b = zs[i], zs[i + 1]
		if b - a > 0.01 then
			local mid, x = (a + b) / 2, x0
			local hs = {}
			for _, h in holes do
				if mid > h[3] and mid < h[4] and h[2] > x0 and h[1] < x1 then
					table.insert(hs, h)
				end
			end
			table.sort(hs, function(l, r)
				return l[1] < r[1]
			end)
			for _, h in hs do
				if h[1] - x > 0.01 then
					B(x, h[1], y0, y1, a, b, color, mat, o)
				end
				x = math.max(x, h[2])
			end
			if x1 - x > 0.01 then
				B(x, x1, y0, y1, a, b, color, mat, o)
			end
		end
	end
end

---------------------------------------------------------------- проёмы дома
local D = function(axis, fixed, floorY, c)
	open(axis, fixed, floorY, c, 5, 0, 9, "door")
end
local W = function(axis, fixed, floorY, c, w)
	open(axis, fixed, floorY, c, w or 5, 3.2, 9, "window")
end
open("x", 24, F[1], 0, 5, 0, 9, "door")
D("z", CX, F[1], -12)
D("z", -CX, F[1], -12)
D("z", -12, F[1], 14)
D("z", -12, F[1], -18)
D("z", 12, F[1], 14)
D("z", 12, F[1], -18)
D("x", 0, F[1], -24)
D("x", 0, F[1], 24)
D("z", -12, F[2], 16)
D("z", -12, F[2], -20)
D("z", 12, F[2], 16)
D("z", 12, F[2], -20)
D("x", 0, F[2], -24)
-- крылья: из каждой комнаты два-три выхода, чтобы погоня не кончалась тупиком
for _, s in { -1, 1 } do
	D("z", s * HX, F[1], -12)
	D("x", 0, F[1], s * 50)
	W("z", s * HX, F[1], 12)
	W("z", s * HX, F[2], 12)
end
D("z", -CX, F[1], 17)
D("z", CX, F[1], 13)
D("z", -CX, F[2], 5)
D("z", -CX, F[2], -12)
D("z", CX, F[2], 13)
D("z", CX, F[2], -9)
D("x", 0, F[2], -50)
D("x", 0, F[2], 60.4)
-- бальный зал
D("x", -24, F[1], 0)
D("x", -24, F[1], -17)
D("x", BZ, F[1], 0)
for _, x in { -16, -8.5, 8.5, 16 } do
	W("x", BZ, F[1], x)
end
for _, s in { -1, 1 } do
	W("z", s * BX, F[1], -32)
	W("z", s * BX, F[1], -44)
end
for _, y in { F[1], F[2] } do
	for _, x in { -57, -43, -30, -18, 18, 30, 43, 57 } do
		W("x", 24, y, x)
	end
end
for _, x in { -60, -30, 30, 43, 57 } do
	W("x", -24, F[1], x)
end
for _, x in { -57, -43, -30, -18, 18, 30, 43, 57 } do
	W("x", -24, F[2], x)
end
W("x", 24, F[2], 0, 6)
W("x", -24, F[2], 0, 6)

---------------------------------------------------------------- коробка дома
cur = HouseF
B(-HX - 0.7, HX + 0.7, -1, 0.6, -HZ - 0.7, HZ + 0.7, C.stone, M.Cobblestone, { name = "Foundation" })
slab(-HX, HX, -HZ, HZ, 0.6, 1, {}, C.floor, M.WoodPlanks, { name = "Floor1" })
-- проёмы лестниц в полах второго этажа и чердака
local HOLES = { [2] = { { -8, 8, -16, 12 }, { -57, -39, -23.4, -17.5 } }, [3] = { { 13, 30, -6, -1 }, { 39, 56, -6, -1 } } }
slab(-HX, HX, -HZ, HZ, 13, 14, HOLES[2], C.floor, M.WoodPlanks, { name = "Floor2" })
slab(-HX, HX, -HZ, HZ, 26, 27, HOLES[3], C.dark, M.WoodPlanks, { name = "Floor3" })
for _, z in { -24, 24 } do
	wall("x", z, -HX - 0.5, HX + 0.5, 0.6, 13.3, 1, C.siding, M.WoodPlanks, { name = "Siding" })
	wall("x", z, -HX - 0.5, HX + 0.5, 13.3, 27, 1, C.siding, M.WoodPlanks, { name = "Siding" })
end
for _, x in { -HX, HX } do
	wall("z", x, -23.5, 23.5, 0.6, 13.3, 1, C.siding, M.WoodPlanks, { name = "Siding" })
	wall("z", x, -23.5, 23.5, 13.3, 27, 1, C.siding, M.WoodPlanks, { name = "Siding" })
end
-- угловые столбы, пилястры на стыке крыльев и пояс между этажами
for _, x in { -HX - 0.4, HX + 0.4 } do
	for _, z in { -24.4, 24.4 } do
		B(x - 0.6, x + 0.6, 0, 27, z - 0.6, z + 0.6, C.trim, M.Wood)
	end
end
for _, x in { -CX, CX } do
	for _, z in { -24.6, 24.6 } do
		B(x - 0.7, x + 0.7, 0, 27, z - 0.45, z + 0.45, C.trim, M.Wood)
	end
end
for _, z in { -24.6, 24.6 } do
	B(-HX - 0.5, HX + 0.5, 12.8, 13.6, z - 0.2, z + 0.2, C.trim, M.Wood)
end
for _, x in { -HX - 0.6, HX + 0.6 } do
	B(x - 0.2, x + 0.2, 12.8, 13.6, -24.5, 24.5, C.trim, M.Wood)
end
for _, f in { { F[1], 13 }, { F[2], 26 } } do
	for _, x in { -CX, -12, 12, CX } do
		wall("z", x, -23.5, 23.5, f[1], f[2], 0.6, C.wood, M.Wood, { name = "InnerWall" })
	end
	for _, s in { -1, 1 } do
		for _, q in { { 12.3, CX - 0.3 }, { CX + 0.3, HX - 0.5 } } do
			wall("x", 0, math.min(s * q[1], s * q[2]), math.max(s * q[1], s * q[2]), f[1], f[2], 0.6, C.wood, M.Wood, { name = "InnerWall" })
		end
	end
end
-- бальный зал: пол вровень с первым этажом, плоская крыша под окнами второго
B(-BX - 0.7, BX + 0.7, -1, 0.6, BZ - 0.7, -HZ - 0.7, C.stone, M.Cobblestone, { name = "Foundation" })
B(-BX, BX, 0.6, 1, BZ, -HZ, C.floor, M.WoodPlanks, { name = "Floor1" })
wall("x", BZ, -BX - 0.5, BX + 0.5, 0.6, 13, 1, C.siding, M.WoodPlanks, { name = "Siding" })
for _, x in { -BX, BX } do
	wall("z", x, BZ + 0.5, -HZ - 0.5, 0.6, 13, 1, C.siding, M.WoodPlanks, { name = "Siding" })
	B(x - 0.7, x + 0.7, 0, 13, BZ - 0.7, BZ + 0.7, C.trim, M.Wood)
end
B(-BX - 1.2, BX + 1.2, 13, 13.7, BZ - 1.2, -HZ - 0.85, C.roof, M.Slate, { name = "Roof" })
B(-BX - 1.2, BX + 1.2, 13.7, 14.7, BZ - 1.2, BZ - 0.6, C.stone, M.Slate)
for _, s in { -1, 1 } do
	B(s * (BX + 0.9) - 0.3, s * (BX + 0.9) + 0.3, 13.7, 14.7, BZ - 0.6, -HZ - 0.85, C.stone, M.Slate)
end
-- обшивка комнат: деревянная панель снизу, старые обои сверху
local function lineRoom(x0, x1, z0, z1, y0, y1, paper, paperMat)
	local function ins(v, hall)
		return (math.abs(v) == HX or math.abs(v) == HZ or v == BZ or hall and math.abs(v) == BX) and 0.6 or 0.4
	end
	for _, band in { { y0, y0 + 3.1, C.trim, M.WoodPlanks, 0.2 }, { y0 + 3.1, y1, paper, paperMat, 0.12 } } do
		local function put(axis, fixed, a, b, into) -- into: в какую сторону комната
			wall(axis, fixed, a + 0.3, b - 0.3, band[1], band[2], band[5], band[3], band[4],
				{ nc = true, name = "Lining", shadow = false, into = into }, fixed + into * ins(fixed, axis == "z"))
		end
		put("x", z0, x0, x1, 1)
		put("x", z1, x0, x1, -1)
		put("z", x0, z0, z1, 1)
		put("z", x1, z0, z1, -1)
	end
end
lineRoom(-12, 12, -24, 24, 1, 13, rgb(96, 82, 58), M.Plaster)
lineRoom(-36, -12, 0, 24, 1, 13, rgb(52, 70, 58), M.Plaster)
lineRoom(-36, -12, -24, 0, 1, 13, rgb(92, 44, 42), M.Plaster)
lineRoom(12, 36, 0, 24, 1, 13, rgb(76, 60, 46), M.Plaster)
lineRoom(12, 36, -24, 0, 1, 13, rgb(112, 116, 106), M.Concrete)
lineRoom(-12, 12, -24, 24, 14, 26, rgb(88, 76, 58), M.Plaster)
lineRoom(-36, -12, 0, 24, 14, 26, rgb(74, 52, 70), M.Plaster)
lineRoom(-36, -12, -24, 0, 14, 26, rgb(80, 92, 104), M.Plaster)
lineRoom(12, 36, 0, 24, 14, 26, rgb(98, 88, 62), M.Plaster)
lineRoom(12, 36, -24, 0, 14, 26, rgb(70, 66, 60), M.WoodPlanks)
lineRoom(-HX, -CX, 0, 24, 1, 13, rgb(44, 62, 52), M.Plaster) -- бильярдная
lineRoom(-HX, -CX, -24, 0, 1, 13, rgb(84, 80, 70), M.WoodPlanks) -- служебная лестница
lineRoom(CX, HX, 0, 24, 1, 13, rgb(66, 44, 38), M.Plaster) -- кабинет
lineRoom(CX, HX, -24, 0, 1, 13, rgb(86, 78, 66), M.WoodPlanks) -- мастерская
lineRoom(-HX, -CX, 0, 24, 14, 26, rgb(82, 40, 40), M.Plaster) -- портретная
lineRoom(-HX, -CX, -24, 0, 14, 26, rgb(88, 80, 66), M.Plaster) -- швейная
lineRoom(CX, HX, 0, 24, 14, 26, rgb(92, 98, 92), M.Plaster) -- лазарет
lineRoom(CX, HX, -24, 0, 14, 26, rgb(72, 66, 58), M.WoodPlanks) -- архив
lineRoom(-BX, BX, BZ, -24, 1, 13, rgb(84, 68, 46), M.Plaster) -- бальный зал

-- окна
local moonPanes = {}
for _, op in openings do
	if op.kind == "window" then
		local cf = op.axis == "x" and CFrame.new(op.c, (op.y0 + op.y1) / 2, op.fixed)
			or CFrame.new(op.fixed, (op.y0 + op.y1) / 2, op.c) * CFrame.Angles(0, rad(90), 0)
		local b, h, w = at(cf), op.y1 - op.y0, op.w
		local glass = b(w, h, 0.12, 0, 0, 0, rgb(60, 92, 140), M.Plaster, { t = 0.72, nq = true, name = "Glass", shadow = false }) -- матовое: на гладком лампы дают яркий блик
		-- холодный лунный свет в комнату
		local side = op.fixed > 0 and 1 or -1
		-- слабый отсвет луны у окна; сами пятна света на полу запекаются в конце 
		local plane = b(w - 0.6, h - 0.6, 0.05, 0, 0, -side * 0.95, rgb(84, 122, 176), M.SmoothPlastic, { t = 1, nc = true, nq = true, shadow = false, name = "MoonPlane", parent = glass })
		local moon = new("SurfaceLight", "Moon", plane)
		moon.Face = side > 0 and Enum.NormalId.Front or Enum.NormalId.Back
		moon.Color, moon.Range, moon.Brightness, moon.Angle, moon.Shadows = rgb(120, 156, 225), 11, 0.55, 110, false
		local pane = { cf = cf, side = side, w = w, h = h, floor = op.floor, boards = {} }
		table.insert(moonPanes, pane)
		glass:SetAttribute("Out", side)
		for _, s in { -1, 1 } do
			b(0.4, h + 0.8, 1.4, s * w / 2, 0, 0, C.trim, M.Wood, { nc = true })
			b(w + 0.8, 0.4, 1.5, 0, s * h / 2, 0, C.trim, M.Wood, { nc = true })
		end
		b(0.18, h, 0.25, 0, 0, 0, C.trim, M.Wood, { nc = true })
		b(w, 0.18, 0.25, 0, 0.6, 0, C.trim, M.Wood, { nc = true })
		if rnd() < 0.42 then
			local out = (op.fixed > 0) == (op.axis == "x" and true or true) and 1 or -1
			for i = 1, ri(2, 3) do
				local by, tone = -h / 2 + i * h / 4 + rr(-0.3, 0.3), vary(C.wood, 0.2)
				local ang = rad(rr(-14, 14))
				b(w + 1.6, 0.9, 0.2, 0, by, out * 0.75, tone, M.WoodPlanks, { nc = true }, CFrame.Angles(0, 0, ang))
				table.insert(pane.boards, { y = by, ang = ang })
			end
		else
			glass:AddTag("HauntWindow")
		end
	end
end

-- лестницы: ступени видимые, столкновение идёт по гладкому пандусу
local stairs = {}
local function stair(foot, top, width, layerA, layerB)
	local dir = (top - foot)
	local flat = V(dir.X, 0, dir.Z)
	local len, rise = flat.Magnitude, dir.Y
	local u = flat / len
	local n = 13
	local base = lookAt(foot, foot + u)
	local b = at(base)
	for i = 1, n do
		local h = rise * i / n
		b(width, 0.3, len / n + 0.25, 0, h - 0.15, -(i - 0.5) * len / n + 0.1, vary(C.floor, 0.1), M.WoodPlanks, { nc = true, name = "Step" })
		b(width - 0.2, rise / n, 0.15, 0, h - rise / n / 2, -(i - 1) * len / n, C.dark, M.Wood, { nc = true })
	end
	local slope = lookAt(foot, top)
	local L = dir.Magnitude
	P(V(width, 0.6, L), slope * CFrame.new(0, -0.3, -L / 2), C.dark, M.Wood, { name = "Ramp", t = 1, shadow = false })
	for _, s in { -1, 1 } do
		P(V(0.3, 1.4, L), slope * CFrame.new(s * (width / 2 + 0.1), -0.5, -L / 2), C.trim, M.Wood, { nc = true })
		P(V(0.35, 0.35, L - 2), slope * CFrame.new(s * (width / 2 + 0.1), 2.6, -L / 2 - 1), C.trim, M.Wood, { name = "Rail" })
		for i = 0, 8 do
			local t = (i + 0.3) / 9
			local q = foot:Lerp(top, t)
			P(V(0.2, 2.8, 0.2), lookAt(q, q + u) * CFrame.new(s * (width / 2 + 0.1), 1.3, 0), C.dark, M.Wood, { nc = true })
		end
	end
	table.insert(stairs, { foot = foot, top = top, a = layerA, b = layerB, width = width })
end
stair(V(0, 1, 4), V(0, 14, -16), 6, 1, 2)
stair(V(30, 14, -3.5), V(13, 27, -3.5), 4.6, 2, 3)
stair(V(-39.5, 1, -20.4), V(-56.5, 14, -20.4), 5, 1, 2) -- служебная в западном крыле
stair(V(56, 14, -3.5), V(39, 27, -3.5), 4.6, 2, 3) -- второй ход на чердак, в восточном
-- перила
local function rail(x0, z0, x1, z1, y)
	local a, b = V(x0, y, z0), V(x1, y, z1)
	local L = (b - a).Magnitude
	local cf = lookAt(a, b)
	P(V(0.35, 0.35, L), cf * CFrame.new(0, 3.1, -L / 2), C.trim, M.Wood)
	P(V(0.2, 3, L), cf * CFrame.new(0, 1.5, -L / 2), C.dark, M.Wood, { t = 1, shadow = false, nq = true, name = "RailBlock" })
	local n = math.max(1, math.floor(L / 1.3))
	for i = 0, n do
		P(V(0.2, 3, 0.2), cf * CFrame.new(0, 1.5, -L * i / n), C.dark, M.Wood, { nc = true })
	end
end
rail(-8.2, -16.2, -8.2, 12.2, 14)
rail(8.2, -16.2, 8.2, 12.2, 14)
rail(-8.2, 12.2, 8.2, 12.2, 14)
rail(-8.2, -16.2, -3.3, -16.2, 14)
rail(3.3, -16.2, 8.2, -16.2, 14)
rail(13, -6.2, 30.2, -6.2, 27)
rail(13, -0.8, 30.2, -0.8, 27)
rail(30.2, -6.2, 30.2, -0.8, 27)
rail(39, -6.2, 56.2, -6.2, 27)
rail(39, -0.8, 56.2, -0.8, 27)
rail(56.2, -6.2, 56.2, -0.8, 27)
rail(-57, -17.3, -38.8, -17.3, 14)
rail(-38.8, -23.2, -38.8, -17.3, 14)

-- крыша
local RH = 20
for _, s in { -1, 1 } do
	local eave, ridge = V(0, 27 - RH * 3 / 24, s * 27), V(0, 27 + RH, 0)
	local L = (ridge - eave).Magnitude
	local cf = lookAt(eave, ridge)
	P(V(HX * 2 + 6, 0.8, L + 0.4), cf * CFrame.new(0, 0.4, -L / 2), C.roof, M.Slate, { name = "Roof" })
	for i = 0, 21 do
		P(V(0.4, 0.7, L - 4), cf * CFrame.new(-63 + i * 6, -0.35, -L / 2 - 1.5), C.dark, M.Wood, { nc = true, name = "Rafter" })
	end
	for _, x in { -HX, HX } do
		P(V(1, RH, 24), CFrame.new(x, 27 + RH / 2, s * 12) * CFrame.Angles(0, s > 0 and rad(180) or 0, 0), C.siding, M.WoodPlanks,
			{ class = "WedgePart", name = "Gable" })
	end
end
B(-HX - 3.2, HX + 3.2, 47, 47.7, -0.6, 0.6, C.iron, M.CorrodedMetal, { nc = true })
for _, s in { -1, 1 } do -- слуховые окна на скатах; клин низом лежит ровно на крыше
	for _, x in { -50, -25, 25, 50 } do
		local y, z = 27 + RH * (1 - 17 / 24) + 0.7, s * 17
		P(V(5, 5, 6), CFrame.new(x, y + 2.5, s * 14) * CFrame.Angles(0, s > 0 and 0 or rad(180), 0) * CFrame.Angles(0, 0, rad(180)), C.siding, M.WoodPlanks,
			{ class = "WedgePart", name = "Dormer" })
		P(V(2.6, 3, 0.2), CFrame.new(x, y + 2.7, z + s * 0.08), rgb(26, 32, 44), M.Glass, { nc = true, nq = true, shadow = false })
		B(x - 0.1, x + 0.1, y + 1.2, y + 4.2, z - 0.25, z + 0.25, C.trim, M.Wood, { nc = true })
		for _, q in { -1, 1 } do
			P(V(3.7, 0.4, 9), CFrame.new(x + q * 1.55, y + 6, s * 13.2) * CFrame.Angles(0, 0, rad(-q * 32)), C.roof, M.Slate, { nc = true, name = "DormerRoof" })
		end
		P(V(3, 1.6, 0.3), CFrame.new(x, y + 5.6, z - s * 0.2), C.siding, M.WoodPlanks, { nc = true })
	end
end
for _, x in { -HX - 0.6, HX + 0.6 } do -- чердачные окна: тусклый свет, виден из сада
	local p = P(V(0.3, 4, 4), CFrame.new(x, 35, 0), rgb(120, 84, 44), M.Neon, { shape = "Cylinder", nc = true, name = "AtticWindow", t = 0.35 })
	light(p, rgb(255, 160, 80), 34, 1.6, true)
	B(x - 0.25, x + 0.25, 33, 37, -0.12, 0.12, C.dark, M.Wood, { nc = true })
	B(x - 0.25, x + 0.25, 34.88, 35.12, -2, 2, C.dark, M.Wood, { nc = true })
end
for _, c in { { -26, -8 }, { 26, 9 }, { -47, 8 }, { 49, 10 } } do -- трубы
	B(c[1] - 1.8, c[1] + 1.8, 27, 53, c[2] - 1.8, c[2] + 1.8, C.brick, M.Brick)
	B(c[1] - 2.2, c[1] + 2.2, 53, 54, c[2] - 2.2, c[2] + 2.2, C.stone, M.Slate, { nc = true })
end

-- крыльцо
B(-10, 10, 0, 1, 24.5, 31, C.floor, M.WoodPlanks, { name = "Porch" })
B(-4, 4, 0, 0.5, 31, 32.6, C.floor, M.WoodPlanks, { name = "PorchStep" })
for _, x in { -9.3, -3.6, 3.6, 9.3 } do
	B(x - 0.4, x + 0.4, 1, 11.4, 29.9, 30.7, C.trim, M.Wood)
end
P(V(21, 0.5, 8.4), CFrame.new(0, 12, 28.2) * CFrame.Angles(rad(9), 0, 0), C.roof, M.Slate, { name = "PorchRoof" })
rail(-9.3, 30.3, -3.6, 30.3, 1)
rail(3.6, 30.3, 9.3, 30.3, 1)
rail(-9.5, 24.8, -9.5, 30.3, 1)
rail(9.5, 24.8, 9.5, 30.3, 1)
for _, s in { -1, 1 } do
	B(s * (HX + 1.5) - 1, s * (HX + 1.5) + 1, 0, 0.5, -15, -9, C.stone, M.Slate, { name = "SideStep" })
end
B(-3, 3, 0, 0.5, BZ - 2.5, BZ - 0.5, C.stone, M.Slate, { name = "SideStep" })

---------------------------------------------------------------- двери
local function door(axis, fixed, floorY, c, color)
	local m = new("Model", "Door", DoorsF)
	m:AddTag("Door")
	m:SetAttribute("Open", false)
	local cf = axis == "x" and CFrame.new(c, floorY, fixed) or CFrame.new(fixed, floorY, c) * CFrame.Angles(0, rad(90), 0)
	local b = at(cf)
	local o = { parent = m }
	b(4.7, 8.8, 0.35, 0, 4.42, 0, color, M.WoodPlanks, { parent = m, name = "Panel", door = true })
	local function d(...)
		local a = { ... }
		b(a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], { parent = m, name = "Detail", nc = true, nq = true })
	end
	for _, y in { 2.3, 6.3 } do
		d(3.4, 3, 0.5, 0, y, 0, vary(color, 0.2), M.Wood)
	end
	d(0.3, 0.3, 0.9, 1.9, 4.2, 0, rgb(120, 96, 50), M.CorrodedMetal)
	ghost("Hinge", cf * CFrame.new(-2.35, 0, 0), m)
	ghost("PromptPart", cf * CFrame.new(0, 4.4, 0), m)
	cur = HouseF
	for _, s in { -1, 1 } do
		b(0.3, 9.2, 1.3, s * 2.65, 4.6, 0, C.trim, M.Wood, { nc = true })
	end
	b(5.6, 0.4, 1.3, 0, 9.2, 0, C.trim, M.Wood, { nc = true })
end
for _, op in openings do
	if op.kind == "door" then
		door(op.axis, op.fixed, op.floor, op.c, (math.abs(op.fixed) == HX or op.fixed == HZ or op.fixed == BZ) and rgb(66, 40, 32) or C.wood)
	end
end

---------------------------------------------------------------- мебель
cur = FurnF
local function candle(x, y, z, bright, range)
	P(V(0.7, 0.3, 0.3), CFrame.new(x, y + 0.35, z) * UP, C.wax, M.SmoothPlastic, { shape = "Cylinder", nc = true, shadow = false })
	P(V(0.12, 0.8, 0.8), CFrame.new(x, y + 0.05, z) * UP, C.iron, M.CorrodedMetal, { shape = "Cylinder", nc = true, shadow = false })
	local f = P(V(0.2, 0.42, 0.2), CFrame.new(x, y + 0.9, z), rgb(255, 104, 30), M.Neon, { nc = true, nq = true, name = "Flame", shadow = false })
	light(f, C.candle, (range or 17) * 1.1, (bright or 0.9) * 0.6, true)
end
local function lantern(cf)
	local b = at(cf)
	b(0.9, 0.12, 0.9, 0, 0.06, 0, C.iron, M.CorrodedMetal, { nc = true, shadow = false })
	b(0.9, 0.12, 0.9, 0, 1.4, 0, C.iron, M.CorrodedMetal, { nc = true, shadow = false })
	for _, x in { -0.38, 0.38 } do
		for _, z in { -0.38, 0.38 } do
			b(0.08, 1.3, 0.08, x, 0.7, z, C.iron, M.CorrodedMetal, { nc = true, shadow = false })
		end
	end
	local f = b(0.3, 0.5, 0.3, 0, 0.6, 0, rgb(255, 104, 30), M.Neon, { nc = true, nq = true, name = "Flame", shadow = false })
	light(f, C.candle, 22, 1.3, true)
end
-- настенная лампа с жестяным отражателем; cf стоит у стены, -Z смотрит в комнату
local function sconce(x, y, z, deg)
	local b = at(pose(x, y, z, deg))
	b(0.7, 1.5, 0.15, 0, 0, 0, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
	b(0.15, 0.15, 0.7, 0, -0.4, -0.35, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
	b(0.6, 0.1, 0.6, 0, 0.75, -0.6, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
	local f = b(0.35, 0.7, 0.35, 0, 0.1, -0.65, rgb(255, 104, 30), M.Neon, { nc = true, nq = true, name = "Flame", shadow = false })
	local s = new("SpotLight", "Light", f)
	s.Face, s.Angle, s.Color, s.Range, s.Brightness = Enum.NormalId.Front, 170, C.candle, 16, 0.6
	s.Shadows = false
	s:AddTag("Flicker")
	all[#all].light = { range = 16, bright = 0.6, color = C.candle, dir = f.CFrame.LookVector }
end
local function lampPost(x, z, h)
	h = h or 8
	B(x - 0.18, x + 0.18, 0, h, z - 0.18, z + 0.18, C.iron, M.CorrodedMetal, { nc = true, nq = true })
	B(x - 0.4, x + 0.4, 0, 0.6, z - 0.4, z + 0.4, C.stone, M.Slate, { nc = true, nq = true })
	lantern(CFrame.new(x, h, z))
end
local function rug(x, z, y, sx, sz, color)
	P(V(sx, 0.08, sz), CFrame.new(x, y + 0.04, z), color, M.Fabric, { nc = true })
	P(V(sx - 1.2, 0.09, sz - 1.2), CFrame.new(x, y + 0.05, z), vary(color, 0.35), M.Fabric, { nc = true })
end
local function tableAt(cf, w, h, d, color)
	local n0 = #all
	local b = at(cf)
	b(w, 0.35, d, 0, h - 0.17, 0, color or C.wood, M.WoodPlanks)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			b(0.4, h - 0.3, 0.4, x * (w / 2 - 0.4), (h - 0.3) / 2, z * (d / 2 - 0.4), C.dark, M.Wood)
		end
	end
	job("Table", n0, { cf = cf, w = w, h = h, d = d })
end
local function chair(cf, fallen)
	if fallen then
		cf = cf * CFrame.new(0, 0.9, 0) * CFrame.Angles(rad(90), 0, 0)
	end
	local b, n0 = at(cf), #all
	local o = { nc = true }
	b(1.8, 0.25, 1.8, 0, 2, 0, C.wood, M.Wood, o)
	b(1.8, 2.6, 0.25, 0, 3.4, 0.8, C.wood, M.Wood, o)
	for _, x in { -0.7, 0.7 } do
		for _, z in { -0.7, 0.7 } do
			b(0.25, 2, 0.25, x, 1, z, C.dark, M.Wood, o)
		end
	end
	job("Chair", n0, { cf = cf })
end
local function shelf(cf, w, h)
	local b, n0 = at(cf), #all
	b(w, h, 0.25, 0, h / 2, 0.8, C.dark, M.Wood)
	for _, s in { -1, 1 } do
		b(0.3, h, 1.8, s * (w / 2 - 0.15), h / 2, 0, C.wood, M.Wood)
	end
	local n = math.floor(h / 2)
	for i = 0, n do
		b(w, 0.25, 1.8, 0, 0.15 + i * (h - 0.3) / n, 0, C.wood, M.Wood)
		if i < n then
			local x = -w / 2 + 0.6
			while x < w / 2 - 0.9 do
				local bw = rr(0.5, 1.4)
				if rnd() < 0.78 then
					local bh = rr(1, 1.5)
					b(bw, bh, 1.1, x + bw / 2, 0.28 + i * (h - 0.3) / n + bh / 2, 0.1,
						pick({ rgb(86, 40, 36), rgb(44, 58, 52), rgb(84, 70, 44), rgb(50, 46, 66), rgb(70, 62, 54) }), M.Fabric, { nc = true, shadow = false })
				end
				x += bw + 0.08
			end
		end
	end
	job("Shelf", n0, { cf = cf, w = w, h = h })
end
local function painting(cf, w, h)
	local b = at(cf) -- смотрит в -Z
	b(w + 0.6, h + 0.6, 0.2, 0, 0, 0, rgb(104, 80, 40), M.Wood, { nc = true })
	b(w, h, 0.1, 0, 0, -0.1, rgb(34, 30, 28), M.Fabric, { nc = true })
	b(w * 0.42, h * 0.45, 0.06, 0, -h * 0.22, -0.16, rgb(20, 18, 20), M.Fabric, { nc = true })
	b(w * 0.26, h * 0.3, 0.06, 0, h * 0.14, -0.17, rgb(132, 116, 98), M.Fabric, { nc = true })
	for _, s in { -1, 1 } do
		b(0.14, 0.14, 0.05, s * w * 0.06, h * 0.17, -0.21, rgb(10, 8, 8), M.SmoothPlastic, { nc = true })
	end
end
local function crate(x, y, z, s, deg)
	local b, n0 = at(pose(x, y, z, deg)), #all
	b(s, s, s, 0, s / 2, 0, vary(C.wood, 0.2), M.WoodPlanks)
	for _, e in { -1, 1 } do
		b(s + 0.12, 0.3, s + 0.12, 0, s / 2 + e * (s / 2 - 0.15), 0, C.dark, M.Wood, { nc = true })
	end
	job("Crate", n0, { cf = pose(x, y, z, deg), s = s })
end

local function chandelier(cf, r) -- обруч со свечами; r — радиус
	P(V(0.3, r * 2, r * 2), cf * UP, C.iron, M.CorrodedMetal, { nc = true, shape = "Cylinder", shadow = false })
	for i = 0, 5 do
		local a = rad(i * 60)
		P(V(0.25, 0.7, 0.25), cf * CFrame.new(math.cos(a) * (r - 0.2), 0.5, math.sin(a) * (r - 0.2)), C.wax, M.SmoothPlastic, { nc = true, shadow = false })
	end
end
local function sofa(cf, w)
	local b = at(cf)
	b(w, 1.6, 3, 0, 0.9, 0, rgb(74, 42, 38), M.Fabric)
	b(w, 2.6, 0.9, 0, 2.6, 1.2, rgb(70, 38, 34), M.Fabric)
	for _, s in { -1, 1 } do
		b(0.9, 2.5, 3, s * (w / 2 - 0.3), 1.35, 0, rgb(66, 36, 32), M.Fabric)
	end
	job("Sofa", #all - 4, { cf = cf, w = w })
end
local function piano(cf)
	local b = at(cf)
	b(7, 4.6, 1.8, 0, 2.3, 0.2, C.dark, M.Wood)
	b(7, 0.4, 1.2, 0, 2.8, -1.1, C.dark, M.Wood)
	job("Piano", #all - 2, { cf = cf })
	b(6.4, 0.12, 0.8, 0, 3.05, -1.2, rgb(180, 172, 150), M.SmoothPlastic, { nc = true })
end
local function sheeted(cf) -- фигура под простынёй
	local b = at(cf)
	b(2.4, 4, 2, 0, 2, 0, rgb(142, 138, 128), M.Fabric)
	b(1.6, 1.6, 1.6, 0, 4.7, 0, rgb(142, 138, 128), M.Fabric, { shape = "Ball", nc = true })
	job("Sheet", #all - 2, { cf = cf })
end

---------------------------------------------------------------- укрытия
-- cf: точка на полу, -Z смотрит наружу. depth: расстояние до точки выхода
local hideInfo, bushes = {}, {}
local function hide(cf, kind, label, viewY, viewZ, exitZ, promptY)
	local m = new("Model", "HideSpot", HideF)
	m:AddTag("HideSpot")
	m:SetAttribute("Label", label)
	m:SetAttribute("Kind", kind) -- что видно изнутри, см. UI.hide
	ghost("View", cf * CFrame.new(0, viewY, viewZ), m)
	ghost("Exit", cf * CFrame.new(0, 3, exitZ), m)
	ghost("PromptPart", cf * CFrame.new(0, promptY or 3.5, viewZ), m)
	ghost("Inside", cf * CFrame.new(0, 3, 0), m)
	table.insert(hideInfo, { kind = kind, cf = cf, exit = cf * CFrame.new(0, 0, exitZ) })
	if kind == "Bush" then
		table.insert(bushes, hideInfo[#hideInfo])
	end
	return m
end
local function wardrobe(cf)
	local b, n0 = at(cf), #all
	b(4.8, 8.6, 2.8, 0, 4.3, 0, C.wood, M.WoodPlanks)
	b(5.2, 0.5, 3.2, 0, 8.8, 0, C.dark, M.Wood, { nc = true })
	for _, s in { -1, 1 } do
		b(2.1, 7.4, 0.2, s * 1.1, 4.4, -1.45, vary(C.dark, 0.15), M.WoodPlanks, { nc = true })
		b(0.2, 0.7, 0.3, s * 0.25, 4.2, -1.6, rgb(120, 96, 50), M.CorrodedMetal, { nc = true })
		for i = 0, 5 do
			b(1.5, 0.12, 0.1, s * 1.1, 5.4 + i * 0.4, -1.58, rgb(14, 11, 10), M.Wood, { nc = true })
		end
	end
	job("Closet", n0, { cf = cf })
	hide(cf, "Closet", "Wardrobe", 5.2, -1.7, -3.8)
end
local function bed(cf, color, w, hs)
	hs = hs or 1
	-- изголовье в hs*X, вылезать в -Z
	local b, n0 = at(cf), #all
	b(9, 0.6, w, 0, 2, 0, C.wood, M.Wood)
	b(8.6, 0.8, w - 0.3, 0, 2.6, 0, C.bed, M.Fabric)
	b(5.4, 0.25, w + 0.1, -1.5 * hs, 3.05, 0, color, M.Fabric)
	b(1.6, 0.5, w - 1.4, 3.3 * hs, 3.2, 0, rgb(150, 144, 130), M.Fabric)
	b(0.4, 5.5, w + 0.2, 4.6 * hs, 2.75, 0, C.dark, M.Wood)
	b(0.4, 3.4, w + 0.2, -4.6 * hs, 1.7, 0, C.dark, M.Wood)
	job("Bed", n0, { cf = cf, w = w, hs = hs })
	hide(cf, "Bed", "Under the Bed", 1.0, -w / 2 - 0.1, -w / 2 - 2.4, 2)
end
local function barrel(cf, label, d)
	d = d or 4
	local n0 = #all
	local x = cf * CFrame.new(0, 2.6, 0) * UP
	P(V(5.2, d, d), x, vary(C.wood, 0.1), M.WoodPlanks, { shape = "Cylinder" })
	for _, y in { 0.8, 2.6, 4.4 } do
		P(V(0.3, d + 0.2, d + 0.2), cf * CFrame.new(0, y, 0) * UP, C.iron, M.CorrodedMetal, { shape = "Cylinder", nc = true })
	end
	job("Barrel", n0, { cf = cf, d = d })
	hide(cf, "Barrel", label or "Barrel", 4.6, -2.2, -4)
end

---------------------------------------------------------------- точки ключей и записки
local spots = {}
local function spot(zone, x, y, z)
	local p = ghost("Spot", CFrame.new(x, y, z), SpotsF)
	p:SetAttribute("Zone", zone)
	table.insert(spots, { zone = zone, x = x, y = y, z = z })
end
local function note(id, cf)
	local p = P(V(1, 0.05, 1.4), cf, rgb(186, 172, 134), M.Fabric, { name = "Note", nc = true, parent = NotesF })
	p:SetAttribute("NoteId", id)
	p:AddTag("Note")
end

lantern(CFrame.new(-6.4, 1, 26.2))
lantern(CFrame.new(6.4, 1, 26.2))
---------------------------------------------------------------- комнаты: 1 этаж
-- холл
rug(0, 16, 1, 9, 13, C.cloth)
tableAt(pose(-9.6, 1, 6, 90), 5, 3, 2, C.wood)
candle(-9.6, 4, 7.6)
note(1, pose(-9.6, 4.05, 5, 70))
painting(pose(-11.3, 8, 2, -90), 3, 4)
painting(pose(11.3, 8, 4, 90), 3.4, 4.4)
do -- напольные часы
	local b = at(pose(10.4, 1, -4, 90))
	b(2, 8, 1.4, 0, 4, 0, C.dark, M.Wood)
	job("Clock", #all - 1, { cf = pose(10.4, 1, -4, 90) })
	b(1.6, 1.6, 0.15, 0, 6.9, -0.75, rgb(170, 160, 130), M.SmoothPlastic, { nc = true })
	b(0.1, 0.7, 0.1, 0.1, 7.1, -0.86, C.iron, M.Metal, { nc = true }, CFrame.Angles(0, 0, rad(35)))
	b(0.7, 0.7, 0.1, 0, 3.6, -0.75, rgb(130, 104, 50), M.CorrodedMetal, { nc = true })
end
do -- люстра
	P(V(11, 0.12, 0.12), CFrame.new(0, 20.5, 6) * UP, C.iron, M.CorrodedMetal, { nc = true, shadow = false })
	chandelier(CFrame.new(0, 15, 6), 3)
	local g = P(V(0.4, 0.4, 0.4), CFrame.new(0, 15.6, 6), rgb(255, 104, 30), M.Neon, { nc = true, nq = true, name = "Flame", shadow = false })
	light(g, C.candle, 30, 1.5, true)
end
chair(pose(9.5, 1, 20, 120), true)
-- гостиная
rug(-24, 11, 1, 13, 11, rgb(70, 58, 42))
do -- камин
	local b = at(pose(-34, 1, 5.5, -90))
	b(7, 5.5, 2.4, 0, 2.75, 0, C.brick, M.Brick)
	b(7.8, 0.5, 3, 0, 5.7, 0, C.stone, M.Slate)
	b(4.6, 6, 1.8, 0, 9, 0.3, C.brick, M.Brick)
	b(3.6, 3, 0.2, 0, 1.6, -1.2, rgb(12, 10, 10), M.Slate, { nc = true })
	local e = b(2.2, 0.3, 0.4, 0, 0.3, -1.4, rgb(255, 96, 30), M.Neon, { nc = true, nq = true, name = "Embers" })
	light(e, rgb(255, 110, 50), 26, 1.3, true)
end
sofa(pose(-22, 1, 6, 90), 7)
sofa(pose(-27, 1, 13, 20), 3.6)
tableAt(pose(-26, 1, 7, 90), 4, 1.8, 2, C.dark)
piano(pose(-26, 1, 22, 0))
candle(-28, 5.6, 22.2)
wardrobe(pose(-14.2, 1, 21, 90))
spot("House", -26, 3.5, 7)
painting(pose(-17.5, 8, 0.6, 180), 3.4, 3)
-- столовая
tableAt(pose(-24, 1, -12, 0), 12, 3.2, 4.4, C.wood)
for i, x in { -28, -24, -20 } do
	chair(pose(x, 1, -8.4, 0), i == 2)
	chair(pose(x, 1, -15.6, 180))
end
candle(-24, 4.2, -12, 1, 20)
for _, x in { -28, -26, -21 } do
	P(V(0.1, 1.2, 1.2), CFrame.new(x, 4.25, -12 + rr(-1, 1)) * UP, rgb(150, 146, 136), M.SmoothPlastic, { shape = "Cylinder", nc = true })
end
spot("House", -28, 4.6, -12.6)
shelf(pose(-31, 1, -1.6, 0), 6, 8)
barrel(pose(-32.6, 1, -20.6, 180 + 45))
-- библиотека
for _, x in { 15.5, 31.5 } do
	shelf(pose(x, 1, 1.6, 180), 5, 10)
end
shelf(pose(34, 1, 6, 90), 6, 10)
shelf(pose(34, 1, 19.5, 90), 5, 10)
for _, z in { 9.5, 17.5 } do
	shelf(pose(23, 1, z, 0), 6, 9)
end
tableAt(pose(30, 1, 13, 90), 6, 3, 3, C.dark)
candle(30, 4, 15)
note(2, pose(30, 4.05, 12, 100))
spot("House", 30, 4.5, 11)
rug(28, 13, 1, 8, 9, rgb(48, 54, 66))
wardrobe(pose(14.2, 1, 21.2, -90))
-- кухня
for i = 0, 3 do
	B(15 + i * 4, 18.9 + i * 4, 1, 4, -23.2, -20.6, vary(rgb(112, 104, 88), 0.1), M.WoodPlanks)
end
B(15, 31, 4, 4.3, -23.3, -20.4, C.stone, M.Slate)
do
	local b = at(pose(33, 1, -21.4, 180))
	b(4, 3.6, 3.4, 0, 1.8, 0, rgb(36, 36, 38), M.CorrodedMetal)
	b(1.6, 9, 1.6, 0, 8, -0.4, rgb(36, 36, 38), M.CorrodedMetal, { nc = true })
end
tableAt(pose(22, 1, -10, 0), 7, 3.2, 3.6, C.wood)
for i = 0, 3 do -- подвешенные ножи и крюки
	P(V(0.1, 1.6, 0.35), CFrame.new(18 + i * 2.2, 8.2, -22.9), rgb(110, 108, 104), M.CorrodedMetal, { nc = true })
end
P(V(9, 0.2, 0.2), CFrame.new(21.3, 9.1, -22.9), C.iron, M.CorrodedMetal, { nc = true })
P(V(3, 0.06, 2), CFrame.new(21, 1.04, -14.5) * CFrame.Angles(0, 0.5, 0), rgb(52, 12, 10), M.SmoothPlastic, { nc = true, refl = 0.05 })
candle(24, 4.2, -10)
spot("House", 20.6, 4.7, -10.4)
wardrobe(pose(33.6, 1, -4, 90))

---------------------------------------------------------------- 2 этаж
candle(-10, 14, -22.6, 0.8, 18)
rug(-10.1, -2, 14, 3, 24, C.cloth)
-- спальня хозяев
bed(pose(-30, 14, 19, 0), C.cloth, 7, -1)
wardrobe(pose(-14.2, 14, 5, 90))
tableAt(pose(-34, 14, 13, 90), 3, 2.6, 2)
candle(-34, 16.6, 13)
rug(-24, 11, 14, 10, 9, C.cloth)
tableAt(pose(-20, 14, 22, 0), 5, 3, 2)
P(V(4, 4, 0.2), CFrame.new(-20, 19.4, 23), rgb(70, 80, 90), M.Glass, { nc = true, refl = 0.25 })
spot("House", -21, 17.5, 21.8)
note(3, pose(-18.6, 17.05, 21.8, 20))
-- детская
bed(pose(-30.6, 14, -20.4, 180), rgb(60, 76, 96), 4.4)
do
	local m = new("Model", "RockingChair", FurnF)
	m:AddTag("Rocking")
	local cf = pose(-18, 14, -8, 40)
	local b = at(cf)
	local function q(sx, sy, sz, x, y, z, col)
		b(sx, sy, sz, x, y, z, col or C.wood, M.Wood, { parent = m, nc = true })
	end
	q(2.4, 0.25, 2.2, 0, 2, 0)
	q(2.4, 3.4, 0.25, 0, 3.8, 1)
	for _, s in { -1, 1 } do
		q(0.2, 0.25, 3.8, s, 0.15, 0, C.dark)
		q(0.2, 2, 0.2, s, 1.1, -0.8, C.dark)
		q(0.2, 2, 0.2, s, 1.1, 0.8, C.dark)
	end
	-- кукла
	q(0.8, 1, 0.5, 0, 2.7, 0.5, rgb(120, 104, 96))
	b(0.8, 0.8, 0.8, 0, 3.5, 0.5, rgb(178, 160, 144), M.SmoothPlastic, { parent = m, nc = true, shape = "Ball" })
	for _, s in { -1, 1 } do
		b(0.14, 0.14, 0.1, s * 0.16, 3.55, 0.12, rgb(8, 6, 6), M.SmoothPlastic, { parent = m, nc = true })
	end
	ghost("Pivot", cf, m)
end
for i = 1, 7 do
	crate(rr(-26, -21), 14, rr(-4.6, -2), rr(0.6, 1), rr(0, 90))
end
shelf(pose(-31, 14, -1.6, 0), 6, 6)
candle(-31, 20, -1.6, 0.7)
crate(-15.2, 14, -14.6, 2.2, 10)
spot("House", -15.2, 16.8, -14.6)
-- гостевая
bed(pose(30, 14, 4.5, 180), rgb(74, 84, 56), 5.4, -1)
wardrobe(pose(14.2, 14, 6, -90))
tableAt(pose(32, 14, 21.4, 0), 5, 3, 2.4)
candle(33.5, 17, 21.4)
spot("House", 31, 17.5, 21.4)
do -- брошенный чемодан
	local b = at(pose(22, 14, 15, 30))
	b(3, 1, 2, 0, 0.5, 0, rgb(72, 48, 34), M.Fabric, { nc = true })
	b(3, 2, 0.4, 0, 1.4, 1.1, rgb(72, 48, 34), M.Fabric, { nc = true }, CFrame.Angles(rad(-15), 0, 0))
end
-- ванная и лестница на чердак
do
	local b = at(pose(33, 14, -18, 90))
	b(7, 2.4, 3.6, 0, 1.4, 0, rgb(156, 152, 142), M.Marble)
	b(6.2, 0.1, 2.8, 0, 2.62, 0, rgb(40, 18, 16), M.SmoothPlastic, { nc = true, refl = 0.15 })
	job("Bath", #all - 2, { cf = pose(33, 14, -18, 90) })
end
B(17, 20, 14, 17, -23.3, -21.2, rgb(150, 146, 138), M.Marble)
P(V(3, 3.6, 0.15), CFrame.new(18.5, 20.5, -23.2), rgb(74, 84, 92), M.Glass, { nc = true, refl = 0.3 })
candle(17.8, 17, -22)
wardrobe(pose(24.5, 14, -21.8, 180))
spot("House", 19.4, 17.5, -22)

---------------------------------------------------------------- лампы на стенах
for _, y in { 8, 21 } do
	for _, s in { -1, 1 } do
		sconce(s * 11.3, y, -9, s * 90)
		sconce(s * 11.3, y, 20.5, s * 90)
	end
	sconce(-24, y, 23.2, 0)
	sconce(24, y, 23.2, 0)
	sconce(-24, y, -23.2, 180)
	sconce(-17, y, -0.7, 0)
	sconce(20, y, 0.7, 180)
end
sconce(-29, 8, 0.7, 180)
sconce(-17, 21, 0.7, 180)
sconce(17, 8, -0.7, 0)
sconce(35.2, 8, -17.6, 90)
sconce(12.7, 21, -11, -90)
sconce(35.2, 21, -4, 90)
for _, y in { 8, 21 } do -- крылья
	for _, s in { -1, 1 } do
		sconce(s * 56, y, 0.7, 180)
		sconce(s * 56, y, -0.7, 0)
	end
end
sconce(-36.7, 8, 10, 90)
sconce(36.7, 8, 20, -90)
sconce(36.7, 21, 19, -90)
sconce(-36.7, 21, 18, 90)
sconce(63.2, 8, -19, 90)
sconce(-63.2, 21, -20, -90)
sconce(63.2, 21, -15, 90)
for _, s in { -1, 1 } do -- бальный зал
	sconce(s * 21.2, 8, -38, s * 90)
	sconce(s * 4.6, 8, -51.2, 180)
end
sconce(9, 8, -24.8, 0)

---------------------------------------------------------------- чердак
for _, x in { -52, -24, 0, 24, 52 } do -- лампы, подвешенные к балкам
	P(V(0.08, 2.4, 0.08), CFrame.new(x, 37.6, 0), C.iron, M.Metal, { nc = true, nq = true })
	lantern(CFrame.new(x, 35, 0))
end
for _, x in { -52, -24, 0, 24, 48 } do
	for _, z in { -9, 9 } do
		B(x - 0.4, x + 0.4, 27, 39, z - 0.4, z + 0.4, C.dark, M.Wood)
	end
	B(x - 0.4, x + 0.4, 38.6, 39.4, -9, 9, C.dark, M.Wood, { nc = true })
end
-- низкие стенки под скатами: в самый угол не забиться, там Садовник не дотянулся бы
for _, s in { -1, 1 } do
	for x = -HX + 0.6, HX - 0.7, 12.7 do
		B(x, math.min(x + 12.7, HX - 0.6), 27, 35, s * 14.3 - 0.15, s * 14.3 + 0.15, vary(C.wood, 0.1), M.WoodPlanks, { name = "KneeWall" })
	end
end
-- перегородка с проходом
B(-6.2, -5.8, 27, 36, -16, -3, C.wood, M.WoodPlanks)
B(-6.2, -5.8, 27, 36, 3, 16, C.wood, M.WoodPlanks)
B(-36.2, -35.8, 27, 36, -16, -2, C.wood, M.WoodPlanks)
B(-36.2, -35.8, 27, 36, 4, 16, C.wood, M.WoodPlanks)
B(35, 35.4, 27, 36, -16, -6.4, C.wood, M.WoodPlanks)
B(35, 35.4, 27, 36, 0, 16, C.wood, M.WoodPlanks)
for _, c in { { -30, 11, 3.4 }, { -26.6, 12.2, 2.6 }, { -33.8, -12, 3 }, { 5, 12, 3 }, { 8.4, 12.3, 2.4 }, { 28, 11.6, 3.6 }, { 20.6, 12.3, 2.4 }, { 17.5, -12.2, 2.6 }, { -38, 12, 3 }, { -41, 12.6, 2 }, { -60, -9, 3 }, { 41, -12, 3 }, { 57, 11.6, 3.4 }, { 60.5, 12.4, 2.2 } } do
	crate(c[1], 27, c[2], c[3], rr(-20, 20))
end
for _, c in { { -14, 10 }, { -17, -11 }, { 16, 9 }, { 43, 9 }, { 54, 6 } } do
	sheeted(pose(c[1], 27, c[2], rr(0, 180)))
end
do -- круг со свечами
	for i = 0, 5 do
		local a = rad(i * 60)
		local x, z = -22 + math.cos(a) * 3.4, math.sin(a) * 3.4
		if i % 3 == 0 then
			candle(x, 27, z, 0.9, 20)
		else
			P(V(0.6, 0.3, 0.3), CFrame.new(x, 27.3, z) * UP, C.wax, M.SmoothPlastic, { shape = "Cylinder", nc = true })
		end
	end
	P(V(0.05, 6, 6), CFrame.new(-22, 27.04, 0) * UP, rgb(60, 14, 12), M.SmoothPlastic, { shape = "Cylinder", nc = true })
end
spot("House", -22, 28, 0)
spot("House", -33, 28, 4)
note(4, pose(-19, 27.06, 5, 30))
wardrobe(pose(-33.4, 27, -5, -90))
wardrobe(pose(33.4, 27, 3.4, 90))
-- комната прислуги в западном конце, свалка в восточном
bed(pose(-56, 27, 11.4, 0), rgb(66, 60, 52), 4.4, -1)
tableAt(pose(-60.5, 27, 2, 90), 3, 2.6, 2)
candle(-60.5, 29.6, 2.6, 0.8)
spot("House", -60.6, 30.4, 1.2)
wardrobe(pose(61.2, 27, 6.2, 90))
crate(51, 27, -12.4, 2.6, 8)
spot("House", 51, 30.4, -12.4)

---------------------------------------------------------------- крылья: 1 этаж
-- бильярдная
rug(-50, 12, 1, 17, 12, rgb(46, 54, 44))
tableAt(pose(-50, 1, 12, 0), 11, 3.2, 6, C.dark)
P(V(10, 0.12, 5), CFrame.new(-50, 4.24, 12), rgb(38, 66, 50), M.Fabric, { nc = true, shadow = false })
for _, q in { { -53.4, 11 }, { -52.6, 13.2 }, { -49, 12.4 }, { -47.6, 10.6 }, { -46.8, 13.6 } } do
	P(V(0.42, 0.42, 0.42), CFrame.new(q[1], 4.5, q[2]), pick({ rgb(120, 44, 36), rgb(150, 140, 116), rgb(52, 60, 84) }), M.SmoothPlastic, { shape = "Ball", nc = true, nq = true, shadow = false })
end
for i = 0, 3 do -- кии на стене
	P(V(0.14, 5.4, 0.14), CFrame.new(-44.6 + i * 0.6, 6, 0.75) * CFrame.Angles(0, 0, rad(i * 1.5)), C.wood, M.Wood, { nc = true, nq = true, shadow = false })
end
candle(-45.4, 4.2, 14.2)
spot("House", -51, 4.9, 10.6)
shelf(pose(-62, 1, 4.6, -90), 5, 9)
wardrobe(pose(-61.4, 1, 20.4, -90))
chair(pose(-41, 1, 6, 70), true)
chair(pose(-56, 1, 19.6, 10))
painting(pose(-36.7, 8, 6, 90), 3, 3.8)
-- служебная лестница и кладовая
barrel(pose(-60.8, 1, -3.4, -45))
tableAt(pose(-55.6, 1, -2.2, 0), 4, 3, 2.2)
spot("House", -55.6, 4.6, -2.2)
shelf(pose(-43.6, 1, -1.6, 0), 5, 8)
crate(-38.4, 1, -2.4, 2.8, 8)
crate(-38.6, 3.8, -2.3, 1.8, 30)
candle(-38.4, 5.6, -2.4, 0.7)
-- кабинет
rug(51, 13, 1, 15, 11, rgb(64, 34, 32))
tableAt(pose(52, 1, 13, 0), 8, 3.2, 3.6, C.dark)
chair(pose(52, 1, 16.6, 0))
candle(55, 4.2, 13)
spot("House", 50, 4.8, 13)
shelf(pose(62, 1, 5.6, 90), 6, 10)
shelf(pose(62, 1, 18.6, 90), 5, 10)
sofa(pose(43, 1, 21.6, 0), 7)
wardrobe(pose(38.4, 1, 5, -90))
painting(pose(44, 8, 0.6, 180), 3.6, 3)
-- мастерская: верстак и недоделанный гроб
tableAt(pose(50, 1, -21.6, 0), 13, 3.2, 3, C.wood)
for i = 0, 4 do
	P(V(0.12, rr(1.2, 2), 0.4), CFrame.new(47.6 + i * 1.2, 7.4, -23.1), C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
end
candle(55, 4.2, -21.4)
spot("House", 46, 4.8, -21.4)
tableAt(pose(50, 1, -9.6, 14), 7.4, 2.4, 2.8, C.dark)
do
	local b = at(pose(50, 3.4, -9.6, 14))
	b(6.8, 0.2, 2.2, 0, 0.1, 0, C.floor, M.WoodPlanks, { nc = true })
	for _, s in { -1, 1 } do
		b(6.8, 1.4, 0.2, 0, 0.7, s * 1.1, C.floor, M.WoodPlanks, { nc = true })
		b(0.2, 1.4, 2.2, s * 3.4, 0.7, 0, C.floor, M.WoodPlanks, { nc = true })
	end
	b(7, 0.25, 2.5, 0.4, -1.6, 2.9, C.floor, M.WoodPlanks, { nc = true }, CFrame.Angles(rad(-58), 0, 0)) -- крышка прислонена
end
crate(60.6, 1, -3.2, 3, 6)
crate(57.4, 1, -2.6, 2.2, 24)
crate(60.7, 4, -3.2, 2, 40)
barrel(pose(39.6, 1, -20.4, 225))

---------------------------------------------------------------- бальный зал: гости под простынями всё ещё стоят парами
rug(0, -38, 1, 24, 17, C.cloth)
for _, x in { -13, 13 } do
	for _, z in { -31, -45 } do
		B(x - 0.7, x + 0.7, 1, 13, z - 0.7, z + 0.7, C.trim, M.Wood)
		B(x - 1, x + 1, 1, 1.8, z - 1, z + 1, C.dark, M.Wood, { nc = true })
		B(x - 1, x + 1, 12.2, 13, z - 1, z + 1, C.dark, M.Wood, { nc = true })
	end
end
for i = 0, 2 do
	local a = rad(20 + i * 120)
	local x, z = math.cos(a) * 7.4, -38 + math.sin(a) * 5.6
	sheeted(pose(x - 1.3, 1, z, 90 + i * 30))
	sheeted(pose(x + 1.3, 1, z, -90 + i * 30))
end
chandelier(CFrame.new(0, 1.8, -38) * CFrame.Angles(rad(9), 0, rad(6)), 2.6) -- рухнула посреди танца
piano(pose(17, 1, -50, 180))
candle(18.6, 5.6, -50.2)
wardrobe(pose(19.4, 1, -27.6, 90))
tableAt(pose(-19.4, 1, -38, 90), 9, 3, 2.6, C.wood)
spot("House", -19.4, 4.6, -36)
candle(-19.4, 4, -40)
for _, q in { { -9, -26, 185 }, { -6, -26.2, 170 }, { 12, -50, 10 }, { -12, -50, -8 } } do
	chair(pose(q[1], 1, q[2], q[3]))
end
chair(pose(9, 1, -29, 50), true)

---------------------------------------------------------------- крылья: 2 этаж
-- портретная
rug(-50, 12, 14, 6, 19, C.cloth)
for i, z in { 11.4, 16, 21 } do
	painting(pose(-36.7, 21, z, 90), 3 + i % 2 * 0.6, 4.4)
end
for _, x in { -44, -60 } do
	painting(pose(x, 21, 0.6, 180), 3.2, 4.2)
end
painting(pose(-63.2, 21, 5, -90), 3.4, 4.4)
painting(pose(-63.2, 21, 18.4, -90), 3, 4)
tableAt(pose(-50, 14, 14, 90), 4, 3, 2.6, C.dark)
spot("House", -50, 17.6, 14)
sheeted(pose(-58, 14, 7, 30))
wardrobe(pose(-61.4, 14, 21, -90))
-- швейная
wardrobe(pose(-42.4, 14, -2.4, 0))
tableAt(pose(-57.6, 14, -4.4, 0), 7, 3, 3)
candle(-59.6, 17, -4.4)
spot("House", -56.4, 17.6, -4.4)
chair(pose(-57.6, 14, -7.6, 180))
sheeted(pose(-46, 14, -12.6, 110))
-- лазарет
bed(pose(57.6, 14, 20.8, 0), rgb(84, 92, 88), 4.4)
bed(pose(45, 14, 20.8, 0), rgb(84, 92, 88), 4.4)
tableAt(pose(51.3, 14, 22, 0), 2, 2.6, 2)
candle(51.3, 16.6, 22, 0.8)
tableAt(pose(47, 14, 2.4, 0), 6, 3, 2.4)
spot("House", 48, 17.6, 2.4)
P(V(2.2, 0.06, 1.4), CFrame.new(46, 17.04, 2.4) * CFrame.Angles(0, 0.3, 0), rgb(52, 12, 10), M.SmoothPlastic, { nc = true })
-- архив
shelf(pose(49, 14, -12.6, 0), 7, 9)
shelf(pose(50, 14, -22.2, 180), 6, 9)
tableAt(pose(40.4, 14, -21.4, 0), 5, 3, 2.6)
candle(38.8, 17, -21.4)
spot("House", 41.4, 17.6, -21.4)
wardrobe(pose(61.4, 14, -20.4, 90))

---------------------------------------------------------------- земля
cur = GroundF
B(-420, 420, -4, 0, -330, 440, rgb(48, 56, 38), M.Grass, { name = "Ground" })
local function path(x0, x1, z0, z1, y)
	B(x0, x1, 0, y or 0.08, z0, z1, rgb(70, 64, 56), M.Cobblestone, { nc = true, name = "Path", shadow = false })
end
path(-3.5, 3.5, 32.6, 44)
path(-88, 88, 35.5, 40, 0.06)
for _, s in { -1, 1 } do
	path(math.min(s * 67, s * 134), math.max(s * 67, s * 134), -14, -10)
	path(math.min(s * 68, s * 72), math.max(s * 68, s * 72), -62, 35.5, 0.07) -- кольцо вокруг дома
end
path(-134, 128, -62, -58, 0.06)
path(-2.5, 2.5, -58, -54.5)
path(-134, -130, -70, -62) -- к часовне
path(124, 128, -78, -62) -- к каретному сараю
path(47, 50, -77, -62, 0.07) -- к беседке
for _ = 1, 74 do -- лужи
	local x, z
	repeat
		if rnd() < 0.4 then
			x, z = rr(MX + 3, -MX - 3), rr(46, GZ - 4)
			if z > MZ1 then
				x = rr(-15, 15)
			end
		else
			x, z = rr(-WX + 4, WX - 4), rr(WZ0 + 5, 34)
		end
	until not inHouse(x, z, 6)
	P(V(0.1, rr(2, 5), rr(2, 4)), CFrame.new(x, 0.06, z) * UP, rgb(38, 46, 56), M.Glass, { shape = "Cylinder", nc = true, nq = true, t = 0.25, refl = 0.3, shadow = false, name = "Puddle" })
end

---------------------------------------------------------------- ограда участка
cur = YardF
local function stoneWall(x0, z0, x1, z1)
	local a, b = V(x0, 0, z0), V(x1, 0, z1)
	local L = (b - a).Magnitude
	local cf = lookAt(a, b)
	P(V(1.6, 11, L + 1.6), cf * CFrame.new(0, 5.5, -L / 2), vary(rgb(58, 61, 70), 0.06), M.Brick, { name = "OuterWall" })
	P(V(2.2, 0.6, L + 2.2), cf * CFrame.new(0, 11.2, -L / 2), C.stone, M.Slate, { nc = true })
	for i = 1, math.floor(L / 3) do
		P(V(0.15, 1.8, 0.15), cf * CFrame.new(0, 12.3, -i * 3), C.iron, M.CorrodedMetal, { nc = true, shadow = false })
	end
	P(V(1.6, 40, L + 1.6), cf * CFrame.new(0, 31, -L / 2), C.stone, M.SmoothPlastic, { t = 1, nq = true, shadow = false, name = "Barrier" })
end
stoneWall(-WX, WZ0, WX, WZ0)
for _, s in { -1, 1 } do
	local mx = s * (-MX + 2.5)
	stoneWall(s * WX, WZ0, s * WX, WZ1)
	stoneWall(s * WX, WZ1, mx, WZ1)
	stoneWall(mx, WZ1, mx, MZ1 + 2.5)
	stoneWall(mx, MZ1 + 2.5, s * 20, MZ1 + 2.5)
	stoneWall(s * 20, MZ1 + 2.5, s * 20, GZ)
	stoneWall(s * 20, GZ, s * 5.6, GZ)
end

---------------------------------------------------------------- лабиринт
cur = MazeF
seed = 31007 -- своё зерно: правки дома не перекраивают лабиринт
local function key(c, r)
	return r * 100 + c
end
local wallsV, wallsH = {}, {} -- wallsV[key(c,r)] справа от клетки, wallsH — снизу
for r = 1, ROWS do
	for c = 1, COLS do
		wallsV[key(c, r)] = true
		wallsH[key(c, r)] = true
	end
end
local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local function setWall(c, r, d, v)
	if d[1] == 1 then
		wallsV[key(c, r)] = v
	elseif d[1] == -1 then
		wallsV[key(c - 1, r)] = v
	elseif d[2] == 1 then
		wallsH[key(c, r)] = v
	else
		wallsH[key(c, r - 1)] = v
	end
end
local function hasWall(c, r, d)
	local c2, r2 = c + d[1], r + d[2]
	if c2 < 1 or c2 > COLS or r2 < 1 or r2 > ROWS then
		return true
	end
	if d[1] == 1 then
		return wallsV[key(c, r)]
	elseif d[1] == -1 then
		return wallsV[key(c - 1, r)]
	elseif d[2] == 1 then
		return wallsH[key(c, r)]
	end
	return wallsH[key(c, r - 1)]
end
do
	local seen, stack = { [key(MC, 1)] = true }, { { MC, 1 } }
	while #stack > 0 do
		local top = stack[#stack]
		local opts = {}
		for _, d in dirs do
			local c, r = top[1] + d[1], top[2] + d[2]
			if c >= 1 and c <= COLS and r >= 1 and r <= ROWS and not seen[key(c, r)] then
				table.insert(opts, d)
			end
		end
		if #opts == 0 then
			table.remove(stack)
		else
			local d = pick(opts)
			setWall(top[1], top[2], d, false)
			local c, r = top[1] + d[1], top[2] + d[2]
			seen[key(c, r)] = true
			table.insert(stack, { c, r })
		end
	end
end
local function inPlaza(c, r)
	return math.abs(c - MC) <= 1 and r >= 5 and r <= 7
end
for r = 5, 7 do
	for c = MC - 1, MC + 1 do
		if c <= MC then
			wallsV[key(c, r)] = false
		end
		if r < 7 then
			wallsH[key(c, r)] = false
		end
	end
end
local function deadEnds()
	local out = {}
	for r = 1, ROWS do
		for c = 1, COLS do
			local n, openD = 0, nil
			for _, d in dirs do
				if hasWall(c, r, d) then
					n += 1
				else
					openD = d
				end
			end
			if n == 3 and not (r == 1 and (c == MC or c == 2 or c == COLS - 1)) and not (r == ROWS and c == MC) then
				table.insert(out, { c = c, r = r, d = openD })
			end
		end
	end
	return out
end
-- петли, чтобы от погони можно было уйти: оставляем только 7 тупиков
do
	local de = deadEnds()
	while #de > 7 do
		local e = pick(de)
		local opts = {}
		for _, d in dirs do
			local c2, r2 = e.c + d[1], e.r + d[2]
			if hasWall(e.c, e.r, d) and c2 >= 1 and c2 <= COLS and r2 >= 1 and r2 <= ROWS then
				table.insert(opts, d)
			end
		end
		setWall(e.c, e.r, pick(opts), false)
		de = deadEnds()
	end
end
local function cx(c)
	return MX + (c - 0.5) * PITCH
end
local function cz(r)
	return MZ + (r - 0.5) * PITCH
end
local HH = 11
local hedges = {}
local function hedge(x0, z0, x1, z1)
	local hx, hz = 1, 1
	local wall = B(x0 - hx, x1 + hx, 0, HH + rr(-0.4, 0.4), z0 - hz, z1 + hz, vary(C.hedge, 0.12), M.LeafyGrass, { name = "Hedge" })
	table.insert(hedges, { part = wall, long = x1 > x0 and "x" or "z", x0 = x0 - hx, x1 = x1 + hx, z0 = z0 - hz, z1 = z1 + hz })
	local L = math.max(x1 - x0, z1 - z0)
	for _ = 1, math.ceil(L / 3.5) do -- неровная листва
		local t = rnd()
		local x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
		local side = rnd() < 0.5
		P(V(rr(1.6, 2.8), rr(1, 2.4), rr(1.6, 2.8)),
			CFrame.new(x + rr(-0.5, 0.5), side and rr(1, HH - 1) or HH, z + rr(-0.5, 0.5)) * CFrame.Angles(rr(-0.4, 0.4), rr(0, 3), rr(-0.4, 0.4)),
			vary(C.hedge, 0.25), M.LeafyGrass, { nc = true, nq = true, name = "Leaves", shadow = false })
	end
end
-- горизонтальные ряды (вдоль X), линия j между рядами j и j+1
for j = 0, ROWS do
	local s
	for c = 1, COLS + 1 do
		local on = false
		if c <= COLS then
			if j == 0 then
				on = not (c == MC or c == 2 or c == COLS - 1)
			elseif j == ROWS then
				on = c ~= MC
			else
				on = wallsH[key(c, j)]
			end
		end
		if on and not s then
			s = c
		elseif not on and s then
			hedge(MX + (s - 1) * PITCH, MZ + j * PITCH, MX + (c - 1) * PITCH, MZ + j * PITCH)
			s = nil
		end
	end
end
for i = 0, COLS do
	local s
	for r = 1, ROWS + 1 do
		local on = false
		if r <= ROWS then
			on = (i == 0 or i == COLS) or wallsV[key(i, r)]
		end
		if on and not s then
			s = r
		elseif not on and s then
			hedge(MX + i * PITCH, MZ + (s - 1) * PITCH, MX + i * PITCH, MZ + (r - 1) * PITCH)
			s = nil
		end
	end
end
-- Стена, упёршаяся в другую, кончается у её грани: заходя внутрь, она даёт две грани в одной плоскости, и они мерцают.
-- Для уже сохранённого плейса то же делает tools/maze_fix.py, проверяет tools/zfight.py.
do
	local function cut(a, b, lo, hi): boolean
		if a[lo] == b[lo] and b[hi] < a[hi] then
			a[lo] = b[hi]
		elseif a[hi] == b[hi] and b[lo] > a[lo] then
			a[hi] = b[lo]
		else
			return false
		end
		return true
	end
	for _, a in hedges do
		for _, b in hedges do
			if a.long == "x" and b.long == "z" and a.x0 < b.x1 and b.x0 < a.x1 and a.z0 < b.z1 and b.z0 < a.z1 then
				assert(cut(a, b, "x0", "x1") or cut(b, a, "z0", "z1"), "стены лабиринта пересеклись крестом")
			end
		end
	end
	for _, w in hedges do
		w.part.Size = V(w.x1 - w.x0, w.part.Size.Y, w.z1 - w.z0)
		w.part.CFrame = CFrame.new((w.x0 + w.x1) / 2, w.part.CFrame.Y, (w.z0 + w.z1) / 2)
	end
end
-- арка у входа, фонари
local function arch(x, z)
	for _, s in { -1, 1 } do
		B(x + s * 4.4 - 0.4, x + s * 4.4 + 0.4, 0, 11, z - 1.4, z - 0.6, C.iron, M.CorrodedMetal, { nc = true })
		lantern(CFrame.new(x + s * 5.4, 11.1, z - 1))
	end
	B(x - 4.9, x + 4.9, 10.6, 11.4, z - 1.3, z - 0.7, C.iron, M.CorrodedMetal, { nc = true })
end
arch(0, 43)
-- центр: сухой фонтан и плачущая статуя
do
	local x, z = cx(MC), cz(6)
	P(V(1.6, 13, 13), CFrame.new(x, 0.8, z) * UP, C.stone, M.Slate, { shape = "Cylinder" })
	job("Basin", #all - 1, { cf = CFrame.new(x, 0, z) })
	P(V(0.2, 11.6, 11.6), CFrame.new(x, 1.62, z) * UP, rgb(20, 28, 30), M.Glass, { shape = "Cylinder", nc = true, refl = 0.3 })
	B(x - 1.5, x + 1.5, 0, 4, z - 1.5, z + 1.5, C.stone, M.Slate)
	job("Plinth", #all - 1, { cf = CFrame.new(x, 0, z) })
	local n0 = #all
	local b = at(pose(x, 4, z, 0))
	local st = rgb(120, 122, 122)
	b(2, 4, 1.6, 0, 2, 0, st, M.Marble)
	b(1.2, 1.3, 1.2, 0, 4.7, -0.1, st, M.Marble, { shape = "Ball", nc = true })
	for _, s in { -1, 1 } do
		b(0.45, 2, 0.45, s * 0.7, 3.9, -0.6, st, M.Marble, { nc = true }, CFrame.Angles(rad(35), 0, rad(s * 18)))
		b(0.3, 3.8, 2.4, s * 1.3, 4, 1.3, st, M.Marble, { nc = true }, CFrame.Angles(rad(-15), rad(s * 28), 0))
	end
	job("Angel", n0, { cf = CFrame.new(x, 4, z) })
	lantern(CFrame.new(x + 5.4, 1.6, z + 1))
end
local function bushHide(cf)
	local b, n0 = at(cf), #all
	for _ = 1, 9 do
		b(rr(2.2, 3.4), rr(2, 3.4), rr(2, 3), rr(-1.4, 1.4), rr(1, 4), rr(-0.6, 0.8), vary(rgb(46, 74, 38), 0.2), M.LeafyGrass, { nc = true, nq = true, shadow = false },
			CFrame.Angles(rr(-0.4, 0.4), rr(0, 3), 0))
	end
	b(4.4, 5, 2.8, 0, 2.5, 0.2, rgb(34, 54, 28), M.LeafyGrass)
	job("Bush", n0, { cf = cf })
	hide(cf, "Bush", "Thick Bush", 3.6, -2, -4.2)
end
-- точки ключей: каменные чаши в далёких клетках
local function pedestal(zone, x, z)
	P(V(2.6, 1, 1), CFrame.new(x, 1.3, z) * UP, C.stone, M.Slate, { shape = "Cylinder" })
	P(V(0.5, 2.2, 2.2), CFrame.new(x, 2.8, z) * UP, C.stone, M.Slate, { shape = "Cylinder" })
	job("Pedestal", #all - 2, { cf = CFrame.new(x, 0, z) })
	spot(zone, x, 3.7, z)
end
local dead = deadEnds()
local used = {}
for i, e in dead do
	used[key(e.c, e.r)] = true
	local bx, bz = cx(e.c) - e.d[1] * 2, cz(e.r) - e.d[2] * 2
	local cf = lookAt(V(bx, 0, bz), V(bx + e.d[1], 0, bz + e.d[2]))
	if i % 2 == 0 then
		bushHide(cf)
	else
		pedestal("Maze", bx, bz)
	end
end
for _, q in { { 1, 4 }, { 11, 3 }, { 2, 7 }, { 10, 7 }, { 1, 10 }, { 11, 10 }, { 4, 9 }, { 8, 9 }, { 8, 3 }, { 4, 3 } } do
	if not used[key(q[1], q[2])] then
		local sx, sz = 0, 0
		for _, d in dirs do
			if hasWall(q[1], q[2], d) then
				sx, sz = d[1], d[2]
			end
		end
		pedestal("Maze", cx(q[1]) + sx * 2.6, cz(q[2]) + sz * 2.6)
	end
end
-- бочки-укрытия и фонари вдоль проходов
local function against(c, r)
	for _, d in dirs do
		if hasWall(c, r, d) then
			local x, z = cx(c) + d[1] * 2.4, cz(r) + d[2] * 2.4
			return lookAt(V(x, 0, z), V(x - d[1], 0, z - d[2])), d
		end
	end
end
for _, q in { { 3, 2 }, { 9, 5 }, { 3, 9 }, { 8, 10 }, { 10, 8 } } do
	local cf = against(q[1], q[2])
	if cf and not used[key(q[1], q[2])] then
		used[key(q[1], q[2])] = true
		barrel(cf, "Garden Barrel", 3.2)
	end
end
for r = 1, ROWS do -- фонарь примерно в каждой пятой клетке: от одного видно следующий
	for c = 1, COLS do
		if (c + 2 * r) % 5 == 0 and not inPlaza(c, r) then
			lampPost(cx(c) + 3.3, cz(r) + 3.3, 7.4)
		end
	end
end
for _, s in { -1, 1 } do
	lampPost(cx(MC) + s * 11, cz(6) - 11)
	lampPost(cx(MC) + s * 11, cz(6) + 11)
end

---------------------------------------------------------------- деревья
cur = YardF
local function deadTree(x, z, h, coll)
	local n0 = #all
	local lean = CFrame.new(x, 0, z) * CFrame.Angles(rr(-0.06, 0.06), rr(0, 6), rr(-0.06, 0.06))
	P(V(h * 0.62, h * 0.075, h * 0.075), lean * CFrame.new(0, h * 0.3, 0) * UP, C.bark, M.Wood, { shape = "Cylinder", nc = not coll, name = "Trunk" })
	for i = 1, 6 do
		local y = h * rr(0.35, 0.62)
		local L = h * rr(0.25, 0.45)
		local cf = lean * CFrame.new(0, y, 0) * CFrame.Angles(0, i * 1.05 + rr(-0.3, 0.3), 0) * CFrame.Angles(rad(rr(25, 60)), 0, 0)
		P(V(h * 0.03, h * 0.03, L), cf * CFrame.new(0, 0, -L / 2), C.bark, M.Wood, { nc = true, nq = true })
		P(V(h * 0.016, h * 0.016, L * 0.6), cf * CFrame.new(0, 0, -L * 0.9) * CFrame.Angles(rad(rr(-40, 30)), rad(rr(-50, 50)), 0) * CFrame.new(0, 0, -L * 0.3),
			C.bark, M.Wood, { nc = true, nq = true })
	end
	job("Tree", n0, { cf = CFrame.new(x, 0, z), h = h })
end
for _, t in { { -24, 34.5, 24 }, { 24, 34.5, 26 }, { -88, 24, 28 }, { -104, -28, 30 }, { 80, 34, 22 }, { -120, 4, 26 }, { 98, -40, 24 }, { 16, GZ - 8, 24 }, { -15, GZ - 6, 26 }, { -56, 33, 25 }, { 57, 33, 23 }, { 140, 8, 27 }, { 142, -58, 26 }, { -142, -50, 28 }, { -40, -46, 26 }, { 44, -44, 27 } } do
	deadTree(t[1], t[2], t[3], true)
end
local function pine(x, z, h)
	P(V(h * 0.35, h * 0.06, h * 0.06), CFrame.new(x, h * 0.17, z) * UP, C.bark, M.Wood, { shape = "Cylinder", nc = true, shadow = false })
	local turn = {}
	for i = 0, 3 do
		turn[i] = { rr(0, 1.5), vary(rgb(22, 32, 28), 0.15) }
	end
	for i = 0, 10 do -- ярусы лап: широкие чередуются с узкими, край получается зубчатым
		local w = h * 0.44 * (1 - i / 11) ^ 0.9 * (i % 2 == 0 and 1 or 0.72)
		local q = turn[i % 4]
		P(V(w, h * 0.085, w), CFrame.new(x, h * (0.2 + i * 0.078), z) * CFrame.Angles(0, q[1] + i * 0.7, 0), q[2], M.LeafyGrass, { nc = true, nq = true, shadow = false })
	end
	job("Pine", #all - 11, { cf = CFrame.new(x, 0, z), h = h })
end
local function outside(x, z, m) -- за оградой, с запасом m
	return not (math.abs(x) < WX + m and z > WZ0 - m and z < WZ1 + m or math.abs(x) < -MX + 3 + m and z > 40 and z < MZ1 + 3 + m
		or math.abs(x) < 20 + m and z > MZ1 and z < GZ + m or math.abs(x) < 11 and z > GZ - 6)
end
for i = 1, 130 do -- лес за оградой
	local x, z
	repeat
		x, z = rr(-WX - 60, WX + 60), rr(WZ0 - 60, GZ + 74)
	until outside(x, z, 8)
	pine(x, z, rr(26, 44))
end

---------------------------------------------------------------- фонари вдоль дорожек
for _, q in {
	{ 12, 41 }, { -12, 41 }, { 45, 41 }, { -45, 41 }, { 73, 34 }, { -73, 34 }, { 73, 4 }, { -73, 4 }, { 106, -8 }, { 100, 30 }, { 128, -17 },
	{ 72, -40 }, { -90, -8 }, { -126, -8 }, { -102, 30 }, { -74, -38 }, { 11, GZ - 16 }, { -11, GZ - 16 }, { 6, GZ + 24 }, { -6, GZ + 24 },
	{ 5, -56.5 }, { -36, -56.5 }, { -74, -64 }, { -106, -56.5 }, { -127, -66 }, { 34, -64 }, { 74, -56.5 }, { 102, -64 }, { 121, -74 }, { -24, -94 }, { 25, -94 }, { -92, -101 }, { 140, -36 }, { -144, 8 },
} do
	lampPost(q[1], q[2])
end

---------------------------------------------------------------- огород
do
	local crops = { "cabbage", "pumpkin", "corn", "dead", "cabbage" }
	for i, kind in crops do
		local z = -36 + (i - 1) * 5 + (i > 4 and 6 or 0)
		B(75, 102, 0, 0.7, z - 1.4, z + 1.4, C.soil, M.Mud, { name = "Bed" })
		for _, s in { -1, 1 } do
			B(75, 102, 0, 0.9, z + s * 1.5 - 0.1, z + s * 1.5 + 0.1, C.wood, M.WoodPlanks, { nc = true })
		end
		for x = 76.5, 101, kind == "corn" and 1.6 or 2.6 do
			local px, pz = x + rr(-0.4, 0.4), z + rr(-0.5, 0.5)
			if kind == "cabbage" and rnd() < 0.8 then
				P(V(1.3, 1.3, 1.3), CFrame.new(px, 1, pz), vary(rgb(70, 92, 56), 0.2), M.LeafyGrass, { shape = "Ball", nc = true })
				job("Cabbage", #all - 1, { cf = CFrame.new(px, 0.62, pz) })
			elseif kind == "pumpkin" and rnd() < 0.8 then
				local s = rr(1.2, 2.2)
				P(V(s, s, s), CFrame.new(px, 0.6 + s * 0.35, pz), vary(rgb(150, 84, 34), 0.2), M.SmoothPlastic, { shape = "Ball", nc = true })
				P(V(0.2, 0.5, 0.2), CFrame.new(px, 0.7 + s * 0.85, pz), rgb(60, 66, 40), M.Wood, { nc = true })
				job("Pumpkin", #all - 2, { cf = CFrame.new(px, 0.6, pz), s = s })
			elseif kind == "corn" then
				local h = rr(5, 7.5)
				P(V(0.25, h, 0.25), CFrame.new(px, h / 2, pz) * CFrame.Angles(rr(-0.1, 0.1), 0, rr(-0.1, 0.1)), rgb(104, 96, 56), M.Wood, { nc = true, nq = true })
				P(V(1.7, 0.1, 0.3), CFrame.new(px, h * 0.55, pz) * CFrame.Angles(0, rr(0, 3), 0.5), rgb(98, 94, 52), M.Fabric, { nc = true, nq = true })
				P(V(1.5, 0.1, 0.3), CFrame.new(px, h * 0.75, pz) * CFrame.Angles(0, rr(0, 3), -0.5), rgb(98, 94, 52), M.Fabric, { nc = true, nq = true })
			elseif kind == "dead" and rnd() < 0.6 then
				P(V(0.15, 1.6, 0.15), CFrame.new(px, 1.3, pz) * CFrame.Angles(rr(-0.5, 0.5), 0, rr(-0.5, 0.5)), rgb(80, 70, 48), M.Wood, { nc = true })
			end
		end
	end
	-- пугало (клиент поворачивает его, когда игрок не смотрит)
	local m = new("Model", "Scarecrow", YardF)
	m:AddTag("Scarecrow")
	local cf = pose(88, 0, -3, 0)
	local b = at(cf)
	local function q(sx, sy, sz, x, y, z, col, mat, sh, rot)
		return b(sx, sy, sz, x, y, z, col, mat, { parent = m, nc = true, nq = true, shape = sh }, rot)
	end
	q(0.35, 7, 0.35, 0, 3.5, 0.3, C.bark, M.Wood)
	q(6.4, 0.3, 0.3, 0, 5.4, 0.3, C.bark, M.Wood)
	q(1.9, 2.8, 1, 0, 4.5, 0, rgb(74, 58, 46), M.Fabric)
	q(5.4, 0.8, 0.8, 0, 5.4, 0, rgb(70, 54, 44), M.Fabric)
	q(1.5, 1.5, 1.5, 0, 6.8, 0, rgb(142, 120, 84), M.Fabric, "Ball")
	for _, s in { -1, 1 } do
		q(0.28, 0.28, 0.1, s * 0.3, 6.95, -0.7, rgb(8, 6, 6), M.SmoothPlastic)
		q(0.2, 1.3, 0.2, s * 2.9, 5, 0, rgb(150, 126, 74), M.Grass)
	end
	q(0.8, 0.08, 0.1, 0, 6.5, -0.7, rgb(8, 6, 6), M.SmoothPlastic)
	q(0.15, 2.6, 2.6, 0, 7.5, 0, rgb(56, 44, 34), M.Fabric, "Cylinder", UP)
	q(0.9, 1.4, 1.4, 0, 7.9, 0, rgb(56, 44, 34), M.Fabric, "Cylinder", UP)
	ghost("Pivot", cf, m)
end
-- сарай: x 112..128, z -41..-26, вход с юга
local function hut(x0, x1, z0, z1, h, side, color, mat, roofC)
	local id = #openings
	-- стены с проёмом 5 студов
	local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
	if side == "z1" then
		open("x", z1, 0, mx, 5, 0, 8.6, "hut")
	else
		open("z", side == "x1" and x1 or x0, 0, mz, 5, 0, 8.6, "hut")
	end
	wall("x", z0, x0, x1, 0, h, 0.8, color, mat)
	wall("x", z1, x0, x1, 0, h, 0.8, color, mat)
	wall("z", x0, z0, z1, 0, h, 0.8, color, mat)
	wall("z", x1, z0, z1, 0, h, 0.8, color, mat)
	local deep = (z1 - z0) / 2
	P(V(x1 - x0 + 2.4, 0.6, z1 - z0 + 2.6), CFrame.new(mx, h + 0.7, mz) * CFrame.Angles(math.asin(0.5 / deep), 0, 0), roofC, M.CorrodedMetal, { name = "HutRoof" })
	-- крыша с уклоном: закрываем щель над задней и боковыми стенами
	B(x0 + 0.4, x1 - 0.4, h, h + 0.95, z0 - 0.35, z0 + 0.35, color, mat, { nc = true })
	for _, x in { x0, x1 } do
		P(V(0.7, 0.95, z1 - z0 + 0.7), CFrame.new(x, h + 0.475, mz) * CFrame.Angles(0, rad(180), 0), color, mat, { nc = true, class = "WedgePart" })
	end
	B(x0, x1, 0, 0.12, z0, z1, C.floor, M.WoodPlanks, { nc = true })
end
hut(112, 128, -41, -26, 10, "z1", rgb(72, 58, 46), M.WoodPlanks, rgb(70, 52, 44))
tableAt(pose(125.4, 0, -33, 90), 8, 3.2, 2.6)
spot("Yard", 125.4, 3.9, -35)
lantern(CFrame.new(125.4, 3.2, -31))
wardrobe(pose(116, 0, -39, 180))
for i = 0, 4 do -- инструменты
	P(V(0.2, 6, 0.2), CFrame.new(112.8, 3.2, -38.5 + i * 2) * CFrame.Angles(0, 0, 0.1), C.wood, M.Wood, { nc = true })
	P(V(0.2, 1.1, 0.9), CFrame.new(112.7, 6.4, -38.5 + i * 2), C.iron, M.CorrodedMetal, { nc = true })
end
note(5, pose(125.2, 3.25, -36.4, 80))
-- теплица: x 106..126, z 4..28
do
	local x0, x1, z0, z1 = 106, 126, 4, 28
	local glass = { t = 0.7, nq = true, shadow = false, name = "Glass" }
	open("x", z0, 0, 116, 5, 0, 8, "hut")
	open("x", z1, 0, 116, 5, 0, 8, "hut")
	for _, z in { z0, z1 } do
		wall("x", z, x0, x1, 0, 1.4, 0.6, C.brick, M.Brick)
		wall("x", z, x0, x1, 1.4, 9, 0.2, rgb(110, 130, 120), M.Glass, glass)
	end
	for _, x in { x0, x1 } do
		wall("z", x, z0, z1, 0, 1.4, 0.6, C.brick, M.Brick)
		wall("z", x, z0, z1, 1.4, 9, 0.2, rgb(110, 130, 120), M.Glass, glass)
		for z = z0, z1, 4 do
			B(x - 0.2, x + 0.2, 0, 9, z - 0.2, z + 0.2, C.iron, M.CorrodedMetal, { nc = true })
		end
	end
	for z = z0, z1, 4 do
		for _, s in { -1, 1 } do
			local a, b = V(116 + s * 10, 9, z), V(116, 13, z)
			local L = (b - a).Magnitude
			P(V(0.3, 0.3, L), lookAt(a, b) * CFrame.new(0, 0, -L / 2), C.iron, M.CorrodedMetal, { nc = true })
		end
	end
	for _, s in { -1, 1 } do
		local a, b = V(116 + s * 10, 9, 16), V(116, 13, 16)
		local L = (b - a).Magnitude
		P(V(24, 0.15, L), lookAt(a, b) * CFrame.new(0, 0, -L / 2), rgb(110, 130, 120), M.Glass, { t = 0.75, nq = true, shadow = false })
		tableAt(CFrame.new(116 + s * 7, 0, 16) * CFrame.Angles(0, rad(90), 0), 16, 3, 3.4)
		for z = 9.5, 22.5, 2.2 do
			P(V(1, 1.1, 1.1), CFrame.new(116 + s * 7, 3.5, z) * UP, rgb(124, 72, 50), M.Slate, { shape = "Cylinder", nc = true })
			job("Pot", #all - 1, { cf = CFrame.new(116 + s * 7, 3, z) })
			if rnd() < 0.7 then
				P(V(1.2, rr(0.8, 2), 1.2), CFrame.new(116 + s * 7, 4.7, z) * CFrame.Angles(0, rr(0, 3), 0), vary(rgb(62, 78, 42), 0.3), M.LeafyGrass, { nc = true, nq = true })
				job("Plant", #all - 1, { cf = CFrame.new(116 + s * 7, 3.85, z) })
			end
		end
	end
	spot("Yard", 109, 4.6, 8.4)
	lantern(CFrame.new(123, 3, 24))
end
-- колодец
do
	local x, z = 85, 18
	P(V(3, 6, 6), CFrame.new(x, 1.5, z) * UP, C.stone, M.Cobblestone, { shape = "Cylinder" })
	P(V(0.1, 4.6, 4.6), CFrame.new(x, 3, z) * UP, rgb(4, 5, 6), M.SmoothPlastic, { shape = "Cylinder", nc = true })
	for _, s in { -1, 1 } do
		B(x + s * 2.7 - 0.2, x + s * 2.7 + 0.2, 0, 8, z - 0.2, z + 0.2, C.wood, M.Wood)
		P(V(7, 0.25, 3.2), CFrame.new(x, 8.4, z + s * 1.3) * CFrame.Angles(rad(s * 28), 0, 0), C.dark, M.WoodPlanks, { nc = true })
	end
	P(V(5.4, 0.4, 0.4), CFrame.new(x, 7, z), C.wood, M.Wood, { nc = true, shape = "Cylinder" })
	spot("Yard", 85, 4, 15.4)
end
barrel(pose(76, 0, 24, -90), "Water Barrel")
barrel(pose(108, 0, -21.6, 180), "Barrel")

---------------------------------------------------------------- кладбище
do
	for ix = 0, 7 do
		for iz = 0, 3 do
			local x, z = -142 + ix * 9 + rr(-0.8, 0.8), -36 + iz * 6 + (iz >= 3 and 14 or 0) + rr(-0.6, 0.6)
			if rnd() < 0.86 and not (ix >= 6 and iz == 3) then
				local b = at(CFrame.new(x, 0, z) * CFrame.Angles(rr(-0.12, 0.12), rr(-0.2, 0.2), rr(-0.12, 0.12)))
				local c = vary(C.stone, 0.15)
				local n0 = #all
				if rnd() < 0.35 then
					b(0.6, 5, 0.5, 0, 2.3, 0, c, M.Slate)
					b(2.6, 0.6, 0.5, 0, 3.5, 0, c, M.Slate, { nc = true })
					job("Cross", n0, { cf = all[#all].cf * CFrame.new(0, -3.5, 0) })
				else
					local h = rr(2.8, 4)
					b(2.4, h, 0.7, 0, h / 2 - 0.2, 0, c, M.Slate)
					P(V(0.68, 2.4, 2.4), CFrame.new(x, h - 0.3, z) * CFrame.Angles(0, rad(90), 0), c, M.Slate, { shape = "Cylinder", nc = true })
					job("Grave", n0, { cf = all[#all - 1].cf * CFrame.new(0, 0.2 - h / 2, 0), h = h })
				end
				if (ix + 2 * iz) % 3 == 0 then -- каменная плита
					B(x - 1.6, x + 1.6, 0, 0.3, z + 0.4, z + 5.4, C.stone, M.Slate, { nc = true })
					B(x - 1.25, x + 1.25, 0.3, 0.55, z + 0.75, z + 5.05, rgb(112, 116, 126), M.Slate, { nc = true })
				else
					B(x - 1.3, x + 1.3, 0, 0.35, z + 0.6, z + 5, C.soil, M.Mud, { nc = true })
				end
			end
		end
	end
	-- склеп: x -129..-113, z 16..32, вход с востока
	hut(-129, -113, 16, 32, 10.5, "x1", C.stone, M.Brick, C.stone)
	local b = at(pose(-124, 0, 24, 0))
	b(4, 2.6, 8, 0, 1.3, 0, C.stone, M.Marble)
	b(4.4, 0.6, 8.4, 0.9, 2.9, 0.4, C.stone, M.Marble, { nc = true }, CFrame.Angles(0, 0.2, 0))
	job("Tomb", #all - 2, { cf = pose(-124, 0, 24, 0) })
	spot("Yard", -124, 4, 22)
	candle(-122.6, 3.2, 27)
	hide(CFrame.new(-124, 0, 24) * CFrame.Angles(0, rad(-90), 0), "Tomb", "Sarcophagus", 2.4, -2.3, -4.2)
	spot("Yard", -88, 1.2, -15.5)
	-- качели на дереве
	local m = new("Model", "Swing", YardF)
	m:AddTag("Rocking")
	local cf = CFrame.new(-84, 13, 22)
	for _, s in { -1, 1 } do
		P(V(0.12, 11, 0.12), cf * CFrame.new(s, -5.5, 0), rgb(110, 98, 74), M.Fabric, { parent = m, nc = true, nq = true })
	end
	P(V(2.6, 0.2, 1), cf * CFrame.new(0, -11, 0), C.wood, M.WoodPlanks, { parent = m, nc = true, nq = true })
	ghost("Pivot", cf, m)
	P(V(10, 0.7, 0.7), CFrame.new(-85.5, 13.2, 22.4) * CFrame.Angles(0, 0.2, 0.05), C.bark, M.Wood, { nc = true })
end
lantern(CFrame.new(-74, 0, -16))
lantern(CFrame.new(74, 0, -16.5))
-- задний двор
barrel(pose(-32, 0, -28.5, 0), "Barrel")
barrel(pose(54, 0, -28.5, 0), "Barrel")
for i = 0, 5 do
	for j = 0, 5 - i do
		P(V(5, 1.1, 1.1), CFrame.new(29 + j * 1.15 + i * 0.57, 0.55 + i * 0.95, -28) * CFrame.Angles(0, rad(90), 0), vary(C.bark, 0.2), M.Wood, { shape = "Cylinder", nc = i > 0 })
	end
end

---------------------------------------------------------------- за домом: часовня, старый сад, бельё, пруд, беседка, каретный сарай
-- часовня: x -140..-124, z -96..-70, вход с юга
hut(-140, -124, -96, -70, 12, "z1", C.stone, M.Brick, C.roof)
do
	local x = -132
	tableAt(pose(x, 0, -92.6, 0), 5, 3.4, 2.4, C.stone)
	candle(x - 1.8, 3.4, -92.6)
	candle(x + 1.8, 3.4, -92.6, 0.7)
	spot("Yard", x, 4.6, -92.4)
	wardrobe(pose(-127.2, 0, -72.2, 0)) -- исповедальня
	P(V(0.6, 6, 0.4), CFrame.new(x, 8, -95.3), C.dark, M.Wood, { nc = true, nq = true })
	P(V(3.4, 0.6, 0.4), CFrame.new(x, 9.2, -95.3), C.dark, M.Wood, { nc = true, nq = true })
	-- колокольня над входом: внутрь не попасть
	B(x - 3, x + 3, 12.2, 24, -76.4, -70.4, C.stone, M.Brick, { name = "Tower" })
	for _, s in { -1, 1 } do
		B(x + s * 3.1 - 0.1, x + s * 3.1 + 0.1, 18, 22.4, -74.6, -72.2, rgb(14, 16, 22), M.Slate, { nc = true, shadow = false })
	end
	B(x - 1.2, x + 1.2, 18, 22.4, -70.35, -70.2, rgb(14, 16, 22), M.Slate, { nc = true, shadow = false })
	for i = 0, 7 do
		local k = 7 * (1 - i / 8)
		P(V(k, 1.3, k), CFrame.new(x, 24.6 + i * 1.3, -73.4), C.roof, M.Slate, { nc = true })
	end
end
-- старый сад: сухие яблони рядами
for i, x in { -112, -100, -88, -77 } do
	for j, z in { -95, -83, -71 } do
		if not (i == 2 and j == 2) then
			deadTree(x + rr(-1.4, 1.4), z + rr(-1.4, 1.4), rr(17, 24), true)
		end
	end
end
crate(-100, 0, -83, 2.6, 14)
spot("Yard", -100, 3.4, -83)
barrel(pose(-116.6, 0, -88, -90), "Barrel")
bushHide(pose(-70, 0, -100.4, 180))
-- бельё на верёвках: за простынями не видно ни вас, ни его
for _, z in { -72, -81, -90 } do
	for _, s in { -1, 1 } do
		B(s * 19 - 0.25, s * 19 + 0.25, 0, 8, z - 0.25, z + 0.25, C.wood, M.Wood)
		B(s * 19 - 0.15, s * 19 + 0.15, 7.4, 7.7, z - 1.4, z + 1.4, C.wood, M.Wood, { nc = true, nq = true })
	end
	B(-19, 19, 7.5, 7.56, z - 0.03, z + 0.03, C.iron, M.Metal, { nc = true, nq = true, shadow = false })
	local x = -17 + rr(0, 2)
	while x < 13 do
		local w = rr(4, 6)
		if rnd() < 0.76 then
			local h = rr(5.4, 6.6)
			local tone, sway = vary(rgb(104, 102, 96), 0.12), rad(rr(-5, 5))
			local n = math.floor(w / 0.95)
			for i = 1, n do -- складки: узкие полосы под углом друг к другу
				local bend = rad((i % 2 * 2 - 1) * rr(14, 26))
				P(V(w / n / math.cos(bend) + 0.05, h + rr(-0.12, 0.12), 0.08), CFrame.new(x + (i - 0.5) * w / n, 7.5, z) * CFrame.Angles(sway, 0, 0) * CFrame.new(0, -h / 2, 0) * CFrame.Angles(0, bend, 0),
					vary(tone, 0.05), M.Fabric, { nc = true, name = "Linen" })
			end
		end
		x += w + rr(0.4, 1.6)
	end
end
crate(21.6, 0, -76, 2.4, 20)
spot("Yard", 21.6, 3.2, -76)
bushHide(pose(-2, 0, -100.6, 180))
-- беседка
do
	local x, z = 48.5, -84
	P(V(0.12, 13, 13), CFrame.new(x, 0.06, z) * UP, C.floor, M.WoodPlanks, { shape = "Cylinder", nc = true })
	for i = 0, 7 do
		local a = rad(22.5 + i * 45)
		local px, pz = x + math.cos(a) * 6, z + math.sin(a) * 6
		B(px - 0.3, px + 0.3, 0, 9, pz - 0.3, pz + 0.3, C.trim, M.Wood)
	end
	P(V(0.5, 13.4, 13.4), CFrame.new(x, 9.2, z) * UP, C.trim, M.Wood, { shape = "Cylinder", nc = true })
	for i = 0, 5 do
		local k = 14.4 * (1 - i / 6.5)
		P(V(0.8, k, k), CFrame.new(x, 9.8 + i * 0.8, z) * UP, C.roof, M.Slate, { shape = "Cylinder", nc = true, name = "GazeboRoof" })
	end
	tableAt(pose(x, 0, z - 1.6, 0), 3.4, 2.8, 2.4)
	spot("Yard", x + 0.8, 4.2, z - 1.6)
	lantern(CFrame.new(x - 0.9, 2.8, z - 1.6))
end
-- пруд: мелкий, по нему можно ходить
do
	local x, z = 86, -83
	P(V(0.1, 33, 33), CFrame.new(x, 0.03, z) * UP, rgb(46, 44, 36), M.Mud, { shape = "Cylinder", nc = true, nq = true, shadow = false })
	P(V(0.1, 28, 28), CFrame.new(x, 0.07, z) * UP, rgb(16, 24, 28), M.Glass, { shape = "Cylinder", nc = true, nq = true, t = 0.1, refl = 0.3, shadow = false, name = "Puddle" })
	for _ = 1, 70 do -- камыш
		local a, d, h = rr(0, 6.28), rr(12.6, 15.4), rr(2.6, 5)
		local px, pz = x + math.cos(a) * d, z + math.sin(a) * d
		local cf = CFrame.new(px, 0, pz) * CFrame.Angles(rr(-0.12, 0.12), rr(0, 3), rr(-0.12, 0.12))
		P(V(0.09, h, 0.09), cf * CFrame.new(0, h / 2, 0), rgb(78, 80, 52), M.Fabric, { nc = true, nq = true, shadow = false })
		if rnd() < 0.5 then
			P(V(0.24, 0.8, 0.24), cf * CFrame.new(0, h, 0), rgb(56, 38, 26), M.Fabric, { nc = true, nq = true, shadow = false })
		end
	end
	for i = 0, 6 do -- гнилые мостки
		B(x - 1.6 + rr(-0.2, 0.2), x + 1.6 + rr(-0.2, 0.2), 0.12, 0.3, z + 14.6 - i * 1.5, z + 15.8 - i * 1.5, vary(C.floor, 0.2), M.WoodPlanks, { nc = true })
	end
	bushHide(pose(x + 1, 0, -101, 180))
end
-- каретный сарай: x 112..140, z -99..-78, вход с юга
hut(112, 140, -99, -78, 12, "z1", rgb(70, 52, 42), M.WoodPlanks, rgb(64, 50, 44))
do
	local HAY = rgb(120, 102, 58)
	for _, q in { { 115.4, -96, 0, 4 }, { 119.8, -96.2, 0, -6 }, { 117.4, -96, 2.4, 3 }, { 115, -91.6, 0, 86 } } do
		P(V(4, 2.4, 2.8), pose(q[1], q[3] + 1.2, q[2], q[4]), vary(HAY, 0.12), M.Grass, { name = "Hay" })
	end
	spot("Yard", 119.9, 3.2, -96.2)
	for _, x in { 129, 134.4 } do -- стойла
		B(x - 0.15, x + 0.15, 0, 5, -98.4, -90, C.wood, M.WoodPlanks)
		B(x - 0.35, x + 0.35, 0, 7, -90.4, -89.8, C.dark, M.Wood)
	end
	tableAt(pose(137.4, 0, -82, 90), 5, 3, 2.6)
	lantern(CFrame.new(137.4, 3, -81))
	spot("Yard", 137.4, 3.8, -83.4)
	wardrobe(pose(114.2, 0, -83.6, -90))
	barrel(pose(131.8, 0, -96, 180), "Barrel")
	P(V(26, 0.7, 0.7), CFrame.new(126, 10.6, -88.5), C.dark, M.Wood, { nc = true })
end

---------------------------------------------------------------- готика: своя случайность, чтобы остальная карта не сдвинулась
do
	local keep = seed
	seed = 4242
	cur = YardF
	local FAR = { nc = true, nq = true, shadow = false }
	-- обелиски между рядами могил
	for _, q in { { -137.5, -33 }, { -119.5, -27 }, { -92.5, -35 }, { -110.5, -21 }, { -83.5, -23 }, { -128.5, -15.5 } } do
		local x, z, h = q[1], q[2], rr(5.5, 7.5)
		B(x - 0.95, x + 0.95, 0, 0.9, z - 0.95, z + 0.95, C.stone, M.Slate)
		B(x - 0.7, x + 0.7, 0.9, 1.5, z - 0.7, z + 0.7, C.stone, M.Slate, { nc = true })
		for i = 0, 3 do
			local w = 1.05 - i * 0.14
			P(V(w, h / 4, w), CFrame.new(x, 1.5 + h * (i + 0.5) / 4, z), C.stone, M.Slate, { nc = true })
		end
		P(V(0.42, 0.42, 0.42), CFrame.new(x, 1.55 + h, z) * CFrame.Angles(rad(45), 0, rad(35)), C.stone, M.Slate, FAR)
	end
	-- белые цветы пятнами
	for _ = 1, 38 do
		local x, z = rr(-147, -78), rr(-48, 12)
		if z > -14 and z < -2 then
			z = z - 14
		end
		for _ = 1, 9 do
			local fx, fz, y = x + rr(-2.6, 2.6), z + rr(-2.2, 2.2), rr(0.25, 0.7)
			P(V(0.07, 0.34, 0.34), CFrame.new(fx, y, fz) * CFrame.Angles(rr(-0.4, 0.4), 0, rad(90) + rr(-0.4, 0.4)), rgb(176, 192, 216), M.Fabric,
				{ shape = "Cylinder", nc = true, nq = true, shadow = false })
		end
	end
	-- кривые деревья: ствол изгибается, ветки ветвятся, кое-где остались листья
	local function limb(cf, len, thick, depth)
		local n = depth == 3 and 6 or 3
		for i = 1, n do
			local L = len / n
			cf = cf * CFrame.Angles(rr(-0.32, 0.32), rr(-0.5, 0.5), rr(-0.32, 0.32))
			local t = thick * (1 - 0.6 * (i - 1) / n)
			P(V(t, L * 1.12, t), cf * CFrame.new(0, L / 2, 0), C.bark, M.Wood, { nc = true, nq = true, name = "Limb", shadow = depth > 1 })
			cf = cf * CFrame.new(0, L, 0)
			if depth > 1 and i >= n - 3 then
				limb(cf * CFrame.Angles(0, rr(0, 6.28), 0) * CFrame.Angles(rr(0.7, 1.25), 0, 0), len * rr(0.42, 0.6), t * 0.55, depth - 1)
			end
		end
		if depth == 1 then
			for _ = 1, 2 do
				P(V(rr(0.8, 1.5), 0.06, rr(0.5, 0.9)), cf * CFrame.new(rr(-0.7, 0.7), rr(-0.8, 0.3), rr(-0.7, 0.7)) * CFrame.Angles(rr(-1, 1), rr(0, 3), rr(-1, 1)),
					vary(rgb(44, 62, 44), 0.25), M.LeafyGrass, { nc = true, nq = true, shadow = false, name = "Leaf" })
			end
		end
	end
	for _, q in { { -146, -42, 24 }, { -78, -44, 22 }, { -134, 11, 25 }, { -80, 10, 21 }, { 71, 30, 22 }, { 140, 20, 24 }, { -120, -64, 23 }, { 104, -70, 24 }, { 62, -98, 22 } } do
		local n0 = #all
		P(V(5, 1.5, 1.5), CFrame.new(q[1], 1.5, q[2]) * UP, C.bark, M.Wood, { shape = "Cylinder", name = "Trunk" })
		limb(CFrame.new(q[1], 0, q[2]), q[3] * 0.72, 1.5, 3)
		job("Tree", n0, { cf = CFrame.new(q[1], 0, q[2]), h = q[3], crooked = true })
	end
	-- готические башни далеко за лесом
	local GREY = rgb(52, 60, 78)
	local function tower(x, z, w, h, turn)
		local b = at(CFrame.new(x, 0, z) * CFrame.Angles(0, turn, 0))
		b(w, h, w, 0, h / 2 - 5, 0, GREY, M.Brick, FAR)
		b(w * 1.1, h * 0.03, w * 1.1, 0, h * 0.62, 0, GREY, M.Brick, FAR)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				b(w * 0.2, h * 1.06, w * 0.2, sx * w / 2, h * 0.53 - 5, sz * w / 2, GREY, M.Brick, FAR)
				for i = 0, 3 do
					local k = w * 0.2 * (1 - i / 4)
					b(k, h * 0.05, k, sx * w / 2, h * 1.06 - 5 + h * 0.05 * (i + 0.5), sz * w / 2, GREY, M.Slate, FAR)
				end
			end
		end
		for i = 0, 13 do -- шпиль
			local k = w * 0.86 * (1 - i / 14)
			b(k, h * 0.75 / 14, k, 0, h - 5 + h * 0.75 * (i + 0.5) / 14, 0, GREY, M.Slate, FAR)
		end
		for _, sz in { -1, 1 } do -- стрельчатые проёмы
			b(w * 0.26, h * 0.16, 0.4, 0, h * 0.8, sz * w / 2, rgb(18, 22, 32), M.Slate, FAR)
			b(0.4, h * 0.16, w * 0.26, sz * w / 2, h * 0.8, 0, rgb(18, 22, 32), M.Slate, FAR)
		end
	end
	for _, q in {
		{ -245, -70, 24, 88 }, { -280, -30, 30, 120 }, { -240, 10, 18, 74 }, { -150, -215, 24, 96 }, { -105, -240, 30, 128 }, { -60, -220, 18, 78 },
		{ 150, -210, 22, 92 }, { 255, 60, 26, 104 }, { 245, 110, 18, 80 }, { -210, 190, 24, 100 }, { 70, 320, 24, 96 }, { 20, 345, 30, 122 },
	} do
		tower(q[1], q[2], q[3], q[4], rr(-0.3, 0.3))
	end
	B(-265, -235, -5, 52, -70, 10, GREY, M.Brick, FAR) -- нефы между башнями
	B(-150, -60, -5, 58, -245, -220, GREY, M.Brick, FAR)
	B(20, 70, -5, 56, 318, 340, GREY, M.Brick, FAR)
	seed = keep
end

---------------------------------------------------------------- старая калитка
do
	cur = GateF
	for _, s in { -1, 1 } do
		B(s * 5 - 1, s * 5 + 1, 0, 13, GZ - 1, GZ + 1, rgb(62, 65, 74), M.Brick)
		P(V(2.6, 2.6, 2.6), CFrame.new(s * 5, 14, GZ), C.stone, M.Slate, { shape = "Ball", nc = true })
		job("Cap", #all - 1, { cf = CFrame.new(s * 5, 13, GZ) })
		local leaf = new("Model", s < 0 and "LeafL" or "LeafR", GateF)
		local o = { parent = leaf, nc = true }
		for i = 0, 5 do
			local x = s * (0.25 + i * 0.7)
			B(x - 0.1, x + 0.1, 0.3, 9.6 + (i % 2) * 0.7, GZ - 0.1, GZ + 0.1, C.iron, M.CorrodedMetal, o)
		end
		for _, y in { 1.2, 5, 8.6 } do
			B(math.min(s * 0.1, s * 3.95), math.max(s * 0.1, s * 3.95), y - 0.15, y + 0.15, GZ - 0.15, GZ + 0.15, C.iron, M.CorrodedMetal, o)
		end
		ghost("Hinge", CFrame.new(s * 4, 0, GZ), leaf)
	end
	B(-4, 4, 0, 11, GZ - 0.3, GZ + 0.3, C.iron, M.Metal, { t = 1, nq = true, name = "GateBlock", door = true, shadow = false })
	local locks = new("Model", "Locks", GateF)
	for i = 1, 5 do
		local y = 2 + i * 1.05
		P(V(0.8, 0.7, 0.4), CFrame.new((i % 2 - 0.5) * 0.7, y, GZ - 0.4), rgb(126, 96, 46), M.CorrodedMetal, { parent = locks, nc = true, name = "Lock" .. i })
		P(V(0.5, 0.4, 0.12), CFrame.new((i % 2 - 0.5) * 0.7, y + 0.5, GZ - 0.4), C.iron, M.Metal, { parent = locks, nc = true })
	end
	for _, r in { 24, -24 } do
		P(V(7, 0.25, 0.25), CFrame.new(0, 5.2, GZ - 0.3) * CFrame.Angles(0, 0, rad(r)), C.iron, M.CorrodedMetal, { parent = locks, nc = true })
	end
	ghost("PromptPart", CFrame.new(0, 4.6, GZ - 1), GateF)
	ghost("EscapeZone", CFrame.new(0, 5, GZ + 8), GateF, V(12, 10, 8))
	for _, s in { -1, 1 } do
		P(V(0.9, 0.2, 1.4), CFrame.new(s * 6.4, 6.9, GZ - 1.2), C.iron, M.CorrodedMetal, { nc = true })
		lantern(CFrame.new(s * 6.4, 7, GZ - 1.6))
	end
	path(-3.5, 3.5, MZ1, GZ + 74)
	-- невидимый коридор за калиткой
	for _, s in { -1, 1 } do
		B(s * 10 - 0.5, s * 10 + 0.5, 0, 30, GZ + 1, GZ + 39, C.stone, M.SmoothPlastic, { t = 1, nq = true, shadow = false, name = "Barrier" })
	end
	B(-10, 10, 0, 30, GZ + 38, GZ + 39, C.stone, M.SmoothPlastic, { t = 1, nq = true, shadow = false, name = "Barrier" })
end

---------------------------------------------------------------- сторожка: зал, где собираются перед забегом
-- Стоит далеко от карты и живёт в своей папке. Игрок появляется у камина лицом к воротам в сад.
-- Слева, прямо и справа — круги: встал в круг — записался. Правила кругов: server/Lobby, вид: client/HubView.
local HUB = CFrame.new(0, 1, -1400)
local HALL = { w = 26, d = 22, h = 14 } -- половина ширины, половина глубины, высота
local HubF = Instance.new("Folder")
HubF.Name = "Hub"
-- вид, мест, x, z, радиус; если смотреть от камина, +x — слева
local PADS = {
	{ "Solo", 1, 17, -1, 3.1 }, { "Solo", 1, 19, 8.5, 3.1 }, { "Duo", 2, 10, 13.6, 3.7 },
	{ "Duo", 2, -10, 13.6, 3.7 }, { "Party", 4, -18.6, 8.2, 4.5 }, { "Custom", 6, -17.6, -3.4, 4.5 },
}
local hallHoles = { { -20.5, -14.5, 4, 10.5 }, { -3.6, 3.6, 0, 10 }, { 14.5, 20.5, 4, 10.5 } } -- дальняя стена: окно, ворота, окно
do
	local keepSeed, keepCur = seed, cur
	seed = 5150
	cur = new("Folder", "Lodge", HubF)
	local b = at(HUB)
	local first = #all
	local HW, HD, HH = HALL.w, HALL.d, HALL.h
	local PL, WD = rgb(84, 74, 58), rgb(66, 48, 36)
	-- пол, потолок, балки
	b(HW * 2 + 2, 1.4, HD * 2 + 2, 0, -0.9, 0, C.stone, M.Cobblestone)
	b(HW * 2, 0.4, HD * 2, 0, -0.2, 0, C.floor, M.WoodPlanks, { name = "HubFloor" })
	b(HW * 2 + 2, 0.6, HD * 2 + 2, 0, HH + 0.3, 0, C.dark, M.WoodPlanks)
	for _, z in { -14, -4.5, 5, 14.5 } do
		b(HW * 2, 1, 0.9, 0, HH - 0.5, z, WD, M.Wood, { nc = true })
		for _, s in { -1, 1 } do -- столб у стены и подкос под балкой
			b(0.9, HH, 0.9, s * (HW - 0.35), HH / 2, z, WD, M.Wood, { nc = true })
			b(0.6, 5.4, 0.55, s * (HW - 2.4), HH - 2.5, z, WD, M.Wood, { nc = true }, CFrame.Angles(0, 0, rad(s * 45)))
		end
	end
	for _, x in { -13, 0, 13 } do
		b(0.7, 0.7, HD * 2, x, HH - 1.35, 0, WD, M.Wood, { nc = true })
	end
	-- стена: отрезок от a до b2 по высоте y0..y1; снаружи камень, изнутри штукатурка и доски
	local function piece(axis, side, a, b2, y0, y1)
		local mid, len = (a + b2) / 2, b2 - a
		local function put(depth, thick, ya, yb, color, mat, o)
			if yb - ya < 0.05 then
				return
			end
			if axis == "x" then
				b(len, yb - ya, thick, mid, (ya + yb) / 2, side * depth, color, mat, o)
			else
				b(thick, yb - ya, len, side * depth, (ya + yb) / 2, mid, color, mat, o)
			end
		end
		local D0 = axis == "x" and HD or HW
		put(D0 + 0.55, 1, y0, y1, C.stone, M.Cobblestone)
		put(D0, 0.12, math.max(y0, 3.6), y1, vary(PL, 0.05), M.Plaster, { nc = true, shadow = false })
		put(D0 - 0.04, 0.2, y0, math.min(y1, 3.6), vary(C.trim, 0.08), M.WoodPlanks, { nc = true, shadow = false })
	end
	local x = -HW
	for _, q in hallHoles do
		piece("x", 1, x, q[1], 0, HH)
		piece("x", 1, q[1], q[2], 0, q[3])
		piece("x", 1, q[1], q[2], q[4], HH)
		x = q[2]
	end
	piece("x", 1, x, HW, 0, HH)
	piece("x", -1, -HW, HW, 0, HH)
	piece("z", 1, -HD, HD, 0, HH)
	piece("z", -1, -HD, HD, 0, HH)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b(0.9, HH, 0.9, sx * (HW - 0.35), HH / 2, sz * (HD - 0.35), WD, M.Wood, { nc = true })
		end
		-- окно с переплётом
		local wx = sx * 17.5
		b(6, 6.5, 0.12, wx, 7.25, HD + 0.3, rgb(60, 92, 140), M.Plaster, { t = 0.74, shadow = false })
		for _, d in { -1, 1 } do
			b(0.2, 6.5, 0.3, wx + d, 7.25, HD + 0.2, WD, M.Wood, { nc = true })
		end
		b(6, 0.2, 0.3, wx, 8, HD + 0.2, WD, M.Wood, { nc = true })
		b(6.8, 0.4, 0.9, wx, 3.9, HD - 0.1, WD, M.Wood, { nc = true })
		b(6.8, 0.4, 0.5, wx, 10.6, HD - 0.1, WD, M.Wood, { nc = true })
		for _, s in { -1, 1 } do
			b(0.4, 7.1, 0.5, wx + s * 3.2, 7.25, HD - 0.1, WD, M.Wood, { nc = true })
			b(1.2, 7.8, 0.25, wx + s * 3.6, 6.7, HD - 0.5, vary(rgb(66, 26, 26), 0.15), M.Fabric, { nc = true })
		end
	end
	-- ворота в сад: створки заперты на засов
	for _, s in { -1, 1 } do
		b(3.7, 10.1, 0.4, s * 1.86, 5.05, HD + 0.2, rgb(62, 40, 32), M.WoodPlanks)
		for _, y in { 1.6, 8 } do
			b(3.1, 0.35, 0.12, s * 1.8, y, HD - 0.06, C.iron, M.CorrodedMetal, { nc = true })
		end
		b(0.6, 10.3, 0.8, s * 3.9, 5.15, HD - 0.1, WD, M.Wood, { nc = true })
		b(0.5, 0.9, 0.5, s * 2.6, 4.8, HD - 0.15, C.iron, M.CorrodedMetal, { nc = true })
	end
	b(8.8, 0.7, 0.9, 0, 10.35, HD - 0.1, WD, M.Wood, { nc = true })
	b(6.6, 0.55, 0.35, 0, 4.8, HD - 0.25, C.dark, M.Wood, { nc = true })
	rug(0, HUB.Z + 1, HUB.Y, 7, 26, rgb(76, 34, 32)) -- дорожка от камина к воротам

	-- камин за спиной появившегося игрока
	do
		local f = at(HUB * CFrame.new(0, 0, -HD + 1.2) * CFrame.Angles(0, rad(180), 0)) -- смотрит в зал
		for _, s in { -1, 1 } do
			f(2, 5.6, 2.4, s * 3.9, 2.8, 0, C.brick, M.Brick)
		end
		f(9.8, 1.3, 2.4, 0, 5.65, 0, C.brick, M.Brick)
		f(6, 5, 0.4, 0, 2.5, 1, rgb(16, 13, 12), M.Slate)
		f(10.6, 0.45, 3, 0, 6.5, -0.15, WD, M.Wood)
		f(6.8, HH - 6.7, 1.7, 0, 6.7 + (HH - 6.7) / 2, 0.4, C.brick, M.Brick)
		f(10.4, 0.25, 3.8, 0, 0.12, -0.6, C.stone, M.Slate, { nc = true })
		for i = -1, 1 do
			f(0.55, 0.55, 3.4, i * 1.1, 0.55, 0.1, vary(C.bark, 0.2), M.Wood, { nc = true, shadow = false }, CFrame.Angles(0, rad(70 + i * 14), rad(i * 6)))
		end
		local e = f(3.2, 0.4, 0.7, 0, 0.85, -0.2, rgb(255, 96, 30), M.Neon, { nc = true, nq = true, name = "Embers", shadow = false })
		light(e, rgb(255, 118, 54), 28, 1.5, true)
		painting(HUB * CFrame.new(0, 9.6, -HD + 1.95) * CFrame.Angles(0, rad(180), 0), 3, 3.8)
		for i, px in { -4.3, -3.7, 3.6, 4.4 } do -- огарки на полке не горят
			local h = 0.4 + (i * 7 % 5) * 0.14
			f(0.36, h, 0.36, px, 6.72 + h / 2, -0.7, C.wax, M.SmoothPlastic, { nc = true, shadow = false })
		end
	end

	-- углы у камина: стол со стульями, полки, ящики, инструменты Садовника
	do
		tableAt(HUB * CFrame.new(-15, 0, -15.5) * CFrame.Angles(0, rad(12), 0), 6.4, 3.1, 3.2, C.wood)
		chair(HUB * CFrame.new(-11.4, 0, -13.6) * CFrame.Angles(0, rad(150), 0))
		chair(HUB * CFrame.new(-19.4, 0, -15.6) * CFrame.Angles(0, rad(-80), 0))
		lantern(HUB * CFrame.new(-16.4, 3.1, -15.6))
		shelf(HUB * CFrame.new(-21.5, 0, -HD + 1.4) * CFrame.Angles(0, rad(180), 0), 5.4, 7)
		crate(22.6, HUB.Y, HUB.Z - 18.4, 3, 12)
		crate(19.2, HUB.Y, HUB.Z - 19.4, 2.1, -20)
		crate(22.5, HUB.Y + 3, HUB.Z - 18.5, 1.9, 38)
		lantern(HUB * CFrame.new(16.6, 0, -18.6))
		local w = at(HUB * CFrame.new(0, 0, -HD + 0.35) * CFrame.Angles(0, rad(180), 0))
		b(8.6, 0.35, 0.3, 12, 8.4, -HD + 0.3, WD, M.Wood, { nc = true })
		local function tool(px, len, tilt)
			w(0.2, len, 0.2, px, 8.2 - len / 2, -0.2, C.wood, M.Wood, { nc = true }, CFrame.Angles(0, 0, rad(tilt)))
			return px, 8.2 - len
		end
		local a, y = tool(-9, 5, 2)
		w(1.1, 1.4, 0.12, a + 0.1, y - 0.3, -0.24, C.iron, M.CorrodedMetal, { nc = true }) -- лопата
		a, y = tool(-11.2, 5.2, -2)
		w(2, 0.18, 0.2, a - 0.1, y, -0.24, C.iron, M.CorrodedMetal, { nc = true }) -- грабли
		for i = -3, 3 do
			w(0.09, 0.5, 0.09, a - 0.1 + i * 0.3, y - 0.3, -0.24, C.iron, M.CorrodedMetal, { nc = true, shadow = false })
		end
		a, y = tool(-13.2, 4.4, 1)
		w(1.5, 0.16, 0.5, a - 0.5, y + 0.1, -0.26, C.iron, M.CorrodedMetal, { nc = true }, CFrame.Angles(0, 0, rad(18))) -- коса
		-- силуэт на стене там, где висели ножницы: их сейчас нет
		for _, s in { -1, 1 } do
			w(0.14, 2.2, 0.05, -15.4 + s * 0.22, 6, -0.02, rgb(44, 38, 30), M.Plaster, { nc = true, shadow = false }, CFrame.Angles(0, 0, rad(s * 8)))
			w(0.5, 0.9, 0.05, -15.4 + s * 0.36, 7.5, -0.02, rgb(44, 38, 30), M.Plaster, { nc = true, shadow = false }, CFrame.Angles(0, 0, rad(s * -14)))
		end
		for i = 0, 4 do -- горшки у ворот
			local s = i < 2 and -1 or 1
			local px, pz = s * (4.9 + rr(0, 0.6)), HD - 1.2 - (i % 3) * 1.4
			P(V(1.1, 1.2, 1.2), HUB * CFrame.new(px, 0.55, pz) * UP, vary(rgb(120, 66, 44), 0.15), M.Concrete, { shape = "Cylinder", nc = true })
			P(V(0.12, 1.3, 0.12), HUB * CFrame.new(px, 1.6, pz) * CFrame.Angles(rr(-0.4, 0.4), 0, rr(-0.4, 0.4)), rgb(80, 70, 48), M.Wood, { nc = true })
		end
		sconce(-7.4, 7.6, HUB.Z - HD + 0.2, 180)
		sconce(7.4, 7.6, HUB.Z - HD + 0.2, 180)
	end

	-- круги: кольцо камней, фонарь над ним, вывеска и по свече на каждого, кто встал
	local padsF = new("Folder", "Pads", HubF)
	for i, q in PADS do
		local kind, max, px, pz, r = q[1], q[2], q[3], q[4], q[5]
		local m = new("Model", kind .. i, padsF)
		m:SetAttribute("Kind", kind)
		m:SetAttribute("Max", max)
		m:SetAttribute("Radius", r)
		-- -Z круга смотрит в зал, туда же повёрнута вывеска
		local face = lookAt(V(px, 0, pz), V(0, 0, -11))
		local cf = HUB * face
		local c = at(cf)
		local keep = cur
		cur = m
		P(V(0.06, r * 2 - 0.3, r * 2 - 0.3), cf * CFrame.new(0, 0.035, 0) * UP, rgb(40, 36, 34), M.Slate, { shape = "Cylinder", nc = true, nq = true, shadow = false })
		local n = math.floor(r * 4.6)
		for k = 1, n do
			local a = k / n * 2 * math.pi
			c(2 * math.pi * r / n * rr(0.84, 0.95), rr(0.12, 0.2), rr(0.5, 0.62), math.sin(a) * r, 0.07, math.cos(a) * r, vary(rgb(118, 114, 104), 0.12), M.Slate,
				{ nc = true, nq = true, shadow = false }, CFrame.Angles(0, a, 0))
		end
		ghost("Spot", cf, m)
		-- фонарь на цепи: пятно света ложится ровно на круг
		local lamp = 9.2
		for y = lamp + 1.7, HH - 0.3, 0.45 do
			c(0.1, 0.36, 0.1, 0, y, 0, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false }, CFrame.Angles(0, rad(y * 200), 0))
		end
		c(1.1, 0.12, 1.1, 0, lamp + 1.45, 0, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
		c(0.8, 0.1, 0.8, 0, lamp, 0, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
		for _, sx in { -0.4, 0.4 } do
			for _, sz in { -0.4, 0.4 } do
				c(0.08, 1.4, 0.08, sx, lamp + 0.72, sz, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
			end
		end
		local f = c(0.3, 0.5, 0.3, 0, lamp + 0.6, 0, rgb(255, 104, 30), M.Neon, { nc = true, nq = true, name = "Flame", shadow = false })
		local s = new("SpotLight", "Light", f)
		s.Face, s.Angle, s.Color, s.Range, s.Brightness = Enum.NormalId.Bottom, 40 + r * 10, C.candle, 17, 2.2
		s.Shadows = false
		s:AddTag("Flicker")
		all[#all].light = { range = 17, bright = 2.2, color = C.candle, dir = V(0, -1, 0), cone = 40 + r * 10 }
		-- вывеска висит за кругом
		local back = r + 0.7
		c(6.6, 3.5, 0.3, 0, 8, back, WD, M.Wood, { nc = true, nq = true })
		c(6.2, 3.1, 0.12, 0, 8, back - 0.18, rgb(26, 30, 28), M.Slate, { nc = true, nq = true, shadow = false, name = "Sign" })
		for _, sx in { -2.7, 2.7 } do
			c(0.12, HH - 9.6, 0.12, sx, 9.6 + (HH - 9.6) / 2, back, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false })
		end
		-- свечи полукругом под вывеской
		for k = 1, max do
			local a = rad((k - (max + 1) / 2) * (max > 4 and 21 or 26))
			local at0, h = V(math.sin(a) * (r - 0.6), 0, math.cos(a) * (r - 0.6)), 0.7 + (k * 7 % 5) * 0.13
			c(0.36, h, 0.36, at0.X, 0.1 + h / 2, at0.Z, C.wax, M.SmoothPlastic, { nc = true, nq = true, shadow = false, name = "Wax" .. k })
			c(0.8, 0.08, 0.8, at0.X, 0.12, at0.Z, C.iron, M.CorrodedMetal, { nc = true, nq = true, shadow = false, name = "Dish" .. k })
			c(0.17, 0.4, 0.17, at0.X, h + 0.34, at0.Z, rgb(255, 104, 30), M.Neon, { nc = true, nq = true, shadow = false, name = "Wick" .. k })
		end
		local glow = new("PointLight", "Light", ghost("Glow", cf * CFrame.new(0, 1.9, r - 0.9), m)) -- зажигает клиент: теней от неё не запекаем
		glow.Color, glow.Range, glow.Brightness, glow.Shadows = C.candle, 11, 0.75, false
		cur = keep
	end

	-- снаружи: дорожка, ворота, фонари, лес и усадьба с одним горящим окном
	cur = new("Folder", "Outside", HubF)
	B(-110, 110, -4, 0, HUB.Z - 90, HUB.Z + 200, rgb(48, 56, 38), M.Grass)
	local Z = HUB.Z + 11
	path(-3, 3, Z + 12, Z + 60)
	for _, s in { -1, 1 } do
		stoneWall(s * 6, Z + 36, s * 60, Z + 36)
		B(s * 6 - 1, s * 6 + 1, 0, 11, Z + 35, Z + 37, C.stone, M.Cobblestone)
		lampPost(s * 6.4, Z + 24, 8)
		lampPost(s * 19, Z + 17, 7)
		for i = 0, 5 do
			B(s * (0.6 + i * 0.95) - 0.1, s * (0.6 + i * 0.95) + 0.1, 0.3, 8.4 + i * 0.25, Z + 35.9, Z + 36.1, C.iron, M.CorrodedMetal, { nc = true })
		end
		for _, y in { 1.2, 6.8 } do
			B(math.min(s * 0.4, s * 5.4), math.max(s * 0.4, s * 5.4), y, y + 0.25, Z + 35.85, Z + 36.15, C.iron, M.CorrodedMetal, { nc = true })
		end
		deadTree(s * 21, Z + 29, 24, false)
		for i = 1, 9 do
			pine(s * rr(16, 80), Z + rr(44, 84), rr(24, 40))
		end
	end
	local FAR = { nc = true, nq = true, shadow = false }
	local GREY = rgb(44, 52, 70)
	local h = at(CFrame.new(0, 0, Z + 118))
	h(62, 34, 20, 0, 17, 0, GREY, M.Brick, FAR)
	for _, s in { -1, 1 } do
		h(15, 46, 24, s * 27, 23, 0, GREY, M.Brick, FAR)
		for i = 0, 8 do
			local k = 16 * (1 - i / 9)
			h(k, 2, k, s * 27, 47 + i * 2, 0, GREY, M.Slate, FAR)
		end
	end
	for i = 0, 7 do
		h(56 * (1 - i / 9), 1.8, 18 * (1 - i / 9), 0, 35 + i * 1.8, 0, GREY, M.Slate, FAR)
	end
	h(2.4, 3.4, 0.4, 27, 36, -12.2, rgb(214, 128, 52), M.Neon, FAR)
	-- дождь только снаружи
	cur = new("Folder", "RainZones", HubF)
	for zx = -48, 24, 24 do
		for zz = -36, 60, 24 do
			slab(zx, zx + 24, HUB.Z + zz, HUB.Z + zz + 24, 41.9, 42, { { -HW - 1.6, HW + 1.6, HUB.Z - HD - 1.6, HUB.Z + HD + 1.6 } }, rgb(0, 0, 255), M.SmoothPlastic,
				{ t = 1, nc = true, nq = true, shadow = false, name = "Rain", ghost = true })
		end
	end
	local s = Instance.new("SpawnLocation")
	s.Name = "Spawn"
	s.Anchored, s.CanCollide, s.CanQuery, s.Transparency = true, false, false, 1
	s.Size = V(12, 0.2, 4)
	s.CFrame = HUB * CFrame.new(0, 0.1, -14.5) * CFrame.Angles(0, rad(180), 0)
	s.Neutral, s.Duration = true, 0
	s.Parent = HubF
	seed, cur = keepSeed, keepCur
end

---------------------------------------------------------------- где Садовник копается в мирную ночь
do
	local g = folder("GardenSpots")
	for _, q in { { 73, -33.5 }, { 73, -26 }, { 73, -21 }, { 80, -16 }, { 88, -16 }, { 96, -16 }, { 104, -21 }, { 104, -31 }, { 94, -39.5 }, { 82, -39.5 } } do
		ghost("Spot", CFrame.new(q[1], 0, q[2]), g)
	end
end

---------------------------------------------------------------- сила ламп: общий множитель на всю игру
for _, e in all do
	if e.light then
		e.light.bright *= e.cf.Z < -900 and 1.1 or 0.5 -- сторожка и так тёмная, в ней нужно читать
		local lamp = e.p:FindFirstChild("Light")
		if lamp then
			lamp.Brightness = e.light.bright
		end
	end
end

---------------------------------------------------------------- запечённый лунный свет
-- Луч каждой точки стекла ведётся до пола; рама и доски вырезают в пятне тени. Это обычные детали карты:
-- они не считаются на ходу, поэтому не мигают и ничего не стоят.
do
	cur = folder("MoonPatches", HouseF)
	local STEP, SLOPE = 0.125, 1.15 -- шаг сетки; сколько студов вглубь на студ высоты
	local floors = {}
	for _, e in all do
		if not e.o.nc and e.cf.UpVector.Y > 0.999 and math.abs(e.cf.LookVector.X * e.cf.LookVector.Z) < 1e-3 and e.size.X * e.size.Z > 6 then
			local turned = math.abs(e.cf.LookVector.X) > 0.5
			local sx, sz = turned and e.size.Z or e.size.X, turned and e.size.X or e.size.Z
			table.insert(floors, { x = e.cf.X, z = e.cf.Z, hx = sx / 2, hz = sz / 2, top = e.cf.Y + e.size.Y / 2 })
		end
	end
	local function onFloor(p, y)
		for _, f in floors do
			if math.abs(f.top - y) < 0.15 and math.abs(p.X - f.x) <= f.hx and math.abs(p.Z - f.z) <= f.hz then
				return true
			end
		end
		return false
	end
	local count = 0
	for _, q in moonPanes do
		local cy = q.cf.Y
		local function spotAt(u, v) -- точка стекла -> точка пола
			return (q.cf * CFrame.new(u, 0, -q.side * ((cy + v - q.floor) * SLOPE + 0.4))).Position
		end
		for layer, soft in { 0.05, 0.2, 0.35 } do -- три слоя: край пятна мягкий
		local function open(u, v)
			if math.abs(u) > q.w / 2 - 0.1 - soft or math.abs(v) > q.h / 2 - 0.1 - soft or math.abs(u) < 0.1 + soft or math.abs(v - 0.6) < 0.1 + soft then
				return false
			end
			for _, d in q.boards do
				if math.abs(-math.sin(d.ang) * u + math.cos(d.ang) * (v - d.y)) < 0.35 + soft then
					return false
				end
			end
			return onFloor(spotAt(u, v), q.floor)
		end
		local nu, nv = math.floor(q.w / STEP), math.floor(q.h / STEP)
		local used = {}
		local function free(i, j)
			return i < nu and j < nv and not used[j * nu + i] and open(-q.w / 2 + (i + 0.5) * STEP, -q.h / 2 + (j + 0.5) * STEP)
		end
		for j = 0, nv - 1 do
			for i = 0, nu - 1 do
				if free(i, j) then -- жадно растим прямоугольник
					local w, h = 1, 1
					while free(i + w, j) do
						w += 1
					end
					local grow = true
					while grow do
						for k = i, i + w - 1 do
							if not free(k, j + h) then
								grow = false
								break
							end
						end
						if grow then
							h += 1
						end
					end
					for b = j, j + h - 1 do
						for k = i, i + w - 1 do
							used[b * nu + k] = true
						end
					end
					local at0 = spotAt(-q.w / 2 + (i + w / 2) * STEP, -q.h / 2 + (j + h / 2) * STEP)
					P(V(w * STEP, 0.02, h * STEP * SLOPE), CFrame.new(at0.X, q.floor + 0.1 + layer * 0.025, at0.Z) * (q.cf - q.cf.Position), rgb(92, 104, 128), M.Neon,
						{ t = 0.95, nc = true, nq = true, shadow = false, name = "MoonPatch" })
					count += 1
				end
			end
		end
		end
	end
	print(`Запечено пятен лунного света: {count}`)
end

---------------------------------------------------------------- запечённые тени ламп
-- Из каждой клетки пола или стены пускаем лучи к лампам. Где свет перекрыт, кладём чёрную полупрозрачную
-- плёнку: до LEVELS слоёв друг на друге, поэтому край тени мягкий.
do
	local LEVELS, KEEP, AMBIENT = 3, 0.72, 0.06
	local JIT = { { 0.35, 0.1, 0.1 }, { -0.35, -0.1, -0.1 }, { 0.1, -0.1, 0.35 }, { -0.1, 0.1, -0.35 }, { 0.2, 0.2, -0.2 }, { -0.2, -0.2, 0.2 } }
	local BINS = 48
	local occ, lamps = {}, {}
	for _, e in all do
		local o = e.o
		if e.light then
			table.insert(lamps, { p = e.cf.Position, r = e.light.range, b = e.light.bright, dir = e.light.dir, cone = e.light.cone and math.cos(rad(e.light.cone / 2)), bins = {} })
		end
		if o.shadow ~= false and (o.t or 0) < 0.5 and not o.class and not o.door and e.mat ~= M.Neon and e.mat ~= M.Glass
			and not (e.p.Parent and (e.p.Parent.Name == "RockingChair" or e.p.Parent.Name == "Swing" or e.p.Parent.Name == "Scarecrow" or e.p.Parent.Name == "Door")) then
			local r, u, k, p = e.cf.RightVector, e.cf.UpVector, e.cf.LookVector, e.cf.Position
			table.insert(occ, { p.X, p.Y, p.Z, r.X, r.Y, r.Z, u.X, u.Y, u.Z, k.X, k.Y, k.Z, e.size.X / 2, e.size.Y / 2, e.size.Z / 2 })
		end
	end
	for _, l in lamps do
		for i = 0, BINS - 1 do
			l.bins[i] = {}
		end
		for _, q in occ do
			local dx, dy, dz = q[1] - l.p.X, q[2] - l.p.Y, q[3] - l.p.Z
			local rad3 = math.sqrt(q[13] ^ 2 + q[14] ^ 2 + q[15] ^ 2) + 0.4
			if dx * dx + dy * dy + dz * dz < (l.r + rad3) ^ 2 then
				-- угол, под которым деталь видна сверху
				local lo, hi, mid = 0, 0, math.atan2(dz, dx)
				local near = false
				for sx = -1, 1, 2 do
					for sy = -1, 1, 2 do
						for sz = -1, 1, 2 do
							local x = dx + q[4] * q[13] * sx + q[7] * q[14] * sy + q[10] * q[15] * sz
							local z = dz + q[6] * q[13] * sx + q[9] * q[14] * sy + q[12] * q[15] * sz
							local a = (math.atan2(z, x) - mid + math.pi) % (2 * math.pi) - math.pi
							lo, hi = math.min(lo, a), math.max(hi, a)
							near = near or x * x + z * z < 1.5
						end
					end
				end
				if near or hi - lo > 2.6 then
					lo, hi = -math.pi, math.pi
				end
				local w = 2 * math.pi / BINS
				local a, b = math.floor((mid + lo - 0.2) / w), math.floor((mid + hi + 0.2) / w)
				for i = a, math.min(b, a + BINS - 1) do
					table.insert(l.bins[i % BINS], q)
				end
			end
		end
	end
	local abs, max, min = math.abs, math.max, math.min
	local function blocked(list, ax, ay, az, bx, by, bz)
		local dx, dy, dz = bx - ax, by - ay, bz - az
		for _, q in list do
			local ox, oy, oz = ax - q[1], ay - q[2], az - q[3]
			local t0, t1, hit = 0, 1, true
			for i = 0, 2 do
				local x, y, z, h = q[4 + i * 3], q[5 + i * 3], q[6 + i * 3], q[13 + i]
				local o, d = ox * x + oy * y + oz * z, dx * x + dy * y + dz * z
				if abs(d) < 1e-6 then
					if abs(o) > h then
						hit = false
						break
					end
				else
					local a, b = (-h - o) / d, (h - o) / d
					if a > b then
						a, b = b, a
					end
					t0, t1 = max(t0, a), min(t1, b)
					if t0 > t1 then
						hit = false
						break
					end
				end
			end
			if hit then
				return true
			end
		end
		return false
	end
	-- 0 = тени нет, LEVELS = самая густая
	local function level(near, x, y, z, nx, ny, nz)
		local total, lit = 0, 0
		for _, l in near do
			local lx, ly, lz = l.p.X, l.p.Y, l.p.Z
			local dx, dy, dz = lx - x, ly - y, lz - z
			local d = math.sqrt(dx * dx + dy * dy + dz * dz)
			local cos = (dx * nx + dy * ny + dz * nz) / max(d, 0.1)
			if d < l.r and cos > 0.02 and (not l.dir or -(dx * l.dir.X + dy * l.dir.Y + dz * l.dir.Z) / max(d, 0.1) > (l.cone or 0)) then
				local e = l.b * (1 - d / l.r) ^ 2 * cos
				if e > 0.004 then
					total += e
					local list = l.bins[math.floor(math.atan2(-dz, -dx) / (2 * math.pi / BINS)) % BINS]
					for _, j in JIT do
						if not blocked(list, x, y, z, lx + j[1], ly + j[2], lz + j[3]) then
							lit += e / #JIT
						end
					end
				end
			end
		end
		if total < 0.02 then
			return 0
		end
		local f = (AMBIENT + lit) / (AMBIENT + total)
		return math.log(f) / math.log(KEEP) -- дробная «густота» тени
	end
	local count = 0
	-- прямоугольная поверхность: угол o, оси u и v, нормаль n
	local function bake(o, u, v, n, w, h, step, valid)
		local near = {}
		local c = o + u * (w / 2) + v * (h / 2)
		for _, l in lamps do
			local d = l.p - c
			if abs(d:Dot(u)) < w / 2 + l.r and abs(d:Dot(v)) < h / 2 + l.r and d:Dot(n) > 0 and d:Dot(n) < l.r then
				table.insert(near, l)
			end
		end
		if #near == 0 then
			return
		end
		-- густота тени в узлах сетки, слегка размытая
		local nu, nv = max(1, math.ceil(w / step)), max(1, math.ceil(h / step))
		local su, sv, W1 = w / nu, h / nv, nu + 1
		local raw, g, peak = table.create(W1 * (nv + 1), 0), {}, 0
		for b = 0, nv do
			for a = 0, nu do
				local p = o + u * math.clamp(a * su, min(0.15, w / 2), max(w - 0.15, w / 2)) + v * math.clamp(b * sv, min(0.15, h / 2), max(h - 0.15, h / 2)) + n * 0.13
				if not valid or valid(p) then
					raw[b * W1 + a + 1] = level(near, p.X, p.Y, p.Z, n.X, n.Y, n.Z)
				end
			end
		end
		for b = 0, nv do
			for a = 0, nu do
				local s, c2 = 0, 0
				for y = max(0, b - 1), min(nv, b + 1) do
					for x = max(0, a - 1), min(nu, a + 1) do
						local k = (x == a and 2 or 1) * (y == b and 2 or 1)
						s += raw[y * W1 + x + 1] * k
						c2 += k
					end
				end
				g[b * W1 + a + 1] = s / c2
				peak = max(peak, s / c2)
			end
		end
		local basis = CFrame.fromMatrix(V(0, 0, 0), u, n, u:Cross(n))
		for k = 1, LEVELS do
			local cut, up = k - 0.5, n * (0.11 + k * 0.012)
			if peak <= cut then
				break
			end
			local style = { t = KEEP, nc = true, nq = true, shadow = false, name = "ShadowPatch", ghost = true }
			local wedge = table.clone(style)
			wedge.class = "WedgePart"
			local function rect(x0, x1, y0, y1)
				if x1 - x0 > 0.12 and y1 - y0 > 0.12 then
					P(V(x1 - x0, 0.02, y1 - y0), CFrame.new(o + u * ((x0 + x1) / 2) + v * ((y0 + y1) / 2) + up) * basis, rgb(0, 0, 0), M.Neon, style)
					count += 1
				end
			end
			-- прямоугольный треугольник: прямой угол (x, y), катеты dx вдоль u и dy вдоль v
			local function tri(x, y, dx, dy)
				if abs(dx) > 0.2 and abs(dy) > 0.12 then
					local py, pz = v * math.sign(dy), u * -math.sign(dx)
					P(V(0.02, abs(dy), abs(dx)), CFrame.fromMatrix(o + u * (x + dx / 2) + v * (y + dy / 2) + up, py:Cross(pz), py, pz), rgb(0, 0, 0), M.Neon, wedge)
					count += 1
				end
			end
			local function trap(a0, b0, y0, a1, b1, y1, depth)
				local l, q = max(a0, a1), min(b0, b1)
				if l > q then -- слишком косая полоса: делим по высоте
					if depth < 3 then
						local am, bm, ym = (a0 + a1) / 2, (b0 + b1) / 2, (y0 + y1) / 2
						trap(a0, b0, y0, am, bm, ym, depth + 1)
						trap(am, bm, ym, a1, b1, y1, depth + 1)
					else
						rect((a0 + a1) / 2, (b0 + b1) / 2, y0, y1)
					end
					return
				end
				rect(l, q, y0, y1)
				if a0 > a1 then
					tri(l, y1, a1 - a0, y0 - y1)
				else
					tri(l, y0, a0 - a1, y1 - y0)
				end
				if b0 < b1 then
					tri(q, y1, b1 - b0, y0 - y1)
				else
					tri(q, y0, b0 - b1, y1 - y0)
				end
			end
			-- отрезки тени на каждой линии сетки
			local function spans(b)
				local list, start = {}, nil
				for a = 0, nu do
					local f = g[b * W1 + a + 1]
					if f > cut and not start then
						local e = a > 0 and g[b * W1 + a] or f
						start = a == 0 and 0 or (a - (f - cut) / (f - e)) * su
					elseif f <= cut and start then
						local e = g[b * W1 + a]
						table.insert(list, { start, (a - 1 + (e - cut) / (e - f)) * su })
						start = nil
					end
				end
				if start then
					table.insert(list, { start, w })
				end
				return list
			end
			-- где между линиями b и b + 1 тень кончается у середины отрезка
			local function edge(s, b, c1)
				local a = math.clamp(math.floor((s[1] + s[2]) / 2 / su + 0.5), 0, nu)
				local f, e = g[b * W1 + a + 1], g[c1 * W1 + a + 1]
				return f > cut and e <= cut and (f - cut) / (f - e) or 0
			end
			local live = {} -- растущие вниз полосы: список точек края
			local function flush(z)
				local i = 1
				while i < #z do
					local j = #z
					while j > i + 1 do -- самый длинный прямой участок
						local ok = true
						for m = i + 1, j - 1 do
							local q = (z[m][3] - z[i][3]) / (z[j][3] - z[i][3])
							if abs(z[i][1] + (z[j][1] - z[i][1]) * q - z[m][1]) > step * 0.75 or abs(z[i][2] + (z[j][2] - z[i][2]) * q - z[m][2]) > step * 0.75 then
								ok = false
								break
							end
						end
						if ok then
							break
						end
						j -= 1
					end
					trap(z[i][1], z[i][2], z[i][3], z[j][1], z[j][2], z[j][3], 0)
					i = j
				end
			end
			for b = 0, nv do
				local now, nextLive = spans(b), {}
				local up1, dn = {}, {} -- сколько пар у каждого отрезка
				local function meet(z, s)
					local e = z[#z]
					return e[1] < s[2] and e[2] > s[1]
				end
				for i, z in live do
					for j, s in now do
						if meet(z, s) then
							up1[j], dn[i] = (up1[j] or 0) + 1, (dn[i] or 0) + 1
						end
					end
				end
				local taken = {}
				for i, z in live do
					local e = z[#z]
					local kept = false
					for j, s in now do
						if meet(z, s) then
							if up1[j] == 1 and dn[i] == 1 then
								table.insert(z, { s[1], s[2], b * sv })
								table.insert(nextLive, z)
								kept, taken[j] = true, true
							else -- тени сливаются или расходятся: до линии доводим общую часть
								local a0, b0 = max(e[1], s[1]), min(e[2], s[2])
								trap(a0, b0, e[3], a0, b0, b * sv, 0)
							end
						end
					end
					if not kept then
						if not dn[i] then
							local k2 = edge(e, b - 1, b)
							if k2 > 0.1 then
								table.insert(z, { e[1], e[2], (b - 1 + k2) * sv })
							end
						end
						flush(z)
					end
				end
				for j, s in now do
					if not taken[j] then
						local z = {}
						if b > 0 and not up1[j] then
							local k2 = edge(s, b, b - 1)
							if k2 > 0.1 then
								table.insert(z, { s[1], s[2], (b - k2) * sv })
							end
						end
						table.insert(z, { s[1], s[2], b * sv })
						table.insert(nextLive, z)
					end
				end
				live = nextLive
			end
			for _, z in live do
				flush(z)
			end
		end
	end
	local X, Y, Z = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
	local linings = {}
	for _, e in all do
		if e.o.name == "Lining" then
			table.insert(linings, e)
		end
	end
	local baked = folder("BakedShadows")
	cur = folder("Indoor", baked)
	-- полы дома
	for i, y in F do
		bake(V(-HX + 0.5, y, -HZ + 0.5), X, Z, Y, HX * 2 - 1, HZ * 2 - 1, 0.5, HOLES[i] and function(p)
			for _, h in HOLES[i] do
				if p.X > h[1] and p.X < h[2] and p.Z > h[3] and p.Z < h[4] then
					return false
				end
			end
			return true
		end)
	end
	bake(V(-BX + 0.5, F[1], BZ + 0.5), X, Z, Y, BX * 2 - 1, -HZ - BZ - 1, 0.5)
	print("Тени на полах дома: " .. count)
	-- стены комнат
	for _, e in linings do
		local p, s = e.cf.Position, e.size
		local side = e.o.into
		if s.X < s.Z then
			bake(V(p.X + side * (s.X / 2 - 0.08), p.Y - s.Y / 2, p.Z - s.Z / 2), Z, Y, X * side, s.Z, s.Y, 0.5)
		else
			bake(V(p.X - s.X / 2, p.Y - s.Y / 2, p.Z + side * (s.Z / 2 - 0.08)), X, Y, Z * side, s.X, s.Y, 0.5)
		end
	end
	print("+ стены: " .. count)
	-- двор и лабиринт: участками 24x24, где есть фонари
	cur = folder("Street", baked)
	for x = -168, 144, 24 do
		for z = -120, 192, 24 do
			bake(V(x, 0, z), X, Z, Y, 24, 24, 1, function(p)
				return not inHouse(p.X, p.Z, 1)
			end)
		end
	end
	print("+ двор и лабиринт: " .. count)
	-- сторожка
	cur = new("Folder", "BakedShadows", HubF)
	local H, W, D, T = HUB.Position, HALL.w, HALL.d, HALL.h
	bake(V(H.X - W, H.Y, H.Z - D), X, Z, Y, W * 2, D * 2, 0.5)
	bake(V(H.X - W, H.Y, H.Z + D - 0.14), X, Y, Z * -1, W * 2, T, 0.5, function(p)
		local x, y = p.X - H.X, p.Y - H.Y
		for _, q in hallHoles do
			if x > q[1] - 1.2 and x < q[2] + 1.2 and y > q[3] - 0.8 and y < q[4] + 0.8 then
				return false
			end
		end
		return true
	end)
	bake(V(H.X - W, H.Y, H.Z - D + 0.14), X, Y, Z, W * 2, T, 0.5)
	bake(V(H.X + W - 0.14, H.Y, H.Z - D), Z, Y, X * -1, D * 2, T, 0.5)
	bake(V(H.X - W + 0.14, H.Y, H.Z - D), Z, Y, X, D * 2, T, 0.5)
	print("+ сторожка: " .. count)
end

---------------------------------------------------------------- точка появления
do
	local s = Instance.new("SpawnLocation")
	s.Name = "Spawn"
	s.Anchored = true
	s.CanCollide = false
	s.CanQuery = false
	s.Transparency = 1
	s.Size = V(6, 0.2, 6)
	s.CFrame = CFrame.new(0, 1.1, 19)
	s.Neutral = true
	s.Duration = 0
	s.Parent = Map
	ghost("MonsterSpawn", CFrame.new(cx(MC + 2), 0, cz(6)), Map)
end

---------------------------------------------------------------- зоны дождя (нигде не заходят под крыши)
do
	local roofs = { { -HX - 3.5, HX + 3.5, -27.5, 27.5 }, { -10.6, 10.6, 24, 32.6 }, { -BX - 1.5, BX + 1.5, BZ - 1.5, -24 }, { 110.5, 129.5, -42.5, -24.5 }, { 105.5, 126.5, 3.5, 28.5 },
		{ -130.5, -111.5, 14.5, 33.5 }, { -141.5, -122.5, -97.5, -68.5 }, { 110.5, 141.5, -100.5, -76.5 }, { 41.6, 55.4, -90.9, -77.1 } }
	local T = 24
	for zx = -168, 144, T do
		for zz = -120, 192, T do
			local s0 = #all
			cur = RainF
			slab(zx, zx + T, zz, zz + T, 41.9, 42, roofs, rgb(0, 0, 255), M.SmoothPlastic, { t = 1, nc = true, nq = true, shadow = false, name = "Rain", ghost = true })
		end
	end
end

---------------------------------------------------------------- модели из набора и новые предметы
do
	local decor = require("./decor")
	decor({ all = all, jobs = jobs, hedges = hedges, panes = moonPanes, vary = vary, pick = pick, rr = rr, rnd = rnd, lookAt = lookAt, C = C, hide = hideInfo, spots = spots,
		inHouse = inHouse, outside = outside, WX = WX, WZ0 = WZ0, WZ1 = WZ1, HX = HX, HZ = HZ, BX = BX, BZ = BZ, MX = MX, GZ = GZ, CZ = cz(6),
		seed = function(v)
			local was = seed
			seed = v
			return was
		end })
end

---------------------------------------------------------------- навигация: проходимые клетки 2x2
local CELL, NX0, NZ0 = 2, -WX - 2, WZ0 - 2
local NX, NZ = WX + 2, math.ceil((GZ + 2 - NZ0) / 2)
local function heightAt(layer, x, z)
	if layer == 1 then
		if inHouse(x, z, 0.01) or (math.abs(x) <= 10 and z > 24 and z <= 31) then
			return 1
		end
		return 0
	end
	return F[layer]
end
-- Проходы у́же клетки: сетка их не видит, а игрок проходит. Ось по точкам x, y, z; концы рядом с клетками сетки.
-- wide — Садовник идёт как обычно, иначе протискивается боком.
local passages = {
		{ -119, 0, 18.2, -127.3, 0, 18.2, -127.3, 0, 29.8, -119, 0, 29.8 }, -- вокруг саркофага в склепе
	{ wide = true, 10, F[2], -17, 10, F[2], 13 }, -- галереи второго этажа по бокам от лестницы
	{ wide = true, -10, F[2], -17, -10, F[2], 13 },
	{ 31, F[3], 1, 31.8, F[3], -0.1, 33, F[3], -1 }, -- чердак: между шкафом и перилами
}
local grid, support = {}, {}
for l = 1, 3 do
	grid[l], support[l] = {}, {}
end
for _, e in all do
	if not e.o.nc and not e.o.door then
		local cf, half = e.cf, e.size / 2
		local r, u, k = cf.RightVector, cf.UpVector, cf.LookVector
		local ex = math.abs(r.X) * half.X + math.abs(u.X) * half.Y + math.abs(k.X) * half.Z
		local ey = math.abs(r.Y) * half.X + math.abs(u.Y) * half.Y + math.abs(k.Y) * half.Z
		local ez = math.abs(r.Z) * half.X + math.abs(u.Z) * half.Y + math.abs(k.Z) * half.Z
		local p = cf.Position
		local i0, i1 = math.max(0, math.floor((p.X - ex - 1.2 - NX0) / CELL)), math.min(NX - 1, math.floor((p.X + ex + 1.2 - NX0) / CELL))
		local j0, j1 = math.max(0, math.floor((p.Z - ez - 1.2 - NZ0) / CELL)), math.min(NZ - 1, math.floor((p.Z + ez + 1.2 - NZ0) / CELL))
		local inv = cf:Inverse()
		for l = 1, 3 do
			local base = l == 1 and 0 or F[l]
			if p.Y + ey > base - 1 and p.Y - ey < base + 8 then
				for j = j0, j1 do
					for i = i0, i1 do
						local x, z = NX0 + (i + 0.5) * CELL, NZ0 + (j + 0.5) * CELL
						local h, id = heightAt(l, x, z), j * NX + i
						if e.o.name ~= "Ramp" and math.abs(p.Y + ey - h) < 0.15 and math.abs(x - p.X) <= ex and math.abs(z - p.Z) <= ez then
							support[l][id] = true
						end
						if not grid[l][id] then
							for _, dy in { 1.3, 2.6, 4, 5.4 } do
								local q = inv * V(x, h + dy, z)
								if math.abs(q.X) <= half.X + (math.abs(r.Y) > 0.9 and 0 or 1) and math.abs(q.Y) <= half.Y + (math.abs(u.Y) > 0.9 and 0 or 1) and math.abs(q.Z) <= half.Z + 1 then
									grid[l][id] = true
									break
								end
							end
						end
					end
				end
			end
		end
	end
end
local function walk(l, i, j)
	return i >= 0 and i < NX and j >= 0 and j < NZ and support[l][j * NX + i] and not grid[l][j * NX + i]
end
-- оставляем только то, что достижимо от точки появления
local reach = { {}, {}, {} }
do
	local queue, head = {}, 1
	local function push(l, i, j)
		if walk(l, i, j) and not reach[l][j * NX + i] then
			reach[l][j * NX + i] = true
			table.insert(queue, { l, i, j })
		end
	end
	local function cellOf(v)
		return math.floor((v.X - NX0) / CELL), math.floor((v.Z - NZ0) / CELL)
	end
	local function around(l, v)
		local i, j = cellOf(v)
		for a = -1, 1 do
			for b = -1, 1 do
				push(l, i + a, j + b)
			end
		end
	end
	around(1, V(0, 0, 19))
	while head <= #queue do
		local q = queue[head]
		head += 1
		for _, d in dirs do
			push(q[1], q[2] + d[1], q[3] + d[2])
		end
		for _, s in stairs do
			local f = cellOf(s.foot)
			for _, e in { { s.a, s.foot, s.b, s.top }, { s.b, s.top, s.a, s.foot } } do
				local i, j = cellOf(e[2])
				if q[1] == e[1] and math.abs(q[2] - i) <= 1 and math.abs(q[3] - j) <= 1 then
					around(e[3], e[4])
				end
			end
		end
		for _, s in passages do
			local l = s[2] == F[3] and 3 or s[2] == F[2] and 2 or 1
			local a, b = V(s[1], 0, s[3]), V(s[#s - 2], 0, s[#s])
			for _, e in { { a, b }, { b, a } } do
				local i, j = cellOf(e[1])
				if q[1] == l and math.abs(q[2] - i) <= 1 and math.abs(q[3] - j) <= 1 then
					around(l, e[2])
				end
			end
		end
	end
end
local out = { "-- Сгенерировано tools/build_map.luau, вручную не править", "return {" }
table.insert(out, `\tcell = {CELL}, x0 = {NX0}, z0 = {NZ0}, nx = {NX}, nz = {NZ},`)
table.insert(out, `\tfloors = \{ 0, {F[2]}, {F[3]} },`)
table.insert(out, `\traised = \{ \{ {-HX}, {HX}, {-HZ}, {HZ}, 1 }, \{ -10, 10, 24, 31, 1 }, \{ {-BX}, {BX}, {BZ}, {-HZ}, 1 } },`)
table.insert(out, "\tstairs = {")
for _, s in stairs do
	table.insert(out, `\t\t\{ a = {s.a}, b = {s.b}, foot = \{ {s.foot.X}, {s.foot.Y}, {s.foot.Z} }, top = \{ {s.top.X}, {s.top.Y}, {s.top.Z} } },`)
end
table.insert(out, "\t},\n\ttight = {")
for _, s in passages do
	table.insert(out, `\t\t\{ {s.wide and "wide = true, " or ""}{table.concat(s, ", ")} },`)
end
table.insert(out, "\t},\n\tposts = \{ -- где у Садовника есть дела: место, занятие, где стоит (x, y, z) и куда смотрит (x, z)")
do
	local posts = {
		{ "Greenhouse", "Flowers", 112.5, 0, 11, 109, 11 }, { "Greenhouse", "Flowers", 112.5, 0, 19, 109, 19 },
		{ "Greenhouse", "Flowers", 119.5, 0, 13, 123, 13 }, { "Greenhouse", "Trim", 119.5, 0, 21, 123, 21 },
		{ "Garden", "Dig", 73, 0, -26, 88, -26 }, { "Garden", "Dig", 88, 0, -16, 88, -21 }, { "Garden", "Dig", 94, 0, -39.5, 94, -36 },
		{ "Garden", "Look", 88, 0, -7, 88, -3 }, { "Garden", "Twirl", 104, 0, -21, 88, -28 },
		{ "Shed", "Twirl", 121, 0, -33, 125.4, -33 }, { "Shed", "Look", 120, 0, -22, 120, -14 }, { "Shed", "Listen", 80, 0, 18, 85, 18 },
		{ "Graves", "Listen", -119, 0, 23, -124, 23 }, { "Graves", "Dig", -98, 0, -17, -98, -22 }, { "Graves", "Look", -81, 0, -27, -98, -20 }, { "Graves", "Twirl", -85, 0, 17, -84, 22 },
		{ "Hall", "Twirl", -29, 1, 5, -34, 5.5 }, { "Hall", "Look", -25, 1, -7, -24, -12 }, { "Hall", "Listen", 21, 1, -7, 22, -10 }, { "Hall", "Look", 25, 1, 13, 30, 13 },
		{ "Wings", "Look", -50, 1, 7, -50, 12 }, { "Wings", "Listen", 58, 1, 13, 52, 13 }, { "Wings", "Look", 50, 1, -15, 50, -9.6 }, { "Wings", "Twirl", -55, 1, -11, -64, -11 },
		{ "Ballroom", "Look", 0, 1, -29, 0, -38 }, { "Ballroom", "Twirl", 11, 1, -38, 0, -38 }, { "Ballroom", "Listen", 17, 1, -45, 17, -50 },
		{ "Upstairs", "Look", -57, 14, 13, -64, 12 }, { "Upstairs", "Twirl", 33, 14, -13, 36, -13 }, { "Upstairs", "Listen", -1, 14, 17, 0, 6 }, { "Upstairs", "Look", 51, 14, 15, 51, 21 },
		{ "Attic", "Listen", -21, 27, 5, -30, 5 }, { "Attic", "Look", 21, 27, 5, 10, 5 }, { "Attic", "Look", -53, 27, 4, -56, 11 },
		{ "Orchard", "Trim", -95, 0, -83, -88, -83 }, { "Orchard", "Dig", -105, 0, -89, -100, -83 }, { "Orchard", "Listen", -82, 0, -77, -88, -71 },
		{ "Chapel", "Look", -132, 0, -89, -132, -93 }, { "Chapel", "Listen", -132, 0, -66, -132, -70 },
		{ "Linen", "Look", -8, 0, -76, 0, -81 }, { "Linen", "Listen", 8, 0, -85, 0, -90 }, { "Linen", "Twirl", 0, 0, -64, 0, -72 },
		{ "Pond", "Look", 75, 0, -71, 86, -83 }, { "Pond", "Listen", 48.5, 0, -79, 48.5, -84 }, { "Pond", "Twirl", 99, 0, -80, 86, -83 },
		{ "Barn", "Dig", 121, 0, -91, 117, -94 }, { "Barn", "Look", 126, 0, -85, 131, -95 },
		{ "Maze", "Look", 0, 0, GZ - 7, 0, GZ - 1 },
	}
	for _, q in { { 2, 2 }, { 10, 2 }, { 3, 5 }, { 9, 6 }, { 2, 9 }, { 10, 9 }, { MC, 10 } } do -- стрижёт изгородь
		for _, d in dirs do
			if hasWall(q[1], q[2], d) then
				table.insert(posts, { "Maze", "Trim", cx(q[1]), 0, cz(q[2]), cx(q[1]) + d[1] * 6, cz(q[2]) + d[2] * 6 })
				break
			end
		end
	end
	for i, b in bushes do -- и кусты, в которых можно прятаться
		if i % 2 == 1 then
			table.insert(posts, { "Maze", "Trim", b.exit.X, 0, b.exit.Z, b.cf.X, b.cf.Z })
		end
	end
	for _, s in posts do
		table.insert(out, `\t\t\{ "{s[1]}", "{s[2]}", {table.concat(s, ", ", 3)} },`)
	end
end
table.insert(out, "\t},\n\tlayers = {")
for l = 1, 3 do
	table.insert(out, "\t\t{")
	for j = 0, NZ - 1 do
		local row = {}
		for i = 0, NX - 1 do
			row[i + 1] = reach[l][j * NX + i] and "." or "#"
		end
		table.insert(out, `\t\t\t"{table.concat(row)}",`)
	end
	table.insert(out, "\t\t},")
end
table.insert(out, "\t},\n}\n")
fs.writeFile("src/shared/NavData.luau", table.concat(out, "\n"))

---------------------------------------------------------------- предметы для побочных дел: отдельная папка, карта от них не меняется
do
	local was = seed
	seed = 777
	require("./extras")({ P = P, new = new, ghost = ghost, pose = pose, UP = UP, C = C, vary = vary, rr = rr })
	seed = was
end

---------------------------------------------------------------- реквизит: ключ и Садовник
BRIGHT = false -- Садовник остаётся тёмным
local Props = Instance.new("Folder")
Props.Name = "Props"
do
	local before = #all
	local k = new("Model", "Key", Props)
	local gold = rgb(186, 146, 62)
	local o = { parent = k, nc = true, nq = true }
	for i = 0, 7 do
		local a = rad(i * 45)
		P(V(0.34, 0.16, 0.16), CFrame.new(math.cos(a) * 0.36, 0.95 + math.sin(a) * 0.36, 0) * CFrame.Angles(0, 0, a + rad(90)), gold, M.Metal, o)
	end
	local shaft = P(V(0.17, 1.3, 0.17), CFrame.new(0, -0.05, 0), gold, M.Metal, { parent = k, nc = true, nq = true, name = "Shaft" })
	P(V(0.4, 0.14, 0.14), CFrame.new(0.24, -0.6, 0), gold, M.Metal, o)
	P(V(0.3, 0.14, 0.14), CFrame.new(0.2, -0.32, 0), gold, M.Metal, o)
	k.PrimaryPart = shaft
	local l = new("PointLight", "Glow", shaft)
	l.Color = rgb(255, 210, 120)
	l.Range = 9
	l.Brightness = 0.9

	-- рука и силуэт для окон (см. client/Hands)
	do
		local ink = rgb(1, 2, 5) -- чёрный неон не освещается лампами: остаётся чистый силуэт
		local h = new("Model", "Hand", Props)
		local q = { parent = h, nc = true, nq = true }
		h.PrimaryPart = P(V(0.52, 0.56, 0.1), CFrame.new(0, 0, 0), ink, M.Neon, q)
		for i, a in { 20, 7, -6, -19 } do
			local r = CFrame.new((i - 2.5) * 0.14, 0.24, 0) * CFrame.Angles(0, 0, rad(a))
			local L = ({ 0.52, 0.64, 0.66, 0.5 })[i]
			P(V(0.105, L, 0.09), r * CFrame.new(0, L / 2, 0), ink, M.Neon, q)
			P(V(0.09, 0.11, 0.11), r * CFrame.new(0, L, 0) * CFrame.Angles(0, rad(90), 0), ink, M.Neon, { parent = h, nc = true, nq = true, shape = "Cylinder" })
		end
		P(V(0.13, 0.5, 0.09), CFrame.new(0.24, -0.08, 0) * CFrame.Angles(0, 0, rad(-52)) * CFrame.new(0, 0.25, 0), ink, M.Neon, q)
		P(V(0.34, 0.4, 0.1), CFrame.new(0, -0.42, 0), ink, M.Neon, q)
		P(V(0.42, 3.4, 0.12), CFrame.new(0, -2.2, 0), ink, M.Neon, q)
		local s = new("Model", "Shade", Props)
		local k = { parent = s, nc = true, nq = true }
		P(V(0.12, 1.15, 1.15), CFrame.new(0, 0.9, 0.12) * CFrame.Angles(0, rad(90), 0), ink, M.Neon,
			{ parent = s, nc = true, nq = true, shape = "Cylinder" })
		s.PrimaryPart = P(V(0.5, 0.6, 0.1), CFrame.new(0, 0.25, 0.12), ink, M.Neon, k)
		P(V(1.9, 3, 0.1), CFrame.new(0, -1.5, 0.12), ink, M.Neon, k)
	end

	local g = new("Model", "Gardener", Props)
	local coat, sack = rgb(38, 36, 34), rgb(122, 102, 72)
	local function limb(name, x, y, z)
		local m = new("Model", name, g)
		ghost("Joint", CFrame.new(x, y, z), m, V(0.2, 0.2, 0.2))
		return function(sx, sy, sz, px, py, pz, c, mat, shape, rot, nm)
			return P(V(sx, sy, sz), CFrame.new(px, py, pz) * (rot or CFrame.new()), c, mat, { parent = m, nc = true, nq = true, shape = shape, name = nm })
		end
	end
	local t = limb("Torso", 0, 4, 0)
	t(1.8, 2.8, 1, 0, 5.3, 0, coat, M.Fabric)
	t(2.3, 0.7, 1.1, 0, 6.5, 0.05, coat, M.Fabric)
	t(2, 2.2, 1.2, 0, 3.3, 0, vary(coat, 0.2), M.Fabric)
	t(1.3, 2.9, 0.1, 0, 4.2, -0.62, rgb(66, 48, 36), M.Fabric) -- кожаный фартук
	t(0.5, 0.8, 0.06, 0.2, 4.7, -0.69, rgb(50, 12, 10), M.SmoothPlastic)
	t(0.6, 0.6, 0.6, 0, 6.9, 0, sack, M.Fabric)
	local h = limb("Head", 0, 6.8, 0)
	h(1.35, 1.35, 1.35, 0, 7.4, -0.1, sack, M.Fabric, "Ball")
	h(1.05, 0.7, 1, 0, 6.95, -0.1, sack, M.Fabric)
	for _, s in { -1, 1 } do
		h(0.34, 0.26, 0.1, s * 0.28, 7.45, -0.72, rgb(6, 5, 5), M.SmoothPlastic)
		h(0.2, 0.17, 0.08, s * 0.28, 7.45, -0.78, rgb(255, 255, 255), M.Neon, nil, nil, "Eye")
	end
	h(0.1, 0.1, 0.1, 0, 7.45, -0.9, rgb(255, 255, 255), M.SmoothPlastic, nil, nil, "Gaze").Transparency = 1 -- отсюда клиент светит по взгляду
	h(0.85, 0.09, 0.1, 0, 6.98, -0.68, rgb(12, 8, 8), M.SmoothPlastic)
	for i = -3, 3 do
		h(0.05, 0.32, 0.08, i * 0.13, 6.98, -0.71, rgb(24, 18, 14), M.Fabric)
	end
	h(0.16, 3, 3, 0, 7.9, 0, rgb(30, 27, 24), M.Fabric, "Cylinder", CFrame.Angles(0, 0, rad(92)))
	h(0.8, 1.5, 1.5, 0, 8.3, 0, rgb(30, 27, 24), M.Fabric, "Cylinder", UP)
	for _, s in { -1, 1 } do
		local a = limb(s < 0 and "ArmL" or "ArmR", s * 1.3, 6.5, 0)
		a(0.62, 2.2, 0.62, s * 1.35, 5.5, 0, coat, M.Fabric)
		a(0.5, 2.1, 0.5, s * 1.4, 3.5, 0, vary(coat, 0.2), M.Fabric)
		a(0.45, 0.6, 0.45, s * 1.4, 2.3, 0, rgb(116, 104, 92), M.SmoothPlastic)
		if s > 0 then -- садовые ножницы
			a(0.16, 1.2, 0.2, 1.25, 1.7, -0.2, C.wood, M.Wood, nil, CFrame.Angles(0, 0, rad(-12)))
			a(0.16, 1.2, 0.2, 1.6, 1.7, -0.2, C.wood, M.Wood, nil, CFrame.Angles(0, 0, rad(12)))
			a(0.12, 2.2, 0.36, 1.28, 0.3, -0.2, rgb(120, 104, 94), M.CorrodedMetal, nil, CFrame.Angles(0, 0, rad(-7)))
			a(0.12, 2.2, 0.36, 1.56, 0.3, -0.2, rgb(120, 104, 94), M.CorrodedMetal, nil, CFrame.Angles(0, 0, rad(7)))
		else
			for i = -1, 1 do
				a(0.1, 0.8, 0.1, -1.4 + i * 0.15, 1.7, -0.05, rgb(116, 104, 92), M.SmoothPlastic)
			end
		end
		local lg = limb(s < 0 and "LegL" or "LegR", s * 0.48, 4, 0)
		lg(0.75, 3.6, 0.75, s * 0.48, 2.2, 0, rgb(32, 30, 32), M.Fabric)
		lg(0.8, 0.6, 1.4, s * 0.48, 0.3, -0.25, rgb(24, 20, 18), M.Fabric)
	end
	-- реквизит не относится к карте
	for i = before + 1, #all do
		all[i].prop = true
	end
end

---------------------------------------------------------------- запись
fs.writeFile("assets/Map.rbxmx", roblox.serializeModel({ Map }, true))
fs.writeFile("assets/Hub.rbxmx", roblox.serializeModel({ HubF }, true))
fs.writeFile("assets/Props.rbxmx", roblox.serializeModel({ Props }, true))
local dump, hubDump = {}, {}
for _, e in all do
	if not e.o.ghost then -- сторожка в проверках карты не участвует, её файл — только для видов
		table.insert(e.cf.Z > -900 and dump or hubDump, {
			s = { e.size.X, e.size.Y, e.size.Z }, cf = { e.cf:GetComponents() }, c = { e.color.R, e.color.G, e.color.B },
			t = e.o.t or 0, sh = e.o.class == "WedgePart" and "Wedge" or e.o.shape or "Block", n = e.o.name, prop = e.prop,
			neon = e.mat == M.Neon, col = not e.o.nc, door = e.o.door,
			l = e.light and { e.light.range, e.light.bright, e.light.color.R, e.light.color.G, e.light.color.B, e.light.cone } or nil,
		})
	end
end
fs.writeFile("build/hub.json", serde.encode("json", { parts = hubDump, dens = {} }))
local hd, dens = {}, {}
for _, h in hideInfo do
	table.insert(dens, { kind = h.kind, cf = { h.cf:GetComponents() } })
	table.insert(hd, { h.exit.X, h.exit.Y, h.exit.Z })
end
local gs = {}
for _, p in Map.GardenSpots:GetChildren() do
	table.insert(gs, { p.CFrame.X, 0, p.CFrame.Z })
end
fs.writeFile("build/map.json", serde.encode("json", { parts = dump, spots = spots, hides = hd, dens = dens, garden = gs }))
print(`Деталей: {#dump}, укрытий: {#hd}, точек ключей: {#spots}`)
