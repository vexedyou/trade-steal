-- language: Lua (Luau), file: dump_all_functions_v2.lua
-- target: Roblox Blade Ball, executor with getgc / debug.info / any clipboard function
-- *pcall-isolated stages, tries setclipboard/writeclipboard/toclipboard, prints count + fallback*

local function tryClipboard(text)
    local candidates = {
        rawget and rawget(getfenv(), "setclipboard") or setclipboard,
        rawget and rawget(getfenv(), "writeclipboard") or writeclipboard,
        rawget and rawget(getfenv(), "toclipboard") or toclipboard,
        rawget and rawget(getfenv(), "Clipboard") or Clipboard,
    }
    local tried = 0
    for _, fn in ipairs(candidates) do
        if type(fn) == "function" then
            tried = tried + 1
            local ok, err = pcall(fn, text)
            if ok then
                print("[Dump] clipboard set via candidate #" .. tried)
                return true
            else
                print("[Dump] clipboard candidate #" .. tried .. " failed: " .. tostring(err))
            end
        end
    end
    return false
end

local function describe(fn)
    local okN, name = pcall(debug.info, fn, "n")
    local okS, src  = pcall(debug.info, fn, "s")
    local okL, line = pcall(debug.info, fn, "l")
    local okA, argc = pcall(debug.info, fn, "a")
    return string.format(
        "name=%s | source=%s | line=%s | args=%s",
        okN and tostring(name) or "?",
        okS and tostring(src)  or "?",
        okL and tostring(line) or "?",
        okA and tostring(argc) or "-1"
    )
end

local lines = {}
local seen = {}
local total = 0
local errors = {}

-- Stage 1: getgc functions
do
    local ok, gc = pcall(function() return getgc(true) end)
    if ok and gc then
        for _, obj in ipairs(gc) do
            local t = type(obj)
            if t == "function" then
                if not seen[obj] then
                    seen[obj] = true
                    local ok2, line = pcall(describe, obj)
                    lines[#lines + 1] = ok2 and line or ("<describe failed: " .. tostring(line) .. ">")
                    total = total + 1
                end
            elseif t == "table" then
                local ok3, iter = pcall(function()
                    local out = {}
                    for k, v in pairs(obj) do
                        if type(v) == "function" and not seen[v] then
                            seen[v] = true
                            out[#out + 1] = {k = k, v = v}
                        end
                    end
                    return out
                end)
                if ok3 and iter then
                    for _, pair in ipairs(iter) do
                        local ok4, line = pcall(describe, pair.v)
                        local base = ok4 and line or "<describe failed>"
                        lines[#lines + 1] = base .. " | table_key=" .. tostring(pair.k)
                        total = total + 1
                    end
                end
            end
        end
    else
        errors[#errors + 1] = "getgc: " .. tostring(gc)
    end
end

-- Stage 2: game signal connections
do
    local ok, fn = pcall(function() return getconnections end)
    if ok and type(fn) == "function" then
        local ok2, descendants = pcall(function() return game:GetDescendants() end)
        if ok2 and descendants then
            for _, d in ipairs(descendants) do
                for _, sigName in ipairs({"MouseButton1Click", "Activated", "Changed", "AncestryChanged"}) do
                    local sig = d[sigName]
                    if sig then
                        local ok3, conns = pcall(fn, sig)
                        if ok3 and conns then
                            for _, c in ipairs(conns) do
                                local cfn = c.Function
                                if type(cfn) == "function" and not seen[cfn] then
                                    seen[cfn] = true
                                    local ok4, line = pcall(describe, cfn)
                                    local base = ok4 and line or "<describe failed>"
                                    lines[#lines + 1] = base .. " | via=" .. d:GetFullName() .. "." .. sigName
                                    total = total + 1
                                end
                            end
                        end
                    end
                end
            end
        else
            errors[#errors + 1] = "GetDescendants: " .. tostring(descendants)
        end
    else
        errors[#errors + 1] = "getconnections unavailable"
    end
end

local header = string.format(
    "=== ALL LIVE FUNCTIONS ===\ntotal=%d errors=%d\ntimestamp=%s\n\n",
    total, #errors, os.date("%Y-%m-%d %H:%M:%S")
)
local body = table.concat(lines, "\n")
local full = header .. body

if #errors > 0 then
    print("[Dump] errors:")
    for _, e in ipairs(errors) do
        print("  - " .. e)
    end
end

print(string.format("[Dump] built list: %d functions, %d bytes", total, #full))

local copied = tryClipboard(full)
if not copied then
    warn("[Dump] all clipboard functions failed — printing to console")
    print(full)
end

-- minimal file write fallback for executors that expose writefile
do
    local ok, wf = pcall(function() return writefile end)
    if ok and type(wf) == "function" then
        local ok2, err = pcall(wf, "all_functions.txt", full)
        if ok2 then
            print("[Dump] also wrote all_functions.txt (" .. #full .. " bytes)")
        else
            print("[Dump] writefile failed: " .. tostring(err))
        end
    end
end
