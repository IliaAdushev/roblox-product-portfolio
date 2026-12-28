-- Магазин и монетизация: скины обода и следы за Материю, геймпассы (x2 Материя, VIP,
-- Стартовый набор, Магнит), продукты (бусты, мгновенный рост, пачки Материи), коды, подарок дня.
-- Id Robux-товаров = 0 до публикации: тогда кнопки покупки показывают "скоро".

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local An = require(script.Parent.Parent.Lib.Analytics)

local ShopService = {}

local PlayerData
local Hole

local function find(list, id)
	for _, x in list do
		if x.id == id then
			return x
		end
	end
	return nil
end

-- tx/sku: откуда Материя (для аналитики экономики, см. Lib/Analytics)
local function addMatter(p: Player, n: number, tx: string, sku: string)
	An.add(p, "Matter", n, tx, sku)
end

local function boost(p: Player, seconds: number)
	local now = os.time()
	local cur = p:GetAttribute("BoostUntil") or 0
	p:SetAttribute("BoostUntil", math.max(cur, now) + seconds)
end

local function checkPasses(p: Player)
	for name, id in Config.GamePasses do
		if id ~= 0 then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, p.UserId, id)
			if ok and owns then
				p:SetAttribute("Pass_" .. name, true)
			end
		end
	end
	if p:GetAttribute("Pass_Starter") then
		local d = PlayerData.get(p)
		if d and not d.StarterGiven then
			d.StarterGiven = true
			local S = Config.StarterPack
			addMatter(p, S.matter, "IAP", "Starter")
			boost(p, S.boost)
			d.Skins.trails = d.Skins.trails or {}
			d.Skins.trails[S.trail] = true
			-- след сразу надеваем (если другого нет), иначе покупатель его не замечает
			if (d.Skins.trail or "") == "" then
				d.Skins.trail = S.trail
				p:SetAttribute("SkinTrail", S.trail)
			end
			PlayerData.push(p, "Skins")
		end
	end
	if p:GetAttribute("Pass_VIP") then
		p:SetAttribute("VIP", true)
		local d = PlayerData.get(p)
		if d then
			-- первый раз: сразу надеваем радужный обод, иначе покупатель его не замечает
			if not d.Skins.owned.vip and (d.Skins.rim == "default" or not d.Skins.rim) then
				d.Skins.rim = "vip"
				p:SetAttribute("SkinRim", "vip")
			end
			d.Skins.owned.vip = true
			PlayerData.push(p, "Skins")
		end
	end
end

function ShopService.init(_, services)
	PlayerData = services.PlayerData
	Hole = services.HoleService
	local A = services.ActionService

	A.on("buySkin", function(p: Player, kind: any, id: any)
		local d = PlayerData.get(p)
		local list = if kind == "trail" then Config.Trails else Config.Skins
		local item = find(list, id)
		if not d or not item or item.price <= 0 then
			return
		end
		local owned = if kind == "trail" then d.Skins.trails or {} else d.Skins.owned
		if owned[id] then
			return
		end
		local m = p:GetAttribute("Matter") or 0
		if m < item.price then
			return
		end
		An.add(p, "Matter", -item.price, "Shop", (if kind == "trail" then "Trail_" else "Skin_") .. id)
		owned[id] = true
		if kind == "trail" then
			d.Skins.trails = owned
		end
		PlayerData.push(p, "Skins")
	end)

	A.on("wearSkin", function(p: Player, kind: any, id: any)
		local d = PlayerData.get(p)
		if not d or typeof(id) ~= "string" then
			return
		end
		if kind == "trail" then
			local owned = d.Skins.trails or {}
			if id == "" or owned[id] then
				d.Skins.trail = id
				p:SetAttribute("SkinTrail", id)
			end
		else
			if id == "default" or d.Skins.owned[id] then
				d.Skins.rim = id
				p:SetAttribute("SkinRim", id)
			end
		end
		PlayerData.push(p, "Skins")
	end)

	A.on("redeem", function(p: Player, code: any)
		local d = PlayerData.get(p)
		if not d or typeof(code) ~= "string" then
			return
		end
		code = string.upper(string.gsub(code, "%s", ""))
		local c = Config.Codes[code]
		if not c or d.Codes[code] then
			Net.event("Fx"):FireClient(p, "code", false)
			return
		end
		d.Codes[code] = true
		if c.matter then
			addMatter(p, c.matter, "Gameplay", "Code")
		end
		if c.boost then
			boost(p, c.boost)
		end
		Net.event("Fx"):FireClient(p, "code", true)
	end)

	-- подарки за время в игре: отсчёт с захода (атрибут JoinedAt), забранные за этот заход в PlayClaims "1,2,3"
	A.on("claimPlay", function(p: Player, i: any)
		local g = typeof(i) == "number" and Config.PlayGifts[i]
		local joined = p:GetAttribute("JoinedAt")
		if not g or not joined then
			return
		end
		local claims = p:GetAttribute("PlayClaims") or ""
		if string.find("," .. claims .. ",", "," .. i .. ",", 1, true) then
			return
		end
		if os.time() - joined < g.min * 60 then
			return
		end
		p:SetAttribute("PlayClaims", if claims == "" then tostring(i) else claims .. "," .. i)
		addMatter(p, g.matter, "TimedReward", "PlayGift")
		An.step(p, "Gift")
		if g.boost then
			boost(p, g.boost)
		end
		Net.event("Fx"):FireClient(p, "reward", g.matter)
	end)

	-- подарок дня: выдаётся сам через несколько секунд после захода (раньше его никто не вызывал)
	function ShopService.claimDaily(p: Player)
		local d = PlayerData.get(p)
		if not d then
			return
		end
		local today = math.floor(os.time() / 86400)
		if d.Daily.day >= today then
			return
		end
		d.Daily.streak = if d.Daily.day == today - 1 then math.min(d.Daily.streak + 1, 7) else 1
		d.Daily.day = today
		addMatter(p, Config.DailyBase * d.Daily.streak, "TimedReward", "Daily")
		if d.Daily.streak == 7 then
			boost(p, 900)
		end
		PlayerData.push(p, "Daily")
		Net.event("Fx"):FireClient(p, "reward", Config.DailyBase * d.Daily.streak)
		-- причина вернуться завтра: показываем, сколько дадут (серия до 7 дней)
		local tomorrow = Config.DailyBase * math.min(d.Daily.streak + 1, 7)
		task.delay(1.5, function()
			if p.Parent then
				Net.event("Notify"):FireClient(p, "Daily gift, day %d: +%d Matter! Tomorrow: +%d", { d.Daily.streak, Config.DailyBase * d.Daily.streak, tomorrow }, Color3.fromRGB(120, 220, 120))
			end
		end)
	end

	services.DevHook.register("playTime", function(minutes: number)
		-- проверка подарков за время: "сдвинуть" заход назад на столько минут
		local p = Players:GetPlayers()[1]
		p:SetAttribute("JoinedAt", os.time() - minutes * 60)
		return p:GetAttribute("JoinedAt")
	end)
	services.DevHook.register("buyTest", function(productId: number, purchaseId: string)
		-- имитация покупки продукта через тот же обработчик, что и настоящая
		local p = Players:GetPlayers()[1]
		return tostring(ShopService.processReceipt({ PlayerId = p.UserId, ProductId = productId, PurchaseId = purchaseId }))
	end)
	services.DevHook.register("receiptTest", function()
		-- имитация покупки буста (проверка, что обработчик не падает)
		local p = Players:GetPlayers()[1]
		boost(p, 900)
		return p:GetAttribute("BoostUntil") - os.time()
	end)
end

function ShopService.start()
	local function joined(p: Player)
		p:SetAttribute("JoinedAt", os.time())
		p:SetAttribute("PlayClaims", "")
	end
	Players.PlayerAdded:Connect(joined)
	for _, p in Players:GetPlayers() do
		joined(p)
	end
	PlayerData.loaded:Connect(function(p)
		checkPasses(p)
		task.delay(8, function()
			if p.Parent then
				ShopService.claimDaily(p)
			end
		end)
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(p, passId, bought)
		if bought then
			for name, id in Config.GamePasses do
				if id == passId then
					p:SetAttribute("Pass_" .. name, true)
				end
			end
			checkPasses(p)
			An.funnel(p, "Shop", "Bought")
			Net.event("Fx"):FireClient(p, "bought")
		end
	end)
	-- покупки продуктов: идемпотентно, id покупки запоминаем в профиле
	MarketplaceService.ProcessReceipt = function(info)
		return ShopService.processReceipt(info)
	end
end

function ShopService.processReceipt(info): Enum.ProductPurchaseDecision
	local p = Players:GetPlayerByUserId(info.PlayerId)
	local d = p and PlayerData.get(p)
	if not p or not d then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	d.Receipts = d.Receipts or {}
	if d.Receipts[info.PurchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local P = Config.Products
	local id = info.ProductId
	if id == 0 then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	elseif id == P.boost15 then
		boost(p, 900)
	elseif id == P.boost60 then
		boost(p, 3600)
	elseif id == P.instantGrow then
		local before = Hole.size(p)
		Hole.setSize(p, before * Config.InstantGrow)
		-- уже максимум мира: расти некуда, вместо роста даём Материю, чтобы покупка не пропала
		if Hole.size(p) <= before * 1.01 then
			addMatter(p, Config.MatterPacks.matterM, "IAP", "InstantGrowMax")
		end
	elseif id == P.matterS or id == P.matterM or id == P.matterL then
		for name, n in Config.MatterPacks do
			if P[name] == id then
				addMatter(p, n, "IAP", name)
			end
		end
	else
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	Net.event("Fx"):FireClient(p, "bought")
	An.funnel(p, "Shop", "Bought")
	d.Receipts[info.PurchaseId] = true
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

return ShopService
