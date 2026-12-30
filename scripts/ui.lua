-- BODKA Hello Neighbor Online — Native Hello Neighbor-Styled UMG UI, HUD & 3D Overhead Name Tags
local ipc    = require("ipc")
local puppet = require("puppet")
local M = {}
local isObj = puppet.isObj

local WHITE  = { R = 1.0,  G = 1.0,  B = 1.0,  A = 1.0 }
local BLACK  = { R = 0.05, G = 0.05, B = 0.05, A = 1.0 }
local GOLD   = { R = 1.0,  G = 0.85, B = 0.30, A = 1.0 }
local GREEN  = { R = 0.35, G = 1.0,  B = 0.45, A = 1.0 }
local RED    = { R = 1.0,  G = 0.30, B = 0.25, A = 1.0 }
local CYAN   = { R = 0.45, G = 0.90, B = 1.0,  A = 1.0 }
local GREY   = { R = 1.0,  G = 1.0,  B = 1.0,  A = 0.45 }
local PANEL_TINT = { R = 1.0,  G = 1.0,  B = 1.0,  A = 0.94 }
local CARD_TINT  = { R = 1.0,  G = 1.0,  B = 1.0,  A = 0.90 }

local function objAddr(o)
    if not o then return 0 end
    local ok, a = pcall(function() return o:GetAddress() end)
    return (ok and a) or 0
end

local function slateColor(c)
    return { SpecifiedColor = c, ColorUseRule = 0 }
end

local function makeWidgetObj(tree, classPath)
    local gs = puppet.gameplayStatics()
    local cls = StaticFindObject(classPath)
    if not gs or not isObj(cls) or not isObj(tree) then return nil end
    local ok, obj = pcall(function() return gs:SpawnObject(cls, tree) end)
    if ok and isObj(obj) then return obj end
    return nil
end

local function getViewportScaledSize()
    local wll = puppet.loadAsset("/Script/UMG.Default__WidgetLayoutLibrary")
    local w = puppet.getWorld()
    local vw, vh = 1920.0, 1080.0
    if wll and w then
        pcall(function()
            local sz = wll:GetViewportSize(w)
            local sc = wll:GetViewportScale(w)
            if sz and sz.X > 100 and sz.Y > 100 then
                if not sc or sc <= 0.05 then sc = 1.0 end
                vw = sz.X / sc
                vh = sz.Y / sc
            end
        end)
    end
    return vw, vh
end

-- Create a standalone LevelSequenceBurnIn UserWidget overlay with a root CanvasPanel
local lastOvErr = "none"
local lastOvLogAt = -10.0
local function createOverlay(zOrder)
    local w = puppet.getWorld(true)
    local pc = puppet.getPlayerController(true)
    local wbl = puppet.loadAsset("/Script/UMG.Default__WidgetBlueprintLibrary")
    local cls = StaticFindObject("/Script/LevelSequence.LevelSequenceBurnIn")
    if not isObj(w) or not isObj(pc) or not isObj(wbl) or not isObj(cls) then
        lastOvErr = string.format("w=%d_pc=%d_wbl=%d_cls=%d", isObj(w) and 1 or 0, isObj(pc) and 1 or 0, isObj(wbl) and 1 or 0, isObj(cls) and 1 or 0)
        local now = os.clock(); if now - lastOvLogAt >= 2.0 then lastOvLogAt = now; ipc.log("createOverlay skipped: " .. lastOvErr) end
        return nil
    end

    local ok, widget = pcall(function() return wbl:Create(w, cls, pc) end)
    if not ok or not isObj(widget) then
        lastOvErr = "CreateFail:" .. tostring(widget):sub(1, 36)
        local now = os.clock(); if now - lastOvLogAt >= 2.0 then lastOvLogAt = now; ipc.log("createOverlay WidgetBlueprintLibrary:Create failed: " .. tostring(widget)) end
        return nil
    end

    local okT, tree = pcall(function() return widget.WidgetTree end)
    if not okT or not isObj(tree) then
        lastOvErr = "NoWidgetTree"
        ipc.log("createOverlay missing WidgetTree")
        return nil
    end

    local canvas = makeWidgetObj(tree, "/Script/UMG.CanvasPanel")
    if not canvas then
        lastOvErr = "NoCanvas"
        ipc.log("createOverlay failed spawning CanvasPanel")
        return nil
    end

    pcall(function()
        tree.RootWidget = canvas
        widget:AddToViewport(zOrder or 50)
        widget:SetVisibility(0)
    end)

    lastOvErr = "ok"
    return { widget = widget, tree = tree, canvas = canvas, worldAddr = objAddr(w) }
end

local function isOverlayAlive(ov)
    if not ov or not ov.widget or not ov.canvas then return false end
    local w = puppet.getWorld()
    if not w or ov.worldAddr ~= objAddr(w) then return false end
    return isObj(ov.widget) and isObj(ov.canvas)
end

-- GC-SAFE Hello Neighbor visual look: ALWAYS resolved live via StaticFindObject inside ensureLookAssets()!
-- ZERO stale pointers across OpenLevel / UE4 GC (eliminates VCRUNTIME140.dll!memcpy crash 100%!)
local Look = {
    normalFont   = nil,
    texBack1     = nil,
    texBack2     = nil,
    texBackText  = nil,
    texBackBtn   = nil,
}

local function clearLookRefs()
    Look.normalFont  = nil
    Look.texBack1    = nil
    Look.texBack2    = nil
    Look.texBackText = nil
    Look.texBackBtn  = nil
end

local function ensureLookAssets()
    Look.normalFont  = puppet.loadAsset("/Game/Fonts/NormalFont.NormalFont")
    Look.texBack1    = puppet.loadAsset("/Game/UMG/Images/Back1.Back1")
    Look.texBack2    = puppet.loadAsset("/Game/UMG/Images/Back2.Back2")
    Look.texBackText = puppet.loadAsset("/Game/UMG/Images/BackText_1.BackText_1")
    Look.texBackBtn  = puppet.loadAsset("/Game/UMG/Images/BackButton_1.BackButton_1")
end

local loggedTextDiag = false

-- UE4SS v3.0.1 marshals Lua strings using Windows CP_ACP (1256 on Arabic Windows!).
-- Convert UTF-8 Arabic codepoints cleanly to Windows-1256 bytes so Arabic renders crisp in UMG!
local CP1256_MAP = {
    [0x060C] = 0xA1, [0x061B] = 0xBA, [0x061F] = 0xBF,
    [0x0621] = 0xC1, [0x0622] = 0xC2, [0x0623] = 0xC3, [0x0624] = 0xC4,
    [0x0625] = 0xC5, [0x0626] = 0xC6, [0x0627] = 0xC7, [0x0628] = 0xC8,
    [0x0629] = 0xC9, [0x062A] = 0xCA, [0x062B] = 0xCB, [0x062C] = 0xCC,
    [0x062D] = 0xCD, [0x062E] = 0xCE, [0x062F] = 0xCF, [0x0630] = 0xD0,
    [0x0631] = 0xD1, [0x0632] = 0xD2, [0x0633] = 0xD3, [0x0634] = 0xD4,
    [0x0635] = 0xD5, [0x0636] = 0xD6, [0x0637] = 0xD8, [0x0638] = 0xD9,
    [0x0639] = 0xDA, [0x063A] = 0xDB, [0x0640] = 0xDC, [0x0641] = 0xDD,
    [0x0642] = 0xDE, [0x0643] = 0xDF, [0x0644] = 0xE1, [0x0645] = 0xE3,
    [0x0646] = 0xE4, [0x0647] = 0xE5, [0x0648] = 0xE6, [0x0649] = 0xEC,
    [0x064A] = 0xED, [0x064B] = 0xF0, [0x064C] = 0xF1, [0x064D] = 0xF2,
    [0x064E] = 0xF3, [0x064F] = 0xF5, [0x0650] = 0xF6, [0x0651] = 0xF8,
    [0x0652] = 0xFA,
}

local function utf8ToAnsi(str)
    local s = tostring(str or "")
    local out = {}
    local i, n = 1, #s
    while i <= n do
        local b1 = string.byte(s, i)
        if b1 < 0x80 then
            out[#out + 1] = string.char(b1)
            i = i + 1
        elseif b1 >= 0xC0 and b1 < 0xE0 and i + 1 <= n then
            local b2 = string.byte(s, i + 1)
            local cp = ((b1 & 0x1F) << 6) | (b2 & 0x3F)
            local mapped = CP1256_MAP[cp]
            if mapped then
                out[#out + 1] = string.char(mapped)
            elseif cp == 0x00B7 then
                out[#out + 1] = "-"
            else
                out[#out + 1] = " "
            end
            i = i + 2
        elseif b1 >= 0xE0 and b1 < 0xF0 and i + 2 <= n then
            local b2 = string.byte(s, i + 1)
            local b3 = string.byte(s, i + 2)
            local cp = ((b1 & 0x0F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
            if cp == 0x2014 or cp == 0x2013 then out[#out + 1] = "-"
            elseif cp == 0x2605 then out[#out + 1] = "*"
            elseif cp == 0x25CF then out[#out + 1] = ">"
            elseif cp == 0x25BA then out[#out + 1] = ">"
            elseif cp == 0x25C4 then out[#out + 1] = "<"
            elseif cp == 0x2713 then out[#out + 1] = "OK"
            elseif cp == 0x26A1 then out[#out + 1] = "!"
            else out[#out + 1] = "" end
            i = i + 3
        elseif b1 >= 0xF0 and i + 3 <= n then
            i = i + 4 -- skip 4-byte emoji cleanly
        else
            i = i + 1
        end
    end
    return table.concat(out)
end

local function toFText(str)
    local s = tostring(str or "")
    local ktl = puppet.loadAsset("/Script/Engine.Default__KismetTextLibrary")
    if ktl then
        local ok, ft = pcall(function() return ktl:Conv_StringToText(s) end)
        if ok and ft then return ft end
    end
    return FText(s)
end

local function applyFont(tb, sizePx)
    ensureLookAssets()
    if not isObj(tb) then return end
    local sz = math.max(14, math.floor(sizePx))
    pcall(function()
        -- Mutate live Font UProperty directly (verified font=NormalFont tf=Default sz=sz!)
        if isObj(Look.normalFont) then
            tb.Font.FontObject = Look.normalFont
            tb.Font.TypefaceFontName = FName("Default")
        end
        tb.Font.Size = sz
    end)
end

local function applyTextColor(tb, color)
    local c = color or WHITE
    if not isObj(tb) then return end
    -- Always pass a plain Lua table (NOT a UScriptStruct userdata, which zeroed Alpha to 0.00!)
    pcall(function()
        tb:SetColorAndOpacity({
            SpecifiedColor = { R = c.R, G = c.G, B = c.B, A = c.A },
            ColorUseRule = 0,
        })
    end)
    -- Double-check and enforce non-zero alpha directly on UProperty if needed!
    pcall(function()
        local curA = tb.ColorAndOpacity.SpecifiedColor.A
        if (not curA) or curA < 0.05 then
            tb.ColorAndOpacity.SpecifiedColor.R = c.R
            tb.ColorAndOpacity.SpecifiedColor.G = c.G
            tb.ColorAndOpacity.SpecifiedColor.B = c.B
            tb.ColorAndOpacity.SpecifiedColor.A = c.A
            tb.ColorAndOpacity.ColorUseRule = 0
        end
        tb:SetOpacity(c.A or 1.0)
        tb:SetRenderOpacity(1.0)
    end)
end

local function makeText(tree, str, sizePx, color)
    local tb = makeWidgetObj(tree, "/Script/UMG.TextBlock")
    if not tb then return nil end
    applyFont(tb, sizePx)
    applyTextColor(tb, color or WHITE)
    local okT, errT = pcall(function()
        tb:SetText(toFText(str))
    end)
    if not loggedTextDiag then
        loggedTextDiag = true
        local got = ""
        pcall(function() got = tb:GetText():ToString() end)
        local fnm, tfm, fsz, colR, colA = "?", "?", -1, -1, -1
        pcall(function()
            if isObj(tb.Font.FontObject) then fnm = tb.Font.FontObject:GetFName():ToString() end
            tfm = tb.Font.TypefaceFontName:ToString()
            fsz = tb.Font.Size
            colR = tb.ColorAndOpacity.SpecifiedColor.R
            colA = tb.ColorAndOpacity.SpecifiedColor.A
        end)
        ipc.log(string.format("TEXT_DIAG okT=%s errT=%s font=%s tf=%s sz=%s R=%.2f A=%.2f got='%s'",
            tostring(okT), tostring(errT), tostring(fnm), tostring(tfm), tostring(fsz), tonumber(colR) or -1, tonumber(colA) or -1, tostring(got)))
    end
    return tb
end

local function addToCanvas(canvas, widget, x, y, w, h, alignX, alignY)
    local ok, slot = pcall(function() return canvas:AddChildToCanvas(widget) end)
    if not ok or not isObj(slot) then return nil end
    pcall(function()
        slot:SetPosition({ X = x, Y = y })
        if alignX or alignY then
            slot:SetAlignment({ X = alignX or 0.0, Y = alignY or 0.0 })
        end
        if w and h then
            slot:SetAutoSize(false)
            slot:SetSize({ X = w, Y = h })
        else
            slot:SetAutoSize(true)
        end
    end)
    return slot
end

local function addImage(tree, canvas, tex, x, y, w, h, tint)
    local img = makeWidgetObj(tree, "/Script/UMG.Image")
    if not img then return nil end
    pcall(function()
        if isObj(tex) then
            img:SetBrushFromTexture(tex, false)
        end
        img:SetColorAndOpacity(tint or WHITE)
        img:SetVisibility(3) -- HitTestInvisible
    end)
    addToCanvas(canvas, img, x, y, w, h)
    return img
end

local function styleButton(btn, selected, enabled, tb, bgImg, pinnedActive)
    if not isObj(btn) then return end
    -- Keep UButton background completely transparent; draw Hello Neighbor's BackButton_1 Image behind selected/active row!
    pcall(function()
        btn:SetBackgroundColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
    end)
    if isObj(bgImg) then
        pcall(function()
            if selected then
                bgImg:SetColorAndOpacity({ R = 0.04, G = 0.04, B = 0.06, A = 0.96 })
                bgImg:SetVisibility(3) -- HitTestInvisible
            elseif pinnedActive then
                bgImg:SetColorAndOpacity({ R = 0.16, G = 0.11, B = 0.02, A = 0.90 })
                bgImg:SetVisibility(3)
            else
                bgImg:SetVisibility(1) -- Collapsed
            end
        end)
    end
    if isObj(tb) then
        if not enabled then
            applyTextColor(tb, GREY)
        elseif selected then
            applyTextColor(tb, GOLD)
        elseif pinnedActive then
            applyTextColor(tb, CYAN)
        else
            applyTextColor(tb, WHITE)
        end
    end
end

local function addButton(tree, canvas, x, y, w, h, labelStr, fontSize, enabled, compactBg, centerText)
    ensureLookAssets()
    local padX = compactBg and 2 or 12
    local padY = compactBg and 2 or 4
    -- Authentic Hello Neighbor crooked black button brush behind the row (visible when selected or active tab!)
    local bgImg = addImage(tree, canvas, Look.texBackBtn or Look.texBack2, x - padX, y - padY, w + padX * 2, h + padY * 2, { R = 0.04, G = 0.04, B = 0.06, A = 0.96 })
    if bgImg then pcall(function() bgImg:SetVisibility(1) end) end

    local btn = makeWidgetObj(tree, "/Script/UMG.Button")
    if not btn then return nil end
    local tb = makeText(tree, labelStr, fontSize, enabled and WHITE or GREY)
    if not tb then return nil end
    pcall(function()
        local sl = btn:AddChild(tb)
        if isObj(sl) then
            sl:SetHorizontalAlignment(centerText and 2 or 1) -- 2=Center, 1=Left
            sl:SetVerticalAlignment(2)   -- Center
            local lPad = centerText and 6 or math.floor(w * 0.05)
            local rPad = centerText and 6 or 12
            sl:SetPadding({ Left = lPad, Top = 0, Right = rPad, Bottom = 0 })
        end
        btn:SetIsEnabled(enabled ~= false)
        btn:SetBackgroundColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
    end)
    styleButton(btn, false, enabled ~= false, tb, bgImg, false)
    addToCanvas(canvas, btn, x, y, w, h)
    return btn, tb, bgImg
end

-- ============================================================================
-- 1. NATIVE MENU BUTTON INJECTION (BPW_StartGame_C & BPW_MenuPause_C)
-- ============================================================================
local injectedMenu = nil   -- { widget, entryBtn, entryText, wasPressed, isStart }

local function findVisibleNativeMenu()
    for _, clsName in ipairs({ "BPW_StartGame_C", "BPW_MenuPause_C" }) do
        local list = FindAllOf(clsName)
        if list then
            for _, m in ipairs(list) do
                if isObj(m) then
                    local okN, fn = pcall(function() return m:GetFullName() end)
                    if okN and fn and not fn:find("Default__") and not fn:find("WidgetArchetype") then
                        local okV, inVP = pcall(function() return m:IsInViewport() end)
                        if okV and inVP then
                            return m, (clsName == "BPW_StartGame_C")
                        end
                    end
                end
            end
        end
    end
    return nil, false
end

local function findLiveNativeMenuByAddr(targetAddr)
    if not targetAddr or targetAddr == 0 then return nil end
    for _, clsName in ipairs({ "BPW_StartGame_C", "BPW_MenuPause_C" }) do
        local list = FindAllOf(clsName)
        if list then
            for _, m in ipairs(list) do
                if isObj(m) and objAddr(m) == targetAddr then
                    return m
                end
            end
        end
    end
    return nil
end

local nativeMenuVisibleCached = false
local lastNatCheck = -10.0
local function isNativeMenuVisibleFast()
    local curW = puppet.getWorld()
    if not curW then injectedMenu = nil; return false end
    if injectedMenu and injectedMenu.worldAddr ~= objAddr(curW) then
        injectedMenu = nil
    end
    local now = os.clock()
    if now - lastNatCheck < 0.85 then return nativeMenuVisibleCached end
    lastNatCheck = now
    local liveM = findVisibleNativeMenu()
    nativeMenuVisibleCached = (liveM ~= nil)
    if injectedMenu and (not findLiveNativeMenuByAddr(injectedMenu.widgetAddr)) then
        injectedMenu = nil
    end
    return nativeMenuVisibleCached
end

local function tryInjectIntoNativeMenu()
    local m, isStart = findVisibleNativeMenu()
    if not m then
        injectedMenu = nil
        return false
    end

    if injectedMenu and injectedMenu.widgetAddr == objAddr(m) then
        local okV, alive = true, isObj(injectedMenu.entryBtn)
        if okV and alive then return true end
    end

    local okTree, tree = pcall(function() return m.WidgetTree end)
    local okList, vbox = pcall(function() return m.StartMenu end)
    local okSet, btSet = pcall(function() return m.BT_Settings end)
    if not (okTree and isObj(tree) and okList and isObj(vbox) and okSet and isObj(btSet)) then
        return false
    end

    ensureLookAssets()

    local entry = makeWidgetObj(tree, "/Script/UMG.Button")
    if not entry then return false end

    -- Clone BT_Settings font size cleanly
    local refSize = 32
    pcall(function()
        if isObj(m.TB_Settings) then
            local s = m.TB_Settings.Font.Size
            if s and s > 10 then refSize = s end
        end
    end)

    local tb = makeText(tree, "★  BODKA EDITION  |  الأونلاين  [M]", refSize, GOLD)
    if not tb then return false end

    local entry2, tb2 = nil, nil
    if isStart then
        entry2 = makeWidgetObj(tree, "/Script/UMG.Button")
        tb2 = entry2 and makeText(tree, "🗺️  كل المابات السرية والقصة  (15 ماب)", math.max(20, math.floor(refSize * 0.90)), CYAN) or nil
        if not tb2 then entry2 = nil end
    end

    local function copyMargin(src)
        local ok, m0 = pcall(function()
            return { Left = src.Left or 0, Top = src.Top or 0, Right = src.Right or 0, Bottom = src.Bottom or 0 }
        end)
        return ok and m0 or { Left = 40, Top = 0, Right = 0, Bottom = 0 }
    end

    local function styleNatBtn(btnObj, textObj)
        local innerSlot = btnObj:AddChild(textObj)
        if isObj(innerSlot) then
            pcall(function() innerSlot:SetHorizontalAlignment(1) end)
            pcall(function() innerSlot:SetVerticalAlignment(2) end)
            pcall(function()
                local setChild = btSet:GetChildAt(0)
                if isObj(setChild) and isObj(setChild.Slot) then
                    innerSlot:SetPadding(copyMargin(setChild.Slot.Padding))
                    innerSlot:SetHorizontalAlignment(setChild.Slot.HorizontalAlignment)
                    innerSlot:SetVerticalAlignment(setChild.Slot.VerticalAlignment)
                end
            end)
        end
        pcall(function() btnObj:SetBackgroundColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 }) end)
    end

    local okAdd, errAdd = pcall(function()
        styleNatBtn(entry, tb)
        if entry2 and tb2 then styleNatBtn(entry2, tb2) end

        local cnt = vbox:GetChildrenCount()
        local children = {}
        local insertIdx = nil
        local sampleSpacerSize = { X = 1.0, Y = 18.0 }
        local btSetAddr = objAddr(btSet)
        for i = 0, cnt - 1 do
            local ch = vbox:GetChildAt(i)
            if isObj(ch) then
                children[#children + 1] = ch
                if objAddr(ch) == btSetAddr then insertIdx = #children end
                local chName = ch:GetFullName() or ""
                if chName:find("Spacer") then
                    pcall(function()
                        sampleSpacerSize = { X = ch.Size.X or 1.0, Y = ch.Size.Y or 18.0 }
                    end)
                end
            end
        end

        local function makeGap()
            local g = makeWidgetObj(tree, "/Script/UMG.Spacer")
            if g then pcall(function() g:SetSize(sampleSpacerSize) end) end
            return g
        end
        local function addBtnToVBox(btnObj)
            local slNew = vbox:AddChild(btnObj)
            pcall(function()
                if isObj(slNew) and isObj(btSet.Slot) then
                    slNew:SetPadding(copyMargin(btSet.Slot.Padding))
                    slNew:SetHorizontalAlignment(btSet.Slot.HorizontalAlignment)
                    slNew:SetVerticalAlignment(btSet.Slot.VerticalAlignment)
                end
            end)
        end

        if insertIdx then
            local tail = {}
            for i = insertIdx, #children do
                tail[#tail + 1] = children[i]
            end
            for _, wChild in ipairs(tail) do
                vbox:RemoveChild(wChild)
            end
            addBtnToVBox(entry)
            local g1 = makeGap(); if g1 then vbox:AddChild(g1) end
            if entry2 then
                addBtnToVBox(entry2)
                local g2 = makeGap(); if g2 then vbox:AddChild(g2) end
            end
            for _, wChild in ipairs(tail) do
                vbox:AddChild(wChild)
            end
        else
            addBtnToVBox(entry)
            if entry2 then addBtnToVBox(entry2) end
        end
    end)

    if not okAdd then
        ipc.log("Native menu inject err: " .. tostring(errAdd))
    end

    if okAdd then
        injectedMenu = {
            widget = m, widgetAddr = objAddr(m), worldAddr = objAddr(puppet.getWorld()),
            entryBtn = entry, entryText = tb, wasPressed = false,
            entryBtn2 = entry2, entryText2 = tb2, wasPressed2 = false, lastHover2 = nil,
            isStart = isStart,
        }
        ipc.log("Injected BODKA EDITION v5.0 native buttons into " .. (isStart and "Main Menu!" or "Pause Menu!"))
        return true
    end
    return false
end

-- ============================================================================
-- 2. BODKA ONLINE FULL HELLO NEIGHBOR-STYLED MENU OVERLAY
-- ============================================================================
local menuOv = nil
local menuOpen = false
local screen = "CLOSED" -- CLOSED, NAME, HOME, JOIN, LOBBY, ROOM_CFG, PROFILE, STAGES, TOOLS
local selIdx = 1
local cfgTab = 1        -- 1=Rules & Modes, 2=Physics & Abilities, 3=World & AI
local stageTab = 1      -- 1=Story Acts (5), 2=Fear & Error (5), 3=Nightmares & Boss (5)
local cfgCreateMode = false -- true when creating a new Private Room, false when editing an existing room
local nameReturnScreen = "HOME"
local typedText = ""
local activeTextBox = nil -- native UE4 EditableTextBox for rock-solid Arabic/English typing!
local noteText = ""
local noteOk = true
local drawnSig = ""
local buttons = {} -- { btn, tb, bgImg, act, arg, enabled, wasPressed, pinnedActive }
local previewPuppet = nil
local previewSpin = 0.0
local cursorForcedByUs = false
local hiddenNativeMenuAddr = 0
local lobbyStatusTb = nil
local lobbyLastStatusStr = ""
local mouseHeldLatch = false
local lastMouseClickAt = 0.0

local function lockMenuInput(enable)
    local pc = puppet.getPlayerController(true)
    local wbl = puppet.loadAsset("/Script/UMG.Default__WidgetBlueprintLibrary")
    if enable then
        cursorForcedByUs = true
        if pc then pcall(function() pc.bShowMouseCursor = true end) end
        -- Hide the underlying native Hello Neighbor menu (store integer addr ONLY — NEVER a dangling UObject pointer!)
        local nat = findVisibleNativeMenu()
        if isObj(nat) then
            hiddenNativeMenuAddr = objAddr(nat)
            pcall(function() nat:SetVisibility(1) end) -- Collapsed
        end
        -- Use GameAndUIEx focused on our overlay/textbox (never deadlocks input even on UE 4.20!)
        if pc and wbl and isOverlayAlive(menuOv) then
            local focusW = isObj(activeTextBox) and activeTextBox or menuOv.widget
            pcall(function() wbl:SetInputMode_GameAndUIEx(pc, focusW, 0, false) end)
        end
    else
        -- Restore underlying Hello Neighbor menu ONLY if it is still live in UE4's FUObjectArray!
        local liveHidden = findLiveNativeMenuByAddr(hiddenNativeMenuAddr)
        hiddenNativeMenuAddr = 0
        if isObj(liveHidden) then
            pcall(function()
                liveHidden:SetVisibility(0) -- Visible
                if pc and wbl then
                    wbl:SetInputMode_GameAndUIEx(pc, liveHidden, 0, false)
                end
            end)
        else
            if pc and wbl then
                pcall(function() wbl:SetInputMode_GameOnly(pc) end)
            end
        end
        if cursorForcedByUs then
            cursorForcedByUs = false
            local nat = findVisibleNativeMenu()
            if (not nat) and pc then
                pcall(function() pc.bShowMouseCursor = false end)
            end
        end
    end
end

local function setMouseForMenu(enable)
    lockMenuInput(enable)
end

local function destroyPreview()
    if previewPuppet then
        previewPuppet:destroy()
        previewPuppet = nil
    end
end

local diagStats = { openCnt = 0, buildOk = 0, buildFail = 0 }

function M.isOpen()
    return menuOpen
end

function M.isTyping()
    return menuOpen and (screen == "NAME" or screen == "JOIN")
end

function M.getDiagInfo()
    local vw, vh = getViewportScaledSize()
    local nat = findVisibleNativeMenu()
    local injOk = (injectedMenu ~= nil and isObj(injectedMenu.entryBtn))
    return {
        vp = string.format("%.0fx%.0f", vw, vh),
        natFound = (nat ~= nil),
        natInjected = (injOk == true),
        fontOk = isObj(Look.normalFont),
        ovAlive = isOverlayAlive(menuOv),
        screen = screen,
        openCnt = diagStats.openCnt,
        buildOk = diagStats.buildOk,
        buildFail = diagStats.buildFail,
        ovErr = lastOvErr,
    }
end

-- Test spawning Overlay + EditableTextBox once without leaving anything visible
function M.runUiSelfTest()
    ensureLookAssets()
    local ov = createOverlay(85)
    if not ov then return "ov=FAIL(" .. tostring(lastOvErr) .. ")" end
    local etb = makeWidgetObj(ov.tree, "/Script/UMG.EditableTextBox")
    local tb  = makeText(ov.tree, "BODKA SELF TEST", 24, WHITE)
    local got = ""
    if tb then pcall(function() got = tb:GetText():ToString() end) end
    pcall(function()
        ov.canvas:ClearChildren()
        ov.widget:RemoveFromViewport()
    end)
    return string.format("ov=OK_etb=%d_tb=%d_got=%d", etb and 1 or 0, tb and 1 or 0, #got)
end

-- When native EditableTextBox is active, return mode 1 so WndProc lets ALL letters (including 'M'!) pass to UE4,
-- while Enter submits and F8 still toggles!
function M.keyMode()
    if not (menuOpen and isOverlayAlive(menuOv)) then return 0 end
    if isObj(activeTextBox) then
        return 1
    end
    return 2
end

function M.setNote(msg, ok)
    noteText = tostring(msg or "")
    noteOk = (ok ~= false)
    drawnSig = ""
end

function M.open(targetScreen, prof)
    diagStats.openCnt = diagStats.openCnt + 1
    if targetScreen then
        screen = targetScreen
    elseif (prof.name or "") == "" then
        screen = "NAME"
        typedText = ""
    else
        screen = "HOME"
    end
    if screen == "NAME" then typedText = prof.name or "" end
    if screen == "JOIN" then typedText = "" end
    menuOpen = true
    selIdx = 1
    drawnSig = ""
    mouseHeldLatch = true
    lastMouseClickAt = os.clock()
    setMouseForMenu(true)
    ipc.log("Opened BODKA Online UI screen=" .. tostring(screen))
end

function M.close()
    menuOpen = false
    screen = "CLOSED"
    drawnSig = ""
    buttons = {}
    activeTextBox = nil
    lobbyStatusTb = nil
    lobbyLastStatusStr = ""
    mouseHeldLatch = false
    destroyPreview()
    if isOverlayAlive(menuOv) then
        pcall(function()
            menuOv.canvas:ClearChildren()
            menuOv.widget:SetVisibility(1) -- Collapsed
        end)
    end
    setMouseForMenu(false)
end

local function ensureMenuOverlay()
    if isOverlayAlive(menuOv) then
        pcall(function()
            if not menuOv.widget:IsInViewport() then menuOv.widget:AddToViewport(90) end
            menuOv.widget:SetVisibility(0) -- Visible
        end)
        return menuOv
    end
    menuOv = createOverlay(90)
    return menuOv
end

-- Build the current Online screen in 100% responsive, zero-overlap Hello Neighbor painterly style!
local function rebuildScreen(netState, prof, gs)
    gs = gs or {}
    local ov = ensureMenuOverlay()
    if not ov then
        diagStats.buildFail = diagStats.buildFail + 1
        return false
    end
    ensureLookAssets()

    if screen == "JOIN" or screen == "NAME" then
        if isObj(activeTextBox) then
            pcall(function()
                local curTxt = activeTextBox:GetText():ToString()
                if curTxt and curTxt ~= "" then typedText = curTxt end
            end)
        end
    end
    pcall(function() ov.canvas:ClearChildren() end)
    buttons = {}
    activeTextBox = nil
    lobbyStatusTb = nil
    lobbyLastStatusStr = ""

    local vw, vh = getViewportScaledSize()
    local u = vh / 1080.0
    local tree, canvas = ov.tree, ov.canvas

    -- Subtle atmospheric dark scrim behind our Hello Neighbor panel
    local blackTex = puppet.loadAsset("/Game/Objects/Textures/Base_Clear_Black.Base_Clear_Black") or Look.texBack2
    addImage(tree, canvas, blackTex, 0, 0, vw, vh, { R = 0.0, G = 0.0, B = 0.0, A = 0.48 })

    -- Responsive geometry that NEVER overflows or collides at 720p, 1080p, 1440p, 4K, or 4:3/16:10!
    local leftX = math.floor(55 * u)
    local panelW = math.min(math.floor(650 * u), math.floor(vw * 0.48))
    local topY = math.floor(95 * u)
    local rowH = math.floor(46 * u)
    local rowGap = math.floor(54 * u)
    local titleFont = math.floor(24 * u)
    local btnFont = math.floor(19 * u)
    local smallFont = math.floor(15 * u)

    local function drawFrame(y, h, titleStr)
        local maxH = math.max(math.floor(240 * u), math.min(h, vh - y - math.floor(35 * u)))
        -- Slanted dark painterly Back1 frame (native Hello Neighbor palette!)
        addImage(tree, canvas, Look.texBack1, leftX, y - math.floor(20 * u), panelW, maxH + math.floor(36 * u), PANEL_TINT)
        -- White hand-painted title ribbon BackText_1
        addImage(tree, canvas, Look.texBackText, leftX - math.floor(32 * u), y, panelW + math.floor(52 * u), math.floor(50 * u), WHITE)
        local t = makeText(tree, titleStr, titleFont, BLACK)
        if t then addToCanvas(canvas, t, leftX + math.floor(22 * u), y + math.floor(8 * u)) end
    end

    local function addRow(y, labelStr, act, arg, enabled)
        local en = (enabled ~= false)
        local btn, tb, bgImg = addButton(tree, canvas, leftX + math.floor(34 * u), y, panelW - math.floor(68 * u), rowH, labelStr, btnFont, en)
        if btn then
            buttons[#buttons + 1] = { btn = btn, tb = tb, bgImg = bgImg, label = labelStr, act = act, arg = arg, enabled = en, wasPressed = false }
        end
    end

    local function drawInputBox(y, initialStr, hintStr, sizePx)
        local bx = leftX + math.floor(34 * u)
        local bw = panelW - math.floor(68 * u)
        local bh = math.floor(56 * u)
        -- Crisp dark frame behind the native UE4 EditableTextBox
        addImage(tree, canvas, Look.texBackBtn or Look.texBack2, bx - 8, y - 4, bw + 16, bh + 8, { R = 0.03, G = 0.03, B = 0.05, A = 0.98 })
        local etb = makeWidgetObj(tree, "/Script/UMG.EditableTextBox")
        if etb then
            pcall(function()
                if isObj(Look.normalFont) then
                    etb.WidgetStyle.Font.FontObject = Look.normalFont
                    etb.WidgetStyle.Font.TypefaceFontName = FName("Default")
                end
                etb.WidgetStyle.Font.Size = math.max(16, math.floor(sizePx or btnFont))
                etb.WidgetStyle.ForegroundColor.SpecifiedColor.R = 1.0
                etb.WidgetStyle.ForegroundColor.SpecifiedColor.G = 0.95
                etb.WidgetStyle.ForegroundColor.SpecifiedColor.B = 0.45
                etb.WidgetStyle.ForegroundColor.SpecifiedColor.A = 1.0
                etb.WidgetStyle.ForegroundColor.ColorUseRule = 0
                etb.WidgetStyle.BackgroundColor.SpecifiedColor.R = 0.06
                etb.WidgetStyle.BackgroundColor.SpecifiedColor.G = 0.07
                etb.WidgetStyle.BackgroundColor.SpecifiedColor.B = 0.10
                etb.WidgetStyle.BackgroundColor.SpecifiedColor.A = 0.96
                etb.WidgetStyle.BackgroundColor.ColorUseRule = 0
                etb:SetText(toFText(initialStr or ""))
                etb:SetHintText(toFText(hintStr or ""))
                etb:SetIsReadOnly(false)
            end)
            addToCanvas(canvas, etb, bx, y, bw, bh)
            pcall(function() etb:SetKeyboardFocus() end)
            activeTextBox = etb
            ipc.log("Created native UE4 EditableTextBox!")
        else
            -- Fallback display field if EditableTextBox unavailable
            local btn, tb, bgImg = addButton(tree, canvas, bx, y, bw, bh, (initialStr or "") .. "_", sizePx or btnFont, true)
            if btn then
                styleButton(btn, true, true, tb, bgImg)
                pcall(function() btn:SetIsEnabled(false) end)
            end
        end
    end

    local function drawNote(y)
        local msg = noteText
        local okC = noteOk
        if msg == "" and netState and netState.err ~= "" then
            msg = netState.err
            okC = false
        end
        if msg ~= "" then
            local t = makeText(tree, msg, smallFont, okC and GREEN or RED)
            if t then addToCanvas(canvas, t, leftX + math.floor(38 * u), y) end
        end
    end

    local connected = netState and (netState.roomId ~= ipc.DIAG_ROOM_ID) and (netState.status == "IN" or netState.status == "CONNECTING")
    local st = (netState and netState.roomId ~= ipc.DIAG_ROOM_ID) and netState.status or "IDLE"
    local cfg = gs.cfg or {
        mode = gs.mode or "COOP",
        stageIdx = 1,
        neighborPick = "AUTO",
        roundMin = 3,
        hideSec = 25,
        autoSwap = true,
        playerSpd = 395,
        neighborSpd = 485,
        jumpMult = 1.0,
        catchDist = 165,
        abilities = true,
        trade = true,
        aiMode = "SMART",
        radar = "SMART",
        graceSec = 5,
        syncLevel = "FULL",
        tpPolicy = "COOP",
    }

    -- Clean human-readable labels for smart-cycle options & live summary card
    local function modeLabel(m)
        if m == "PVP" then return "لاعب ضد الجار (PvP)" end
        if m == "HIDE" then return "الغميضة المرعبة" end
        if m == "TURBO" then return "مطاردة توربو السريعة" end
        return "تعاون القصة (CO-OP)"
    end
    local function modeShort(m)
        if m == "PVP" then return "PvP ضد الجار" end
        if m == "HIDE" then return "الغميضة" end
        if m == "TURBO" then return "توربو" end
        return "تعاون القصة"
    end
    local function spdLabel(v, base)
        if v <= base - 70 then return string.format("بطيء (%d)", v) end
        if v >= base + 160 then return string.format("صاروخي (%d)", v) end
        if v >= base + 60 then return string.format("سريع (%d)", v) end
        return string.format("عادي (%d)", v)
    end
    local function jumpLabel(jm)
        if jm >= 2.0 then return "جاذبية القمر (2.2x)" end
        if jm >= 1.3 then return "قفز عالي (1.5x)" end
        return "عادي (1.0x)"
    end
    local function catchLabel(cd)
        if cd >= 210 then return "واسع (2.3m)" end
        if cd <= 130 then return "ضيق (1.1m)" end
        return "متوسط (1.6m)"
    end
    local function aiLabel(a)
        if a == "OFF" then return "مغلق (استكشاف حر)" end
        if a == "NORMAL" then return "عادي (كلاسيك)" end
        return "ذكي للاعبين"
    end
    local function radarLabel(r)
        if r == "ON" then return "دائما ظاهر" end
        if r == "OFF" then return "مخفي (هاردكور)" end
        return "ذكي حسب الطور"
    end
    local function tpLabel(tp)
        if tp == "ALWAYS" then return "مسموح دائما" end
        if tp == "OFF" then return "مغلق" end
        return "في التعاون فقط"
    end
    local function onOffLabel(b) return b and "تشغيل ✓" or "إيقاف" end

    local stg = puppet.STAGES[cfg.stageIdx or 1] or puppet.STAGES[1]
    local charObj = puppet.CHARS[prof.charId] or puppet.CHARS[0]
    local lv, rtitle = ipc.levelInfo(prof.xp or 0)

    -- Helper for positioning a clean zero-collision right-hand info card
    local function rightCardRect(curPanelW, topOffset, cardH)
        local minRx = leftX + curPanelW + math.floor(40 * u)
        local maxRw = math.max(math.floor(330 * u), vw - minRx - math.floor(44 * u))
        local rw = math.min(math.floor(560 * u), maxRw)
        local slack = math.max(0, vw - minRx - rw - math.floor(48 * u))
        local rx = minRx + math.floor(slack * 0.35)
        local ry = topOffset
        local rh = math.min(cardH, vh - ry - math.floor(38 * u))
        return rx, ry, rw, rh
    end

    if screen == "NAME" then
        local fy = topY + math.floor(105 * u)
        drawFrame(fy, math.floor(355 * u), "BODKA ONLINE  |  اسم اللاعب")
        local sub = makeText(tree, "اضغط داخل المربع واكتب اسمك ثم اضغط تأكيد:", smallFont, WHITE)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(70 * u)) end
        drawInputBox(fy + math.floor(104 * u), typedText, "اكتب اسمك هنا...", math.floor(24 * u))
        addRow(fy + math.floor(182 * u), "✓  تأكيد الاسم", "SAVE_NAME", nil, true)
        addRow(fy + math.floor(182 * u) + rowGap, "◀  رجوع", nameReturnScreen == "PROFILE" and "OPEN_PROFILE" or "GO_HOME", nil, true)
        drawNote(fy + math.floor(298 * u))

    elseif screen == "HOME" then
        local homeW = math.min(math.floor(650 * u), math.floor(vw * 0.48))
        panelW = homeW
        local fy = math.floor(62 * u)
        local hRowGap = math.floor(49 * u)
        local frameH = math.floor(114 * u) + 7 * hRowGap + math.floor(44 * u)
        local isOpenEd = (prof.unlockHidden ~= false)
        drawFrame(fy, frameH, "BODKA EDITION v" .. ipc.MOD_VERSION .. "  |  " .. (isOpenEd and "الوضع المفتوح" or "الوضع الأصلي"))

        local sub = makeText(tree, string.format("مرحباً %s  ·  Lv.%d (%s)",
            prof.name ~= "" and prof.name or "Player", lv, rtitle), math.floor(16 * u), GOLD)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(64 * u)) end

        local y0 = fy + math.floor(102 * u)
        addRow(y0 + 0 * hRowGap, "▶  السيرفر العام  (BDK-N5BN)", "JOIN_PUBLIC", nil, true)
        addRow(y0 + 1 * hRowGap, "★  إنشاء غرفة أونلاين  (عامة / خاصة + إعدادات)", "OPEN_CREATE_ROOM", nil, true)
        addRow(y0 + 2 * hRowGap, "🔑  دخول بكود غرفة  (JOIN CODE)", "OPEN_JOIN", nil, true)
        addRow(y0 + 3 * hRowGap, isOpenEd and "🗺️  كل المابات المفتوحة  (15 ماب + سرية!)" or "🗺️  مراحل القصة الأصلية  (Act 1 - Finale)", "OPEN_STAGES", nil, true)
        addRow(y0 + 4 * hRowGap, isOpenEd and "🔓  وضع اللعبة:  فتح الأشياء المخفية (BODKA)  ▶" or "🏠  وضع اللعبة:  الوضع الأصلي الكلاسيكي  ▶", "TOGGLE_EDITION", nil, true)
        addRow(y0 + 5 * hRowGap, isOpenEd and "👤  ملفي والشخصية  (5 شخصيات + 3D)" or "👤  ملفي والشخصية  (الشخصيات الأصلية)", "OPEN_PROFILE", nil, true)
        addRow(y0 + 6 * hRowGap, "🛡️  مركز إصلاح BODKA  (فك التعلّق + السيرفر)", "OPEN_TOOLS", nil, true)
        drawNote(y0 + 7 * hRowGap + math.floor(6 * u))

        -- Clean Official BODKA Edition Right Card
        local rx, ry, rw, rh = rightCardRect(homeW, fy + math.floor(24 * u), math.floor(470 * u))
        addImage(tree, canvas, Look.texBack2, rx, ry, rw, rh, CARD_TINT)
        local rt = makeText(tree, "HELLO NEIGHBOR · BODKA v" .. ipc.MOD_VERSION, math.floor(20 * u), GOLD)
        if rt then addToCanvas(canvas, rt, rx + math.floor(26 * u), ry + math.floor(22 * u)) end

        local infoLines = {
            { "اللاعب:  " .. (prof.name ~= "" and prof.name or "Player"), WHITE },
            { string.format("المستوى:  Lv.%d — %s", lv, rtitle), CYAN },
            { "الشخصية:  " .. (charObj and charObj.nameAr or "نيكي"), WHITE },
            { "وضع اللعبة:  " .. (isOpenEd and "🔓 فتح الأشياء المخفية (15 ماب)" or "🏠 الوضع الأصلي الكلاسيكي"), isOpenEd and GREEN or GOLD },
            { string.format("الإحصائيات:  صيدات %d · نجاة %d · هدايا %d", prof.catches or 0, prof.survived or 0, prof.gifts or 0), GOLD },
        }
        for idx, it in ipairs(infoLines) do
            local lt = makeText(tree, it[1], math.floor(15 * u), it[2])
            if lt then addToCanvas(canvas, lt, rx + math.floor(26 * u), ry + math.floor(60 * u) + (idx - 1) * math.floor(30 * u)) end
        end

        local tipY = ry + math.floor(222 * u)
        local tipH = makeText(tree, "أنظمة السيرفر السحابي المفعّلة تلقائياً:", math.floor(16 * u), GREEN)
        local tip1 = makeText(tree, "✓  عالم موحّد بالسيرفر (أبواب + أقفال + أغراض + الجار)", math.floor(14 * u), WHITE)
        local tip2 = makeText(tree, "✓  محرك الجار Smooth NavMesh (بدون تعليق أو كرش!)", math.floor(14 * u), WHITE)
        local tip3 = makeText(tree, "✓  تحديث فوري لايف وأنت داخل اللعبة بدون إقفال!", math.floor(14 * u), CYAN)
        local tip4 = makeText(tree, "•  اختصارات:  M/F8 القائمة  ·  F2 فك التعلّق  ·  ESC رجوع", math.floor(14 * u), GOLD)
        if tipH then addToCanvas(canvas, tipH, rx + math.floor(26 * u), tipY) end
        if tip1 then addToCanvas(canvas, tip1, rx + math.floor(26 * u), tipY + math.floor(30 * u)) end
        if tip2 then addToCanvas(canvas, tip2, rx + math.floor(26 * u), tipY + math.floor(58 * u)) end
        if tip3 then addToCanvas(canvas, tip3, rx + math.floor(26 * u), tipY + math.floor(86 * u)) end
        if tip4 then addToCanvas(canvas, tip4, rx + math.floor(26 * u), tipY + math.floor(118 * u)) end

    elseif screen == "STAGES" then
        local isOpenEd = (prof.unlockHidden ~= false)
        if not isOpenEd then stageTab = 1 end
        local stW = math.min(math.floor(720 * u), math.floor(vw * 0.52))
        panelW = stW
        local fy = math.floor(62 * u)
        local innerX = leftX + math.floor(34 * u)
        local innerW = stW - math.floor(68 * u)
        local stRowH = math.floor(46 * u)
        local stGap  = math.floor(54 * u)
        drawFrame(fy, math.floor(585 * u), isOpenEd and "متصفّح المابات  (15 ماب: قصة + عوالم مخفية!)" or "مراحل القصة الأصلية  (الوضع الأصلي)")

        if isOpenEd then
            -- 3 Organized Stage Category Tabs!
            local tabY = fy + math.floor(66 * u)
            local tabH = math.floor(42 * u)
            local tabGap = math.floor(10 * u)
            local tabW = math.floor((innerW - tabGap * 2) / 3)
            local stTabs = {
                { idx = 1, label = "1. القصة (5)" },
                { idx = 2, label = "2. الرعب (5)" },
                { idx = 3, label = "3. الكوابيس (5)" },
            }
            for i, tbInfo in ipairs(stTabs) do
                local tx = innerX + (i - 1) * (tabW + tabGap)
                local btn, tb, bgImg = addButton(tree, canvas, tx, tabY, tabW, tabH, tbInfo.label, math.floor(16 * u), true, true, true)
                if btn then
                    buttons[#buttons + 1] = {
                        btn = btn, tb = tb, bgImg = bgImg,
                        label = tbInfo.label, act = "STAGE_TAB", arg = tbInfo.idx,
                        enabled = true, wasPressed = false, pinnedActive = (stageTab == tbInfo.idx),
                    }
                end
            end
        else
            local tabY = fy + math.floor(66 * u)
            local btn, tb, bgImg = addButton(tree, canvas, innerX, tabY, innerW, math.floor(42 * u), "🔓  فتح الأشياء والمابات المخفية (15 ماب)", math.floor(16 * u), true, true, true)
            if btn then
                buttons[#buttons + 1] = {
                    btn = btn, tb = tb, bgImg = bgImg,
                    label = "🔓  فتح الأشياء والمابات المخفية (15 ماب)", act = "TOGGLE_EDITION", arg = nil,
                    enabled = true, wasPressed = false, pinnedActive = false,
                }
            end
        end

        local stHints = {
            isOpenEd and "القصة الرسمية الكاملة — اختر أي أكت للدخول فوراً (لك أو للغرفة):" or "الوضع الأصلي الكلاسيكي — مراحل القصة الرسمية فقط:",
            "عوالم الرعب السرية + Error World — مفتوحة بالكامل لأول مرة أونلاين!",
            "الكوابيس + ساحة وحش الظل + الشقة — استكشفها مع أخوياك!",
        }
        local secT = makeText(tree, stHints[stageTab] or stHints[1], math.floor(14 * u), CYAN)
        if secT then addToCanvas(canvas, secT, innerX + math.floor(6 * u), fy + math.floor(118 * u)) end

        local rowIdx = 0
        for _, sItem in ipairs(puppet.STAGES) do
            if (sItem.cat or 1) == stageTab then
                local y = fy + math.floor(148 * u) + rowIdx * stGap
                local tag = (connected and "▶ دخول مع الغرفة:  " or "▶ تشغيل الماب:  ") .. sItem.nameAr
                local btn, tb, bgImg = addButton(tree, canvas, innerX, y, innerW, stRowH, tag, math.floor(18 * u), true, false, false)
                if btn then
                    buttons[#buttons + 1] = {
                        btn = btn, tb = tb, bgImg = bgImg,
                        label = tag, act = "PLAY_STAGE_ID", arg = sItem.id,
                        enabled = true, wasPressed = false, pinnedActive = (sItem.id == (cfg.stageIdx or 1)),
                    }
                end
                rowIdx = rowIdx + 1
            end
        end

        local backY = fy + math.floor(148 * u) + 5 * stGap + math.floor(10 * u)
        local bBtn, bTb, bBg = addButton(tree, canvas, innerX, backY, innerW, math.floor(46 * u), "◀  رجوع", math.floor(18 * u), true, true, true)
        if bBtn then
            buttons[#buttons + 1] = {
                btn = bBtn, tb = bTb, bgImg = bBg,
                label = "◀  رجوع", act = connected and "GO_LOBBY" or "GO_HOME",
                arg = nil, enabled = true, wasPressed = false, pinnedActive = false,
            }
        end
        drawNote(backY + math.floor(54 * u))

        -- Right Info Card for Unlocked Maps
        local rx, ry, rw, rh = rightCardRect(stW, fy + math.floor(24 * u), math.floor(440 * u))
        addImage(tree, canvas, Look.texBack2, rx, ry, rw, rh, CARD_TINT)
        local rTitle = makeText(tree, isOpenEd and ("العوالم المفتوحة في BODKA v" .. ipc.MOD_VERSION) or "الوضع الأصلي الكلاسيكي", math.floor(19 * u), GOLD)
        if rTitle then addToCanvas(canvas, rTitle, rx + math.floor(24 * u), ry + math.floor(24 * u)) end
        local stInfo = isOpenEd and {
            { "• كل المابات أصلية وموجودة داخل ملفات لعبتك!", GREEN },
            { "• Error World + الملاهي + المستشفى + المدرسة + الظلام", WHITE },
            { "• في الأونلاين: اختيار الماب ينقلك أنت وأخوياك سوا!", CYAN },
            { "• حماية BODKA Guard تمنع السقوط تحت الماب بكل المراحل!", GOLD },
            { "• تنقّل بين التبويبات بأسهم ◀ ▶ أو بالماوس.", WHITE },
        } or {
            { "• أنت حالياً في الوضع الأصلي بدون أي إضافات أو مابات سرية.", GOLD },
            { "• يظهر لك فقط مراحل القصة الأساسية واللوحات الأصلية.", WHITE },
            { "• الأونلاين وتزامن السيرفر وحماية القلتشات شغالة 100%!", GREEN },
            { "• تقدر ترجع تفتح الـ 15 ماب المخفية بأي لحظة من الزر فوق.", CYAN },
        }
        for i, li in ipairs(stInfo) do
            local lt = makeText(tree, li[1], math.floor(15 * u), li[2])
            if lt then addToCanvas(canvas, lt, rx + math.floor(24 * u), ry + math.floor(72 * u) + (i - 1) * math.floor(44 * u)) end
        end

    elseif screen == "TOOLS" then
        local tW = math.min(math.floor(650 * u), math.floor(vw * 0.48))
        panelW = tW
        local fy = math.floor(66 * u)
        local tGap = math.floor(50 * u)
        drawFrame(fy, math.floor(114 * u) + 6 * tGap + math.floor(46 * u), "مركز إصلاح وحماية BODKA v" .. ipc.MOD_VERSION)

        local sub = makeText(tree, "أدوات فورية لإصلاح قلتشات وأخطاء هلو نيبر الأصلية:", smallFont, GREEN)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(64 * u)) end

        local y0 = fy + math.floor(104 * u)
        addRow(y0 + 0 * tGap, "🛟  فك التعلّق الآن  (Unstuck — F2)", "DO_UNSTUCK", nil, true)
        addRow(y0 + 1 * tGap, "🔑  إنقاذ المفاتيح والأغراض الساقطة تحت الأرض", "DO_RESCUE_ITEMS", nil, true)
        addRow(y0 + 2 * tGap, "🔄  إعادة الجار لبيته وإصلاح مساره", "DO_RESET_NGH", nil, true)
        addRow(y0 + 3 * tGap, "🔄  إعادة اللعبة من الصفر ومسح كل شي  (Fresh Reset)", "DO_RESET_WORLD", nil, true)
        addRow(y0 + 4 * tGap, "🔍  فحص التحديثات التلقائية  (v" .. ipc.MOD_VERSION .. ")", "CHECK_UPDATE", nil, true)
        addRow(y0 + 5 * tGap, "◀  رجوع", connected and "GO_LOBBY" or "GO_HOME", nil, true)
        drawNote(y0 + 6 * tGap + math.floor(6 * u))

        local rx, ry, rw, rh = rightCardRect(tW, fy + math.floor(24 * u), math.floor(420 * u))
        addImage(tree, canvas, Look.texBack2, rx, ry, rw, rh, CARD_TINT)
        local rt = makeText(tree, "حالة حارس BODKA التلقائي (ACTIVE)", math.floor(19 * u), GREEN)
        if rt then addToCanvas(canvas, rt, rx + math.floor(24 * u), ry + math.floor(24 * u)) end
        local gLines = {
            { "✓  مانع السقوط تحت الماب (Void Rescue): مفعّل", WHITE },
            { "✓  مانع اختفاء المفاتيح والعتلة (Key Rescue): مفعّل", WHITE },
            { "✓  مانع طيران الصناديق (Physics Clamp): مفعّل", WHITE },
            { "✓  مانع تجمّد الكاميرا والماوس: مفعّل", WHITE },
            { "✓  محرك الجار Omni-AI v5 (6 حالات + فتح أبواب): مفعّل", CYAN },
            { "•  اضغط F2 بأي لحظة لو علقت داخل جدار أو باب!", GOLD },
        }
        for i, gl in ipairs(gLines) do
            local lt = makeText(tree, gl[1], math.floor(15 * u), gl[2])
            if lt then addToCanvas(canvas, lt, rx + math.floor(24 * u), ry + math.floor(72 * u) + (i - 1) * math.floor(42 * u)) end
        end

    elseif screen == "JOIN" then
        local fy = topY + math.floor(100 * u)
        drawFrame(fy, math.floor(380 * u), "دخول بكود الغرفة  (JOIN)")
        local sub = makeText(tree, "اضغط داخل المربع واكتب الكود (مثال N5BN) أو Ctrl+V:", smallFont, WHITE)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(70 * u)) end
        drawInputBox(fy + math.floor(104 * u), typedText, "BDK-XXXX", math.floor(26 * u))
        local busy = (st == "CONNECTING")
        addRow(fy + math.floor(182 * u), busy and "جاري الاتصال..." or "▶  دخول الغرفة  (JOIN)", "DO_JOIN", nil, not busy)
        addRow(fy + math.floor(182 * u) + rowGap, "◀  رجوع", "GO_HOME", nil, true)
        drawNote(fy + math.floor(304 * u))

    elseif screen == "PROFILE" then
        local profW = math.min(math.floor(640 * u), math.floor(vw * 0.47))
        panelW = profW
        local fy = math.floor(72 * u)
        local pGap = math.floor(49 * u)
        local frameH = math.floor(114 * u) + 7 * pGap + math.floor(42 * u)
        drawFrame(fy, frameH, "ملفي والشخصية والإعدادات")

        local sub = makeText(tree, string.format("Lv.%d (%s)  ·  معاينة ثلاثية الأبعاد مباشرة على اليمين ▶", lv, rtitle), smallFont, GOLD)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(64 * u)) end

        local isOpenEd = (prof.unlockHidden ~= false)
        local y0 = fy + math.floor(102 * u)
        addRow(y0 + 0 * pGap, "الشخصية:  ◀  " .. (charObj and charObj.nameAr or "نيكي") .. "  ▶", "CYCLE_CHAR", 1, true)
        addRow(y0 + 1 * pGap, "اسم اللاعب:  " .. (prof.name ~= "" and prof.name or "Player") .. "  [تعديل]", "OPEN_NAME_FROM_PROFILE", nil, true)
        addRow(y0 + 2 * pGap, "وضع اللعبة:  " .. (isOpenEd and "🔓 فتح الأشياء المخفية" or "🏠 الوضع الأصلي"), "TOGGLE_EDITION", nil, true)
        addRow(y0 + 3 * pGap, "أسماء اللاعبين خلف الجدران:  " .. onOffLabel(prof.showThroughWalls), "TOGGLE_WALLTAG", nil, true)
        addRow(y0 + 4 * pGap, "اختبار الصوت  (طووووط!)", "TEST_HORN", nil, true)
        addRow(y0 + 5 * pGap, "فحص وتحديث لايف  (v" .. ipc.MOD_VERSION .. ")", "CHECK_UPDATE", nil, true)
        addRow(y0 + 6 * pGap, "◀  رجوع", connected and "GO_LOBBY" or "GO_HOME", nil, true)
        drawNote(y0 + 7 * pGap + math.floor(4 * u))

    elseif screen == "ROOM_CFG" then
        local cfgW = math.min(math.floor(720 * u), math.floor(vw * 0.52))
        panelW = cfgW
        local fy = math.floor(48 * u)
        local innerX = leftX + math.floor(34 * u)
        local innerW = cfgW - math.floor(68 * u)
        local cfgRowH = math.floor(40 * u)
        local cfgGap  = math.floor(45 * u)
        local titleStr = cfgCreateMode
            and "إنشاء غرفة أونلاين  (عامة / خاصة + إعدادات)"
            or  "إعدادات الغرفة المتقدمة  (مباشر)"
        drawFrame(fy, math.floor(612 * u), titleStr)

        -- 3 Clean Horizontal Section Tabs!
        local tabY = fy + math.floor(66 * u)
        local tabH = math.floor(42 * u)
        local tabGap = math.floor(10 * u)
        local tabW = math.floor((innerW - tabGap * 2) / 3)
        local tabs = {
            { idx = 1, label = "1. القواعد" },
            { idx = 2, label = "2. الفيزياء" },
            { idx = 3, label = "3. العالم" },
        }
        for i, tbInfo in ipairs(tabs) do
            local tx = innerX + (i - 1) * (tabW + tabGap)
            local btn, tb, bgImg = addButton(tree, canvas, tx, tabY, tabW, tabH, tbInfo.label, math.floor(17 * u), true, true, true)
            if btn then
                buttons[#buttons + 1] = {
                    btn = btn, tb = tb, bgImg = bgImg,
                    label = tbInfo.label, act = "CFG_TAB", arg = tbInfo.idx,
                    enabled = true, wasPressed = false, pinnedActive = (cfgTab == tbInfo.idx),
                }
            end
        end

        local secHints = {
            "قسم القواعد والأطوار — اضغط الخيار أو أسهم ◀ ▶ للتغيير:",
            "قسم الفيزياء والقدرات — سرعة وجاذبية وقدرات خاصة للجميع:",
            "قسم العالم والذكاء — تحكم بالجار AI والرادار وقوة التزامن:",
        }
        local secT = makeText(tree, secHints[cfgTab] or secHints[1], math.floor(14 * u), CYAN)
        if secT then addToCanvas(canvas, secT, innerX + math.floor(6 * u), fy + math.floor(120 * u)) end

        local function addCfgRow(rowIndex, labelStr, keyName)
            local y = fy + math.floor(150 * u) + rowIndex * cfgGap
            local btn, tb, bgImg = addButton(tree, canvas, innerX, y, innerW, cfgRowH, labelStr, math.floor(18 * u), true, false, false)
            if btn then
                buttons[#buttons + 1] = {
                    btn = btn, tb = tb, bgImg = bgImg,
                    label = labelStr, act = "CFG_OPT", arg = keyName,
                    enabled = true, wasPressed = false, pinnedActive = false,
                }
            end
        end

        local nghDisplay = (cfg.neighborPick == "AUTO" or (cfg.neighborPick or "") == "")
            and "عشوائي عند البدء"
            or  ((gs.neighborName and gs.neighborName ~= "") and gs.neighborName or cfg.neighborPick)
        local roundStr = (cfg.roundMin == 0) and "مفتوح بدون وقت" or (tostring(cfg.roundMin or 3) .. " دقائق")
        local visStr = (cfg.roomVisibility == "PUBLIC") and "🌐 عامة (تظهر للكل)" or "🔒 خاصة (بكود دعوة فقط)"

        if cfgTab == 1 then
            addCfgRow(0, "نوع الغرفة:  ◀  " .. visStr .. "  ▶", "roomVisibility")
            addCfgRow(1, "الطور:  ◀  " .. modeLabel(cfg.mode) .. "  ▶", "mode")
            addCfgRow(2, "الأكت (الماب):  ◀  " .. stg.nameAr .. "  ▶", "stageIdx")
            addCfgRow(3, "تعيين الجار (PvP):  ◀  " .. nghDisplay .. "  ▶", "neighbor")
            addCfgRow(4, "مدة الجولة:  ◀  " .. roundStr .. "  ▶", "roundMin")
            addCfgRow(5, "وقت التخبي (غميضة):  ◀  " .. tostring(cfg.hideSec or 25) .. " ثانية  ▶", "hideSec")
            addCfgRow(6, "تبديل الجار تلقائياً:  ◀  " .. onOffLabel(cfg.autoSwap) .. "  ▶", "autoSwap")
        elseif cfgTab == 2 then
            addCfgRow(0, "سرعة اللاعبين:  ◀  " .. spdLabel(cfg.playerSpd or 395, 395) .. "  ▶", "playerSpd")
            addCfgRow(1, "سرعة الجار (PvP):  ◀  " .. spdLabel(cfg.neighborSpd or 485, 485) .. "  ▶", "neighborSpd")
            addCfgRow(2, "القفز والجاذبية:  ◀  " .. jumpLabel(cfg.jumpMult or 1.0) .. "  ▶", "jumpMult")
            addCfgRow(3, "مسافة القبض (PvP):  ◀  " .. catchLabel(cfg.catchDist or 165) .. "  ▶", "catchDist")
            addCfgRow(4, "القدرات الخاصة (V و X):  ◀  " .. onOffLabel(cfg.abilities) .. "  ▶", "abilities")
            addCfgRow(5, "إهداء الأغراض بين الأخويا (G):  ◀  " .. onOffLabel(cfg.trade) .. "  ▶", "trade")
        else
            addCfgRow(0, "ذكاء الجار (AI):  ◀  " .. aiLabel(cfg.aiMode) .. "  ▶", "aiMode")
            addCfgRow(1, "رادار الأسماء:  ◀  " .. radarLabel(cfg.radar) .. "  ▶", "radar")
            addCfgRow(2, "حماية بداية الجولة:  ◀  " .. ((cfg.graceSec == 0) and "فوري (0ث)" or (tostring(cfg.graceSec or 5) .. " ثواني")) .. "  ▶", "graceSec")
            addCfgRow(3, "قوة مزامنة العالم:  ◀  " .. ((cfg.syncLevel == "LITE") and "خفيف (للنت الضعيف)" or "كامل 100% (20Hz)") .. "  ▶", "syncLevel")
            addCfgRow(4, "النقل السريع (F6):  ◀  " .. tpLabel(cfg.tpPolicy) .. "  ▶", "tpPolicy")
            addCfgRow(5, "↺  إعادة كل الإعدادات للافتراضي", "reset")
        end

        -- Clean Bottom 2-Button Action Bar (Confirm/Create + Back)
        local actY = fy + math.floor(478 * u)
        local actH = math.floor(46 * u)
        local primW = math.floor(innerW * 0.66)
        local backW = innerW - primW - math.floor(14 * u)
        local primLbl = cfgCreateMode
            and ((cfg.roomVisibility == "PUBLIC") and "▶  إنشاء غرفة عامة بهذه الإعدادات" or "▶  إنشاء غرفة خاصة بهذه الإعدادات")
            or  "✓  حفظ ومزامنة للجميع"
        local pBtn, pTb, pBg = addButton(tree, canvas, innerX, actY, primW, actH, primLbl, math.floor(18 * u), true, true, true)
        if pBtn then
            buttons[#buttons + 1] = {
                btn = pBtn, tb = pTb, bgImg = pBg,
                label = primLbl, act = cfgCreateMode and "CREATE_CUSTOM_ROOM" or "SAVE_ROOM_CFG",
                arg = nil, enabled = true, wasPressed = false, pinnedActive = true,
            }
        end
        local bBtn, bTb, bBg = addButton(tree, canvas, innerX + primW + math.floor(14 * u), actY, backW, actH, "◀  رجوع", math.floor(18 * u), true, true, true)
        if bBtn then
            buttons[#buttons + 1] = {
                btn = bBtn, tb = bTb, bgImg = bBg,
                label = "◀  رجوع", act = cfgCreateMode and "GO_HOME" or "GO_LOBBY",
                arg = nil, enabled = true, wasPressed = false, pinnedActive = false,
            }
        end
        drawNote(fy + math.floor(538 * u))

        -- Right-Hand Live Summary Card showing ALL 3 sections at a glance!
        local rx, ry, rw, rh = rightCardRect(cfgW, fy + math.floor(24 * u), math.floor(565 * u))
        addImage(tree, canvas, Look.texBack2, rx, ry, rw, rh, CARD_TINT)
        local sTitle = makeText(tree, "ملخص إعدادات الغرفة", math.floor(21 * u), GOLD)
        if sTitle then addToCanvas(canvas, sTitle, rx + math.floor(26 * u), ry + math.floor(20 * u)) end

        local sumLines = {
            { "[1] القواعد والخصوصية", GOLD },
            { "  • الخصوصية: " .. visStr, (cfg.roomVisibility == "PUBLIC") and GREEN or CYAN },
            { "  • الطور: " .. modeLabel(cfg.mode) .. "  ·  الأكت: " .. stg.nameEn, WHITE },
            { "  • الجولة: " .. roundStr .. "  ·  التخبي: " .. tostring(cfg.hideSec or 25) .. "ث", WHITE },
            { "  • الجار: " .. nghDisplay .. (cfg.autoSwap and " (تبديل تلقائي)" or ""), WHITE },
            { "[2] الفيزياء والقدرات", GOLD },
            { "  • السرعة: لاعب " .. tostring(cfg.playerSpd or 395) .. " / جار " .. tostring(cfg.neighborSpd or 485), WHITE },
            { "  • القفز: " .. jumpLabel(cfg.jumpMult or 1.0) .. "  ·  القبض: " .. catchLabel(cfg.catchDist or 165), WHITE },
            { "  • القدرات: " .. onOffLabel(cfg.abilities) .. "  ·  الإهداء: " .. onOffLabel(cfg.trade), WHITE },
            { "[3] العالم والذكاء", GOLD },
            { "  • ذكاء الجار: " .. aiLabel(cfg.aiMode), CYAN },
            { "  • الرادار: " .. radarLabel(cfg.radar) .. "  ·  النقل: " .. tpLabel(cfg.tpPolicy), WHITE },
            { "  • التزامن: " .. ((cfg.syncLevel == "LITE") and "خفيف" or "كامل 100%") .. "  ·  الحماية: " .. tostring(cfg.graceSec or 5) .. "ث", WHITE },
        }
        local sy = ry + math.floor(62 * u)
        for _, sl in ipairs(sumLines) do
            local isHdr = (sl[2] == GOLD)
            local stLine = makeText(tree, sl[1], math.floor((isHdr and 16 or 14) * u), sl[2])
            if stLine then addToCanvas(canvas, stLine, rx + math.floor(24 * u), sy) end
            sy = sy + math.floor((isHdr and 30 or 27) * u)
        end
        local tipBot = makeText(tree, "كل الإعدادات تتزامن تلقائياً لجميع اللاعبين ✓", math.floor(14 * u), GREEN)
        if tipBot then addToCanvas(canvas, tipBot, rx + math.floor(24 * u), ry + rh - math.floor(38 * u)) end

    elseif screen == "LOBBY" then
        local lobW = math.min(math.floor(640 * u), math.floor(vw * 0.47))
        panelW = lobW
        local isHost = netState and netState.isHost
        local invCode = (netState and netState.inviteCode ~= "") and netState.inviteCode or "....."
        local pingVal = (netState and netState.ping or 0)
        local coloVal = (netState and netState.colo or "EDGE")
        local peers = (netState and netState.peers) or {}
        local isPvp = (cfg.mode == "PVP" or cfg.mode == "HIDE" or cfg.mode == "TURBO")
        local inAct = (gs.inAct == true)

        local fy = math.floor(42 * u)
        local lobRowH = math.floor(36 * u)
        local lobGap  = math.floor(41 * u)
        local y0 = fy + math.floor(140 * u)
        local frameH = (y0 - fy) + 9 * lobGap + math.floor(48 * u)
        local isPubRoom = (cfg.roomVisibility == "PUBLIC") or (netState and netState.roomId == ipc.OFFICIAL_ROOM_ID)
        drawFrame(fy, frameH, "لوبي " .. modeShort(cfg.mode) .. "  |  " .. (isPubRoom and "🌐 عامة" or "🔒 خاصة"))

        local codeLine = makeText(tree, "كود الغرفة:  " .. invCode .. "   " .. (isPubRoom and "[🌐 عامة]" or "[🔒 خاصة]"), math.floor(24 * u), GOLD)
        if codeLine then addToCanvas(canvas, codeLine, leftX + math.floor(38 * u), fy + math.floor(62 * u)) end

        local statusLine, statusColor
        if st == "CONNECTING" then
            statusLine, statusColor = "جاري الاتصال بسحابة BODKA Edge...", CYAN
        elseif st == "IN" then
            local authTag = gs.isAuthority and "قائد التزامن" or "متزامن"
            statusLine = string.format("متصل ✓ | %dms (%s) | %s | جولة %d · صيدات %d", pingVal, coloVal, authTag, gs.roundNum or 1, gs.catchScore or 0)
            statusColor = isPvp and GOLD or GREEN
        else
            statusLine, statusColor = "انقطع الاتصال — جاري إعادة المحاولة...", RED
        end
        local stT = makeText(tree, statusLine, math.floor(14 * u), statusColor)
        if stT then
            addToCanvas(canvas, stT, leftX + math.floor(38 * u), fy + math.floor(104 * u))
            lobbyStatusTb = stT
            lobbyLastStatusStr = statusLine
        end

        local function addLobRow(idx, labelStr, act, arg, enabled)
            local en = (enabled ~= false)
            local btn, tb, bgImg = addButton(tree, canvas, leftX + math.floor(34 * u), y0 + idx * lobGap, lobW - math.floor(68 * u), lobRowH, labelStr, math.floor(18 * u), en, false, false)
            if btn then
                buttons[#buttons + 1] = { btn = btn, tb = tb, bgImg = bgImg, label = labelStr, act = act, arg = arg, enabled = en, wasPressed = false, pinnedActive = false }
            end
        end

        local startLbl, startAct
        local curWName = puppet.getWorldName()
        local alreadyInSelectedAct = inAct and curWName ~= "" and (curWName == stg.short or stg.map:find(curWName, 1, true))
        if isPvp and inAct then
            startLbl, startAct = "▶  ابدأ جولة " .. modeShort(cfg.mode) .. " الآن!", "START_PVP_ROUND"
        elseif alreadyInSelectedAct then
            startLbl, startAct = "▶  استدعاء أخوياك لهذا الأكت  (" .. stg.nameEn .. ")", "SUMMON_ACT"
        else
            startLbl = (isHost and "▶  ابدأ اللعب للجميع:  " or "▶  دخول اللعب الآن:  ") .. stg.nameAr
            startAct = "START_ACT"
        end

        -- Clean 9 single-purpose Lobby buttons (includes 1-click Full Fresh Restart!)
        local isOpenEd = (prof.unlockHidden ~= false)
        local canEditVis = (st == "IN") and (netState and netState.roomId ~= ipc.OFFICIAL_ROOM_ID) and (isHost or gs.isAuthority)
        addLobRow(0, startLbl, startAct, nil, st == "IN")
        addLobRow(1, "🔄  إعادة اللعبة من الصفر  (مسح كل شي للجميع)", "FRESH_RESTART_ACT", nil, st == "IN")
        addLobRow(2, "🗺️  تغيير المرحلة (" .. (isOpenEd and "15 ماب: " or "القصة: ") .. stg.nameEn .. ")", "OPEN_STAGES", nil, true)
        addLobRow(3, "الطور السريع:  ◀  " .. modeLabel(cfg.mode) .. "  ▶", "LOBBY_CYCLE_MODE", 1, true)
        addLobRow(4, "نوع الغرفة:  ◀  " .. (isPubRoom and "🌐 عامة للكل" or "🔒 خاصة بكود") .. "  ▶", "LOBBY_TOGGLE_VIS", 1, canEditVis)
        addLobRow(5, "⚙️  إعدادات الغرفة المتقدمة  (3 أقسام)", "OPEN_ROOM_CFG", nil, true)
        addLobRow(6, "📋  نسخ كود الغرفة  (" .. invCode .. ")", "COPY_CODE", nil, invCode ~= ".....")
        addLobRow(7, "🛡️  مركز إصلاح BODKA  ·  👤 " .. (charObj and charObj.nameEn or "NICKY"), "OPEN_TOOLS", nil, true)
        addLobRow(8, "✕  مغادرة الغرفة", "LEAVE_ROOM", nil, true)

        local escHint = makeText(tree, "ESC للعب  ·  F2 فك التعلّق  ·  G إهداء غرض  ·  H نداء سريع", math.floor(14 * u), GREY)
        if escHint then addToCanvas(canvas, escHint, leftX + math.floor(38 * u), y0 + 9 * lobGap + math.floor(2 * u)) end
        drawNote(y0 + 9 * lobGap + math.floor(22 * u))

        -- Clean 3-Section Right Card: Rules + Roster + Compact Shortcuts
        local rx, ry, rw, rh = rightCardRect(lobW, fy + math.floor(26 * u), math.floor(545 * u))
        addImage(tree, canvas, Look.texBack2, rx, ry, rw, rh, CARD_TINT)

        -- Section 1: Active Room Rules Summary (compact 2-line layout, zero horizontal clipping!)
        local rRulesT = makeText(tree, "إعدادات الغرفة الحالية:", math.floor(18 * u), GOLD)
        if rRulesT then addToCanvas(canvas, rRulesT, rx + math.floor(26 * u), ry + math.floor(20 * u)) end
        local rLine1 = makeText(tree, string.format("%s · %s · %s",
            modeShort(cfg.mode), stg.nameEn, (cfg.roundMin == 0) and "مفتوح" or (tostring(cfg.roundMin) .. "د")), math.floor(15 * u), CYAN)
        local rLine2 = makeText(tree, string.format("سرعة %d · قفز %.1fx · AI: %s",
            cfg.playerSpd or 395, cfg.jumpMult or 1.0, (cfg.aiMode == "OFF") and "مغلق" or ((cfg.aiMode == "NORMAL") and "عادي" or "ذكي")), math.floor(14 * u), WHITE)
        if rLine1 then addToCanvas(canvas, rLine1, rx + math.floor(26 * u), ry + math.floor(50 * u)) end
        if rLine2 then addToCanvas(canvas, rLine2, rx + math.floor(26 * u), ry + math.floor(74 * u)) end

        -- Section 2: Connected Roster
        local rTitle = makeText(tree, string.format("اللاعبون (%d / 8)", #peers + 1), math.floor(19 * u), GOLD)
        if rTitle then addToCanvas(canvas, rTitle, rx + math.floor(26 * u), ry + math.floor(114 * u)) end

        local myRoleStr = isPvp and (gs.isPvpNeighbor and "الجار" or "متسلل") or (isHost and "المضيف" or "أنت")
        local meRow = makeText(tree, string.format("★ %s  [Lv.%d · %s]", prof.name, lv, myRoleStr), math.floor(16 * u), (isPvp and gs.isPvpNeighbor) and RED or GREEN)
        if meRow then addToCanvas(canvas, meRow, rx + math.floor(26 * u), ry + math.floor(148 * u)) end

        local py = ry + math.floor(180 * u)
        if #peers == 0 then
            local emptyT = makeText(tree, "بانتظار دخول خويك بالكود " .. invCode .. "...", smallFont, GREY)
            if emptyT then addToCanvas(canvas, emptyT, rx + math.floor(26 * u), py) end
        else
            for idx, pr in ipairs(peers) do
                if idx > 6 then break end
                local prIsNgh = isPvp and (ipc.oidMatch(pr.oid, gs.neighborOid) or pr.isPvpNeighbor)
                local roleBadge = isPvp and (prIsNgh and "الجار" or "متسلل") or (puppet.CHARS[pr.charId] and puppet.CHARS[pr.charId].nameEn or "NICKY")
                local line = string.format("● %s  [%s · %dms]", pr.name, roleBadge, pr.ping or 20)
                local pt = makeText(tree, line, math.floor(15 * u), prIsNgh and RED or WHITE)
                if pt then addToCanvas(canvas, pt, rx + math.floor(26 * u), py + (idx - 1) * math.floor(29 * u)) end
            end
        end

        -- Section 3: Compact Shortcuts Footer
        local guideY = ry + rh - math.floor(126 * u)
        local g1 = makeText(tree, "أهم الاختصارات:", math.floor(16 * u), GOLD)
        local g2 = makeText(tree, "M / F8 : القائمة  ·  G : إهداء غرض  ·  H : نداء سريع", math.floor(14 * u), CYAN)
        local g3 = makeText(tree, "V / X : قدرات الطور  ·  F5 : تخطي مشهد / تشتيت الجار", math.floor(14 * u), WHITE)
        local g4 = makeText(tree, "F6 : نقل سريع  ·  F7 : علامة  ·  F9 : إخفاء الشريط", math.floor(14 * u), WHITE)
        if g1 then addToCanvas(canvas, g1, rx + math.floor(26 * u), guideY) end
        if g2 then addToCanvas(canvas, g2, rx + math.floor(26 * u), guideY + math.floor(26 * u)) end
        if g3 then addToCanvas(canvas, g3, rx + math.floor(26 * u), guideY + math.floor(50 * u)) end
        if g4 then addToCanvas(canvas, g4, rx + math.floor(26 * u), guideY + math.floor(74 * u)) end
    end

    if selIdx < 1 then selIdx = 1 end
    if selIdx > #buttons then selIdx = math.max(1, #buttons) end
    for i, b in ipairs(buttons) do
        styleButton(b.btn, i == selIdx, b.enabled, b.tb, b.bgImg, b.pinnedActive)
    end
    -- Apply GameAndUIEx focus AFTER drawInputBox() created activeTextBox so EditableTextBox gets direct focus!
    lockMenuInput(true)
    if isObj(activeTextBox) then
        pcall(function() activeTextBox:SetKeyboardFocus() end)
    end
    diagStats.buildOk = diagStats.buildOk + 1
    ipc.log(string.format("Built UI screen=%s tab=%d buttons=%d viewport=%.0fx%.0f", tostring(screen), cfgTab, #buttons, vw, vh))
    return true
end

-- Spinning 3D preview beside the Profile screen!
local function tickCharPreview(prof)
    local wantChar = nil
    if menuOpen and screen == "PROFILE" then
        wantChar = prof.charId or 0
    end

    if wantChar == nil then
        destroyPreview()
        return
    end

    if previewPuppet and (not previewPuppet:isAlive() or previewPuppet.charId ~= wantChar) then
        destroyPreview()
    end

    local camLoc, camRot = puppet.camera()
    if not camLoc or not camRot then return end

    local yr = math.rad(camRot.Yaw or 0)
    local s, c = math.sin(yr), math.cos(yr)
    local feet = {
        x = camLoc.X + c * 330.0 - s * 105.0,
        y = camLoc.Y + s * 330.0 + c * 105.0,
        z = camLoc.Z - 125.0,
    }
    previewSpin = (previewSpin + 1.8) % 360.0
    local pose = { x = feet.x, y = feet.y, z = feet.z, yaw = (camRot.Yaw or 0) + 180.0 + previewSpin, bx = 0, by = 0, spd = 0 }

    if previewPuppet then
        previewPuppet:update(pose, 1.0)
    else
        previewPuppet = puppet.createPuppet("", pose, wantChar)
    end
end

-- ============================================================================
-- 3. IN-GAME HUD BAR + TOAST + 3D FLOATING OVERHEAD FRIEND NAME TAGS + PINGS
-- ============================================================================
local hudOv = nil
local hudVisible = true
local hudBarText = nil
local hudToastBorder = nil
local hudToastText = nil
local hudBannerBorder = nil
local hudBannerText = nil
local toastMsg = ""
local toastUntil = 0
local bannerMsg = ""
local bannerColor = RED
local bannerUntil = 0
local tagPool = {} -- { border, text, slot }

function M.toggleHud()
    hudVisible = not hudVisible
end

function M.toast(msg, durationSec)
    toastMsg = tostring(msg or "")
    toastUntil = os.clock() + (durationSec or 4.5)
end

function M.banner(msg, isRed, durationSec)
    bannerMsg = tostring(msg or "")
    bannerColor = isRed and { R = 0.62, G = 0.03, B = 0.03, A = 0.94 } or { R = 0.04, G = 0.24, B = 0.12, A = 0.94 }
    bannerUntil = os.clock() + (durationSec or 3.5)
end

local function ensureHudOverlay()
    if isOverlayAlive(hudOv) then
        pcall(function()
            if not hudOv.widget:IsInViewport() then hudOv.widget:AddToViewport(10) end
        end)
        return hudOv
    end
    hudOv = createOverlay(10)
    hudBarText = nil
    hudToastBorder = nil
    hudToastText = nil
    hudBannerBorder = nil
    hudBannerText = nil
    tagPool = {}
    if not hudOv then return nil end

    ensureLookAssets()
    local vw, vh = getViewportScaledSize()
    local u = vh / 1080.0
    local tree, canvas = hudOv.tree, hudOv.canvas

    -- Top Hello Neighbor Back2 status pill
    local barBorder = makeWidgetObj(tree, "/Script/UMG.Border")
    local barText = makeText(tree, "", math.floor(17 * u), WHITE)
    if barBorder and barText then
        pcall(function()
            if isObj(Look.texBack2) then barBorder:SetBrushFromTexture(Look.texBack2) end
            barBorder:SetBrushColor({ R = 1.0, G = 1.0, B = 1.0, A = 0.90 })
            barBorder:SetPadding({ Left = math.floor(24 * u), Top = math.floor(7 * u), Right = math.floor(24 * u), Bottom = math.floor(7 * u) })
            barBorder:SetContent(barText)
            barBorder:SetVisibility(3)
        end)
        local sl = addToCanvas(canvas, barBorder, 0, math.floor(14 * u), nil, nil, 0.5, 0.0)
        if sl then
            pcall(function() sl:SetAnchors({ Minimum = { X = 0.5, Y = 0.0 }, Maximum = { X = 0.5, Y = 0.0 } }) end)
        end
        hudBarText = { border = barBorder, text = barText, last = "" }
    end

    -- Toast pill right below top bar
    local tBorder = makeWidgetObj(tree, "/Script/UMG.Border")
    local tText = makeText(tree, "", math.floor(18 * u), GOLD)
    if tBorder and tText then
        pcall(function()
            if isObj(Look.texBack2) then tBorder:SetBrushFromTexture(Look.texBack2) end
            tBorder:SetBrushColor({ R = 0.06, G = 0.14, B = 0.10, A = 0.92 })
            tBorder:SetPadding({ Left = math.floor(22 * u), Top = math.floor(6 * u), Right = math.floor(22 * u), Bottom = math.floor(6 * u) })
            tBorder:SetContent(tText)
            tBorder:SetVisibility(1)
        end)
        local sl = addToCanvas(canvas, tBorder, 0, math.floor(58 * u), nil, nil, 0.5, 0.0)
        if sl then
            pcall(function() sl:SetAnchors({ Minimum = { X = 0.5, Y = 0.0 }, Maximum = { X = 0.5, Y = 0.0 } }) end)
        end
        hudToastBorder = tBorder
        hudToastText = tText
    end

    -- Dramatic Center Banner (PvP Catch Jumpscare / Role Reveal!)
    local bBorder = makeWidgetObj(tree, "/Script/UMG.Border")
    local bText = makeText(tree, "", math.floor(30 * u), WHITE)
    if bBorder and bText then
        pcall(function()
            if isObj(Look.texBack2) then bBorder:SetBrushFromTexture(Look.texBack2) end
            bBorder:SetBrushColor({ R = 0.62, G = 0.03, B = 0.03, A = 0.94 })
            bBorder:SetPadding({ Left = math.floor(42 * u), Top = math.floor(20 * u), Right = math.floor(42 * u), Bottom = math.floor(20 * u) })
            bBorder:SetContent(bText)
            bBorder:SetVisibility(1)
        end)
        local sl = addToCanvas(canvas, bBorder, 0, math.floor(vh * 0.34), nil, nil, 0.5, 0.5)
        if sl then
            pcall(function() sl:SetAnchors({ Minimum = { X = 0.5, Y = 0.0 }, Maximum = { X = 0.5, Y = 0.0 } }) end)
        end
        hudBannerBorder = bBorder
        hudBannerText = bText
    end

    return hudOv
end

local function ensureTagSlot(idx)
    if tagPool[idx] then return tagPool[idx] end
    if not hudOv then return nil end
    ensureLookAssets()
    local _, vh = getViewportScaledSize()
    local u = vh / 1080.0
    local border = makeWidgetObj(hudOv.tree, "/Script/UMG.Border")
    local tb = makeText(hudOv.tree, "", math.floor(16 * u), WHITE)
    if not border or not tb then return nil end
    pcall(function()
        if isObj(Look.texBack2) then border:SetBrushFromTexture(Look.texBack2) end
        border:SetBrushColor({ R = 1.0, G = 1.0, B = 1.0, A = 0.90 })
        border:SetPadding({ Left = math.floor(12 * u), Top = math.floor(4 * u), Right = math.floor(12 * u), Bottom = math.floor(4 * u) })
        border:SetContent(tb)
        border:SetVisibility(1)
    end)
    local sl = addToCanvas(hudOv.canvas, border, 0, 0, nil, nil, 0.5, 1.0)
    tagPool[idx] = { border = border, text = tb, slot = sl, lastStr = "", lastColor = nil }
    return tagPool[idx]
end

-- Update top HUD, toast, dramatic PvP banner, AND 3D floating name tags above every friend + ping markers!
function M.tickHudAndTags(netState, markers, prof, gs)
    gs = gs or {}
    local inRoom = netState and (netState.roomId ~= ipc.DIAG_ROOM_ID) and (netState.status == "IN" or netState.status == "CONNECTING")
    local now = os.clock()
    local showToast = (toastMsg ~= "" and now < toastUntil)
    local showBanner = (bannerMsg ~= "" and now < bannerUntil)

    if (not inRoom) and (not showToast) and (not showBanner) then
        if isOverlayAlive(hudOv) then
            pcall(function() hudOv.widget:SetVisibility(1) end)
        end
        return
    end

    local ov = ensureHudOverlay()
    if not ov then return end
    pcall(function() ov.widget:SetVisibility(3) end) -- HitTestInvisible

    -- 1. Top status bar (mode-aware!)
    if hudBarText then
        if inRoom and hudVisible and (not menuOpen) then
            local peers = netState.peers or {}
            local barStr
            local barColor = { R = 1.0, G = 1.0, B = 1.0, A = 0.90 }
            if netState.status == "CONNECTING" then
                barStr = "BODKA ONLINE  |  جاري الاتصال بسحابة Edge...  |  M / F8 القائمة"
            elseif gs.mode == "PVP" or gs.mode == "HIDE" or gs.mode == "TURBO" then
                local cfg = gs.cfg or {}
                local remSec = math.max(0, math.floor((gs.roundEndsAt or 0) - now))
                local mm, ss = math.floor(remSec / 60), remSec % 60
                local tStr = (cfg.roundMin == 0) and "مفتوح" or ((gs.roundEndsAt and gs.roundEndsAt > 0) and string.format("%02d:%02d", mm, ss) or "--:--")
                local hideRem = math.max(0, math.floor((gs.hideEndsAt or 0) - now))
                local abOn = (cfg.abilities ~= false)
                local modeTag = (gs.mode == "TURBO") and "توربو | " or ""
                if gs.mode == "HIDE" and hideRem > 0 then
                    barStr = gs.isPvpNeighbor
                        and string.format("الغميضة — انتظر %d ثانية لين يتخبون المتسللين!", hideRem)
                        or  string.format("الغميضة — تخبّى بسرعة! باقي %d ثانية قبل يطلع الجار!", hideRem)
                    barColor = { R = 0.25, G = 0.12, B = 0.45, A = 0.94 }
                elseif gs.isPvpNeighbor then
                    local vCd = math.max(0, math.ceil((gs.senseCdUntil or 0) - now))
                    local xCd = math.max(0, math.ceil((gs.rageCdUntil or 0) - now))
                    local abPart = abOn and string.format(" | V حس(%s) · X غضب(%s)", vCd > 0 and (vCd .. "s") or "جاهز", xCd > 0 and (xCd .. "s") or "جاهز") or ""
                    barStr = string.format("%sالجار | %s | صيدات: %d%s | M القائمة", modeTag, tStr, gs.catchScore or 0, abPart)
                    barColor = (gs.rageActiveUntil and now < gs.rageActiveUntil)
                        and { R = 0.80, G = 0.05, B = 0.05, A = 0.96 }
                        or  { R = 0.55, G = 0.08, B = 0.08, A = 0.92 }
                elseif gs.distToThreat and gs.distToThreat <= 12.0 then
                    barStr = string.format("تنبيه: الجار الحقيقي (%s) قريب منك (%dm) — اهرب! | %s",
                        gs.neighborName or "الجار", math.floor(gs.distToThreat + 0.5), tStr)
                    barColor = { R = 0.72, G = 0.06, B = 0.06, A = 0.95 }
                else
                    local vCd = math.max(0, math.ceil((gs.lureCdUntil or 0) - now))
                    local abPart = abOn and string.format(" | V تشتيت(%s)", vCd > 0 and (vCd .. "s") or "جاهز") or ""
                    barStr = string.format("%sمتسلل | %s | الجار: %s | صيدات: %d%s · G غرض · H نداء",
                        modeTag, tStr, gs.neighborName or "الجار", gs.catchScore or 0, abPart)
                end
            else
                local cfg = gs.cfg or {}
                if cfg.aiMode == "OFF" then
                    barStr = string.format(
                        "BODKA استكشاف حر | %s | لاعبين: %d | %dms | M القائمة · G غرض · F6 نقل",
                        netState.inviteCode ~= "" and netState.inviteCode or "LIVE",
                        #peers + 1,
                        netState.ping or 18
                    )
                elseif gs.aiState == 2 and gs.aiTargetIsMe then
                    barStr = string.format("🚨 الجار يطاردك الآن! (%dm) — اهرب! | F5 تشتيت · G غرض",
                        math.floor((gs.distToAiNeighbor or 0) + 0.5))
                    barColor = { R = 0.78, G = 0.06, B = 0.06, A = 0.96 }
                elseif gs.aiState == 2 then
                    barStr = string.format("⚠️ الجار يطارد %s! (%dm) — فرصتك تدخل البيت! | M القائمة",
                        (gs.aiTargetName ~= "" and gs.aiTargetName or "خويك"), math.floor((gs.distToAiNeighbor or 0) + 0.5))
                    barColor = { R = 0.70, G = 0.28, B = 0.04, A = 0.94 }
                elseif gs.aiState == 1 or gs.aiState == 3 then
                    barStr = string.format("👀 الجار %s (%dm) | F5 تشتيت · G أعطِ غرض · H نداء",
                        (gs.aiState == 1) and "سمع صوت ويتفقّد!" or "يدوّر عليكم بالبيت!",
                        math.floor((gs.distToAiNeighbor or 0) + 0.5))
                    barColor = { R = 0.58, G = 0.34, B = 0.05, A = 0.92 }
                elseif gs.distToAiNeighbor and gs.distToAiNeighbor <= 11.0 then
                    barStr = string.format("تنبيه: الجار AI قريب منك (%dm)! | F5 تشتيت · G أعطِ غرض · H نداء",
                        math.floor(gs.distToAiNeighbor + 0.5))
                    barColor = { R = 0.65, G = 0.14, B = 0.05, A = 0.94 }
                else
                    barStr = string.format(
                        "BODKA تعاون v4.0 | %s | لاعبين: %d | %dms | G غرض · H نداء · F5 تشتيت · F6 نقل",
                        netState.inviteCode ~= "" and netState.inviteCode or "LIVE",
                        #peers + 1,
                        netState.ping or 18
                    )
                end
            end
            pcall(function()
                hudBarText.border:SetVisibility(3)
                hudBarText.border:SetBrushColor(barColor)
                if hudBarText.last ~= barStr then
                    hudBarText.last = barStr
                    hudBarText.text:SetText(toFText(barStr))
                end
            end)
        else
            pcall(function() hudBarText.border:SetVisibility(1) end)
        end
    end

    -- 2. Toast banner
    if hudToastBorder and hudToastText then
        pcall(function()
            if showToast and (not menuOpen) then
                hudToastBorder:SetVisibility(3)
                hudToastText:SetText(toFText(toastMsg))
            else
                hudToastBorder:SetVisibility(1)
            end
        end)
    end

    -- 2b. Dramatic Center PvP Catch / Role Banner
    if hudBannerBorder and hudBannerText then
        pcall(function()
            if showBanner and (not menuOpen) then
                hudBannerBorder:SetVisibility(3)
                hudBannerBorder:SetBrushColor(bannerColor)
                hudBannerText:SetText(toFText(bannerMsg))
            else
                hudBannerBorder:SetVisibility(1)
            end
        end)
    end

    -- 3. Floating 3D overhead name tags & ping markers (hidden while menu is open)
    local hideTags = menuOpen or isNativeMenuVisibleFast()
    local wll = puppet.loadAsset("/Script/UMG.Default__WidgetLayoutLibrary")
    local pc = puppet.getPlayerController()
    local camLoc, camRot = puppet.camera()
    local vw, vh = getViewportScaledSize()

    local used = 0
    if (not hideTags) and wll and pc and markers and #markers > 0 then
        for _, mk in ipairs(markers) do
            used = used + 1
            local slotObj = ensureTagSlot(used)
            if slotObj then
                local sx, sy, onScreen = 0, 0, false
                local distM = 0
                if camLoc then
                    local dx = mk.pos.X - camLoc.X
                    local dy = mk.pos.Y - camLoc.Y
                    local dz = mk.pos.Z - camLoc.Z
                    distM = math.floor(math.sqrt(dx*dx + dy*dy + dz*dz) / 100.0 + 0.5)
                end

                pcall(function()
                    local outPos = { X = 0.0, Y = 0.0 }
                    local okProj = wll:ProjectWorldLocationToWidgetPosition(pc, mk.pos, outPos)
                    if okProj and outPos and outPos.X and outPos.Y then
                        sx = outPos.X
                        sy = outPos.Y
                        onScreen = (sx >= 20 and sx <= vw - 20 and sy >= 40 and sy <= vh - 20)
                    end
                end)

                local visible = onScreen
                local label = mk.label
                if distM >= 5 then
                    label = string.format("%s (%dm)", mk.label, distM)
                end

                -- Realistic stealth in PvP mode (unless pvpRadar is enabled!): hide distant tags!
                if mk.maxDistM and distM > mk.maxDistM then
                    visible = false
                elseif (not onScreen) and ((not mk.noOffscreen) and (prof.showThroughWalls or mk.alwaysShow)) and camLoc and camRot then
                    -- Clamp gracefully to left/right edge when friend is behind you
                    local ang = math.deg(math.atan(mk.pos.Y - camLoc.Y, mk.pos.X - camLoc.X))
                    local rel = ((ang - (camRot.Yaw or 0) + 540.0) % 360.0) - 180.0
                    sx = (rel >= 0) and (vw - 110) or 110
                    sy = math.max(95, math.min(vh - 60, vh * 0.45))
                    label = (rel >= 0) and (label .. " ►") or ("◄ " .. label)
                    visible = true
                elseif onScreen then
                    sx = math.max(80, math.min(vw - 80, sx))
                    sy = math.max(65, math.min(vh - 25, sy))
                end

                pcall(function()
                    if visible then
                        slotObj.border:SetVisibility(3)
                        if slotObj.slot then slotObj.slot:SetPosition({ X = sx, Y = sy }) end
                        if slotObj.lastStr ~= label then
                            slotObj.lastStr = label
                            slotObj.text:SetText(toFText(label))
                        end
                        if slotObj.lastColor ~= mk.color then
                            slotObj.lastColor = mk.color
                            applyTextColor(slotObj.text, mk.color or GOLD)
                        end
                    else
                        slotObj.border:SetVisibility(1)
                    end
                end)
            end
        end
    end

    for i = used + 1, #tagPool do
        pcall(function() tagPool[i].border:SetVisibility(1) end)
    end
end

-- ============================================================================
-- 4. MENU TICK & ACTION DISPATCHER
-- ============================================================================
local lastMenuScan = 0
local lastInjVerify = 0
local lastStyledSel = -1
local lastInjHover = nil
local menuCursorForced = false
local lastToggleAt = 0
local lastLobbyRebuildAt = 0

function M.tickMenu(netState, prof, callbacks, gs)
    gs = gs or {}
    local now = os.clock()
    local curW = puppet.getWorld()
    if not curW then
        injectedMenu = nil
        return
    end
    if injectedMenu and injectedMenu.worldAddr ~= objAddr(curW) then
        injectedMenu = nil
    end

    -- Periodically inject into native Start / Pause menu ONLY every 1.5s when not already injected (zero gameplay hitch!)
    if (not menuOpen) and (now - lastMenuScan >= 1.5) then
        lastMenuScan = now
        if not (injectedMenu and isObj(injectedMenu.entryBtn)) then
            tryInjectIntoNativeMenu()
        end
    end

    -- Verify injectedMenu is STILL live in UE4's FUObjectArray every 0.5s (120x faster than 60s GC, zero FPS cost!)
    if injectedMenu and (now - lastInjVerify >= 0.5) then
        lastInjVerify = now
        local liveInj = findLiveNativeMenuByAddr(injectedMenu.widgetAddr)
        if not liveInj then
            injectedMenu = nil
            lastInjHover = nil
        end
    end

    -- Hide native ScreenMenuPause underneath ONLY when our BODKA overlay is genuinely visible on screen!
    if injectedMenu and injectedMenu.widget then
        pcall(function()
            if isObj(injectedMenu.widget) and isObj(injectedMenu.widget.ScreenMenuPause) then
                local hideNat = menuOpen and isOverlayAlive(menuOv)
                injectedMenu.widget.ScreenMenuPause:SetVisibility(hideNat and 1 or 4)
            end
        end)
    end

    -- Check mouse hover / click on our injected button in Hello Neighbor's Start/Pause Menu!
    if injectedMenu and (not menuOpen) then
        local okVis, inVP = pcall(function()
            return isObj(injectedMenu.widget) and injectedMenu.widget:IsInViewport()
        end)
        local pc = puppet.getPlayerController()
        if okVis and inVP then
            -- Ensure mouse cursor is visible on Start/Pause Menu so players can click 'BODKA ONLINE' directly!
            if pc then pcall(function() pc.bShowMouseCursor = true; menuCursorForced = true end) end
        elseif menuCursorForced then
            menuCursorForced = false
            if pc then pcall(function() pc.bShowMouseCursor = false end) end
        end
        local okH, hovered, pressed = pcall(function()
            if not isObj(injectedMenu.entryBtn) then return false, false end
            return injectedMenu.entryBtn:IsHovered(), injectedMenu.entryBtn:IsPressed()
        end)
        if okH then
            if lastInjHover ~= hovered then
                lastInjHover = hovered
                applyTextColor(injectedMenu.entryText, hovered and GOLD or WHITE)
                pcall(function()
                    injectedMenu.entryBtn:SetBackgroundColor(hovered and { R = 0.03, G = 0.03, B = 0.04, A = 0.96 } or { R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
                end)
            end
            if pressed and (not injectedMenu.wasPressed) then
                injectedMenu.wasPressed = true
                local isReal = netState and (netState.roomId ~= ipc.DIAG_ROOM_ID) and (netState.status == "IN" or netState.status == "CONNECTING")
                if netState and netState.roomId == ipc.DIAG_ROOM_ID then ipc.leave() end
                if isReal then
                    M.open("LOBBY", prof)
                else
                    M.open(nil, prof)
                end
            elseif not pressed then
                injectedMenu.wasPressed = false
            end
        else
            injectedMenu = nil
        end
        -- Second native Main Menu button: direct 1-click access to all 15 Unlocked Story + Secret Maps!
        if injectedMenu and injectedMenu.entryBtn2 then
            local okH2, hov2, prs2 = pcall(function()
                if not isObj(injectedMenu.entryBtn2) then return false, false end
                return injectedMenu.entryBtn2:IsHovered(), injectedMenu.entryBtn2:IsPressed()
            end)
            if okH2 then
                if injectedMenu.lastHover2 ~= hov2 then
                    injectedMenu.lastHover2 = hov2
                    applyTextColor(injectedMenu.entryText2, hov2 and GOLD or CYAN)
                    pcall(function()
                        injectedMenu.entryBtn2:SetBackgroundColor(hov2 and { R = 0.03, G = 0.05, B = 0.08, A = 0.96 } or { R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
                    end)
                end
                if prs2 and (not injectedMenu.wasPressed2) then
                    injectedMenu.wasPressed2 = true
                    M.open("STAGES", prof)
                elseif not prs2 then
                    injectedMenu.wasPressed2 = false
                end
            end
        end
    end

    -- Handle global inputs & menu inputs
    local inputs = (netState and netState.inputs) or {}
    local function doAction(act, arg)
        if act == "CLOSE" then
            M.close()
        elseif act == "GO_HOME" then
            screen = "HOME"; selIdx = 1; noteText = ""; drawnSig = ""
        elseif act == "GO_LOBBY" then
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
        elseif act == "OPEN_PROFILE" then
            screen = "PROFILE"; selIdx = 1; noteText = ""; drawnSig = ""
        elseif act == "OPEN_STAGES" then
            screen = "STAGES"; selIdx = 4; noteText = ""; drawnSig = ""
        elseif act == "STAGE_TAB" then
            stageTab = arg or 1; selIdx = stageTab; drawnSig = ""
        elseif act == "PLAY_STAGE_ID" then
            local sid = tonumber(arg) or 1
            local stg = puppet.STAGES[sid] or puppet.STAGES[1]
            if callbacks and callbacks.onSelectStagePlay then
                M.close()
                callbacks.onSelectStagePlay(sid, stg.map, stg.nameAr)
            elseif callbacks and callbacks.onStartAct then
                M.close()
                callbacks.onStartAct(stg.map, stg.nameAr)
            end
        elseif act == "OPEN_TOOLS" then
            if netState and netState.inviteCode and netState.inviteCode ~= "" then
                ipc.clipSet(netState.inviteCode)
                M.setNote("تم نسخ كود الغرفة (" .. netState.inviteCode .. ") للحافظة ✓", true)
            else
                noteText = ""
            end
            screen = "TOOLS"; selIdx = 1; drawnSig = ""
        elseif act == "DO_UNSTUCK" then
            M.close()
            if callbacks and callbacks.onUnstuck then callbacks.onUnstuck() end
        elseif act == "DO_RESCUE_ITEMS" then
            if callbacks and callbacks.onRescueItems then callbacks.onRescueItems() end
        elseif act == "DO_RESET_NGH" then
            if callbacks and callbacks.onResetNeighbor then callbacks.onResetNeighbor() end
        elseif act == "DO_RESET_WORLD" then
            if callbacks and callbacks.onResetServerWorld then callbacks.onResetServerWorld() end
        elseif act == "OPEN_NAME" then
            nameReturnScreen = "HOME"
            screen = "NAME"; typedText = prof.name or ""; selIdx = 1; noteText = ""; drawnSig = ""
        elseif act == "OPEN_NAME_FROM_PROFILE" then
            nameReturnScreen = "PROFILE"
            screen = "NAME"; typedText = prof.name or ""; selIdx = 1; noteText = ""; drawnSig = ""
        elseif act == "SAVE_NAME" then
            if isObj(activeTextBox) then
                pcall(function() typedText = activeTextBox:GetText():ToString() end)
            end
            local clean = (typedText or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if clean ~= "" then
                prof.name = clean
                ipc.saveProfile(prof)
                M.setNote("تم حفظ اسمك: " .. clean .. " ✓", true)
                screen = (nameReturnScreen == "PROFILE") and "PROFILE" or "HOME"
                selIdx = 1; drawnSig = ""
            else
                M.setNote("اكتب اسمك داخل المربع أولاً!", false)
            end
        elseif act == "TEST_HORN" then
            if callbacks and callbacks.onPlayHorn then callbacks.onPlayHorn() end
            M.setNote("طوووووووط! تم اختبار الصوت ✓", true)
        elseif act == "JOIN_PUBLIC" then
            if (prof.name or "") == "" then prof.name = "Player"; ipc.saveProfile(prof) end
            if callbacks and callbacks.onJoinPublic then callbacks.onJoinPublic() end
            ipc.joinPublic(prof.name, prof.oid)
            M.setNote("جاري الدخول لسيرفر BODKA العام...", true)
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
        elseif act == "OPEN_CREATE_ROOM" then
            cfgCreateMode = true
            cfgTab = 1
            screen = "ROOM_CFG"; selIdx = 4; noteText = ""; drawnSig = ""
        elseif act == "OPEN_ROOM_CFG" then
            cfgCreateMode = false
            cfgTab = 1
            screen = "ROOM_CFG"; selIdx = 4; noteText = ""; drawnSig = ""
        elseif act == "CFG_TAB" then
            cfgTab = arg or 1
            selIdx = cfgTab
            drawnSig = ""
        elseif act == "CFG_OPT" then
            local keyName = (type(arg) == "table") and arg.key or arg
            local dir     = (type(arg) == "table") and (arg.dir or 1) or 1
            if callbacks and callbacks.onCfgOption then
                callbacks.onCfgOption(keyName, dir, not cfgCreateMode)
            end
            drawnSig = ""
        elseif act == "CREATE_CUSTOM_ROOM" then
            if (prof.name or "") == "" then prof.name = "Player"; ipc.saveProfile(prof) end
            if callbacks and callbacks.onCreateCustomRoom then
                callbacks.onCreateCustomRoom()
            else
                ipc.host(prof.name, prof.oid)
            end
            cfgCreateMode = false
            M.setNote("جاري إنشاء غرفتك الخاصة بإعداداتك المتقدمة...", true)
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
        elseif act == "SAVE_ROOM_CFG" then
            if callbacks and callbacks.onSaveRoomConfig then callbacks.onSaveRoomConfig() end
            M.setNote("تم حفظ ومزامنة إعدادات الغرفة للجميع ✓", true)
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
        elseif act == "LOBBY_CYCLE_MODE" then
            local dir = tonumber(arg) or 1
            if callbacks and callbacks.onCfgOption then callbacks.onCfgOption("mode", dir, true) end
            drawnSig = ""
        elseif act == "LOBBY_TOGGLE_VIS" then
            if callbacks and callbacks.onCfgOption then callbacks.onCfgOption("roomVisibility", 1, true) end
            drawnSig = ""
        elseif act == "TOGGLE_EDITION" then
            prof.unlockHidden = not (prof.unlockHidden ~= false)
            if not prof.unlockHidden then
                if (prof.charId or 0) >= 4 then prof.charId = 0 end
                stageTab = 1
            end
            ipc.saveProfile(prof)
            if callbacks and callbacks.onToggleEdition then callbacks.onToggleEdition(prof.unlockHidden) end
            M.setNote(prof.unlockHidden and "🔓 تم تفعيل وضع فتح الأشياء والمابات المخفية (15 ماب) ✓" or "🏠 تم التبديل للوضع الأصلي الكلاسيكي (القصة فقط) ✓", true)
            drawnSig = ""
        elseif act == "OPEN_JOIN" then
            screen = "JOIN"; typedText = ""; selIdx = 1; noteText = ""; drawnSig = ""
        elseif act == "DO_JOIN" then
            if isObj(activeTextBox) then
                pcall(function() typedText = activeTextBox:GetText():ToString() end)
            end
            local codeClean = (typedText or ""):gsub("[^A-Za-z0-9%-]", ""):upper()
            if #codeClean < 4 then
                M.setNote("اكتب كود الغرفة (4 أحرف على الأقل مثل N5BN)!", false)
                return
            end
            if (prof.name or "") == "" then prof.name = "Player"; ipc.saveProfile(prof) end
            ipc.join(codeClean, prof.name, prof.oid)
            M.setNote("جاري البحث عن الغرفة " .. codeClean .. "...", true)
            drawnSig = ""
        elseif act == "SUMMON_ACT" then
            local sIdx = (gs.cfg and gs.cfg.stageIdx) or 1
            local stg = puppet.STAGES[sIdx] or puppet.STAGES[1]
            M.close()
            if callbacks and callbacks.onSummonAct then
                callbacks.onSummonAct(stg.map, stg.nameAr)
            else
                ipc.sendEvent("STAGE:" .. stg.map)
                M.toast("تم إرسال دعوة دخول " .. stg.nameAr .. " لأخوياك ✓", 3.5)
            end
        elseif act == "FRESH_RESTART_ACT" then
            local sIdx = (gs.cfg and gs.cfg.stageIdx) or 1
            local stg = puppet.STAGES[sIdx] or puppet.STAGES[1]
            M.close()
            if callbacks and callbacks.onFreshRestartAct then
                callbacks.onFreshRestartAct(stg.map, stg.nameAr)
            end
        elseif act == "START_ACT" then
            local sIdx = (gs.cfg and gs.cfg.stageIdx) or 1
            local stg = puppet.STAGES[sIdx] or puppet.STAGES[1]
            if callbacks and callbacks.onStartAct then
                M.close()
                callbacks.onStartAct(stg.map, stg.nameAr)
            else
                if netState and netState.isHost then ipc.sendEvent("STAGE:" .. stg.map) end
                M.close()
                if callbacks and callbacks.onOpenStage then callbacks.onOpenStage(stg.map) end
            end
        elseif act == "START_PVP_ROUND" then
            M.close()
            if callbacks and callbacks.onStartPvpRound then callbacks.onStartPvpRound() end
        elseif act == "GIVE_ITEM" then
            M.close()
            if callbacks and callbacks.onGiveItem then callbacks.onGiveItem() end
        elseif act == "CYCLE_CHAR" then
            local dir = tonumber(arg) or 1
            local maxC = (prof.unlockHidden == false) and 4 or puppet.CHAR_COUNT
            prof.charId = ((prof.charId or 0) + dir) % maxC
            ipc.saveProfile(prof)
            M.setNote("الشخصية: " .. (puppet.CHARS[prof.charId] and puppet.CHARS[prof.charId].nameAr or "نيكي") .. " ✓", true)
            drawnSig = ""
        elseif act == "COPY_CODE" then
            if netState and netState.inviteCode ~= "" then
                ipc.clipSet(netState.inviteCode)
                M.setNote("تم نسخ الكود للحافظة: " .. netState.inviteCode .. " ✓", true)
            end
        elseif act == "TOGGLE_WALLTAG" then
            prof.showThroughWalls = not prof.showThroughWalls
            ipc.saveProfile(prof)
            drawnSig = ""
        elseif act == "CHECK_UPDATE" then
            ipc.checkUpdate()
            M.setNote("جاري فحص التحديثات من سيرفر BODKA...", true)
        elseif act == "LEAVE_ROOM" then
            ipc.leave()
            M.setNote("تمت مغادرة الغرفة.", true)
            screen = "HOME"; selIdx = 1; drawnSig = ""
        end
    end

    for _, tok in ipairs(inputs) do
        local isReal = netState and (netState.roomId ~= ipc.DIAG_ROOM_ID) and (netState.status == "IN" or netState.status == "CONNECTING")
        if tok == "M_OPEN" then
            if (not menuOpen) and (now - lastToggleAt >= 0.35) then
                lastToggleAt = now
                if netState and netState.roomId == ipc.DIAG_ROOM_ID then ipc.leave() end
                M.open(isReal and "LOBBY" or nil, prof)
            end
        elseif tok == "F8" then
            if now - lastToggleAt >= 0.35 then
                lastToggleAt = now
                if menuOpen then
                    M.close()
                else
                    if netState and netState.roomId == ipc.DIAG_ROOM_ID then ipc.leave() end
                    M.open(isReal and "LOBBY" or nil, prof)
                end
            end
        elseif tok == "F9" and (not menuOpen) then
            M.toggleHud()
        elseif tok == "F6" and (not menuOpen) then
            if callbacks and callbacks.onTeleportFriend then callbacks.onTeleportFriend() end
        elseif (tok == "F7" or tok == "PING") and (not menuOpen) then
            if callbacks and callbacks.onDropPing then callbacks.onDropPing() end
        elseif tok == "GIVE_ITEM" and (not menuOpen) then
            if callbacks and callbacks.onGiveItem then callbacks.onGiveItem() end
        elseif tok == "F5_ACT" and (not menuOpen) then
            if callbacks and callbacks.onF5Action then callbacks.onF5Action() end
        elseif tok == "ABILITY_V" and (not menuOpen) then
            if callbacks and callbacks.onAbilityV then callbacks.onAbilityV() end
        elseif tok == "ABILITY_X" and (not menuOpen) then
            if callbacks and callbacks.onAbilityX then callbacks.onAbilityX() end
        elseif tok == "QUICK_COMM" and (not menuOpen) then
            if callbacks and callbacks.onQuickComm then callbacks.onQuickComm() end
        elseif tok == "UNSTUCK" and (not menuOpen) then
            if callbacks and callbacks.onUnstuck then callbacks.onUnstuck() end
        elseif menuOpen then
            if tok == "UP" and #buttons > 0 then
                for step = 1, #buttons do
                    local nxt = ((selIdx - 1 - step) % #buttons) + 1
                    if buttons[nxt].enabled then selIdx = nxt; break end
                end
            elseif tok == "DOWN" and #buttons > 0 then
                for step = 1, #buttons do
                    local nxt = ((selIdx - 1 + step) % #buttons) + 1
                    if buttons[nxt].enabled then selIdx = nxt; break end
                end
            elseif (tok == "LEFT" or tok == "RIGHT") and #buttons > 0 then
                local dir = (tok == "RIGHT") and 1 or -1
                local b = buttons[selIdx]
                if b and b.enabled then
                    if b.act == "CFG_OPT" then
                        doAction("CFG_OPT", { key = b.arg, dir = dir })
                    elseif b.act == "CFG_TAB" then
                        local nxtTab = ((cfgTab - 1 + dir) % 3) + 1
                        doAction("CFG_TAB", nxtTab)
                    elseif b.act == "STAGE_TAB" then
                        local nxtTab = ((stageTab - 1 + dir) % 3) + 1
                        doAction("STAGE_TAB", nxtTab)
                    elseif screen == "STAGES" then
                        local nxtTab = ((stageTab - 1 + dir) % 3) + 1
                        doAction("STAGE_TAB", nxtTab)
                    elseif b.act == "CYCLE_CHAR" then
                        doAction("CYCLE_CHAR", dir)
                    elseif b.act == "LOBBY_CYCLE_MODE" then
                        doAction("LOBBY_CYCLE_MODE", dir)
                    elseif b.act == "LOBBY_TOGGLE_VIS" then
                        doAction("LOBBY_TOGGLE_VIS", dir)
                    elseif b.act == "TOGGLE_EDITION" then
                        doAction("TOGGLE_EDITION", dir)
                    elseif screen == "ROOM_CFG" and (b.act == "CREATE_CUSTOM_ROOM" or b.act == "SAVE_ROOM_CFG") and selIdx < #buttons then
                        selIdx = selIdx + 1
                    elseif screen == "ROOM_CFG" and (b.act == "GO_HOME" or b.act == "GO_LOBBY") and selIdx > 1 then
                        selIdx = selIdx - 1
                    elseif screen == "ROOM_CFG" then
                        local nxtTab = ((cfgTab - 1 + dir) % 3) + 1
                        doAction("CFG_TAB", nxtTab)
                    end
                end
            elseif tok == "LCLICK" then
                if (now - lastMouseClickAt) >= 0.22 then
                    for i, b in ipairs(buttons) do
                        local okH, hov = pcall(function() return isObj(b.btn) and b.btn:IsHovered() end)
                        if okH and hov and b.enabled then
                            selIdx = i
                            lastMouseClickAt = now
                            mouseHeldLatch = true
                            doAction(b.act, b.arg)
                            break
                        end
                    end
                end
            elseif tok == "ENTER" then
                local b = buttons[selIdx]
                if b and b.enabled then doAction(b.act, b.arg) end
            elseif tok == "BACK" then
                if screen == "NAME" then
                    doAction(nameReturnScreen == "PROFILE" and "OPEN_PROFILE" or "GO_HOME")
                elseif screen == "JOIN" then
                    doAction("GO_HOME")
                elseif screen == "ROOM_CFG" then
                    doAction(cfgCreateMode and "GO_HOME" or "GO_LOBBY")
                elseif screen == "PROFILE" or screen == "STAGES" or screen == "TOOLS" then
                    local st = netState and netState.status or "IDLE"
                    doAction((st == "IN" or st == "CONNECTING") and "GO_LOBBY" or "GO_HOME")
                else
                    doAction("CLOSE")
                end
            elseif tok == "ERASE" then
                if screen == "NAME" or screen == "JOIN" then
                    -- UTF-8 safe backspace (removes last Unicode codepoint!)
                    local len = #typedText
                    while len > 0 do
                        local byte = string.byte(typedText, len)
                        len = len - 1
                        if byte < 0x80 or byte >= 0xC0 then break end
                    end
                    typedText = typedText:sub(1, len)
                    selIdx = 1; drawnSig = ""
                end
            elseif tok:sub(1, 5) == "CHAR:" then
                local ch = tok:sub(6)
                if screen == "NAME" and #typedText < 28 then
                    typedText = typedText .. ch
                    selIdx = 1; drawnSig = ""
                elseif screen == "JOIN" and #typedText < 12 and ch:match("^[A-Za-z0-9%-]$") then
                    typedText = typedText .. ch:upper()
                    selIdx = 1; noteText = ""; drawnSig = ""
                end
            elseif tok:sub(1, 6) == "PASTE:" then
                local clip = tok:sub(7):gsub("^%s+", ""):gsub("%s+$", "")
                if screen == "NAME" then
                    typedText = clip:sub(1, 24)
                    selIdx = 1; drawnSig = ""
                elseif screen == "JOIN" then
                    typedText = clip:gsub("[^A-Za-z0-9%-]", ""):upper():sub(1, 12)
                    selIdx = 1; noteText = ""; drawnSig = ""
                end
            elseif tok == "COPY" and screen == "LOBBY" then
                doAction("COPY_CODE")
            end
        end
    end

    -- Auto-transition Join -> Lobby once connected!
    if menuOpen and screen == "JOIN" and netState and netState.roomId ~= ipc.DIAG_ROOM_ID and netState.status == "IN" then
        M.setNote("تم الدخول للغرفة بنجاح! ✓", true)
        screen = "LOBBY"
        selIdx = 1
        drawnSig = ""
    end

    if not menuOpen then
        destroyPreview()
        return
    end

    -- Rebuild UMG screen ONLY when layout/roster/cfg actually changed (NEVER on ping jitter or EditableTextBox creation!)
    local vw, vh = getViewportScaledSize()
    local peerSig = ""
    if netState and netState.peers then
        for _, p in ipairs(netState.peers) do
            peerSig = peerSig .. p.id .. p.name .. tostring(p.charId) .. tostring(p.mapName)
        end
    end
    local c = gs.cfg or {}
    local cfgSig = table.concat({
        tostring(cfgTab), tostring(stageTab), tostring(cfgCreateMode),
        tostring(c.mode or ""), tostring(c.stageIdx or 1), tostring(c.neighborPick or ""),
        tostring(c.roundMin or 3), tostring(c.hideSec or 25), tostring(c.autoSwap),
        tostring(c.playerSpd or 395), tostring(c.neighborSpd or 485), tostring(c.jumpMult or 1.0),
        tostring(c.catchDist or 165), tostring(c.abilities), tostring(c.trade),
        tostring(c.aiMode or "SMART"), tostring(c.radar or "SMART"),
        tostring(c.graceSec or 5), tostring(c.syncLevel or "FULL"), tostring(c.tpPolicy or "COOP"),
    }, ":")
    local sig = table.concat({
        screen,
        (screen == "NAME" or screen == "JOIN") and "" or typedText,
        noteText,
        tostring(noteOk),
        tostring(prof.charId),
        tostring(prof.name),
        tostring(prof.showThroughWalls),
        netState and netState.status or "",
        netState and tostring(netState.isHost) or "",
        netState and netState.inviteCode or "",
        netState and netState.colo or "",
        netState and netState.err or "",
        peerSig,
        tostring(math.floor(vw)),
        tostring(math.floor(vh)),
        tostring(gs.mode or "COOP"),
        tostring(gs.neighborOid or ""),
        tostring(gs.neighborName or ""),
        tostring(gs.roundNum or 1),
        tostring(gs.catchScore or 0),
        tostring(gs.inAct == true),
        tostring(gs.isAuthority == true),
        cfgSig,
    }, "|")

    if sig ~= drawnSig or not isOverlayAlive(menuOv) then
        local canRebuild = true
        if screen == "LOBBY" and isOverlayAlive(menuOv) and drawnSig ~= "" and (now - lastLobbyRebuildAt) < 0.35 and (not inputs or #inputs == 0) then
            canRebuild = false
        end
        if canRebuild then
            lastStyledSel = -1
            if rebuildScreen(netState, prof, gs) then
                drawnSig = sig
                if screen == "LOBBY" then lastLobbyRebuildAt = now end
            else
                drawnSig = ""
            end
        end
    elseif screen == "LOBBY" and isObj(lobbyStatusTb) and netState and netState.status == "IN" then
        -- Live-update Lobby ping text IN-PLACE with ZERO canvas clear or button flicker!
        local authTag = gs.isAuthority and "قائد التزامن" or "متزامن"
        local liveStr = string.format("متصل ✓ | %dms (%s) | %s | جولة %d · صيدات %d",
            netState.ping or 0, netState.colo or "EDGE", authTag, gs.roundNum or 1, gs.catchScore or 0)
        if liveStr ~= lobbyLastStatusStr then
            lobbyLastStatusStr = liveStr
            pcall(function() lobbyStatusTb:SetText(toFText(liveStr)) end)
        end
    end

    -- Mouse hover & single-edge click detection (global mouseHeldLatch prevents double-firing across screen rebuilds!)
    local anyPressed = false
    for i, b in ipairs(buttons) do
        local okB, hov, prs = pcall(function()
            if not isObj(b.btn) then return false, false end
            return b.btn:IsHovered(), b.btn:IsPressed()
        end)
        if okB then
            if hov and b.enabled then selIdx = i end
            if prs then
                anyPressed = true
                if b.enabled and (not mouseHeldLatch) and (now - lastMouseClickAt) >= 0.25 then
                    mouseHeldLatch = true
                    lastMouseClickAt = now
                    doAction(b.act, b.arg)
                    break
                end
            end
        end
    end
    if not anyPressed then
        mouseHeldLatch = false
    end

    -- Update selection highlight brushes ONLY when selection actually changed (zero per-frame UMG churn!)
    if lastStyledSel ~= selIdx then
        lastStyledSel = selIdx
        for i, b in ipairs(buttons) do
            styleButton(b.btn, i == selIdx, b.enabled, b.tb, b.bgImg, b.pinnedActive)
        end
    end

    -- Live 3D spinning character preview beside the Profile screen
    tickCharPreview(prof)
end

-- ============================================================================
-- SECRET HACKER / ADMIN RIGHT-SIDE TERMINAL OVERLAY + 6s FULLSCREEN PHOTO SCARE
-- ============================================================================
local hackOv = nil
local hackRows = {}
local hackSelIdx = 1
local hackPage = 1 -- 1=Powers & Chaos, 2=Secret Spawns & Neighbor Chaos
local hackLastSig = ""

local scareOv = nil
local scareUntil = 0
local scareBuiltWorld = 0

local HACK_BG_DARK  = { R = 0.015, G = 0.035, B = 0.025, A = 0.94 }
local HACK_BG_ROW   = { R = 0.035, G = 0.075, B = 0.055, A = 0.92 }
local HACK_BG_SEL   = { R = 0.04,  G = 0.34,  B = 0.18,  A = 0.97 }
local HACK_BG_DANG  = { R = 0.38,  G = 0.04,  B = 0.08,  A = 0.96 }
local HACK_NEON_GRN = { R = 0.05,  G = 1.0,   B = 0.52,  A = 1.0 }
local HACK_NEON_RED = { R = 1.0,   G = 0.22,  B = 0.35,  A = 1.0 }
local HACK_NEON_CYN = { R = 0.20,  G = 0.92,  B = 1.0,   A = 1.0 }

local HACK_PAGES = {
    [1] = {
        title = "[1/2] القوى والفوضى (◀ / ▶ للصفحة 2)",
        items = {
            { id = "ESP",       label = "[ESP] تتبّع شامل (اللاعبين + الجار)",      toggle = "esp",   danger = false },
            { id = "FLY",       label = "[FLY] طيران حر (Space فوق / Ctrl تحت)",     toggle = "fly",   danger = false },
            { id = "SPEED",     label = "[SPD] سرعة خارقة + قفزة فضائية",            toggle = "speed", danger = false },
            { id = "GOD",       label = "[GOD] حصانة كاملة ضد الجار (لا تنمسك)",      toggle = "god",   danger = false },
            { id = "FULLIMG",   label = "[IMG 6s] صورة اللوحات فل سكرين 6ث للكل!",   toggle = nil,     danger = true  },
            { id = "JUMPSCARE", label = "[SCARE] جم سكير الجار المرعب للكل!",         toggle = nil,     danger = true  },
            { id = "KILL_ALL",  label = "[KILL] ذبح / إمساك كل اللاعبين فوراً!",      toggle = nil,     danger = true  },
            { id = "BOMB",      label = "[BOMB] قنابل وتفجير يطيرون بالسماء!",        toggle = nil,     danger = true  },
            { id = "CHAOS",     label = "[CHAOS] تخريب البيت (أبواب+شبابيك+أقفال)",   toggle = nil,     danger = true  },
            { id = "EXIT",      label = "[F3 / END] إيقاف وضع الهاك وإزالة الواجهة", toggle = nil,     danger = false },
        },
    },
    [2] = {
        title = "[2/2] الاستدعاءات والأسرار (◀ / ▶ للصفحة 1)",
        items = {
            { id = "BRING",      label = "[TP] سحب كل اللاعبين عندك الآن",             toggle = nil,            danger = false },
            { id = "TP_NGH",     label = "[NGH] رمي الجار فوق رأس أخوياك + مطاردة!",    toggle = nil,            danger = true  },
            { id = "FREEZE",     label = "[FRZ] تجميد / فك تجميد كل اللاعبين",          toggle = "frozenOthers", danger = true  },
            { id = "TRIP_NGH",   label = "[TRIP] سقّط الجار على وجهه فجأة (MixerFall)", toggle = nil,            danger = true  },
            { id = "SIZE_NGH",   label = "[SIZE] حجم الجار (عملاق 2.6x / قزم / طبيعي)", toggle = nil,            danger = true  },
            { id = "SPAWN_TRAP", label = "[TRAP] زرع فخ دببة حقيقي قدامك!",             toggle = nil,            danger = true  },
            { id = "SPAWN_ITEM", label = "[SPAWN] استدعاء أداة سرية",                   toggle = nil,            danger = false, dynamicSpawn = true },
            { id = "CYCLE_SPN",  label = "[NEXT] تغيير الأداة المستدعاة ◀ ▶",           toggle = nil,            danger = false },
            { id = "FIREWORKS",  label = "[FIRE] ألعاب نارية عملاقة وفوضى للكل!",       toggle = nil,            danger = true  },
            { id = "EXIT",       label = "[F3 / END] إيقاف وضع الهاك وإزالة الواجهة",   toggle = nil,            danger = false },
        },
    },
}

function M.triggerFullScreenImage(durationSec)
    scareUntil = os.clock() + (tonumber(durationSec) or 6.0)
    scareBuiltWorld = 0
    puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_scare_1_Cue.sosed_scare_1_Cue", 1.8, 1.0)
    puppet.playSound2DSafe("/Game/Sounds/Sosed/Animations/sosed_laugh_1_Cue.sosed_laugh_1_Cue", 1.4, 0.92)
end

function M.tickFullScreenImage()
    local now = os.clock()
    if now >= scareUntil or scareUntil <= 0 then
        if isOverlayAlive(scareOv) then
            pcall(function()
                scareOv.canvas:ClearChildren()
                scareOv.widget:SetVisibility(1)
            end)
        end
        scareBuiltWorld = 0
        return
    end

    local w = puppet.getWorld()
    if not w then return end
    local wAddr = objAddr(w)

    if (not isOverlayAlive(scareOv)) or scareBuiltWorld ~= wAddr then
        if isOverlayAlive(scareOv) then
            pcall(function() scareOv.canvas:ClearChildren(); scareOv.widget:RemoveFromParent() end)
        end
        local krl = puppet.loadAsset("/Script/Engine.Default__KismetRenderingLibrary")
        local imgPath = ipc.ensureCustomArtFile()
        local tex = nil
        if krl and imgPath then
            local okT, t = pcall(function() return krl:ImportFileAsTexture2D(w, imgPath) end)
            if okT and isObj(t) then tex = t end
        end
        if not isObj(tex) then
            scareUntil = 0
            return
        end
        scareOv = createOverlay(250)
        if not scareOv then return end
        scareBuiltWorld = wAddr
        local vw, vh = getViewportScaledSize()
        -- Fullscreen opaque backing + full-bleed photo covering 100% of the screen!
        local bg = makeWidgetObj(scareOv.tree, "/Script/UMG.Border")
        if bg then
            pcall(function() bg:SetBrushColor({ R = 0.0, G = 0.0, B = 0.0, A = 1.0 }); bg:SetVisibility(3) end)
            addToCanvas(scareOv.canvas, bg, 0, 0, vw, vh)
        end
        addImage(scareOv.tree, scareOv.canvas, tex, 0, 0, vw, vh, WHITE)
        pcall(function() scareOv.widget:SetVisibility(3) end)
    end
end

function M.closeHackMenu()
    hackLastSig = ""
    hackRows = {}
    if isOverlayAlive(hackOv) then
        pcall(function()
            hackOv.canvas:ClearChildren()
            hackOv.widget:SetVisibility(1)
        end)
    end
end

function M.tickHackOverlay(hackState, callbacks, inputs)
    M.tickFullScreenImage()
    if not hackState or not hackState.active then
        M.closeHackMenu()
        return
    end

    local curPageObj = HACK_PAGES[hackPage] or HACK_PAGES[1]
    local curItems = curPageObj.items

    -- Process keyboard controls for the 2-page right-side hacker panel (UP / DOWN / LEFT / RIGHT / ENTER)
    if inputs and #inputs > 0 and (not menuOpen) then
        for _, tok in ipairs(inputs) do
            if tok == "UP" then
                hackSelIdx = ((hackSelIdx - 2) % #curItems) + 1
                hackLastSig = ""
            elseif tok == "DOWN" then
                hackSelIdx = (hackSelIdx % #curItems) + 1
                hackLastSig = ""
            elseif tok == "LEFT" or tok == "RIGHT" then
                hackPage = (hackPage == 1) and 2 or 1
                curPageObj = HACK_PAGES[hackPage]
                curItems = curPageObj.items
                if hackSelIdx > #curItems then hackSelIdx = 1 end
                hackLastSig = ""
            elseif tok == "ENTER" then
                local it = curItems[hackSelIdx]
                if it and callbacks and callbacks.onHackAction then
                    callbacks.onHackAction(it.id)
                    hackLastSig = ""
                end
            end
        end
    end

    if not hackState.active then
        M.closeHackMenu()
        return
    end

    local spnIdx = hackState.spawnIdx or 1
    local nghSc = hackState.nghScale or 1.0
    local sig = string.format("%d|%d|%d|%d|%d|%d|%d|%d|%.2f",
        hackPage, hackSelIdx,
        hackState.esp and 1 or 0,
        hackState.fly and 1 or 0,
        hackState.speed and 1 or 0,
        hackState.god and 1 or 0,
        hackState.frozenOthers and 1 or 0,
        spnIdx, nghSc
    )
    if isOverlayAlive(hackOv) and sig == hackLastSig then return end
    hackLastSig = sig

    if not isOverlayAlive(hackOv) then
        hackOv = createOverlay(120)
        if not hackOv then return end
    end

    pcall(function()
        hackOv.canvas:ClearChildren()
        hackOv.widget:SetVisibility(3) -- HitTestInvisible so WASD/Mouse gameplay stays 100% responsive!
    end)

    local vw, vh = getViewportScaledSize()
    local u = vh / 1080.0
    local pw = math.floor(490 * u)
    local px = math.floor(vw - pw - 22 * u)
    local py = math.floor(72 * u)
    local ph = math.floor(705 * u)

    -- Neon outer frame
    local frame = makeWidgetObj(hackOv.tree, "/Script/UMG.Border")
    if frame then
        pcall(function() frame:SetBrushColor({ R = 0.02, G = 0.92, B = 0.48, A = 0.85 }); frame:SetVisibility(3) end)
        addToCanvas(hackOv.canvas, frame, px - 2, py - 2, pw + 4, ph + 4)
    end
    -- Deep obsidian hacker terminal panel
    local panel = makeWidgetObj(hackOv.tree, "/Script/UMG.Border")
    if panel then
        pcall(function() panel:SetBrushColor(HACK_BG_DARK); panel:SetVisibility(3) end)
        addToCanvas(hackOv.canvas, panel, px, py, pw, ph)
    end

    -- Header bar
    local hdr = makeWidgetObj(hackOv.tree, "/Script/UMG.Border")
    if hdr then
        pcall(function() hdr:SetBrushColor({ R = 0.02, G = 0.16, B = 0.09, A = 0.98 }); hdr:SetVisibility(3) end)
        addToCanvas(hackOv.canvas, hdr, px, py, pw, math.floor(92 * u))
    end
    local t1 = makeText(hackOv.tree, "// BODKA ROOT_OVERRIDE v5.0 // HACK", math.floor(19 * u), HACK_NEON_GRN)
    if t1 then addToCanvas(hackOv.canvas, t1, px + math.floor(16 * u), py + math.floor(10 * u)) end
    local tPage = makeText(hackOv.tree, curPageObj.title, math.floor(15 * u), GOLD)
    if tPage then addToCanvas(hackOv.canvas, tPage, px + math.floor(16 * u), py + math.floor(38 * u)) end
    local t2 = makeText(hackOv.tree, "↑/↓ اختيار · ◀/▶ صفحة · Enter تنفيذ · F3/END خروج", math.floor(12 * u), HACK_NEON_CYN)
    if t2 then addToCanvas(hackOv.canvas, t2, px + math.floor(16 * u), py + math.floor(64 * u)) end

    -- Render active page's 10 crisp rows
    local rowY = py + math.floor(104 * u)
    local rowH = math.floor(50 * u)
    local rowGap = math.floor(5 * u)
    local spnObj = puppet.HACK_SPAWN_ITEMS[spnIdx] or puppet.HACK_SPAWN_ITEMS[1]
    for i, it in ipairs(curItems) do
        local isSel = (i == hackSelIdx)
        local isOn = it.toggle and (hackState[it.toggle] == true)
        local bgCol = isSel and (it.danger and HACK_BG_DANG or HACK_BG_SEL) or HACK_BG_ROW
        local rb = makeWidgetObj(hackOv.tree, "/Script/UMG.Border")
        if rb then
            pcall(function() rb:SetBrushColor(bgCol); rb:SetVisibility(3) end)
            addToCanvas(hackOv.canvas, rb, px + math.floor(12 * u), rowY, pw - math.floor(24 * u), rowH)
        end
        local dispLbl = it.label
        if it.dynamicSpawn and spnObj then
            dispLbl = "[SPAWN] " .. spnObj.labelAr
        elseif it.id == "SIZE_NGH" then
            dispLbl = string.format("[SIZE] حجم الجار (حالي: %.1fx)", nghSc)
        end
        local statusTxt = ""
        if it.toggle then
            statusTxt = isOn and "  [ON]" or "  [OFF]"
        else
            statusTxt = isSel and "  [EXEC]" or ""
        end
        local txtCol = isSel and WHITE or (isOn and HACK_NEON_GRN or (it.danger and HACK_NEON_RED or { R = 0.86, G = 0.96, B = 0.90, A = 1.0 }))
        local prefix = isSel and "> " or "  "
        local rtb = makeText(hackOv.tree, prefix .. dispLbl .. statusTxt, math.floor(16 * u), txtCol)
        if rtb then
            addToCanvas(hackOv.canvas, rtb, px + math.floor(22 * u), rowY + math.floor(12 * u))
        end
        rowY = rowY + rowH + rowGap
    end

    -- Footer indicator
    local ft = makeText(hackOv.tree, "ROOT ACTIVE | PRESS [F3] OR [END] TO WIPE & EXIT", math.floor(13 * u), HACK_NEON_RED)
    if ft then addToCanvas(hackOv.canvas, ft, px + math.floor(18 * u), py + ph - math.floor(32 * u)) end
end

function M.onWorldChanged()
    -- Close menu & detach live UMG overlays cleanly BEFORE OpenLevel so controls/mouse NEVER stick and GC NEVER hits stale widgets!
    menuOpen = false
    screen = "CLOSED"
    drawnSig = ""
    buttons = {}
    activeTextBox = nil
    lobbyStatusTb = nil
    lobbyLastStatusStr = ""
    mouseHeldLatch = false
    hiddenNativeMenuAddr = 0
    if isOverlayAlive(menuOv) then
        pcall(function() menuOv.canvas:ClearChildren(); menuOv.widget:RemoveFromParent() end)
    end
    if isOverlayAlive(hudOv) then
        pcall(function() hudOv.canvas:ClearChildren(); hudOv.widget:RemoveFromParent() end)
    end
    if isOverlayAlive(hackOv) then
        pcall(function() hackOv.canvas:ClearChildren(); hackOv.widget:RemoveFromParent() end)
    end
    if isOverlayAlive(scareOv) then
        pcall(function() scareOv.canvas:ClearChildren(); scareOv.widget:RemoveFromParent() end)
    end
    pcall(function() setMouseForMenu(false) end)
    menuOv = nil
    hudOv = nil
    hackOv = nil
    scareOv = nil
    hackLastSig = ""
    scareBuiltWorld = 0
    hudBarText = nil
    hudToastBorder = nil
    hudToastText = nil
    hudBannerBorder = nil
    hudBannerText = nil
    tagPool = {}
    injectedMenu = nil
    clearLookRefs()
    cursorForcedByUs = false
    menuCursorForced = false
    lastStyledSel = -1
    lastInjHover = nil
    destroyPreview()
end

-- Clean full teardown for Zero-Restart In-Game Hot-Reload (leaves ZERO ghost widgets!)
function M.shutdownForReload()
    menuOpen = false
    screen = "CLOSED"
    drawnSig = ""
    buttons = {}
    activeTextBox = nil
    M.onWorldChanged()
end

return M
