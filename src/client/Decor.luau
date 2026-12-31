-- Вид карты: ставит модели из набора вместо старых деталей и раскладывает новое снаружи.
-- Старые детали остаются на месте невидимыми: по ним считаются столкновения, взгляд Садовника и подсказки.
-- Набор грузит сервер (Config.KitModel). Не пришёл — карта остаётся такой, как в файле.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Data = require(Shared:WaitForChild("DecorData")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local Decor = {}
Decor.busy = false -- пока true, экран загрузки ждёт
Decor.at = -1e3 -- когда новая карта встала на место
Decor.pieces = nil :: any -- модели набора по именам, когда он загрузился

type Piece = { part: any, at: CFrame, size: Vector3 } -- at: середина детали от точки опоры модели, size: размер в стадах по осям детали

---------------------------------------------------------------- набор
-- Как набор повернулся и растянулся при загрузке, видно по трём меткам 1 x 3 x 2, стоящим уголком в 40 стадах друг от друга.
-- Имена деталей не нужны: каждая модель стоит в своей клетке сетки.
local function spread(cf: CFrame, s: Vector3): Vector3 -- размер вдоль осей мира
	local r, u, l = cf.RightVector * s.X, cf.UpVector * s.Y, cf.LookVector * s.Z
	return Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
end
local function frame(parts: { any }): (CFrame?, number)
	local marks = {}
	for _, p in parts do
		local a = { p.Size.X, p.Size.Y, p.Size.Z }
		table.sort(a)
		if math.abs(a[2] / a[1] - 2) < 0.03 and math.abs(a[3] / a[1] - 3) < 0.04 then
			table.insert(marks, { p = p, k = a[1] })
		end
	end
	for _, o in marks do
		local x, y
		for _, q in marks do
			local d = q.p.Position - o.p.Position
			if q ~= o and math.abs(q.k / o.k - 1) < 0.03 and math.abs(d.Magnitude / o.k - 40) < 0.5 then
				-- вдоль стороны в 1 лежит ось X набора, вдоль стороны в 2 — ось Y (в игре это -Z)
				local along = spread(o.p.CFrame, o.p.Size):Dot(Vector3.new(math.abs(d.X), math.abs(d.Y), math.abs(d.Z)).Unit) / o.k
				if math.abs(along - 1) < 0.1 then
					x = d.Unit
				elseif math.abs(along - 2) < 0.1 then
					y = d.Unit
				end
			end
		end
		if x and y and math.abs(x:Dot(y)) < 0.02 then
			local k = (o.k + math.max(o.p.Size.X, o.p.Size.Y, o.p.Size.Z) / 3) / 2
			local up = x:Cross(y)
			return CFrame.fromMatrix(o.p.Position - up * 1.5 * k, x, up, -y), k
		end
	end
	return nil, 0
end
function Decor.measure(parts: { any }): ({ [string]: Piece }?, string)
	local f, k = frame(parts)
	if not f then
		return nil, "не нашлись метки набора" -- в лог
	end
	local grid = {}
	for _, p in parts do
		local cf = f:ToObjectSpace(p.CFrame)
		local at = cf.Position / k
		local s = spread(cf, p.Size) / k
		for name, q in Data.kit do -- x, y набора и размер: ширина, глубина, высота
			if math.abs(at.X - q[1]) < 6 and math.abs(-at.Z - q[2]) < 6 and math.abs(s.X - q[3]) < 0.06 + q[3] * 0.02 and math.abs(s.Z - q[4]) < 0.06 + q[4] * 0.02 and math.abs(s.Y - q[5]) < 0.06 + q[5] * 0.02 then
				grid[name] = { part = p, at = (cf - cf.Position) + Vector3.new(at.X - q[1], at.Y, at.Z + q[2]), size = p.Size / k }
			end
		end
	end
	for name in Data.kit do
		if not grid[name] then
			return nil, "в наборе не нашлась модель " .. name -- в лог
		end
	end
	return grid :: any, ""
end
-- место и размер детали для модели, поставленной в cf и растянутой в s раз
function Decor.fit(q: Piece, cf: CFrame, s: Vector3): (CFrame, Vector3)
	local rot = q.at - q.at.Position
	local v = rot:VectorToObjectSpace(s)
	return cf * (rot + q.at.Position * s), q.size * Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
end

---------------------------------------------------------------- расстановка
export type Item = { mesh: string, mat: string, shadow: boolean, small: boolean, cf: CFrame, s: Vector3, color: Color3 }
function Decor.items(): { Item }
	local out: { Item } = {}
	for key: string, rows: string in Data.items do
		local h = string.split(key, " ")
		for _, row in string.split(rows, ";") do
			local v = string.split(row, ",")
			local n: { number } = {}
			for i = 1, 9 do
				n[i] = tonumber(v[i]) :: number
			end
			local c = tonumber(v[10], 16) :: number
			table.insert(out, {
				mesh = h[1], mat = h[2], shadow = h[3] == "1", small = h[4] == "1",
				cf = CFrame.new(n[1], n[2], n[3]) * CFrame.fromEulerAnglesYXZ(n[4], n[5], n[6]), s = Vector3.new(n[7], n[8], n[9]),
				color = Color3.fromRGB(c // 65536, c // 256 % 256, c % 256),
			})
		end
	end
	return out
end
-- какие детали карты заменены: по середине и сумме сторон; в готовом файле они могли сдвинуться на пару сотых
local function cell(x: number, y: number, z: number): number
	return (math.floor(x) + 2000) * 4e6 + (math.floor(y) + 100) * 8000 + math.floor(z) + 4000
end
function Decor.finder(): ((any) -> boolean, number)
	local cells: { [number]: { { number } } }, total = {}, 0
	for _, rows: string in Data.hidden do
		for _, row in string.split(rows, ";") do
			local v = string.split(row, ",")
			local e = { tonumber(v[1]) :: number, tonumber(v[2]) :: number, tonumber(v[3]) :: number, tonumber(v[4]) :: number }
			total += 1
			local seen = {}
			for _, dx in { -0.07, 0.07 } do
				for _, dy in { -0.07, 0.07 } do
					for _, dz in { -0.07, 0.07 } do
						local c = cell(e[1] + dx, e[2] + dy, e[3] + dz)
						if not seen[c] then
							seen[c] = true
							cells[c] = cells[c] or {}
							table.insert(cells[c], e)
						end
					end
				end
			end
		end
	end
	return function(p: any): boolean
		local at, s = p.Position, p.Size
		local sum = s.X + s.Y + s.Z
		for _, e in cells[cell(at.X, at.Y, at.Z)] or {} :: any do
			if math.abs(e[1] - at.X) < 0.07 and math.abs(e[2] - at.Y) < 0.07 and math.abs(e[3] - at.Z) < 0.07 and math.abs(e[4] - sum) < 0.1 then
				return true
			end
		end
		return false
	end, total
end

local function build(map: Instance, hub: Instance, phone: boolean, dark: () -> boolean)
	local store = game:GetService("ReplicatedStorage")
	local start = os.clock()
	while not store:FindFirstChild("Kit") do
		if Config.KitModel == 0 or store:GetAttribute("NoKit") or os.clock() - start > 60 then
			return
		end
		task.wait(0.1)
	end
	local kit = store:FindFirstChild("Kit") :: Instance
	local parts: { any } = {}
	repeat
		task.wait()
		parts = kit:GetChildren()
	until #parts >= (kit:GetAttribute("Count") :: number) or os.clock() - start > 80
	local pieces, why = Decor.measure(parts)
	if not pieces then
		warn("Карта остаётся прежней:", why)
		return
	end
	Decor.pieces = pieces
	-- сетки и небо скачиваются сейчас, но зависшая загрузка не должна держать игру вечно
	local fetched = false
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({ kit, game:GetService("Lighting") })
		end)
		fetched = true
	end)
	start = os.clock()
	local mine = {}
	for i = 1, 2 do
		local f = Instance.new("Folder")
		f.Name = "Decor"
		mine[i] = f
	end
	local slice = os.clock()
	local function breathe()
		if os.clock() - slice > (dark() and 0.014 or 0.004) then
			task.wait()
			slice = os.clock()
		end
	end
	local skip = 0
	for _, e in Decor.items() do
		if e.small and phone then -- на телефоне половина травы
			skip += 1
			if skip % 2 == 0 then
				continue
			end
		end
		local q = pieces[e.mesh]
		local p = q.part:Clone()
		p.Name = e.mesh
		p.Material, p.Color, p.CastShadow = (Enum.Material :: any)[e.mat], e.color, e.shadow
		p.CFrame, p.Size = Decor.fit(q, e.cf, e.s)
		p.Parent = mine[e.cf.Z < -900 and 2 or 1]
		breathe()
	end
	for _, s in Data.solids do
		local p = Instance.new("Part")
		p.Name = "Solid"
		p.Anchored, p.CanQuery, p.CanTouch, p.CastShadow, p.Transparency = true, false, false, false, 1
		p.Size = Vector3.new(s[5], s[6], s[7])
		p.CFrame = CFrame.new(s[1], s[2], s[3]) * CFrame.Angles(0, s[4], 0)
		p.Parent = mine[1]
	end
	local old: { BasePart } = {}
	local gone, total = Decor.finder()
	for _, root in { map, hub } do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 and gone(d) then
				table.insert(old, d)
			end
			breathe()
		end
	end
	if #old < total * 0.98 then
		warn(`Карта изменилась: из {total} старых деталей нашлось {#old}`)
	end
	-- Пока игрок смотрит, карту не трогаем: свет на ней пересчитывался бы у него на глазах.
	while not dark() or (not fetched and os.clock() - start < 20) do
		task.wait(0.1)
	end
	-- меняем старое на новое в одном кадре
	Decor.at = os.clock()
	mine[1].Parent, mine[2].Parent = map, hub
	for _, d in old do
		d.Transparency = 1
	end
end

-- dark() — экран сейчас закрыт, карту можно менять
function Decor.start(map: Instance, hub: Instance, phone: boolean, dark: () -> boolean)
	Decor.busy = true
	task.spawn(function()
		local ok, why = pcall(build, map, hub, phone, dark)
		if not ok then
			warn("Карта остаётся прежней:", why)
		end
		Decor.busy = false
	end)
end

return Decor
