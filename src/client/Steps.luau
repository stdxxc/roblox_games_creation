-- Шаги игроков: свой звук, громкость и темп для ходьбы, бега и приседа; дерево и мокрая земля звучат по-разному.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Sounds = require(script.Parent.Sounds)

local Steps = {}
local MODES = {
	Sneak = { gap = 0.78, volume = 1 },
	Walk = { gap = 0.54, volume = 1 },
	Run = { gap = 0.32, volume = 1 },
}
local timers: { [Player]: number } = {}

local function onWood(p: Vector3): boolean
	return math.abs(p.X) < 64.5 and math.abs(p.Z) < 24.5 or math.abs(p.X) < 22.5 and p.Z > -52.5 and p.Z < 0 or (math.abs(p.X) < 10 and p.Z > 24 and p.Z < 31.5) or p.Z < -1000
end

function Steps.start()
	Players.PlayerRemoving:Connect(function(p)
		timers[p] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		for _, p in Players:GetPlayers() do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and not root.Anchored and not p:GetAttribute("Hidden") then
				local v = root.AssemblyLinearVelocity
				local speed = Vector3.new(v.X, 0, v.Z).Magnitude
				if speed < 1.5 then
					timers[p] = 0.12 -- первый шаг слышен почти сразу
				else
					local mode = speed > 13.5 and "Run" or (p:GetAttribute("Crouch") and "Sneak" or "Walk")
					local left = math.min(timers[p] or 0, MODES[mode].gap) - dt
					if left <= 0 then
						left = MODES[mode].gap
						local name = (onWood(root.Position) and "Wood" or "Grass") .. mode
						-- свои шаги без объёма, шаги напарника — из точки, где он стоит
						Sounds.play(name, p ~= Players.LocalPlayer and root or nil, MODES[mode].volume * (0.85 + math.random() * 0.3), 0.92 + math.random() * 0.16)
					end
					timers[p] = left
				end
			end
		end
	end)
end

return Steps
