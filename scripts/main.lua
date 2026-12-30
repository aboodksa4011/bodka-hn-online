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
-- GAME MODE, MATCH TIMER, ABILITIES & TACTICAL COMMS STATE
-- ============================================================================
local gameState = {
    mode             = "COOP", -- "COOP", "PVP", "HIDE"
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
    senseActiveUntil = 0,
    senseCdUntil     = 0,
    rageActiveUntil  = 0,
    rageCdUntil      = 0,
    lureCdUntil      = 0,
}

local QUICK_COMMS = {
    "📢 تعال هنا بسرعة!",
    "🔑 لقيت مفتاح / غرض مهم!",
    "🚨 الجار عندي! ادخل البيت الحين!",
    "🚪 افتح لي الباب!",
    "😂 هههههههه مسكني!",
}
local quickCommIdx = 0

local pvpNeedSpawnSetup    = false
local pvpGraceUntil        = 0
local caughtReleaseAt      = 0
local hideFrozenApplied    = false
local lastCatchProcessedAt = 0
local lastChaseSoundAt     = 0
local lastWalkSpeedSet     = 0
local roundWinAnnounced    = false

local function isPvpLike()
    return gameState.mode == "PVP" or gameState.mode == "HIDE"
end

local function isMeNeighbor()
    if not isPvpLike() then return false end
    if (gameState.neighborOid or "") == "" then return true end
    return ipc.oidMatch(prof.oid, gameState.neighborOid)
end

local function broadcastModeState()
    ipc.sendEvent(string.format("MODE:%s:%s:%s:%d:%d:%d",
        gameState.mode,
        ipc.shortOid(gameState.neighborOid),
        tostring(gameState.neighborName or ""):gsub("[:|;,%^]", " "),
        gameState.roundNum or 1,
        gameState.catchScore or 0,
        gameState.pvpRadar and 1 or 0
    ))
end

local function applyPvpRoundSpawn(now)
    pvpNeedSpawnSetup = false
    gameState.isPvpNeighbor = isMeNeighbor()
    caughtReleaseAt = 0
    roundWinAnnounced = false
    hideFrozenApplied = false
    gameState.rageActiveUntil = 0
    gameState.senseActiveUntil = 0

    -- Park AI Neighbor safely above KillZ so real human Neighbor replaces him 100%!
    puppet.enforcePvpAiNeighborHidden(true)

    local isHide = (gameState.mode == "HIDE")
    gameState.hideEndsAt  = isHide and (now + 25.0) or 0
    gameState.roundEndsAt = now + (isHide and 205.0 or 180.0) -- 3 minutes match timer (+25s hide phase in Hide&Seek)
    pvpGraceUntil = isHide and (now + 27.0) or (now + 5.0)

    if gameState.isPvpNeighbor then
        local nh = puppet.getNeighborHouseLocation()
        puppet.teleportLocalTo(nh.x, nh.y, nh.z, nh.yaw)
        puppet.setLocalWalkSpeed(485.0)
        lastWalkSpeedSet = 485.0
        if isHide then
            puppet.setLocalFrozen(true)
            hideFrozenApplied = true
            ui.banner("👻 الغميضة المرعبة — أنت الجار!\nانتظر 25 ثانية لين يتخبون ثم اصطادهم!", true, 4.8)
        else
            puppet.setLocalFrozen(false)
            ui.banner("🔴 أنت الجار (Mr. Peterson)!\nامسك المتسللين خلال 3 دقائق! (V حس · X غضب)", true, 4.5)
        end
        puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.0, 1.0)
        ipc.log("Match Round #" .. tostring(gameState.roundNum) .. " (" .. gameState.mode .. "): Spawned as THE NEIGHBOR!")
    else
        local ps = puppet.getPlayerStartLocation()
        puppet.teleportLocalTo(ps.x, ps.y, ps.z, ps.yaw)
        puppet.setLocalWalkSpeed(395.0)
        lastWalkSpeedSet = 395.0
        puppet.setLocalFrozen(false)
        if isHide then
            ui.banner("👻 الغميضة المرعبة — تخبّى بسرعة!\nمعك 25 ثانية قبل يطلع الجار " .. tostring(gameState.neighborName) .. "!", false, 4.8)
        else
            ui.banner("🟢 أنت المتسلل — اصمد 3 دقائق!\nالجار الحقيقي: " .. tostring(gameState.neighborName) .. " (V تشتيت · G غرض)", false, 4.5)
        end
        puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/sosed_chase_Cue.sosed_chase_Cue", 0.75, 1.0)
        ipc.log("Match Round #" .. tostring(gameState.roundNum) .. " (" .. gameState.mode .. "): Spawned as SURVIVOR!")
    end
end

local function queueKey(tok)
    local now = os.clock()
    if lastKeyAt[tok] and (now - lastKeyAt[tok]) < 0.25 then return end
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
bindKeySafe("F6",     Key and Key.F6, nil, "F6",         true)
bindKeySafe("F7",     Key and Key.F7, nil, "F7",         true)
bindKeySafe("F9",     Key and Key.F9, nil, "F9",         true)

local function bindMenuKey(label, keyVal, tok)
    if not keyVal then return end
    local ok = pcall(function()
        RegisterKeyBind(keyVal, function()
            if ui.isOpen() and (not ui.isTyping()) then
                queueKey(tok)
            elseif tok == "BACK" and ui.isOpen() then
                queueKey("BACK")
            end
        end)
    end)
    if ok then regKeys[#regKeys + 1] = label end
end
bindMenuKey("UP",  Key and Key.UP_ARROW,   "UP")
bindMenuKey("DN",  Key and Key.DOWN_ARROW, "DOWN")
bindMenuKey("ENT", Key and Key.RETURN,     "ENTER")
bindMenuKey("ESC", Key and Key.ESCAPE,     "BACK")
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

-- Deterministic World Authority Election (works in BOTH Private Rooms AND Public Room BDK-N5BN!)
local function computeWorldAuthority(net, peersInSameMap)
    if not net or net.status ~= "IN" then return true end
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

                if payload:sub(1, 6) == "STAGE:" then
                    local mapName = payload:sub(7)
                    if mapName ~= "" and (curWorld == "" or not mapName:find(curWorld, 1, true)) then
                        levelTransitionUntil = now + 3.5
                        if isPvpLike() then pvpNeedSpawnSetup = true end
                        ui.close()
                        ui.toast(sender .. " بدأ الأكت: " .. mapName .. " — جاري الانتقال...", 4.5)
                        clearAllPuppets()
                        puppet.openStage(mapName)
                    end

                elseif payload:sub(1, 4) == "NGH:" and (not isAuthority) and gameState.mode == "COOP" then
                    local x, y, z, yaw, vx, vy, spd, st = payload:match("^NGH:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):(%d+)")
                    if x and y and z and yaw then
                        puppet.onNeighborSync(tonumber(x), tonumber(y), tonumber(z), tonumber(yaw), tonumber(vx), tonumber(vy), tonumber(spd), tonumber(st))
                    end

                elseif payload:sub(1, 8) == "AICATCH:" and gameState.mode == "COOP" then
                    local vOid, vName = payload:match("^AICATCH:([^:]+):(.*)$")
                    if ipc.oidMatch(vOid, prof.oid) then
                        caughtReleaseAt = now + 2.8
                        pvpGraceUntil = now + 7.0
                        puppet.triggerLocalCaught(puppet.getSosedLocation())
                        ui.banner("😱 مسكك الجار!\nجاري إعادتك لبداية الماب...", true, 2.8)
                    else
                        ui.toast("😱 الجار مسك خويك " .. tostring(vName or sender) .. "!", 4.0)
                    end

                elseif payload:sub(1, 3) == "DR:" then
                    local dn, dst, dblk = payload:match("^DR:([^:]+):(%d+):(%d+)")
                    if dn and dst then puppet.onDoorSync(dn, tonumber(dst), tonumber(dblk)) end

                elseif payload:sub(1, 3) == "WN:" then
                    local wn, wcr, wbr = payload:match("^WN:([^:]+):(%d+):(%d+)")
                    if wn and wcr then puppet.onWindowSync(wn, tonumber(wcr), tonumber(wbr)) end

                elseif payload:sub(1, 3) == "TM:" then
                    local tn, tst = payload:match("^TM:([^:]+):(%d+)")
                    if tn and tst then puppet.onTumblerSync(tn, tonumber(tst)) end

                elseif payload:sub(1, 3) == "LK:" then
                    local ln, lop = payload:match("^LK:([^:]+):(%d+)")
                    if ln and lop then
                        puppet.onLockSync(ln, tonumber(lop))
                        ui.toast("🔓 " .. sender .. " فتح قفل في البيت! (+25 XP)", 3.5)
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
                        if isAuthority and gameState.mode == "COOP" then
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

                elseif payload:sub(1, 5) == "MODE:" then
                    local m, ngO, ngN, rNum, sc, rad = payload:match("^MODE:([^:]+):([^:]*):([^:]*):(%d+):(%d+):(%d+)")
                    if m then
                        gameState.mode         = (m == "PVP" or m == "HIDE") and m or "COOP"
                        gameState.neighborOid  = ipc.shortOid(ngO or "")
                        gameState.neighborName = ngN or ""
                        gameState.roundNum     = tonumber(rNum) or 1
                        gameState.catchScore   = tonumber(sc) or 0
                        gameState.pvpRadar     = (tonumber(rad) == 1)
                        gameState.isPvpNeighbor = isMeNeighbor()
                        local msg = (gameState.mode == "HIDE") and ("👻 تم التحويل لطور الغميضة المرعبة! الجار: " .. gameState.neighborName)
                            or ((gameState.mode == "PVP") and ("🔥 تم التحويل لطور لاعب ضد الجار! الجار: " .. gameState.neighborName)
                            or "🤝 تم التحويل لطور تعاون القصة (CO-OP)")
                        ui.toast(msg, 4.5)
                    end

                elseif payload:sub(1, 10) == "PVP_ROUND:" then
                    local m, ngO, ngN, rNum, sc = payload:match("^PVP_ROUND:([^:]+):([^:]*):([^:]*):(%d+):(%d+)")
                    if m then
                        gameState.mode          = (m == "HIDE") and "HIDE" or "PVP"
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

    -- Detect world / level transition cleanly (even Act1->Act1 restart!)
    local curWorld = puppet.getWorldName()
    local curWorldAddr = puppet.objAddr(puppet.getWorld())
    if curWorld ~= lastWorldName or (curWorldAddr ~= 0 and lastWorldAddr ~= 0 and curWorldAddr ~= lastWorldAddr) then
        ipc.log("World changed: '" .. lastWorldName .. "' -> '" .. curWorld .. "'")
        lastWorldName = curWorld
        lastWorldAddr = curWorldAddr
        levelTransitionUntil = now + 1.5
        artPass1At = now + 2.0
        artPass2At = now + 6.0
        caughtReleaseAt = 0
        hideFrozenApplied = false
        lastWalkSpeedSet = 0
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

    -- Write local-only mod self-test report once at boot
    if (not diagSentBoot) and now >= diagStartAt and curWorld ~= "" then
        diagSentBoot = true
        writeLocalDiagReport(curWorld)
    end

    -- Silently apply permanent custom wall-painting artwork (GC-safe, ZERO menus!)
    if artPass1At > 0 and now >= artPass1At then
        artPass1At = 0
        puppet.applyCustomWallArt()
    elseif artPass2At > 0 and now >= artPass2At then
        artPass2At = 0
        puppet.applyCustomWallArt()
    end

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

    if inRoom and hasPlayer and (not ui.isOpen()) then
        puppet.keepRunning()
    end

    -- Handle caught freeze release
    if caughtReleaseAt > 0 and now >= caughtReleaseAt then
        caughtReleaseAt = 0
        puppet.releaseLocalCaught(true)
        ui.toast("🔄 رجعت لبداية الماب — معك 5 ثواني حماية!", 3.5)
    end

    -- Handle Hide & Seek 25-second seeker unfreeze!
    if hideFrozenApplied and gameState.mode == "HIDE" and gameState.hideEndsAt > 0 and now >= gameState.hideEndsAt then
        hideFrozenApplied = false
        puppet.setLocalFrozen(false)
        puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.0, 1.0)
        ui.banner("🔥 انتهى وقت التخبي — انطلق وصيدهم الآن!!", true, 3.5)
    end

    -- Handle PvP / Hide & Seek 3-minute round survival victory!
    if inRoom and isPlayableAct and isPvpLike() and (not roundWinAnnounced) and gameState.roundEndsAt > 0 and now >= gameState.roundEndsAt then
        roundWinAnnounced = true
        if not gameState.isPvpNeighbor then
            ipc.addXp(prof, 50, "survived")
            ui.banner("🏆 انتهى الوقت — نجوت وفزت بالجولة! (+50 XP)", false, 4.5)
        else
            ui.banner("⏱ انتهى وقت الجولة! إجمالي صيداتك: " .. tostring(gameState.catchScore), true, 4.5)
        end
    end

    -- Execute PvP / Hide&Seek round spawn setup once Act has settled!
    if inRoom and isPlayableAct and hasPlayer and isPvpLike() and pvpNeedSpawnSetup then
        applyPvpRoundSpawn(now)
    end

    -- Dynamic Neighbor walk speed (normal 485, Rage Sprint 625!)
    if inRoom and isPlayableAct and hasPlayer then
        local wantSpd = 0.0
        if isPvpLike() and gameState.isPvpNeighbor then
            wantSpd = (now < gameState.rageActiveUntil) and 625.0 or 485.0
        end
        if wantSpd > 0 and lastWalkSpeedSet ~= wantSpd then
            puppet.setLocalWalkSpeed(wantSpd)
            lastWalkSpeedSet = wantSpd
        elseif wantSpd == 0 and lastWalkSpeedSet > 0 then
            puppet.setLocalWalkSpeed(395.0)
            lastWalkSpeedSet = 0
        end
    end

    -- Process incoming sync events
    if #net.events > 0 and (not isDiagRoom) then
        handleSyncEvents(net.events, gameState.isAuthority, curWorld, isPlayableAct)
    end

    -- Co-op AI Neighbor proximity radar
    gameState.distToAiNeighbor = 9999
    if inRoom and isPlayableAct and hasPlayer and gameState.mode == "COOP" then
        local sloc = puppet.getSosedLocation()
        if sloc and sloc.z > -5000 then
            local d = math.sqrt((sloc.x - myPose.x)^2 + (sloc.y - myPose.y)^2 + (sloc.z - myPose.z)^2) / 100.0
            gameState.distToAiNeighbor = d
        end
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

    -- Callbacks for UI actions & hotkeys
    local callbacks = {
        onPlayHorn = function()
            puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 0.85, 1.0)
        end,
        onToggleMode = function()
            if gameState.mode == "COOP" then
                gameState.mode = "PVP"
                local roster = buildRoster()
                if gameState.neighborOid == "" then
                    gameState.neighborOid = roster[1].oid
                    gameState.neighborName = roster[1].name
                end
                ui.setNote("تم التبديل لطور لاعب ضد الجار (PvP 🔥)!", true)
            elseif gameState.mode == "PVP" then
                gameState.mode = "HIDE"
                ui.setNote("تم التبديل لطور الغميضة المرعبة (25ث تخبي 👻)!", true)
            else
                gameState.mode = "COOP"
                gameState.roundEndsAt = 0
                gameState.hideEndsAt = 0
                puppet.setLocalFrozen(false)
                ui.setNote("تم التبديل لطور تعاون القصة (CO-OP 🤝)!", true)
            end
            gameState.isPvpNeighbor = isMeNeighbor()
            broadcastModeState()
        end,
        onCycleNeighbor = function()
            local roster = buildRoster()
            local curIdx = 1
            for i, r in ipairs(roster) do
                if ipc.oidMatch(r.oid, gameState.neighborOid) then curIdx = i; break end
            end
            local nxt = roster[(curIdx % #roster) + 1]
            gameState.neighborOid = nxt.oid
            gameState.neighborName = nxt.name
            gameState.isPvpNeighbor = isMeNeighbor()
            broadcastModeState()
            ui.setNote("الجار الآن هو: " .. nxt.name .. " 🔴", true)
        end,
        onTogglePvpRadar = function()
            gameState.pvpRadar = not gameState.pvpRadar
            broadcastModeState()
        end,
        onStartPvpRound = function()
            if not isPvpLike() then gameState.mode = "PVP" end
            gameState.roundNum = (gameState.roundNum or 1) + 1
            if (gameState.neighborOid or "") == "" then
                gameState.neighborOid = ipc.shortOid(prof.oid)
                gameState.neighborName = prof.name ~= "" and prof.name or "أنت"
            end
            broadcastModeState()
            ipc.sendEvent(string.format("PVP_ROUND:%s:%s:%s:%d:%d",
                gameState.mode,
                ipc.shortOid(gameState.neighborOid),
                tostring(gameState.neighborName or ""):gsub("[:|;,%^]", " "),
                gameState.roundNum,
                gameState.catchScore or 0
            ))
            if isPlayableAct then applyPvpRoundSpawn(os.clock()) else pvpNeedSpawnSetup = true end
        end,
        onStartAct = function(mapName, nameAr)
            levelTransitionUntil = os.clock() + 3.5
            broadcastModeState()
            if isPvpLike() then pvpNeedSpawnSetup = true end
            ipc.sendEvent("STAGE:" .. mapName)
            ui.toast("جاري تحميل " .. tostring(nameAr or mapName) .. "...", 4.0)
            clearAllPuppets()
            puppet.openStage(mapName)
        end,
        onOpenStage = function(mapName)
            levelTransitionUntil = os.clock() + 3.5
            clearAllPuppets()
            puppet.openStage(mapName)
        end,
        onGiveItem = function()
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
                ui.toast("🎁 أعطيت " .. bestPeer.name .. ": " .. tostring(resMsg) .. " (+15 XP) ✓", 4.0)
            else
                ui.toast(tostring(resMsg), 3.5)
            end
        end,
        onAbilityV = function()
            if not inRoom or not isPlayableAct or not myPose or (not isPvpLike()) then return end
            if gameState.isPvpNeighbor then
                if now < gameState.senseCdUntil then
                    ui.toast("⏳ حس الجار يجهز بعد " .. tostring(math.ceil(gameState.senseCdUntil - now)) .. "ث", 2.0)
                    return
                end
                gameState.senseActiveUntil = now + 3.5
                gameState.senseCdUntil     = now + 18.0
                puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/sosed_chase_Cue.sosed_chase_Cue", 0.7, 1.15)
                ui.toast("👁️ تم تفعيل حس الجار لمدة 3.5 ثواني!", 3.5)
            else
                if now < gameState.lureCdUntil then
                    ui.toast("⏳ التشتيت يجهز بعد " .. tostring(math.ceil(gameState.lureCdUntil - now)) .. "ث", 2.0)
                    return
                end
                gameState.lureCdUntil = now + 15.0
                local yr = math.rad(myPose.yaw or 0)
                local lx = myPose.x + math.cos(yr) * 420.0
                local ly = myPose.y + math.sin(yr) * 420.0
                ipc.sendEvent(string.format("LURE:%.1f:%.1f:%.1f", lx, ly, myPose.z))
                puppet.playSound2DSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue", 0.55, 1.1)
                ui.toast("🔊 رميت صوت تشتيت قدامك للجار!", 2.5)
            end
        end,
        onAbilityX = function()
            if not inRoom or not isPlayableAct or (not isPvpLike()) or (not gameState.isPvpNeighbor) then return end
            if now < gameState.rageCdUntil then
                ui.toast("⏳ اندفاع الغضب يجهز بعد " .. tostring(math.ceil(gameState.rageCdUntil - now)) .. "ث", 2.0)
                return
            end
            gameState.rageActiveUntil = now + 4.0
            gameState.rageCdUntil     = now + 20.0
            puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.1, 1.1)
            ui.toast("🔥 اندفاع الغضب! سرعتك صارت فائقة 4 ثواني!", 3.5)
        end,
        onQuickComm = function()
            if not inRoom or not isPlayableAct or not myPose then return end
            quickCommIdx = (quickCommIdx % #QUICK_COMMS) + 1
            local txt = QUICK_COMMS[quickCommIdx]
            ipc.sendEvent(string.format("COMM:%.1f:%.1f:%.1f:%s", myPose.x, myPose.y, myPose.z, txt))
            ui.toast("💬 أرسلت: " .. txt, 2.5)
        end,
        onF5Action = function()
            if not isPlayableAct then return end
            if puppet.skipAllCutscenes(inRoom) then
                ui.toast("⏩ تم تخطي المشهد للجميع!", 3.0)
            elseif inRoom and myPose then
                ipc.sendEvent(string.format("WHISTLE:%.1f:%.1f:%.1f", myPose.x, myPose.y, myPose.z))
                puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_mumble_Cue.sosed_mumble_Cue", 0.7, 1.15)
                if gameState.isAuthority and gameState.mode == "COOP" then
                    puppet.distractAiNeighborTo(myPose.x, myPose.y, myPose.z)
                end
                ui.toast("📢 صفّرت لتشتيت الجار!", 2.5)
            end
        end,
        onTeleportFriend = function()
            if isPvpLike() then
                ui.toast("النقل السريع مغلق في طور PvP / الغميضة عشان العدالة! 🔥", 3.0)
                return
            end
            local target = peersInSameMap[1] or (net.peers and net.peers[1])
            if target then
                if puppet.teleportToFriend(target) then
                    ui.toast("تم نقلك عند " .. target.name .. " ⚡", 3.5)
                else
                    ui.toast("ادخل الأكت أول عشان تقدر تنتقل لخويك!", 3.5)
                end
            else
                ui.toast("ما فيه خوي متصل في الغرفة حالياً.", 3.0)
            end
        end,
        onDropPing = function()
            if not inRoom or not myPose or isPvpLike() then return end
            ipc.sendEvent(string.format("PING:%.1f:%.1f:%.1f", myPose.x, myPose.y, myPose.z))
            pingMarkers[#pingMarkers + 1] = {
                pos = { X = myPose.x, Y = myPose.y, Z = myPose.z + 120.0 },
                label = "📍 علامتك",
                color = { R = 0.45, G = 0.90, B = 1.0, A = 1.0 },
                expires = now + 10.0,
                alwaysShow = true,
            }
            ui.toast("تم إرسال علامة مكانك لأخوياك 📍", 2.5)
        end,
    }

    -- Update Hello Neighbor-styled menus
    ui.tickMenu(net, prof, callbacks, gameState)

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

            -- Overhead Nameplate (Held Item badge + PvP stealth + Neighbor Sense pulse!)
            if ent and ent.puppet and ent.puppet:isAlive() then
                local itemTag = (ent.puppet.heldLabel and ent.puppet.heldLabel ~= "") and (" [" .. ent.puppet.heldLabel .. "]") or ""
                local prefix = peerIsNgh and "🔴 الجار: " or (sensePulseOn and "👁️ " or "★ ")
                local tagColor = peerIsNgh and { R = 1.0, G = 0.25, B = 0.22, A = 1.0 }
                    or (sensePulseOn and { R = 1.0, G = 0.40, B = 0.20, A = 1.0 } or { R = 1.0, G = 0.92, B = 0.45, A = 1.0 })
                local maxDistM = nil
                local noOff = false
                local forceAlways = false
                if isPvpLike() and (not gameState.pvpRadar) then
                    if sensePulseOn and (not peerIsNgh) then
                        maxDistM = nil
                        noOff = false
                        forceAlways = true
                    else
                        maxDistM = 9
                        noOff = true
                    end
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

            -- PvP / Hide & Seek INSTANT CATCH & HEARTBEAT TENSION CHECK!
            if isPvpLike() and caughtReleaseAt == 0 then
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
                    if now >= pvpGraceUntil and dist2D <= 165.0 and dz <= 135.0 and (now - lastCatchProcessedAt) >= 3.5 then
                        lastCatchProcessedAt = now
                        caughtReleaseAt = now + 2.8
                        pvpGraceUntil = now + 8.0
                        gameState.catchScore = (gameState.catchScore or 0) + 1
                        if ent and ent.puppet then ent.puppet:playCatchAnim(2.5) end
                        puppet.triggerLocalCaught(peer)
                        ui.banner("💀 تم القبض عليك!\nمسكك الجار " .. peer.name .. " — جاري إعادتك لبداية الماب...", true, 2.9)
                        ipc.sendEvent(string.format("CATCH:%s:%s:%s:%s:%d",
                            ipc.shortOid(prof.oid), tostring(prof.name):gsub("[:|;,%^]", " "),
                            pShort, tostring(peer.name):gsub("[:|;,%^]", " "),
                            gameState.catchScore
                        ))
                    end
                elseif gameState.isPvpNeighbor and (not peerIsNgh) then
                    if now >= pvpGraceUntil and dist2D <= 165.0 and dz <= 135.0 and (now - lastCatchProcessedAt) >= 4.5 then
                        lastCatchProcessedAt = now
                        gameState.catchScore = (gameState.catchScore or 0) + 1
                        ipc.addXp(prof, 35, "catches")
                        puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.1, 1.0)
                        ui.banner("🔥 أمسكت بـ " .. peer.name .. "! (+35 XP)\nمجموع صيداتك: " .. tostring(gameState.catchScore), false, 3.2)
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

    -- Sync Neighbor AI (20Hz + Smart 2-Player AI!) / PvP Safe Park + Doors + Windows + Tumblers + Locks + Cutscenes + Held/Thrown Items!
    if inRoom and isPlayableAct and hasPlayer and (isPvpLike() or #peersInSameMap > 0) then
        puppet.tickWorldSync(gameState.isAuthority, isPvpLike(), prof.oid, dt, peersInSameMap)
    end

    -- Render Top HUD, Toasts, Dramatic Banners & 3D Floating Name Tags
    ui.tickHudAndTags(net, markers, prof, gameState)
end

-- Adaptive zero-lag loop: 30 Hz when in a room or menu open; light 12 Hz when idle offline!
local idleSkip = 0
LoopAsync(33, function()
    if inFlight then return false end
    local busy = (#pendingKeys > 0) or ui.isOpen() or (lastNetState and (lastNetState.status == "IN" or lastNetState.status == "CONNECTING"))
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
        end
        inFlight = false
    end)
    return false
end)

ipc.log("BODKA Hello Neighbor Online v" .. tostring(ipc.MOD_VERSION) .. " Hyper-Engine active!")
