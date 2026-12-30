-- Побочные дела в саду и способы отбиться: колокол, шкатулка, пугало, цветы, портрет, колодец, норы, бутылки, вспышка.
-- А ещё мотыльки-проводники, записки по ночам и достижения. Настройки — Config.Errands, Items, Moths, Marks.
-- Что видит игрок, лежит в атрибутах GameState: Done (сделанные дела через запятую), Scraps, Flowers, Burrows, Marked, Point, KeysHouse...
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Places = require(Shared:WaitForChild("Places")) :: any
local Progress = require(script.Parent:WaitForChild("Progress")) :: any

local Errands = {}
local ALL = { "Flowers", "Portrait", "Scarecrow", "Well", "Bell", "Box" } -- всё это за ночь — достижение

local d: any -- что даёт init: net, state, brain, nav, prompt, canAct, canReach, feet, root, rng, touch, keys, rescue
local Extras: any = nil
local run = 0 -- номер забега: отложенное из прошлого не срабатывает
local night, began = 0, 0
local peace = true
local ITEMS: Folder
local waits: { [Player]: { at: number, shown: boolean? } } = {} -- когда игроку в последний раз помогли
local tally: { [Player]: { caught: number, filled: number, thrown: number } } = {}

type Prop = { model: any, prompt: any, pos: Vector3 }
local props: { [string]: Prop } = {}
local burrows: { { model: any, prompt: any, pos: Vector3, open: boolean } } = {}
local notes: { { part: any, prompt: any, id: number } } = {}

local function inGarden(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRun") and not p:GetAttribute("Out") and not p:GetAttribute("Escaped") then
			table.insert(out, p)
		end
	end
	return out
end
local function tell(...: any)
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRun") then
			d.net:FireClient(p, ...)
		end
	end
end
local function mark(plr: Player, id: string)
	if Progress.mark(plr, id) then
		d.net:FireClient(plr, "Mark", id)
	end
end
local function markAll(id: string)
	for _, p in inGarden() do
		mark(p, id)
	end
end
-- шум в точке: он бросает дела и идёт туда, если услышал
local function noise(pos: Vector3, range: number): boolean
	return not peace and (d.brain.pos - pos).Magnitude < range and d.brain:lure(pos)
end
local function later(sec: number, f: () -> ())
	local id = run
	task.delay(sec, function()
		if id == run then
			f()
		end
	end)
end

---------------------------------------------------------------- записки
function Errands.read(plr: Player, id: number)
	d.net:FireClient(plr, "Note", id)
	local fresh, n, secret = Progress.note(plr, id)
	if fresh then
		d.net:FireClient(plr, "Toast", "New note in the journal: {n} of {total}", { n = n, total = #Config.Notes })
	end
	if n >= 8 then
		mark(plr, "Reader")
	end
	if secret then
		mark(plr, "Secret")
	end
	if n >= #Config.Notes then
		mark(plr, "Archive")
	end
end

---------------------------------------------------------------- дела
local function done(id: string)
	local list = d.state:GetAttribute("Done") or ""
	if table.find(string.split(list, ","), id) then
		return
	end
	list = list == "" and id or list .. "," .. id
	d.state:SetAttribute("Done", list)
	for _, q in ALL do
		if not table.find(string.split(list, ","), q) then
			return
		end
	end
	markAll("Errands")
end

-- ключи, которые отмечены в дневнике: "x,y,z;x,y,z"
local marked: { any } = {}
local function showMarked()
	local out = {}
	for _, k in marked do
		if k.Parent then
			local p = k:GetPivot().Position
			table.insert(out, string.format("%.0f,%.0f,%.0f", p.X, p.Y, p.Z))
		end
	end
	d.state:SetAttribute("Marked", table.concat(out, ";"))
end
local function countKeys()
	local n: { [string]: number } = { House = 0, Yard = 0, Maze = 0 }
	for _, k in d.keys:GetChildren() do
		local z = k:GetAttribute("Zone")
		n[z] = (n[z] or 0) + 1
	end
	for z, c in n do
		d.state:SetAttribute("Keys" .. z, c)
	end
end
local function closestKey(pos: Vector3, fresh: boolean?): any
	local best, far = nil, math.huge
	for _, k in d.keys:GetChildren() do
		local m = (k:GetPivot().Position - pos).Magnitude
		if m < far and not (fresh and table.find(marked, k)) then
			best, far = k, m
		end
	end
	return best
end
-- ключ взяли: счётчики по местам, отметки, отсчёт мотыльков
function Errands.keyTaken()
	countKeys()
	showMarked()
	for _, w in waits do
		w.at = os.clock()
	end
end

local function rest(id: string)
	local p = props[id]
	p.prompt.Enabled = false
	later(Config.Errands.Rest, function()
		p.prompt.Enabled = true
	end)
end
local function paint(m: any, name: string, t: number)
	for _, q in m:GetDescendants() do
		if q.Name == name then
			q.Transparency = t
		end
	end
end
local function give(plr: Player, what: string, max: number): boolean
	local n = plr:GetAttribute(what) or 0
	if n >= max then
		return false
	end
	plr:SetAttribute(what, n + 1)
	return true
end

local PIECES = { 1, 3, 4, 2 } -- в каком порядке заполняется рама: Садовник появляется последним
local WORK: { [string]: (Player, Prop) -> () } = {
	Bell = function(plr, p)
		rest("Bell")
		done("Bell")
		tell("Bell", p.pos)
		later(0.6, function()
			if noise(Vector3.new(p.pos.X, 0, p.pos.Z), Config.Errands.BellHear) then
				tell("Toast", "The bell rings. He heads for the chapel.")
				mark(plr, "Bell")
			end
		end)
	end,
	MusicBox = function(_, p)
		rest("MusicBox")
		done("Box")
		tell("Box", p.pos)
		later(2, function()
			if noise(p.pos - Vector3.new(0, 2.6, 0), Config.Errands.BoxHear) then
				tell("Toast", "The box is playing. He will come to it.")
			end
		end)
	end,
	Scarecrow = function(_, p)
		rest("Scarecrow")
		done("Scarecrow")
		local k = closestKey(p.pos, true) or closestKey(p.pos)
		local at = k and k:GetPivot().Position or d.gate
		if k and not table.find(marked, k) then
			table.insert(marked, k)
			showMarked()
		end
		d.state:SetAttribute("Point", at)
		later(20, function()
			d.state:SetAttribute("Point", nil)
		end)
		tell("Toast", "The scarecrow points at: {place}", { place = Places.at(at) or "the garden" }, 6)
		noise(Vector3.new(p.pos.X, 0, p.pos.Z), Config.Errands.ScarecrowHear)
	end,
	Flowers = function(plr, p)
		p.prompt.Enabled = false
		paint(p.model, "Bloom", 1)
		props.Grave.prompt.Enabled = true
		d.state:SetAttribute("Flowers", true)
		d.net:FireClient(plr, "Toast", "White flowers. There is a fresh grave in the graveyard.", nil, 6)
	end,
	Grave = function(plr, p)
		p.prompt.Enabled = false
		paint(p.model, "Laid", 0)
		done("Flowers")
		markAll("Flowers")
		if Config.Nights[night].Respawns > 0 then
			d.state:SetAttribute("Lives", d.state:GetAttribute("Lives") + 1)
			tell("Toast", "You laid the flowers. One more respawn.", nil, 5)
		else -- в ночь без возрождений награда другая
			give(plr, "Flashes", Config.Items.MaxFlashes)
			d.net:FireClient(plr, "Toast", "You laid the flowers. Someone left a flash for you.", nil, 5)
		end
	end,
	Frame = function(plr, p)
		p.prompt.Enabled = false
		local n, total = d.state:GetAttribute("Scraps") or 0, Config.Errands.Pieces
		for i = 1, math.floor(n / total * #PIECES) do
			paint(p.model, "Scrap" .. PIECES[i], 0)
		end
		if n < total then
			d.net:FireClient(plr, "Toast", "Scraps in the frame: {n} of {total}.", { n = n, total = total }, 4)
			return
		end
		done("Portrait")
		markAll("Portrait")
		marked = d.keys:GetChildren()
		showMarked()
		tell("Toast", "The portrait is whole. The journal marks all keys.", nil, 6)
		for i, note in Config.Notes do
			if note.Title.en == "Back of the Portrait" then
				Errands.read(plr, i)
			end
		end
	end,
	Well = function(plr, p)
		p.prompt.Enabled = false
		done("Well")
		paint(p.model, "Bucket", 0)
		local got = night >= Config.Items.From and give(plr, "Flashes", Config.Items.MaxFlashes)
		d.net:FireClient(plr, "Toast", got and "The bucket held a flash. It will save you once." or "The bucket is empty.", nil, 5)
		for i, n in Config.Notes do
			if n.Title.en == "Bottle from the Well" and night >= (n.Night or 0) then
				Errands.read(plr, i)
			end
		end
		noise(Vector3.new(p.pos.X, 0, p.pos.Z), Config.Errands.WellHear)
	end,
}

---------------------------------------------------------------- предметы: сервер собирает их из деталей
local LOOK: { [string]: { any } } = { -- размер, место, цвет, материал, прозрачность; всё — цилиндры стоймя
	Bottle = {
		{ 1, 0.5, 0.5, Color3.fromRGB(78, 112, 72), Enum.Material.Glass, 0.15 }, { 0.5, 0.22, 1.2, Color3.fromRGB(78, 112, 72), Enum.Material.Glass, 0.15 },
		{ 0.42, 0.53, 0.5, Color3.fromRGB(196, 184, 152), Enum.Material.Fabric, 0 },
	},
	Flash = {
		{ 0.9, 0.34, 0.45, Color3.fromRGB(150, 152, 154), Enum.Material.Metal, 0 }, { 0.2, 1, 0.95, Color3.fromRGB(196, 198, 200), Enum.Material.Metal, 0 },
		{ 0.16, 0.42, 0.45, Color3.fromRGB(132, 40, 34), Enum.Material.Fabric, 0 },
	},
}
local function item(kind: string, at: Vector3, action: string, object: string, take: (Player) -> boolean)
	local m = Instance.new("Model")
	m.Name = kind
	local first: any = nil
	for _, q in LOOK[kind] or {} do
		local p = Instance.new("Part") :: any
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(q[1], q[2], q[2])
		p.CFrame = CFrame.new(at + Vector3.new(0, q[3], 0)) * CFrame.Angles(0, 0, math.rad(90))
		p.Color, p.Material, p.Transparency = q[4], q[5], q[6]
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Parent = m
		first = first or p
	end
	if not first then -- обрывок портрета лежит плашмя
		local p = Instance.new("Part") :: any
		p.Size = Vector3.new(1.1, 0.05, 0.9)
		p.CFrame = CFrame.new(at + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, d.rng() * 6, 0)
		p.Color, p.Material = Color3.fromRGB(176, 150, 118), Enum.Material.Fabric
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Parent = m
		first = p
	end
	m.Parent = ITEMS
	local ask = d.prompt(first, action, object, 7)
	ask.Triggered:Connect(function(plr)
		if m.Parent and d.canAct(plr) and d.canReach(plr, ask) and take(plr) then
			d.net:FireClient(plr, "Took", kind)
			m:Destroy()
		end
	end)
end
local function shuffled(folder: any): { Vector3 }
	local list = {}
	for _, s in folder:GetChildren() do
		table.insert(list, s.Position)
	end
	local out = {}
	for _, i in Places.spread(list, #list, d.rng) do
		table.insert(out, list[i])
	end
	return out
end
local function layItems(count: number)
	local I = Config.Items
	local tips: { [Player]: { [string]: boolean } } = {}
	local function tip(plr: Player, text: string)
		tips[plr] = tips[plr] or {}
		if not tips[plr][text] then
			tips[plr][text] = true
			d.net:FireClient(plr, "Toast", text, nil, 5)
		end
	end
	if night >= I.From then
		local spots = shuffled(Extras.ItemSpots)
		local bottles = I.Bottles + I.PerFriend * math.max(0, count - 1)
		for i, at in spots do
			local flash = i <= I.Flashes
			if i > I.Flashes + bottles then
				break
			end
			item(flash and "Flash" or "Bottle", at, "Take", flash and "Magnesium Flash" or "Bottle", function(plr)
				if not give(plr, flash and "Flashes" or "Bottles", flash and I.MaxFlashes or I.MaxBottles) then
					d.net:FireClient(plr, "Toast", "You can carry no more.")
					return false
				end
				tip(plr, flash and "The flash will save you once if he grabs you." or "A bottle: throw it, he goes to the noise.")
				return true
			end)
		end
	end
	if night >= Config.Errands.From then
		local total = Config.Errands.Pieces
		for i, at in shuffled(Extras.ScrapSpots) do
			if i > total then
				break
			end
			item("Scrap", at, "Take", "Torn Portrait", function(plr)
				local n = (d.state:GetAttribute("Scraps") or 0) + 1
				d.state:SetAttribute("Scraps", n)
				d.net:FireClient(plr, "Toast", "Portrait scraps: {n} of {total}. The frame is in the gallery.", { n = n, total = total }, 5)
				props.Frame.prompt.Enabled = true -- вставлять можно по одному
				return true
			end)
		end
	end
end

---------------------------------------------------------------- бутылка и вспышка
local GRAVITY = Vector3.new(0, -70, 0)
local lastThrow: { [Player]: number } = {}
function Errands.throw(plr: Player, dir: any)
	local n = plr:GetAttribute("Bottles") or 0
	local root = d.root(plr)
	if n < 1 or not root or not d.canAct(plr) or typeof(dir) ~= "Vector3" or not (dir.Magnitude > 0.1 and dir.Magnitude < 10) or os.clock() - (lastThrow[plr] or 0) < 0.6 then
		return
	end
	lastThrow[plr] = os.clock()
	plr:SetAttribute("Bottles", n - 1)
	local from = root.Position + Vector3.new(0, 1.8, 0)
	local v = dir.Unit * Config.Items.ThrowSpeed + Vector3.new(0, 12, 0)
	local p, t, vel = from, 0, v
	while t < 3 and p.Y > 0.2 do -- где упадёт, считаем сразу; клиенты рисуют тот же полёт
		local step = vel * 0.05
		local hit = workspace:Raycast(p, step, d.touch)
		if hit then
			p = hit.Position - step.Unit * 0.3
			break
		end
		p += step
		vel += GRAVITY * 0.05
		t += 0.05
	end
	tell("Bottle", from, v, t, p)
	later(t, function()
		local floor = d.nav:nearest(p - Vector3.new(0, 1, 0))
		if floor and noise(d.nav:posOf(floor), Config.Items.BottleHear) then
			mark(plr, "Bottle")
		end
	end)
end

-- схватил: если есть вспышка, она срабатывает сама. true — вырвался
function Errands.saves(plr: Player): boolean
	local n = plr:GetAttribute("Flashes") or 0
	if n < 1 or peace then
		return false
	end
	plr:SetAttribute("Flashes", n - 1)
	d.brain:stun(d.brain.cfg.StunTime, true)
	tell("Flashed", plr, d.brain.pos)
	mark(plr, "Flash")
	return true
end

---------------------------------------------------------------- норы
function Errands.burrows(): { Vector3 }
	local out = {}
	for _, b in burrows do
		if b.open then
			table.insert(out, b.pos)
		end
	end
	return out
end
function Errands.burrowed(_: Vector3, to: Vector3)
	tell("Burrow", to)
end
local function setBurrow(b: any, there: boolean, open: boolean)
	b.open = there and open
	b.prompt.Enabled = b.open
	paint(b.model, "Rim", there and 0 or 1)
	paint(b.model, "Hole", b.open and 0 or 1)
	paint(b.model, "Fill", there and not open and 0 or 1)
end
local function fill(plr: Player, b: any)
	setBurrow(b, true, false)
	local n = #Errands.burrows()
	d.state:SetAttribute("Burrows", n)
	tell("Filled", b.pos)
	d.net:FireClient(plr, "Toast", "Burrow filled. He cannot come out here.")
	local t = tally[plr]
	if t then
		t.filled += 1
		if t.filled >= 4 then
			mark(plr, "Burrows")
		end
	end
end

---------------------------------------------------------------- мотыльки: ведут новичка к ближайшему ключу, а потом к калитке
local function moths(plr: Player, w: any)
	local feet = d.feet(plr)
	if not feet then
		return
	end
	local k = closestKey(feet)
	local path = d.nav:findPath(feet, k and k:GetPivot().Position - Vector3.new(0, 3, 0) or d.gate - Vector3.new(0, 0, 7))
	if not path or #path < 2 then
		return
	end
	local points, far = { feet }, 0
	for i, q in path do
		far += (q.pos - points[#points]).Magnitude
		table.insert(points, q.pos)
		if far > 110 or i > 70 then
			break
		end
	end
	d.net:FireClient(plr, "Moths", points)
	if not w.shown then
		w.shown = true
		d.net:FireClient(plr, "Toast", k and "Follow the moths. They know where the keys are." or "Follow the moths to the old gate.", nil, 6)
	end
end

---------------------------------------------------------------- забег
function Errands.begin(n: number, players: { Player })
	run += 1
	night, began = n, os.clock()
	peace = d.brain.cfg.Peaceful == true
	table.clear(waits)
	table.clear(tally)
	table.clear(lastThrow)
	ITEMS:ClearAllChildren()
	marked = {}
	for _, p in players do
		waits[p] = { at = math.huge } -- отсчёт начнётся, когда игрок окажется в саду
		tally[p] = { caught = 0, filled = 0, thrown = 0 }
		p:SetAttribute("Bottles", 0)
		p:SetAttribute("Flashes", 0)
	end
	local on = n >= Config.Errands.From
	for id, p in props do
		p.prompt.Enabled = on and id ~= "Grave" and id ~= "Frame"
	end
	if Extras then
		paint(props.Flowers.model, "Bloom", 0)
		paint(props.Grave.model, "Laid", 1)
		paint(props.Well.model, "Bucket", 1)
		for i = 1, 4 do
			paint(props.Frame.model, "Scrap" .. i, 1)
		end
		layItems(#players)
	end
	for _, q in notes do
		local there = n >= (Config.Notes[q.id].Night or 0)
		q.part.Transparency = there and 0 or 1
		q.prompt.Enabled = there
	end
	local list, open = {}, {}
	for _, b in burrows do
		table.insert(list, b.pos)
	end
	for _, i in Places.spread(list, peace and 0 or d.brain.cfg.Burrows, d.rng) do
		open[i] = true
	end
	for i, b in burrows do
		setBurrow(b, open[i] == true, true)
	end
	local S = d.state
	S:SetAttribute("Done", "")
	S:SetAttribute("Scraps", 0)
	S:SetAttribute("Flowers", false)
	S:SetAttribute("Point", nil)
	S:SetAttribute("Burrows", #Errands.burrows())
	countKeys()
	showMarked()
end
-- сад прогрузился, все на месте
function Errands.go()
	began = os.clock()
	for _, w in waits do
		w.at = os.clock()
	end
end
function Errands.stop()
	run += 1
	ITEMS:ClearAllChildren()
	table.clear(waits)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("Bottles", nil)
		p:SetAttribute("Flashes", nil)
		Progress.save(p)
	end
end
function Errands.caught(plr: Player)
	if tally[plr] then
		tally[plr].caught += 1
	end
end
function Errands.escaped(plr: Player)
	for _, q in { { 1, "Out1" }, { 3, "Out3" }, { 4, "Out4" }, { 5, "Out5" } } do
		if night >= (q[1] :: number) then
			mark(plr, q[2] :: string)
		end
	end
	if night >= 2 then
		if tally[plr] and tally[plr].caught == 0 then
			mark(plr, "Clean")
		end
		if os.clock() - began < 8 * 60 then
			mark(plr, "Fast")
		end
	end
	local all, n = true, 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRun") then
			n += 1
			all = all and p:GetAttribute("Escaped") == true
		end
	end
	local started = 0
	for _ in tally do
		started += 1
	end
	if all and n >= 2 and n == started and night >= 1 then
		for p in tally do
			mark(p, "Party")
		end
	end
end
function Errands.leave(plr: Player)
	waits[plr], lastThrow[plr] = nil, nil -- в tally он остаётся: ушедшего отряд не вывел
	Progress.leave(plr)
end

-- раз в полсекунды
local acc = 0
function Errands.update(dt: number)
	acc += dt
	if acc < 0.5 then
		return
	end
	acc = 0
	local every = Config.Moths[night]
	for plr, w in waits do
		if every and os.clock() - w.at > every and d.canAct(plr) and not plr:GetAttribute("Escaped") then
			w.at = os.clock() - every * 0.4 -- не помогло: в следующий раз прилетят скорее
			moths(plr, w)
			break -- путь ищем одному игроку за раз
		end
	end
	if d.brain.pose == "Loom" and not peace then
		for _, p in inGarden() do
			local feet = p:GetAttribute("Hidden") and d.feet(p)
			if feet and (feet - d.brain.pos).Magnitude < 9 then
				later(3.5, function()
					if p:GetAttribute("Hidden") and not p:GetAttribute("Caught") then
						mark(p, "Loom")
					end
				end)
			end
		end
	end
end

function Errands.start(deps: any)
	d = deps
	ITEMS = Instance.new("Folder")
	ITEMS.Name = "Items"
	ITEMS.Parent = workspace
	for _, n in CollectionService:GetTagged("Note") do
		if n:IsDescendantOf(workspace) then
			local id = n:GetAttribute("NoteId")
			local read = d.prompt(n, "Read", Config.Notes[id].Title.en, 7)
			read.Triggered:Connect(function(plr)
				if d.canAct(plr) and d.canReach(plr, read) and read.Enabled then
					Errands.read(plr, id)
				end
			end)
			table.insert(notes, { part = n, prompt = read, id = id })
		end
	end
	Extras = workspace:FindFirstChild("Extras")
	if not Extras then
		return -- старая карта: игра идёт без побочных дел
	end
	local function use(id: string, action: string, object: string, hold: number)
		local m = Extras:FindFirstChild(id)
		local p: Prop = { model = m, prompt = d.prompt(m.PromptPart, action, object, 7.5, hold), pos = m.PromptPart.Position }
		p.prompt.Enabled = false
		p.prompt.Triggered:Connect(function(plr)
			if p.prompt.Enabled and d.canAct(plr) and d.canReach(plr, p.prompt) then
				WORK[id](plr, p)
			end
		end)
		props[id] = p
	end
	use("Bell", "Ring", "Chapel Bell", 1.2)
	use("MusicBox", "Wind Up", "Music Box", 1.5)
	use("Scarecrow", "Turn", "Scarecrow", 1)
	use("Flowers", "Pick Up", "White Flowers", 0)
	use("Grave", "Lay Flowers", "Fresh Grave", 1.5)
	use("Frame", "Put Together", "Empty Frame", 2)
	use("Well", "Haul Up", "Old Well", 3)
	for _, m in Extras.Burrows:GetChildren() do
		local at = m.PromptPart.Position
		local b = { model = m, prompt = d.prompt(m.PromptPart, "Fill In", "Burrow", 7, 3), pos = Vector3.new(at.X, 0, at.Z), open = false }
		b.prompt.Triggered:Connect(function(plr)
			if b.open and d.canAct(plr) and d.canReach(plr, b.prompt) then
				fill(plr, b)
			end
		end)
		setBurrow(b, false, false)
		table.insert(burrows, b)
	end
end

return Errands
