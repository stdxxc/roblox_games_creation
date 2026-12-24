-- lune run tests/run.luau [nav|brain|patrol] — проверки карты, навигации и ИИ без Roblox Studio.
-- Без аргумента идут все части; части независимы, их можно запускать параллельно.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local function load(path)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = { Vector3 = roblox.Vector3, CFrame = roblox.CFrame }, injectGlobals = true })()
end
local V3 = roblox.Vector3
local part = require("@lune/process").args[1]
local function want(p)
	return part == nil or part == p
end
local Nav, Brain = load("src/shared/Nav.luau"), load("src/server/MonsterBrain.luau")
local Config, data = load("src/shared/Config.luau"), load("src/shared/NavData.luau")
local map = serde.decode("json", fs.readFile("build/map.json"))
local nav = Nav.new(data)
local fails = 0
local function check(ok, msg)
	if not ok then
		fails += 1
		print("  ОШИБКА: " .. msg)
	end
end
local function section(s)
	print(s)
end

if want("nav") then
section("Навигация")
local start = V3.new(0, 1, 19)
local function reach(name, p, maxOff)
	local id = nav:nearest(p)
	check(id ~= nil, name .. " вне сетки")
	if not id then return end
	local off = (nav:posOf(id) - p)
	off = V3.new(off.X, 0, off.Z).Magnitude
	check(off <= maxOff, `{name}: ближайшая клетка далеко ({string.format("%.1f", off)}) у {p}`)
	local path = nav:findPath(start, p)
	check(path ~= nil, `{name}: нет пути до {p}`)
end
for _, s in map.spots do
	reach("ключ " .. s.zone, V3.new(s.x, s.y - 3 < 1 and 0 or s.y - 3, s.z), 5.5)
end
for _, h in map.hides do
	reach("укрытие", V3.new(h[1], h[2], h[3]), 2.2)
end
reach("калитка", V3.new(0, 0, 173), 2)
for _, g in map.garden do
	reach("грядка", V3.new(g[1], g[2], g[3]), 2.2)
end
for _, p in { V3.new(24, 1, 12), V3.new(-24, 1, 5), V3.new(24, 1, -17), V3.new(-20, 14, 14), V3.new(-22, 14, -14), V3.new(26, 14, 12), V3.new(22, 14, -14), V3.new(-20, 27, 5), V3.new(22, 27, 5), V3.new(-90, 0, 22), V3.new(88, 0, 16), V3.new(88, 0, -30) } do
	reach("комната", p, 3)
end
do
	local path = nav:findPath(V3.new(0, 0, 42), V3.new(0, 0, 156))
	local L = 0
	for i = 2, #path do L += (path[i].pos - path[i - 1].pos).Magnitude end
	print(string.format("  сквозь лабиринт: %.0f студов, клеток всего %d", L, #nav.cells))
	check(L > 160, "лабиринт слишком прямой")
	local t = os.clock()
	for _ = 1, 40 do nav:findPath(nav:randomCell(math.random), nav:randomCell(math.random)) end
	print(string.format("  средний поиск пути: %.1f мс", (os.clock() - t) / 40 * 1000))
end

end

-- препятствия для лучей (упрощённо: всё сталкивающееся, кроме стекла и дверей)
local solids = {}
for _, p in map.parts do
	if p.col and not p.door and not p.prop and p.t < 0.6 then
		local cf = roblox.CFrame.new(table.unpack(p.cf))
		table.insert(solids, { inv = cf:Inverse(), h = V3.new(p.s[1], p.s[2], p.s[3]) / 2, c = cf.Position, r = V3.new(p.s[1], p.s[2], p.s[3]).Magnitude / 2 })
	end
end
local function canSee(a, b)
	local d = b - a
	local L = d.Magnitude
	if L < 0.01 then return true end
	for _, s in solids do
		local t = math.clamp((s.c - a):Dot(d) / (L * L), 0, 1)
		if (a + d * t - s.c).Magnitude < s.r then
			local o, e = s.inv * a, s.inv * b
			local v = e - o
			local lo, hi = 0, 1
			for _, ax in { "X", "Y", "Z" } do
				if math.abs(v[ax]) < 1e-6 then
					if math.abs(o[ax]) > s.h[ax] then lo, hi = 1, 0 end
				else
					local t1, t2 = (-s.h[ax] - o[ax]) / v[ax], (s.h[ax] - o[ax]) / v[ax]
					lo, hi = math.max(lo, math.min(t1, t2)), math.min(hi, math.max(t1, t2))
				end
			end
			if lo < hi then return false end
		end
	end
	return true
end

section("Садовник")
local function mk(pos, targets, seed)
	local r = seed or 1
	local log = { caught = {}, states = {} }
	local b = Brain.new({
		nav = nav,
		rng = function() r = (r * 16807) % 2147483647 return r / 2147483647 end,
		targets = function() return targets end,
		canSee = canSee,
		onCatch = function(id) table.insert(log.caught, id) end,
		onState = function(s) log.states[s] = true end,
	}, Config.Monster, pos)
	return b, log
end
local function T(id, pos) return { id = id, pos = pos, speed = 0, crouch = false, hidden = false, immune = false } end
local function run(b, sec, each)
	for i = 1, sec * 20 do
		b:update(1 / 20)
		if each and each(i / 20) then return i / 20 end
	end
	return nil
end
if want("brain") then -- видит и ловит в холле
	local t = T("p", V3.new(6, 1, 20))
	-- пришёл на шум, увидел, поймал; исход не зависит от чутья со спины (CloseSense)
	local b, log = mk(V3.new(6, 1, 8), { t })
	b:hear(t.pos)
	run(b, 20)
	check(log.caught[1] == "p", "не поймал стоящего игрока в холле")
end
if want("brain") then -- погоня на каждый этаж (ярость не теряет цель)
	for _, p in { V3.new(-20, 14, 14), V3.new(22, 14, -14), V3.new(-22, 27, 4), V3.new(22, 27, 5), V3.new(0, 7.5, -6), V3.new(90, 0, -30), V3.new(-60, 0, 140), V3.new(0, 0, 173) } do
		local t = T("p", p)
		local b, log = mk(V3.new(6, 1, 18), { t })
		b.rage = true
		b.target = "p"
		b.state = "Chase"
		local took = run(b, 60, function() return #log.caught > 0 end)
		check(took ~= nil, `не догнал игрока у {p}, остановился в {b.pos}`)
	end
end
if want("brain") then -- укрытие
	local t = T("p", V3.new(6, 1, 20))
	local b, log = mk(V3.new(6, 1, -10), { t })
	b.state = "Chase" b.target = "p" b.lastSeen.p = -9
	t.hidden = true
	run(b, 12)
	check(#log.caught == 0 and log.states.Search, "нашёл спрятавшегося без причины")
	b:reset(V3.new(6, 1, -10), 0)
	b:dragOut("p", V3.new(6, 1, 18))
	run(b, 8)
	check(#log.caught == 1, "не вытащил того, кто прятался на глазах")
end
if want("brain") then -- слух
	local t = T("p", V3.new(-20, 1, 14))
	t.speed = 18
	local b, log = mk(V3.new(20, 1, 14), { t })
	b.look = V3.new(1, 0, 0) b.state = "Patrol"
	run(b, 1)
	check(log.states.Investigate or log.states.Chase, "не услышал бег")
	local t2 = T("p", V3.new(-20, 1, 14))
	t2.speed = 4 t2.crouch = true
	local b2, log2 = mk(V3.new(20, 1, 14), { t2 })
	b2.look = V3.new(1, 0, 0) b2.state = "Patrol"
	b2:update(0.05)
	check(not log2.states.Investigate, "услышал крадущегося")
end
if want("patrol") then -- долгий патруль: не застревает, не выходит за сетку, заходит в дом и в сад
	local t = T("p", V3.new(-34, 27, 5))
	t.hidden = true
	local zones, still, last = {}, 0, nil
	for seed = 1, 4 do
		local b = mk(V3.new(20, 0, 99), { t }, seed * 777)
		run(b, 400, function()
			local p = b.pos
			zones[p.Y > 24 and "чердак" or p.Y > 11 and "2 этаж" or (math.abs(p.X) < 36 and math.abs(p.Z) < 24) and "1 этаж" or p.Z > 44 and "лабиринт" or "двор"] = true
			still = (last and (last - p).Magnitude < 1e-3) and still + 1 or 0
			check(still < 60, `застрял в {p} ({b.state})`)
			if still >= 60 then return true end
			local id = nav:nearest(p)
			local off = nav:posOf(id) - p
			if V3.new(off.X, 0, off.Z).Magnitude > 3.7 then check(false, `вышел за сетку {p}`) return true end
			last = p
			return
		end)
	end
	local s = {}
	for z in zones do table.insert(s, z) end
	print("  посетил: " .. table.concat(s, ", "))
	check(#s == 5, "патруль посещает не все зоны")
end

local Rules = load("src/shared/Rules.luau")
if want("patrol") then -- мирная ночь: копает грядки, никого не трогает, даже если толкаться рядом
	local spots = {}
	for _, g in map.garden do table.insert(spots, V3.new(g[1], g[2], g[3])) end
	local t = T("p", spots[1] + V3.new(2, 0, 0))
	t.speed = 18
	local b, log = mk(spots[1], { t })
	b.cfg, b.deps.garden = Rules.monster(Config, 0), spots
	b:enrage()
	local far, places = 0, {}
	run(b, 300, function()
		b:hear(V3.new(0, 1, 0))
		far = math.max(far, (b.pos - V3.new(60, 0, -28)).Magnitude)
		if b.state == "Work" then
			check(b.look:Dot(V3.new(60, 0, -28) - b.pos) > 0, "копает спиной к грядкам")
			places[`{math.floor(b.pos.X)}:{math.floor(b.pos.Z)}`] = true
		end
		return
	end)
	local n = 0
	for _ in places do n += 1 end
	print(`  мирная ночь: грядок {n}, дальше всего от огорода {math.floor(far)} студов`)
	check(#log.caught == 0 and not log.states.Chase and not log.states.Investigate, "в мирную ночь погнался за игроком")
	check(n >= 4 and far < 45, "в мирную ночь не работает в огороде")
end
if want("brain") then -- ночи: чем дальше, тем опаснее, но от него всегда можно убежать
	local last
	for n = 1, 5 do
		local m = Rules.monster(Config, n)
		if last then
			for _, k in { "PatrolSpeed", "ChaseSpeed", "RageSpeed", "SightRange", "HearSprint", "HearWalk", "SearchTime", "LoseTime" } do
				check(m[k] > last[k], `ночь {n}: {k} не растёт`)
			end
			check(m.NoticeTime < last.NoticeTime, `ночь {n}: NoticeTime не уменьшается`)
			check(Config.Nights[n].Respawns <= Config.Nights[n - 1].Respawns, `ночь {n}: возрождений больше, чем раньше`)
		end
		check(math.max(m.RageSpeed, m.ChaseSpeed + m.ChasePerKey * Config.AngerSteps) < Config.SprintSpeed, `ночь {n}: быстрее бегущего игрока`)
		last = m
	end
	for k, v in Config.Monster do
		check(Rules.monster(Config, 3)[k] == v, "ночь 3 отличается от раздела Monster")
	end
end
if want("brain") then -- трудная ночь: проверяет укрытие, но сперва даёт шанс выскочить
	local at = V3.new(6, 1, 18)
	for _, leaves in { false, true } do
		local t = T("p", V3.new(6, 1, 20))
		t.hidden = true
		local spot = { pos = at, occupant = "p" }
		local b, log = mk(V3.new(6, 1, -10), { t })
		b.cfg = Rules.monster(Config, 5)
		b.cfg.HideCheck = 1
		b.deps.hides = function() return { spot } end
		b.lastPos = t.pos
		b:_startSearch()
		check(b.check ~= nil, "не пошёл проверять укрытие")
		local arrived
		run(b, 12, function(s)
			if not arrived and not b.path then
				arrived = s
				if leaves then spot.occupant = nil end
			end
			return #log.caught > 0
		end)
		check(#log.caught == (leaves and 0 or 1), leaves and "поймал в пустом укрытии" or "не проверил занятое укрытие")
	end
	for n = 1, 3 do
		check(Rules.monster(Config, n).HideCheck == 0, "лёгкая ночь не должна проверять укрытия")
	end
end
if want("brain") then -- трудная погоня с упреждением догоняет идущего по холлу и не ломается
	local t = T("p", V3.new(6, 1, 20))
	t.vel = V3.new(-10, 0, 0)
	local b, log = mk(V3.new(6, 1, -10), { t })
	b.cfg = Rules.monster(Config, 5)
	b.look = V3.new(0, 0, 1) b.state = "Patrol"
	run(b, 20, function() return #log.caught > 0 end)
	check(#log.caught == 1, "на пятой ночи не поймал игрока в холле")
end

if want("nav") then
	section("Ключи")
	local room = {}
	for _, s in map.spots do room[s.zone] = (room[s.zone] or 0) + 1 end
	local solo, soloTotal = Rules.keys(Config, "Solo", 1, room)
	print(`  соло: {soloTotal} (лабиринт {solo.Maze}, дом {solo.House}, двор {solo.Yard})`)
	check(soloTotal == 5, "в соло должно быть 5 ключей")
	local prev, prevLives = soloTotal, 0
	for n = 1, Config.Party.Max do
		local k, total = Rules.keys(Config, "Party", n, room)
		local lives = Rules.respawns(Config, 3, "Party", n)
		print(`  пати {n}: {total} (лабиринт {k.Maze}, дом {k.House}, двор {k.Yard}), возрождений на всех {lives}`)
		for z in solo do
			check(k[z] > solo[z], `пати {n}: в зоне {z} ключей не больше, чем в соло`)
			check(k[z] < room[z], `пати {n}: в зоне {z} мало мест`)
		end
		check(total >= prev and lives > prevLives - 1, `пати {n}: правила не растут`)
		prev, prevLives = total, lives
	end
	check(Rules.night("x") == 3 and Rules.night(99) == 5 and Rules.night(-4) == 0 and Rules.night(0 / 0) == 3, "неверная ночь не отсеивается")
	check(Rules.anger(Config, 5, 5) == 5 and Rules.anger(Config, 8, 8) == 5, "ярость зависит от числа ключей, а не от доли")
end
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then require("@lune/process").exit(1) end
