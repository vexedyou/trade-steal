-- language: Lua (Luau), file: trade_function_lister.lua
-- target: Roblox Blade Ball, executor with getgc / getconnections / debug library
-- *opens trade menu via known HUD path, then lists trade-related functions, remotes, and connections*

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local LP = Players.LocalPlayer
local TRIGGER_KEY = Enum.KeyCode.F8

-- ===================== KNOWN: OPEN TRADE MENU =====================
local function clickButton(btn)
    if not btn or not (btn:IsA("TextButton") or btn:IsA("ImageButton")) then
        return false
    end
    pcall(function() firesignal(btn.MouseButton1Click) end)
    pcall(function() firesignal(btn.Activated) end)
    return true
end

local function openTradeMenu()
    local playerGui = LP:FindFirstChild("PlayerGui")
    if not playerGui then return false end
    local hud = playerGui:FindFirstChild("HUD")
    local leftFrame = hud and hud:FindFirstChild("LeftFrame")
    local bottom = leftFrame and leftFrame:FindFirstChild("Bottom")
    local bottomOptions = bottom and bottom:FindFirstChild("BottomOptions")
    local tradeButton = bottomOptions and bottomOptions:FindFirstChild("TradeButton")
    if not tradeButton then
        warn("[Trade] TradeButton not found at HUD.LeftFrame.Bottom.BottomOptions.TradeButton")
        return false
    end
    return clickButton(tradeButton)
end

-- ===================== DISCOVERY: TRADE FUNCTIONS =====================
local function safeToString(v)
    local ok, s = pcall(tostring, v)
    return ok and s or "<unprintable>"
end

local function describeFunction(fn)
    local ok, info = pcall(function()
        local s = debug.info(fn, "s")
        local n = debug.info(fn, "n")
        local l = debug.info(fn, "l")
        local a = debug.info(fn, "a")
        return string.format("source=%s name=%s line=%s args=%d", tostring(s), tostring(n), tostring(l), a or -1)
    end)
    return ok and info or "debug.info failed"
end

local function dumpTable(t, prefix, depth, seen)
    if depth > 3 then return end
    seen = seen or {}
    if seen[t] then return end
    seen[t] = true
    for k, v in pairs(t) do
        local key = prefix .. "." .. safeToString(k)
        if type(v) == "function" then
            print("  [FN]", key, describeFunction(v))
        elseif type(v) == "table" then
            print("  [TBL]", key, "-> " .. #tostring(v) .. " bytes")
            dumpTable(v, key, depth + 1, seen)
        else
            print("  [VAL]", key, typeof(v), safeToString(v))
        end
    end
end

-- Scan all RemoteEvent/RemoteFunction names for trade-related keywords
local function listTradeRemotes()
    print("===== TRADE-RELATED REMOTES =====")
    local keywords = {"trade", "send", "request", "offer", "give"}
    local found = 0
    local function scan(container, depth)
        if depth > 6 then return end
        for _, d in ipairs(container:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                local n = d.Name:lower()
                for _, kw in ipairs(keywords) do
                    if n:find(kw) then
                        print("  [REMOTE]", d:GetFullName(), d.ClassName)
                        found = found + 1
                        break
                    end
                end
            end
        end
    end
    scan(game, 0)
    print("  total:", found)
end

-- Scan all loaded functions in GC and match source/name against trade keywords
local function listTradeFunctions()
    print("===== TRADE-RELATED FUNCTIONS IN GC =====")
    if type(getgc) ~= "function" then
        warn("[Diag] getgc not available in this executor")
        return
    end
    local keywords = {"trade", "sendtrade", "send_trade", "requesttrade", "tradeplayer", "tradeplayer", "offertrade"}
    local found = 0
    local seen = {}
    for _, fn in ipairs(getgc(true)) do
        if type(fn) == "function" and not seen[fn] then
            seen[fn] = true
            local ok, src = pcall(debug.info, fn, "s")
            local ok2, name = pcall(debug.info, fn, "n")
            local ok3, line = pcall(debug.info, fn, "l")
            if ok then
                local srcLower = tostring(src):lower()
                local nameLower = tostring(name):lower()
                for _, kw in ipairs(keywords) do
                    if srcLower:find(kw) or nameLower:find(kw) then
                        print("  [FN]", name, "source=", src, "line=", line)
                        print("    " .. describeFunction(fn))
                        found = found + 1
                        break
                    end
                end
            end
        end
    end
    print("  total:", found)
end

-- Inspect connections on the TradePlayer button and nearby buttons
local function inspectTradeButtonConnections()
    print("===== TRADE BUTTON CONNECTIONS =====")
    local playerGui = LP:FindFirstChild("PlayerGui")
    local profileCard = playerGui and playerGui:FindFirstChild("ProfileCard")
    local customize = profileCard and profileCard:FindFirstChild("Customize")
    local profile = customize and customize:FindFirstChild("Profile")
    local buttons = profile and profile:FindFirstChild("Buttons")
    local trade = buttons and buttons:FindFirstChild("Trade")
    local button = trade and trade:FindFirstChild("Button")
    local tradePlayer = button and button:FindFirstChild("TradePlayer")

    if not tradePlayer then
        warn("[Diag] ProfileCard.TradePlayer not found — open ProfileCard for 8msvv first")
        return
    end

    print("  TradePlayer class:", tradePlayer.ClassName)
    print("  TradePlayer children:", #tradePlayer:GetChildren())

    if type(getconnections) == "function" then
        for _, sigName in ipairs({"MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up"}) do
            local sig = tradePlayer[sigName]
            if sig then
                local ok, conns = pcall(getconnections, sig)
                if ok and conns then
                    print("  [" .. sigName .. "] connections:", #conns)
                    for i, c in ipairs(conns) do
                        local fn = c.Function
                        if fn then
                            print("    conn" .. i, describeFunction(fn))
                        end
                    end
                end
            end
        end
    else
        warn("[Diag] getconnections not available in this executor")
    end

    -- also dump the button's children/attributes in case the handler is attached via attribute
    for k, v in pairs(tradePlayer:GetAttributes()) do
        print("  [ATTR]", k, safeToString(v))
    end
end

-- Dump the trade panel's module structure if it's a table on _G or shared
local function dumpGlobalTradeRefs()
    print("===== GLOBAL/SHARED TRADE REFS =====")
    for k, v in pairs(_G) do
        local ks = tostring(k):lower()
        if ks:find("trade") then
            print("  _G." .. tostring(k), typeof(v), safeToString(v))
            if type(v) == "table" then dumpTable(v, "_G." .. tostring(k), 1) end
        end
    end
    for k, v in pairs(shared) do
        local ks = tostring(k):lower()
        if ks:find("trade") then
            print("  shared." .. tostring(k), typeof(v), safeToString(v))
            if type(v) == "table" then dumpTable(v, "shared." .. tostring(k), 1) end
        end
    end
end

-- ===================== RUN =====================
local function runDiscovery()
    print("==================== TRADE DISCOVERY ====================")
    print("1) Opening trade menu via known HUD path...")
    local opened = openTradeMenu()
    print("   openTradeMenu:", opened)
    task.wait(0.4)

    print("2) Listing trade-related remotes...")
    listTradeRemotes()

    print("3) Listing trade-related functions in GC...")
    listTradeFunctions()

    print("4) Inspecting ProfileCard.TradePlayer connections...")
    inspectTradeButtonConnections()

    print("5) Dumping _G and shared trade references...")
    dumpGlobalTradeRefs()

    print("==================== DONE ====================")
end

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == TRIGGER_KEY then
        runDiscovery()
    end
end)

print("[Diag] Loaded. Press F8 to open trade menu and run discovery. Open ProfileCard for 8msvv before pressing F8 for step 4.")
