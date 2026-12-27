-- language: Lua (Luau), file: bladeball_owned_probe.lua
-- The diagnostic dump proves only that CurrentlyEquippedSword is an attribute.
-- This script finds the actual owned list by probing the SwordAPI module and
-- the ReplicatedInstances.Swords module table, then prints everything found.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local out = {}
local function log(...)
    local parts = {}
    for _, v in ipairs({...}) do table.insert(parts, tostring(v)) end
    local line = table.concat(parts, " ")
    table.insert(out, line)
    print("[Probe]", line)
end

-- ── 1. dump every attribute on LocalPlayer ───────────────────────────────
log("=== LocalPlayer attributes ===")
for k, v in pairs(LocalPlayer:GetAttributes()) do
    log(k, "=", type(v), tostring(v))
end

-- ── 2. probe SwordAPI ────────────────────────────────────────────────────
log("=== SwordAPI module ===")
local shared = ReplicatedStorage:FindFirstChild("Shared")
local api = shared and shared:FindFirstChild("SwordAPI")
if api then
    local ok, mod = pcall(require, api)
    if ok and type(mod) == "table" then
        log("SwordAPI keys:")
        for k, v in pairs(mod) do
            log("  ", k, type(v))
        end
        -- common accessor names
        for _, fn_name in ipairs({
            "GetOwnedSwords", "GetInventory", "GetSwords", "GetAllSwords",
            "GetPlayerSwords", "GetCollection", "GetEquippedSword",
            "GetSwordByName", "GetSword", "GetListByRarity",
        }) do
            if type(mod[fn_name]) == "function" then
                local ok2, res = pcall(mod[fn_name], LocalPlayer)
                log("  call", fn_name, "->", ok2, type(res), tostring(res))
            end
        end
    else
        log("require SwordAPI failed:", mod)
    end
else
    log("SwordAPI not found")
end

-- ── 3. probe ReplicatedInstances.Swords ──────────────────────────────────
log("=== ReplicatedInstances.Swords ===")
local ri = shared and shared:FindFirstChild("ReplicatedInstances")
local swords_mod = ri and ri:FindFirstChild("Swords")
if swords_mod then
    local ok, mod = pcall(require, swords_mod)
    if ok and type(mod) == "table" then
        for k, v in pairs(mod) do
            log("  ", k, type(v), type(v) == "table" and (v.Name or v.DisplayName or "?") or tostring(v))
        end
    else
        log("require Swords failed:", mod)
    end
else
    log("ReplicatedInstances.Swords not found")
end

-- ── 4. probe SwordsController ────────────────────────────────────────────
log("=== Controllers.SwordsController ===")
local ctrl = ReplicatedStorage:FindFirstChild("Controllers")
local sc = ctrl and ctrl:FindFirstChild("SwordsController")
if sc then
    local ok, mod = pcall(require, sc)
    if ok and type(mod) == "table" then
        for k, v in pairs(mod) do log("  ", k, type(v)) end
    else
        log("require SwordsController failed:", mod)
    end
end

-- ── 5. check for RemoteFunctions/Events that return owned swords ─────────
log("=== Remote functions mentioning sword/inventory ===")
for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
    if (d:IsA("RemoteFunction") or d:IsA("RemoteEvent") or d:IsA("BindableFunction")) then
        local low = d.Name:lower()
        if low:find("sword") or low:find("inventory") or low:find("owned") or low:find("equip") then
            log("  ", d.ClassName, d:GetFullName())
        end
    end
end

-- ── 6. return everything as one string ───────────────────────────────────
local joined = table.concat(out, "\n")
if setclipboard then setclipboard(joined) elseif toclipboard then toclipboard(joined) end
print("[Probe] done — result copied to clipboard")
