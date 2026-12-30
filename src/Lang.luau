-- Язык игры. В коде тексты английские, у игроков с русским Roblox они заменяются на русские из RU ниже.
-- Остальные языки может добавить автоперевод Roblox: он берёт английский текст.
-- Длинные тексты (ночи, записки) лежат парами { en = ..., ru = ... } в shared/Config.
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")

local LANGUAGE = "auto" -- "auto" — по языку игрока; "en" или "ru" — всегда этот, удобно для проверки и съёмки роликов

local Lang = {}

-- {name} — место для подстановки, в обеих строках имена одинаковые
local RU: { [string]: string } = {
	-- экран загрузки
	["LATE GATE"] = "ПОСЛЕДНЯЯ КАЛИТКА",
	["He hears you run"] = "Он слышит бег",
	["Candles go out near him"] = "Рядом с ним гаснут свечи",
	["Sometimes he checks the wardrobes"] = "Иногда он заглядывает в шкафы",

	-- подсказки у предметов: сервер ставит английский текст, клиент переводит
	["Open"] = "Открыть",
	["Close"] = "Закрыть",
	["Door"] = "Дверь",
	["Hide"] = "Спрятаться",
	["Wardrobe"] = "Шкаф",
	["Under the Bed"] = "Под кроватью",
	["Barrel"] = "Бочка",
	["Water Barrel"] = "Бочка с водой",
	["Garden Barrel"] = "Садовая бочка",
	["Thick Bush"] = "Густой куст",
	["Sarcophagus"] = "Саркофаг",
	["Read"] = "Прочитать",
	["Unlock"] = "Открыть замки",
	["Old Gate"] = "Старая калитка",
	["Take"] = "Взять",
	["Rusty Key"] = "Ржавый ключ",

	-- игровая панель
	["No respawns left"] = "Возрождений не осталось",
	["Shared respawns: {n}"] = "Возрождений на всех: {n}",
	["Respawns: {n}"] = "Возрождений: {n}",
	["Keys: {n}"] = "Ключей: {n}",
	["[E] Leave"] = "[E] Выйти",
	["Click to put away"] = "Нажмите, чтобы убрать",
	["Run"] = "Бег",
	["Crouch"] = "Красться",
	["Light"] = "Свет",

	-- сообщения в забеге
	["Watching: {name}"] = "Глазами: {name}",
	["Watching: {name}   [E]"] = "Глазами: {name}   [E]",
	["{name} found a key"] = "{name} находит ключ",
	["Keys still missing: {n}"] = "Не хватает ключей: {n}",
	["The gate is open"] = "Калитка открыта",
	["{name} stays in the garden"] = "{name} остаётся в саду",
	["{name} was caught"] = "Пойман: {name}",
	["{name} made it out: {n} sec"] = "{name} за калиткой: {n} с",

	-- титры
	["Night {n}. {night}"] = "Ночь {n}. {night}",
	["YOU STAY IN THE GARDEN"] = "ВЫ ОСТАЛИСЬ В САДУ",
	["There are no respawns left."] = "Возрождений больше нет.",
	["HE FOUND YOU"] = "ОН НАШЁЛ ВАС",
	["YOU ESCAPED"] = "ВЫ СБЕЖАЛИ",
	["The gate creaks shut behind you.\nIn the attic window, the light goes out."] = "Калитка скрипнула и закрылась за спиной.\nВ окне чердака погас свет.",
	["THE GARDEN KEEPS YOU"] = "САД ОСТАВИЛ ВАС СЕБЕ",
	["You wake in the gatehouse."] = "Вы очнётесь в сторожке.",
	["TOO LATE"] = "ВЫ НЕ УСПЕЛИ",
	["Someone got out, but the gate is locked again."] = "Кто-то выбрался, но калитка снова заперта.",
	["THE NIGHT IS OVER"] = "НОЧЬ КОНЧИЛАСЬ",
	["The gate is locked again. Until next time."] = "Калитка снова заперта. До следующего раза.",

	-- сторожка
	["Party of 2"] = "Пати на двоих",
	["Custom Party"] = "Своя пати",
	["Places: {n}"] = "Мест: {n}",
	["Friends only"] = "Только друзья",
	["Open to everyone"] = "Пускать всех",
	["empty place"] = "свободно",
	["Step Out"] = "Выйти из круга",
	["Start"] = "Начать",
	["Waiting for one more"] = "Нужен ещё один",
	["Step into the circle"] = "Встаньте в круг",
	["Night {n}"] = "Ночь {n}",
	["Night {n}. Friends only"] = "Ночь {n}. Только друзья",
	["Night {n}. Starts in {sec}"] = "Ночь {n}. Начало через {sec}",
	["This circle is full. Try another one."] = "В этом круге нет места. Встаньте в другой.",
	["Only friends of {name} can join this party."] = "В эту пати пускают только друзей игрока {name}.",
	["Invite a Friend"] = "Позвать друга",
	["Get out of the garden together"] = "Выберитесь из сада вместе",
	["The garden is busy"] = "Сад сейчас занят",
	["Finding another garden…"] = "Ищем другой сад…",
	["That didn't work"] = "Не получилось",
	["Solo"] = "Соло",
	["Party"] = "Пати",
	["Waiting for the leader"] = "Ждём того, кто ведёт",
	["To return to the gatehouse mid-run: Roblox menu, Reset Character."] = "Вернуться в сторожку посреди забега: меню Roblox, кнопка Reset Character.",
}
Lang.RU = RU

local function detect(): string
	if LANGUAGE ~= "auto" then
		return LANGUAGE
	end
	local plr = Players.LocalPlayer
	local id = plr and plr.LocaleId or ""
	if id == "" then
		id = LocalizationService.RobloxLocaleId
	end
	return string.sub(string.lower(id), 1, 2) == "ru" and "ru" or "en"
end
Lang.id = detect()
-- русский текст уже готов: автоперевод Roblox не должен ни собирать его, ни трогать
Lang.auto = Lang.id ~= "ru"

-- английская строка -> строка на языке игрока; args заполняет места {name}
function Lang.t(text: string, args: { [string]: any }?): string
	local s = Lang.id == "ru" and RU[text] or text
	if args then
		s = string.gsub(s, "{(%w+)}", args :: any)
	end
	return s
end

-- пара { en = ..., ru = ... } из Config
function Lang.of(pair: { en: string, ru: string }): string
	return Lang.id == "ru" and pair.ru or pair.en
end

-- подсказки (ProximityPrompt) общие для всех игроков, поэтому каждый клиент переводит их у себя
function Lang.prompts(root: Instance, extra: { { en: string, ru: string } })
	if Lang.id ~= "ru" then
		return
	end
	for _, pair in extra do
		RU[pair.en] = pair.ru
	end
	local function add(p: Instance)
		if not p:IsA("ProximityPrompt") then
			return
		end
		p.AutoLocalize = false
		for _, k in { "ActionText", "ObjectText" } do
			local function swap()
				local ru = RU[(p :: any)[k]]
				if ru then
					(p :: any)[k] = ru
				end
			end
			p:GetPropertyChangedSignal(k):Connect(swap) -- у двери сервер меняет «открыть» и «закрыть»
			swap()
		end
	end
	root.DescendantAdded:Connect(add)
	for _, d in root:GetDescendants() do
		add(d)
	end
end

return Lang
