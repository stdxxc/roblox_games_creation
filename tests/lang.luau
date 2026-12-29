-- lune run tests/lang.luau — проверка языков: у каждого текста есть обе версии, ничего русского не осталось в коде.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local fails = 0
local function check(ok, msg)
	if not ok then
		fails += 1
		print("  ОШИБКА: " .. msg)
	end
end
local function load(path, env)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env or {}, injectGlobals = true })()
end
-- Lang на подделке Roblox: игрок с языком locale, в системе стоит system
local function lang(locale, system)
	local services = { LocalizationService = { RobloxLocaleId = system or "en-us" }, Players = { LocalPlayer = { LocaleId = locale } } }
	return load("src/Lang.luau", { game = { GetService = function(_, n) return services[n] end } })
end
local function cyrillic(s) return string.find(s, "[\208\209][\128-\191]") ~= nil end
local function slots(s)
	local out = {}
	for k in string.gmatch(s, "{(%w+)}") do table.insert(out, k) end
	table.sort(out)
	return table.concat(out, ",")
end
local function pair(en, ru)
	check(en ~= "" and not cyrillic(en), "русские буквы в английском тексте: " .. en)
	check(cyrillic(ru), "нет русского перевода: " .. en)
	check(slots(en) == slots(ru), "не совпадают места подстановки: " .. en)
	-- место на экране подобрано под русский текст
	check(utf8.len(en) <= math.max(utf8.len(ru) * 1.25, utf8.len(ru) + 8), "английский намного длиннее русского: " .. en)
end

print("Языки: выбор")
local ru, en = lang("ru-ru"), lang("en-us", "ru-ru")
check(ru.id == "ru" and not ru.auto, "русский игрок не получил русский")
check(en.id == "en" and en.auto, "язык игрока должен быть важнее языка системы")
check(lang("", "ru-ru").id == "ru" and lang("pt-br").id == "en" and lang("", "").id == "en", "неверный запасной язык")
check(ru.t("Keys: {n}", { n = 3 }) == "Ключей: 3" and en.t("Keys: {n}", { n = 3 }) == "Keys: 3", "подстановка сломана")
check(en.t("{name} is still loading", { name = "100%1 {n}" }) == "100%1 {n} is still loading", "имя игрока ломает подстановку")

print("Языки: словарь и код")
for a, b in load("src/shared/Words.luau") do -- клиент добавляет эти слова к словарю при запуске
	check(ru.RU[a] == nil, "слово и в Words, и в Lang: " .. a)
	ru.RU[a], en.RU[a] = b, b
end
for a, b in ru.RU do pair(a, b) end
local STRING = '"([^"\n]*)"'
local seen = {}
local function scan(path)
	for i, line in string.split(fs.readFile(path), "\n") do
		local code = string.gsub(line, "%s*%-%-.*$", "")
		if not string.find(code, "warn(", 1, true) and not string.find(line, "-- в лог", 1, true) then
			check(not (cyrillic(code)), `{path}:{i}: русский текст мимо Lang`)
		end
		for s in string.gmatch(code, STRING) do
			local text = string.gsub(s, "\\n", "\n")
			seen[text] = true
		end
		-- строка, отданная переводчику или показанная сервером, обязана быть в словаре
		for _, call in { "%f[%w]T%(" .. STRING, '"Toast", ' .. STRING, "%f[%w]prompt%([^\"]*" .. STRING, "%f[%w]prompt%([^\"]*\"[^\"]*\", " .. STRING } do
			for s in string.gmatch(code, call) do
				check(ru.RU[(string.gsub(s, "\\n", "\n"))] ~= nil, `{path}:{i}: нет в словаре: {s}`)
			end
		end
	end
end
for _, dir in { "src/client", "src/server" } do
	for _, f in fs.readDir(dir) do scan(dir .. "/" .. f) end
end
scan("src/Loading.client.luau")
for _, f in { "tools/build_map.luau", "tools/extras.luau", "src/shared/Places.luau" } do -- названия укрытий и мест
	for s in string.gmatch(fs.readFile(f), STRING) do seen[s] = true end
end
for _, a in load("src/shared/Places.luau", { Vector3 = {} }).Areas do check(ru.RU[a[1]] ~= nil, "место без перевода: " .. a[1]) end
for a in ru.RU do check(seen[a], "лишняя строка в словаре: " .. a) end

print("Языки: укрытия на карте")
local roblox = require("@lune/roblox")
local n = 0
for _, m in roblox.deserializeModel(fs.readFile("assets/Map.rbxmx"))[1]:GetDescendants() do
	local label = m:GetAttribute("Label")
	if label then
		n += 1
		check(ru.RU[label] ~= nil, "укрытие без перевода: " .. label)
	end
end
check(n > 0, "на карте не нашлось укрытий")

print("Языки: ночи и записки")
local Config = load("src/shared/Config.luau")
for i = 0, 5 do
	pair(Config.Nights[i].Name.en, Config.Nights[i].Name.ru)
	pair(Config.Nights[i].Text.en, Config.Nights[i].Text.ru)
end
for _, m in Config.Marks do
	pair(m.Name.en, m.Name.ru)
	pair(m.Text.en, m.Text.ru)
end
local titles = {}
for _, note in Config.Notes do
	pair(note.Title.en, note.Title.ru)
	pair(note.Text.en, note.Text.ru)
	table.insert(titles, note.Title)
end

print("Языки: подсказки у предметов")
local function signal() local s = { list = {} } function s:Connect(f) table.insert(self.list, f) end return s end
local function fakePrompt(action, object)
	local p, changed = { ActionText = action, ObjectText = object }, { ActionText = signal(), ObjectText = signal() }
	function p:IsA(c) return c == "ProximityPrompt" end
	function p:GetPropertyChangedSignal(k) return changed[k] end
	function p:Set(k, v) p[k] = v for _, f in changed[k].list do f() end end
	return p
end
local function world(L)
	local door, late = fakePrompt("Open", "Door"), fakePrompt("Read", "Torn Page")
	local root = { DescendantAdded = signal(), GetDescendants = function() return { door } end }
	L.prompts(root, titles)
	for _, f in root.DescendantAdded.list do f(late) end
	return door, late
end
local door, late = world(ru)
check(door.ActionText == "Открыть" and door.ObjectText == "Дверь", "подсказка двери не переведена")
door:Set("ActionText", "Close")
check(door.ActionText == "Закрыть", "после открытия двери подсказка не переведена")
check(late.ActionText == "Прочитать" and late.ObjectText == "Вырванная страница", "новая подсказка не переведена")
door, late = world(en)
check(door.ActionText == "Open" and late.ObjectText == "Torn Page", "английские подсказки изменились")

print(fails == 0 and "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" or `ОШИБОК: {fails}`)
if fails > 0 then require("@lune/process").exit(1) end
