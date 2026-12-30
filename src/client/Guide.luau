-- Короткое обучение: одна карточка при первом входе. Потом она же живёт вкладкой в дневнике.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local UI = require(script.Parent.UI)
local T = Lang.t

local Guide = {}
local make = UI.make
local W, H = 780, 440
local LINES = {
	{ "Key", "Find the keys and unlock the old gate behind the maze." },
	{ "Ear", "The Gardener hears running anywhere, walking only up close." },
	{ "Hide", "If he chases you, turn a corner and hide: a wardrobe, a barrel, a thick bush." },
	{ "Heart", "Hearts are respawns. A party shares them." },
	{ "Journal", "The journal has a garden plan and tasks. Read it in hiding too." },
}
local KEYS = { { "Run", "Shift" }, { "Crouch", "C" }, { "Light", "F" }, { "Throw", "Q" }, { "Journal", "J" }, { "Hand", "E" } }
local NAMES = { Run = "Run", Crouch = "Crouch", Light = "Light", Throw = "Throw", Journal = "Journal", Hand = "Interact" }

-- строки и кнопки управления; w — ширина места под них
function Guide.fill(parent: Instance, x: number, y: number, w: number, touch: boolean, z: number)
	for i, q in LINES do
		local at = y + (i - 1) * 46
		UI.icon(q[1], { Position = UDim2.fromOffset(x, at + 5), Size = UDim2.fromOffset(32, 32), ImageColor3 = q[1] == "Heart" and Color3.fromRGB(190, 58, 48) or Color3.fromRGB(222, 214, 196), ImageTransparency = 0.1, ZIndex = z }, parent)
		make("TextLabel", { Position = UDim2.fromOffset(x + 52, at), Size = UDim2.fromOffset(w - 52, 42), TextSize = 17, Text = T(q[2]), TextXAlignment = "Left", TextWrapped = true, TextStrokeTransparency = 1, ZIndex = z }, parent)
	end
	local step = w / #KEYS
	for i, q in KEYS do
		local b = UI.round("Frame", 46, { Position = UDim2.fromOffset(x + (i - 0.5) * step, y + #LINES * 46 + 32), ZIndex = z }, parent)
		if touch then
			UI.icon(q[1], { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.58, 0.58), ImageTransparency = 0.15, ZIndex = z + 1 }, b)
		else
			make("TextLabel", { Size = UDim2.fromScale(1, 1), TextSize = q[2] == "Shift" and 15 or 20, FontFace = UI.FACES.Label, Text = q[2], TextStrokeTransparency = 1, ZIndex = z + 1 }, b)
		end
		make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(x + (i - 0.5) * step, y + #LINES * 46 + 58), Size = UDim2.fromOffset(step, 22), TextSize = 16, TextColor3 = Color3.fromRGB(150, 144, 130), Text = T(NAMES[q[1]]), TextStrokeTransparency = 1, ZIndex = z }, parent)
	end
end

local back: any
function Guide.isOpen(): boolean
	return back ~= nil
end
function Guide.open(touch: boolean, onClose: () -> ())
	if back then
		return
	end
	back = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.1, Text = "", AutoButtonColor = false, Modal = true, ZIndex = 14 }, UI.full)
	local sheet = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, ZIndex = 14 }, back)
	local scale = make("UIScale", {}, sheet)
	local function fit()
		local v = UI.full.AbsoluteSize
		scale.Scale = math.clamp(math.min((v.X - 110) / W, (v.Y - 14) / H), 0.3, 1.3)
	end
	local c = UI.full:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	make("TextLabel", { Size = UDim2.fromOffset(W, 40), TextSize = 28, Text = T("How to survive the night"), TextStrokeTransparency = 1, ZIndex = 15 }, sheet)
	Guide.fill(sheet, 0, 54, W, touch, 15)
	local ok = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(W / 2, H), Size = UDim2.fromOffset(220, 46), TextSize = 20, FontFace = UI.FACES.Label, Text = T("Got it"), TextStrokeTransparency = 1,
		BackgroundColor3 = UI.RED, BackgroundTransparency = 0.15, AutoButtonColor = false, ZIndex = 15,
	}, sheet)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, ok)
	if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		GuiService.SelectedObject = ok
	end
	ok.Activated:Connect(function()
		if back then
			c:Disconnect()
			back:Destroy()
			back = nil
			onClose()
		end
	end)
end

return Guide
