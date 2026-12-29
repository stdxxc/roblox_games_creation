-- Расставляет модели набора (tools/blender/kit.py) по карте: чем заменить старые детали и что добавить.
-- Вызывает tools/build_map.luau. Пишет src/shared/DecorData.luau (для игры) и build/decor.json (для проверок и рендера).
local roblox, fs, serde = require("@lune/roblox"), require("@lune/fs"), require("@lune/serde")
local V3, CFrame, Color3, M = roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum.Material
local rad, abs, floor, max, min = math.rad, math.abs, math.floor, math.max, math.min
local function V(x, y, z) return V3.new(x, y, z) end
local function turn(deg) return CFrame.Angles(0, rad(deg), 0) end

return function(g)
	local all, C, vary, pick, rr, rnd = g.all, g.C, g.vary, g.pick, g.rr, g.rnd
	local keep = g.seed(90210)
	local kit = serde.decode("json", fs.readFile("tools/blender/kit.json"))
	local items, hidden, solids = {}, {}, {}
	-- shadow: отбрасывает тень луны; small: мелочь, на телефоне ставится через одну
	local function put(mesh, cf, color, mat, sx, sy, sz, o)
		assert(kit[mesh], "нет модели " .. mesh)
		o = o or {}
		table.insert(items, { mesh = mesh, cf = cf, s = V(sx or 1, sy or sx or 1, sz or sx or 1), c = color, mat = mat, shadow = o.shadow ~= false, small = o.small or false, solid = o.solid or false })
	end
	local function drop(e)
		assert(not e.light and not e.o.ghost and not e.dropped, "эту деталь прятать нельзя")
		e.dropped = true
		table.insert(hidden, e)
	end
	local function solid(cf, size)
		table.insert(solids, { cf = cf, size = size })
		table.insert(all, { p = nil, size = size, cf = cf, color = Color3.new(), mat = M.SmoothPlastic, o = { t = 1, name = "Solid" }, extra = true })
	end

	local low = {} -- всё, что стоит на земле: сюда новое не ставим
	for _, e in all do
		local n = e.o.name
		local y = e.cf.Y - e.size.Magnitude / 2
		if n ~= "Ground" and n ~= "Puddle" and not e.o.ghost and n ~= "Barrier" and n ~= "MoonPatch" and y < 3 and e.cf.Z > -300 and not (e.p.Parent and e.p.Parent.Name == "BakedShadows") then
			table.insert(low, e)
		end
	end
	local function busy(x, z, r)
		if g.inHouse(x, z, 2 + r) then
			return true
		end
		for _, e in low do
			local d = e.cf.Position
			if (d.X - x) ^ 2 + (d.Z - z) ^ 2 < (e.size.Magnitude / 2 + r) ^ 2 then
				local q = e.cf:Inverse() * V(x, 1, z)
				if abs(q.X) < e.size.X / 2 + r and abs(q.Y) < e.size.Y / 2 + r and abs(q.Z) < e.size.Z / 2 + r then
					return true
				end
			end
		end
		return false
	end

	---------------------------------------------------------------- замены
	local KNOB = Color3.fromRGB(122, 98, 54)
	local swap = {
		Table = function(j, a)
			put("TableTop", j.cf * CFrame.new(0, j.h - 0.35, 0), a[1].color, M.Wood, j.w, 1, j.d)
			for _, x in { -1, 1 } do
				for _, z in { -1, 1 } do
					put("Leg", j.cf * CFrame.new(x * (j.w / 2 - 0.4), 0, z * (j.d / 2 - 0.4)), a[2].color, M.Wood, 1, j.h - 0.35, 1)
				end
			end
		end,
		Chair = function(j, a) put("Chair", j.cf, a[1].color, M.Wood) end,
		Shelf = function(j, a, keepPart)
			put("Cornice", j.cf * CFrame.new(0, j.h - 0.42, 0), a[1].color, M.Wood, j.w + 0.1, 1, 1.86)
			for _, e in a do
				if e.mat == M.Fabric then
					put("Books", e.cf * CFrame.new(0, -e.size.Y / 2, 0) * turn(rnd() < 0.5 and 180 or 0), e.color, M.Fabric, e.size.X, e.size.Y, e.size.Z, { shadow = false })
				else
					keepPart[e] = true
				end
			end
		end,
		Crate = function(j, a) put("Crate", j.cf, a[1].color, M.Wood, j.s) end,
		Closet = function(j, a)
			put("Wardrobe", j.cf, a[1].color, M.Wood)
			for i, s in { -1, 1 } do
				put("Door", j.cf * CFrame.new(s * 1.1, 0.75, -1.47), a[i == 1 and 3 or 11].color, M.Wood)
				put("Knob", j.cf * CFrame.new(s * 0.25, 3.9, -1.6), KNOB, M.CorrodedMetal, 1, 1, 1, { shadow = false })
			end
		end,
		Bed = function(j, a, keepPart)
			keepPart[a[1]] = true -- доска под матрасом: на неё смотрят снизу
			local cf = j.cf * turn(j.hs == 1 and 0 or 180)
			put("BedFrame", cf, a[5].color, M.Wood, 1, 1, j.w)
			put("Mattress", cf * CFrame.new(0, 2.25, 0), a[2].color, M.Fabric, 1, 1, j.w - 0.55)
			put("Blanket", cf * CFrame.new(-1.5, 3.02, 0), a[3].color, M.Fabric, 1, 1, j.w - 0.3)
			local n = j.w > 6 and 2 or 1
			for i = 1, n do
				local w = (j.w - 1.2) / n
				put("Pillow", cf * CFrame.new(3.3, 3.0, (i - (n + 1) / 2) * w) * CFrame.Angles(0, rr(-0.08, 0.08), 0), a[4].color, M.Fabric, 1, 1, w - 0.1)
			end
		end,
		Barrel = function(j, a)
			local cf = j.cf * turn(rr(0, 360))
			put("Barrel", cf, a[1].color, M.WoodPlanks, j.d, 1, j.d)
			put("Hoops", cf, a[2].color, M.CorrodedMetal, j.d, 1, j.d, { shadow = false })
		end,
		Clock = function(j, a) put("Clock", j.cf, a[1].color, M.Wood) end,
		Sofa = function(j, a)
			if j.w > 5 then
				put("Sofa", j.cf, a[1].color, M.Fabric)
			else
				put("Armchair", j.cf, a[1].color, M.Fabric, j.w / 3.75)
			end
		end,
		Piano = function(j, a) put("Piano", j.cf, a[1].color, M.Wood, 1, 0.975, 1) end,
		Bath = function(j, a)
			put("Bath", j.cf, a[1].color, M.Marble)
			put("Water", j.cf * CFrame.new(0, 2.42, 0), a[2].color, M.SmoothPlastic, 1, 1, 1, { shadow = false })
		end,
		Sheet = function(j, a) put("Sheet", j.cf, a[1].color, M.Fabric) end,
		Basin = function(j, a) put("Basin", j.cf, a[1].color, M.Slate) end,
		Plinth = function(j, a) put("Plinth", j.cf, a[1].color, M.Slate) end,
		Angel = function(j, a) put("Angel", j.cf, a[1].color, M.Slate, 1.05) end,
		Pedestal = function(j, a) put("Pedestal", j.cf * turn(rr(-6, 6)), a[1].color, M.Slate) end,
		Bush = function(j, a) put("Bush", j.cf * CFrame.new(0, 0, 0.1), a[#a].color, M.LeafyGrass) end,
		Tree = function(j, a)
			local s = j.h / 10
			put(rnd() < 0.5 and "Tree1" or "Tree2", j.cf * turn(rr(0, 360)) * CFrame.new(0, -0.2, 0), a[1].color, M.Wood, s)
		end,
		Pine = function(j, a)
			local s = j.h / 10
			put(rnd() < 0.5 and "Pine1" or "Pine2", j.cf * turn(rr(0, 360)), a[1].color, M.LeafyGrass, s * rr(0.9, 1.05), s, s * rr(0.9, 1.05), { shadow = false })
		end,
		Cabbage = function(j, a) put("Cabbage", j.cf * turn(rr(0, 360)), a[1].color, M.LeafyGrass, rr(0.85, 1.1), nil, nil, { shadow = false }) end,
		Pumpkin = function(j, a) put("Pumpkin", j.cf * turn(rr(0, 360)), a[1].color, M.Slate, j.s * 1.08) end,
		Pot = function(j, a) put("Pot", j.cf, a[1].color, M.Slate, 1.05, 1.05, 1.05, { shadow = false }) end,
		Plant = function(j, a) put("Plant", j.cf * turn(rr(0, 360)), a[1].color, M.LeafyGrass, 1, a[1].size.Y * 0.75, 1, { shadow = false }) end,
		Cross = function(j, a) put("Grave2", j.cf * turn(180), a[1].color, M.Slate) end,
		Grave = function(j, a) put("Grave1", j.cf * CFrame.new(0, -0.15, 0) * turn(180), a[1].color, M.Slate, 1, j.h + 0.85, 1) end,
		Tomb = function(j, a)
			put("TombBox", j.cf * turn(90), a[1].color, M.Marble)
			put("TombLid", j.cf * CFrame.new(0.9, 2.62, 0.4) * CFrame.Angles(0, 0.2, 0) * turn(90), a[2].color, M.Marble)
		end,
		Cap = function(j, a) put("WallCap", j.cf, a[1].color, M.Slate) end,
	}
	for _, j in g.jobs do
		local a, stay = {}, {}
		for i = j.from, j.to do
			table.insert(a, all[i])
		end
		swap[j.kind](j, a, stay)
		for _, e in a do
			if not stay[e] then
				drop(e)
			end
		end
	end
	-- живая изгородь: стена целиком из кусков по 10 стадов
	for _, w in g.hedges do
		local e = nil
		for _, q in all do
			if q.p == w.part then
				e = q
				break
			end
		end
		local L, along = max(w.x1 - w.x0, w.z1 - w.z0), w.long == "x"
		local n = max(1, floor(L / 10 + 0.5))
		local top = w.part.Size.Y
		for k = 1, n do
			local at = (k - 0.5) * L / n
			local cf = CFrame.new(along and w.x0 + at or (w.x0 + w.x1) / 2, 0, along and (w.z0 + w.z1) / 2 or w.z0 + at) * turn((along and 0 or 90) + (rnd() < 0.5 and 180 or 0))
			put("Hedge" .. (floor(rnd() * 3) + 1), cf, vary(e.color, 0.06), M.LeafyGrass, L / n / 10, top / 11, 1)
		end
		drop({ o = {}, cf = w.part.CFrame, size = w.part.Size, wall = true })
	end
	for _, e in all do
		if e.o.name == "Leaves" then
			if rnd() < 0.42 then
				put("Clump", CFrame.new(e.cf.X, e.cf.Y - 1, e.cf.Z) * turn(rr(0, 360)), e.color, M.LeafyGrass, e.size.X / 2, rr(0.8, 1.15), e.size.Z / 2, { shadow = false, small = true })
			end
			drop(e)
		end
	end

	---------------------------------------------------------------- новое снаружи
	local GRASS, FERN, STONE = Color3.fromRGB(52, 62, 38), Color3.fromRGB(42, 60, 36), C.stone
	local function tuft(x, z, s)
		put("Tuft", CFrame.new(x, 0, z) * turn(rr(0, 360)), vary(GRASS, 0.2), M.Fabric, s, s * rr(0.8, 1.3), s, { shadow = false, small = true })
	end
	local function near(list, x, z, d)
		for _, q in list do
			if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < d * d then
				return true
			end
		end
		return false
	end
	-- трава и грибы у подножия изгороди
	for _, w in g.hedges do
		local L, along = max(w.x1 - w.x0, w.z1 - w.z0), w.long == "x"
		for _ = 1, floor(L / 4.4) do
			local t, side = rr(0.5, L - 0.5), rnd() < 0.5 and -1 or 1
			local x = along and w.x0 + t or (w.x0 + w.x1) / 2 + side * rr(1.45, 1.8)
			local z = along and (w.z0 + w.z1) / 2 + side * rr(1.45, 1.8) or w.z0 + t
			if not busy(x, z, 0.2) then
				if rnd() < 0.09 then
					put("Mushrooms", CFrame.new(x, 0, z) * turn(rr(0, 360)), vary(Color3.fromRGB(116, 96, 78), 0.2), M.SmoothPlastic, rr(0.6, 1), nil, nil, { shadow = false, small = true })
				else
					tuft(x, z, rr(0.9, 1.4))
				end
			end
		end
	end
	-- двор: трава кучками, папоротник, камни
	local placed, tries = {}, 0
	local function yard()
		return rr(3 - g.WX, g.WX - 3), rr(g.WZ0 + 2, g.WZ1 - 2)
	end
	while #placed < 150 and tries < 6000 do
		tries += 1
		local x, z = yard()
		if not busy(x, z, 1.1) and not near(placed, x, z, 5) then
			table.insert(placed, { x, z })
			local kind = rnd()
			if kind < 0.2 then
				put("Fern", CFrame.new(x, 0, z) * turn(rr(0, 360)), vary(FERN, 0.2), M.Fabric, rr(0.9, 1.4), nil, nil, { shadow = false, small = true })
			elseif kind < 0.32 then
				put(rnd() < 0.5 and "Rock1" or "Rock2", CFrame.new(x, -0.1, z) * turn(rr(0, 360)), vary(STONE, 0.12), M.Slate, rr(0.35, 0.65))
			else
				for _ = 1, 3 do
					tuft(x + rr(-1, 1), z + rr(-1, 1), rr(0.9, 1.5))
				end
			end
		end
	end
	-- вдоль ограды: плющ, камни побольше и папоротник
	local WALLS = { -- x0, z0, x1, z1, поворот лицом внутрь
		{ 0.9 - g.WX, g.WZ0 + 0.9, g.WX - 0.9, g.WZ0 + 0.9, 180 }, { 0.9 - g.WX, g.WZ0 + 2, 0.9 - g.WX, g.WZ1 - 1, -90 }, { g.WX - 0.9, g.WZ0 + 2, g.WX - 0.9, g.WZ1 - 1, 90 },
		{ 2 - g.WX, g.WZ1 - 0.9, g.MX - 4, g.WZ1 - 0.9, 0 }, { 4 - g.MX, g.WZ1 - 0.9, g.WX - 2, g.WZ1 - 0.9, 0 },
	}
	for _, w in WALLS do
		local a, b = V(w[1], 0, w[2]), V(w[3], 0, w[4])
		local L = (b - a).Magnitude
		local t = rr(4, 12)
		while t < L - 4 do
			local p = a:Lerp(b, t / L)
			local blocked = false
			for _, e in low do -- у стены уже стоит сарай, теплица или дерево
				if e.size.Y > 4 and e.o.name ~= "OuterWall" and (e.cf.Position - p).Magnitude < 5 then
					blocked = true
				end
			end
			if not blocked then
				local s = rr(0.85, 1.12)
				put("Ivy", CFrame.new(p.X, 0, p.Z) * turn(w[5]), vary(Color3.fromRGB(38, 58, 34), 0.15), M.LeafyGrass, s * (rnd() < 0.5 and 1 or 1.2), s, 1, { shadow = false })
			end
			t += rr(9, 19)
		end
	end
	for _, q in { { -65.1, -19, -90 }, { -65.1, 20, -90 }, { 65.1, 21, 90 }, { 65.1, -20, 90 }, { -50, -25.1, 180 }, { 50, -25.1, 180 }, { -36.5, 25.1, 0 }, { 50, 25.1, 0 }, { -50, 25.1, 0 }, { 23.1, -38, 90 }, { -23.1, -38, -90 }, { 12.3, -53.1, 180 } } do
		q[4] = true -- углы дома: проверяем, что плющ не закроет окно
		for _, w in g.panes do
			if w.floor < 10 and (w.cf.Position - V(q[1], w.cf.Y, q[2])).Magnitude < w.w / 2 + 2.9 then
				q[4] = false
			end
		end
		if q[4] then
			put("Ivy", CFrame.new(q[1], 0, q[2]) * turn(q[3] + 180), vary(Color3.fromRGB(38, 58, 34), 0.15), M.LeafyGrass, 1, 1.5, 1, { shadow = false })
		end
	end
	-- ставни: левая у окна закрыта хуже правой
	for _, w in g.panes do
		if w.floor < 27 then
			for _, s in { -1, 1 } do
				if rnd() < 0.82 then
					local ajar = rad(rnd() < 0.3 and rr(20, 60) or rr(4, 14)) -- насколько отошла от стены
					local hinge = w.cf * V(s * (w.w / 2 + 0.12), -w.h / 2 - 0.1, w.side * 0.75)
					local out = w.cf:VectorToWorldSpace(V(s * math.cos(ajar), 0, w.side * math.sin(ajar))) -- от петли вдоль стены и наружу
					local dir = CFrame.fromMatrix(hinge, out, V(0, 1, 0), out:Cross(V(0, 1, 0)))
					for _, far in { 0, 1 } do -- край не должен уйти в стену
						assert((w.cf:Inverse() * (dir * V(far * w.w / 2, 0, 0))).Z * w.side > 0.7, "ставня в стене")
					end
					put("Shutter", dir, vary(Color3.fromRGB(52, 58, 56), 0.12), M.Wood, w.w / 2 / 1.75, (w.h + 0.2) / 6, 1, { shadow = false })
				end
			end
		end
	end
	-- крупные предметы: через них нельзя пройти, поэтому они попадают и в карту проходов
	local function big(mesh, x, z, deg, color, mat, s, size, o)
		local r = min(size.X, size.Z) / 2
		assert(not busy(x, z, r * 0.8), `{mesh} в {x}, {z}: место занято`)
		local cf = CFrame.new(x, 0, z) * turn(deg)
		put(mesh, cf, color, mat, s)
		solid(cf * CFrame.new(0, size.Y / 2, 0), size)
		table.insert(low, all[#all])
		return cf
	end
	local WOODC, DEAD = C.wood, Color3.fromRGB(82, 72, 50)
	big("Barrow", 108.6, -31.5, 8, Color3.fromRGB(70, 62, 56), M.CorrodedMetal, 1, V(2, 2, 4.6))
	local stump = big("Stump", 31, -36, 20, C.bark, M.Wood, 1, V(2, 1.5, 2))
	put("Axe", stump * CFrame.new(0.1, 1.5, 0) * turn(70), Color3.fromRGB(84, 80, 76), M.CorrodedMetal, 1)
	for _, s in { -1, 1 } do
		big("Bench", s * 12.6, g.CZ, s * 90, STONE, M.Slate, 1, V(6, 1.9, 1.8))
		for _, q in { { 5.6, 35.05 }, { 6.6, 45.4 - 4.6 } } do
			local cf = big("Urn", s * q[1], q[2], rr(-8, 8), STONE, M.Slate, 1, V(1.7, 3, 1.7))
			put("Plant", cf * CFrame.new(0, 2.85, 0) * turn(rr(0, 360)), vary(DEAD, 0.2), M.Fabric, 1.7, 1.9, 1.7, { shadow = false })
		end
	end
	big("Bench", -75.5, -26, 90, STONE, M.Slate, 1, V(6, 1.9, 1.8))
	for _, z in { -80, -85 } do -- скамьи в часовне
		for _, x in { -137.1, -126.9 } do
			big("Bench", x, z, 0, WOODC, M.Wood, 0.72, V(4.3, 1.4, 1.3))
		end
	end
	big("Bench", 66, -70, 30, STONE, M.Slate, 1, V(6, 1.9, 1.8))
	big("Barrow", 123, -85, 60, Color3.fromRGB(70, 62, 56), M.CorrodedMetal, 1, V(2, 2, 4.6))
	big("Barrow", -95, -90, 200, Color3.fromRGB(70, 62, 56), M.CorrodedMetal, 1, V(2, 2, 4.6))
	for _, s in { -1, 1 } do
		local cf = big("Urn", s * 5.4, -55.4, rr(-8, 8), STONE, M.Slate, 1, V(1.7, 3, 1.7))
		put("Plant", cf * CFrame.new(0, 2.85, 0) * turn(rr(0, 360)), vary(DEAD, 0.2), M.Fabric, 1.7, 1.9, 1.7, { shadow = false })
	end
	for i = 1, 26 do -- берег пруда
		local a = i / 26 * 6.283 + rr(-0.1, 0.1)
		local x, z = 86 + math.cos(a) * rr(14.6, 16.6), -83 + math.sin(a) * rr(14.6, 16.6)
		if abs(x - 86) > 3 or z < -83 then
			if rnd() < 0.45 then
				put(rnd() < 0.5 and "Rock1" or "Rock2", CFrame.new(x, -0.1, z) * turn(rr(0, 360)), vary(STONE, 0.12), M.Slate, rr(0.35, 0.7))
			else
				put("Fern", CFrame.new(x, 0, z) * turn(rr(0, 360)), vary(FERN, 0.2), M.Fabric, rr(0.8, 1.2), nil, nil, { shadow = false, small = true })
			end
		end
	end
	put("Can", CFrame.new(110.6, 0, 6.2) * turn(140), Color3.fromRGB(74, 78, 76), M.CorrodedMetal, 1)
	put("Can", CFrame.new(82.6, 0, 21.9) * turn(35), Color3.fromRGB(74, 78, 76), M.CorrodedMetal, 1)
	for _, q in { { 104.6, 6.5, 1.5 }, { 104.4, 8.6, 1.1 }, { 104.8, 10.2, 1.3 } } do -- горшки у теплицы
		put("Pot", CFrame.new(q[1], 0, q[2]) * CFrame.Angles(q[3] < 1.2 and rad(90) or 0, 0, 0) * CFrame.new(0, 0, q[3] < 1.2 and -0.55 or 0), Color3.fromRGB(116, 70, 50), M.Slate, q[3])
	end
	-- лес за оградой гуще, между елями попадаются голые деревья и валуны
	local forest = {}
	for _, j in g.jobs do
		if j.kind == "Pine" then
			table.insert(forest, { j.cf.X, j.cf.Z })
		end
	end
	local added = 0
	while added < 90 do
		local x, z = rr(-g.WX - 60, g.WX + 60), rr(g.WZ0 - 60, g.GZ + 78)
		if g.outside(x, z, 9) and not near(forest, x, z, 7) then
			added += 1
			table.insert(forest, { x, z })
			local cf, kind = CFrame.new(x, 0, z) * turn(rr(0, 360)), rnd()
			if kind < 0.6 then
				local s = rr(2.4, 4.8)
				put(rnd() < 0.5 and "Pine1" or "Pine2", cf * CFrame.new(0, -1.2 * s, 0), vary(Color3.fromRGB(22, 32, 28), 0.15), M.LeafyGrass, s, s * 1.12, s, { shadow = false })
			elseif kind < 0.85 then
				put(rnd() < 0.5 and "Tree1" or "Tree2", cf, C.bark, M.Wood, rr(2, 3.2), nil, nil, { shadow = false })
			else
				put(rnd() < 0.5 and "Rock1" or "Rock2", cf, vary(STONE, 0.12), M.Slate, rr(1.4, 3), nil, nil, { shadow = false })
			end
		end
	end

	---------------------------------------------------------------- запись
	local function n(v, d)
		local k = 10 ^ (d or 2)
		return tostring(floor(v * k + 0.5) / k)
	end
	local function angles(cf) -- порядок YXZ, как у CFrame.fromOrientation
		local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		if abs(r12) > 0.9999 then
			return r12 < 0 and math.pi / 2 or -math.pi / 2, math.atan2(-r20, r00), 0
		end
		return math.asin(-r12), math.atan2(r02, r22), math.atan2(r10, r11)
	end
	local groups, order, dump, hubDump, hubGone = {}, {}, {}, {}, {}
	for _, e in items do
		local key = table.concat({ e.mesh, e.mat.Name, e.shadow and 1 or 0, e.small and 1 or 0 }, " ")
		if not groups[key] then
			groups[key] = {}
			table.insert(order, key)
		end
		local rx, ry, rz = angles(e.cf)
		local function hex(v) return string.format("%02x", floor(max(0, min(1, v)) * 255 + 0.5)) end
		table.insert(groups[key], table.concat({ n(e.cf.X), n(e.cf.Y), n(e.cf.Z), n(rx, 3), n(ry, 3), n(rz, 3), n(e.s.X, 3), n(e.s.Y, 3), n(e.s.Z, 3), hex(e.c.R) .. hex(e.c.G) .. hex(e.c.B) }, ","))
		table.insert(e.cf.Z > -900 and dump or hubDump, { mesh = e.mesh, cf = { e.cf:GetComponents() }, s = { e.s.X, e.s.Y, e.s.Z }, c = { e.c.R, e.c.G, e.c.B }, small = e.small })
	end
	local out = { "-- Создано tools/decor.luau, руками не править.", "return {", "\tkit = { -- место модели в наборе, её размер" }
	local names = {}
	for k in kit do table.insert(names, k) end
	table.sort(names)
	for _, k in names do
		local q = kit[k]
		table.insert(out, `\t\t{k} = \{ {q[1]}, {q[2]}, {n(q[3], 3)}, {n(q[4], 3)}, {n(q[5], 3)} },`)
	end
	table.insert(out, "\t},\n\titems = { -- модель материал тень мелочь -> x,y,z,поворот,растяжение,цвет")
	for _, key in order do
		table.insert(out, `\t\t["{key}"] = "{table.concat(groups[key], ";")}",`)
	end
	table.insert(out, "\t},\n\thidden = { -- детали карты, которые заменены: середина и сумма сторон")
	local row, gone = {}, {}
	for i, e in hidden do
		local p = e.cf.Position
		table.insert(row, table.concat({ n(p.X), n(p.Y), n(p.Z), n(e.size.X + e.size.Y + e.size.Z) }, ","))
		table.insert(p.Z > -900 and gone or hubGone, { p.X, p.Y, p.Z, e.size.X + e.size.Y + e.size.Z })
		if #row == 100 or i == #hidden then
			table.insert(out, `\t\t"{table.concat(row, ";")}",`)
			row = {}
		end
	end
	table.insert(out, "\t},\n\tsolids = { -- через новые крупные предметы нельзя пройти: место, поворот, размер")
	for _, s in solids do
		local _, ry = angles(s.cf)
		table.insert(out, `\t\t\{ {n(s.cf.X)}, {n(s.cf.Y)}, {n(s.cf.Z)}, {n(ry, 3)}, {n(s.size.X)}, {n(s.size.Y)}, {n(s.size.Z)} },`)
	end
	table.insert(out, "\t},\n}\n")
	fs.writeFile("src/shared/DecorData.luau", table.concat(out, "\n"))
	fs.writeFile("build/decor.json", serde.encode("json", { items = dump, hidden = gone }))
	fs.writeFile("build/hubdecor.json", serde.encode("json", { items = hubDump, hidden = hubGone }))
	g.seed(keep)
	print(`Моделей: {#items}, спрятано деталей: {#hidden}, крупных предметов: {#solids}`)
end
