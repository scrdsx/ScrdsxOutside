-- Target filter shared by the aimbot, spin aimbot and triggerbot: who must NOT be shot at.
-- CONFIRMED from outside_report (2026-11-30):
--   * no Roblox Teams. Crews are "clans": Player attributes ClanId / ClanName / ClanTag (+ ClanColor). Party members share PartyId.
--   * protected: Highlight child "SafeOutline" on the character (green outline rgb(70,255,120), added by the SafezoneOutline
--     LocalScript, removed after a few seconds) + character attribute SpawnShield = true
--   * downed: character attributes Downed = true, Crawl = true, DownedUntil / DownedGraceUntil timestamps; Ragdolled = true on death
--   * InCreator = true while a player sits in the character creator (not really in the city)
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local Targets = {
	SkipCrew = true,   -- same ClanId
	SkipParty = true,  -- same PartyId
	SkipShielded = true,
	SkipDowned = true,
	SkipFriends = false,
	SpawnGrace = 0,
}

local function same(key, a, b)
	local x, y = a:GetAttribute(key), b:GetAttribute(key)
	return x ~= nil and x ~= "" and x == y
end

local spawnedAt = setmetatable({}, { __mode = "k" })
local function watch(plr)
	if plr.Character then spawnedAt[plr.Character] = 0 end
	plr.CharacterAdded:Connect(function(c) spawnedAt[c] = os.clock() end)
end
for _, p in ipairs(Players:GetPlayers()) do watch(p) end
Players.PlayerAdded:Connect(watch)

-- crewmate / party member (never yourself as a target either)
function Targets.IsCrew(plr)
	if plr == lp then return true end
	if Targets.SkipCrew and same("ClanId", lp, plr) then return true end
	if Targets.SkipParty and same("PartyId", lp, plr) then return true end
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
	if ch:FindFirstChild("SafeOutline") then return true end
	if ch:GetAttribute("SpawnShield") == true then return true end
	if ch:FindFirstChildOfClass("ForceField") then return true end
	local s = spawnedAt[ch]
	if Targets.SpawnGrace > 0 and s and s > 0 and os.clock() - s < Targets.SpawnGrace then return true end
	return false
end

function Targets.IsDowned(ch)
	-- Ragdolled is NOT used: it is true for ~1.3 s at the moment of going down and then false again (second report), and can
	-- be set on players who are still up; Downed stays true for the whole down, Crawl follows it
	return ch:GetAttribute("Downed") == true or ch:GetAttribute("Crawl") == true
end

-- the character if this player may be shot right now, nil otherwise
function Targets.Valid(plr)
	local ch = plr.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not (hum and hum.Health > 0) then return nil end
	if ch:GetAttribute("InCreator") == true then return nil end
	if Targets.IsCrew(plr) then return nil end
	if Targets.SkipFriends and Targets.IsFriend(plr) then return nil end
	if Targets.SkipShielded and Targets.IsShielded(ch) then return nil end
	if Targets.SkipDowned and Targets.IsDowned(ch) then return nil end
	return ch
end

function Targets.Tick() end -- kept for aim.lua

return Targets
