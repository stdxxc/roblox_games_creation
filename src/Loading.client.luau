-- Экран загрузки при входе в игру. Появляется раньше карты и уходит, когда клиент сообщит, что всё готово.
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Lang = require(ReplicatedFirst:WaitForChild("Lang")) :: any
local T = Lang.t

local plr = Players.LocalPlayer
local PAPER, DIM = Color3.fromRGB(222, 214, 196), Color3.fromRGB(150, 144, 130)
local TIPS = {
	T("He hears running from across the garden. Walking, only up close."),
	T("Candles go out when he is near."),
	T("Turn a corner first. Then hide."),
	T("The gate is behind the maze. The keys are everywhere."),
	T("On the harder nights he looks inside wardrobes."),
}

local gui = Instance.new("ScreenGui")
gui.Name = "Loading"
gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = true, false, 100
local back = Instance.new("Frame")
back.Size, back.BackgroundColor3, back.BorderSizePixel = UDim2.fromScale(1, 1), Color3.fromRGB(4, 4, 6), 0
back.Parent = gui
local function label(y: number, h: number, size: number, color: Color3, text: string): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint, l.Position, l.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, y), UDim2.fromScale(0.9, h)
	l.BackgroundTransparency, l.Font, l.TextColor3, l.TextSize, l.TextWrapped = 1, Enum.Font.Merriweather, color, size, true
	l.Text = text
	l.AutoLocalize = Lang.auto
	l.Parent = back
	return l
end
local title = label(0.4, 0.12, 54, PAPER, T("LATE GATE"))
title.TextScaled = true
local limit = Instance.new("UITextSizeConstraint")
limit.MaxTextSize = 54
limit.Parent = title
local tip = label(0.62, 0.08, 19, DIM, TIPS[math.random(#TIPS)])
tip.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local line = Instance.new("Frame")
line.AnchorPoint, line.Position, line.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.new(0.5, 0, 0, 2)
line.BackgroundColor3, line.BackgroundTransparency, line.BorderSizePixel = PAPER, 0.85, 0
line.Parent = back
local fill = Instance.new("Frame")
fill.Size, fill.BackgroundColor3, fill.BorderSizePixel = UDim2.fromScale(0, 1), Color3.fromRGB(214, 140, 70), 0
fill.Parent = line
gui.Parent = plr:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- карта не сообщает, сколько ей осталось, поэтому первая половина полосы подползает, вторая — настоящая
local start, tipAt, shown = os.clock(), os.clock(), 0
while not plr:GetAttribute("BootDone") do
	local dt = task.wait()
	local goal = plr:GetAttribute("Boot") :: number?
	if not goal then
		local t = os.clock() - start
		goal = 0.5 * (1 - math.exp(-t / 6)) - math.min(0.1, ContentProvider.RequestQueueSize / 1000)
	end
	shown = math.max(shown, shown + ((goal :: number) - shown) * math.min(1, dt * 4))
	fill.Size = UDim2.fromScale(math.clamp(shown, 0, 1), 1)
	if os.clock() - tipAt > 5 then
		tipAt = os.clock()
		tip.Text = TIPS[math.random(#TIPS)]
	end
end
fill.Size = UDim2.fromScale(1, 1)
local info = TweenInfo.new(1.2, Enum.EasingStyle.Sine)
for _, d in gui:GetDescendants() do
	if d:IsA("TextLabel") then
		TweenService:Create(d, info, { TextTransparency = 1 }):Play()
	elseif d:IsA("Frame") then
		TweenService:Create(d, info, { BackgroundTransparency = 1 }):Play()
	end
end
task.wait(1.3)
gui:Destroy()
