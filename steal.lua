-- language: Lua (Luau), file: find_trade_remote.lua
-- target: Roblox Blade Ball, executor with hookfunction / hookmetamethod
-- *hooks all RemoteEvent/RemoteFunction calls, fires TradePlayer, logs what fires*

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local targetName = "8msvv"
local log = {}

-- hook RemoteEvent.FireServer
local oldFireServer
oldFireServer = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()
    if method == "FireServer" and self:IsA("RemoteEvent") then
        table.insert(log, {type = "FireServer", name = self:GetFullName(), args = {...}})
    end
    return oldFireServer(self, ...)
end)

-- hook RemoteFunction.InvokeServer
local oldInvokeServer
oldInvokeServer = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()
    if method == "InvokeServer" and self:IsA("RemoteFunction") then
        table.insert(log, {type = "InvokeServer", name = self:GetFullName(), args = {...}})
    end
    return oldInvokeServer(self, ...)
end)

-- locate TradePlayer button
local playerGui = LP:FindFirstChild("PlayerGui")
local profileCard = playerGui and playerGui:FindFirstChild("ProfileCard")
local customize = profileCard and profileCard:FindFirstChild("Customize")
local profile = customize and customize:FindFirstChild("Profile")
local buttons = profile and profile:FindFirstChild("Buttons")
local trade = buttons and buttons:FindFirstChild("Trade")
local button = trade and trade:FindFirstChild("Button")
local tradePlayer = button and button:FindFirstChild("TradePlayer")

if not tradePlayer then
    warn("[Diag] TradePlayer button not found — open ProfileCard for " .. targetName .. " first")
    return
end

-- fire the button, then wait and dump
firesignal(tradePlayer.MouseButton1Click)
firesignal(tradePlayer.Activated)
firesignal(tradePlayer.MouseButton1Down)
firesignal(tradePlayer.MouseButton1Up)

task.wait(2)

if #log == 0 then
    print("[Diag] No remote fired. The button handler may check state (cooldown, trade enabled, target valid).")
    print("[Diag] Try clicking TradePlayer manually while this hook is active.")
else
    for _, entry in ipairs(log) do
        print("[Diag]", entry.type, entry.name)
        for i, v in ipairs(entry.args) do
            print("  arg" .. i .. ":", typeof(v), tostring(v))
        end
    end
end
