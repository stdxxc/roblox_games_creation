-- Весь интерфейс строится кодом.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Icons = require(Shared:WaitForChild("Icons")) :: any
local T = Lang.t

local UI = {}
local FONT = Enum.Font.Ubuntu -- ближе всего к Verdana из тех, что есть в Roblox; Verdana в нём нет
-- Берём только шрифты, в которых есть русские буквы; остальные Roblox молча подменяет.
local function face(name: string, weight: Enum.FontWeight?, italic: boolean?): Font
	return Font.new(`rbxasset://fonts/families/{name}.json`, weight or Enum.FontWeight.Regular, italic and Enum.FontStyle.Italic or Enum.FontStyle.Normal)
end
local FACES = {
	Scrawl = face("AmaticSC", Enum.FontWeight.Bold), -- от руки: мел на вывесках, записки впопыхах
	Diary = face("Merriweather", nil, true), -- страница дневника
	Slant = face("Ubuntu", nil, true), -- обрывок страницы
	Typed = face("RobotoMono"), -- учёт: журнал Садовника
	Label = face("Ubuntu", Enum.FontWeight.Medium), -- кнопки, цифры, титры; остальной текст — FONT
}
UI.FACES = FACES
local PAPER, DIM, RED = Color3.fromRGB(222, 214, 196), Color3.fromRGB(150, 144, 130), Color3.fromRGB(150, 28, 24)

-- Три слоя. Экранные кнопки Roblox живут на слое 0, поэтому всё, что рисуется поверх мира, лежит под ними.
-- Затемнения идут до самых краёв экрана, под вырез камеры; текст и кнопки остаются в безопасной зоне.
local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local g = Instance.new("ScreenGui")
	g.Name, g.ResetOnSpawn, g.DisplayOrder, g.ScreenInsets = name, false, order, insets
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return g
end
local under = layer("HorrorUnder", -10, Enum.ScreenInsets.None) -- виньетка и вид из укрытий
local gui = layer("Horror", 5, Enum.ScreenInsets.DeviceSafeInsets) -- панель, сообщения, «Выйти»
local full = layer("HorrorFull", 10, Enum.ScreenInsets.None) -- записка, журнал, чёрный экран
UI.top = layer("HorrorTop", 110, Enum.ScreenInsets.None) -- обучение: оно бывает и поверх экрана загрузки (его слой 100)

local windows = {} -- окна, которым нужна мышь: у них у всех Modal
local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class) :: any
	if i:IsA("GuiObject") then
		i.BorderSizePixel = 0
		i.BackgroundColor3 = Color3.new()
	end
	if i:IsA("TextLabel") or i:IsA("TextButton") then
		i.BackgroundTransparency = 1
		i.Font = FONT
		i.TextColor3 = PAPER
		i.TextSize = 20
		i.TextStrokeTransparency = 0.7
		i.AutoLocalize = Lang.auto
	end
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent or gui
	if props.Modal then
		table.insert(windows, i)
	end
	return i
end
function UI.windowOpen(): boolean
	for _, w in windows do
		if w.Parent and w.Visible then
			return true
		end
	end
	return false
end
local function tween(i: Instance, t: number, props: { [string]: any })
	local tw = TweenService:Create(i, TweenInfo.new(t, Enum.EasingStyle.Sine), props)
	tw:Play()
	return tw
end

---------------------------------------------------------------- виньетка
local edges = {}
for _, e in {
	{ UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0), 90 },
	{ UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0.68), -90 },
	{ UDim2.fromScale(0.26, 1), UDim2.fromScale(0, 0), 0 },
	{ UDim2.fromScale(0.26, 1), UDim2.fromScale(0.74, 0), 180 },
} do
	local f = make("Frame", { Size = e[1], Position = e[2], ZIndex = 1 }, under)
	make("UIGradient", {
		Rotation = e[3],
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
	}, f)
	table.insert(edges, f)
end
-- k: 0..1 — насколько близко опасность
function UI.danger(k: number)
	for _, f in edges do
		f.BackgroundColor3 = Color3.new(0.3 * k, 0, 0)
		f.BackgroundTransparency = 0.55 - 0.45 * k
	end
end

---------------------------------------------------------------- значки и круглые кнопки: один вид у джойстика, кнопок и подсказок
local TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local SMALL = TOUCH and 12 or 14 -- кегль всех мелких подписей поверх игры
local NIGHT, HEART, AMBER = Color3.fromRGB(16, 14, 13), Color3.fromRGB(172, 50, 42), Color3.fromRGB(232, 190, 96)
function UI.icon(name: string, props: { [string]: any }, parent: Instance?): any
	local i = make("ImageLabel", { BackgroundTransparency = 1, Image = Config.Icons, ImageRectSize = Vector2.new(Icons.Cell, Icons.Cell), ImageColor3 = PAPER }, parent)
	UI.setIcon(i, name)
	for k, v in props do
		i[k] = v
	end
	return i
end
function UI.setIcon(i: any, name: string)
	i.ImageRectOffset = Vector2.new(Icons.At[name][1], Icons.At[name][2])
end
-- d — поперечник; что внутри, решает тот, кто зовёт
function UI.round(class: string, d: number, props: { [string]: any }, parent: Instance?): (any, any)
	local b = make(class, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(d, d) }, parent)
	b.BackgroundColor3, b.BackgroundTransparency = NIGHT, 0.62
	if class == "TextButton" then
		b.AutoButtonColor, b.Text = false, ""
	end
	for k, v in props do
		b[k] = v
	end
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, b)
	return b, make("UIStroke", { Color = PAPER, Transparency = 0.7, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
end

---------------------------------------------------------------- игровая панель
-- Середина экрана всегда свободна. Слева вверху дневник, сердечки и вещи; справа вверху задачи и под ними события;
-- у нижнего края полоска дыхания и название места.
local hud = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2 })
local DOT = {
	Size = UDim2.fromOffset(4, 4), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = PAPER, BackgroundTransparency = 0.5, ZIndex = 2,
}
make("Frame", DOT, hud)
local lodgeDot = make("Frame", DOT) -- тот же прицел в сторожке, где остальной панели нет
lodgeDot.Visible = false
function UI.aim(on: boolean)
	lodgeDot.Visible = on
end
function UI.showHud(on: boolean)
	hud.Visible = on
end

-- Сердечки — запас возрождений. Потраченное остаётся разбитым контуром. В отряде запас общий:
-- сердечки нанизаны на одну нить, а перед ними значок отряда.
local MANY = 6 -- больше — одно сердечко и число
local function hearts(size: number, z: number, props: { [string]: any }, parent: Instance?): (number, number, boolean) -> ()
	local box = make("Frame", { BackgroundTransparency = 1, ZIndex = z }, parent)
	for k, v in props do
		box[k] = v
	end
	local people = UI.icon("People", { Size = UDim2.fromOffset(size, size), ImageTransparency = 0.35, ZIndex = z }, box)
	local thread = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = HEART, BackgroundTransparency = 0.5, ZIndex = z }, box)
	local list = {}
	for i = 1, MANY do
		list[i] = UI.icon("Heart", { Size = UDim2.fromOffset(size, size), ZIndex = z + 1 }, box)
	end
	local more = make("TextLabel", { Size = UDim2.fromOffset(40, size), TextSize = size * 0.8, TextXAlignment = "Left", FontFace = FACES.Label, ZIndex = z }, box)
	local last: number? = nil
	return function(left: number, max: number, party: boolean)
		local many = max > MANY
		local shown = many and 1 or math.max(max, 1)
		local from, step = party and size + 9 or 0, size + 5
		box.Size = UDim2.fromOffset(from + shown * step - 5 + (many and 42 or 0), size)
		people.Visible, thread.Visible = party, party and shown > 1
		thread.Position, thread.Size = UDim2.new(0, from + size / 2, 0.5, 0), UDim2.fromOffset((shown - 1) * step, 2)
		more.Visible, more.Text, more.Position = many, "×" .. left, UDim2.fromOffset(from + size + 5, 0)
		for i, h in list do
			local alive = i <= left
			h.Visible, h.Position = i <= shown, UDim2.fromOffset(from + (i - 1) * step, 0)
			UI.setIcon(h, alive and "Heart" or "HeartGone")
			local color, clear = alive and HEART or DIM, alive and 0.1 or 0.5
			if last and (i <= last) ~= alive then -- только что разбилось или появилось
				h.ImageColor3, h.ImageTransparency = alive and Color3.new(1, 1, 1) or Color3.fromRGB(255, 70, 50), 0
				tween(h, 2.5, { ImageColor3 = color, ImageTransparency = clear })
			else
				h.ImageColor3, h.ImageTransparency = color, clear
			end
		end
		last = left
	end
end
local drawLives = hearts(20, 2, { Position = UDim2.fromOffset(74, 64) }, hud)
local maxLives = 0
function UI.lives(left: number, party: boolean)
	maxLives = math.max(maxLives, left)
	drawLives(left, maxLives, party)
end
function UI.newRun()
	maxLives = 0
end

-- вещи с собой: бутылки (на телефоне их число написано на кнопке броска) и вспышка
local bottleIcon = UI.icon("Bottle", { Position = UDim2.fromOffset(74, 90), Size = UDim2.fromOffset(20, 20), ImageTransparency = 0.25, Visible = false, ZIndex = 2 }, hud)
local bottleText = make("TextLabel", { Position = UDim2.fromOffset(95, 90), Size = UDim2.fromOffset(60, 20), TextSize = 15, TextXAlignment = "Left", FontFace = FACES.Label, Text = "", ZIndex = 2 }, hud)
local flashIcon = UI.icon("Flash", { Size = UDim2.fromOffset(20, 20), ImageColor3 = AMBER, ImageTransparency = 0.15, Visible = false, ZIndex = 2 }, hud)
function UI.items(bottles: number, flash: boolean, touch: boolean)
	local n = touch and 0 or bottles
	bottleIcon.Visible, bottleText.Text = n > 0, n > 0 and `×{n}  [Q]` or ""
	flashIcon.Visible, flashIcon.Position = flash, UDim2.fromOffset(n > 0 and 158 or 74, 90)
end

local bar = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(180, 3), BackgroundColor3 = PAPER, BackgroundTransparency = 1, ZIndex = 2,
}, hud)
function UI.stamina(k: number)
	bar.Size = UDim2.fromOffset(180 * k, 3)
	bar.BackgroundColor3 = k < 0.25 and RED or PAPER
	bar.BackgroundTransparency = k > 0.99 and 1 or 0.35
end
-- название места: мелко, у нижнего края; появляется и тает
local place = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(0.34, 0, 0, 18), TextSize = SMALL + 1, Text = "",
	TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 2,
}, hud)
local placeId = 0
function UI.place(name: string)
	placeId += 1
	local id = placeId
	place.Text = name
	tween(place, 0.6, { TextTransparency = 0.2, TextStrokeTransparency = 0.75 })
	task.delay(2.4, function()
		if id == placeId then
			tween(place, 1.2, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end
-- строка у нижнего края, пока смотрите глазами напарника; nil — убрать
local caption = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(0.66, 0, 0, 18), TextSize = SMALL + 1, TextTransparency = 0.15, Text = "", ZIndex = 2,
})
function UI.caption(text: string?)
	caption.Text = text or ""
end

---------------------------------------------------------------- справа вверху: что сейчас в деле. Только название и счёт, без пояснений
local SIDE = TOUCH and 180 or 220
local side = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(SIDE, 120), BackgroundTransparency = 1, ZIndex = 2 })
export type Row = { id: string, icon: string, text: string, hot: boolean?, done: boolean? }
local rows, was = {}, {} :: { [string]: string }
for i = 1, 4 do -- первая строка — главная, чуть крупнее
	local size = i == 1 and SMALL + 3 or SMALL
	local y = i == 1 and 0 or SMALL + 14 + (i - 2) * (SMALL + 8)
	rows[i] = {
		icon = UI.icon("Key", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, y), Size = UDim2.fromOffset(size + 4, size + 4), Visible = false, ZIndex = 2 }, side),
		line = make("TextLabel", { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(SIDE - 27, size + 4), TextSize = size, TextXAlignment = "Right", Text = "", ZIndex = 2 }, side),
	}
end
function UI.tasks(list: { Row })
	local now = {}
	for i, r in rows do
		local q = list[i]
		r.icon.Visible, r.line.Visible = q ~= nil, q ~= nil
		if q then
			r.line.Text = q.text
			UI.setIcon(r.icon, q.done and "Check" or q.icon)
			local color = q.hot and Color3.fromRGB(226, 92, 70) or (i == 1 and PAPER or Color3.fromRGB(196, 188, 170))
			local clear = q.done and 0.45 or 0.08
			r.line.TextTransparency, r.icon.ImageTransparency = clear, clear
			if was[q.id] ~= q.text .. tostring(q.done) and next(was) then -- новое или изменилось: строка вспыхивает и гаснет
				r.line.TextColor3, r.icon.ImageColor3 = AMBER, AMBER
				tween(r.line, 2.5, { TextColor3 = color })
				tween(r.icon, 2.5, { ImageColor3 = color })
			else
				r.line.TextColor3, r.icon.ImageColor3 = color, color
			end
			now[q.id] = q.text .. tostring(q.done)
		end
	end
	was = now
end

---------------------------------------------------------------- у верхнего края: события. Говорим, что случилось, а не что с этим делать
local says: { any } = {}
local prizeShown = false -- карточка достижения занимает то же место, события тогда встают под неё
local function drawSays()
	for i, q in says do
		q.f.Position = UDim2.new(0.5, 0, 0, (prizeShown and 48 or 10) + (i - 1) * (SMALL + 6))
	end
end
local function unsay(q: any)
	local i = table.find(says, q)
	if i then
		table.remove(says, i)
		q.f:Destroy()
		drawSays()
	end
end
function UI.event(icon: string?, text: string, time: number?)
	for _, q in says do
		if q.text == text then
			unsay(q)
			break
		end
	end
	if #says >= 2 then
		unsay(says[1])
	end
	local from = icon and SMALL + 9 or 0
	local w = from + math.ceil((utf8.len(text) or #text) * SMALL * 0.6)
	local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(w, SMALL + 4), BackgroundTransparency = 1, ZIndex = 2 })
	local l = make("TextLabel", { Position = UDim2.fromOffset(from, 0), Size = UDim2.fromOffset(w - from, SMALL + 4), TextSize = SMALL, TextXAlignment = icon and "Left" or "Center", TextTransparency = 1, TextStrokeTransparency = 1, Text = text, ZIndex = 2 }, f)
	local i = icon and UI.icon(icon, { Size = UDim2.fromOffset(SMALL + 4, SMALL + 4), ImageColor3 = AMBER, ImageTransparency = 1, ZIndex = 2 }, f)
	local function fade(t: number, to: number)
		tween(l, t, { TextTransparency = to, TextStrokeTransparency = math.max(to, 0.65) })
		if i then
			tween(i, t, { ImageTransparency = to })
		end
	end
	local q = { f = f, text = text }
	table.insert(says, q)
	drawSays()
	fade(0.3, 0.05)
	task.delay(time or 4, function()
		fade(0.8, 1)
		task.wait(0.8)
		unsay(q)
	end)
end

---------------------------------------------------------------- дневник: круглая кнопка слева вверху, под значками Roblox
local book = UI.round("TextButton", 48, { Position = UDim2.fromOffset(38, 84), Visible = false, ZIndex = 5 })
local bookIcon = UI.icon("Journal", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.56, 0.56), ImageTransparency = 0.25, ZIndex = 6 }, book)
local bookKey = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(30, 16), TextSize = 13, FontFace = FACES.Label, TextColor3 = DIM, Text = "", ZIndex = 5 }, book)
function UI.journal(key: string, act: () -> ())
	bookKey.Text, book.Visible = key, true
	book.Activated:Connect(act)
end
-- в дневнике прибавилось: значок ненадолго загорается, слов не нужно
function UI.journalPing()
	bookIcon.ImageColor3, bookIcon.ImageTransparency = AMBER, 0
	tween(bookIcon, 3, { ImageColor3 = PAPER, ImageTransparency = 0.25 })
end
-- достижение: узкая карточка у верхнего края; несколько подряд показываются по очереди
local prize = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -70), Size = UDim2.fromOffset(230, 38), BackgroundColor3 = NIGHT, BackgroundTransparency = 0.25, Visible = false, ZIndex = 6,
})
make("UICorner", { CornerRadius = UDim.new(0, 19) }, prize)
make("UIStroke", { Color = PAPER, Transparency = 0.7, Thickness = 1.5 }, prize)
UI.icon("Star", { Position = UDim2.fromOffset(12, 9), Size = UDim2.fromOffset(20, 20), ImageColor3 = AMBER, ZIndex = 7 }, prize)
local function prizeLine(y: number, h: number, size: number, color: Color3): any
	return make("TextLabel", { Position = UDim2.fromOffset(42, y), Size = UDim2.new(1, -54, 0, h), TextSize = size, TextColor3 = color, TextXAlignment = "Left", TextStrokeTransparency = 1, Text = "", ZIndex = 7 }, prize)
end
local prizeTop, prizeName = prizeLine(4, 13, 10, DIM), prizeLine(17, 17, 13, PAPER)
local prizes, showing = {}, false
function UI.mark(top: string, name: string)
	table.insert(prizes, { top, name })
	if showing then
		return
	end
	showing = true
	task.spawn(function()
		while #prizes > 0 do
			local q = table.remove(prizes, 1) :: { string }
			prizeTop.Text, prizeName.Text = q[1], q[2]
			prize.Visible, prizeShown = true, true
			drawSays()
			tween(prize, 0.5, { Position = UDim2.new(0.5, 0, 0, 6) })
			task.wait(4)
			tween(prize, 0.5, { Position = UDim2.new(0.5, 0, 0, -70) })
			task.wait(0.6)
		end
		showing, prizeShown, prize.Visible = false, false, false
		drawSays()
	end)
end

---------------------------------------------------------------- вид из укрытий
local cover = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4 }, under)
local covers: { [string]: any } = {}
local function coverOf(kind: string)
	covers[kind] = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4 }, cover)
	-- тёмная панель: x, y, w, h в долях экрана, цвет, поворот; soft — с какой стороны край растворяется
	return function(x: number, y: number, w: number, h: number, color: Color3, rot: number?, soft: number?)
		local f = make("Frame", { Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), BackgroundColor3 = color, Rotation = rot or 0, ZIndex = 4 }, covers[kind])
		if soft then
			make("UIGradient", {
				Rotation = soft,
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.82, 0), NumberSequenceKeypoint.new(1, 1) }),
			}, f)
		end
		return f
	end
end
do -- шкаф: рейки дверцы
	local add = coverOf("Closet")
	for i = 0, 6 do
		add(0, i * 0.153, 1, 0.082, Color3.fromRGB(12, 8, 6))
	end
end
do -- под кроватью: доски сверху со свисающим краем покрывала, пол снизу
	local add = coverOf("Bed")
	add(0, 0, 1, 0.36, Color3.fromRGB(9, 7, 7), 0, 90)
	for i = 0, 15 do
		add(i / 16, 0.28, 0.064, 0.06 + 0.035 * math.abs(math.sin(i * 2.3)), Color3.fromRGB(24, 11, 11))
	end
	add(0, 0.86, 1, 0.14, Color3.fromRGB(10, 8, 7), 0, -90)
end
do -- бочка: щель между крышкой и краем, по бокам клёпки
	local add = coverOf("Barrel")
	add(0, 0, 1, 0.3, Color3.fromRGB(13, 9, 6), 0, 90)
	add(0, 0.68, 1, 0.32, Color3.fromRGB(16, 11, 7), 0, -90)
	add(0, 0.69, 1, 0.018, Color3.fromRGB(44, 40, 38))
	add(0, 0, 0.13, 1, Color3.fromRGB(11, 8, 6), 0, 0)
	add(0.87, 0, 0.13, 1, Color3.fromRGB(11, 8, 6), 0, 180)
	for i = 1, 8 do
		add(i / 9, 0.72, 0.003, 0.28, Color3.fromRGB(4, 3, 3))
	end
end
do -- саркофаг: узкий косой просвет под сдвинутой плитой
	local add = coverOf("Tomb")
	add(-0.2, -0.32, 1.4, 0.7, Color3.fromRGB(17, 17, 19), -3)
	add(-0.2, 0.62, 1.4, 0.7, Color3.fromRGB(13, 13, 15), -1)
	add(-0.2, 0.37, 1.4, 0.012, Color3.fromRGB(46, 46, 50), -3)
end
do -- куст: листва по краям, середина открыта
	local add = coverOf("Bush")
	local rng = Random.new(5)
	for i = 1, 90 do
		local a = i / 90 * math.pi * 2
		local r = rng:NextNumber(0.42, 0.68)
		local s = rng:NextNumber(0.07, 0.17)
		local g = rng:NextNumber(0.5, 1.2)
		add(0.5 + math.cos(a) * r - s / 2, 0.5 + math.sin(a) * r - s / 2, s, s * 0.6, Color3.new(0.04 * g, 0.085 * g, 0.035 * g), rng:NextNumber(0, 180))
	end
end
-- на телефоне вместо этой строки круглая кнопка (Touch)
local leave = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(220, 24), TextSize = 17, Text = "", Visible = false, ZIndex = 5 })
-- kind: Closet | Bed | Barrel | Tomb | Bush; nil — убрать
function UI.hide(kind: string?, touch: boolean?)
	cover.Visible = kind ~= nil
	leave.Visible = kind ~= nil and not touch
	leave.Text = T("[E] Leave")
	for k, f in covers do
		f.Visible = k == kind
	end
end

---------------------------------------------------------------- записка
local note = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false, Modal = true, ZIndex = 11 }, full)
local sheet = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.72), BackgroundColor3 = Color3.fromRGB(190, 176, 140), Rotation = -1, ZIndex = 12,
}, note)
make("UISizeConstraint", { MaxSize = Vector2.new(480, 560) }, sheet)
make("UIPadding", { PaddingLeft = UDim.new(0, 34), PaddingRight = UDim.new(0, 34), PaddingTop = UDim.new(0, 28), PaddingBottom = UDim.new(0, 22) }, sheet)
local INK = Color3.fromRGB(44, 32, 26)
local noteTitle = make("TextLabel", { Size = UDim2.new(1, 0, 0, 34), TextColor3 = INK, TextSize = 24, TextXAlignment = "Left", TextStrokeTransparency = 1, ZIndex = 13 }, sheet)
-- у каждой записки свой почерк, бумага и наклон
local LOOKS: { [string]: any } = {
	Hand = { face = FACES.Scrawl, size = 38, paper = Color3.fromRGB(186, 172, 136), ink = Color3.fromRGB(40, 30, 30), tilt = -1.6 },
	Diary = { face = FACES.Diary, size = 24, paper = Color3.fromRGB(196, 178, 150), ink = Color3.fromRGB(58, 34, 44), tilt = 0.6 },
	Scrap = { face = FACES.Slant, size = 27, paper = Color3.fromRGB(168, 160, 138), ink = Color3.fromRGB(36, 40, 56), tilt = 2.4 },
	Carved = { face = FACES.Scrawl, size = 64, paper = Color3.fromRGB(38, 27, 22), ink = Color3.fromRGB(150, 34, 26), tilt = -0.8 },
	Log = { face = FACES.Typed, size = 21, paper = Color3.fromRGB(160, 158, 128), ink = Color3.fromRGB(34, 44, 34), tilt = 0 },
}
local noteText = make("TextLabel", {
	Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -84), TextColor3 = INK, TextSize = 19, TextWrapped = true, TextXAlignment = "Left", TextYAlignment = "Top",
	TextStrokeTransparency = 1, LineHeight = 1.25, ZIndex = 13,
}, sheet)
local noteSize = make("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11 }, noteText)
noteText.TextScaled = true
make("TextLabel", {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 22), TextColor3 = Color3.fromRGB(110, 92, 72), TextSize = 15, Text = T("Click to put away"),
	TextStrokeTransparency = 1, ZIndex = 13,
}, sheet)
function UI.note(title: string, text: string, look: string?, onClose: () -> ())
	local l = LOOKS[look or "Hand"] or LOOKS.Hand
	noteTitle.Text, noteText.Text = title, text
	noteTitle.FontFace, noteText.FontFace, noteSize.MaxTextSize = l.face, l.face, l.size
	noteTitle.TextSize = math.min(l.size + 4, 40)
	noteTitle.TextColor3, noteText.TextColor3 = l.ink, l.ink
	sheet.BackgroundColor3, sheet.Rotation = l.paper, l.tilt
	note.Visible = true
	local c
	c = note.Activated:Connect(function()
		c:Disconnect()
		note.Visible = false
		onClose()
	end)
end
function UI.closeNote()
	note.Visible = false
end

---------------------------------------------------------------- чёрный экран и титры
local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, ZIndex = 20 }, full)
local title = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.92, 0.14), TextScaled = true, Text = "", ZIndex = 21,
}, full)
local titleSize = make("UITextSizeConstraint", { MaxTextSize = 58 }, title)
local sub = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.86, 0.4), TextSize = 20, TextColor3 = DIM, TextWrapped = true,
	TextYAlignment = "Top", LineHeight = 1.35, Text = "", ZIndex = 21,
}, full)
local cardLives = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 21 }, full)
local drawCardLives = hearts(34, 21, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.54) }, cardLives)
function UI.black(to: number, time: number)
	tween(black, time, { BackgroundTransparency = to })
end
function UI.cutBlack()
	black.BackgroundTransparency = 0
end
function UI.card(head: string, text: string, color: Color3?)
	title.Text, sub.Text = head, text
	title.TextColor3 = color or PAPER
	titleSize.MaxTextSize = color == RED and 92 or 58
	title.TextTransparency, sub.TextTransparency = 1, 1
	title.TextStrokeTransparency, sub.TextStrokeTransparency = 1, 1
	tween(title, 1, { TextTransparency = 0 })
	tween(sub, 1.6, { TextTransparency = 0 })
	cardLives.Visible = false
end
-- под титром «он нашёл вас» — сердечки: видно, как разбилось ещё одно
function UI.cardLives(left: number, party: boolean)
	cardLives.Visible = true
	drawCardLives(math.min(left + 1, maxLives), maxLives, party)
	task.wait(0.9)
	drawCardLives(left, maxLives, party)
end
function UI.clearCard()
	cardLives.Visible = false
	tween(title, 0.7, { TextTransparency = 1 })
	tween(sub, 0.7, { TextTransparency = 1 })
end
-- тонкая полоса под титром, пока сад прогружается; nil — убрать
local loadBack = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.455), Size = UDim2.new(0.36, 0, 0, 2), BackgroundColor3 = PAPER, BackgroundTransparency = 0.85, Visible = false, ZIndex = 21 }, full)
local loadBar = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(214, 140, 70), ZIndex = 22 }, loadBack)
function UI.progress(k: number?)
	loadBack.Visible = k ~= nil
	if k == 0 then
		loadBar.Size = UDim2.fromScale(0, 1)
	elseif k then
		tween(loadBar, 0.3, { Size = UDim2.fromScale(k, 1) })
	end
end
-- белая вспышка магния на весь экран
local white = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 252, 240), BackgroundTransparency = 1, ZIndex = 19 }, full)
function UI.flash(k: number)
	white.BackgroundTransparency = 1 - 0.85 * k
	tween(white, 1.1, { BackgroundTransparency = 1 })
end
UI.make, UI.full, UI.gui, UI.tween = make, full, gui, tween
UI.RED = RED
return UI
