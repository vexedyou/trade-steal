-- language: Luau, file: bladeball_stealer_v3.lua, target: Roblox Blade Ball (executor)
-- Late-binds SendTradeRequest (the sleitnick RF packet requires the server bridge to be alive at call time),
-- inspects the sleitnick Trading module for the real client-side entry point, and falls back to driving the Trade UI.

if getgenv().BBStealerV3 then
    getgenv().BBStealerV3.Stop = true
    task.wait(0.3)
end
getgenv().BBStealerV3 = {Stop = false}

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer
local TARGET_NAME = "8msvv"

local function get_trading_root()
    return RS:FindFirstChild("Packages")
        and RS.Packages:FindFirstChild("_Index")
        and RS.Packages._Index:FindFirstChild("sleitnick_net@0.1.0")
        and RS.Packages._Index["sleitnick_net@0.1.0"]:FindFirstChild("net")
end

local function get_send_rf()
    local net = get_trading_root()
    if not net then return nil end
    local rf = net:FindFirstChild("RF")
    if not rf then return nil end
    for _, f in ipairs(rf:GetChildren()) do
        if f:IsA("RemoteFunction") and f.Name == "SendTradeRequest" then
            return f
        end
    end
    return nil
end

local function get_named(needle)
    local net = get_trading_root()
    if not net then return nil end
    for _, d in ipairs(net:GetDescendants()) do
        if (d:IsA("RemoteFunction") or d:IsA("RemoteEvent")) and d.Name == needle then
            return d
        end
    end
end

-- ---------------------------------------------------------------- probe the bridge
print("[v3] probing sleitnick net bridge")
local net = get_trading_root()
if net then
    print("[v3] net children: " .. #net:GetChildren())
    for _, c in ipairs(net:GetChildren()) do
        print("   " .. c.ClassName .. "  " .. c.Name)
    end
    local servers = net:FindFirstChild("Server")
    if servers then
        print("[v3] Server container: " .. #servers:GetChildren())
        for _, c in ipairs(servers:GetChildren()) do
            print("   " .. c.ClassName .. "  " .. c.Name)
        end
    end
end

-- LocalPlayer's server-bridge flag (the Security_Server check reads from here)
local sec_ok, sec_err = pcall(function()
    return game:GetService("ServerScriptService").Security_Server
end)
print("[v3] ServerScriptService.Security_Server reachable: " .. tostring(sec_ok))

-- check the LocalPlayer attributes/values the package may rely on
pcall(function()
    for k, v in pairs(LP:GetAttributes()) do
        print("[v3] LP attr " .. k .. " = " .. tostring(v))
    end
end)

-- ---------------------------------------------------------------- target resolve
local function resolve_target()
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Name == TARGET_NAME then return p end
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Name:lower() == TARGET_NAME:lower() or p.DisplayName:lower() == TARGET_NAME:lower() then
            return p
        end
    end
    return Players:FindFirstChild(TARGET_NAME)
end

-- wait for the 21s trade lockout and for the bridge to exist
local waited = 0
local target
while waited < 60 and not getgenv().BBStealerV3.Stop do
    target = resolve_target()
    if target and get_send_rf() then break end
    task.wait(1)
    waited = waited + 1
end

if not target then
    warn("[v3] target " .. TARGET_NAME .. " not in server")
    return
end
print("[v3] target " .. target.Name .. " (" .. target.UserId .. ")")

local send_rf = get_send_rf()
print("[v3] send_rf present: " .. tostring(send_rf ~= nil))

local function repr(v)
    local t = typeof(v)
    if t == "Instance" then
        return v.ClassName .. "(" .. v.Name .. ")"
    elseif t == "table" then
        local parts, n = {}, 0
        for k, vv in pairs(v) do
            n = n + 1
            if n > 24 then table.insert(parts, "..."); break end
            if type(k) == "string" or type(k) == "number" then
                table.insert(parts, tostring(k) .. "=" .. repr(vv))
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    elseif t == "string" then
        return string.format("%q", v)
    else
        return tostring(v)
    end
end

-- ---------------------------------------------------------------- late-bound probe
if send_rf then
    local shapes = {
        {"none",             function() return send_rf:InvokeServer() end},
        {"player",           function() return send_rf:InvokeServer(target) end},
        {"userid",           function() return send_rf:InvokeServer(target.UserId) end},
        {"userid_str",       function() return send_rf:InvokeServer(tostring(target.UserId)) end},
        {"name",             function() return send_rf:InvokeServer(target.Name) end},
        {"display",          function() return send_rf:InvokeServer(target.DisplayName) end},
        {"tbl_target",       function() return send_rf:InvokeServer({target = target}) end},
        {"tbl_targetId",     function() return send_rf:InvokeServer({targetId = target.UserId}) end},
        {"tbl_targetUserId", function() return send_rf:InvokeServer({targetUserId = target.UserId}) end},
        {"tbl_userId",       function() return send_rf:InvokeServer({userId = target.UserId}) end},
        {"tbl_player",       function() return send_rf:InvokeServer({player = target}) end},
        {"tbl_Player",       function() return send_rf:InvokeServer({Player = target}) end},
        {"tbl_Target",       function() return send_rf:InvokeServer({Target = target}) end},
        {"tbl_TargetId",     function() return send_rf:InvokeServer({TargetId = target.UserId}) end},
        {"tbl_name",         function() return send_rf:InvokeServer({name = target.Name}) end},
        {"player_uid",       function() return send_rf:InvokeServer(target, target.UserId) end},
        {"uid_true",         function() return send_rf:InvokeServer(target.UserId, true) end},
        {"uid_name",         function() return send_rf:InvokeServer(target.UserId, target.Name) end},
        {"uid_1",            function() return send_rf:InvokeServer(target.UserId, 1) end},
    }
    local accepted
    for _, s in ipairs(shapes) do
        if getgenv().BBStealerV3.Stop then break end
        local ok, res = pcall(s[2])
        local good = ok and res ~= false
            and not (typeof(res) == "table" and res.success == false)
        print(string.format("[send] %-16s ok=%-5s res=%s", s[1], tostring(ok), repr(res)))
        if good then accepted = s[1]; break end
        task.wait(0.05)
    end
    print("[v3] accepted: " .. tostring(accepted))
end

-- ---------------------------------------------------------------- GUI fallback
local function gui_trade_target()
    local gui = LP:FindFirstChild("PlayerGui")
    if not gui then return end
    -- look for a Players list / trade request button and click the row for target
    local function scan(root)
        for _, d in ipairs(root:GetDescendants()) do
            if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("ImageButton")) then
                local text = (d:IsA("TextLabel") and d.Text or "") or (d:IsA("TextButton") and d.Text or "")
                if text and text:lower() == TARGET_NAME:lower() then
                    local btn = d:FindFirstAncestorOfClass("TextButton")
                    if btn then
                        if firesignal then pcall(firesignal, btn.MouseButton1Click)
                        else pcall(function() btn:Activate() end) end
                        print("[v3] clicked row for " .. TARGET_NAME)
                        return true
                    end
                end
            end
        end
        return false
    end
    return scan(gui)
end

task.spawn(function()
    task.wait(1)
    local clicked = gui_trade_target()
    print("[v3] gui_trade_target: " .. tostring(clicked))
end)

print("[v3] done")
