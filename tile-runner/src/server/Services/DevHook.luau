-- Только для Studio: команды для тестов через MCP (execute_luau в Server).
--   game.ServerStorage.TR_Dev:Invoke("begin")             -- первый игрок жмёт Begin
--   game.ServerStorage.TR_Dev:Invoke("begin", "Hell")     -- старт в нужной локации
--   game.ServerStorage.TR_Dev:Invoke("walls", 1)          -- стены у пропастей как можно чаще (для теста)
--   game.ServerStorage.TR_Dev:Invoke("hazards", 1)        -- опасности как можно чаще (для теста)
--   game.ServerStorage.TR_Dev:Invoke("money", 5000)       -- добавить денег (для теста магазина)
--   game.ServerStorage.TR_Dev:Invoke("touch", true)       -- показать кнопки телефона на ПК
--   game.ServerStorage.TR_Dev:Invoke("portal", 10)        -- портал через 10 с (для теста, до перезапуска)
--   game.ServerStorage.TR_Dev:Invoke("kind", "Hell:Demon") -- в аду только демоны (nil = как было)
--   game.ServerStorage.TR_Dev:Invoke("hop", 3)            -- поставить игрока на плитку 3
--   game.ServerStorage.TR_Dev:Invoke("auto", true)        -- автопилот (клиент сам бежит и прыгает)
--   game.ServerStorage.TR_Dev:Invoke("state")             -- атрибуты игрока
--   game.ServerStorage.TR_Dev:Invoke("stun")              -- сброс комбо как при стане (тест денег)
--   game.ServerStorage.TR_Dev:Invoke("stop")              -- закончить забег
--   game.ServerStorage.TR_Dev:Invoke("kind", "Lamp")      -- в школе только эта опасность (Locker / Lamp)
--   game.ServerStorage.TR_Dev:Invoke("ghost", true)       -- показать свою копию-призрака рядом (тест пати)
--   game.ServerStorage.TR_Dev:Invoke("give", "Dash")      -- выдать покупку магазина (0 = забрать: "Dash:0")
--   game.ServerStorage.TR_Dev:Invoke("dashgaps", 1)       -- дыры для рывка как можно чаще (0.1 = как было)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DevHook = {}

local defaultKinds: { [string]: { string } }? = nil

function DevHook.init(_, services)
	if not RunService:IsStudio() then
		return
	end
	local Runs = services.Runs
	local f = Instance.new("BindableFunction")
	f.Name = "TR_Dev"
	f.OnInvoke = function(cmd: string, a: any)
		local p = Players:GetPlayers()[1]
		if not p then
			return "no player"
		end
		if cmd == "begin" then
			Runs.begin(p, a)
			return "ok"
		elseif cmd == "walls" then
			local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
			Config.WallRun.Chance = tonumber(a) or 0.12
			Config.WallRun.MinTilesBetween = if (tonumber(a) or 0) >= 0.5 then 3 else 6
			return "ok"
		elseif cmd == "money" then
			p:SetAttribute("TR_Money", (p:GetAttribute("TR_Money") or 0) + (tonumber(a) or 1000))
			return "ok"
		elseif cmd == "give" then
			local id, n = string.match(tostring(a), "^(%w+):?(%d*)$")
			services.PlayerData.update(p, function(d)
				d.Shop[id] = tonumber(n) or 1
			end)
			return "ok"
		elseif cmd == "dashgaps" then
			local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
			local hi = (tonumber(a) or 0) >= 0.5
			Config.DashGap.Chance = tonumber(a) or 0.1
			Config.DashGap.MinTilesBetween = if hi then 3 else 9
			Config.DashGap.FirstTile = if hi then 3 else 8
			Config.DashGap.SteadyJumps = if hi then 2 else 6
			return "ok"
		elseif cmd == "touch" then
			p:SetAttribute("TR_DevTouch", a == true)
			return "ok"
		elseif cmd == "hazards" then
			local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
			Config.Hazards.Chance = tonumber(a) or 0.1
			Config.Hazards.MinTilesBetween = if (tonumber(a) or 0) >= 0.5 then 2 else 5
			Config.Hazards.FirstTile = if (tonumber(a) or 0) >= 0.5 then 2 else 6
			return "ok"
		elseif cmd == "portal" then
			local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
			Config.Locations.PortalSeconds = tonumber(a) or 40
			return "ok"
		elseif cmd == "hop" then
			local top = Runs.tileTop(p, a)
			if not top then
				return "no tile " .. tostring(a)
			end
			p.Character:PivotTo(CFrame.new(top + Vector3.new(0, 3, 0)))
			return "ok"
		elseif cmd == "auto" then
			p:SetAttribute("TR_DevAuto", a == true)
			return "ok"
		elseif cmd == "kind" then
			local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
			-- "Locker" = только это в школе, "Hell:Demon" = только это в аду, nil = как было
			local loc, kind = "School", a
			if typeof(a) == "string" and string.find(a, ":", 1, true) then
				loc, kind = string.match(a, "^(%w+):(%w+)$")
			end
			defaultKinds = defaultKinds or table.clone(Config.Hazards.Kinds)
			if kind then
				Config.Hazards.Kinds[loc] = { kind }
			else
				for k, v in defaultKinds do
					Config.Hazards.Kinds[k] = v
				end
			end
			return "ok"
		elseif cmd == "ghost" then
			p:SetAttribute("TR_DevGhost", a == true)
			return "ok"
		elseif cmd == "stun" then
			Runs.resetCombo(p)
			return "ok"
		elseif cmd == "stop" then
			Runs.stop(p, "fall")
			return "ok"
		elseif cmd == "state" then
			local out = table.clone(p:GetAttributes())
			local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			out.pos = hrp and tostring(hrp.Position)
			return out
		end
		return "unknown"
	end
	f.Parent = ServerStorage
end

return DevHook
