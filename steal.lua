-- language: Luau, file: bb_recorder_ui.lua, target: Roblox Blade Ball (executor)
-- Full recorder with on-screen UI. Captures button clicks, remote fires, remote invokes + results.
-- Live scrollable log, copy to clipboard, unlimited buffer.

if getgenv().BBRecorderUI then
    getgenv().BBRecorderUI.Stop()
    task.wait(0.3)
end

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer
local PG      = LP:WaitForChild("PlayerGui")

local log_buf = {}
local hooked  = {}
local running = true

-- ---------------------------------------------------------------- serialization
local function repr(v, depth)
    depth = depth or 0
    if depth > 2 then return "<...>" end
    local t = typeof(v)
    if t == "Instance" then
        return v.ClassName .. "(" .. v.Name .. ")"
    elseif t == "table" then
        local parts, n = {}, 0
        for k, vv in pairs(v) do
            n = n + 1
            if n > 12 then table.insert(parts, "..."); break end
            if type(k) == "string" or type(k) == "number" then
                table.insert(parts, tostring(k) .. "=" .. repr(vv, depth + 1))
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    elseif t == "string" then
        return string.format("%q", v)
    else
        return tostring(v)
    end
end

-- ---------------------------------------------------------------- gui builders
local function new(inst, props)
    local obj = Instance.new(inst)
    for k, v in pairs(props) do obj[k] = v end
    return obj
end

local screen = new("ScreenGui", {
    Name = "BBRecorderUI",
    Parent = PG,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
})

local main = new("Frame", {
    Name = "Main",
    Parent = screen,
    Size = UDim2.new(0, 520, 0, 380),
    Position = UDim2.new(0, 20, 0, 80),
    BackgroundColor3 = Color3.fromRGB(18, 18, 22),
    BorderSizePixel = 0,
    Active = true,
    Draggable = true,
})
new("UICorner", {CornerRadius = UDim.new(0, 6), Parent = main})
new("UIStroke", {Color = Color3.fromRGB(70, 70, 80), Thickness = 1, Parent = main})

local title = new("TextLabel", {
    Parent = main,
    Size = UDim2.new(1, -60, 0, 28),
    Position = UDim2.new(0, 10, 0, 0),
    BackgroundTransparency = 1,
    Text = "BB Recorder — live capture",
    TextColor3 = Color3.fromRGB(220, 220, 230),
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Left,
})

local toggle_btn = new("TextButton", {
    Parent = main,
    Size = UDim2.new(0, 60, 0, 22),
    Position = UDim2.new(1, -135, 0, 3),
    BackgroundColor3 = Color3.fromRGB(40, 140, 60),
    BorderSizePixel = 0,
    Text = "STOP",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = Enum.Font.GothamBold,
    TextSize = 12,
})
new("UICorner", {CornerRadius = UDim.new(0, 4), Parent = toggle_btn})

local copy_btn = new("TextButton", {
    Parent = main,
    Size = UDim2.new(0, 60, 0, 22),
    Position = UDim2.new(1, -70, 0, 3),
    BackgroundColor3 = Color3.fromRGB(50, 110, 200),
    BorderSizePixel = 0,
    Text = "COPY",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = Enum.Font.GothamBold,
    TextSize = 12,
})
new("UICorner", {CornerRadius = UDim.new(0, 4), Parent = copy_btn})

local clear_btn = new("TextButton", {
    Parent = main,
    Size = UDim2.new(0, 60, 0, 22),
    Position = UDim2.new(1, -205, 0, 3),
    BackgroundColor3 = Color3.fromRGB(150, 50, 50),
    BorderSizePixel = 0,
    Text = "CLEAR",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = Enum.Font.GothamBold,
    TextSize = 12,
})
new("UICorner", {CornerRadius = UDim.new(0, 4), Parent = clear_btn})

local scroll = new("ScrollingFrame", {
    Parent = main,
    Size = UDim2.new(1, -20, 1, -70),
    Position = UDim2.new(0, 10, 0, 28),
    BackgroundColor3 = Color3.fromRGB(10, 10, 12),
    BorderSizePixel = 0,
    ScrollBarThickness = 8,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollBarImageColor3 = Color3.fromRGB(90, 90, 100),
})
new("UICorner", {CornerRadius = UDim.new(0, 4), Parent = scroll})

local layout = new("UIListLayout", {
    Parent = scroll,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 2),
})
local pad = new("UIPadding", {
    Parent = scroll,
    PaddingLeft = UDim.new(0, 4),
    PaddingTop = UDim.new(0, 4),
    PaddingRight = UDim.new(0, 4),
    PaddingBottom = UDim.new(0, 4),
})

local line_count = 0

local COLORS = {
    CLICK   = Color3.fromRGB(100, 220, 255),
    DOWN    = Color3.fromRGB(130, 180, 220),
    FIRE    = Color3.fromRGB(255, 200, 100),
    INVOKE  = Color3.fromRGB(255, 150, 150),
    RESULT  = Color3.fromRGB(120, 230, 140),
    STATUS  = Color3.fromRGB(200, 200, 200),
}

local function append_line(kind, text)
    line_count = line_count + 1
    local lb = new("TextLabel", {
        Parent = scroll,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = line_count,
        Text = string.format("[%s] %s", kind, text),
        TextColor3 = COLORS[kind] or Color3.fromRGB(220, 220, 220),
        Font = Enum.Font.Code,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        RichText = false,
    })
    -- auto scroll to bottom
    task.defer(function()
        scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y))
    end)
end

local function log(kind, name, ...)
    if not running then return end
    local parts = {}
    local n = select("#", ...)
    for i = 1, n do
        parts[i] = repr(select(i, ...))
    end
    local full = string.format("%s | %s", name, table.concat(parts, ", "))
    table.insert(log_buf, string.format("[%s] %s", kind, full))
    append_line(kind, full)
end

-- ---------------------------------------------------------------- button hooks
local function hook_button(btn)
    if hooked[btn] then return end
    hooked[btn] = true
    local full = btn:GetFullName()
    btn.MouseButton1Click:Connect(function()
        log("CLICK", full, btn:GetAttribute("ItemName") or btn.Name)
    end)
    btn.MouseButton1Down:Connect(function()
        log("DOWN", full)
    end)
end

local function scan_gui(root)
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("TextButton") or d:IsA("ImageButton") then
            hook_button(d)
        end
    end
end
scan_gui(PG)

local gui_conn = PG.DescendantAdded:Connect(function(d)
    if d:IsA("TextButton") or d:IsA("ImageButton") then
        hook_button(d)
    elseif d:IsA("ScreenGui") then
        task.delay(0.1, function()
            if d.Parent then scan_gui(d) end
        end)
    end
end)

-- ---------------------------------------------------------------- remote hooks
local function hook_remote(r)
    if hooked[r] then return end
    hooked[r] = true
    local full = r:GetFullName()
    local mt = getrawmetatable(r)
    if not mt or mt.__bb_hooked then return end
    local old = mt.__index
    mt.__index = function(self, key)
        if key == "FireServer" and running then
            return function(_, ...)
                log("FIRE", full, ...)
                return old(self, key)(self, ...)
            end
        elseif key == "InvokeServer" and running then
            return function(_, ...)
                log("INVOKE", full, ...)
                local ok, res = pcall(function() return old(self, key)(self, ...) end)
                if ok then
                    log("RESULT", full, res)
                    return res
                else
                    log("RESULT", full, "ERR: " .. tostring(res))
                    error(res)
                end
            end
        end
        return old(self, key)
    end
    mt.__bb_hooked = true
end

for _, d in ipairs(RS:GetDescendants()) do
    if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") or d:IsA("RemoteFunction") then
        hook_remote(d)
    end
end

local rs_conn = RS.DescendantAdded:Connect(function(d)
    if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") or d:IsA("RemoteFunction") then
        hook_remote(d)
    end
end)

-- ---------------------------------------------------------------- button actions
toggle_btn.MouseButton1Click:Connect(function()
    running = not running
    toggle_btn.Text = running and "STOP" or "START"
    toggle_btn.BackgroundColor3 = running and Color3.fromRGB(40, 140, 60) or Color3.fromRGB(200, 160, 40)
    log("STATUS", "recording " .. (running and "resumed" or "paused"))
end)

clear_btn.MouseButton1Click:Connect(function()
    log_buf = {}
    for _, c in ipairs(scroll:GetChildren()) do
        if c:IsA("TextLabel") then c:Destroy() end
    end
    line_count = 0
    log("STATUS", "cleared")
end)

local function build_text()
    return table.concat(log_buf, "\n")
end

copy_btn.MouseButton1Click:Connect(function()
    local text = build_text()
    if setclipboard then
        setclipboard(text)
        copy_btn.Text = "COPIED"
        task.delay(1.2, function() copy_btn.Text = "COPY" end)
    elseif toclipboard then
        toclipboard(text)
        copy_btn.Text = "COPIED"
        task.delay(1.2, function() copy_btn.Text = "COPY" end)
    else
        copy_btn.Text = "NO CLIP"
        task.delay(1.2, function() copy_btn.Text = "COPY" end)
    end
end)

getgenv().BBRecorderUI = {
    Stop = function()
        gui_conn:Disconnect()
        rs_conn:Disconnect()
        screen:Destroy()
        getgenv().BBRecorderUI = nil
    end,
    dump = function()
        print("======== FULL LOG ========")
        for _, l in ipairs(log_buf) do print(l) end
        print("======== END LOG ========")
    end,
}

log("STATUS", "recorder active")
print("[BBRecorderUI] active — drag window, click buttons, open trade UI")
