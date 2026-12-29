-- Места в саду: где он роет норы и как что называется. По названиям подписан план в дневнике и всплывают имена комнат.
local Places = {}

-- x, z: каждую ночь открыта только часть этих нор (Config.Monster.Burrows)
Places.Burrows = {
	{ -119, -53 }, { -79, -65 }, { -105, -41 }, { -113, 5 }, { -81, 31 }, { 19, -65 }, { 65, -63 }, { 103, -59 }, { 79, -15 }, { 133, -5 },
	{ 87, 35 }, { 135, -63 }, { -1, 89 }, { -45, 89 }, { 45, 69 }, { -45, 119 }, { 37, 119 }, { -43, 35 }, { 43, 35 },
}

-- название, x0, x1, z0, z1, этаж (1..3; 0 — под открытым небом)
Places.Areas = {
	{ "Hall", -12, 12, -24, 24, 1 },
	{ "Piano Room", -36, -12, 0, 24, 1 },
	{ "Dining Room", -36, -12, -24, 0, 1 },
	{ "Library", 12, 36, 0, 24, 1 },
	{ "Kitchen", 12, 36, -24, 0, 1 },
	{ "Billiard Room", -64, -36, 0, 24, 1 },
	{ "Back Stairs", -64, -36, -24, 0, 1 },
	{ "Study", 36, 64, 0, 24, 1 },
	{ "Workshop", 36, 64, -24, 0, 1 },
	{ "Ballroom", -22, 22, -52, -24, 1 },
	{ "Upstairs Hall", -12, 12, -24, 24, 2 },
	{ "Master Bedroom", -36, -12, 0, 24, 2 },
	{ "Nursery", -36, -12, -24, 0, 2 },
	{ "Guest Room", 12, 36, 0, 24, 2 },
	{ "Bathroom", 12, 36, -24, 0, 2 },
	{ "Portrait Gallery", -64, -36, 0, 24, 2 },
	{ "Sewing Room", -64, -36, -24, 0, 2 },
	{ "Sickroom", 36, 64, 0, 24, 2 },
	{ "Archive", 36, 64, -24, 0, 2 },
	{ "Attic", -64, 64, -24, 24, 3 },
	{ "Greenhouse", 106, 126, 4, 28, 0 },
	{ "Shed", 112, 128, -41, -26, 0 },
	{ "Garden Beds", 73, 104, -39, 2, 0 },
	{ "Old Well", 77, 93, 9, 27, 0 },
	{ "Crypt", -129, -113, 16, 32, 0 },
	{ "Graveyard", -147, -76, -42, -2, 0 },
	{ "Chapel", -140, -124, -96, -70, 0 },
	{ "Old Orchard", -118, -68, -103, -64, 0 },
	{ "Linen Yard", -24, 28, -94, -60, 0 },
	{ "Gazebo", 41, 56, -91, -77, 0 },
	{ "Pond", 70, 103, -101, -66, 0 },
	{ "Carriage Barn", 112, 140, -99, -78, 0 },
	{ "Hedge Maze", -55, 55, 44, 144, 0 },
	{ "Old Gate", -24, 24, 144, 178, 0 },
}

-- 0 — под открытым небом
function Places.floor(p: Vector3): number
	local inside = math.abs(p.X) < 64 and math.abs(p.Z) < 24 or math.abs(p.X) < 22 and p.Z > -52 and p.Z < 0
	return not inside and 0 or p.Y < 12.5 and 1 or p.Y < 25.5 and 2 or 3
end

-- как называется место в точке; nil — просто двор
function Places.at(p: Vector3): string?
	local f = Places.floor(p)
	for _, a in Places.Areas do
		if a[6] == f and p.X > a[2] and p.X < a[3] and p.Z > a[4] and p.Z < a[5] then
			return a[1]
		end
	end
	return nil
end

-- n точек из списка подальше друг от друга; rng — случайное от 0 до 1
function Places.spread(list: { Vector3 }, n: number, rng: () -> number): { number }
	local left, out = {}, {}
	for i in list do
		table.insert(left, i)
	end
	while #out < n and #left > 0 do
		local best, score = 1, -1
		for k, i in left do
			local near = 200
			for _, j in out do
				near = math.min(near, (list[i] - list[j]).Magnitude)
			end
			local s = near * (0.5 + rng())
			if s > score then
				best, score = k, s
			end
		end
		table.insert(out, table.remove(left, best) :: number)
	end
	return out
end

return Places
