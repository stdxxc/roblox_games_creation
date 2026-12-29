-- Весь интерфейс строится кодом.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local T = Lang.t

local UI = {}
local FONT = Enum.Font.Merriweather
-- Берём только шрифты, в которых есть русские буквы; остальные Roblox молча подменяет.
local function face(name: string, weight: Enum.FontWeight?, italic: boolean?): Font
	return Font.new(`rbxasset://fonts/families/{name}.json`, weight or Enum.FontWeight.Regular, italic and Enum.FontStyle.Italic or Enum.FontStyle.Normal)
end
local FACES = {
	Scrawl = face("AmaticSC", Enum.FontWeight.Bold), -- от руки: мел, спешка, крупные титры
	Italic = face("Merriweather", nil, true), -- дневник, пояснения
	Slant = face("Ubuntu", nil, true), -- обрывок страницы
	Typed = face("RobotoMono"), -- учёт: журнал Садовника, цифры
	Label = face("Oswald"), -- кнопки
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
	return i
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

---------------------------------------------------------------- игровая панель
local hud = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2 })
make("Frame", {
	Size = UDim2.fromOffset(4, 4), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = PAPER, BackgroundTransparency = 0.5, ZIndex = 2,
}, hud)
local objective = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 22), Size = UDim2.new(0.6, 0, 0, 26), TextSize = 21, ZIndex = 2,
}, hud)
local lives = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50), Size = UDim2.new(0.6, 0, 0, 22), TextSize = 16, FontFace = FACES.Italic, TextColor3 = DIM, ZIndex = 2,
}, hud)
local zones = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 72), Size = UDim2.new(0.8, 0, 0, 20), TextSize = 15, TextColor3 = DIM, Text = "", ZIndex = 2,
}, hud)
local things = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -44), Size = UDim2.new(0.6, 0, 0, 22), TextSize = 16, TextColor3 = DIM, Text = "", ZIndex = 2,
}, hud)
local barBack = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -34), Size = UDim2.fromOffset(220, 4), BackgroundTransparency = 1, ZIndex = 2,
}, hud)
local bar = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = PAPER, BackgroundTransparency = 1, ZIndex = 2,
}, barBack)

function UI.showHud(on: boolean)
	hud.Visible = on
end
function UI.status(keys: number, total: number, left: number, gate: boolean, party: boolean)
	objective.Text = gate and T("Run through the gate!")
		or keys >= total and T("Unlock the old gate behind the maze")
		or T("Find the keys: {n} / {total}", { n = keys, total = total })
	objective.TextColor3 = gate and Color3.fromRGB(220, 90, 70) or PAPER
	lives.Text = left == 0 and T("No respawns left") or T(party and "Shared respawns: {n}" or "Respawns: {n}", { n = left })
end
-- где ещё лежат ключи; когда остались только замки, строка пропадает
function UI.zones(house: number, yard: number, maze: number)
	zones.Text = house + yard + maze > 0 and T("House: {house}   Grounds: {yard}   Maze: {maze}", { house = house, yard = yard, maze = maze }) or ""
end
function UI.items(bottles: number, flash: boolean, touch: boolean)
	local out = {}
	if bottles > 0 then
		table.insert(out, T("Bottles: {n}", { n = bottles }) .. (touch and "" or "   " .. T("[Q] Throw")))
	end
	if flash then
		table.insert(out, T("Flash ready"))
	end
	things.Text = table.concat(out, "      ")
end
-- название места: появляется и тает
local place = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.26), Size = UDim2.new(0.8, 0, 0, 34), TextSize = 27, FontFace = FACES.Italic, Text = "",
	TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 2,
}, hud)
local placeId = 0
function UI.place(name: string)
	placeId += 1
	local id = placeId
	place.Text = name
	tween(place, 0.6, { TextTransparency = 0.15, TextStrokeTransparency = 0.7 })
	task.delay(2.4, function()
		if id == placeId then
			tween(place, 1.2, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end
function UI.stamina(k: number)
	bar.Size = UDim2.fromScale(k, 1)
	bar.BackgroundColor3 = k < 0.25 and RED or PAPER
	bar.BackgroundTransparency = k > 0.99 and 1 or 0.35
end

---------------------------------------------------------------- сообщения
-- на сенсорном экране строка стоит выше, чтобы не налезать на кнопки
local toast = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, game:GetService("UserInputService").TouchEnabled and 0.63 or 0.74), Size = UDim2.fromScale(0.9, 0.08), TextSize = 23, TextTransparency = 1,
	TextStrokeTransparency = 1, TextWrapped = true, ZIndex = 3,
})
local toastId = 0
function UI.toast(text: string, time: number?)
	toastId += 1
	local id = toastId
	toast.Text = text
	tween(toast, 0.3, { TextTransparency = 0, TextStrokeTransparency = 0.6 })
	task.delay(time or 3.5, function()
		if id == toastId then
			tween(toast, 0.8, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end

---------------------------------------------------------------- дневник: кнопка слева вверху, под значками Roblox
local book = make("TextButton", {
	Position = UDim2.fromOffset(14, 62), Size = UDim2.fromOffset(116, 40), BackgroundColor3 = Color3.fromRGB(20, 15, 12), BackgroundTransparency = 0.45, AutoButtonColor = false, Text = "", TextSize = 17,
	FontFace = FACES.Label, Visible = false, ZIndex = 5,
})
make("UICorner", { CornerRadius = UDim.new(0, 6) }, book)
function UI.journal(label: string, act: () -> ())
	book.Text, book.Visible = label, true
	book.Activated:Connect(act)
end
-- достижение: карточка справа вверху; несколько подряд показываются по очереди
local prize = make("Frame", {
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 340, 0, 62), Size = UDim2.fromOffset(300, 84), BackgroundColor3 = Color3.fromRGB(20, 15, 12), BackgroundTransparency = 0.15, ZIndex = 6,
})
make("UICorner", { CornerRadius = UDim.new(0, 6) }, prize)
make("UIStroke", { Color = RED, Thickness = 2 }, prize)
local function prizeLine(y: number, h: number, size: number, color: Color3): any
	return make("TextLabel", { Position = UDim2.fromOffset(14, y), Size = UDim2.new(1, -28, 0, h), TextSize = size, TextColor3 = color, TextXAlignment = "Left", TextYAlignment = "Top", TextWrapped = true, TextStrokeTransparency = 1, Text = "", ZIndex = 7 }, prize)
end
local prizeTop, prizeName, prizeText = prizeLine(6, 16, 13, DIM), prizeLine(21, 24, 19, PAPER), prizeLine(46, 34, 14, DIM)
local prizes, showing = {}, false
function UI.mark(top: string, name: string, about: string)
	table.insert(prizes, { top, name, about })
	if showing then
		return
	end
	showing = true
	task.spawn(function()
		while #prizes > 0 do
			local q = table.remove(prizes, 1) :: { string }
			prizeTop.Text, prizeName.Text, prizeText.Text = q[1], q[2], q[3]
			tween(prize, 0.5, { Position = UDim2.new(1, -14, 0, 62) })
			task.wait(4.5)
			tween(prize, 0.5, { Position = UDim2.new(1, 340, 0, 62) })
			task.wait(0.6)
		end
		showing = false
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
local leave = make("TextButton", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -44), Size = UDim2.fromOffset(190, 52), BackgroundColor3 = Color3.fromRGB(20, 15, 12), AutoButtonColor = false, Text = "", Visible = false, ZIndex = 5,
})
make("UICorner", { CornerRadius = UDim.new(0, 6) }, leave)
local leaveEdge = make("UIStroke", { Color = PAPER, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, leave)
local onLeave: (() -> ())? = nil
leave.Activated:Connect(function()
	if onLeave then
		onLeave()
	end
end)
-- kind: Closet | Bed | Barrel | Tomb | Bush; nil — убрать
function UI.hide(kind: string?, touch: boolean?)
	cover.Visible = kind ~= nil
	leave.Visible, onLeave = kind ~= nil, nil
	leave.BackgroundTransparency, leaveEdge.Enabled = touch and 0.25 or 1, touch == true
	for k, f in covers do
		f.Visible = k == kind
	end
	leave.Text = T(touch and "Leave" or "[E] Leave")
end
-- с этого момента надпись работает как кнопка
function UI.onLeave(f: () -> ())
	onLeave = f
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
	Diary = { face = FACES.Italic, size = 24, paper = Color3.fromRGB(196, 178, 150), ink = Color3.fromRGB(58, 34, 44), tilt = 0.6 },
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
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.86, 0.4), TextSize = 20, FontFace = FACES.Italic, TextColor3 = DIM, TextWrapped = true,
	TextYAlignment = "Top", LineHeight = 1.35, Text = "", ZIndex = 21,
}, full)
function UI.black(to: number, time: number)
	tween(black, time, { BackgroundTransparency = to })
end
function UI.cutBlack()
	black.BackgroundTransparency = 0
end
function UI.card(head: string, text: string, color: Color3?)
	title.Text, sub.Text = head, text
	title.TextColor3 = color or PAPER
	title.FontFace = color == RED and FACES.Scrawl or Font.fromEnum(FONT) -- плохие вести нацарапаны
	titleSize.MaxTextSize = color == RED and 92 or 58
	title.TextTransparency, sub.TextTransparency = 1, 1
	title.TextStrokeTransparency, sub.TextStrokeTransparency = 1, 1
	tween(title, 1, { TextTransparency = 0 })
	tween(sub, 1.6, { TextTransparency = 0 })
end
function UI.clearCard()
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
UI.make, UI.full = make, full
UI.RED = RED
return UI
