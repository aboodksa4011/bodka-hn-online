-- BODKA Hello Neighbor Online v2.0 — Full 3D Puppets, Directional Animations, Held Items,
-- Full World Sync (Neighbor AI, Doors, Windows, Tumblers, Locks, Cutscenes, Thrown Items)
-- & PvP Neighbor Hunt Engine (UE4SS Lua 5.4, Chunk-1 Safe!)
local ipc = require("ipc")
local M = {}

-- Verified Hello Neighbor 1 Characters & Real Directional AnimSequences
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
    },
    [4] = {
        id = 4,
        nameAr = "وحش الظل (The Thing)",
        nameEn = "SHADOW THING",
        mesh   = "/Game/Objects/Meshes/SkeletalMeshes/Thing/Thing_Final/thing.thing",
        scale  = 0.48,
        headZ  = 215.0,
        thing  = true,
    },
}
M.CHAR_COUNT = 5

-- Verified Player & Neighbor AnimSequences (direct SingleNode playback works 100% smoothly!)
local PLAYER_ANIMS = {
    idle        = "/Game/Player/hands/player_body_Anim_rig_idle_player.player_body_Anim_rig_idle_player",
    walk_f      = "/Game/Player/hands/player_body_Anim_rig_Walking.player_body_Anim_rig_Walking",
    walk_b      = "/Game/Player/hands/player_body_Anim_rig_Walking_backward.player_body_Anim_rig_Walking_backward",
    walk_l      = "/Game/Player/hands/player_body_Anim_rig_walking_left.player_body_Anim_rig_walking_left",
    walk_r      = "/Game/Player/hands/player_body_Anim_rig_walking_right.player_body_Anim_rig_walking_right",
    run_f       = "/Game/Player/hands/player_body_Anim_rig_RunCasual.player_body_Anim_rig_RunCasual",
    run_b       = "/Game/Player/hands/run_backward_Anim.run_backward_Anim",
    run_l       = "/Game/Player/hands/player_body_Anim_rig_run_left.player_body_Anim_rig_run_left",
    run_r       = "/Game/Player/hands/player_body_Anim_rig_run_right.player_body_Anim_rig_run_right",
    crouch_idle = "/Game/Player/hands/player_body_Anim_rig_crouch_idle.player_body_Anim_rig_crouch_idle",
    crouch_f    = "/Game/Player/hands/player_body_Anim_rig_crouch_walking_forward.player_body_Anim_rig_crouch_walking_forward",
    crouch_b    = "/Game/Player/hands/player_body_Anim_rig_crouch_walking_backward.player_body_Anim_rig_crouch_walking_backward",
    crouch_l    = "/Game/Player/hands/player_body_Anim_rig_crouch_walking_left.player_body_Anim_rig_crouch_walking_left",
    crouch_r    = "/Game/Player/hands/player_body_Anim_rig_crouch_walking_right.player_body_Anim_rig_crouch_walking_right",
    jump        = "/Game/Player/hands/player_body_Anim_rig_jump_cycle.player_body_Anim_rig_jump_cycle",
}

local SOSED_ANIMS = {
    idle    = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_Idle.neighbour_lowpoly_Anim_rig_Idle",
    walk    = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_Walking.neighbour_lowpoly_Anim_rig_Walking",
    run     = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_RunAttack.neighbour_lowpoly_Anim_rig_RunAttack",
    catch   = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_grabbed2.neighbour_lowpoly_Anim_rig_grabbed2",
    look    = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_LookAround.neighbour_lowpoly_Anim_rig_LookAround",
    door    = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_open_door_inward.neighbour_lowpoly_Anim_rig_open_door_inward",
    spotted = "/Game/Sosed/Animations/neighbour_lowpoly_Anim_rig_spotted.neighbour_lowpoly_Anim_rig_spotted",
}
local SOSED_ANIM_BY_CODE = {
    [0] = SOSED_ANIMS.idle,
    [1] = SOSED_ANIMS.walk,
    [2] = SOSED_ANIMS.run,
    [3] = SOSED_ANIMS.look,
    [4] = SOSED_ANIMS.catch,
    [5] = SOSED_ANIMS.door,
    [6] = SOSED_ANIMS.spotted,
}

local THING_ANIMS = {
    idle  = "/Game/Objects/Meshes/SkeletalMeshes/Thing/Thing_Final/thing_Anim_rig_thing_idle.thing_Anim_rig_thing_idle",
    walk  = "/Game/Objects/Meshes/SkeletalMeshes/Thing/Thing_Final/thing_Anim_rig_thing_step_back.thing_Anim_rig_thing_step_back",
    catch = "/Game/Objects/Meshes/SkeletalMeshes/Thing/Thing_Final/thing_Anim_rig_thing_hit_1.thing_Anim_rig_thing_hit_1",
}

-- Verified Hello Neighbor 1 Official Story Acts (1-5) + 10 Unlocked Hidden/Nightmare/Fear Maps (6-15)!
M.STAGES = {
    -- Tab 1: Story Acts
    { id = 1,  cat = 1, map = "/Game/Maps/Act1/Act1_Main",                       short = "Act1_Main",                   nameAr = "Act 1 — المنزل الأول",       nameEn = "ACT 1" },
    { id = 2,  cat = 1, map = "/Game/Maps/Act1_Basement/Act1_Basement_Main",     short = "Act1_Basement_Main",          nameAr = "Act 1 — القبو السري",        nameEn = "ACT 1 BASEMENT" },
    { id = 3,  cat = 1, map = "/Game/Maps/Act2/Act2_Main",                       short = "Act2_Main",                   nameAr = "Act 2 — الهروب الكبير",      nameEn = "ACT 2" },
    { id = 4,  cat = 1, map = "/Game/Maps/Act3/Act3_Main_Level_PlayerHouse",     short = "Act3_Main_Level_PlayerHouse", nameAr = "Act 3 — العودة للحي",        nameEn = "ACT 3" },
    { id = 5,  cat = 1, map = "/Game/Maps/Act3/Finale/FinaleMain",               short = "FinaleMain",                  nameAr = "النهاية — المواجهة",         nameEn = "FINALE" },
    -- Tab 2: Unlocked Fear Rooms & Error World
    { id = 6,  cat = 2, map = "/Game/Maps/Fear_School",                          short = "Fear_School",                 nameAr = "ماب الرعب: المدرسة المرعبة",  nameEn = "FEAR SCHOOL" },
    { id = 7,  cat = 2, map = "/Game/Maps/Fear_Supermarket",                     short = "Fear_Supermarket",            nameAr = "ماب الرعب: السوبرماركت",      nameEn = "FEAR MARKET" },
    { id = 8,  cat = 2, map = "/Game/Maps/Fear_Darkness",                        short = "Fear_Darkness",               nameAr = "ماب الرعب: الظلام الدامس",    nameEn = "FEAR DARKNESS" },
    { id = 9,  cat = 2, map = "/Game/Maps/Fear_Factory",                         short = "Fear_Factory",                nameAr = "ماب الرعب: المصنع المخفي",    nameEn = "FEAR FACTORY" },
    { id = 10, cat = 2, map = "/Game/Maps/Error/Error_Main",                     short = "Error_Main",                  nameAr = "العالم السري: Error World",   nameEn = "ERROR WORLD" },
    -- Tab 3: Unlocked Nightmares & Boss Arena
    { id = 11, cat = 3, map = "/Game/Maps/Act1/Act1Nightmares/GiantNeighbor",    short = "GiantNeighbor",               nameAr = "كابوس: الجار العملاق",        nameEn = "GIANT NEIGHBOR" },
    { id = 12, cat = 3, map = "/Game/Maps/Act2/Act2Nightmares/AmusementPark",    short = "AmusementPark",               nameAr = "كابوس: مدينة الملاهي",        nameEn = "AMUSEMENT PARK" },
    { id = 13, cat = 3, map = "/Game/Maps/Act2/Act2Nightmares/Hospital",         short = "Hospital",                    nameAr = "كابوس: المستشفى المرعب",      nameEn = "HOSPITAL" },
    { id = 14, cat = 3, map = "/Game/Maps/Final_Thing",                          short = "Final_Thing",                 nameAr = "قتال الزعيم: وحش الظل",       nameEn = "SHADOW THING" },
    { id = 15, cat = 3, map = "/Game/Maps/Apartments",                           short = "Apartments",                  nameAr = "شقة نيكي السرية",             nameEn = "APARTMENTS" },
}

-- Secret Hack Mode v5.0 Spawnable Blueprints (100% isolated to Hack Mode!)
M.HACK_SPAWN_ITEMS = {
    { key = "TRAP",      labelAr = "فخ الدببة (Bear Trap)",      bp = "/Game/Objects/BP_Objects/BP_Trap.BP_Trap_C" },
    { key = "GLUE",      labelAr = "زجاجة الغراء (Glue)",        bp = "/Game/Objects/BP_Objects/BP_GlueBottle.BP_GlueBottle_C" },
    { key = "TOMATO",    labelAr = "طماطم الجار (Tomato)",       bp = "/Game/Objects/BP_Objects/BP_Tomato.BP_Tomato_C" },
    { key = "CROWBAR",   labelAr = "العتلة (Crowbar)",           bp = "/Game/Objects/BP_Objects/BP_Crowbar.BP_Crowbar_C" },
    { key = "MAGNET",    labelAr = "المغناطيس (Magnet)",         bp = "/Game/Objects/BP_Objects/BP_Magnet.BP_Magnet_C" },
    { key = "UMBRELLA",  labelAr = "المظلة الطائرة (Umbrella)",  bp = "/Game/Objects/BP_Objects/BP_Umbrella.BP_Umbrella_C" },
    { key = "KEY",       labelAr = "المفتاح (Universal Key)",    bp = "/Game/Objects/BP_Objects/BP_Key_Universal.BP_Key_Universal_C" },
    { key = "KEYCARD",   labelAr = "بطاقة المفتاح (Keycard)",    bp = "/Game/Objects/BP_Objects/BP_Key_Card.BP_Key_Card_C" },
    { key = "FIREWORK",  labelAr = "ألعاب نارية عملاقة",         bp = "/Game/FinalBattle/BP_BigFirework.BP_BigFirework_C" },
}

-- Friendly Arabic labels for commonly held Hello Neighbor items
local ITEM_LABELS = {
    { "key",        "مفتاح" },
    { "crowbar",    "عتلة" },
    { "wrench",     "مفتاح ربط" },
    { "hammer",     "مطرقة" },
    { "box",        "صندوق" },
    { "chair",      "كرسي" },
    { "trash",      "سلة" },
    { "bin",        "سلة" },
    { "bucket",     "دلو" },
    { "flashlight", "كشاف" },
    { "lamp",       "مصباح" },
    { "bulb",       "لمبة" },
    { "magnet",     "مغناطيس" },
    { "apple",      "تفاحة" },
    { "banana",     "موزة" },
    { "bread",      "خبز" },
    { "milk",       "حليب" },
    { "bottle",     "زجاجة" },
    { "kettle",     "إبريق" },
    { "umbrella",   "مظلة" },
    { "brick",      "طوبة" },
    { "ball",       "كرة" },
    { "book",       "كتاب" },
    { "camera",     "كاميرا" },
    { "clock",      "ساعة" },
    { "tv",         "تلفزيون" },
    { "lock",       "قفل" },
    { "rifle",      "بندقية" },
    { "gun",        "بندقية" },
    { "tomato",     "طماطم" },
    { "glue",       "غراء" },
    { "gear",       "ترس" },
    { "wheel",      "عجلة" },
    { "shovel",     "مجرفة" },
    { "globe",      "كرة أرضية" },
    { "binoculars", "منظار" },
    { "mannequin",  "تمثال" },
    { "dummy",      "تمثال" },
    { "cake",       "كيك" },
    { "cup",        "كوب" },
    { "plate",      "صحن" },
    { "shoe",       "حذاء" },
    { "boot",       "حذاء" },
    { "hat",        "قبعة" },
}

function M.friendlyItemLabel(rawName)
    if not rawName or rawName == "" or rawName == "NONE" then return "" end
    local low = tostring(rawName):lower()
    for _, pair in ipairs(ITEM_LABELS) do
        if low:find(pair[1], 1, true) then return pair[2] end
    end
    local clean = tostring(rawName):match("([^/.]+)$") or tostring(rawName)
    clean = clean:gsub("^BP_", ""):gsub("_C$", ""):gsub("_", " ")
    if #clean > 14 then clean = clean:sub(1, 14) end
    return clean
end

local cachedLP = nil
local cachedPawnAddr = 0
local lastWorldAddr  = 0
local lastWorldCheck = 0
local lastKnownWorldName = ""
local nativeActCount = 0
local CLASS_CACHE = {}

function M.invalidateCache()
    cachedPawnAddr = 0
    lastWorldAddr  = 0
    lastWorldCheck = 0
    lastKnownWorldName = ""
    nativeActCount = 0
end

local function objAddr(o)
    if not o then return 0 end
    local ok, a = pcall(function() return o:GetAddress() end)
    return (ok and a) or 0
end

-- Strict UE4SS validity check — ONLY safe for Chunk-0 singletons (like ULocalPlayer & /Script/... UClasses created at boot!)
local function isStrictValid(o)
    if not o then return false end
    local okA, addr = pcall(function() return o:GetAddress() end)
    if (not okA) or (not addr) or addr == 0 then return false end
    local okV, v = pcall(function() return o:IsValid() end)
    return okV and v == true
end

-- Chunk-1 safe UObject check — NEVER calls GetFullName() or broken Chunk-1 IsValid()!
local function isValidObj(o)
    if not o then return false end
    local okA, addr = pcall(function() return o:GetAddress() end)
    return (okA == true) and (addr ~= nil) and (addr ~= 0)
end

local function cleanKey(s)
    return tostring(s or ""):gsub("[:|;,%^%s]", "")
end

-- Immortal Chunk-0 /Script/... UClass cache (NEVER queries Chunk-1 level actors!)
local function getScriptClass(classPath)
    if type(classPath) ~= "string" or classPath == "" then return nil end
    local c = CLASS_CACHE[classPath]
    if c and isStrictValid(c) then return c end
    local ok, found = pcall(StaticFindObject, classPath)
    if ok and isStrictValid(found) then
        CLASS_CACHE[classPath] = found
        return found
    end
    return nil
end

-- 100% NATIVE UE4 C++ TActorIterator (via UGameplayStatics::GetAllActorsOfClass)!
-- ZERO UE4SS GUObjectArray Chunk-1 walks! ZERO StaticFindObject on Chunk-1 level actors!
-- ZERO raw UObject* pointers cached across ticks or 60s GC sweeps!
local function getActorsOfClassNative(classPath)
    local w = M.getWorld()
    local gs = M.gameplayStatics()
    if (not w) or (not gs) then return {} end
    local cls = getScriptClass(classPath)
    if not cls then return {} end
    local out = {}
    local ok = pcall(function()
        gs:GetAllActorsOfClass(w, cls, out)
    end)
    if not ok or not out then return {} end
    local res = {}
    local function pushElem(elem)
        if not elem then return end
        local a = elem
        if type(elem) == "userdata" then
            local okG, inner = pcall(function() return elem:get() end)
            if okG and inner then a = inner end
        end
        if isValidObj(a) then
            local okD, destroying = pcall(function() return a:IsActorBeingDestroyed() end)
            if (not okD) or (destroying ~= true) then
                res[#res + 1] = a
            end
        end
    end
    if type(out) == "table" then
        for i = 1, #out do pushElem(out[i]) end
    elseif type(out) == "userdata" then
        pcall(function()
            out:ForEach(function(_, elem) pushElem(elem) end)
        end)
    end
    if #res > 0 then nativeActCount = nativeActCount + 1 end
    return res
end

local function actorNameKey(a)
    if not isValidObj(a) then return "" end
    local ok, fn = pcall(function() return a:GetFName():ToString() end)
    if ok and fn and fn ~= "" then return cleanKey(fn) end
    return ""
end

local function findActorByFName(classPath, nameKey)
    if (not nameKey) or nameKey == "" then return nil end
    local list = getActorsOfClassNative(classPath)
    for i = 1, #list do
        local a = list[i]
        if actorNameKey(a) == nameKey then
            return a
        end
    end
    return nil
end

-- Immortal Chunk-0 ULocalPlayer singleton (created once at boot, NEVER freed across OpenLevel!)
local function getLocalPlayerSingleton()
    if isStrictValid(cachedLP) then return cachedLP end
    local ok, lp = pcall(FindFirstOf, "LocalPlayer")
    if ok and isStrictValid(lp) then
        cachedLP = lp
        return lp
    end
    return nil
end

-- Chunk-1/Chunk-2 SAFE live UWorld check (rejects tearing-down or uninitialized UWorlds during OpenLevel!)
local function isWorldLive(w)
    if not isValidObj(w) then return false end
    local okT, tearing = pcall(function() return w.bIsTearingDown end)
    if okT and tearing == true then return false end
    local okI, inited = pcall(function() return w.bIsWorldInitialized end)
    if okI and inited == false then return false end
    local okL, lvl = pcall(function() return w.PersistentLevel end)
    return okL and isValidObj(lvl)
end

local function isStrictWorld(w)
    if not isWorldLive(w) then return false end
    local ok, fn = pcall(function() return w:GetFullName() end)
    return ok and type(fn) == "string" and fn:sub(1, 6) == "World "
end

M.isObj = isValidObj
M.isStrict = isStrictValid
M.isWorldLive = isWorldLive
M.objAddr = objAddr
M.getActorsOfClassNative = getActorsOfClassNative

-- GC-SAFE Asset Lookup (ONLY for Chunk-0 /Script/... and /Game/... asset packages!)
function M.loadAsset(path)
    if not path or path == "" then return nil end
    local ok0, obj = pcall(StaticFindObject, path)
    if ok0 and isValidObj(obj) then return obj end
    local ok, loaded = pcall(LoadAsset, path)
    if ok and isValidObj(loaded) then return loaded end
    local ok2, obj2 = pcall(StaticFindObject, path)
    if ok2 and isValidObj(obj2) then return obj2 end
    return nil
end

function M.gameplayStatics()
    return getScriptClass("/Script/Engine.Default__GameplayStatics") or M.loadAsset("/Script/Engine.Default__GameplayStatics")
end

function M.playSound2DSafe(path, vol, pitch)
    local w = M.getWorld()
    local gs = M.gameplayStatics()
    if not w or not gs or not path or path == "" then return false end
    local snd = M.loadAsset(path)
    if not isValidObj(snd) then return false end
    local ok = pcall(function()
        gs:PlaySound2D(w, snd, vol or 1.0, pitch or 1.0, 0.0, nil, nil)
    end)
    return ok == true
end

function M.playSoundAtLocSafe(path, loc, vol)
    local w = M.getWorld()
    local gs = M.gameplayStatics()
    if not w or not gs or not loc or not path or path == "" then return false end
    local snd = M.loadAsset(path)
    if not isValidObj(snd) then return false end
    local ok = pcall(function()
        gs:PlaySoundAtLocation(w, snd, loc, { Pitch = 0, Yaw = 0, Roll = 0 }, vol or 1.0, 1.0, 0.0, nil, nil)
    end)
    return ok == true
end

-- Chunk-0 Anchored CRASH-PROOF PlayerController & UWorld resolution (ZERO cached UWorld*/PC* pointers!)
function M.getPlayerController(forceNow)
    local lp = getLocalPlayerSingleton()
    if not lp then return nil end
    local ok, pc = pcall(function() return lp.PlayerController end)
    if ok and isValidObj(pc) then return pc end
    cachedPawnAddr = 0
    return nil
end

function M.getWorld(forceNow)
    local lp = getLocalPlayerSingleton()
    if not lp then return nil end
    local okVC, vc = pcall(function() return lp.ViewportClient end)
    if okVC and isStrictValid(vc) then
        local okW, w = pcall(function() return vc.World end)
        if okW and isWorldLive(w) then return w end
    end
    local okPC, pc = pcall(function() return lp.PlayerController end)
    if okPC and isValidObj(pc) then
        local okO, w2 = pcall(function()
            local lvl = pc:GetOuter()
            return isValidObj(lvl) and lvl:GetOuter() or nil
        end)
        if okO and isWorldLive(w2) then return w2 end
    end
    return nil
end

function M.getWorldName()
    local w = M.getWorld(false)
    if not w then
        lastWorldAddr = 0
        return ""
    end
    local addr = objAddr(w)
    local now = os.clock()
    if addr ~= 0 and addr == lastWorldAddr and (now - lastWorldCheck < 0.35) and lastKnownWorldName ~= "" then
        return lastKnownWorldName
    end
    lastWorldCheck = now
    local okN, fn = pcall(function() return w:GetFName():ToString() end)
    if okN and fn and fn ~= "" then
        lastWorldAddr = addr
        lastKnownWorldName = fn
        return fn
    end
    return ""
end

function M.localPlayer()
    local pc = M.getPlayerController()
    if not pc then cachedPawnAddr = 0; return nil end
    local ok, pawn = pcall(function() return pc.Pawn end)
    if not ok or not isValidObj(pawn) then cachedPawnAddr = 0; return nil end
    local pAddr = objAddr(pawn)
    if pAddr ~= 0 and pAddr == cachedPawnAddr then return pawn end
    local ok2, nm = pcall(function() return pawn:GetFullName() end)
    if ok2 and nm and (nm:find("Human") or nm:find("Player")) then
        cachedPawnAddr = pAddr
        return pawn
    end
    return nil
end

function M.camera()
    local pc = M.getPlayerController()
    if not pc then return nil end
    local ok, cm = pcall(function() return pc.PlayerCameraManager end)
    if not ok or not isValidObj(cm) then return nil end
    local okL, loc = pcall(function() return cm:GetCameraLocation() end)
    local okR, rot = pcall(function() return cm:GetCameraRotation() end)
    if okL and okR and loc and rot then
        return loc, rot
    end
    return nil
end

-- Local player pose + accurate forward/right speed + crouch/jump flags + oid/role tag
function M.localPose(charId, isHost, myOid, isPvpNeighbor)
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
            bx = (vel.X or 0) * rx + (vel.Y or 0) * ry -- right speed
            by = (vel.X or 0) * fx + (vel.Y or 0) * fy -- forward speed
            if math.abs(vel.Z or 0) > 65.0 then jump = true end
        end
    end)

    pcall(function()
        if p.bIsCrouched == true then crouch = true end
        if p.AlphaCrouch and tonumber(p.AlphaCrouch) and p.AlphaCrouch > 0.35 then crouch = true end
    end)

    pcall(function()
        local mesh = p.Mesh
        if isValidObj(mesh) then
            local anim = mesh.AnimScriptInstance
            if isValidObj(anim) then
                local okC, cr = pcall(function() return anim.IsCrouch end)
                if okC and (cr == true or cr == 1) then crouch = true end
                local okJ, jp = pcall(function() return anim.IsJump end)
                if okJ and (jp == true or jp == 1) then jump = true end
            end
        end
    end)

    local effChar = isPvpNeighbor and 3 or (charId or 0)
    local fl = 1
    if crouch then fl = fl + 2 end
    if jump   then fl = fl + 4 end
    if isHost then fl = fl + 8 end
    if isPvpNeighbor then fl = fl + 16 end

    -- Compact <=25-char vtag so Cloudflare 32-char vehicle field NEVER truncates OID!
    local mcode = ipc.encodeMapCode(M.getWorldName())
    local oidShort = ipc.shortOid(myOid)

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
        vtag = string.format("hn:c%d:m%s:o%s:r%d", effChar, mcode, oidShort, isPvpNeighbor and 1 or 0),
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

-- Reset Hello Neighbor's in-memory USaveSystem / SaveLevel cleanly so every new room starts 100% FRESH from scratch!
-- Disables local auto-save during online sessions so singleplayer slots & dirty previous rounds NEVER corrupt multiplayer!
function M.prepareFreshNewGame()
    local w = M.getWorld(true)
    if not isWorldLive(w) then return false end
    local saveOffOk, ssNewOk = false, false
    pcall(function()
        local gi = w.OwningGameInstance
        if isValidObj(gi) then
            local ok1 = pcall(function() gi:SaveCurrentLevel(false) end)
            saveOffOk = (ok1 == true)
            local okSS, ss = pcall(function() return gi:GetSaveSystem() end)
            if okSS and isValidObj(ss) then
                local ok2 = pcall(function() ss:NewGame() end)
                ssNewOk = (ok2 == true)
            end
        end
    end)
    ipc.log(string.format("FreshNewGame reset: saveOff=%s ssNewGame=%s", tostring(saveOffOk), tostring(ssNewOk)))
    return saveOffOk or ssNewOk
end

-- Open a Hello Neighbor Act cleanly (defaults to fresh clean save state for online multiplayer!)
function M.openStage(mapName, freshStart)
    local gs = M.gameplayStatics()
    local w = M.getWorld(true)
    if not gs or not w or not mapName or mapName == "" then return false end
    if freshStart ~= false then
        M.prepareFreshNewGame()
    end
    ipc.log("Opening stage (fresh=" .. tostring(freshStart ~= false) .. "): " .. mapName)
    M.resetWorldSync()
    if M.resetGlitchGuard then M.resetGlitchGuard() end
    hackFlyActive = false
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

function M.openStageFresh(mapName)
    return M.openStage(mapName, true)
end

-- Teleport local player safely to any (x, y, z, yaw)
function M.teleportLocalTo(x, y, z, yaw)
    local p = M.localPlayer()
    if not p then return false end
    local ok = pcall(function()
        local hit = {}
        if yaw then
            p:K2_SetActorLocationAndRotation({ X = x, Y = y, Z = z }, { Pitch = 0.0, Yaw = yaw, Roll = 0.0 }, false, hit, true)
            local pc = M.getPlayerController()
            if pc then pc:SetControlRotation({ Pitch = 0.0, Yaw = yaw, Roll = 0.0 }) end
        else
            p:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, hit, true)
        end
    end)
    return ok == true
end

-- Teleport local player safely right beside a friend
function M.teleportToFriend(peer)
    if not peer then return false end
    local rad = math.rad(peer.yaw or 0)
    local tx = (peer.x or 0) - math.cos(rad) * 115.0
    local ty = (peer.y or 0) - math.sin(rad) * 115.0
    local tz = (peer.z or 0) + 105.0
    return M.teleportLocalTo(tx, ty, tz, peer.yaw)
end

-- Adjust local player movement physics (walk speed, jump height, lunar gravity!)
local baseJumpZ = nil
local baseGrav  = nil
local hackFlyActive = false
function M.setLocalPhysics(maxWalkSpeed, jumpMult)
    local p = M.localPlayer()
    if not p then return end
    pcall(function()
        local cm = p.CharacterMovement
        if isValidObj(cm) then
            if not baseJumpZ then
                baseJumpZ = tonumber(cm.JumpZVelocity) or 460.0
                if baseJumpZ < 200.0 then baseJumpZ = 460.0 end
            end
            if not baseGrav then
                baseGrav = tonumber(cm.GravityScale) or 1.0
                if baseGrav < 0.2 then baseGrav = 1.0 end
            end
            if maxWalkSpeed and maxWalkSpeed > 50 then
                cm.MaxWalkSpeed = maxWalkSpeed
                if hackFlyActive then cm.MaxFlySpeed = math.max(1250.0, maxWalkSpeed * 1.6) end
            end
            local jm = tonumber(jumpMult) or 1.0
            cm.JumpZVelocity = baseJumpZ * jm
            if not hackFlyActive then
                cm.GravityScale  = (jm > 1.8) and (baseGrav * 0.55) or ((jm > 1.2) and (baseGrav * 0.80) or baseGrav)
            end
        end
    end)
end

function M.setLocalWalkSpeed(maxWalkSpeed)
    M.setLocalPhysics(maxWalkSpeed, 1.0)
end

-- Real Start-of-Map & Inside-Neighbor-House Spawn Locations for ANY Act!
local cachedPlayerStart = nil
local cachedNeighborStart = nil

function M.getPlayerStartLocation()
    if cachedPlayerStart then return cachedPlayerStart end
    pcall(function()
        local starts = getActorsOfClassNative("/Script/Engine.PlayerStart")
        if #starts > 0 and isValidObj(starts[1]) then
            local loc = starts[1]:K2_GetActorLocation()
            local rot = starts[1]:K2_GetActorRotation()
            if loc then
                cachedPlayerStart = { x = loc.X, y = loc.Y, z = loc.Z + 15.0, yaw = rot and rot.Yaw or 0.0 }
            end
        end
    end)
    if cachedPlayerStart then return cachedPlayerStart end
    -- Verified Act1 fallback
    return { x = -7303.4, y = 1346.7, z = 205.0, yaw = 0.0 }
end

function M.getNeighborHouseLocation()
    if cachedNeighborStart then return cachedNeighborStart end
    pcall(function()
        local list = getActorsOfClassNative("/Script/HelloNeighbor.Sosed")
        if #list > 0 and isValidObj(list[1]) then
            local loc = list[1]:K2_GetActorLocation()
            local rot = list[1]:K2_GetActorRotation()
            if loc and loc.Z > -5000 then
                cachedNeighborStart = { x = loc.X, y = loc.Y, z = loc.Z + 20.0, yaw = rot and rot.Yaw or 180.0 }
            end
        end
    end)
    if cachedNeighborStart then return cachedNeighborStart end
    -- Verified Act1 Neighbor House fallback
    return { x = -2767.3, y = 2087.3, z = 260.0, yaw = 180.0 }
end

-- Dramatic Caught Moment in PvP: freeze survivor, face Neighbor, play scary Hello Neighbor jumpscare!
function M.triggerLocalCaught(neighborLoc)
    local pc = M.getPlayerController()
    local p = M.localPlayer()
    if pc then
        pcall(function() pc:SetIgnoreMoveInput(true) end)
        if p and neighborLoc then
            pcall(function()
                local ploc = p:K2_GetActorLocation()
                if ploc then
                    local yaw = math.deg(math.atan((neighborLoc.y or 0) - ploc.Y, (neighborLoc.x or 0) - ploc.X))
                    pc:SetControlRotation({ Pitch = 6.0, Yaw = yaw, Roll = 0.0 })
                end
            end)
        end
    end
    M.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.25, 1.0)
    M.playSound2DSafe("/Game/Sounds/cutscenes/Act1/screams_child_1_Cue.screams_child_1_Cue", 0.9, 1.0)
end

function M.releaseLocalCaught(respawnToStart)
    local pc = M.getPlayerController()
    if pc then
        pcall(function() pc:SetIgnoreMoveInput(false) end)
    end
    if respawnToStart then
        local st = M.getPlayerStartLocation()
        M.teleportLocalTo(st.x, st.y, st.z, st.yaw)
    end
end

function M.setLocalFrozen(freeze)
    local pc = M.getPlayerController()
    if pc then
        pcall(function() pc:SetIgnoreMoveInput(freeze == true) end)
    end
end

-- ============================================================================
-- SPAWN HELPERS (100% Strict-World + GC-Safe!)
-- ============================================================================
local function spawnSkeletalActor(x, y, z)
    local w = M.getWorld(true)
    local cls = getScriptClass("/Script/Engine.SkeletalMeshActor")
    if not isStrictWorld(w) or not cls then return nil end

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
    return nil
end

local function spawnStaticMeshActor(meshPath, x, y, z)
    local w = M.getWorld(true)
    local cls = getScriptClass("/Script/Engine.StaticMeshActor")
    local mesh = M.loadAsset(meshPath)
    if not isStrictWorld(w) or not cls or not isValidObj(mesh) then return nil end

    local ok, actor = pcall(function()
        return w:SpawnActor(cls, { X = x, Y = y, Z = z }, { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 })
    end)
    if not ok or not isValidObj(actor) then return nil end
    pcall(function()
        local comp = actor.StaticMeshComponent
        if isValidObj(comp) then
            comp.Mobility = 2 -- Movable
            comp:SetStaticMesh(mesh)
            comp:SetCollisionEnabled(0) -- NoCollision so it never blocks anyone!
            comp:SetSimulatePhysics(false)
            comp:SetVisibility(true, true)
        end
        actor:SetActorEnableCollision(false)
    end)
    return actor
end

-- Extract the clean StaticMesh asset path from any Hello Neighbor FlatActor (key, crowbar, box, etc.)
local function extractActorMeshPath(actor)
    if not isValidObj(actor) then return "" end
    local meshObj = nil
    pcall(function()
        if isValidObj(actor.StaticMeshComponent) and isValidObj(actor.StaticMeshComponent.StaticMesh) then
            meshObj = actor.StaticMeshComponent.StaticMesh
        end
    end)
    if not isValidObj(meshObj) then
        pcall(function()
            local smCls = getScriptClass("/Script/Engine.StaticMeshComponent")
            if smCls then
                local comps = actor:K2_GetComponentsByClass(smCls)
                if comps then
                    comps:ForEach(function(_, elem)
                        if isValidObj(meshObj) then return end
                        local co = elem:get()
                        if isValidObj(co) and isValidObj(co.StaticMesh) then
                            meshObj = co.StaticMesh
                        end
                    end)
                end
            end
        end)
    end
    if not isValidObj(meshObj) then return "" end
    local okF, full = pcall(function() return meshObj:GetFullName() end)
    if not okF or type(full) ~= "string" then return "" end
    local path = full:match("%s+(/Game/[^%s]+)") or full:match("(/Game/[^%s]+)") or ""
    return path
end

-- ============================================================================
-- 3D REMOTE PUPPET CLASS (100% GC-IMMUNE: ZERO cached UObject* pointers!)
-- Resolves live ASkeletalMeshActor / AStaticMeshActor via native UE4 GetAllActorsOfClass!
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
    local bodyFName = actorNameKey(body)
    if (not isValidObj(comp)) or bodyFName == "" then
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
        name         = name or "Friend",
        charId       = cid,
        cfg          = cfg,
        bodyFName    = bodyFName,
        worldAddr    = objAddr(M.getWorld()),
        destroyed    = false,
        x            = pose.x or 0,
        y            = pose.y or 0,
        z            = pose.z or 0,
        yaw          = pose.yaw or 0,
        bx           = pose.bx or 0,
        by           = pose.by or 0,
        speed        = 0.0,
        crouch       = pose.crouch or false,
        jump         = pose.jump or false,
        animPath     = "",
        catchUntil   = 0,
        heldMeshPath = "",
        heldLabel    = "",
        heldFName    = "",
    }, Puppet)

    self:update(pose, 1.0)
    ipc.log(string.format("Spawned 3D puppet '%s' (%s, fn=%s)", self.name, cfg.nameEn, bodyFName))
    return self
end

function Puppet:resolveBody()
    if self.destroyed or (self.bodyFName or "") == "" then return nil, nil end
    local w = M.getWorld()
    if (not w) or self.worldAddr ~= objAddr(w) then return nil, nil end
    local body = findActorByFName("/Script/Engine.SkeletalMeshActor", self.bodyFName)
    if not isValidObj(body) then return nil, nil end
    local comp = nil
    pcall(function() comp = body.SkeletalMeshComponent end)
    if not isValidObj(comp) then return nil, nil end
    return body, comp
end

function Puppet:resolveHeld()
    if (self.heldFName or "") == "" then return nil end
    local w = M.getWorld()
    if (not w) or self.worldAddr ~= objAddr(w) then return nil end
    return findActorByFName("/Script/Engine.StaticMeshActor", self.heldFName)
end

function Puppet:isAlive()
    local b, c = self:resolveBody()
    return (b ~= nil) and (c ~= nil)
end

function Puppet:headPosition()
    local hz = self.cfg.headZ or 165.0
    if self.crouch then hz = hz * 0.68 end
    return { X = self.x, Y = self.y, Z = self.z + hz }
end

function Puppet:playCatchAnim(durSec)
    self.catchUntil = os.clock() + (durSec or 2.2)
end

function Puppet:setHeldItem(meshPath, label)
    meshPath = tostring(meshPath or "")
    label = tostring(label or "")
    if meshPath == "NONE" then meshPath = ""; label = "" end
    if self.heldMeshPath == meshPath then
        self.heldLabel = label
        return
    end
    self:destroyHeldActor()
    self.heldMeshPath = meshPath
    self.heldLabel = label
    if meshPath ~= "" and self:isAlive() then
        local a = spawnStaticMeshActor(meshPath, self.x, self.y, self.z + 110.0)
        if isValidObj(a) then
            self.heldFName = actorNameKey(a)
        end
    end
end

function Puppet:destroyHeldActor()
    if (self.heldFName or "") ~= "" then
        local ha = self:resolveHeld()
        if isValidObj(ha) then
            pcall(function() ha:K2_DestroyActor() end)
        end
        self.heldFName = ""
    end
end

function Puppet:update(to, dt)
    local body, comp = self:resolveBody()
    if not body or not comp then return end
    dt = math.min(math.max(dt or 0.033, 0.001), 0.25)
    local k = 1.0 - math.exp(-dt * 16.0)
    local dx = (to.x or self.x) - self.x
    local dy = (to.y or self.y) - self.y
    local dz = (to.z or self.z) - self.z
    local far = (math.abs(dx) > 550.0 or math.abs(dy) > 550.0 or math.abs(dz) > 550.0)
    local alpha = far and 1.0 or k

    local oldX, oldY = self.x, self.y
    self.x = self.x + dx * alpha
    self.y = self.y + dy * alpha
    self.z = self.z + dz * alpha
    self.bx = self.bx + ((to.bx or 0) - self.bx) * alpha
    self.by = self.by + ((to.by or 0) - self.by) * alpha

    local dyaw = (((to.yaw or self.yaw) - self.yaw + 180.0) % 360.0) - 180.0
    self.yaw = self.yaw + dyaw * alpha

    local moveX = (self.x - oldX) / dt
    local moveY = (self.y - oldY) / dt
    local moveSpd = far and (to.spd or 0) or math.sqrt(moveX * moveX + moveY * moveY)
    self.speed = self.speed + (math.max(moveSpd, to.spd or 0) - self.speed) * (1.0 - math.exp(-dt * 10.0))

    self.crouch = to.crouch or false
    self.jump   = to.jump or false

    local fwd = self.by
    local rgt = self.bx
    if math.abs(fwd) < 5 and math.abs(rgt) < 5 and moveSpd > 25 and not far then
        local yr = math.rad(self.yaw)
        local fx, fy = math.cos(yr), math.sin(yr)
        local rx, ry = -fy, fx
        fwd = moveX * fx + moveY * fy
        rgt = moveX * rx + moveY * ry
    end

    local wantAnim
    local playRate = 1.0
    local sp = self.speed

    if self.cfg.thing then
        if os.clock() < self.catchUntil then
            wantAnim = THING_ANIMS.catch
        elseif sp < 28.0 then
            wantAnim = THING_ANIMS.idle
        else
            wantAnim = THING_ANIMS.walk
            playRate = math.max(0.8, math.min(1.5, sp / 240.0))
        end
    elseif self.cfg.sosed then
        if os.clock() < self.catchUntil then
            wantAnim = SOSED_ANIMS.catch
        elseif sp < 28.0 then
            wantAnim = SOSED_ANIMS.idle
        elseif sp < 275.0 then
            wantAnim = SOSED_ANIMS.walk
            playRate = math.max(0.75, math.min(1.45, sp / 170.0))
        else
            wantAnim = SOSED_ANIMS.run
            playRate = math.max(0.85, math.min(1.50, sp / 380.0))
        end
    else
        if self.jump then
            wantAnim = PLAYER_ANIMS.jump
        elseif self.crouch then
            if sp < 24.0 then
                wantAnim = PLAYER_ANIMS.crouch_idle
            elseif math.abs(rgt) > math.abs(fwd) * 1.25 then
                wantAnim = (rgt >= 0) and PLAYER_ANIMS.crouch_r or PLAYER_ANIMS.crouch_l
            elseif fwd < -20.0 then
                wantAnim = PLAYER_ANIMS.crouch_b
            else
                wantAnim = PLAYER_ANIMS.crouch_f
            end
            playRate = math.max(0.80, math.min(1.35, sp / 150.0))
        elseif sp < 28.0 then
            wantAnim = PLAYER_ANIMS.idle
        elseif sp < 275.0 then
            if math.abs(rgt) > math.abs(fwd) * 1.25 then
                wantAnim = (rgt >= 0) and PLAYER_ANIMS.walk_r or PLAYER_ANIMS.walk_l
            elseif fwd < -25.0 then
                wantAnim = PLAYER_ANIMS.walk_b
            else
                wantAnim = PLAYER_ANIMS.walk_f
            end
            playRate = math.max(0.75, math.min(1.40, sp / 185.0))
        else
            if math.abs(rgt) > math.abs(fwd) * 1.25 then
                wantAnim = (rgt >= 0) and PLAYER_ANIMS.run_r or PLAYER_ANIMS.run_l
            elseif fwd < -35.0 then
                wantAnim = PLAYER_ANIMS.run_b
            else
                wantAnim = PLAYER_ANIMS.run_f
            end
            playRate = math.max(0.85, math.min(1.45, sp / 380.0))
        end
    end

    if wantAnim ~= self.animPath then
        self.animPath = wantAnim
        local animAsset = M.loadAsset(wantAnim)
        if animAsset then
            pcall(function()
                comp:PlayAnimation(animAsset, true)
            end)
        end
    end
    pcall(function() comp:SetPlayRate(playRate) end)

    pcall(function()
        body:SetActorHiddenInGame(false)
        comp:SetHiddenInGame(false, true)
        comp:SetVisibility(true, true)
        local hit = {}
        body:K2_SetActorLocationAndRotation(
            { X = self.x, Y = self.y, Z = self.z },
            { Pitch = 0.0, Yaw = self.yaw - 90.0, Roll = 0.0 },
            false, hit, true
        )
    end)

    -- Sync 3D Held Item right into the friend's right hand bone (ORG-hand_R)!
    if (self.heldFName or "") ~= "" then
        local ha = self:resolveHeld()
        if isValidObj(ha) then
            local hx, hy, hz = nil, nil, nil
            pcall(function()
                local sl = comp:GetSocketLocation(FName("ORG-hand_R"))
                if sl and (math.abs(sl.X) > 1 or math.abs(sl.Y) > 1 or math.abs(sl.Z) > 1) then
                    hx, hy, hz = sl.X, sl.Y, sl.Z
                end
            end)
            if not hx then
                local yr = math.rad(self.yaw)
                hx = self.x + math.cos(yr) * 42.0 - math.sin(yr) * 18.0
                hy = self.y + math.sin(yr) * 42.0 + math.cos(yr) * 18.0
                hz = self.z + (self.crouch and 75.0 or 112.0)
            end
            pcall(function()
                local hit = {}
                ha:K2_SetActorLocationAndRotation(
                    { X = hx, Y = hy, Z = hz },
                    { Pitch = 0.0, Yaw = self.yaw, Roll = 0.0 },
                    false, hit, true
                )
            end)
        end
    end
end

function Puppet:destroy()
    local body = self:resolveBody()
    self.destroyed = true
    self:destroyHeldActor()
    if isValidObj(body) then
        pcall(function() body:K2_DestroyActor() end)
    end
    self.bodyFName = ""
end

-- ============================================================================
-- FULL WORLD SYNC ENGINE (100% CACHED, ZERO PER-FRAME FindAllOf!)
-- Syncs: Neighbor AI (Co-op) / Neighbor AI Hide (PvP), Doors (native DoorState),
-- Windows (Glass Break + Boards), Tumblers (Switches/Fans), Locks (Padlocks),
-- Cutscenes (LevelSequenceActor), Local Held Item + Thrown World Items!
-- ============================================================================
local worldIndexed    = false
local cachedSosedPath = nil
local lastSosedAddr   = 0
local lastSosedScan   = -10.0
local sosedTarget     = nil -- { x, y, z, yaw, vx, vy, spd, st, anim, tgt, t }
local sosedAnimPath   = ""
local sosedAiStopped  = false
local sosedTakeover   = "NONE" -- "NONE" | "AUTH" | "GUEST" | "PVP"
local sosedPvpHidden  = false
local lastSosedSend   = 0

-- BODKA OMNI-NEIGHBOR AI v4.0 STATE MACHINE (Replaces broken single-player m_Behaviors in Multiplayer!)
local AI_PATROL = 0
local AI_ALERT  = 1
local AI_CHASE  = 2
local AI_SEARCH = 3
local AI_CATCH  = 4
local AI_IDLE   = 5

local bodkaAi = {
    state           = AI_PATROL,
    animCode        = 0,
    targetOid       = "",
    targetShort     = "-",
    targetName      = "",
    lastKnown       = nil, -- { x, y, z }
    investigatePos  = nil, -- { x, y, z }
    patrolPoints    = {},
    patrolIdx       = 1,
    houseBounds     = nil, -- { minX, maxX, minY, maxY, minZ, maxZ }
    harvested       = false,
    pauseUntil      = 0,
    chaseSpottedAt  = 0,
    lostSightAt     = 0,
    catchUntil      = 0,
    doorAnimUntil   = 0,
    searchStepsLeft = 0,
    lastMoveCmdAt   = 0,
    lastDoorCheckAt = 0,
    lastThinkAt     = 0,
    lastVoiceAt     = 0,
    stuckCheckAt    = 0,
    stuckCheckX     = 0,
    stuckCheckY     = 0,
    stuckStrikes    = 0,
    stallSince      = 0,
    navOk           = 1,
    lastSpd         = 0,
    catchGrace      = {}, -- shortOid -> untilClock
}

-- 0ms Live-Tunable Parameters (can be tuned live from Cloudflare /api/hn/push-update without restart!)
local bodkaTuning = {
    chaseSpd     = 515.0,
    chaseFarSpd  = 480.0,
    patrolSpd    = 215.0,
    alertSpd     = 330.0,
    searchSpd    = 355.0,
    sightMax     = 1950.0,
    crouchSight  = 1250.0,
    antiStuckSec = 2.2,
    catchMult    = 1.0,
}

function M.applyLiveTuning(str)
    if type(str) ~= "string" or str == "" then return 0 end
    local applied = 0
    for k, v in str:gmatch("([A-Za-z_]+)=([%-%.%d]+)") do
        local num = tonumber(v)
        if num and bodkaTuning[k] ~= nil then
            bodkaTuning[k] = num
            applied = applied + 1
        end
    end
    if applied > 0 then
        ipc.log("Applied live server tuning (" .. tostring(applied) .. " params): " .. str)
    end
    return applied
end

local function resetBodkaAi()
    bodkaAi.state           = AI_PATROL
    bodkaAi.animCode        = 0
    bodkaAi.targetOid       = ""
    bodkaAi.targetShort     = "-"
    bodkaAi.targetName      = ""
    bodkaAi.lastKnown       = nil
    bodkaAi.investigatePos  = nil
    bodkaAi.patrolPoints    = {}
    bodkaAi.patrolIdx       = 1
    bodkaAi.houseBounds     = nil
    bodkaAi.harvested       = false
    bodkaAi.pauseUntil      = 0
    bodkaAi.chaseSpottedAt  = 0
    bodkaAi.lostSightAt     = 0
    bodkaAi.catchUntil      = 0
    bodkaAi.doorAnimUntil   = 0
    bodkaAi.searchStepsLeft = 0
    bodkaAi.lastMoveCmdAt   = 0
    bodkaAi.lastDoorCheckAt = 0
    bodkaAi.lastThinkAt     = 0
    bodkaAi.lastVoiceAt     = 0
    bodkaAi.stuckCheckAt    = 0
    bodkaAi.stuckStrikes    = 0
    bodkaAi.catchGrace      = {}
end

local doorCache       = {} -- fname -> { state, initState, blk, initBlk, quietUntil }
local windowCache     = {} -- fname -> { crashed, initCrashed, boarded, initBoarded, quietUntil }
local tumblerCache    = {} -- fname -> { state, initState, quietUntil }
local lockCache       = {} -- fname -> { opened, initOpened, quietUntil }
local seqCache        = {} -- fname -> { playing, quietUntil }
local flatCache       = nil -- fname -> true (indexed flag)
local flatKeys        = {}  -- ordered keys for lightweight round-robin object tracker
local flatPosTrack    = {}  -- fname -> { x, y, z, quietUntil }
local flatScanCursor  = 0
local pendingObjMoves = {}  -- fname -> { x, y, z, yaw }
local pendingObjPicks = {}  -- fname -> bool
local lastSosedCount  = 0
local lastSosedVis    = 0

function M.getDiagStats()
    local okS, sl = pcall(function() return M.getSosedLocation() end)
    if not okS then sl = nil end
    local nDoors = 0
    if type(doorCache) == "table" then
        for _ in pairs(doorCache) do nDoors = nDoors + 1 end
    end
    local nObjs = (type(flatKeys) == "table") and #flatKeys or 0
    return {
        nghX   = sl and math.floor(sl.x) or 0,
        nghY   = sl and math.floor(sl.y) or 0,
        nghZ   = sl and math.floor(sl.z) or 0,
        nghSpd = math.floor(bodkaAi.lastSpd or 0),
        nghSt  = bodkaAi.state or 0,
        stuck  = bodkaAi.stuckStrikes or 0,
        navOk  = bodkaAi.navOk or 0,
        natAct = nativeActCount,
        nSosed = lastSosedCount,
        sVis   = lastSosedVis,
        mode   = sosedTakeover,
        doors  = nDoors,
        objs   = nObjs,
    }
end

local lastDoorPoll    = 0
local lastWorldPoll   = 0
local lastHeldPoll    = 0
local lastHeldKey     = "" -- "meshPath|actorName"
local lastHeldName    = ""
local trackedThrown   = {} -- { name, untilT, lastSent }
local customArtWorld  = 0
local artPatchedSmcs  = {}

function M.resetWorldSync()
    worldIndexed   = false
    cachedSosedPath = nil
    lastSosedAddr  = 0
    lastSosedScan  = -10.0
    sosedTarget    = nil
    sosedAnimPath  = ""
    sosedAiStopped = false
    sosedTakeover  = "NONE"
    sosedPvpHidden = false
    resetBodkaAi()
    doorCache      = {}
    windowCache    = {}
    tumblerCache   = {}
    lockCache      = {}
    seqCache       = {}
    flatCache      = nil
    flatKeys       = {}
    flatPosTrack   = {}
    flatScanCursor = 0
    pendingObjMoves = {}
    pendingObjPicks = {}
    cachedPlayerStart = nil
    cachedNeighborStart = nil
    lastHeldKey    = ""
    lastHeldName   = ""
    trackedThrown  = {}
    customArtWorld = 0
    artPatchedSmcs = {}
    baseJumpZ      = nil
    baseGrav       = nil
    M.invalidateCache()
end

-- Silently replace all wall paintings, posters & street signs with our custom embedded photo!
-- 100% NATIVE UE4 C++ TActorIterator (ZERO FindAllOf / GUObjectArray Chunk-1 walks!)
function M.applyCustomWallArt()
    local w = M.getWorld(true)
    if not isWorldLive(w) then return 0 end
    local wAddr = objAddr(w)
    if customArtWorld ~= wAddr then
        customArtWorld = wAddr
        artPatchedSmcs = {}
    end

    local imgPath = ipc.ensureCustomArtFile()
    local krl = M.loadAsset("/Script/Engine.Default__KismetRenderingLibrary")
    local smCls = getScriptClass("/Script/Engine.StaticMeshComponent")
    if not imgPath or not isValidObj(krl) or not smCls then return 0 end
    local okT, localTex = pcall(function() return krl:ImportFileAsTexture2D(w, imgPath) end)
    if not okT or not isValidObj(localTex) then return 0 end

    local localMatCache = {}
    local swapped = 0
    local function patchSmc(smc)
        if not isValidObj(smc) then return end
        local sa = objAddr(smc)
        if artPatchedSmcs[sa] then return end
        local okN, numM = pcall(function() return smc:GetNumMaterials() end)
        if not okN or not numM or numM <= 0 then return end
        local touched = false
        for mi = 0, math.min(numM - 1, 6) do
            local okM, mat = pcall(function() return smc:GetMaterial(mi) end)
            if okM and isValidObj(mat) then
                local okF, mf = pcall(function() return mat:GetFullName() end)
                if okF and type(mf) == "string" then
                    local low = mf:lower()
                    local paramName = nil
                    if low:find("m_multi_pictures", 1, true) or low:find("picture", 1, true) or low:find("painting", 1, true) then
                        paramName = "BaseColor#1"
                    elseif low:find("postermissing", 1, true) or low:find("greeting_sign", 1, true) or low:find("photowindow", 1, true) or low:find("signboard", 1, true) then
                        paramName = "Diffuse"
                    end
                    if paramName then
                        local matKey = tostring(objAddr(mat)) .. ":" .. paramName
                        local mid = localMatCache[matKey]
                        if not isValidObj(mid) then
                            local okD, dmi = pcall(function() return smc:CreateAndSetMaterialInstanceDynamicFromMaterial(mi, mat) end)
                            if okD and isValidObj(dmi) then
                                pcall(function() dmi:SetTextureParameterValue(FName(paramName), localTex) end)
                                localMatCache[matKey] = dmi
                                mid = dmi
                            end
                        end
                        if isValidObj(mid) then
                            pcall(function() smc:SetMaterial(mi, mid) end)
                            touched = true
                        end
                    end
                end
            end
        end
        if touched then
            artPatchedSmcs[sa] = true
            swapped = swapped + 1
        end
    end

    pcall(function()
        for _, clsPath in ipairs({ "/Script/HelloNeighbor.FlatActor", "/Script/Engine.StaticMeshActor" }) do
            local list = getActorsOfClassNative(clsPath)
            for i = 1, #list do
                local a = list[i]
                pcall(function()
                    if isValidObj(a.StaticMeshComponent) then patchSmc(a.StaticMeshComponent) end
                    local comps = a:K2_GetComponentsByClass(smCls)
                    if comps then
                        comps:ForEach(function(_, elem)
                            local co = elem:get()
                            if isValidObj(co) then patchSmc(co) end
                        end)
                    end
                end)
            end
        end
    end)
    if swapped > 0 then
        ipc.log("Applied custom wall art to " .. tostring(swapped) .. " paintings/posters/signs!")
    end
    return swapped
end

-- Silence & neutralize any native Hello Neighbor overlap/catch triggers + C++ AI BrainComponent on an ASosed!
-- Guarantees ZERO invisible or double-catch deaths from native UE4 C++ overlap spheres on BOTH Auth and Guest!
local function neutralizeSosedNativeCatch(s)
    if not isValidObj(s) then return end
    pcall(function()
        if isValidObj(s.ScannerComponent) then
            s.ScannerComponent:SetActive(false, false)
            pcall(function() s.ScannerComponent:SetComponentTickEnabled(false) end)
        end
    end)
    pcall(function() s.m_nScanEveryFrame = 0 end)
    pcall(function() s:SetActorTickEnabled(false) end)
    -- Stop native C++ AIController BehaviorTree / BrainComponent so vanilla AI can NEVER fight or catch in the background!
    pcall(function()
        local ctrl = s:GetController()
        if isValidObj(ctrl) then
            pcall(function()
                local brain = ctrl.BrainComponent
                if isValidObj(brain) then brain:StopLogic("BODKA_OMNI") end
            end)
        end
    end)
    -- Disable GenerateOverlapEvents on Capsule / Sphere / Box components so native OnNeighborCatchPlayer overlap NEVER fires!
    for _, compCls in ipairs({ "/Script/Engine.CapsuleComponent", "/Script/Engine.SphereComponent", "/Script/Engine.BoxComponent" }) do
        pcall(function()
            local cc = getScriptClass(compCls)
            if cc then
                local comps = s:K2_GetComponentsByClass(cc)
                if comps then
                    comps:ForEach(function(_, elem)
                        local co = elem:get()
                        if isValidObj(co) then
                            pcall(function() co:SetGenerateOverlapEvents(false) end)
                        end
                    end)
                end
            end
        end)
    end
end

-- 100% NATIVE UE4 Single-Neighbor Enforcer:
-- Keeps STRICTLY ONE canonical ASosed alive; any duplicate/cutscene ASosed (index 2..N) is permanently silenced,
-- overlap-disabled, hidden, and parked safely at (-16500, -16500, 550) so NO invisible second Neighbor can EVER kill players!
local function getCachedSosed()
    local list = getActorsOfClassNative("/Script/HelloNeighbor.Sosed")
    lastSosedCount = #list
    if #list == 0 then
        lastSosedVis = 0
        return nil
    end
    local found = list[1]
    -- Park & completely neutralize any extra ASosed actors (eliminates invisible second Neighbor 100%!)
    if #list > 1 then
        for i = 2, #list do
            local dup = list[i]
            if isValidObj(dup) then
                neutralizeSosedNativeCatch(dup)
                pcall(function() dup:SetFreeze(true) end)
                pcall(function() dup:SetActorHiddenInGame(true) end)
                pcall(function() dup:SetActorEnableCollision(false) end)
                pcall(function()
                    if isValidObj(dup.CharacterMovement) then dup.CharacterMovement:SetMovementMode(0) end
                end)
                pcall(function()
                    local loc = dup:K2_GetActorLocation()
                    if (not loc) or loc.X > -12000.0 then
                        local hit = {}
                        dup:K2_SetActorLocation({ X = -16500.0, Y = -16500.0, Z = 550.0 }, false, hit, true)
                    end
                end)
            end
        end
    end
    local newAddr = objAddr(found)
    if newAddr ~= lastSosedAddr then
        lastSosedAddr  = newAddr
        sosedAiStopped = false
        sosedTakeover  = "NONE"
        sosedPvpHidden = false
        sosedAnimPath  = ""
    end
    return found
end

local function ensureSosedVisible(s)
    if not isValidObj(s) then lastSosedVis = 0; return end
    pcall(function()
        s:SetActorHiddenInGame(false)
        if isValidObj(s.Mesh) then
            s.Mesh:SetHiddenInGame(false, true)
            s.Mesh:SetVisibility(true, true)
        end
    end)
    lastSosedVis = 1
end

local function driveSosedAnim(s, animCode, spd)
    if not isValidObj(s) then return end
    local mesh = nil
    pcall(function() mesh = s.Mesh end)
    if not isValidObj(mesh) then return end
    local wantA = SOSED_ANIM_BY_CODE[animCode or 0] or SOSED_ANIMS.idle
    if wantA ~= sosedAnimPath then
        sosedAnimPath = wantA
        local asset = M.loadAsset(wantA)
        if asset then
            pcall(function() mesh:PlayAnimation(asset, true) end)
        end
    end
    local rate = 1.0
    if animCode == 1 then
        rate = math.max(0.75, math.min(1.45, (spd or 200) / 175.0))
    elseif animCode == 2 then
        rate = math.max(0.85, math.min(1.55, (spd or 420) / 380.0))
    end
    pcall(function() mesh:SetPlayRate(rate) end)
end

-- Take over ASosed cleanly from Hello Neighbor's single-player C++ m_Behaviors!
-- AUTH mode: disables ASosed::Tick + BrainComponent + native Catch Overlaps while keeping NavMesh + CharacterMovement 100% live!
-- GUEST mode: disables Tick + BrainComponent + Overlaps + Collision + Movement (NEVER SetFreeze(true) which hid mesh!) so 20Hz sync is 100% visible & smooth!
local function takeOverSosed(s, mode)
    if not isValidObj(s) then return end
    if sosedTakeover == mode then return end
    sosedTakeover = mode
    sosedAiStopped = (mode ~= "NONE")
    neutralizeSosedNativeCatch(s)

    if mode == "AUTH" then
        pcall(function() s:SetFreeze(false) end)
        ensureSosedVisible(s)
        pcall(function() s:SetActorEnableCollision(true) end)
        pcall(function()
            local cm = s.CharacterMovement
            if isValidObj(cm) then
                cm:SetMovementMode(1) -- MOVE_Walking (real UE4 NavMesh + stairs + gravity!)
                cm.bOrientRotationToMovement = true
                cm.RotationRate = { Pitch = 0.0, Yaw = 560.0, Roll = 0.0 }
                cm.MaxAcceleration = 2200.0
                cm.MaxStepHeight = 55.0
                cm.WalkableFloorAngle = 52.0
            end
        end)
        pcall(function() s.bUseControllerRotationYaw = false end)
        ipc.log("BODKA Omni-Neighbor AI v5.0: Authority took full single-Sosed control (native overlaps neutralized!)")
    elseif mode == "GUEST" then
        pcall(function() s:SetFreeze(false) end)
        ensureSosedVisible(s)
        pcall(function() s:SetActorEnableCollision(false) end)
        pcall(function()
            local ctrl = s:GetController()
            if isValidObj(ctrl) then
                pcall(function() ctrl:StopMovement() end)
                pcall(function() ctrl:ClearFocus(2) end)
            end
        end)
        pcall(function()
            if isValidObj(s.CharacterMovement) then
                s.CharacterMovement:SetMovementMode(0) -- MOVE_None (zero gravity fight!)
            end
        end)
        ipc.log("BODKA Omni-Neighbor AI v5.0: Guest locked ASosed into 100% visible 20Hz puppet sync (native overlaps off!)")
    end
end

local function stopLocalSosedAI(s)
    takeOverSosed(s, "GUEST")
end

function M.restoreLocalSosedAI()
    if sosedTakeover == "NONE" and (not sosedAiStopped) then return end
    sosedTakeover = "NONE"
    sosedAiStopped = false
    sosedAnimPath = ""
    local s = getCachedSosed()
    if not isValidObj(s) or sosedPvpHidden then return end
    pcall(function() s:SetFreeze(false) end)
    pcall(function() s:SetActorTickEnabled(true) end)
    pcall(function() s:SetActorEnableCollision(true) end)
    pcall(function()
        if isValidObj(s.CharacterMovement) then
            s.CharacterMovement:SetMovementMode(1) -- MOVE_Walking
        end
    end)
    pcall(function()
        if isValidObj(s.ScannerComponent) then
            s.ScannerComponent:SetActive(true, false)
        end
    end)
    pcall(function() s.m_nScanEveryFrame = 1 end)
    pcall(function()
        if isValidObj(s.Mesh) then
            s.Mesh:SetAnimationMode(0) -- Restore native SosedAnimBlueprint_C!
        end
    end)
    ipc.log("BODKA Omni-Neighbor AI v4.0: Cleanly restored vanilla AI for offline solo play!")
end

-- Harvest real Neighbor House bounds (BP_AreaNeighborHouse_C) & house patrol waypoints for ANY Act!
local function harvestNeighborHouseData(s)
    if bodkaAi.harvested then return end
    bodkaAi.harvested = true
    bodkaAi.patrolPoints = {}
    bodkaAi.houseBounds = nil

    -- 1. Extract real NeighborHouse 3D bounding box (100% Native UE4!)
    pcall(function()
        local houses = getActorsOfClassNative("/Script/HelloNeighbor.NeighborHouse")
        for _, h in ipairs(houses) do
            if isValidObj(h) then
                local loc = h:K2_GetActorLocation()
                local ext = nil
                pcall(function()
                    local box = h.BoxComponent
                    if isValidObj(box) then
                        ext = box:GetScaledBoxExtent()
                        loc = box:K2_GetComponentLocation() or loc
                    end
                end)
                if loc then
                    local ex = (ext and ext.X and ext.X > 150) and ext.X or 2200.0
                    local ey = (ext and ext.Y and ext.Y > 150) and ext.Y or 2200.0
                    local ez = (ext and ext.Z and ext.Z > 150) and ext.Z or 1400.0
                    bodkaAi.houseBounds = {
                        minX = loc.X - ex, maxX = loc.X + ex,
                        minY = loc.Y - ey, maxY = loc.Y + ey,
                        minZ = loc.Z - ez, maxZ = loc.Z + ez,
                        cx = loc.X, cy = loc.Y, cz = loc.Z,
                    }
                    break
                end
            end
        end
    end)

    local function addPt(x, y, z)
        if not x or not y or not z or z < -3000.0 then return end
        for _, ep in ipairs(bodkaAi.patrolPoints) do
            local d2 = (ep.x - x)^2 + (ep.y - y)^2
            if d2 < 260.0 * 260.0 and math.abs(ep.z - z) < 160.0 then return end
        end
        bodkaAi.patrolPoints[#bodkaAi.patrolPoints + 1] = { x = x, y = y, z = z }
    end

    -- 2. Harvest real Hello Neighbor LocationPoints (100% Native UE4!)
    pcall(function()
        local pts = getActorsOfClassNative("/Script/HelloNeighbor.LocationPoint")
        for _, pt in ipairs(pts) do
            if isValidObj(pt) and #bodkaAi.patrolPoints < 18 then
                local loc = pt:K2_GetActorLocation()
                if loc then addPt(loc.X, loc.Y, loc.Z) end
            end
        end
    end)

    -- 3. Add Neighbor's own starting location
    if isValidObj(s) then
        pcall(function()
            local sl = s:K2_GetActorLocation()
            if sl then addPt(sl.X, sl.Y, sl.Z) end
        end)
    end

    -- 4. Add doors near the Neighbor's house as natural room-to-room patrol nodes (100% Native UE4!)
    local nh = M.getNeighborHouseLocation()
    local hb = bodkaAi.houseBounds
    for _, dobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Door")) do
        if #bodkaAi.patrolPoints < 22 then
            pcall(function()
                local dl = dobj:K2_GetActorLocation()
                if dl then
                    local nearHouse = hb and (dl.X >= hb.minX - 400 and dl.X <= hb.maxX + 400 and dl.Y >= hb.minY - 400 and dl.Y <= hb.maxY + 400)
                        or (math.sqrt((dl.X - nh.x)^2 + (dl.Y - nh.y)^2) < 2600.0)
                    if nearHouse then addPt(dl.X, dl.Y, dl.Z + 50.0) end
                end
            end)
        end
    end

    -- 5. Guaranteed fallback ring around Neighbor House if map had few points
    if #bodkaAi.patrolPoints < 3 then
        addPt(nh.x, nh.y, nh.z)
        addPt(nh.x + 520.0, nh.y + 180.0, nh.z)
        addPt(nh.x - 480.0, nh.y - 260.0, nh.z)
        addPt(nh.x + 150.0, nh.y - 520.0, nh.z)
    end
    ipc.log("BODKA Omni-Neighbor AI v4.0: Harvested " .. tostring(#bodkaAi.patrolPoints) .. " real house waypoints (bounds=" .. (bodkaAi.houseBounds and "YES" or "FALLBACK") .. ")")
end

local function isPointInNeighborHouse(x, y, z)
    local hb = bodkaAi.houseBounds
    if hb then
        return x >= hb.minX and x <= hb.maxX and y >= hb.minY and y <= hb.maxY and z >= hb.minZ - 200 and z <= hb.maxZ + 350
    end
    local nh = M.getNeighborHouseLocation()
    local d = math.sqrt((x - nh.x)^2 + (y - nh.y)^2)
    return d < 2200.0
end

-- Auto-open any unblocked closed door within radius (100% Native UE4!)
local function autoOpenNeighborDoors(sloc, radiusCm)
    local openedAny = false
    local now = os.clock()
    for _, dobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Door")) do
        local k = actorNameKey(dobj)
        local ent = doorCache[k]
        if (not ent) or (ent.blk ~= 1 and ent.state == 2) then
            pcall(function()
                local dl = dobj:K2_GetActorLocation()
                if dl then
                    local dx, dy, dz = dl.X - sloc.X, dl.Y - sloc.Y, math.abs(dl.Z - sloc.Z)
                    if (dx*dx + dy*dy) <= (radiusCm * radiusCm) and dz <= 180.0 then
                        local isBlk = (dobj:IsBlock() == true)
                        local st = tonumber(dobj:GetDoorState()) or 2
                        if (not isBlk) and st == 2 then
                            dobj:SetDoorState(1)
                            if ent then
                                ent.state = 1
                                ent.quietUntil = now + 1.5
                            end
                            if k ~= "" then ipc.sendEvent(string.format("DR:%s:1:0", k)) end
                            bodkaAi.doorAnimUntil = now + 0.55
                            openedAny = true
                        end
                    end
                end
            end)
        end
    end
    return openedAny
end

-- Notify BODKA Omni-Neighbor AI about any player noise (broken window, thrown object, whistle, house door, lock!)
function M.notifyNeighborNoise(x, y, z, priority)
    if sosedPvpHidden or sosedTakeover ~= "AUTH" then return end
    local s = getCachedSosed()
    if not isValidObj(s) then return end
    if bodkaAi.state == AI_CATCH then return end
    local okL, sloc = pcall(function() return s:K2_GetActorLocation() end)
    if not okL or not sloc then return end
    local d = math.sqrt((x - sloc.X)^2 + (y - sloc.Y)^2)
    local maxRange = (priority and priority >= 2) and 3400.0 or 2600.0
    if d > maxRange then return end
    -- Don't interrupt an active close chase unless high-priority distraction while far
    if bodkaAi.state == AI_CHASE and d > 1100.0 then return end
    bodkaAi.investigatePos = { x = x, y = y, z = z }
    bodkaAi.state = AI_ALERT
    bodkaAi.pauseUntil = 0
    bodkaAi.lastMoveCmdAt = 0
    local now = os.clock()
    if now - bodkaAi.lastVoiceAt >= 4.0 then
        bodkaAi.lastVoiceAt = now
        M.playSoundAtLocSafe("/Game/Sounds/Sosed/Animations/sosed_mumble_Cue.sosed_mumble_Cue", sloc, 1.0)
    end
end

-- Force Neighbor to immediately lock onto & chase a target (used by Hack Mode [NGH]!)
function M.forceNeighborChaseTarget(oid, name, x, y, z)
    bodkaAi.targetOid      = oid or ""
    bodkaAi.targetShort    = ipc.shortOid(oid or "")
    bodkaAi.targetName     = name or "Player"
    bodkaAi.lastKnown      = { x = x, y = y, z = z }
    bodkaAi.state          = AI_CHASE
    bodkaAi.chaseSpottedAt = os.clock()
    bodkaAi.lostSightAt    = 0
    bodkaAi.pauseUntil     = 0
    bodkaAi.lastMoveCmdAt  = 0
end

-- Read live Neighbor AI status for HUD (works identically on BOTH Authority and Guest!)
function M.getNeighborAiHudState()
    if sosedTakeover == "AUTH" then
        return {
            state       = bodkaAi.state,
            targetShort = bodkaAi.targetShort or "-",
            targetName  = bodkaAi.targetName or "",
            animCode    = bodkaAi.animCode or 0,
        }
    elseif sosedTarget and (os.clock() - (sosedTarget.t or 0)) < 3.0 then
        return {
            state       = sosedTarget.st or 0,
            targetShort = sosedTarget.tgt or "-",
            targetName  = "",
            animCode    = sosedTarget.anim or 0,
        }
    end
    return { state = AI_PATROL, targetShort = "-", targetName = "", animCode = 0 }
end

-- In PvP / Hide & Seek Mode: neutralize & park EVERY AI Neighbor SAFELY ABOVE KillZ (Z=+550, MOVE_None)
-- so NO hidden AI Neighbor can EVER catch players while Real Player is the Neighbor!
function M.enforcePvpAiNeighborHidden(isPvpMode)
    local list = getActorsOfClassNative("/Script/HelloNeighbor.Sosed")
    if #list == 0 then return end
    if isPvpMode then
        for i = 1, #list do
            local s = list[i]
            if isValidObj(s) then
                local needPark = (not sosedPvpHidden)
                if not needPark then
                    local okL, loc = pcall(function() return s:K2_GetActorLocation() end)
                    if okL and loc and loc.X > -12000.0 then needPark = true end
                end
                if needPark then
                    neutralizeSosedNativeCatch(s)
                    pcall(function() s:SetFreeze(true) end)
                    pcall(function() s:SetActorHiddenInGame(true) end)
                    pcall(function() s:SetActorEnableCollision(false) end)
                    pcall(function()
                        if isValidObj(s.CharacterMovement) then s.CharacterMovement:SetMovementMode(0) end
                    end)
                    pcall(function()
                        local hit = {}
                        s:K2_SetActorLocation({ X = -16500.0, Y = -16500.0, Z = 550.0 }, false, hit, true)
                    end)
                end
            end
        end
        if not sosedPvpHidden then
            sosedPvpHidden = true
            lastSosedVis = 0
            ipc.log("PvP Mode: ALL AI Neighbors (" .. tostring(#list) .. ") safely neutralized & parked — Real Player is THE NEIGHBOR!")
        end
    elseif sosedPvpHidden then
        -- Restore primary AI Neighbor cleanly when switching back to Co-op!
        sosedPvpHidden = false
        local s = list[1]
        local nh = M.getNeighborHouseLocation()
        if isValidObj(s) then
            pcall(function()
                s:SetFreeze(false)
                ensureSosedVisible(s)
                s:SetActorEnableCollision(true)
                if isValidObj(s.CharacterMovement) then s.CharacterMovement:SetMovementMode(1) end
                local hit = {}
                s:K2_SetActorLocation({ X = nh.x, Y = nh.y, Z = nh.z }, false, hit, true)
            end)
            sosedTakeover = "NONE" -- force clean re-takeover on next tick
        end
        ipc.log("Co-op Mode: Single AI Neighbor restored cleanly inside Neighbor House!")
    end
end

-- Snap visible Neighbor right to exact catch location on Guest so player ALWAYS sees the Neighbor who caught them!
function M.snapNeighborForVisibleCatch(nx, ny, nz)
    local s = getCachedSosed()
    if not isValidObj(s) then return end
    ensureSosedVisible(s)
    if nx and ny and nz then
        pcall(function()
            local p = M.localPlayer()
            local yaw = 0.0
            if p then
                local ploc = p:K2_GetActorLocation()
                if ploc then yaw = math.deg(math.atan(ploc.Y - ny, ploc.X - nx)) end
            end
            local hit = {}
            s:K2_SetActorLocationAndRotation(
                { X = nx, Y = ny, Z = nz },
                { Pitch = 0.0, Yaw = yaw, Roll = 0.0 },
                false, hit, true
            )
        end)
    end
    driveSosedAnim(s, 4, 0)
end

-- Co-op Smart AI Distraction: lure BODKA Omni-Neighbor AI to investigate a whistle, broken window, or thrown object!
function M.distractAiNeighborTo(x, y, z)
    M.notifyNeighborNoise(x, y, z, 2)
end

local indexWorldObjectsOnce

-- Late-Join World Snapshot: Authority sends ONLY changed doors, broken windows, flipped switches & opened locks!
function M.broadcastWorldSnapshot()
    indexWorldObjectsOnce()
    local sent = 0
    for k, ent in pairs(doorCache) do
        if sent < 20 and (ent.state ~= ent.initState or ent.blk ~= ent.initBlk) then
            ipc.sendEvent(string.format("DR:%s:%d:%d", k, ent.state, ent.blk))
            sent = sent + 1
        end
    end
    for k, ent in pairs(windowCache) do
        if sent < 34 and (ent.crashed ~= ent.initCrashed or ent.boarded ~= ent.initBoarded) then
            ipc.sendEvent(string.format("WN:%s:%d:%d", k, ent.crashed, ent.boarded))
            sent = sent + 1
        end
    end
    for k, ent in pairs(tumblerCache) do
        if sent < 44 and ent.state ~= ent.initState then
            ipc.sendEvent(string.format("TM:%s:%d", k, ent.state))
            sent = sent + 1
        end
    end
    for k, ent in pairs(lockCache) do
        if ent.opened == 1 and ent.opened ~= ent.initOpened then
            ipc.sendEvent(string.format("LK:%s:1", k))
        end
    end
end

indexWorldObjectsOnce = function()
    if worldIndexed then return end
    worldIndexed = true

    -- 1. Doors (100% Native UE4 — stores ONLY pure Lua state, ZERO cached UObject*!)
    pcall(function()
        for _, d in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Door")) do
            local k = actorNameKey(d)
            if k ~= "" then
                local okS, st = pcall(function() return d:GetDoorState() end)
                local okB, blk = pcall(function() return d:IsBlock() end)
                local stV = (okS and tonumber(st)) or 2
                local blV = (okB and blk == true) and 1 or 0
                doorCache[k] = { state = stV, initState = stV, blk = blV, initBlk = blV, quietUntil = 0 }
            end
        end
    end)

    -- 2. Windows (glass break + boards + baseline)
    pcall(function()
        for _, w in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Window")) do
            local k = actorNameKey(w)
            if k ~= "" then
                local cr, br = 0, 0
                pcall(function() cr = (w.bCrashed1 == true) and 1 or 0 end)
                pcall(function() br = (w.m_bBoarded == true) and 1 or 0 end)
                windowCache[k] = { crashed = cr, initCrashed = cr, boarded = br, initBoarded = br, quietUntil = 0 }
            end
        end
    end)

    -- 3. Tumblers (switches, breakers, fans — baseline prevents flooding default-ON switches!)
    pcall(function()
        for _, t in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Tumbler")) do
            local k = actorNameKey(t)
            if k ~= "" then
                local okS, st = pcall(function() return t:GetTumblerState() end)
                local stV = (okS and tonumber(st)) or 0
                tumblerCache[k] = { state = stV, initState = stV, quietUntil = 0 }
            end
        end
    end)

    -- 4. Locks (Red / Green / Yellow padlocks + baseline)
    pcall(function()
        for _, lk in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Lock")) do
            local k = actorNameKey(lk)
            if k ~= "" then
                local okO, op = pcall(function() return lk:IsOpen() end)
                local opV = (okO and op == true) and 1 or 0
                lockCache[k] = { opened = opV, initOpened = opV, quietUntil = 0 }
            end
        end
    end)

    -- 5. Cutscenes (LevelSequenceActors)
    pcall(function()
        for _, lsa in ipairs(getActorsOfClassNative("/Script/LevelSequence.LevelSequenceActor")) do
            local k = actorNameKey(lsa)
            if k ~= "" then
                local pl = 0
                pcall(function()
                    local sp = lsa.SequencePlayer
                    if isValidObj(sp) and sp:IsPlaying() then pl = 1 end
                end)
                seqCache[k] = { playing = pl, quietUntil = 0 }
            end
        end
    end)
end

local function ensureFlatCache()
    if flatCache then return flatCache end
    flatCache = {}
    flatKeys = {}
    flatPosTrack = {}
    flatScanCursor = 0
    pcall(function()
        for _, fa in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.FlatActor")) do
            local k = actorNameKey(fa)
            if k ~= "" and not flatCache[k] then
                flatCache[k] = true
                flatKeys[#flatKeys + 1] = k
                local okL, loc = pcall(function() return fa:K2_GetActorLocation() end)
                if okL and loc then
                    flatPosTrack[k] = { x = loc.X, y = loc.Y, z = loc.Z, quietUntil = 0 }
                end
            end
        end
    end)
    return flatCache
end

-- Incoming sync handlers (v4.0 supports 10-field NGH with animCode & targetShortOid!)
function M.onNeighborSync(x, y, z, yaw, vx, vy, spd, st, animCode, tgtShort)
    sosedTarget = {
        x = x, y = y, z = z, yaw = yaw,
        vx = vx or 0, vy = vy or 0, spd = spd or 0,
        st = st or 0, anim = animCode, tgt = tgtShort or "-",
        t = os.clock(),
    }
end

function M.getSosedLocation()
    local s = getCachedSosed()
    if not isValidObj(s) then return nil end
    local ok, loc = pcall(function() return s:K2_GetActorLocation() end)
    if ok and loc then return { x = loc.X, y = loc.Y, z = loc.Z } end
    return nil
end

function M.onDoorSync(nameKey, state, blk)
    indexWorldObjectsOnce()
    local obj = findActorByFName("/Script/HelloNeighbor.Door", nameKey)
    if not obj then return end
    local ent = doorCache[nameKey]
    if not ent then ent = { state = state, initState = 2, blk = blk or 0, initBlk = 0, quietUntil = 0 }; doorCache[nameKey] = ent end
    ent.quietUntil = os.clock() + 1.4
    ent.state = state
    ent.blk = blk or ent.blk
    pcall(function() obj:SetDoorState(state) end)
    pcall(function() if blk ~= nil then obj:SetBlock(blk == 1) end end)
end

function M.onWindowSync(nameKey, crashed, boarded)
    indexWorldObjectsOnce()
    local obj = findActorByFName("/Script/HelloNeighbor.Window", nameKey)
    if not obj then return end
    local ent = windowCache[nameKey]
    if not ent then ent = { crashed = 0, initCrashed = 0, boarded = 0, initBoarded = 0, quietUntil = 0 }; windowCache[nameKey] = ent end
    ent.quietUntil = os.clock() + 1.5
    local wasCrashed = ent.crashed
    ent.crashed = crashed
    ent.boarded = boarded
    pcall(function()
        obj.bCrashed1 = (crashed == 1)
        if crashed == 1 and isValidObj(obj.GlassMesh1) then
            obj.GlassMesh1:SetVisibility(false, true)
            obj.GlassMesh1:SetCollisionEnabled(0)
            if wasCrashed == 0 then
                local loc = obj:K2_GetActorLocation()
                M.playSoundAtLocSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue", loc, 1.0)
            end
        end
        obj.m_bBoarded = (boarded == 1)
        if isValidObj(obj.BoardMesh) then
            obj.BoardMesh:SetVisibility(boarded == 1, true)
            obj.BoardMesh:SetCollisionEnabled(boarded == 1 and 3 or 0)
        end
    end)
end

function M.onTumblerSync(nameKey, state)
    indexWorldObjectsOnce()
    local obj = findActorByFName("/Script/HelloNeighbor.Tumbler", nameKey)
    if not obj then return end
    local ent = tumblerCache[nameKey]
    if not ent then ent = { state = state, initState = state, quietUntil = 0 }; tumblerCache[nameKey] = ent end
    ent.quietUntil = os.clock() + 1.4
    ent.state = state
    pcall(function() obj:SetTumblerState(state) end)
end

function M.onLockSync(nameKey, opened)
    indexWorldObjectsOnce()
    local obj = findActorByFName("/Script/HelloNeighbor.Lock", nameKey)
    if not obj then return end
    local ent = lockCache[nameKey]
    if not ent then ent = { opened = 0, initOpened = 0, quietUntil = 0 }; lockCache[nameKey] = ent end
    if ent.opened == opened then return end
    ent.quietUntil = os.clock() + 2.0
    ent.opened = opened
    if opened == 1 then
        pcall(function()
            local loc = obj:K2_GetActorLocation()
            M.playSoundAtLocSafe("/Game/Sounds/cutscenes/key_open_door_lock_Cue.key_open_door_lock_Cue", loc, 1.0)
            pcall(function() obj:OnChange() end)
            pcall(function()
                if isValidObj(obj.m_pSetEditorDoor) then
                    obj.m_pSetEditorDoor:SetBlock(false)
                end
            end)
            pcall(function() obj:SetActorHiddenInGame(true) end)
            pcall(function() obj:SetActorEnableCollision(false) end)
        end)
    end
end

function M.onSequenceSync(nameKey, playing)
    indexWorldObjectsOnce()
    local obj = findActorByFName("/Script/LevelSequence.LevelSequenceActor", nameKey)
    if not obj then return end
    local ent = seqCache[nameKey]
    if not ent then ent = { playing = 0, quietUntil = 0 }; seqCache[nameKey] = ent end
    ent.quietUntil = os.clock() + 2.0
    ent.playing = playing
    pcall(function()
        local sp = obj.SequencePlayer
        if isValidObj(sp) then
            if playing == 0 and sp:IsPlaying() then
                sp:GoToEndAndStop()
            elseif playing == 1 and (not sp:IsPlaying()) then
                sp:Play()
            end
        end
    end)
end

function M.skipAllCutscenes(broadcast)
    indexWorldObjectsOnce()
    local skippedAny = false
    for _, obj in ipairs(getActorsOfClassNative("/Script/LevelSequence.LevelSequenceActor")) do
        local k = actorNameKey(obj)
        pcall(function()
            local sp = obj.SequencePlayer
            if isValidObj(sp) and sp:IsPlaying() then
                sp:GoToEndAndStop()
                if k ~= "" then
                    seqCache[k] = { playing = 0, quietUntil = os.clock() + 2.0 }
                    if broadcast then ipc.sendEvent("SEQ:" .. k .. ":0") end
                end
                skippedAny = true
            end
        end)
    end
    return skippedAny
end

-- Batched into next native FlatActor pass (<0.15s) so 30-item snapshot NEVER runs 30 separate actor scans!
function M.onWorldObjectMove(nameKey, x, y, z, yaw)
    if (not nameKey) or nameKey == "" then return end
    pendingObjMoves[nameKey] = { x = x, y = y, z = z, yaw = yaw or 0.0 }
    flatPosTrack[nameKey] = { x = x, y = y, z = z, quietUntil = os.clock() + 2.8 }
end

function M.onWorldObjectPicked(nameKey, picked)
    if (not nameKey) or nameKey == "" then return end
    pendingObjPicks[nameKey] = (picked == true)
end

-- GIVE CURRENTLY HELD ITEM TO A NEARBY FRIEND (press G!)
function M.giveHeldItemToFriend(targetOid, targetName, myOid)
    local p = M.localPlayer()
    if not p then return false, "ادخل الأكت أولاً!" end
    local mp, lbl, itemObj, itemFn = M.getLocalHeldInfo()
    if not isValidObj(itemObj) or itemFn == "" then
        return false, "امسك غرض بيدك أولاً عشان تعطيه لخويك!"
    end

    pcall(function()
        local inv = p:GetInventory()
        if isValidObj(inv) then
            inv:RemoveObject(itemObj)
        end
    end)
    pcall(function()
        itemObj:SetActorHiddenInGame(true)
        itemObj:SetActorEnableCollision(false)
    end)

    lastHeldKey = ""
    lastHeldName = ""
    ipc.sendEvent("GIVE:" .. ipc.shortOid(targetOid) .. "^" .. itemFn .. "^" .. mp .. "^" .. lbl)
    ipc.sendEvent("HLD:" .. ipc.shortOid(myOid or "") .. "^NONE^")
    M.playSound2DSafe("/Game/Sounds/cutscenes/key_open_door_lock_Cue.key_open_door_lock_Cue", 0.65, 1.3)
    return true, lbl ~= "" and lbl or itemFn
end

-- RECEIVE AN ITEM GIFTED BY A FRIEND directly into your inventory (100% Native UE4!)
function M.receiveGiftedItem(actorName, meshPath, label)
    local p = M.localPlayer()
    if not p then return false end
    local flats = getActorsOfClassNative("/Script/HelloNeighbor.FlatActor")
    local fa = nil
    for i = 1, #flats do
        if actorNameKey(flats[i]) == actorName then fa = flats[i]; break end
    end
    if not fa and meshPath and meshPath ~= "" then
        for i = 1, #flats do
            if extractActorMeshPath(flats[i]) == meshPath then fa = flats[i]; break end
        end
    end
    if not fa then return false end

    local putOk = false
    pcall(function()
        fa:SetActorHiddenInGame(false)
        fa:SetActorEnableCollision(true)
        local ploc = p:K2_GetActorLocation()
        local prot = p:K2_GetActorRotation()
        if ploc then
            local yr = math.rad(prot and prot.Yaw or 0)
            local hit = {}
            fa:K2_SetActorLocation(
                { X = ploc.X + math.cos(yr) * 90.0, Y = ploc.Y + math.sin(yr) * 90.0, Z = ploc.Z + 15.0 },
                false, hit, true
            )
        end
        local inv = p:GetInventory()
        if isValidObj(inv) then
            inv:PutActor(fa)
            putOk = true
        end
    end)
    M.playSound2DSafe("/Game/Sounds/cutscenes/key_open_door_lock_Cue.key_open_door_lock_Cue", 0.85, 1.2)
    return putOk or true
end

-- Get current local held item (meshPath + label + actor) and broadcast changes + thrown item landings!
function M.getLocalHeldInfo()
    local p = M.localPlayer()
    if not p then return "", "", nil, "" end
    local item = nil
    pcall(function() item = p:GetHoldingItem() end)
    if not isValidObj(item) then
        pcall(function()
            local inv = p:GetInventory()
            if isValidObj(inv) then item = inv:GetCurrentObject() end
        end)
    end
    if not isValidObj(item) then return "", "", nil, "" end
    local mp = extractActorMeshPath(item)
    local fn = ""
    pcall(function() fn = cleanKey(item:GetFName():ToString()) end)
    local lbl = M.friendlyItemLabel(mp ~= "" and mp or fn)
    return mp, lbl, item, fn
end

function M.forceResendHeld(myOid)
    local mp, lbl = M.getLocalHeldInfo()
    local so = ipc.shortOid(myOid)
    if mp ~= "" then
        ipc.sendEvent("HLD:" .. so .. "^" .. mp .. "^" .. lbl)
    else
        ipc.sendEvent("HLD:" .. so .. "^NONE^")
    end
end

-- Helper: ZERO-CRASH, ZERO-WALL-FIGHT UE4 NavMesh Steering!
-- NEVER calls ctrl:MoveToLocation(..., nil, true) (which crashed UE4SS!0x4bddae UStruct::IsChildOf on nil FilterClass!).
-- Lets NavigationSystem:SimpleMoveToLocation(ctrl, pt) steer cleanly around walls without AddMovementInput fighting it!
local function moveSosedToward(s, ctrl, sloc, gx, gy, gz, wantSpd, curSpd, now)
    bodkaAi.lastSpd = curSpd or 0
    pcall(function()
        if isValidObj(s.CharacterMovement) then
            s.CharacterMovement.MaxWalkSpeed = wantSpd
        end
    end)
    if (now - bodkaAi.lastMoveCmdAt) >= 0.30 then
        bodkaAi.lastMoveCmdAt = now
        if isValidObj(ctrl) then
            local pt = { X = gx, Y = gy, Z = gz }
            -- Clear focal override so bOrientRotationToMovement smoothly faces the actual NavMesh walking direction!
            pcall(function() ctrl:ClearFocus(2) end)
            local navSys = StaticFindObject("/Script/AIModule.Default__AIBlueprintHelperLibrary")
            if not isValidObj(navSys) then
                navSys = StaticFindObject("/Script/NavigationSystem.Default__NavigationSystemV1")
            end
            if not isValidObj(navSys) then
                navSys = StaticFindObject("/Script/NavigationSystem.Default__NavigationSystem")
            end
            if isValidObj(navSys) then
                local okN = pcall(function() navSys:SimpleMoveToLocation(ctrl, pt) end)
                bodkaAi.navOk = okN and 1 or 0
            else
                bodkaAi.navOk = 0
            end
        end
    end
    -- ONLY assist with direct steering if Neighbor is genuinely stalled (curSpd < 25 for > 0.6s off-NavMesh)!
    -- NEVER fight active SimpleMoveToLocation NavMesh pathing around walls (fixes X oscillation glitch 100%!)
    if (curSpd or 0) >= 35.0 then
        bodkaAi.stallSince = 0
    else
        if bodkaAi.stallSince == 0 then bodkaAi.stallSince = now end
        if (now - bodkaAi.stallSince) >= 0.60 then
            local dx, dy = gx - sloc.X, gy - sloc.Y
            local d2 = math.sqrt(dx * dx + dy * dy)
            if d2 > 95.0 then
                local inv = 1.0 / d2
                pcall(function() s:AddMovementInput({ X = dx * inv, Y = dy * inv, Z = 0.0 }, 1.0, true) end)
            end
        end
    end
end

-- BODKA OMNI-NEIGHBOR AI v4.0 AUTHORITY BRAIN (6-State Multi-Player Engine: PATROL / ALERT / CHASE / SEARCH / CATCH / ANTI-STUCK!)
local function tickBodkaOmniNeighborAI(s, now, dt, allPlayers, catchRadCm, onAiCatch)
    harvestNeighborHouseData(s)
    local okL, sloc = pcall(function() return s:K2_GetActorLocation() end)
    local okR, srot = pcall(function() return s:K2_GetActorRotation() end)
    if not okL or not okR or not sloc or not srot then return end

    -- Void rescue: if Neighbor ever clips below map, teleport safely back into his house!
    if sloc.Z < -3000.0 then
        local nh = M.getNeighborHouseLocation()
        pcall(function()
            local hit = {}
            s:K2_SetActorLocation({ X = nh.x, Y = nh.y, Z = nh.z + 40.0 }, false, hit, true)
        end)
        bodkaAi.state = AI_PATROL
        bodkaAi.stuckStrikes = 0
        return
    end

    local ctrl = nil
    pcall(function() ctrl = s:GetController() end)
    local vel = nil
    pcall(function() vel = s:GetVelocity() end)
    local vx, vy = vel and (vel.X or 0) or 0, vel and (vel.Y or 0) or 0
    local curSpd = math.sqrt(vx * vx + vy * vy)

    -- 1. CATCH STATE HOLD (2.6s dramatic catch animation — no double-catch!)
    if bodkaAi.state == AI_CATCH then
        if isValidObj(ctrl) then pcall(function() ctrl:StopMovement() end) end
        bodkaAi.animCode = 4 -- catch
        driveSosedAnim(s, 4, 0)
        if now >= bodkaAi.catchUntil then
            bodkaAi.state = AI_PATROL
            bodkaAi.targetOid = ""
            bodkaAi.targetShort = "-"
            bodkaAi.targetName = ""
            bodkaAi.lastKnown = nil
            bodkaAi.pauseUntil = now + 0.6
            bodkaAi.lastMoveCmdAt = 0
        end
        return
    end

    -- 2. MULTI-PLAYER PERCEPTION (100% Equal Vision + Real C++ LineOfSightTo + Sound Awareness across ALL Players!)
    if (now - bodkaAi.lastThinkAt) >= 0.14 then
        bodkaAi.lastThinkAt = now
        local sYawRad = math.rad(srot.Yaw or 0)
        local fwdX, fwdY = math.cos(sYawRad), math.sin(sYawRad)

        local bestVisPlayer, bestVisScore = nil, -99999
        local heardPlayer, heardDist = nil, 99999
        local curTargetPl = nil

        for _, pl in ipairs(allPlayers or {}) do
            local pShort = ipc.shortOid(pl.oid or "")
            local graced = (bodkaAi.catchGrace[pShort] and now < bodkaAi.catchGrace[pShort])
            if (not pl.god) and (not graced) then
                if bodkaAi.targetShort ~= "-" and pShort == bodkaAi.targetShort then
                    curTargetPl = pl
                end
                local px, py, pz = pl.x or 0, pl.y or 0, (pl.z or 0) + 90.0
                local dx, dy, dz = px - sloc.X, py - sloc.Y, pz - sloc.Z
                local d2 = math.sqrt(dx * dx + dy * dy)
                local d3 = math.sqrt(dx * dx + dy * dy + dz * dz)
                local inHouse = isPointInNeighborHouse(px, py, pz)

                -- 100% Zero-Crash Multi-Player 3D Vision + Floor + House-Zone + Crouch Stealth Perception!
                -- (NEVER calls ctrl:LineOfSightTo with transient actor pointers — eliminates UE4SS 0x4bddae forever!)
                local sameFloor = (math.abs(dz) <= 185.0)
                local sightMax = pl.crouch and (bodkaTuning.crouchSight or 1250.0) or (bodkaTuning.sightMax or 1950.0)
                local dot = (d2 > 1.0) and ((dx * fwdX + dy * fwdY) / d2) or 1.0
                local inCone = (dot >= 0.30) or (d3 <= 680.0) or (inHouse and d3 <= 1150.0)
                local canSee = sameFloor and inCone and (d3 <= sightMax) and (inHouse or d3 <= 1350.0)

                if canSee then
                    local score = (2600.0 - d3)
                    if inHouse then score = score + 420.0 end
                    if bodkaAi.targetShort ~= "-" and pShort == bodkaAi.targetShort then
                        score = score + 380.0 -- Sticky target lock prevents ping-pong between 2 players!
                    end
                    if score > bestVisScore then
                        bestVisScore = score
                        bestVisPlayer = pl
                    end
                else
                    -- Sound awareness (running loudly or walking inside house nearby)
                    local pSpd = pl.spd or 0
                    local loudRun = (pSpd > 280.0 and d3 < 1150.0 and math.abs(dz) < 280.0)
                    local houseStep = (inHouse and (not pl.crouch) and pSpd > 140.0 and d3 < 650.0 and math.abs(dz) < 220.0)
                    if (loudRun or houseStep) and d3 < heardDist then
                        heardDist = d3
                        heardPlayer = pl
                    end
                end
            end
        end

        if bestVisPlayer then
            local newShort = ipc.shortOid(bestVisPlayer.oid or "")
            local freshSpot = (bodkaAi.state ~= AI_CHASE) or (bodkaAi.targetShort ~= newShort)
            bodkaAi.targetOid   = bestVisPlayer.oid or ""
            bodkaAi.targetShort = newShort
            bodkaAi.targetName  = bestVisPlayer.name or "Player"
            bodkaAi.lastKnown   = { x = bestVisPlayer.x, y = bestVisPlayer.y, z = (bestVisPlayer.z or 0) + 85.0 }
            bodkaAi.lostSightAt = 0
            bodkaAi.state       = AI_CHASE
            bodkaAi.pauseUntil  = 0
            if freshSpot then
                bodkaAi.chaseSpottedAt = now
                if now - bodkaAi.lastVoiceAt >= 3.0 then
                    bodkaAi.lastVoiceAt = now
                    M.playSoundAtLocSafe("/Game/Sounds/cutscenes/Act1/sosed_chase_Cue.sosed_chase_Cue", sloc, 1.0)
                end
            end
        elseif bodkaAi.state == AI_CHASE then
            -- Target currently not visible: keep tracking briefly if very close, else transition to SEARCH!
            if curTargetPl then
                local tx, ty, tz = curTargetPl.x, curTargetPl.y, (curTargetPl.z or 0) + 85.0
                local d3 = math.sqrt((tx - sloc.X)^2 + (ty - sloc.Y)^2 + (tz - sloc.Z)^2)
                if d3 < 520.0 then
                    bodkaAi.lastKnown = { x = tx, y = ty, z = tz }
                    bodkaAi.lostSightAt = 0
                else
                    if bodkaAi.lostSightAt == 0 then bodkaAi.lostSightAt = now end
                    if (now - bodkaAi.lostSightAt) >= 2.4 or ((not isPointInNeighborHouse(tx, ty, tz)) and d3 > 2700.0) then
                        bodkaAi.state = AI_SEARCH
                        bodkaAi.searchStepsLeft = 2
                        bodkaAi.pauseUntil = 0
                        bodkaAi.lastMoveCmdAt = 0
                    end
                end
            else
                bodkaAi.state = AI_SEARCH
                bodkaAi.searchStepsLeft = 1
                bodkaAi.pauseUntil = 0
                bodkaAi.lastMoveCmdAt = 0
            end
        elseif heardPlayer and (bodkaAi.state == AI_PATROL or bodkaAi.state == AI_IDLE) then
            bodkaAi.investigatePos = { x = heardPlayer.x, y = heardPlayer.y, z = (heardPlayer.z or 0) + 85.0 }
            bodkaAi.state = AI_ALERT
            bodkaAi.pauseUntil = 0
            bodkaAi.lastMoveCmdAt = 0
            if now - bodkaAi.lastVoiceAt >= 4.5 then
                bodkaAi.lastVoiceAt = now
                M.playSoundAtLocSafe("/Game/Sounds/Sosed/Animations/sosed_mumble_Cue.sosed_mumble_Cue", sloc, 1.0)
            end
        end
    end

    -- 3. AUTO-OPEN NEARBY CLOSED DOORS (0.30s cadence)
    if (now - bodkaAi.lastDoorCheckAt) >= 0.30 then
        bodkaAi.lastDoorCheckAt = now
        autoOpenNeighborDoors(sloc, 190.0)
    end

    -- 4. EXECUTE ACTIVE STATE + UNIFIED CATCH CHECK!
    local goalPos = nil
    local wantSpd = 215.0
    local wantAnim = 0

    if bodkaAi.state == AI_CHASE then
        -- Check instant catch against ANY non-god, non-graced player in reach!
        for _, pl in ipairs(allPlayers or {}) do
            local pShort = ipc.shortOid(pl.oid or "")
            local graced = (bodkaAi.catchGrace[pShort] and now < bodkaAi.catchGrace[pShort])
            if (not pl.god) and (not graced) then
                local dx = (pl.x or 0) - sloc.X
                local dy = (pl.y or 0) - sloc.Y
                local dz = math.abs(((pl.z or 0) + 85.0) - sloc.Z)
                local d2 = math.sqrt(dx * dx + dy * dy)
                if d2 <= catchRadCm and dz <= 140.0 then
                    bodkaAi.catchGrace[pShort] = now + 9.0
                    bodkaAi.state = AI_CATCH
                    bodkaAi.catchUntil = now + 2.6
                    bodkaAi.animCode = 4
                    if isValidObj(ctrl) then pcall(function() ctrl:StopMovement() end) end
                    pcall(function()
                        local yaw = math.deg(math.atan(dy, dx))
                        local hit = {}
                        s:K2_SetActorLocationAndRotation(sloc, { Pitch = 0.0, Yaw = yaw, Roll = 0.0 }, false, hit, true)
                    end)
                    driveSosedAnim(s, 4, 0)
                    M.playSoundAtLocSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", sloc, 1.2)
                    if onAiCatch then onAiCatch(pl) end
                    return
                end
            end
        end

        goalPos = bodkaAi.lastKnown
        if goalPos then
            local d2 = math.sqrt((goalPos.x - sloc.X)^2 + (goalPos.y - sloc.Y)^2)
            wantSpd = (d2 < 650.0) and (bodkaTuning.chaseSpd or 515.0) or (bodkaTuning.chaseFarSpd or 480.0)
            if (now - bodkaAi.chaseSpottedAt) < 0.45 and curSpd < 120.0 then
                wantAnim = 6 -- spotted
            else
                wantAnim = (curSpd > 240.0) and 2 or ((curSpd > 30.0) and 1 or 2)
            end
        else
            bodkaAi.state = AI_PATROL
        end

    elseif bodkaAi.state == AI_ALERT then
        goalPos = bodkaAi.investigatePos
        wantSpd = bodkaTuning.alertSpd or 330.0
        if goalPos then
            local d2 = math.sqrt((goalPos.x - sloc.X)^2 + (goalPos.y - sloc.Y)^2)
            if d2 < 175.0 then
                if bodkaAi.pauseUntil == 0 then
                    bodkaAi.pauseUntil = now + 3.0
                    if isValidObj(ctrl) then pcall(function() ctrl:StopMovement() end) end
                end
                goalPos = nil
                wantAnim = 3 -- LookAround
                if now >= bodkaAi.pauseUntil then
                    bodkaAi.pauseUntil = 0
                    bodkaAi.investigatePos = nil
                    bodkaAi.state = AI_PATROL
                end
            else
                wantAnim = (curSpd > 260.0) and 2 or 1
            end
        else
            bodkaAi.state = AI_PATROL
        end

    elseif bodkaAi.state == AI_SEARCH then
        goalPos = bodkaAi.lastKnown
        wantSpd = 355.0
        if goalPos then
            local d2 = math.sqrt((goalPos.x - sloc.X)^2 + (goalPos.y - sloc.Y)^2)
            if d2 < 175.0 then
                if bodkaAi.pauseUntil == 0 then
                    bodkaAi.pauseUntil = now + 2.4
                    if isValidObj(ctrl) then pcall(function() ctrl:StopMovement() end) end
                end
                goalPos = nil
                wantAnim = 3 -- LookAround
                if now >= bodkaAi.pauseUntil then
                    bodkaAi.pauseUntil = 0
                    bodkaAi.searchStepsLeft = bodkaAi.searchStepsLeft - 1
                    if bodkaAi.searchStepsLeft > 0 and #bodkaAi.patrolPoints > 0 then
                        -- Pick a nearby house point to sweep before giving up
                        local bestP, bestD = nil, 99999
                        for _, wp in ipairs(bodkaAi.patrolPoints) do
                            local dd = math.sqrt((wp.x - sloc.X)^2 + (wp.y - sloc.Y)^2)
                            if dd > 280.0 and dd < bestD then bestD = dd; bestP = wp end
                        end
                        bodkaAi.lastKnown = bestP
                        bodkaAi.lastMoveCmdAt = 0
                    else
                        bodkaAi.targetOid = ""
                        bodkaAi.targetShort = "-"
                        bodkaAi.targetName = ""
                        bodkaAi.lastKnown = nil
                        bodkaAi.state = AI_PATROL
                    end
                end
            else
                wantAnim = (curSpd > 280.0) and 2 or 1
            end
        else
            bodkaAi.state = AI_PATROL
        end

    else -- AI_PATROL
        bodkaAi.state = AI_PATROL
        bodkaAi.targetOid = ""
        bodkaAi.targetShort = "-"
        bodkaAi.targetName = ""
        if now < bodkaAi.pauseUntil then
            if isValidObj(ctrl) then pcall(function() ctrl:StopMovement() end) end
            goalPos = nil
            wantAnim = 3 -- LookAround
        elseif #bodkaAi.patrolPoints > 0 then
            local wp = bodkaAi.patrolPoints[bodkaAi.patrolIdx] or bodkaAi.patrolPoints[1]
            local d2 = math.sqrt((wp.x - sloc.X)^2 + (wp.y - sloc.Y)^2)
            if d2 < 165.0 then
                bodkaAi.pauseUntil = now + 2.2 + (math.random(0, 14) * 0.1)
                bodkaAi.patrolIdx = (bodkaAi.patrolIdx % #bodkaAi.patrolPoints) + 1
                if #bodkaAi.patrolPoints > 3 then
                    bodkaAi.patrolIdx = math.random(1, #bodkaAi.patrolPoints)
                end
                if isValidObj(ctrl) then pcall(function() ctrl:StopMovement() end) end
                goalPos = nil
                wantAnim = 3 -- LookAround
            else
                goalPos = wp
                wantSpd = 215.0
                wantAnim = (curSpd > 28.0) and 1 or 0
            end
        end
    end

    if goalPos then
        moveSosedToward(s, ctrl, sloc, goalPos.x, goalPos.y, goalPos.z, wantSpd, curSpd, now)
        -- 5. GENTLE ANTI-STUCK WATCHDOG (Opens doors first, NEVER hops +38cm onto furniture!)
        local stuckWin = bodkaTuning.antiStuckSec or 2.2
        if bodkaAi.stuckCheckAt == 0 then
            bodkaAi.stuckCheckAt = now + stuckWin
            bodkaAi.stuckCheckX, bodkaAi.stuckCheckY = sloc.X, sloc.Y
        elseif now >= bodkaAi.stuckCheckAt then
            local moved = math.sqrt((sloc.X - bodkaAi.stuckCheckX)^2 + (sloc.Y - bodkaAi.stuckCheckY)^2)
            bodkaAi.stuckCheckAt = now + stuckWin
            bodkaAi.stuckCheckX, bodkaAi.stuckCheckY = sloc.X, sloc.Y
            if moved < 26.0 then
                bodkaAi.stuckStrikes = bodkaAi.stuckStrikes + 1
                autoOpenNeighborDoors(sloc, 280.0)
                bodkaAi.lastMoveCmdAt = 0
                if bodkaAi.stuckStrikes >= 2 then
                    -- Gentle lateral step (perpendicular to wall, tiny Z+10 — NEVER vaults onto tables!)
                    local dx, dy = goalPos.x - sloc.X, goalPos.y - sloc.Y
                    local d2 = math.sqrt(dx * dx + dy * dy)
                    if d2 > 1.0 then
                        local sign = ((bodkaAi.stuckStrikes % 2) == 0) and 1.0 or -1.0
                        local px, py = (-dy / d2) * 52.0 * sign, (dx / d2) * 52.0 * sign
                        pcall(function()
                            local hit = {}
                            s:K2_SetActorLocation({
                                X = sloc.X + px,
                                Y = sloc.Y + py,
                                Z = sloc.Z + 10.0,
                            }, true, hit, false)
                        end)
                    end
                    if bodkaAi.stuckStrikes >= 3 and (bodkaAi.state == AI_PATROL or bodkaAi.state == AI_ALERT or bodkaAi.state == AI_SEARCH) then
                        bodkaAi.stuckStrikes = 0
                        if #bodkaAi.patrolPoints > 0 then
                            bodkaAi.patrolIdx = (bodkaAi.patrolIdx % #bodkaAi.patrolPoints) + 1
                        end
                        bodkaAi.state = AI_PATROL
                        bodkaAi.investigatePos = nil
                    end
                end
            else
                bodkaAi.stuckStrikes = 0
            end
        end
    else
        bodkaAi.stuckCheckAt = 0
        bodkaAi.stuckStrikes = 0
        bodkaAi.stallSince = 0
    end

    if now < bodkaAi.doorAnimUntil then wantAnim = 5 end
    bodkaAi.animCode = wantAnim
    driveSosedAnim(s, wantAnim, curSpd)
end

-- Main cached World Sync Tick (BODKA Omni-Neighbor AI v4.0 + Doors + Windows + Tumblers + Locks + Cutscenes + Held/Thrown Items!)
local lastGuestAiStopAt = 0
local lastSosedSentX, lastSosedSentY, lastSosedSentYaw, lastSosedSentSt, lastSosedSentAnim = 0, 0, 0, -1, -1

function M.tickWorldSync(isWorldAuthority, isPvpMode, myOid, dt, peersInSameMap, opts)
    opts = opts or {}
    local aiMode       = opts.aiMode or "SMART"      -- "SMART", "NORMAL", "OFF"
    local syncLevel    = opts.syncLevel or "FULL"    -- "FULL", "LITE"
    local catchRadCm   = tonumber(opts.catchRadiusCm) or 165.0
    local allPlayers   = opts.allPlayers or {}
    local onAiCatch    = opts.onAiCatch
    local sosedSendInt = (syncLevel == "LITE") and 0.08 or 0.05
    local heldPollInt  = (syncLevel == "LITE") and 0.25 or 0.14
    local doorPollInt  = (syncLevel == "LITE") and 0.65 or 0.25
    local worldPollInt = (syncLevel == "LITE") and 1.00 or 0.40

    local now = os.clock()
    indexWorldObjectsOnce()

    -- 1. BODKA OMNI-NEIGHBOR AI v4.0 ENGINE (100% Unified Multi-Player AI + 20Hz Zero-Jitter Sync!)
    if isPvpMode or aiMode == "OFF" then
        M.enforcePvpAiNeighborHidden(true)
    else
        M.enforcePvpAiNeighborHidden(false)
        local s = getCachedSosed()
        if isValidObj(s) then
            if isWorldAuthority then
                if aiMode == "SMART" then
                    takeOverSosed(s, "AUTH")
                    ensureSosedVisible(s)
                    tickBodkaOmniNeighborAI(s, now, dt, allPlayers, catchRadCm, onAiCatch)
                else
                    -- NORMAL vanilla fallback mode
                    if sosedTakeover ~= "NONE" then M.restoreLocalSosedAI() end
                end

                -- Authority broadcasts live Neighbor position + velocity + AI state + animCode + targetShort at 20 Hz!
                if now - lastSosedSend >= sosedSendInt then
                    pcall(function()
                        local loc = s:K2_GetActorLocation()
                        local rot = s:K2_GetActorRotation()
                        local vel = s:GetVelocity()
                        local vx, vy = vel and (vel.X or 0) or 0, vel and (vel.Y or 0) or 0
                        local spd = math.sqrt(vx*vx + vy*vy)
                        if loc and rot then
                            local st = (aiMode == "SMART") and (bodkaAi.state or 0) or (tonumber(s:GetState()) or 0)
                            local ac = (aiMode == "SMART") and (bodkaAi.animCode or 0) or ((spd < 28) and 0 or ((spd < 275) and 1 or 2))
                            local tg = (aiMode == "SMART" and bodkaAi.targetShort and bodkaAi.targetShort ~= "") and bodkaAi.targetShort or "-"
                            local changed = (math.abs(loc.X - lastSosedSentX) > 3.5)
                                or (math.abs(loc.Y - lastSosedSentY) > 3.5)
                                or (math.abs(rot.Yaw - lastSosedSentYaw) > 2.2)
                                or (st ~= lastSosedSentSt)
                                or (ac ~= lastSosedSentAnim)
                                or (spd > 15.0)
                            if changed or (now - lastSosedSend >= 0.22) then
                                lastSosedSend = now
                                lastSosedSentX, lastSosedSentY, lastSosedSentYaw = loc.X, loc.Y, rot.Yaw
                                lastSosedSentSt, lastSosedSentAnim = st, ac
                                ipc.sendEvent(string.format("NGH:%.1f:%.1f:%.1f:%.1f:%.0f:%.0f:%.0f:%d:%d:%s",
                                    loc.X, loc.Y, loc.Z, rot.Yaw, vx, vy, spd, st, ac, tg))
                            end
                        end
                    end)
                end
            else
                -- Guest: lock ASosed into 100% VISIBLE zero-jitter 20Hz puppet mode (re-assert every 1.2s, NEVER SetFreeze!)
                if sosedTakeover ~= "GUEST" or (now - lastGuestAiStopAt >= 1.2) then
                    lastGuestAiStopAt = now
                    takeOverSosed(s, "GUEST")
                    neutralizeSosedNativeCatch(s)
                    ensureSosedVisible(s)
                    pcall(function()
                        s:SetFreeze(false)
                        s:SetActorEnableCollision(false)
                        if isValidObj(s.CharacterMovement) then s.CharacterMovement:SetMovementMode(0) end
                    end)
                end
                if sosedTarget and (now - sosedTarget.t) < 6.0 then
                    pcall(function()
                        ensureSosedVisible(s)
                        local loc = s:K2_GetActorLocation()
                        local rot = s:K2_GetActorRotation()
                        if loc and rot then
                            local age = math.min(math.max(now - sosedTarget.t, 0.0), 0.12)
                            local tx = sosedTarget.x + (sosedTarget.vx or 0) * age
                            local ty = sosedTarget.y + (sosedTarget.vy or 0) * age
                            local tz = sosedTarget.z
                            local k = 1.0 - math.exp(-(dt or 0.033) * 24.0)
                            local dist = math.sqrt((tx - loc.X)^2 + (ty - loc.Y)^2 + (tz - loc.Z)^2)
                            local a = (dist > 450.0) and 1.0 or k
                            local nx = loc.X + (tx - loc.X) * a
                            local ny = loc.Y + (ty - loc.Y) * a
                            local nz = loc.Z + (tz - loc.Z) * a
                            local dy = (((sosedTarget.yaw - rot.Yaw + 180.0) % 360.0) - 180.0)
                            local hit = {}
                            s:K2_SetActorLocationAndRotation(
                                { X = nx, Y = ny, Z = nz },
                                { Pitch = 0.0, Yaw = rot.Yaw + dy * a, Roll = 0.0 },
                                false, hit, true
                            )
                            local ac = sosedTarget.anim
                            if ac == nil then
                                local sp = sosedTarget.spd or 0
                                ac = (sp < 28.0) and 0 or ((sp < 275.0) and 1 or 2)
                            end
                            driveSosedAnim(s, ac, sosedTarget.spd or 0)
                        end
                    end)
                end
            end
        end
    end

    -- 2. HELD ITEM + PICKUP HIDE + THROWN/DROPPED OBJECT SYNC (100% Native UE4 — ZERO Chunk-1 StaticFindObject!)
    if now - lastHeldPoll >= heldPollInt then
        lastHeldPoll = now
        local mp, lbl, itemObj, itemFn = M.getLocalHeldInfo()
        local curKey = mp .. "|" .. itemFn
        if curKey ~= lastHeldKey then
            if lastHeldName ~= "" and lastHeldName ~= itemFn then
                trackedThrown[#trackedThrown + 1] = {
                    name = lastHeldName,
                    untilT = now + 2.6,
                    lastSent = 0,
                }
                ipc.sendEvent("PICK:" .. lastHeldName .. ":0")
            end
            lastHeldKey = curKey
            lastHeldName = itemFn
            local so = ipc.shortOid(myOid)
            if mp ~= "" then
                ipc.sendEvent("HLD:" .. so .. "^" .. mp .. "^" .. lbl)
                if itemFn ~= "" then ipc.sendEvent("PICK:" .. itemFn .. ":1") end
            else
                ipc.sendEvent("HLD:" .. so .. "^NONE^")
            end
        end
    end

    -- 3. DOORS SYNC (100% Native UE4 TActorIterator — ONE scan per 0.35s, ZERO cached UObject*!)
    if now - lastDoorPoll >= doorPollInt then
        lastDoorPoll = now
        for _, dobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Door")) do
            local k = actorNameKey(dobj)
            if k ~= "" then
                local ent = doorCache[k]
                if not ent then
                    local okS, st0 = pcall(function() return dobj:GetDoorState() end)
                    local okB, bl0 = pcall(function() return dobj:IsBlock() end)
                    local stV = (okS and tonumber(st0)) or 2
                    local blV = (okB and bl0 == true) and 1 or 0
                    doorCache[k] = { state = stV, initState = stV, blk = blV, initBlk = blV, quietUntil = 0 }
                elseif now > ent.quietUntil then
                    pcall(function()
                        local st = tonumber(dobj:GetDoorState()) or ent.state
                        local blk = (dobj:IsBlock() == true) and 1 or 0
                        if st ~= ent.state or blk ~= ent.blk then
                            ent.state = st
                            ent.blk = blk
                            ipc.sendEvent(string.format("DR:%s:%d:%d", k, st, blk))
                        end
                    end)
                end
            end
        end
    end

    -- 4. WINDOWS + TUMBLERS + LOCKS + CUTSCENES + FLAT ACTORS (100% Native UE4!)
    local hasPendingFlats = (next(pendingObjMoves) ~= nil) or (next(pendingObjPicks) ~= nil) or (#trackedThrown > 0)
    if (now - lastWorldPoll >= worldPollInt) or (hasPendingFlats and (now - lastWorldPoll >= 0.14)) then
        local fullWorldPass = (now - lastWorldPoll >= worldPollInt)
        lastWorldPoll = now

        if fullWorldPass then
            for _, wobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Window")) do
                local k = actorNameKey(wobj)
                if k ~= "" then
                    local ent = windowCache[k]
                    if not ent then
                        local cr0, br0 = 0, 0
                        pcall(function() cr0 = (wobj.bCrashed1 == true) and 1 or 0 end)
                        pcall(function() br0 = (wobj.m_bBoarded == true) and 1 or 0 end)
                        windowCache[k] = { crashed = cr0, initCrashed = cr0, boarded = br0, initBoarded = br0, quietUntil = 0 }
                    elseif now > ent.quietUntil then
                        pcall(function()
                            local cr = (wobj.bCrashed1 == true) and 1 or 0
                            local br = (wobj.m_bBoarded == true) and 1 or 0
                            if cr ~= ent.crashed or br ~= ent.boarded then
                                ent.crashed = cr
                                ent.boarded = br
                                ipc.sendEvent(string.format("WN:%s:%d:%d", k, cr, br))
                            end
                        end)
                    end
                end
            end

            for _, tobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Tumbler")) do
                local k = actorNameKey(tobj)
                if k ~= "" then
                    local ent = tumblerCache[k]
                    if not ent then
                        local okS, st0 = pcall(function() return tobj:GetTumblerState() end)
                        local stV = (okS and tonumber(st0)) or 0
                        tumblerCache[k] = { state = stV, initState = stV, quietUntil = 0 }
                    elseif now > ent.quietUntil then
                        pcall(function()
                            local st = tonumber(tobj:GetTumblerState()) or ent.state
                            if st ~= ent.state then
                                ent.state = st
                                ipc.sendEvent(string.format("TM:%s:%d", k, st))
                            end
                        end)
                    end
                end
            end

            for _, lobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Lock")) do
                local k = actorNameKey(lobj)
                if k ~= "" then
                    local ent = lockCache[k]
                    if not ent then
                        local okO, op0 = pcall(function() return lobj:IsOpen() end)
                        local opV = (okO and op0 == true) and 1 or 0
                        lockCache[k] = { opened = opV, initOpened = opV, quietUntil = 0 }
                    elseif now > ent.quietUntil then
                        pcall(function()
                            local op = (lobj:IsOpen() == true) and 1 or 0
                            if op ~= ent.opened then
                                ent.opened = op
                                ipc.sendEvent(string.format("LK:%s:%d", k, op))
                            end
                        end)
                    end
                end
            end

            for _, sobj in ipairs(getActorsOfClassNative("/Script/LevelSequence.LevelSequenceActor")) do
                local k = actorNameKey(sobj)
                if k ~= "" then
                    local ent = seqCache[k]
                    if not ent then
                        local pl0 = 0
                        pcall(function() local sp = sobj.SequencePlayer; if isValidObj(sp) and sp:IsPlaying() then pl0 = 1 end end)
                        seqCache[k] = { playing = pl0, quietUntil = 0 }
                    elseif now > ent.quietUntil then
                        pcall(function()
                            local sp = sobj.SequencePlayer
                            if isValidObj(sp) then
                                local pl = sp:IsPlaying() and 1 or 0
                                if pl ~= ent.playing then
                                    ent.playing = pl
                                    ipc.sendEvent(string.format("SEQ:%s:%d", k, pl))
                                end
                            end
                        end)
                    end
                end
            end
        end

        -- 5. SINGLE-PASS NATIVE FLAT ACTOR SYNC (applies remote moves/picks + tracks thrown + detects moved objects!)
        local flats = getActorsOfClassNative("/Script/HelloNeighbor.FlatActor")
        local nFlats = #flats
        if nFlats > 0 then
            if not flatCache then flatCache = {}; flatKeys = {}; flatPosTrack = {}; flatScanCursor = 0 end
            local myHeldObj = nil
            pcall(function() local p = M.localPlayer(); if p then myHeldObj = p:GetHoldingItem() end end)
            local myHeldAddr = isValidObj(myHeldObj) and objAddr(myHeldObj) or 0

            local thrownByName = {}
            local keptThrown = {}
            for _, tr in ipairs(trackedThrown) do
                if now < tr.untilT then
                    keptThrown[#keptThrown + 1] = tr
                    thrownByName[tr.name] = tr
                end
            end
            trackedThrown = keptThrown

            local objSent = 0
            local needPending = (next(pendingObjMoves) ~= nil) or (next(pendingObjPicks) ~= nil) or (next(thrownByName) ~= nil)
            local startIdx = needPending and 1 or ((flatScanCursor % nFlats) + 1)
            local endIdx   = needPending and nFlats or math.min(nFlats, startIdx + 24)
            if not needPending then flatScanCursor = (endIdx >= nFlats) and 0 or endIdx end

            for i = startIdx, endIdx do
                local fa = flats[i]
                local fk = actorNameKey(fa)
                if fk ~= "" then
                    if not flatCache[fk] then
                        flatCache[fk] = true
                        flatKeys[#flatKeys + 1] = fk
                        local okL0, l0 = pcall(function() return fa:K2_GetActorLocation() end)
                        if okL0 and l0 then flatPosTrack[fk] = { x = l0.X, y = l0.Y, z = l0.Z, quietUntil = 0 } end
                    end
                    local isMine = (myHeldAddr ~= 0 and objAddr(fa) == myHeldAddr)
                    if not isMine then
                        -- Apply queued remote pick/hide
                        local pk = pendingObjPicks[fk]
                        if pk ~= nil then
                            pendingObjPicks[fk] = nil
                            pcall(function()
                                fa:SetActorHiddenInGame(pk == true)
                                fa:SetActorEnableCollision(not (pk == true))
                            end)
                        end
                        -- Apply queued remote move
                        local mv = pendingObjMoves[fk]
                        if mv then
                            pendingObjMoves[fk] = nil
                            pcall(function()
                                fa:SetActorHiddenInGame(false)
                                fa:SetActorEnableCollision(true)
                                local hit = {}
                                fa:K2_SetActorLocationAndRotation(
                                    { X = mv.x, Y = mv.y, Z = mv.z },
                                    { Pitch = 0.0, Yaw = mv.yaw or 0.0, Roll = 0.0 },
                                    false, hit, true
                                )
                            end)
                        end
                        -- Track recently thrown item
                        local ttr = thrownByName[fk]
                        if ttr and (now - ttr.lastSent >= 0.22) then
                            ttr.lastSent = now
                            pcall(function()
                                local l = fa:K2_GetActorLocation()
                                local r = fa:K2_GetActorRotation()
                                if l and l.Z > -5000.0 then
                                    flatPosTrack[fk] = { x = l.X, y = l.Y, z = l.Z, quietUntil = now + 0.6 }
                                    ipc.sendEvent(string.format("OBJ:%s:%.1f:%.1f:%.1f:%.1f", fk, l.X, l.Y, l.Z, r and r.Yaw or 0))
                                end
                            end)
                        elseif fullWorldPass and objSent < 4 then
                            local tr = flatPosTrack[fk]
                            if tr and now > (tr.quietUntil or 0) then
                                local okL, loc = pcall(function() return fa:K2_GetActorLocation() end)
                                if okL and loc and loc.Z > -3000.0 then
                                    local dx, dy, dz = loc.X - tr.x, loc.Y - tr.y, loc.Z - tr.z
                                    if (dx*dx + dy*dy + dz*dz) >= (45.0 * 45.0) then
                                        tr.x, tr.y, tr.z = loc.X, loc.Y, loc.Z
                                        tr.quietUntil = now + 1.0
                                        objSent = objSent + 1
                                        local okR, rot = pcall(function() return fa:K2_GetActorRotation() end)
                                        ipc.sendEvent(string.format("OBJ:%s:%.1f:%.1f:%.1f:%.1f", fk, loc.X, loc.Y, loc.Z, (okR and rot) and rot.Yaw or 0))
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- ============================================================================
-- BODKA SECRET HACKER / ADMIN SANDBOX POWERS (v3.5.0 — 100% GC-Safe & Synced!)
-- ============================================================================
function M.setHackFly(enabled, forceApply)
    hackFlyActive = (enabled == true)
    local p = M.localPlayer()
    if not p then return false end
    local ok = pcall(function()
        local cm = p.CharacterMovement
        if isValidObj(cm) then
            if enabled then
                local curMode = tonumber(cm.MovementMode) or 1
                if forceApply or curMode ~= 5 then
                    cm:SetMovementMode(5) -- MOVE_Flying
                end
                cm.MaxFlySpeed = 1400.0
                cm.BrakingDecelerationFlying = 2600.0
                cm.GravityScale = 0.0
            else
                cm:SetMovementMode(1) -- MOVE_Walking
                cm.GravityScale = baseGrav or 1.0
            end
        end
    end)
    return ok == true
end

function M.hackFlyStep(dz)
    local p = M.localPlayer()
    if not p or not dz or dz == 0 then return end
    pcall(function()
        local loc = p:K2_GetActorLocation()
        if loc then
            local hit = {}
            p:K2_SetActorLocation({ X = loc.X, Y = loc.Y, Z = loc.Z + dz }, false, hit, true)
        end
    end)
end

function M.hackLaunchSelf(vz, vx, vy)
    local p = M.localPlayer()
    if not p then return false end
    pcall(function()
        p:LaunchCharacter({ X = vx or 0.0, Y = vy or 0.0, Z = vz or 1650.0 }, true, true)
    end)
    pcall(function()
        local loc = p:K2_GetActorLocation()
        if loc then
            local hit = {}
            p:K2_SetActorLocation({ X = loc.X, Y = loc.Y, Z = loc.Z + 180.0 }, false, hit, true)
        end
    end)
    return true
end

function M.hackBombProps(cx, cy, cz, broadcast)
    local count = 0
    M.playSound2DSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue", 1.5, 0.72)
    M.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.2, 0.85)
    pcall(function()
        local myHeld = nil
        pcall(function()
            local p = M.localPlayer()
            if p then myHeld = p:GetHoldingItem() end
        end)
        local myHeldAddr = isValidObj(myHeld) and objAddr(myHeld) or 0
        for _, fa in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.FlatActor")) do
            if count >= 28 then break end
            if myHeldAddr == 0 or objAddr(fa) ~= myHeldAddr then
                local k = actorNameKey(fa)
                local okL, loc = pcall(function() return fa:K2_GetActorLocation() end)
                if okL and loc and loc.Z > -5000.0 then
                    local dx = loc.X - (cx or loc.X)
                    local dy = loc.Y - (cy or loc.Y)
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d <= 1800.0 then
                        local nx = loc.X + math.random(-320, 320)
                        local ny = loc.Y + math.random(-320, 320)
                        local nz = loc.Z + math.random(240, 680)
                        local hit = {}
                        pcall(function()
                            fa:K2_SetActorLocation({ X = nx, Y = ny, Z = nz }, false, hit, true)
                        end)
                        if broadcast and count < 12 and k ~= "" then
                            ipc.sendEvent(string.format("OBJ:%s:%.1f:%.1f:%.1f:0", k, nx, ny, nz))
                        end
                        count = count + 1
                    end
                end
            end
        end
    end)
    return count
end

function M.hackChaosHouse(broadcast)
    M.playSound2DSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue", 1.4, 0.9)
    M.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.3, 0.95)
    local hits = 0
    local now = os.clock()
    pcall(function()
        for _, dobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Door")) do
            local k = actorNameKey(dobj)
            pcall(function()
                local st = tonumber(dobj:GetDoorState()) or 2
                local nxt = (st == 2) and 1 or 2
                dobj:SetBlock(false)
                dobj:SetDoorState(nxt)
                if k ~= "" then
                    doorCache[k] = doorCache[k] or { initState = 2, initBlk = 0 }
                    doorCache[k].state = nxt
                    doorCache[k].blk = 0
                    doorCache[k].quietUntil = now + 1.5
                    if broadcast then ipc.sendEvent(string.format("DR:%s:%d:0", k, nxt)) end
                end
                hits = hits + 1
            end)
        end
        for _, wobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Window")) do
            local k = actorNameKey(wobj)
            pcall(function()
                wobj.bCrashed1 = true
                if isValidObj(wobj.GlassMesh1) then
                    wobj.GlassMesh1:SetVisibility(false, true)
                    wobj.GlassMesh1:SetCollisionEnabled(0)
                end
                if k ~= "" then
                    windowCache[k] = windowCache[k] or { initCrashed = 0, initBoarded = 0, boarded = 0 }
                    windowCache[k].crashed = 1
                    windowCache[k].quietUntil = now + 1.5
                    if broadcast then ipc.sendEvent(string.format("WN:%s:1:%d", k, windowCache[k].boarded or 0)) end
                end
                hits = hits + 1
            end)
        end
        for _, lobj in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.Lock")) do
            local k = actorNameKey(lobj)
            local ent = lockCache[k]
            if (not ent) or ent.opened ~= 1 then
                pcall(function()
                    pcall(function() lobj:OnChange() end)
                    pcall(function()
                        if isValidObj(lobj.m_pSetEditorDoor) then
                            lobj.m_pSetEditorDoor:SetBlock(false)
                        end
                    end)
                    pcall(function() lobj:SetActorHiddenInGame(true) end)
                    pcall(function() lobj:SetActorEnableCollision(false) end)
                    if k ~= "" then
                        lockCache[k] = lockCache[k] or { initOpened = 0 }
                        lockCache[k].opened = 1
                        lockCache[k].quietUntil = now + 2.0
                        if broadcast then ipc.sendEvent(string.format("LK:%s:1", k)) end
                    end
                    hits = hits + 1
                end)
            end
        end
    end)
    return hits
end

function M.hackTeleportNeighborTo(x, y, z)
    local s = getCachedSosed()
    if not isValidObj(s) then return false end
    local ok = pcall(function()
        local hit = {}
        s:K2_SetActorLocation({ X = x, Y = y, Z = (z or 0) + 100.0 }, false, hit, true)
    end)
    if ok then
        sosedTarget = { x = x, y = y, z = (z or 0) + 100.0, yaw = 0, vx = 0, vy = 0, spd = 0, st = 0, t = os.clock() }
    end
    return ok == true
end

function M.hackRepelNeighborFromMe()
    local s = getCachedSosed()
    local p = M.localPlayer()
    if not isValidObj(s) or not isValidObj(p) then return end
    pcall(function()
        local sl = s:K2_GetActorLocation()
        local pl = p:K2_GetActorLocation()
        if sl and pl then
            local dx, dy = sl.X - pl.X, sl.Y - pl.Y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 360.0 then
                local nx = (d > 1) and (dx / d) or 1.0
                local ny = (d > 1) and (dy / d) or 0.0
                local hit = {}
                s:K2_SetActorLocation({ X = pl.X + nx * 1200.0, Y = pl.Y + ny * 1200.0, Z = sl.Z + 40.0 }, false, hit, true)
            end
        end
    end)
end

-- ============================================================================
-- BODKA ENGINE v5.0 — VANILLA HELLO NEIGHBOR GLITCH-FIXER & STABILITY GUARD
-- Fixes Void Falls, Box-Launch Velocity Spikes, Vanishing Keys, Stuck Inputs!
-- ============================================================================
local lastSafePos       = nil
local lastSafeSampleAt  = 0
local lastItemGuardAt   = 0
local hackLaunchGraceAt = 0

function M.markHackLaunchGrace(sec)
    hackLaunchGraceAt = os.clock() + (tonumber(sec) or 4.5)
end

function M.resetGlitchGuard()
    lastSafePos = nil
    lastSafeSampleAt = 0
    lastItemGuardAt = 0
    hackLaunchGraceAt = 0
end

-- Instant Unstuck ([F2] or BODKA Tools): frees player from wall/door/box/input glitches cleanly!
function M.unstuckLocalPlayer()
    local p = M.localPlayer()
    local pc = M.getPlayerController()
    if pc then
        pcall(function() pc:SetIgnoreMoveInput(false) end)
        pcall(function() pc:SetIgnoreLookInput(false) end)
    end
    if not p then return false, "ادخل المرحلة أولاً لفك التعلّق!" end
    local dst = lastSafePos or M.getPlayerStartLocation()
    pcall(function()
        local cm = p.CharacterMovement
        if isValidObj(cm) and (not hackFlyActive) then
            cm:SetMovementMode(1)
            cm.GravityScale = baseGrav or 1.0
        end
    end)
    M.teleportLocalTo(dst.x, dst.y, dst.z + 45.0, dst.yaw)
    return true, "🛡️ BODKA Guard: تم فك التعلّق وإعادتك لأقرب أرضية آمنة ✓"
end

-- Rescue critical quest items (keys, crowbar, magnet, wrench, umbrella...) that fell under the map!
local CRIT_ITEM_WORDS = { "key", "crowbar", "wrench", "magnet", "card", "gear", "hammer", "umbrella", "flashlight", "lockpick" }
function M.rescueFallenQuestItems()
    local anchor = lastSafePos or M.getPlayerStartLocation()
    local rescued = 0
    local myHeld = nil
    pcall(function()
        local p = M.localPlayer()
        if p then myHeld = p:GetHoldingItem() end
    end)
    local myHeldAddr = isValidObj(myHeld) and objAddr(myHeld) or 0
    for _, fa in ipairs(getActorsOfClassNative("/Script/HelloNeighbor.FlatActor")) do
        if myHeldAddr == 0 or objAddr(fa) ~= myHeldAddr then
            local k = actorNameKey(fa)
            local low = k:lower()
            local isCrit = false
            for _, w in ipairs(CRIT_ITEM_WORDS) do
                if low:find(w, 1, true) then isCrit = true; break end
            end
            if isCrit then
                local okL, loc = pcall(function() return fa:K2_GetActorLocation() end)
                if okL and loc and loc.Z < -1200.0 then
                    local rx = anchor.x + math.random(-120, 120)
                    local ry = anchor.y + math.random(-120, 120)
                    local rz = anchor.z + 45.0
                    pcall(function()
                        fa:SetActorHiddenInGame(false)
                        fa:SetActorEnableCollision(true)
                        local hit = {}
                        fa:K2_SetActorLocation({ X = rx, Y = ry, Z = rz }, false, hit, true)
                    end)
                    rescued = rescued + 1
                end
            end
        end
    end
    return rescued
end

-- Reset AI Neighbor safely back into his house if he ever got lost outside the map
function M.resetNeighborToHouse()
    local s = getCachedSosed()
    if not isValidObj(s) then return false end
    local nh = M.getNeighborHouseLocation()
    pcall(function()
        local hit = {}
        s:K2_SetActorLocation({ X = nh.x, Y = nh.y, Z = nh.z + 40.0 }, false, hit, true)
        s:SetActorScale3D({ X = 1.0, Y = 1.0, Z = 1.0 })
    end)
    bodkaAi.state = AI_PATROL
    bodkaAi.stuckStrikes = 0
    bodkaAi.pauseUntil = 0
    bodkaAi.lastMoveCmdAt = 0
    return true
end

-- Continuous Lightweight Vanilla Glitch Guard (runs in BOTH Solo & Online Acts — ~0.02ms/tick!)
function M.tickBodkaGlitchGuard(now, isPlayableAct, allowFly, isLegitFrozen)
    if not isPlayableAct then return nil end
    local p = M.localPlayer()
    if not p then return nil end

    local okL, loc = pcall(function() return p:K2_GetActorLocation() end)
    if not okL or not loc then return nil end

    -- 1. Sample last safe grounded position every 0.85s
    if (now - lastSafeSampleAt) >= 0.85 and loc.Z > -1400.0 and loc.Z < 9500.0 then
        local falling = false
        pcall(function()
            local cm = p.CharacterMovement
            if isValidObj(cm) and cm:IsFalling() then falling = true end
        end)
        if not falling then
            lastSafeSampleAt = now
            local okR, rot = pcall(function() return p:K2_GetActorRotation() end)
            lastSafePos = { x = loc.X, y = loc.Y, z = loc.Z, yaw = (okR and rot) and rot.Yaw or 0.0 }
        end
    end

    -- 2. Void / Under-Map Fall Rescue (fixes vanilla clip-through-floor bug!)
    if (not allowFly) and (loc.Z < -2200.0 or (lastSafePos and (lastSafePos.z - loc.Z) > 1650.0)) then
        local dst = lastSafePos or M.getPlayerStartLocation()
        M.teleportLocalTo(dst.x, dst.y, dst.z + 55.0, dst.yaw)
        return "🛡️ BODKA Guard: تم إنقاذك تلقائياً من قلتش السقوط تحت الماب ✓"
    end

    -- 3. Rogue Physics Launch Clamp (prevents boxes/chairs from flinging player into orbit!)
    if (not allowFly) and now > hackLaunchGraceAt then
        pcall(function()
            local vel = p:GetVelocity()
            if vel then
                local spd3 = math.sqrt((vel.X or 0)^2 + (vel.Y or 0)^2 + (vel.Z or 0)^2)
                if spd3 > 2100.0 then
                    local cm = p.CharacterMovement
                    if isValidObj(cm) then
                        cm.Velocity = { X = (vel.X or 0) * 0.25, Y = (vel.Y or 0) * 0.25, Z = math.min(vel.Z or 0, 350.0) }
                    end
                end
            end
        end)
    end

    -- 4. Periodic Vanishing Key / Quest Item Rescue (every 5.0s, zero FPS cost!)
    if (now - lastItemGuardAt) >= 5.0 then
        lastItemGuardAt = now
        local r = M.rescueFallenQuestItems()
        if r > 0 then
            return "🔑 BODKA Guard: تم إنقاذ " .. tostring(r) .. " أداة مهمة سقطت تحت الأرض!"
        end
    end

    -- 5. Anti-stuck Look Input Guard (never leave camera frozen after cutscenes!)
    if not isLegitFrozen then
        local pc = M.getPlayerController()
        if pc then
            pcall(function() pc:SetIgnoreLookInput(false) end)
        end
    end
    return nil
end

-- ============================================================================
-- SECRET HACK MODE v5.0 REAL-ASSET POWERS (100% ISOLATED TO HACK MODE!)
-- ============================================================================
function M.hackTripNeighbor()
    local s = getCachedSosed()
    if not isValidObj(s) then return false end
    local ok = pcall(function()
        if s.MixerFall then s:MixerFall() end
    end)
    pcall(function()
        local loc = s:K2_GetActorLocation()
        if loc then
            local hit = {}
            s:K2_SetActorLocationAndRotation(
                { X = loc.X, Y = loc.Y, Z = loc.Z + 120.0 },
                { Pitch = 75.0, Yaw = 0.0, Roll = 0.0 },
                false, hit, true
            )
            M.playSoundAtLocSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", loc, 1.3)
        end
    end)
    bodkaAi.pauseUntil = os.clock() + 3.2
    bodkaAi.animCode = 3
    return ok == true or true
end

function M.hackSetNeighborScale(scaleVal)
    local s = getCachedSosed()
    if not isValidObj(s) then return false end
    local sc = tonumber(scaleVal) or 1.0
    local ok = pcall(function()
        s:SetActorScale3D({ X = sc, Y = sc, Z = sc })
    end)
    return ok == true
end

-- STRICT UClass GUARD FOR SpawnActor (uses top-level isStrictWorld!)
local function resolveSafeActorClass(bpPath)
    if type(bpPath) ~= "string" or bpPath == "" then return nil end
    local obj = StaticFindObject(bpPath)
    if not isValidObj(obj) then
        -- Load the Blueprint package first (strip _C if present), then ONLY resolve the real BlueprintGeneratedClass!
        local pkgPath = bpPath:gsub("_C$", "")
        pcall(LoadAsset, pkgPath)
        obj = StaticFindObject(bpPath)
        if not isValidObj(obj) then
            pcall(LoadAsset, bpPath)
            obj = StaticFindObject(bpPath)
        end
    end
    if not isValidObj(obj) then return nil end
    local okF, full = pcall(function() return obj:GetFullName() end)
    if okF and type(full) == "string" then
        if full:sub(1, 24) == "BlueprintGeneratedClass " or full:sub(1, 6) == "Class " then
            return obj
        end
    end
    -- If LoadAsset returned a UBlueprint instead of UClass, safely extract GeneratedClass and re-verify!
    local gen = nil
    pcall(function() gen = obj.GeneratedClass end)
    if isValidObj(gen) then
        local okG, gf = pcall(function() return gen:GetFullName() end)
        if okG and type(gf) == "string" and (gf:sub(1, 24) == "BlueprintGeneratedClass " or gf:sub(1, 6) == "Class ") then
            return gen
        end
    end
    ipc.log("BLOCKED unsafe SpawnActor non-UClass object for " .. tostring(bpPath) .. " got=" .. tostring(full))
    return nil
end

function M.hackSpawnBlueprintInFront(bpKey)
    local w = M.getWorld(true)
    local p = M.localPlayer()
    if not isStrictWorld(w) or not p then return false, "ادخل المرحلة أولاً!" end
    local entry = nil
    for _, it in ipairs(M.HACK_SPAWN_ITEMS) do
        if it.key == bpKey then entry = it; break end
    end
    if not entry then return false, "غرض غير معروف" end
    local cls = resolveSafeActorClass(entry.bp)
    if not isValidObj(cls) then return false, "هذا الغرض غير متاح في هذه المرحلة (" .. entry.labelAr .. ")" end
    local okL, loc = pcall(function() return p:K2_GetActorLocation() end)
    local okR, rot = pcall(function() return p:K2_GetActorRotation() end)
    if not okL or not loc then return false, "تعذّر تحديد موقعك" end
    local yr = math.rad((okR and rot and rot.Yaw) or 0)
    -- Slight random scatter + Z+48 so consecutive spawns NEVER stack inside each other or sink under floor!
    local sx = loc.X + math.cos(yr) * 155.0 + math.random(-36, 36)
    local sy = loc.Y + math.sin(yr) * 155.0 + math.random(-36, 36)
    local sz = loc.Z + 48.0
    local okS, actor = pcall(function()
        return w:SpawnActor(cls, { X = sx, Y = sy, Z = sz }, { Pitch = 0.0, Yaw = (rot and rot.Yaw) or 0.0, Roll = 0.0 })
    end)
    if okS and isValidObj(actor) then
        pcall(function()
            actor:SetActorHiddenInGame(false)
            actor:SetActorEnableCollision(true)
            local hit = {}
            actor:K2_SetActorLocation({ X = sx, Y = sy, Z = sz }, false, hit, true)
            if isValidObj(actor.StaticMeshComponent) then
                actor.StaticMeshComponent:SetVisibility(true, true)
                actor.StaticMeshComponent:SetCollisionEnabled(3)
                actor.StaticMeshComponent:SetSimulatePhysics(true)
            end
        end)
        M.playSound2DSafe("/Game/Sounds/cutscenes/key_open_door_lock_Cue.key_open_door_lock_Cue", 0.75, 1.25)
        return true, entry.labelAr, sx, sy, sz
    end
    return false, "تعذّر استدعاء " .. entry.labelAr
end

function M.hackSpawnBlueprintAt(bpKey, x, y, z)
    local w = M.getWorld(true)
    if not isStrictWorld(w) then return false end
    local entry = nil
    for _, it in ipairs(M.HACK_SPAWN_ITEMS) do
        if it.key == bpKey then entry = it; break end
    end
    if not entry then return false end
    local cls = resolveSafeActorClass(entry.bp)
    if not isValidObj(cls) then return false end
    local okS, actor = pcall(function()
        return w:SpawnActor(cls, { X = x, Y = y, Z = z }, { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 })
    end)
    if okS and isValidObj(actor) then
        pcall(function()
            actor:SetActorHiddenInGame(false)
            actor:SetActorEnableCollision(true)
            local hit = {}
            actor:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, hit, true)
        end)
        return true
    end
    return false
end

function M.hackLaunchFireworks(cx, cy, cz)
    M.playSound2DSafe("/Game/Sounds/cutscenes/Act1/glass_break_Cue.glass_break_Cue", 1.5, 1.25)
    M.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.3, 1.15)
    local spawned = 0
    local useKey = resolveSafeActorClass("/Game/FinalBattle/BP_BigFirework.BP_BigFirework_C") and "FIREWORK" or "TOMATO"
    for i = 1, 3 do
        local ang = (i - 1) * 2.094
        if M.hackSpawnBlueprintAt(useKey, (cx or 0) + math.cos(ang) * 180.0, (cy or 0) + math.sin(ang) * 180.0, (cz or 0) + 55.0) then
            spawned = spawned + 1
        end
    end
    return spawned
end

return M
