-- «Мозг» Садовника: состояния, зрение, слух, движение по навигации.
-- Не обращается к сервисам Roblox — всё внешнее приходит через deps, поэтому проверяется тестами.
local Brain = {}
Brain.__index = Brain

export type Target = {
	id: any,
	pos: Vector3, -- уровень ступней
	speed: number,
	crouch: boolean,
	hidden: boolean,
	immune: boolean,
	vel: Vector3?, -- куда бежит, студов в секунду
}
export type HidePoint = { pos: Vector3, occupant: any, face: Vector3? } -- pos: где встать, чтобы открыть; face: само укрытие
export type Deps = {
	nav: any,
	rng: () -> number,
	targets: () -> { Target },
	canSee: (from: Vector3, to: Vector3) -> boolean,
	canTouch: ((from: Vector3, to: Vector3) -> boolean)?, -- нет ли между ними преграды, даже прозрачной
	onCatch: (id: any) -> (),
	onState: (state: string) -> (),
	hides: (() -> { HidePoint })?,
	keySpots: (() -> { Vector3 })?, -- где лежат ненайденные ключи
	garden: { Vector3 }?, -- грядки для мирной ночи
	acts: any?, -- shared/Acts: длительность занятий и взгляд
	posts: { { any } }?, -- NavData.posts: где у него есть дела
	burrows: (() -> { Vector3 })?, -- открытые норы: через них он быстро попадает на другой конец сада
	onBurrow: ((from: Vector3, to: Vector3) -> ())?,
}

local EYE = Vector3.new(0, 7, 0)
local CHEST = Vector3.new(0, 4.5, 0)
-- шаг в сторону точки по горизонтали; nil, если она прямо под ногами
local function toward(from: Vector3, to: Vector3): Vector3?
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	return d.Magnitude > 0.3 and d.Unit or nil
end
local function spun(v: Vector3, a: number): Vector3
	local yaw = math.atan2(v.X, v.Z) + a
	return Vector3.new(math.sin(yaw), 0, math.cos(yaw))
end
local FACING = math.cos(math.rad(65)) -- шагает, только когда почти повернулся туда, куда идёт

function Brain.new(deps: Deps, cfg: any, pos: Vector3)
	local self = setmetatable({}, Brain)
	self.deps, self.cfg = deps, cfg
	self.pos = pos
	self.look = Vector3.new(0, 0, 1)
	self.state = "Idle"
	self.timer = 0
	self.keys = 0
	self.rage = false
	self.path = nil :: any
	self.pathIndex = 1
	self.repath = 0
	self.notice = {} :: { [any]: number }
	self.lastSeen = {} :: { [any]: number } -- когда последний раз видел (по внутренним часам)
	self.clock = 0
	self.target = nil :: any
	self.goal = pos
	self.lastPos = nil :: Vector3? -- где видел в последний раз и куда тот бежал
	self.lastVel = Vector3.zero
	self.check = nil :: any -- укрытие, которое идёт проверять
	self.pose = "" -- Squeeze: протискивается боком, Reach: тянется к игроку
	self.reach = 0 -- сколько уже тянется
	self.act = nil :: any -- чем занят на месте: name, t, len, face, second
	self.post = nil :: any -- дело, к которому идёт
	self.round = nil :: any -- в какой части сада сейчас работает и сколько дел там осталось
	self.inspect, self.loom = false, nil :: any -- дойдя, осмотрит комнату; укрытие, у которого постоит
	self.away, self.far = 0, false -- сколько секунд рядом никого нет; далеко ли он от всех
	self.nextBurrow, self.rise = 0, 0 -- когда снова можно в нору; сколько ещё вылезает
	self.stunned, self.tough = 0, 0 -- сколько ещё ослеплён; до какого времени вспышка на него не действует
	self.lured = false -- идёт на приманку: шаги по дороге его не отвлекают
	self.glance = 0 -- когда можно снова насторожиться, проходя мимо занятого укрытия
	self.areas = {} :: { { name: string, posts: { any } } }
	local byName = {}
	for _, p in deps.posts or {} do
		if not byName[p[1]] then
			byName[p[1]] = { name = p[1], posts = {} }
			table.insert(self.areas, byName[p[1]])
		end
		table.insert(byName[p[1]].posts, { act = p[2], pos = Vector3.new(p[3], p[4], p[5]), face = Vector3.new(p[6], p[4], p[7]) })
	end
	return self
end

function Brain._set(self: any, state: string)
	if self.state ~= state then
		self.state = state
		self.lured = false
		self.act, self.post, self.pose = nil, nil, ""
		self.inspect, self.wantLoom, self.loom = false, false, nil
		self.deps.onState(state)
	end
end

function Brain._go(self: any, goal: Vector3): boolean
	self.goal = goal
	local p = self.deps.nav:findPath(self.pos, goal)
	self.path = p
	self.pathIndex = 1
	if p and #p > 1 then
		-- первая точка — собственная клетка; возвращаться в неё не нужно, если следующая не лестница
		self.pathIndex = 2
	elseif p then
		local d = p[1].pos - self.pos
		if d.X * d.X + d.Z * d.Z < 0.1 then
			self.path = nil -- уже на месте
		end
	end
	return p ~= nil
end

function Brain.reset(self: any, pos: Vector3, idle: number)
	self.pos = pos
	self.path = nil
	self.target = nil
	self.notice, self.lastSeen = {}, {}
	self.lastPos, self.check = nil, nil
	self.pose, self.reach = "", 0
	self.act, self.post, self.round = nil, nil, nil
	self.timer = idle
	self.away, self.far, self.rise, self.stunned, self.lured = 0, false, 0, 0, false
	self.nextBurrow = self.clock + 15
	self:_set("Idle")
end

-- шум или приманка: пойти проверить
function Brain.hear(self: any, pos: Vector3)
	if self.state == "Chase" or self.state == "Idle" or self.state == "Drag" or self.cfg.Peaceful then
		return
	end
	if self.stunned > 0 or self.rise > 0 or (self.lured and self.path) then
		return
	end
	if self.state == "Investigate" and (self.goal - pos).Magnitude < 10 then
		return
	end
	self.check, self.act = nil, nil
	self:_set("Investigate")
	self:_go(pos)
end

-- громкая приманка: колокол, пианино, разбитая бутылка. Бросает всё, кроме погони; true — пошёл
function Brain.lure(self: any, pos: Vector3): boolean
	if self.stunned > 0 or self.rise > 0 then
		return false
	end
	self.lured = false
	self:hear(pos)
	self.lured = self.state == "Investigate"
	return self.lured
end

-- вспышка в глаза: стоит, потом теряет цель и ищет; true — подействовало
-- grabbed — ослепил тот, кого он уже схватил: действует всегда
function Brain.stun(self: any, sec: number, grabbed: boolean?): boolean
	if grabbed then
		self.stunned, self.rise = 0, 0
	elseif self.state == "Idle" or self.cfg.Peaceful or self.stunned > 0 or self.rise > 0 or self.clock < self.tough then
		return false
	end
	self:_set("Search")
	self.stunned, self.target = sec, nil
	self.notice, self.lastSeen = {}, {}
	self.path, self.check, self.act = nil, nil, nil
	self.reach = 0
	return true
end

-- никого рядом слишком долго: ныряет в нору и вылезает недалеко от кого-то из игроков, но не на глазах
function Brain._burrow(self: any, list: { Target }, dt: number)
	local c = self.cfg
	local near = math.huge
	for _, t in list do
		near = math.min(near, (t.pos - self.pos).Magnitude)
	end
	self.far = #list > 0 and near > (c.FarDist or math.huge)
	self.away = self.far and self.away + dt or 0
	if not self.deps.burrows or self.away < c.BurrowAfter or self.clock < self.nextBurrow or self.lured then
		return
	end
	self.nextBurrow = self.clock + 3
	local fit = {}
	local t = list[math.floor(self.deps.rng() * #list) + 1]
	for _, p in self.deps.burrows() do
		local ok = (p - t.pos).Magnitude < c.BurrowFar
		for _, q in list do
			local d = (p - q.pos).Magnitude
			ok = ok and d > c.BurrowNear and (d > 70 or not self.deps.canSee(q.pos + Vector3.new(0, 4.3, 0), p + Vector3.new(0, 3, 0)))
		end
		if ok then
			table.insert(fit, p)
		end
	end
	local p = fit[math.floor(self.deps.rng() * #fit) + 1]
	if not p then
		return
	end
	local from = self.pos
	self:_set("Investigate")
	self.pos, self.path, self.act, self.check = p, nil, nil, nil
	self.look = toward(p, t.pos) or self.look
	self.rise = c.BurrowTime
	self.away, self.far = 0, false
	self.nextBurrow = self.clock + c.BurrowRest
	-- чует не точно: идёт примерно туда
	local a, r = self.deps.rng() * 2 * math.pi, c.BurrowMiss * (0.4 + 0.6 * self.deps.rng())
	self.smell = t.pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	if self.deps.onBurrow then
		self.deps.onBurrow(from, p)
	end
end

function Brain.enrage(self: any)
	self.rage = not self.cfg.Peaceful
end

function Brain._speed(self: any): number
	local c = self.cfg
	if self.state == "Chase" then
		return self.rage and c.RageSpeed or c.ChaseSpeed + c.ChasePerKey * self.keys
	elseif self.state == "Investigate" or self.rage then
		return c.InvestigateSpeed * (self.far and c.FarPace or 1)
	end
	return c.PatrolSpeed * (self.far and c.FarPace or 1) -- вдали от всех не плетётся: сад большой
end

-- останавливается и чем-то занимается; face — к чему повернуться, second — куда развернуться посередине
function Brain._start(self: any, name: string, face: Vector3?, second: Vector3?)
	local r = self.deps.acts and self.deps.acts.Time[name] or { 4, 6 }
	local pace = (name == "Inspect" or name == "Loom") and 1 or self.cfg.ActPace or 1
	self.act = { name = name, t = 0, len = (r[1] + (r[2] - r[1]) * self.deps.rng()) * pace, face = face, second = second, ready = face == nil }
end
-- true — ещё занят
function Brain._acting(self: any, dt: number): boolean
	local a = self.act
	if not a then
		return false
	end
	if a.face then
		self:_turn(a.face, dt)
		a.ready = a.ready or self.look:Dot(a.face) > 0.97
	end
	if not a.ready then
		self.pose = ""
		return true
	end
	self.pose = a.name
	a.t += dt
	if a.second and a.t > 4 then
		a.face, a.second = a.second, nil
	end
	if a.t >= a.len then
		self.act, self.pose = nil, ""
		return false
	end
	return true
end

-- следующее дело: три-пять в одной части сада, потом переходит в другую
function Brain._pickPost(self: any): boolean
	local rng, areas = self.deps.rng, self.areas
	local ts = self.deps.targets()
	local r = self.round
	if not r or r.left <= 0 then
		local area
		local near = #ts > 0 and not (r and r.near) and rng() < self.cfg.NearBias
		if near then
			-- туда, где ближе всего к кому-то из игроков; но не два раза подряд, чтобы не топтался вокруг них
			local t, best = ts[math.floor(rng() * #ts) + 1], math.huge
			for _, a in areas do
				for _, p in a.posts do
					local d = (p.pos - t.pos).Magnitude
					if d < best and a ~= (r and r.area) then
						area, best = a, d
					end
				end
			end
		end
		for _ = 1, 8 do
			area = area or areas[math.floor(rng() * #areas) + 1]
			if area ~= (r and r.area) then
				break
			end
			area = nil
		end
		r = { area = area or areas[1], left = 3 + math.floor(rng() * 3), last = nil, near = near }
		self.round = r
	end
	r.left -= 1
	local post = r.area.posts[math.floor(rng() * #r.area.posts) + 1]
	if post == r.last then
		post = r.area.posts[math.floor(rng() * #r.area.posts) + 1]
	end
	r.last = post
	if self:_go(post.pos) then
		self.post = post
		return true
	end
	return false
end

-- проходя мимо занятого укрытия, может остановиться и осмотреться: где игрок, он при этом не узнаёт
function Brain._passing(self: any, dt: number)
	self.glance -= dt
	local wp = self.path and self.path[self.pathIndex]
	if self.glance > 0 or not self.deps.hides or not wp or wp.stair or self.loom or self.check or self.act then
		return
	end
	self.glance = 1
	for _, h in self.deps.hides() do
		if h.occupant ~= nil and (h.pos - self.pos).Magnitude < 14 and math.abs(h.pos.Y - self.pos.Y) < 4 and self.deps.canSee(self.pos + EYE, h.pos + Vector3.new(0, 3, 0)) then
			self.glance = 35
			if self.deps.rng() < (self.cfg.Inspect or 0) * 0.7 then
				self:_start("Inspect", nil, spun(self.look, 2.2))
			end
			return
		end
	end
end

-- подойти к одному из ближайших укрытий и постоять рядом, не открывая
function Brain._goLoom(self: any): boolean
	local near = {}
	for _, h in self.deps.hides and self.deps.hides() or {} do
		if (h.pos - self.pos).Magnitude < 22 and math.abs(h.pos.Y - self.pos.Y) < 4 then
			table.insert(near, h)
		end
	end
	table.sort(near, function(a, b)
		return (a.pos - self.pos).Magnitude < (b.pos - self.pos).Magnitude
	end)
	local h = near[math.floor(self.deps.rng() * math.min(2, #near)) + 1]
	if h and self:_go(h.pos) then
		self.loom = h
		return true
	end
	return false
end

function Brain._pickPatrol(self: any)
	local rng, nav = self.deps.rng, self.deps.nav
	if #self.areas > 0 and rng() < (self.cfg.Routine or 0) and self:_pickPost() then
		return
	end
	local ts = self.deps.targets()
	local keys = self.deps.keySpots and self.deps.keySpots() or {}
	for _ = 1, 8 do
		local p = nav:randomCell(rng)
		if #keys > 0 and rng() < (self.cfg.KeyBias or 0) then
			-- сторожит то, что ещё не украли
			p = nav:posOf(nav:nearest(keys[math.floor(rng() * #keys) + 1]))
		elseif #ts > 0 and rng() < self.cfg.NearBias then
			-- «режиссёр»: держим его неподалёку от кого-то из игроков, но не прямо на нём
			local t = ts[math.floor(rng() * #ts) + 1]
			for _ = 1, 24 do
				local d = (p - t.pos).Magnitude
				if d > 18 and d < 60 then
					break
				end
				p = nav:randomCell(rng)
			end
		end
		if self:_go(p) then
			return
		end
	end
end

-- поворачивается к нужной стороне с ограниченной скоростью; true — уже можно шагать
function Brain._turn(self: any, dir: Vector3, dt: number): boolean
	local c = self.cfg
	local have, want = math.atan2(self.look.X, self.look.Z), math.atan2(dir.X, dir.Z)
	local diff = (want - have + math.pi) % (2 * math.pi) - math.pi
	local most = (self.state == "Chase" and c.TurnChase or c.TurnCalm) * dt
	local a = have + math.clamp(diff, -most, most)
	self.look = Vector3.new(math.sin(a), 0, math.cos(a))
	return self.look:Dot(dir) > FACING
end

function Brain._move(self: any, dt: number)
	local path = self.path
	self.pose = ""
	if not path then
		return
	end
	local left = self:_speed() * dt
	do
		local wp = path[self.pathIndex]
		local d = wp.pos - self.pos
		local flat = Vector3.new(d.X, 0, d.Z)
		if flat.Magnitude > 0.05 and not self:_turn(flat.Unit, dt) then
			return
		end
		local prev = path[self.pathIndex - 1]
		if wp.tight and prev and prev.tight then
			self.pose = "Squeeze"
			left *= self.cfg.SqueezePace
		end
	end
	while left > 0 and self.pathIndex <= #path do
		local wp = path[self.pathIndex]
		local d = wp.pos - self.pos
		local prev = path[self.pathIndex - 1]
		local onStair = wp.stair or (prev and prev.stair)
		if (self.pose == "Squeeze") ~= ((wp.tight and prev and prev.tight) == true) then
			break -- у края щели скорость другая: остаток шага — в следующий раз
		end
		if not onStair then
			d = Vector3.new(d.X, 0, d.Z)
		end
		local len = d.Magnitude
		if len <= left then
			self.pos = wp.pos
			left -= len
			self.pathIndex += 1
		else
			local p = self.pos + d.Unit * left
			if not onStair then
				p = Vector3.new(p.X, self.deps.nav:heightAt(wp.layer, p.X, p.Z), p.Z)
			end
			self.pos = p
			left = 0
		end
	end
	if self.pathIndex > #path then
		self.path = nil
	end
end

function Brain.sees(self: any, t: Target): boolean
	if t.hidden or t.immune then
		return false
	end
	local c = self.cfg
	local d = t.pos - self.pos
	local dist = d.Magnitude
	if dist > (t.crouch and c.SightRangeCrouch or c.SightRange) then
		return false
	end
	if dist > c.CloseSense and self.state ~= "Chase" then
		local flat = Vector3.new(d.X, 0, d.Z)
		local eyes = self.look
		if self.act and self.act.ready and self.deps.acts then
			eyes = spun(eyes, self.deps.acts.gaze(self.act.name, self.act.t)) -- смотрит туда, куда повернул голову
		end
		if flat.Magnitude > 0.1 and flat.Unit:Dot(eyes) < c.SightCos then
			return false
		end
	end
	return self.deps.canSee(self.pos + EYE, t.pos + Vector3.new(0, t.crouch and 2.5 or 4.3, 0))
end

-- можно ли вытащить игрока, который прячется прямо сейчас
function Brain.sawRecently(self: any, id: any): boolean
	local t = self.lastSeen[id]
	return self.state == "Chase" and self.target == id and t ~= nil and self.clock - t < self.cfg.HideSeenTime
end

function Brain._catch(self: any, id: any)
	self.target = nil
	self.path = nil
	self.notice[id] = nil
	self.timer = 6
	self.pose, self.reach = "", 0
	self:_set("Idle")
	self.deps.onCatch(id)
end

-- потерял из виду: куда идти искать
function Brain._startSearch(self: any)
	local c, rng = self.cfg, self.deps.rng
	self.target = nil
	self.timer = c.SearchTime
	self:_set("Search")
	self.path = nil
	self.check = nil
	local from = self.lastPos or self.pos
	if self.deps.hides and rng() < (c.HideCheck or 0) then
		-- одно из трёх ближайших укрытий: он не знает точно, где вы
		local near = {}
		for _, h in self.deps.hides() do
			local d = (h.pos - from).Magnitude
			if d < 26 then
				table.insert(near, { h = h, d = d })
			end
		end
		table.sort(near, function(a, b)
			return a.d < b.d
		end)
		local q = near[math.floor(rng() * math.min(3, #near)) + 1]
		if q and self:_go(q.h.pos) then
			self.check = { pos = q.h.pos, wait = c.HideCheckTime, face = q.h.face }
			return
		end
	end
	if c.Track then
		local v = self.lastVel
		local ahead = v.Magnitude > 3 and v.Unit * 14 or Vector3.zero
		local id = self.deps.nav:nearest(from + ahead) or self.deps.nav:nearest(from)
		if id then
			self:_go(self.deps.nav:posOf(id))
		end
	end
	if rng() < (c.Inspect or 0) then
		self.inspect = self.path ~= nil or self:_go(from)
	end
end

-- мирная ночь: ходит между грядками и копает
function Brain._garden(self: any, dt: number)
	if self.state == "Work" then
		self.pose = self.work
		if self.timer <= 0 then
			local g = self.deps.garden or {}
			self:_set("Garden")
			if #g > 0 then
				self:_go(g[math.floor(self.deps.rng() * #g) + 1])
			end
		end
	else
		self:_set("Garden")
		self:_move(dt)
		if not self.path then
			self.timer = 5 + self.deps.rng() * 7
			local mid = Vector3.zero -- лицом к грядкам, а не к забору
			for _, g in self.deps.garden or {} do
				mid += g / #self.deps.garden
			end
			local to = Vector3.new(mid.X - self.pos.X, 0, mid.Z - self.pos.Z)
			if to.Magnitude < 1 or self:_turn(to.Unit, dt) then
				local r = self.deps.rng()
				self.work = r < 0.6 and "Dig" or r < 0.8 and "Trim" or "Twirl"
				self:_set("Work")
			end
		end
	end
end

-- игрок спрятался у монстра на глазах: идём и вытаскиваем
function Brain.dragOut(self: any, id: any, pos: Vector3)
	self.target = id
	self:_set("Drag")
	self:_go(pos)
end

function Brain.update(self: any, dt: number)
	local c = self.cfg
	self.clock += dt
	self.timer -= dt
	if self.state == "Idle" then
		if self.timer <= 0 and c.Peaceful then
			self:_garden(dt)
		elseif self.timer <= 0 then
			self:_set("Patrol")
			self:_pickPatrol()
		end
		return
	end
	if c.Peaceful then
		self:_garden(dt)
		return
	end

	local list = self.deps.targets()
	if self.stunned > 0 then
		self.stunned -= dt
		self.pose = "Stun"
		if self.stunned <= 0 then
			self.pose = ""
			self.tough = self.clock + (c.StunRest or 0)
			self:_startSearch()
		end
		return
	elseif self.rise > 0 then
		self.rise -= dt
		self.pose = "Rise"
		if self.rise <= 0 then
			self.pose = ""
			self:_go(self.smell)
		end
		return
	end
	if self.state == "Drag" then
		local t
		for _, q in list do
			if q.id == self.target then
				t = q
			end
		end
		if not t or not t.hidden then
			self:_set(t and "Chase" or "Search")
			self.timer = c.SearchTime
		else
			self:_move(dt * 1.6)
			if not self.path then
				self:_catch(t.id)
			end
			return
		end
	end

	-- чувства
	local chaseT, best, bestD = nil, nil, math.huge
	for _, t in list do
		local d = (t.pos - self.pos).Magnitude
		if self:sees(t) then
			self.lastSeen[t.id] = self.clock
			if t.id == self.target or self.target == nil then
				self.lastPos, self.lastVel = t.pos, t.vel or Vector3.zero
			end
			self.notice[t.id] = (self.notice[t.id] or 0) + dt * (d < 16 and 2 or 1)
			if self.notice[t.id] >= c.NoticeTime and d < bestD then
				best, bestD = t, d
			end
		else
			self.notice[t.id] = math.max(0, (self.notice[t.id] or 0) - dt)
			if not t.hidden and not t.immune then
				local r = t.speed > 14 and c.HearSprint or (t.speed > 6.5 and c.HearWalk or 0)
				if r > 0 and d < r then
					self:hear(t.pos)
				end
			end
		end
		if t.id == self.target then
			chaseT = t
		end
	end
	if best and (self.state ~= "Chase" or not chaseT or bestD < (chaseT.pos - self.pos).Magnitude - 8) then
		self.target = best.id
		chaseT = best
		self.repath = 0
		self:_set("Chase")
	end

	if self.state == "Chase" then
		local unseen = self.clock - (chaseT and self.lastSeen[chaseT.id] or -99)
		if not chaseT or chaseT.immune or chaseT.hidden or (unseen > c.LoseTime and not self.rage) then
			self:_startSearch()
		else
			local d = chaseT.pos - self.pos
			local flat = Vector3.new(d.X, 0, d.Z).Magnitude
			if flat < c.CatchDistance and math.abs(d.Y) < 4 and unseen < 0.3 then
				self:_catch(chaseT.id)
				return
			end
			-- игрок там, куда сетка не ведёт (на постаменте, за саркофагом): подходит вплотную и дотягивается
			local touch = self.deps.canTouch
			local open = not self.path and unseen < 0.3 and (not touch or touch(self.pos + CHEST, chaseT.pos + Vector3.new(0, 3, 0)))
			if open and flat < c.ReachDistance and math.abs(d.Y) < 6 then
				self.pose = "Reach"
				self.reach += dt
				if flat > 0.1 then
					self:_turn(Vector3.new(d.X, 0, d.Z).Unit, dt)
				end
				if self.reach >= c.ReachTime then
					self:_catch(chaseT.id)
				end
				return
			end
			self.reach = 0
			self.repath -= dt
			if self.repath <= 0 or not self.path then
				self.repath = 0.35
				local goal = chaseT.pos
				local v = chaseT.vel
				if v and (c.Lead or 0) > 0 and unseen < 0.3 and flat > 12 then
					-- бежит не за вами, а туда, где вы сейчас окажетесь
					local id = self.deps.nav:nearest(goal + v * (c.Lead * math.min(1, flat / 30)))
					local p = id and self.deps.nav:posOf(id)
					if p and math.abs(p.Y - goal.Y) < 4 and (p - goal).Magnitude < 14 then
						goal = p
					end
				end
				self:_go(goal)
			end
			self:_move(dt)
			if open and not self.path and flat < 14 and math.abs(d.Y) < 4 then
				-- игрок стоит вне сетки (в углу, за мебелью): дотягиваемся напрямую
				local step = math.min(self:_speed() * dt, math.max(flat - 1.5, 0))
				local u = Vector3.new(d.X, 0, d.Z)
				if u.Magnitude > 0.1 and self:_turn(u.Unit, dt) then
					self.pos += u.Unit * step
				end
			end
			return
		end
	end

	self:_burrow(list, dt)
	if self.rise > 0 then
		return
	end
	self:_passing(dt)
	if self:_acting(dt) then
		return
	end
	self:_move(dt)
	if self.check and self.state == "Search" then
		-- подошёл к укрытию: замирает и только потом открывает
		self.timer = math.max(self.timer, 3)
		if not self.path then
			self.pose = "Loom" -- пока не дёрнет дверцу, не отличить от того раза, когда он просто стоит
			local dir = self.check.face and toward(self.pos, self.check.face)
			if dir then
				self:_turn(dir, dt)
			end
			self.check.wait -= dt
			if self.check.wait <= 0 then
				local at = self.check.pos
				self.check = nil
				for _, h in (self.deps.hides :: any)() do
					if h.occupant ~= nil and (h.pos - at).Magnitude < 1 then
						self:_catch(h.occupant)
						return
					end
				end
			end
		end
		return
	end
	if self.state == "Investigate" then
		if not self.path then
			self.timer = c.SearchTime * 0.6
			self:_set("Search")
			self.inspect = self.deps.rng() < (c.Inspect or 0)
		end
	elseif self.state == "Search" then
		if self.inspect or self.loom then
			-- доводит начатое до конца, даже если время поиска вышло
			if self.path then
				return
			elseif self.inspect then
				self.inspect = false
				local v = self.lastVel
				local face = v.Magnitude > 3 and Vector3.new(v.X, 0, v.Z).Unit or self.look
				self:_start("Inspect", face, spun(face, 2.2))
				self.wantLoom = self.deps.rng() < (c.Loom or 0)
			else
				local h = self.loom
				self.loom = nil
				self:_start("Loom", toward(self.pos, h.face or h.pos))
			end
		elseif self.wantLoom then
			self.wantLoom = false
			self:_goLoom()
		elseif self.timer <= 0 then
			self:_set("Patrol")
			self.path = nil
		elseif not self.path then
			for _ = 1, 30 do
				local p = self.deps.nav:randomCell(self.deps.rng)
				if (p - self.pos).Magnitude < 26 and math.abs(p.Y - self.pos.Y) < 4 then
					self:_go(p)
					break
				end
			end
		end
	elseif self.state == "Patrol" and not self.path then
		if self.rage and #list > 0 then
			self:_set("Investigate")
			self:_go(list[1].pos)
		elseif self.post then
			local p = self.post
			self.post = nil
			self:_start(p.act, toward(self.pos, p.face))
			self.rested = true
		elseif self.deps.acts and not self.rested and self.deps.rng() < 0.45 then
			-- дошёл до случайного места: постоит и осмотрится
			local r = self.deps.rng()
			self:_start(r < 0.45 and "Look" or r < 0.75 and "Listen" or "Twirl")
			self.rested = true
		else
			self.rested = false
			self:_pickPatrol()
		end
	end
end

return Brain
