-- lune run tests/pull.luau [файл] — сцены вытаскивания из укрытий на настоящей карте; с файлом — кадры для tools/blender/pull.py
local fs, luau, serde, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/serde"), require("@lune/roblox")
local CF, V3 = roblox.CFrame, roblox.Vector3
local env = { Vector3 = V3, CFrame = CF, Color3 = roblox.Color3 }
local function load(path)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env, injectGlobals = true })()
end
local Den = load("src/client/Den.luau")
env.script, env.require = { Parent = { WaitForChild = function() return nil end } }, function() return Den end
local Rig, Pull = load("src/client/GardenerRig.luau"), load("src/client/Pull.luau")
local save = require("@lune/process").args[1]
local rest = serde.decode("json", fs.readFile("tests/rig.json")).rest
local map = serde.decode("json", fs.readFile("build/map.json"))
local AXES = CF.fromMatrix(V3.new(), V3.new(-1, 0, 0), V3.new(0, 0, 1), V3.new(0, 1, 0))
local list, idx, world = {}, {}, {}
local function put(name)
	if idx[name] then return end
	local b = rest[name]
	if b.p then put(b.p) end
	local m = b.m
	world[name] = AXES * CF.new(m[4], m[8], m[12], m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11])
	table.insert(list, { name = name, parent = b.p and idx[b.p], cf = b.p and world[b.p]:Inverse() * world[name] or world[name] })
	idx[name] = #list
end
for name in rest do put(name) end

local fails, dump, seen = 0, {}, {}
local function check(ok, msg)
	if not ok then
		fails += 1
		print("  ОШИБКА: " .. msg)
	end
end
-- расстояние до первой твёрдой детали вдоль луча
local solid = {}
for _, p in map.parts do
	p.cf = CF.new(table.unpack(p.cf))
	p.size = V3.new(p.s[1], p.s[2], p.s[3])
	p.back = p.cf:Inverse()
	p.r = p.size.Magnitude / 2
	if p.col then table.insert(solid, p) end
end
local function cast(from, dir, far)
	local best = far
	for _, p in solid do
		if (p.cf.Position - from).Magnitude < far + p.r then
			local o, d = p.back * from, p.back.Rotation * dir
			local lo, hi = -math.huge, math.huge
			for _, a in { "X", "Y", "Z" } do
				local h = p.size[a] / 2
				if math.abs(d[a]) < 1e-6 then
					if math.abs(o[a]) > h then hi = -1 end
				else
					local x, y = (-h - o[a]) / d[a], (h - o[a]) / d[a]
					lo, hi = math.max(lo, math.min(x, y)), math.min(hi, math.max(x, y))
				end
			end
			if hi >= lo and lo > 0 and lo < best then best = lo end
		end
	end
	return best
end
local tight = {}
for n, den in map.dens do
	local kind = den.kind
	local hide = CF.new(table.unpack(den.cf))
	local s = Pull.Kinds[kind]
	check(s ~= nil, "нет сцены для " .. kind)
	local inv, edge, moved, near = hide:Inverse(), 2, {}, {}
	for _, p in map.parts do
		if (p.cf.Position - hide.Position).Magnitude < 9 + (save and 14 or 0) then
			local at = inv * p.cf.Position
			local g = (p.cf.Position - hide.Position).Magnitude < 9 and p.t < 0.95 and Den.group(kind, at, p.size) or nil
			if g then moved[g] = (moved[g] or 0) + 1 end
			if math.abs(at.X) < 0.4 and math.abs(at.Z) < 0.4 then
				if kind == "Bed" and at.Y > 1.7 and at.Y < 2.3 and p.size.X > 8 then edge = p.size.Z / 2
				elseif kind == "Barrel" and p.size.X > 5 and p.size.Y < 4.3 then edge = p.size.Y / 2 end
			end
			if p.t < 0.95 and not (g and Den.hidden(kind, g, true)) then table.insert(near, { s = p.s, cf = { p.cf:GetComponents() }, c = p.c, sh = p.sh, g = g, at = g and { (inv * p.cf):GetComponents() } }) end
		end
	end
	if kind == "Closet" then check((moved.left or 0) == 8 and moved.right == 8, `шкаф {n}: двигается деталей {moved.left} и {moved.right}, должно быть по 8`) end
	if kind == "Barrel" then check(moved.body == 4, `бочка {n}: спрятано деталей {moved.body}`) end
	if kind == "Tomb" then check((moved.lid or 0) >= 1, "у саркофага не нашлась крышка") end
	local out = (kind == "Bed" or kind == "Barrel") and edge + 0.3 or kind == "Tomb" and 2.6 or 1.9
	local free = cast(hide * V3.new(0, 3.2, -out), hide.LookVector, 8)
	local room = free < 8 and out + free - 0.9 or 99
	local rig = Rig.new(list)
	local face, eye, last, jump, reach, stand = nil, nil, nil, 0, 99, 0
	local frames = {}
	for i = 0, math.floor(s.stop * 60) do
		local t = i / 60
		local f = Pull.frame(kind, t, edge, room, face, eye)
		eye = f.cam.Position
		local hands = {}
		for side, h in f.hands do hands[side] = { at = f.base:PointToObjectSpace(h.at), w = h.w } end
		local turned, lift, eyes, pos = rig:step({ act = f.act, t = t, clock = t, phase = 0, walk = 0, chase = false, yaw = 0, k = f.k, grab = f.grab, hands = hands }, 1 / 60)
		face = f.base * eyes[1]:Lerp(eyes[2], 0.5)
		stand = -f.base.Z
		if last then jump = math.max(jump, (f.cam.Position - last.Position).Magnitude) end
		last = f.cam
		if t > s.grab and t < s.out then
			local hand = f.base * (pos[idx.HandL] + V3.new(0, lift, 0))
			reach = math.min(reach, (hand - f.hands.L.at).Magnitude)
		end
		if save and not seen[kind] and i % 6 == 0 then
			local bones, w = {}, {}
			for j, b in list do
				w[j] = (b.parent and w[b.parent] or CF.new()) * b.cf * turned[j]
				bones[b.name] = { (AXES:Inverse() * w[j]):GetComponents() }
			end
			local e = {}
			for j = 1, 2 do e[j] = { (hide * f.base * eyes[j]):GetComponents() } end
			local mv = {}
			for g, c in f.move do mv[g] = { c:GetComponents() } end
			table.insert(frames, { t = t, cam = { (hide * f.cam):GetComponents() }, lamp = { (hide * f.lamp):GetComponents() }, dark = f.dark, base = { (hide * f.base * CF.new(0, lift, 0)):GetComponents() }, bones = bones, eyes = e, move = mv })
		end
	end
	local gap = (last.Position - face.Position).Magnitude
	local aimed = last.LookVector:Dot((face.Position - last.Position).Unit)
	check(s.stop >= 1.5 and s.stop <= 2.5, kind .. ": длина сцены " .. s.stop)
	check(gap > 1 and gap < 1.8 and aimed > 0.98, `{kind} {n}: в конце лицо в {gap} от камеры, направление {aimed}`)
	check(jump < 0.75, `{kind} {n}: рывок камеры {jump} за кадр`)
	check(reach < 0.6, `{kind} {n}: рука не достаёт, {reach}`)
	if not seen[kind] then
		print(string.format("  %-7s %.2f с, до лица %.2f, рука в %.2f от цели, самый быстрый сдвиг %.2f, стоит в %.1f", kind, s.stop, gap, reach, jump, stand))
		if save then
			local extra = {}
			for _, e in Den.extras(kind, edge) do
				table.insert(extra, { s = { e.size.X, e.size.Y, e.size.Z }, cf = { (hide * e.cf):GetComponents() }, c = { e.color.R, e.color.G, e.color.B }, sh = e.shape or "Block", g = e.group, at = { e.cf:GetComponents() } })
			end
			dump[kind] = { hide = { hide:GetComponents() }, near = near, extra = extra, frames = frames }
		end
	end
	seen[kind] = true
	if room < 90 then tight[kind] = math.min(tight[kind] or 99, room) end
end
for k, r in tight do print(string.format("  %s: меньше всего места %.1f", k, r)) end
for k in Pull.Kinds do check(seen[k], "на карте нет укрытия " .. k) end
if save then fs.writeFile(save, serde.encode("json", dump)) end
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then require("@lune/process").exit(1) end
