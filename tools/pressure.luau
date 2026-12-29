-- lune run tools/pressure.luau ночь [папка_репозитория] — насколько Садовник опасен: сколько встреч за 10 минут
-- у одинакового «игрока», который ходит за ключами. Нужна готовая build/map.json (её пишет build_map).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local args = require("@lune/process").args
local night, root = tonumber(args[1]) or 3, (args[2] or ".") .. "/"
local V3 = roblox.Vector3
local function load(path)
	return luau.load(luau.compile(fs.readFile(root .. path)), { debugName = path, environment = { Vector3 = V3, CFrame = roblox.CFrame }, injectGlobals = true })()
end
local Nav, Brain, Acts, Rules = load("src/shared/Nav.luau"), load("src/server/MonsterBrain.luau"), load("src/shared/Acts.luau"), load("src/shared/Rules.luau")
local Config, data = load("src/shared/Config.luau"), load("src/shared/NavData.luau")
local map = serde.decode("json", fs.readFile(root .. "build/map.json"))
local nav = Nav.new(data)
local Places = fs.isFile(root .. "src/shared/Places.luau") and load("src/shared/Places.luau") or {}

local C, cells, stamp = 8, {}, 0
for _, p in map.parts do
	if p.col and not p.door and not p.prop and p.t < 0.6 then
		local cf, h = roblox.CFrame.new(table.unpack(p.cf)), V3.new(p.s[1], p.s[2], p.s[3]) / 2
		local r, u, b = cf.RightVector, cf.UpVector, cf.LookVector
		local ex = math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(b.X) * h.Z
		local ez = math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(b.Z) * h.Z
		local e = { inv = cf:Inverse(), h = h, seen = 0 }
		for i = (cf.X - ex) // C, (cf.X + ex) // C do
			for j = (cf.Z - ez) // C, (cf.Z + ez) // C do
				local k = i * 1000 + j
				cells[k] = cells[k] or {}
				table.insert(cells[k], e)
			end
		end
	end
end
local AX = { "X", "Y", "Z" }
local function canSee(from, to)
	stamp += 1
	local d = to - from
	local n = math.max(1, math.ceil(math.max(math.abs(d.X), math.abs(d.Z)) / 4)) -- шаг меньше клетки: углы не пропускаем
	local last
	for s = 0, n do
		local q = from + d * (s / n)
		local k = (q.X // C) * 1000 + q.Z // C
		if k ~= last then
			last = k
			for _, e in cells[k] or {} do
				if e.seen ~= stamp then
					e.seen = stamp
					local o, v = e.inv * from, e.inv * to
					v -= o
					local lo, hi = 0, 1
					for _, ax in AX do
						if math.abs(v[ax]) < 1e-6 then
							if math.abs(o[ax]) > e.h[ax] then hi = -1 end
						else
							local a, b = (-e.h[ax] - o[ax]) / v[ax], (e.h[ax] - o[ax]) / v[ax]
							lo, hi = math.max(lo, math.min(a, b)), math.min(hi, math.max(a, b))
						end
					end
					if lo < hi then return false end
				end
			end
		end
	end
	return true
end

local MIN, SEEDS = 10, 20
local holes, open = {}, {}
for _, q in Places.Burrows or {} do table.insert(holes, V3.new(q[1], 0, q[2])) end
local near, total, meets, caught, digs, gap, gaps = 0, 0, 0, 0, 0, 0, {}
for seed = 1, SEEDS do
	local r = seed * 7919 + night
	local function rng() r = (r * 16807) % 2147483647 return r / 2147483647 end
	local t = { id = "p", pos = V3.new(0, 1, 19), speed = 0, crouch = false, hidden = false, immune = false, vel = V3.zero }
	local keys = {}
	local list = table.clone(map.spots)
	for i = #list, 2, -1 do local j = math.floor(rng() * i) + 1 list[i], list[j] = list[j], list[i] end
	local b = Brain.new({
		nav = nav, rng = rng, targets = function() return { t } end, canSee = canSee, acts = Acts, posts = data.posts,
		onCatch = function() caught += 1 end, onState = function() end,
		keySpots = function() return keys end,
		burrows = function() return open end,
		onBurrow = function() digs += 1 end,
	}, Rules.monster(Config, night), V3.new(map.garden[1][1], 0, 100))
	b:reset(V3.new(0, 0, 100), Config.Nights[night].Grace)
	if Places.spread then
		table.clear(open)
		for _, i in Places.spread(holes, Rules.monster(Config, night).Burrows or #holes, rng) do table.insert(open, holes[i]) end
	end
	local path, at, wait, hide, goal, met = nil, 1, 0, 0, 1, 0
	for i = 1, MIN * 60 * 20 do
		local dt = 0.05
		b:update(dt)
		total += 1
		local d = (b.pos - t.pos).Magnitude
		if d < 45 then near += 1 end
		gap += dt
		if (b.state == "Chase" or #b.deps.targets() > 0 and d < 14) and hide <= 0 and i / 20 - met > 14 then -- встреча
			met = i / 20
			meets += 1
			table.insert(gaps, gap)
			gap = 0
			hide = 14
		end
		if hide > 0 then -- оторвался и отсиживается
			hide -= dt
			t.hidden = hide < 11.5
			t.speed = t.hidden and 0 or 18
			if hide <= 0 then t.hidden = false end
		elseif wait > 0 then
			wait -= dt
			t.speed = 0
		else
			if not path then
				local s = list[goal]
				goal = goal % #list + 1
				path, at = nav:findPath(t.pos, V3.new(s.x, s.y - 3 < 1 and 0 or s.y - 3, s.z)), 1
			end
			t.speed = (i // 200) % 6 == 0 and 18 or 10 -- шестую часть пути бежит
			local left = t.speed * dt
			while path and left > 0 do
				local w = path[at]
				if not w then path, wait = nil, 6 break end
				local v = w.pos - t.pos
				if v.Magnitude <= left then t.pos, at, left = w.pos, at + 1, left - v.Magnitude else t.pos, t.vel, left = t.pos + v.Unit * left, v.Unit * t.speed, 0 end
			end
		end
	end
end
table.sort(gaps)
print(string.format("ночь %d: встреч за 10 минут %.1f, рядом (45 студов) %.0f%% времени, поимок %d, обычный перерыв %.0f с, самый долгий %.0f с, вылазок из нор %.1f", night, meets / SEEDS, near / total * 100, caught, gaps[math.max(1, #gaps // 2)] or 0, gaps[#gaps] or 0, digs / SEEDS))
