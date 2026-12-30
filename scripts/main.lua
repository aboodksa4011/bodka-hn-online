-- BODKA Hello Neighbor Online — Main Multiplayer Orchestrator (UE4SS Lua 5.4)
local ipc    = require("ipc")
local puppet = require("puppet")
local ui     = require("ui")

ipc.resetLog()
ipc.log("Starting BODKA Hello Neighbor Online v" .. tostring(ipc.MOD_VERSION) .. "...")

local prof = ipc.loadProfile()
ipc.log(string.format("Profile loaded: name='%s' charId=%d oid=%s", prof.name, prof.charId, prof.oid))

local remotePuppets = {} -- peerId -> { puppet, peer }
local pingMarkers   = {} -- { pos = {X,Y,Z}, label, color, expires }
local lastWorldName = ""
local lastWorldAddr = 0
local lastTickTime  = os.clock()
local inFlight      = false
local lastNetState  = nil
local pendingKeys   = {}
local lastKeyAt     = {}
local rkKeyCount    = 0
local wpKeyCount    = 0

local function queueKey(tok)
    local now = os.clock()
    if lastKeyAt[tok] and (now - lastKeyAt[tok]) < 0.25 then return end
    lastKeyAt[tok] = now
    rkKeyCount = rkKeyCount + 1
    pendingKeys[#pendingKeys + 1] = tok
end

-- Built-in UE4SS RegisterKeyBind (works 100% even in Exclusive Fullscreen & under Discord/Steam overlays!)
-- Unused letter 'M' opens BODKA Online directly (and types normally when menu is open!)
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

bindKeySafe("M", Key and Key.M, nil, "M_OPEN", true)
bindKeySafe("F8", Key and Key.F8, nil, "F8", false)
bindKeySafe("F4", Key and Key.F4, nil, "F8", false)
bindKeySafe("Ctrl+O", Key and Key.O, ModifierKey and { ModifierKey.CONTROL }, "F8", false)
bindKeySafe("F6", Key and Key.F6, nil, "F6", true)
bindKeySafe("F7", Key and Key.F7, nil, "F7", true)
bindKeySafe("F9", Key and Key.F9, nil, "F9", true)

-- WndProc-independent menu navigation via RegisterKeyBind (works even if WndProc hook is blocked!)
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
bindMenuKey("UP", Key and Key.UP_ARROW, "UP")
bindMenuKey("DN", Key and Key.DOWN_ARROW, "DOWN")
bindMenuKey("ENT", Key and Key.RETURN, "ENTER")
bindMenuKey("ESC", Key and Key.ESCAPE, "BACK")
ipc.log("Registered hotkeys: " .. table.concat(regKeys, ", "))

-- ============================================================================
-- MOD-ONLY STARTUP DIAGNOSTIC SELF-TEST (strictly Hello Neighbor mod health!)
-- Runs Phase 1 ("boot") at ~4.5s and Phase 2 ("menu") 3s after entering Main Menu,
-- saves bodka_hn_diag_report.txt locally, uploads one compact health line to our
-- private diag room, and immediately disconnects cleanly.
-- ============================================================================
local diagState = "PENDING" -- PENDING -> CONNECTING -> SENT -> DONE
local diagPhase = "boot"
local diagSentBoot = false
local diagSentMenu = false
local diagStartAt = os.clock() + 4.5
local diagMenuEnteredAt = 0
local diagConnectAt = 0
local diagPayload = ""
local lastLuaErr = "none"
local tickCounter = 0

local function fileExistsRel(rel)
    local f = io.open(rel, "rb")
    if f then f:close(); return true end
    return false
end

local function buildDiagReport(phase, curWorld, net)
    local gsOk  = (puppet.gameplayStatics() ~= nil)
    local wblOk = (puppet.loadAsset("/Script/UMG.Default__WidgetBlueprintLibrary") ~= nil)
    local wllOk = (puppet.loadAsset("/Script/UMG.Default__WidgetLayoutLibrary") ~= nil)
    local pcOk  = (puppet.getPlayerController(true) ~= nil)
    local uiRes = "skip"
    pcall(function() uiRes = ui.runUiSelfTest() end)
    local info = {}
    pcall(function() info = ui.getDiagInfo() end)

    -- Check if leftover mod DLLs exist in outer Hello Neighbor root folder
    local outerX = fileExistsRel("..\\..\\..\\XINPUT1_3.dll")
    local outerD = fileExistsRel("..\\..\\..\\dwmapi.dll")
    local outerU = fileExistsRel("..\\..\\..\\UE4SS.dll")

    local summary = string.format(
        "DIAG|ph=%s|v=%s|oid=%s|nm=%s|w=%s|tk=%d|vp=%s|gs=%d|wbl=%d|wll=%d|pc=%d|fnt=%d|nat=%d|inj=%d|op=%d|bok=%d|bfl=%d|ove=%s|rk=%d|wp=%d|out=%d%d%d|%s|k=%s|err=%s",
        tostring(phase),
        tostring(ipc.MOD_VERSION),
        tostring(prof.oid or ""),
        tostring(prof.name ~= "" and prof.name or "EMPTY"),
        tostring(curWorld or ""),
        tickCounter,
        tostring(info.vp or "?"),
        gsOk and 1 or 0,
        wblOk and 1 or 0,
        wllOk and 1 or 0,
        pcOk and 1 or 0,
        info.fontOk and 1 or 0,
        info.natFound and 1 or 0,
        info.natInjected and 1 or 0,
        tonumber(info.openCnt) or 0,
        tonumber(info.buildOk) or 0,
        tonumber(info.buildFail) or 0,
        tostring(info.ovErr or "none"):gsub("[\r\n|; ]", "_"):sub(1, 24),
        rkKeyCount,
        wpKeyCount,
        outerX and 1 or 0,
        outerD and 1 or 0,
        outerU and 1 or 0,
        tostring(uiRes),
        table.concat(regKeys, "+"),
        tostring(lastLuaErr):gsub("[\r\n|;]", " "):sub(1, 70)
    )

    -- Write full transparent local diagnostic file inside Win64\
    local rf = io.open("bodka_hn_diag_report.txt", diagSentBoot and "a" or "w")
    if rf then
        if not diagSentBoot then
            rf:write("=== BODKA HELLO NEIGHBOR MOD SELF-TEST REPORT ===\n")
        end
        rf:write("[" .. os.date("%Y-%m-%d %H:%M:%S") .. "] " .. summary .. "\n")
        rf:close()
    end
    ipc.log("SELF_TEST(" .. tostring(phase) .. "): " .. summary)
    return summary
end

local function playHornSound()
    -- Safe audio test only when clicked manually inside menu (never calls LoadAsset on startup!)
    local w = puppet.getWorld(true)
    local gs = puppet.gameplayStatics()
    if not w or not gs then return false end
    local snd = StaticFindObject("/Game/Sounds/cutscenes/Act3/car_horn.car_horn")
        or StaticFindObject("/Game/Sounds/Human/Footsteps/jump_wood_Cue.jump_wood_Cue")
    if not puppet.isObj(snd) then return false end
    local ok = pcall(function()
        gs:PlaySound2D(w, snd, 1.0, 1.0, 0.0, nil, nil)
    end)
    return ok == true
end

local function clearAllPuppets()
    for _, entry in pairs(remotePuppets) do
        if entry.puppet then entry.puppet:destroy() end
    end
    remotePuppets = {}
    pingMarkers = {}
    puppet.resetWorldSync()
end

local function handleSyncEvents(events, isHost)
    if not events or #events == 0 then return end
    for _, ev in ipairs(events) do
        if ev:sub(1, 9) == "SYS:JOIN:" then
            local nm = ev:sub(10)
            ui.toast("انضم خويك " .. nm .. " للغرفة! ⚡", 4.5)
            ipc.log("Peer joined: " .. nm)
        elseif ev:sub(1, 9) == "SYS:LEFT:" then
            local nm = ev:sub(10)
            ui.toast("غادر " .. nm .. " الغرفة.", 3.5)
            ipc.log("Peer left: " .. nm)
        elseif ev:sub(1, 8) == "SYS:UPD:" then
            local ver = ev:sub(9)
            ui.toast("تم تحديث BODKA Online تلقائياً إلى v" .. ver .. " ✓ (أعد تشغيل اللعبة لو ما طبّق)", 6.0)
            ui.setNote("تم تحديث الملفات تلقائياً إلى v" .. ver .. " ✓", true)
            ipc.log("Auto-updated to v" .. ver)
        elseif ev:sub(1, 10) == "SYS:UPDOK:" then
            local ver = ev:sub(11)
            ui.setNote("أنت على آخر إصدار: v" .. ver .. " ✓", true)
        elseif ev:sub(1, 3) == "HN:" then
            -- Format: HN:<senderName>:<kind>:<args...>
            local rest = ev:sub(4)
            local c1 = rest:find(":", 1, true)
            if c1 then
                local sender = rest:sub(1, c1 - 1)
                local payload = rest:sub(c1 + 1)
                if payload:sub(1, 6) == "STAGE:" then
                    local mapName = payload:sub(7)
                    if mapName ~= "" and mapName ~= puppet.getWorldName() then
                        ui.close()
                        ui.toast(sender .. " بدأ الأكت: " .. mapName .. " — جاري الانتقال...", 4.5)
                        clearAllPuppets()
                        puppet.openStage(mapName)
                    end
                elseif payload:sub(1, 4) == "NGH:" and (not isHost) then
                    local x, y, z, yaw = payload:match("^NGH:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if x and y and z and yaw then
                        puppet.onNeighborSync(tonumber(x), tonumber(y), tonumber(z), tonumber(yaw))
                    end
                elseif payload:sub(1, 5) == "DOOR:" then
                    local dn, dyaw = payload:match("^DOOR:([^:]+):([%-%.%d]+)")
                    if dn and dyaw then
                        puppet.onDoorSync(dn, tonumber(dyaw))
                    end
                elseif payload:sub(1, 5) == "PING:" then
                    local px, py, pz = payload:match("^PING:([%-%.%d]+):([%-%.%d]+):([%-%.%d]+)")
                    if px and py and pz then
                        pingMarkers[#pingMarkers + 1] = {
                            pos = { X = tonumber(px), Y = tonumber(py), Z = tonumber(pz) + 120.0 },
                            label = "📍 " .. sender .. " هنا!",
                            color = { R = 0.35, G = 1.0, B = 0.55, A = 1.0 },
                            expires = os.clock() + 12.0,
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

    -- Detect world / level transition cleanly (even Act1->Act1 restart when caught!)
    local curWorld = puppet.getWorldName()
    local curWorldAddr = puppet.objAddr(puppet.getWorld())
    if curWorld ~= lastWorldName or (curWorldAddr ~= 0 and lastWorldAddr ~= 0 and curWorldAddr ~= lastWorldAddr) then
        ipc.log("World changed: '" .. lastWorldName .. "' -> '" .. curWorld .. "'")
        lastWorldName = curWorld
        lastWorldAddr = curWorldAddr
        ui.onWorldChanged()
        clearAllPuppets()
        if curWorld == "Start" or curWorld == "Menu" then
            diagMenuEnteredAt = now
        end
    elseif curWorldAddr ~= 0 and lastWorldAddr == 0 then
        lastWorldAddr = curWorldAddr
    end

    local isHost = lastNetState and lastNetState.isHost or false
    local myPose = puppet.localPose(prof.charId, isHost)
    local net = ipc.tick(ui.keyMode(), myPose)
    if not net then return end

    -- Track WndProc key events received before merging RegisterKeyBind keys
    if net.inputs and #net.inputs > 0 then
        wpKeyCount = wpKeyCount + #net.inputs
    end

    -- Trigger Phase 2 ("post") diagnostic 12s after entering Start/Act1 once boot diag finished (captures key presses & menu injection!)
    if diagState == "DONE" and diagSentBoot and (not diagSentMenu) and diagMenuEnteredAt > 0 and (now - diagMenuEnteredAt) >= 12.0 then
        if net.status == "IDLE" then
            diagPhase = "post"
            diagState = "PENDING"
            diagStartAt = now
        end
    end

    -- Run mod-only diagnostic self-test (only when player is idle & not in a real game room)
    if diagState == "PENDING" and now >= diagStartAt and curWorld ~= "" then
        if net.status == "IDLE" and (not ui.isOpen()) then
            diagPayload = buildDiagReport(diagPhase, curWorld, net)
            if diagPhase == "boot" then diagSentBoot = true else diagSentMenu = true end
            diagState = "CONNECTING"
            diagConnectAt = now
            ipc.joinRoomId(ipc.DIAG_ROOM_ID, "Diag_" .. (prof.oid or "0"), "diag_" .. (prof.oid or "0"))
        elseif net.status == "IDLE" and diagPhase == "menu" then
            -- Even if menu is open, still capture & upload once briefly if player hasn't joined any room yet
            diagPayload = buildDiagReport(diagPhase, curWorld, net)
            diagSentMenu = true
            diagState = "CONNECTING"
            diagConnectAt = now
            ipc.joinRoomId(ipc.DIAG_ROOM_ID, "Diag_" .. (prof.oid or "0"), "diag_" .. (prof.oid or "0"))
        else
            diagPayload = buildDiagReport(diagPhase, curWorld, net)
            if diagPhase == "boot" then diagSentBoot = true else diagSentMenu = true end
            diagState = "DONE"
        end
    elseif diagState == "CONNECTING" then
        if net.status == "IN" and net.roomId == ipc.DIAG_ROOM_ID then
            ipc.sendEvent(diagPayload)
            diagState = "SENT"
            diagConnectAt = now
        elseif (now - diagConnectAt) > 6.5 then
            if net.roomId == ipc.DIAG_ROOM_ID then ipc.leave() end
            diagState = "DONE"
        end
    elseif diagState == "SENT" and (now - diagConnectAt) >= 0.8 then
        if net.roomId == ipc.DIAG_ROOM_ID then ipc.leave() end
        ipc.log("Diagnostic report (" .. tostring(diagPhase) .. ") uploaded & disconnected cleanly.")
        diagState = "DONE"
    end

    -- Merge UE4SS RegisterKeyBind hotkeys (deduped against WndProc!)
    if #pendingKeys > 0 then
        local seenWnd = {}
        for _, t in ipairs(net.inputs) do seenWnd[t] = true end
        for _, pk in ipairs(pendingKeys) do
            if not seenWnd[pk] then
                net.inputs[#net.inputs + 1] = pk
            end
        end
        pendingKeys = {}
    end
    lastNetState = net

    local isDiagRoom = (net.roomId == ipc.DIAG_ROOM_ID)
    local inRoom = (net.status == "IN") and (not isDiagRoom)
    local hasPlayer = (myPose ~= nil)

    -- Keep game unpaused while in multiplayer gameplay so friends stay live
    if inRoom and hasPlayer and (not ui.isOpen()) then
        puppet.keepRunning()
    end

    -- Process incoming sync events (Stage changes, Neighbor AI, Doors, Pings, Joins) — skip diag room noise!
    if #net.events > 0 and (not isDiagRoom) then
        handleSyncEvents(net.events, net.isHost)
    end

    -- Callbacks for UI actions
    local callbacks = {
        onPlayHorn = function()
            playHornSound()
        end,
        onOpenStage = function(mapName)
            clearAllPuppets()
            puppet.openStage(mapName)
        end,
        onTeleportFriend = function()
            local target = nil
            for _, entry in pairs(remotePuppets) do
                if entry.peer then target = entry.peer; break end
            end
            if not target and net.peers and #net.peers > 0 then
                target = net.peers[1]
            end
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
            if not inRoom or not myPose then return end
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
    ui.tickMenu(net, prof, callbacks)

    -- Update remote 3D friend puppets & collect overhead nameplate markers
    local markers = {}
    local seenIds = {}

    if inRoom and hasPlayer and net.peers then
        local myMapClean = curWorld:gsub("[^A-Za-z0-9_]", ""):sub(1, 18)
        for _, peer in ipairs(net.peers) do
            seenIds[peer.id] = true
            -- Spawn/update 3D puppet if friend is in the same map (or if peer hasn't sent map yet and is in-world)
            local sameMap = (peer.mapName == "" or peer.mapName == myMapClean or myMapClean:find(peer.mapName, 1, true) or peer.mapName:find(myMapClean, 1, true))
            if sameMap and (peer.x ~= 0 or peer.y ~= 0 or peer.z ~= 0) then
                local ent = remotePuppets[peer.id]
                if ent and ent.puppet and (not ent.puppet:isAlive() or ent.puppet.charId ~= peer.charId) then
                    ent.puppet:destroy()
                    ent = nil
                    remotePuppets[peer.id] = nil
                end
                if not ent then
                    local pp = puppet.createPuppet(peer.name, peer, peer.charId)
                    if pp then
                        ent = { puppet = pp, peer = peer }
                        remotePuppets[peer.id] = ent
                    end
                else
                    ent.peer = peer
                    ent.puppet:update(peer, dt)
                end

                if ent and ent.puppet and ent.puppet:isAlive() then
                    markers[#markers + 1] = {
                        pos   = ent.puppet:headPosition(),
                        label = "★ " .. peer.name,
                        color = { R = 1.0, G = 0.92, B = 0.45, A = 1.0 },
                        alwaysShow = false,
                    }
                end
            else
                -- Friend is on another Act/Menu -> remove stale puppet in this world
                if remotePuppets[peer.id] then
                    if remotePuppets[peer.id].puppet then remotePuppets[peer.id].puppet:destroy() end
                    remotePuppets[peer.id] = nil
                end
            end
        end
    end

    -- Destroy puppets of peers who left the room
    for pid, ent in pairs(remotePuppets) do
        if not seenIds[pid] or (not inRoom) then
            if ent.puppet then ent.puppet:destroy() end
            remotePuppets[pid] = nil
        end
    end

    -- Add active 3D ping markers
    local keptPings = {}
    for _, pm in ipairs(pingMarkers) do
        if now < pm.expires then
            keptPings[#keptPings + 1] = pm
            markers[#markers + 1] = pm
        end
    end
    pingMarkers = keptPings

    -- Sync Neighbor AI & Doors ONLY when at least 1 friend is connected in the room!
    if inRoom and hasPlayer and net.peers and #net.peers > 0 then
        puppet.tickWorldSync(net.isHost, dt)
    end

    -- Render Top HUD, Toasts & 3D Floating Friend Name Tags
    ui.tickHudAndTags(net, markers, prof)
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

ipc.log("BODKA Hello Neighbor Online main loop active! Press F8 or click 'BODKA ONLINE' in Main/Pause Menu.")
