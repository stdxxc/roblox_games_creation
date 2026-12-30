-- lune run tests/hub.luau [папка] — панель выбора ночи и вывески: запускает client/HubView на подделке интерфейса.
-- Проверяет, что при каждом круге видно нужное, кнопки не лезут друг на друга и на телефоне достаточно крупные.
-- С папкой ещё записывает туда разметку каждого вида, чтобы её можно было нарисовать.
local fs, luau, roblox, serde, process = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox"), require("@lune/serde"), require("@lune/process")
local fails = 0
local function check(ok, msg)
	if not ok then
		fails += 1
		print("  ОШИБКА: " .. msg)
	end
end
local function module(path, env)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env or {}, injectGlobals = true })()
end

---------------------------------------------------------------- подделка объектов
local function signal()
	local s = { list = {} }
	function s:Connect(f) table.insert(self.list, f) end
	function s:Fire(...) for _, f in table.clone(self.list) do f(...) end end
	return s
end
local order = 0
local Obj = {}
Obj.__index = function(t, k)
	local p = rawget(t, "p")
	if p[k] ~= nil then return p[k] end
	if Obj[k] then return Obj[k] end
	if k == "Activated" or k == "AttributeChanged" or k == "PlayerAdded" or k == "PlayerRemoving" then p[k] = signal() return p[k] end
	return nil
end
Obj.__newindex = function(t, k, v)
	rawget(t, "p")[k] = v
	local ch = rawget(t, "ch")[k]
	if ch then ch:Fire() end
	if k == "Parent" and v then table.insert(rawget(v, "kids"), t) end
end
local function new(class, props)
	order += 1
	local o = setmetatable({ p = { ClassName = class, order = order }, a = {}, ch = {}, ach = {}, kids = {} }, Obj)
	for k, v in props or {} do o[k] = v end
	return o
end
function Obj:GetAttribute(k) return rawget(self, "a")[k] end
function Obj:SetAttribute(k, v)
	local a = rawget(self, "a")
	if a[k] ~= v then
		a[k] = v
		if rawget(self, "ach")[k] then rawget(self, "ach")[k]:Fire() end
		self.AttributeChanged:Fire(k)
	end
end
function Obj:GetAttributeChangedSignal(k) local c = rawget(self, "ach") c[k] = c[k] or signal() return c[k] end
function Obj:GetPropertyChangedSignal(k) local c = rawget(self, "ch") c[k] = c[k] or signal() return c[k] end
function Obj:GetChildren() return table.clone(rawget(self, "kids")) end
function Obj:WaitForChild(n)
	for _, c in rawget(self, "kids") do if c.Name == n then return c end end
	error(`нет {n} в {self.Name}`)
end
function Obj:FindFirstChild(n) for _, c in rawget(self, "kids") do if c.Name == n then return c end end return nil end

---------------------------------------------------------------- игра: круги берём из настоящего зала
local ws = new("Workspace", { Name = "workspace" })
local map, hub = new("Folder", { Name = "Map", Parent = ws }), new("Folder", { Name = "Hub", Parent = ws })
local keySpots, padsF = new("Folder", { Name = "KeySpots", Parent = map }), new("Folder", { Name = "Pads", Parent = hub })
for _, s in serde.decode("json", fs.readFile("build/map.json")).spots do new("Part", { Name = "Spot", Parent = keySpots }):SetAttribute("Zone", s.zone) end
local real
for _, r in roblox.deserializeModel(fs.readFile("assets/Hub.rbxmx")) do real = r end
local kinds = {}
for _, m in real:FindFirstChild("Pads"):GetChildren() do
	local f = new("Model", { Name = m.Name, Parent = padsF })
	for k, v in m:GetAttributes() do f:SetAttribute(k, v) end
	f:SetAttribute("Room", m:GetAttribute("Max"))
	table.insert(kinds, m:GetAttribute("Kind"))
	for _, c in m:GetChildren() do
		local p = new(c.ClassName, { Name = c.Name, Transparency = c.ClassName == "Part" and c.Transparency or nil, Parent = f })
		local l = c:FindFirstChild("Light")
		if l then new(l.ClassName, { Name = "Light", Brightness = l.Brightness, Parent = p }) end
	end
end
check(table.concat(kinds, " ") == "Solo Solo Duo Duo Party Custom", "в зале не те круги: " .. table.concat(kinds, " "))
local spawn_, H = real:FindFirstChild("Spawn").CFrame, real:FindFirstChild("Pads"):GetChildren()
for i, a in H do -- круги не касаются друг друга и места появления
	local p, r = a.Spot.CFrame.Position, a:GetAttribute("Radius")
	check((p - spawn_.Position).Magnitude > r + 7, a.Name .. ": игрок появляется почти в круге")
	for j = i + 1, #H do check((p - H[j].Spot.CFrame.Position).Magnitude > r + H[j]:GetAttribute("Radius") + 1.5, `{a.Name} и {H[j].Name} слишком близко`) end
end

local players = {}
local function player(id, name)
	local p = new("Player", { UserId = id, DisplayName = name, LocaleId = "ru-ru", Name = name })
	p:SetAttribute("Night", 1)
	table.insert(players, p)
	return p
end
local me = player(1, "Stefan")
new("PlayerGui", { Name = "PlayerGui", Parent = me })
local Players = new("Players", { LocalPlayer = me })
Players.p.GetPlayers = function() return table.clone(players) end
local time_, loops = 1000, {}
ws.p.GetServerTimeNow = function() return time_ end

local full = new("ScreenGui", { Name = "full", AbsoluteSize = roblox.Vector2.new(844, 390) })
local EnumFake = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return v end }) end })
local FACES = { Scrawl = "Scrawl", Italic = "Italic", Slant = "Slant", Typed = "Typed", Label = "Label" }
local function make(class, props, parent)
	local o = new(class, { BackgroundTransparency = (class == "TextLabel" or class == "TextButton") and 1 or 0, BackgroundColor3 = roblox.Color3.new(), TextColor3 = roblox.Color3.fromRGB(222, 214, 196), Visible = true, ZIndex = 1, Text = "", FontFace = "Italic0" })
	for k, v in props do o[k] = v end
	o.Parent = parent or full
	return o
end
local storage = new("ReplicatedStorage")
local shared = new("Folder", { Name = "Shared", Parent = storage })
new("ModuleScript", { Name = "Config", Parent = shared }) new("ModuleScript", { Name = "Rules", Parent = shared }) new("ModuleScript", { Name = "Places", Parent = shared })
local first = new("ReplicatedFirst")
new("ModuleScript", { Name = "Lang", Parent = first })
local Config = module("src/shared/Config.luau")
local RU = module("src/Lang.luau", { game = { GetService = function(_, n) return n == "Players" and Players or { RobloxLocaleId = "ru-ru" } end } })
local mods = { Config = Config, Rules = module("src/shared/Rules.luau"), Lang = RU, UI = { make = make, FACES = FACES, full = full }, Sounds = { play = function() end } }
local sent = {}
local services = { Players = Players, ReplicatedStorage = storage, ReplicatedFirst = first, UserInputService = {}, GuiService = {}, HttpService = {}, SocialService = { CanSendGameInviteAsync = function() return true end } }
local Color, UDim2, UDim = roblox.Color3, roblox.UDim2, roblox.UDim
local HubView = module("src/client/HubView.luau", {
	game = { GetService = function(_, n) return services[n] end }, workspace = ws, Enum = EnumFake, Color3 = Color, UDim2 = UDim2, UDim = UDim, Vector2 = roblox.Vector2,
	script = { Parent = { UI = { Name = "UI" }, Sounds = { Name = "Sounds" } } }, require = function(m) return mods[m.Name] end,
	Instance = { new = function(c) return new(c) end },
	task = { spawn = function(f) table.insert(loops, coroutine.create(f)) coroutine.resume(loops[#loops]) end, wait = function() coroutine.yield() end },
})
local state = new("Folder")
state:SetAttribute("CanInvite", true)
HubView.start(state, { FireServer = function(_, ...) table.insert(sent, { ... }) end }, true)
local function tick(n)
	for _ = 1, n do for _, c in loops do
		if coroutine.status(c) == "suspended" then
			local ok, why = coroutine.resume(c)
			check(ok, tostring(why))
		end
	end end
end

---------------------------------------------------------------- раскладка: где что на экране
local function rects()
	local out, view = {}, full.AbsoluteSize
	local function walk(o, x, y, w, h, k)
		if o.Visible == false then return end
		local s, p, a = o.Size, o.Position or UDim2.new(), o.AnchorPoint or roblox.Vector2.new()
		if s then
			local W, H2 = s.X.Scale * w + s.X.Offset * k, s.Y.Scale * h + s.Y.Offset * k
			for _, c in rawget(o, "kids") do if c.ClassName == "UIScale" then k *= c.Scale W *= c.Scale H2 *= c.Scale end end
			x, y = x + p.X.Scale * w + p.X.Offset * k - a.X * W, y + p.Y.Scale * h + p.Y.Offset * k - a.Y * H2
			w, h = W, H2
			local edge, round
			for _, c in rawget(o, "kids") do
				if c.ClassName == "UIStroke" then edge = { c.Color, c.Transparency, c.Thickness } elseif c.ClassName == "UICorner" then round = true end
			end
			table.insert(out, { o = o, x = x, y = y, w = w, h = h, k = k, edge = edge, round = round })
		end
		for _, c in rawget(o, "kids") do walk(c, x, y, w, h, k) end
	end
	for _, c in rawget(full, "kids") do walk(c, 0, 0, view.X, view.Y, 1) end
	return out
end
local menu = rawget(full, "kids")[1]
local WIDE = { Scrawl = 0.36, Label = 0.47, Typed = 0.6, Italic = 0.56, Italic0 = 0.56 } -- ширина буквы в долях размера
local dir = process.args[1]
local function hex(c) return string.format("#%02x%02x%02x", c.R * 255, c.G * 255, c.B * 255) end
local function audit(name)
	for _, size in { { 844, 390, "phone" }, { 667, 375, "small" }, { 1920, 1080, "pc" } } do
		full.AbsoluteSize = roblox.Vector2.new(size[1], size[2])
		local list, dump = rects(), {}
		local buttons = {}
		for _, r in list do
			local o = r.o
			if o.ClassName == "TextButton" and o ~= menu and not o.Modal then
				table.insert(buttons, r)
				check(r.h >= 30 and r.w >= 30, `{name} {size[3]}: кнопка «{o.Text}» мала: {math.floor(r.w)}x{math.floor(r.h)}`)
				check(r.x >= 30 and r.y >= 3 and r.x + r.w <= size[1] - 30 and r.y + r.h <= size[2] - 3, `{name} {size[3]}: кнопка «{o.Text}» у самого края`)
			end
			if o.Text and o.Text ~= "" and o.TextSize then
				local lines = 0
				for _, l in string.split(o.Text, "\n") do lines += math.ceil(utf8.len(l) * o.TextSize * WIDE[o.FontFace] * r.k / math.max(1, r.w)) end
				check(o.TextTruncate or ((lines - 1) * 1.25 + 1) * o.TextSize * r.k <= r.h * 1.08, `{name} {size[3]}: не помещается «{o.Text}» ({lines} строк)`)
			end
			table.insert(dump, { x = r.x, y = r.y, w = r.w, h = r.h, bg = hex(o.BackgroundColor3), bt = o.BackgroundTransparency, text = o.Text, size = (o.TextSize or 0) * r.k, font = o.FontFace, color = hex(o.TextColor3), tt = o.TextTransparency or 0,
				ax = o.TextXAlignment or "Center", ay = o.TextYAlignment or "Center", z = o.ZIndex, round = r.round, edge = r.edge and { hex(r.edge[1]), r.edge[2] or 0, r.edge[3] * r.k } or nil })
		end
		for i, a in buttons do
			for j = i + 1, #buttons do
				local b = buttons[j]
				check(a.x + a.w <= b.x + 0.5 or b.x + b.w <= a.x + 0.5 or a.y + a.h <= b.y + 0.5 or b.y + b.h <= a.y + 0.5, `{name}: кнопки «{a.o.Text}» и «{b.o.Text}» перекрываются`)
			end
		end
		if dir then fs.writeFile(`{dir}/{name}_{size[3]}.json`, serde.encode("json", { w = size[1], h = size[2], items = dump })) end
	end
end
local function find(t) for _, r in rects() do if r.o.Text == t then return r.o end end return nil end
local function press(t)
	local o = find(t)
	check(o ~= nil, "нет кнопки «" .. t .. "»")
	if o then o.Activated:Fire() end
	return sent[#sent]
end
local function into(name, list, extra)
	local m = padsF:WaitForChild(name)
	for i, p in list do
		p:SetAttribute("Pad", name)
	end
	m:SetAttribute("Leader", list[1].UserId) m:SetAttribute("Count", #list) m:SetAttribute("Night", list[1]:GetAttribute("Night")) m:SetAttribute("Ends", 0)
	for k, v in extra or {} do m:SetAttribute(k, v) end
	return m
end
local function out(name)
	for _, p in players do if p:GetAttribute("Pad") == name then p:SetAttribute("Pad", nil) end end
	local m = padsF:WaitForChild(name)
	m:SetAttribute("Leader", 0) m:SetAttribute("Count", 0) m:SetAttribute("Ends", 0)
end

---------------------------------------------------------------- проверки
print("Зал: панель и вывески")
check(menu.Visible == false, "панель видна, хотя мы не в круге")
into("Solo1", { me })
check(menu.Visible and find("Соло") and find("Начать") and not find("Позвать друга") and find("Ключей: 6"), "соло: панель не та")
audit("solo")
local got = press("Начать")
check(got[1] == "Start", "кнопка «Начать» молчит")
press("Выйти из круга")
check(sent[#sent][1] == "Leave", "кнопка выхода молчит")
for _, r in rects() do -- карточка ночи 4
	if r.o.ClassName == "TextButton" and rawget(r.o, "kids")[3] and rawget(r.o, "kids")[3].Text == "4" then r.o.Activated:Fire() end
end
check(sent[#sent][1] == "Night" and sent[#sent][2] == 4, "карточка ночи не выбирает ночь")
me:SetAttribute("Night", 4)
check(find(Config.Nights[4].Text.ru) ~= nil, "описание ночи не поменялось")
out("Solo1")
check(not menu.Visible, "вышли из круга, а панель осталась")

local b, c, d, e = player(2, "Мария_2011"), player(3, "xX_DarkGardener_Xx"), player(4, "Лёша"), player(5, "Kate")
into("Party5", { me })
check(find("Нужен ещё один") and find("свободно"), "пати из одного: можно начать")
into("Party5", { me, b, c }, { Ends = time_ + 24 })
check(find("Начать  ·  24") and find("Мария_2011"), "нет отсчёта или имён")
tick(8)
check(find("Позвать друга"), "нет кнопки приглашения")
audit("party")
time_ += 10 tick(8)
check(find("Начать  ·  14"), "отсчёт стоит")
local wicks = 0
for i = 1, 4 do if padsF:WaitForChild("Party5"):WaitForChild("Wick" .. i).Transparency == 0 then wicks += 1 end end
check(wicks == 3, `в круге трое, а свечей горит {wicks}`)
me:SetAttribute("InRun", true)
check(not menu.Visible, "забег начался, а панель осталась")
me:SetAttribute("InRun", nil) out("Party5")

into("Custom6", { me, b }, { Max = 5, Friends = true })
check(find("Мест: 5") and find("Только друзья") and find("Своя пати"), "своя пати: нет настроек")
got = press("+") check(got[1] == "Size" and got[2] == 6, "кнопка + не та")
got = press("–") check(got[1] == "Size" and got[2] == 4, "кнопка − не та")
got = press("Только друзья") check(got[1] == "Friends" and got[2] == false, "переключатель друзей не тот")
check(padsF:WaitForChild("Custom6"):WaitForChild("Wax6").Transparency == 1, "лишняя свеча своей пати осталась")
audit("custom")
into("Custom6", { b, me, d, e }, { Max = 6 })
check(find("Ждём того, кто ведёт") and not find("+"), "не главный видит чужие кнопки")
audit("member")
out("Custom6")
tick(3)
print("Дневник: план, записки, достижения")
me:SetAttribute("Pad", nil)
for a, b in module("src/shared/Words.luau") do RU.RU[a] = b end
mods.Places = module("src/shared/Places.luau", { Vector3 = roblox.Vector3 })
local shownNote, bookName, beat
mods.UI.note = function(title) shownNote = title end
mods.UI.closeNote = function() shownNote = nil end
mods.UI.journal = function(label) bookName = label end
services.ContextActionService = { BindAction = function() end }
services.RunService = { Heartbeat = { Connect = function(_, f) beat = f end } }
local body = new("Model", { Name = "Body" })
new("Part", { Name = "HumanoidRootPart", Position = roblox.Vector3.new(-30, 4, 100), Parent = body })
me.Character = body
local may = true
local Journal = module("src/client/Journal.luau", {
	game = { GetService = function(_, n) return services[n] end }, Enum = EnumFake, Color3 = Color, UDim2 = UDim2, UDim = UDim, Vector2 = roblox.Vector2, Vector3 = roblox.Vector3,
	script = { Parent = { UI = { Name = "UI" }, Sounds = { Name = "Sounds" } } }, require = function(m) return mods[m.Name] end,
})
for _, k in { "Destroy" } do Obj[k] = function(o) o.Visible = false end end
local st = new("Folder")
Journal.start(st, function() return may end, true)
check(bookName == "Дневник", "кнопка дневника подписана не так")
Journal.toggle()
check(Journal.isOpen() and find("Побочные дела") == nil, "дневник не открылся")
audit("journal_hub")
me:SetAttribute("InRun", true)
for k, v in { Keys = 2, KeysTotal = 6, KeysHouse = 2, KeysYard = 1, KeysMaze = 1, Done = "Bell,Flowers", Scraps = 2, Burrows = 9, Marked = "50,4,-13;-130,3,-90;25,1,109" } do st:SetAttribute(k, v) end
beat()
check(find("Вы здесь: Лабиринт") ~= nil, "дневник не знает, где игрок")
audit("journal_garden")
for i = 1, #Config.Notes do me:SetAttribute("Found", (me:GetAttribute("Found") or "") .. "," .. i) end
press("Записки")
audit("journal_notes")
press(Config.Notes[16].Title.ru)
check(shownNote == Config.Notes[16].Title.ru, "записка не открывается из дневника")
me:SetAttribute("Found", "1,6")
check(find(Config.Notes[16].Title.ru) == nil, "в дневнике видно ненайденную записку")
audit("journal_notes_few")
me:SetAttribute("Marks", "Out1,Bell")
press("Достижения")
audit("journal_marks")
may = false beat()
check(not Journal.isOpen(), "дневник мешает, когда его надо закрыть")
print("Эффекты: колокол, бутылка, мотыльки, указатели")
do
	local V, C = roblox.Vector3, roblox.CFrame
	local clock, jobs, heard, seen = 0, {}, {}, {}
	local function later(s, f) table.insert(jobs, { t = clock + s, co = coroutine.create(f) }) end
	local function go(sec, each)
		for _ = 1, sec * 20 do
			clock += 0.05
			for i = #jobs, 1, -1 do
				if jobs[i].t <= clock then
					local co = table.remove(jobs, i).co
					local ok, wait = coroutine.resume(co)
					check(ok, tostring(wait))
					if ok and coroutine.status(co) ~= "dead" then table.insert(jobs, { t = clock + wait, co = co }) end
				end
			end
			if beat then beat(0.05) end
			if each then each() end
		end
	end
	local alive = 0
	local cam = new("Camera", { CFrame = C.new(0, 5, 30) })
	local ws2 = new("Workspace", { CurrentCamera = cam, Terrain = new("Terrain") })
	local ex = new("Folder", { Name = "Extras", Parent = ws2 })
	for _, r in roblox.deserializeModel(fs.readFile("assets/Extras.rbxmx")) do
		for _, d in r:GetDescendants() do
			if d.Name == "Plank" then new("Part", { Name = "Plank", Parent = ex }):SetAttribute("To", d:GetAttribute("To")) end
		end
	end
	Obj.GetDescendants = Obj.GetChildren
	Obj.IsA = function() return true end
	Obj.Destroy = function(o) if o.ClassName == "Part" and not o.gone then alive -= 1 end o.gone, o.Visible = true, false end
	local function sound(name, _, vol, pitch)
		check(Config.Sounds[name] ~= nil, "нет звука " .. name)
		check((vol or 1) > 0 and (pitch or 1) > 0.05, "звук " .. name .. " не слышно")
		heard[name] = (heard[name] or 0) + 1
		return {}
	end
	local music = false
	mods.Sounds.play, mods.Sounds.at, mods.Sounds.has = sound, sound, function(n) return music and Config.Sounds[n] ~= nil end
	for _, f in { "toast", "place", "items", "flash", "mark" } do mods.UI[f] = function(...) seen[f] = { ... } end end
	services.Debris = { AddItem = function() end }
	services.RunService = { Heartbeat = { Connect = function(_, f)
		beat = f
		return { Disconnect = function() beat = nil end }
	end } }
	local actions, sentT = {}, nil
	services.ContextActionService = { BindAction = function(_, n, f) actions[n] = f end, UnbindAction = function(_, n) actions[n] = nil end, SetTitle = function() end }
	me:SetAttribute("InRun", nil)
	local G = module("src/client/Garden.luau", {
		game = { GetService = function(_, n) return services[n] end }, workspace = ws2, Enum = EnumFake, Color3 = Color, UDim2 = UDim2, UDim = UDim, Vector2 = roblox.Vector2, Vector3 = V, CFrame = C,
		script = { Parent = { UI = { Name = "UI" }, Sounds = { Name = "Sounds" } } }, require = function(m) return mods[m.Name] end,
		Instance = { new = function(c) if c == "Part" then alive += 1 end return new(c) end }, os = { clock = function() return clock end },
		task = { spawn = function(f) later(0, f) end, delay = later, wait = coroutine.yield },
	})
	local st2 = new("Folder")
	G.start(st2, { FireServer = function(_, ...) sentT = { ... } end }, true, function() end, function() return true end)
	local texts = {}
	for _, g in rawget(me:WaitForChild("PlayerGui"):WaitForChild("Signs"), "kids") do table.insert(texts, rawget(g, "kids")[1] and rawget(g, "kids")[1].Text or "") end
	check(#texts == 32, `на указателях надписей {#texts}`)
	check(actions.Throw == nil, "кнопка броска без бутылок")
	me:SetAttribute("InRun", true) me:SetAttribute("Bottles", 2)
	check(actions.Throw ~= nil and seen.items[1] == 2, "нет кнопки броска")
	actions.Throw(nil, "Begin")
	check(sentT and sentT[1] == "Throw", "кнопка броска молчит")
	me:SetAttribute("Bottles", 0)
	check(actions.Throw == nil, "кнопка броска осталась")
	st2:SetAttribute("Night", 1)
	later(0, function() st2:SetAttribute("Phase", "Playing") end) -- в Roblox событие идёт своей нитью
	go(2) check(seen.place and seen.place[1] == "Лабиринт", "название места не показано")
	go(30) check(seen.toast and string.find(seen.toast[1], "дневник", 1, true), "о дневнике не сказали")
	G.handlers.Bell(V.new(-136, 4, -74)) G.handlers.Box(V.new(-26, 16, -9)) go(16)
	check(heard.Key >= 30 and not heard.Toll, "колокол или шкатулка молчат без музыкального набора")
	music, heard.Key = true, nil
	G.handlers.Bell(V.new(-136, 4, -74)) G.handlers.Box(V.new(-26, 16, -9)) go(16)
	check(heard.Toll == 5 and heard.BoxTune == 1 and not heard.Key, "колокол или шкатулка звучат по-старому")
	local before = alive
	G.handlers.Bottle(V.new(0, 5, 20), V.new(0, 12, 48), 0.6, V.new(0, 0.3, 48)) go(1)
	check(beat == nil and alive == before + 9, "брошенная бутылка не разбилась") -- осколки убирает Debris
	G.handlers.Burrow(V.new(10, 0, 30)) go(3)
	check(G.shake > 0.5, "рядом с норой земля не дрожит")
	G.handlers.Filled(V.new(10, 0, 30)) G.handlers.Flashed(me, V.new(0, 0, 0)) G.handlers.Took("Scrap")
	check(seen.flash[1] == 1, "вспышки не видно")
	for _, m in Config.Marks do G.handlers.Mark(m.Id) check(seen.mark[2] == m.Name.ru, "достижение не показано: " .. m.Id) end
	-- мотыльки: ждут отставшего, ведут до конца пути и пропадают
	before = alive
	local way = {}
	for i = 0, 12 do table.insert(way, V.new(i * 6, 0, 30)) end
	G.handlers.Moths(way)
	check(alive == before + 10, "мотыльков не видно")
	for _ = 1, 200 do clock += 0.05 G.update(0.05, V.new(0, 5, 30)) end
	check(alive == before + 10, "мотыльки не дождались")
	local x = 0
	for _ = 1, 200 do clock += 0.05 x = math.min(72, x + 0.6) G.update(0.05, V.new(x, 5, 30)) end
	check(alive == before, "мотыльки не улетели, долетев")
end
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then process.exit(1) end
