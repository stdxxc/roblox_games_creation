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
	["He hears running from across the garden. Walking, only up close."] = "Бег он слышит через весь сад. Шаг — только рядом.",
	["Candles go out when he is near."] = "Свечи гаснут, когда он близко.",
	["Turn a corner first. Then hide."] = "Сначала сверните за угол. Потом прячьтесь.",
	["The gate is behind the maze. The keys are everywhere."] = "Калитка за лабиринтом. Ключи — везде.",
	["On the harder nights he looks inside wardrobes."] = "В трудные ночи он заглядывает в шкафы.",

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
	["Go Outside"] = "Выйти в сад",
	["Garden Journal"] = "Садовый журнал",

	-- игровая панель
	["Run through the gate!"] = "Бегите через калитку!",
	["Unlock the old gate behind the maze"] = "Откройте старую калитку за лабиринтом",
	["Find the keys: {n} / {total}"] = "Найдите ключи: {n} / {total}",
	["No respawns left"] = "Возрождений не осталось",
	["Shared respawns: {n}"] = "Возрождений на всех: {n}",
	["Respawns: {n}"] = "Возрождений: {n}",
	["Keys: {n}"] = "Ключей: {n}",
	["Tap “Leave”"] = "Нажмите «Выйти»",
	["[E] Leave"] = "[E] Выйти",
	["Click to put away"] = "Нажмите, чтобы убрать",
	["Run"] = "Бег",
	["Crouch"] = "Красться",
	["Light"] = "Свет",
	["Leave"] = "Выйти",
	["Next"] = "Дальше",

	-- сообщения в забеге
	["Watching through the eyes of {name}"] = "Вы смотрите глазами: {name}",
	["Watching through the eyes of {name}. “Next” to switch"] = "Вы смотрите глазами: {name}. «Дальше» — другой",
	["Watching through the eyes of {name}. E to switch"] = "Вы смотрите глазами: {name}. E — другой",
	["The last key. To the gate!"] = "Последний ключ. К калитке!",
	["{name} found a key: {n} of {total}"] = "{name} находит ключ — {n} из {total}",
	["Keys still missing: {n}"] = "Не хватает ключей: {n}",
	["The gate is open. He knows."] = "Калитка открыта. Он знает.",
	["{name} stays in the garden"] = "{name} остаётся в саду",
	["The Gardener caught {name}"] = "Садовник поймал: {name}",
	["{name} made it out. {n} seconds left."] = "{name} за калиткой. Осталось {n} секунд.",

	-- титры
	["Night {n}. {night}"] = "Ночь {n}. {night}",
	["YOU STAY IN THE GARDEN"] = "ВЫ ОСТАЛИСЬ В САДУ",
	["There are no respawns left."] = "Возрождений больше нет.",
	["HE FOUND YOU"] = "ОН НАШЁЛ ВАС",
	["That was the last respawn."] = "Это было последнее возрождение.",
	["YOU ESCAPED"] = "ВЫ СБЕЖАЛИ",
	["The gate creaks shut behind you.\nIn the attic window, the light goes out."] = "Калитка скрипнула и закрылась за спиной.\nВ окне чердака погас свет.",
	["THE GARDEN KEEPS YOU"] = "САД ОСТАВИЛ ВАС СЕБЕ",
	["You will wake up in the gatehouse."] = "Вы очнётесь в сторожке.",
	["TOO LATE"] = "ВЫ НЕ УСПЕЛИ",
	["Someone got out, but the gate is locked again."] = "Кто-то выбрался, но калитка снова заперта.",
	["THE NIGHT IS OVER"] = "НОЧЬ КОНЧИЛАСЬ",
	["The gate is locked again. Until next time."] = "Калитка снова заперта. До следующего раза.",

	-- сторожка
	["The journal on the table: night and party. The door: the garden."] = "В журнале на столе — ночь и отряд. За дверью — сад.",
	["The garden is taken. Wait until the run ends."] = "Сад занят. Дождитесь, пока закончится забег.",
	["Someone is already in this garden. Finding you another one…"] = "В этом саду уже кто-то есть. Ищем вам другой…",
	["That didn't work. Please try again."] = "Не получилось. Попробуйте ещё раз.",
	["Only the party leader can open the door."] = "Дверь открывает тот, кто собрал отряд.",
	["{name} is still loading"] = "{name} ещё загружается",
	["The party is full."] = "В отряде больше нет места.",
	["Which Night"] = "Какая ночь",
	["Solo"] = "Соло",
	["Party"] = "Пати",
	["Party: {n} of {max}"] = "Отряд: {n} из {max}",
	["Party: {names}"] = "Отряд: {names}",
	["{name} (leader)"] = "{name} — ведёт",
	["Going alone"] = "Идёте в одиночку",
	["Speed"] = "Скорость",
	["Mind"] = "Ум",
	["Senses"] = "Чутьё",
	["Everyone signed up for the party goes. Respawns are shared, and every area holds more keys."] = "Идут все, кто записался в отряд. Запас возрождений общий, а ключей больше во всех зонах.",
	["Just you and him. No one to distract him, no one to find a key for you."] = "Только вы и он. Никто не отвлечёт его и не найдёт ключ за вас.",
	["The leader picks the night."] = "Ночь выбирает тот, кто ведёт.",
	["Waiting for the leader"] = "Ждём того, кто ведёт",
	["On-screen buttons: run, crouch, light."] = "Кнопки на экране: бег, красться, свет.",
	["Shift: run      C: crouch\nF: flashlight      E: interact"] = "Shift — бег      C — красться\nF — фонарик      E — взаимодействие",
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
