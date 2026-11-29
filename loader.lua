-- ZYON-LOADER: 2026-12-01.1
--[[
    ZYON HUB — remote loader
    The hub stays on a public URL: publish a new build and everyone gets it
    on the next launch (a running hub reloads itself too).

    Client:  loadstring(game:HttpGet("<loader url>"))()
    or paste this whole file into the executor.

    URLs below, in order of preference.
]]
local SOURCES = {
    "https://x0.at/2VK5.lua",
    "https://d.uguu.se/wSpTfRsAxWOF.lua",
    "https://files.catbox.moe/8vbblr.lua",
    -- backups: uncomment when a mirror exists
    -- "https://raw.githubusercontent.com/USER/REPO/main/ZYON_HUB_V3_UPDATED.lua",
    -- "https://gist.githubusercontent.com/USER/GISTID/raw/ZYON_HUB_V3_UPDATED.lua",
}

local genv = (type(getgenv) == "function") and getgenv() or _G

--=====================================================================
-- visible progress — if this text appears at all, the loader ran
--=====================================================================
local statusGui, statusLabel
pcall(function()
    local parent
    if type(gethui) == "function" then parent = gethui() end
    if not parent then parent = game:GetService("CoreGui") end
    if not parent then return end
    statusGui = Instance.new("ScreenGui")
    statusGui.Name = "ZYON_LOADER_STATUS"
    statusGui.ResetOnSpawn = false
    statusGui.DisplayOrder = 999
    statusGui.Parent = parent
    statusLabel = Instance.new("TextLabel")
    statusLabel.Size = UDim2.fromOffset(430, 28)
    statusLabel.Position = UDim2.fromOffset(14, 14)
    statusLabel.BackgroundColor3 = Color3.fromRGB(8, 14, 20)
    statusLabel.BorderSizePixel = 0
    statusLabel.TextColor3 = Color3.fromRGB(214, 252, 255)
    statusLabel.Font = Enum.Font.Code
    statusLabel.TextSize = 12
    statusLabel.TextXAlignment = Enum.TextXAlignment.Left
    statusLabel.Parent = statusGui
end)

local function status(msg)
    pcall(print, "[ZYON] " .. msg)
    if statusLabel then
        pcall(function() statusLabel.Text = "ZYON · " .. msg end)
    end
end

status("loader started")

--=====================================================================
-- visible output: every error shows on screen, never into the void
--=====================================================================
local function fail(msg)
    msg = tostring(msg)
    status("error — see report")
    pcall(print, "[ZYON] " .. msg)
    local parent
    local okH, h = pcall(function() return type(gethui) == "function" and gethui() or nil end)
    if okH and h then parent = h end
    if not parent then
        local okC, cg = pcall(function() return game:GetService("CoreGui") end)
        if okC and cg then parent = cg end
    end
    if not parent then
        local okP, pg = pcall(function()
            return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 5)
        end)
        if okP and pg then parent = pg end
    end
    if not parent then return end

    local okG, sg = pcall(function()
        local s = Instance.new("ScreenGui")
        s.Name = "ZYON_LOADER_ERR"
        s.ResetOnSpawn = false
        s.IgnoreGuiInset = true
        s.DisplayOrder = 1000
        s.Parent = parent
        return s
    end)
    if not okG or not sg then return end

    local win = Instance.new("Frame")
    win.Size = UDim2.fromOffset(520, 260)
    win.Position = UDim2.new(0.5, -260, 0.5, -130)
    win.BackgroundColor3 = Color3.fromRGB(8, 14, 20)
    win.BorderSizePixel = 0
    win.Parent = sg

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = win
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 106, 128)
    stroke.Thickness = 1.5
    stroke.Parent = win

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -28, 0, 30)
    title.Position = UDim2.fromOffset(16, 12)
    title.BackgroundTransparency = 1
    title.Text = "ZYON · the hub did not start"
    title.TextColor3 = Color3.fromRGB(255, 106, 128)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Font = Enum.Font.GothamBold
    title.TextSize = 14
    title.Parent = win

    local box = Instance.new("ScrollingFrame")
    box.Size = UDim2.new(1, -32, 1, -92)
    box.Position = UDim2.fromOffset(16, 48)
    box.BackgroundColor3 = Color3.fromRGB(10, 24, 32)
    box.BorderSizePixel = 0
    box.ScrollBarThickness = 4
    box.CanvasSize = UDim2.new(0, 0, 0, 400)
    box.Parent = win

    local text = Instance.new("TextLabel")
    text.Size = UDim2.new(1, -12, 0, 400)
    text.BackgroundTransparency = 1
    text.Text = msg
    text.TextColor3 = Color3.fromRGB(214, 252, 255)
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.TextYAlignment = Enum.TextYAlignment.Top
    text.Font = Enum.Font.Code
    text.TextSize = 12
    text.TextWrapped = true
    text.Parent = box

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.fromOffset(120, 30)
    btn.Position = UDim2.new(1, -136, 1, -38)
    btn.BackgroundColor3 = Color3.fromRGB(255, 106, 128)
    btn.Text = "COPY"
    btn.TextColor3 = Color3.fromRGB(8, 14, 20)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    btn.Parent = win
    local c2 = Instance.new("UICorner")
    c2.CornerRadius = UDim.new(0, 8)
    c2.Parent = btn
    btn.MouseButton1Click:Connect(function()
        if type(setclipboard) == "function" then
            pcall(setclipboard, msg)
            title.Text = "ZYON · report copied"
        end
    end)
end

--=====================================================================
-- network — game:HttpGet first, because that is the one API this line proves
--=====================================================================
local function httpGet(url)
    for _, n in ipairs({"HttpGet", "HttpGetAsync", "httpget"}) do
        local ok, body = pcall(function()
            local fn = game[n]
            if type(fn) ~= "function" then return nil end
            return fn(game, url)
        end)
        if ok and type(body) == "string" and #body > 0 then return body end
    end

    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if type(req) == "function" then
        local ok, res = pcall(req, {Url = url, Method = "GET"})
        if ok and type(res) == "table" then
            local body = res.Body or res.body
            if type(body) == "string" and #body > 0 then return body end
        end
    end

    for _, n in ipairs({"HttpGet", "httpget", "HttpGetAsync"}) do
        local fn = _G[n] or genv[n]
        if type(fn) == "function" then
            local ok, body = pcall(fn, url)
            if ok and type(body) == "string" and #body > 0 then return body end
        end
    end
    return nil
end

--=====================================================================
-- body retrieval
--=====================================================================
local body, used, tried = nil, nil, {}
for _, url in ipairs(SOURCES) do
    status("fetching source " .. tostring(#tried + 1))
    local got = httpGet(url)
    tried[#tried + 1] = string.format("%s → %s", url,
        (type(got) == "string") and (#got .. " bytes") or "no response")
    if type(got) == "string" and #got > 200000 and got:find("ZYON-BUILD:", 1, true) then
        body, used = got, url
        break
    end
end

if not body then
    local msg = "No source returned a valid file.\n\n"
    msg = msg .. "Sources tried:\n" .. table.concat(tried, "\n")
    msg = msg .. "\n\nCheck: the executor must expose game:HttpGet or request."
    return fail(msg)
end

status("body received — compiling")
if type(getgenv) == "function" then
    local g = getgenv()
    g.ZYON_URL = used
    local id, date = body:match("ZYON%-BUILD:%s*([%w%.%-]+)%s*|%s*([%d/]+)")
    g.ZYON_BUILD, g.ZYON_BUILD_DATE = id, date
end

--=====================================================================
-- compilation + monitored execution
--=====================================================================
local loadFn = (type(loadstring) == "function" and loadstring) or luau_load
if type(loadFn) ~= "function" then
    return fail("loadstring / luau_load missing: this executor cannot load the hub.\n"
        .. "It can still paste the whole file into the editor.")
end

local chunk, err = loadFn(body, "=ZYON_HUB_V3")
if type(chunk) ~= "function" then
    return fail("Compilation rejected:\n" .. tostring(err))
end

status("starting hub")
local traceback = (debug and debug.traceback) or function(m) return m end
local ok, runErr = xpcall(chunk, function(e)
    return tostring(e) .. "\n" .. tostring(traceback("", 2))
end)

if not ok then
    return fail("Hub startup error:\n\n" .. tostring(runErr):sub(1, 1500))
end

status("hub running — press RightShift")
pcall(function() if statusGui then statusGui:Destroy() end end)
return true
