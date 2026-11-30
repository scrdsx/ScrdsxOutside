-- Target filter shared by the aimbot, spin aimbot and triggerbot: who must NOT be shot at.
-- Outside [BETA]: NOTHING here is confirmed yet. Every check is a name-based guess until outside_report.txt comes back:
--   * crewmates: Roblox Team (only if the game uses Teams and you are not neutral), else a crew-ish attribute / value on the
--     Player (Crew, CrewId, CrewName, Gang, ...) that matches yours. The report shows the real key.
--   * protected: ForceField child, safe/shield/spawn-protection attributes, a green Highlight on the character
--   * downed: Downed / Knocked / KnockedOut / Ragdolled style attributes (FiveM-style servers usually have a downed state)
-- Once the report is in, replace the guesses with the real names (like ScrdsxReload did with SafeZoneOutline / Downed).
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local Targets = {
	SkipCrew = true,
	SkipShielded = true,
	SkipDowned = true,
	SkipFriends = false,
	SpawnGrace = 0,
}

local SHIELD_HINT = { "shield", "spawnprot", "protect", "forcefield", "invuln", "godmode", "safezone", "insafe", "pvpsafe", "nopvp", "greenzone" }
local DOWN_HINT = { "downed", "knocked", "knockout", "ragdoll", "bleeding", "incapac", "dying" }
local CREW_KEYS = { "Crew", "CrewId", "CrewID", "CrewName", "Gang", "GangId", "GangName", "Squad", "SquadId", "Party", "PartyId", "Clan", "Faction" }

local function hit(s, list)
	s = s:lower()
	for _, h in ipairs(list) do if s:find(h, 1, true) then return true end end
	return false
end
local function greenish(c) return c.G > 0.45 and c.G > c.R + 0.15 and c.G > c.B + 0.1 end

local function attrMatch(inst, list)
	local ok, a = pcall(inst.GetAttributes, inst)
	if not ok then return false end
	local now = workspace:GetServerTimeNow()
	for k, v in pairs(a) do
		if hit(k, list) then
			if v == true then return true end
			if type(v) == "number" and v > now and v < now + 600 then return true end -- an "until" timestamp still ahead
		end
	end
	return false
end

-- crew value for a player: attribute on the Player, or a Value object directly under it / under a data folder
local function crewOf(plr)
	for _, k in ipairs(CREW_KEYS) do
		local v = plr:GetAttribute(k)
		if v ~= nil and v ~= "" and v ~= 0 and v ~= false then return v end
	end
	for _, k in ipairs(CREW_KEYS) do
		local o = plr:FindFirstChild(k, true)
		if o and o:IsA("ValueBase") and o.Value ~= nil and o.Value ~= "" and o.Value ~= 0 then return o.Value end
	end
	return nil
end

local spawnedAt = setmetatable({}, { __mode = "k" })
local function watch(plr)
	if plr.Character then spawnedAt[plr.Character] = 0 end
	plr.CharacterAdded:Connect(function(c) spawnedAt[c] = os.clock() end)
end
for _, p in ipairs(Players:GetPlayers()) do watch(p) end
Players.PlayerAdded:Connect(watch)

function Targets.IsCrew(plr)
	if plr == lp then return true end
	if lp.Team and plr.Team and not lp.Neutral and plr.Team == lp.Team then return true end
	local mine = crewOf(lp)
	if mine ~= nil and crewOf(plr) == mine then return true end
	return false
end

-- IsFriendsWith is a web call that yields, so it runs once per player in the background and is cached
local friendCache = {}
function Targets.IsFriend(plr)
	local c = friendCache[plr.UserId]
	if c == nil then
		friendCache[plr.UserId] = false
		task.spawn(function()
			local ok, f = pcall(lp.IsFriendsWith, lp, plr.UserId)
			friendCache[plr.UserId] = ok and f or false
		end)
		return false
	end
	return c
end

function Targets.IsShielded(ch)
	if ch:FindFirstChildOfClass("ForceField") then return true end
	if attrMatch(ch, SHIELD_HINT) then return true end
	for _, d in ipairs(ch:GetChildren()) do
		if d:IsA("Highlight") and d.Enabled and ((d.FillTransparency < 0.95 and greenish(d.FillColor)) or (d.OutlineTransparency < 0.95 and greenish(d.OutlineColor))) then
			return true
		end
	end
	local s = spawnedAt[ch]
	if Targets.SpawnGrace > 0 and s and s > 0 and os.clock() - s < Targets.SpawnGrace then return true end
	return false
end

function Targets.IsDowned(ch, hum)
	if attrMatch(ch, DOWN_HINT) then return true end
	if hum and attrMatch(hum, DOWN_HINT) then return true end
	return false
end

-- the character if this player may be shot right now, nil otherwise
function Targets.Valid(plr)
	local ch = plr.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not (hum and hum.Health > 0) then return nil end
	if Targets.SkipCrew and Targets.IsCrew(plr) then return nil end
	if Targets.SkipFriends and Targets.IsFriend(plr) then return nil end
	if Targets.SkipShielded and Targets.IsShielded(ch) then return nil end
	if Targets.SkipDowned and Targets.IsDowned(ch, hum) then return nil end
	return ch
end

function Targets.Tick() end -- kept for aim.lua; nothing to refresh until the report shows outside highlights matter

return Targets
