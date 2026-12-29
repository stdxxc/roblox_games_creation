-- Сторожка: вывески и свечи у кругов и панель выбора ночи, которая появляется, когда встанешь в круг.
-- Кто где стоит, решает сервер (server/Lobby); здесь только читаем атрибуты кругов и шлём нажатия.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local SocialService = game:GetService("SocialService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Rules = require(Shared:WaitForChild("Rules"))
local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)
local Lang = require(game:GetService("ReplicatedFirst"):WaitForChild("Lang")) :: any
local T = Lang.t
local kit = ReplicatedStorage:FindFirstChild("LightKit")
local LightKit = kit and require(kit) :: any -- настройки групп света, если они есть в игре

local HubView = {}
local plr = Players.LocalPlayer
local make, FACES = UI.make, UI.FACES
local PAPER, DIM, RED, NIGHT = Color3.fromRGB(222, 214, 196), Color3.fromRGB(150, 144, 130), Color3.fromRGB(150, 28, 24), Color3.fromRGB(16, 15, 16)
local CHALK, CHALK_DIM = Color3.fromRGB(206, 204, 194), Color3.fromRGB(150, 152, 144)
local TITLES = { Solo = "Solo", Duo = "Party of 2", Party = "Party", Custom = "Custom Party" }

local State: Instance
local Act: RemoteEvent
local room: { [string]: number } = {} -- сколько мест для ключей в каждой зоне
local canInvite = false

type Pad = { m: any, name: string, title: any, count: any, note: any, wicks: { any }, glow: any, full: number, k: number }
local pads: { [string]: Pad } = {}
local mine: Pad? = nil -- круг, в котором стоим

-- кто в круге: первым — главный
local function members(pad: Pad): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("Pad") == pad.name then
			table.insert(out, p)
		end
	end
	local lead = pad.m:GetAttribute("Leader")
	table.sort(out, function(a, b)
		local x, y = a.UserId == lead, b.UserId == lead
		if x ~= y then
			return x
		end
		return a.DisplayName < b.DisplayName
	end)
	return out
end

---------------------------------------------------------------- панель: шесть ночей, отряд, кнопки
local W, H = 1000, 500 -- размер в своих единицах; под экран её подгоняет scale
local menu = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.35, Text = "", AutoButtonColor = false, Visible = false, Modal = true, ZIndex = 12 }, UI.full)
local sheet = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, ZIndex = 13 }, menu)
local scale = make("UIScale", {}, sheet)

local function text(x: number, y: number, w: number, h: number, size: number, str: string, props: { [string]: any }?, parent: Instance?): any
	local l = make("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), TextSize = size, Text = str, TextStrokeTransparency = 1,
		TextXAlignment = "Left", TextYAlignment = "Center", TextWrapped = true, ZIndex = 15,
	}, parent or sheet)
	for k, v in props or {} do
		l[k] = v
	end
	return l
end
local function button(x: number, y: number, w: number, h: number, size: number, str: string, act: () -> ()): (any, any)
	local b = make("TextButton", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), TextSize = size, Text = str, TextStrokeTransparency = 1, FontFace = FACES.Label,
		BackgroundColor3 = NIGHT, BackgroundTransparency = 0.15, AutoButtonColor = false, ZIndex = 14,
	}, sheet)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	local edge = make("UIStroke", { Color = DIM, Transparency = 0.5, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	b.Activated:Connect(function()
		Sounds.play("Rustle", nil, 0.5, 1.5)
		act()
	end)
	return b, edge
end
local function send(what: string, value: any?)
	return function()
		Act:FireServer(what, value)
	end
end

local title = text(20, 0, 400, 62, 58, "", { FontFace = FACES.Scrawl })
-- своя пати: сколько мест и кого пускать
local size = 0
local less = button(430, 8, 54, 50, 34, "–", function()
	Act:FireServer("Size", size - 1)
end)
local places = text(490, 8, 120, 50, 21, "", { TextXAlignment = "Center", FontFace = FACES.Label })
local more = button(616, 8, 54, 50, 30, "+", function()
	Act:FireServer("Size", size + 1)
end)
local closed = false
local who, whoEdge = button(690, 8, 290, 50, 21, "", function()
	Act:FireServer("Friends", not closed)
end)

-- карточки ночей
local CW, GAP = 152, 9.6
local cards = {}
for n = 0, 5 do
	local x = 20 + n * (CW + GAP)
	local b, edge = button(x, 74, CW, 168, 20, "", send("Night", n))
	text(0, 6, CW, 78, 78, tostring(n), { TextXAlignment = "Center", FontFace = FACES.Scrawl }, b)
	local name = text(8, 84, CW - 16, 48, 19, Lang.of(Config.Nights[n].Name), { TextXAlignment = "Center" }, b)
	local pips = {}
	for i = 1, 5 do -- сложность ночи
		pips[i] = make("Frame", { Position = UDim2.fromOffset(CW / 2 - 52 + (i - 1) * 22, 144), Size = UDim2.fromOffset(16, 6), BackgroundColor3 = i <= n and RED or DIM, BackgroundTransparency = i <= n and 0 or 0.75, ZIndex = 15 }, b)
	end
	cards[n] = { b = b, edge = edge, name = name }
end
local about = text(22, 252, 640, 66, 20, "", { FontFace = FACES.Italic, TextYAlignment = "Top", LineHeight = 1.15 })
local keysLine = text(690, 252, 290, 30, 21, "", { FontFace = FACES.Typed, TextXAlignment = "Right" })
local livesLine = text(690, 284, 290, 30, 21, "", { FontFace = FACES.Typed, TextXAlignment = "Right" })
-- места в отряде
local slots = {}
for i = 1, Config.Party.Max do
	local f = make("Frame", { Position = UDim2.fromOffset(20 + (i - 1) * (CW + GAP), 334), Size = UDim2.fromOffset(CW, 50), BackgroundColor3 = NIGHT, BackgroundTransparency = 0.3, ZIndex = 14 }, sheet)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, f)
	local edge = make("UIStroke", { Color = DIM, Transparency = 0.7, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
	slots[i] = { f = f, edge = edge, name = text(8, 0, CW - 16, 50, 18, "", { TextXAlignment = "Center", TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd }, f) }
end
local help = text(22, 330, 960, 58, 18, "", { TextColor3 = DIM })
button(20, 412, 200, 70, 24, T("Step Out"), send("Leave"))
-- приглашение несёт, кто позвал и с какого сервера: по этому сервер найдёт друга (server/Invites)
local invite = button(236, 412, 260, 70, 24, T("Invite a Friend"), function()
	Act:FireServer("Invite")
	local opt = Instance.new("ExperienceInviteOptions")
	opt.PromptMessage = T("Get out of the garden together")
	opt.LaunchData = HttpService:JSONEncode({ host = plr.UserId, job = game.JobId })
	pcall(function()
		SocialService:PromptGameInvite(plr, opt)
	end)
end)
local go, goEdge = button(620, 412, 360, 70, 30, "", send("Start"))

local function left(pad: Pad): number? -- сколько секунд до начала
	local ends = pad.m:GetAttribute("Ends") or 0
	return ends > 0 and math.max(0, math.ceil(ends - workspace:GetServerTimeNow())) or nil
end

local function refresh()
	local pad = mine
	if not pad then
		return
	end
	local m = pad.m
	local kind, max = m:GetAttribute("Kind") :: string, m:GetAttribute("Max") or 1
	local list = members(pad)
	local solo = kind == "Solo"
	local leads = m:GetAttribute("Leader") == plr.UserId
	local n = Rules.night((leads and plr or m):GetAttribute("Night"))
	local mode, count = solo and "Solo" or "Party", math.max(#list, solo and 1 or 2)
	title.Text = T(TITLES[kind])
	size, closed = max, m:GetAttribute("Friends") == true
	local custom = kind == "Custom"
	less.Visible, more.Visible, places.Visible, who.Visible = custom and leads, custom and leads, custom, custom
	places.Text = T("Places: {n}", { n = max })
	less.TextTransparency = max <= math.max(Config.Lobby.CustomMin, #list) and 0.7 or 0
	more.TextTransparency = max >= Config.Party.Max and 0.7 or 0
	who.Text = T(closed and "Friends only" or "Open to everyone")
	who.Active, whoEdge.Transparency = leads, leads and 0.5 or 1
	for i, c in cards do
		local on = i == n
		c.b.BackgroundColor3 = on and Color3.fromRGB(58, 18, 16) or NIGHT
		c.edge.Color, c.edge.Transparency, c.edge.Thickness = on and RED or DIM, on and 0 or 0.6, on and 3 or 1.5
		c.b.Active = leads
		c.name.TextColor3 = (on or leads) and PAPER or DIM
	end
	about.Text = Lang.of(Config.Nights[n].Text)
	local _, keys = Rules.keys(Config, mode, count, room)
	local lives = Rules.respawns(Config, n, mode, count)
	keysLine.Text = T("Keys: {n}", { n = keys })
	livesLine.Text = lives == 0 and T("No respawns left") or T(solo and "Respawns: {n}" or "Shared respawns: {n}", { n = lives })
	help.Visible = solo
	for i, s in slots do
		local p = list[i]
		s.f.Visible = not solo and i <= max
		s.name.Text = p and p.DisplayName or T("empty place")
		s.name.TextColor3 = p == plr and PAPER or p and CHALK or DIM
		s.name.TextTransparency = p and 0 or 0.4
		s.edge.Color, s.edge.Transparency = i == 1 and p and RED or DIM, p and 0.2 or 0.75 -- красная рамка — тот, кто выбирает ночь
	end
	invite.Visible = canInvite and not solo
	local enough, sec = solo or #list >= 2, left(pad)
	local line = not enough and T("Waiting for one more") or T(leads and "Start" or "Waiting for the leader")
	go.Text = enough and sec and `{line}  ·  {sec}` or line
	go.TextSize = enough and leads and 32 or 22
	go.Active = enough and leads
	go.BackgroundColor3 = enough and leads and RED or NIGHT
	go.TextColor3 = enough and leads and PAPER or DIM
	goEdge.Transparency = enough and leads and 1 or 0.7
end

local function fit()
	local v = UI.full.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / (W + 90), v.Y / (H + 24)), 0.3, 1.25) -- по бокам место под вырез камеры
end

function HubView.canInvite(): boolean
	return canInvite
end
function HubView.close()
	mine = nil
	menu.Visible = false
end
-- круг, в котором мы стоим, поменялся
local function moved()
	local name = plr:GetAttribute("Pad")
	local pad = type(name) == "string" and not plr:GetAttribute("InRun") and pads[name] or nil
	if pad == mine then
		return
	end
	mine = pad
	menu.Visible = pad ~= nil
	Sounds.play("Rustle", nil, 0.6, pad and 1.2 or 0.9)
	if pad then
		fit()
		refresh()
		if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
			GuiService.SelectedObject = cards[Rules.night(pad.m:GetAttribute("Night"))].b
		end
	end
end

---------------------------------------------------------------- вывески и свечи
local function chalk(parent: Instance, y: number, h: number, sz: number, color: Color3): any
	return make("TextLabel", {
		Position = UDim2.fromScale(0.04, y), Size = UDim2.fromScale(0.92, h), TextSize = sz, TextColor3 = color, TextStrokeTransparency = 1, Text = "", FontFace = FACES.Scrawl,
	}, parent)
end
local function draw(pad: Pad)
	local m = pad.m
	local n, max, sec = m:GetAttribute("Count") or 0, m:GetAttribute("Max") or 1, left(pad)
	pad.count.Text = `{n} / {max}`
	pad.count.TextColor3 = n > 0 and CHALK or CHALK_DIM
	pad.note.Text = n == 0 and T("Step into the circle")
		or sec and T("Night {n}. Starts in {sec}", { n = m:GetAttribute("Night"), sec = sec })
		or m:GetAttribute("Friends") and T("Night {n}. Friends only", { n = m:GetAttribute("Night") })
		or T("Night {n}", { n = m:GetAttribute("Night") })
	for i, w in pad.wicks do -- горит столько свечей, сколько людей в круге; лишние места своей пати убираем
		w.wick.Transparency = i <= n and 0 or 1
		w.wax.Transparency, w.dish.Transparency = i <= max and 0 or 1, i <= max and 0 or 1
	end
end
local function hang(m: any): Pad
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PadSign"
	gui.Adornee, gui.Face = m:WaitForChild("Sign"), Enum.NormalId.Front
	gui.SizingMode, gui.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 60
	gui.LightInfluence, gui.Brightness, gui.ResetOnSpawn = 0.15, 1.6, false
	gui.Parent = plr:WaitForChild("PlayerGui")
	local head = chalk(gui, 0.02, 0.42, 84, CHALK)
	head.Text = T(TITLES[m:GetAttribute("Kind")])
	local wicks = {}
	for i = 1, m:GetAttribute("Room") or m:GetAttribute("Max") do
		wicks[i] = { wick = m:WaitForChild("Wick" .. i), wax = m:WaitForChild("Wax" .. i), dish = m:WaitForChild("Dish" .. i) }
	end
	local glow = m:WaitForChild("Glow"):WaitForChild("Light")
	return { m = m, name = m.Name, title = head, count = chalk(gui, 0.42, 0.3, 60, CHALK), note = chalk(gui, 0.72, 0.24, 40, CHALK_DIM), wicks = wicks, glow = glow, full = glow.Brightness, k = 0 }
end

function HubView.start(state: Instance, act: RemoteEvent, touch: boolean)
	State, Act = state, act
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(plr)
		end)
		canInvite = ok and can and State:GetAttribute("CanInvite") == true
		refresh()
	end)
	help.Text = T(touch and "On-screen buttons: run, crouch, light."
		or "Shift: run      C: crouch\nF: flashlight      E: interact"):gsub("\n", "      ")
		.. "\n" .. T("To return to the gatehouse mid-run: Roblox menu, Reset Character.")
	for _, s in (workspace :: any):WaitForChild("Map"):WaitForChild("KeySpots"):GetChildren() do
		local z = s:GetAttribute("Zone")
		room[z] = (room[z] or 0) + 1
	end
	for _, m in (workspace :: any):WaitForChild("Hub"):WaitForChild("Pads"):GetChildren() do
		local pad = hang(m)
		pads[m.Name] = pad
		m.AttributeChanged:Connect(function()
			draw(pad)
			if mine == pad then
				refresh()
			end
		end)
		draw(pad)
	end
	local function watch(p: Player)
		p:GetAttributeChangedSignal("Pad"):Connect(refresh)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	for _, a in { "Pad", "InRun" } do
		plr:GetAttributeChangedSignal(a):Connect(moved)
	end
	plr:GetAttributeChangedSignal("Night"):Connect(refresh)
	UI.full:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	moved()

	task.spawn(function()
		local tick = 0
		while true do
			task.wait(0.06)
			if not plr:GetAttribute("InRun") then
				local t = os.clock()
				tick += 1
				for _, pad in pads do
					local n = pad.m:GetAttribute("Count") or 0
					pad.k += ((n > 0 and 0.55 + 0.45 * n / #pad.wicks or 0) - pad.k) * 0.18
					pad.glow.Enabled = pad.k > 0.03
					pad.glow.Brightness = (LightKit and LightKit.brightness(pad.glow) or pad.full) * pad.k * (0.86 + 0.28 * math.noise(t * 3.1, pad.full + #pad.name * 7.7))
					if tick % 5 == 0 and left(pad) then -- отсчёт
						draw(pad)
						if pad == mine then
							refresh()
						end
					end
				end
			end
		end
	end)
end

return HubView
