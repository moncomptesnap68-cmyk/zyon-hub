-- ZYON managed loader v2 | public entry, no administrator secret.
assert(bit32 and type(bit32.bxor) == "function", "ZYON: bit32 support required.")
local API = "https://zyon-licenses-api.speedycider2.chatgpt.site"
local G = type(getgenv) == "function" and getgenv() or _G
local HS = game:GetService("HttpService")
local requestFn = request or http_request or (syn and syn.request) or (http and http.request)
assert(type(requestFn) == "function", "ZYON: this loader needs HTTPS POST request support.")
local old = G.ZYON_MANAGED_LOADER
if old then
    old.running = false
    if G.ZYON_V3 and type(G.ZYON_V3.unload) == "function" then pcall(G.ZYON_V3.unload) end
end
local session = {running = true, busy = false}
G.ZYON_MANAGED_LOADER = session
local function post(path, data)
    local ok, r = pcall(requestFn, {Url = API .. path, Method = "POST",
        Headers = {["Content-Type"] = "application/json"}, Body = HS:JSONEncode(data)})
    if not ok or type(r) ~= "table" then return nil, "Server unreachable", 0 end
    local status = tonumber(r.StatusCode or r.Status) or 0
    local body = r.Body or r.body
    if status < 200 or status >= 300 then
        local parsedOk, parsed = pcall(HS.JSONDecode, HS, body or "")
        return nil, parsedOk and parsed.message or ("HTTP " .. status), status
    end
    local parsedOk, parsed = pcall(HS.JSONDecode, HS, body or "")
    if not parsedOk or type(parsed) ~= "table" or not parsed.ok then return nil, "Invalid server response", 0 end
    return parsed, nil, status
end
local hwid
if type(gethwid) == "function" then local ok, v = pcall(gethwid); if ok then hwid = tostring(v) end end
if not hwid or #hwid < 8 then
    local ok, v = pcall(function() return game:GetService("RbxAnalyticsService"):GetClientId() end)
    if ok then hwid = tostring(v) end
end
assert(hwid and #hwid >= 8, "ZYON: unable to identify this device.")
local key = G.ZYON_KEY
if not key and type(readfile) == "function" then
    local ok, value = pcall(readfile, "zyon_managed_key.txt")
    if ok then key = value end
end
local function verify(k, download) return post("/v1/verify", {key = k, hwid = hwid, download = download == true}) end
local auth = key and verify(key) or nil
if not auth then
    local player = game:GetService("Players").LocalPlayer
    while not player do task.wait(); player = game:GetService("Players").LocalPlayer end
    local gui = Instance.new("ScreenGui")
    gui.Name = "ZyonManagedAccess"; gui.ResetOnSpawn = false; gui.DisplayOrder = 1000
    gui.Parent = player:WaitForChild("PlayerGui")
    local function add(class, props, parent)
        local o = Instance.new(class); for k, v in pairs(props) do o[k] = v end; o.Parent = parent; return o
    end
    local card = add("Frame", {AnchorPoint = Vector2.new(.5,.5),Position = UDim2.fromScale(.5,.5),
        Size = UDim2.new(.9,0,0,260),BackgroundColor3 = Color3.fromRGB(18,22,32)}, gui)
    add("UISizeConstraint", {MaxSize=Vector2.new(440,260)}, card)
    add("UICorner", {CornerRadius=UDim.new(0,14)}, card)
    add("TextLabel", {Position=UDim2.fromOffset(20,15),Size=UDim2.new(1,-40,0,35),BackgroundTransparency=1,
        Text="ZYON · LICENCE",TextColor3=Color3.new(1,1,1),TextSize=22,Font=Enum.Font.GothamBold}, card)
    local field=add("TextBox", {Position=UDim2.fromOffset(20,65),Size=UDim2.new(1,-40,0,42),
        Text=key or "",PlaceholderText="Enter your licence key",ClearTextOnFocus=false,TextSize=14,
        BackgroundColor3=Color3.fromRGB(35,39,54),TextColor3=Color3.new(1,1,1)}, card)
    local status=add("TextLabel", {Position=UDim2.fromOffset(20,112),Size=UDim2.new(1,-40,0,44),
        BackgroundTransparency=1,Text="Online verification required",TextWrapped=true,TextSize=14,
        TextColor3=Color3.fromRGB(195,191,220)}, card)
    local button=add("TextButton", {Position=UDim2.fromOffset(20,165),Size=UDim2.new(1,-40,0,40),
        Text="UNLOCK",TextSize=16,BackgroundColor3=Color3.fromRGB(169,139,245),TextColor3=Color3.fromRGB(15,15,25)}, card)
    local close=add("TextButton", {Position=UDim2.fromOffset(20,213),Size=UDim2.new(1,-40,0,30),
        Text="Cancel",BackgroundTransparency=1,TextSize=14,TextColor3=Color3.new(.7,.7,.8)}, card)
    local busy, cancelled=false,false
    local function unlock()
        if busy then return end; busy=true; button.Text="VERIFYING…"
        local entered=field.Text:match("^%s*(.-)%s*$"):upper()
        local result, err=verify(entered)
        if result then key,auth=entered,result else status.Text=tostring(err) end
        button.Text="UNLOCK";busy=false
    end
    local a=button.Activated:Connect(unlock)
    local b=field.FocusLost:Connect(function(enter) if enter then unlock() end end)
    local c=close.Activated:Connect(function() cancelled=true end)
    repeat task.wait(.1) until auth or cancelled or not gui.Parent or not session.running
    a:Disconnect();b:Disconnect();c:Disconnect();gui:Destroy()
    if not auth or cancelled or not session.running then session.running=false;return end
end
G.ZYON_KEY=key
if type(writefile)=="function" then pcall(writefile,"zyon_managed_key.txt",key) end
local currentId,currentBody,failedRelease,failures=nil,nil,nil,0
local function stopHub()
    local hub=G.ZYON_V3
    if hub and type(hub.unload)=="function" then return pcall(hub.unload) end
    return true
end
local function install(release)
    if not release then warn("ZYON: no version published yet.");return false end
    if release.id==currentId then return true end
    local grant, grantError = verify(key, true)
    if not grant or not grant.ticket or not grant.release or grant.release.id ~= release.id then
        warn("ZYON authorization: " .. tostring(grantError or "Release changed, retry shortly")); return false
    end
    local package,err=post("/v2/script",{key=key,hwid=hwid,release=release.id,ticket=grant.ticket})
    if not package or package.release ~= release.id or type(package.source) ~= "string" then
        warn("ZYON update: "..tostring(err or "Invalid protected package"));return false
    end
    local body = package.source
    -- Bind the downloaded body to the release digest when executor SHA-256 is available.
    if crypt and type(crypt.hash)=="function" then
        local ok, hash=pcall(crypt.hash,body,"sha256")
        if ok and type(hash)=="string" and #hash==64 and hash:lower()~=package.sha256 then
            warn("ZYON: download integrity check failed.");return false
        end
    end
    local chunk,compileError=loadstring(body,"=ZYON_"..release.version)
    if not chunk then warn("ZYON compilation: "..tostring(compileError));return false end
    local previousBody,previousId=currentBody,currentId
    if G.ZYON_V3 and G.ZYON_V3.cfg and type(writefile)=="function" then
        local ok,json=pcall(HS.JSONEncode,HS,G.ZYON_V3.cfg)
        if ok then pcall(writefile,"zyon_config.json",json) end
    end
    local stopped,stopError=stopHub()
    if not stopped then warn("ZYON unload: "..tostring(stopError));return false end
    local ok,runtimeError=pcall(chunk)
    if ok and G.ZYON_V3 then currentId,currentBody=release.id,body;failedRelease=nil;return true end
    failedRelease=release.id;stopHub();warn("ZYON update startup failed: "..tostring(runtimeError))
    if previousBody then
        local rollback=loadstring(previousBody,"=ZYON_ROLLBACK")
        if rollback then local restored=pcall(rollback);if restored and G.ZYON_V3 then currentId,currentBody=previousId,previousBody;return true end end
    end
    currentId,currentBody=nil,nil;return false
end
G.ZYON_LICENSE={key=key,exp=auth.expiresAt,hwid=hwid,since=os.time()}
if not install(auth.release) then session.running=false;return end
local function tick(force)
    if session.busy or not session.running then return end
    session.busy=true
    local value,err,status=verify(key)
    if not value then
        failures=failures+1
        if status==401 or status==403 or failures>=3 then
            session.running=false;stopHub();G.ZYON_LICENSE=nil;warn("ZYON stopped: "..tostring(err))
        end
    else
        failures=0;G.ZYON_LICENSE.exp=value.expiresAt
        if value.release and (force or value.release.id~=failedRelease) then install(value.release) end
    end
    session.busy=false
end
session.check=function() tick(true) end
session.version=function() return currentId end
session.running=true
task.spawn(function()
    while session.running and G.ZYON_MANAGED_LOADER==session do
        task.wait(30)
        if not G.ZYON_V3 then session.running=false;break end
        if session.running then local ok,err=pcall(tick,false);if not ok then failures=failures+1;warn("ZYON check: "..tostring(err));if failures>=3 then session.running=false;stopHub() end end end
    end
end)
