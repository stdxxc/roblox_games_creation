-- Чем Садовник занят, когда не гонится: сколько это длится, куда смотрит и как стоит.
-- Взгляд считают одинаково сервер (кого он видит) и клиент (куда повёрнута голова и светят глаза).
local Acts = {}

export type Pose = { lean: number, armL: number, armR: number, zL: number, zR: number, pitch: number, tilt: number, twist: number, snip: number }

-- секунды: от и до
Acts.Time = {
	Dig = { 6, 11 }, -- копается в земле
	Flowers = { 8, 14 }, -- поправляет цветы
	Trim = { 7, 12 }, -- стрижёт куст
	Twirl = { 6.4, 9.6 }, -- крутит ножницы
	Look = { 5, 6 }, -- осматривается
	Listen = { 3.5, 5.5 }, -- замер и слушает
	Inspect = { 6, 7.6 }, -- потерял игрока: осматривает комнату
	Loom = { 3, 5 }, -- стоит у укрытия, но не открывает
} :: { [string]: { number } }

-- поворот головы: { секунда, угол }, между точками плавно; + влево, - вправо
local GAZE: { [string]: { { number } } } = {
	Look = { { 0, 0 }, { 0.8, 0.8 }, { 2, 0.8 }, { 3, -0.8 }, { 4.3, -0.8 }, { 5, 0 } },
	Inspect = { { 0, 0 }, { 0.7, 1.15 }, { 1.8, 1.15 }, { 2.8, -1.15 }, { 4, -1.15 }, { 4.8, 0 }, { 5.6, 0.6 }, { 6.6, 0.6 }, { 7.4, 0 } },
	Listen = { { 0, 0 }, { 1, 0.25 }, { 2.2, 0.25 }, { 3.2, -0.25 }, { 5, -0.25 } },
}
function Acts.gaze(name: string, t: number): number
	local keys = GAZE[name]
	if not keys then
		return 0
	end
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t < b[1] then
			local u = math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
			return a[2] + (b[2] - a[2]) * u * u * (3 - 2 * u)
		end
	end
	return keys[#keys][2]
end

-- углы тела; t — секунды с начала занятия. Наклон вперёд отрицательный, рука вперёд положительная
local POSE: { [string]: (number) -> { [string]: number } } = {
	Dig = function(t)
		local d = math.sin(t * 2.4)
		return { lean = -0.62 + d * 0.05, armL = 0.9, armR = 1 + d * 0.35, snip = math.max(0, d) * 0.3 }
	end,
	Flowers = function(t)
		return { lean = -0.34, armL = 1.05 + math.sin(t * 1.9) * 0.16, zL = 0.12 + math.sin(t * 1.3) * 0.16, armR = 0.3, pitch = -0.3, tilt = math.sin(t * 0.8) * 0.12, twist = math.sin(t * 0.55) * 0.12 }
	end,
	Trim = function(t)
		local busy = math.sin(t * 0.9) > -0.4 -- несколько щелчков, пауза, снова
		return { lean = -0.16, armL = 1.15, zL = 0.1, armR = 1.4 + math.sin(t * 0.9) * 0.2, twist = math.sin(t * 0.6) * 0.3, pitch = -0.05, snip = busy and math.max(0, math.sin(t * 6)) * 0.42 or 0.1 }
	end,
	Twirl = function()
		return { lean = -0.04, armL = 0.05, armR = 1.05, zR = -0.12, pitch = -0.3, tilt = -0.12 }
	end,
	Look = function()
		return { lean = -0.05, armR = 0.12 }
	end,
	Listen = function()
		return { lean = -0.17, armR = 0.2, armL = 0.12, tilt = 0.36 }
	end,
	Inspect = function(t)
		return { lean = -0.18, armR = 0.5, armL = 0.15, snip = math.max(0, math.sin(t * 1.6)) * 0.25 }
	end,
	Stun = function(t) -- ослеплён: закрывается руками и мотает головой
		return { lean = 0.16, armL = 2.3 + math.sin(t * 7) * 0.12, armR = 2.1 + math.sin(t * 6) * 0.12, zL = 0.5, zR = -0.5, pitch = 0.35, twist = math.sin(t * 3.2) * 0.3, tilt = math.sin(t * 4) * 0.25 }
	end,
	Rise = function(t) -- вылезает из норы: руками вперёд
		return { lean = -0.5 + math.min(0.4, t * 0.2), armL = 2 - math.min(1.6, t * 0.7), armR = 2.4 - math.min(1.8, t * 0.8), pitch = 0.4 }
	end,
	Loom = function(t)
		return { lean = -0.3, armR = 0.75, armL = 0.3, tilt = math.sin(t * 0.9) * 0.3, pitch = -0.08, snip = math.max(0, math.sin(t * 1.3)) * 0.4 }
	end,
}
function Acts.pose(name: string, t: number, chasing: boolean): Pose
	local p: { [string]: number } = POSE[name] and POSE[name](t) or { lean = chasing and -0.24 or -0.1, armL = chasing and 1.1 or 0, armR = chasing and 1.375 or 0 }
	return { lean = p.lean or 0, armL = p.armL or 0, armR = p.armR or 0, zL = p.zL or -0.06, zR = p.zR or 0.06, pitch = p.pitch or 0, tilt = p.tilt or 0, twist = p.twist or 0, snip = p.snip or 0 }
end
-- ножницы на пальце: три быстрых оборота, короткая пауза
function Acts.spin(name: string, t: number): number
	if name ~= "Twirl" then
		return 0
	end
	local u = math.clamp((t % 3.2 - 0.5) / 2, 0, 1)
	return 6 * math.pi * u * u * (3 - 2 * u)
end

return Acts
