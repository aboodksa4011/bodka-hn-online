-- BODKA Hello Neighbor Online — Fast In-Process Named Pipe IPC & Profile Storage
local M = {}

M.OFFICIAL_ROOM_ID = "srv_fba487e461"
M.OFFICIAL_CODE    = "BDK-N5BN"
M.DIAG_ROOM_ID     = "rm_526010eb9c"

local tx = nil
local rx = nil
local lastConnectTry = 0
local logPath = "bodka_hn.log"

function M.log(msg)
    local f = io.open(logPath, "a")
    if f then
        f:write(os.date("%H:%M:%S ") .. tostring(msg) .. "\n")
        f:close()
    end
    print("[BODKA-HN] " .. tostring(msg))
end

function M.resetLog()
    local f = io.open(logPath, "w")
    if f then
        f:write("=== BODKA HELLO NEIGHBOR ONLINE LOG ===\n")
        f:close()
    end
end

local function closePipes()
    if tx then pcall(function() tx:close() end); tx = nil end
    if rx then pcall(function() rx:close() end); rx = nil end
end

function M.ensureConnected()
    if tx and rx then return true end
    local now = os.clock()
    if now - lastConnectTry < 0.75 then return false end
    lastConnectTry = now

    closePipes()
    local ftx = io.open("\\\\.\\pipe\\bodka_hn_cmd", "wb")
    if not ftx then return false end
    ftx:setvbuf("no")

    local frx = io.open("\\\\.\\pipe\\bodka_hn_rep", "rb")
    if not frx then
        pcall(function() ftx:close() end)
        return false
    end
    frx:setvbuf("no")

    tx = ftx
    rx = frx
    M.log("Connected to in-process XINPUT1_3.dll IPC pipe!")
    return true
end

local function rawCmd(line)
    if not M.ensureConnected() then return nil end
    local ok, rep = pcall(function()
        tx:write(line .. "\n")
        tx:flush()
        return rx:read("*l")
    end)
    if not ok or not rep then
        closePipes()
        return nil
    end
    return rep
end

local function split(str, sep)
    local out = {}
    if not str or str == "" then return out end
    local start = 1
    while true do
        local i = string.find(str, sep, start, true)
        if not i then
            out[#out + 1] = string.sub(str, start)
            break
        end
        out[#out + 1] = string.sub(str, start, i - 1)
        start = i + #sep
    end
    return out
end

local function sanitizeArg(s)
    s = tostring(s or "")
    s = s:gsub("[\r\n\t|;,]", " ")
    return s
end

function M.host(name, oid)
    return rawCmd("HOST|" .. sanitizeArg(name) .. "|" .. sanitizeArg(oid))
end

function M.join(code, name, oid)
    return rawCmd("JOIN|" .. sanitizeArg(code) .. "|" .. sanitizeArg(name) .. "|" .. sanitizeArg(oid))
end

function M.joinPublic(name, oid)
    return rawCmd("PUBLIC|" .. M.OFFICIAL_ROOM_ID .. "|" .. sanitizeArg(name) .. "|" .. sanitizeArg(oid))
end

function M.joinRoomId(roomId, name, oid)
    return rawCmd("PUBLIC|" .. sanitizeArg(roomId) .. "|" .. sanitizeArg(name) .. "|" .. sanitizeArg(oid))
end

function M.leave()
    return rawCmd("LEAVE")
end

function M.sendEvent(payload)
    return rawCmd("EVENT|" .. tostring(payload or ""):gsub("[\r\n\t]", " "))
end

function M.clipSet(text)
    return rawCmd("CLIPSET|" .. tostring(text or ""):gsub("[\r\n]", ""))
end

function M.checkUpdate()
    return rawCmd("UPDATE")
end

-- Short map codes so vtag NEVER exceeds Cloudflare's 32-char vehicle field limit!
local MAP_SHORT_TO_FULL = {
    A1  = "Act1_Main",
    A1B = "Act1_Basement_Main",
    A2  = "Act2_Main",
    A3  = "Act3_Main_Level_PlayerHouse",
    FN  = "FinaleMain",
    FS  = "Fear_School",
    FM  = "Fear_Supermarket",
    FD  = "Fear_Darkness",
    FF  = "Fear_Factory",
    ER  = "Error_Main",
    GN  = "GiantNeighbor",
    AP  = "AmusementPark",
    HS  = "Hospital",
    FT  = "Final_Thing",
    AB  = "Apartments",
    ST  = "Start",
    MN  = "Menu",
}
local MAP_FULL_TO_SHORT = {
    Act1_Main                   = "A1",
    Act1_Basement_Main          = "A1B",
    Act2_Main                   = "A2",
    Act3_Main_Level_PlayerHouse = "A3",
    FinaleMain                  = "FN",
    Fear_School                 = "FS",
    Fear_Supermarket            = "FM",
    Fear_Darkness               = "FD",
    Fear_Factory                = "FF",
    Error_Main                  = "ER",
    GiantNeighbor               = "GN",
    AmusementPark               = "AP",
    Hospital                    = "HS",
    Final_Thing                 = "FT",
    Apartments                  = "AB",
    Start                       = "ST",
    Menu                        = "MN",
}

function M.encodeMapCode(worldName)
    local w = tostring(worldName or "")
    if MAP_FULL_TO_SHORT[w] then return MAP_FULL_TO_SHORT[w] end
    local clean = w:gsub("[^A-Za-z0-9]", "")
    return clean:sub(1, 4)
end

function M.decodeMapCode(code)
    local c = tostring(code or "")
    return MAP_SHORT_TO_FULL[c] or c
end

-- Compact 10-char stable OID key (fits cleanly inside 26-char vtag without EVER truncating!)
function M.shortOid(oid)
    local s = tostring(oid or ""):gsub("[^A-Za-z0-9_]", "")
    if #s <= 10 then return s end
    return s:sub(#s - 9)
end

function M.oidMatch(a, b)
    local sa = tostring(a or ""):gsub("[^A-Za-z0-9_]", "")
    local sb = tostring(b or ""):gsub("[^A-Za-z0-9_]", "")
    if sa == "" or sb == "" then return false end
    if sa == sb then return true end
    if M.shortOid(sa) == M.shortOid(sb) then return true end
    return false
end

M.MOD_VERSION = "6.1.0"

-- Single ultra-fast (~0.03ms) per-frame exchange
function M.tick(keyMode, pose)
    local line
    if pose then
        line = string.format(
            "TICK|%d|1|%.3f|%.3f|%.3f|%.2f|%.2f|%.2f|%.1f|%d|%s",
            keyMode or 0,
            (pose.x or 0) / 100.0,
            (pose.y or 0) / 100.0,
            (pose.z or 0) / 100.0,
            pose.yaw or 0,
            pose.bx or 0,
            pose.by or 0,
            pose.spd or 0,
            pose.fl or 1,
            sanitizeArg(pose.vtag or "hn:c0:mMenu")
        )
    else
        line = string.format("TICK|%d|0|0|0|0|0|0|0|0|1|hn:c0:mMenu", keyMode or 0)
    end

    local rep = rawCmd(line)
    if not rep then return nil end

    local cols = split(rep, "\t")
    if cols[1] ~= "OK" then return nil end

    local res = {
        status     = cols[2] or "IDLE",
        isHost     = (cols[3] == "1"),
        roomId     = cols[4] or "",
        inviteCode = cols[5] or "",
        ping       = tonumber(cols[6]) or 0,
        colo       = cols[7] or "EDGE",
        err        = cols[8] or "",
        inputs     = {},
        peers      = {},
        events     = {},
    }

    local inRaw = cols[9] or ""
    if inRaw ~= "" then
        for _, tok in ipairs(split(inRaw, ";")) do
            if tok ~= "" then res.inputs[#res.inputs + 1] = tok end
        end
    end

    local peersRaw = cols[10] or ""
    if peersRaw ~= "" then
        for _, entry in ipairs(split(peersRaw, ";")) do
            local p = split(entry, ",")
            if #p >= 12 then
                local vtag = p[12] or ""
                local charId = tonumber(vtag:match("c(%d+)")) or 0
                local mapRaw = vtag:match("m([^:]+)") or ""
                local mapName = M.decodeMapCode(mapRaw)
                local peerOid = vtag:match("o([^:]+)") or p[1]
                local roleNum = tonumber(vtag:match("r(%d+)")) or 0
                local fl = tonumber(p[10]) or 1
                res.peers[#res.peers + 1] = {
                    id            = p[1],
                    oid           = peerOid,
                    name          = p[2],
                    x             = (tonumber(p[3]) or 0) * 100.0,
                    y             = (tonumber(p[4]) or 0) * 100.0,
                    z             = (tonumber(p[5]) or 0) * 100.0,
                    yaw           = tonumber(p[6]) or 0,
                    bx            = tonumber(p[7]) or 0,
                    by            = tonumber(p[8]) or 0,
                    spd           = tonumber(p[9]) or 0,
                    fl            = fl,
                    crouch        = ((fl & 2) ~= 0),
                    jump          = ((fl & 4) ~= 0),
                    isHost        = ((fl & 8) ~= 0),
                    isPvpNeighbor = (roleNum == 1) or ((fl & 16) ~= 0),
                    ping          = tonumber(p[11]) or 20,
                    charId        = charId,
                    mapName       = mapName,
                    vtag          = vtag,
                }
            end
        end
    end

    local evRaw = cols[11] or ""
    if evRaw ~= "" then
        for _, ev in ipairs(split(evRaw, ";")) do
            if ev ~= "" then res.events[#res.events + 1] = ev end
        end
    end

    return res
end

-- Profile persistence (%LOCALAPPDATA%\HelloNeighbor\bodka-hn-profile.txt) — zero mid-game cmd.exe spawns!
local cachedProfilePath = nil
local function profilePath()
    if cachedProfilePath then return cachedProfilePath end
    local base = os.getenv("LOCALAPPDATA") or "."
    local dir = base .. "\\HelloNeighbor"
    local path = dir .. "\\bodka-hn-profile.txt"
    local probe = io.open(path, "r")
    if probe then
        probe:close()
    else
        os.execute('mkdir "' .. dir .. '" >nul 2>&1')
    end
    cachedProfilePath = path
    return path
end

local function randomHex(n)
    math.randomseed(os.time() + math.floor(os.clock() * 10000))
    local chars = "0123456789abcdef"
    local out = {}
    for i = 1, n do
        local idx = math.random(1, #chars)
        out[i] = chars:sub(idx, idx)
    end
    return table.concat(out)
end

function M.loadProfile()
    local prof = {
        name = "",
        charId = 0,
        oid = "hn_" .. randomHex(7),
        showThroughWalls = true,
        unlockHidden = true, -- true = BODKA Open Mode (15 maps + all chars + art) | false = Vanilla Original Mode
        xp = 0,
        catches = 0,
        survived = 0,
        gifts = 0,
    }
    local f = io.open(profilePath(), "r")
    if f then
        for line in f:lines() do
            line = line:gsub("^\239\187\191", ""):gsub("\r$", "")
            local k, v = line:match("^([^=]+)=(.*)$")
            if k == "name" and v ~= "" then prof.name = v
            elseif k == "charId" then prof.charId = tonumber(v) or 0
            elseif k == "oid" and #v >= 6 then prof.oid = v
            elseif k == "showThroughWalls" then prof.showThroughWalls = (v ~= "0")
            elseif k == "unlockHidden" then prof.unlockHidden = (v ~= "0")
            elseif k == "xp" then prof.xp = tonumber(v) or 0
            elseif k == "catches" then prof.catches = tonumber(v) or 0
            elseif k == "survived" then prof.survived = tonumber(v) or 0
            elseif k == "gifts" then prof.gifts = tonumber(v) or 0
            end
        end
        f:close()
    else
        M.saveProfile(prof)
    end
    return prof
end

function M.levelInfo(xp)
    local lv = math.floor((tonumber(xp) or 0) / 150) + 1
    local title = "متسلل مبتدئ"
    if lv >= 20 then title = "أسطورة الحي 👑"
    elseif lv >= 12 then title = "صياد محترف 🔥"
    elseif lv >= 7  then title = "شبح الليل ⚡"
    elseif lv >= 3  then title = "متسلل خبير"
    end
    return lv, title
end

function M.addXp(prof, delta, statKey)
    prof.xp = (prof.xp or 0) + (delta or 0)
    if statKey and prof[statKey] ~= nil then
        prof[statKey] = (prof[statKey] or 0) + 1
    end
    M.saveProfile(prof)
end

function M.saveProfile(prof)
    local f = io.open(profilePath(), "w")
    if not f then return end
    f:write("name=" .. sanitizeArg(prof.name or "") .. "\n")
    f:write("charId=" .. tostring(prof.charId or 0) .. "\n")
    f:write("oid=" .. sanitizeArg(prof.oid or ("hn_" .. randomHex(7))) .. "\n")
    f:write("showThroughWalls=" .. (prof.showThroughWalls and "1" or "0") .. "\n")
    f:write("unlockHidden=" .. ((prof.unlockHidden ~= false) and "1" or "0") .. "\n")
    f:write("xp=" .. tostring(prof.xp or 0) .. "\n")
    f:write("catches=" .. tostring(prof.catches or 0) .. "\n")
    f:write("survived=" .. tostring(prof.survived or 0) .. "\n")
    f:write("gifts=" .. tostring(prof.gifts or 0) .. "\n")
    f:close()
end


-- Embedded custom wall-painting artwork (auto-delivered to all players via GitHub auto-updater!)
local CUSTOM_ART_SIZE = 28245
local CUSTOM_ART_B64 = [[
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
]]

local function b64Decode(data)
    local b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local dec = {}
    for i = 1, #b do dec[b:byte(i)] = i - 1 end
    local out = {}
    local acc, bits = 0, 0
    for i = 1, #data do
        local c = data:byte(i)
        local v = dec[c]
        if v then
            acc = (acc << 6) | v
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                out[#out + 1] = string.char((acc >> bits) & 0xFF)
            end
        end
    end
    return table.concat(out)
end

local cachedArtPath = nil
function M.ensureCustomArtFile()
    if cachedArtPath then return cachedArtPath end
    local base = os.getenv("LOCALAPPDATA") or "."
    local dir = base .. "\\HelloNeighbor"
    os.execute('mkdir "' .. dir .. '" >nul 2>&1')
    local p = dir .. "\\bodka_wall_art.jpg"
    local needWrite = true
    local rf = io.open(p, "rb")
    if rf then
        local sz = rf:seek("end")
        rf:close()
        if sz == CUSTOM_ART_SIZE then needWrite = false end
    end
    if needWrite then
        local bytes = b64Decode(CUSTOM_ART_B64)
        local wf = io.open(p, "wb")
        if wf then
            wf:write(bytes)
            wf:close()
        else
            return nil
        end
    end
    cachedArtPath = p
    return p
end

return M
