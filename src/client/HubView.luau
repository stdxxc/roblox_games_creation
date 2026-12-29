-- Сторожка: свечи на камине и доска показывают выбор, «Садовый журнал» его меняет.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Rules = require(Shared:WaitForChild("Rules"))
local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local T = Lang.t

local HubView = {}
local plr = Players.LocalPlayer
local make, FACES = UI.make, UI.FACES
local SHEET, INK, FADED, RED = Color3.fromRGB(190, 176, 140), Color3.fromRGB(44, 32, 26), Color3.fromRGB(104, 86, 66), Color3.fromRGB(132, 30, 24)
local CHALK, CHALK_DIM = Color3.fromRGB(206, 204, 194), Color3.fromRGB(178, 180, 170)

local State: Instance
local Act: RemoteEvent
local room: { [string]: number } = {}

---------------------------------------------------------------- что сейчас выбрано
local function members(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("Mode") == "Party" and not p:GetAttribute("InRun") then
			table.insert(out, p)
		end
	end
	local lead = State:GetAttribute("Leader")
	table.sort(out, function(a, b)
		local x, y = a.UserId == lead, b.UserId == lead
		if x ~= y then
			return x
		end
		return a.DisplayName < b.DisplayName
	end)
	return out
end
type Pick = { mode: string, night: number, leads: boolean, list: { Player }, keys: number, lives: number }
local function pick(): Pick
	local mode = plr:GetAttribute("Mode") == "Party" and "Party" or "Solo"
	local list = mode == "Party" and members() or { plr }
	local lead = mode == "Party" and State:GetAttribute("Leader") or plr.UserId
	local night = plr:GetAttribute("Night")
	for _, p in list do
		if p.UserId == lead then
			night = p:GetAttribute("Night") -- в отряде ночь выбирает тот, кто его собрал
		end
	end
	local n = Rules.night(night)
	local _, keys = Rules.keys(Config, mode, #list, room)
	return { mode = mode, night = n, leads = lead == plr.UserId, list = list, keys = keys, lives = Rules.respawns(Config, n, mode, #list) }
end

---------------------------------------------------------------- журнал
local menu = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false, Modal = true, ZIndex = 12 }, UI.full)
local W, H = 900, 580
local sheet = make("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundColor3 = SHEET, BackgroundTransparency = 0,
	Text = "", AutoButtonColor = false, ZIndex = 13,
}, menu)
local scale = make("UIScale", {}, sheet)
make("UIStroke", { Color = Color3.fromRGB(52, 28, 22), Thickness = 7, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, sheet)
for _, s in { 0, 180 } do -- страницы темнеют к корешку
	local f = make("Frame", { AnchorPoint = Vector2.new(s == 0 and 1 or 0, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 70, 1, 0), BackgroundColor3 = INK, ZIndex = 13 }, sheet)
	make("UIGradient", { Rotation = s, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.55) }) }, f)
end
local function text(x: number, y: number, w: number, h: number, size: number, str: string, props: { [string]: any }?): any
	local l = make("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), TextSize = size, Text = str, TextColor3 = INK, TextStrokeTransparency = 1,
		TextXAlignment = "Left", TextYAlignment = "Top", TextWrapped = true, LineHeight = 1.15, ZIndex = 14,
	}, sheet)
	for k, v in props or {} do
		l[k] = v
	end
	return l
end
local function button(x: number, y: number, w: number, h: number, size: number, str: string, act: () -> ()): any
	local b = make("TextButton", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), TextSize = size, Text = str, TextColor3 = INK, TextStrokeTransparency = 1,
		BackgroundColor3 = INK, BackgroundTransparency = 1, AutoButtonColor = false, ZIndex = 14,
	}, sheet)
	b.Activated:Connect(function()
		Sounds.play("Rustle", nil, 0.5, 1.5)
		act()
	end)
	return b
end
local function send(what: string, value: any?)
	return function()
		Act:FireServer(what, value)
	end
end

local LX, RX, PW = 44, 494, 362
text(LX, 22, PW, 50, 46, T("Garden Journal"), { FontFace = FACES.Scrawl })
text(RX, 22, PW, 50, 46, T("Which Night"), { FontFace = FACES.Scrawl })
local solo = button(LX, 82, PW / 2 - 6, 46, 22, T("Solo"), send("Mode", "Solo"))
local duo = button(LX + PW / 2 + 6, 82, PW / 2 - 6, 46, 22, T("Party"), send("Mode", "Party"))
for _, b in { solo, duo } do
	b.FontFace = FACES.Label
	make("UIStroke", { Color = INK, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
end
local about = text(LX, 142, PW, 66, 16, "", { TextColor3 = FADED, FontFace = FACES.Italic })
local keysLine = text(LX, 214, PW, 26, 18, "", { FontFace = FACES.Typed })
local livesLine = text(LX, 242, PW, 26, 18, "", { FontFace = FACES.Typed })
local rosterHead = text(LX, 286, PW, 24, 17, "", { TextColor3 = FADED, FontFace = FACES.Italic })
local roster = {}
for i = 1, Config.Party.Max do
	roster[i] = text(LX, 286 + i * 25, PW, 24, 19, "", { TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
end
local help = text(LX, 286, PW, 150, 17, "", { TextColor3 = FADED, LineHeight = 1.3 })
local rows = {}
for n = 0, 5 do
	local b = button(RX, 78 + n * 40, PW, 38, 21, "", send("Night", n))
	local num = text(RX + 12, 78 + n * 40, 26, 38, 34, tostring(n), { TextYAlignment = "Center", FontFace = FACES.Scrawl })
	local name = text(RX + 46, 78 + n * 40, PW - 50, 38, 21, Lang.of(Config.Nights[n].Name), { TextYAlignment = "Center" })
	rows[n] = { b = b, num = num, name = name }
end
local nightText = text(RX, 330, PW, 74, 16, "", { TextColor3 = FADED, FontFace = FACES.Italic })
local meters = {}
for i, q in { "Speed", "Mind", "Senses" } do
	local y = 408 + (i - 1) * 25
	text(RX, y, 120, 22, 16, T(q), { FontFace = FACES.Typed })
	local cells = {}
	for k = 1, 5 do
		cells[k] = make("Frame", { Position = UDim2.fromOffset(RX + 118 + (k - 1) * 26, y + 7), Size = UDim2.fromOffset(20, 9), BackgroundColor3 = INK, ZIndex = 14 }, sheet)
	end
	meters[q] = cells
end
local go = button(RX, 504, PW, 48, 22, T("Go Outside"), function() end)
go.BackgroundTransparency, go.TextColor3, go.FontFace = 0, SHEET, FACES.Label
local shut = button(LX, 504, 160, 48, 20, T("Close"), function() end)
shut.FontFace = FACES.Label
make("UIStroke", { Color = INK, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, shut)

function HubView.close()
	if menu.Visible then
		menu.Visible = false
		ProximityPromptService.Enabled = true
	end
end
go.Activated:Connect(function()
	HubView.close()
	Act:FireServer("Start")
end)
shut.Activated:Connect(HubView.close)
menu.Activated:Connect(HubView.close)

---------------------------------------------------------------- доска и свечи
local boardTitle: TextLabel, boardText: TextLabel, boardNames: TextLabel
local candles: { { part: BasePart, light: PointLight, k: number, base: number } } = {}
local lit = 0

local function refresh()
	local p = pick()
	local night = Config.Nights[p.night]
	local nightInfo = Lang.of(night.Text)
	lit = p.night
	local party = p.mode == "Party"
	for b, on in { [solo] = not party, [duo] = party } do
		b.BackgroundTransparency = on and 0 or 1
		b.TextColor3 = on and SHEET or INK
	end
	about.Text = T(party and "Everyone signed up for the party goes. Respawns are shared, and every area holds more keys."
		or "Just you and him. No one to distract him, no one to find a key for you.")
	keysLine.Text = T("Keys: {n}", { n = p.keys })
	livesLine.Text = p.lives == 0 and T("No respawns left") or T(party and "Shared respawns: {n}" or "Respawns: {n}", { n = p.lives })
	rosterHead.Visible, help.Visible = party, not party
	rosterHead.Text = T("Party: {n} of {max}", { n = #p.list, max = Config.Party.Max })
	for i, l in roster do
		local m = party and p.list[i]
		l.Text = m and (i == 1 and T("{name} (leader)", { name = m.DisplayName }) or m.DisplayName) or ""
		l.TextColor3 = m == plr and RED or INK
	end
	for n, r in rows do
		local on = n == p.night
		r.b.BackgroundTransparency = on and 0.86 or 1
		r.num.TextColor3 = on and RED or INK
		r.name.TextColor3 = (on or p.leads) and INK or FADED
		r.b.Active = p.leads
	end
	nightText.Text = p.leads and nightInfo or `{nightInfo} {T("The leader picks the night.")}`
	for k, cells in meters do
		for i, c in cells do
			c.BackgroundTransparency = i <= night[k] and 0.1 or 0.82
		end
	end
	go.Text = T(p.leads and "Go Outside" or "Waiting for the leader")
	go.BackgroundTransparency = p.leads and 0 or 0.6
	if boardTitle then
		boardTitle.Text = T("Night {n}. {night}", { n = p.night, night = Lang.of(night.Name) })
		boardText.Text = `{nightInfo}\n\n{keysLine.Text}     {livesLine.Text}`
		local names = {}
		for _, m in p.list do
			table.insert(names, m.DisplayName)
		end
		boardNames.Text = party and T("Party: {names}", { names = table.concat(names, ", ") }) or T("Going alone")
	end
end

function HubView.open()
	refresh()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / (W + 40), v.Y / (H + 40)), 0.3, 1.25)
	menu.Visible = true
	ProximityPromptService.Enabled = false
	Sounds.play("Rustle", nil, 0.7, 1.2)
	if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		GuiService.SelectedObject = go
	end
end

local function chalk(parent: Instance, y: number, h: number, size: number, color: Color3): any
	return make("TextLabel", {
		Position = UDim2.fromScale(0.06, y), Size = UDim2.fromScale(0.88, h), TextSize = size, TextColor3 = color, TextStrokeTransparency = 1, TextWrapped = true,
		TextXAlignment = "Left", TextYAlignment = "Top", LineHeight = 1.05, Text = "", FontFace = FACES.Scrawl,
	}, parent)
end

function HubView.start(state: Instance, act: RemoteEvent, touch: boolean)
	State, Act = state, act
	help.Text = T(touch and "On-screen buttons: run, crouch, light."
		or "Shift: run      C: crouch\nF: flashlight      E: interact")
		.. "\n\n" .. T("To return to the gatehouse mid-run: Roblox menu, Reset Character.")
	for _, s in (workspace :: any):WaitForChild("Map"):WaitForChild("KeySpots"):GetChildren() do
		local z = s:GetAttribute("Zone")
		room[z] = (room[z] or 0) + 1
	end
	local hub = workspace:WaitForChild("Hub") :: any
	local gui = Instance.new("SurfaceGui")
	gui.Name = "HubBoard"
	gui.Adornee, gui.Face = hub:WaitForChild("Board"), Enum.NormalId.Front
	gui.SizingMode, gui.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 70
	gui.LightInfluence, gui.Brightness, gui.ResetOnSpawn = 0.15, 1.6, false
	gui.Parent = plr:WaitForChild("PlayerGui")
	boardTitle = chalk(gui, 0.04, 0.2, 84, CHALK)
	boardText = chalk(gui, 0.25, 0.57, 50, CHALK_DIM)
	boardNames = chalk(gui, 0.84, 0.14, 46, CHALK)
	for i = 1, 5 do
		local c = hub.Candles:WaitForChild("Candle" .. i)
		candles[i] = { part = c, light = c.Light, k = 0, base = c.Light.Brightness }
	end

	local function watch(p: Player)
		for _, a in { "Mode", "Night", "InRun" } do
			p:GetAttributeChangedSignal(a):Connect(refresh)
		end
	end
	Players.PlayerAdded:Connect(function(p)
		watch(p)
		refresh()
	end)
	Players.PlayerRemoving:Connect(function()
		task.delay(0.2, refresh)
	end)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	State:GetAttributeChangedSignal("Leader"):Connect(refresh)
	refresh()

	task.spawn(function()
		while true do
			task.wait(0.06)
			if not plr:GetAttribute("InRun") then
				local t = os.clock()
				for i, c in candles do
					c.k += ((i <= lit and 1 or 0) - c.k) * 0.18
					c.part.Transparency = 1 - math.clamp(c.k, 0, 1)
					c.light.Enabled = c.k > 0.03
					c.light.Brightness = c.base * c.k * (0.86 + 0.28 * math.noise(t * 3.1, i * 7.7))
				end
			end
		end
	end)
end

return HubView
