-- Подсказки у предметов («Взять», «Открыть») в том же виде, что и кнопки: маленький круг, под ним мелко «нажать» или «держать», ниже что это.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local UI = require(script.Parent.UI)

local Prompts = {}
local folder: Instance

local function show(p: ProximityPrompt, input: Enum.ProximityPromptInputType)
	local g = Instance.new("BillboardGui")
	g.Name, g.Adornee, g.Size = "Prompt", p.Parent :: any, UDim2.fromOffset(200, 108)
	g.AlwaysOnTop, g.LightInfluence, g.ResetOnSpawn, g.Active, g.ClipsDescendants = true, 0, false, true, false
	local touch = input == Enum.ProximityPromptInputType.Touch
	local b, edge = UI.round("TextButton", touch and 50 or 34, { Position = UDim2.new(0.5, 0, 0, 27), BackgroundTransparency = 0.5, ZIndex = 1 }, g)
	edge.Transparency = 0.55
	local fill, rim = UI.round("Frame", 0, { Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(222, 214, 196), BackgroundTransparency = 0.6, ZIndex = 1 }, b)
	rim.Enabled = false
	if touch then
		UI.icon("Hand", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.56, 0.56), ImageTransparency = 0.15, ZIndex = 2 }, b)
	else
		local key = input == Enum.ProximityPromptInputType.Gamepad and "X" or UserInputService:GetStringForKeyCode(p.KeyboardKeyCode)
		b.Text, b.TextSize, b.FontFace, b.ZIndex = key ~= "" and key or p.KeyboardKeyCode.Name, 18, UI.FACES.Label, 2
	end
	local function line(y: number, size: number, clear: number): any
		return UI.make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(200, size + 5), TextSize = size, TextTransparency = clear, TextStrokeTransparency = 0.55, Text = "", ZIndex = 2 }, g)
	end
	local top = touch and 53 or 46
	local how, action, object = line(top, 11, 0.5), line(top + 16, 15, 0.05), line(top + 36, 13, 0.4)
	local function text()
		how.Text = Lang.t(p.HoldDuration > 0 and "hold" or "press")
		action.Text, object.Text = p.ActionText, p.ObjectText
	end
	text()
	local links = {
		p:GetPropertyChangedSignal("ActionText"):Connect(text),
		p:GetPropertyChangedSignal("ObjectText"):Connect(text),
		p:GetPropertyChangedSignal("HoldDuration"):Connect(text),
	}
	-- удержание: круг заполняется изнутри
	local grow: Tween? = nil
	local function hold(on: boolean)
		if grow then
			grow:Cancel()
		end
		grow = TweenService:Create(fill, TweenInfo.new(on and p.HoldDuration or 0.15, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(on and 1 or 0, on and 1 or 0) })
		grow:Play()
	end
	table.insert(links, p.PromptButtonHoldBegan:Connect(function()
		hold(true)
	end))
	table.insert(links, p.PromptButtonHoldEnded:Connect(function()
		hold(false)
	end))
	local pressed = false
	b.InputBegan:Connect(function(i: InputObject)
		if i.UserInputState == Enum.UserInputState.Begin and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1) then
			pressed = true
			p:InputHoldBegin()
		end
	end)
	b.InputEnded:Connect(function(i: InputObject)
		if pressed and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1) then
			pressed = false
			p:InputHoldEnd()
		end
	end)
	g.Parent = folder
	p.PromptHidden:Wait()
	if pressed then
		p:InputHoldEnd()
	end
	for _, c in links do
		c:Disconnect()
	end
	g:Destroy()
end

function Prompts.start()
	local g = Instance.new("ScreenGui")
	g.Name, g.ResetOnSpawn = "Prompts", false
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	folder = g
	ProximityPromptService.PromptShown:Connect(function(p, input)
		if p.Style == Enum.ProximityPromptStyle.Custom then
			show(p, input)
		end
	end)
end

return Prompts
