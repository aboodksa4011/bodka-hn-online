-- BODKA Hello Neighbor Online v3.0 — Hyper-Engine Multiplayer Suite
-- • 100% Zero-Crash GC-Safe Architecture & 24-Char Compact OID/Map Protocol
-- • 3 Game Modes: CO-OP Story (20Hz Smart 2-Player Neighbor AI + Distractions),
--                 PvP Neighbor Hunt (3-Min Rounds, Neighbor Sense [V], Rage Sprint [X], Instant Catch),
--                 Hide & Seek (25s Hide Countdown + Zero-Radar Stealth!)
-- • Full World Sync + Late-Join Snapshot (Doors, Windows, Tumblers, Locks, Cutscenes, 3D Held Items, Thrown Items, Item Trade [G])
-- • Quick Tactical Callouts [H] + XP/Level/Rank Profile System + Silent Auto-Synced Wall Artwork
local ipc    = require("ipc")
local puppet = require("puppet")
local ui     = require("ui")

ipc.resetLog()
ipc.log("Starting BODKA Hello Neighbor Online v" .. tostring(ipc.MOD_VERSION) .. "...")

local prof = ipc.loadProfile()
local lv0, title0 = ipc.levelInfo(prof.xp or 0)
ipc.log(string.format("Profile loaded: name='%s' Lv.%d (%s) oid=%s shortOid=%s",
    prof.name, lv0, title0, prof.oid, ipc.shortOid(prof.oid)))

local remotePuppets = {} -- peerId -> { puppet, peer }
local peerHeldItems = {} -- shortOid -> { mesh, label }
local pingMarkers   = {} -- { pos = {X,Y,Z}, label, color, expires, alwaysShow }
local lastWorldName = ""
local lastWorldAddr = 0
local levelTransitionUntil = 0
local artPass1At    = 0
local artPass2At    = 0
local lastTickTime  = os.clock()
local inFlight      = false
local lastNetState  = nil
local pendingKeys   = {}
local lastKeyAt     = {}
local rkKeyCount    = 0
local wpKeyCount    = 0

-- ============================================================================
-- GAME MODE, ADVANCED ROOM CONFIG (16 LIVE-SYNCED SETTINGS), ABILITIES & COMMS
-- ============================================================================
local function defaultRoomCfg()
    return {
        roomVisibility = "PRIVATE", -- PUBLIC | PRIVATE
        mode         = "COOP",  -- COOP | PVP | HIDE | TURBO
        stageIdx     = 1,       -- 1..15 (or 1..5 in Vanilla mode)
        neighborPick = "AUTO",  -- "AUTO" or shortOid
        roundMin     = 3,       -- 2, 3, 5, 8, 0 (unlimited)
        hideSec      = 25,      -- 15, 25, 40, 60
        autoSwap     = true,    -- auto-rotate Neighbor on next round
        playerSpd    = 395,     -- 300, 395, 480, 600
        neighborSpd  = 485,     -- 400, 485, 560, 660
        jumpMult     = 1.0,     -- 1.0, 1.5, 2.2
        catchDist    = 165,     -- 115, 165, 230 (cm)
        abilities    = true,    -- V & X special abilities
        trade        = true,    -- G item gifting
        aiMode       = "SMART", -- SMART | NORMAL | OFF
        radar        = "SMART", -- SMART | ON | OFF
        graceSec     = 5,       -- 0, 3, 5, 10
        syncLevel    = "FULL",  -- FULL | LITE
        tpPolicy     = "COOP",  -- COOP | ALWAYS | OFF
    }
end

local gameState = {
    mode             = "COOP", -- mirrored with cfg.mode
    cfg              = defaultRoomCfg(),
    neighborOid      = ipc.shortOid(prof.oid),
    neighborName     = prof.name ~= "" and prof.name or "Player",
    roundNum         = 1,
    catchScore       = 0,
    roundEndsAt      = 0,
    hideEndsAt       = 0,
    isPvpNeighbor    = false,
    pvpRadar         = false,
    isAuthority      = true,
    inAct            = false,
    distToThreat     = 9999,
    distToAiNeighbor = 9999,
    aiState          = 0,
    aiTargetIsMe     = false,
    aiTargetName     = "",
    senseActiveUntil = 0,
    senseCdUntil     = 0,
    rageActiveUntil  = 0,
    rageCdUntil      = 0,
    lureCdUntil      = 0,
}

local QUICK_COMMS = {
    "تعال هنا بسرعة!",
    "لقيت مفتاح / غرض مهم!",
    "الجار عندي! ادخل البيت الحين!",
    "افتح لي الباب!",
    "هههههههه مسكني الجار!",
}
local quickCommIdx = 0

local pvpNeedSpawnSetup    = false
local pvpGraceUntil        = 0
local caughtReleaseAt      = 0
local hideFrozenApplied    = false
local lastCatchProcessedAt = 0
local lastChaseSoundAt     = 0
local lastPhysSig          = ""
local roundWinAnnounced    = false
local pendingCfgBroadcast  = false
local autoNextRoundAt      = 0

-- ============================================================================
-- SECRET HACKER / ADMIN OVERRIDE MODE (K x20 FAST TAPS | F3 OR END TO EXIT)
-- ============================================================================
local hackState = {
    active       = false,
    esp          = false,
    fly          = false,
    speed        = false,
    god          = false,
    frozenOthers = false,
    spawnIdx     = 1,
    nghScale     = 1.0,
}
local hackFreezeUntil  = 0
local comboKCount      = 0
local comboKLastAt     = 0
local lateSyncAt         = 0
local lastReqSyncReply   = 0
local serverAuthorityOid = ""
local prevRoomStatus     = "IDLE"
local liveLoadedVersion  = tostring(ipc.MOD_VERSION or "6.1.0")
local lastVerCheckAt     = 0
local pendingHotVer      = ""
local hotRetryTimes      = {}
local lastTuningStr      = ""
local lastWhistleAt      = 0
local lastTlogErrAt      = 0
local lastTlogHbAt       = 0
local pendingFreshRoomWipe = false

local function deactivateHackMode()
    hackState.active       = false
    hackState.esp          = false
    hackState.fly          = false
    hackState.speed        = false
    hackState.god          = false
    hackState.frozenOthers = false
    if hackState.nghScale ~= 1.0 then
        hackState.nghScale = 1.0
        puppet.hackSetNeighborScale(1.0)
        ipc.sendEvent("HACK_NGH_SCALE:1.0")
    end
    comboKCount = 0
    comboKLastAt = 0
    puppet.setHackFly(false, true)
    lastPhysSig = ""
    ui.closeHackMenu()
end

-- Complete Clean-Slate Fresh Stage Restart: wipes hack effects, puppets, local save & (optionally) Cloudflare room state!
local function performFreshStageLaunch(mapName, broadcastFresh, clearPuppetsFn)
    if not mapName or mapName == "" then return end
    deactivateHackMode()
    hackFreezeUntil = 0
    caughtReleaseAt = 0
    pvpGraceUntil = 0
    gameState.roundEndsAt = 0
    gameState.hideEndsAt = 0
    autoNextRoundAt = 0
    roundWinAnnounced = false
    hideFrozenApplied = false
    peerHeldItems = {}
    puppet.setLocalFrozen(false)
    levelTransitionUntil = os.clock() + 4.8
    if broadcastFresh then
        ipc.sendEvent("FRESH_STAGE:" .. mapName)
    end
    ui.onWorldChanged()
    if clearPuppetsFn then clearPuppetsFn() end
    puppet.openStageFresh(mapName)
end

local function isPvpLike()
    local m = gameState.mode
    return m == "PVP" or m == "HIDE" or m == "TURBO"
end

local function isMeNeighbor()
    if not isPvpLike() then return false end
    if (gameState.neighborOid or "") == "" then return true end
    return ipc.oidMatch(prof.oid, gameState.neighborOid)
end

local function effectivePhysics(now)
    local cfg = gameState.cfg
    local isTurbo = (gameState.mode == "TURBO")
    local spd
    if isPvpLike() and gameState.isPvpNeighbor then
        spd = isTurbo and math.max(cfg.neighborSpd or 485, 600) or (cfg.neighborSpd or 485)
        if now and now < (gameState.rageActiveUntil or 0) then
            spd = spd + 140
        end
    else
        spd = isTurbo and math.max(cfg.playerSpd or 395, 520) or (cfg.playerSpd or 395)
    end
    local jm = isTurbo and math.max(cfg.jumpMult or 1.0, 1.45) or (cfg.jumpMult or 1.0)
    return spd, jm
end

local function broadcastRoomConfig()
    local c = gameState.cfg
    gameState.mode = c.mode or "COOP"
    gameState.pvpRadar = (c.radar == "ON")
    gameState.isPvpNeighbor = isMeNeighbor()
    local cleanNgName = tostring(gameState.neighborName or ""):gsub("[:|;,%^]", " ")
    local cleanPick   = tostring(c.neighborPick or "AUTO"):gsub("[:|;,%^]", "")
    ipc.sendEvent(table.concat({
        "CFG",
        tostring(c.mode or "COOP"),
        tostring(c.stageIdx or 1),
        tostring(c.roundMin or 3),
        tostring(c.hideSec or 25),
        c.autoSwap and "1" or "0",
        tostring(c.playerSpd or 395),
        tostring(c.neighborSpd or 485),
        tostring(math.floor((c.jumpMult or 1.0) * 10 + 0.5)),
        tostring(c.catchDist or 165),
        c.abilities and "1" or "0",
        c.trade and "1" or "0",
        tostring(c.aiMode or "SMART"),
        tostring(c.radar or "SMART"),
        tostring(c.graceSec or 5),
        tostring(c.syncLevel or "FULL"),
        tostring(c.tpPolicy or "COOP"),
        cleanPick,
        ipc.shortOid(gameState.neighborOid),
        cleanNgName,
        tostring(gameState.roundNum or 1),
        tostring(gameState.catchScore or 0),
    }, ":"))
end

local function broadcastModeState()
    broadcastRoomConfig()
end

local function applyPvpRoundSpawn(now)
    local cfg = gameState.cfg
    pvpNeedSpawnSetup = false
    autoNextRoundAt = 0
    gameState.isPvpNeighbor = isMeNeighbor()
    caughtReleaseAt = 0
    roundWinAnnounced = false
    hideFrozenApplied = false
    gameState.rageActiveUntil = 0
    gameState.senseActiveUntil = 0

    -- Park AI Neighbor safely above KillZ so real human Neighbor replaces him 100%!
    puppet.enforcePvpAiNeighborHidden(true)

    local isHide  = (gameState.mode == "HIDE")
    local isTurbo = (gameState.mode == "TURBO")
    local hideSec = tonumber(cfg.hideSec) or 25
    local grace   = tonumber(cfg.graceSec) or 5
    local rMin    = tonumber(cfg.roundMin) or 3

    gameState.hideEndsAt  = isHide and (now + hideSec) or 0
    gameState.roundEndsAt = (rMin > 0) and (now + rMin * 60.0 + (isHide and hideSec or 0)) or 0
    pvpGraceUntil = isHide and (now + hideSec + grace) or (now + grace)

    local spd, jm = effectivePhysics(now)
    puppet.setLocalPhysics(spd, jm)
    lastPhysSig = string.format("%.0f:%.2f", spd, jm)

    local timeTxt = (rMin > 0) and (tostring(rMin) .. " دقائق") or "وقت مفتوح"
    local abHintN = cfg.abilities and " (V حس · X غضب)" or ""
    local abHintS = cfg.abilities and " (V تشتيت · G غرض)" or " (G غرض)"

    if gameState.isPvpNeighbor then
        local nh = puppet.getNeighborHouseLocation()
        puppet.teleportLocalTo(nh.x, nh.y, nh.z, nh.yaw)
        if isHide then
            puppet.setLocalFrozen(true)
            hideFrozenApplied = true
            ui.banner("الغميضة المرعبة — أنت الجار!\nانتظر " .. tostring(hideSec) .. " ثانية لين يتخبون ثم اصطادهم!", true, 4.8)
        elseif isTurbo then
            puppet.setLocalFrozen(false)
            ui.banner("مطاردة توربو — أنت الجار الخارق!\nسرعة وجاذبية مضاعفة — اصطدهم خلال " .. timeTxt .. "!" .. abHintN, true, 4.5)
        else
            puppet.setLocalFrozen(false)
            ui.banner("أنت الجار (Mr. Peterson)!\nامسك المتسللين خلال " .. timeTxt .. "!" .. abHintN, true, 4.5)
        end
        puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.0, 1.0)
        ipc.log("Match Round #" .. tostring(gameState.roundNum) .. " (" .. gameState.mode .. "): Spawned as THE NEIGHBOR!")
    else
        local ps = puppet.getPlayerStartLocation()
        puppet.teleportLocalTo(ps.x, ps.y, ps.z, ps.yaw)
        puppet.setLocalFrozen(false)
        if isHide then
            ui.banner("الغميضة المرعبة — تخبّى بسرعة!\nمعك " .. tostring(hideSec) .. " ثانية قبل يطلع الجار " .. tostring(gameState.neighborName) .. "!", false, 4.8)
        elseif isTurbo then
            ui.banner("مطاردة توربو — اهرب بسرعة فائقة!\nالجار: " .. tostring(gameState.neighborName) .. " · " .. timeTxt .. abHintS, false, 4.5)
        else
            ui.banner("أنت المتسلل — اصمد " .. timeTxt .. "!\nالجار الحقيقي: " .. tostring(gameState.neighborName) .. abHintS, false, 4.5)
        end
        puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/sosed_chase_Cue.sosed_chase_Cue", 0.75, 1.0)
        ipc.log("Match Round #" .. tostring(gameState.roundNum) .. " (" .. gameState.mode .. "): Spawned as SURVIVOR!")
    end
end

local function queueKey(tok)
    local now = os.clock()
    local minGap = (tok == "HACK_K") and 0.025
        or ((tok == "FLY_UP" or tok == "FLY_DN") and 0.04
        or ((tok == "F3" or tok == "HACK_EXIT") and 0.12
        or ((tok == "UP" or tok == "DOWN") and 0.11 or 0.22)))
    if lastKeyAt[tok] and (now - lastKeyAt[tok]) < minGap then return end
    lastKeyAt[tok] = now
    rkKeyCount = rkKeyCount + 1
    pendingKeys[#pendingKeys + 1] = tok
end

-- Built-in UE4SS RegisterKeyBind (works 100% even in Exclusive Fullscreen & under overlays!)
local regKeys = {}
local function bindKeySafe(label, keyVal, mods, tok, onlyWhenClosed)
    if not keyVal then return end
    local ok = pcall(function()
        if mods then
            RegisterKeyBind(keyVal, mods, function()
                if onlyWhenClosed and ui.isOpen() then return end
                queueKey(tok)
            end)
        else
            RegisterKeyBind(keyVal, function()
                if onlyWhenClosed and ui.isOpen() then return end
                queueKey(tok)
            end)
        end
    end)
    if ok then regKeys[#regKeys + 1] = label end
end

bindKeySafe("M",      Key and Key.M,  nil, "M_OPEN",     true)
bindKeySafe("G",      Key and Key.G,  nil, "GIVE_ITEM",  true)
bindKeySafe("H",      Key and Key.H,  nil, "QUICK_COMM", true)
bindKeySafe("V",      Key and Key.V,  nil, "ABILITY_V",  true)
bindKeySafe("X",      Key and Key.X,  nil, "ABILITY_X",  true)
bindKeySafe("F5",     Key and Key.F5, nil, "F5_ACT",     true)
bindKeySafe("F8",     Key and Key.F8, nil, "F8",         false)
bindKeySafe("F4",     Key and Key.F4, nil, "F8",         false)
bindKeySafe("Ctrl+O", Key and Key.O,  ModifierKey and { ModifierKey.CONTROL }, "F8", false)
bindKeySafe("F2",     Key and Key.F2, nil, "UNSTUCK",    true)
bindKeySafe("F3",     Key and Key.F3, nil, "F3",         false)
bindKeySafe("F6",     Key and Key.F6, nil, "F6",         true)
bindKeySafe("F7",     Key and Key.F7, nil, "F7",         true)
bindKeySafe("F9",     Key and Key.F9, nil, "F9",         true)
if Key and Key.K then
    pcall(function()
        RegisterKeyBind(Key.K, function()
            if ui.isTyping() then return end
            queueKey("HACK_K")
        end)
    end)
end
if Key and Key.END then
    pcall(function()
        RegisterKeyBind(Key.END, function()
            if hackState.active then queueKey("HACK_EXIT") end
        end)
    end)
end
if Key and Key.SPACE_BAR then
    pcall(function() RegisterKeyBind(Key.SPACE_BAR, function() if hackState.active and hackState.fly then queueKey("FLY_UP") end end) end)
end
if Key and Key.LEFT_CONTROL then
    pcall(function() RegisterKeyBind(Key.LEFT_CONTROL, function() if hackState.active and hackState.fly then queueKey("FLY_DN") end end) end)
end

local function bindMenuKey(label, keyVal, tok)
    if not keyVal then return end
    local ok = pcall(function()
        RegisterKeyBind(keyVal, function()
            if ui.isOpen() and (not ui.isTyping()) then
                queueKey(tok)
            elseif tok == "BACK" and ui.isOpen() then
                queueKey("BACK")
            elseif hackState.active and (tok == "UP" or tok == "DOWN" or tok == "LEFT" or tok == "RIGHT" or tok == "ENTER") then
                queueKey(tok)
            end
        end)
    end)
    if ok then regKeys[#regKeys + 1] = label end
end
bindMenuKey("UP",  Key and Key.UP_ARROW,    "UP")
bindMenuKey("DN",  Key and Key.DOWN_ARROW,  "DOWN")
bindMenuKey("LT",  Key and Key.LEFT_ARROW,  "LEFT")
bindMenuKey("RT",  Key and Key.RIGHT_ARROW, "RIGHT")
bindMenuKey("ENT", Key and Key.RETURN,      "ENTER")
bindMenuKey("ESC", Key and Key.ESCAPE,      "BACK")
if Key and Key.LEFT_MOUSE_BUTTON then
    local okM = pcall(function()
        RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, function()
            if ui.isOpen() then queueKey("LCLICK") end
        end)
    end)
    if okM then regKeys[#regKeys + 1] = "LMB" end
end
ipc.log("Registered hotkeys: " .. table.concat(regKeys, ", "))

-- Local-only startup health check (ZERO network blocking!)
local diagSentBoot = false
local diagStartAt = os.clock() + 4.5
local lastLuaErr = "none"
local tickCounter = 0

local function fileExistsRel(rel)
    local f = io.open(rel, "rb")
    if f then f:close(); return true end
    return false
end

local function writeLocalDiagReport(curWorld)
    local uiRes = "skip"
    pcall(function() uiRes = ui.runUiSelfTest() end)
    local info = {}
    pcall(function() info = ui.getDiagInfo() end)
    local outerX = fileExistsRel("..\\..\\..\\XINPUT1_3.dll") and 1 or 0
    local line = string.format(
        "v=%s|oid=%s|nm=%s|w=%s|vp=%s|fnt=%d|outX=%d|%s|err=%s",
        tostring(ipc.MOD_VERSION), tostring(prof.oid or ""), tostring(prof.name or ""),
        tostring(curWorld), tostring(info.vp or "?"), info.fontOk and 1 or 0, outerX,
        tostring(uiRes), tostring(lastLuaErr):sub(1, 60)
    )
    local rf = io.open("bodka_hn_diag_report.txt", "w")
    if rf then
        rf:write("=== BODKA HELLO NEIGHBOR MOD REPORT ===\n")
        rf:write("[" .. os.date("%Y-%m-%d %H:%M:%S") .. "] " .. line .. "\n")
        rf:close()
    end
    ipc.log("SELF_TEST: " .. line)
end

local function clearAllPuppets()
    for _, entry in pairs(remotePuppets) do
        if entry.puppet then entry.puppet:destroy() end
    end
    remotePuppets = {}
    pingMarkers = {}
    puppet.resetWorldSync()
end

-- ============================================================================
-- LIVE IN-GAME HOT-RELOAD + LIVE CLOUDFLARE TELEMETRY (v6.1.0)
-- Updates puppet.lua & ui.lua LIVE inside the running game — ZERO RESTART!
-- ============================================================================
local function sendTelemetry(level, msg)
    if not lastNetState or lastNetState.status ~= "IN" or lastNetState.roomId == ipc.DIAG_ROOM_ID then return end
    local clean = tostring(msg or ""):gsub("[\r\n\t|;]", " "):sub(1, 210)
    ipc.sendEvent("TLOG:" .. tostring(level or "INFO") .. "|" .. clean)
end

local function readDiskVersion()
    for _, p in ipairs({ "Mods\\BodkaHNOnline\\version.txt", "Mods/BodkaHNOnline/version.txt" }) do
        local f = io.open(p, "r")
        if f then
            local raw = f:read("*a") or ""
            f:close()
            local v = raw:gsub("^%s+", ""):gsub("%s+$", "")
            if v ~= "" then return v end
        end
    end
    return nil
end

local function hotReloadModules(newVer)
    ipc.log("HOT_RELOAD starting in-game module swap: " .. tostring(liveLoadedVersion) .. " -> " .. tostring(newVer))
    local oldPuppet = puppet
    local oldUi = ui
    pcall(function() if oldUi.shutdownForReload then oldUi.shutdownForReload() else oldUi.onWorldChanged() end end)
    pcall(clearAllPuppets)

    package.loaded["puppet"] = nil
    package.loaded["ui"]     = nil
    local okP, newP = pcall(require, "puppet")
    local okU, newU = pcall(require, "ui")
    if okP and type(newP) == "table" and okU and type(newU) == "table" then
        puppet = newP
        ui     = newU
        liveLoadedVersion = tostring(newVer)
        ipc.MOD_VERSION   = liveLoadedVersion
        pendingHotVer     = ""
        hotRetryTimes     = {}
        lastPhysSig       = ""
        if lastTuningStr ~= "" and puppet.applyLiveTuning then
            pcall(function() puppet.applyLiveTuning(lastTuningStr) end)
        end
        ipc.log("HOT_RELOAD SUCCESS! Live-upgraded in-game to v" .. liveLoadedVersion)
        sendTelemetry("INFO", "HOT_RELOAD_OK:v" .. liveLoadedVersion .. "|w=" .. tostring(lastWorldName))
        if lastNetState and lastNetState.status == "IN" then
            lateSyncAt = os.clock() + 0.5
        end
        pcall(function()
            ui.banner("⚡ تحديث فوري لايف!\nتم تحديث محرك BODKA إلى v" .. liveLoadedVersion .. " وأنت داخل اللعبة ✓", false, 4.2)
        end)
        return true
    else
        -- Rollback seamlessly to previous working modules so game NEVER crashes!
        puppet = oldPuppet
        ui     = oldUi
        package.loaded["puppet"] = oldPuppet
        package.loaded["ui"]     = oldUi
        local errMsg = tostring(not okP and newP or newU)
        ipc.log("HOT_RELOAD ROLLBACK: " .. errMsg)
        sendTelemetry("ERR", "HOT_RELOAD_FAIL:" .. errMsg)
        return false
    end
end

local function checkLiveHotReload(now)
    -- Process queued background download retries when server pushes HOT_UPDATE (handles GitHub CDN delay!)
    if pendingHotVer ~= "" and pendingHotVer ~= liveLoadedVersion and #hotRetryTimes > 0 then
        if now >= hotRetryTimes[1] then
            table.remove(hotRetryTimes, 1)
            ipc.checkUpdate()
        end
    end
    if (now - lastVerCheckAt) < 3.5 then return end
    lastVerCheckAt = now
    local diskVer = readDiskVersion()
    if diskVer and diskVer ~= "" and diskVer ~= liveLoadedVersion then
        hotReloadModules(diskVer)
    end
end

local function splitChar(str, sep)
    local out = {}
    local start = 1
    while true do
        local i = string.find(str, sep, start, true)
        if not i then out[#out + 1] = string.sub(str, start); break end
        out[#out + 1] = string.sub(str, start, i - 1)
        start = i + #sep
    end
    return out
end

-- Server-Elected Single World Authority (ZERO split-brain Neighbor EVER — falls back cleanly if offline!)
local function computeWorldAuthority(net, peersInSameMap)
    if not net or net.status ~= "IN" then return true end
    if serverAuthorityOid ~= "" then
        return ipc.oidMatch(prof.oid, serverAuthorityOid)
    end
    if net.isHost then return true end
    for _, pr in ipairs(peersInSameMap) do
        if pr.isHost then return false end
    end
    local myS = ipc.shortOid(prof.oid)
    for _, pr in ipairs(peersInSameMap) do
        local ps = ipc.shortOid(pr.oid or pr.id)
        if ps ~= "" and ps < myS then return false end
    end
    return true
end

local function handleSyncEvents(events, isAuthority, curWorld, isPlayableAct)
    if not events or #events == 0 then return end
    local now = os.clock()

    for _, ev in ipairs(events) do
        if ev:sub(1, 9) == "SYS:JOIN:" then
            local nm = ev:sub(10)
            ui.toast("انضم خويك " .. nm .. " للغرفة! ⚡", 4.5)
            ipc.log("Peer joined: " .. nm)
            -- Share current mode + held item + world state snapshot with newcomer immediately!
            if isAuthority then
                broadcastModeState()
                if isPlayableAct then puppet.broadcastWorldSnapshot() end
            end
            if isPlayableAct then puppet.forceResendHeld(prof.oid) end

        elseif ev:sub(1, 9) == "SYS:LEFT:" then
            local nm = ev:sub(10)
            ui.toast("غادر " .. nm .. " الغرفة.", 3.5)
            ipc.log("Peer left: " .. nm)

        elseif ev:sub(1, 8) == "SYS:UPD:" then
            local ver = ev:sub(9)
            ui.toast("تم تحديث BODKA Online تلقائياً إلى v" .. ver .. " ✓", 6.0)
            ui.setNote("تم تحديث الملفات تلقائياً إلى v" .. ver .. " ✓", true)

        elseif ev:sub(1, 10) == "SYS:UPDOK:" then
            local ver = ev:sub(11)
            ui.setNote("أنت على آخر إصدار: v" .. ver .. " ✓", true)

        elseif ev:sub(1, 3) == "HN:" then
            local rest = ev:sub(4)
            local c1 = rest:find(":", 1, true)
            if c1 then
                local sender = rest:sub(1, c1 - 1)
                local payload = rest:sub(c1 + 1)

                if payload:sub(1, 9) == "SRV_AUTH:" then
                    local aOid = payload:sub(10)
                    if aOid ~= "" then
                        serverAuthorityOid = aOid
                        ipc.log("Server-Elected World Authority: " .. serverAuthorityOid .. (ipc.oidMatch(prof.oid, aOid) and " (ME!)" or " (REMOTE)"))
                    end

                elseif payload:sub(1, 14) == "SRV_SYNC_DONE:" then
                    local nd, no, nl = payload:match("^SRV_SYNC_DONE:(%d+):(%d+):(%d+)")
                    if (tonumber(nd) or 0) + (tonumber(no) or 0) + (tonumber(nl) or 0) > 0 then
                        ui.toast(string.format("☁️ تمت مزامنة العالم من سيرفر BODKA (أبواب %s · أغراض %s · أقفال %s) ✓", nd, no, nl), 4.0)
                    end

                elseif payload == "WORLD_RESET_OK" then
                    ui.toast("☁️ تم تصفير حالة العالم في سيرفر BODKA بنجاح ✓", 3.5)

                elseif payload:sub(1, 9) == "ROOM_VIS:" then
                    local vis = payload:sub(10):upper()
                    if vis == "PUBLIC" or vis == "PRIVATE" then
                        gameState.cfg.roomVisibility = vis
                        if sender ~= "BODKA-SERVER" or tickCounter > 90 then
                            ui.toast(vis == "PUBLIC" and "🌐 الغرفة صارت عامة (تظهر للكل) ✓" or "🔒 الغرفة صارت خاصة (بكود دعوة فقط) ✓", 3.0)
                        end
                    end

                elseif payload:sub(1, 7) == "TUNING:" then
                    local tstr = payload:sub(8)
                    if tstr ~= "" then
                        lastTuningStr = tstr
                        if puppet.applyLiveTuning then
                            local n = puppet.applyLiveTuning(tstr)
                            if n > 0 and tickCounter > 90 then
                                ui.toast("⚡ تم ضبط وزنية المحرك لايف من السيرفر ✓", 2.8)
                            end
                        end
                    end

                elseif payload:sub(1, 11) == "HOT_UPDATE:" then
                    local targetVer = payload:sub(12):gsub("^%s+", ""):gsub("%s+$", "")
                    if targetVer ~= "" and targetVer ~= liveLoadedVersion then
                        pendingHotVer = targetVer
                        hotRetryTimes = { now + 6.0, now + 20.0, now + 45.0, now + 80.0, now + 130.0, now + 190.0, now + 260.0 }
                        ipc.checkUpdate()
                        ipc.log("Received live HOT_UPDATE trigger -> v" .. targetVer .. " (cur=" .. liveLoadedVersion .. ")")
                        ui.toast("⚡ وصل تحديث فوري v" .. targetVer .. " — جاري تطبيقه لايف داخل اللعبة!", 4.0)
                    end

                elseif payload:sub(1, 10) == "SRV_TOAST:" then
                    local msg = payload:sub(11)
                    if msg ~= "" then ui.toast("⚡ " .. msg, 4.5) end

                elseif payload:sub(1, 12) == "FRESH_STAGE:" then
                    local mapName = payload:sub(13):gsub("^%s+", ""):gsub("%s+$", "")
                    if mapName ~= "" then
                        if isPvpLike() then pvpNeedSpawnSetup = true end
                        ipc.log("Received FRESH_STAGE -> full clean wipe & reload: " .. mapName)
                        ui.toast("🔄 تم تصفير اللعبة وبدء المرحلة من الصفر للجميع ✓", 4.0)
                        performFreshStageLaunch(mapName, false, clearAllPuppets)
                    end

                elseif payload:sub(1, 6) == "STAGE:" then
                    local mapName = payload:sub(7)
                    if mapName ~= "" and (curWorld == "" or not mapName:find(curWorld, 1, true)) then
                        if isPvpLike() then pvpNeedSpawnSetup = true end
                        performFreshStageLaunch(mapName, false, clearAllPuppets)
                    end

                elseif payload == "REQ_SYNC" then
                    if (now - lastReqSyncReply) >= 1.5 then
                        lastReqSyncReply = now
                        if isAuthority then
                            broadcastModeState()
                            if isPlayableAct then puppet.broadcastWorldSnapshot() end
                        end
                        if isPlayableAct then puppet.forceResendHeld(prof.oid) end
                    end

                elseif payload:sub(1, 4) == "NGH:" and (not isAuthority) and gameState.mode == "COOP" then
                    local x, y, z, yaw, vx, vy, spd, st, ac, tg = payload:match("^NGH:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):(%d+):(%d+):([^:]+)")
                    if x and y and z and yaw then
                        puppet.onNeighborSync(tonumber(x), tonumber(y), tonumber(z), tonumber(yaw), tonumber(vx), tonumber(vy), tonumber(spd), tonumber(st), tonumber(ac), tg)
                    else
                        local x2, y2, z2, yaw2, vx2, vy2, spd2, st2 = payload:match("^NGH:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):(%d+)")
                        if x2 and y2 and z2 and yaw2 then
                            puppet.onNeighborSync(tonumber(x2), tonumber(y2), tonumber(z2), tonumber(yaw2), tonumber(vx2), tonumber(vy2), tonumber(spd2), tonumber(st2))
                        end
                    end

                elseif payload:sub(1, 8) == "AICATCH:" and gameState.mode == "COOP" then
                    local vOid, vName, nxS, nyS, nzS = payload:match("^AICATCH:([^:]+):([^:]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)$")
                    if not vOid then
                        vOid, vName = payload:match("^AICATCH:([^:]+):(.*)$")
                    end
                    local nx, ny, nz = tonumber(nxS), tonumber(nyS), tonumber(nzS)
                    if nx and ny and nz and puppet.snapNeighborForVisibleCatch then
                        puppet.snapNeighborForVisibleCatch(nx, ny, nz)
                    end
                    if ipc.oidMatch(vOid, prof.oid) then
                        if not (hackState.active and hackState.god) and caughtReleaseAt == 0 then
                            caughtReleaseAt = now + 2.8
                            pvpGraceUntil = now + 8.0
                            local nLoc = (nx and ny and nz) and { x = nx, y = ny, z = nz } or puppet.getSosedLocation()
                            puppet.triggerLocalCaught(nLoc)
                            ui.banner("😱 مسكك الجار!\nجاري إعادتك لبداية الماب...", true, 2.8)
                        end
                    else
                        ui.toast("😱 الجار مسك خويك " .. tostring(vName or sender) .. "!", 4.0)
                    end

                elseif payload:sub(1, 3) == "DR:" then
                    local dn, dst, dblk = payload:match("^DR:([^:]+):(%d+):(%d+)")
                    if dn and dst then puppet.onDoorSync(dn, tonumber(dst), tonumber(dblk)) end

                elseif payload:sub(1, 3) == "WN:" then
                    local wn, wcr, wbr = payload:match("^WN:([^:]+):(%d+):(%d+)")
                    if wn and wcr then
                        puppet.onWindowSync(wn, tonumber(wcr), tonumber(wbr))
                        if isAuthority and gameState.mode == "COOP" and tonumber(wcr) == 1 then
                            for _, pr in ipairs(lastNetState and lastNetState.peers or {}) do
                                if pr.name == sender then puppet.notifyNeighborNoise(pr.x, pr.y, pr.z, 2); break end
                            end
                        end
                    end

                elseif payload:sub(1, 3) == "TM:" then
                    local tn, tst = payload:match("^TM:([^:]+):(%d+)")
                    if tn and tst then puppet.onTumblerSync(tn, tonumber(tst)) end

                elseif payload:sub(1, 3) == "LK:" then
                    local ln, lop = payload:match("^LK:([^:]+):(%d+)")
                    if ln and lop then
                        puppet.onLockSync(ln, tonumber(lop))
                        if sender ~= "BODKA-SERVER" then
                            ui.toast("🔓 " .. sender .. " فتح قفل في البيت! (+25 XP)", 3.5)
                        end
                    end

                elseif payload:sub(1, 4) == "SEQ:" then
                    local sn, spl = payload:match("^SEQ:([^:]+):(%d+)")
                    if sn and spl then puppet.onSequenceSync(sn, tonumber(spl)) end

                elseif payload:sub(1, 4) == "HLD:" then
                    local parts = splitChar(payload:sub(5), "^")
                    local pOid = parts[1] or ""
                    local mp   = parts[2] or "NONE"
                    local lbl  = parts[3] or ""
                    if pOid ~= "" then
                        peerHeldItems[ipc.shortOid(pOid)] = { mesh = mp, label = lbl }
                        for _, ent in pairs(remotePuppets) do
                            if ent.peer and ipc.oidMatch(ent.peer.oid or ent.peer.id, pOid) and ent.puppet then
                                ent.puppet:setHeldItem(mp, lbl)
                            end
                        end
                    end

                elseif payload:sub(1, 5) == "PICK:" then
                    local fn, pk = payload:match("^PICK:([^:]+):(%d+)")
                    if fn and pk then puppet.onWorldObjectPicked(fn, tonumber(pk) == 1) end

                elseif payload:sub(1, 4) == "OBJ:" then
                    local fn, ox, oy, oz, oyaw = payload:match("^OBJ:([^:]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if fn and ox and oy and oz then
                        puppet.onWorldObjectMove(fn, tonumber(ox), tonumber(oy), tonumber(oz), tonumber(oyaw))
                        if isAuthority and gameState.mode == "COOP" and sender ~= "BODKA-SERVER" then
                            puppet.distractAiNeighborTo(tonumber(ox), tonumber(oy), tonumber(oz))
                        end
                    end

                elseif payload:sub(1, 5) == "GIVE:" then
                    local parts = splitChar(payload:sub(6), "^")
                    local targetOid = parts[1] or ""
                    local actorFn   = parts[2] or ""
                    local mp        = parts[3] or ""
                    local lbl       = parts[4] or "غرض"
                    if ipc.oidMatch(targetOid, prof.oid) then
                        puppet.receiveGiftedItem(actorFn, mp, lbl)
                        ui.toast("🎁 أعطاك " .. sender .. ": " .. (lbl ~= "" and lbl or "غرض") .. " ✓", 4.5)
                        ipc.log("Received gifted item '" .. lbl .. "' (" .. actorFn .. ") from " .. sender)
                    end

                elseif payload:sub(1, 4) == "CFG:" then
                    local p = splitChar(payload:sub(5), ":")
                    if #p >= 16 then
                        local c = gameState.cfg
                        local m = p[1]
                        if m == "COOP" or m == "PVP" or m == "HIDE" or m == "TURBO" then
                            c.mode = m
                            gameState.mode = m
                        end
                        local si = tonumber(p[2])
                        if si and si >= 1 and si <= #puppet.STAGES then c.stageIdx = si end
                        c.roundMin     = tonumber(p[3]) or c.roundMin
                        c.hideSec      = tonumber(p[4]) or c.hideSec
                        c.autoSwap     = (p[5] == "1")
                        c.playerSpd    = tonumber(p[6]) or c.playerSpd
                        c.neighborSpd  = tonumber(p[7]) or c.neighborSpd
                        c.jumpMult     = (tonumber(p[8]) or 10) / 10.0
                        c.catchDist    = tonumber(p[9]) or c.catchDist
                        c.abilities    = (p[10] == "1")
                        c.trade        = (p[11] == "1")
                        c.aiMode       = (p[12] == "OFF" or p[12] == "NORMAL") and p[12] or "SMART"
                        c.radar        = (p[13] == "ON" or p[13] == "OFF") and p[13] or "SMART"
                        c.graceSec     = tonumber(p[14]) or c.graceSec
                        c.syncLevel    = (p[15] == "LITE") and "LITE" or "FULL"
                        c.tpPolicy     = (p[16] == "ALWAYS" or p[16] == "OFF") and p[16] or "COOP"
                        if p[17] and p[17] ~= "" then c.neighborPick = p[17] end
                        if p[18] then gameState.neighborOid = ipc.shortOid(p[18]) end
                        if p[19] then gameState.neighborName = p[19] end
                        if p[20] then gameState.roundNum = tonumber(p[20]) or gameState.roundNum end
                        if p[21] then gameState.catchScore = tonumber(p[21]) or gameState.catchScore end
                        gameState.pvpRadar = (c.radar == "ON")
                        gameState.isPvpNeighbor = isMeNeighbor()
                        if gameState.mode == "COOP" then
                            gameState.roundEndsAt = 0
                            gameState.hideEndsAt = 0
                            puppet.setLocalFrozen(false)
                        end
                        lastPhysSig = ""
                        ui.toast("تمت مزامنة إعدادات الغرفة من " .. sender .. " (" .. tostring(c.mode) .. ") ✓", 3.5)
                    end

                elseif payload:sub(1, 5) == "MODE:" then
                    local m, ngO, ngN, rNum, sc, rad = payload:match("^MODE:([^:]+):([^:]*):([^:]*):(%d+):(%d+):(%d+)")
                    if m then
                        gameState.mode         = (m == "PVP" or m == "HIDE" or m == "TURBO") and m or "COOP"
                        gameState.cfg.mode     = gameState.mode
                        gameState.neighborOid  = ipc.shortOid(ngO or "")
                        gameState.neighborName = ngN or ""
                        gameState.roundNum     = tonumber(rNum) or 1
                        gameState.catchScore   = tonumber(sc) or 0
                        gameState.pvpRadar     = (tonumber(rad) == 1)
                        gameState.cfg.radar    = gameState.pvpRadar and "ON" or "SMART"
                        gameState.isPvpNeighbor = isMeNeighbor()
                        ui.toast("تم تغيير الطور إلى: " .. gameState.mode, 4.0)
                    end

                elseif payload:sub(1, 10) == "PVP_ROUND:" then
                    local m, ngO, ngN, rNum, sc = payload:match("^PVP_ROUND:([^:]+):([^:]*):([^:]*):(%d+):(%d+)")
                    if m then
                        gameState.mode          = (m == "HIDE" or m == "TURBO") and m or "PVP"
                        gameState.cfg.mode      = gameState.mode
                        gameState.neighborOid   = ipc.shortOid(ngO or "")
                        gameState.neighborName  = ngN or ""
                        gameState.roundNum      = tonumber(rNum) or 1
                        gameState.catchScore    = tonumber(sc) or 0
                        gameState.isPvpNeighbor = isMeNeighbor()
                        if isPlayableAct then applyPvpRoundSpawn(now) else pvpNeedSpawnSetup = true end
                    end

                elseif payload:sub(1, 6) == "CATCH:" then
                    local vOid, vName, nOid, nName, sc = payload:match("^CATCH:([^:]+):([^:]+):([^:]+):([^:]+):(%d+)")
                    if vOid and sc and (now - lastCatchProcessedAt) >= 3.5 then
                        lastCatchProcessedAt = now
                        gameState.catchScore = math.max(gameState.catchScore or 0, tonumber(sc) or 0)
                        if ipc.oidMatch(vOid, prof.oid) then
                            if caughtReleaseAt == 0 then
                                caughtReleaseAt = now + 2.8
                                pvpGraceUntil = now + 8.0
                                local nghPos = nil
                                for _, ent in pairs(remotePuppets) do
                                    if ent.peer and (ipc.oidMatch(ent.peer.oid, nOid) or ent.peer.isPvpNeighbor) then
                                        nghPos = ent.peer
                                        if ent.puppet then ent.puppet:playCatchAnim(2.5) end
                                        break
                                    end
                                end
                                puppet.triggerLocalCaught(nghPos)
                                ui.banner("💀 تم القبض عليك!\nمسكك الجار " .. tostring(nName) .. " — جاري إعادتك لبداية الماب...", true, 2.9)
                            end
                        elseif ipc.oidMatch(nOid, prof.oid) then
                            ipc.addXp(prof, 35, "catches")
                            puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.1, 1.0)
                            ui.banner("🔥 أمسكت بـ " .. tostring(vName) .. "! (+35 XP)\nمجموع صيداتك: " .. tostring(gameState.catchScore), false, 3.2)
                        else
                            ui.toast("💀 الجار " .. tostring(nName) .. " قبض على " .. tostring(vName) .. "!", 4.0)
                        end
                    end

                elseif payload:sub(1, 5) == "LURE:" then
                    local lx, ly, lz = payload:match("^LURE:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if lx and ly and lz then
                        puppet.playSoundAtLocSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue",
                            { X = tonumber(lx), Y = tonumber(ly), Z = tonumber(lz) }, 1.0)
                        if gameState.isPvpNeighbor then
                            pingMarkers[#pingMarkers + 1] = {
                                pos = { X = tonumber(lx), Y = tonumber(ly), Z = tonumber(lz) + 120.0 },
                                label = "🔊 صوت ضجة هنا!",
                                color = { R = 1.0, G = 0.55, B = 0.20, A = 1.0 },
                                expires = now + 5.5,
                                alwaysShow = true,
                            }
                            ui.toast("🔊 سمعت صوت ضجة قريب من البيت!", 3.0)
                        end
                    end

                elseif payload:sub(1, 5) == "COMM:" then
                    local cx, cy, cz, ctxt = payload:match("^COMM:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):(.*)$")
                    if cx and ctxt then
                        ui.toast("💬 " .. sender .. ": " .. ctxt, 4.0)
                        if gameState.mode == "COOP" then
                            pingMarkers[#pingMarkers + 1] = {
                                pos = { X = tonumber(cx), Y = tonumber(cy), Z = tonumber(cz) + 185.0 },
                                label = "💬 " .. sender .. ": " .. ctxt,
                                color = { R = 0.45, G = 0.92, B = 1.0, A = 1.0 },
                                expires = now + 6.5,
                                alwaysShow = true,
                            }
                        end
                    end

                elseif payload:sub(1, 8) == "WHISTLE:" then
                    local wx, wy, wz = payload:match("^WHISTLE:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if wx and wy and wz then
                        puppet.playSoundAtLocSafe("/Game/Sounds/Sosed/Animations/sosed_mumble_Cue.sosed_mumble_Cue",
                            { X = tonumber(wx), Y = tonumber(wy), Z = tonumber(wz) }, 1.0)
                        if isAuthority and gameState.mode == "COOP" then
                            puppet.distractAiNeighborTo(tonumber(wx), tonumber(wy), tonumber(wz))
                        end
                        if gameState.mode == "COOP" then
                            ui.toast("📢 " .. sender .. " صفّر لتشتيت الجار!", 3.0)
                        end
                    end

                elseif payload:sub(1, 5) == "PING:" then
                    local px, py, pz = payload:match("^PING:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if px and py and pz and gameState.mode == "COOP" then
                        pingMarkers[#pingMarkers + 1] = {
                            pos = { X = tonumber(px), Y = tonumber(py), Z = tonumber(pz) + 120.0 },
                            label = "📍 " .. sender .. " هنا!",
                            color = { R = 0.35, G = 1.0, B = 0.55, A = 1.0 },
                            expires = now + 12.0,
                            alwaysShow = true,
                        }
                        ui.toast("📍 " .. sender .. " حط لك علامة على مكانه!", 3.5)
                    end

                -- ============================================================
                -- SECRET HACKER / CHAOS SYNC RECEIVERS (ALL PLAYERS IN ROOM!)
                -- ============================================================
                elseif payload:sub(1, 13) == "HACK_FULLIMG:" then
                    local dur = tonumber(payload:sub(14)) or 6.0
                    ui.triggerFullScreenImage(dur)

                elseif payload == "HACK_SCARE" then
                    puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.8, 1.0)
                    puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.5, 0.85)
                    ui.banner("!!! الجار وراك !!!", true, 3.2)

                elseif payload == "HACK_KILL" then
                    if not hackState.god then
                        caughtReleaseAt = now + 2.8
                        puppet.triggerLocalCaught(nil)
                        ui.banner("تم القضاء عليك!", true, 3.0)
                    end

                elseif payload == "HACK_BOMB" then
                    local p = puppet.localPlayer()
                    local cx, cy, cz = 0, 0, 0
                    if p then
                        pcall(function() local l = p:K2_GetActorLocation(); if l then cx, cy, cz = l.X, l.Y, l.Z end end)
                    end
                    puppet.hackBombProps(cx, cy, cz)
                    if not hackState.god then
                        puppet.markHackLaunchGrace(4.5)
                        puppet.hackLaunchSelf(1700.0, math.random(-400, 400), math.random(-400, 400))
                        ui.banner("بووووم! قنبلة طيّرتك بالسماء!", true, 2.5)
                    end

                elseif payload == "HACK_TRIP" then
                    puppet.hackTripNeighbor()
                    ui.toast("هههههههه الجار تزحلق وطاح على وجهه!!", 2.8)

                elseif payload:sub(1, 15) == "HACK_NGH_SCALE:" then
                    local sc = tonumber(payload:sub(16)) or 1.0
                    puppet.hackSetNeighborScale(sc)
                    if sc > 1.5 then
                        ui.banner("😱 الجار تحوّل لعملاق!!", true, 2.5)
                    elseif sc < 0.7 then
                        ui.toast("😂 الجار صار قزم صغير!!", 2.5)
                    else
                        ui.toast("رجع حجم الجار طبيعي ✓", 2.0)
                    end

                elseif payload:sub(1, 11) == "HACK_SPAWN:" then
                    local bk, sx, sy, sz = payload:match("^HACK_SPAWN:([^:]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if bk and sx and sy and sz and isPlayableAct then
                        puppet.hackSpawnBlueprintAt(bk, tonumber(sx), tonumber(sy), tonumber(sz))
                    end

                elseif payload:sub(1, 15) == "HACK_FIREWORKS:" then
                    local fx, fy, fz = payload:match("^HACK_FIREWORKS:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if fx and fy and fz and isPlayableAct then
                        puppet.hackLaunchFireworks(tonumber(fx), tonumber(fy), tonumber(fz))
                        ui.toast("🎆 ألعاب نارية عملاقة انفجرت بالمكان!!", 2.5)
                    end

                elseif payload == "HACK_CHAOS" then
                    puppet.hackChaosHouse(false)
                    ui.toast("البيت انقلب فوق تحت!", 3.0)

                elseif payload:sub(1, 11) == "HACK_BRING:" then
                    local bx, by, bz = payload:match("^HACK_BRING:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if bx and by and bz and isPlayableAct then
                        puppet.teleportLocalTo(tonumber(bx), tonumber(by), tonumber(bz) + 50.0, nil)
                        ui.toast("تم سحبك لمكان " .. sender .. "!", 2.5)
                    end

                elseif payload:sub(1, 12) == "HACK_TP_NGH:" then
                    local nx, ny, nz = payload:match("^HACK_TP_NGH:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if nx and ny and nz and isPlayableAct then
                        puppet.hackTeleportNeighborTo(tonumber(nx), tonumber(ny), tonumber(nz))
                        if isAuthority then
                            puppet.notifyNeighborNoise(tonumber(nx), tonumber(ny), tonumber(nz), 2)
                        end
                        ui.toast("الجار نزل فجأة قدامكم!!", 2.5)
                    end

                elseif payload:sub(1, 12) == "HACK_FREEZE:" then
                    local sec = tonumber(payload:sub(13)) or 8.0
                    if not hackState.god then
                        hackFreezeUntil = now + sec
                        puppet.setLocalFrozen(true)
                        ui.banner("تم تجميدك لمدة " .. tostring(math.floor(sec)) .. " ثواني!", true, 2.8)
                    end

                elseif payload == "HACK_UNFREEZE" then
                    hackFreezeUntil = 0
                    puppet.setLocalFrozen(false)
                    ui.toast("تم فك التجميد!", 2.0)
                end
            end
        end
    end
end

local function tickGameThread()
    tickCounter = tickCounter + 1
    local now = os.clock()
    local dt = math.min(math.max(now - lastTickTime, 0.005), 0.25)
    lastTickTime = now

    -- Hands-off safety window during OpenLevel world teardown/loading (prevents UE4SS 0xC0000005 crash!)
    if now < levelTransitionUntil then
        local net = ipc.tick(0, nil)
        if net then lastNetState = net end
        return
    end

    -- Detect world / level transition cleanly (NEVER treat transient empty curWorld during load as a fake 'Menu' change!)
    local curWorld = puppet.getWorldName()
    local curWorldAddr = puppet.objAddr(puppet.getWorld())
    if curWorld == "" then
        local net = ipc.tick(0, nil)
        if net then lastNetState = net end
        return
    end
    if curWorld ~= lastWorldName or (curWorldAddr ~= 0 and lastWorldAddr ~= 0 and curWorldAddr ~= lastWorldAddr) then
        ipc.log("World changed: '" .. lastWorldName .. "' -> '" .. curWorld .. "'")
        lastWorldName = curWorld
        lastWorldAddr = curWorldAddr
        levelTransitionUntil = now + 1.5
        artPass1At = now + 2.0
        artPass2At = now + 6.0
        lateSyncAt = now + 2.3
        caughtReleaseAt = 0
        hackFreezeUntil = 0
        hideFrozenApplied = false
        lastPhysSig = ""
        autoNextRoundAt = 0
        peerHeldItems = {}
        puppet.resetGlitchGuard()
        puppet.setLocalFrozen(false)
        ui.onWorldChanged()
        clearAllPuppets()
        if curWorld ~= "" and curWorld ~= "Menu" and curWorld ~= "Start" and isPvpLike() then
            pvpNeedSpawnSetup = true
        end
        local net = ipc.tick(0, nil)
        if net then lastNetState = net end
        return
    elseif curWorldAddr ~= 0 and lastWorldAddr == 0 then
        lastWorldAddr = curWorldAddr
    end

    local isPlayableAct = (curWorld ~= "" and curWorld ~= "Menu" and curWorld ~= "Start")
    gameState.inAct = isPlayableAct
    gameState.isPvpNeighbor = isMeNeighbor()

    local isHost = lastNetState and lastNetState.isHost or false
    local myPose = puppet.localPose(prof.charId, isHost, prof.oid, gameState.isPvpNeighbor)
    local net = ipc.tick(ui.keyMode(), myPose)
    if not net then return end

    if net.inputs and #net.inputs > 0 then
        wpKeyCount = wpKeyCount + #net.inputs
    end

    -- Write local-only mod self-test report once settled on Start or a playable Act (never transient Menu!)
    if (not diagSentBoot) and now >= diagStartAt and curWorld ~= "" and curWorld ~= "Menu" then
        diagSentBoot = true
        writeLocalDiagReport(curWorld)
    end

    -- Silently apply permanent custom wall-painting artwork ONLY when Hidden/BODKA Edition is enabled!
    if artPass1At > 0 and now >= artPass1At then
        artPass1At = 0
        if prof.unlockHidden ~= false then puppet.applyCustomWallArt() end
    elseif artPass2At > 0 and now >= artPass2At then
        artPass2At = 0
        if prof.unlockHidden ~= false then puppet.applyCustomWallArt() end
    end

    -- Zero-Restart In-Game Hot-Reload Watcher (checks version.txt every 3.5s, ~0.01ms!)
    checkLiveHotReload(now)

    -- Merge UE4SS RegisterKeyBind hotkeys (deduped against WndProc!)
    if #pendingKeys > 0 then
        local seenWnd = {}
        for _, t in ipairs(net.inputs) do seenWnd[t] = true end
        for _, pk in ipairs(pendingKeys) do
            if not seenWnd[pk] then net.inputs[#net.inputs + 1] = pk end
        end
        pendingKeys = {}
    end
    lastNetState = net

    -- SECRET COMBO DETECTOR: PRESS LETTER [K] 20 TIMES FAST -> UNLOCK HACK MODE | [F3] OR [END] -> EXIT & WIPE!
    local filteredInputs = {}
    for _, tok in ipairs(net.inputs or {}) do
        if tok == "HACK_K" then
            if not hackState.active then
                if (now - comboKLastAt) <= 0.65 then
                    comboKCount = comboKCount + 1
                else
                    comboKCount = 1
                end
                comboKLastAt = now
                if comboKCount >= 20 then
                    comboKCount = 0
                    hackState.active = true
                    puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 0.55, 1.35)
                    ipc.log("HACK_MODE UNLOCKED via K x20 fast taps!")
                end
            end
        elseif tok == "F3" or tok == "HACK_EXIT" then
            if hackState.active then
                deactivateHackMode()
                ipc.log("HACK_MODE exited cleanly via " .. tok)
            end
        elseif tok == "FLY_UP" and hackState.active and hackState.fly then
            puppet.hackFlyStep(95.0)
        elseif tok == "FLY_DN" and hackState.active and hackState.fly then
            puppet.hackFlyStep(-95.0)
        else
            filteredInputs[#filteredInputs + 1] = tok
        end
    end
    if comboKCount > 0 and (now - comboKLastAt) > 1.2 then
        comboKCount = 0
    end
    net.inputs = filteredInputs

    -- Release hack freeze timer cleanly
    if hackFreezeUntil > 0 and now >= hackFreezeUntil then
        hackFreezeUntil = 0
        puppet.setLocalFrozen(false)
    end

    -- Enforce God Mode (repel AI Neighbor!) & Fly Mode (non-spamming check!)
    if hackState.active and isPlayableAct then
        if hackState.god then puppet.hackRepelNeighborFromMe() end
        if hackState.fly then puppet.setHackFly(true, false) end
    end

    -- BODKA Engine v5.0 Vanilla Glitch-Fixer Guard (runs in BOTH Solo & Online Acts!)
    if isPlayableAct then
        local isLegitFrozen = (caughtReleaseAt > 0) or (hackFreezeUntil > 0) or hideFrozenApplied
        local guardNotice = puppet.tickBodkaGlitchGuard(now, isPlayableAct, hackState.active and hackState.fly, isLegitFrozen)
        if guardNotice then ui.toast(guardNotice, 4.0) end
    end

    local isDiagRoom = (net.roomId == ipc.DIAG_ROOM_ID)
    local inRoom = (net.status == "IN") and (not isDiagRoom)
    local hasPlayer = (myPose ~= nil)

    -- Collect peers currently in the same map
    local peersInSameMap = {}
    local myMapClean = curWorld:gsub("[^A-Za-z0-9_]", ""):sub(1, 24)
    if inRoom and net.peers then
        for _, peer in ipairs(net.peers) do
            local sameMap = (peer.mapName == "" or peer.mapName == curWorld or peer.mapName == myMapClean
                or myMapClean:find(peer.mapName, 1, true) or peer.mapName:find(myMapClean, 1, true))
            if sameMap and (peer.x ~= 0 or peer.y ~= 0 or peer.z ~= 0) then
                peersInSameMap[#peersInSameMap + 1] = peer
            end
        end
    end
    gameState.isAuthority = computeWorldAuthority(net, peersInSameMap)

    local cfg = gameState.cfg

    -- Auto-broadcast custom room configuration, fresh wipe & visibility the instant our hosted room connects!
    if pendingCfgBroadcast and inRoom and net.status == "IN" then
        pendingCfgBroadcast = false
        if pendingFreshRoomWipe then
            ipc.sendEvent("RESET_WORLD")
        end
        broadcastRoomConfig()
        local stg0 = puppet.STAGES[cfg.stageIdx or 1] or puppet.STAGES[1]
        ipc.sendEvent(string.format("ROOM_VIS:%s:%s:%s", tostring(cfg.roomVisibility or "PRIVATE"), tostring(cfg.mode or "COOP"), tostring(stg0.short or "Act1")))
        ipc.log("Broadcasted initial Fresh Room Config & Visibility (" .. tostring(cfg.roomVisibility) .. ") to " .. tostring(net.inviteCode))
    end

    -- Live 20s health telemetry heartbeat to Cloudflare RoomShard (enables real-time monitoring & live hotfixes!)
    if inRoom and (now - lastTlogHbAt) >= 20.0 then
        lastTlogHbAt = now
        local ds = puppet.getDiagStats and puppet.getDiagStats() or {}
        sendTelemetry("HB", string.format("v=%s w=%s auth=%d peers=%d ngh=%d,%d,spd=%d,st=%d,stk=%d,nav=%d,nat=%d,ns=%d,sv=%d err=%s",
            liveLoadedVersion, curWorld, gameState.isAuthority and 1 or 0, #peersInSameMap,
            ds.nghX or 0, ds.nghY or 0, ds.nghSpd or 0, ds.nghSt or 0, ds.stuck or 0, ds.navOk or 0, ds.natAct or 0, ds.nSosed or 0, ds.sVis or 0,
            lastLuaErr ~= "" and lastLuaErr:sub(1, 50) or "none"))
    end

    -- Auto-request complete Server-Authoritative World Snapshot from Cloudflare RoomShard on room join OR Act entry!
    if inRoom and prevRoomStatus ~= "IN" then
        prevRoomStatus = "IN"
        if isPlayableAct then lateSyncAt = now + 0.6 end
    elseif (not inRoom) and prevRoomStatus == "IN" then
        prevRoomStatus = "IDLE"
        serverAuthorityOid = ""
    end
    if lateSyncAt > 0 and now >= lateSyncAt and inRoom and isPlayableAct and hasPlayer then
        lateSyncAt = 0
        ipc.sendEvent("REQ_SYNC")
        puppet.forceResendHeld(prof.oid)
    end

    if inRoom and hasPlayer and (not ui.isOpen()) then
        puppet.keepRunning()
    end

    -- Handle caught freeze release
    if caughtReleaseAt > 0 and now >= caughtReleaseAt then
        caughtReleaseAt = 0
        puppet.releaseLocalCaught(true)
        local gSec = tonumber(cfg.graceSec) or 5
        ui.toast("رجعت لبداية الماب — معك " .. tostring(gSec) .. " ثواني حماية!", 3.5)
    end

    -- Handle Hide & Seek seeker unfreeze!
    if hideFrozenApplied and gameState.mode == "HIDE" and gameState.hideEndsAt > 0 and now >= gameState.hideEndsAt then
        hideFrozenApplied = false
        puppet.setLocalFrozen(false)
        puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.0, 1.0)
        ui.banner("انتهى وقت التخبي — انطلق وصيدهم الآن!!", true, 3.5)
    end

    local function buildRoster()
        local list = { { oid = ipc.shortOid(prof.oid), name = prof.name ~= "" and prof.name or "أنت" } }
        if net.peers then
            for _, pr in ipairs(net.peers) do
                list[#list + 1] = { oid = ipc.shortOid(pr.oid or pr.id), name = pr.name }
            end
        end
        return list
    end

    local function selectRoundNeighbor(roster, rotateNext)
        if not roster or #roster == 0 then return end
        local pick = cfg.neighborPick or "AUTO"
        if pick ~= "AUTO" and pick ~= "" and (not rotateNext) then
            for _, r in ipairs(roster) do
                if ipc.oidMatch(r.oid, pick) then
                    gameState.neighborOid = r.oid
                    gameState.neighborName = r.name
                    return
                end
            end
        end
        if #roster == 1 then
            gameState.neighborOid = roster[1].oid
            gameState.neighborName = roster[1].name
            return
        end
        -- Pick next player in roster (or alternate player when AUTO / autoSwap!)
        local curIdx = 0
        for i, r in ipairs(roster) do
            if ipc.oidMatch(r.oid, gameState.neighborOid) then curIdx = i; break end
        end
        local nxtIdx
        if curIdx > 0 then
            nxtIdx = (curIdx % #roster) + 1
        else
            nxtIdx = (math.floor(os.clock() * 100) % #roster) + 1
        end
        gameState.neighborOid = roster[nxtIdx].oid
        gameState.neighborName = roster[nxtIdx].name
    end

    -- Handle PvP / Hide & Seek / Turbo round survival victory + optional Auto-Swap Neighbor!
    if inRoom and isPlayableAct and isPvpLike() and (not roundWinAnnounced) and gameState.roundEndsAt > 0 and now >= gameState.roundEndsAt then
        roundWinAnnounced = true
        if not gameState.isPvpNeighbor then
            ipc.addXp(prof, 50, "survived")
            ui.banner("انتهى الوقت — نجوت وفزت بالجولة! (+50 XP)", false, 4.2)
        else
            ui.banner("انتهى وقت الجولة! إجمالي صيداتك: " .. tostring(gameState.catchScore), true, 4.2)
        end
        if cfg.autoSwap and gameState.isAuthority then
            autoNextRoundAt = now + 4.8
            ui.toast("تبديل الجار تلقائياً وبدء الجولة الجديدة بعد 5 ثواني...", 4.2)
        end
    end

    if autoNextRoundAt > 0 and now >= autoNextRoundAt then
        autoNextRoundAt = 0
        if inRoom and isPlayableAct and isPvpLike() and gameState.isAuthority then
            local roster = buildRoster()
            selectRoundNeighbor(roster, true)
            gameState.roundNum = (gameState.roundNum or 1) + 1
            broadcastRoomConfig()
            ipc.sendEvent(string.format("PVP_ROUND:%s:%s:%s:%d:%d",
                gameState.mode,
                ipc.shortOid(gameState.neighborOid),
                tostring(gameState.neighborName or ""):gsub("[:|;,%^]", " "),
                gameState.roundNum,
                gameState.catchScore or 0
            ))
            applyPvpRoundSpawn(now)
        end
    end

    -- Execute PvP / Hide&Seek / Turbo round spawn setup once Act has settled!
    if inRoom and isPlayableAct and hasPlayer and isPvpLike() and pvpNeedSpawnSetup then
        applyPvpRoundSpawn(now)
    end

    -- Live Room Physics Enforcement (Walk Speed + Jump Height + Lunar Gravity + Rage Sprint + Hacker Turbo!)
    if isPlayableAct and hasPlayer then
        if hackState.active and hackState.speed then
            if lastPhysSig ~= "HACK_TURBO" then
                puppet.setLocalPhysics(960.0, 2.8)
                lastPhysSig = "HACK_TURBO"
            end
        elseif inRoom then
            local wantSpd, wantJump = effectivePhysics(now)
            local sigP = string.format("%.0f:%.2f", wantSpd, wantJump)
            if sigP ~= lastPhysSig then
                puppet.setLocalPhysics(wantSpd, wantJump)
                lastPhysSig = sigP
            end
        elseif lastPhysSig ~= "" then
            puppet.setLocalPhysics(395.0, 1.0)
            lastPhysSig = ""
        end
    end

    -- Process incoming sync events
    if #net.events > 0 and (not isDiagRoom) then
        handleSyncEvents(net.events, gameState.isAuthority, curWorld, isPlayableAct)
    end

    -- Co-op AI Neighbor proximity radar (skipped when AI Neighbor is OFF!)
    gameState.distToAiNeighbor = 9999
    if inRoom and isPlayableAct and hasPlayer and gameState.mode == "COOP" and cfg.aiMode ~= "OFF" then
        local sloc = puppet.getSosedLocation()
        if sloc and sloc.z > -5000 then
            local d = math.sqrt((sloc.x - myPose.x)^2 + (sloc.y - myPose.y)^2 + (sloc.z - myPose.z)^2) / 100.0
            gameState.distToAiNeighbor = d
        end
    end

    local function cycleList(list, curVal, dir)
        local idx = 1
        for i, v in ipairs(list) do
            if v == curVal then idx = i; break end
        end
        local n = #list
        local nxt = ((idx - 1 + (dir or 1)) % n) + 1
        return list[nxt]
    end

    -- Callbacks for UI actions & hotkeys
    local callbacks = {
        onPlayHorn = function()
            puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 0.85, 1.0)
        end,
        onCfgOption = function(keyName, dir, liveSync)
            local d = tonumber(dir) or 1
            local c = gameState.cfg
            if keyName == "roomVisibility" then
                c.roomVisibility = (c.roomVisibility == "PUBLIC") and "PRIVATE" or "PUBLIC"
                if liveSync and inRoom then
                    local stgV = puppet.STAGES[c.stageIdx or 1] or puppet.STAGES[1]
                    ipc.sendEvent(string.format("ROOM_VIS:%s:%s:%s", c.roomVisibility, tostring(c.mode or "COOP"), tostring(stgV.short or "Act1")))
                end
            elseif keyName == "mode" then
                c.mode = cycleList({ "COOP", "PVP", "HIDE", "TURBO" }, c.mode, d)
                gameState.mode = c.mode
                if c.mode == "COOP" then
                    gameState.roundEndsAt = 0
                    gameState.hideEndsAt = 0
                    autoNextRoundAt = 0
                    puppet.setLocalFrozen(false)
                elseif (gameState.neighborOid or "") == "" then
                    local roster = buildRoster()
                    gameState.neighborOid = roster[1].oid
                    gameState.neighborName = roster[1].name
                end
            elseif keyName == "stageIdx" then
                local n = (prof.unlockHidden == false) and 5 or #puppet.STAGES
                c.stageIdx = (((c.stageIdx or 1) - 1 + d) % n) + 1
            elseif keyName == "neighbor" then
                local roster = buildRoster()
                local opts = { { oid = "AUTO", name = "عشوائي عند البدء" } }
                for _, r in ipairs(roster) do opts[#opts + 1] = r end
                local curIdx = 1
                for i, o in ipairs(opts) do
                    if o.oid == c.neighborPick or (c.neighborPick ~= "AUTO" and ipc.oidMatch(o.oid, c.neighborPick)) then
                        curIdx = i; break
                    end
                end
                local nxt = opts[((curIdx - 1 + d) % #opts) + 1]
                c.neighborPick = nxt.oid
                if nxt.oid ~= "AUTO" then
                    gameState.neighborOid = nxt.oid
                    gameState.neighborName = nxt.name
                end
            elseif keyName == "roundMin" then
                c.roundMin = cycleList({ 2, 3, 5, 8, 0 }, c.roundMin, d)
            elseif keyName == "hideSec" then
                c.hideSec = cycleList({ 15, 25, 40, 60 }, c.hideSec, d)
            elseif keyName == "autoSwap" then
                c.autoSwap = not c.autoSwap
            elseif keyName == "playerSpd" then
                c.playerSpd = cycleList({ 395, 480, 600, 300 }, c.playerSpd, d)
            elseif keyName == "neighborSpd" then
                c.neighborSpd = cycleList({ 485, 560, 660, 400 }, c.neighborSpd, d)
            elseif keyName == "jumpMult" then
                c.jumpMult = cycleList({ 1.0, 1.5, 2.2 }, c.jumpMult, d)
            elseif keyName == "catchDist" then
                c.catchDist = cycleList({ 165, 230, 115 }, c.catchDist, d)
            elseif keyName == "abilities" then
                c.abilities = not c.abilities
            elseif keyName == "trade" then
                c.trade = not c.trade
            elseif keyName == "aiMode" then
                c.aiMode = cycleList({ "SMART", "NORMAL", "OFF" }, c.aiMode, d)
            elseif keyName == "radar" then
                c.radar = cycleList({ "SMART", "ON", "OFF" }, c.radar, d)
                gameState.pvpRadar = (c.radar == "ON")
            elseif keyName == "graceSec" then
                c.graceSec = cycleList({ 5, 3, 10, 0 }, c.graceSec, d)
            elseif keyName == "syncLevel" then
                c.syncLevel = cycleList({ "FULL", "LITE" }, c.syncLevel, d)
            elseif keyName == "tpPolicy" then
                c.tpPolicy = cycleList({ "COOP", "ALWAYS", "OFF" }, c.tpPolicy, d)
            elseif keyName == "reset" then
                gameState.cfg = defaultRoomCfg()
                gameState.mode = "COOP"
                gameState.pvpRadar = false
                ui.setNote("تمت إعادة كل الإعدادات للافتراضي ✓", true)
            end
            gameState.isPvpNeighbor = isMeNeighbor()
            lastPhysSig = ""
            if liveSync and inRoom then
                broadcastRoomConfig()
            end
        end,
        onCreateCustomRoom = function()
            deactivateHackMode()
            peerHeldItems = {}
            gameState.roundNum = 1
            gameState.catchScore = 0
            pendingCfgBroadcast = true
            pendingFreshRoomWipe = true
            ipc.host(prof.name, prof.oid)
        end,
        onJoinPublic = function()
            pendingCfgBroadcast = false
            gameState.cfg = defaultRoomCfg()
            gameState.mode = "COOP"
            gameState.pvpRadar = false
            lastPhysSig = ""
        end,
        onSaveRoomConfig = function()
            lastPhysSig = ""
            if inRoom then
                broadcastRoomConfig()
            end
        end,
        onStartPvpRound = function()
            if not isPvpLike() then
                gameState.mode = "PVP"
                gameState.cfg.mode = "PVP"
            end
            local roster = buildRoster()
            selectRoundNeighbor(roster, gameState.cfg.autoSwap and (gameState.roundNum or 1) >= 1)
            gameState.roundNum = (gameState.roundNum or 1) + 1
            broadcastRoomConfig()
            ipc.sendEvent(string.format("PVP_ROUND:%s:%s:%s:%d:%d",
                gameState.mode,
                ipc.shortOid(gameState.neighborOid),
                tostring(gameState.neighborName or ""):gsub("[:|;,%^]", " "),
                gameState.roundNum,
                gameState.catchScore or 0
            ))
            if isPlayableAct then applyPvpRoundSpawn(os.clock()) else pvpNeedSpawnSetup = true end
        end,
        onSummonAct = function(mapName, nameAr)
            broadcastRoomConfig()
            ipc.sendEvent("STAGE:" .. mapName)
            if gameState.isAuthority and isPlayableAct then
                puppet.broadcastWorldSnapshot()
            end
            if isPlayableAct then puppet.forceResendHeld(prof.oid) end
            ui.toast("تم استدعاء أخوياك إلى " .. tostring(nameAr or mapName) .. " ومزامنة العالم ✓", 4.0)
        end,
        onStartAct = function(mapName, nameAr)
            if isPvpLike() then
                local roster = buildRoster()
                selectRoundNeighbor(roster, false)
                pvpNeedSpawnSetup = true
            end
            local doFreshRoomBroadcast = inRoom and (pendingFreshRoomWipe or (net and net.isHost))
            pendingFreshRoomWipe = false
            if inRoom then broadcastRoomConfig() end
            performFreshStageLaunch(mapName, doFreshRoomBroadcast, clearAllPuppets)
        end,
        onFreshRestartAct = function(mapName, nameAr)
            local targetMap = mapName
            if not targetMap or targetMap == "" then
                local stg = puppet.STAGES[(gameState.cfg and gameState.cfg.stageIdx) or 1] or puppet.STAGES[1]
                targetMap = stg.map
            end
            if isPvpLike() then
                local roster = buildRoster()
                selectRoundNeighbor(roster, false)
                pvpNeedSpawnSetup = true
            end
            pendingFreshRoomWipe = false
            if inRoom then broadcastRoomConfig() end
            performFreshStageLaunch(targetMap, inRoom, clearAllPuppets)
        end,
        onOpenStage = function(mapName)
            performFreshStageLaunch(mapName, false, clearAllPuppets)
        end,
        onSelectStagePlay = function(stageId, mapName, nameAr)
            gameState.cfg.stageIdx = stageId or 1
            if inRoom then
                if isPvpLike() then
                    local roster = buildRoster()
                    selectRoundNeighbor(roster, false)
                    pvpNeedSpawnSetup = true
                end
                broadcastRoomConfig()
            end
            local doFreshBcast = inRoom and ((net and net.isHost) or gameState.isAuthority)
            pendingFreshRoomWipe = false
            performFreshStageLaunch(mapName, doFreshBcast, clearAllPuppets)
        end,
        onToggleEdition = function(isUnlocked)
            if (not isUnlocked) and (gameState.cfg.stageIdx or 1) > 5 then
                gameState.cfg.stageIdx = 1
            end
            ipc.log("Edition mode switched -> " .. (isUnlocked and "BODKA_OPEN (15 maps + hidden)" or "VANILLA_ORIGINAL"))
        end,
        onUnstuck = function()
            local okU, msgU = puppet.unstuckLocalPlayer()
            ui.toast(msgU, 3.5)
        end,
        onRescueItems = function()
            local n = puppet.rescueFallenQuestItems()
            if n > 0 then
                ui.setNote("🔑 تم إنقاذ " .. tostring(n) .. " أداة ساقطة تحت الأرض قربك ✓", true)
            else
                ui.setNote("✓ كل المفاتيح والأدوات سليمة بمكانها ولا يوجد شي ساقط!", true)
            end
        end,
        onResetNeighbor = function()
            if puppet.resetNeighborToHouse() then
                ui.setNote("🔄 تم إعادة الجار لبيته وإصلاح مساره وحجمه بنجاح ✓", true)
            else
                ui.setNote("ادخل المرحلة أولاً لإعادة ضبط الجار.", false)
            end
        end,
        onResetServerWorld = function()
            local stg = puppet.STAGES[(gameState.cfg and gameState.cfg.stageIdx) or 1] or puppet.STAGES[1]
            pendingFreshRoomWipe = false
            if inRoom then broadcastRoomConfig() end
            performFreshStageLaunch(stg.map, inRoom, clearAllPuppets)
        end,
        onGiveItem = function()
            if not gameState.cfg.trade then
                ui.toast("إهداء الأغراض مغلق في إعدادات الغرفة!", 2.5)
                return
            end
            if not inRoom or not isPlayableAct or not myPose then
                ui.toast("ادخل الأكت مع خويك أولاً عشان تعطيه غرض!", 3.0)
                return
            end
            local bestPeer, bestDist = nil, 99999
            for _, pr in ipairs(peersInSameMap) do
                local d = math.sqrt((pr.x - myPose.x)^2 + (pr.y - myPose.y)^2 + (pr.z - myPose.z)^2)
                if d < bestDist then bestDist = d; bestPeer = pr end
            end
            if not bestPeer then
                ui.toast("ما فيه خوي معك في نفس الأكت حالياً!", 3.0)
                return
            end
            if bestDist > 650.0 then
                ui.toast(string.format("اقترب من %s (المسافة %.0fm) عشان تعطيه الغرض!", bestPeer.name, bestDist / 100.0), 3.5)
                return
            end
            local okG, resMsg = puppet.giveHeldItemToFriend(bestPeer.oid or bestPeer.id, bestPeer.name, prof.oid)
            if okG then
                ipc.addXp(prof, 15, "gifts")
                ui.toast("أعطيت " .. bestPeer.name .. ": " .. tostring(resMsg) .. " (+15 XP) ✓", 4.0)
            else
                ui.toast(tostring(resMsg), 3.5)
            end
        end,
        onAbilityV = function()
            if not inRoom or not isPlayableAct or not myPose or (not isPvpLike()) then return end
            if not gameState.cfg.abilities then
                ui.toast("القدرات الخاصة مغلقة في إعدادات الغرفة!", 2.5)
                return
            end
            if gameState.isPvpNeighbor then
                if now < gameState.senseCdUntil then
                    ui.toast("حس الجار يجهز بعد " .. tostring(math.ceil(gameState.senseCdUntil - now)) .. "ث", 2.0)
                    return
                end
                gameState.senseActiveUntil = now + 3.5
                gameState.senseCdUntil     = now + 18.0
                puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/sosed_chase_Cue.sosed_chase_Cue", 0.7, 1.15)
                ui.toast("تم تفعيل حس الجار لمدة 3.5 ثواني!", 3.5)
            else
                if now < gameState.lureCdUntil then
                    ui.toast("التشتيت يجهز بعد " .. tostring(math.ceil(gameState.lureCdUntil - now)) .. "ث", 2.0)
                    return
                end
                gameState.lureCdUntil = now + 15.0
                local yr = math.rad(myPose.yaw or 0)
                local lx = myPose.x + math.cos(yr) * 420.0
                local ly = myPose.y + math.sin(yr) * 420.0
                ipc.sendEvent(string.format("LURE:%.1f:%.1f:%.1f", lx, ly, myPose.z))
                puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue", 0.55, 1.1)
                ui.toast("رميت صوت تشتيت قدامك للجار!", 2.5)
            end
        end,
        onAbilityX = function()
            if not inRoom or not isPlayableAct or (not isPvpLike()) or (not gameState.isPvpNeighbor) then return end
            if not gameState.cfg.abilities then
                ui.toast("القدرات الخاصة مغلقة في إعدادات الغرفة!", 2.5)
                return
            end
            if now < gameState.rageCdUntil then
                ui.toast("اندفاع الغضب يجهز بعد " .. tostring(math.ceil(gameState.rageCdUntil - now)) .. "ث", 2.0)
                return
            end
            gameState.rageActiveUntil = now + 4.0
            gameState.rageCdUntil     = now + 20.0
            lastPhysSig = ""
            puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.1, 1.1)
            ui.toast("اندفاع الغضب! سرعتك صارت فائقة 4 ثواني!", 3.5)
        end,
        onQuickComm = function()
            if not inRoom or not isPlayableAct or not myPose then return end
            quickCommIdx = (quickCommIdx % #QUICK_COMMS) + 1
            local txt = QUICK_COMMS[quickCommIdx]
            ipc.sendEvent(string.format("COMM:%.1f:%.1f:%.1f:%s", myPose.x, myPose.y, myPose.z, txt))
            ui.toast("أرسلت: " .. txt, 2.5)
        end,
        onF5Action = function()
            if not isPlayableAct then return end
            if puppet.skipAllCutscenes(inRoom) then
                ui.toast("تم تخطي المشهد للجميع!", 3.0)
            elseif inRoom and myPose then
                if (now - lastWhistleAt) < 2.5 then return end
                lastWhistleAt = now
                ipc.sendEvent(string.format("WHISTLE:%.1f:%.1f:%.1f", myPose.x, myPose.y, myPose.z))
                puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_mumble_Cue.sosed_mumble_Cue", 0.7, 1.15)
                if gameState.isAuthority and gameState.mode == "COOP" and gameState.cfg.aiMode ~= "OFF" then
                    puppet.distractAiNeighborTo(myPose.x, myPose.y, myPose.z)
                end
                ui.toast("صفّرت لتشتيت الجار!", 2.5)
            end
        end,
        onTeleportFriend = function()
            local tp = gameState.cfg.tpPolicy or "COOP"
            if tp == "OFF" or (tp == "COOP" and isPvpLike()) then
                ui.toast("النقل السريع مغلق حسب إعدادات الغرفة!", 3.0)
                return
            end
            local target = peersInSameMap[1] or (net.peers and net.peers[1])
            if target then
                if puppet.teleportToFriend(target) then
                    ui.toast("تم نقلك عند " .. target.name .. " ✓", 3.5)
                else
                    ui.toast("ادخل الأكت أول عشان تقدر تنتقل لخويك!", 3.5)
                end
            else
                ui.toast("ما فيه خوي متصل في الغرفة حالياً.", 3.0)
            end
        end,
        onDropPing = function()
            if not inRoom or not myPose or (isPvpLike() and gameState.cfg.radar ~= "ON") then return end
            ipc.sendEvent(string.format("PING:%.1f:%.1f:%.1f", myPose.x, myPose.y, myPose.z))
            pingMarkers[#pingMarkers + 1] = {
                pos = { X = myPose.x, Y = myPose.y, Z = myPose.z + 120.0 },
                label = "علامتك",
                color = { R = 0.45, G = 0.90, B = 1.0, A = 1.0 },
                expires = now + 10.0,
                alwaysShow = true,
            }
            ui.toast("تم إرسال علامة مكانك لأخوياك ✓", 2.5)
        end,
        onHackAction = function(actId)
            if actId == "ESP" then
                hackState.esp = not hackState.esp
                ui.toast(hackState.esp and "[HACK] تم تفعيل التتبّع الشامل ESP ✓" or "[HACK] تم إيقاف ESP", 2.0)
            elseif actId == "FLY" then
                hackState.fly = not hackState.fly
                puppet.setHackFly(hackState.fly, true)
                ui.toast(hackState.fly and "[HACK] طيران حر مفعّل (Space فوق / Ctrl تحت) ✓" or "[HACK] تم إيقاف الطيران", 2.2)
            elseif actId == "SPEED" then
                hackState.speed = not hackState.speed
                lastPhysSig = ""
                ui.toast(hackState.speed and "[HACK] سرعة خارقة + قفزة فضائية ✓" or "[HACK] رجعت السرعة الطبيعية", 2.0)
            elseif actId == "GOD" then
                hackState.god = not hackState.god
                ui.toast(hackState.god and "[HACK] حصانة كاملة ضد الجار مفعّلة ✓" or "[HACK] تم إيقاف الحصانة", 2.0)
            elseif actId == "FULLIMG" then
                ipc.sendEvent("HACK_FULLIMG:6")
                ui.triggerFullScreenImage(6.0)
                ui.toast("[HACK] تم إطلاق صورة اللوحات 6 ثواني للكل!!", 2.5)
            elseif actId == "JUMPSCARE" then
                ipc.sendEvent("HACK_SCARE")
                puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.2, 1.0)
                ui.toast("[HACK] تم إطلاق الجم سكير للكل!!", 2.2)
            elseif actId == "KILL_ALL" then
                ipc.sendEvent("HACK_KILL")
                puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.0, 1.0)
                ui.toast("[HACK] تم القضاء على كل اللاعبين!!", 2.2)
            elseif actId == "BOMB" then
                ipc.sendEvent("HACK_BOMB")
                local n = myPose and puppet.hackBombProps(myPose.x, myPose.y, myPose.z, true) or 0
                ui.toast("[HACK] بوووم! تم تفجير " .. tostring(n) .. " غرض وتطيير الكل!", 2.5)
            elseif actId == "CHAOS" then
                ipc.sendEvent("HACK_CHAOS")
                local h = puppet.hackChaosHouse(true)
                ui.toast("[HACK] تم تخريب البيت بالكامل (" .. tostring(h) .. " عنصر)!", 2.5)
            elseif actId == "BRING" then
                if myPose then
                    ipc.sendEvent(string.format("HACK_BRING:%.1f:%.1f:%.1f", myPose.x, myPose.y, myPose.z))
                    ui.toast("[HACK] تم سحب كل اللاعبين عندك الآن!", 2.2)
                end
            elseif actId == "TP_NGH" then
                local tgt = peersInSameMap[1]
                local tx, ty, tz
                if tgt then
                    tx, ty, tz = tgt.x, tgt.y, tgt.z
                elseif myPose then
                    tx, ty, tz = myPose.x + 250, myPose.y, myPose.z
                end
                if tx then
                    puppet.hackTeleportNeighborTo(tx, ty, tz)
                    if tgt then
                        puppet.forceNeighborChaseTarget(tgt.oid or tgt.id, tgt.name, tx, ty, tz)
                    end
                    ipc.sendEvent(string.format("HACK_TP_NGH:%.1f:%.1f:%.1f", tx, ty, tz))
                    ui.toast("[HACK] تم رمي الجار فوق رأس أخوياك وتوجيهه يطاردهم!!", 2.5)
                end
            elseif actId == "FREEZE" then
                hackState.frozenOthers = not hackState.frozenOthers
                ipc.sendEvent(hackState.frozenOthers and "HACK_FREEZE:8" or "HACK_UNFREEZE")
                ui.toast(hackState.frozenOthers and "[HACK] تم تجميد كل اللاعبين 8 ثواني!" or "[HACK] تم فك تجميد الجميع!", 2.2)
            elseif actId == "TRIP_NGH" then
                puppet.hackTripNeighbor()
                ipc.sendEvent("HACK_TRIP")
                ui.toast("[HACK] هههههه تم تسقيط الجار على وجهه للكل!", 2.5)
            elseif actId == "SIZE_NGH" then
                local cur = hackState.nghScale or 1.0
                local nxt = (cur < 1.5 and cur > 0.7) and 2.6 or ((cur >= 1.5) and 0.38 or 1.0)
                hackState.nghScale = nxt
                puppet.hackSetNeighborScale(nxt)
                ipc.sendEvent(string.format("HACK_NGH_SCALE:%.2f", nxt))
                local tag = (nxt > 1.5) and "عملاق 2.6x!" or ((nxt < 0.7) and "قزم 0.38x!" or "طبيعي 1.0x")
                ui.toast("[HACK] تم تغيير حجم الجار إلى: " .. tag, 2.5)
            elseif actId == "SPAWN_TRAP" then
                local okS, lbl, sx, sy, sz = puppet.hackSpawnBlueprintInFront("TRAP")
                if okS and sx then
                    ipc.sendEvent(string.format("HACK_SPAWN:TRAP:%.1f:%.1f:%.1f", sx, sy, sz))
                    ui.toast("[HACK] تم زرع فخ الدببة الحقيقي قدامك!", 2.2)
                else
                    ui.toast("[HACK] " .. tostring(lbl), 2.2)
                end
            elseif actId == "CYCLE_SPN" then
                local n = #puppet.HACK_SPAWN_ITEMS
                hackState.spawnIdx = ((hackState.spawnIdx or 1) % n) + 1
            elseif actId == "SPAWN_ITEM" then
                local spn = puppet.HACK_SPAWN_ITEMS[hackState.spawnIdx or 1] or puppet.HACK_SPAWN_ITEMS[1]
                local okS, lbl, sx, sy, sz = puppet.hackSpawnBlueprintInFront(spn.key)
                if okS and sx then
                    ipc.sendEvent(string.format("HACK_SPAWN:%s:%.1f:%.1f:%.1f", spn.key, sx, sy, sz))
                    ui.toast("[HACK] تم استدعاء " .. tostring(lbl) .. " قدامك!", 2.2)
                else
                    ui.toast("[HACK] " .. tostring(lbl), 2.2)
                end
            elseif actId == "FIREWORKS" then
                local cx = myPose and myPose.x or 0
                local cy = myPose and myPose.y or 0
                local cz = myPose and myPose.z or 0
                puppet.hackLaunchFireworks(cx, cy, cz)
                ipc.sendEvent(string.format("HACK_FIREWORKS:%.1f:%.1f:%.1f", cx, cy, cz))
                ui.toast("[HACK] 🎆 تم إطلاق الألعاب النارية العملاقة للكل!", 2.5)
            elseif actId == "EXIT" then
                deactivateHackMode()
            end
        end,
    }

    -- Update Hello Neighbor-styled menus + Secret Right-Side Hacker Panel & 6s Fullscreen Scare!
    ui.tickMenu(net, prof, callbacks, gameState)
    ui.tickHackOverlay(hackState, callbacks, net.inputs)

    if now < levelTransitionUntil then
        ui.tickHudAndTags(net, {}, prof, gameState)
        return
    end

    -- ========================================================================
    -- UPDATE 3D REMOTE FRIEND PUPPETS + HELD ITEMS + PvP INSTANT CATCH CHECK!
    -- ========================================================================
    local markers = {}
    local seenIds = {}
    gameState.distToThreat = 9999
    local sensePulseOn = (isPvpLike() and gameState.isPvpNeighbor and now < gameState.senseActiveUntil)

    if inRoom and isPlayableAct and hasPlayer and net.peers then
        for _, peer in ipairs(peersInSameMap) do
            seenIds[peer.id] = true
            local pShort = ipc.shortOid(peer.oid or peer.id)
            local peerIsNgh = isPvpLike() and (ipc.oidMatch(peer.oid, gameState.neighborOid) or peer.isPvpNeighbor)
            local wantCharId = peerIsNgh and 3 or peer.charId

            local ent = remotePuppets[peer.id]
            if ent and ent.puppet and (not ent.puppet:isAlive() or ent.puppet.charId ~= wantCharId) then
                ent.puppet:destroy()
                ent = nil
                remotePuppets[peer.id] = nil
            end
            if not ent then
                local pp = puppet.createPuppet(peer.name, peer, wantCharId)
                if pp then
                    local cachedHeld = peerHeldItems[pShort]
                    if cachedHeld and cachedHeld.mesh ~= "" and cachedHeld.mesh ~= "NONE" then
                        pp:setHeldItem(cachedHeld.mesh, cachedHeld.label)
                    end
                    ent = { puppet = pp, peer = peer }
                    remotePuppets[peer.id] = ent
                end
            else
                ent.peer = peer
                ent.puppet:update(peer, dt)
            end

            -- Overhead Nameplate (Held Item badge + Room Radar Policy + Neighbor Sense pulse!)
            if ent and ent.puppet and ent.puppet:isAlive() then
                local itemTag = (ent.puppet.heldLabel and ent.puppet.heldLabel ~= "") and (" [" .. ent.puppet.heldLabel .. "]") or ""
                local prefix = peerIsNgh and "الجار: " or (sensePulseOn and "[حس] " or "★ ")
                local tagColor = peerIsNgh and { R = 1.0, G = 0.25, B = 0.22, A = 1.0 }
                    or (sensePulseOn and { R = 1.0, G = 0.40, B = 0.20, A = 1.0 } or { R = 1.0, G = 0.92, B = 0.45, A = 1.0 })
                local maxDistM = nil
                local noOff = false
                local forceAlways = false
                local rad = cfg.radar or "SMART"
                if rad == "OFF" then
                    if sensePulseOn and (not peerIsNgh) then
                        maxDistM = nil; noOff = false; forceAlways = true
                    else
                        maxDistM = 7; noOff = true
                    end
                elseif rad == "SMART" and isPvpLike() then
                    if sensePulseOn and (not peerIsNgh) then
                        maxDistM = nil; noOff = false; forceAlways = true
                    else
                        maxDistM = 9; noOff = true
                    end
                end
                if hackState.active and hackState.esp then
                    maxDistM = nil; noOff = false; forceAlways = true
                    prefix = "[ESP] "
                    tagColor = { R = 0.05, G = 1.0, B = 0.52, A = 1.0 }
                end
                markers[#markers + 1] = {
                    pos         = ent.puppet:headPosition(),
                    label       = prefix .. peer.name .. itemTag,
                    color       = tagColor,
                    alwaysShow  = forceAlways,
                    maxDistM    = maxDistM,
                    noOffscreen = noOff,
                }
            end

            -- PvP / Hide & Seek / Turbo INSTANT CATCH & HEARTBEAT TENSION CHECK!
            if isPvpLike() and caughtReleaseAt == 0 then
                local catchRad = tonumber(cfg.catchDist) or 165.0
                local graceAfterCatch = math.max(3.0, (tonumber(cfg.graceSec) or 5) + 2.8)
                local dx = peer.x - myPose.x
                local dy = peer.y - myPose.y
                local dz = math.abs(peer.z - myPose.z)
                local dist2D = math.sqrt(dx * dx + dy * dy)

                if (not gameState.isPvpNeighbor) and peerIsNgh then
                    local distM = dist2D / 100.0
                    if distM < gameState.distToThreat then gameState.distToThreat = distM end
                    if distM <= 12.0 and (now - lastChaseSoundAt) >= 4.5 and now >= pvpGraceUntil then
                        lastChaseSoundAt = now
                        puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/sosed_chase_Cue.sosed_chase_Cue", 0.65, 1.0)
                    end
                    if now >= pvpGraceUntil and (not (hackState.active and hackState.god)) and dist2D <= catchRad and dz <= 135.0 and (now - lastCatchProcessedAt) >= 3.5 then
                        lastCatchProcessedAt = now
                        caughtReleaseAt = now + 2.8
                        pvpGraceUntil = now + graceAfterCatch
                        gameState.catchScore = (gameState.catchScore or 0) + 1
                        if ent and ent.puppet then ent.puppet:playCatchAnim(2.5) end
                        puppet.triggerLocalCaught(peer)
                        ui.banner("تم القبض عليك!\nمسكك الجار " .. peer.name .. " — جاري إعادتك لبداية الماب...", true, 2.9)
                        ipc.sendEvent(string.format("CATCH:%s:%s:%s:%s:%d",
                            ipc.shortOid(prof.oid), tostring(prof.name):gsub("[:|;,%^]", " "),
                            pShort, tostring(peer.name):gsub("[:|;,%^]", " "),
                            gameState.catchScore
                        ))
                    end
                elseif gameState.isPvpNeighbor and (not peerIsNgh) then
                    if now >= pvpGraceUntil and dist2D <= catchRad and dz <= 135.0 and (now - lastCatchProcessedAt) >= 4.5 then
                        lastCatchProcessedAt = now
                        gameState.catchScore = (gameState.catchScore or 0) + 1
                        ipc.addXp(prof, 35, "catches")
                        puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.1, 1.0)
                        ui.banner("أمسكت بـ " .. peer.name .. "! (+35 XP)\nمجموع صيداتك: " .. tostring(gameState.catchScore), false, 3.2)
                        ipc.sendEvent(string.format("CATCH:%s:%s:%s:%s:%d",
                            pShort, tostring(peer.name):gsub("[:|;,%^]", " "),
                            ipc.shortOid(prof.oid), tostring(prof.name):gsub("[:|;,%^]", " "),
                            gameState.catchScore
                        ))
                    end
                end
            end
        end
    end

    for pid, ent in pairs(remotePuppets) do
        if (not seenIds[pid]) or (not inRoom) or (not isPlayableAct) then
            if ent.puppet then ent.puppet:destroy() end
            remotePuppets[pid] = nil
        end
    end

    -- Add active 3D ping / lure / comm markers
    local keptPings = {}
    for _, pm in ipairs(pingMarkers) do
        if now < pm.expires then
            keptPings[#keptPings + 1] = pm
            markers[#markers + 1] = pm
        end
    end
    pingMarkers = keptPings

    -- BODKA OMNI-NEIGHBOR AI v4.0 + World Sync (Runs smoothly in ANY active Co-op/PvP room — 100% Unified Multi-Player Brain!)
    if inRoom and isPlayableAct and hasPlayer then
        local allPlayers = {
            {
                oid     = prof.oid,
                name    = (prof.name ~= "" and prof.name or "أنت"),
                x       = myPose.x,
                y       = myPose.y,
                z       = myPose.z,
                yaw     = myPose.yaw,
                spd     = myPose.spd,
                crouch  = myPose.crouch,
                actor   = puppet.localPlayer(),
                isLocal = true,
                god     = (hackState.active and hackState.god) or (caughtReleaseAt > 0) or (now < pvpGraceUntil),
            },
        }
        for _, peer in ipairs(peersInSameMap) do
            local ent = remotePuppets[peer.id]
            allPlayers[#allPlayers + 1] = {
                oid     = peer.oid or peer.id,
                name    = peer.name,
                x       = peer.x,
                y       = peer.y,
                z       = peer.z,
                yaw     = peer.yaw,
                spd     = peer.spd,
                crouch  = peer.crouch,
                actor   = nil,
                isLocal = false,
                god     = false,
            }
        end

        puppet.tickWorldSync(gameState.isAuthority, isPvpLike(), prof.oid, dt, peersInSameMap, {
            aiMode        = cfg.aiMode,
            syncLevel     = cfg.syncLevel,
            catchRadiusCm = cfg.catchDist,
            allPlayers    = allPlayers,
            onAiCatch     = function(victim)
                if not victim then return end
                local vOid = ipc.shortOid(victim.oid or "")
                local vNm  = tostring(victim.name or "Player"):gsub("[:|;,%^]", " ")
                local sl   = puppet.getSosedLocation()
                local coordSuffix = sl and string.format(":%.1f:%.1f:%.1f", sl.x, sl.y, sl.z) or ""
                if victim.isLocal then
                    if not (hackState.active and hackState.god) and caughtReleaseAt == 0 then
                        caughtReleaseAt = now + 2.8
                        pvpGraceUntil = now + 8.0
                        puppet.triggerLocalCaught(sl)
                        ui.banner("😱 مسكك الجار!\nجاري إعادتك لبداية الماب...", true, 2.8)
                        ipc.sendEvent("AICATCH:" .. vOid .. ":" .. vNm .. coordSuffix)
                    end
                else
                    ui.toast("😱 الجار مسك خويك " .. vNm .. "!", 4.0)
                    ipc.sendEvent("AICATCH:" .. vOid .. ":" .. vNm .. coordSuffix)
                end
            end,
        })

        -- Live HUD AI status (works identically on Authority & Guest!)
        local aiHud = puppet.getNeighborAiHudState()
        gameState.aiState = aiHud.state or 0
        gameState.aiTargetIsMe = (aiHud.targetShort ~= "-" and ipc.oidMatch(aiHud.targetShort, prof.oid))
        gameState.aiTargetName = aiHud.targetName or ""
        if gameState.aiTargetName == "" and aiHud.targetShort ~= "-" then
            for _, peer in ipairs(peersInSameMap) do
                if ipc.oidMatch(peer.oid or peer.id, aiHud.targetShort) then
                    gameState.aiTargetName = peer.name
                    break
                end
            end
        end
    elseif isPlayableAct and (not isPvpLike()) and cfg.aiMode ~= "OFF" then
        -- Restore vanilla AI cleanly when completely offline solo!
        puppet.restoreLocalSosedAI()
        gameState.aiState = 0
        gameState.aiTargetIsMe = false
        gameState.aiTargetName = ""
    end

    -- If Hacker ESP is ON, also add AI Neighbor live 3D tracker through walls!
    if hackState.active and hackState.esp and isPlayableAct then
        local sl = puppet.getSosedLocation()
        if sl and sl.z > -5000 then
            markers[#markers + 1] = {
                pos         = { X = sl.x, Y = sl.y, Z = sl.z + 205.0 },
                label       = "[ESP] الجار AI",
                color       = { R = 1.0, G = 0.18, B = 0.28, A = 1.0 },
                alwaysShow  = true,
                maxDistM    = nil,
                noOffscreen = false,
            }
        end
    end

    -- Render Top HUD, Toasts, Dramatic Banners & 3D Floating Name Tags
    ui.tickHudAndTags(net, markers, prof, gameState)
end

-- Adaptive zero-lag loop: 30 Hz when in a room or menu open; light 12 Hz when idle offline!
local idleSkip = 0
LoopAsync(33, function()
    if inFlight then return false end
    local busy = (#pendingKeys > 0) or ui.isOpen() or hackState.active or (lastNetState and (lastNetState.status == "IN" or lastNetState.status == "CONNECTING"))
    if not busy then
        idleSkip = idleSkip + 1
        if idleSkip < 3 then return false end
        idleSkip = 0
    end
    inFlight = true
    ExecuteInGameThread(function()
        local ok, err = pcall(tickGameThread)
        if not ok then
            lastLuaErr = tostring(err)
            ipc.log("TICK ERR: " .. lastLuaErr)
            local tnow = os.clock()
            if (tnow - lastTlogErrAt) >= 5.0 then
                lastTlogErrAt = tnow
                sendTelemetry("ERR", "TICK:" .. lastLuaErr)
            end
        end
        inFlight = false
    end)
    return false
end)

ipc.log("BODKA Hello Neighbor Online v" .. tostring(ipc.MOD_VERSION) .. " Hyper-Engine active!")
