"""Вносит исправление экрана телефона в плейс, сохранённый из Studio. Меняет только пять скриптов, остальной файл байт в байт.
python tools/phone_fix.py было.rbxlx стало.rbxlx"""
import html, re, sys

LAYERS = '''-- Три слоя. Экранные кнопки Roblox живут на слое 0, поэтому всё, что рисуется поверх мира, лежит под ними.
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
'''
LEAVE = '''local leave = make("TextButton", {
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
'''
FIT = '''-- Кнопки чуть крупнее обычных, слово помещается в одну строку. Место задаём самой кнопке: SetPosition,
-- вызванный до её появления, Roblox иногда теряет, и «Свет» уезжал за нижний край экрана.
local function fitButton(action: string, x: number, y: number)
	if not touch then
		return -- без сенсорного экрана GetButton может ждать вечно
	end
	task.spawn(function()
		local b = ContextActionService:GetButton(action)
		if b then
			b.Size, b.Position = UDim2.fromOffset(56, 56), UDim2.new(1, x, 1, y)
			for _, l in b:GetDescendants() do
				if l:IsA("TextLabel") then
					l.TextScaled, l.TextWrapped, l.TextSize = false, false, 13
				end
			end
		end
	end)
end
fitButton("Sprint", -80, -90)
fitButton("Crouch", -150, -80)
fitButton("Torch", -90, -160)
'''
POS = 'ContextActionService:SetPosition("%s", UDim2.new(1, %s))\n'
FIX = {
    "UI": [
        ('local gui = Instance.new("ScreenGui")\ngui.Name = "Horror"\ngui.ResetOnSpawn = false\ngui.IgnoreGuiInset = true\ngui.DisplayOrder = 10\ngui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")\n', LAYERS),
        ('Position = e[2], ZIndex = 1 })', 'Position = e[2], ZIndex = 1 }, under)'),
        ('local cover = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4 })', 'local cover = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4 }, under)'),
        ('local leave = make("TextLabel", {\n	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -56), Size = UDim2.fromScale(1, 0.05), Text = "", ZIndex = 5,\n}, cover)\n', LEAVE),
        ('	cover.Visible = kind ~= nil\n', '	cover.Visible = kind ~= nil\n	leave.Visible, onLeave = kind ~= nil, nil\n	leave.BackgroundTransparency, leaveEdge.Enabled = touch and 0.25 or 1, touch == true\n'),
        ('	leave.Text = T(touch and "Tap “Leave”" or "[E] Leave")\nend\n', '	leave.Text = T(touch and "Leave" or "[E] Leave")\nend\n-- с этого момента надпись работает как кнопка\nfunction UI.onLeave(f: () -> ())\n	onLeave = f\nend\n'),
        ('Visible = false, Modal = true, ZIndex = 6 })', 'Visible = false, Modal = true, ZIndex = 6 }, full)'),
        ('BackgroundTransparency = 0, ZIndex = 20 })', 'BackgroundTransparency = 0, ZIndex = 20 }, full)'),
        ('TextScaled = true, Text = "", ZIndex = 21,\n})', 'TextScaled = true, Text = "", ZIndex = 21,\n}, full)'),
        ('LineHeight = 1.35, Text = "", ZIndex = 21,\n})', 'LineHeight = 1.35, Text = "", ZIndex = 21,\n}, full)'),
        ('BackgroundTransparency = 0.85, Visible = false, ZIndex = 21 })', 'BackgroundTransparency = 0.85, Visible = false, ZIndex = 21 }, full)'),
        ('local toast = make("TextLabel", {\n	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.74)', '-- на сенсорном экране строка стоит выше, чтобы не налезать на кнопки\nlocal toast = make("TextLabel", {\n	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, game:GetService("UserInputService").TouchEnabled and 0.63 or 0.74)'),
        ('UI.make = make\n', 'UI.make, UI.full = make, full\n'),
    ],
    "Lang": [('\t["Tap “Leave”"] = "Нажмите «Выйти»",\n', '')],
    "HubView": [('Visible = false, Modal = true, ZIndex = 12 })', 'Visible = false, Modal = true, ZIndex = 12 }, UI.full)')],
    "Loading": [('gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = true, false, 100', 'gui.ScreenInsets, gui.ResetOnSpawn, gui.DisplayOrder = Enum.ScreenInsets.None, false, 100')],
    "Client": [
        (POS % ("Torch", "-90, 1, -160"), POS % ("Torch", "-90, 1, -160") + FIT),
        ('			ContextActionService:BindAction("Leave", function(_, st)', '			UI.onLeave(function()\n				Act:FireServer("LeaveHide")\n			end)\n			ContextActionService:BindAction("Leave", function(_, st)'),
        ('			end, true, Enum.KeyCode.E, Enum.KeyCode.ButtonX)\n			ContextActionService:SetTitle("Leave", T("Leave"))\n			' + POS % ("Leave", "-200, 1, -150"), '			end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)\n'),
        ('	' + POS % ("NextMate", "-200, 1, -150"), '	' + POS % ("NextMate", "-200, 1, -150") + '	fitButton("NextMate", -200, -150)\n'),
    ],
}


def patch(name, src):
    for a, b in FIX[name]:
        assert src.count(a) == 1, f"{name}: ожидалось одно совпадение, найдено {src.count(a)}: {a[:80]!r}"
        src = src.replace(a, b)
    return src


def main(old, new):
    raw = open(old, encoding="utf-8", newline="").read()
    done = []

    def item(m):
        body = m.group(0)
        n = re.search(r'<string name="Name">([^<]*)</string>', body)
        s = re.search(r'(<(ProtectedString|string) name="Source">)(.*?)(</\2>)', body, re.S)
        if not n or n.group(1) not in FIX or not s:
            return body
        t = s.group(3)
        cdata = t.startswith("<![CDATA[")
        t = t[9:-3].replace("]]]]><![CDATA[>", "]]>") if cdata else html.unescape(t)
        crlf = "\r\n" in t
        t = patch(n.group(1), t.replace("\r\n", "\n"))
        if crlf:
            t = t.replace("\n", "\r\n")
        t = "<![CDATA[" + t.replace("]]>", "]]]]><![CDATA[>") + "]]>"
        done.append(n.group(1))
        return body[: s.start(3)] + t + body[s.end(3):]

    out = re.sub(r'<Item class="(?:Local|Module)Script"[^>]*>\s*<Properties>.*?</Properties>', item, raw, flags=re.S)
    assert sorted(done) == sorted(FIX), f"исправлены только {done}"
    open(new, "w", encoding="utf-8", newline="").write(out)
    print("готово:", ", ".join(done))


if __name__ == "__main__":
    main(*sys.argv[1:3])
