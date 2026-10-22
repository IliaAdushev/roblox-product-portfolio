-- Вставить в Studio (MCP execute_luau, Edit): скачать bundle из tools/devsync.py и разложить скрипты.
local HttpService = game:GetService("HttpService")
local body = HttpService:GetAsync("http://127.0.0.1:34875/bundle", true)
local data = HttpService:JSONDecode(body)
local seen = {}
local function ensure(path, upto, className)
	local node = game:GetService(path[1])
	for i = 2, upto do
		local child = node:FindFirstChild(path[i])
		local cls = if i == upto and className then className else "Folder"
		if child and i == upto and className and child.ClassName ~= cls then
			child:Destroy()
			child = nil
		end
		if not child then
			child = Instance.new(cls)
			child.Name = path[i]
			child.Parent = node
		end
		seen[child] = true
		node = child
	end
	return node
end
for _, f in data.files do
	local inst = ensure(f.path, #f.path, f.class)
	if inst.Source ~= f.source then
		inst.Source = f.source
	end
end
local removed = 0
for _, root in data.roots do
	local r = ensure(root, #root, nil)
	for _, d in r:GetDescendants() do
		if not seen[d] and (d:IsA("LuaSourceContainer") or d:IsA("Folder")) then
			d:Destroy()
			removed += 1
		end
	end
end
local sp = game:GetService("StarterPlayer")
sp.CharacterWalkSpeed = 12
sp.CharacterJumpPower = 40
sp.CharacterUseJumpPower = true
game:GetService("Players").CharacterAutoLoads = false
pcall(function()
	game:GetService("Lighting").Technology = Enum.Technology.Future
end)
return string.format("synced %d files, removed %d", #data.files, removed)
