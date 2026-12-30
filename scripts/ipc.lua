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

M.MOD_VERSION = "2.0.0"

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
                local mapName = vtag:match("m([^:]+)") or ""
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

-- Profile persistence (%LOCALAPPDATA%\HelloNeighbor\bodka-hn-profile.txt)
local function profilePath()
    local base = os.getenv("LOCALAPPDATA") or "."
    local dir = base .. "\\HelloNeighbor"
    os.execute('mkdir "' .. dir .. '" >nul 2>&1')
    return dir .. "\\bodka-hn-profile.txt"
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
        oid = "hn_" .. randomHex(8),
        showThroughWalls = true,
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
            end
        end
        f:close()
    else
        M.saveProfile(prof)
    end
    return prof
end

function M.saveProfile(prof)
    local f = io.open(profilePath(), "w")
    if not f then return end
    f:write("name=" .. sanitizeArg(prof.name or "") .. "\n")
    f:write("charId=" .. tostring(prof.charId or 0) .. "\n")
    f:write("oid=" .. sanitizeArg(prof.oid or ("hn_" .. randomHex(8))) .. "\n")
    f:write("showThroughWalls=" .. (prof.showThroughWalls and "1" or "0") .. "\n")
    f:close()
end

return M
