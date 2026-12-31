-- Подделка объектов интерфейса Roblox для проверок: свойства, атрибуты, события, раскладка.
local roblox = require("@lune/roblox")
local UDim2 = roblox.UDim2
local Fake = {}
local function signal()
	local s = { list = {} }
	function s:Connect(f)
		table.insert(self.list, f)
		return { Disconnect = function() local i = table.find(self.list, f) if i then table.remove(self.list, i) end end }
	end
	function s:Fire(...) for _, f in table.clone(self.list) do f(...) end end
	return s
end
local order = 0
local Obj = {}
Obj.__index = function(t, k)
	local p = rawget(t, "p")
	if p[k] ~= nil then return p[k] end
	if Obj[k] then return Obj[k] end
	if k == "Activated" or k == "AttributeChanged" or k == "PlayerAdded" or k == "PlayerRemoving" or k == "InputBegan" or k == "InputEnded" or k == "InputChanged" then p[k] = signal() return p[k] end
	return nil
end
-- эти настройки игрока Roblox принимает только от сервера: LocalScript на них падает
local LOCKED = { DevTouchMovementMode = true, DevTouchCameraMode = true, DevComputerMovementMode = true, DevComputerCameraMode = true, DevEnableMouseLock = true }
Obj.__newindex = function(t, k, v)
	if LOCKED[k] and rawget(t, "p").ClassName == "Player" then error(`{k} можно менять только на сервере`) end
	rawget(t, "p")[k] = v
	local ch = rawget(t, "ch")[k]
	if ch then ch:Fire() end
	if k == "Parent" and v then table.insert(rawget(v, "kids"), t) end
end
local function new(class, props)
	order += 1
	local o = setmetatable({ p = { ClassName = class, order = order }, a = {}, ch = {}, ach = {}, kids = {} }, Obj)
	for k, v in props or {} do o[k] = v end
	return o
end
function Obj:GetAttribute(k) return rawget(self, "a")[k] end
function Obj:SetAttribute(k, v)
	local a = rawget(self, "a")
	if a[k] ~= v then
		a[k] = v
		if rawget(self, "ach")[k] then rawget(self, "ach")[k]:Fire() end
		self.AttributeChanged:Fire(k)
	end
end
function Obj:GetAttributeChangedSignal(k) local c = rawget(self, "ach") c[k] = c[k] or signal() return c[k] end
function Obj:GetPropertyChangedSignal(k) local c = rawget(self, "ch") c[k] = c[k] or signal() return c[k] end
function Obj:GetChildren() return table.clone(rawget(self, "kids")) end
function Obj:WaitForChild(n)
	for _, c in rawget(self, "kids") do if c.Name == n then return c end end
	error(`нет {n} в {self.Name}`)
end
function Obj:FindFirstChild(n) for _, c in rawget(self, "kids") do if c.Name == n then return c end end return nil end
Fake.new, Fake.Obj, Fake.signal = new, Obj, signal
Fake.Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return v end }) end })
-- где что на экране: root — слой с AbsoluteSize
function Fake.rects(root)
	local out, view = {}, root.AbsoluteSize
	local function walk(o, x, y, w, h, k)
		if o.Visible == false then return end
		local s, p, a = o.Size, o.Position or UDim2.new(), o.AnchorPoint or roblox.Vector2.new()
		if s then
			local W, H2 = s.X.Scale * w + s.X.Offset * k, s.Y.Scale * h + s.Y.Offset * k
			for _, c in rawget(o, "kids") do if c.ClassName == "UIScale" then k *= c.Scale W *= c.Scale H2 *= c.Scale end end
			x, y = x + p.X.Scale * w + p.X.Offset * k - a.X * W, y + p.Y.Scale * h + p.Y.Offset * k - a.Y * H2
			w, h = W, H2
			local edge, round
			for _, c in rawget(o, "kids") do
				if c.ClassName == "UIStroke" then edge = { c.Color, c.Transparency, c.Thickness } elseif c.ClassName == "UICorner" then round = true end
			end
			table.insert(out, { o = o, x = x, y = y, w = w, h = h, k = k, edge = edge, round = round })
		end
		for _, c in rawget(o, "kids") do walk(c, x, y, w, h, k) end
	end
	for _, c in rawget(root, "kids") do walk(c, 0, 0, view.X, view.Y, 1) end
	return out
end
return Fake
