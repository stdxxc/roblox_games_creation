-- Во время теста Studio держит отдельные копии плагина: в редакторе и в самой игре. Здесь они передают друг другу настройки.
local Link = {}
local list: { any } = {}
local service: any, kinds: any = nil, nil
pcall(function()
	service = game:GetService("PluginConnectionService" :: any)
	kinds = (Enum :: any).PluginConnectionTargetType
end)
local function can(kind: string): boolean
	local ok, yes = pcall(function()
		return service:CanHaveConnectionType(kinds[kind])
	end)
	return ok and yes == true
end
function Link.inTest(): boolean
	return can("Edit")
end
function Link.alive(): boolean
	for _, c in list do
		if c.Connected then
			return true
		end
	end
	return false
end
function Link.send(text: string, except: any?)
	for _, c in list do
		if c ~= except and c.Connected then
			pcall(function()
				c:SendMessage(text)
			end)
		end
	end
end
function Link.start(got: (string, any) -> (), changed: () -> ())
	local function add(c: any)
		if table.find(list, c) then
			return
		end
		table.insert(list, c)
		c:BindToMessage(function(text)
			if type(text) == "string" then
				got(text, c)
			end
		end)
		c:GetPropertyChangedSignal("Connected"):Connect(changed)
		changed()
	end
	pcall(function()
		service.Connected:Connect(add)
	end)
	for _, kind in { "Edit", "Test" } do
		if can(kind) then
			for _, c in service:GetPluginConnectionsOfType(kinds[kind]) do
				add(c)
			end
		end
	end
end
return Link
