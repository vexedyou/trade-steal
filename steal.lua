-- language: Lua (Luau), file: dump_all_functions.lua
-- target: Roblox Blade Ball, executor with getgc / debug.info / setclipboard
-- *enumerates every function in the GC heap, formats one line each, copies to clipboard*

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local function safe(fn, ...)
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
    return nil, nil, nil, nil
end

local function describe(fn)
    local src   = safe(debug.info, fn, "s")
    local name  = safe(debug.info, fn, "n")
    local line  = safe(debug.info, fn, "l")
    local argc  = safe(debug.info, fn, "a")
    return string.format(
        "name=%s | source=%s | line=%s | args=%s",
        tostring(name or "?"),
        tostring(src or "?"),
        tostring(line or "?"),
        tostring(argc or -1)
    )
end

local lines = {}
local seen = {}
local total = 0
local failed = 0

-- Every function live in the GC, including tables' methods and closures
if type(getgc) == "function" then
    for _, obj in ipairs(getgc(true)) do
        local t = type(obj)
        if t == "function" then
            if not seen[obj] then
                seen[obj] = true
                lines[#lines + 1] = describe(obj)
                total = total + 1
            end
        elseif t == "table" then
            -- walk one level of table functions (methods, handlers)
            for k, v in pairs(obj) do
                if type(v) == "function" and not seen[v] then
                    seen[v] = true
                    lines[#lines + 1] = describe(v) .. " | table_key=" .. tostring(k)
                    total = total + 1
                end
            end
        end
    end
else
    failed = failed + 1
    lines[#lines + 1] = "[ERROR] getgc not available in this executor"
end

-- Also walk game services' descendants for bound methods/connections not in getgc
if type(getconnections) == "function" then
    for _, d in ipairs(game:GetDescendants()) do
        for _, sigName in ipairs({"MouseButton1Click", "Activated", "Changed", "AncestryChanged"}) do
            local sig = d[sigName]
            if sig then
                local ok, conns = pcall(getconnections, sig)
                if ok and conns then
                    for _, c in ipairs(conns) do
                        local fn = c.Function
                        if type(fn) == "function" and not seen[fn] then
                            seen[fn] = true
                            lines[#lines + 1] = describe(fn) .. " | via=" .. d:GetFullName() .. "." .. sigName
                            total = total + 1
                        end
                    end
                end
            end
        end
    end
end

local output = table.concat(lines, "\n")
local header = string.format(
    "=== ALL LIVE FUNCTIONS ===\ntotal=%d failed=%d\ntimestamp=%s\n\n",
    total, failed, os.date("%Y-%m-%d %H:%M:%S")
)
local full = header .. output

if type(setclipboard) == "function" then
    setclipboard(full)
    print(string.format("[Dump] %d functions copied to clipboard (%d bytes)", total, #full))
else
    warn("[Dump] setclipboard unavailable — printing to console instead")
    print(full)
end

-- also print a short summary so you can see the count without opening clipboard
print(string.format("[Dump] summary: %d functions, %d lines, %d bytes", total, #lines, #full))
