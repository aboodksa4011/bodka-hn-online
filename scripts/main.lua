-- BODKA Hello Neighbor Online — Main Multiplayer Orchestrator (UE4SS Lua 5.4)
local ipc    = require("ipc")
local puppet = require("puppet")
local ui     = require("ui")

ipc.resetLog()
ipc.log("Starting BODKA Hello Neighbor Online v1.0...")

local prof = ipc.loadProfile()
ipc.log(string.format("Profile loaded: name='%s' charId=%d oid=%s", prof.name, prof.charId, prof.oid))

local remotePuppets = {} -- peerId -> { puppet, peer }
local pingMarkers   = {} -- { pos = {X,Y,Z}, label, color, expires }
local lastWorldName = ""
local lastTickTime  = os.clock()
local inFlight      = false
local lastNetState  = nil
local pendingKeys   = {}
local lastKeyAt     = {}

local function queueKey(tok)
    local now = os.clock()
    if lastKeyAt[tok] and (now - lastKeyAt[tok]) < 0.25 then return end
    lastKeyAt[tok] = now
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
bindKeySafe("INS", Key and Key.INSERT, nil, "F8", false)
bindKeySafe("Ctrl+O", Key and Key.O, ModifierKey and { ModifierKey.CONTROL }, "F8", false)
bindKeySafe("F6", Key and Key.F6, nil, "F6", true)
bindKeySafe("F7", Key and Key.F7, nil, "F7", true)
bindKeySafe("F9", Key and Key.F9, nil, "F9", true)
ipc.log("Registered hotkeys: " .. table.concat(regKeys, ", "))

local startupHornPlayed = false
local startupHornAt = os.clock() + 3.0

local function playHornSound()
    local w = puppet.getWorld(true)
    local gs = puppet.gameplayStatics()
    if not w or not gs then return false end
    local snd = puppet.loadAsset("/Game/Sounds/cutscenes/Act3/car_horn.car_horn")
        or puppet.loadAsset("/Game/Sounds/cutscenes/Act3/bicyclesb_bell.bicyclesb_bell")
    if not snd then
        ipc.log("Horn sound asset not found")
        return false
    end
    local ok, err = pcall(function()
        gs:PlaySound2D(w, snd, 1.0, 1.0, 0.0, nil, nil)
    end)
    if ok then
        ipc.log("PLAYED_HORN_SOUND OK!")
        return true
    else
        ipc.log("PlaySound2D err: " .. tostring(err))
        return false
    end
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
    local now = os.clock()
    local dt = math.min(math.max(now - lastTickTime, 0.005), 0.25)
    lastTickTime = now

    -- Detect world / level transition cleanly (close stale menus & reset caches so controls NEVER get stuck!)
    local curWorld = puppet.getWorldName()
    if curWorld ~= lastWorldName then
        ipc.log("World changed: '" .. lastWorldName .. "' -> '" .. curWorld .. "'")
        lastWorldName = curWorld
        ui.onWorldChanged()
        clearAllPuppets()
    end

    local isHost = lastNetState and lastNetState.isHost or false
    local myPose = puppet.localPose(prof.charId, isHost)
    local net = ipc.tick(ui.keyMode(), myPose)
    if not net then return end

    -- Merge UE4SS RegisterKeyBind hotkeys (deduped against WndProc within 0.25s!)
    if #pendingKeys > 0 then
        local hasF8FromWnd = false
        for _, t in ipairs(net.inputs) do
            if t == "F8" then hasF8FromWnd = true end
        end
        for _, pk in ipairs(pendingKeys) do
            if not (pk == "F8" and hasF8FromWnd) then
                net.inputs[#net.inputs + 1] = pk
            end
        end
        pendingKeys = {}
    end
    lastNetState = net

    local inRoom = (net.status == "IN")
    local hasPlayer = (myPose ~= nil)

    -- Keep game unpaused while in multiplayer gameplay so friends stay live
    if inRoom and hasPlayer and (not ui.isOpen()) then
        puppet.keepRunning()
    end

    -- Process incoming sync events (Stage changes, Neighbor AI, Doors, Pings, Joins)
    if #net.events > 0 then
        handleSyncEvents(net.events, net.isHost)
    end

    -- Play startup "tooot" audio test once right after opening the game!
    if (not startupHornPlayed) and (now >= startupHornAt) and (curWorld == "Start" or curWorld:find("Act")) then
        startupHornPlayed = true
        playHornSound()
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
            ipc.log("TICK ERR: " .. tostring(err))
        end
        inFlight = false
    end)
    return false
end)

ipc.log("BODKA Hello Neighbor Online main loop active! Press F8 or click 'BODKA ONLINE' in Main/Pause Menu.")
