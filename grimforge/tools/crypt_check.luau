-- Проверка карты склепа (9 залов) в Lune без Studio: lune run tools/crypt_check.luau [число сидов]
local process = require("@lune/process")
local Config = require("../src/shared/Config")
local CryptHalls = require("../src/shared/CryptHalls")

local seeds = tonumber(process.args[1]) or Config.Crypt.Check.Seeds
local cfg = Config.Crypt
local bad = 0
local sigs = {}
for seed = 1, seeds do
	local state = seed * 7919 + 13
	local function rand(): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
	local layout = CryptHalls.Generate(rand, cfg)
	local r = CryptHalls.Check(layout, cfg, cfg.Check.PassWidth)
	local key = {}
	for _, o in layout.openings do
		table.insert(key, o.k * 1000 + o.a0)
	end
	for _, p in layout.props do
		table.insert(key, p.x0 * 7 + p.z0)
	end
	sigs[table.concat(key, ",")] = true
	local minShapes, minCorners = 0, 0
	-- стыки стен (2 на 2): к стыку подходит не больше 3 стен (рука свободна, если линия обрушена или проём/туннель
	-- начинается вплотную к стыку), квадраты стоят только в углах между двумя стенами, не заходят на проёмы
	local jointsOk = true
	local P, T, W, H, JS = layout.pitch, cfg.Thick, cfg.Wall, cfg.Hall, cfg.Joints.Size
	local function lineAt(k: number): number
		return W + k * P - T
	end
	local function armSolid(vertical: boolean, k: number, seg: number, high: boolean): boolean
		for _, c in layout.collapsed do
			if c.vertical == vertical and c.k == k and c.seg == seg then
				return false
			end
		end
		local from = W + seg * P
		for _, o in layout.openings do
			if o.vertical == vertical and o.k == k and o.seg == seg then
				if (not high and o.a0 == from) or (high and o.a1 == from + H) then
					return false
				end
			end
		end
		return true
	end
	minShapes, minCorners = 4, 4
	for k = 1, 2 do
		for l = 1, 2 do
			local solidArms = 0
			for _, a in { { true, k, l - 1, true }, { false, l, k, false }, { true, k, l, false }, { false, l, k - 1, true } } do
				if armSolid(a[1], a[2], a[3], a[4]) then
					solidArms += 1
				end
			end
			minShapes = math.min(minShapes, 4 - solidArms)
			if solidArms > 3 then
				jointsOk = false
			end
			local want, n = 0, 0
			for _, sx in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local i = if sx > 0 then k else k - 1
					local j = if sz > 0 then l else l - 1
					if armSolid(false, l, i, sx < 0) and armSolid(true, k, j, sz < 0) then
						want += 1
					end
				end
			end
			for _, jt in layout.joints do
				if jt.k == k and jt.l == l and jt.size == JS then
					n += 1
					local cx = if jt.sx > 0 then lineAt(k) + T else lineAt(k)
					local cz = if jt.sz > 0 then lineAt(l) + T else lineAt(l)
					local fx0, fx1 = math.min(cx, cx + jt.sx * JS), math.max(cx, cx + jt.sx * JS)
					local fz0, fz1 = math.min(cz, cz + jt.sz * JS), math.max(cz, cz + jt.sz * JS)
					for _, o in layout.openings do
						local ox0, oz0, ox1, oz1
						if o.vertical then
							ox0, oz0, ox1, oz1 = lineAt(o.k), o.a0, lineAt(o.k) + T, o.a1
						else
							ox0, oz0, ox1, oz1 = o.a0, lineAt(o.k), o.a1, lineAt(o.k) + T
						end
						if ox0 < fx1 and ox1 > fx0 and oz0 < fz1 and oz1 > fz0 then
							jointsOk = false
						end
					end
				end
			end
			if n ~= want then
				jointsOk = false
			end
		end
	end
	local ok = r.openingsOk and r.minGap >= cfg.Check.PassWidth and r.maxShare <= cfg.Fill.MaxShare + 1e-9 and r.startClear
		and jointsOk and r.thin == 0 and r.fitConnected and r.twoPaths and r.tunnelsOk and r.minExits >= 2
	if not ok then
		bad += 1
	end
	print(
		string.format(
			"сид %2d: размер %d, проёмов+туннелей %d (туннелей %d), обрушено %d, брусков стен %d, препятствий %d, наполнение %s | проёмы в норме %s, наименьший просвет %.1f, наибольшая доля пола %.1f%%, середина свободна %s, узких щелей %d, квадрат 10 проезжает %s, без любого проёма связно %s, туннели в норме %s, наименьшее число выходов %d | %s",
			seed, r.size, #layout.openings, r.tunnels, r.collapsed, #layout.walls, #layout.props, table.concat(layout.fills, "/"),
			tostring(r.openingsOk), r.minGap, r.maxShare * 100, tostring(r.startClear), r.thin, tostring(r.fitConnected), tostring(r.twoPaths), tostring(r.tunnelsOk), r.minExits,
			(if ok then "ОК" else "ПЛОХО") .. string.format(" | стыки: не больше 3 рук, квадраты в углах %s, свободных рук минимум %d", tostring(jointsOk), minShapes)
		)
	)
end
local distinct = 0
for _ in sigs do
	distinct += 1
end
print(string.format("сидов %d, плохих %d, разных карт %d", seeds, bad, distinct))
