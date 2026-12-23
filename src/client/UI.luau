-- Весь интерфейс строится кодом.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UI = {}
local FONT = Enum.Font.Merriweather
local PAPER, DIM, RED = Color3.fromRGB(222, 214, 196), Color3.fromRGB(150, 144, 130), Color3.fromRGB(150, 28, 24)

local gui = Instance.new("ScreenGui")
gui.Name = "Horror"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 10
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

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
	local f = make("Frame", { Size = e[1], Position = e[2], ZIndex = 1 })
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
		f.BackgroundTransparency = 0.25 - 0.25 * k
	end
end

---------------------------------------------------------------- игровая панель
local hud = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2 })
make("Frame", {
	Size = UDim2.fromOffset(4, 4), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = PAPER, BackgroundTransparency = 0.5, ZIndex = 2,
}, hud)
local objective = make("TextLabel", {
	Position = UDim2.new(0, 28, 0, 64), Size = UDim2.new(0.6, 0, 0, 26), TextXAlignment = "Left", TextSize = 21, ZIndex = 2,
}, hud)
local lives = make("TextLabel", {
	Position = UDim2.new(0, 28, 0, 92), Size = UDim2.new(0.6, 0, 0, 22), TextXAlignment = "Left", TextSize = 16, TextColor3 = DIM, ZIndex = 2,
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
function UI.status(keys: number, total: number, left: number, gate: boolean)
	objective.Text = gate and "Бегите через калитку!"
		or keys >= total and "Откройте старую калитку за лабиринтом"
		or `Найдите ключи: {keys} / {total}`
	objective.TextColor3 = gate and Color3.fromRGB(220, 90, 70) or PAPER
	lives.Text = `Попыток осталось: {left}`
end
function UI.stamina(k: number)
	bar.Size = UDim2.fromScale(k, 1)
	bar.BackgroundColor3 = k < 0.25 and RED or PAPER
	bar.BackgroundTransparency = k > 0.99 and 1 or 0.35
end

---------------------------------------------------------------- сообщения
local toast = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.74), Size = UDim2.fromScale(0.9, 0.08), TextSize = 23, TextTransparency = 1,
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

---------------------------------------------------------------- щели укрытия
local slats = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4 })
for i = 0, 6 do
	make("Frame", {
		Size = UDim2.fromScale(1, 0.082), Position = UDim2.fromScale(0, i * 0.153), BackgroundColor3 = Color3.fromRGB(7, 5, 5), BackgroundTransparency = 0.04, ZIndex = 4,
	}, slats)
end
local leave = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -56), Size = UDim2.fromScale(1, 0.05), Text = "[E] Выйти", TextColor3 = DIM, ZIndex = 5,
}, slats)
function UI.hide(on: boolean, touch: boolean?)
	slats.Visible = on
	leave.Text = touch and "Нажмите «Выйти»" or "[E] Выйти"
end

---------------------------------------------------------------- записка
local note = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false, Modal = true, ZIndex = 6 })
local sheet = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.72), BackgroundColor3 = Color3.fromRGB(190, 176, 140), Rotation = -1, ZIndex = 7,
}, note)
make("UISizeConstraint", { MaxSize = Vector2.new(480, 560) }, sheet)
make("UIPadding", { PaddingLeft = UDim.new(0, 34), PaddingRight = UDim.new(0, 34), PaddingTop = UDim.new(0, 28), PaddingBottom = UDim.new(0, 22) }, sheet)
local INK = Color3.fromRGB(44, 32, 26)
local noteTitle = make("TextLabel", { Size = UDim2.new(1, 0, 0, 34), TextColor3 = INK, TextSize = 24, TextXAlignment = "Left", TextStrokeTransparency = 1, ZIndex = 8 }, sheet)
local noteText = make("TextLabel", {
	Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -84), TextColor3 = INK, TextSize = 19, TextWrapped = true, TextXAlignment = "Left", TextYAlignment = "Top",
	TextStrokeTransparency = 1, LineHeight = 1.25, ZIndex = 8,
}, sheet)
make("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11 }, noteText)
noteText.TextScaled = true
make("TextLabel", {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 22), TextColor3 = Color3.fromRGB(110, 92, 72), TextSize = 15, Text = "Нажмите, чтобы убрать",
	TextStrokeTransparency = 1, ZIndex = 8,
}, sheet)
function UI.note(title: string, text: string, onClose: () -> ())
	noteTitle.Text, noteText.Text = title, text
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
local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, ZIndex = 20 })
local title = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.92, 0.14), TextScaled = true, Text = "", ZIndex = 21,
})
make("UITextSizeConstraint", { MaxTextSize = 58 }, title)
local sub = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.86, 0.4), TextSize = 20, TextColor3 = DIM, TextWrapped = true,
	TextYAlignment = "Top", LineHeight = 1.35, Text = "", ZIndex = 21,
})
function UI.black(to: number, time: number)
	tween(black, time, { BackgroundTransparency = to })
end
function UI.cutBlack()
	black.BackgroundTransparency = 0
end
function UI.card(head: string, text: string, color: Color3?)
	title.Text, sub.Text = head, text
	title.TextColor3 = color or PAPER
	title.TextTransparency, sub.TextTransparency = 1, 1
	title.TextStrokeTransparency, sub.TextStrokeTransparency = 1, 1
	tween(title, 1, { TextTransparency = 0 })
	tween(sub, 1.6, { TextTransparency = 0 })
end
function UI.clearCard()
	tween(title, 0.7, { TextTransparency = 1 })
	tween(sub, 0.7, { TextTransparency = 1 })
end
UI.RED = RED
return UI
