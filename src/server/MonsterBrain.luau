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
export type HidePoint = { pos: Vector3, occupant: any } -- pos: где встать, чтобы открыть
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
}

local EYE = Vector3.new(0, 7, 0)
local CHEST = Vector3.new(0, 4.5, 0)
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
	return self
end

function Brain._set(self: any, state: string)
	if self.state ~= state then
		self.state = state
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
	self.timer = idle
	self:_set("Idle")
end

-- шум или приманка: пойти проверить
function Brain.hear(self: any, pos: Vector3)
	if self.state == "Chase" or self.state == "Idle" or self.state == "Drag" or self.cfg.Peaceful then
		return
	end
	if self.state == "Investigate" and (self.goal - pos).Magnitude < 10 then
		return
	end
	self.check = nil
	self:_set("Investigate")
	self:_go(pos)
end

function Brain.enrage(self: any)
	self.rage = not self.cfg.Peaceful
end

function Brain._speed(self: any): number
	local c = self.cfg
	if self.state == "Chase" then
		return self.rage and c.RageSpeed or c.ChaseSpeed + c.ChasePerKey * self.keys
	elseif self.state == "Investigate" or self.rage then
		return c.InvestigateSpeed
	end
	return c.PatrolSpeed
end

function Brain._pickPatrol(self: any)
	local rng, nav = self.deps.rng, self.deps.nav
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
		if flat.Magnitude > 0.1 and flat.Unit:Dot(self.look) < c.SightCos then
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
			self.check = { pos = q.h.pos, wait = c.HideCheckTime }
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
end

-- мирная ночь: ходит между грядками и копает
function Brain._garden(self: any, dt: number)
	if self.state == "Work" then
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

	self:_move(dt)
	if self.check and self.state == "Search" then
		-- подошёл к укрытию: замирает и только потом открывает
		self.timer = math.max(self.timer, 3)
		if not self.path then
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
		end
	elseif self.state == "Search" then
		if self.timer <= 0 then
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
		else
			self:_pickPatrol()
		end
	end
end

return Brain
