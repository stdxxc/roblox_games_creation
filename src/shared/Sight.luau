-- Можно ли дотянуться до предмета: между игроком и подсказкой не должно быть стены, изгороди или стекла.
-- Клиент прячет лишние подсказки, сервер проверяет то же самое ещё раз.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Sight = {}
Sight.TAG = "Reach"

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true -- стекло прозрачно для взгляда, но рукой сквозь него не взять

local function free(from: Vector3, to: Vector3): boolean
	local hit = workspace:Raycast(from, to - from, params)
	return hit == nil or (hit.Position - to).Magnitude < 0.35 -- предмет лежит на самой поверхности
end

-- from — голова игрока; slack — насколько сервер снисходителен к задержке связи
function Sight.reaches(prompt: ProximityPrompt, from: Vector3, slack: number?): boolean
	local part = prompt.Parent :: any
	if not part then
		return false
	end
	local model = part:FindFirstAncestorOfClass("Model") or part:FindFirstAncestor("Gate")
	local skip: { Instance } = { model or part }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(skip, p.Character)
		end
	end
	params.FilterDescendantsInstances = skip
	local points = { part.Position, part.Position + Vector3.new(0, 0.6, 0) }
	local exit = model and model:FindFirstChild("Exit")
	if exit then -- укрытие: достаточно видеть место перед ним
		table.insert(points, exit.Position)
	end
	local eyes = { from }
	if slack then
		for _, d in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			if free(from, from + d * slack) then -- сдвигаемся только туда, где пусто, а не за стену
				table.insert(eyes, from + d * slack)
			end
		end
	end
	for _, e in eyes do
		for _, p in points do
			if free(e, p) then
				return true
			end
		end
	end
	return false
end

-- на клиенте: у недоступных подсказок дальность становится нулевой
function Sight.watch()
	task.spawn(function()
		while true do
			task.wait(0.1)
			local ch = Players.LocalPlayer.Character
			local head = ch and ch:FindFirstChild("Head") :: BasePart?
			if head then
				for _, p in CollectionService:GetTagged(Sight.TAG) do
					local prompt, part = p :: ProximityPrompt, p.Parent :: any
					local dist = prompt:GetAttribute("Dist") :: number?
					if dist and part and part:IsA("BasePart") and prompt:IsDescendantOf(workspace) then
						local close = (part.Position - head.Position).Magnitude < dist + 6
						local want = close and Sight.reaches(prompt, head.Position) and dist or 0
						if prompt.MaxActivationDistance ~= want then
							prompt.MaxActivationDistance = want
						end
					end
				end
			end
		end
	end)
end

return Sight
