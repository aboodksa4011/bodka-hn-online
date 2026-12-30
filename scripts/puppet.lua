-- BODKA Hello Neighbor Online — 3D Friend Puppets, Animations, Acts & World Sync
local ipc = require("ipc")
local M = {}

-- Verified Hello Neighbor 1 Characters & Assets
M.CHARS = {
    [0] = {
        id = 0,
        nameAr = "نيكي (الكبير - Act 3)",
        nameEn = "NICKY (ADULT)",
        mesh   = "/Game/Player/hands/player_body.player_body",
        scale  = 0.70,
        headZ  = 168.0,
        sosed  = false,
    },
    [1] = {
        id = 1,
        nameAr = "نيكي الصغير (Act 1)",
        nameEn = "KID NICKY",
        mesh   = "/Game/Player/PlayerChild/SkeletalMesh/player_kid.player_kid",
        scale  = 0.70,
        headZ  = 148.0,
        sosed  = false,
    },
    [2] = {
        id = 2,
        nameAr = "نيكي المراهق (Act 2)",
        nameEn = "TEEN NICKY",
        mesh   = "/Game/Player/PlayerChild/child_marginal/player_teen_marginal.player_teen_marginal",
        scale  = 0.76,
        headZ  = 160.0,
        sosed  = false,
    },
    [3] = {
        id = 3,
        nameAr = "الجار (Mr. Peterson)",
        nameEn = "THE NEIGHBOR",
        mesh   = "/Game/Sosed/Animations/neighbour_lowpoly.neighbour_lowpoly",
        scale  = 0.92,
        headZ  = 198.0,
        sosed  = true,
        anims  = {
            idle = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_Idle.neighbour_lowpoly_Anim_rig_Idle",
            walk = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_Walking.neighbour_lowpoly_Anim_rig_Walking",
            run  = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_RunAttack.neighbour_lowpoly_Anim_rig_RunAttack",
        }
    },
}
M.CHAR_COUNT = 4

-- Verified Hello Neighbor 1 Acts / Maps (full UE4 package paths!)
M.STAGES = {
    { id = 1, map = "/Game/Maps/Act1/Act1_Main",                  short = "Act1_Main",                  nameAr = "Act 1 — المنزل الأول",  nameEn = "ACT 1" },
    { id = 2, map = "/Game/Maps/Act1_Basement/Act1_Basement_Main",short = "Act1_Basement_Main",         nameAr = "Act 1 — القبو السري",   nameEn = "ACT 1 BASEMENT" },
    { id = 3, map = "/Game/Maps/Act2/Act2_Main",                  short = "Act2_Main",                  nameAr = "Act 2 — الهروب الكبير", nameEn = "ACT 2" },
    { id = 4, map = "/Game/Maps/Act3/Act3_Main_Level_PlayerHouse",short = "Act3_Main_Level_PlayerHouse",nameAr = "Act 3 — العودة للحي",   nameEn = "ACT 3" },
    { id = 5, map = "/Game/Maps/Act3/Finale/FinaleMain",          short = "FinaleMain",                 nameAr = "النهاية — المواجهة",    nameEn = "FINALE" },
}

local cachedAssets = {}
local cachedPC = nil
local cachedWorld = nil
local cachedPawn = nil
local cachedCamMgr = nil
local lastPCScan = -10.0

function M.invalidateCache()
    cachedPC = nil
    cachedWorld = nil
    cachedPawn = nil
    cachedCamMgr = nil
    lastPCScan = -10.0
end

local function objAddr(o)
    if not o then return 0 end
    local ok, a = pcall(function() return o:GetAddress() end)
    return (ok and a) or 0
end

-- Strict UE4SS validity check (ALWAYS used for World & PlayerController so dying worlds during OpenLevel return nil IMMEDIATELY!)
local function isStrictValid(o)
    if not o then return false end
    local okA, addr = pcall(function() return o:GetAddress() end)
    if (not okA) or (not addr) or addr == 0 then return false end
    local okV, v = pcall(function() return o:IsValid() end)
    return okV and v == true
end

-- Chunk-1 safe UObject liveness check (for newly created widgets, actors & components past 65,536 objects inside Act1/2/3!)
local function isValidObj(o)
    if not o then return false end
    local okA, addr = pcall(function() return o:GetAddress() end)
    if (not okA) or (not addr) or addr == 0 then return false end
    local okV, v = pcall(function() return o:IsValid() end)
    if okV and v == true then return true end
    local okF, fn = pcall(function() return o:GetFullName() end)
    return (okF and type(fn) == "string" and #fn > 0 and fn ~= "None")
end

M.isObj = isValidObj
M.isStrict = isStrictValid
M.objAddr = objAddr

function M.loadAsset(path)
    if not path or path == "" then return nil end
    local obj = cachedAssets[path]
    if isValidObj(obj) then return obj end
    obj = StaticFindObject(path)
    if not isValidObj(obj) then
        local ok, loaded = pcall(LoadAsset, path)
        if ok and isValidObj(loaded) then
            obj = loaded
        else
            obj = StaticFindObject(path)
        end
    end
    if isValidObj(obj) then
        cachedAssets[path] = obj
        return obj
    end
    return nil
end

function M.gameplayStatics()
    return M.loadAsset("/Script/Engine.Default__GameplayStatics")
end

-- Zero-overhead cached PlayerController (strict IsValid so dying worlds during OpenLevel are NEVER touched!)
function M.getPlayerController(forceNow)
    if isStrictValid(cachedPC) then
        local ok, pl = pcall(function() return cachedPC.Player end)
        if ok and isStrictValid(pl) then
            return cachedPC
        end
    end
    local now = os.clock()
    if (not forceNow) and (now - lastPCScan < 0.45) then return nil end
    lastPCScan = now
    cachedPC = nil
    cachedWorld = nil
    cachedPawn = nil
    cachedCamMgr = nil
    local pcs = FindAllOf("PlayerController")
    if not pcs then return nil end
    for _, pc in ipairs(pcs) do
        if isStrictValid(pc) then
            local ok, pl = pcall(function() return pc.Player end)
            if ok and isStrictValid(pl) then
                cachedPC = pc
                return pc
            end
        end
    end
    return nil
end

function M.getWorld(forceNow)
    if isStrictValid(cachedWorld) then return cachedWorld end
    local pc = M.getPlayerController(forceNow)
    if not pc then return nil end
    local ok, w = pcall(function() return pc:GetWorld() end)
    if ok and isStrictValid(w) then
        cachedWorld = w
        return w
    end
    return nil
end

local lastWorldCheck = 0
local lastKnownWorldName = "Menu"
function M.getWorldName()
    local now = os.clock()
    if isStrictValid(cachedWorld) and (now - lastWorldCheck < 0.4) then
        return lastKnownWorldName
    end
    lastWorldCheck = now
    local pc = M.getPlayerController()
    if not pc then
        cachedWorld = nil
        lastKnownWorldName = "Menu"
        return "Menu"
    end
    local ok, w = pcall(function() return pc:GetWorld() end)
    if not ok or not isStrictValid(w) then
        cachedWorld = nil
        lastKnownWorldName = "Menu"
        return "Menu"
    end
    cachedWorld = w
    local okN, fn = pcall(function() return w:GetFName():ToString() end)
    if okN and fn and fn ~= "" then
        lastKnownWorldName = fn
        return fn
    end
    return lastKnownWorldName
end

function M.localPlayer()
    local w = M.getWorld()
    if not w then cachedPawn = nil; return nil end
    if isValidObj(cachedPawn) then return cachedPawn end
    local pc = M.getPlayerController()
    if not pc then return nil end
    local ok, pawn = pcall(function() return pc.Pawn end)
    if not ok or not isValidObj(pawn) then return nil end
    local ok2, nm = pcall(function() return pawn:GetFullName() end)
    if ok2 and nm and (nm:find("Human") or nm:find("Player")) then
        cachedPawn = pawn
        return pawn
    end
    return nil
end

function M.camera()
    local w = M.getWorld()
    if not w then cachedCamMgr = nil; return nil end
    if not isValidObj(cachedCamMgr) then
        local pc = M.getPlayerController()
        if not pc then return nil end
        local ok, cm = pcall(function() return pc.PlayerCameraManager end)
        if not ok or not isValidObj(cm) then return nil end
        cachedCamMgr = cm
    end
    local okL, loc = pcall(function() return cachedCamMgr:GetCameraLocation() end)
    local okR, rot = pcall(function() return cachedCamMgr:GetCameraRotation() end)
    if okL and okR and loc and rot then
        return loc, rot
    end
    cachedCamMgr = nil
    return nil
end

function M.localPose(charId, isHost)
    local p = M.localPlayer()
    if not p then return nil end
    local okL, loc = pcall(function() return p:K2_GetActorLocation() end)
    local okR, rot = pcall(function() return p:K2_GetActorRotation() end)
    if not okL or not okR or not loc or not rot then return nil end

    local half = 88.0
    pcall(function()
        local cap = p.CapsuleComponent
        if isValidObj(cap) then
            local h = cap:GetScaledCapsuleHalfHeight()
            if h and h > 10 then half = h end
        end
    end)

    local bx, by = 0.0, 0.0
    local crouch, jump = false, false
    local spd = 0.0

    pcall(function()
        local vel = p:GetVelocity()
        if vel then
            spd = math.sqrt((vel.X or 0)^2 + (vel.Y or 0)^2)
            local yr = math.rad(rot.Yaw or 0)
            local fx, fy = math.cos(yr), math.sin(yr)
            local rx, ry = -fy, fx
            bx = (vel.X or 0) * rx + (vel.Y or 0) * ry
            by = (vel.X or 0) * fx + (vel.Y or 0) * fy
            if math.abs(vel.Z or 0) > 65.0 then jump = true end
        end
    end)

    pcall(function()
        local mesh = p.Mesh
        if isValidObj(mesh) then
            local anim = mesh.AnimScriptInstance
            if isValidObj(anim) then
                local okFR, fr = pcall(function() return anim.ForwardRight end)
                if okFR and fr and fr.X and fr.Y then
                    bx = fr.X
                    by = fr.Y
                end
                local okC, cr = pcall(function() return anim.IsCrouch end)
                if okC and cr ~= nil then crouch = (cr == true or cr == 1) end
                local okJ, jp = pcall(function() return anim.IsJump end)
                if okJ and jp ~= nil then jump = (jp == true or jp == 1) end
            end
        end
    end)

    local fl = 1
    if crouch then fl = fl + 2 end
    if jump   then fl = fl + 4 end
    if isHost then fl = fl + 8 end

    local wname = M.getWorldName():gsub("[^A-Za-z0-9_]", "")
    if #wname > 18 then wname = wname:sub(1, 18) end

    return {
        x    = loc.X or 0,
        y    = loc.Y or 0,
        z    = (loc.Z or 0) - half,
        yaw  = rot.Yaw or 0,
        bx   = bx,
        by   = by,
        spd  = spd,
        crouch = crouch,
        jump   = jump,
        fl   = fl,
        vtag = string.format("hn:c%d:m%s", charId or 0, wname),
    }
end

-- Unpause world during multiplayer so you don't freeze locally while friends move
function M.keepRunning()
    local gs = M.gameplayStatics()
    local w = M.getWorld()
    if not gs or not w then return end
    pcall(function()
        if gs:IsGamePaused(w) then
            gs:SetGamePaused(w, false)
        end
    end)
end

-- Open a Hello Neighbor Act cleanly
function M.openStage(mapName)
    local gs = M.gameplayStatics()
    local w = M.getWorld(true)
    if not gs or not w or not mapName or mapName == "" then return false end
    ipc.log("Opening stage: " .. mapName)
    local ok, err = pcall(function()
        gs:OpenLevel(w, FName(mapName), true, "")
    end)
    M.invalidateCache()
    if not ok then
        ipc.log("OpenLevel failed: " .. tostring(err))
        return false
    end
    return true
end

-- Teleport local player safely right beside a friend
function M.teleportToFriend(peer)
    local p = M.localPlayer()
    if not p or not peer then return false end
    local rad = math.rad(peer.yaw or 0)
    local tx = (peer.x or 0) - math.cos(rad) * 110.0
    local ty = (peer.y or 0) - math.sin(rad) * 110.0
    local tz = (peer.z or 0) + 105.0
    local ok = pcall(function()
        local hit = {}
        p:K2_SetActorLocation({ X = tx, Y = ty, Z = tz }, false, hit, true)
    end)
    return ok
end

-- Spawn a SkeletalMeshActor safely in the current world (Chunk-1 safe!)
local function spawnSkeletalActor(x, y, z)
    local w = M.getWorld(true)
    local cls = StaticFindObject("/Script/Engine.SkeletalMeshActor")
    if not isValidObj(w) or not isValidObj(cls) then return nil end

    -- Primary: UWorld:SpawnActor (verified working in both Start AND Act1/2/3!)
    local ok2, a2 = pcall(function()
        return w:SpawnActor(cls, { X = x, Y = y, Z = z }, { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 })
    end)
    if ok2 and isValidObj(a2) then
        pcall(function()
            if isValidObj(a2.SkeletalMeshComponent) then
                a2.SkeletalMeshComponent.Mobility = 2
            end
        end)
        return a2
    end

    -- Fallback: GameplayStatics:BeginDeferredActorSpawnFromClass
    local actor = nil
    local ok = pcall(function()
        local gs = M.gameplayStatics()
        local tf = {
            Rotation    = { X = 0.0, Y = 0.0, Z = 0.0, W = 1.0 },
            Translation = { X = x, Y = y, Z = z },
            Scale3D     = { X = 1.0, Y = 1.0, Z = 1.0 },
        }
        actor = gs:BeginDeferredActorSpawnFromClass(w, cls, tf, 1, nil)
        if isValidObj(actor) then
            local comp = actor.SkeletalMeshComponent
            if isValidObj(comp) then
                pcall(function() comp.Mobility = 2 end)
            end
            gs:FinishSpawningActor(actor, tf)
        end
    end)
    if ok and isValidObj(actor) then
        return actor
    end
    return nil
end

-- ============================================================================
-- 3D REMOTE PUPPET CLASS
-- ============================================================================
local Puppet = {}
Puppet.__index = Puppet

function M.createPuppet(name, pose, charId)
    local cid = (charId and M.CHARS[charId]) and charId or 0
    local cfg = M.CHARS[cid]
    local meshAsset = M.loadAsset(cfg.mesh)
    if not meshAsset then
        ipc.log("Puppet failed: could not load mesh " .. tostring(cfg.mesh))
        return nil
    end

    local body = spawnSkeletalActor(pose.x or 0, pose.y or 0, pose.z or 0)
    if not body then
        ipc.log("Puppet failed: could not spawn SkeletalMeshActor")
        return nil
    end

    local comp = nil
    pcall(function() comp = body.SkeletalMeshComponent end)
    if not isValidObj(comp) then
        pcall(function() body:K2_DestroyActor() end)
        return nil
    end

    pcall(function()
        comp:SetSkeletalMesh(meshAsset, true)
        body:SetActorEnableCollision(false)
        body:SetActorScale3D({ X = cfg.scale, Y = cfg.scale, Z = cfg.scale })
        comp:SetVisibility(true, true)
    end)

    local self = setmetatable({
        name      = name or "Friend",
        charId    = cid,
        cfg       = cfg,
        body      = body,
        comp      = comp,
        worldAddr = objAddr(M.getWorld()),
        destroyed = false,
        x         = pose.x or 0,
        y         = pose.y or 0,
        z         = pose.z or 0,
        yaw       = pose.yaw or 0,
        bx        = pose.bx or 0,
        by        = pose.by or 0,
        speed     = 0.0,
        crouch    = pose.crouch or false,
        jump      = pose.jump or false,
        animPath  = "",
    }, Puppet)

    self:update(pose, 1.0)
    ipc.log(string.format("Spawned 3D puppet '%s' (%s)", self.name, cfg.nameEn))
    return self
end

function Puppet:isAlive()
    if self.destroyed or (not self.body) then return false end
    local w = M.getWorld()
    if (not w) or self.worldAddr ~= objAddr(w) then return false end
    return isValidObj(self.body) and isValidObj(self.comp)
end

function Puppet:headPosition()
    local hz = self.cfg.headZ or 165.0
    if self.crouch then hz = hz * 0.68 end
    return { X = self.x, Y = self.y, Z = self.z + hz }
end

function Puppet:update(to, dt)
    if not self:isAlive() then return end
    dt = math.min(math.max(dt or 0.033, 0.001), 0.25)
    local k = 1.0 - math.exp(-dt * 15.0)
    local dx = (to.x or self.x) - self.x
    local dy = (to.y or self.y) - self.y
    local dz = (to.z or self.z) - self.z
    local far = (math.abs(dx) > 500.0 or math.abs(dy) > 500.0 or math.abs(dz) > 500.0)
    local alpha = far and 1.0 or k

    local oldX, oldY = self.x, self.y
    self.x = self.x + dx * alpha
    self.y = self.y + dy * alpha
    self.z = self.z + dz * alpha
    self.bx = self.bx + ((to.bx or 0) - self.bx) * alpha
    self.by = self.by + ((to.by or 0) - self.by) * alpha

    local dyaw = (((to.yaw or self.yaw) - self.yaw + 180.0) % 360.0) - 180.0
    self.yaw = self.yaw + dyaw * alpha

    if not far and dt > 0.001 then
        local v = math.sqrt((self.x - oldX)^2 + (self.y - oldY)^2) / dt
        self.speed = self.speed + (v - self.speed) * (1.0 - math.exp(-dt * 6.0))
    else
        self.speed = to.spd or 0
    end

    self.crouch = to.crouch or false
    self.jump   = to.jump or false

    -- Pick best Hello Neighbor animation for current state
    local wantAnim
    if self.cfg.sosed then
        local sp = math.max(self.speed, to.spd or 0)
        if sp < 35.0 then
            wantAnim = self.cfg.anims.idle
        elseif sp < 260.0 then
            wantAnim = self.cfg.anims.walk
        else
            wantAnim = self.cfg.anims.run
        end
    else
        if self.jump then
            wantAnim = "/Game/Player/hands/player_body_Anim_rig_jump_cycle.player_body_Anim_rig_jump_cycle"
        elseif self.crouch then
            wantAnim = "/Game/Player/CrouchBlendSpace.CrouchBlendSpace"
        else
            wantAnim = "/Game/Player/MovementBlendSpace.MovementBlendSpace"
        end
    end

    if wantAnim ~= self.animPath then
        self.animPath = wantAnim
        local animAsset = M.loadAsset(wantAnim)
        if animAsset then
            pcall(function()
                self.comp:PlayAnimation(animAsset, true)
            end)
        end
    end

    if not self.cfg.sosed and not self.jump then
        pcall(function()
            local inst = self.comp.AnimScriptInstance
            if isValidObj(inst) then
                inst:SetBlendSpaceInput({ X = self.bx, Y = self.by, Z = 0.0 })
            end
        end)
    end

    -- Place actor smoothly (character meshes face -90 deg off actor yaw in Hello Neighbor)
    pcall(function()
        local hit = {}
        self.body:K2_SetActorLocationAndRotation(
            { X = self.x, Y = self.y, Z = self.z },
            { Pitch = 0.0, Yaw = self.yaw - 90.0, Roll = 0.0 },
            false, hit, true
        )
    end)
end

function Puppet:destroy()
    self.destroyed = true
    if self.body then
        local w = M.getWorld()
        if w and self.worldAddr == objAddr(w) and isValidObj(self.body) then
            pcall(function() self.body:K2_DestroyActor() end)
        end
    end
    self.body = nil
    self.comp = nil
end

-- ============================================================================
-- WORLD SYNC: NEIGHBOR AI (HOST -> GUESTS) & NEARBY DOORS (100% CACHED, ZERO LAG!)
-- ============================================================================
local lastNeighborSend = 0
local lastSosedScan = -10.0
local cachedSosed = nil
local lastDoorScan = 0
local doorsIndexed = false
local doorCache = {} -- actorName -> { obj, lastYaw, quietUntil }
local neighborTarget = nil -- { x, y, z, yaw, t }

function M.resetWorldSync()
    doorCache = {}
    doorsIndexed = false
    cachedSosed = nil
    lastSosedScan = -10.0
    neighborTarget = nil
    M.invalidateCache()
end

local function getCachedSosed()
    if isValidObj(cachedSosed) then return cachedSosed end
    local now = os.clock()
    if now - lastSosedScan < 3.0 then return nil end
    lastSosedScan = now
    cachedSosed = nil
    pcall(function()
        local soseds = FindAllOf("BP_Sosed_C")
        if soseds and #soseds > 0 and isValidObj(soseds[1]) then
            cachedSosed = soseds[1]
        end
    end)
    return cachedSosed
end

function M.onNeighborSync(x, y, z, yaw)
    neighborTarget = { x = x, y = y, z = z, yaw = yaw, t = os.clock() }
end

function M.onDoorSync(nameKey, yaw)
    local entry = doorCache[nameKey]
    if not entry or not isValidObj(entry.obj) then return end
    pcall(function()
        local rot = entry.obj:K2_GetActorRotation()
        entry.obj:K2_SetActorRotation({ Pitch = rot.Pitch or 0, Yaw = yaw, Roll = rot.Roll or 0 }, true)
        entry.lastYaw = yaw
        entry.quietUntil = os.clock() + 1.2
    end)
end

function M.tickWorldSync(isHost, dt)
    local now = os.clock()

    -- 1. Neighbor sync using cached pointer (ZERO FindAllOf per frame!)
    if isHost then
        if now - lastNeighborSend >= 0.16 then
            lastNeighborSend = now
            local s = getCachedSosed()
            if s then
                pcall(function()
                    local loc = s:K2_GetActorLocation()
                    local rot = s:K2_GetActorRotation()
                    if loc and rot then
                        ipc.sendEvent(string.format("NGH:%.1f:%.1f:%.1f:%.1f", loc.X, loc.Y, loc.Z, rot.Yaw))
                    end
                end)
            end
        end
    elseif neighborTarget and (now - neighborTarget.t) < 2.0 then
        local s = getCachedSosed()
        if s then
            pcall(function()
                local loc = s:K2_GetActorLocation()
                local rot = s:K2_GetActorRotation()
                if loc and rot then
                    local k = 1.0 - math.exp(-(dt or 0.033) * 10.0)
                    local dist = math.sqrt((neighborTarget.x - loc.X)^2 + (neighborTarget.y - loc.Y)^2)
                    if dist > 45.0 then
                        local a = (dist > 600.0) and 1.0 or k
                        local nx = loc.X + (neighborTarget.x - loc.X) * a
                        local ny = loc.Y + (neighborTarget.y - loc.Y) * a
                        local nz = loc.Z + (neighborTarget.z - loc.Z) * a
                        local dy = (((neighborTarget.yaw - rot.Yaw + 180.0) % 360.0) - 180.0)
                        local hit = {}
                        s:K2_SetActorLocationAndRotation(
                            { X = nx, Y = ny, Z = nz },
                            { Pitch = 0.0, Yaw = rot.Yaw + dy * a, Roll = 0.0 },
                            false, hit, true
                        )
                    end
                end
            end)
        end
    end

    -- 2. Nearby door sync: index Door actors ONCE per map, then poll cached doors every 0.6s!
    if now - lastDoorScan >= 0.60 then
        lastDoorScan = now
        local lp = M.localPlayer()
        if not lp then return end
        local okP, ploc = pcall(function() return lp:K2_GetActorLocation() end)
        if not okP or not ploc then return end

        if not doorsIndexed then
            doorsIndexed = true
            pcall(function()
                local doors = FindAllOf("Door")
                if not doors then return end
                for _, d in ipairs(doors) do
                    if isValidObj(d) then
                        local okN, fname = pcall(function() return d:GetFName():ToString() end)
                        local okR, drot = pcall(function() return d:K2_GetActorRotation() end)
                        if okN and okR and fname and drot then
                            doorCache[fname:gsub("[:|;,]", "")] = { obj = d, lastYaw = drot.Yaw or 0, quietUntil = 0 }
                        end
                    end
                end
            end)
            return
        end

        for key, ent in pairs(doorCache) do
            if isValidObj(ent.obj) and now > ent.quietUntil then
                pcall(function()
                    local dloc = ent.obj:K2_GetActorLocation()
                    if dloc then
                        local distSq = (dloc.X - ploc.X)^2 + (dloc.Y - ploc.Y)^2 + (dloc.Z - ploc.Z)^2
                        if distSq < (450.0 * 450.0) then
                            local drot = ent.obj:K2_GetActorRotation()
                            if drot then
                                local diff = math.abs((((drot.Yaw or 0) - ent.lastYaw + 180.0) % 360.0) - 180.0)
                                if diff > 14.0 then
                                    ent.lastYaw = drot.Yaw or 0
                                    ipc.sendEvent(string.format("DOOR:%s:%.1f", key, ent.lastYaw))
                                end
                            end
                        end
                    end
                end)
            end
        end
    end
end

return M
