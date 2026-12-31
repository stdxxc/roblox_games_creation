-- lune run tests/hideout.luau [файл] — как игрок забирается в укрытие, сидит и выбирается: на каждом укрытии карты, с разных сторон.
-- С файлом — кадры для картинок: SCENE=файл python tools/blender/map.py ...
local fs, luau, serde, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/serde"), require("@lune/roblox")
local CF, V3, rad = roblox.CFrame, roblox.Vector3, math.rad
local save = require("@lune/process").args[1]
local clock = 0
local env = { Vector3 = V3, CFrame = CF, Color3 = roblox.Color3, os = { clock = function() return clock end } }
local function load(path) return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env, injectGlobals = true })() end
local Den = load("src/client/Den.luau")
env.script, env.require = { Parent = { WaitForChild = function() return nil end } }, function() return Den end
local Hideout = load("src/client/Hideout.luau")
local map = serde.decode("json", fs.readFile("build/map.json"))
local bad = 0
local function check(ok, msg)
	if not ok then
		bad += 1
		if bad < 25 then print("  ОШИБКА: " .. msg) end
	end
end
local function hits(back, size, from, to, pad) -- задевает ли отрезок коробку
	local a, b = back * from, back * to
	local lo, hi = 0, 1
	for _, k in { "X", "Y", "Z" } do
		local h, d = size[k] / 2 + pad, b[k] - a[k]
		if math.abs(d) < 1e-7 then
			if math.abs(a[k]) > h then return false end
		else
			local x, y = (-h - a[k]) / d, (h - a[k]) / d
			lo, hi = math.max(lo, math.min(x, y)), math.min(hi, math.max(x, y))
		end
	end
	return hi >= lo
end
for _, p in map.parts do
	p.cf, p.size = CF.new(table.unpack(p.cf)), V3.new(p.s[1], p.s[2], p.s[3])
	p.back, p.r = p.cf:Inverse(), p.size.Magnitude / 2
end
local function look(cf) return cf.LookVector end
local function turn(a, b) return math.deg(math.acos(math.clamp(look(a):Dot(look(b)), -1, 1))) end

local seen, dump, ID = {}, {}, CF.new()
for n, den in map.dens do
	local kind, hide = den.kind, CF.new(table.unpack(den.cf))
	local s, inv, edge = Hideout.Kinds[kind], hide:Inverse(), 2
	check(s ~= nil, "нет сцены для " .. kind)
	local walls = {}
	for _, p in map.parts do
		if (p.cf.Position - hide.Position).Magnitude < 12 + p.r then
			local at = inv * p.cf.Position
			local mine = (p.cf.Position - hide.Position).Magnitude < 9 and Den.group(kind, at, p.size)
			local flat = math.max(math.abs(at.X), math.abs(at.Z))
			if math.abs(at.X) < 0.4 and math.abs(at.Z) < 0.4 then
				if kind == "Bed" and at.Y > 1.7 and at.Y < 2.3 and p.size.X > 8 then edge = p.size.Z / 2
				elseif kind == "Barrel" and p.size.X > 5 and p.size.Y < 4.3 then edge = p.size.Y / 2 end
			end
			if p.col and not mine and not (flat < 5 and at.Y < 5.6 and at.Y > 0.4 and p.size.Magnitude < 16 and kind == "Bed") then table.insert(walls, p) end
		end
	end
	local function blocked(a, b, pad)
		a, b = hide * a, hide * b
		for _, p in walls do
			if hits(p.back, p.size, a, b, pad) then return p end
		end
		return nil
	end
	local extras = Den.extras(kind, edge)
	check(#extras < 170, `{kind}: деталей {#extras}`)
	-- подходим спереди и сбоку, а к бочке и кусту — отовсюду
	local starts = {}
	for deg = -180, 150, 30 do
		for _, r in { 3.4, 6.6 } do
			local a = rad(deg)
			local p = V3.new(math.sin(a) * r, 5, -math.cos(a) * r)
			if kind == "Bed" then p = V3.new(math.sin(a) * r, 5, -edge - math.max(0.9, math.cos(a) * (r - 1.4))) end
			local free = (math.abs(deg) < 75 or s.ring) and (kind ~= "Tomb" or r > 4)
			if free and not blocked(p, p + V3.new(0, 0.01, 0), 0.9) and not blocked(p, V3.new(0, 3.5, kind == "Bed" and -edge - 1 or kind == "Tomb" and -3 or -2.3), 0.05) then
				for _, off in { 0, 0.9, -0.9 } do table.insert(starts, { p = p, off = off }) end
			end
		end
	end
	check(#starts > 0, `{kind} {n}: ни с одной стороны не подойти`)
	local fastest, spin = 0, 0
	for _, q in starts do
		local flat = V3.new(q.p.X, 0, q.p.Z).Unit
		local from = { pos = q.p, yaw = math.atan2(flat.X, flat.Z) + q.off, pitch = -0.2 }
		local last
		for i = 0, math.ceil(s.length * 60) do
			local t = math.min(i / 60, s.length)
			local f = Hideout.frame(kind, "in", t, edge, from, nil, t)
			if last then
				fastest, spin = math.max(fastest, (f.cam.Position - last.Position).Magnitude), math.max(spin, turn(f.cam, last))
				local w = blocked(last.Position, f.cam.Position, 0.05)
				check(w == nil, `{kind} {n}: камера проходит сквозь {w and w.n} {w and w.size} на {t} с`)
			else
				check((f.cam.Position - q.p).Magnitude < 0.05, `{kind} {n}: начинает не с места игрока`)
			end
			last = f.cam
		end
		local sit = Hideout.frame(kind, "sit", 0, edge, from, nil, s.length)
		check((last.Position - sit.cam.Position).Magnitude < 0.05 and turn(last, sit.cam) < 1, `{kind} {n}: перескок, когда уселся`)
		check(look(sit.cam).Z < -0.999, `{kind} {n}: сидит лицом не наружу`)
	end
	check(fastest < 0.62, `{kind} {n}: рывок камеры {fastest}`)
	check(spin < 16, `{kind} {n}: поворот {spin} градусов за кадр`)
	-- выход: в конце камера ровно там, где голова, даже если игрок уже бежит
	local exit = V3.new(0, 4.8, kind == "Bed" and -edge - 2.4 or kind == "Closet" and -3.8 or kind == "Barrel" and -4 or -4.2)
	local from, last = { pos = s.seat + V3.new(0, 0, kind == "Bed" and -edge or 0), yaw = 0, pitch = 0 }, nil
	for i = 0, math.ceil(s.out * 60) do
		local t = math.min(i / 60, s.out)
		local head = exit + V3.new(6 * t, 0, -9 * t)
		local f = Hideout.frame(kind, "out", t, edge, from, head, t)
		if last then check((f.cam.Position - last.Position).Magnitude < 0.75, `{kind} {n}: рывок на выходе {(f.cam.Position - last.Position).Magnitude}`) end
		last = f.cam
		if t == s.out then check((f.cam.Position - head).Magnitude < 0.05 and look(f.cam).Z < -0.999, `{kind} {n}: камера не вернулась к игроку`) end
	end
	-- изнутри видно Садовника: рёбра, грудь и голова на разных расстояниях
	local idle = Hideout.frame(kind, "sit", 0, edge, from, nil, 1)
	local shut = {}
	for _, e in extras do table.insert(shut, { cf = ((e.group and idle.move[e.group] or ID) * e.cf):Inverse(), size = e.size }) end
	local clear, total, near = 0, 0, 0
	for _, z in { -7, -11, -16 } do
		for x = -6, 6, 2 do
			local any = false
			for y = 0.6, 7.4, 0.4 do
				local ok, to = true, V3.new(x, y, z)
				for _, b in shut do
					if hits(b.cf, b.size, idle.cam.Position, to, 0) then ok = false break end
				end
				total += 1
				if ok then clear += 1 any = true end
			end
			if any then near += 1 end
		end
	end
	if not seen[kind] then
		print(string.format("  %-7s внутрь %.2f с, наружу %.2f с, быстрее всего %.2f за кадр, поворот %.1f°, видно %d%%, деталей %d", kind, s.length, s.out, fastest, spin, clear / total * 100, #extras))
		seen[kind] = true
		check(clear / total > (kind == "Tomb" and 0.25 or 0.33) and near >= 17, `{kind}: изнутри почти ничего не видно, {clear} из {total}, полос {near}`)
		if save then
			-- какие модели и старые детали спрятаны или сдвинуты
			local kit, items = serde.decode("json", fs.readFile("tools/blender/kit.json")), serde.decode("json", fs.readFile("build/decor.json")).items
			local own = {}
			for i, e in items do
				local cf, q = CF.new(table.unpack(e.cf)), kit[e.mesh]
				if q and (cf.Position - hide.Position).Magnitude < 14 then
					local z = V3.new(e.s[1], e.s[2], e.s[3])
					local at = inv * cf * CF.new(V3.new(q[6], q[8], -q[7]) * z)
					local g = at.Position.Magnitude < 9 and Den.group(kind, at.Position, V3.new(q[3], q[5], q[4]) * z)
					if g then table.insert(own, { i = i, g = g, at = inv * cf, c = e.c }) end
				end
			end
			local shots = {}
			local go = { pos = V3.new(1.4, 4.9, kind == "Bed" and -edge - 4 or -6), yaw = math.pi + 0.2, pitch = -0.1 }
			for i = 0, 7 do table.insert(shots, { "in", s.length * i / 7 }) end
			table.insert(shots, { "sit", 1 }) table.insert(shots, { "sitL", 1 }) table.insert(shots, { "sitR", 1 })
			for i = 1, 4 do table.insert(shots, { "out", s.out * i / 4.4 }) end
			for j, q in shots do
				local mode = string.sub(q[1], 1, 3) == "sit" and "sit" or q[1]
				local f = Hideout.frame(kind, mode, q[2], edge, mode == "out" and from or go, exit, q[2])
				local cam = f.cam * CF.Angles(0, q[1] == "sitL" and 0.7 or q[1] == "sitR" and -0.7 or 0, 0)
				local list, moved, paint = {}, {}, {}
				for _, o in own do
					paint[o.g] = paint[o.g] or o.c
					local m = f.move[o.g]
					table.insert(moved, { i = o.i - 1, cf = not Den.hidden(kind, o.g, f.inside) and { (hide * (m or ID) * o.at):GetComponents() } or nil })
				end
				for _, e in extras do
					if e.when ~= "in" or f.inside then
						local cf = hide * (e.group and f.move[e.group] or ID) * e.cf
						table.insert(list, { s = { e.size.X, e.size.Y, e.size.Z }, cf = { cf:GetComponents() }, c = e.paint and paint[e.paint] and (function() local k = math.min(1, e.tone or 1) local q = paint[e.paint] return { q[1] * k, q[2] * k, q[3] * k } end)() or { e.color.R, e.color.G, e.color.B }, sh = e.shape or "Block", mesh = e.mesh, k = e.s and { e.s.X, e.s.Y, e.s.Z } })
					end
				end
				table.insert(dump, { name = `{kind}_{string.format("%02d", j)}_{q[1]}`, cam = { (hide * cam):GetComponents() }, inside = f.inside, glow = s.glow, extras = list, moved = moved })
			end
		end
	end
end
for k in Hideout.Kinds do check(seen[k], "на карте нет укрытия " .. k) end

---------------------------------------------------------------- мир: всё возвращается на место, чем бы ни кончилось
do
	local function part(cf, size) return { CFrame = cf, Position = cf.Position, Size = size, Transparency = 0, LocalTransparencyModifier = 0, Color = 1, Material = 2, IsA = function(_, c) return c == "BasePart" end } end
	local at = CF.new(50, 1, 20) * CF.Angles(0, 1, 0)
	local list, home = {}, {}
	local function add(...) local p = part(...) table.insert(list, p) home[p] = p.CFrame end
	for _, x in { -1.1, 1.1 } do add(at * CF.new(x, 4.4, -1.45), V3.new(2.1, 7.4, 0.2)) add(at * CF.new(x / 4, 4.2, -1.6), V3.new(0.2, 0.7, 0.3)) end
	add(at * CF.new(0, 4.8, 0), V3.new(5.3, 9.5, 3.2))
	add(at * CF.new(0, 0, -30), V3.new(20, 1, 20))
	local world = { GetDescendants = function() return list end }
	local folders = 0
	env.workspace = {}
	env.Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
	env.Instance = { new = function(c) if c == "Folder" then folders += 1 end return { Destroy = function() folders -= 1 end } end }
	Den, Hideout = nil, nil
	Den = load("src/client/Den.luau")
	Hideout = load("src/client/Hideout.luau")
	local function run(sec, f) for _ = 1, sec * 60 do clock += 1 / 60 local cam = Hideout.step(1 / 60, (at * CF.new(0, 4.8, -4)).Position) if f then f(cam) end end end
	local function whole(what)
		for p, cf in home do check((p.CFrame.Position - cf.Position).Magnitude < 1e-3 and look(p.CFrame):Dot(look(cf)) > 0.99999 and p.LocalTransparencyModifier == 0, `{what}: мебель осталась не на месте`) end
		check(folders == 0, `{what}: лишнее осталось в мире`)
	end
	local heard = {}
	local function enter() Hideout.enter("Closet", at, world, at * CF.new(0, 5, -6) * CF.Angles(0, math.pi, 0), function(n) table.insert(heard, n) end) end
	enter() run(0.5)
	check((list[1].CFrame.Position - home[list[1]].Position).Magnitude > 0.5, "дверца не открылась")
	run(1.2) check(Hideout.mode() == "sit" and folders == 1 and list[1].LocalTransparencyModifier == 1 and #heard == 4 and not Hideout.lamp(), "не уселся")
	Hideout.leave()
	local gone = false
	run(0.9, function(cam) check(cam ~= nil, "камера пропала до выхода") end)
	run(0.2, function(cam) gone = cam == nil end)
	check(gone and Hideout.mode() == "tail" and folders == 1, "дверцы не закрываются следом")
	run(0.6) whole("вышел") check(Hideout.mode() == nil, "сцена не кончилась")
	enter() run(0.4) Hideout.stop() whole("перенесли посреди входа")
	enter() run(2) Hideout.leave() run(1) enter() run(0.3) Hideout.stop() whole("вернулся, пока дверца закрывалась")
	enter() run(2) Hideout.stop(true) check(folders == 1, "сцене вытаскивания не досталась мебель") Den.close() whole("вытащили")
	Hideout.witness("Closet", at, world) run(0.5)
	check((list[1].CFrame.Position - home[list[1]].Position).Magnitude > 0.5, "у напарника дверца не открылась")
	Hideout.witness("Closet", at, world) run(0.4) enter() run(3) Hideout.stop() whole("напарник и сам игрок")
	Hideout.witness("Closet", at, world) run(2) whole("напарник")
	enter() run(2) Hideout.leave() run(1) Hideout.witness("Closet", at, world) run(2) whole("напарник занял сразу после выхода")
end
if save then fs.writeFile(save, serde.encode("json", dump)) end
print(bad == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {bad}`)
if bad > 0 then require("@lune/process").exit(1) end
