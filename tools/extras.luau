-- Предметы для побочных дел: норы, указатели, записки, колокол, шкатулка, цветы, рама, колодец.
-- Вызывает tools/build_map.luau. Пишет assets/Extras.rbxmx: отдельная папка Workspace.Extras, карту она не меняет.
-- Здесь только вид и места; что предметы делают — в server/Errands. Всё без столкновений: проходы и сетка Садовника те же.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Places = require("../src/shared/Places")
local PORTRAIT = { "rbxassetid://117490865840448", "rbxassetid://71364112621608", "rbxassetid://115280198761445", "rbxassetid://81780189421725" } -- картинки assets/portrait/Portrait1..4.png, загруженные в Roblox (тип Image)

return function(g)
	local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
	local rgb, rad, M, V = roblox.Color3.fromRGB, math.rad, Enum.Material, Vector3.new
	local P, new, ghost, pose, UP, C, vary, rr = g.P, g.new, g.ghost, g.pose, g.UP, g.C, g.vary, g.rr
	local Root = roblox.Instance.new("Folder")
	Root.Name = "Extras"

	-- model(имя, место, папка): строитель деталей в осях места
	local function model(name, cf, parent)
		local m = new("Model", name, parent or Root)
		return m, function(sx, sy, sz, x, y, z, color, mat, o, rot)
			o = o or {}
			o.parent, o.nc, o.nq = m, true, true
			if o.shadow == nil then
				o.shadow = false
			end
			return P(V(sx, sy, sz), cf * CFrame.new(x, y, z) * (rot or CFrame.new()), color, mat, o)
		end, function(x, y, z)
			return ghost("PromptPart", cf * CFrame.new(x, y, z), m)
		end
	end
	-- Roblox рисует деталь-шар по самой короткой стороне; сплющенный шар получается только сеткой
	local function dome(p)
		p.Shape = Enum.PartType.Block
		local s = new("SpecialMesh", "Mesh", p)
		s.MeshType = Enum.MeshType.Sphere
	end
	local CYL, BALL = { shape = "Cylinder" }, { shape = "Ball" }
	local function with(t, more)
		local o = table.clone(t)
		for k, v in more or {} do o[k] = v end
		return o
	end

	-- норы: кольцо свежей земли, чёрная дыра и куча, которая появляется, когда нору засыпали
	local BurrowsF = new("Folder", "Burrows", Root)
	local soil = rgb(74, 54, 40)
	for _, q in Places.Burrows do
		local _, b, prompt = model("Burrow", CFrame.new(q[1], 0, q[2]), BurrowsF)
		b(0.3, 5.4, 5.4, 0, 0.12, 0, vary(soil, 0.1), M.Mud, with(CYL, { name = "Rim" }), UP)
		b(0.1, 3, 3, 0, 0.27, 0, rgb(3, 3, 4), M.SmoothPlastic, with(CYL, { name = "Hole" }), UP)
		for i = 0, 7 do
			local a, s = i / 8 * 2 * math.pi + rr(-0.2, 0.2), rr(1.1, 1.9)
			b(s, s * 0.75, s, math.cos(a) * 2, 0.25, math.sin(a) * 2, vary(soil, 0.18), M.Mud, with(BALL, { name = "Rim" }))
		end
		dome(b(4, 2, 4, 0, 0.3, 0, vary(soil, 0.1), M.Mud, with(BALL, { name = "Fill", t = 1 })))
		prompt(0, 1, 0)
	end

	-- указатели: доска вытянута туда, куда ведёт; надписи на обеих сторонах пишет клиент
	local SignsF = new("Folder", "Signs", Root)
	local GOAL = { House = { 0, 10 }, ["Hedge Maze"] = { 0, 60 }, Greenhouse = { 116, 16 }, Graveyard = { -110, -20 }, Chapel = { -132, -83 }, ["Old Orchard"] = { -95, -83 },
		Shed = { 120, -33 }, Pond = { 86, -83 }, ["Carriage Barn"] = { 126, -88 }, ["Old Gate"] = { 0, 166 } }
	for _, s in {
		{ 11, 38, "House", "Hedge Maze", "Greenhouse", "Graveyard" },
		{ -70, 6, "Graveyard", "Chapel", "Old Orchard", "Hedge Maze" },
		{ 70, 6, "Greenhouse", "Shed", "Pond", "Hedge Maze" },
		{ -4, -57, "Chapel", "Old Orchard", "Pond", "Carriage Barn" },
	} do
		local at = CFrame.new(s[1], 0, s[2])
		local m, b = model("Signpost", at, SignsF)
		b(0.45, 8.2, 0.45, 0, 4.1, 0, C.bark, M.Wood, { shadow = true })
		for i = 3, #s do
			local to = GOAL[s[i]]
			local d = V(to[1] - s[1], 0, to[2] - s[2]).Unit
			local face = CFrame.fromMatrix(V(s[1], 7.5 - (i - 3) * 1, s[2]), d, V(0, 1, 0), d:Cross(V(0, 1, 0)))
			local plank = P(V(4.4, 0.8, 0.14), face * CFrame.new(1.5, 0, 0) * CFrame.Angles(0, 0, rad(rr(-3, 3))), vary(rgb(104, 82, 60), 0.12), M.WoodPlanks, { parent = m, nc = true, nq = true, shadow = false, name = "Plank" })
			plank:SetAttribute("To", s[i])
		end
	end

	-- записки: номер — место в Config.Notes. Две последние попадают в дневник сами: из рамы и из колодца
	local NotesF = new("Folder", "Notes", Root)
	local flat = function(x, y, z, a) return pose(x, y + 0.04, z, a) end
	for id, cf in {
		[6] = flat(53.6, 4.2, 13.6, 20), [7] = flat(-133.4, 3.41, -92.6, -15), [8] = flat(46.9, 2.81, -85.7, 35), [9] = flat(46.6, 4.2, -22, 10),
		[10] = flat(18.6, 5.6, -49.9, 15), [11] = flat(49.6, 17, 2.5, -20), [12] = flat(-30.8, 14, -13.6, 40), [13] = flat(38.8, 17, -21.5, 12),
		[14] = flat(137.3, 3, -81.9, 80), [15] = flat(109.2, 3, 21.7, 70), [16] = pose(-100, 1.6, -84.42, 0) * CFrame.Angles(rad(90), 0, 0), [17] = flat(-127.6, 0.12, 25.5, 15),
		[18] = flat(-60.4, 29.61, 2.5, 100), [21] = pose(0, 2.6, 100.56, 0) * CFrame.Angles(rad(90), 0, 0),
	} do
		local n = P(V(1, 0.05, 1.4), cf, rgb(186, 172, 134), M.Fabric, { name = "Note", nc = true, parent = NotesF, shadow = false })
		n:SetAttribute("NoteId", id)
		n:AddTag("Note")
	end

	-- колокол: верёвка с узлом у входа в часовню
	do
		local _, b, prompt = model("Bell", CFrame.new(-135.8, 0, -74.4))
		b(0.16, 9.6, 0.16, 0, 7, 0, rgb(142, 122, 88), M.Fabric)
		b(0.42, 0.5, 0.42, 0, 2.3, 0, rgb(150, 130, 94), M.Fabric)
		b(0.3, 0.9, 0.3, 0, 1.8, 0, rgb(130, 110, 78), M.Fabric)
		prompt(0, 3.6, 0)
	end
	-- шкатулка на табурете в детской
	do
		local _, b, prompt = model("MusicBox", pose(-26.4, 14, -9.6, 160))
		b(2, 0.25, 2, 0, 1.75, 0, C.wood, M.Wood)
		for _, x in { -0.75, 0.75 } do
			for _, z in { -0.75, 0.75 } do
				b(0.22, 1.7, 0.22, x, 0.85, z, C.dark, M.Wood)
			end
		end
		b(1.3, 0.6, 0.9, 0, 2.17, 0, rgb(96, 40, 40), M.Wood)
		b(1.36, 0.08, 0.96, 0, 2.5, 0, rgb(150, 120, 62), M.Metal)
		b(1.3, 0.9, 0.08, 0, 2.9, 0.46, rgb(96, 40, 40), M.Wood, nil, CFrame.Angles(rad(14), 0, 0))
		b(0.12, 0.7, 0.12, 0, 2.85, 0, rgb(206, 190, 170), M.SmoothPlastic)
		b(0.3, 0.3, 0.3, 0, 3.25, 0, rgb(206, 190, 170), M.SmoothPlastic, BALL)
		b(0.5, 0.1, 0.1, 0.85, 2.15, 0, rgb(150, 120, 62), M.Metal)
		prompt(0, 2.6, 0)
	end
	-- цветы в ведре у входа в теплицу
	local function bunch(b, y, petals)
		for i = 0, 8 do
			local a, k = i * 2.4, 0.16 * math.sqrt(i)
			local x, z, h = math.cos(a) * k * 1.5, math.sin(a) * k * 1.5, 1.5 + rr(-0.15, 0.25)
			b(0.07, h, 0.07, x * 0.7, y + h / 2, z * 0.7, rgb(74, 92, 56), M.Grass, { name = petals })
			b(0.42, 0.3, 0.42, x, y + h, z, vary(rgb(204, 200, 190), 0.06), M.Fabric, with(BALL, { name = petals }))
		end
	end
	do
		local _, b, prompt = model("Flowers", CFrame.new(121, 0, 7))
		b(1.3, 1.2, 1.2, 0, 0.65, 0, rgb(92, 96, 98), M.CorrodedMetal, CYL, UP)
		bunch(b, 0.9, "Bloom")
		prompt(0, 2, 0)
	end
	-- свежая могила: без имени, у креста пустая банка
	do
		local _, b, prompt = model("Grave", pose(-97, 0, -12, 180))
		b(3, 0.6, 5.6, 0, 0.1, 0.6, rgb(84, 60, 44), M.Mud)
		dome(b(2.6, 1, 5, 0, 0.42, 0.6, rgb(92, 66, 48), M.Mud, BALL))
		b(0.4, 4.6, 0.3, 0, 2.1, 3.9, rgb(112, 86, 60), M.Wood, { shadow = true })
		b(2.2, 0.4, 0.3, 0, 3.2, 3.88, rgb(112, 86, 60), M.Wood, { shadow = true })
		b(0.9, 0.7, 0.7, 0, 0.9, 2.7, rgb(120, 134, 130), M.Glass, with(CYL, { t = 0.4 }), UP)
		for _, y in { 0.9 } do
			local n0 = 0
			for i = 0, 8 do
				local a, k = i * 2.4, 0.16 * math.sqrt(i)
				n0 += 1
				b(0.42, 0.3, 0.42, math.cos(a) * k * 1.5, y + 1.3 + (i % 3) * 0.12, 2.7 + math.sin(a) * k * 1.5, vary(rgb(204, 200, 190), 0.06), M.Fabric, with(BALL, { name = "Laid", t = 1 }))
				b(0.07, 1.3, 0.07, math.cos(a) * k, y + 0.6, 2.7 + math.sin(a) * k, rgb(74, 92, 56), M.Grass, { name = "Laid", t = 1 })
			end
		end
		prompt(0, 1.8, 2.4)
	end
	-- мольберт с пустой рамой в портретной: в неё складывают четыре обрывка
	do
		local _, b, prompt = model("Frame", pose(-43.4, 14, 20.2, 14))
		for _, x in { -1.5, 1.5 } do
			b(0.22, 7.4, 0.22, x, 3.6, 0.5, C.wood, M.Wood, nil, CFrame.Angles(rad(8), 0, rad(-x * 3)))
		end
		b(0.22, 7, 0.22, 0, 3.4, 1.4, C.wood, M.Wood, nil, CFrame.Angles(rad(-14), 0, 0))
		b(4, 0.25, 0.7, 0, 2.3, 0.2, C.wood, M.Wood)
		local tilt = CFrame.Angles(rad(8), 0, 0)
		b(3.7, 4.7, 0.12, 0, 4.8, 0.32, rgb(34, 28, 24), M.Fabric, nil, tilt)
		for _, x in { -1.85, 1.85 } do
			b(0.34, 5, 0.3, x, 4.8, 0.24, rgb(132, 104, 56), M.Wood, nil, tilt)
		end
		for _, y in { -2.35, 2.35 } do
			b(4, 0.34, 0.3, 0, 4.8 + y, 0.24 + y * 0.14, rgb(132, 104, 56), M.Wood, nil, tilt)
		end
		for i, q in { { 0.85, 1.05 }, { -0.85, 1.05 }, { 0.85, -1.05 }, { -0.85, -1.05 } } do -- зритель стоит со стороны -Z: для него +X слева
			local function z(y) return 0.32 + (y - 4.8) * 0.14 end -- рама наклонена
			-- следы клея: видно, что здесь чего-то не хватает
			b(1.42, 1.84, 0.02, q[1], 4.8 + q[2], z(4.8 + q[2]) - 0.075, vary(rgb(84, 74, 60), 0.12), M.Fabric, { name = "Glue" }, tilt * CFrame.Angles(0, 0, rad(rr(-2, 2))))
			-- сам обрывок — картинка на прозрачной детали (tools/portrait.py), отец, Садовник, мать, девочка
			local s = b(1.68, 2.18, 0.03, q[1], 4.8 + q[2], z(4.8 + q[2]) - 0.12, rgb(168, 160, 138), M.SmoothPlastic, { name = "Canvas", t = 1 }, tilt)
			local pic = new("Decal", "Scrap" .. i, s)
			pic.Face = Enum.NormalId.Front
			pic.Texture = PORTRAIT[i]
			pic.Transparency = 1
		end
		prompt(0, 4.6, -0.2)
	end
	-- пугало стоит на карте, здесь только место для подсказки
	do
		local _, _, prompt = model("Scarecrow", CFrame.new(88, 0, -3))
		prompt(0, 4, 0)
	end
	-- ведро на верёвке в колодце
	do
		local _, b, prompt = model("Well", CFrame.new(85, 0, 18))
		b(0.12, 2.6, 0.12, 0, 5.6, 0, rgb(142, 122, 88), M.Fabric, { name = "Rope" })
		b(1.2, 1.1, 1.1, 0, 3.8, 0, rgb(98, 76, 54), M.WoodPlanks, with(CYL, { name = "Bucket" }), UP)
		prompt(0, 4.6, 0)
	end

	-- места предметов: их расставляет сервер
	local function marks(name, list)
		local f = new("Folder", name, Root)
		for _, q in list do
			ghost("Spot", CFrame.new(q[1], q[2], q[3]), f)
		end
	end
	marks("ScrapSpots", { { -54.5, 4, -2.4 }, { 18.9, 4.2, -10.6 }, { 29.2, 4, 11.4 }, { -52.6, 4.3, 13.8 }, { -19.4, 4, -41 }, { 51, 4.2, 13.8 }, { 32.6, 17, 21.6 }, { 41.6, 17, -20.8 } })
	marks("ItemSpots", {
		{ -28.4, 4.2, -12.9 }, { -19, 4, -34.4 }, { 54.6, 4.2, -21.8 }, { -60, 17, -4.6 }, { -61.2, 29.61, 1.2 }, { 125.2, 3.2, -30.4 }, { 137.3, 3, -80.1 }, { 123.3, 3, 21.6 },
		{ 50, 2.81, -85.9 }, { -130.4, 3.41, -92.4 }, { 115, 2.4, -92 }, { -26.2, 2.81, 5.4 }, { 30.8, 4, 15 }, { 48.6, 4.2, 12.4 }, { 45, 17, 2.2 }, { -52, 4.3, 10.4 },
		{ 25, 0, 79 }, { -21, 0, 109 }, { 25, 0, 139 }, { -5, 0, 129 }, { -19, 0, 59 },
	})
	fs.writeFile("assets/Extras.rbxmx", roblox.serializeModel({ Root }, true))
end
