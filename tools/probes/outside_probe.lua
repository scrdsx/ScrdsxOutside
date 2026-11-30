-- outside_probe.lua : Outside [BETA] (place 132242344291615) dump for the script: who is an enemy (crews), who must not be shot
-- (downed / safe zone / spawn protection), how guns are built and fire, recoil/spread/stamina tables, vehicles, anticheat names.
-- How to run it:
--   1. execute it in a full-ish server
--   2. stand near the spawn / a safe zone for a bit so a few players spawn near you
--   3. take out a gun, fire a full mag at a wall, reload; then pull out the knife and swing it a few times
--   4. sprint until stamina drops (if the game has it), get into a car for a few seconds and drive, get out
--   5. if you can: get downed / die once, and stand near a downed player
--   6. press Right Ctrl  -> clipboard + workspace/outside_report.txt (stops by itself after 4 minutes)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")
local CS = game:GetService("CollectionService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.OutsideProbe then pcall(env.OutsideProbe.Stop) end

local T0 = os.clock()
local out, active, conns = {}, true, {}
local function log(s) out[#out + 1] = ("[+%6.2f] %s"):format(os.clock() - T0, s) end
local function full(i) local ok, r = pcall(game.GetFullName, i); return ok and r or tostring(i) end
local function v3(v) return ("(%.1f,%.1f,%.1f)"):format(v.X, v.Y, v.Z) end
local function col(c) return ("rgb(%d,%d,%d)"):format(c.R * 255, c.G * 255, c.B * 255) end
local function fmt(v, depth)
	depth = depth or 0
	local t = typeof(v)
	if t == "Instance" then return "<" .. v.ClassName .. " " .. full(v) .. ">" end
	if t == "Vector3" then return "V3" .. v3(v) end
	if t == "CFrame" then return "CF" .. v3(v.Position) end
	if t == "Color3" then return col(v) end
	if t == "table" then
		if depth > 1 then return "{...}" end
		local p = {}
		for k, x in pairs(v) do p[#p + 1] = tostring(k) .. "=" .. fmt(x, depth + 1); if #p > 12 then p[#p + 1] = "..."; break end end
		return "{" .. table.concat(p, ", ") .. "}"
	end
	if t == "string" then return ("%q"):format(v:sub(1, 80)) end
	return tostring(v)
end
local function attrs(i)
	local p = {}
	local ok, a = pcall(i.GetAttributes, i)
	if ok then for k, v in pairs(a) do p[#p + 1] = k .. "=" .. fmt(v) end end
	table.sort(p)
	return table.concat(p, "  ")
end
local function tags(i)
	local ok, t = pcall(CS.GetTags, CS, i)
	return ok and #t > 0 and ("  tags: " .. table.concat(t, ",")) or ""
end
local VISUAL = { Highlight = true, ForceField = true, SelectionBox = true, BoxHandleAdornment = true, ParticleEmitter = true,
	Beam = true, PointLight = true, BillboardGui = true }
local function describe(d)
	local s = d.ClassName .. " " .. d.Name
	pcall(function()
		if d:IsA("Highlight") then
			s = s .. (" fill=%s/%.2f outline=%s/%.2f enabled=%s adornee=%s"):format(col(d.FillColor), d.FillTransparency,
				col(d.OutlineColor), d.OutlineTransparency, tostring(d.Enabled), d.Adornee and full(d.Adornee) or "nil")
		elseif d:IsA("ForceField") then s = s .. " visible=" .. tostring(d.Visible)
		elseif d:IsA("BillboardGui") then
			local txt = {}
			for _, l in ipairs(d:GetDescendants()) do if l:IsA("TextLabel") and l.Text ~= "" then txt[#txt + 1] = l.Name .. "=" .. ("%q"):format(l.Text:sub(1, 40)) .. " " .. col(l.TextColor3) end end
			s = s .. " texts: " .. table.concat(txt, " | ")
		end
	end)
	local a = attrs(d)
	return s .. (a ~= "" and ("  attrs: " .. a) or "")
end
local function hint(s, words) s = s:lower(); for _, w in ipairs(words) do if s:find(w, 1, true) then return true end end return false end

-- 1. OVERVIEW: teams, crews, leaderstats, player data ------------------------------------------------------------------------------
log("place " .. game.PlaceId .. "  job " .. game.JobId .. "  players " .. #Players:GetPlayers() .. "  me " .. lp.Name)
log("Teams: " .. #Teams:GetTeams())
for _, t in ipairs(Teams:GetTeams()) do log(("   team %s color=%s auto=%s players=%d"):format(t.Name, tostring(t.TeamColor), tostring(t.AutoAssignable), #t:GetPlayers())) end
local function playerInfo(plr)
	log(("== player %s (%s) team=%s neutral=%s  attrs: %s%s"):format(plr.Name, plr.DisplayName, plr.Team and plr.Team.Name or "nil",
		tostring(plr.Neutral), attrs(plr), tags(plr)))
	for _, c in ipairs(plr:GetChildren()) do
		if not (c:IsA("Backpack") or c:IsA("PlayerGui") or c:IsA("PlayerScripts") or c:IsA("StarterGear")) then
			local vals = {}
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("ValueBase") then vals[#vals + 1] = d.Name .. "=" .. fmt(d.Value); if #vals > 25 then vals[#vals + 1] = "..."; break end end
			end
			log(("      %s:%s  %s  %s"):format(c.Name, c.ClassName, attrs(c), table.concat(vals, "  ")))
		end
	end
	local bp = plr:FindFirstChildOfClass("Backpack")
	if bp then
		local tools = {}
		for _, t in ipairs(bp:GetChildren()) do tools[#tools + 1] = t.Name .. ":" .. t.ClassName end
		log("      backpack: " .. table.concat(tools, ", "))
	end
end
for _, p in ipairs(Players:GetPlayers()) do playerInfo(p) end

-- 2. CHARACTERS: health, attributes, odd children, overhead tags (crew name), visual protection -----------------------------------
local function snapshot(plr, why)
	local ch = plr.Character
	if not ch then return end
	local hum = ch:FindFirstChildOfClass("Humanoid")
	log(("-- %s  %s  hp=%s/%s state=%s seat=%s  attrs: %s%s"):format(why, plr.Name, hum and ("%.0f"):format(hum.Health) or "?",
		hum and ("%.0f"):format(hum.MaxHealth) or "?", hum and tostring(hum:GetState()) or "?", hum and hum.SeatPart and full(hum.SeatPart) or "nil", attrs(ch), tags(ch)))
	if hum then local ha = attrs(hum); if ha ~= "" then log("      humanoid attrs: " .. ha) end end
	for _, d in ipairs(ch:GetDescendants()) do
		if VISUAL[d.ClassName] then log("      " .. d:GetFullName():sub(#ch:GetFullName() + 2) .. " : " .. describe(d)) end
	end
	local odd = {}
	for _, c in ipairs(ch:GetChildren()) do
		if not (c:IsA("BasePart") or c:IsA("Accessory") or c:IsA("Clothing") or c:IsA("BodyColors") or c:IsA("Humanoid") or c:IsA("ShirtGraphic")) then
			local extra = ""
			if c:IsA("ValueBase") then extra = "=" .. fmt(c.Value) elseif c:IsA("Tool") then extra = "{" .. attrs(c) .. "}" end
			odd[#odd + 1] = c.Name .. ":" .. c.ClassName .. extra
		end
	end
	log("      non-body children: " .. table.concat(odd, ", "))
end
for _, p in ipairs(Players:GetPlayers()) do snapshot(p, "now") end

-- highlights outside characters (crew outlines / protection outlines often live in the camera or PlayerGui)
local function outsideHighlights(why)
	local roots = { workspace.CurrentCamera, lp:FindFirstChildOfClass("PlayerGui"), workspace }
	local n = 0
	for i, r in ipairs(roots) do
		local list = (i == 3) and r:GetChildren() or r:GetDescendants()
		for _, d in ipairs(list) do
			if d:IsA("Highlight") then n = n + 1; if n <= 40 then log(("   [%s] %s : %s"):format(why, full(d), describe(d))) end end
		end
	end
	log(("   [%s] %d highlights outside characters"):format(why, n))
end
outsideHighlights("start")

-- 3. WATCH: spawns (first 20 s), attribute changes that look like downed / safe / crew / combat, at any time ----------------------
local STATE = { "down", "knock", "dead", "ragdoll", "bleed", "revive", "safe", "spawn", "shield", "protect", "god", "invinc", "combat",
	"crew", "gang", "team", "party", "stun", "cuff", "arrest", "wanted", "jail", "car", "vehicle", "seat", "stamina", "sprint" }
local stateCount = {}
local function watchSpawn(plr, ch)
	local born = os.clock()
	local function young() return active and os.clock() - born < 20 end
	task.delay(0.1, function() if young() then snapshot(plr, "spawned") end end)
	conns[#conns + 1] = ch.ChildAdded:Connect(function(d)
		if active and not d:IsA("BasePart") and not d:IsA("Accessory") then
			if young() or hint(d.Name, STATE) or VISUAL[d.ClassName] then log(("   + %.1fs %s  %s"):format(os.clock() - born, plr.Name, describe(d))) end
		end
	end)
	conns[#conns + 1] = ch.ChildRemoved:Connect(function(d)
		if active and (VISUAL[d.ClassName] or hint(d.Name, STATE)) then log(("   - %.1fs %s  %s"):format(os.clock() - born, plr.Name, describe(d))) end
	end)
	conns[#conns + 1] = ch.AttributeChanged:Connect(function(k)
		if not active then return end
		stateCount[k] = (stateCount[k] or 0) + 1
		if (young() or hint(k, STATE)) and stateCount[k] <= 40 then log(("   ~ %.1fs %s  char attr %s = %s"):format(os.clock() - born, plr.Name, k, fmt(ch:GetAttribute(k)))) end
	end)
	local hum = ch:WaitForChild("Humanoid", 5)
	if hum then
		conns[#conns + 1] = hum.StateChanged:Connect(function(_, new)
			if active and (new == Enum.HumanoidStateType.Physics or new == Enum.HumanoidStateType.Dead or new == Enum.HumanoidStateType.Ragdoll or new == Enum.HumanoidStateType.FallingDown) then
				log(("   * %s state -> %s  hp=%.0f  attrs: %s"):format(plr.Name, tostring(new), hum.Health, attrs(ch)))
			end
		end)
		local lastLow = false
		conns[#conns + 1] = hum.HealthChanged:Connect(function(h)
			local low = h <= hum.MaxHealth * 0.15
			if active and low ~= lastLow then lastLow = low; log(("   * %s hp %.0f (%s)  attrs: %s"):format(plr.Name, h, low and "LOW" or "back up", attrs(ch))) end
		end)
	end
	task.delay(3, function() if young() then outsideHighlights(plr.Name .. " +3s") end end)
end
local function watchPlayer(plr)
	if plr.Character then task.spawn(watchSpawn, plr, plr.Character) end
	conns[#conns + 1] = plr.CharacterAdded:Connect(function(ch) watchSpawn(plr, ch) end)
	conns[#conns + 1] = plr.AttributeChanged:Connect(function(k)
		if active and hint(k, STATE) then log(("   ~ player %s attr %s = %s"):format(plr.Name, k, fmt(plr:GetAttribute(k)))) end
	end)
	conns[#conns + 1] = plr:GetPropertyChangedSignal("Team"):Connect(function()
		if active then log(("   ~ player %s team -> %s"):format(plr.Name, plr.Team and plr.Team.Name or "nil")) end
	end)
end
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
conns[#conns + 1] = Players.PlayerAdded:Connect(watchPlayer)

-- 4. REMOTES: full list (names say a lot) + server->client events that look relevant -------------------------------------------
local REMOTE_HINT = { "shoot", "fire", "hit", "damage", "bullet", "gun", "weapon", "reload", "knife", "melee", "slash", "stab",
	"down", "revive", "kill", "crew", "gang", "invite", "safe", "spawn", "car", "vehicle", "anti", "cheat", "kick", "ban", "flag",
	"detect", "log", "report", "check", "verify", "ping", "beat" }
local remotes, scCount = 0, {}
for _, d in ipairs(game:GetDescendants()) do
	local isRE = d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent")
	if isRE or d:IsA("RemoteFunction") or (d:IsA("BindableEvent") and hint(d.Name, REMOTE_HINT)) then
		remotes = remotes + 1
		if remotes <= 250 then log(("remote %s %s%s"):format(d.ClassName, full(d), hint(d.Name, REMOTE_HINT) and "  <-" or "")) end
		if isRE and hint(d.Name, REMOTE_HINT) then
			conns[#conns + 1] = d.OnClientEvent:Connect(function(...)
				if not active then return end
				local key = full(d)
				scCount[key] = (scCount[key] or 0) + 1
				if scCount[key] > 10 then return end
				local a = table.pack(...)
				for i = 1, a.n do a[i] = fmt(a[i]) end
				log(("S>C %s (%s)"):format(key, table.concat(a, ", ", 1, a.n)))
			end)
		end
	end
end
log(remotes .. " remotes")

-- 5. CLIENT -> SERVER: shot / melee / everything you send while doing the steps ------------------------------------------------
local queue, csCount = {}, {}
local hooked = false
pcall(function()
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local m = getnamecallmethod()
		if active and (m == "FireServer" or m == "InvokeServer") and not checkcaller() then
			local src = "?"
			pcall(function() src = debug.info(3, "s") end)
			queue[#queue + 1] = { self, m, table.pack(...), src }
		end
		setnamecallmethod(m)
		return old(self, ...)
	end))
	hooked = true
end)
log("namecall hook " .. (hooked and "on" or "FAILED"))
conns[#conns + 1] = RunService.Heartbeat:Connect(function()
	while #queue > 0 do
		local q = table.remove(queue, 1)
		local key = full(q[1])
		csCount[key] = (csCount[key] or 0) + 1
		if csCount[key] <= 15 then
			local a = {}
			for i = 1, q[3].n do a[i] = fmt(q[3][i]) end
			log(("C>S %s %s (%s)  from %s"):format(q[2], key, table.concat(a, " , "), tostring(q[4])))
		elseif csCount[key] == 16 then
			log("C>S " .. key .. " (muted after 15)")
		end
	end
end)
local actors = 0
for _, d in ipairs(game:GetDescendants()) do if d:IsA("Actor") then actors = actors + 1; if actors <= 15 then log("Actor: " .. full(d)) end end end
log(actors .. " Actors in the game (namecall hooks do not see code running inside Actors)")

-- 6. SCRIPTS / MODULES: names that say anticheat, guns, combat, crews --------------------------------------------------------------
local SCRIPT_HINT = { "anti", "cheat", "guard", "detect", "secur", "integrity", "gun", "weapon", "combat", "melee", "knife",
	"recoil", "spread", "camera", "crew", "gang", "down", "revive", "vehicle", "car", "stamina", "sprint", "safe" }
pcall(function()
	local list = (getscripts and getscripts()) or {}
	local n = 0
	for _, s in ipairs(list) do
		local name = full(s)
		if s.Name:lower() == "ac" or hint(name, SCRIPT_HINT) then n = n + 1; if n <= 120 then log(("script %s %s"):format(s.ClassName, name)) end end
	end
	log(("%d scripts total, %d with interesting names"):format(#list, n))
end)

-- weapon config modules in ReplicatedStorage (first 40 whose path looks like config)
local reqd = 0
for _, m in ipairs(RS:GetDescendants()) do
	if m:IsA("ModuleScript") and reqd < 40 and hint(full(m), { "gun", "weapon", "item", "tool", "config", "setting", "stat", "data", "knife", "melee" }) then
		local ok, r = pcall(require, m)
		reqd = reqd + 1
		log("module " .. full(m) .. " -> " .. (ok and fmt(r) or ("require failed: " .. tostring(r))))
	end
end

-- 7. TOOLS: every gun / knife in your backpack and one from RS, their children and attributes --------------------------------------
local function toolDump(t, why)
	log(("== tool [%s] %s  attrs: %s%s"):format(why, full(t), attrs(t), tags(t)))
	local n = 0
	for _, d in ipairs(t:GetDescendants()) do
		if not d:IsA("BasePart") or hint(d.Name, { "muzzle", "barrel", "fire", "flash" }) then
			n = n + 1
			if n <= 40 then
				local extra = d:IsA("ValueBase") and ("=" .. fmt(d.Value)) or ""
				local a = attrs(d)
				log(("      %s:%s%s%s"):format(d:GetFullName():sub(#t:GetFullName() + 2), d.ClassName, extra, a ~= "" and ("  " .. a) or ""))
			end
		end
	end
end
local bp = lp:FindFirstChildOfClass("Backpack")
if bp then for _, t in ipairs(bp:GetChildren()) do if t:IsA("Tool") then toolDump(t, "backpack") end end end
for _, d in ipairs(RS:GetDescendants()) do if d:IsA("Tool") then toolDump(d, "RS"); break end end

-- 8. HEAP: recoil / spread / stamina / camera shake tables + which scripts own them ------------------------------------------------
local function heapScan(tag)
	if not getgc then log("no getgc"); return end
	local ok, gc = pcall(getgc, true)
	if not ok then log("getgc failed"); return end
	local WORDS = { "stamina", "sprint", "recoil", "kick", "spread", "bloom", "shake", "sway", "firerate", "rpm", "ammo", "damage", "headshot", "crew", "downed" }
	local hits, seen = 0, {}
	for _, t in ipairs(gc) do
		if type(t) == "table" then
			local keys, match, n = {}, false, 0
			for k, v in next, t do
				n = n + 1
				if n > 60 then break end
				if type(k) == "string" then
					if not match and hint(k, WORDS) then match = true end
					keys[#keys + 1] = k .. "=" .. fmt(v, 2)
				end
			end
			if match then
				table.sort(keys)
				local line = table.concat(keys, "  ")
				if not seen[line] then
					seen[line] = true
					hits = hits + 1
					if hits <= 90 then log(("   [heap %s] %s"):format(tag, line:sub(1, 500))) end
				end
			end
		end
	end
	log(("   [heap %s] %d distinct matching tables"):format(tag, hits))
	if debug and debug.getconstants and islclosure then
		local owners = {}
		for _, f in ipairs(gc) do
			if type(f) == "function" and islclosure(f) then
				local okc, consts = pcall(debug.getconstants, f)
				if okc then
					for _, c in ipairs(consts) do
						if type(c) == "string" and hint(c, { "stamina", "recoil", "spread", "downed", "knocked", "crew", "kick", "ban" }) then
							local src = "?"
							pcall(function() src = debug.info(f, "s") end)
							local key = src .. " :: " .. c:sub(1, 60)
							if not owners[key] then owners[key] = true; log(("   [const %s] %s"):format(tag, key)) end
						end
					end
				end
			end
		end
	end
end
heapScan("start")

local eqScans = 0
local function hookMe(c)
	if not c then return end
	conns[#conns + 1] = c.ChildAdded:Connect(function(t)
		if active and t:IsA("Tool") and eqScans < 4 then
			eqScans = eqScans + 1
			toolDump(t, "equipped")
			task.delay(0.6, function() if active then heapScan("equip " .. t.Name) end end)
		end
	end)
end
hookMe(lp.Character)
conns[#conns + 1] = lp.CharacterAdded:Connect(hookMe)

-- 9. WORLD: vehicles, safe zones, spawn areas, tagged things ------------------------------------------------------------------------
local WORLD = { "car", "vehicle", "safe", "spawn", "zone", "shop", "store", "atm", "bank", "garage", "turf", "territory" }
for _, c in ipairs(workspace:GetChildren()) do
	if not Players:GetPlayerFromCharacter(c) then
		local n = 0
		pcall(function() n = #c:GetChildren() end)
		log(("workspace.%s : %s (%d children)%s%s"):format(c.Name, c.ClassName, n, hint(c.Name, WORLD) and "  <-" or "", tags(c)))
	end
end
local seats, zones = 0, 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("VehicleSeat") then
		seats = seats + 1
		if seats <= 6 then local m = d:FindFirstAncestorOfClass("Model"); log("vehicle seat " .. full(d) .. "  model attrs: " .. (m and attrs(m) or "")) end
	elseif d:IsA("BasePart") and hint(d.Name, { "safe", "spawnzone", "nopvp", "greenzone" }) then
		zones = zones + 1
		if zones <= 20 then log(("zone part %s size=%s pos=%s  attrs: %s"):format(full(d), v3(d.Size), v3(d.Position), attrs(d))) end
	end
end
log(seats .. " VehicleSeats, " .. zones .. " zone-named parts")
local allTags = {}
pcall(function() for _, t in ipairs(CS:GetAllTags()) do allTags[#allTags + 1] = t .. "(" .. #CS:GetTagged(t) .. ")" end end)
log("CollectionService tags: " .. table.concat(allTags, ", "))

local lastSeat
conns[#conns + 1] = RunService.Heartbeat:Connect(function()
	local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	local s = hum and hum.SeatPart
	if s ~= lastSeat then
		lastSeat = s
		if s and active then
			local m = s:FindFirstAncestorOfClass("Model")
			log(("== I sat in %s (%s)  model %s  attrs: %s"):format(full(s), s.ClassName, m and full(m) or "?", m and attrs(m) or ""))
		end
	end
end)

-- 10. FINISH --------------------------------------------------------------------------------------------------------------------------
local function stop()
	if not active then return end
	for _, p in ipairs(Players:GetPlayers()) do snapshot(p, "end") end
	outsideHighlights("end")
	active = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	local txt = table.concat(out, "\n")
	pcall(function() writefile("outside_report.txt", txt) end)
	local ok = pcall(function() setclipboard(txt) end)
	print("[outside probe] done, " .. #out .. " lines" .. (ok and " (copied)" or "") .. " -> workspace/outside_report.txt")
end
env.OutsideProbe = { Stop = stop }
conns[#conns + 1] = UIS.InputBegan:Connect(function(i) if i.KeyCode == Enum.KeyCode.RightControl then stop() end end)
task.delay(240, stop)
print("[outside probe] running: spawns, shoot a mag, reload, knife, sprint, drive a car, get downed if you can, then Right Ctrl")
