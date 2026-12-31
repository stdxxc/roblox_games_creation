-- lune run tests/ui.luau [папка] — игровая панель, список задач, управление на телефоне, обучение.
-- Проверяет, что середина экрана свободна и ничего не налезает друг на друга; с папкой пишет разметку для рисования.
local fs, luau, roblox, serde, process = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox"), require("@lune/serde"), require("@lune/process")
local Fake = require("./fake")
local new, Obj, EnumFake = Fake.new, Fake.Obj, Fake.Enum
local V2, V3, UDim2, UDim, Color = roblox.Vector2, roblox.Vector3, roblox.UDim2, roblox.UDim, roblox.Color3
local fails = 0
local function check(ok, msg)
	if not ok then fails += 1 print("  ОШИБКА: " .. msg) end
end
local function module(path, env) return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env or {}, injectGlobals = true })() end
function Obj:Destroy()
	local up = rawget(self, "p").Parent
	if up then local k = rawget(up, "kids") table.remove(k, table.find(k, self)) rawget(self, "p").Parent = nil end
end
function Obj:IsA(c) local n = self.ClassName return c == "GuiObject" and (n == "Frame" or n == "TextLabel" or n == "TextButton" or n == "ImageLabel") or c == n end

local clock, jobs = 0, {}
local function later(s, f, ...) local a = { ... } table.insert(jobs, { t = clock + s, co = coroutine.create(function() f(table.unpack(a)) end) }) end
local function go(sec)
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
	end
end

local function build(touch, locale)
	table.clear(jobs)
	local pg = new("PlayerGui", { Name = "PlayerGui" })
	local me = new("Player", { LocaleId = locale, DisplayName = "Stefan", moved = V3.new() })
	pg.Parent = me
	me.p.Move = function(_, v) me.p.moved = v end
	local names = {}
	for _, n in { "Config", "Icons", "UI", "Sounds", "Lang", "Shared", "Tasks" } do names[n] = { Name = n } end
	local shared = { WaitForChild = function(_, n) return names[n] end }
	local uis = new("UserInputService", { TouchEnabled = touch, KeyboardEnabled = not touch })
	local shown = Fake.signal()
	uis.p.GetStringForKeyCode = function(_, k) return k end
	local services = {
		Players = { LocalPlayer = me }, ReplicatedFirst = { WaitForChild = function() return names.Lang end }, ReplicatedStorage = { WaitForChild = function() return shared end },
		UserInputService = uis, GuiService = {}, ProximityPromptService = { PromptShown = shown },
		TweenService = { Create = function(_, i, info, props) return { Play = function() for k, v in props do i[k] = v end end, Cancel = function() end } end },
		LocalizationService = { RobloxLocaleId = locale },
	}
	local game_ = { GetService = function(_, n) return services[n] end }
	local mods = { Config = module("src/shared/Config.luau"), Icons = module("src/shared/Icons.luau") }
	mods.Lang = module("src/Lang.luau", { game = game_ })
	for a, b in module("src/shared/Words.luau") do mods.Lang.RU[a] = b end
	local env = {
		game = game_, Enum = EnumFake, Color3 = Color, UDim2 = UDim2, UDim = UDim, Vector2 = V2, Vector3 = V3, ColorSequence = roblox.ColorSequence, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		TweenInfo = { new = function(t) return t end }, Font = { new = function(f) return string.match(f, "(%w+)%.json") end, fromEnum = function(f) return f end },
		Random = { new = function() local r = 5 return { NextNumber = function(_, a, b) r = (r * 1103515245 + 12345) % 2147483648 return a + (b - a) * r / 2147483648 end } end },
		Instance = { new = function(c) return new(c, { Visible = true, ZIndex = 1, AbsoluteSize = V2.new(300, 220), AbsolutePosition = V2.new(), Text = c ~= "Frame" and c ~= "ImageLabel" and "" or nil, BackgroundTransparency = 0, BackgroundColor3 = Color.new(), TextColor3 = Color.new() }) end },
		task = { spawn = function(f, ...) later(0, f, ...) end, delay = later, wait = coroutine.yield }, os = { clock = function() return clock end },
		script = { Parent = names }, require = function(m) return mods[m.Name] end,
	}
	mods.UI = module("src/client/UI.luau", env)
	mods.Tasks = module("src/client/Tasks.luau", env)
	return { me = me, pg = pg, UI = mods.UI, Tasks = mods.Tasks, Touch = module("src/client/Touch.luau", env), Guide = module("src/client/Guide.luau", env), Prompts = module("src/client/Prompts.luau", env), shown = shown, pg = pg, T = mods.Lang.t, uis = uis, touch = touch, Config = mods.Config }
end

-- экраны: размер, отступы под вырез слева-справа и снизу
local SCREENS = { phone = { 844, 390, 59, 21 }, small = { 667, 375, 0, 0 }, tablet = { 1024, 768, 0, 0 }, pc = { 1920, 1080, 0, 0 } }
local WIDE = { AmaticSC = 0.36, RobotoMono = 0.6, Merriweather = 0.6, Ubuntu = 0.55 }
local dir = process.args[1]
local function hex(c) return string.format("#%02x%02x%02x", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255)) end
local function measure(w, screen, name)
	local s = SCREENS[screen]
	local all, dump = {}, {}
	for _, layer in { "HorrorUnder", "Horror", "HorrorFull", "HorrorTop" } do
		local g, safe = w.pg:WaitForChild(layer), layer == "Horror"
		g.AbsoluteSize = safe and V2.new(s[1] - 2 * s[3], s[2] - s[4]) or V2.new(s[1], s[2])
		for _, r in Fake.rects(g) do if r.o.Active then r.o.AbsoluteSize = V2.new(r.w, r.h) end end -- джойстик расставляет себя сам
		for _, r in Fake.rects(g) do
			local o = r.o
			if safe then r.x += s[3] end
			r.layer = layer
			table.insert(all, r)
			table.insert(dump, { layer = layer, x = r.x, y = r.y, w = r.w, h = r.h, bg = hex(o.BackgroundColor3), bt = o.BackgroundTransparency, text = o.Text, size = (o.TextSize or 0) * r.k, font = o.FontFace or "Ubuntu", color = hex(o.TextColor3), tt = o.TextTransparency or 0,
				ax = o.TextXAlignment or "Center", ay = o.TextYAlignment or "Center", z = o.ZIndex, round = r.round, edge = r.edge and { hex(r.edge[1]), r.edge[2] or 0, r.edge[3] * r.k } or nil,
				icon = o.ImageRectOffset and { o.ImageRectOffset.X, o.ImageRectOffset.Y, hex(o.ImageColor3), o.ImageTransparency or 0 } or nil })
		end
	end
	if dir and name then fs.writeFile(`{dir}/{name}_{screen}.json`, serde.encode("json", { w = s[1], h = s[2], items = dump })) end
	return all, s
end
local function solid(r) -- то, что действительно видно
	local o = r.o
	return (o.ClassName == "ImageLabel" and (o.ImageTransparency or 0) < 0.95) or (o.Text and o.Text ~= "" and (o.TextTransparency or 0) < 0.95) or (r.round and o.BackgroundTransparency < 0.95)
end
local function tight(r) -- у надписи место занимает текст, а не вся рамка
	local o = r.o
	if not (o.Text and o.Text ~= "" and o.TextSize) then return r.x, r.y, r.w, r.h end
	local tw = math.min(r.w, utf8.len(o.Text) * o.TextSize * r.k * (WIDE[o.FontFace] or 0.55))
	return o.TextXAlignment == "Left" and r.x or o.TextXAlignment == "Right" and r.x + r.w - tw or r.x + (r.w - tw) / 2, r.y, tw, r.h
end
local function audit(w, screen, name, open)
	local all, s = measure(w, screen, name)
	local list = {}
	for _, r in all do if r.layer == "Horror" and solid(r) then table.insert(list, r) end end
	for i, r in list do
		local x, y, a, b = tight(r)
		local what = `{name} {screen}: «{r.o.Text ~= "" and r.o.Text or r.o.ClassName}»`
		check(x >= -1 and y >= -1 and x + a <= s[1] + 1 and y + b <= s[2] + 1, what .. " вылез за экран")
		check(open or not (x < s[1] * 0.61 and x + a > s[1] * 0.39 and y < s[2] * 0.82 and y + b > s[2] * 0.22), what .. " закрывает середину")
		if r.o.Text and r.o.Text ~= "" then
			local lines = math.ceil(utf8.len(r.o.Text) * r.o.TextSize * (WIDE[r.o.FontFace] or 0.55) / r.w)
			check(lines * r.o.TextSize * 1.15 <= r.h * 1.1, what .. " не помещается")
		end
		for j = i + 1, #list do
			local q = list[j]
			local up, same = q.o, false
			while up do up = rawget(up, "p") and up.Parent if up == r.o then same = true end end
			if not same and up == nil then
				local sib = r.o.Parent == q.o.Parent and r.o.Parent and r.o.Parent.Name == nil and r.o.Parent.ClassName == "TextButton"
				local x2, y2, a2, b2 = tight(q)
				local circles = r.round and q.round and math.abs(a - b) < 1 and math.abs(a2 - b2) < 1 and math.sqrt((x + a / 2 - x2 - a2 / 2) ^ 2 + (y + b / 2 - y2 - b2 / 2) ^ 2) >= (a + a2) / 2
				check(sib or circles or x + a <= x2 + 0.5 or x2 + a2 <= x + 0.5 or y + b <= y2 + 0.5 or y2 + b2 <= y + 0.5, what .. ` налезает на «{q.o.Text ~= "" and q.o.Text or q.o.ClassName}»`)
			end
		end
	end
	return all
end

print("Интерфейс: сердечки, задачи, события")
local KINDS = { { "phone", true }, { "small", true }, { "tablet", true }, { "pc", false } }
for _, k in KINDS do for _, locale in { "ru-ru", "en-us" } do
	local screen, touch = k[1], k[2]
	local tag = locale == "ru-ru" and "" or "en_"
	local w = build(touch, locale)
	local UI, T = w.UI, w.T
	local st = new("Folder")
	local sent = {}
	UI.journal(touch and "" or "J", function() table.insert(sent, "journal") end)
	w.Tasks.start(st)
	local acts = {}
	for _, n in { "run", "crouch", "light", "throw", "leave", "next" } do acts[n] = function() table.insert(sent, n) end end
	if touch then w.Touch.start(acts) end
	local function show(mode, on) if touch then w.Touch.show(mode, on or {}) end end
	show("walk", {})
	audit(w, screen, tag .. "hub")
	check(#w.Tasks.list() == 0, "в сторожке список должен быть пуст")
	-- забег: худший случай, всё сразу
	w.me:SetAttribute("InRun", true)
	for a, v in { Keys = 2, KeysTotal = 10, Lives = 3, Scraps = 2, Flowers = true, Burrows = 9, Marked = "1,2,3", Done = "" } do st:SetAttribute(a, v) end
	w.Tasks.burrow()
	UI.newRun() UI.lives(3, false) UI.lives(2, false) UI.showHud(true)
	UI.items(3, true, touch) UI.stamina(0.6)
	UI.event("Music", T("A music box plays")) UI.event("Gate", T("{name} made it out: {n} sec", { name = "xX_DarkGardener_Xx", n = 45 }))
	UI.place(T("Upstairs Hall"))
	go(1)
	show("walk", { run = true, garden = true, light = true, bottles = 3 })
	audit(w, screen, tag .. "run_full")
	UI.event("Bell", T("The bell is ringing")) UI.event("Bell", T("The bell is ringing"))
	local n, bells = 0, 0
	for _, r in measure(w, screen) do
		local s = r.layer == "Horror" and r.o.Text
		if s == T("The bell is ringing") then bells += 1 elseif s == T("A music box plays") or s and string.find(s, "xX_") then n += 1 end
	end
	check(n == 1 and bells == 1, `событий на экране: колоколов {bells}, старых {n}`)
	st:SetAttribute("Done", "Flowers") go(1)
	local ticks = 0
	for _, q in w.Tasks.list() do if q.done then ticks += 1 end end
	check(ticks == 1, "сделанное дело не отмечено галочкой")
	go(8)
	check(#w.Tasks.list() == 3, `сделанное дело осталось в списке: {#w.Tasks.list()}`)
	-- обычный случай: начало ночи, отряд
	for a, v in { Scraps = 0, Flowers = false, Burrows = 0, Marked = "", Done = "", Keys = 0 } do st:SetAttribute(a, v) end
	UI.newRun() UI.lives(6, true) UI.lives(5, true) UI.items(0, false, touch) UI.stamina(1)
	go(4)
	check(#w.Tasks.list() == 1, "в начале ночи в списке должна быть только главная цель")
	show("walk", { garden = true, bottles = 0 })
	audit(w, screen, tag .. "run_start")
	UI.event("Key", T("{name} found a key", { name = "xX_DarkGardener_Xx" })) UI.mark(T("Achievement"), "Своих не бросаем") go(1)
	audit(w, screen, tag .. "prize") go(6)
	UI.newRun() UI.lives(12, true) audit(w, screen) -- больше восьми: одно сердечко и число
	go(6)
	for _, r in measure(w, screen) do check(r.o.Text ~= T("The bell is ringing"), "событие не погасло") end
	st:SetAttribute("GateOpen", true) check(w.Tasks.list()[1].hot, "открытая калитка не выделена")
	-- укрытие и напарник
	UI.newRun() UI.lives(2, false) UI.hide("Closet", touch) show("hide")
	audit(w, screen, tag .. "hide")
	UI.hide(nil) UI.showHud(false) UI.caption(T(touch and "Watching: {name}" or "Watching: {name}   [E]", { name = "xX_DarkGardener_Xx" })) show("watch", { many = true })
	audit(w, screen, tag .. "watch") UI.caption(nil)
	-- обучение
	show("none")
	local closed = false
	w.Guide.open(touch, function() closed = true end)
	local ok, s = nil, SCREENS[screen]
	for _, r in measure(w, screen, tag .. "guide") do
		local o = r.o
		if r.layer == "HorrorTop" and o.Text and o.Text ~= "" and o.TextSize then
			if o.Text == T("Got it") then ok = o end
			check(r.y >= 0 and r.y + r.h <= s[2] and r.x >= s[3] * 0.8 and r.x + r.w <= s[1] - s[3] * 0.8, `обучение {screen}: «{o.Text}» вылезло`)
			local lines = math.ceil(utf8.len(o.Text) * o.TextSize * r.k * (WIDE[o.FontFace] or 0.55) / r.w)
			check(lines * o.TextSize * r.k * 1.15 <= r.h * 1.1, `обучение {screen}: «{o.Text}» не помещается`)
			check(o.TextSize * r.k >= 10.5, `обучение {screen}: «{o.Text}» слишком мелко`)
		end
	end
	check(w.Guide.isOpen() and ok, "обучение не открылось")
	ok.Activated:Fire()
	check(closed and not w.Guide.isOpen(), "обучение не закрывается")
end end

print("Управление на телефоне")
do
	local w = build(true, "ru-ru")
	local log = {}
	local acts = {}
	for _, n in { "run", "crouch", "light", "throw", "leave", "next" } do acts[n] = function() table.insert(log, n) end end
	w.Touch.start(acts)
	measure(w, "phone")
	local zone, buttons
	buttons = {}
	for _, o in rawget(w.UI.gui, "kids") do if o.Active then zone = o elseif o.ClassName == "TextButton" then table.insert(buttons, o) end end
	zone.AbsoluteSize, zone.AbsolutePosition = V2.new(261, 221), V2.new(59, 148)
	local function finger(x, y, t) return { UserInputType = t or "Touch", UserInputState = "Begin", Position = V3.new(x, y, 0) } end
	w.Touch.show("walk", { garden = true, bottles = 1 })
	local f = finger(160, 280)
	zone.InputBegan:Fire(f) w.Touch.show("walk", { garden = true, bottles = 1 })
	check(w.me.moved.Magnitude == 0, "джойстик тянет сам, без движения пальца")
	f.Position = V3.new(160, 200, 0) w.uis.InputChanged:Fire(f) w.Touch.show("walk", { garden = true, bottles = 1 })
	check(w.me.moved.Z < -0.99 and math.abs(w.me.moved.X) < 0.01, "палец вверх, а идём не вперёд: " .. tostring(w.me.moved))
	local other = finger(700, 100) w.uis.InputChanged:Fire(other) w.uis.InputEnded:Fire(other) w.Touch.show("walk", { garden = true, bottles = 1 })
	check(w.me.moved.Z < -0.99, "второй палец сбил джойстик")
	f.Position = V3.new(185, 280, 0) w.uis.InputChanged:Fire(f) w.Touch.show("walk", { garden = true, bottles = 1 })
	check(w.me.moved.X > 0.2 and w.me.moved.X < 0.8, "слабое отклонение должно быть медленным шагом")
	w.uis.InputEnded:Fire(f)
	check(w.me.moved.Magnitude == 0, "отпустили джойстик, а игрок идёт")
	f.Position = V3.new(160, 280, 0) zone.InputBegan:Fire(f) f.Position = V3.new(185, 280, 0) w.uis.InputChanged:Fire(f) w.Touch.show("walk", { run = true })
	check(w.me.moved.Magnitude > 0.99, "бег при слабом отклонении не быстрее шага")
	w.uis.InputEnded:Fire(f)
	local function stood(sec, run, moving) local off = false for _ = 1, sec * 20 do off = w.Touch.rested(0.05, run, moving) or off end return off end
	check(not stood(9, false, false) and not stood(1, true, false), "постоял, включил бег, а он сразу выключился")
	check(not stood(5, true, true) and not stood(1, true, false), "бег пропал от короткой остановки")
	check(stood(2, true, false), "стоит на месте, а бег всё включён")
	local function run() for _, b in buttons do if b.Visible and b.Position.X.Offset == -68 then for _, c in b:GetChildren() do if c.ClassName == "ImageLabel" then return c.ImageTransparency end end end end end
	w.Touch.show("walk", { run = true }) local on = run()
	w.Touch.show("walk", {}) local off = run()
	w.Touch.show("walk", { winded = true }) local tired = run()
	check(on < off and off < tired, "по кнопке бега не видно, включён он или игрок выдохся")
	zone.InputBegan:Fire(f) f.Position = V3.new(160, 200, 0) w.uis.InputChanged:Fire(f) w.Touch.show("walk", {})
	local slid = finger(0, 0) slid.UserInputState = "Change"
	table.clear(log)
	for _, b in buttons do if b.Visible then b.InputBegan:Fire(slid) end end
	check(#log == 0, "кнопка сработала от пальца, который по ней проехал")
	w.Touch.show("none", {})
	check(w.me.moved.Magnitude == 0, "экран закрыт титром, а игрок идёт")
	w.Touch.show("walk", { garden = true, bottles = 1 })
	table.clear(log)
	for _, b in buttons do if b.Visible then b.InputBegan:Fire(finger(0, 0)) end end
	table.sort(log)
	check(table.concat(log, " ") == "crouch light run throw", "в саду не те кнопки: " .. table.concat(log, " "))
	for _, m in { { "hide", {}, "leave" }, { "watch", { many = true }, "next" }, { "watch", {}, "" }, { "walk", {}, "crouch run" } } do
		clock += 1 w.Touch.show(m[1], m[2]) table.clear(log)
		for _, b in buttons do if b.Visible then b.InputBegan:Fire(finger(0, 0)) end end
		table.sort(log)
		check(table.concat(log, " ") == m[3], `{m[1]}: не те кнопки: {table.concat(log, " ")}`)
	end
end
print("Бег на телефоне: от кнопки до скорости")
for _, engine in { false, true } do -- engine — сообщает ли движок, что персонаж идёт (MoveDirection); бег не должен от этого зависеть
	local w = build(true, "ru-ru")
	local src = fs.readFile("src/client/init.client.luau")
	local function cut(a, b) local i = assert(string.find(src, a, 1, true), a) return string.sub(src, i, assert(string.find(src, b, i, true), b) - 1) end
	local hum = { Parent = true, MoveDirection = V3.new(), RootPart = { AssemblyLinearVelocity = V3.new(), Position = V3.new() } }
	local no = function() return false end
	local plr = { GetAttribute = function(_, k) return k == "BootDone" end }
	local step = luau.load(luau.compile([[
		local hum, Touch, UI, plr, Config, no, touch = ...
		local sprinting, crouching, winded, stamina = false, false, false, Config.StaminaMax
		local view, scareCam, warm, scene, watching, torchOn, canLeave, bobT, offY, lastStep = nil, nil, nil, nil, false, false, false, 0, 0, 0
		local World, Journal, Guide, inRun, mates = { inHouse = no }, { isOpen = no }, { isOpen = no }, function() return true end, function() return {} end
		local UserInputService, Act, Garden = {}, { FireServer = no }, { throw = no }
		local function switchTorch() end
		local function leaveHide() end
		local function nextMate() end
		]] .. cut("local function setCrouch(", "local Pass, Sink") .. cut("if touch then\n	Touch.start({", "---------------------------------------------------------------- запуск мира") .. [[
		return function(dt)
		]] .. cut("	-- движение, выносливость, покачивание", "	Garden.update(dt") .. " end"), { environment = { Vector3 = V3 }, injectGlobals = true })(hum, w.Touch, w.UI, plr, w.Config, no, true)
	local zone, run
	for _, o in rawget(w.UI.gui, "kids") do
		if o.Active then zone = o elseif o.ClassName == "TextButton" and o.Position and o.Position.X.Offset == -68 and not run then run = o end
	end
	zone.AbsoluteSize, zone.AbsolutePosition = V2.new(261, 221), V2.new(59, 148)
	local function finger(x, y) return { UserInputType = "Touch", UserInputState = "Begin", Position = V3.new(x, y, 0) } end
	local function frames(sec) for _ = 1, sec * 20 do clock += 0.05 step(0.05) if engine then hum.MoveDirection = w.me.moved end end return hum.WalkSpeed end
	check(frames(0.5) == w.Config.WalkSpeed, "без кнопки скорость не шаг")
	local f = finger(160, 280) zone.InputBegan:Fire(f) f.Position = V3.new(185, 280, 0) w.uis.InputChanged:Fire(f)
	check(frames(0.5) == w.Config.WalkSpeed, "без кнопки уже бежит")
	run.InputBegan:Fire(finger(700, 320))
	check(frames(1) == w.Config.SprintSpeed, "нажали «Бег» на ходу, а скорость прежняя")
	w.uis.InputEnded:Fire(f)
	frames(0.5)
	f = finger(160, 280) zone.InputBegan:Fire(f) f.Position = V3.new(160, 200, 0) w.uis.InputChanged:Fire(f)
	check(frames(0.5) == w.Config.SprintSpeed, "переставили палец, а бег пропал")
	run.InputBegan:Fire(finger(700, 320))
	check(frames(0.5) == w.Config.WalkSpeed, "второе нажатие не выключает бег")
	run.InputBegan:Fire(finger(700, 320)) run.InputBegan:Fire(finger(700, 320)) -- одно касание, о котором сообщили дважды
	check(frames(0.5) == w.Config.SprintSpeed, "двойное сообщение об одном касании гасит бег")
end
print("Курсор: только для окон")
do
	local w = build(false, "ru-ru")
	check(not w.UI.windowOpen(), "окон нет, а курсор показан")
	w.Guide.open(false, function() end)
	check(w.UI.windowOpen(), "открыто обучение, а курсора нет")
	for _, g in w.pg:GetChildren() do if g.Name == "HorrorTop" then for _, o in g:GetChildren() do o:Destroy() end end end
	check(not w.UI.windowOpen(), "обучение закрыто, а курсор остался")
	w.UI.note("Т", "т", "Hand")
	check(w.UI.windowOpen(), "открыта записка, а курсора нет")
	w.UI.closeNote()
	check(not w.UI.windowOpen(), "записка убрана, а курсор остался")
end
print("Подсказки у предметов: нажать или держать")
for _, touch in { true, false } do for _, locale in { "ru-ru", "en-us" } do
	local w = build(touch, locale)
	w.Prompts.start()
	local layer
	for _, g in w.pg:GetChildren() do if g.Name == "Prompts" then layer = g end end
	local function open(hold)
		local p = new("ProximityPrompt", { Name = "p", Style = "Custom", ActionText = "Открыть", ObjectText = "Дверь", HoldDuration = hold, KeyboardKeyCode = "E", PromptButtonHoldBegan = Fake.signal(), PromptButtonHoldEnded = Fake.signal(), PromptHidden = { Wait = function() coroutine.yield(1e9) end } })
		later(0, function() w.shown:Fire(p, touch and "Touch" or "Keyboard") end) go(0.1)
		local kids = layer:GetChildren()
		return p, kids[#kids]
	end
	local function texts(g) -- подписи под кругом сверху вниз
		local list = {}
		for _, o in g:GetChildren() do if o.ClassName == "TextLabel" then table.insert(list, o) end end
		table.sort(list, function(a, b) return a.Position.Y.Offset < b.Position.Y.Offset end)
		return list
	end
	local press, hold = w.T("press"), w.T("hold")
	check(press ~= hold and (locale == "en-us" or press == "нажать" and hold == "держать"), "нет перевода «нажать» или «держать»")
	local tap, a = open(0)
	local gate, b = open(2.5)
	check(texts(a)[1].Text == press, "у двери не сказано, что её надо нажать")
	check(texts(b)[1].Text == hold, "у калитки не сказано, что надо держать")
	for _, g in { a, b } do
		local button
		for _, o in g:GetChildren() do if o.ClassName == "TextButton" then button = o end end
		local y = button.Position.Y.Offset + button.Size.Y.Offset / 2
		for i, l in texts(g) do
			check(l.Position.Y.Offset >= y, "подпись налезла на то, что выше") y = l.Position.Y.Offset + l.Size.Y.Offset
			check(i > 1 or l.TextTransparency >= 0.4 and l.TextSize < texts(g)[2].TextSize, "приписка должна быть мелкой и полупрозрачной")
		end
		check(y <= g.Size.Y.Offset, "подпись вылезла из рамки")
	end
	tap.HoldDuration = 1
	check(texts(a)[1].Text == hold, "удержание поменялось, а приписка нет")
end end
print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then process.exit(1) end
