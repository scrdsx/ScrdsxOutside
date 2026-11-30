-- Gun + movement mods: no recoil, no spread, no camera shake, infinite stamina.
-- From outside_report (2026-11-30): gun stats live in ReplicatedStorage.Shared.CoreWeaponData.Stats[gun] (Spread, AimSpread, Bloom,
-- BloomMax, Recoil = 0 already, a Gta sub-table), camera tuning in Shared.CoreCameraData.Weapons[gun], recoil is read by
-- Shared.CoreWeapons through Kick / HipKick / KickBase / KickMul / HipKickMul keys, stamina by Shared.CoreMove (Stamina / staminaMax).
-- Those are all plain module tables, so the heap walk below reaches them: it pins recoil/kick, spread/bloom, shake keys to zero and
-- stamina keys to their max. UNVERIFIED in game: which of the Kick keys actually drive the camera kick, and where the live stamina
-- number sits (the scan shows counts in the status line).
-- Keys that act as a speed / time / rate are never zeroed (the game divides by them).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local lp = Players.LocalPlayer

local Mods = { NoRecoil = false, NoSpread = false, NoShake = false, InfStamina = false, Info = "idle" }

local SKIP = { "speed", "time", "recover", "rate", "duration", "damp", "delay", "return", "decay", "smooth", "max", "min", "regen", "cost", "drain" }
local GROUPS = {
	NoRecoil = { "recoil", "kick" },
	NoSpread = { "spread", "bloom", "inaccuracy" },
	NoShake = { "shake", "punch", "sway", "bob" },
}
local function has(s, list) for _, w in ipairs(list) do if s:find(w, 1, true) then return true end end return false end
local function zeroOf(v)
	local tv = typeof(v)
	if tv == "number" then return 0 end
	if tv == "Vector3" then return Vector3.zero end
	if tv == "Vector2" then return Vector2.zero end
	if tv == "NumberRange" then return NumberRange.new(0) end
	return nil
end
local function set(t, k, v)
	if isreadonly and setreadonly then
		local ok, ro = pcall(isreadonly, t)
		if ok and ro then pcall(setreadonly, t, false) end
	end
	pcall(function() rawset(t, k, v) end)
end

-- hits[mod] = list of { t = table, k = key, v = original }
local hits = { NoRecoil = {}, NoSpread = {}, NoShake = {} }
local stam = {} -- { t, k, max }

local function restore(mod)
	for _, h in ipairs(hits[mod]) do set(h.t, h.k, h.v) end
	table.clear(hits[mod])
end

local function scan()
	for mod in pairs(hits) do restore(mod) end
	table.clear(stam)
	if not getgc then Mods.Info = "no getgc on this executor"; return end
	local ok, gc = pcall(getgc, true)
	if not ok then Mods.Info = "getgc failed"; return end
	for _, t in ipairs(gc) do
		if type(t) == "table" then
			local n = 0
			for k, v in next, t do
				n = n + 1
				if n > 80 then break end
				if type(k) == "string" then
					local lk = k:lower()
					if not has(lk, SKIP) then
						for mod, words in pairs(GROUPS) do
							if Mods[mod] and has(lk, words) then
								local z = zeroOf(v)
								if z ~= nil then hits[mod][#hits[mod] + 1] = { t = t, k = k, v = v } end
								break
							end
						end
					end
					if Mods.InfStamina and type(v) == "number" and lk:find("stamina", 1, true) and not has(lk, SKIP) then
						local mx = rawget(t, k .. "Max") or rawget(t, "Max" .. k) or rawget(t, "StaminaMax") or rawget(t, "MaxStamina")
						stam[#stam + 1] = { t = t, k = k, max = type(mx) == "number" and mx or math.max(v, 100) }
					end
				end
			end
		end
	end
	Mods.Info = ("recoil %d · spread %d · shake %d · stamina %d  (generic scan)"):format(#hits.NoRecoil, #hits.NoSpread, #hits.NoShake, #stam)
end

local function pin()
	for mod, list in pairs(hits) do
		if Mods[mod] then
			for _, h in ipairs(list) do
				local z = zeroOf(h.v)
				if rawget(h.t, h.k) ~= z then rawset(h.t, h.k, z) end
			end
		end
	end
	if Mods.InfStamina then
		for _, s in ipairs(stam) do
			local v = rawget(s.t, s.k)
			if type(v) == "number" and v < s.max then rawset(s.t, s.k, s.max) end
		end
	end
end

local function anyOn() return Mods.NoRecoil or Mods.NoSpread or Mods.NoShake or Mods.InfStamina end

local pending = false
local function rescan(delay)
	if pending or not anyOn() then return end
	pending = true
	task.delay(delay or 0, function()
		pending = false
		if anyOn() then local ok, err = pcall(scan); if not ok then Mods.Info = "error"; warn("[gunmods] " .. tostring(err)) end end
	end)
end

local bound, conns = nil, {}
local function hookChar(c)
	rescan(1.5)
	conns[#conns + 1] = c.ChildAdded:Connect(function(t) if t:IsA("Tool") then rescan(0.4) end end)
end

function Mods.Set(name, v)
	Mods[name] = v
	if hits[name] and not v then restore(name) end
	if anyOn() then
		if not bound then
			bound = "SOutsideMods" .. math.random(1e5, 9e5)
			RunService:BindToRenderStep(bound, Enum.RenderPriority.First.Value, function() pcall(pin) end)
			conns[#conns + 1] = RunService.Heartbeat:Connect(function() pcall(pin) end)
			if lp.Character then hookChar(lp.Character) end
			conns[#conns + 1] = lp.CharacterAdded:Connect(hookChar)
		end
		rescan(0)
	else
		Mods.Info = "idle"
	end
end

function Mods.Rescan() rescan(0) end

function Mods.Destroy()
	Mods.NoRecoil, Mods.NoSpread, Mods.NoShake, Mods.InfStamina = false, false, false, false
	for mod in pairs(hits) do restore(mod) end
	if bound then pcall(function() RunService:UnbindFromRenderStep(bound) end); bound = nil end
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
end

return Mods
