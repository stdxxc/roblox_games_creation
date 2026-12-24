-- Правила забега: что меняется от ночи (сложности), режима и числа игроков. Без сервисов Roblox — проверяется тестами.
local Rules = {}

Rules.MIN, Rules.MAX = 0, 5

function Rules.night(n: any): number
	if type(n) ~= "number" or n ~= n then
		return 3
	end
	return math.clamp(math.floor(n), Rules.MIN, Rules.MAX)
end

-- настройки Садовника на эту ночь: общие из Config.Monster, поверх них отличия ночи
function Rules.monster(config: any, night: number): any
	local out = table.clone(config.Monster)
	for k, v in config.Nights[night].Monster or {} do
		out[k] = v
	end
	return out
end

-- сколько ключей прячется в каждой зоне; spots — сколько там всего мест
function Rules.keys(config: any, mode: string, players: number, spots: { [string]: number }): ({ [string]: number }, number)
	local out, total = {}, 0
	for zone, count in config.KeysPerZone do
		if mode == "Party" then
			count = config.Party.KeysPerZone[zone] + math.max(0, math.ceil((players - 2) / 2)) * config.Party.ExtraKeys
		end
		out[zone] = math.clamp(count, 0, spots[zone] or 0)
		total += out[zone]
	end
	return out, total
end

-- общий запас возрождений: один на весь отряд
function Rules.respawns(config: any, night: number, mode: string, players: number): number
	local n = config.Nights[night].Respawns
	if mode == "Party" then
		n += math.max(0, players - 1) * config.Party.RespawnsPerFriend
	end
	return n
end

-- Садовник ускоряется по доле найденных ключей: в пати их больше, но предел скорости тот же
function Rules.anger(config: any, taken: number, total: number): number
	return total > 0 and taken / total * config.AngerSteps or 0
end

return Rules
