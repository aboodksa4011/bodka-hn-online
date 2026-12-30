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

-- Cached Hello Neighbor visual look (font + button styles + textures)
local Look = {
    normalFont   = nil,
    styleOwner   = nil,
    selectStyle  = nil,
    normalStyle  = nil,
    texBack1     = nil,
    texBack2     = nil,
    texBackText  = nil,
    texBackBtn   = nil,
}

local function isStyleOwnerAlive()
    if not Look.styleOwner then return false end
    local ok, v = true, isObj(Look.styleOwner)
    if not (ok and v) then
        Look.styleOwner = nil
        Look.selectStyle = nil
        Look.normalStyle = nil
        return false
    end
    return true
end

local function ensureLookAssets()
    if not isObj(Look.normalFont) then
        Look.normalFont = puppet.loadAsset("/Game/Fonts/NormalFont.NormalFont")
    end
    if not isObj(Look.texBack1) then
        Look.texBack1 = puppet.loadAsset("/Game/UMG/Images/Back1.Back1")
    end
    if not isObj(Look.texBack2) then
        Look.texBack2 = puppet.loadAsset("/Game/UMG/Images/Back2.Back2")
    end
    if not isObj(Look.texBackText) then
        Look.texBackText = puppet.loadAsset("/Game/UMG/Images/BackText_1.BackText_1")
    end
    if not isObj(Look.texBackBtn) then
        Look.texBackBtn = puppet.loadAsset("/Game/UMG/Images/BackButton_1.BackButton_1")
    end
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

local function styleButton(btn, selected, enabled, tb, bgImg)
    if not isObj(btn) then return end
    -- Keep UButton background completely transparent; draw Hello Neighbor's BackButton_1 Image behind selected row!
    pcall(function()
        btn:SetBackgroundColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
    end)
    if isObj(bgImg) then
        pcall(function()
            bgImg:SetVisibility(selected and 3 or 1) -- HitTestInvisible when selected, Collapsed when not
        end)
    end
    if isObj(tb) then
        if not enabled then
            applyTextColor(tb, GREY)
        elseif selected then
            applyTextColor(tb, GOLD)
        else
            applyTextColor(tb, WHITE)
        end
    end
end

local function addButton(tree, canvas, x, y, w, h, labelStr, fontSize, enabled)
    ensureLookAssets()
    -- Authentic Hello Neighbor crooked black button brush behind the row (visible when selected!)
    local bgImg = addImage(tree, canvas, Look.texBackBtn or Look.texBack2, x - 12, y - 4, w + 24, h + 8, { R = 0.03, G = 0.03, B = 0.04, A = 0.96 })
    if bgImg then pcall(function() bgImg:SetVisibility(1) end) end

    local btn = makeWidgetObj(tree, "/Script/UMG.Button")
    if not btn then return nil end
    local tb = makeText(tree, labelStr, fontSize, enabled and WHITE or GREY)
    if not tb then return nil end
    pcall(function()
        local sl = btn:AddChild(tb)
        if isObj(sl) then
            sl:SetHorizontalAlignment(1) -- Left
            sl:SetVerticalAlignment(2)   -- Center
            sl:SetPadding({ Left = math.floor(w * 0.06), Top = 0, Right = 12, Bottom = 0 })
        end
        btn:SetIsEnabled(enabled ~= false)
        btn:SetBackgroundColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
    end)
    styleButton(btn, false, enabled ~= false, tb, bgImg)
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

local nativeMenuVisibleCached = false
local lastNatCheck = -10.0
local function isNativeMenuVisibleFast()
    local curW = puppet.getWorld()
    if not curW then injectedMenu = nil; return false end
    if injectedMenu and injectedMenu.worldAddr ~= objAddr(curW) then
        injectedMenu = nil
    end
    if injectedMenu and injectedMenu.widget then
        local ok, inVP = pcall(function() return isObj(injectedMenu.widget) and injectedMenu.widget:IsInViewport() end)
        if ok and inVP then
            nativeMenuVisibleCached = true
            return true
        end
    end
    local now = os.clock()
    if now - lastNatCheck < 1.2 then return nativeMenuVisibleCached end
    lastNatCheck = now
    nativeMenuVisibleCached = (findVisibleNativeMenu() ~= nil)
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

    -- Grab native Hello Neighbor styles from the live menu!
    pcall(function()
        Look.styleOwner = m
        if m.SelectStyleShort then Look.selectStyle = m.SelectStyleShort end
        if m.UnSelectStyleShort then Look.normalStyle = m.UnSelectStyleShort end
        if (not Look.normalStyle) and isObj(m.BT_Settings) then
            Look.normalStyle = m.BT_Settings.WidgetStyle
        end
    end)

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

    local tb = makeText(tree, "BODKA ONLINE  |  أونلاين  [M / F8]", refSize, GOLD)
    if not tb then return false end

    local function copyMargin(src)
        local ok, m0 = pcall(function()
            return { Left = src.Left or 0, Top = src.Top or 0, Right = src.Right or 0, Bottom = src.Bottom or 0 }
        end)
        return ok and m0 or { Left = 40, Top = 0, Right = 0, Bottom = 0 }
    end

    local okAdd, errAdd = pcall(function()
        local innerSlot = entry:AddChild(tb)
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
        pcall(function()
            entry:SetBackgroundColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
        end)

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

        local gap = makeWidgetObj(tree, "/Script/UMG.Spacer")
        if gap then
            pcall(function() gap:SetSize(sampleSpacerSize) end)
        end

        if insertIdx then
            local tail = {}
            for i = insertIdx, #children do
                tail[#tail + 1] = children[i]
            end
            for _, wChild in ipairs(tail) do
                vbox:RemoveChild(wChild)
            end
            local slNew = vbox:AddChild(entry)
            pcall(function()
                if isObj(slNew) and isObj(btSet.Slot) then
                    slNew:SetPadding(copyMargin(btSet.Slot.Padding))
                    slNew:SetHorizontalAlignment(btSet.Slot.HorizontalAlignment)
                    slNew:SetVerticalAlignment(btSet.Slot.VerticalAlignment)
                end
            end)
            if gap then vbox:AddChild(gap) end
            for _, wChild in ipairs(tail) do
                vbox:AddChild(wChild)
            end
        else
            vbox:AddChild(entry)
        end
    end)

    if not okAdd then
        ipc.log("Native menu inject err: " .. tostring(errAdd))
    end

    if okAdd then
        injectedMenu = { widget = m, widgetAddr = objAddr(m), worldAddr = objAddr(puppet.getWorld()), entryBtn = entry, entryText = tb, wasPressed = false, isStart = isStart }
        ipc.log("Injected native Hello Neighbor 'BODKA ONLINE' button into " .. (isStart and "Main Menu!" or "Pause Menu!"))
        return true
    end
    return false
end

-- ============================================================================
-- 2. BODKA ONLINE FULL HELLO NEIGHBOR-STYLED MENU OVERLAY
-- ============================================================================
local menuOv = nil
local menuOpen = false
local screen = "CLOSED" -- CLOSED, NAME, HOME, JOIN, LOBBY, STAGE, CHAR
local selIdx = 1
local typedText = ""
local activeTextBox = nil -- native UE4 EditableTextBox for rock-solid Arabic/English typing!
local noteText = ""
local noteOk = true
local drawnSig = ""
local buttons = {} -- { btn, txt, act, arg, enabled, wasPressed }
local previewPuppet = nil
local previewSpin = 0.0
local selectedStageIdx = 1
local cursorForcedByUs = false
local hiddenNativeMenu = nil

local function lockMenuInput(enable)
    local pc = puppet.getPlayerController(true)
    local wbl = puppet.loadAsset("/Script/UMG.Default__WidgetBlueprintLibrary")
    if enable then
        cursorForcedByUs = true
        if pc then pcall(function() pc.bShowMouseCursor = true end) end
        -- Hide the ENTIRE underlying native Hello Neighbor menu so it can NEVER steal keyboard arrows/typing!
        local nat = findVisibleNativeMenu()
        if isObj(nat) then
            hiddenNativeMenu = nat
            pcall(function() nat:SetVisibility(1) end) -- Collapsed
        end
        -- Use GameAndUIEx focused on our overlay/textbox (never deadlocks input even on UE 4.20!)
        if pc and wbl and isOverlayAlive(menuOv) then
            local focusW = isObj(activeTextBox) and activeTextBox or menuOv.widget
            pcall(function() wbl:SetInputMode_GameAndUIEx(pc, focusW, 0, false) end)
        end
    else
        -- Restore underlying Hello Neighbor menu if we hid it!
        if hiddenNativeMenu then
            pcall(function()
                if isObj(hiddenNativeMenu) then
                    hiddenNativeMenu:SetVisibility(0) -- Visible
                    if pc and wbl then
                        wbl:SetInputMode_GameAndUIEx(pc, hiddenNativeMenu, 0, false)
                    end
                end
            end)
            hiddenNativeMenu = nil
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
    setMouseForMenu(true)
    ipc.log("Opened BODKA Online UI screen=" .. tostring(screen))
end

function M.close()
    menuOpen = false
    screen = "CLOSED"
    drawnSig = ""
    buttons = {}
    activeTextBox = nil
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

    if screen == "NAME" then
        local fy = topY + math.floor(110 * u)
        drawFrame(fy, math.floor(360 * u), "BODKA ONLINE  |  اسم اللاعب")
        local sub = makeText(tree, "اضغط داخل المربع واكتب اسمك ثم اضغط تأكيد:", smallFont, WHITE)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(70 * u)) end
        drawInputBox(fy + math.floor(104 * u), typedText, "اكتب اسمك هنا...", math.floor(24 * u))
        addRow(fy + math.floor(182 * u), "تأكيد الاسم  (CONFIRM)", "SAVE_NAME", nil, true)
        addRow(fy + math.floor(182 * u) + rowGap, "رجوع  (BACK)", "GO_HOME", nil, true)
        drawNote(fy + math.floor(300 * u))

    elseif screen == "HOME" then
        local fy = topY + math.floor(10 * u)
        local frameH = math.floor(118 * u) + 8 * rowGap + math.floor(40 * u)
        local lv, rtitle = ipc.levelInfo(prof.xp or 0)
        drawFrame(fy, frameH, "BODKA ONLINE v" .. ipc.MOD_VERSION .. "  —  أونلاين")
        local sub = makeText(tree, string.format("Lv.%d (%s) · صيدات: %d · نجاة: %d · هدايا: %d",
            lv, rtitle, prof.catches or 0, prof.survived or 0, prof.gifts or 0), smallFont, GOLD)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(66 * u)) end

        local y0 = fy + math.floor(104 * u)
        addRow(y0 + 0 * rowGap, "سيرفر BODKA العام  (BDK-N5BN)", "JOIN_PUBLIC", nil, true)
        addRow(y0 + 1 * rowGap, "إنشاء غرفة خاصة  (HOST)", "HOST_ROOM", nil, true)
        addRow(y0 + 2 * rowGap, "دخول بكود غرفة  (JOIN CODE)", "OPEN_JOIN", nil, true)
        addRow(y0 + 3 * rowGap, "الشخصية: " .. (puppet.CHARS[prof.charId] and puppet.CHARS[prof.charId].nameAr or "نيكي"), "OPEN_CHAR", nil, true)
        addRow(y0 + 4 * rowGap, "الاسم: " .. (prof.name ~= "" and prof.name or "Player"), "OPEN_NAME", nil, true)
        addRow(y0 + 5 * rowGap, "اختبار الصوت  (طووووط!)", "TEST_HORN", nil, true)
        addRow(y0 + 6 * rowGap, "فحص التحديثات  (UPDATE)", "CHECK_UPDATE", nil, true)
        addRow(y0 + 7 * rowGap, "إغلاق القائمة  (ESC)", "CLOSE", nil, true)
        drawNote(y0 + 8 * rowGap + math.floor(6 * u))

    elseif screen == "JOIN" then
        local fy = topY + math.floor(100 * u)
        drawFrame(fy, math.floor(380 * u), "دخول بكود الغرفة  (JOIN)")
        local sub = makeText(tree, "اضغط داخل المربع واكتب الكود (مثال N5BN) أو Ctrl+V:", smallFont, WHITE)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(70 * u)) end
        drawInputBox(fy + math.floor(104 * u), typedText, "BDK-XXXX", math.floor(26 * u))
        local busy = (st == "CONNECTING")
        addRow(fy + math.floor(182 * u), busy and "جاري الاتصال..." or "دخول الغرفة  (JOIN)", "DO_JOIN", nil, not busy)
        addRow(fy + math.floor(182 * u) + rowGap, "رجوع  (BACK)", "GO_HOME", nil, true)
        drawNote(fy + math.floor(304 * u))

    elseif screen == "STAGE" then
        local fy = topY + math.floor(40 * u)
        local frameH = math.floor(105 * u) + (#puppet.STAGES + 1) * rowGap + math.floor(35 * u)
        drawFrame(fy, frameH, "اختيار الأكت  (SELECT ACT)")
        local y0 = fy + math.floor(86 * u)
        for idx, stg in ipairs(puppet.STAGES) do
            local mark = (idx == selectedStageIdx) and "  ★" or ""
            addRow(y0 + (idx - 1) * rowGap, stg.nameAr .. mark, "PICK_STAGE", idx, true)
        end
        addRow(y0 + #puppet.STAGES * rowGap, "رجوع للوبي  (BACK)", "GO_LOBBY", nil, true)

    elseif screen == "CHAR" then
        local fy = topY + math.floor(60 * u)
        local frameH = math.floor(125 * u) + (puppet.CHAR_COUNT + 1) * rowGap + math.floor(35 * u)
        drawFrame(fy, frameH, "اختيار الشخصية  (CHARACTER)")
        local sub = makeText(tree, "شكلك اللي يشوفونه أخوياك داخل اللعب:", smallFont, GOLD)
        if sub then addToCanvas(canvas, sub, leftX + math.floor(38 * u), fy + math.floor(66 * u)) end
        local y0 = fy + math.floor(104 * u)
        for cid = 0, puppet.CHAR_COUNT - 1 do
            local ch = puppet.CHARS[cid]
            local nowMark = (cid == prof.charId) and "  ✓" or ""
            addRow(y0 + cid * rowGap, ch.nameAr .. nowMark, "PICK_CHAR", cid, true)
        end
        addRow(y0 + puppet.CHAR_COUNT * rowGap, "رجوع  (BACK)", connected and "GO_LOBBY" or "GO_HOME", nil, true)

    elseif screen == "LOBBY" then
        local isHost = netState and netState.isHost
        local invCode = (netState and netState.inviteCode ~= "") and netState.inviteCode or "....."
        local pingVal = (netState and netState.ping or 0)
        local coloVal = (netState and netState.colo or "EDGE")
        local peers = (netState and netState.peers) or {}
        local stg = puppet.STAGES[selectedStageIdx] or puppet.STAGES[1]
        local isPvp = (gs.mode == "PVP" or gs.mode == "HIDE")
        local isHide = (gs.mode == "HIDE")
        local nghName = (gs.neighborName and gs.neighborName ~= "") and gs.neighborName or (prof.name ~= "" and prof.name or "أنت")
        local inAct = (gs.inAct == true)

        local lobbyRowH = math.floor(42 * u)
        local lobbyGap  = math.floor(48 * u)
        local function addLobbyRow(y, labelStr, act, arg, enabled)
            local en = (enabled ~= false)
            local btn, tb, bgImg = addButton(tree, canvas, leftX + math.floor(34 * u), y, panelW - math.floor(68 * u), lobbyRowH, labelStr, math.floor(18 * u), en)
            if btn then
                buttons[#buttons + 1] = { btn = btn, tb = tb, bgImg = bgImg, label = labelStr, act = act, arg = arg, enabled = en, wasPressed = false }
            end
        end

        local totalRows = isPvp and (inAct and 10 or 9) or (inAct and 9 or 8)
        local fy = math.floor(52 * u)
        local y0 = fy + math.floor(156 * u)
        local frameH = (y0 - fy) + totalRows * lobbyGap + math.floor(42 * u)
        local titleStr = isHide and "لوبي الغميضة المرعبة  (HIDE & SEEK 👻)"
            or (isPvp and "لوبي لاعب ضد الجار  (PvP 🔥)"
            or (isHost and "لوبي المضيف  (HOST)" or "لوبي الأونلاين  (LOBBY)"))
        drawFrame(fy, frameH, titleStr)

        local codeLine = makeText(tree, "كود الغرفة:  " .. invCode, math.floor(26 * u), GOLD)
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
        if stT then addToCanvas(canvas, stT, leftX + math.floor(38 * u), fy + math.floor(110 * u)) end

        local modeBtnLabel = isHide and "الطور: الغميضة المرعبة (25ث تخبي 👻) [تبديل]"
            or (isPvp and "الطور: لاعب ضد الجار (PvP 🔥) [تبديل]"
            or "الطور: تعاون القصة (CO-OP 🤝) [تبديل]")

        local rowI = 0
        if isPvp then
            local startLbl = isHide
                and (inAct and "ابدأ جولة الغميضة الآن! 👻" or ("ابدأ الغميضة للجميع: " .. stg.nameEn))
                or  (inAct and "ابدأ جولة ضد الجار الآن! 🔥" or ("ابدأ PvP للجميع: " .. stg.nameEn))
            addLobbyRow(y0 + rowI * lobbyGap, startLbl, inAct and "START_PVP_ROUND" or "START_ACT", nil, st == "IN"); rowI = rowI + 1
            addLobbyRow(y0 + rowI * lobbyGap, modeBtnLabel, "TOGGLE_MODE", nil, true); rowI = rowI + 1
            addLobbyRow(y0 + rowI * lobbyGap, "من هو الجار؟: " .. nghName .. "  (تبديل)", "CYCLE_NEIGHBOR", nil, true); rowI = rowI + 1
        else
            addLobbyRow(y0 + rowI * lobbyGap, (isHost and "ابدأ الأكت للجميع: " or "دخول الأكت الآن: ") .. stg.nameEn, "START_ACT", nil, st == "IN"); rowI = rowI + 1
            addLobbyRow(y0 + rowI * lobbyGap, modeBtnLabel, "TOGGLE_MODE", nil, true); rowI = rowI + 1
        end
        addLobbyRow(y0 + rowI * lobbyGap, "الأكت: " .. stg.nameAr, "OPEN_STAGE", nil, true); rowI = rowI + 1
        addLobbyRow(y0 + rowI * lobbyGap, "نسخ الكود: " .. invCode, "COPY_CODE", nil, invCode ~= "....."); rowI = rowI + 1
        if inAct then
            addLobbyRow(y0 + rowI * lobbyGap, "إعطاء الغرض اللي بيدك لخويك  (G 🎁)", "GIVE_ITEM", nil, #peers > 0); rowI = rowI + 1
        else
            addLobbyRow(y0 + rowI * lobbyGap, "الشخصية: " .. (puppet.CHARS[prof.charId] and puppet.CHARS[prof.charId].nameAr or "نيكي"), "OPEN_CHAR", nil, true); rowI = rowI + 1
        end
        if isPvp then
            addLobbyRow(y0 + rowI * lobbyGap, "رادار الأسماء في PvP: " .. (gs.pvpRadar and "تشغيل" or "إيقاف (واقعي ✓)"), "TOGGLE_PVP_RADAR", nil, true); rowI = rowI + 1
        else
            addLobbyRow(y0 + rowI * lobbyGap, "الاسم خلف الجدران: " .. (prof.showThroughWalls and "تشغيل ✓" or "إيقاف"), "TOGGLE_WALLTAG", nil, true); rowI = rowI + 1
            if #peers > 0 then
                addLobbyRow(y0 + rowI * lobbyGap, "نقل سريع عند خويك  (F6)", "TP_FRIEND", nil, true); rowI = rowI + 1
            end
        end
        addLobbyRow(y0 + rowI * lobbyGap, "العودة للعب  (ESC)", "CLOSE", nil, true); rowI = rowI + 1
        addLobbyRow(y0 + rowI * lobbyGap, "مغادرة الغرفة  (LEAVE)", "LEAVE_ROOM", nil, true); rowI = rowI + 1
        drawNote(y0 + rowI * lobbyGap + math.floor(4 * u))

        -- Right-hand Hello Neighbor Back2 Roster Card (guaranteed zero collision with left panel!)
        local minRx = leftX + panelW + math.floor(40 * u)
        local rw = math.min(math.floor(540 * u), math.max(math.floor(330 * u), vw - minRx - math.floor(42 * u)))
        local rx = math.max(minRx, vw - rw - math.floor(50 * u))
        local ry = fy + math.floor(30 * u)
        local rh = math.floor(605 * u)
        addImage(tree, canvas, Look.texBack2, rx, ry, rw, rh, CARD_TINT)

        local modeShort = isHide and "الغميضة 👻" or (isPvp and "PvP 🔥" or "تعاون 🤝")
        local rTitle = makeText(tree, string.format("اللاعبون (%d / 8) · %s", #peers + 1, modeShort), math.floor(21 * u), GOLD)
        if rTitle then addToCanvas(canvas, rTitle, rx + math.floor(26 * u), ry + math.floor(22 * u)) end

        local lv, _ = ipc.levelInfo(prof.xp or 0)
        local myRoleStr = isPvp and (gs.isPvpNeighbor and "🔴 الجار" or "🟢 متسلل") or (isHost and "المضيف" or "أنت")
        local meRow = makeText(tree, string.format("★ %s  [Lv.%d · %s]", prof.name, lv, myRoleStr), math.floor(17 * u), (isPvp and gs.isPvpNeighbor) and RED or GREEN)
        if meRow then addToCanvas(canvas, meRow, rx + math.floor(26 * u), ry + math.floor(64 * u)) end

        local py = ry + math.floor(102 * u)
        if #peers == 0 then
            local emptyT = makeText(tree, "بانتظار دخول خويك بالكود " .. invCode .. "...", smallFont, GREY)
            if emptyT then addToCanvas(canvas, emptyT, rx + math.floor(26 * u), py) end
        else
            for idx, pr in ipairs(peers) do
                if idx > 7 then break end
                local prIsNgh = isPvp and (ipc.oidMatch(pr.oid, gs.neighborOid) or pr.isPvpNeighbor)
                local roleBadge = isPvp and (prIsNgh and "🔴 الجار" or "🟢 متسلل") or (puppet.CHARS[pr.charId] and puppet.CHARS[pr.charId].nameEn or "NICKY")
                local line = string.format("● %s  [%s · %dms]", pr.name, roleBadge, pr.ping or 20)
                local pt = makeText(tree, line, math.floor(16 * u), prIsNgh and RED or WHITE)
                if pt then addToCanvas(canvas, pt, rx + math.floor(26 * u), py + (idx - 1) * math.floor(32 * u)) end
            end
        end

        local guideY = ry + rh - math.floor(205 * u)
        local g1 = makeText(tree, "الاختصارات والقدرات الخاصة (v3.0):", smallFont, GOLD)
        local g2 = makeText(tree, "M / F8 : القائمة · G : أعطِ غرض لخويك 🎁", math.floor(14 * u), CYAN)
        local g3 = makeText(tree, "H : نداء تكتيكي سريع (تعال / الجار عندي / مفتاح!)", math.floor(14 * u), WHITE)
        local g4 = makeText(tree, "V : حس الجار (للجار) / تشتيت صوتي (للمتسلل)", math.floor(14 * u), GOLD)
        local g5 = makeText(tree, "X : اندفاع الغضب للجار (سرعة فائقة 4 ثواني!)", math.floor(14 * u), RED)
        local g6 = makeText(tree, "F5 : تخطي المشهد / تشتيت الجار AI", math.floor(14 * u), WHITE)
        local g7 = makeText(tree, "F6 : نقل (تعاون) · F7 : علامة · F9 : إخفاء HUD", math.floor(14 * u), WHITE)
        if g1 then addToCanvas(canvas, g1, rx + math.floor(26 * u), guideY) end
        if g2 then addToCanvas(canvas, g2, rx + math.floor(26 * u), guideY + math.floor(24 * u)) end
        if g3 then addToCanvas(canvas, g3, rx + math.floor(26 * u), guideY + math.floor(46 * u)) end
        if g4 then addToCanvas(canvas, g4, rx + math.floor(26 * u), guideY + math.floor(68 * u)) end
        if g5 then addToCanvas(canvas, g5, rx + math.floor(26 * u), guideY + math.floor(90 * u)) end
        if g6 then addToCanvas(canvas, g6, rx + math.floor(26 * u), guideY + math.floor(112 * u)) end
        if g7 then addToCanvas(canvas, g7, rx + math.floor(26 * u), guideY + math.floor(134 * u)) end
    end

    if selIdx < 1 then selIdx = 1 end
    if selIdx > #buttons then selIdx = math.max(1, #buttons) end
    for i, b in ipairs(buttons) do
        styleButton(b.btn, i == selIdx, b.enabled, b.tb, b.bgImg)
    end
    -- Apply GameAndUIEx focus AFTER drawInputBox() created activeTextBox so EditableTextBox gets direct focus!
    lockMenuInput(true)
    if isObj(activeTextBox) then
        pcall(function() activeTextBox:SetKeyboardFocus() end)
    end
    diagStats.buildOk = diagStats.buildOk + 1
    ipc.log(string.format("Built UI screen=%s buttons=%d viewport=%.0fx%.0f", tostring(screen), #buttons, vw, vh))
    return true
end

-- Spinning 3D preview beside the Character screen!
local function tickCharPreview(prof)
    local wantChar = nil
    if menuOpen and screen == "CHAR" then
        local b = buttons[selIdx]
        if b and b.act == "PICK_CHAR" then wantChar = b.arg else wantChar = prof.charId end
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
            elseif gs.mode == "PVP" or gs.mode == "HIDE" then
                local remSec = math.max(0, math.floor((gs.roundEndsAt or 0) - now))
                local mm, ss = math.floor(remSec / 60), remSec % 60
                local tStr = (gs.roundEndsAt and gs.roundEndsAt > 0) and string.format("%02d:%02d", mm, ss) or "--:--"
                local hideRem = math.max(0, math.floor((gs.hideEndsAt or 0) - now))
                if gs.mode == "HIDE" and hideRem > 0 then
                    barStr = gs.isPvpNeighbor
                        and string.format("👻 الغميضة — انتظر %d ثانية لين يتخبون المتسللين!", hideRem)
                        or  string.format("👻 الغميضة — تخبّى بسرعة! باقي %d ثانية قبل يطلع الجار!", hideRem)
                    barColor = { R = 0.25, G = 0.12, B = 0.45, A = 0.94 }
                elseif gs.isPvpNeighbor then
                    local vCd = math.max(0, math.ceil((gs.senseCdUntil or 0) - now))
                    local xCd = math.max(0, math.ceil((gs.rageCdUntil or 0) - now))
                    barStr = string.format("🔴 الجار | ⏱ %s | صيدات: %d | V حس(%s) · X غضب(%s) | M القائمة",
                        tStr, gs.catchScore or 0, vCd > 0 and (vCd .. "s") or "جاهز", xCd > 0 and (xCd .. "s") or "جاهز")
                    barColor = (gs.rageActiveUntil and now < gs.rageActiveUntil)
                        and { R = 0.80, G = 0.05, B = 0.05, A = 0.96 }
                        or  { R = 0.55, G = 0.08, B = 0.08, A = 0.92 }
                elseif gs.distToThreat and gs.distToThreat <= 12.0 then
                    barStr = string.format("⚠️ الجار الحقيقي (%s) قريب منك (%dm) — اهرب!! | ⏱ %s",
                        gs.neighborName or "الجار", math.floor(gs.distToThreat + 0.5), tStr)
                    barColor = { R = 0.72, G = 0.06, B = 0.06, A = 0.95 }
                else
                    local vCd = math.max(0, math.ceil((gs.lureCdUntil or 0) - now))
                    barStr = string.format("🟢 متسلل | ⏱ %s | الجار: %s | صيدات: %d | V تشتيت(%s) · G غرض · H نداء",
                        tStr, gs.neighborName or "الجار", gs.catchScore or 0, vCd > 0 and (vCd .. "s") or "جاهز")
                end
            else
                if gs.distToAiNeighbor and gs.distToAiNeighbor <= 11.0 then
                    barStr = string.format("⚠️ الجار AI قريب منك (%dm)! | F5 تشتيت · G أعطِ غرض · H نداء",
                        math.floor(gs.distToAiNeighbor + 0.5))
                    barColor = { R = 0.65, G = 0.14, B = 0.05, A = 0.94 }
                else
                    barStr = string.format(
                        "BODKA تعاون | %s | لاعبين: %d | %dms | G غرض · H نداء · F5 تشتيت/مشهد · F6 نقل",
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
local lastStyledSel = -1
local lastInjHover = nil
local menuCursorForced = false
local lastToggleAt = 0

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
        elseif act == "OPEN_NAME" then
            screen = "NAME"; typedText = prof.name or ""; selIdx = 1; noteText = ""; drawnSig = ""
        elseif act == "SAVE_NAME" then
            if isObj(activeTextBox) then
                pcall(function() typedText = activeTextBox:GetText():ToString() end)
            end
            local clean = (typedText or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if clean ~= "" then
                prof.name = clean
                ipc.saveProfile(prof)
                M.setNote("تم حفظ اسمك: " .. clean, true)
                screen = "HOME"; selIdx = 1; drawnSig = ""
            else
                M.setNote("اكتب اسمك داخل المربع أولاً!", false)
            end
        elseif act == "TEST_HORN" then
            if callbacks and callbacks.onPlayHorn then callbacks.onPlayHorn() end
            M.setNote("طوووووووط! 🔊 تم اختبار الصوت ✓", true)
        elseif act == "JOIN_PUBLIC" then
            if (prof.name or "") == "" then prof.name = "Player"; ipc.saveProfile(prof) end
            ipc.joinPublic(prof.name, prof.oid)
            M.setNote("جاري الدخول لسيرفر BODKA العام...", true)
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
        elseif act == "HOST_ROOM" then
            if (prof.name or "") == "" then prof.name = "Player"; ipc.saveProfile(prof) end
            ipc.host(prof.name, prof.oid)
            M.setNote("جاري إنشاء غرفة سحابية ونسخ الكود...", true)
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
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
        elseif act == "OPEN_STAGE" then
            screen = "STAGE"; selIdx = selectedStageIdx; drawnSig = ""
        elseif act == "PICK_STAGE" then
            selectedStageIdx = arg or 1
            screen = "LOBBY"; selIdx = 1; drawnSig = ""
        elseif act == "START_ACT" then
            local stg = puppet.STAGES[selectedStageIdx] or puppet.STAGES[1]
            if callbacks and callbacks.onStartAct then
                M.close()
                callbacks.onStartAct(stg.map, stg.nameAr)
            else
                if netState and netState.isHost then ipc.sendEvent("STAGE:" .. stg.map) end
                M.close()
                M.toast("جاري تحميل " .. stg.nameAr .. "...", 4.0)
                if callbacks and callbacks.onOpenStage then callbacks.onOpenStage(stg.map) end
            end
        elseif act == "TOGGLE_MODE" then
            if callbacks and callbacks.onToggleMode then callbacks.onToggleMode() end
            drawnSig = ""
        elseif act == "CYCLE_NEIGHBOR" then
            if callbacks and callbacks.onCycleNeighbor then callbacks.onCycleNeighbor() end
            drawnSig = ""
        elseif act == "START_PVP_ROUND" then
            M.close()
            if callbacks and callbacks.onStartPvpRound then callbacks.onStartPvpRound() end
        elseif act == "TOGGLE_PVP_RADAR" then
            if callbacks and callbacks.onTogglePvpRadar then callbacks.onTogglePvpRadar() end
            drawnSig = ""
        elseif act == "GIVE_ITEM" then
            M.close()
            if callbacks and callbacks.onGiveItem then callbacks.onGiveItem() end
        elseif act == "OPEN_CHAR" then
            screen = "CHAR"; selIdx = (prof.charId or 0) + 1; drawnSig = ""
        elseif act == "PICK_CHAR" then
            prof.charId = arg or 0
            ipc.saveProfile(prof)
            M.setNote("تم اختيار: " .. (puppet.CHARS[prof.charId] and puppet.CHARS[prof.charId].nameAr or "نيكي"), true)
            local st = netState and netState.status or "IDLE"
            screen = (st == "IN" or st == "CONNECTING") and "LOBBY" or "HOME"
            selIdx = 1; drawnSig = ""
        elseif act == "COPY_CODE" then
            if netState and netState.inviteCode ~= "" then
                ipc.clipSet(netState.inviteCode)
                M.setNote("تم نسخ الكود للحافظة: " .. netState.inviteCode .. " ✓", true)
            end
        elseif act == "TOGGLE_WALLTAG" then
            prof.showThroughWalls = not prof.showThroughWalls
            ipc.saveProfile(prof)
            drawnSig = ""
        elseif act == "TP_FRIEND" then
            M.close()
            if callbacks and callbacks.onTeleportFriend then callbacks.onTeleportFriend() end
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
            elseif tok == "ENTER" then
                local b = buttons[selIdx]
                if b and b.enabled then doAction(b.act, b.arg) end
            elseif tok == "BACK" then
                if screen == "NAME" or screen == "JOIN" then doAction("GO_HOME")
                elseif screen == "STAGE" then doAction("GO_LOBBY")
                elseif screen == "CHAR" then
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

    -- Rebuild UMG screen only when state/text/roster changed
    local vw, vh = getViewportScaledSize()
    local peerSig = ""
    if netState and netState.peers then
        for _, p in ipairs(netState.peers) do
            peerSig = peerSig .. p.id .. p.name .. tostring(p.charId) .. tostring(p.mapName) .. tostring(math.floor((p.ping or 0) / 5))
        end
    end
    local sig = table.concat({
        screen,
        (activeTextBox ~= nil) and "" or typedText,
        noteText,
        tostring(noteOk),
        tostring(selectedStageIdx),
        tostring(prof.charId),
        tostring(prof.showThroughWalls),
        netState and netState.status or "",
        netState and tostring(netState.isHost) or "",
        netState and netState.inviteCode or "",
        netState and tostring(math.floor((netState.ping or 0) / 5)) or "",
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
        tostring(gs.pvpRadar == true),
        tostring(gs.inAct == true),
        tostring(gs.isAuthority == true),
    }, "|")

    if sig ~= drawnSig or not isOverlayAlive(menuOv) then
        lastStyledSel = -1
        if rebuildScreen(netState, prof, gs) then
            drawnSig = sig
        else
            drawnSig = ""
        end
    end

    -- Mouse hover & click detection on every button in our Online menu!
    for i, b in ipairs(buttons) do
        local okB, hov, prs = pcall(function()
            if not isObj(b.btn) then return false, false end
            return b.btn:IsHovered(), b.btn:IsPressed()
        end)
        if okB then
            if hov and b.enabled then selIdx = i end
            if prs and b.enabled and (not b.wasPressed) then
                b.wasPressed = true
                doAction(b.act, b.arg)
                break
            elseif not prs then
                b.wasPressed = false
            end
        end
    end

    -- Update selection highlight brushes ONLY when selection actually changed (zero per-frame UMG churn!)
    if lastStyledSel ~= selIdx then
        lastStyledSel = selIdx
        for i, b in ipairs(buttons) do
            styleButton(b.btn, i == selIdx, b.enabled, b.tb, b.bgImg)
        end
    end

    -- Live 3D spinning character preview beside the Character screen
    tickCharPreview(prof)
end

function M.onWorldChanged()
    -- Close menu cleanly on map transitions so controls & mouse NEVER stick!
    menuOpen = false
    screen = "CLOSED"
    drawnSig = ""
    buttons = {}
    activeTextBox = nil
    hiddenNativeMenu = nil
    menuOv = nil
    hudOv = nil
    hudBarText = nil
    hudToastBorder = nil
    hudToastText = nil
    hudBannerBorder = nil
    hudBannerText = nil
    tagPool = {}
    injectedMenu = nil
    Look.styleOwner = nil
    Look.selectStyle = nil
    Look.normalStyle = nil
    cursorForcedByUs = false
    menuCursorForced = false
    lastStyledSel = -1
    lastInjHover = nil
    destroyPreview()
end

return M
