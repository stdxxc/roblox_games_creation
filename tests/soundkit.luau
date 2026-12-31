-- SoundKit: список звуков полный, ползунки меняют громкость на ходу, панель работает. lune run tests/soundkit.luau
local fs, luau, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Fake = require("./fake")
local new, Obj, signal = Fake.new, Fake.Obj, Fake.signal
local bad = 0
local function check(ok, text) if not ok then bad += 1 print("  ОШИБКА: " .. text) end end
local function near(a, b) return math.abs(a - b) < 1e-3 end
local function load(path, env) return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env, injectGlobals = true })() end

---------------------------------------------------------------- поддельный Roblox
local GUI = { Frame = true, TextLabel = true, TextButton = true, TextBox = true, ScrollingFrame = true }
Obj.IsA = function(o, c) return o.ClassName == c or c == "GuiObject" and GUI[o.ClassName] == true end
Obj.GetAttributes = function(o) return table.clone(rawget(o, "a")) end
Obj.Destroy = function(o) o.gone = true local p = rawget(o, "p").Parent if p then local k = rawget(p, "kids") local i = table.find(k, o) if i then table.remove(k, i) end end end
Obj.Clone = function(o) return o end
Obj.IsFocused = function() return false end
Obj.Play = function(o) o.IsPlaying = true end
local index = Obj.__index
Obj.__index = function(t, k)
	local v = index(t, k)
	if v == nil and (k == "Changed" or k == "ChildAdded" or k == "FocusLost" or k == "Unloading" or k == "Click") then v = signal() rawget(t, "p")[k] = v end
	if v == nil then for _, c in rawget(t, "kids") do if c.Name == k then return c end end end
	return v
end
local later = {}
local function flush() local q = later later = {} for _, f in q do f() end end
local store = new("ReplicatedStorage", { Name = "ReplicatedStorage" })
local shared = new("Folder", { Name = "Shared", Parent = store })
local files = { "Config", "SoundPack", "MusicPack", "SoundList", "SoundKit" }
for _, n in files do new("ModuleScript", { Name = n, Parent = shared }) end
local audio = new("SoundService", { Name = "SoundService" })
local running, fetched = false, {}
local services = {
	ReplicatedStorage = store, SoundService = audio, Debris = { AddItem = function() end },
	ContentProvider = { PreloadAsync = function(_, _, f) f(nil, "Success") end },
	ChangeHistoryService = { TryBeginRecording = function(_, n) fetched.undo = n return "id" end, FinishRecording = function(_, _, how) fetched.done = how end },
	HttpService = {
		JSONEncode = function(_, v) return require("@lune/serde").encode("json", v) end,
		JSONDecode = function(_, v) return require("@lune/serde").decode("json", v) end,
	},
	RunService = { IsRunning = function() return running end, Heartbeat = signal() },
}
local made = {}
local env
env = {
	game = { GetService = function(_, n) return services[n] or error("нет службы") end, PlaceId = 1, Name = "Game" }, Enum = Fake.Enum, Instance = { new = function(c) return new(c) end },
	NumberRange = roblox.NumberRange, UDim2 = roblox.UDim2, UDim = roblox.UDim, Vector2 = roblox.Vector2, Color3 = roblox.Color3, workspace = { Terrain = new("Terrain") }, warn = function(...) check(false, `предупреждение {...}`) end,
	task = { spawn = function(f, ...) f(...) end, defer = function(f) table.insert(later, f) end, delay = function() end, wait = function() end },
	DockWidgetPluginGuiInfo = { new = function() end }, typeof = function(v) return roblox and typeof(v) end,
}
local modules = {}
env.require = function(m)
	if m.Name == "Link" then return modules.Link end
	if not modules[m.Name] then
		local e = table.clone(env)
		e.script = { Parent = shared }
		modules[m.Name] = load(`src/shared/{m.Name}.luau`, e)
	end
	return modules[m.Name]
end

---------------------------------------------------------------- список
local Config, List = env.require(shared.Config), env.require(shared.SoundList)
local Packs = { env.require(shared.SoundPack), env.require(shared.MusicPack) }
local keys, parts, titles = {}, {}, {}
for _, part in List do
	check(not parts[part.Key], "раздел повторяется: " .. part.Key)
	parts[part.Key] = true
	for _, s in part.Sounds do
		check(not keys[s.Key] and not titles[s.Title], "звук повторяется: " .. s.Key)
		keys[s.Key], titles[s.Title] = s, true
		local n = s.Sound or s.Key
		check(Config.Sounds[n] ~= nil and (Packs[1][n] or Packs[2][n]), `{s.Key}: нет записи {n}`)
		check(not (s.Sound and Config.Sounds[s.Key]), s.Key .. ": имя занято записью")
	end
end
for n, d in Config.Sounds do
	check(keys[n] or n == "Chase", n .. ": звука нет в SoundList, ползунка не будет") -- Chase — запасной, его ползунок «Погоня»
	if d.Loop and keys[n] then check(keys[n].NoPitch, n .. ": у петли высоты нет") end
end
local used = {}
for _, f in fs.readDir("src/client") do
	for line in string.gmatch(fs.readFile("src/client/" .. f), "[^\n]+") do
		if string.find(line, "Sounds%.%a+%(") or string.find(line, "loud%(") then
			for k in string.gmatch(string.gsub(line, '[~=]= "%w+"', ""), '"(%u%w+)"') do used[k] = true end
		end
	end
end
for k, s in keys do
	if s.Sound then check(used[k], k .. ": ползунок есть, а в игре его никто не слушает") end
end
for k in used do check(keys[k] or Config.Sounds[k] or k == "Attachment", k .. ": в коде такой ключ есть, а в SoundList нет") end

---------------------------------------------------------------- игра
local Kit = env.require(shared.SoundKit)
check(near(Kit.volume("Thunder"), 1) and near(Kit.pitch("Thunder"), 1), "без папки настроек громкость не 1")
env.script = { Parent = shared }
local Sounds = load("src/client/Sounds.luau", env)
Sounds.prepare()
local early = Sounds.make("Rain")
check(early.SoundGroup and near(early.SoundGroup.Volume, 1), "у звука нет группы")
local set = new("Configuration", { Name = "SoundSettings", Parent = store })
store.ChildAdded:Fire(set)
set:SetAttribute("Rain", 0.5) set:SetAttribute("All_Weather", 0.5)
check(near(early.SoundGroup.Volume, 0.25), "ползунок не меняет уже играющий дождь")
set:SetAttribute("All", 2)
check(near(early.SoundGroup.Volume, 0.5) and near(Sounds.make("Step").SoundGroup.Volume, 2), "общая громкость не работает")
set:SetAttribute("Shears", 0) set:SetAttribute("Shears_Pitch", 1.5)
local work, leaf = Sounds.play("Rustle", nil, 1, 2, "Shears"), Sounds.play("Rustle")
check(work.SoundGroup.Volume == 0 and near(work.PlaybackSpeed, 3), "ключ места не работает")
check(near(leaf.SoundGroup.Volume, 2) and near(leaf.PlaybackSpeed, 1), "чужой ползунок задел шорох листвы")
check(near(work.Volume, Config.Sounds.Rustle.Pack), "сама громкость звука изменилась")
set:SetAttribute("Rain", 99) check(near(Kit.own("Rain"), 3), "предел громкости")
set:SetAttribute("Rain", 0 / 0) check(near(Kit.own("Rain"), 1), "испорченное число")
set:SetAttribute("Rain", "x") check(near(Kit.own("Rain"), 1), "текст вместо числа")
for k in set:GetAttributes() do set:SetAttribute(k, nil) end

---------------------------------------------------------------- панель
local alive, sent, hook = false, {}, nil
modules.Link = { inTest = function() return false end, alive = function() return alive end, send = function(t) table.insert(sent, t) end, start = function(f) hook = f end }
local widget = new("Widget", { Enabled = false })
local button = new("Button") Obj.SetActive = function() end
local memory = {}
env.script = { Link = { Name = "Link" } }
env.plugin = {
	CreateToolbar = function() return { CreateButton = function() return button end } end, CreateDockWidgetPluginGuiAsync = function() return widget end,
	SetSetting = function(_, k, v) memory[k] = v end, GetSetting = function(_, k) return memory[k] end, Unloading = signal(),
}
load("sound-kit/plugin/init.server.luau", env)
button.Click:Fire()
check(widget.Enabled, "кнопка не открывает панель")
local function all(o, out) out = out or {} for _, c in rawget(o, "kids") do table.insert(out, c) all(c, out) end return out end
local function find(class, text) for _, o in all(widget) do if o.ClassName == class and o.Text and string.find(o.Text, text, 1, true) then return o end end return nil end
local function row(title) -- ползунок по подписи
	local r = {}
	local l = find("TextLabel", title)
	if not l then check(false, "нет ползунка " .. title) return nil end
	for _, c in rawget(l.Parent, "kids") do
		if c.ClassName == "TextBox" then r.value = c elseif c.ClassName == "TextButton" and c.Text == "" then r.track = c elseif c.ClassName == "TextButton" then r.play = c end
	end
	r.track.AbsolutePosition, r.track.AbsoluteSize = roblox.Vector2.new(100, 0), roblox.Vector2.new(200, 14)
	return r
end
for _, s in keys do check(find("TextLabel", s.Title), "в панели нет: " .. s.Title) end
local cover
for _, o in all(widget) do if o.ZIndex == 50 then cover = o end end
local function mouse(x, kind) return new("Input", { UserInputType = kind or "MouseButton1", UserInputState = "Begin", Position = roblox.Vector2.new(x, 0) }) end
local function drag(r, from, to)
	local m = mouse(from)
	r.track.InputBegan:Fire(m)
	check(cover.Visible, "накладка не ловит мышь")
	cover.InputChanged:Fire(mouse(to, "MouseMovement"))
	cover.InputEnded:Fire(mouse(to, "MouseMovement"))
	check(cover.Visible, "ползунок отпустило раньше времени")
	m.UserInputState = "End" m.Changed:Fire()
	check(not cover.Visible, "ползунок не отпускается")
	flush()
end
local t = row("Молния рядом")
drag(t, 200, 150)
check(near(set:GetAttribute("Thunder") or 0, 0.5) and t.value.Text == "50%", `середина левой половины: {set:GetAttribute("Thunder")}`)
check(fetched.undo and fetched.done == "Commit", "нет отмены через Ctrl+Z")
drag(t, 150, 250) check(near(set:GetAttribute("Thunder"), 2), "правая половина")
cover.InputChanged:Fire(mouse(100, "MouseMovement")) check(near(set:GetAttribute("Thunder"), 2), "ползунок едет за мышью после отпускания")
drag(t, 250, 201) check(set:GetAttribute("Thunder") == nil and t.value.Text == "100%", "у середины не прилипает к 100 %")
drag(t, 200, -50) check(set:GetAttribute("Thunder") == 0, "до тишины не доехать")
t.value.Text = "80 %" t.value.FocusLost:Fire() flush() check(near(set:GetAttribute("Thunder"), 0.8), "число вписать нельзя")
t.value.Text = "ерунда" t.value.FocusLost:Fire() check(t.value.Text == "80%", "после ерунды число не вернулось")
check(find("TextButton", "изменено: 1"), "в заголовке не видно, что изменено")
local function sounds() local n = {} for _, o in all(widget) do if o.ClassName == "Sound" then table.insert(n, o) end end return n end
t.play.Activated:Fire()
local s = sounds()[1]
check(s and s.IsPlaying and near(s.Volume, Config.Sounds.Thunder.Pack * 0.8) and near(s.PlaybackRegion.Min, Packs[1].Thunder[1][1]), "прослушивание")
drag(t, 200, 150) check(near(s.Volume, Config.Sounds.Thunder.Pack * 0.5), "слышимый звук не слушается ползунка")
row("Ладони по окну").play.Activated:Fire() check(#sounds() == 1 and s.gone, "два звука сразу")
row("Ладони по окну").play.Activated:Fire() check(#sounds() == 0, "повторное нажатие не останавливает")
row("Сова").value.Text = "0" row("Сова").value.FocusLost:Fire()
for _, o in all(widget) do if o.Text == "Сбросить раздел" then o.Activated:Fire() break end end
flush() check(set:GetAttribute("Thunder") == nil and set:GetAttribute("Owl") == 0, "сброс раздела")
find("TextButton", "Сбросить всё").Activated:Fire() check(next(set:GetAttributes()) == nil, "сброс всего")
-- настройки из теста
hook('L[["Rain",0.3]]', nil) check(set:GetAttribute("Rain") == nil, "редактор записал недокрученное")
hook('F[["Rain",0.3]]', nil) check(near(set:GetAttribute("Rain") or 0, 0.3), "настройка из теста не дошла")
running = true services.RunService.Heartbeat:Fire()
local r = row("Дождь на улице") cover = nil for _, o in all(widget) do if o.ZIndex == 50 then cover = o end end
fetched.undo = nil drag(r, 200, 150)
check(not fetched.undo and next(memory) ~= nil and string.sub(sent[#sent], 1, 1) == "F", "во время теста настройка не запомнилась")
set:SetAttribute("Rain", nil) running = false services.RunService.Heartbeat:Fire()
local back = find("TextButton", "Взять из теста") check(back, "нет кнопки «Взять из теста»")
if back then back.Activated:Fire() check(near(set:GetAttribute("Rain") or 0, 0.5) and next(memory) == nil, "«Взять из теста» не сработало") end
print("SoundKit")
print(bad == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {bad}`)
if bad > 0 then require("@lune/process").exit(1) end
