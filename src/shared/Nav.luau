--!native
--!optimize 2
-- Поиск пути по сетке из NavData. Не зависит от PathfindingService, поэтому работает предсказуемо.
local Nav = {}
Nav.__index = Nav

export type Waypoint = { pos: Vector3, layer: number, stair: boolean, tight: boolean }

local STAIR_NODES = 5

function Nav.new(data: any)
	local self = setmetatable({}, Nav)
	self.data = data
	self.nx, self.nz, self.n = data.nx, data.nz, data.nx * data.nz
	self.walk = {} :: { [number]: boolean }
	self.cells = {} :: { number }
	self.extraPos = {} :: { [number]: Vector3 }
	self.links = {} :: { [number]: { number } }
	self.stairs = {} :: { { foot: Vector3, top: Vector3, first: number } }
	self.tight = {} :: { { a: Vector3, b: Vector3, ids: { number } } } -- проходы у́же клетки
	self.isTight = {} :: { [number]: boolean? } -- из них те, где он протискивается боком
	for l, rows in data.layers do
		for j, row in rows do
			for i = 1, #row do
				if string.byte(row, i) == 46 then
					local id = (l - 1) * self.n + (j - 1) * self.nx + (i - 1)
					self.walk[id] = true
					table.insert(self.cells, id)
				end
			end
		end
	end
	local nextId = self.n * #data.layers
	local function link(a: number, b: number)
		self.links[a] = self.links[a] or {}
		self.links[b] = self.links[b] or {}
		table.insert(self.links[a], b)
		table.insert(self.links[b], a)
	end
	for _, s in data.stairs do
		local foot = Vector3.new(s.foot[1], s.foot[2], s.foot[3])
		local top = Vector3.new(s.top[1], s.top[2], s.top[3])
		table.insert(self.stairs, { foot = foot, top = top, first = nextId })
		for k = 0, STAIR_NODES - 1 do
			self.extraPos[nextId + k] = foot:Lerp(top, k / (STAIR_NODES - 1))
			if k > 0 then
				link(nextId + k - 1, nextId + k)
			end
		end
		for _, e in { { s.a, foot, nextId }, { s.b, top, nextId + STAIR_NODES - 1 } } do
			for _, id in self:_cellsNear(e[1], e[2], 1) do
				link(id, e[3])
			end
		end
		nextId += STAIR_NODES
	end
	for _, t in data.tight or {} do
		-- ломаная: x, y, z каждой точки подряд
		local pts: { Vector3 } = {}
		for i = 1, #t, 3 do
			table.insert(pts, Vector3.new(t[i], t[i + 1], t[i + 2]))
		end
		local first = nextId
		local squeeze = not t.wide or nil -- в широком идёт как обычно
		self.extraPos[first], self.isTight[first] = pts[1], squeeze
		for i = 2, #pts do
			local a, b = pts[i - 1], pts[i]
			local n = math.max(1, math.ceil((b - a).Magnitude / data.cell))
			local ids = { nextId }
			for k = 1, n do
				nextId += 1
				self.extraPos[nextId], self.isTight[nextId] = a:Lerp(b, k / n), squeeze
				link(nextId - 1, nextId)
				table.insert(ids, nextId)
			end
			table.insert(self.tight, { a = a, b = b, ids = ids })
		end
		for _, e in { { pts[1], first }, { pts[#pts], nextId } } :: { any } do -- выход из щели — ближайшая клетка
			local near: { any } = self:_cellsNear(self:layerOf(e[1].Y), e[1], 1)
			table.sort(near, function(p, q)
				return (self:posOf(p) - e[1]).Magnitude < (self:posOf(q) - e[1]).Magnitude
			end)
			link(near[1], e[2])
		end
		nextId += 1
	end
	-- места узлов считаем один раз: поиск пути спрашивает их тысячами
	self.at = {} :: { [number]: Vector3 }
	self.px, self.py, self.pz = {} :: { [number]: number }, {} :: { [number]: number }, {} :: { [number]: number }
	for _, list in { self.cells, self.extraPos } :: { any } do
		for k, v in list do
			local id = list == self.cells and v or k
			local p = self:posOf(id)
			self.at[id], self.px[id], self.py[id], self.pz[id] = p, p.X, p.Y, p.Z
		end
	end
	return self
end

function Nav.heightAt(self: any, layer: number, x: number, z: number): number
	if layer == 1 then
		for _, r in self.data.raised do
			if x >= r[1] and x <= r[2] and z >= r[3] and z <= r[4] then
				return r[5]
			end
		end
		return 0
	end
	return self.data.floors[layer]
end

function Nav.layerOf(self: any, y: number): number
	-- y — уровень ступней
	if y < 11 then
		return 1
	elseif y < 24.5 then
		return 2
	end
	return 3
end

function Nav._cell(self: any, x: number, z: number): (number, number)
	local d = self.data
	return math.floor((x - d.x0) / d.cell), math.floor((z - d.z0) / d.cell)
end

function Nav._cellsNear(self: any, layer: number, pos: Vector3, r: number): { number }
	local ci, cj = self:_cell(pos.X, pos.Z)
	local out = {}
	for j = cj - r, cj + r do
		for i = ci - r, ci + r do
			if i >= 0 and i < self.nx and j >= 0 and j < self.nz then
				local id = (layer - 1) * self.n + j * self.nx + i
				if self.walk[id] then
					table.insert(out, id)
				end
			end
		end
	end
	return out
end

function Nav.posOf(self: any, id: number): Vector3
	local e = self.extraPos[id] or self.at and self.at[id]
	if e then
		return e
	end
	local layer = id // self.n + 1
	local k = id % self.n
	local d = self.data
	local x, z = d.x0 + (k % self.nx + 0.5) * d.cell, d.z0 + (k // self.nx + 0.5) * d.cell
	return Vector3.new(x, self:heightAt(layer, x, z), z)
end

-- ближайший узел к точке ступней; учитывает лестницы
function Nav.nearest(self: any, pos: Vector3): number?
	for _, s in self.stairs do
		local dir = s.top - s.foot
		local t = (pos - s.foot):Dot(dir) / dir:Dot(dir)
		if t > 0.08 and t < 0.92 then
			local q = s.foot + dir * t
			local dx, dz = pos.X - q.X, pos.Z - q.Z
			if math.abs(pos.Y - q.Y) < 3 and dx * dx + dz * dz < 12 then
				return s.first + math.floor(t * (STAIR_NODES - 1) + 0.5)
			end
		end
	end
	for _, s in self.tight do
		local dir = s.b - s.a
		local t = (pos - s.a):Dot(dir) / dir:Dot(dir)
		if t > 0 and t < 1 then
			local q = s.a + dir * t
			local dx, dz = pos.X - q.X, pos.Z - q.Z
			if math.abs(pos.Y - q.Y) < 5 and dx * dx + dz * dz < 1.4 then
				return s.ids[math.floor(t * (#s.ids - 1) + 0.5) + 1]
			end
		end
	end
	local layer = self:layerOf(pos.Y)
	for r = 0, 8 do
		local best, bestD = nil, math.huge
		for _, id in self:_cellsNear(layer, pos, r) do
			local d = (self:posOf(id) - pos).Magnitude
			if d < bestD then
				best, bestD = id, d
			end
		end
		if best then
			return best
		end
	end
	return nil
end

function Nav.randomCell(self: any, rng: () -> number): Vector3
	return self:posOf(self.cells[math.floor(rng() * #self.cells) + 1])
end

local NONE: { number } = {}
local DIRS = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 } }

function Nav._clear(self: any, a: number, b: number): boolean
	local pa, pb = self:posOf(a), self:posOf(b)
	local base = (a // self.n) * self.n
	local dx, dz = pb.X - pa.X, pb.Z - pa.Z
	local steps = math.ceil(math.sqrt(dx * dx + dz * dz) / 0.4)
	-- проверяем полосу, а не линию, чтобы не цеплять углы
	local len = math.max(math.sqrt(dx * dx + dz * dz), 1e-3)
	local ox, oz = -dz / len * 0.45, dx / len * 0.45
	for s = 0, steps do
		local t = s / math.max(steps, 1)
		for side = -1, 1, 2 do
			local i, j = self:_cell(pa.X + dx * t + ox * side, pa.Z + dz * t + oz * side)
			if not self.walk[base + j * self.nx + i] then
				return false
			end
		end
	end
	return true
end

function Nav.findPath(self: any, from: Vector3, to: Vector3): { Waypoint }?
	local start, goal = self:nearest(from), self:nearest(to)
	if not start or not goal then
		return nil
	end
	local goalPos = self:posOf(goal)
	local cell = self.data.cell
	local px, py, pz = self.px, self.py, self.pz
	local walk, nx, n1 = self.walk, self.nx, self.n
	local tx, ty, tz = goalPos.X, goalPos.Y, goalPos.Z
	local g: { [number]: number } = { [start] = 0 }
	local came: { [number]: number } = {}
	local closed: { [number]: boolean } = {}
	-- двоичная куча
	local heapId: { number }, heapF: { number } = { start }, { (self:posOf(start) - goalPos).Magnitude }
	local function push(id: number, f: number)
		local i = #heapId + 1
		while i > 1 do
			local p = i // 2
			if heapF[p] <= f then
				break
			end
			heapId[i], heapF[i] = heapId[p], heapF[p]
			i = p
		end
		heapId[i], heapF[i] = id, f
	end
	local function pop(): number
		local top = heapId[1]
		local n = #heapId
		local id, f = heapId[n], heapF[n]
		heapId[n], heapF[n] = nil :: any, nil :: any
		n -= 1
		if n > 0 then
			local i = 1
			while true do
				local c = i * 2
				if c > n then
					break
				end
				if c < n and heapF[c + 1] < heapF[c] then
					c += 1
				end
				if heapF[c] >= f then
					break
				end
				heapId[i], heapF[i] = heapId[c], heapF[c]
				i = c
			end
			heapId[i], heapF[i] = id, f
		end
		return top
	end
	local found = false
	while #heapId > 0 do
		local cur = pop()
		if cur == goal then
			found = true
			break
		end
		if not closed[cur] then
			closed[cur] = true
			local gc = g[cur]
			if walk[cur] then
				local i, layer = cur % nx, cur // n1
				for _, d in DIRS do
					local ni, side, ahead = i + d[1], cur + d[1], d[2] * nx
					local nb = side + ahead
					if ni >= 0 and ni < nx and walk[nb] and not closed[nb] and nb // n1 == layer and (d[3] == 1 or (walk[side] and walk[cur + ahead])) then
						local ng, old = gc + d[3] * cell, g[nb]
						if old == nil or ng < old then
							g[nb], came[nb] = ng, cur
							local dx, dy, dz = px[nb] - tx, py[nb] - ty, pz[nb] - tz
							push(nb, ng + math.sqrt(dx * dx + dy * dy + dz * dz))
						end
					end
				end
			end
			for _, nb in self.links[cur] or NONE do
				-- в щель лезет, только если обход заметно длиннее
				local dx, dy, dz = px[nb] - px[cur], py[nb] - py[cur], pz[nb] - pz[cur]
				local ng = gc + math.sqrt(dx * dx + dy * dy + dz * dz) * (self.isTight[nb] and self.isTight[cur] and 2.5 or 1)
				if not closed[nb] and (g[nb] == nil or ng < g[nb]) then
					g[nb], came[nb] = ng, cur
					dx, dy, dz = px[nb] - tx, py[nb] - ty, pz[nb] - tz
					push(nb, ng + math.sqrt(dx * dx + dy * dy + dz * dz))
				end
			end
		end
	end
	if not found then
		return nil
	end
	local ids = { goal }
	while ids[#ids] ~= start do
		table.insert(ids, came[ids[#ids]])
	end
	local n = #ids
	for i = 1, n // 2 do
		ids[i], ids[n + 1 - i] = ids[n + 1 - i], ids[i]
	end
	-- спрямление
	local out: { Waypoint } = {}
	local function add(id: number)
		local p = self:posOf(id)
		local st = self.extraPos[id] ~= nil
		table.insert(out, { pos = p, layer = st and 0 or id // self.n + 1, stair = st, tight = self.isTight[id] == true })
	end
	local i = 1
	add(ids[1])
	while i < n do
		local j = i + 1
		if self.walk[ids[i]] then
			while j < n and j - i < 24 and self.walk[ids[j + 1]] and ids[j + 1] // self.n == ids[i] // self.n and self:_clear(ids[i], ids[j + 1]) do
				j += 1
			end
		end
		add(ids[j])
		i = j
	end
	return out
end

return Nav
