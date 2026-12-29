-- lune run tests/run.luau [nav|brain|life1..life5|patrol|corners1|corners2|corners3|prompts] — проверки карты, навигации и ИИ без Roblox Studio.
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
local Acts = load("src/shared/Acts.luau")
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
reach("калитка", V3.new(0, 0, 163), 2)
for _, g in map.garden do
	reach("грядка", V3.new(g[1], g[2], g[3]), 2.2)
end
for _, p in { V3.new(24, 1, 12), V3.new(-24, 1, 5), V3.new(24, 1, -17), V3.new(-20, 14, 14), V3.new(-22, 14, -14), V3.new(26, 14, 12), V3.new(22, 14, -14), V3.new(-20, 27, 5), V3.new(22, 27, 5), V3.new(-118, 0, 22), V3.new(116, 0, 16), V3.new(116, 0, -30),
	V3.new(-42, 1, 12), V3.new(-50, 1, -8), V3.new(44, 1, 12), V3.new(44, 1, -8), V3.new(0, 1, -30), V3.new(-50, 14, 6), V3.new(-50, 14, -9), V3.new(50, 14, 9), V3.new(44, 14, -9), V3.new(-50, 27, 2), V3.new(46, 27, 3),
	V3.new(-132, 0, -80), V3.new(-94, 0, -77), V3.new(0, 0, -76), V3.new(86, 0, -83), V3.new(48.5, 0, -80), V3.new(126, 0, -84) } do
	reach("комната", p, 3)
end
do
	local path = nav:findPath(V3.new(0, 0, 42), V3.new(0, 0, 146))
	local L = 0
	for i = 2, #path do L += (path[i].pos - path[i - 1].pos).Magnitude end
	print(string.format("  сквозь лабиринт: %.0f студов, клеток всего %d", L, #nav.cells))
	check(L > 140, "лабиринт слишком прямой")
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
		acts = Acts,
		posts = data.posts,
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
	for _, p in { V3.new(-20, 14, 14), V3.new(22, 14, -14), V3.new(-22, 27, 4), V3.new(22, 27, 5), V3.new(0, 7.5, -6), V3.new(118, 0, -30), V3.new(-50, 0, 130), V3.new(0, 0, 163), V3.new(-50, 1, 5), V3.new(12, 1, -40), V3.new(50, 14, 9), V3.new(-132, 0, -82), V3.new(126, 0, -84) } do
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
if want("brain") then -- разворот: ни шага спиной вперёд, в погоне поворачивается быстро
	for _, chase in { false, true } do
		local t = T("p", V3.new(6, 1, 20))
		local b, log = mk(V3.new(6, 1, -10), { t })
		b.look = V3.new(0, 0, -1)
		if chase then
			b.state, b.target, b.lastSeen.p, b.lastPos = "Chase", "p", 0, t.pos
		else
			b.deps.canSee = function() return false end
			b.state = "Patrol"
			b:_go(t.pos)
		end
		local back, first, was = 0, nil, b.pos
		run(b, 3, function(s)
			local d = b.pos - was
			was = b.pos
			local flat = V3.new(d.X, 0, d.Z)
			if flat.Magnitude > 0.01 then
				first = first or s
				if flat.Unit:Dot(b.look) < 0.3 then back += 1 end
			end
			return
		end)
		print(string.format("  разворот на 180° (%s): %.2f с, шагов спиной %d", chase and "погоня" or "обход", first or -1, back))
		check(first and first < (chase and 0.35 or 1) and back == 0, "пятится или слишком долго поворачивается")
	end
end
if want("brain") then -- слух
	local t = T("p", V3.new(-14, 1, 14))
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
			still = (last and (last - p).Magnitude < 1e-3 and not b.act) and still + 1 or 0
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
if want("brain") then -- до каждого дела можно дойти, и перед ним не стена
	for _, p in data.posts do
		local pos = V3.new(p[3], p[4], p[5])
		local at = nav:posOf(nav:nearest(pos))
		check(math.abs(at.Y - p[4]) < 1.1 and V3.new(at.X - pos.X, 0, at.Z - pos.Z).Magnitude < 2, `дело {p[1]} {p[2]}: клетка далеко от {pos}`)
		check(nav:findPath(V3.new(0, 1, 19), pos) ~= nil, `дело {p[1]} {p[2]}: нет пути`)
		check(Acts.Time[p[2]] ~= nil, "неизвестное занятие " .. p[2])
	end
	print(`  дел на карте: {#data.posts}`)
end
do -- живёт своей жизнью: занят делами, обходит весь сад, дела сменяются
	local OLD = { 0.35, 0.5, 0.6, 0.7, 0.8 } -- как было до того, как у него появились дела
	for night = 1, 5 do
		if not want("life" .. night) then
			continue
		end
		local before
		do
			local t = T("p", V3.new(-34, 27, 5))
			t.hidden = true
			local n, k = 0, 0
			for seed = 1, 8 do -- карта большая: по трём прогонам среднее ещё гуляет
				local b = mk(V3.new(20, 0, 99), { t }, seed * 991 + night)
				b.cfg = Rules.monster(Config, night)
				b.cfg.Routine, b.cfg.NearBias, b.deps.acts = 0, OLD[night], nil
				run(b, 600, function()
					n += 1
					if (b.pos - t.pos).Magnitude < 60 then k += 1 end
					return
				end)
			end
			before = k / n
		end
		local t = T("p", V3.new(-34, 27, 5))
		t.hidden = true
		local busy, total, names, areas, close = 0, 0, {}, {}, 0
		for seed = 1, 8 do
			local b = mk(V3.new(20, 0, 99), { t }, seed * 991 + night)
			b.cfg = Rules.monster(Config, night)
			b.deps.canSee = function() return false end
			run(b, 600, function()
				total += 1
				if b.act and b.act.ready then busy += 1 names[b.act.name] = (names[b.act.name] or 0) + 1 / 20 end
				if b.round then areas[b.round.area.name] = true end
				if (b.pos - t.pos).Magnitude < 60 then close += 1 end
				return
			end)
		end
		local n, a = {}, 0
		for k, v in names do table.insert(n, string.format("%s %.0f%%", k, v * 2000 / total)) end
		for _ in areas do a += 1 end
		table.sort(n)
		print(string.format("  ночь %d: занят %.0f%% времени, рядом с игроком %.0f%% (было %.0f%%), частей сада %d (%s)", night, busy / total * 100, close / total * 100, before * 100, a, table.concat(n, ", ")))
		check(busy / total > 0.12 and busy / total < 0.6, "слишком много или слишком мало занятий")
		check(a >= (night <= 3 and 6 or 4), "обходит не весь сад") -- в трудные ночи он больше охотится
		check(close / total < before, "крутится вокруг игрока не меньше, чем раньше")
	end
end
if want("brain") then -- потерял игрока: доходит, осматривает комнату, может постоять у шкафа, но не открывает
	local seen = {}
	local worst = 0
	for seed = 1, 60 do
		local t = T("p", V3.new(6, 1, 20))
		t.hidden = true
		local spot = { pos = V3.new(6, 1, 18), face = V3.new(6, 4, 21), occupant = "p" }
		local b, log = mk(V3.new(6, 1, -10), { t }, seed * 131)
		b.deps.hides = function() return { spot } end
		b.lastPos, b.lastVel, b.state, b.target = V3.new(4, 1, 14), V3.new(0, 0, 10), "Chase", "p"
		local was, order = "", {}
		run(b, 40, function(s)
			if b.pose ~= was then
				was = b.pose
				if was == "Inspect" or was == "Loom" then table.insert(order, was) seen[was] = (seen[was] or 0) + 1 end
				if was == "Loom" then check(b.look:Dot(V3.new(0, 0, 1)) > 0.8, "стоит к шкафу боком") end
			end
			if was == "Inspect" and #order == 1 then worst = math.max(worst, s) end
			return #log.caught > 0
		end)
		check(#log.caught == 0, "вытащил из шкафа, хотя не должен был")
		if order[1] then check(order[1] == "Inspect", "подошёл к шкафу, не осмотревшись") end
	end
	print(`  из 60 потерь: осмотров {seen.Inspect or 0}, стоял у шкафа {seen.Loom or 0}`)
	check((seen.Inspect or 0) > 40 and (seen.Loom or 0) >= 10, "редко осматривает комнату")
end
if want("brain") then -- норы: далеко от всех — вылезает рядом, но не в упор и не на глазах; засыпанные не трогает
	local Places = load("src/shared/Places.luau")
	local holes = {}
	for _, q in Places.Burrows do
		local p = V3.new(q[1], 0, q[2])
		local at = nav:posOf(nav:nearest(p))
		check((at - p).Magnitude < 2.5 and nav:findPath(V3.new(0, 1, 19), p) ~= nil, `нора {p}: не выйти`)
		table.insert(holes, p)
	end
	local t = T("p", V3.new(-110, 0, -10))
	local function dig(list, seed)
		local b, log = mk(V3.new(120, 0, -85), { t }, seed)
		b:reset(V3.new(120, 0, -85), 0)
		b.cfg = table.clone(b.cfg)
		b.cfg.BurrowAfter, b.nextBurrow = 4, 0 -- пока не дошёл сам
		b.deps.canSee = function(p, q) return q.Y > 2.9 and canSee(p, q) or false end
		b.deps.burrows = function() return list end
		local out
		b.deps.onBurrow = function(_, to) out = to end
		run(b, 45, function() return out ~= nil end)
		return b, log, out
	end
	for seed = 1, 12 do
		local b, _, out = dig(holes, seed * 77)
		check(out ~= nil, "далеко от игрока, а норой не пользуется")
		if out then
			local d = (out - t.pos).Magnitude
			check(d > b.cfg.BurrowNear and d < b.cfg.BurrowFar, `вылез не там: {d}`)
			local from = b.pos
			run(b, b.cfg.BurrowTime - 0.2, function() return check(b.pose == "Rise" and (b.pos - from).Magnitude < 0.1, "идёт, ещё не вылезя") end)
			run(b, 4)
			check((b.pos - from).Magnitude > 2, "вылез и стоит")
		end
	end
	local _, _, none = dig({}, 5)
	check(none == nil, "вылез из засыпанной норы")
	-- отвлечение: идёт на шум и доходит; погоню не бросает
	local b = mk(V3.new(20, 0, 34), { T("p", V3.new(500, 0, 500)) })
	b:reset(V3.new(20, 0, 34), 0)
	run(b, 1)
	local bell = V3.new(-135, 0, -78)
	check(b:lure(bell), "не слышит колокол")
	check(run(b, 60, function() return (b.pos - bell).Magnitude < 9 end) ~= nil, "на колокол не пришёл")
	b.state = "Chase"
	check(not b:lure(V3.new(0, 0, 34)) and b.state == "Chase", "шум снял погоню")
	-- вспышка: стоит, не ловит и не видит; потом ищет; второй раз подряд не действует, кроме как из рук
	local near = T("p", V3.new(6, 1, 12))
	local c, log = mk(V3.new(6, 1, 8), { near })
	c:reset(V3.new(6, 1, 8), 0)
	c.state = "Patrol"
	check(c:stun(3), "вспышка не ослепила")
	check(not c:lure(bell), "ослеплённый идёт на шум")
	run(c, 2.8, function() return check(c.pose == "Stun" and #log.caught == 0, "ослеплённый ловит") end)
	run(c, 0.4)
	check(not c:stun(3), "ослепили дважды подряд")
	check(run(c, 20, function() return #log.caught > 0 end) ~= nil, "после вспышки не ловит того, кто стоит рядом")
	check(c:stun(3, true) and c.state ~= "Idle", "вспышка из рук не сработала")
end
if want("brain") then -- занятие прерывается, как только он вас увидел; взгляд идёт за головой
	local t = T("p", V3.new(6, 1, 20))
	local b = mk(V3.new(6, 1, 0), { t })
	b.state, b.look = "Patrol", V3.new(0, 0, 1)
	b:_start("Twirl")
	run(b, 3)
	check(b.state ~= "Patrol" and b.act == nil, "не бросил занятие, увидев игрока")
	local side = T("p", V3.new(6, 1, 0) + V3.new(14, 0, -5))
	local c = mk(V3.new(6, 1, 0), { side })
	c.deps.canSee = function() return true end
	c.state, c.look = "Search", V3.new(0, 0, 1)
	check(not c:sees(side), "видит спиной")
	c:_start("Inspect")
	c.act.t = 1.2
	check(c:sees(side), "голова повёрнута к игроку, а он его не видит")
	c.act.t = 3.4
	check(not c:sees(side), "голова отвёрнута, а он видит")
end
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
		far = math.max(far, (b.pos - V3.new(88, 0, -28)).Magnitude)
		if b.state == "Work" then
			check(b.look:Dot(V3.new(88, 0, -28) - b.pos) > 0, "копает спиной к грядкам")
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
	check(soloTotal == 6, "в соло должно быть 6 ключей")
	check(solo.Maze < solo.Yard and solo.Yard < solo.House, "больше всего ключей должно быть в доме, меньше всего в лабиринте")
	local prev, prevLives = soloTotal, 0
	for n = 1, Config.Party.Max do
		local k, total = Rules.keys(Config, "Party", n, room)
		local lives = Rules.respawns(Config, 3, "Party", n)
		print(`  пати {n}: {total} (лабиринт {k.Maze}, дом {k.House}, двор {k.Yard}), возрождений на всех {lives}`)
		check(k.Maze < k.Yard and k.Yard < k.House, `пати {n}: ключи не там`)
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

-- всё, обо что можно удариться, вместе со стеклом: сквозь это нельзя дотянуться
local walls = {}
for _, p in map.parts do
	if p.col and not p.prop and not p.door then
		local cf = roblox.CFrame.new(table.unpack(p.cf))
		local s = V3.new(p.s[1], p.s[2], p.s[3]) / 2
		table.insert(walls, { inv = cf:Inverse(), cf = cf, h = s, c = cf.Position, r = s.Magnitude, n = p.n })
	end
end
local function hitAt(a, b) -- доля пути до первой преграды или nil
	local d = b - a
	local L2 = d:Dot(d)
	local best
	for _, s in walls do
		local t = math.clamp((s.c - a):Dot(d) / math.max(L2, 1e-6), 0, 1)
		if (a + d * t - s.c).Magnitude < s.r then
			local o, v = s.inv * a, s.inv * b
			v -= o
			local lo, hi = 0, 1
			for _, ax in { "X", "Y", "Z" } do
				if math.abs(v[ax]) < 1e-6 then
					if math.abs(o[ax]) > s.h[ax] then lo, hi = 1, 0 end
				else
					local t1, t2 = (-s.h[ax] - o[ax]) / v[ax], (s.h[ax] - o[ax]) / v[ax]
					lo, hi = math.max(lo, math.min(t1, t2)), math.min(hi, math.max(t1, t2))
				end
			end
			if lo < hi and lo > 0 and (not best or lo < best) then best = lo end
		end
	end
	return best
end
local function touch(a, b)
	local t = hitAt(a, b)
	return t == nil or (b - a).Magnitude * (1 - t) < 0.35
end

-- где может стоять игрок: сетка 0.5 студа, тело радиусом 1
local G = 0.5
local function standing(layer)
	local d = data
	local nx, nz = d.nx * d.cell / G, d.nz * d.cell / G
	local blocked, seen, list, ground = {}, {}, {}, {}
	local function floorAt(x, z) return nav:heightAt(layer, x, z) end
	for _, w in walls do
		local ex, ey, ez = 0, 0, 0
		local r, u, b = w.cf.RightVector, w.cf.UpVector, w.cf.LookVector
		ex = math.abs(r.X) * w.h.X + math.abs(u.X) * w.h.Y + math.abs(b.X) * w.h.Z
		ey = math.abs(r.Y) * w.h.X + math.abs(u.Y) * w.h.Y + math.abs(b.Y) * w.h.Z
		ez = math.abs(r.Z) * w.h.X + math.abs(u.Z) * w.h.Y + math.abs(b.Z) * w.h.Z
		local f = data.floors[layer]
		if w.n ~= "Ramp" and w.c.Y + ey > f - 0.5 and w.c.Y + ey < f + 3.3 then -- есть на чём стоять
			for j = math.max(0, (w.c.Z - ez - d.z0) // G), math.min(nz - 1, (w.c.Z + ez - d.z0) // G) do
				for i = math.max(0, (w.c.X - ex - d.x0) // G), math.min(nx - 1, (w.c.X + ex - d.x0) // G) do
					ground[j * nx + i] = true
				end
			end
		end
		if w.c.Y + ey > f + 1.5 and w.c.Y - ey < f + 6 and not (ex > 90 and ez > 90) then
			for j = math.max(0, (w.c.Z - ez - 1 - d.z0) // G), math.min(nz - 1, (w.c.Z + ez + 1 - d.z0) // G) do
				for i = math.max(0, (w.c.X - ex - 1 - d.x0) // G), math.min(nx - 1, (w.c.X + ex + 1 - d.x0) // G) do
					local x, z = d.x0 + (i + 0.5) * G, d.z0 + (j + 0.5) * G
					local fl = floorAt(x, z)
					if w.c.Y + ey > fl + 2.2 and w.c.Y - ey < fl + 4.8 then
						local o = w.inv * V3.new(x, math.clamp(w.c.Y, fl + 2.2, fl + 4.8), z)
						local dx, dy, dz = math.max(0, math.abs(o.X) - w.h.X), math.max(0, math.abs(o.Y) - w.h.Y), math.max(0, math.abs(o.Z) - w.h.Z)
						if dx * dx + dy * dy + dz * dz < 1 then blocked[j * nx + i] = true end
					end
				end
			end
		end
	end
	local queue, head = {}, 1
	local function push(i, j)
		local k = j * nx + i
		if i >= 0 and j >= 0 and i < nx and j < nz and not blocked[k] and not seen[k] and (layer == 1 or ground[k]) then
			seen[k] = true
			table.insert(queue, k)
		end
	end
	for _, id in nav.cells do -- всё, что связано хотя бы с одной клеткой Садовника
		if id // nav.n + 1 == layer then
			local p = nav:posOf(id)
			push((p.X - d.x0) // G, (p.Z - d.z0) // G)
		end
	end
	while head <= #queue do
		local k = queue[head]
		head += 1
		local i, j = k % nx, k // nx
		local x, z = d.x0 + (i + 0.5) * G, d.z0 + (j + 0.5) * G
		table.insert(list, V3.new(x, floorAt(x, z), z))
		push(i + 1, j) push(i - 1, j) push(i, j + 1) push(i, j - 1)
	end
	return list
end
for layer = 1, 3 do
	if want("corners" .. layer) then
		section("Углы, этаж " .. layer)
		local list = standing(layer)
		-- самые далёкие от сетки места плюс случайные
		local spots, pick = {}, {}
		for _, p in list do
			local id = nav:nearest(p)
			local q = nav:posOf(id)
			local off = V3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude
			if off > 2.4 then table.insert(spots, { p = p, off = off }) end
		end
		table.sort(spots, function(a, b) return a.off > b.off end)
		for _, s in spots do
			local ok = true
			for _, q in pick do if (q - s.p).Magnitude < 2.5 then ok = false break end end
			if ok then table.insert(pick, s.p) end
		end
		local far = #pick
		math.randomseed(7)
		for _ = 1, 150 do table.insert(pick, list[math.random(#list)]) end
		local bad = 0
		for n, p in pick do
			-- гнался за игроком и видел, куда тот зашёл
			local from
			for _ = 1, 400 do
				local q = nav:randomCell(math.random)
				local L = (q - p).Magnitude
				if L > 6 and L < 26 and math.abs(q.Y - p.Y) < 3 and touch(q + V3.new(0, 7, 0), p + V3.new(0, 4.3, 0)) then
					-- не через окно: оттуда он честно теряет игрока, пока обходит дом
					local way, len = nav:findPath(q, p), 0
					for k = 2, way and #way or 0 do len += (way[k].pos - way[k - 1].pos).Magnitude end
					if way and len < 45 then from = q break end
				end
			end
			if from then
				local t = T("p", p)
				local b, log = mk(from, { t }, n + 1)
				b.deps.canTouch = touch
				b.state, b.target, b.lastSeen.p, b.lastPos = "Chase", "p", 0, p
				run(b, 25, function() return #log.caught > 0 end)
				if #log.caught == 0 then
					bad += 1
					print(string.format("  не достаёт: x %.1f y %.1f z %.1f", p.X, p.Y, p.Z), nav:posOf(nav:nearest(p)))
				end
			end
		end
		print(`  мест проверено {#pick}, из них вне сетки {far}`)
		check(bad == 0, `игрок в безопасности в {bad} местах`)
	end
end
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then require("@lune/process").exit(1) end
