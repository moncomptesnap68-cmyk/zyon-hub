-- ZYON-BUILD: 2026-11-19.1 | 19/11/2026
--[[
    ZYON HUB V3 — executor build
    Aimbot / wallhack (ESP) / skeleton / chams / fly / speed / config
    + RPG module: auto farm, collection, NPC ESP, remote spy.
    + automatic game detection: compatibility catalog, per-game profile and
      cheats, one dedicated page per supported game.
    Runs as a loadstring or straight paste in any executor that has
    getgenv + Drawing (Wave, Xeno, Solara, Delta, AWP, Nihon, Swift).
    Drawing is optional: without it the ESP falls back to CoreGui frames.

    Load:  loadstring(game:HttpGet("<your raw url>"))()
    or paste the whole file into the executor box and run.

    RightShift = menu · F2 = farm · Z = aimbot · End = unload
]]

--====================================================================
-- 0. bootstrap
--====================================================================

-- Accès : clé signée + HWID + date d'expiration.
--   · les clés se génèrent dans le hub (Config → LICENCE → générer)
--   · la liste locale vit dans zyon_keys.json ; le même JSON peut être publié
--     sur un gist/pastebin et lu à distance via KEY_URL
--   · la licence acceptée est mémorisée dans zyon_license.json : tant qu'elle
--     court, plus de clé à retaper
-- Écran de clé dans sa propre fonction : ses ~75 locales ne comptent pas dans
-- le registre du chunk (Luau plafonne à 200 locales par fonction). Le bloc ne
-- communique que par genv.ZYON_LIC, donc rien d'autre ne change.
local LICENCE_STARTED = (function()
    local genv = getgenv and getgenv() or _G

    -- ▼ à régler avant de distribuer -------------------------------------
    local MASTER_PASS = "zyon-master"   -- mot de passe du générateur
    local KEY_URL     = ""              -- URL raw du JSON (optionnel)
    local KEY_FILE    = "zyon_keys.json"
    local LIC_FILE    = "zyon_license.json"
    -- clés permanentes non listées (dépannage, build de dev)
    local BUILTIN     = {"TEST", "ZYON-TEST-TEST-TEST"}
    -- ▲ ----------------------------------------------------------------

    local BG      = Color3.fromRGB(8, 14, 20)
    local CARD    = Color3.fromRGB(10, 24, 32)
    local FIELD   = Color3.fromRGB(16, 36, 46)
    local ACCENT  = Color3.fromRGB(52, 214, 240)
    local ICE     = Color3.fromRGB(214, 252, 255)
    local MUTED   = Color3.fromRGB(138, 170, 186)
    local RED     = Color3.fromRGB(255, 106, 128)
    local GREEN   = Color3.fromRGB(86, 226, 190)

    local function fileRead(path)
        if type(readfile) ~= "function" then return nil end
        if type(isfile) == "function" and not isfile(path) then return nil end
        local ok, data = pcall(readfile, path)
        if ok and type(data) == "string" then return data end
        return nil
    end

    local function fileWrite(path, data)
        if type(writefile) ~= "function" then return false end
        return (pcall(writefile, path, data))
    end

    local HS = game:GetService("HttpService")

    local function jsonDecode(str)
        if type(str) ~= "string" or str == "" then return nil end
        local ok, t = pcall(function() return HS:JSONDecode(str) end)
        if ok and type(t) == "table" then return t end
        return nil
    end

    local function jsonEncode(t)
        local ok, s = pcall(function() return HS:JSONEncode(t) end)
        if ok then return s end
        return nil
    end

    local function httpGet(url)
        local req = (syn and syn.request) or (http and http.request)
            or http_request or request
        if type(req) ~= "function" or type(url) ~= "string" or url == "" then
            return nil
        end
        local ok, res = pcall(req, {Url = url, Method = "GET"})
        if ok and type(res) == "table" then
            if res.StatusCode == nil or res.StatusCode == 200 then
                return res.Body
            end
        end
        return nil
    end

    -- multiplication 32 bits sans dépasser 2^53 (le produit direct perd des
    -- bits en double précision et rend le hachage instable d'une machine à
    -- l'autre)
    local function mul32(a, b)
        local hi = math.floor(a / 65536)
        local lo = a % 65536
        return ((hi * b) % 65536 * 65536 + lo * b) % 4294967296
    end

    local function fnv(str, seed)
        local h = seed
        for i = 1, #str do
            h = bit32.bxor(h, str:byte(i))
            h = mul32(h, 16777619)
        end
        return h
    end

    local function rawHwid()
        local parts = {}
        if type(gethwid) == "function" then
            local ok, h = pcall(gethwid)
            if ok and type(h) == "string" and #h > 0 then parts[#parts + 1] = h end
        end
        local okCid, cid = pcall(function()
            return game:GetService("RbxAnalyticsService"):GetClientId()
        end)
        if okCid and type(cid) == "string" and #cid > 0 then
            parts[#parts + 1] = cid
        end
        local plr = game:GetService("Players").LocalPlayer
        if plr then parts[#parts + 1] = tostring(plr.UserId) end
        if type(identifyexecutor) == "function" then
            local okEx, name = pcall(identifyexecutor)
            if okEx and type(name) == "string" then parts[#parts + 1] = name end
        end
        if #parts == 0 then parts[1] = "no-hwid-source" end
        return table.concat(parts, "|")
    end

    local function hwidString()
        local raw = rawHwid()
        local hex = string.format("%08x%08x", fnv(raw, 2166136261),
            fnv(raw .. "|zyon", 3735928559))
        hex = hex:upper()
        return hex:sub(1, 4) .. "-" .. hex:sub(5, 8) .. "-"
            .. hex:sub(9, 12) .. "-" .. hex:sub(13, 16)
    end

    local HWID = hwidString()

    local function normalizeKey(str)
        if type(str) ~= "string" then return "" end
        local up = str:upper():gsub("[^A-Z0-9]", "")
        if #up == 16 and up:sub(1, 4) == "ZYON" then
            return "ZYON-" .. up:sub(5, 8) .. "-" .. up:sub(9, 12)
                .. "-" .. up:sub(13, 16)
        end
        return (str:match("^%s*(.-)%s*$") or ""):upper()
    end

    local function localKeys()
        local data = jsonDecode(fileRead(KEY_FILE) or "")
        if data and type(data.keys) == "table" then return data.keys end
        return {}
    end

    local remoteKeys, remoteAt = nil, 0

    local function keyList()
        local list = {}
        for k, v in pairs(localKeys()) do list[k] = v end
        if KEY_URL ~= "" and (not remoteKeys or os.clock() - remoteAt > 30) then
            remoteKeys = jsonDecode(httpGet(KEY_URL) or "")
            remoteAt = os.clock()
        end
        if remoteKeys and type(remoteKeys.keys) == "table" then
            for k, v in pairs(remoteKeys.keys) do
                if list[k] == nil then list[k] = v end
            end
        end
        return list
    end

    local function humanLeft(exp)
        exp = tonumber(exp) or 0
        if exp <= 0 then return "lifetime" end
        local left = exp - os.time()
        if left <= 0 then return "expired" end
        local d = math.floor(left / 86400)
        local h = math.floor((left % 86400) / 3600)
        local m = math.floor((left % 3600) / 60)
        if d > 0 then return string.format("%dj %dh", d, h) end
        if h > 0 then return string.format("%dh %02dm", h, m) end
        return string.format("%d min", m)
    end

    -- renvoie ok, exp (0 = à vie), raison
    local function checkKey(entered, hwid)
        local key = normalizeKey(entered)
        if key == "" then return false, 0, "Empty key." end
        for _, k in ipairs(BUILTIN) do
            if normalizeKey(k) == key then return true, 0, "permanent key" end
        end
        local entry = keyList()[key]
        if type(entry) ~= "table" then
            return false, 0, "Unknown key."
        end
        local exp = tonumber(entry.exp) or 0
        if exp > 0 and os.time() > exp then
            return false, exp, "Key expired."
        end
        local bound = entry.hwid
        if type(bound) == "string" and #bound > 0 and bound ~= hwid then
            return false, exp, "Key already bound to another machine."
        end
        return true, exp, "ok"
    end

    -- première activation : on colle le HWID dans la clé locale pour que la
    -- même clé ne serve pas sur une deuxième machine
    local function bindKey(key)
        local data = jsonDecode(fileRead(KEY_FILE) or "")
        if not (data and type(data.keys) == "table") then return end
        local entry = data.keys[key]
        if type(entry) ~= "table" then return end
        if type(entry.hwid) == "string" and #entry.hwid > 0 then return end
        entry.hwid = HWID
        fileWrite(KEY_FILE, jsonEncode(data) or "")
    end

    local function saveLicense(key, exp)
        fileWrite(LIC_FILE, jsonEncode({
            version = 1, key = key, exp = tonumber(exp) or 0,
            hwid = HWID, ts = os.time(),
        }) or "")
    end

    local function cachedLicense()
        local d = jsonDecode(fileRead(LIC_FILE) or "")
        if type(d) ~= "table" or type(d.key) ~= "string" then return nil end
        if type(d.hwid) == "string" and d.hwid ~= HWID then
            return nil, 0, "Licence bound to another machine."
        end
        local exp = tonumber(d.exp) or 0
        if exp > 0 and os.time() > exp then
            return nil, 0, "Your key expired (" .. humanLeft(exp) .. ")."
        end
        return d.key, exp, "ok"
    end

    -- génération : durée en jours (0 = à vie), renvoie la liste créée
    local function generateKeys(days, count)
        days = math.max(0, math.floor(tonumber(days) or 0))
        count = math.clamp(math.floor(tonumber(count) or 1), 1, 100)
        local data = jsonDecode(fileRead(KEY_FILE) or "")
        if not (data and type(data.keys) == "table") then
            data = {version = 1, keys = {}}
        end
        local alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        local rng = Random.new()
        local made = {}
        for i = 1, count do
            local key
            repeat
                local blocks = {}
                for b = 1, 3 do
                    local chars = {}
                    for c = 1, 4 do
                        local at = rng:NextInteger(1, #alphabet)
                        chars[c] = alphabet:sub(at, at)
                    end
                    blocks[b] = table.concat(chars)
                end
                key = "ZYON-" .. table.concat(blocks, "-")
            until data.keys[key] == nil
            local exp = days > 0 and (os.time() + days * 86400) or 0
            data.keys[key] = {exp = exp, hwid = "", days = days, made = os.time()}
            made[i] = {key = key, exp = exp}
        end
        fileWrite(KEY_FILE, jsonEncode(data) or "")
        return made, jsonEncode(data)
    end

    genv.ZYON_LIC = {
        hwid = HWID,
        pass = MASTER_PASS,
        file = KEY_FILE,
        check = checkKey,
        keys = keyList,
        localKeys = localKeys,
        generate = generateKeys,
        encode = jsonEncode,
        decode = jsonDecode,
        human = humanLeft,
        write = fileWrite,
        normalize = normalizeKey,
    }

    local player = game:GetService("Players").LocalPlayer
    while not player do
        task.wait(0.2)
        player = game:GetService("Players").LocalPlayer
    end
    local parent = player:WaitForChild("PlayerGui")
    local previous = parent:FindFirstChild("ZyonKeyAccess")
    if previous then previous:Destroy() end

    local function grant(key, exp)
        genv.ZYON_LICENSE = {key = key, exp = exp, hwid = HWID, since = os.time()}
    end

    local cached, cachedExp, cachedWhy = cachedLicense()
    if cached then
        grant(cached, cachedExp)
        genv.ZYON_LIC.started = true
    else
        local screen = Instance.new("ScreenGui")
        screen.Name = "ZyonKeyAccess"
        screen.ResetOnSpawn = false
        screen.IgnoreGuiInset = true
        screen.DisplayOrder = 1000
        screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        screen.Parent = parent

        local function add(class, props, target)
            local obj = Instance.new(class)
            for k, v in pairs(props or {}) do pcall(function() obj[k] = v end) end
            obj.Parent = target
            return obj
        end

        local shade = add("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = BG,
            BorderSizePixel = 0,
            Active = true,
        }, screen)
        local shadeGrad = add("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(9, 26, 36)),
                ColorSequenceKeypoint.new(0.55, BG),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(6, 18, 26)),
            }),
            Rotation = 32,
        }, shade)

        local card = add("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0.9, 0, 0, 340),
            BackgroundColor3 = CARD,
            BorderSizePixel = 0,
        }, shade)
        add("UISizeConstraint", {MaxSize = Vector2.new(440, 340)}, card)
        add("UICorner", {CornerRadius = UDim.new(0, 16)}, card)
        local cardStroke = add("UIStroke", {Color = ACCENT, Transparency = 0.35, Thickness = 1}, card)
        local cardGrad = add("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(20, 74, 92)),
                ColorSequenceKeypoint.new(0.5, CARD),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 20, 27)),
            }),
            Rotation = 24,
            Transparency = NumberSequence.new(0.45),
        }, card)

        local strip = add("Frame", {
            Size = UDim2.new(1, 0, 0, 3),
            BackgroundColor3 = ACCENT,
            BorderSizePixel = 0,
        }, card)
        local stripGrad = add("UIGradient", {
            Color = ColorSequence.new(Color3.fromRGB(26, 124, 152), ICE),
            Rotation = 0,
        }, strip)

        local logo = add("Frame", {
            Position = UDim2.fromOffset(22, 24),
            Size = UDim2.fromOffset(42, 42),
            BackgroundColor3 = ACCENT,
            BorderSizePixel = 0,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 12)}, logo)
        local logoStroke = add("UIStroke", {Color = ACCENT, Transparency = 0.45, Thickness = 1}, logo)
        local keyLogoGrad = add("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(26, 124, 152), ICE), Rotation = 45}, logo)
        add("TextLabel", {
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            Text = "Z", Font = Enum.Font.GothamBlack, TextSize = 26,
            TextColor3 = Color3.fromRGB(6, 20, 26),
        }, logo)

        add("TextLabel", {
            Position = UDim2.fromOffset(76, 22),
            Size = UDim2.new(1, -160, 0, 24),
            BackgroundTransparency = 1, Text = "ZYON HUB",
            Font = Enum.Font.GothamBlack, TextSize = 20,
            TextColor3 = ICE, TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        add("TextLabel", {
            Position = UDim2.fromOffset(78, 46),
            Size = UDim2.new(1, -160, 0, 14),
            BackgroundTransparency = 1, Text = "LICENCE  ·  KEY BOUND TO THE HWID",
            Font = Enum.Font.GothamBold, TextSize = 9,
            TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left,
        }, card)

        local close = add("TextButton", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 16),
            Size = UDim2.fromOffset(28, 28),
            BackgroundColor3 = Color3.fromRGB(30, 52, 62),
            Text = "×", Font = Enum.Font.GothamBold, TextSize = 18,
            TextColor3 = MUTED, AutoButtonColor = false, BorderSizePixel = 0,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 9)}, close)

        -- bloc HWID : l'utilisateur doit pouvoir le copier pour qu'on lui
        -- fabrique une clé sans qu'il ait à le retaper
        local idBox = add("Frame", {
            Position = UDim2.fromOffset(22, 92),
            Size = UDim2.new(1, -44, 0, 46),
            BackgroundColor3 = FIELD,
            BorderSizePixel = 0,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 10)}, idBox)
        add("UIStroke", {Color = Color3.fromRGB(44, 80, 96), Transparency = 0.5, Thickness = 1}, idBox)
        add("TextLabel", {
            Position = UDim2.fromOffset(12, 6),
            Size = UDim2.new(1, -100, 0, 12),
            BackgroundTransparency = 1, Text = "THIS MACHINE'S HWID",
            Font = Enum.Font.GothamBold, TextSize = 8,
            TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left,
        }, idBox)
        add("TextLabel", {
            Position = UDim2.fromOffset(12, 20),
            Size = UDim2.new(1, -100, 0, 18),
            BackgroundTransparency = 1, Text = HWID,
            Font = Enum.Font.Code, TextSize = 12,
            TextColor3 = ICE, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, idBox)
        local copy = add("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(66, 24),
            BackgroundColor3 = Color3.fromRGB(26, 60, 74),
            Text = "COPY", Font = Enum.Font.GothamBold, TextSize = 9,
            TextColor3 = ACCENT, AutoButtonColor = false, BorderSizePixel = 0,
        }, idBox)
        add("UICorner", {CornerRadius = UDim.new(0, 7)}, copy)
        copy.MouseButton1Click:Connect(function()
            if type(setclipboard) == "function" then
                pcall(setclipboard, HWID)
                copy.Text = "COPIED"
                task.delay(1.4, function()
                    if copy.Parent then copy.Text = "COPY" end
                end)
            else
                copy.Text = "UNAVAILABLE"
            end
        end)

        local field = add("TextBox", {
            Position = UDim2.fromOffset(22, 152),
            Size = UDim2.new(1, -124, 0, 44),
            BackgroundColor3 = FIELD,
            BorderSizePixel = 0,
            Text = "",
            PlaceholderText = "ZYON-XXXX-XXXX-XXXX",
            ClearTextOnFocus = false,
            Font = Enum.Font.Code, TextSize = 16,
            TextColor3 = ICE, PlaceholderColor3 = Color3.fromRGB(96, 128, 142),
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 10)}, field)
        local fieldStroke = add("UIStroke", {Color = ACCENT, Transparency = 0.55, Thickness = 1}, field)
        add("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, field)

        -- mise en forme à la volée : on tape la clé sans tirets, ils arrivent
        -- seuls. Le garde formatting évite la boucle Text -> Text.
        local formatting = false
        field:GetPropertyChangedSignal("Text"):Connect(function()
            if formatting then return end
            local raw = field.Text:upper():gsub("[^A-Z0-9]", "")
            if #raw > 16 then raw = raw:sub(1, 16) end
            local out = raw
            if #raw > 4 then out = raw:sub(1, 4) .. "-" .. raw:sub(5, math.min(8, #raw)) end
            if #raw > 8 then out = out .. "-" .. raw:sub(9, math.min(12, #raw)) end
            if #raw > 12 then out = out .. "-" .. raw:sub(13, 16) end
            if out ~= field.Text then
                formatting = true
                field.Text = out
                pcall(function() field.CursorPosition = #out + 1 end)
                formatting = false
            end
        end)

        local paste = add("TextButton", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -22, 0, 152),
            Size = UDim2.fromOffset(68, 44),
            BackgroundColor3 = Color3.fromRGB(24, 52, 64),
            Text = "PASTE",
            Font = Enum.Font.GothamBold, TextSize = 9,
            TextColor3 = ACCENT, AutoButtonColor = false, BorderSizePixel = 0,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 10)}, paste)
        add("UIStroke", {Color = Color3.fromRGB(44, 80, 96), Transparency = 0.6, Thickness = 1}, paste)
        paste.MouseButton1Click:Connect(function()
            if type(getclipboard) ~= "function" then
                paste.Text = "N/D"
                task.delay(1.2, function() if paste.Parent then paste.Text = "PASTE" end end)
                return
            end
            local okClip, txt = pcall(getclipboard)
            if okClip and type(txt) == "string" and #txt > 0 then
                field.Text = txt
                pcall(function() field.CursorPosition = #field.Text + 1 end)
            end
        end)

        local submit = add("TextButton", {
            Position = UDim2.fromOffset(22, 208),
            Size = UDim2.new(1, -44, 0, 42),
            BackgroundColor3 = ACCENT,
            Text = "UNLOCK",
            Font = Enum.Font.GothamBold, TextSize = 14,
            TextColor3 = Color3.fromRGB(5, 22, 29),
            AutoButtonColor = false, BorderSizePixel = 0,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 10)}, submit)
        local submitGrad = add("UIGradient", {Color = ColorSequence.new(ACCENT, Color3.fromRGB(120, 240, 226)), Rotation = 0}, submit)

        local status = add("TextLabel", {
            Position = UDim2.fromOffset(22, 258),
            Size = UDim2.new(1, -44, 0, 34),
            BackgroundTransparency = 1,
            Text = cachedWhy or "Enter your key. It binds to this HWID on first use.",
            TextWrapped = true, Font = Enum.Font.Gotham, TextSize = 12,
            TextColor3 = cachedWhy and RED or MUTED,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
        }, card)

        add("TextLabel", {
            Position = UDim2.fromOffset(22, 302),
            Size = UDim2.new(1, -186, 0, 16),
            BackgroundTransparency = 1,
            Text = "bound on first launch  ·  renewal = new key",
            Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = Color3.fromRGB(96, 128, 142),
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        -- sans cette porte, le propriétaire du hub ne peut pas fabriquer sa
        -- première clé : le générateur du menu est derrière la clé elle-même
        local genBtn = add("TextButton", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -22, 0, 296),
            Size = UDim2.fromOffset(150, 26),
            BackgroundColor3 = Color3.fromRGB(24, 52, 64),
            Text = "GENERATOR",
            Font = Enum.Font.GothamBold, TextSize = 9,
            TextColor3 = ACCENT, AutoButtonColor = false, BorderSizePixel = 0,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 7)}, genBtn)
        add("UIStroke", {Color = ACCENT, Transparency = 0.7, Thickness = 1}, genBtn)

        -- ------------------------------------------------------------------
        -- animation du panneau : la teinte respire, la bande du haut balaie,
        -- le trait de la carte suit la même teinte. Une boucle, tout sous
        -- pcall : une propriété refusée ne fige pas les autres.
        -- ------------------------------------------------------------------
        task.spawn(function()
            local t0 = os.clock()
            while screen.Parent do
                local at = os.clock() - t0
                pcall(function()
                    local h = (0.50 + 0.035 * math.sin(at * 0.7)) % 1
                    local c1 = Color3.fromHSV(h, 0.72, 0.95)
                    local c2 = Color3.fromHSV((h + 0.06) % 1, 0.62, 1)
                    cardStroke.Color = c1
                    logoStroke.Color = c2
                    stripGrad.Color = ColorSequence.new(c1, c2)
                    stripGrad.Offset = Vector2.new(math.sin(at * 0.9) * 0.35, 0)
                    submitGrad.Color = ColorSequence.new(c1, c2)
                    submitGrad.Offset = Vector2.new(math.sin(at * 1.1) * 0.3, 0)
                    keyLogoGrad.Rotation = (at * 40) % 360
                    cardGrad.Rotation = (24 + at * 5) % 360
                    shadeGrad.Rotation = (32 + at * 7) % 360
                end)
                task.wait(0.06)
            end
        end)

        local finished, busy = false, false
        local connections = {}

        local function shake()
            local base = UDim2.fromScale(0.5, 0.5)
            local steps = {{0, -9}, {0, 8}, {0, -5}, {0, 3}}
            for i, off in ipairs(steps) do
                task.delay(i * 0.05, function()
                    if card.Parent then
                        TweenService:Create(card, TweenInfo.new(0.05),
                            {Position = UDim2.new(0.5, off[2], 0.5, 0)}):Play()
                    end
                end)
            end
            task.delay(0.26, function()
                if card.Parent then
                    TweenService:Create(card, TweenInfo.new(0.12, Enum.EasingStyle.Quint),
                        {Position = base}):Play()
                end
            end)
        end

        local function unlock()
            if busy or finished then return end
            local key = normalizeKey(field.Text)
            if key == "" then
                status.Text = "Empty key."
                status.TextColor3 = RED
                shake()
                return
            end
            busy = true
            submit.Text = "CHECKING…"
            submit.BackgroundColor3 = Color3.fromRGB(30, 60, 72)
            task.spawn(function()
                local ok, exp, why = checkKey(key, HWID)
                task.wait(ok and 0.25 or 0.45)
                if finished or not screen.Parent then return end
                if ok then
                    bindKey(key)
                    saveLicense(key, exp)
                    grant(key, exp)
                    submit.Text = "ACCESS GRANTED"
                    submit.BackgroundColor3 = GREEN
                    status.Text = "Welcome. Valid for: " .. humanLeft(exp) .. "."
                    status.TextColor3 = GREEN
                    task.wait(0.55)
                    finished = true
                else
                    busy = false
                    submit.Text = "UNLOCK"
                    submit.BackgroundColor3 = ACCENT
                    status.Text = tostring(why or "Key rejected.")
                    status.TextColor3 = RED
                    fieldStroke.Transparency = 0
                    shake()
                    task.delay(1.2, function()
                        if fieldStroke.Parent then fieldStroke.Transparency = 0.55 end
                    end)
                end
            end)
        end

        -- ---- générateur embarqué dans l'écran de clé -----------------------
        -- même rôle que celui du menu, en accès direct : mot de passe maître,
        -- durée, et la clé produite est injectée puis validée sur place.
        local genPanel = add("Frame", {
            Position = UDim2.fromOffset(0, 70),
            Size = UDim2.new(1, 0, 1, -70),
            BackgroundColor3 = CARD,
            BorderSizePixel = 0,
            Visible = false,
            ZIndex = 4,
        }, card)
        add("UICorner", {CornerRadius = UDim.new(0, 16)}, genPanel)
        add("UIStroke", {Color = ACCENT, Transparency = 0.45, Thickness = 1}, genPanel)

        add("TextLabel", {
            Position = UDim2.fromOffset(22, 14),
            Size = UDim2.new(1, -44, 0, 16),
            BackgroundTransparency = 1,
            Text = "GENERATOR  ·  MASTER PASSWORD",
            Font = Enum.Font.GothamBold, TextSize = 9,
            TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 5,
        }, genPanel)

        local genPass = add("TextBox", {
            Position = UDim2.fromOffset(22, 36),
            Size = UDim2.new(1, -44, 0, 34),
            BackgroundColor3 = FIELD,
            BorderSizePixel = 0,
            Text = "",
            PlaceholderText = "••••••••",
            ClearTextOnFocus = false,
            Font = Enum.Font.Code, TextSize = 14,
            TextColor3 = ICE,
            ZIndex = 5,
        }, genPanel)
        add("UICorner", {CornerRadius = UDim.new(0, 9)}, genPass)
        add("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, genPass)

        local chipHolder = add("Frame", {
            Position = UDim2.fromOffset(22, 78),
            Size = UDim2.new(1, -44, 0, 58),
            BackgroundTransparency = 1,
            ZIndex = 5,
        }, genPanel)
        add("UIGridLayout", {
            CellSize = UDim2.new(0.25, -6, 0, 26),
            CellPadding = UDim2.new(0, 6, 0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, chipHolder)

        local genDurations = {
            {"1 H", 1 / 24}, {"1 J", 1}, {"3 J", 3}, {"7 J", 7},
            {"15 J", 15}, {"30 J", 30}, {"90 J", 90}, {"LIFETIME", 0},
        }
        local genIdx = 4
        local genChips = {}

        local function paintGen()
            for i, chip in ipairs(genChips) do
                local on = (i == genIdx)
                chip.BackgroundColor3 = on and ACCENT or FIELD
                chip.TextColor3 = on and Color3.fromRGB(5, 22, 29) or MUTED
            end
        end

        for i, spec in ipairs(genDurations) do
            local chip = add("TextButton", {
                Size = UDim2.new(0.25, -6, 0, 26),
                BackgroundColor3 = FIELD,
                Text = spec[1],
                Font = Enum.Font.GothamBold, TextSize = 9,
                TextColor3 = MUTED, AutoButtonColor = false, BorderSizePixel = 0,
                LayoutOrder = i,
                ZIndex = 5,
            }, chipHolder)
            add("UICorner", {CornerRadius = UDim.new(0, 7)}, chip)
            genChips[i] = chip
            chip.MouseButton1Click:Connect(function()
                genIdx = i
                paintGen()
            end)
        end
        paintGen()

        local genStatus = add("TextLabel", {
            Position = UDim2.fromOffset(22, 140),
            Size = UDim2.new(1, -44, 0, 28),
            BackgroundTransparency = 1,
            Text = "the generated key binds to this HWID on first unlock",
            Font = Enum.Font.Gotham, TextSize = 9,
            TextColor3 = MUTED, TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 5,
        }, genPanel)

        local genGo = add("TextButton", {
            Position = UDim2.fromOffset(22, 172),
            Size = UDim2.new(1, -44, 0, 36),
            BackgroundColor3 = ACCENT,
            Text = "GENERATE AND UNLOCK",
            Font = Enum.Font.GothamBold, TextSize = 10,
            TextColor3 = Color3.fromRGB(5, 22, 29),
            AutoButtonColor = false, BorderSizePixel = 0,
            ZIndex = 5,
        }, genPanel)
        add("UICorner", {CornerRadius = UDim.new(0, 9)}, genGo)

        local genBack = add("TextButton", {
            Position = UDim2.fromOffset(22, 216),
            Size = UDim2.new(1, -44, 0, 24),
            BackgroundTransparency = 1,
            Text = "← back",
            Font = Enum.Font.Gotham, TextSize = 10,
            TextColor3 = MUTED, AutoButtonColor = false,
            ZIndex = 5,
        }, genPanel)

        genBack.MouseButton1Click:Connect(function()
            genPanel.Visible = false
            genPass.Text = ""
        end)

        genBtn.MouseButton1Click:Connect(function()
            genPanel.Visible = not genPanel.Visible
        end)

        genGo.MouseButton1Click:Connect(function()
            local entered = (genPass.Text:gsub("%s", "")):lower()
            if entered ~= tostring(MASTER_PASS):lower() then
                genStatus.Text = "wrong master password"
                genStatus.TextColor3 = RED
                if genPass.Parent then genPass:CaptureFocus() end
                return
            end
            local made = generateKeys(genDurations[genIdx][2], 1)
            local entry = made and made[1]
            if not entry then
                genStatus.Text = "write failed: writefile missing or refused"
                genStatus.TextColor3 = RED
                return
            end
            genPanel.Visible = false
            genPass.Text = ""
            genStatus.Text = "key generated"
            genStatus.TextColor3 = GREEN
            field.Text = entry.key
            status.Text = entry.key .. "  ·  " .. humanLeft(entry.exp)
            status.TextColor3 = GREEN
            unlock()
        end)

        field.Focused:Connect(function()
            TweenService:Create(fieldStroke, TweenInfo.new(0.15), {Transparency = 0}):Play()
        end)
        field.FocusLost:Connect(function(enter)
            TweenService:Create(fieldStroke, TweenInfo.new(0.2), {Transparency = 0.55}):Play()
            if enter then unlock() end
        end)
        submit.MouseEnter:Connect(function()
            if not busy then
                TweenService:Create(submit, TweenInfo.new(0.14),
                    {Size = UDim2.new(1, -40, 0, 42)}):Play()
            end
        end)
        submit.MouseLeave:Connect(function()
            TweenService:Create(submit, TweenInfo.new(0.14),
                {Size = UDim2.new(1, -44, 0, 42)}):Play()
        end)

        connections[1] = submit.Activated:Connect(unlock)
        connections[2] = close.Activated:Connect(function() finished = true end)

        repeat task.wait(0.05) until finished or not screen.Parent
        for _, connection in ipairs(connections) do connection:Disconnect() end
        screen:Destroy()
        if not genv.ZYON_LICENSE then return end
    end

    genv.ZYON_LIC.started = true
end)()

local cloneref = cloneref or function(o) return o end
local gethui   = gethui   or function() return nil end

local Players      = cloneref(game:GetService("Players"))
local RunService   = cloneref(game:GetService("RunService"))
local UIS          = cloneref(game:GetService("UserInputService"))
local TweenService = cloneref(game:GetService("TweenService"))
local HttpService  = cloneref(game:GetService("HttpService"))
local Stats        = cloneref(game:GetService("Stats"))
local Market       = cloneref(game:GetService("MarketplaceService"))
local Teams        = cloneref(game:GetService("Teams"))
local Workspace    = workspace
local Camera       = Workspace.CurrentCamera

local LP = Players.LocalPlayer
while not LP do
    task.wait(0.2)
    LP = Players.LocalPlayer
end

local genv = getgenv and getgenv() or _G
if genv.ZYON_V3 then
    pcall(function() genv.ZYON_V3.unload() end)
end

--====================================================================
-- 1. config
--====================================================================

local CFG = {
    -- Incrémenté à chaque changement de format/défauts. Un fichier de config
    -- d'une version précédente est ignoré au chargement : sinon d'anciennes
    -- valeurs (silent = true, fov à 20, mode Hold… humanisation 0.3, lissage
    -- 0.3) écrasaient silencieusement les défauts et l'aimbot semblait ne plus
    -- fonctionner du tout. v4 = refonte de la visée (convergence, firePx).
    -- version 5 : visée auto-calibrée (canal caméra ou souris choisi en
    -- fonction de ce que le jeu respecte réellement).
    -- version 6 : cône de contact (ennemis proches), tolérance de tir 1,5 px.
    version = 6,
    combat = {
        aimbot       = true,           -- actif dès l'injection : la gâchette (clic droit/gauche) décide quand il verrouille
        mode         = "ADS",          -- ADS (viser/tirer) / Hold / Toggle / Always
        part         = "Head",         -- Head / HumanoidRootPart / Nearest
        fov          = 160,
        aimDist      = 700,            -- portée max du ciblage, 0 = illimité
        smooth       = 0.12,           -- 0.02 = snap instantané, 1.0 = lent ; 0.12 = net et rapide
        prediction   = 0.0,            -- 0 = hitscan (cas de la plupart des jeux) ; monter pour un jeu à projectiles
        humanize     = 0.0,            -- 0 = visée exacte ; >0 ajoute une dérive lente (anti-détection humaine)
        firePx       = 1.5,            -- écart écran max (pixels) pour que le tir auto parte
        teamCheck    = false,
        wallCheck    = true,           -- raycast avant de cibler : évite de viser un mur
        requireEquip = false,          -- false : la plupart des jeux n'utilisent pas de Tool
        sticky       = true,           -- garde la cible tant qu'elle reste dans le FOV élargi
        mouseAim     = "Auto",          -- Auto (recommandé) / Camera / Mouse
        silent       = false,          -- hook ViewportPointToRay / ScreenPointToRay
        autofire     = false,
        fireDelay    = 0.10,           -- délai minimal entre deux tirs auto / trigger
        trigger      = false,          -- triggerbot : tir dès que le réticule touche un ennemi
        triggerAds   = true,           -- true = seulement en visant (clic droit) hors mode Always
        fovCircle    = true,
    },
    visuals = {
        enabled      = true,
        box          = true,
        boxFill      = false,
        name         = true,
        health       = true,
        distance     = true,
        tracer       = true,
        skeleton     = false,
        chams        = false,
        headDot      = true,           -- point sur la tête : le vrai repère de visée
        losColor     = true,           -- assombrit une cible masquée par un mur
        teamCheck    = false,
        maxDist      = 2000,           -- 0 = illimité
        textSize     = 13,
        tracerFrom   = "Bottom",          -- Bottom / Center
        divisor      = 1,              -- render every Nth frame
        colorBox     = {0, 255, 170},
        colorName    = {240, 240, 240},
        colorHealth  = {0, 255, 120},
        colorTracer  = {255, 70, 120},
        colorChams   = {120, 40, 255},
    },
    movement = {
        fly          = false,
        flySpeed     = 55,
        flyMethod    = "LinearVelocity",
        speed        = false,
        speedValue   = 26,
        jump         = false,
        jumpPower    = 78,
        infJump      = true,
        noclip       = false,
    },
    misc = {
        antiAfk      = true,
        antiFling    = false,
        watermark    = true,
    },
    -- Module ferme (RPG : Grimoires Era et assimilés). Éteint par défaut :
    -- un hub chargé dans un FPS ne doit pas se mettre à farmer tout seul.
    farm = {
        enabled      = false,
        mode         = "Both",     -- Click / Remote / Both
        clickMode    = "Both",     -- Activate / Click / Both (clic = VirtualUser)
        shape        = "Humanoid",     -- objet envoyé au remote d'attaque
        range        = 250,
        interval     = 0.15,
        hitRange     = 14,             -- portée de frappe : on s'arrête là
        walk         = true,
        walkEvery    = 0.25,           -- un MoveTo toutes les X s (pas par attaque)
        tp           = false,          -- téléportation vers la cible (opt-in : fling possible)
        aim          = true,
        wallCheck    = false,
        autoSlot     = true,
        autoQuest    = false,
        questEvery   = 10,
        autoSell     = false,
        sellEvery    = 60,
        eggs         = false,          -- egg mode (Steal An Egg) : scan + prompt
        prompts      = true,           -- déclenche les ProximityPrompt à portée
        hatch        = false,          -- renvoie le prompt sur les œufs autour du joueur
    },
    collect = {
        enabled      = false,
        chest        = true,
        chestRange   = 300,
        orb          = true,
        orbRange     = 300,
        tp           = true,
        every        = 0.5,
    },
    mobEsp = {
        enabled      = false,
        range        = 400,
        textSize     = 12,
    },
    spy = {
        enabled      = false,           -- espion __namecall (page Remotes)
    },
    -- Detection automatique du jeu (section 4c). `apply` écrit le profil du
    -- jeu reconnu dans la config, une seule fois par jeu (`applied` retient
    -- lequel) : tes réglages d'aim ne sont pas écrasés à chaque lancement.
    -- `startFarm` allume en plus le farm sur un RPG : volontaire, jamais par
    -- défaut.
    detect = {
        auto         = true,
        apply        = true,
        startFarm    = false,
        applied      = "",
        chosen       = "",           -- jeu chargé à la main depuis l'écran de sélection
    },
    gui = {
        scale        = 1.00,
        floatBtn     = true,           -- bouton Z flottant quand le menu est fermé
        accent       = true,           -- dégradés animés
    },
    -- Theme vivant : l'accent du hub se règle en RGB, s'anime ou se fige, et
    -- peut entraîner la couleur des ESP. Rien n'est reconstruit à l'application :
    -- on réécrit la teinte des dégradés déjà posés.
    theme = {
        mode      = "Rainbow",     -- Rainbow / Breathing / Static
        rgb       = {52, 214, 240},    -- accent de référence (cyan de la maison)
        speed     = 1.00,              -- multiplicateur de vitesse d'animation
        sat       = 0.70,              -- saturation globale
        val       = 0.96,              -- luminosité globale
        followEsp = true,              -- les ESP prennent la teinte courante
    },
    -- Mise à jour : le hub relit sa propre source et se recharge si la build
    -- distante a changé. `url` vide = l'URL fournie par le loader (getgenv).
    update = {
        auto      = true,
        every     = 120,               -- secondes entre deux vérifications
        url       = "",
    },
    keys = {
        gui          = "RightShift",
        panic        = "End",
        aimToggle    = "Z",
        farmToggle   = "F2",
    },
}

--====================================================================
-- 1b. build & mise à jour distante
--====================================================================
-- Le marqueur ci-dessous est relu dans la source téléchargée : c'est lui qui
-- dit « nouvelle version ». Il doit rester en tête de fichier, sur une ligne.
local BUILD = {tag = "V3.8", id = "2026-11-19.1", date = "19/11/2026"}

local UPDATE = {
    state    = "idle",   -- idle / check / ok / new / err / nourl
    busy     = false,
    lastAt   = 0,
    remoteId = nil,
    remoteDate = nil,
    body     = nil,
    err      = nil,
    notified = false,
}

-- Une seule porte pour le réseau : request d'exécuteur, puis HttpGet.
local function httpGet(url)
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if type(req) == "function" then
        local ok, res = pcall(req, {Url = url, Method = "GET"})
        if ok and type(res) == "table" then
            local body = res.Body or res.body
            if type(body) == "string" and #body > 0 then return body end
        end
    end
    local genv = (type(getgenv) == "function") and getgenv() or {}
    for _, n in ipairs({"HttpGet", "httpget", "HttpGetAsync"}) do
        local fn = _G[n] or genv[n]
        if type(fn) == "function" then
            local ok, body = pcall(fn, url)
            if ok and type(body) == "string" and #body > 0 then return body end
        end
    end
    return nil
end

--====================================================================
-- 2. drawing layer (native Drawing, CoreGui fallback)
--====================================================================

local guiParent
do
    local ok = false
    local h = gethui()
    if h then guiParent = h; ok = true end
    if not ok then
        local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok2 and cg then guiParent = cg; ok = true end
    end
    if not ok then guiParent = LP:WaitForChild("PlayerGui") end
end

local RN = "hub_" .. tostring(math.random(100000, 999999))

local HAS_DRAWING = false
do
    local ok, d = pcall(function() return Drawing end)
    if ok and type(d) == "table" and type(d.new) == "function" then
        local ok2, probe = pcall(d.new, "Square")
        if ok2 and probe then
            HAS_DRAWING = true
            pcall(function() probe:Remove() end)
        end
    end
end

local Overlay
local function overlayGui()
    if Overlay and Overlay.Parent then return Overlay end
    Overlay = Instance.new("ScreenGui")
    Overlay.Name = RN .. "_ov"
    Overlay.ResetOnSpawn = false
    Overlay.IgnoreGuiInset = true
    Overlay.DisplayOrder = 5
    Overlay.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    Overlay.Parent = guiParent
    return Overlay
end

local Draw = {}
Draw.__index = Draw

-- Plafond global de formes. Les exécuteurs plantent quand Drawing dépasse
-- leur budget interne (souvent ~1000 objets) et le repli Frame devient
-- injouable bien avant. Au-delà du plafond les formes suivantes sont des
-- fantômes inertes : le code appelant continue de « dessiner » dans le vide
-- au lieu de faire tomber le client.
Draw.live = 0
Draw.cap  = 640

function Draw.new(kind)
    local self = setmetatable({kind = kind}, Draw)
    if Draw.live >= Draw.cap then
        self.ghost = true
        return self
    end
    if HAS_DRAWING then
        local ok, obj = pcall(Drawing.new, kind)
        if ok and obj then
            self.native = obj
            obj.Visible = false
            Draw.live = Draw.live + 1
            return self
        end
    end
    self:fallback()
    Draw.live = Draw.live + 1
    return self
end

function Draw:fallback()
    local o = overlayGui()
    local obj

    if self.kind == "Square" or self.kind == "Circle" then
        obj = Instance.new("Frame")
        obj.BorderSizePixel = 0
        obj.BackgroundColor3 = Color3.new(1, 1, 1)
        obj.BackgroundTransparency = 1
        obj.Visible = false
        local s = Instance.new("UIStroke")
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Color = Color3.new(1, 1, 1)
        s.Thickness = 1
        s.Parent = obj
        self.stroke = s
        if self.kind == "Circle" then
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(1, 0)
            c.Parent = obj
        end
        obj.Parent = o
    elseif self.kind == "Line" then
        obj = Instance.new("Frame")
        obj.BorderSizePixel = 0
        obj.BackgroundColor3 = Color3.new(1, 1, 1)
        obj.Visible = false
        obj.AnchorPoint = Vector2.new(0, 0.5)
        obj.Parent = o
    elseif self.kind == "Text" then
        obj = Instance.new("TextLabel")
        obj.BackgroundTransparency = 1
        obj.Font = Enum.Font.GothamMedium
        obj.TextSize = 13
        obj.Text = ""
        obj.TextColor3 = Color3.new(1, 1, 1)
        obj.TextStrokeTransparency = 1
        obj.Visible = false
        obj.Size = UDim2.fromOffset(180, 18)
        obj.TextXAlignment = Enum.TextXAlignment.Left
        obj.Parent = o
    else
        obj = Instance.new("Frame")
        obj.BackgroundTransparency = 1
        obj.Visible = false
        obj.Parent = o
    end

    self.obj = obj
    self.px, self.py = 0, 0
    self.w, self.h = 0, 0
    self.tx, self.ty = 0, 0
    self.r = 0
    self.center = false
    self.filled = false
    self.alpha = 0
    self.color = Color3.new(1, 1, 1)
end

function Draw:layout()
    if self.native or not self.obj then return end
    if self.kind == "Text" then
        if self.center then
            self.obj.AnchorPoint = Vector2.new(0.5, 0)
            self.obj.Position = UDim2.fromOffset(self.px, self.py)
        else
            self.obj.AnchorPoint = Vector2.new(0, 0)
            self.obj.Position = UDim2.fromOffset(self.px, self.py)
        end
    elseif self.kind == "Circle" then
        local r = self.r
        self.obj.AnchorPoint = Vector2.zero
        self.obj.Position = UDim2.fromOffset(self.px - r, self.py - r)
        self.obj.Size = UDim2.fromOffset(r * 2, r * 2)
    elseif self.kind == "Line" then
        local dx, dy = self.tx - self.px, self.ty - self.py
        local len = math.sqrt(dx * dx + dy * dy)
        local ang = math.deg(math.atan2(dy, dx))
        self.obj.Position = UDim2.fromOffset(self.px, self.py)
        self.obj.Size = UDim2.fromOffset(len, math.max(self.thickness or 1, 1))
        self.obj.Rotation = ang
    else
        self.obj.AnchorPoint = Vector2.zero
        self.obj.Position = UDim2.fromOffset(self.px, self.py)
        self.obj.Size = UDim2.fromOffset(self.w, self.h)
    end
end

function Draw:set(t)
    if self.ghost then return end
    if self.native then
        for k, v in pairs(t) do
            local ok = pcall(function() self.native[k] = v end)
            if not ok and k == "Size" and self.kind == "Text" then
                pcall(function() self.native.Size = v end)
            end
        end
        return
    end

    for k, v in pairs(t) do
        if k == "Position" then
            self.px, self.py = v.X, v.Y
            self:layout()
        elseif k == "From" then
            self.px, self.py = v.X, v.Y
            self:layout()
        elseif k == "To" then
            self.tx, self.ty = v.X, v.Y
            self:layout()
        elseif k == "Size" then
            if self.kind == "Text" then
                self.obj.TextSize = v
            else
                self.w, self.h = v.X, v.Y
                self:layout()
            end
        elseif k == "Color" then
            self.color = v
            if self.kind == "Text" then
                self.obj.TextColor3 = v
            elseif self.kind == "Line" then
                self.obj.BackgroundColor3 = v
            else
                self.obj.BackgroundColor3 = v
                if self.stroke then self.stroke.Color = v end
            end
        elseif k == "Thickness" then
            self.thickness = v
            if self.stroke then self.stroke.Thickness = v end
            if self.kind == "Line" then self:layout() end
        elseif k == "Transparency" then
            self.alpha = v
            if self.kind == "Text" then
                self.obj.TextTransparency = v
            elseif self.kind == "Line" then
                self.obj.BackgroundTransparency = v
            elseif self.stroke then
                self.stroke.Transparency = v
            end
        elseif k == "Text" then
            self.obj.Text = tostring(v)
        elseif k == "Center" then
            self.center = v
            self.obj.TextXAlignment = v and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
            self:layout()
        elseif k == "Outline" then
            self.obj.TextStrokeTransparency = v and 0.45 or 1
        elseif k == "Filled" then
            self.filled = v
            if self.kind ~= "Text" and self.kind ~= "Line" then
                self.obj.BackgroundTransparency = v and 0 or 1
            end
        elseif k == "Radius" then
            self.r = v
            self:layout()
        elseif k == "Visible" then
            self.obj.Visible = v and true or false
        end
    end
end

function Draw:remove()
    if self.removed then return end
    self.removed = true
    if self.native then
        pcall(function() self.native:Remove() end)
    elseif self.obj then
        pcall(function() self.obj:Destroy() end)
    end
    if not self.ghost then
        Draw.live = math.max(0, Draw.live - 1)
    end
    self.obj = nil
    self.native = nil
end

--====================================================================
-- 3. ui toolkit
--====================================================================

local C = {
    bg      = Color3.fromRGB(6, 13, 18),
    panel   = Color3.fromRGB(11, 23, 30),
    panel2  = Color3.fromRGB(16, 33, 42),
    panel3  = Color3.fromRGB(23, 47, 60),
    line    = Color3.fromRGB(44, 80, 96),
    purple  = Color3.fromRGB(52, 214, 240),
    violet  = Color3.fromRGB(26, 124, 152),
    cyan    = Color3.fromRGB(132, 246, 255),
    ice     = Color3.fromRGB(214, 252, 255),
    white   = Color3.fromRGB(240, 253, 255),
    muted   = Color3.fromRGB(138, 170, 186),
    green   = Color3.fromRGB(86, 226, 190),
    amber   = Color3.fromRGB(255, 198, 92),
    red     = Color3.fromRGB(255, 106, 128),
}

--====================================================================
-- 2b. famille typographique
--====================================================================
-- Une seule famille pour tout le menu, résolue une fois au démarrage avec
-- repli en cascade : BuilderSans (la police d'interface Roblox, la plus
-- propre) -> Montserrat -> Gotham. Le remap est applied dans make(), donc
-- les ~120 appels Enum.Font.* écrits plus bas n'ont pas à être touchés.
local FONT = (function()
    local function pick(names, fallback)
        for _, n in ipairs(names) do
            local ok, f = pcall(function() return Enum.Font[n] end)
            if ok and f then return f end
        end
        return fallback
    end
    local t = {
        regular  = pick({"BuilderSans", "Montserrat", "Gotham"}, Enum.Font.Gotham),
        medium   = pick({"BuilderSansMedium", "MontserratMedium", "GothamMedium"}, Enum.Font.GothamMedium),
        semibold = pick({"MontserratSemiBold", "BuilderSansBold", "GothamSemibold"}, Enum.Font.GothamSemibold),
        bold     = pick({"BuilderSansBold", "MontserratBold", "GothamBold"}, Enum.Font.GothamBold),
        black    = pick({"BuilderSansExtraBold", "MontserratBlack", "GothamBlack"}, Enum.Font.GothamBlack),
        mono     = pick({"RobotoMono", "Code"}, Enum.Font.Code),
    }
    t.name = (t.regular and tostring(t.regular)) or "Gotham"
    t.remap = {
        [Enum.Font.Gotham]         = t.regular,
        [Enum.Font.GothamMedium]   = t.medium,
        [Enum.Font.GothamSemibold] = t.semibold,
        [Enum.Font.GothamBold]     = t.bold,
        [Enum.Font.GothamBlack]    = t.black,
        [Enum.Font.Code]           = t.mono,
    }
    return t
end)()

-- Chaque propriété est posée seule : une propriété refusée par le build du
-- jeu ne doit pas couper la construction du menu à mi-chemin (interface à
-- moitié montée, plus rien qui répond).
local function make(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do
        if k == "Font" and typeof(v) == "EnumItem" then
            v = FONT.remap[v] or v
        end
        pcall(function() obj[k] = v end)
    end
    pcall(function() obj.Parent = parent end)
    return obj
end

local function round(parent, px)
    return make("UICorner", {CornerRadius = UDim.new(0, px or 10)}, parent)
end

local function outline(parent, color, thickness, transparency)
    return make("UIStroke", {
        Color = color or C.purple,
        Thickness = thickness or 1,
        Transparency = transparency or 0.35
    }, parent)
end

local function tween(obj, duration, props, style, dir)
    local t = TweenService:Create(obj,
        TweenInfo.new(duration or 0.2, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local gui = make("ScreenGui", {
    Name = RN,
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)

local main = make("Frame", {
    Name = "Window",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(880, 600),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, gui)
round(main, 18)
outline(main, C.purple, 1.5, 0.14)
-- échelle du menu : (CFG.gui.scale) appliede sans reconstruire l'UI
local guiScale = make("UIScale", {Scale = 1}, main)

local function applyGuiScale(v)
    local camera = Workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
    local fit = math.max(0.1, math.min((viewport.X - 24) / 880, (viewport.Y - 24) / 600))
    guiScale.Scale = math.min(math.clamp(tonumber(v) or 1, 0.7, 1.6), fit)
end

-- affecté après la création du bouton flottant (plus bas)
local applyFloat
-- état de l'interface : visible + références des dégradés animés. Déclaré ici
-- pour que l'en-tête et la barre latérale puissent y accrocher leur voile.
local guiState = {visible = true, pulse = 0, alive = true}

-- ------------------------------------------------------------------
-- palette vivante : la teinte des accents dérive en temps réel.
-- Aucune Frame en plus, aucune particule : on ne réécrit que la propriété
-- Color des dégradés déjà en place, ~18 fois par seconde. Un dégradé qui
-- respire coûte deux ColorSequence par mise à jour, pas une instance.
-- ------------------------------------------------------------------
guiState.hueBase = 0.52     -- cyan de la maison (piloté par CFG.theme)
guiState.hueSpan = 0.045    -- amplitude de l'oscillation (≈ 16°)
guiState.animGrads = {}
guiState.accent = {}        -- objets non-dégradés teintés en direct (fond, contour)
guiState.theme = CFG.theme

local function hsvColor(h, s, v)
    return Color3.fromHSV((h % 1 + 1) % 1, math.clamp(s, 0, 1), math.clamp(v, 0, 1))
end

-- opts : phase (décalage), spread (écart de teinte entre les deux bornes),
--        sat, val, speed, kind ("grad" par défaut, "stroke" pour un UIStroke)
guiState.animGrad = function(grad, opts)
    if not grad then return nil end
    opts = opts or {}
    local entry = {
        grad   = grad,
        kind   = opts.kind or "grad",
        phase  = opts.phase or 0,
        spread = opts.spread or 0.09,
        sat    = opts.sat or 0.70,
        val    = opts.val or 0.96,
        speed  = opts.speed or 0.35,
    }
    table.insert(guiState.animGrads, entry)
    return entry
end

-- Même chose pour un objet qui n'a pas de dégradé : une Frame, un UIStroke,
-- une barre. Une propriété, une couleur, zéro allocation.
guiState.addAccent = function(obj, prop, opts)
    if not obj then return nil end
    opts = opts or {}
    local entry = {
        obj   = obj,
        prop  = prop or "BackgroundColor3",
        phase = opts.phase or 0,
        speed = opts.speed or 0.4,
        sat   = opts.sat or 0.75,
        val   = opts.val or 0.95,
    }
    table.insert(guiState.accent, entry)
    return entry
end

guiState.paintAnim = function(now)
    local t = CFG.theme
    local sp = t and t.speed or 1
    local satMul = (t and t.sat or 0.70) / 0.70
    local valMul = (t and t.val or 0.96) / 0.96
    local base = guiState.hueBase
    local span = guiState.hueSpan

    local list = guiState.animGrads
    for i = 1, #list do
        local e = list[i]
        local obj = e.grad
        if obj then
            local wob = math.sin(now * e.speed * sp + e.phase)
            local h1 = base + span * wob
            local h2 = h1 + e.spread * math.cos(now * e.speed * 0.7 * sp + e.phase)
            local s1 = math.clamp(e.sat * satMul, 0, 1)
            local v1 = math.clamp(e.val * valMul, 0, 1)
            if e.kind == "stroke" then
                obj.Color = hsvColor(h1, s1, v1)
            else
                obj.Color = ColorSequence.new(
                    hsvColor(h1, s1, v1),
                    hsvColor(h2, s1 * 0.85, math.min(1, v1 + 0.04)))
            end
        end
    end

    local acc = guiState.accent
    for i = 1, #acc do
        local e = acc[i]
        local obj = e.obj
        if obj and obj.Parent then
            local h1 = base + span * math.sin(now * e.speed * sp + e.phase)
            obj[e.prop] = hsvColor(h1,
                math.clamp(e.sat * satMul, 0, 1),
                math.clamp(e.val * valMul, 0, 1))
        end
    end

    -- les ESP suivent la teinte courante : colOf() relit ce triplet chaque
    -- frame, donc écrire trois nombres suffit à faire vivre les boîtes.
    if CFG.theme.followEsp and type(CFG.visuals.colorBox) == "table" then
        local c = hsvColor(base + span * math.sin(now * 0.42 * sp), 0.85, 1.00)
        local cb = CFG.visuals.colorBox
        cb[1] = math.floor(c.R * 255 + 0.5)
        cb[2] = math.floor(c.G * 255 + 0.5)
        cb[3] = math.floor(c.B * 255 + 0.5)
    end
end

-- Applique le thème : teinte de base, amplitude, palette statique et couleur
-- des ESP. Appelée au chargement, à chaque mouvement de slider et au reset.
guiState.applyTheme = function()
    local t = CFG.theme
    local rgb = t.rgb or {52, 214, 240}
    local r = math.clamp(tonumber(rgb[1]) or 52, 0, 255)
    local g = math.clamp(tonumber(rgb[2]) or 214, 0, 255)
    local b = math.clamp(tonumber(rgb[3]) or 240, 0, 255)
    local col = Color3.fromRGB(r, g, b)
    local h, s, v = col:ToHSV()

    guiState.hueBase = h
    if t.mode == "Static" then
        guiState.hueSpan = 0
    elseif t.mode == "Breathing" then
        guiState.hueSpan = 0.014
    else
        guiState.hueSpan = 0.05
    end

    -- la palette sert aux widgets reconstruits et aux repaints d'état
    C.purple = col
    C.cyan   = hsvColor(h - 0.015, math.clamp(s * 0.55, 0, 1), 1)
    C.violet = hsvColor(h + 0.035, math.clamp(s * 1.05, 0, 1), math.clamp(v * 0.62, 0, 1))
    C.ice    = hsvColor(h - 0.02, math.clamp(s * 0.28, 0, 1), 1)

    if t.followEsp and CFG.visuals.colorBox then
        CFG.visuals.colorBox[1] = r
        CFG.visuals.colorBox[2] = g
        CFG.visuals.colorBox[3] = b
    end
end

guiState.applyTheme()

--====================================================================
-- 1c. vérificateur de version
--====================================================================
UPDATE.endpoint = function()
    local u = CFG.update.url
    if type(u) == "string" and #u > 5 then return u end
    local ok, g = pcall(function() return getgenv() end)
    if ok and type(g) == "table" and type(g.ZYON_URL) == "string" and #g.ZYON_URL > 5 then
        return g.ZYON_URL
    end
    return nil
end

UPDATE.paint = function()
    local st = UPDATE.state
    local tone, text = C.muted, "never checked"
    if st == "ok" then
        tone, text = C.green, "up to date  ·  remote build " .. tostring(UPDATE.remoteDate or UPDATE.remoteId or "?")
    elseif st == "new" then
        tone, text = C.amber, "MAJ " .. tostring(UPDATE.remoteId or "?") .. " du " .. tostring(UPDATE.remoteDate or "?") .. " disponible"
    elseif st == "check" then
        tone, text = C.cyan, "checking the source..."
    elseif st == "err" then
        tone, text = C.red, "source unreachable  ·  " .. tostring(UPDATE.err or "network")
    elseif st == "nourl" then
        tone, text = C.muted, "Missing URL: start the hub through the remote loader"
    end
    if UPDATE.lastAt > 0 then
        text = text .. "  ·  " .. os.date("%H:%M:%S", UPDATE.lastAt)
    end
    if guiState.updSub and guiState.updSub.Parent then
        guiState.updSub.Text = text
        guiState.updSub.TextColor3 = tone
    end
    if guiState.buildLbl and guiState.buildLbl.Parent then
        guiState.buildLbl.Text = string.format("AIMBOT · FARM · BLOX FRUITS  ·  %s  ·  BUILD %s%s",
            BUILD.tag, BUILD.date, (st == "new") and "  ·  UPDATE READY" or "")
        guiState.buildLbl.TextColor3 = (st == "new") and C.amber or C.cyan
    end
end

UPDATE.check = function(silent)
    local url = UPDATE.endpoint()
    if not url then
        UPDATE.state = "nourl"
        UPDATE.paint()
        return UPDATE.state
    end
    if UPDATE.busy then return UPDATE.state end
    UPDATE.busy = true
    UPDATE.state = "check"
    if not silent then UPDATE.paint() end

    task.spawn(function()
        local body = httpGet(url .. "?v=" .. tostring(os.time()))
        UPDATE.busy = false
        UPDATE.lastAt = os.time()
        if not body or #body < 1000 then
            UPDATE.state = "err"
            UPDATE.err = "no response"
            UPDATE.paint()
            return
        end
        local rid, rdate = string.match(body, "ZYON%-BUILD:%s*([%w%.%-]+)%s*|%s*([%d/]+)")
        UPDATE.body = body
        UPDATE.remoteId, UPDATE.remoteDate = rid, rdate
        if rid and rid ~= BUILD.id then
            UPDATE.state = "new"
            if not UPDATE.notified then
                UPDATE.notified = true
                pcall(guiState.notify, "New version " .. tostring(rid) .. " (" .. tostring(rdate or "?") .. ") · page Config", "warn")
            end
        else
            UPDATE.state = "ok"
        end
        UPDATE.paint()
    end)
    return UPDATE.state
end
-- dégradé de fond animé lentement : la coque ne reste jamais parfaitement figée
local bgGrad = make("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 34, 44)),
        ColorSequenceKeypoint.new(0.55, C.bg),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(6, 24, 32)),
    }),
    Rotation = 25,
}, main)

-- Notifications : pile en bas à droite, au-dessus du contenu. Les actions qui
-- n'ont pas de retour visuel (copie, sauvegarde, licence) passent par là.
local toastHolder = make("Frame", {
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -16, 1, -14),
    Size = UDim2.fromOffset(300, 240),
    BackgroundTransparency = 1,
    ZIndex = 40,
}, main)
make("UIListLayout", {
    Padding = UDim.new(0, 8),
    SortOrder = Enum.SortOrder.LayoutOrder,
    VerticalAlignment = Enum.VerticalAlignment.Bottom,
    HorizontalAlignment = Enum.HorizontalAlignment.Right,
}, toastHolder)
guiState.toasts = {}
guiState.toastOrder = 0

guiState.notify = function(text, kind)
    local tone = C.purple
    if kind == "ok" then tone = C.green
    elseif kind == "err" then tone = C.red
    elseif kind == "warn" then tone = C.amber end

    guiState.toastOrder = guiState.toastOrder + 1
    local holder = make("Frame", {
        LayoutOrder = guiState.toastOrder,
        Size = UDim2.fromOffset(280, 42),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 40,
    }, toastHolder)
    round(holder, 10)
    local stroke = outline(holder, tone, 1, 1)
    local bar = make("Frame", {
        Position = UDim2.fromOffset(0, 8),
        Size = UDim2.fromOffset(3, 26),
        BackgroundColor3 = tone,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 41,
    }, holder)
    round(bar, 3)
    local label = make("TextLabel", {
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -24, 1, 0),
        BackgroundTransparency = 1,
        Text = tostring(text),
        TextColor3 = C.white,
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextTransparency = 1,
        ZIndex = 41,
    }, holder)

    -- entrée : pousse depuis la droite, fond et texte montent ensemble
    holder.Position = UDim2.fromOffset(0, 0)
    tween(holder, 0.22, {BackgroundTransparency = 0.06}, Enum.EasingStyle.Quint)
    tween(stroke, 0.22, {Transparency = 0.45}, Enum.EasingStyle.Quint)
    tween(bar, 0.22, {BackgroundTransparency = 0}, Enum.EasingStyle.Quint)
    tween(label, 0.22, {TextTransparency = 0}, Enum.EasingStyle.Quint)

    table.insert(guiState.toasts, holder)
    -- trois messages empilés au maximum : au-delà on retire le plus ancien
    while #guiState.toasts > 3 do
        local old = table.remove(guiState.toasts, 1)
        pcall(function() old:Destroy() end)
    end

    task.delay(3.2, function()
        if not holder.Parent then return end
        tween(holder, 0.28, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad)
        tween(stroke, 0.24, {Transparency = 1}, Enum.EasingStyle.Quad)
        tween(bar, 0.24, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad)
        tween(label, 0.24, {TextTransparency = 1}, Enum.EasingStyle.Quad)
        task.delay(0.30, function()
            for i = #guiState.toasts, 1, -1 do
                if guiState.toasts[i] == holder then
                    table.remove(guiState.toasts, i)
                end
            end
            pcall(function() holder:Destroy() end)
        end)
    end)
end

-- entrée de fenêtre : la coque pousse du centre, pas d'apparition sèche
main.Size = UDim2.fromOffset(828, 567)
tween(main, 0.34, {Size = UDim2.fromOffset(880, 600)}, Enum.EasingStyle.Quint)

local header = make("Frame", {
    Size = UDim2.new(1, 0, 0, 72),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, main)
-- Le voile cyan vit DANS ce dégradé : bande claire qui balaie l'en-tête par
-- décalage d'offset. Pas de Frame par-dessus, donc rien qui recouvre les
-- boutons ni rien qui puisse intercepter un clic.
guiState.headerGrad = make("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(9, 62, 78)),
        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(12, 38, 48)),
        ColorSequenceKeypoint.new(0.7, C.panel),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 54, 68)),
    }),
    Rotation = 0,
    Offset = Vector2.new(0, 0),
}, header)
-- filet d'accent sous l'en-tête : sépare la barre du contenu
local headerLine = make("Frame", {
    Position = UDim2.new(0, 0, 1, -1),
    Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = C.purple,
    BackgroundTransparency = 0.45,
    BorderSizePixel = 0,
}, header)
make("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, C.violet),
        ColorSequenceKeypoint.new(0.5, C.ice),
        ColorSequenceKeypoint.new(1, C.purple),
    }),
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.1),
        NumberSequenceKeypoint.new(0.5, 0.35),
        NumberSequenceKeypoint.new(1, 0.75),
    }),
}, headerLine)

-- filet d'accent : même palette vivante que le reste des accents
guiState.headerLineGrad = headerLine:FindFirstChildOfClass("UIGradient")
guiState.animGrad(guiState.headerLineGrad, {speed = 0.22, spread = 0.10, sat = 0.72, val = 0.98})

local logo = make("Frame", {
    Position = UDim2.fromOffset(19, 14),
    Size = UDim2.fromOffset(44, 44),
    BackgroundColor3 = C.purple,
    BorderSizePixel = 0,
}, header)
round(logo, 13)
local logoStroke = outline(logo, C.ice, 1.2, 0.45)
local logoGrad = make("UIGradient", {Color = ColorSequence.new(C.violet, C.ice), Rotation = 45}, logo)
guiState.animGrad(logoGrad, {speed = 0.55, spread = 0.13, sat = 0.62, val = 0.98})
guiState.animGrad(logoStroke, {kind = "stroke", speed = 0.9, sat = 0.5, val = 0.95})
make("TextLabel", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Text = "Z",
    TextColor3 = C.white,
    Font = Enum.Font.GothamBlack,
    TextSize = 27,
}, logo)

do
    local title = make("TextLabel", {
        Position = UDim2.fromOffset(75, 13),
        Size = UDim2.fromOffset(240, 27),
        BackgroundTransparency = 1,
        Text = "ZYON HUB",
        TextColor3 = C.ice,
        Font = Enum.Font.GothamBlack,
        TextSize = 21,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, header)
    -- le titre porte le même cyan animé que le voile : dégradé qui tourne
    guiState.title = make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.white),
            ColorSequenceKeypoint.new(0.5, C.ice),
            ColorSequenceKeypoint.new(1, C.purple),
        }),
        Rotation = 0,
    }, title)
end

-- le titre suit le thème courant comme le voile
guiState.animGrad(guiState.title, {speed = 0.30, spread = 0.07, sat = 0.55, val = 1.00, phase = 0.4})

do
    local pro = make("TextLabel", {
        Position = UDim2.fromOffset(198, 21),
        Size = UDim2.fromOffset(40, 15),
        BackgroundColor3 = C.purple,
        Text = "PRO",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBlack,
        TextSize = 9,
        BorderSizePixel = 0,
    }, header)
    round(pro, 7)
    make("UIGradient", {Color = ColorSequence.new(C.ice, C.purple), Rotation = 20}, pro)
    outline(pro, C.ice, 1, 0.75)
end

guiState.buildLbl = make("TextLabel", {
    Position = UDim2.fromOffset(76, 39),
    Size = UDim2.fromOffset(360, 17),
    BackgroundTransparency = 1,
    Text = string.format("AIMBOT · FARM · BLOX FRUITS  ·  %s  ·  BUILD %s", BUILD.tag, BUILD.date),
    TextColor3 = C.cyan,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local headerStatus = make("TextLabel", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -118, 0.5, 0),
    Size = UDim2.fromOffset(150, 27),
    BackgroundColor3 = Color3.fromRGB(24, 52, 45),
    Text = "●  READY",
    TextColor3 = C.green,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
}, header)
round(headerStatus, 20)

-- pastille farm : visible en permanence, même menu fermé sur une autre page
local farmBadge = make("TextLabel", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -386, 0.5, 0),
    Size = UDim2.fromOffset(112, 27),
    BackgroundColor3 = Color3.fromRGB(18, 36, 45),
    Text = "FARM  ·  OFF",
    TextColor3 = C.muted,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
}, header)
round(farmBadge, 20)
outline(farmBadge, C.line, 1, 0.5)

-- pastille détection : jeu reconnu par la section 4c, mise à jour par onDetect
local gameBadge = make("TextLabel", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -276, 0.5, 0),
    Size = UDim2.fromOffset(106, 27),
    BackgroundColor3 = Color3.fromRGB(18, 36, 45),
    Text = "●  DETECTING…",
    TextColor3 = C.muted,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    TextTruncate = Enum.TextTruncate.AtEnd,
}, header)
round(gameBadge, 20)
outline(gameBadge, C.line, 1, 0.5)

local minimize = make("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -57, 0.5, 0),
    Size = UDim2.fromOffset(31, 31),
    BackgroundColor3 = C.panel3,
    Text = "—",
    TextColor3 = C.white,
    Font = Enum.Font.GothamBold,
    TextSize = 17,
    AutoButtonColor = false,
    BorderSizePixel = 0,
}, header)
round(minimize, 9)

local closeBtn = make("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -16, 0.5, 0),
    Size = UDim2.fromOffset(31, 31),
    BackgroundColor3 = Color3.fromRGB(75, 35, 57),
    Text = "×",
    TextColor3 = C.white,
    Font = Enum.Font.GothamBold,
    TextSize = 21,
    AutoButtonColor = false,
    BorderSizePixel = 0,
}, header)
round(closeBtn, 9)

local sidebar = make("Frame", {
    Position = UDim2.fromOffset(14, 86),
    Size = UDim2.new(0, 176, 1, -101),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, main)
round(sidebar, 14)
outline(sidebar, C.line, 1, 0.7)
-- même principe en colonne : la bande cyan respire dans le dégradé de la barre
guiState.sideGrad = make("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 58, 74)),
        ColorSequenceKeypoint.new(0.3, C.panel2),
        ColorSequenceKeypoint.new(0.65, C.panel),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 20, 26)),
    }),
    Rotation = 90,
    Offset = Vector2.new(0, -1),
}, sidebar)

make("TextLabel", {
    Position = UDim2.fromOffset(14, 12),
    Size = UDim2.new(1, -25, 0, 18),
    BackgroundTransparency = 1,
    Text = "MAIN MENU",
    TextColor3 = C.muted,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sidebar)
make("Frame", {
    Position = UDim2.fromOffset(14, 29),
    Size = UDim2.new(1, -28, 0, 1),
    BackgroundColor3 = C.line,
    BackgroundTransparency = 0.55,
    BorderSizePixel = 0,
}, sidebar)

local navHolder = make("ScrollingFrame", {
    Position = UDim2.fromOffset(8, 34),
    Size = UDim2.new(1, -16, 1, -140),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 2,
    ScrollBarImageColor3 = C.purple,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ScrollingDirection = Enum.ScrollingDirection.Y,
}, sidebar)
local navLayout = make("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder}, navHolder)
navLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    navHolder.CanvasSize = UDim2.new(0, 0, 0, navLayout.AbsoluteContentSize.Y + 6)
end)

local sideBottom = make("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 9, 1, -10),
    Size = UDim2.new(1, -18, 0, 92),
    BackgroundColor3 = C.panel2,
}, sidebar)
round(sideBottom, 10)
make("TextLabel", {
    Position = UDim2.fromOffset(10, 8),
    Size = UDim2.new(1, -18, 0, 17),
    BackgroundTransparency = 1,
    Text = "LOCAL SESSION",
    TextColor3 = C.muted,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sideBottom)
make("TextLabel", {
    Position = UDim2.fromOffset(10, 27),
    Size = UDim2.new(1, -18, 0, 18),
    BackgroundTransparency = 1,
    Text = LP.Name,
    TextColor3 = C.white,
    Font = Enum.Font.GothamSemibold,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sideBottom)
local rendererLabel = make("TextLabel", {
    Position = UDim2.fromOffset(10, 46),
    Size = UDim2.new(1, -18, 0, 16),
    BackgroundTransparency = 1,
    Text = HAS_DRAWING and "drawing: native" or "drawing: fallback",
    TextColor3 = HAS_DRAWING and C.green or C.red,
    Font = Enum.Font.Gotham,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sideBottom)

-- état ferme / espion, lu par la boucle principale
local sideFarmLbl = make("TextLabel", {
    Position = UDim2.fromOffset(10, 64),
    Size = UDim2.new(1, -18, 0, 16),
    BackgroundTransparency = 1,
    Text = "farm: off  ·  spy: off",
    TextColor3 = C.muted,
    Font = Enum.Font.Code,
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sideBottom)

local content = make("Frame", {
    Position = UDim2.fromOffset(204, 86),
    Size = UDim2.new(1, -218, 1, -101),
    BackgroundTransparency = 1,
    -- la page glisse depuis la droite : on la garde dans son cadre
    ClipsDescendants = true,
}, main)

-- barre de balayage : traversée d'accent à chaque changement de page
guiState.sweep = make("Frame", {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(1, 0, 0, 2),
    BackgroundColor3 = C.purple,
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ZIndex = 3,
}, content)
make("UIGradient", {Color = ColorSequence.new(C.violet, C.cyan, C.ice), Rotation = 0}, guiState.sweep)

local pages, navButtons = {}, {}
local activePage
local pageOrder = {}
local openPage                  -- assigné section 10, appelé par l'écran de sélection

local function newPage(name)
    local page = make("ScrollingFrame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.purple,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        Visible = false,
        ClipsDescendants = true,
    }, content)
    local layout = make("UIListLayout", {
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, page)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 16)
    end)
    pages[name] = page
    pageOrder[page] = 0
    return page
end

local function heading(page, title, subtitle)
    pageOrder[page] = pageOrder[page] + 1
    local box = make("Frame", {
        Size = UDim2.new(1, -8, 0, 60),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[page],
    }, page)

    -- barre d'accent verticale : repère de lecture, un dégradé par page
    local accent = make("Frame", {
        Position = UDim2.fromOffset(0, 6),
        Size = UDim2.fromOffset(3, 34),
        BackgroundColor3 = C.purple,
        BorderSizePixel = 0,
    }, box)
    round(accent, 4)
    make("UIGradient", {
        Color = ColorSequence.new(C.violet, C.ice),
        Rotation = 90,
    }, accent)

    make("TextLabel", {
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -20, 0, 32),
        BackgroundTransparency = 1,
        Text = string.upper(title),
        TextColor3 = C.white,
        Font = Enum.Font.GothamBlack,
        TextSize = 22,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, box)
    make("TextLabel", {
        Position = UDim2.fromOffset(14, 32),
        Size = UDim2.new(1, -20, 0, 20),
        BackgroundTransparency = 1,
        Text = subtitle,
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, box)
    return box
end

local function row(page, title, desc, height)
    pageOrder[page] = pageOrder[page] + 1
    local f = make("Frame", {
        Size = UDim2.new(1, -8, 0, height or 66),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[page],
    }, page)
    round(f, 12)
    local stroke = outline(f, C.line, 1, 0.78)
    local grad = make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(14, 36, 46)),
            ColorSequenceKeypoint.new(0.55, C.panel),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 19, 25)),
        }),
        Rotation = 12,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.35),
            NumberSequenceKeypoint.new(1, 0.75),
        }),
    }, f)
    -- liseré gauche : s'allume quand la ligne est survolée
    local edge = make("Frame", {
        Position = UDim2.fromOffset(0, 10),
        Size = UDim2.new(0, 2, 1, -20),
        BackgroundColor3 = C.purple,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
    }, f)
    round(edge, 2)
    make("TextLabel", {
        Position = UDim2.fromOffset(14, 10),
        Size = UDim2.new(1, -130, 0, 17),
        BackgroundTransparency = 1,
        Text = title,
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, f)
    local descLbl = nil
    if desc then
        descLbl = make("TextLabel", {
            Position = UDim2.fromOffset(14, 28),
            Size = UDim2.new(1, -140, 0, 15),
            BackgroundTransparency = 1,
            Text = desc,
            TextColor3 = C.muted,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, f)
    end

    -- survol : la ligne s'allume légèrement, le menu respire
    f.MouseEnter:Connect(function()
        tween(f, 0.14, {BackgroundColor3 = C.panel2})
        tween(grad, 0.14, {Transparency = NumberSequence.new(0.05)})
        tween(edge, 0.14, {BackgroundTransparency = 0.15})
        tween(stroke, 0.14, {Transparency = 0.42, Color = C.purple})
        if descLbl then tween(descLbl, 0.14, {TextColor3 = Color3.fromRGB(190, 184, 214)}) end
    end)
    f.MouseLeave:Connect(function()
        tween(f, 0.18, {BackgroundColor3 = C.panel})
        tween(grad, 0.18, {Transparency = NumberSequence.new(0.55)})
        tween(edge, 0.18, {BackgroundTransparency = 0.86})
        tween(stroke, 0.18, {Transparency = 0.78, Color = C.line})
        if descLbl then tween(descLbl, 0.18, {TextColor3 = C.muted}) end
    end)

    return f, descLbl
end

local toggleGui

-- Un preset écrit directement dans CFG : sans ce registre l'UI garde
-- l'ancienne valeur affichée et on croit que rien n'a été applied.
local widgetRefresh = setmetatable({}, {__mode = "k"})

-- A single (table, key) pair can carry several widgets: the global page and the
-- dedicated per-game page both mirror CFG.combat.aimbot. Keep a list per key so
-- every copy re-syncs instead of the last registered widget winning.
local function registerRefresh(tbl, key, fn)
    local bucket = widgetRefresh[tbl]
    if not bucket then bucket = {}; widgetRefresh[tbl] = bucket end
    local list = bucket[key]
    if not list then list = {}; bucket[key] = list end
    list[#list + 1] = fn
end

local function refreshValue(tbl, key)
    local bucket = widgetRefresh[tbl]
    local list = bucket and bucket[key]
    if not list then return end
    for i = 1, #list do pcall(list[i]) end
end

-- Logic values stay exactly as stored ("Both", "Click", "Camera"...) because
-- CFG comparisons and remote payloads depend on them. Only the label rendered on
-- screen is translated.
local DISPLAY = {
    ["Both"]     = "Both",
    ["Click"]         = "Click",
    ["Remote"]       = "Remote",
    ["Activate"]     = "Activate",
    ["Camera"]       = "Camera",
    ["Mouse"]       = "Mouse",
    ["Always"]     = "Always",
    ["Bottom"]          = "Bottom",
    ["Center"]       = "Center",
    ["Static"]         = "Static",
    ["Breathing"]  = "Breathing",
    ["Rainbow"]  = "Rainbow",
    ["Humanoid"]     = "Humanoid",
    ["Character"]    = "Character",
    ["HumanoidRootPart"] = "RootPart",
    ["Nearest"]      = "Nearest",
    ["Head"]         = "Head",
    ["Auto"]         = "Auto",
}

local function dsp(value)
    return DISPLAY[value] or tostring(value)
end

local function toggleWidget(page, tbl, key, title, desc, onChange)
    local f = row(page, title, desc, 66)
    local btn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(46, 24),
        BackgroundColor3 = tbl[key] and C.purple or Color3.fromRGB(34, 54, 63),
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(btn, 20)
    -- halo : s'allume avec l'état, flashe au clic. C'est lui qui vend la
    -- transition, pas un simple changement de couleur.
    local glow = outline(btn, C.purple, 1, tbl[key] and 0.30 or 1)
    local knob = make("Frame", {
        Position = tbl[key] and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = C.white,
        BorderSizePixel = 0,
    }, btn)
    round(knob, 20)
    local ring = outline(knob, C.cyan, 1, tbl[key] and 0.55 or 1)

    local function paint(flash)
        local on = tbl[key] and true or false
        tween(btn, 0.22, {BackgroundColor3 = on and C.purple or Color3.fromRGB(34, 54, 63)},
            Enum.EasingStyle.Quint)
        -- Back : le bouton dépasse puis se pose. Court, ça se sent plus que ça
        -- ne se voit.
        tween(knob, 0.26, {Position = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3)},
            Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        tween(glow, 0.24, {Transparency = on and 0.30 or 1}, Enum.EasingStyle.Quad)
        tween(ring, 0.24, {Transparency = on and 0.55 or 1}, Enum.EasingStyle.Quad)
        if flash then
            glow.Transparency = 0
            tween(glow, 0.45, {Transparency = on and 0.30 or 1}, Enum.EasingStyle.Quad)
        end
    end

    btn.MouseButton1Click:Connect(function()
        tbl[key] = not tbl[key]
        paint(true)
        if onChange then onChange(tbl[key]) end
    end)
    registerRefresh(tbl, key, paint)
    return btn, paint
end

local activeSlider = nil
-- relâchement du curseur : chaque slider y range sa fin de geste (le bouton
-- reprend sa taille). Une seule place, pas une connexion par slider.
local sliderDone = nil

UIS.InputChanged:Connect(function(input)
    if not activeSlider then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        activeSlider(input.Position.X)
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        if activeSlider then activeSlider = nil end
        if sliderDone then
            local done = sliderDone
            sliderDone = nil
            pcall(done)
        end
    end
end)

local function sliderWidget(page, tbl, key, title, min, max, decimals, onChange)
    local f = row(page, title, nil, 74)
    local valueLabel = make("TextLabel", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 10),
        Size = UDim2.fromOffset(70, 17),
        BackgroundTransparency = 1,
        Text = tostring(tbl[key]),
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, f)

    local track = make("Frame", {
        Position = UDim2.fromOffset(14, 52),
        Size = UDim2.new(1, -28, 0, 6),
        BackgroundColor3 = C.panel3,
        BorderSizePixel = 0,
    }, f)
    round(track, 4)
    local fill = make("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = C.purple,
        BorderSizePixel = 0,
    }, track)
    round(fill, 4)
    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.violet),
            ColorSequenceKeypoint.new(0.6, C.purple),
            ColorSequenceKeypoint.new(1, C.cyan),
        }),
        Rotation = 0,
    }, fill)
    local knob = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(13, 13),
        BackgroundColor3 = C.white,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, track)
    round(knob, 8)
    local knobStroke = outline(knob, C.purple, 1, 0.35)

    local function pretty(v)
        if decimals <= 0 then return tostring(math.floor(v + 0.5)) end
        return string.format("%." .. decimals .. "f", v)
    end

    local function apply(v)
        v = math.clamp(v, min, max)
        if decimals <= 0 then v = math.floor(v + 0.5) end
        tbl[key] = v
        local frac = (max > min) and ((v - min) / (max - min)) or 0
        fill.Size = UDim2.new(frac, 0, 1, 0)
        knob.Position = UDim2.new(frac, 0, 0.5, 0)
        valueLabel.Text = pretty(v)
        if onChange then onChange(v) end
    end

    track.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local absX = track.AbsolutePosition.X
        local absW = track.AbsoluteSize.X
        activeSlider = function(px)
            local frac = math.clamp((px - absX) / math.max(absW, 1), 0, 1)
            apply(min + frac * (max - min))
        end
        -- prise : le bouton grossit, la piste s'épaissit, le liseré s'allume.
        -- Relâché, tout revient en place (sliderDone, plus haut).
        tween(knob, 0.12, {Size = UDim2.fromOffset(17, 17)}, Enum.EasingStyle.Quint)
        tween(knobStroke, 0.12, {Transparency = 0, Thickness = 2})
        tween(track, 0.12, {Size = UDim2.new(1, -28, 0, 8)}, Enum.EasingStyle.Quint)
        sliderDone = function()
            tween(knob, 0.18, {Size = UDim2.fromOffset(13, 13)}, Enum.EasingStyle.Quint)
            tween(knobStroke, 0.18, {Transparency = 0.35, Thickness = 1})
            tween(track, 0.18, {Size = UDim2.new(1, -28, 0, 6)}, Enum.EasingStyle.Quint)
        end
        activeSlider(input.Position.X)
    end)

    apply(tbl[key])
    registerRefresh(tbl, key, function() apply(tbl[key]) end)
    return apply
end

local function dropdownWidget(page, tbl, key, title, options, onChange, desc)
    local f = row(page, title, desc, 66)
    local btn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(118, 26),
        BackgroundColor3 = C.panel3,
        Text = dsp(tbl[key]),
        TextColor3 = C.white,
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(btn, 8)
    make("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 18)}, btn)
    local btnStroke = outline(btn, C.line, 1, 0.6)
    -- chevron : dit « ça tourne » au lieu de laisser deviner un bouton mort
    make("TextLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(12, 26),
        BackgroundTransparency = 1,
        Text = "⌄",
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
    }, btn)

    local function cycle()
        local idx = 1
        for i, v in ipairs(options) do
            if v == tbl[key] then idx = i break end
        end
        idx = idx % #options + 1
        tbl[key] = options[idx]
        btn.Text = dsp(options[idx])
        -- compression puis retour : la valeur change avec un geste, pas d'un
        -- coup sec
        tween(btn, 0.08, {Size = UDim2.fromOffset(111, 26)}, Enum.EasingStyle.Quad)
        task.delay(0.09, function()
            tween(btn, 0.20, {Size = UDim2.fromOffset(118, 26)},
                Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        end)
        if onChange then onChange(options[idx]) end
    end

    btn.MouseEnter:Connect(function()
        tween(btnStroke, 0.14, {Transparency = 0.15, Color = C.purple})
    end)
    btn.MouseLeave:Connect(function()
        tween(btnStroke, 0.18, {Transparency = 0.6, Color = C.line})
    end)
    btn.MouseButton1Click:Connect(cycle)
    registerRefresh(tbl, key, function() btn.Text = dsp(tbl[key]) end)
    return btn
end

local function keybindWidget(page, tbl, key, title)
    local f = row(page, title, "click then press a key", 66)
    local btn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(96, 26),
        BackgroundColor3 = C.panel3,
        Text = tostring(tbl[key]),
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(btn, 8)
    outline(btn, C.line, 1, 0.6)

    local waiting = false
    btn.MouseButton1Click:Connect(function()
        waiting = true
        btn.Text = "..."
    end)

    local conn
    conn = UIS.InputBegan:Connect(function(input)
        if not waiting then return end
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if input.KeyCode == Enum.KeyCode.Unknown then return end
        waiting = false
        tbl[key] = input.KeyCode.Name
        btn.Text = input.KeyCode.Name
    end)

    return btn, conn
end

--====================================================================
-- 4. character helpers
--====================================================================

local ROOT_NAMES = {"HumanoidRootPart", "RootPart", "Root", "Torso", "UpperTorso", "Head", "Hitbox", "Hips"}

local function rootOf(char)
    for _, n in ipairs(ROOT_NAMES) do
        local p = char:FindFirstChild(n)
        if p and p:IsA("BasePart") then return p end
    end
    local pp = char.PrimaryPart
    if pp and pp:IsA("BasePart") then return pp end
    for _, p in ipairs(char:GetChildren()) do
        if p:IsA("BasePart") then return p end
    end
    return nil
end

-- Certains jeux FPS remplacent le modèle du joueur : plr.Character est vide
-- mais le rig traîne dans Workspace sous le nom du joueur. Recherche à 2 niveaux,
-- throttlée à 1 s par joueur pour ne pas scanner Workspace à chaque frame.
local rigCache = {}

local function findRig(plr)
    local entry = rigCache[plr]
    if entry and os.clock() - entry.at < 1 then
        if entry.model and entry.model.Parent then return entry.model end
        return nil
    end

    local top = Workspace:GetChildren()
    local found = nil
    for _, o in ipairs(top) do
        if o:IsA("Model") and o.Name == plr.Name then found = o break end
    end
    if not found then
        for _, o in ipairs(top) do
            if o:IsA("Folder") then
                for _, c in ipairs(o:GetChildren()) do
                    if c:IsA("Model") and c.Name == plr.Name then found = c break end
                end
            end
            if found then break end
        end
    end

    rigCache[plr] = {model = found, at = os.clock()}
    return found
end

local function getChar(plr)
    local c = plr.Character
    if c and not c.Parent then c = nil end
    local root = c and rootOf(c)
    if not root then
        c = findRig(plr)
        root = c and rootOf(c)
    end
    if not c or not root then return nil end
    local hum = c:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then
        -- certains jeux gèrent la vie à côté du Humanoid : on ne jette que si
        -- l'état est vraiment Dead
        local ok, st = pcall(function() return hum:GetState() end)
        if not ok or st == Enum.HumanoidStateType.Dead then return nil end
    end
    return c, hum, root
end

local function w2s(pos)
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local sp, onScreen = cam:WorldToViewportPoint(pos)
    if not onScreen then return nil end
    return Vector2.new(sp.X, sp.Y), sp.Z
end

local function colOf(t)
    return Color3.fromRGB(t[1] or 255, t[2] or 255, t[3] or 255)
end

-- Beaucoup de jeux FPS mettent tout le monde dans la même team (ou une team
-- unique "Players") : "same team" ne veut alors rien dire et le check excluait
-- toute la partie. On ne compare que si le jeu a vraiment 2+ teams.
local function sameTeam(plr)
    if not LP.Team or not plr.Team then return false end
    if plr.Team ~= LP.Team then return false end
    local ok, list = pcall(function() return Teams:GetTeams() end)
    if not ok or type(list) ~= "table" then return true end
    local count = 0
    for _ in ipairs(list) do count = count + 1 end
    return count >= 2
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function isVisible(part, targetChar)
    if not CFG.combat.wallCheck then return true end
    local cam = Workspace.CurrentCamera
    if not cam then return true end
    local origin = cam.CFrame.Position
    local dir = part.Position - origin
    local dist = dir.Magnitude
    if dist < 1e-3 then return true end
    -- Au contact le rayon part de l'intérieur du modèle visé, que le moteur ne
    -- détecte pas : la vérif renvoyait « masqué » et les ennemis collés étaient
    -- refusés. Sous 3 studs on est de toute façon au corps à corps.
    if dist <= 3 then return true end

    -- Partir de la caméra : aucun mur proche ne doit être sauté.
    local filter = {cam}
    if LP.Character then filter[#filter + 1] = LP.Character end
    for _ = 1, 12 do
        rayParams.FilterDescendantsInstances = filter
        local hit = Workspace:Raycast(origin, dir, rayParams)
        if not hit then return true end
        local inst = hit.Instance
        if inst and inst:IsDescendantOf(targetChar) then return true end
        -- Ignorer un déclencheur transparent, puis continuer jusqu'à la cible.
        if inst and inst:IsA("BasePart") and inst.Transparency >= 1 and not inst.CanCollide then
            filter[#filter + 1] = inst
        else
            return false
        end
    end
    return false
end

local function getPing()
    local ok, v = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(v) == "number" then return math.clamp(v / 1000, 0, 0.5) end
    return 0.06
end

--====================================================================
-- 4b. détection du jeu (nom, créateur, vignette)
--====================================================================

local gameInfo = {
    placeId = game.PlaceId,
    assetId = game.PlaceId,
    name    = "Experience",
    creator = "",
    desc    = "",
    iconUrl = nil,
    created = nil,
    updated = nil,
    loading = false,
    stamp   = 0,
}

local gameInfoListeners = {}

local function onGameInfo(fn)
    table.insert(gameInfoListeners, fn)
    pcall(fn, gameInfo)
end

local function thumbFor(placeId)
    return string.format("rbxthumb://type=GameIcon&id=%d&w=512&h=512", placeId)
end

local function iconFromCdn(placeId)
    if type(game.HttpGet) ~= "function" then return nil end
    local url = "https://thumbnails.roblox.com/v1/places/gameicons?placeIds="
        .. tostring(placeId) .. "&size=512x512&format=Png&isCircular=false"

    for attempt = 1, 5 do
        local ok, body = pcall(function() return game:HttpGet(url, true) end)
        if ok and type(body) == "string" and #body > 2 then
            local ok2, data = pcall(function() return HttpService:JSONDecode(body) end)
            if ok2 and type(data) == "table" and type(data.data) == "table" then
                local entry = data.data[1]
                if type(entry) == "table" then
                    if entry.state == "Completed" and type(entry.imageUrl) == "string" then
                        return entry.imageUrl
                    end
                    if attempt >= 3 and type(entry.imageUrl) == "string" then
                        return entry.imageUrl
                    end
                end
            end
        end
        task.wait(0.55)
    end
    return nil
end

local function refreshGameInfo()
    if gameInfo.loading then return end
    gameInfo.loading = true
    for _, fn in ipairs(gameInfoListeners) do pcall(fn, gameInfo) end

    task.spawn(function()
        local ok, info = pcall(function() return Market:GetProductInfo(game.PlaceId) end)
        if ok and type(info) == "table" then
            if type(info.Name) == "string" and #info.Name > 0 then
                gameInfo.name = info.Name
            end
            if type(info.AssetId) == "number" then
                gameInfo.assetId = info.AssetId
            end
            if type(info.Created) == "string" then gameInfo.created = info.Created end
            if type(info.Updated) == "string" then gameInfo.updated = info.Updated end
            if type(info.Description) == "string" then gameInfo.desc = info.Description end

            local creator = info.Creator
            if type(creator) == "table" then
                local cname = creator.Name
                if (not cname or #cname == 0) and creator.CreatorTargetId then
                    local itype = (creator.CreatorType == "Group") and Enum.InfoType.Group or Enum.InfoType.User
                    local okc, cinfo = pcall(function()
                        return Market:GetProductInfo(creator.CreatorTargetId, itype)
                    end)
                    if okc and type(cinfo) == "table" then cname = cinfo.Name end
                end
                if type(cname) == "string" and #cname > 0 then gameInfo.creator = cname end
            end
        end

        gameInfo.iconUrl = iconFromCdn(game.PlaceId)
        gameInfo.stamp = os.time()
        gameInfo.loading = false
        for _, fn in ipairs(gameInfoListeners) do pcall(fn, gameInfo) end
    end)
end

--====================================================================
-- 4c. détection automatique du jeu + catalogue de compatibilité
--====================================================================
-- Un seul catalogue sert aux deux usages : la détection (placeIds, alias du
-- nom, signatures du Workspace) et la page Games (liste des cheats par jeu).
-- Un jeu déclaré sans placeId reste reconnu par son nom d'API, puis par les
-- noms d'instances présents dans le Workspace.

local GAME_CATALOG = {
    {
        key        = "rivals",
        name       = "Rivals",
        genre      = "FPS",
        note       = "hitscan 1v1 FPS, locked camera",
        placeIds   = {},
        aliases    = {"rivals"},
        signatures = {"rivals", "loadout", "ranked"},
        cheats     = {"Aimbot (ADS)", "Silent aim", "ESP players", "Skeleton",
                      "Tracers", "Health bar", "Cercle FOV", "Team check", "Wall check"},
        preset     = {fov = 220, aimDist = 900, smooth = 0.14, prediction = 0.0,
                      part = "Head", sticky = true, silent = false, mouseAim = "Auto",
                      mode = "ADS", teamCheck = false, wallCheck = true},
        -- cheats activés au clic sur le jeu (écran de sélection)
        load       = {
            visuals = {enabled = true, box = true, name = true, health = true,
                       tracer = true, skeleton = true, chams = false, maxDist = 2000},
            farm    = {enabled = false},
            mobEsp  = {enabled = false},
        },
    },
    {
        key        = "hypershoot",
        name       = "Hyper Shoot",
        genre      = "Arcade FPS",
        note       = "Arcade FPS, rig without a standard HumanoidRootPart",
        placeIds   = {},
        aliases    = {"hypershoot", "hyper shoot"},
        signatures = {"hypershoot", "hyper"},
        cheats     = {"Aimbot (partie proche)", "ESP players", "Tracers",
                      "Silent aim", "Prediction", "Wall check"},
        preset     = {fov = 200, aimDist = 700, smooth = 0.22, prediction = 0.0,
                      part = "Nearest", sticky = true, silent = false, mouseAim = "Auto",
                      mode = "ADS", teamCheck = false, wallCheck = true},
        load       = {
            visuals = {enabled = true, box = true, name = true, health = true,
                       tracer = true, skeleton = false, chams = false, maxDist = 1500},
            farm    = {enabled = false},
            mobEsp  = {enabled = false},
        },
    },
    {
        key        = "grimoires",
        name       = "Grimoires Era",
        genre      = "RPG",
        note       = "RPG: remote-driven combat, ground resources",
        placeIds   = {},
        aliases    = {"grimoires", "grimoire"},
        signatures = {"grimoire", "mana", "spellbook", "rune"},
        cheats     = {"Auto farm NPC", "Collection auto", "ESP NPC", "Espion remotes",
                      "Auto quest", "Auto sell", "Walk to target"},
        farm       = true,
        load       = {
            visuals = {enabled = false, box = false, tracer = false, skeleton = false},
            farm    = {enabled = true, mode = "Both", shape = "Humanoid",
                       range = 250, interval = 0.15, walk = true, aim = true,
                       autoSlot = true, wallCheck = false},
            collect = {enabled = true, chest = true, orb = true, tp = true, every = 0.5},
            mobEsp  = {enabled = true, range = 400},
        },
    },
    {
        key        = "bloxfruits",
        name       = "Blox Fruit",
        genre      = "RPG · One Piece",
        note       = "Mobs in Workspace.Enemies, ground fruit, chests, quests through CommF_",
        placeIds   = {2753915549},
        aliases    = {"blox fruit", "bloxfruits", "blox fruit"},
        signatures = {"blox fruit", "bloxfruit", "devil fruit", "beli", "enemies", "sword"},
        cheats     = {"Auto farm NPC", "Collection fruit", "Chests auto", "ESP NPC",
                      "Auto quest", "Auto sell", "Walk to target",
                      "Espion remotes CommF_", "Aimbot NPC"},
        farm       = true,
        farmShape  = "Character",
        farmRange  = 400,
        -- Réglages écrits par la détection : Blox Fruits répond au clic souris
        -- et à Activate ; la frappe s'arrête à 14 studs, et le perso se colle
        -- à la cible en tp (sans ça le farm marchait 200 studs avant de taper).
        farmCfg    = {clickMode = "Both", hitRange = 14, eggs = false, prompts = true,
                      tp = true, interval = 0.08},
        -- Aim sur le mob le plus proche : en farm on ne vise pas des têtes à
        -- 800 studs, on colle la caméra sur la cible en cours.
        preset     = {fov = 260, aimDist = 600, smooth = 0.20, prediction = 0.05,
                      part = "Nearest", sticky = true, silent = false, mouseAim = "Auto",
                      mode = "ADS", teamCheck = false, wallCheck = false},
        load       = {
            -- Blox Fruits se joue au clic : le profil allume donc l'ESP et le
            -- farm dès le bouton, mais le remote CommF_ reste hors du chemin
            -- (autoSlot off) : un mauvais argument cassait le cycle.
            visuals = {enabled = true, box = true, name = true, health = true,
                       distance = true, tracer = true, headDot = true,
                       skeleton = false, chams = false, maxDist = 1500},
            farm    = {enabled = true, mode = "Click", clickMode = "Both",
                       eggs = false, prompts = true, hatch = false,
                       shape = "Character", range = 400, interval = 0.08,
                       hitRange = 14, walkEvery = 0.20, walk = true, tp = true,
                       aim = true, autoSlot = false, wallCheck = false,
                       autoQuest = false, questEvery = 10, autoSell = false,
                       sellEvery = 60},
            collect = {enabled = true, chest = true, chestRange = 400,
                       orb = true, orbRange = 400, tp = false, every = 0.8},
            mobEsp  = {enabled = true, range = 900},
        },
    },
    {
        key        = "stealanegg",
        name       = "Steal An Egg",
        genre      = "Steal · Eggs",
        note       = "Eggs and nests placed in the Workspace, picked up through ProximityPrompt",
        placeIds   = {107778070777162},
        aliases    = {"steal an egg", "stealanegg", "steal eggs", "egg steal"},
        signatures = {"egg", "nest", "nest", "incubator", "hatch", "steal"},
        cheats     = {"Auto farm eggs", "ESP eggs", "ProximityPrompt auto",
                      "Walk to the egg", "Contact auto", "Espion remotes"},
        farm       = true,
        farmShape  = "Character",
        farmRange  = 600,
        farmCfg    = {clickMode = "Click", hitRange = 12, eggs = true, prompts = true},
        load       = {
            -- Rien à viser ici : les joueurs passent, les œufs restent. Le mode
            -- œufs remplace la boucle de combat (prompt + contact).
            visuals = {enabled = false, box = false, name = false, health = false,
                       distance = false, tracer = false, headDot = false,
                       skeleton = false, chams = false},
            farm    = {enabled = true, mode = "Click", clickMode = "Click",
                       eggs = true, prompts = true, hatch = true,
                       shape = "Character", range = 600, hitRange = 12,
                       interval = 0.12, walk = true, walkEvery = 0.20, aim = false,
                       tp = false, wallCheck = false, autoSlot = false,
                       autoQuest = false, autoSell = false},
            collect = {enabled = false},
            mobEsp  = {enabled = false, range = 900},
        },
    },
}

local DETECT = {
    threshold = 100,
    key       = nil,
    name      = nil,
    score     = 0,
    scores    = {},
    stamp     = 0,
    err       = nil,
    scanning  = false,
}

local detectListeners = {}
local applyDetectedProfile      -- assigné juste après, consomme CFG.combat / CFG.farm

local function gameByKey(key)
    if not key then return nil end
    for _, g in ipairs(GAME_CATALOG) do
        if g.key == key then return g end
    end
    return nil
end

local function onDetect(fn)
    table.insert(detectListeners, fn)
    pcall(fn, DETECT)
end

local function fireDetect()
    for _, fn in ipairs(detectListeners) do pcall(fn, DETECT) end
end

local function normKey(s)
    return string.lower((string.gsub(tostring(s or ""), "[^%w]", "")))
end

-- nom + créateur : une seule requête, réutilisée par la fiche de la page Game
local function fetchGameName()
    local ok, info = pcall(function() return Market:GetProductInfo(game.PlaceId) end)
    if ok and type(info) == "table" then
        if type(info.Name) == "string" and #info.Name > 0 then gameInfo.name = info.Name end
        local creator = info.Creator
        if type(creator) == "table" and type(creator.Name) == "string" and #creator.Name > 0 then
            gameInfo.creator = creator.Name
        end
        return true
    end
    if type(game.Name) == "string" and #game.Name > 0 then gameInfo.name = game.Name end
    return false
end

-- Parcours borné en profondeur. `Workspace:GetDescendants()` construit d'abord
-- la liste complète — plusieurs centaines de milliers d'instances sur une map
-- de RPG — ce qui bloque le thread principal plusieurs secondes : c'est ce
-- gel qui ressemble à un crash à l'injection. Ici on n'empile que ce qu'on
-- visite et on s'arrête au plafond.
local function walkWorld(limit, visit)
    local stack, walked = {Workspace}, 0
    while #stack > 0 do
        local node = table.remove(stack)
        local children = node:GetChildren()
        for i = 1, #children do
            walked = walked + 1
            if walked > limit then return walked end
            if visit(children[i]) == false then return walked end
            stack[#stack + 1] = children[i]
        end
    end
    return walked
end

-- Un seul balayage, plafonné à 6000 instances : les noms sont concaténés et
-- les signatures cherchées en sous-chaîne. Coût fixe, jamais un scan par image.
local function workspaceBlob()
    local parts = {}
    local ok = pcall(function()
        walkWorld(6000, function(d)
            parts[#parts + 1] = d.Name
        end)
    end)
    if not ok then return "" end
    return string.lower(table.concat(parts, "|"))
end

local function scoreGame(g, blob, label)
    local score, reasons = 0, {}

    for _, id in ipairs(g.placeIds or {}) do
        if tonumber(id) == game.PlaceId then
            score = score + 200
            reasons[#reasons + 1] = "PlaceId exact"
            break
        end
    end

    if score == 0 then
        for _, alias in ipairs(g.aliases or {}) do
            local needle = normKey(alias)
            if #needle >= 3 and string.find(label, needle, 1, true) then
                score = score + 120
                reasons[#reasons + 1] = "name : " .. alias
                break
            end
        end
    end

    local hits = 0
    for _, sig in ipairs(g.signatures or {}) do
        local needle = string.lower(tostring(sig))
        if #needle >= 3 and string.find(blob, needle, 1, true) then hits = hits + 1 end
    end
    if hits > 0 then
        score = score + math.min(hits * 8, 40)
        reasons[#reasons + 1] = hits .. " signature(s)"
    end

    return score, reasons
end

local function detectNow()
    if DETECT.scanning then return DETECT.key end
    DETECT.scanning = true

    local ok, err = pcall(function()
        fetchGameName()
        local label = normKey(gameInfo.name) .. "|" .. normKey(gameInfo.creator)
            .. "|" .. normKey(game.Name)

        local blob = workspaceBlob()
        local best, bestScore = nil, 0
        local scores = {}

        for _, g in ipairs(GAME_CATALOG) do
            local score, reasons = scoreGame(g, blob, label)
            scores[#scores + 1] = {key = g.key, name = g.name, score = score, reasons = reasons}
            if score > bestScore then best, bestScore = g, score end
        end

        table.sort(scores, function(a, b) return a.score > b.score end)

        DETECT.scores = scores
        DETECT.score = bestScore
        DETECT.key = (best and bestScore >= DETECT.threshold) and best.key or nil
        DETECT.name = best and best.name or nil
        DETECT.stamp = os.clock()
        DETECT.err = nil
    end)

    DETECT.scanning = false
    if not ok then DETECT.err = tostring(err) end

    fireDetect()

    if CFG.detect.apply and DETECT.key and applyDetectedProfile then
        pcall(applyDetectedProfile)
    end
    return DETECT.key
end

-- Écrit le profil du jeu reconnu dans la config. Une seule fois par jeu :
-- `applied` retient lequel, sinon un preset FPS réécrirait tes réglages
-- d'aim à chaque lancement. Le farm ne s'allume qu'avec `startFarm`.
applyDetectedProfile = function()
    local g = gameByKey(DETECT.key)
    if not g then return false end
    if CFG.detect.applied == g.key then return false end

    CFG.detect.applied = g.key

    local touched = false
    if g.preset then
        for k, v in pairs(g.preset) do
            if CFG.combat[k] ~= nil then
                CFG.combat[k] = v
                refreshValue(CFG.combat, k)
            end
        end
        touched = true
    end

    -- Un jeu à la fois FPS et farm (Blox Fruits) reçoit les deux blocs :
    -- sans ça le profil d'aim sortait de la fonction et le module ferme
    -- restait réglé pour un autre jeu.
    if g.farm then
        CFG.farm.mode     = "Click"
        CFG.farm.shape    = g.farmShape or "Humanoid"
        CFG.farm.range    = g.farmRange or 250
        CFG.farm.walk     = true
        CFG.farm.aim      = true
        CFG.farm.autoSlot = false
        CFG.mobEsp.enabled = true
        for _, k in ipairs({"mode", "shape", "range", "walk", "aim", "autoSlot"}) do
            refreshValue(CFG.farm, k)
        end
        -- réglages propres au jeu : mode de clic, portée de frappe, mode œufs
        if g.farmCfg then
            for k, v in pairs(g.farmCfg) do
                if CFG.farm[k] ~= nil then
                    CFG.farm[k] = v
                    refreshValue(CFG.farm, k)
                end
            end
        end
        refreshValue(CFG.mobEsp, "enabled")
        if CFG.detect.startFarm then
            CFG.farm.enabled = true
            refreshValue(CFG.farm, "enabled")
        end
        touched = true
    end

    return touched
end

-- Jeu retenu par le hub : le choix manuel de l'écran de sélection gagne sur
-- la détection automatique tant que la session tourne.
local function activeGameKey()
    if CFG.detect.chosen ~= "" then return CFG.detect.chosen end
    return DETECT.key
end

-- Applique le bloc `load` d'un jeu : seules les clés présentes sont écrites,
-- tout le reste de CFG garde sa valeur. Utilisé au clic sur un jeu, jamais
-- par la détection auto (sinon un RPG lancerait le farm tout seul).
local function applyLoadSet(load)
    if type(load) ~= "table" then return end
    for section, values in pairs(load) do
        local target = CFG[section]
        if type(target) == "table" and type(values) == "table" then
            for k, v in pairs(values) do
                if target[k] ~= nil then
                    target[k] = v
                    refreshValue(target, k)
                end
            end
        end
    end
end

-- pastille d'en-tête : le jeu retenu, lisible même sur une autre page
onDetect(function(d)
    if not gameBadge then return end
    local g = gameByKey(activeGameKey())
    if g then
        gameBadge.Text = "●  " .. string.upper(g.name)
        gameBadge.TextColor3 = C.green
        gameBadge.BackgroundColor3 = Color3.fromRGB(24, 46, 38)
    elseif d.stamp > 0 then
        gameBadge.Text = "●  NOT CATALOGUED"
        gameBadge.TextColor3 = C.muted
        gameBadge.BackgroundColor3 = Color3.fromRGB(18, 36, 45)
    else
        gameBadge.Text = "●  DETECTING…"
        gameBadge.TextColor3 = C.muted
        gameBadge.BackgroundColor3 = Color3.fromRGB(18, 36, 45)
    end
end)

--====================================================================
-- 5. esp
--====================================================================

local SKEL_R15 = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}

local SKEL_R6 = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}

local espStates = {}
local chamStates = {}

local function newEspState()
    local s = {
        box   = Draw.new("Square"),
        boxF  = Draw.new("Square"),
        head  = Draw.new("Square"),
        name  = Draw.new("Text"),
        hpBg  = Draw.new("Square"),
        hp    = Draw.new("Square"),
        trace = Draw.new("Line"),
        dist  = Draw.new("Text"),
        bones = {},
        all   = {},
    }
    for _, o in ipairs({s.box, s.boxF, s.head, s.name, s.hpBg, s.hp, s.trace, s.dist}) do
        table.insert(s.all, o)
    end
    -- Les os du squelette ne sont pas créés ici : le squelette est éteint par
    -- défaut et 14 lignes par cible suffisaient à faire déborder le budget
    -- Drawing de l'exécuteur dès que l'ESP couvrait aussi les PNJ.
    return s
end

local function hideEsp(s)
    for _, o in ipairs(s.all) do o:set({Visible = false}) end
    -- cache de lissage vidé : sinon la boîte glisse depuis sa vieille position
    s.bx, s.by, s.bw, s.bh = nil, nil, nil, nil
    s.fade = 0
    s.updatedAt = nil
end

local function espState(plr)
    local s = espStates[plr]
    if not s then
        s = newEspState()
        espStates[plr] = s
    end
    return s
end

local function killEsp(plr)
    local s = espStates[plr]
    if s then
        for _, o in ipairs(s.all) do o:remove() end
        espStates[plr] = nil
    end
    local h = chamStates[plr]
    if h then
        pcall(function() h:Destroy() end)
        chamStates[plr] = nil
    end
end

local function espBone(s, i)
    local b = s.bones[i]
    if not b then
        b = Draw.new("Line")
        s.bones[i] = b
        table.insert(s.all, b)
    end
    return b
end

local function ensureCham(plr, char)
    local h = chamStates[plr]
    if h and h.Parent and h.Adornee == char then return h end
    if h then pcall(function() h:Destroy() end) end
    local newH = Instance.new("Highlight")
    newH.Name = "hl"
    newH.Adornee = char
    newH.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    newH.FillColor = colOf(CFG.visuals.colorChams)
    newH.FillTransparency = 0.55
    newH.OutlineColor = colOf(CFG.visuals.colorChams)
    newH.OutlineTransparency = 0.15
    newH.Parent = Workspace.CurrentCamera
    chamStates[plr] = newH
    return newH
end

-- ------------------------------------------------------------------
-- Cibles non-joueurs : PNJ, mannequins, rigs custom, équipes gérées hors
-- Players. L'ESP et l'aimbot indexent tout sur un objet « joueur »
-- (espStates[plr], chamStates[plr], aim.los[plr], plr.Character, plr.Team).
-- Un proxy stable par modèle, avec seulement Name et Character, traverse ce
-- pipeline sans le réécrire. Le proxy est mémorisé par modèle : la clé de
-- table ne change pas d'une frame à l'autre, donc les états ESP et les
-- raycasts ne fuient pas.
-- Scan limité à 2 niveaux (Workspace + dossiers) et rafraîchi 2x/s :
-- GetDescendants() à chaque frame coûterait plus que l'ESP entier.
-- ------------------------------------------------------------------
local npc = {
    proxy = {},    -- Model -> proxy
    list  = {},    -- proxies affichables, triés par distance
    dead  = {},    -- proxies dont le modèle a disparu (purge des caches)
    cover = {},    -- Model -> true : déjà dessiné par la couche joueur
    at    = 0,
    cap   = 24,    -- plafond : 8 formes par cible, 24 PNJ + les joueurs tiennent
                   -- sous le budget Drawing (Draw.cap = 640)
}

npc.refresh = function()
    local now = os.clock()
    if now - npc.at < 0.7 then return npc.list end
    npc.at = now

    local myChar = LP.Character
    local plist = Players:GetPlayers()
    local claimed, claimedName = {}, {}
    for i = 1, #plist do
        local p = plist[i]
        claimedName[p.Name] = true
        local c = p.Character
        if c then claimed[c] = true end
    end
    if myChar then claimed[myChar] = true end

    local cam = Workspace.CurrentCamera
    local camPos = cam and cam.CFrame.Position or Vector3.zero
    -- rayon de collecte : le plus large des deux besoins (ESP, aimbot), sinon
    -- une cible à portée de visée mais hors du rayon d'affichage manquerait
    local reach = math.huge
    local far = math.max(CFG.visuals.maxDist or 0, CFG.combat.aimDist or 0)
    if far > 0 then reach = far * 1.25 end
    local found = {}

    local function consider(model)
        if not model:IsA("Model") then return end
        if model == myChar or claimed[model] then return end
        -- un rig de joueur trouvé par findRig() porte le nom du joueur : il
        -- est déjà couvert par la passe Players, on ne le compte pas deux fois
        if claimedName[model.Name] then return end
        local hum = model:FindFirstChildOfClass("Humanoid")
        if not hum and not (model:FindFirstChild("Head") or model:FindFirstChild("Hitbox")) then
            return
        end
        if hum and hum.Health <= 0 then return end
        local root = rootOf(model)
        if not root then return end
        local dist = (root.Position - camPos).Magnitude
        if dist > reach then return end
        found[#found + 1] = {model = model, dist = dist}
    end

    local function scan(container, depth)
        for _, o in ipairs(container:GetChildren()) do
            if o:IsA("Model") then
                consider(o)
            elseif depth > 0 and o:IsA("Folder") then
                scan(o, depth - 1)
            end
        end
    end
    -- 3 niveaux : Workspace > dossiers > sous-dossiers (Enemies/Île/…), sinon
    -- les mobs rangés par zone restaient invisibles pour l'ESP et l'aimbot
    scan(Workspace, 3)

    table.sort(found, function(a, b) return a.dist < b.dist end)

    local list, keep = {}, {}
    local n = math.min(#found, npc.cap)
    for i = 1, n do
        local model = found[i].model
        local p = npc.proxy[model]
        if p then
            p.Name = model.Name
            p.Character = model
        else
            p = {Name = model.Name, Character = model}
            npc.proxy[model] = p
        end
        keep[model] = true
        list[i] = p
    end
    npc.list = list
    npc.cover = keep

    -- Nettoyage : un modèle détruit libère son proxy et son ESP ; un modèle
    -- vivant mais sorti du rayon garde son proxy (la clé reste stable) et
    -- voit simplement ses traits masqués.
    for model, p in pairs(npc.proxy) do
        if not keep[model] then
            if model.Parent then
                local s = espStates[p]
                if s then hideEsp(s) end
                local h = chamStates[p]
                if h then pcall(function() h.Enabled = false end) end
            else
                npc.proxy[model] = nil
                killEsp(p)
                rigCache[p] = nil
                npc.dead[#npc.dead + 1] = p
            end
        end
    end
    return npc.list
end

local function drawSkeleton(s, char)
    local set = char:FindFirstChild("UpperTorso") and SKEL_R15 or SKEL_R6
    local used = 0
    for i, pair in ipairs(set) do
        local a = char:FindFirstChild(pair[1])
        local b = char:FindFirstChild(pair[2])
        if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
            local pa = w2s(a.Position)
            local pb = w2s(b.Position)
            if pa and pb then
                used = used + 1
                espBone(s, used):set({
                    Visible = true,
                    From = pa,
                    To = pb,
                    Color = colOf(CFG.visuals.colorBox),
                    Thickness = 1,
                    Transparency = 0.35,
                })
            end
        end
    end

    -- rig FPS custom : aucun os standard, on trace au moins l'axe tête → racine
    if used == 0 then
        local head = char:FindFirstChild("Head") or char:FindFirstChild("Hitbox")
        local root = rootOf(char)
        local pa = head and w2s(head.Position)
        local pb = root and w2s(root.Position)
        if pa and pb then
            used = 1
            espBone(s, 1):set({
                Visible = true, From = pa, To = pb,
                Color = colOf(CFG.visuals.colorBox),
                Thickness = 1, Transparency = 0.35,
            })
        end
    end

    -- seules les lignes déjà allouées sont éteintes : pas de création inutile
    for i = used + 1, #s.bones do
        s.bones[i]:set({Visible = false})
    end
end

-- Projection caméra avec écrêtage au plan proche. Roblox renvoie 8 coins dont
-- certains passent derrière la caméra dès qu'une cible est collée à l'écran :
-- l'ancien code jetait alors la boîte entière. Ici le coin est ramené sur le
-- bord, la boîte reste lisible au corps à corps.
local function screenBounds(char, root)
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local cf, size
    local ok = pcall(function() cf, size = char:GetBoundingBox() end)
    if not ok then cf, size = root.CFrame, Vector3.new(4, 6, 2) end

    local camCF = cam.CFrame
    local vp = cam.ViewportSize
    local tanHalf = math.max(math.tan(math.rad(cam.FieldOfView or 70) * 0.5), 0.01)
    local aspect = vp.X / math.max(vp.Y, 1)

    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local front = false
    for x = -1, 1, 2 do
        for y = -1, 1, 2 do
            for z = -1, 1, 2 do
                local p = cf:PointToWorldSpace(Vector3.new(size.X * x, size.Y * y, size.Z * z) * 0.5)
                local rel = camCF:PointToObjectSpace(p)
                local depth = -rel.Z
                local zz = math.max(depth, 0.15)
                local sx = math.clamp(vp.X * 0.5 + (rel.X / zz) / (tanHalf * aspect) * (vp.X * 0.5), -260, vp.X + 260)
                local sy = math.clamp(vp.Y * 0.5 - (rel.Y / zz) / tanHalf * (vp.Y * 0.5), -260, vp.Y + 260)
                if depth > 0.2 then front = true end
                if sx < minX then minX = sx end
                if sy < minY then minY = sy end
                if sx > maxX then maxX = sx end
                if sy > maxY then maxY = sy end
            end
        end
    end
    if not front then return nil end
    if maxX < -180 or maxY < -180 or minX > vp.X + 180 or minY > vp.Y + 180 then return nil end
    return Vector2.new(minX, minY), Vector2.new(maxX, maxY)
end

-- Ligne de vue ESP : un seul rayon par joueur toutes les 120 ms, mémorisé dans
-- l'état ESP du joueur (champ `los`). Le calcul est en ligne dans renderEsp :
-- un local de fonction de plus ferait déborder la limite de variables du chunk.

-- cible verrouillée par l'aimbot, partagée avec l'ESP pour l'encadrer en cyan
local espFocus = nil

local function renderEsp()
    local now = os.clock()
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local camPos = cam.CFrame.Position
    local vp = cam.ViewportSize
    local originTracer
    if CFG.visuals.tracerFrom == "Bottom" then
        originTracer = Vector2.new(vp.X / 2, vp.Y)
    else
        originTracer = Vector2.new(vp.X / 2, vp.Y / 2)
    end

    local list = Players:GetPlayers()
    -- PNJ, mannequins, rigs hors Players : même pipeline, clés proxy
    local extra = npc.refresh()
    for i = 1, #extra do list[#list + 1] = extra[i] end

    for _, plr in ipairs(list) do
        if plr ~= LP then
            local char, hum, root = getChar(plr)
            local s = espStates[plr]
            local skip = CFG.visuals.teamCheck and sameTeam(plr)
            local dist = (char and root) and (root.Position - camPos).Magnitude or 0
            local tooFar = CFG.visuals.maxDist > 0 and dist > CFG.visuals.maxDist

            if not CFG.visuals.enabled or skip or not char or (hum and hum.Health <= 0) or tooFar then
                if s then hideEsp(s) end
                local h = chamStates[plr]
                if h then h.Enabled = false end
            else
                s = espState(plr)
                local pTop, pBot = screenBounds(char, root)

                if pTop and pBot then
                    local th = math.max(1, pBot.Y - pTop.Y)
                    local tw = math.max(1, pBot.X - pTop.X)
                    local tx = pTop.X
                    local ty = pTop.Y

                    -- lissage écran : le bounding box saute à chaque pas
                    -- d'animation, la boîte suit sans trembler. Un saut de plus
                    -- de 35 % de l'écran (respawn, téléport) est recollé net
                    -- au lieu de glisser depuis l'ancienne position.
                    local jump = s.bx and (math.abs(tx - s.bx) > vp.X * 0.35
                        or math.abs(ty - s.by) > vp.Y * 0.35)
                    if s.bx and not jump then
                        local k = 1 - math.exp(-24 * math.min(now - (s.updatedAt or now), 0.25))
                        tx = s.bx + (tx - s.bx) * k
                        ty = s.by + (ty - s.by) * k
                        tw = s.bw + (tw - s.bw) * k
                        th = s.bh + (th - s.bh) * k
                    end
                    s.bx, s.by, s.bw, s.bh = tx, ty, tw, th
                    local elapsed = math.min(now - (s.updatedAt or (now - 1/60)), 0.25)
                    s.updatedAt = now

                    local x, y, w, h = tx, ty, tw, th
                    local limit = CFG.visuals.maxDist
                    local fade = (limit > 0) and math.clamp((dist - limit * 0.55) / (limit * 0.45), 0, 1) * 0.45 or 0

                    -- apparition en fondu : une cible qui entre à l'écran ne
                    -- claque plus d'un coup en plein opaque
                    local vis = math.min(1, (s.fade or 0) + elapsed * 8)
                    s.fade = vis
                    local inv = 1 - vis

                    local focused = (espFocus == plr)
                    local boxCol = focused and C.cyan or colOf(CFG.visuals.colorBox)
                    local thick = focused and 2 or 1

                    -- cible derrière un mur : boîte, texte et trait voilés au
                    -- lieu d'être coupés. Le joueur lit la position sans croire
                    -- que la cible est à découvert.
                    local head = char:FindFirstChild("Head") or char:FindFirstChild("Hitbox")
                    local seen = true
                    if CFG.visuals.losColor and cam then
                        local c = s.los
                        if c and now - c.at < 0.12 then
                            seen = c.visible
                        else
                            local origin = camPos
                            local look = head or root
                            local filter = {cam}
                            if LP.Character then filter[#filter + 1] = LP.Character end
                            rayParams.FilterDescendantsInstances = filter
                            local ok, hit = pcall(function()
                                return Workspace:Raycast(origin, look.Position - origin, rayParams)
                            end)
                            if ok and hit and hit.Instance then
                                seen = hit.Instance:IsDescendantOf(char)
                            end
                            s.los = {at = now, visible = seen}
                        end
                    end
                    local veil = seen and 0 or 0.30

                    s.boxF:set({
                        Visible = CFG.visuals.box and CFG.visuals.boxFill,
                        Position = Vector2.new(x, y),
                        Size = Vector2.new(w, h),
                        Color = boxCol,
                        Filled = true,
                        Transparency = math.min(0.99, 0.82 + fade * 0.1 + inv * 0.85 + veil),
                    })
                    s.box:set({
                        Visible = CFG.visuals.box,
                        Position = Vector2.new(x, y),
                        Size = Vector2.new(w, h),
                        Color = boxCol,
                        Thickness = thick,
                        Filled = false,
                        Transparency = math.min(0.99, fade + inv * 0.85 + veil),
                    })

                    -- point tête : le repère exact de ce que l'aimbot verrouille
                    local dot = head and w2s(head.Position)
                    local r = math.clamp(w * 0.07, 1.5, 5)
                    s.head:set({
                        Visible = CFG.visuals.headDot and dot ~= nil,
                        Position = dot and Vector2.new(dot.X - r, dot.Y - r) or Vector2.zero,
                        Size = Vector2.new(r * 2, r * 2),
                        Color = focused and C.cyan or colOf(CFG.visuals.colorName),
                        Filled = true,
                        Transparency = math.min(0.99, 0.12 + fade * 0.3 + inv * 0.85 + veil),
                    })

                    local maxHp = (hum and hum.MaxHealth and hum.MaxHealth > 0) and hum.MaxHealth or 100
                    local curHp = (hum and hum.Health) or maxHp
                    local frac = math.clamp(curHp / maxHp, 0, 1)

                    if s.name then
                        s.name:set({
                            Visible = CFG.visuals.name,
                            Text = CFG.visuals.health
                                and string.format("%s  %d%%", plr.Name, math.floor(frac * 100))
                                or plr.Name,
                            Size = CFG.visuals.textSize,
                            Center = true,
                            Outline = true,
                            OutlineColor = Color3.fromRGB(8, 6, 14),
                            Color = focused and C.white or colOf(CFG.visuals.colorName),
                            Transparency = math.min(0.99, fade * 0.6 + inv * 0.85 + veil),
                            Position = Vector2.new(x + w / 2, y - CFG.visuals.textSize - 4),
                        })
                    end

                    local hpCol = colOf(CFG.visuals.colorHealth)
                    if frac <= 0.25 then
                        hpCol = Color3.fromRGB(255, 70, 90)
                    elseif frac <= 0.5 then
                        hpCol = Color3.fromRGB(255, 196, 64)
                    end

                    s.hpBg:set({
                        Visible = CFG.visuals.health,
                        Position = Vector2.new(x - 6, y),
                        Size = Vector2.new(3, h),
                        Color = Color3.fromRGB(10, 10, 12),
                        Filled = true,
                        Transparency = math.min(0.99, 0.25 + inv * 0.85),
                    })
                    s.hp:set({
                        Visible = CFG.visuals.health,
                        Position = Vector2.new(x - 6, y + h * (1 - frac)),
                        Size = Vector2.new(3, math.max(h * frac, 1)),
                        Color = hpCol,
                        Filled = true,
                        Transparency = math.min(0.99, 0.15 + fade * 0.5 + inv * 0.85),
                    })

                    s.trace:set({
                        Visible = CFG.visuals.tracer,
                        From = originTracer,
                        To = Vector2.new(x + w / 2, y + h),
                        Color = focused and C.cyan or colOf(CFG.visuals.colorTracer),
                        Thickness = 1,
                        Transparency = math.min(0.99, 0.1 + fade + inv * 0.85 + veil),
                    })

                    s.dist:set({
                        Visible = CFG.visuals.distance,
                        Text = string.format("%d studs", math.floor(dist)),
                        Size = CFG.visuals.textSize - 1,
                        Center = true,
                        Outline = true,
                        OutlineColor = Color3.fromRGB(8, 6, 14),
                        Color = colOf(CFG.visuals.colorName),
                        Transparency = math.min(0.99, fade * 0.6 + inv * 0.85 + veil),
                        Position = Vector2.new(x + w / 2, y + h + 3),
                    })

                    if CFG.visuals.skeleton then
                        drawSkeleton(s, char)
                    else
                        for _, o in ipairs(s.bones) do o:set({Visible = false}) end
                    end
                else
                    hideEsp(s)
                end

                if CFG.visuals.chams then
                    local hl = ensureCham(plr, char)
                    if hl then
                        hl.Enabled = true
                        hl.FillColor = colOf(CFG.visuals.colorChams)
                        hl.OutlineColor = colOf(CFG.visuals.colorChams)
                    end
                else
                    local hl = chamStates[plr]
                    if hl then hl.Enabled = false end
                end
            end
        end
    end
end

Players.PlayerRemoving:Connect(function(plr) killEsp(plr) end)
Players.PlayerAdded:Connect(function(plr)
    plr.CharacterRemoving:Connect(function() killEsp(plr) end)
end)

--====================================================================
-- 6. aimbot
--====================================================================

local aim = {
    target = nil, part = nil, point = nil, active = false, lost = 0,
    offset = Vector3.zero, offsetGoal = Vector3.zero, offsetAt = 0,
    vel = Vector3.zero, toggle = false, err = 0, px = 0, visAt = 0,
    gateOn = false, frames = 0, locked = 0, hidden = 0, onTarget = false,
}

-- Écart écran sous lequel on considère la visée faite : on arrête d'écrire la
-- caméra (plus de micro-tremblement) et le tir auto est autorisé.
local AIM_DEADZONE = 0.45
local lastFire = 0

local AIM_CANDIDATES = {"Head", "Hitbox", "UpperTorso", "Torso", "HumanoidRootPart", "LowerTorso"}

-- Point de visée : toujours le centre du viewport. Utiliser la position du
-- curseur quand la souris n'était pas verrouillée faisait changer la cible
-- d'une frame à l'autre (le réticule du jeu, lui, reste au centre) : « il vise
-- la tête une fois sur deux ». Un seul repère, celui du réticule.
local function crosshairPos()
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    return Vector2.new(vp.X * 0.5, vp.Y * 0.5)
end

-- FOV exprimé en pixels à 1080p, mis à l'échelle du viewport réel (1440p/4K).
local function fovPixels()
    local cam = Workspace.CurrentCamera
    local h = cam and cam.ViewportSize.Y or 1080
    return CFG.combat.fov * math.clamp(h / 1080, 0.6, 2.5)
end

-- Le même FOV converti en angle, calculé sans dépendre de pixelsPerRadian
-- (qui est déclaré plus bas : l'appeler ici donnerait un nil).
local function fovRad(cam)
    if not cam then return math.rad(25) end
    local h = math.max(cam.ViewportSize.Y, 1)
    local tanHalf = math.max(math.tan(math.rad(cam.FieldOfView or 70) * 0.5), 0.01)
    local ppr = (h * 0.5) / tanHalf
    return math.atan(math.max(fovPixels(), 1) / ppr)
end

-- Ligne de vue partagée entre le scan et la cible collante : un raycast par
-- joueur toutes les 80 ms au lieu d'un par candidat et par frame. Stockée dans
-- `aim` (pas de local de plus : le chunk est proche de la limite des 200).
aim.los = {}

aim.losCached = function(plr, part, char)
    local c = aim.los[plr]
    local now = os.clock()
    if c and c.part == part and now - c.at < 0.08 then return c.visible end
    local visible = isVisible(part, char)
    aim.los[plr] = {part = part, at = now, visible = visible}
    return visible
end

-- Écart écran (pixels) entre un point du monde et le réticule. Ne s'appuie pas
-- sur w2s : celle-ci renvoie nil hors écran, alors que la sélection du FOV a
-- besoin d'une valeur pour chaque candidat. Un point derrière la caméra est
-- écarté (nil), un point hors viewport garde une distance exploitable.
aim.screenPx = function(cam, pos, cross)
    local sp = cam:WorldToViewportPoint(pos)
    if not sp then return nil end
    -- Z <= 0 : point derrière le plan caméra, projection inutilisable. Z très
    -- petit : cible collée à l'objectif, elle est par définition sous le
    -- réticule ; renvoyer nil ici faisait perdre les ennemis au contact.
    if sp.Z <= 0 then return nil end
    if sp.Z <= 0.25 then return 0 end
    local dx, dy = sp.X - cross.X, sp.Y - cross.Y
    return math.sqrt(dx * dx + dy * dy)
end

-- Partie réellement visée + visibilité du personnage.
-- La visibilité est évaluée AU NIVEAU DU PERSONNAGE (un seul rayon vers la
-- tête, repli sur le torse) : un chapeau ou un accessoire qui coupe le rayon
-- de la tête ne doit pas faire croire que la cible est cachée.
local function targetPart(char, root, cross)
    local mode = CFG.combat.part
    local head = char:FindFirstChild("Head") or char:FindFirstChild("Hitbox")

    local function partOK(p)
        return p ~= nil and p:IsA("BasePart") and p.Parent ~= nil
    end

    local pick
    if mode == "HumanoidRootPart" then
        pick = partOK(root) and root or nil
    elseif mode == "Head" then
        -- La tête est visée même transparente : dans beaucoup de rigs FPS le
        -- vrai hitbox tête est une partie invisible. La rejeter faisait viser
        -- le torse une fois sur deux.
        pick = partOK(head) and head or nil
        if not pick then pick = partOK(root) and root or nil end
    else
        -- Nearest : la partie la plus proche du réticule, les parties opaques
        -- comptant double (elles passent devant les hitbox invisibles).
        local bestD = math.huge
        for _, name in ipairs(AIM_CANDIDATES) do
            local p = char:FindFirstChild(name)
            if partOK(p) then
                local sp = w2s(p.Position)
                local d = sp and (sp - cross).Magnitude or math.huge
                if p.Transparency < 1 then d = d * 0.5 end
                if d < bestD then bestD, pick = d, p end
            end
        end
        if not partOK(pick) then pick = partOK(head) and head or nil end
        if not partOK(pick) then pick = partOK(root) and root or nil end
    end

    if not partOK(pick) then return nil end
    return pick
end

local function validTarget(plr)
    if plr == LP then return nil end
    if CFG.combat.teamCheck and sameTeam(plr) then return nil end
    local char, hum, root = getChar(plr)
    if not char or not root then return nil end
    -- un cadavre reste dans le monde quelques secondes : le viser faisait
    -- tourner la caméra sur un corps sans intérêt
    if hum and hum.Health <= 0 then return nil end
    return char, hum, root
end

local function aimDistanceOK(root)
    local limit = CFG.combat.aimDist > 0 and CFG.combat.aimDist or math.huge
    local cam = Workspace.CurrentCamera
    if not cam then return true end
    return (root.Position - cam.CFrame.Position).Magnitude <= limit
end

-- Écart angulaire (radians) entre l'axe caméra et une cible.
-- Le ciblage se fait en angle et non en pixels projetés : un `w2s` qui renvoie
-- nil (cible hors écran, viewport exotique, caméra pas encore à jour) faisait
-- sauter des cibles valides, et l'aimbot ne trouvait plus personne.
local function targetAngle(cam, pos)
    local d = pos - cam.CFrame.Position
    local mag = d.Magnitude
    -- Cible à moins de 15 cm de l'objectif : l'angle n'a plus de sens, on la
    -- considère sous le réticule au lieu de la jeter (ancien seuil : 0,8 stud,
    -- ce qui écartait les corps au contact).
    if mag < 0.15 then return 0 end
    return math.acos(math.clamp(cam.CFrame.LookVector:Dot(d.Unit), -1, 1))
end

-- Portée de contact. Sous cette distance le corps de l'ennemi occupe l'écran :
-- sa projection sort du FOV en pixels alors qu'il est à portée de tir. C'était
-- la cause des « ennemis proches jamais verrouillés ». Le cône s'ouvre donc
-- progressivement, du FOV normal à NEAR_DIST jusqu'à NEAR_CONE au contact.
-- Rangé dans `aim` : le chunk est déjà au plafond des variables locales.
aim.near = {dist = 22, cone = math.rad(50)}

aim.nearOK = function(cam, pos, dist)
    if not dist then
        local d = pos - cam.CFrame.Position
        dist = d.Magnitude
    end
    if dist > aim.near.dist then return false end
    local t = 1 - math.clamp(dist / aim.near.dist, 0, 1)
    local open = aim.near.cone * t
    local base = fovRad(cam)
    if open < base then open = base end
    return targetAngle(cam, pos) <= open
end

-- Au contact, l'écart en pixels ne veut plus rien dire : le corps occupe
-- l'écran et sa projection sort du viewport alors que le tir touche. Le tir
-- auto s'autorise donc sur un cône serré calculé sur la largeur réelle du
-- modèle (≈1,5 stud de rayon), jamais sur le cône large de sélection.
aim.nearHit = function(cam, pos, dist)
    if not pos then return false end
    if not dist then dist = (pos - cam.CFrame.Position).Magnitude end
    if dist > aim.near.dist then return false end
    local allow = math.clamp(math.atan(1.5 / math.max(dist, 0.4)), math.rad(2), math.rad(20))
    return targetAngle(cam, pos) <= allow
end

local function scanTarget(cam, cross)
    local bestPlr, bestPart, bestPx = nil, nil, math.huge
    local fovPx = fovPixels()
    local limit = fovRad(cam)
    local hidden = 0
    local camPos = cam.CFrame.Position
    -- Cibles : joueurs + non-joueurs (PNJ, mannequins, rigs hors Players).
    -- La purge des lignes de vue des proxies morts se fait ici : aim.los
    -- n'existe pas encore quand le module npc est construit.
    if #npc.dead > 0 then
        for i = 1, #npc.dead do aim.los[npc.dead[i]] = nil end
        npc.dead = {}
    end
    local cands = Players:GetPlayers()
    local extra = npc.refresh()
    for i = 1, #extra do cands[#cands + 1] = extra[i] end
    for _, plr in ipairs(cands) do
        local char, _, root = validTarget(plr)
        if char and aimDistanceOK(root) then
            local part = targetPart(char, root, cross)
            if part then
                -- Double porte : l'angle écarte ce qui est hors du cône
                -- (y compris derrière la caméra), les pixels écartent ce qui
                -- est dans le cône mais hors de l'écran. Le tri final est en
                -- pixels, seul repère qui corresponde à ce que l'œil voit.
                -- Au contact (nearOK) la porte pixels est ouverte : à 3 studs
                -- la cible sort du FOV en pixels tout en étant à portée de tir.
                local dist = (part.Position - camPos).Magnitude
                local near = aim.nearOK(cam, part.Position, dist)
                local ang = targetAngle(cam, part.Position)
                local px = aim.screenPx(cam, part.Position, cross)
                if near or (ang <= limit and px and px <= fovPx) then
                    -- Tête coupée par un montant, une caisse, une arme levée :
                    -- le corps reste souvent visible. Sans ce repli la cible
                    -- partait en « sans vue » et n'était jamais verrouillée.
                    local use = part
                    if not aim.losCached(plr, part, char) then
                        if root and root ~= part and root.Parent
                            and aim.losCached(plr, root, char) then
                            use = root
                        else
                            use = nil
                        end
                    end
                    if use then
                        -- Classement en pixels. Au contact, l'angle prend le
                        -- relais : un ennemi collé passe devant, c'est lui qui
                        -- tire sur toi.
                        local rank = px or 0
                        if near then rank = math.min(rank, math.deg(ang) * 8) end
                        if rank < bestPx then
                            bestPlr, bestPart, bestPx = plr, use, rank
                        end
                    else
                        hidden = hidden + 1
                    end
                end
            end
        end
    end
    -- Diagnostic : des cibles dans le FOV mais aucune ligne de vue = le
    -- raycast bloque tout, il faut décocher « Line of sight check ».
    aim.hidden = hidden
    return bestPlr, bestPart
end

local function keepLook(plr, cam, cross)
    local char, _, root = validTarget(plr)
    if not char or not aimDistanceOK(root) then return nil end

    -- Cône de rétention = FOV x 1,15 (hystérésis), pas 2x : à 2x l'aim gardait
    -- un ennemi sorti du réticule et tirait à côté de celui qu'on visait.
    local limitPx = fovPixels() * 1.15
    local limitRad = fovRad(cam) * 1.15

    local now = os.clock()
    local part = targetPart(char, root, cross)
    if not part then return nil end

    -- Même repli que le scan : la partie choisie est masquée mais le corps est
    -- visible (tête derrière une caisse, bras devant le torse).
    if part ~= root and root and root.Parent and not aim.losCached(plr, part, char)
        and aim.losCached(plr, root, char) then
        part = root
    end

    -- Occlusion : la cible est gardée ~0,22 s avant d'être lâchée. Un montant,
    -- une caisse ou un bras qui passe devant ne provoquent plus un saut de cible.
    if aim.losCached(plr, part, char) then
        aim.visAt = now
    elseif now - (aim.visAt or 0) > 0.22 then
        return nil
    end

    -- La partie déjà verrouillée est conservée tant qu'elle vit et reste dans
    -- le cône : plus de saut tête/torse entre deux frames. Au contact, cône et
    -- pixels sont ouverts (nearOK) : le verrou tenait pas sur un ennemi collé.
    local locked = aim.part
    if locked and locked.Parent and locked:IsDescendantOf(char) then
        if aim.nearOK(cam, locked.Position) then return locked end
        local lpx = aim.screenPx(cam, locked.Position, cross)
        if (lpx == nil or lpx <= limitPx)
            and targetAngle(cam, locked.Position) <= limitRad
            and aim.losCached(plr, locked, char) then
            return locked
        end
    end

    if aim.nearOK(cam, part.Position) then return part end
    local px = aim.screenPx(cam, part.Position, cross)
    if px and px > limitPx then return nil end
    if targetAngle(cam, part.Position) > limitRad then return nil end
    return part
end

local function resolveTarget(cam, cross)
    if CFG.combat.sticky and aim.target then
        local kept = keepLook(aim.target, cam, cross)
        if kept then return aim.target, kept end
    end
    return scanTarget(cam, cross)
end

local function predictPos(part, dt)
    local ok, vel = pcall(function() return part.AssemblyLinearVelocity end)
    if not ok or typeof(vel) ~= "Vector3" then
        local ok2, v2 = pcall(function() return part.Velocity end)
        vel = (ok2 and typeof(v2) == "Vector3") and v2 or Vector3.zero
    end

    -- Une cible qui marche fait 16-20 studs/s : 0.2 s d'avance = 4 studs à côté
    -- de la tête, d'où le « ça vise à côté ». On garde la vélocité brute (le
    -- lissage retardait le vecteur et faisait viser derrière une cible qui
    -- change de direction) et l'avance reste dans la fenêtre utile.
    local speed = vel.Magnitude
    aim.vel = (speed >= 2) and vel or Vector3.zero

    -- La plupart des jeux Roblox sont hitscan : toute avance est une erreur de
    -- visée. L'avance ne s'applique que si prediction > 0, plafonnée à 80 ms.
    local lead = 0
    if speed >= 2 and CFG.combat.prediction > 0 then
        lead = math.clamp(CFG.combat.prediction * 0.06, 0, 0.06)
            + math.clamp(getPing() * 0.15, 0, 0.02)
    end
    return part.Position + aim.vel * lead
end

-- Humanisation : dérive lente, jamais du bruit frame par frame (ça faisait
-- trembler le point de visée et l'aim arrivait à côté).
local function updateOffset(dt, now)
    local amt = CFG.combat.humanize
    if amt <= 0 then
        aim.offset = Vector3.zero
        return aim.offset
    end
    if now - aim.offsetAt >= 0.30 then
        aim.offsetAt = now
        local j = amt * 0.16
        aim.offsetGoal = Vector3.new(
            (math.random() - 0.5) * j,
            (math.random() - 0.5) * j,
            (math.random() - 0.5) * j)
    end
    aim.offset = aim.offset:Lerp(aim.offsetGoal, math.clamp((dt or 0.016) * 6, 0.05, 1))
    return aim.offset
end

-- Convergence exponentielle bornée : chaque frame parcourt une fraction fixe
-- de l'écart qui reste. Le pas se resserre tout seul à l'approche (un pas
-- constant tremblait autour de la cible), ne dépasse jamais l'écart (donc
-- aucun dépassement, aucune oscillation), et ne dépend pas de la frame.
-- `smooth` règle la constante de temps : 0.02 ~ 4 frames, 1.0 ~ 0.2 s.
local function convergeStep(ang, dt)
    local s = math.clamp(CFG.combat.smooth, 0.02, 1)
    -- Grand écart : la constante de temps se resserre. La cible est accrochée
    -- en deux ou trois frames au lieu de glisser un quart de seconde, et la
    -- fin de course garde le lissage réglé (pas de tremblement).
    local far = math.clamp((ang - math.rad(3)) / math.rad(25), 0, 1)
    local tau = (0.012 + 0.20 * s ^ 1.2) * (1 - 0.55 * far)
    local frame = math.clamp(dt or 0.016, 0.0005, 0.05)
    local step = ang * (1 - math.exp(-frame / tau))
    local cap = math.rad(900) * frame
    if step > cap then step = cap end
    return step
end

-- CFrame.lookAt renvoie des NaN quand la direction est colinéaire à l'axe up
-- (cible pile au-dessus ou en dessous). Un seul NaN dans cam.CFrame casse la
-- caméra pour de bon : d'où ce garde-fou.
local function lookAtSafe(from, to)
    local d = to - from
    if d.Magnitude < 1e-4 then return nil end
    d = d.Unit
    local up = Vector3.yAxis
    if math.abs(d.Y) > 0.99 then up = Vector3.xAxis end
    return CFrame.lookAt(from, from + d, up)
end

--====================================================================
-- 6b. visée souris (le point qui manquait aux FPS hitscan)
--====================================================================
-- Beaucoup de FPS Roblox calculent le tir depuis leur propre couple yaw/pitch
-- et non depuis cam.CFrame : écrire la caméra bouge l'image mais le rayon part
-- ailleurs. On écrit donc aussi les deltas souris (mousemoverel), qui passent
-- par le même chemin que la main du joueur, et on détecte automatiquement le
-- cas : si la caméra écrite à la frame N est déjà réécrite à la frame N+1,
-- le jeu ignore l'écriture et on bascule sur la souris.

local mousAim = {
    avail    = false,
    forced   = false,   -- la caméra est écrasée par le jeu -> souris obligatoire
    residual = 0,
    bad      = 0,
    goal     = nil,
    active   = false,
    remX     = 0,       -- reste fractionnaire du delta souris (voir mouseTurnTo)
    remY     = 0,
    dirX     = nil,     -- signe du dernier delta envoyé (anti-dépassement)
    dirY     = nil,
    kx       = 1,       -- calibration de la sensibilité réelle du jeu (yaw)
    ky       = 1,       -- idem (pitch)
    reqX     = 0,       -- rotation demandée la frame précédente (radians)
    reqY     = 0,
    lastCF   = nil,     -- caméra au moment où le delta a été envoyé
    dead     = 0,       -- frames sans aucune rotation obtenue
    mode     = nil,     -- "mouse" / "camera" : canal qui marche réellement
    swAt     = 0,       -- instant du dernier changement de canal (anti-va-et-vient)
    hold     = 0,       -- frames à attendre avant d'envoyer un nouveau delta
    wasHeld  = false,   -- la frame précédente a été sautée (voir mouseTurnTo)
    px       = 0,       -- écart écran mesuré en mode souris (diagnostic)
}

do
    local ok, fn = pcall(function() return mousemoverel end)
    mousAim.avail = ok and type(fn) == "function"
end

local function pixelsPerRadian(cam)
    local vp = cam.ViewportSize
    local tanHalf = math.max(math.tan(math.rad(cam.FieldOfView or 70) * 0.5), 0.01)
    local aspect = vp.X / math.max(vp.Y, 1)
    return (vp.X * 0.5) / (tanHalf * aspect), (vp.Y * 0.5) / tanHalf
end

local function aimAngles(camCF, dir)
    local rel = camCF:VectorToObjectSpace(dir.Unit)
    local yaw = math.atan2(rel.X, -rel.Z)
    local pitch = math.atan2(rel.Y, math.sqrt(rel.X * rel.X + rel.Z * rel.Z))
    return yaw, pitch
end

-- La souris est capturée par le jeu (cas des FPS) : seuls les deltas souris
-- font bouger la caméra du jeu. Hors capture, mousemoverel ne produit rien de
-- visible et c'est l'écriture directe du CFrame qui marche.
local function mouseLocked()
    local mb = UIS.MouseBehavior
    return mb == Enum.MouseBehavior.LockCenter or mb == Enum.MouseBehavior.LockCurrentPosition
end

-- Choix du canal. "Auto" prend celui qui a la preuve de fonctionner :
-- souris par défaut quand le jeu capture la souris (mousemoverel alimente son
-- propre yaw/pitch, donc son tir), caméra sinon. Les mesures de trackOverwrite
-- font basculer le choix quand un canal est ignoré.
local function mouseAimOn()
    if CFG.combat.silent then return false end
    local mode = CFG.combat.mouseAim
    if mode == "Camera" then return false end
    if mode == "Mouse" then return mousAim.avail == true end
    if not mousAim.avail or not mouseLocked() then return false end
    return mousAim.mode ~= "camera"
end

-- Mesure ce que le jeu a réellement fait de nos ordres, sur deux canaux :
--  · caméra : si le CFrame écrit à la frame précédente a été réécrit par le
--    jeu, l'écriture directe ne sert à rien -> bascule sur la souris ;
--  · souris : rotation obtenue comparée à la rotation demandée. Ça donne la
--    vraie sensibilité du jeu (elle ne vaut presque jamais pixelsPerRadian,
--    d'où les visées qui n'arrivaient jamais ou qui dépassaient) et ça détecte
--    les jeux qui ignorent mousemoverel.
local function trackOverwrite(cam, prevGoal)
    if not prevGoal then
        mousAim.bad = 0
        mousAim.residual = 0
    else
        local res = math.acos(math.clamp(cam.CFrame.LookVector:Dot(prevGoal.LookVector), -1, 1))
        mousAim.residual = res
        if res > math.rad(4) then
            mousAim.bad = mousAim.bad + 1
        else
            mousAim.bad = math.max(0, mousAim.bad - 2)
        end
        if mousAim.bad >= 10 then
            mousAim.forced = true
            -- Le jeu réécrit la caméra : la souris est le seul canal qui reste.
            -- Anti-va-et-vient : un canal ne se reprend qu'après 1,5 s, sinon
            -- deux détections contradictoires font clignoter la visée.
            local now = os.clock()
            if mousAim.mode ~= "mouse" and mousAim.avail and mouseLocked()
                and now - (mousAim.swAt or 0) > 1.5 then
                mousAim.mode, mousAim.dead, mousAim.swAt = "mouse", 0, now
            end
        end
        if mousAim.bad == 0 and mousAim.forced and res < math.rad(1) then mousAim.forced = false end
    end

    local lastCF = mousAim.lastCF
    if lastCF then
        local gotYaw, gotPitch = aimAngles(lastCF, cam.CFrame.LookVector)
        local reqYaw, reqPitch = mousAim.reqX, mousAim.reqY
        local wantYaw = math.abs(reqYaw) > math.rad(0.35)
        local wantPitch = math.abs(reqPitch) > math.rad(0.35)
        local moved
        if wantYaw or wantPitch then
            moved = (wantYaw and math.abs(gotYaw) > math.abs(reqYaw) * 0.08)
                or (wantPitch and math.abs(gotPitch) > math.abs(reqPitch) * 0.08)
            if moved then
                mousAim.dead = 0
            else
                mousAim.dead = mousAim.dead + 1
                if mousAim.dead >= 8 then
                    mousAim.dead = 0
                    local now = os.clock()
                    if now - (mousAim.swAt or 0) > 1.5 then
                        mousAim.mode, mousAim.swAt = "camera", now
                    end
                end
            end
        end
        -- sensibilité réelle : demandé / obtenu, lissé et borné
        if wantYaw and math.abs(gotYaw) > math.rad(0.02) and gotYaw * reqYaw > 0 then
            local k = reqYaw / gotYaw
            if k > 0.08 and k < 14 then
                mousAim.kx = math.clamp(mousAim.kx * (1 + (k - 1) * 0.50), 0.12, 14)
            end
        end
        if wantPitch and math.abs(gotPitch) > math.rad(0.02) and gotPitch * reqPitch > 0 then
            local k = reqPitch / gotPitch
            if k > 0.08 and k < 14 then
                mousAim.ky = math.clamp(mousAim.ky * (1 + (k - 1) * 0.50), 0.12, 14)
            end
        end
    end
    mousAim.lastCF, mousAim.reqX, mousAim.reqY = nil, 0, 0
end

-- Injection souris : deltas exacts, reste fractionnaire conservé d'une frame à
-- l'autre (mousemoverel ne prend que des entiers), sensibilité calibrée sur ce
-- que le jeu applique réellement, et plafond par appel pour que le curseur ne
-- parte pas au bord de l'écran. `snap` = première frame du verrou : le delta
-- part en une fois, la cible est accrochée immédiatement.
local function mouseTurnTo(cam, camCF, dir, dt, snap)
    if not mouseLocked() then return false end

    local yaw, pitch = aimAngles(camCF, dir)
    local ang = math.sqrt(yaw * yaw + pitch * pitch)
    if ang < math.rad(0.06) then
        mousAim.active = true
        mousAim.remX, mousAim.remY = 0, 0
        return true, 0
    end

    local ppx, ppy = pixelsPerRadian(cam)

    -- Une seule correction en vol : le jeu n'applique le delta qu'à la frame
    -- suivante. Redemander l'écart complet pendant ce temps doublait la
    -- rotation et faisait osciller la visée autour de la cible (la « précision
    -- qui manque »). On saute la frame de l'envoi, la mesure de
    -- trackOverwrite se fait juste après.
    if not snap and (mousAim.hold or 0) > 0 then
        mousAim.hold = mousAim.hold - 1
        mousAim.wasHeld = true
        mousAim.active = true
        return true, math.deg(ang)
    end
    if snap then mousAim.remX, mousAim.remY = 0, 0 end

    -- La frame sautée est récupérée ici : sinon la convergence perdait la
    -- moitié de sa vitesse et la cible mettait 0,3 s à être accrochée.
    local sdt = dt
    if mousAim.wasHeld then
        sdt = (dt or 0.016) * 2
        mousAim.wasHeld = false
    end
    local frac = snap and 1 or convergeStep(ang, sdt) / ang

    -- Anti-dépassement : si le delta précédent a fait passer la cible de
    -- l'autre côté, le pas est réduit au lieu d'osciller.
    if not snap and ((mousAim.dirX and yaw * mousAim.dirX < 0)
        or (mousAim.dirY and pitch * mousAim.dirY < 0)) then
        frac = frac * 0.45
    end
    mousAim.dirX, mousAim.dirY = yaw, pitch

    -- Plafond : en snap la cible est forcément dans le FOV, donc le delta utile
    -- ne sort pas de cette zone. Sans ce plafond, une sensibilité de jeu très
    -- supérieure à l'estimation envoyait un delta de plusieurs écrans et le
    -- verrou sautait à chaque frame. En suivi, plafond serré : le curseur ne
    -- part jamais au bord de l'écran.
    local maxPx = snap and math.max(fovPixels() * 1.6, 90)
        or math.clamp(cam.ViewportSize.Y * 0.03, 10, 60)
    local dx = math.clamp(yaw * ppx * frac * mousAim.kx + (mousAim.remX or 0), -maxPx, maxPx)
    local dy = math.clamp(-pitch * ppy * frac * mousAim.ky + (mousAim.remY or 0), -maxPx, maxPx)

    -- modf tronque vers zéro et rend la fraction avec le même signe : l'entier
    -- part au jeu, le reste attend la frame suivante.
    local ix, fx = math.modf(dx)
    local iy, fy = math.modf(dy)
    mousAim.remX, mousAim.remY = fx, fy

    if ix == 0 and iy == 0 then
        mousAim.active = true
        return true, math.deg(ang)
    end

    local ok = pcall(mousemoverel, ix, iy)
    if not ok then
        mousAim.avail, mousAim.forced = false, false
        mousAim.remX, mousAim.remY = 0, 0
        return false
    end

    -- ce qui a été demandé, en radians, pour la calibration de la frame suivante
    mousAim.lastCF = camCF
    mousAim.reqX = ix / math.max(ppx * mousAim.kx, 1)
    mousAim.reqY = -iy / math.max(ppy * mousAim.ky, 1)
    mousAim.hold = 1

    mousAim.active = true
    -- angle restant après ce pas : seul écart mesurable en mode souris, le
    -- delta n'étant applied par le jeu qu'à la frame suivante
    return true, math.deg(ang) * (1 - frac)
end

-- silent aim : redirection des rayons caméra vers la cible
local silentHook = {installed = false, blocked = false, cam = nil, view = nil, screen = nil}

local function silentRedirect(camera)
    if not CFG.combat.silent or not aim.active or not aim.point then return nil end
    local origin = camera.CFrame.Position
    local dir = aim.point - origin
    if dir.Magnitude < 0.1 then return nil end
    return origin, dir
end

local function buildRay(origin, dir, depth)
    local unit = dir.Unit
    return Ray.new(origin + unit * (tonumber(depth) or 0), unit)
end

local function installSilentHooks()
    if silentHook.installed or silentHook.blocked then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    -- marqué avant les tests : évite de retenter le hook à chaque frame
    silentHook.cam = cam
    if type(hookfunction) ~= "function" then
        silentHook.blocked = true
        return
    end

    local viewFn, screenFn
    local okv = pcall(function() viewFn = cam.ViewportPointToRay end)
    local oks = pcall(function() screenFn = cam.ScreenPointToRay end)
    if not okv or type(viewFn) ~= "function" then
        silentHook.blocked = true
        return
    end
    if not oks or type(screenFn) ~= "function" then
        silentHook.blocked = true
        return
    end

    local originalView, originalScreen
    local ok1 = pcall(function()
        originalView = hookfunction(viewFn, function(self, ...)
            local o, d = silentRedirect(self)
            if o then return buildRay(o, d, select(3, ...)) end
            return originalView(self, ...)
        end)
    end)
    local ok2 = pcall(function()
        originalScreen = hookfunction(screenFn, function(self, ...)
            local o, d = silentRedirect(self)
            if o then return buildRay(o, d, select(3, ...)) end
            return originalScreen(self, ...)
        end)
    end)

    silentHook.view = ok1 and viewFn or nil
    silentHook.screen = ok2 and screenFn or nil
    silentHook.installed = ok1 or ok2
    silentHook.blocked = not silentHook.installed
    silentHook.cam = cam
end

local function aimGate()
    if not CFG.combat.aimbot then return false end
    local mode = CFG.combat.mode
    if mode == "ADS" then
        -- verrou seulement quand tu vises ou que tu tires : plus d'aim qui
        -- accroche un ennemi alors que tu regardes ailleurs
        return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
    end
    if mode == "Hold" then
        return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
    end
    if mode == "Toggle" then
        return aim.toggle and true or false
    end
    return true
end

-- Triggerbot : un rayon part du réticule, touche un ennemi → clic. Indépendant
-- de l'aimbot (la visée peut rester 100 % manuelle), il ne touche jamais la
-- caméra et respecte le délai de tir configuré. Champ de `aim` plutôt qu'un
-- local de plus : le chunk est déjà à la limite des 200 variables locales.
aim.trigger = function(cam)
    if not CFG.combat.trigger then return end
    if type(mouse1click) ~= "function" then return end
    local now = os.clock()
    if now - lastFire < math.max(CFG.combat.fireDelay, 0.02) then return end

    -- En mode ADS on ne tire que pendant la visée ; "Always" tire en continu.
    if CFG.combat.triggerAds and CFG.combat.mode ~= "Always"
        and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        return
    end

    local vp = cam.ViewportSize
    local ray = cam:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
    local range = CFG.combat.aimDist > 0 and CFG.combat.aimDist or 1200
    local filter = {cam}
    if LP.Character then filter[#filter + 1] = LP.Character end
    rayParams.FilterDescendantsInstances = filter

    local ok, hit = pcall(function()
        return Workspace:Raycast(ray.Origin, ray.Direction * range, rayParams)
    end)
    if not ok or not hit or not hit.Instance then return end

    local model = hit.Instance:FindFirstAncestorOfClass("Model")
    local plr = model and Players:GetPlayerFromCharacter(model)
    if not plr or plr == LP then return end
    if CFG.combat.teamCheck and sameTeam(plr) then return end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end

    lastFire = now
    pcall(mouse1click)
end

-- Auto fire de l'aimbot : partagé entre la sortie normale et la sortie
-- « déjà sur la cible » (zone morte), sinon le tir mourait pile quand la
-- caméra était parfaitement alignée. `aim.onTarget` encode déjà la tolérance
-- écran (firePx), un seul endroit décide. Vérification de ligne de vue faite en
-- direct, une fois par tir : un cache de 80 ms pouvait autoriser un tir dans un
-- mur que la cible venait de rejoindre.
aim.fire = function()
    if not CFG.combat.autofire then return end
    if type(mouse1click) ~= "function" then return end
    if not aim.onTarget then return end
    if not (aim.target and aim.part and aim.part.Parent) then return end
    local now = os.clock()
    if now - lastFire < math.max(CFG.combat.fireDelay, 0.02) then return end
    if not isVisible(aim.part, aim.part.Parent) then return end
    lastFire = now
    pcall(mouse1click)
end

local function aimStep(dt)
    -- Battement de cœur de la boucle : incrémenté AVANT la gâchette, sinon un
    -- compteur figé ne distingue pas « boucle morte » de « trigger closed ».
    aim.frames = (aim.frames or 0) + 1
    aim.active = false
    aim.onTarget = false
    mousAim.active = false
    espFocus = nil
    local prevGoal = mousAim.goal
    mousAim.goal = nil

    -- Triggerbot : tourne même quand la gâchette de l'aimbot est fermée.
    do
        local camNow = Workspace.CurrentCamera
        if camNow then aim.trigger(camNow) end
    end

    if CFG.combat.silent then
        if silentHook.cam ~= Workspace.CurrentCamera then
            silentHook.installed = false
            silentHook.blocked = false
            silentHook.cam = nil
        end
        if not silentHook.installed then installSilentHooks() end
    end

    if not aimGate() then
        aim.target, aim.part, aim.point = nil, nil, nil
        aim.px, aim.err, aim.hidden = 0, 0, 0
        aim.gateOn = false
        return
    end

    -- mort / respawn : aucune écriture caméra, sinon la vue part en vrille
    -- pendant que le personnage réapparaît
    do
        local _, myHum = getChar(LP)
        if not myHum or myHum.Health <= 0 then
            aim.target, aim.part, aim.point = nil, nil, nil
            return
        end
    end

    if CFG.combat.requireEquip then
        local me = LP.Character
        if not (me and me:FindFirstChildOfClass("Tool")) then
            aim.target, aim.part, aim.point = nil, nil, nil
            return
        end
    end

    local cam = Workspace.CurrentCamera
    if not cam then return end
    trackOverwrite(cam, prevGoal)
    -- CameraType Scriptable (vue FPS custom / viewmodel) : on écrit quand même.
    -- L'écriture est faite en RenderPriority.Last, donc après le script caméra
    -- du jeu ; sinon il réécrit le CFrame juste derrière et l'aim ne tient pas.

    local cross = crosshairPos()
    local plr, part = resolveTarget(cam, cross)

    if not part then
        aim.target, aim.part, aim.point = nil, nil, nil
        aim.px, aim.err = 0, 0
        aim.gateOn = false
        return
    end
    if aim.target ~= plr then
        aim.vel = Vector3.zero
        aim.visAt = os.clock()
        -- nouveau verrou : le prochain pas part en entier (snap)
        aim.gateOn = false
    end
    aim.target, aim.part = plr, part
    aim.lost = os.clock()

    if not aim.part or not aim.part.Parent then
        aim.part, aim.point = nil, nil
        aim.px, aim.err = 0, 0
        return
    end

    espFocus = aim.target

    -- Première frame d'un verrou : le pas part en entier, la cible est
    -- accrochée tout de suite au lieu d'y glisser pendant un quart de seconde.
    local snap = not aim.gateOn

    local point = predictPos(aim.part, dt)
    aim.point = point
    aim.active = true
    aim.gateOn = true

    if CFG.combat.silent then
        mousAim.goal = nil
        aim.err = 0
        aim.onTarget = false
        aim.px = 0
        return
    end

    local camCF = cam.CFrame
    local origin = camCF.Position
    local dir = point - origin
    if dir.Magnitude < 0.6 then return end

    -- Écart écran mesuré AVANT toute correction : c'est lui qui décide si la
    -- cible est déjà sous le réticule (aucune écriture, tir autorisé) ou s'il
    -- faut tourner. Deux seuils distincts : 0,75 px = on arrête d'écrire la
    -- caméra, `firePx` = le tir est autorisé. Le second est réglable et ne
    -- descend jamais sous le premier.
    local pxNow = aim.screenPx(cam, point, cross)
    aim.px = pxNow or math.huge
    local tol = CFG.combat.firePx or 1.5
    if tol < AIM_DEADZONE then tol = AIM_DEADZONE end

    -- Déjà sous le réticule : aucune correction cette frame. Sans ce seuil la
    -- dernière fraction de degré faisait trembler la caméra en permanence.
    if aim.px <= AIM_DEADZONE then
        aim.onTarget = true
        aim.err = 0
        aim.fire()
        return
    end
    aim.onTarget = (aim.px <= tol) or aim.nearHit(cam, point)

    -- humanisation atténuée près du réticule : la dérive évite d'être lisible
    -- de loin, mais elle ne doit jamais faire rater un tir à bout portant
    local off = updateOffset(dt, os.clock())
    if off.Magnitude > 1e-4 then
        local angGoal = math.acos(math.clamp(camCF.LookVector:Dot(dir.Unit), -1, 1))
        local scale = math.clamp(angGoal / math.rad(9), 0, 1)
        if scale > 0 then
            point = point + off * scale
            aim.point = point
            dir = point - origin
        end
    end

    if mouseAimOn() then
        local turned, restDeg = mouseTurnTo(cam, camCF, dir, dt, snap)
        if turned then
            -- En mode souris la caméra n'a pas encore bougé : on garde l'écart
            -- mesuré avant le delta. Le jeu applique le mouvement à la frame
            -- suivante, et c'est cette frame-là qui autorisera le tir.
            aim.err = restDeg or 0
            aim.onTarget = (aim.px <= tol) or aim.nearHit(cam, point)
            aim.fire()
            return
        end
    end

    -- ---- rotation vers la cible ---------------------------------------
    -- Une seule écriture, exacte : caméra pointée sur la partie visée, avec un
    -- pas angulaire qui se resserre à l'approche (convergeStep). Pas de boucle
    -- pixel -> pixel : elle dépendait de w2s et du viewport, et se trompait de
    -- cible dès qu'un des deux mentait.
    local ang = math.acos(math.clamp(camCF.LookVector:Dot(dir.Unit), -1, 1))
    local step = snap and ang or convergeStep(ang, dt)

    local nextLook
    if ang <= step or ang < 1e-5 then
        nextLook = dir.Unit
    else
        local axis = camCF.LookVector:Cross(dir.Unit)
        if axis.Magnitude < 1e-6 then
            nextLook = dir.Unit
        else
            nextLook = (CFrame.fromAxisAngle(axis.Unit, step) * camCF.LookVector).Unit
        end
    end

    local nextCF = lookAtSafe(origin, origin + nextLook)
    if not nextCF then return end
    cam.CFrame = nextCF
    mousAim.goal = nextCF
    aim.locked = (aim.locked or 0) + 1

    aim.err = math.deg(ang - step)
    if aim.err < 0 then aim.err = 0 end

    -- Écart restant après écriture : la caméra est déjà à sa nouvelle pose,
    -- donc la projection est celle que le tir va réellement utiliser.
    local pxPost = aim.screenPx(cam, point, cross)
    if pxPost then aim.px = pxPost end
    aim.onTarget = (aim.px <= tol) or aim.nearHit(cam, point)
    aim.fire()
end

--====================================================================
-- 6c. farm PNJ · ramassage · espion de remotes
--====================================================================
-- Module ferme : pour les jeux RPG (Grimoires Era et assimilés) où le
-- combat passe par un remote et où les ressources tombent au sol.
-- Aucun nom de remote codé en dur : le hub espionne __namecall, tu frappes
-- une fois à la main, et le call capturé devient le slot Attaque.

local Farm = {
    mobs      = {},
    scannedAt = 0,
    target    = nil,
    attackAt  = 0,
    collectAt = 0,
    questAt   = 0,
    sellAt    = 0,
    autoAt    = 0,
    lastErr   = nil,
    spy       = {},
    spyDirty  = false,
    slots     = {attack = nil, quest = nil, sell = nil},
    selected  = nil,
    list      = nil,
    slotLbl   = nil,
    espPool   = {},
    -- Armes reconnues par mots-clés : Blox Fruits nomme ses épées Saber,
    -- Cutlass, Trident, Soul Cane… et ses fruits "<X>-<X> Fruit". Une liste
    -- plus large, sinon le farm ne s'armait jamais.
    weaponHints = {"sword", "blade", "katana", "cutlass", "saber", "trident",
                   "axe", "spear", "club", "cane", "staff", "fist", "melee",
                   "gauntlet", "dark", "claw"},
    fruitHints  = {"fruit"},
    skillAt   = 0,
    equipAt   = 0,
    mobEspAt  = 0,
    lastDist  = 0,
    -- marche : un MoveTo par `walkEvery` s, et un drapeau pour ne freiner
    -- qu'une fois à l'arrivée (MoveTo identique à la position = pathfinding
    -- relancé à chaque attaque, ce qui hachait le déplacement)
    walkAt    = 0,
    moving    = false,
    mobSkip   = {},                -- mob -> fin d'ignorance (injoignable)
    mobHold   = nil,
    mobHoldAt = 0,
    mobHoldD  = nil,
    -- œufs (Steal An Egg)
    eggs        = {},
    eggAt       = 0,
    eggScanAt   = 0,
    eggTarget   = nil,
    eggEspAt    = 0,
    eggPool     = {},
    hatchAt     = 0,
    eggSkip     = {},              -- part -> os.clock() de fin d'ignorance
    eggHold     = nil,             -- œuf visé sans progrès
    eggHoldAt   = 0,
    eggHoldD    = nil,             -- distance au dernier progrès
}

-- Le module entier vit dans un bloc : ses locales internes (helpers de scan,
-- d'action, d'espionnage) sont libérées en sortie. Seule la table Farm sort,
-- avec les points d'entrée exportés en bas de section.
do

local FARM_ATTACK = {"attack", "hit", "damage", "combat", "slash", "swing", "strike", "skill"}
local FARM_QUEST  = {"quest", "mission", "task", "claim", "reward"}
local FARM_SELL   = {"sell", "shop", "trade", "inventory"}
local MOB_PARTS   = {"HumanoidRootPart", "RootPart", "Root", "UpperTorso", "Torso", "Head", "Hitbox"}
local PICK_CHEST  = {"chest", "coffer", "crate", "treasure", "barrel"}
local PICK_ORB    = {"fruit", "orb", "coin", "gold", "crystal", "gem", "shard", "soul", "mana", "drop", "loot", "essence", "rune"}
local PICK_SKIP   = {"hitbox", "indicator", "highlight", "outline", "selection", "billboard", "effect", "particle", "beam", "trail", "glow", "prompt", "invisible"}

local function matchAny(name, keys)
    if not name then return false end
    local low = string.lower(name)
    for _, k in ipairs(keys) do
        if string.find(low, k, 1, true) then return true end
    end
    return false
end

--====================================================================
-- 6c.1 PNJ : scan, portée, visibilité
--====================================================================

local farmRay = RaycastParams.new()
farmRay.FilterType = Enum.RaycastFilterType.Exclude
farmRay.IgnoreWater = true

local function mobRoot(m)
    if not m then return nil end
    for _, n in ipairs(MOB_PARTS) do
        local p = m:FindFirstChild(n)
        if p and p:IsA("BasePart") then return p end
    end
    local pp = m.PrimaryPart
    if pp and pp:IsA("BasePart") then return pp end
    return nil
end

local function isMobModel(model)
    if not model or not model:IsA("Model") then return false end
    if model == LP.Character then return false end
    if Players:GetPlayerFromCharacter(model) then return false end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    return true
end

-- Blox Fruits (et jeux du même moule) tient ses ennemis dans une Folder
-- Workspace.Enemies : quelques centaines de modèles, contre 80k instances
-- pour un scan complet. Le générique reste le repli.
local function enemyFolder()
    local f = Workspace:FindFirstChild("Enemies")
    if f and (f:IsA("Folder") or f:IsA("Model")) then return f end
    return nil
end

-- Les ennemis Blox Fruits vivent parfois dans des sous-dossiers (île, zone) :
-- un seul niveau de descente, borné, sinon un dossier de 400 modèles suffit.
local function scanFolder(container, depth, out, seen)
    for _, child in ipairs(container:GetChildren()) do
        if #out >= 400 then return end
        if child:IsA("Model") then
            if not seen[child] and isMobModel(child) and mobRoot(child) then
                seen[child] = true
                out[#out + 1] = child
            end
        elseif depth > 0 and child:IsA("Folder") then
            scanFolder(child, depth - 1, out, seen)
        end
    end
end

local function scanMobs()
    local out, seen = {}, {}
    local folder = enemyFolder()
    if folder then
        scanFolder(folder, 1, out, seen)
        if #out > 0 then
            Farm.mobs = out
            Farm.scannedAt = os.clock()
            return out
        end
    end

    walkWorld(9000, function(d)
        if #out >= 400 then return false end
        if d:IsA("Humanoid") and d.Health > 0 then
            local model = d.Parent
            if model and not seen[model] and isMobModel(model) and mobRoot(model) then
                seen[model] = true
                out[#out + 1] = model
            end
        end
    end)
    Farm.mobs = out
    Farm.scannedAt = os.clock()
    return out
end

local function mobVisible(part)
    local cam = Workspace.CurrentCamera
    if not cam or not part then return true end
    local ch = LP.Character
    farmRay.FilterDescendantsInstances = ch and {ch, cam} or {cam}
    local origin = cam.CFrame.Position
    local dir = part.Position - origin
    local dist = dir.Magnitude
    if dist < 1e-3 then return true end
    -- départ décalé : dans un RPG vue 3e personne l'arme du joueur coupe le rayon
    local start = origin + dir.Unit * math.min(2.5, dist * 0.15)
    local hit = Workspace:Raycast(start, part.Position - start, farmRay)
    if not hit then return true end
    local inst = hit.Instance
    if inst and inst:IsDescendantOf(part.Parent) then return true end
    if inst and inst:IsA("BasePart") then
        if inst.Transparency >= 1 then return true end
        if not inst.CanCollide then return true end
    end
    return hit.Distance >= dist - 2.5
end

-- Un mob scanné il y a 0,5 s peut être mort : on revérifie la vie au moment
-- du choix, sinon le farm frappe un cadavre jusqu'au prochain scan.
local function mobAlive(m)
    if not m or not m.Parent then return false end
    local hum = m:FindFirstChildOfClass("Humanoid")
    if hum then return hum.Health > 0 end
    return m:FindFirstChild("Head") ~= nil
end

local function nearestMob(range)
    local _, _, root = getChar(LP)
    if not root then return nil end
    local skip = Farm.mobSkip
    local best, bestD
    for _, m in ipairs(Farm.mobs) do
        local hrp = mobRoot(m)
        if hrp and mobAlive(m) and not skip[m] then
            local d = (hrp.Position - root.Position).Magnitude
            if d <= range and (not bestD or d < bestD) then
                if not CFG.farm.wallCheck or mobVisible(hrp) then
                    best, bestD = m, d
                end
            end
        end
    end
    return best, bestD
end

--====================================================================
-- 6c.2 actions : clic, visée, marche, ramassage
--====================================================================

-- Équipe un outil du sac sur critère de nom. Throttlé à 1 s : EquipTool à
-- chaque frame fait clignoter l'arme et coupe le combat dans Blox Fruits.
local function equipTool(keys)
    local ch = LP.Character
    local now = os.clock()
    local held = ch and ch:FindFirstChildOfClass("Tool") or nil
    if now - Farm.equipAt < 1 then return held end
    Farm.equipAt = now
    if not ch then return nil end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    if not hum then return held end
    if held and matchAny(held.Name, keys) then return held end

    local pack = LP:FindFirstChild("Backpack")
    if pack then
        for _, t in ipairs(pack:GetChildren()) do
            if t:IsA("Tool") and matchAny(t.Name, keys) then
                pcall(function() hum:EquipTool(t) end)
                return t
            end
        end
    end
    if held then return held end
    -- repli : n'importe quel outil, mieux que les poings d'un jeu à Tool
    if pack then
        for _, t in ipairs(pack:GetChildren()) do
            if t:IsA("Tool") then
                pcall(function() hum:EquipTool(t) end)
                return t
            end
        end
    end
    return nil
end

-- Click sent to the game SANS toucher la souris du bureau : VirtualUser reçoit un
-- CaptureController, la position écran demandée, puis un ClickButton1. Le
-- `mouse1click` de l'exécuteur déplace le curseur réel (le joueur voyait sa
-- souris cliquer toute seule) et coûtait une frame par tir. Champ de `Farm`
-- plutôt qu'un local de plus : le chunk est au plafond des variables locales.
Farm.click = function(screenPos)
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
    local at = screenPos or Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local VU = cloneref(game:GetService("VirtualUser"))

    pcall(function() VU:CaptureController() end)
    -- SetMouseLocation n'existe pas dans toutes les builds : pcall séparé,
    -- sinon une méthode absente emportait le clic avec elle
    pcall(function() VU:SetMouseLocation(math.floor(at.X), math.floor(at.Y)) end)
    local ok = pcall(function() VU:ClickButton1(at, Enum.UserInputType.MouseButton1) end)
    if not ok then pcall(function() VU:ClickButton1(at) end) end
    return true
end

-- Second chemin de clic : SendMouseButtonEvent entre dans le pipeline d'input
-- du client par la même porte qu'une souris physique. Blox Fruits arme son
-- attaque sur cet événement, pas sur ClickButton1 : c'est le clic qui manquait,
-- le farm envoyait un Activate que le jeu ignorait.
Farm.clickMouse = function(screenPos)
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
    local at = screenPos or Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local x, y = math.floor(at.X), math.floor(at.Y)
    return (pcall(function()
        local VIM = cloneref(game:GetService("VirtualInputManager"))
        VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
        VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end))
end

-- Touche envoyée dans l'InputContext du jeu : `keypress` de l'exécuteur passe
-- par le clavier système (focus volé au jeu quand la fenêtre n'est pas active).
Farm.key = function(name)
    local kc = Enum.KeyCode[string.upper(name)]
    if not kc then return false end
    return (pcall(function()
        local VIM = cloneref(game:GetService("VirtualInputManager"))
        VIM:SendKeyEvent(true, kc, false, game)
        VIM:SendKeyEvent(false, kc, false, game)
    end))
end

local function mobClick(mob)
    -- épée d'abord (dégâts stables), fruit en repli
    local tool = equipTool(Farm.weaponHints) or equipTool(Farm.fruitHints)
    local mode = CFG.farm.clickMode or "Both"

    -- Activate = clic côté Tool, traité par le jeu sans passer par l'écran
    if tool and (mode == "Activate" or mode == "Both") then
        pcall(function() tool:Activate() end)
    end

    -- Click réel projeté sur la tête de la cible (pas au centre de l'écran :
    -- la caméra du farm n'est pas forcément alignée au pixel). Deux passages :
    -- Blox Fruits avale l'input qui tombe pendant l'animation d'équipement.
    if mode == "Click" or mode == "Both" then
        local head = mob and (mob:FindFirstChild("Head") or mobRoot(mob)) or nil
        local screen = head and w2s(head.Position) or nil
        Farm.clickMouse(screen)
        Farm.click(screen)
        Farm.clickMouse(screen)
    end

    -- compétences de fruit : Z / X / C, throttlées, fruit en main uniquement
    if tool and matchAny(tool.Name, Farm.fruitHints) then
        local now = os.clock()
        if now - Farm.skillAt >= 0.8 and not UIS:GetFocusedTextBox() then
            Farm.skillAt = now
            for _, k in ipairs({"z", "x", "c"}) do Farm.key(k) end
        end
    end
    return true
end

local function mobAim(m)
    local cam = Workspace.CurrentCamera
    if not cam or not m then return end
    -- l'aimbot joueur a la priorité : on ne lui vole pas la caméra
    if aim.target then return end
    local head = m:FindFirstChild("Head") or mobRoot(m)
    if not head then return end
    local pos = cam.CFrame.Position
    local dir = head.Position - pos
    if dir.Magnitude < 0.5 then return end
    local look = CFrame.lookAt(pos, head.Position)
    if look ~= look then return end
    cam.CFrame = look
end

-- Freine une seule fois : un MoveTo répété sur la position courante relance le
-- pathfinding à chaque attaque et hache le déplacement.
Farm.stop = function()
    if not Farm.moving then return end
    Farm.moving = false
    local _, hum, root = getChar(LP)
    if hum and root then pcall(function() hum:MoveTo(root.Position) end) end
end

local function mobWalk(m)
    local _, hum, root = getChar(LP)
    local hrp = mobRoot(m)
    if not hrp then return end
    local now = os.clock()
    local every = math.clamp(CFG.farm.walkEvery or 0.25, 0.1, 1)
    if now - Farm.walkAt < every then return end
    Farm.walkAt = now

    if CFG.farm.tp and root then
        -- 3 studs behind the target : on arrive derrière, jamais dans le
        -- modèle. La vitesse est remise à zéro, sinon le perso glisse hors de
        -- portée au tick suivant et le coup part dans le vide.
        local away = root.Position - hrp.Position
        if away.Magnitude < 1e-3 then away = Vector3.new(0, 0, 1) end
        local spot = hrp.Position + away.Unit * 3
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = CFrame.lookAt(spot, hrp.Position)
        end)
        Farm.moving = false
        return
    end
    if not hum or not root then return end

    -- Point d'arrivée à portée de frappe, jamais sur la cible : MoveTo vers la
    -- position exacte du mob le traversait et sortait de l'épée.
    local hit = math.clamp(CFG.farm.hitRange or 14, 4, 40)
    local delta = hrp.Position - root.Position
    local goal = hrp.Position
    if delta.Magnitude > 1e-3 then
        goal = hrp.Position - delta.Unit * math.max(hit - 4, 2)
    end
    pcall(function() hum:MoveTo(goal) end)
    Farm.moving = true
end

-- Une ressource ramassable n'est pas toujours une BasePart : un fruit Blox
-- Fruits est un Tool posé au sol, un coffre souvent un Model. On descend
-- jusqu'à une partie réelle pour le contact et la distance.
local function pickupPart(d)
    if d:IsA("BasePart") then return d end
    if d:IsA("Tool") or d:IsA("Model") then
        local h = d:FindFirstChild("Handle")
        if h and h:IsA("BasePart") then return h end
        if d.PrimaryPart then return d.PrimaryPart end
        local p = d:FindFirstChildWhichIsA("BasePart", true)
        if p then return p end
    end
    return nil
end

-- Parcours borné : Workspace:GetDescendants() construisait la liste complète
-- (dizaines de milliers d'instances sur une map de RPG) à chaque cycle de
-- collecte — c'était le gros gel du farm. 3000 nœuds suffisent pour les fruits
-- et les coffres, qui sont tous dans les deux premiers niveaux.
local function findPickup(kind, range)
    local _, _, root = getChar(LP)
    if not root then return nil end
    local keys = (kind == "chest") and PICK_CHEST or PICK_ORB
    local best, bestD
    walkWorld(3000, function(d)
        if not matchAny(d.Name, keys) or matchAny(d.Name, PICK_SKIP) then return end
        local part = pickupPart(d)
        if not part then return end
        -- le sac et l'équipement du joueur ne sont pas des ressources, et un
        -- PNJ qui porte le mot "fruit" dans son nom n'est pas un fruit
        if part:IsDescendantOf(LP) then return end
        if part.Parent and part.Parent:FindFirstChildOfClass("Humanoid") then return end
        local dist = (part.Position - root.Position).Magnitude
        if dist <= range and (not bestD or dist < bestD) then
            best, bestD = part, dist
        end
    end)
    return best, bestD
end

local function touchPart(part)
    local _, _, root = getChar(LP)
    if not root or not part then return false end
    if type(firetouchinterest) == "function" then
        local ok = pcall(function()
            firetouchinterest(root, part, 0)
            firetouchinterest(root, part, 1)
        end)
        if ok then return true end
    end
    if CFG.collect.tp then
        return (pcall(function() root.CFrame = part.CFrame end))
    end
    return false
end

--====================================================================
-- 6c.3 remotes : capture __namecall, rejeu avec la cible
--====================================================================

local function spyDescribe(v)
    local t = typeof(v)
    if t == "Instance" then
        return {k = "inst", cls = v.ClassName, orig = v}
    elseif t == "string" then
        return {k = "str", v = v}
    elseif t == "number" then
        return {k = "num", v = v}
    elseif t == "boolean" then
        return {k = "bool", v = v}
    elseif t == "EnumItem" then
        return {k = "enum", v = v}
    elseif t == "table" then
        return {k = "tbl", v = v}
    end
    return {k = "raw", v = v}
end

local function spyPath(path)
    local node = game
    for seg in string.gmatch(path, "[^%.]+") do
        if not node then return nil end
        node = node:FindFirstChild(seg)
    end
    return node
end

local function spyTarget(mob)
    if not mob then return nil end
    local shape = CFG.farm.shape
    if shape == "Character" then return mob end
    if shape == "HumanoidRootPart" then return mobRoot(mob) end
    if shape == "Head" then return mob:FindFirstChild("Head") end
    return mob:FindFirstChildOfClass("Humanoid")
end

local function spyReplay(slot, mob)
    if not slot then return false end
    local remote = spyPath(slot.name)
    if not remote then
        Farm.lastErr = "remote not found : " .. tostring(slot.name)
        return false
    end

    local args, n = {}, 0
    for i = 1, #slot.args do
        local d = slot.args[i]
        local v
        if d.k == "inst" then
            v = spyTarget(mob) or d.orig or remote
        elseif d.k == "str" or d.k == "num" or d.k == "bool" or d.k == "enum" then
            v = d.v
        elseif d.k == "tbl" then
            v = d.v or {}
        else
            v = d.v
        end
        n = n + 1
        args[n] = v
    end

    if slot.method == "InvokeServer" then
        return (pcall(function() return remote:InvokeServer(table.unpack(args, 1, n)) end))
    end
    return (pcall(function() remote:FireServer(table.unpack(args, 1, n)) end))
end

local spyHook = {installed = false, old = nil, err = nil}

local function spyPush(remote, method, packed)
    local args = {}
    for i = 1, packed.n do
        args[i] = spyDescribe(packed[i])
    end
    table.insert(Farm.spy, 1, {
        name   = remote:GetFullName(),
        short  = remote.Name,
        method = method,
        args   = args,
        at     = os.clock(),
    })
    while #Farm.spy > 40 do table.remove(Farm.spy) end
    Farm.spyDirty = true
end

local function spyWrap(fn)
    if type(newcclosure) == "function" then
        local ok, w = pcall(newcclosure, fn)
        if ok and w then return w end
    end
    return fn
end

local function installSpy()
    if spyHook.installed then return true end
    if type(hookmetamethod) ~= "function" then
        spyHook.err = "hookmetamethod missing from the executor"
        return false
    end
    if type(getnamecallmethod) ~= "function" then
        spyHook.err = "getnamecallmethod missing from the executor"
        return false
    end
    local ok, err = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", spyWrap(function(self, ...)
            local method = getnamecallmethod()
            if CFG.spy.enabled
                and (method == "FireServer" or method == "InvokeServer")
                and typeof(self) == "Instance"
                and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
                pcall(spyPush, self, method, table.pack(...))
            end
            return old(self, ...)
        end))
        spyHook.old = old
    end)
    spyHook.installed = ok
    spyHook.err = ok and nil or tostring(err)
    return ok
end

local function removeSpy()
    if not spyHook.installed then return end
    if spyHook.old and type(hookmetamethod) == "function" then
        pcall(hookmetamethod, game, "__namecall", spyHook.old)
    end
    spyHook.installed = false
end

local function shortArgs(args)
    local out = {}
    for i = 1, math.min(#args, 4) do
        local d = args[i]
        if d.k == "inst" then
            out[#out + 1] = d.cls or "Instance"
        elseif d.k == "num" then
            out[#out + 1] = tostring(d.v)
        elseif d.k == "str" then
            out[#out + 1] = string.format("%q", tostring(d.v):sub(1, 10))
        elseif d.k == "bool" then
            out[#out + 1] = tostring(d.v)
        else
            out[#out + 1] = d.k
        end
    end
    return table.concat(out, ", ")
end

local function assignSlot(slot, entry)
    if not entry then
        Farm.lastErr = "no call selected: click a row in the list"
        return
    end
    Farm.slots[slot] = {name = entry.name, label = entry.short, method = entry.method, args = entry.args}
    Farm.lastErr = string.format("%s ← %s", slot, entry.short)
    Farm.spyDirty = true
end

local function testRemote()
    local mob = nearestMob(CFG.farm.range)
    if not mob then
        Farm.lastErr = "no target in range"
        return
    end
    if Farm.slots.attack then
        local ok = spyReplay(Farm.slots.attack, mob)
        Farm.lastErr = ok and ("remote ok → " .. mob.Name) or "remote refused (mauvais argument ?)"
    else
        pcall(mobClick, mob)
        Farm.lastErr = "no remote assigned · click sent"
    end
end

-- liste des calls capturés dans la page Remotes
local function refreshSpyList()
    Farm.spyDirty = false
    local list = Farm.list
    if list and list.Parent then
        for _, c in ipairs(list:GetChildren()) do
            if c:IsA("TextButton") then c:Destroy() end
        end
        local shown = 0
        for _, e in ipairs(Farm.spy) do
            if shown >= 7 then break end
            shown = shown + 1
            local b = make("TextButton", {
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundColor3 = (Farm.selected == e) and C.purple or C.panel2,
                BackgroundTransparency = 0.12,
                Text = string.format("%s · %s(%s)", e.short, e.method, shortArgs(e.args)),
                Font = Enum.Font.Code,
                TextSize = 10,
                TextColor3 = C.white,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                AutoButtonColor = false,
                BorderSizePixel = 0,
            }, list)
            round(b, 6)
            b.MouseButton1Click:Connect(function()
                Farm.selected = e
                Farm.spyDirty = true
            end)
        end
    end
    if Farm.slotLbl and Farm.slotLbl.Parent then
        Farm.slotLbl.Text = string.format("Attack: %s\nQuest: %s\nSell: %s",
            Farm.slots.attack and (Farm.slots.attack.label or Farm.slots.attack.name) or "—",
            Farm.slots.quest and (Farm.slots.quest.label or Farm.slots.quest.name) or "—",
            Farm.slots.sell and (Farm.slots.sell.label or Farm.slots.sell.name) or "—")
    end
    if Farm.listHint and Farm.listHint.Parent then
        if #Farm.spy == 0 then
            Farm.listHint.Text = "no call captured · enable the spy, then hit a mob by hand"
            Farm.listHint.TextColor3 = C.muted
        elseif Farm.selected then
            Farm.listHint.Text = string.format("selection : %s · %s", Farm.selected.short, Farm.selected.method)
            Farm.listHint.TextColor3 = C.cyan
        else
            Farm.listHint.Text = string.format("%d call(s) captured · click a row", #Farm.spy)
            Farm.listHint.TextColor3 = C.white
        end
    end
end

--====================================================================
-- 6c.4 boucles
--====================================================================

local function farmStep()
    local t = os.clock()
    if t - Farm.attackAt < math.clamp(CFG.farm.interval, 0.05, 2) then return end
    Farm.attackAt = t

    if #Farm.mobs == 0 or t - Farm.scannedAt > 1.5 then pcall(scanMobs) end

    local skip = Farm.mobSkip
    for m, untilAt in pairs(skip) do
        if t >= untilAt then skip[m] = nil end
    end

    local hit = math.clamp(CFG.farm.hitRange or 14, 4, 40)

    local mob, dist = nearestMob(CFG.farm.range)
    Farm.target = mob
    if not mob then
        Farm.stop()
        Farm.mobHold = nil
        -- Rien à portée : on va chercher la cible la plus proche, même très
        -- loin. 2000 studs couvre une île entière de Blox Fruits ; l'ancien
        -- rayon ×4 laissait le farm planté dès que les mobs sortaient du
        -- périmètre de scan.
        local far, farD = nearestMob(math.max(CFG.farm.range * 4, 2000))
        Farm.target = far
        if far then
            mobWalk(far)
            Farm.lastErr = string.format("closing in on → %s (%dm)", far.Name, math.floor(farD or 0))
        else
            Farm.lastErr = "no target · waiting for spawn"
        end
        return
    end

    -- cible qui ne se rapproche plus : derrière un mur, sur une autre île, ou
    -- dans une zone fermée. Ignorée 20 s, sinon le farm poussait dans le vide.
    if Farm.mobHold ~= mob then
        Farm.mobHold, Farm.mobHoldAt, Farm.mobHoldD = mob, t, dist
    elseif Farm.mobHoldD and dist < Farm.mobHoldD - 3 then
        Farm.mobHoldAt, Farm.mobHoldD = t, dist
    elseif dist > hit and t - Farm.mobHoldAt > 8 then
        skip[mob] = t + 20
        Farm.mobHold = nil
        Farm.lastErr = "target unreachable · skipped 20 s"
        return
    end

    Farm.lastDist = dist or 0
    if CFG.farm.aim then mobAim(mob) end

    -- Hors de portée : on approche, toujours. Avant, le farm frappait à 200
    -- studs (le coup ne touchait rien) et avait l'air de ne rien faire. C'est
    -- mobWalk qui choisit tp ou MoveTo, selon CFG.farm.tp.
    if dist and dist > hit then
        mobWalk(mob)
        Farm.lastErr = string.format("closing in on → %s (%dm)", mob.Name, math.floor(dist))
        return
    end

    -- arrivé à portée : on coupe la marche UNE fois, sinon le perso continue
    -- de traverser le mob et sort de la portée de l'épée
    Farm.stop()
    if CFG.farm.mode ~= "Remote" then mobClick(mob) end
    if CFG.farm.mode ~= "Click" and Farm.slots.attack then spyReplay(Farm.slots.attack, mob) end
    Farm.lastErr = string.format("hit → %s (%dm)", mob.Name, math.floor(dist or 0))
end

-- Blox Fruits passe presque tout par un seul remote (CommF_) : c'est le
-- premier argument string qui dit la nature de l'action. On lit donc les
-- arguments capturés, pas seulement le nom du remote.
local function slotFor(e)
    local n = string.lower(e.short or "")
    if matchAny(n, FARM_ATTACK) then return "attack" end
    if matchAny(n, FARM_QUEST) then return "quest" end
    if matchAny(n, FARM_SELL) then return "sell" end
    for _, a in ipairs(e.args or {}) do
        if a.k == "str" and type(a.v) == "string" then
            local s = string.lower(a.v)
            if matchAny(s, {"startquest", "quest", "claim", "reward"}) then return "quest" end
            if matchAny(s, FARM_SELL) or s == "loadinventory" or s == "buyitem" then return "sell" end
            if matchAny(s, FARM_ATTACK) then return "attack" end
        end
    end
    return nil
end

local function autoAssignStep()
    if not CFG.farm.autoSlot then return end
    local t = os.clock()
    if t - Farm.autoAt < 1 then return end
    Farm.autoAt = t
    for _, e in ipairs(Farm.spy) do
        local slot = slotFor(e)
        if slot and not Farm.slots[slot] then
            Farm.slots[slot] = {name = e.name, label = e.short, method = e.method, args = e.args}
            Farm.spyDirty = true
        end
    end
end

local function collectStep()
    local t = os.clock()
    if t - Farm.collectAt < math.clamp(CFG.collect.every, 0.5, 3) then return end
    Farm.collectAt = t

    if CFG.collect.chest then
        local p = findPickup("chest", CFG.collect.chestRange)
        if p then touchPart(p) return end
    end
    if CFG.collect.orb then
        local p = findPickup("orb", CFG.collect.orbRange)
        if p then touchPart(p) end
    end
end

local function questSellStep()
    local t = os.clock()
    if CFG.farm.autoQuest and Farm.slots.quest and t - Farm.questAt >= CFG.farm.questEvery then
        Farm.questAt = t
        spyReplay(Farm.slots.quest, Farm.target)
    end
    if CFG.farm.autoSell and Farm.slots.sell and t - Farm.sellAt >= CFG.farm.sellEvery then
        Farm.sellAt = t
        spyReplay(Farm.slots.sell, nil)
    end
end

local function farmTick()
    if CFG.farm.enabled then
        -- mode œufs : le scan de mobs ne sert à rien, on le saute
        if CFG.farm.eggs then pcall(Farm.eggStep) else pcall(farmStep) end
    end
    if (CFG.farm.enabled and not CFG.farm.eggs) or CFG.mobEsp.enabled then
        -- 1 scan/s : la folder Enemies fait quelques centaines de modèles,
        -- chaque passe appelle FindFirstChildOfClass sur chacun
        if os.clock() - Farm.scannedAt > 1.0 then pcall(scanMobs) end
    end
    if CFG.collect.enabled and not CFG.farm.eggs then pcall(collectStep) end
    pcall(questSellStep)
    pcall(autoAssignStep)
    if Farm.spyDirty then pcall(refreshSpyList) end
end

--====================================================================
-- 6c.5 NPC ESP (via la couche Draw : native ou CoreGui)
--====================================================================

local function mobEspAt(i)
    local e = Farm.espPool[i]
    if not e then
        e = {box = Draw.new("Square"), text = Draw.new("Text")}
        -- Filled=false d'abord : la couche dessine le contour, pas le fond.
        -- Transparency=0 après, sinon le contour reste invisible.
        e.box:set({Thickness = 1, Filled = false, Color = C.cyan})
        e.box:set({Transparency = 0})
        e.text:set({Size = CFG.mobEsp.textSize, Center = true, Outline = true, Color = C.white})
        e.text:set({Transparency = 0})
        Farm.espPool[i] = e
    end
    return e
end

local function hideMobEspFrom(i)
    for j = i, #Farm.espPool do
        Farm.espPool[j].box:set({Visible = false})
        Farm.espPool[j].text:set({Visible = false})
    end
end

local function renderMobEsp()
    local _, _, myRoot = getChar(LP)
    if not CFG.mobEsp.enabled or not myRoot then
        if #Farm.espPool > 0 then hideMobEspFrom(1) end
        return
    end
    -- 400 mobs x 2 projections à 144 Hz faisait ramer l'ESP : 20 Hz suffit
    local now = os.clock()
    if now - Farm.mobEspAt < 0.05 then return end
    Farm.mobEspAt = now
    local used = 0
    for _, mob in ipairs(Farm.mobs) do
        -- plafond : 90 boîtes x 2 formes = 180 traits, sous le budget Drawing
        if used >= 90 then break end
        -- déjà dessiné (boîte + vie + distance) par la couche joueur : deux ESP
        -- sur le même modèle produisaient des cadres superposés. Si la couche
        -- joueur est éteinte, l'ESP PNJ reprend la main sur ces modèles.
        local covered = CFG.visuals.enabled and npc.cover and npc.cover[mob]
        local hrp = (not covered) and mobRoot(mob) or nil
        local head = hrp and (mob:FindFirstChild("Head") or hrp) or nil
        if hrp and head then
            local d = (hrp.Position - myRoot.Position).Magnitude
            if d <= CFG.mobEsp.range then
                local a = w2s(head.Position + Vector3.new(0, 1.2, 0))
                local b = w2s(hrp.Position - Vector3.new(0, 2.6, 0))
                if a and b then
                    used = used + 1
                    local e = mobEspAt(used)
                    local h = math.abs(b.Y - a.Y)
                    local w = math.max(h * 0.55, 18)
                    e.box:set({
                        Visible = true,
                        Position = Vector2.new(a.X - w * 0.5, a.Y),
                        Size = Vector2.new(w, h),
                        Color = (Farm.target == mob) and C.purple or C.cyan,
                        Transparency = 0,
                    })
                    e.text:set({
                        Visible = true,
                        Position = Vector2.new(a.X, a.Y - 15),
                        Text = string.format("%s  %dm", mob.Name, math.floor(d)),
                        Size = CFG.mobEsp.textSize,
                        Transparency = 0,
                    })
                end
            end
        end
    end
    hideMobEspFrom(used + 1)
end

local function clearMobEsp()
    for _, e in ipairs(Farm.espPool) do
        e.box:remove()
        e.text:remove()
    end
    Farm.espPool = {}
end

--====================================================================
-- 6c.6 œufs (Steal An Egg)
--====================================================================
-- Un œuf est un Model/Part/Tool nommé *egg*/*nest* posé dans le monde, ramassé
-- soit par ProximityPrompt (le cas courant), soit au contact. Rien ici ne
-- dépend d'un remote précis : si le jeu attend un call, l'espion de la page
-- Remotes le capture et le slot Attaque le rejoue.

-- Le module entier vit dans sa propre fonction : Luau compte les registres
-- locaux par fonction, pas par bloc — le chunk principal était au plafond des
-- 200, et chaque local ajouté ici faisait refuser la compilation
-- (« Out of local registers when trying to allocate scanEggs »).
Farm.eggMod = (function()

local EGG_HINTS = {"egg", "oeuf", "nest", "nest", "incubat"}
local EGG_SKIP  = {"eggplant", "eggshell", "egg shell"}

local function eggPart(o)
    if o:IsA("BasePart") then return o end
    if o:IsA("Model") or o:IsA("Tool") or o:IsA("Accessory") then
        local pp = o.PrimaryPart
        if pp then return pp end
        return o:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function scanEggs()
    local _, _, root = getChar(LP)
    if not root then
        Farm.eggs = {}
        Farm.eggScanAt = os.clock()
        return Farm.eggs
    end
    local out, seen = {}, {}
    walkWorld(5000, function(d)
        if #out >= 120 then return false end
        if not matchAny(d.Name, EGG_HINTS) or matchAny(d.Name, EGG_SKIP) then return end
        if d:FindFirstChildOfClass("Humanoid") then return end
        local part = eggPart(d)
        if not part or seen[part] then return end
        if part:IsDescendantOf(LP) then return end
        seen[part] = true
        out[#out + 1] = {
            part  = part,
            model = d,
            -- un Tool rend son Handle : on garde le nom lisible du modèle
            label = (part.Name ~= "Handle" and part.Name) or d.Name,
            dist  = (part.Position - root.Position).Magnitude,
        }
    end)
    table.sort(out, function(a, b) return a.dist < b.dist end)
    Farm.eggs = out
    Farm.eggScanAt = os.clock()
    return out
end

-- Prompt d'abord (le serveur le traite comme un clic joueur), puis repli sur
-- InputHoldBegin/End quand l'exécuteur n'expose pas fireproximityprompt.
local function firePrompt(inst)
    if not inst then return false end
    local prompt = inst
    if not prompt:IsA("ProximityPrompt") then
        prompt = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
    end
    if not prompt or not prompt.Enabled then return false end

    if type(fireproximityprompt) == "function" then
        if pcall(fireproximityprompt, prompt) then return true end
    end
    local ok = pcall(function() prompt:InputHoldBegin() end)
    if not ok then return false end
    local hold = math.clamp(tonumber(prompt.HoldDuration) or 0, 0, 3)
    task.delay(hold + 0.05, function()
        pcall(function() prompt:InputHoldEnd() end)
    end)
    return true
end

local function eggStep()
    local t = os.clock()
    local _, hum, root = getChar(LP)
    if not root then return end

    -- 1 scan toutes les 1,2 s, jamais « parce que la liste est vide » : sans
    -- œuf en vue, un scan par tick (8/s) sur 5000 nœuds faisait ramer le jeu
    if t - Farm.eggScanAt > 1.2 then pcall(scanEggs) end

    local range = CFG.farm.range or 250
    local skip = Farm.eggSkip
    for part, untilAt in pairs(skip) do
        if t >= untilAt then skip[part] = nil end
    end

    local best, bestD
    for _, e in ipairs(Farm.eggs) do
        local part = e.part
        if part and part.Parent and not skip[part] then
            local d = (part.Position - root.Position).Magnitude
            if d <= range and (not bestD or d < bestD) then
                best, bestD = e, d
            end
        end
    end
    Farm.eggTarget = best
    if not best then
        Farm.stop()
        Farm.eggHold = nil
        Farm.lastErr = "no egg in range · waiting for spawn"
        return
    end

    -- même œuf visé 10 s sans se rapprocher : il est derrière un mur ou dans
    -- une base fermée. On l'ignore 30 s au lieu de pousser contre la paroi.
    if Farm.eggHold ~= best.part then
        Farm.eggHold, Farm.eggHoldAt, Farm.eggHoldD = best.part, t, bestD
    elseif Farm.eggHoldD and bestD < Farm.eggHoldD - 3 then
        Farm.eggHoldAt, Farm.eggHoldD = t, bestD
    elseif t - Farm.eggHoldAt > 10 then
        skip[best.part] = t + 30
        Farm.eggHold = nil
        Farm.lastErr = "egg unreachable · skipped 30 s"
        return
    end

    local reach = math.clamp(CFG.farm.hitRange or 12, 4, 40)
    if bestD > reach then
        Farm.eggAt = t
        local delta = best.part.Position - root.Position
        local goal = best.part.Position
        if delta.Magnitude > 1e-3 then
            goal = best.part.Position - delta.Unit * math.max(reach - 4, 2)
        end
        if CFG.farm.tp and hum then
            pcall(function() root.CFrame = CFrame.lookAt(goal, best.part.Position) end)
            Farm.moving = false
        elseif CFG.farm.walk and hum and t - Farm.walkAt >= math.clamp(CFG.farm.walkEvery or 0.2, 0.1, 1) then
            Farm.walkAt = t
            pcall(function() hum:MoveTo(goal) end)
            Farm.moving = true
        end
        Farm.lastErr = string.format("closing in on egg → %s (%dm)", best.label, math.floor(bestD))
        return
    end

    Farm.stop()
    -- un prompt toutes les 0,35 s : 8 par seconde sur le même œuf se faisait
    -- jeter par le rate-limit du serveur sans rien ramasser
    if t - Farm.eggAt < 0.35 then return end
    Farm.eggAt = t
    local name = best.label
    if CFG.farm.prompts and (firePrompt(best.part) or firePrompt(best.model)) then
        Farm.lastErr = "prompt egg → " .. name
    else
        pcall(touchPart, best.part)
        Farm.lastErr = "contact egg → " .. name
    end

    -- hatch : renvoie le prompt sur les œufs posés autour du joueur (base),
    -- une fois par seconde, sans re-scanner le monde
    if CFG.farm.hatch and t - Farm.hatchAt >= 1 then
        Farm.hatchAt = t
        for _, e in ipairs(Farm.eggs) do
            local part = e.part
            if part and part.Parent then
                if (part.Position - root.Position).Magnitude <= 20 then firePrompt(part) end
            end
        end
    end
end

local function eggEspAt(i)
    local e = Farm.eggPool[i]
    if not e then
        e = {box = Draw.new("Square"), text = Draw.new("Text")}
        e.box:set({Thickness = 1, Filled = false, Color = C.green})
        e.box:set({Transparency = 0})
        e.text:set({Size = CFG.mobEsp.textSize, Center = true, Outline = true, Color = C.white})
        e.text:set({Transparency = 0})
        Farm.eggPool[i] = e
    end
    return e
end

local function renderEggEsp()
    if not CFG.farm.eggs then
        for _, e in ipairs(Farm.eggPool) do
            e.box:set({Visible = false})
            e.text:set({Visible = false})
        end
        return
    end
    local _, _, root = getChar(LP)
    if not root then return end
    local now = os.clock()
    if now - Farm.eggEspAt < 0.06 then return end
    Farm.eggEspAt = now

    local range = CFG.farm.range or 250
    local used = 0
    for _, e in ipairs(Farm.eggs) do
        if used >= 40 then break end
        local part = e.part
        if part and part.Parent then
            local d = (part.Position - root.Position).Magnitude
            if d <= range then
                local s = w2s(part.Position)
                if s then
                    used = used + 1
                    local o = eggEspAt(used)
                    o.box:set({
                        Visible = true,
                        Position = Vector2.new(s.X - 17, s.Y - 17),
                        Size = Vector2.new(34, 34),
                        Color = (Farm.eggTarget and Farm.eggTarget.part == part) and C.purple or C.green,
                        Transparency = 0,
                    })
                    o.text:set({
                        Visible = true,
                        Position = Vector2.new(s.X, s.Y - 25),
                        Text = string.format("%s  %dm", e.label or part.Name, math.floor(d)),
                        Size = CFG.mobEsp.textSize,
                        Transparency = 0,
                    })
                end
            end
        end
    end
    for j = used + 1, #Farm.eggPool do
        Farm.eggPool[j].box:set({Visible = false})
        Farm.eggPool[j].text:set({Visible = false})
    end
end

local function clearEggEsp()
    for _, e in ipairs(Farm.eggPool) do
        e.box:remove()
        e.text:remove()
    end
    Farm.eggPool = {}
end

return {
    step   = eggStep,
    render = renderEggEsp,
    clear  = clearEggEsp,
}
end)()

Farm.eggStep      = Farm.eggMod.step
Farm.renderEggEsp = Farm.eggMod.render
Farm.clearEggEsp  = Farm.eggMod.clear

-- exports du module : seuls ces points d'entrée sont utilisés ailleurs
Farm.scanMobs       = scanMobs
Farm.nearestMob     = nearestMob
Farm.mobRoot        = mobRoot
Farm.installSpy     = installSpy
Farm.removeSpy      = removeSpy
Farm.assignSlot     = assignSlot
Farm.testRemote     = testRemote
Farm.refreshSpyList = refreshSpyList
Farm.spyHook        = spyHook
Farm.farmTick       = farmTick
Farm.renderMobEsp   = renderMobEsp
Farm.clearMobEsp    = clearMobEsp

end

--====================================================================
-- 7. movement — et toute la seconde moitié, dans sa propre fonction
--====================================================================
-- Luau compte les variables locales par fonction, plafond 200. La première
-- moitié du chunk en déclare déjà ~140 : l'exécuteur refusait la compilation
-- (« Out of local registers when trying to allocate scanEggs ») dès qu'une
-- section ajoutait ses locals au même registre. Tout ce qui suit vit donc
-- dans sa propre fonction : ses locales repartent de zéro, et la première
-- moitié est capturée en upvalues, qui ne consomment aucun registre.
-- Aucune ligne du corps n'est modifiée, seule la portée change.
local function scene2()

local fly = {active = false, lv = nil, ao = nil, att = nil}
local savedWalk = 16

local function stopFly()
    fly.active = false
    for _, obj in ipairs({fly.lv, fly.ao, fly.att}) do
        if obj then pcall(function() obj:Destroy() end) end
    end
    fly.lv, fly.ao, fly.att = nil, nil, nil
    local _, hum = getChar(LP)
    if hum then
        pcall(function() hum.PlatformStand = false end)
    end
end

local function startFly()
    local char, hum, root = getChar(LP)
    if not char or not hum or not root then
        fly.active = false
        return
    end
    stopFly()

    local att = Instance.new("Attachment")
    att.Name = "a"
    att.Parent = root

    local lv = Instance.new("LinearVelocity")
    lv.Attachment0 = att
    lv.MaxForce = math.huge
    lv.VectorVelocity = Vector3.zero
    lv.Parent = root

    local ao = Instance.new("AlignOrientation")
    ao.Attachment0 = att
    ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
    ao.MaxTorque = math.huge
    ao.Responsiveness = 220
    ao.CFrame = Workspace.CurrentCamera.CFrame
    ao.Parent = root

    pcall(function() hum.PlatformStand = true end)

    fly.att, fly.lv, fly.ao = att, lv, ao
    fly.active = true
end

local function flyStep()
    if not CFG.movement.fly then
        if fly.active then stopFly() end
        return
    end
    if not fly.active then startFly() end
    if not fly.active then return end

    local char, hum, root = getChar(LP)
    if not char or not fly.lv or not fly.lv.Parent then
        fly.active = false
        return
    end

    local cam = Workspace.CurrentCamera
    local dir = Vector3.zero
    if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
    if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end

    local speed = CFG.movement.flySpeed
    fly.lv.VectorVelocity = dir.Magnitude > 0 and dir.Unit * speed or Vector3.zero
    fly.ao.CFrame = cam.CFrame
    pcall(function() root.CFrame = CFrame.new(root.Position) end)
end

local function applyMovement()
    local char, hum, root = getChar(LP)
    if not hum then return end

    if CFG.movement.speed then
        if savedWalk == 16 then savedWalk = hum.WalkSpeed end
        hum.WalkSpeed = CFG.movement.speedValue
    elseif hum.WalkSpeed ~= savedWalk and not CFG.movement.fly then
        hum.WalkSpeed = savedWalk
    end

    if CFG.movement.jump then
        pcall(function()
            hum.UseJumpPower = true
            hum.JumpPower = CFG.movement.jumpPower
        end)
    end

    if CFG.misc.antiFling and root then
        local ok, ang = pcall(function() return root.AssemblyAngularVelocity end)
        if ok and ang and ang.Magnitude > 60 then
            pcall(function() root.AssemblyAngularVelocity = Vector3.zero end)
        end
    end

    if CFG.movement.noclip and char then
        for _, v in ipairs(char:GetDescendants()) do
            if v:IsA("BasePart") and v.CanCollide and v.Name ~= "HumanoidRootPart" then
                v.CanCollide = false
            end
        end
    end
end

--====================================================================
-- 8. fov circle
--====================================================================

local fovCircle
local fovGlow = 0
local function ensureFovCircle()
    if not fovCircle then fovCircle = Draw.new("Circle") end
    return fovCircle
end

local function renderFov()
    if not (CFG.combat.aimbot and CFG.combat.fovCircle) then
        if fovCircle then fovCircle:set({Visible = false}) end
        fovGlow = 0
        return
    end
    local c = ensureFovCircle()
    local m = crosshairPos()
    -- verrou = le cercle s'allume en cyan, sans à-coup
    local target = espFocus and 1 or 0
    fovGlow = fovGlow + (target - fovGlow) * 0.18
    c:set({
        Visible = true,
        Position = Vector2.new(m.X, m.Y),
        Radius = fovPixels(),
        Thickness = 1 + fovGlow,
        NumSides = 64,
        Filled = false,
        Color = C.white:Lerp(C.cyan, fovGlow),
        Transparency = 0.45 - 0.25 * fovGlow,
    })
end

--====================================================================
-- 9. page builders
--====================================================================

-- Deux références survivent à la construction : diagLbl (lu par la boucle
-- principale et par l'unload) et homeAimLbl (réécrit par applyPreset en 9b).
-- Tout le reste des constructeurs est libéré à la fermeture du bloc.
local diagLbl = nil
local homeAimLbl = nil

do

local function gameThumb(parent, size, radius)
    local box = make("Frame", {
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = C.panel3,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, parent)
    round(box, radius)
    make("UIGradient", {Color = ColorSequence.new(C.purple, C.cyan), Rotation = 45}, box)
    local letter = make("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "?",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBlack,
        TextSize = math.floor(size * 0.44),
    }, box)
    local img = make("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = thumbFor(gameInfo.placeId),
        ScaleType = Enum.ScaleType.Crop,
    }, box)
    round(img, radius)
    return img, letter
end

local function gameHero(page)
    pageOrder[page] = pageOrder[page] + 1
    local card = make("Frame", {
        Size = UDim2.new(1, -8, 0, 116),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[page],
    }, page)
    round(card, 14)
    outline(card, C.purple, 1, 0.5)
    local heroGrad = make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 46, 60)),
            ColorSequenceKeypoint.new(1, C.panel),
        }),
        Rotation = 18,
    }, card)
    guiState.animGrad(heroGrad, {speed = 0.26, spread = 0.10, sat = 0.62, val = 0.34, phase = 0.6})

    local holder = make("Frame", {
        Position = UDim2.fromOffset(14, 16),
        Size = UDim2.fromOffset(84, 84),
        BackgroundTransparency = 1,
    }, card)
    local img, letter = gameThumb(holder, 84, 12)

    local nameLbl = make("TextLabel", {
        Position = UDim2.fromOffset(112, 16),
        Size = UDim2.new(1, -232, 0, 24),
        BackgroundTransparency = 1,
        Text = "Detection...",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 17,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local creatorLbl = make("TextLabel", {
        Position = UDim2.fromOffset(112, 42),
        Size = UDim2.new(1, -232, 0, 17),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local placeLbl = make("TextLabel", {
        Position = UDim2.fromOffset(112, 62),
        Size = UDim2.new(1, -232, 0, 17),
        BackgroundTransparency = 1,
        Text = "PlaceId " .. tostring(gameInfo.placeId),
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local statusLbl = make("TextLabel", {
        Position = UDim2.fromOffset(112, 82),
        Size = UDim2.new(1, -232, 0, 16),
        BackgroundTransparency = 1,
        Text = "reading the place...",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)

    local refresh = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 16),
        Size = UDim2.fromOffset(92, 26),
        BackgroundColor3 = C.panel3,
        Text = "REFRESH",
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, card)
    round(refresh, 8)
    outline(refresh, C.line, 1, 0.6)

    local function apply(g)
        nameLbl.Text = g.name
        letter.Text = string.upper(string.sub(g.name, 1, 1))
        creatorLbl.Text = (g.creator ~= "" and ("par " .. g.creator)) or "unknown creator"
        placeLbl.Text = "PlaceId " .. tostring(g.placeId)
        if g.iconUrl and img.Image ~= g.iconUrl then img.Image = g.iconUrl end
        if g.loading then
            statusLbl.Text = "loading..."
            statusLbl.TextColor3 = C.muted
        else
            statusLbl.Text = string.format("detected · %s", os.date("%H:%M:%S", g.stamp or os.time()))
            statusLbl.TextColor3 = C.green
        end
    end

    refresh.MouseButton1Click:Connect(function()
        refresh.Text = "..."
        task.delay(0.6, function() refresh.Text = "REFRESH" end)
        refreshGameInfo()
    end)

    onGameInfo(apply)
    return card
end

local function gameDetail(page)
    pageOrder[page] = pageOrder[page] + 1
    local card = make("Frame", {
        Size = UDim2.new(1, -8, 0, 240),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[page],
    }, page)
    round(card, 14)
    outline(card, C.line, 1, 0.7)

    local holder = make("Frame", {
        Position = UDim2.fromOffset(16, 20),
        Size = UDim2.fromOffset(200, 200),
        BackgroundTransparency = 1,
    }, card)
    local img, letter = gameThumb(holder, 200, 16)

    local name = make("TextLabel", {
        Position = UDim2.fromOffset(232, 20),
        Size = UDim2.new(1, -250, 0, 56),
        BackgroundTransparency = 1,
        Text = "Detection...",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, card)

    local creator = make("TextLabel", {
        Position = UDim2.fromOffset(232, 80),
        Size = UDim2.new(1, -250, 0, 17),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local ids = make("TextLabel", {
        Position = UDim2.fromOffset(232, 100),
        Size = UDim2.new(1, -250, 0, 17),
        BackgroundTransparency = 1,
        Text = "PlaceId " .. tostring(gameInfo.placeId),
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local dates = make("TextLabel", {
        Position = UDim2.fromOffset(232, 120),
        Size = UDim2.new(1, -250, 0, 34),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, card)

    local source = make("TextLabel", {
        Position = UDim2.fromOffset(232, 162),
        Size = UDim2.new(1, -250, 0, 17),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local refresh = make("TextButton", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -16, 1, -18),
        Size = UDim2.fromOffset(104, 28),
        BackgroundColor3 = C.purple,
        Text = "REFRESH",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, card)
    round(refresh, 8)

    local function apply(g)
        name.Text = g.name
        letter.Text = string.upper(string.sub(g.name, 1, 1))
        creator.Text = "Creator: " .. ((g.creator ~= "" and g.creator) or "unknown")
        ids.Text = string.format("PlaceId %d  ·  AssetId %d", g.placeId, g.assetId or g.placeId)

        local c = g.created and string.sub(g.created, 1, 10) or "?"
        local u = g.updated and string.sub(g.updated, 1, 10) or "?"
        dates.Text = string.format("Created %s\nUpdated %s", c, u)

        source.Text = g.iconUrl and "thumbnail: roblox CDN (512x512)" or "thumbnail: local rbxthumb"
        if g.iconUrl and img.Image ~= g.iconUrl then img.Image = g.iconUrl end
    end

    refresh.MouseButton1Click:Connect(function()
        refresh.Text = "..."
        task.delay(0.6, function() refresh.Text = "REFRESH" end)
        refreshGameInfo()
    end)

    onGameInfo(apply)
    return card
end

local function textBlock(page, title, body, height)
    pageOrder[page] = pageOrder[page] + 1
    local f = make("Frame", {
        Size = UDim2.new(1, -8, 0, height or 120),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = pageOrder[page],
    }, page)
    round(f, 12)
    outline(f, C.line, 1, 0.78)
    make("TextLabel", {
        Position = UDim2.fromOffset(14, 10),
        Size = UDim2.new(1, -28, 0, 16),
        BackgroundTransparency = 1,
        Text = title,
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local lbl = make("TextLabel", {
        Position = UDim2.fromOffset(14, 30),
        Size = UDim2.new(1, -28, 1, -40),
        BackgroundTransparency = 1,
        Text = body or "",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, f)
    return lbl
end

local homePage = newPage("Home")
heading(homePage, "Hub", "Game detected automatically, profile and keybinds.")
gameHero(homePage)

-- ------------------------------------------------------------------
-- tableau de bord : trois tuiles vivantes + quatre raccourcis.
-- Les valeurs sont poussées une fois par seconde par une boucle dédiée,
-- qui meurt avec la page (unload) et coupe son compteur avec elle.
-- ------------------------------------------------------------------
do
    pageOrder[homePage] = pageOrder[homePage] + 1
    local dash = make("Frame", {
        Size = UDim2.new(1, -8, 0, 86),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[homePage],
    }, homePage)

    local function tile(i, caption, tone, phase)
        local t = make("Frame", {
            Position = UDim2.new((i - 1) / 3, 0, 0, 0),
            Size = UDim2.new(1 / 3, -8, 1, 0),
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, dash)
        round(t, 12)
        outline(t, C.line, 1, 0.72)
        guiState.animGrad(make("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 52, 64)),
                ColorSequenceKeypoint.new(1, C.panel),
            }),
            Rotation = 14,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.15),
                NumberSequenceKeypoint.new(1, 0.7),
            }),
        }, t), {speed = 0.30, spread = 0.08, sat = 0.60, val = 0.42, phase = phase})

        local edge = make("Frame", {
            Position = UDim2.fromOffset(0, 12),
            Size = UDim2.new(0, 2, 1, -24),
            BackgroundColor3 = tone,
            BorderSizePixel = 0,
        }, t)
        round(edge, 2)

        make("TextLabel", {
            Position = UDim2.fromOffset(14, 12),
            Size = UDim2.new(1, -24, 0, 12),
            BackgroundTransparency = 1,
            Text = caption,
            TextColor3 = C.muted,
            Font = Enum.Font.GothamBold,
            TextSize = 8,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, t)

        local value = make("TextLabel", {
            Position = UDim2.fromOffset(14, 28),
            Size = UDim2.new(1, -24, 0, 30),
            BackgroundTransparency = 1,
            Text = "—",
            TextColor3 = C.white,
            Font = Enum.Font.GothamBlack,
            TextSize = 21,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, t)
        return value
    end

    local fpsLbl  = tile(1, "IMAGES / S", C.cyan, 0)
    local pingLbl = tile(2, "LATENCE", C.green, 1.4)
    local licLbl  = tile(3, "LICENCE", C.amber, 2.6)

    local licApi = genv.ZYON_LIC
    local frames = 0
    local counter = RunService.RenderStepped:Connect(function() frames = frames + 1 end)
    task.spawn(function()
        while dash.Parent do
            local fps = frames
            frames = 0
            pcall(function()
                fpsLbl.Text = tostring(fps)
                fpsLbl.TextColor3 = (fps >= 45 and C.green) or (fps >= 25 and C.amber) or C.red
                local ping = math.floor(getPing() * 1000)
                pingLbl.Text = string.format("%d ms", ping)
                pingLbl.TextColor3 = (ping < 80 and C.green) or (ping < 160 and C.amber) or C.red
                local lic = genv.ZYON_LICENSE
                if lic and licApi and type(licApi.human) == "function" then
                    licLbl.Text = string.upper(licApi.human(lic.exp))
                    local exp = tonumber(lic.exp) or 0
                    licLbl.TextColor3 = (exp > 0 and (exp - os.time()) < 3 * 86400) and C.amber or C.cyan
                else
                    licLbl.Text = "NONE"
                    licLbl.TextColor3 = C.muted
                end
            end)
            task.wait(1)
        end
        pcall(function() counter:Disconnect() end)
    end)

    pageOrder[homePage] = pageOrder[homePage] + 1
    local quick = make("Frame", {
        Size = UDim2.new(1, -8, 0, 32),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[homePage],
    }, homePage)

    local navShortcuts = {
        {"COMBAT", "Combat", C.cyan},
        {"FARM", "Farm", C.green},
        {"JEUX", "Games", C.amber},
        {"CONFIG", "Config", C.violet},
    }
    for i, spec in ipairs(navShortcuts) do
        local b = make("TextButton", {
            Position = UDim2.new((i - 1) / 4, 0, 0, 0),
            Size = UDim2.new(1 / 4, -6, 1, 0),
            BackgroundColor3 = C.panel2,
            Text = spec[1],
            TextColor3 = C.muted,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, quick)
        round(b, 9)
        outline(b, C.line, 1, 0.7)
        b.MouseEnter:Connect(function()
            b.TextColor3 = spec[3]
        end)
        b.MouseLeave:Connect(function()
            b.TextColor3 = C.muted
        end)
        b.MouseButton1Click:Connect(function()
            if openPage then openPage(spec[2]) end
        end)
    end
end

local homeProfileLbl = nil
do
    row(homePage, "Joueur", LP.Name .. "  ·  UserId " .. tostring(LP.UserId), 66)
    homeProfileLbl = select(2, row(homePage, "Profile", "detection en cours...", 66))
    homeAimLbl = select(2, row(homePage, "Aimbot", string.format("Z to enable · FOV %d · smoothing %.2f · %s · %s",
        CFG.combat.fov, CFG.combat.smooth, CFG.combat.mode, CFG.combat.mouseAim), 66))
    row(homePage, "Raccourcis", "GUI: " .. CFG.keys.gui .. "  ·  Aim: " .. CFG.keys.aimToggle .. "  ·  Panic: " .. CFG.keys.panic, 66)
    row(homePage, "Rendu", HAS_DRAWING and "Native Drawing API (no instance in the game)" or "Frames CoreGui (fallback)", 66)
    local _, lbl = row(homePage, "Diagnostic", "scanning players...", 66)
    diagLbl = lbl
end

onDetect(function(d)
    if not homeProfileLbl then return end
    local key = activeGameKey()
    local g = gameByKey(key)
    if g then
        local n = 0
        for _ in ipairs(g.cheats) do n = n + 1 end
        local tail = (key == d.key) and string.format("score %d", d.score) or "loaded manually"
        homeProfileLbl.Text = string.format("%s  ·  %s  ·  %d cheats  ·  %s",
            g.name, g.genre, n, tail)
        homeProfileLbl.TextColor3 = C.green
    elseif d.stamp > 0 then
        homeProfileLbl.Text = string.format("no profile recognised (max score %d / %d) · %d profile(s) scored · Games tab",
            d.score or 0, DETECT.threshold, #GAME_CATALOG)
        homeProfileLbl.TextColor3 = C.muted
    else
        homeProfileLbl.Text = "detection en cours..."
        homeProfileLbl.TextColor3 = C.muted
    end
end)

local gamePage = newPage("Game")
heading(gamePage, "Game", "Name, creator, thumbnail and ids of the current place.")
gameDetail(gamePage)
local descBlock = textBlock(gamePage, "DESCRIPTION", "", 150)
do
    local currentDesc = ""
    onGameInfo(function(g)
        if g.desc and #g.desc > 0 then currentDesc = g.desc end
        descBlock.Text = (#currentDesc > 0 and currentDesc) or "No description returned by the API."
    end)
end

task.defer(refreshGameInfo)

--====================================================================
-- 9b. jeux compatibles (presets testés)
--====================================================================

-- Le catalogue de la section 4c sert ici tel quel : même entrée = même
-- détection, même preset, même liste de cheats.
local KNOWN_GAMES = GAME_CATALOG

local function applyPreset(preset)
    if type(preset) ~= "table" then return end
    for k, v in pairs(preset) do
        if CFG.combat[k] ~= nil then
            CFG.combat[k] = v
            refreshValue(CFG.combat, k)
        end
    end
    if CFG.combat.fovCircle and CFG.combat.aimbot then ensureFovCircle() end
    if homeAimLbl then
        homeAimLbl.Text = string.format("Z to enable · FOV %d · smoothing %.2f · %s · %s",
            CFG.combat.fov, CFG.combat.smooth, CFG.combat.mode, CFG.combat.mouseAim)
    end
end

-- La page Farm est construite plus bas, hors de ce bloc : on publie la fonction
-- sur la table Farm, sinon l'appel y tombe sur un global nil.
Farm.applyPreset = applyPreset

-- Game selector : porte d'entrée du hub. Charger un jeu = preset de
-- combat + bloc `load` + mémorisation du choix.
local landing

local function chooseGame(entry)
    if not entry then return false end
    CFG.detect.chosen  = entry.key
    CFG.detect.applied = entry.key
    if entry.preset then applyPreset(entry.preset) end
    if entry.load then applyLoadSet(entry.load) end
    fireDetect()
    if landing then landing.Visible = false end
    -- Each supported game owns a page: loading a profile lands on it.
    openPage(pages[entry.name] and entry.name or "Home")
    return true
end

local gamesPage = newPage("Games")
heading(gamesPage, "Game support", "Game recognised automatically, available cheats listed, one-click preset.")

local compatSummary = select(2, row(gamesPage, "Etat", "reading the running game...", 60))

do
    local f = row(gamesPage, "Game selector", "reopens the list of supported games", 66)
    local b = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(136, 28),
        BackgroundColor3 = C.panel3,
        Text = "CHANGE GAME",
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(b, 8)
    outline(b, C.line, 1, 0.55)
    b.MouseButton1Click:Connect(function()
        if landing then landing.Visible = true end
    end)
end

do
    local f = row(gamesPage, "Detection", "name, creator and Workspace signatures", 66)
    local b = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(136, 28),
        BackgroundColor3 = C.purple,
        BackgroundTransparency = 0.15,
        Text = "RE-DETECT",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(b, 8)
    outline(b, C.line, 1, 0.55)
    b.MouseButton1Click:Connect(function()
        if DETECT.scanning then return end
        b.Text = "..."
        task.spawn(function()
            pcall(detectNow)
            b.Text = "RE-DETECT"
        end)
    end)
end

local compatCards = {}

local function compatCard(entry, index)
    pageOrder[gamesPage] = pageOrder[gamesPage] + 1
    local card = make("Frame", {
        Size = UDim2.new(1, -8, 0, 140),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[gamesPage],
    }, gamesPage)
    round(card, 12)
    outline(card, C.line, 1, 0.72)
    local cardGrad = make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.panel2),
            ColorSequenceKeypoint.new(0.55, C.panel),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 18, 24)),
        }),
        Rotation = 14,
        Transparency = NumberSequence.new(0.3),
    }, card)

    local dot = make("Frame", {
        Position = UDim2.fromOffset(16, 20),
        Size = UDim2.fromOffset(10, 10),
        BackgroundColor3 = C.muted,
        BorderSizePixel = 0,
    }, card)
    round(dot, 10)

    local name = make("TextLabel", {
        Position = UDim2.fromOffset(34, 14),
        Size = UDim2.new(1, -150, 0, 20),
        BackgroundTransparency = 1,
        Text = entry.name,
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local note = make("TextLabel", {
        Position = UDim2.fromOffset(34, 35),
        Size = UDim2.new(1, -150, 0, 15),
        BackgroundTransparency = 1,
        Text = entry.note,
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local p = entry.preset
    local specText
    if p then
        specText = string.format("FOV %d  ·  range %d  ·  smoothing %.2f  ·  pred. %.2f  ·  %s  ·  aim %s",
            p.fov, p.aimDist, p.smooth, p.prediction, p.part, p.mouseAim or "Auto")
    else
        specText = string.format("%s  ·  closed module  ·  remote attack  ·  collection", entry.genre or "RPG")
    end

    local spec = make("TextLabel", {
        Position = UDim2.fromOffset(16, 56),
        Size = UDim2.new(1, -32, 0, 15),
        BackgroundTransparency = 1,
        Text = specText,
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamSemibold,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local cheats = make("TextLabel", {
        Position = UDim2.fromOffset(16, 74),
        Size = UDim2.new(1, -32, 0, 32),
        BackgroundTransparency = 1,
        Text = table.concat(entry.cheats or {}, "  ·  "),
        TextColor3 = Color3.fromRGB(196, 190, 220),
        Font = Enum.Font.GothamMedium,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, card)

    local status = make("TextLabel", {
        Position = UDim2.fromOffset(16, 112),
        Size = UDim2.new(1, -150, 0, 14),
        BackgroundTransparency = 1,
        Text = "compatible",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)

    local apply = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 16),
        Size = UDim2.fromOffset(104, 26),
        BackgroundColor3 = C.panel3,
        Text = "APPLY",
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, card)
    round(apply, 8)
    outline(apply, C.line, 1, 0.6)

    apply.MouseButton1Click:Connect(function()
        chooseGame(entry)
        status.Text = entry.preset
            and string.format("loaded · FOV %d, smoothing %.2f", entry.preset.fov, entry.preset.smooth)
            or "loaded · F2 starts the farm"
        status.TextColor3 = C.green
        apply.Text = "OK"
        task.delay(1.4, function()
            apply.Text = "APPLY"
        end)
    end)

    local slot = {entry = entry, dot = dot, status = status, card = card, hover = false, current = false}
    compatCards[index] = slot

    card.MouseEnter:Connect(function()
        slot.hover = true
        tween(card, 0.16, {BackgroundColor3 = slot.current and Color3.fromRGB(20, 56, 68) or C.panel2})
        tween(cardGrad, 0.16, {Transparency = NumberSequence.new(0)})
    end)
    card.MouseLeave:Connect(function()
        slot.hover = false
        tween(card, 0.18, {BackgroundColor3 = slot.current and Color3.fromRGB(13, 42, 52) or C.panel})
        tween(cardGrad, 0.18, {Transparency = NumberSequence.new(0.3)})
    end)

    return card
end

for i, entry in ipairs(KNOWN_GAMES) do
    compatCard(entry, i)
end

--====================================================================
-- 9d. écran de sélection du jeu — premier écran au lancement
--====================================================================

-- Recouvre tout le contenu sous l'en-tête (sidebar comprise). Tant qu'un jeu
-- n'est pas choisi, seule la liste des jeux compatibles est visible.
do
    landing = make("Frame", {
        Name = "GameSelect",
        Position = UDim2.new(0, 0, 0, 72),
        Size = UDim2.new(1, 0, 1, -72),
        BackgroundColor3 = C.bg,
        BorderSizePixel = 0,
        ZIndex = 60,
    }, main)

    local landTitle = make("TextLabel", {
        Position = UDim2.fromOffset(24, 16),
        Size = UDim2.new(1, -340, 0, 32),
        BackgroundTransparency = 1,
        Text = "CHOOSE YOUR GAME",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBlack,
        TextSize = 24,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, landing)
    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.white),
            ColorSequenceKeypoint.new(0.55, C.ice),
            ColorSequenceKeypoint.new(1, C.purple),
        }),
        Rotation = 4,
    }, landTitle)

    make("TextLabel", {
        Position = UDim2.fromOffset(24, 50),
        Size = UDim2.new(1, -48, 0, 18),
        BackgroundTransparency = 1,
        Text = "Click a supported game: the hub loads that game's cheats.",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, landing)

    local selDet = make("TextLabel", {
        Position = UDim2.new(1, -304, 0, 20),
        Size = UDim2.fromOffset(280, 24),
        BackgroundTransparency = 1,
        Text = "detection en cours...",
        TextColor3 = C.muted,
        Font = Enum.Font.GothamSemibold,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, landing)

    local selList = make("ScrollingFrame", {
        Position = UDim2.fromOffset(24, 78),
        Size = UDim2.new(1, -48, 1, -168),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.purple,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, landing)
    make("UIListLayout", {
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, selList)

    for i, entry in ipairs(KNOWN_GAMES) do
        local cheatCount = 0
        for _ in ipairs(entry.cheats or {}) do cheatCount = cheatCount + 1 end

        local btn = make("TextButton", {
            Size = UDim2.new(1, -10, 0, 104),
            BackgroundColor3 = C.panel,
            Text = "",
            AutoButtonColor = false,
            BorderSizePixel = 0,
            LayoutOrder = i,
            ClipsDescendants = true,
        }, selList)
        round(btn, 12)
        local stroke = outline(btn, C.line, 1, 0.65)
        local grad = make("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, C.panel2),
                ColorSequenceKeypoint.new(0.6, C.panel),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 18, 24)),
            }),
            Rotation = 18,
            Transparency = NumberSequence.new(0.25),
        }, btn)
        local accent = make("Frame", {
            Position = UDim2.fromOffset(0, 14),
            Size = UDim2.new(0, 3, 1, -28),
            BackgroundColor3 = C.purple,
            BackgroundTransparency = 0.35,
            BorderSizePixel = 0,
        }, btn)
        round(accent, 3)
        make("UIGradient", {
            Color = ColorSequence.new(C.purple, C.cyan),
            Rotation = 90,
        }, accent)

        local dot = make("Frame", {
            Position = UDim2.fromOffset(16, 20),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = C.cyan,
            BorderSizePixel = 0,
        }, btn)
        round(dot, 8)

        make("TextLabel", {
            Position = UDim2.fromOffset(32, 12),
            Size = UDim2.new(1, -176, 0, 22),
            BackgroundTransparency = 1,
            Text = entry.name,
            TextColor3 = C.white,
            Font = Enum.Font.GothamBold,
            TextSize = 16,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, btn)

        make("TextLabel", {
            Position = UDim2.fromOffset(32, 35),
            Size = UDim2.new(1, -176, 0, 15),
            BackgroundTransparency = 1,
            Text = string.format("%s  ·  %d cheats disponibles", entry.genre or "—", cheatCount),
            TextColor3 = C.cyan,
            Font = Enum.Font.GothamSemibold,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, btn)

        make("TextLabel", {
            Position = UDim2.fromOffset(32, 54),
            Size = UDim2.new(1, -176, 0, 38),
            BackgroundTransparency = 1,
            Text = table.concat(entry.cheats or {}, "  ·  "),
            TextColor3 = Color3.fromRGB(196, 190, 220),
            Font = Enum.Font.GothamMedium,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = true,
        }, btn)

        local cta = make("TextLabel", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -16, 0.5, 0),
            Size = UDim2.fromOffset(132, 30),
            BackgroundColor3 = C.panel3,
            Text = "LOAD  →",
            TextColor3 = C.cyan,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            BorderSizePixel = 0,
        }, btn)
        round(cta, 9)
        outline(cta, C.line, 1, 0.6)

        btn.MouseEnter:Connect(function()
            tween(btn, 0.14, {BackgroundColor3 = C.panel2})
            tween(grad, 0.14, {Transparency = NumberSequence.new(0)})
            tween(accent, 0.14, {BackgroundTransparency = 0})
            tween(cta, 0.14, {BackgroundColor3 = C.purple, TextColor3 = C.white})
            tween(stroke, 0.14, {Color = C.purple, Transparency = 0.25})
        end)
        btn.MouseLeave:Connect(function()
            tween(btn, 0.16, {BackgroundColor3 = C.panel})
            tween(grad, 0.16, {Transparency = NumberSequence.new(0.25)})
            tween(accent, 0.16, {BackgroundTransparency = 0.35})
            tween(cta, 0.16, {BackgroundColor3 = C.panel3, TextColor3 = C.cyan})
            tween(stroke, 0.16, {Color = C.line, Transparency = 0.65})
        end)
        btn.MouseButton1Click:Connect(function()
            chooseGame(entry)
        end)
    end

    local skip = make("TextButton", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -16),
        Size = UDim2.fromOffset(380, 34),
        BackgroundColor3 = C.panel2,
        Text = "continue without a profile  ·  game not listed",
        TextColor3 = C.muted,
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, landing)
    round(skip, 9)
    outline(skip, C.line, 1, 0.7)
    skip.MouseEnter:Connect(function()
        tween(skip, 0.14, {BackgroundColor3 = C.panel3})
        skip.TextColor3 = C.white
    end)
    skip.MouseLeave:Connect(function()
        tween(skip, 0.16, {BackgroundColor3 = C.panel2})
        skip.TextColor3 = C.muted
    end)
    skip.MouseButton1Click:Connect(function()
        landing.Visible = false
        openPage("Home")
    end)

    onDetect(function(d)
        if not selDet then return end
        local g = gameByKey(activeGameKey())
        if g then
            selDet.Text = "detection auto : " .. string.upper(g.name)
            selDet.TextColor3 = C.green
        elseif d.stamp > 0 then
            selDet.Text = "game not catalogued · pick one below"
            selDet.TextColor3 = C.muted
        else
            selDet.Text = "detection en cours..."
            selDet.TextColor3 = C.muted
        end
        selDet.Text = selDet.Text .. string.format("  ·  %d game(x)", #KNOWN_GAMES)
    end)
end

do
    onDetect(function(d)
        local activeKey = activeGameKey()
        local active = gameByKey(activeKey)
        for _, slot in ipairs(compatCards) do
            local hit = (slot.entry.key == activeKey)
            slot.current = hit
            slot.dot.BackgroundColor3 = hit and C.green or C.muted
            if not slot.status.Text:find("applied", 1, true) then
                slot.status.Text = hit and "current game · recommended profile" or "compatible"
                slot.status.TextColor3 = hit and C.green or C.muted
            end
            if not slot.hover then
                slot.card.BackgroundColor3 = hit and Color3.fromRGB(14, 38, 48) or C.panel
            end
        end

        if compatSummary then
            if active then
                compatSummary.Text = string.format("%s  ·  %s  ·  score %d  ·  %d game(s) in the catalog",
                    active.name, active.genre, d.score, #GAME_CATALOG)
                compatSummary.TextColor3 = C.green
            elseif d.stamp > 0 then
                compatSummary.Text = string.format("no profile recognised  ·  max score %d / %d  ·  %d game(s) in the catalog",
                    d.score or 0, DETECT.threshold, #GAME_CATALOG)
                compatSummary.TextColor3 = C.muted
            else
                compatSummary.Text = "detection en cours..."
                compatSummary.TextColor3 = C.muted
            end
        end
    end)
end

local combatPage = newPage("Combat")
heading(combatPage, "Aimbot", "Drawn at RenderPriority.Last: the game's camera script no longer overwrites it.")
toggleWidget(combatPage, CFG.combat, "aimbot", "Enable aimbot", "Z toggles it fast", function(v)
    if v and CFG.combat.fovCircle then ensureFovCircle() end
end)
dropdownWidget(combatPage, CFG.combat, "mode", "Mode", {"ADS", "Hold", "Toggle", "Always"}, nil,
    "ADS = lock only while aiming (right click) or firing (left click)")
dropdownWidget(combatPage, CFG.combat, "part", "Target part", {"Head", "HumanoidRootPart", "Nearest"})
dropdownWidget(combatPage, CFG.combat, "mouseAim", "Aim",
    {"Auto", "Camera", "Mouse"}, nil,
    "Auto: switches alone if the game rewrites the camera · Mouse = moves the cursor")
sliderWidget(combatPage, CFG.combat, "fov", "FOV (pixels)", 20, 500, 0, nil)
sliderWidget(combatPage, CFG.combat, "aimDist", "Aim range (studs)", 50, 2000, 0, nil)
sliderWidget(combatPage, CFG.combat, "smooth", "Lissage", 0.02, 1, 2, nil)
sliderWidget(combatPage, CFG.combat, "prediction", "Prediction", 0, 1.5, 2, nil)
sliderWidget(combatPage, CFG.combat, "humanize", "Humanisation", 0, 1, 2, nil)
toggleWidget(combatPage, CFG.combat, "teamCheck", "Ignore teammates", "Off by default: shooters put everyone on the same team")
toggleWidget(combatPage, CFG.combat, "wallCheck", "Line of sight check", "Raycast before locking")
toggleWidget(combatPage, CFG.combat, "sticky", "Sticky target", "Keeps the target instead of jumping between players")
toggleWidget(combatPage, CFG.combat, "silent", "Silent aim", "Hooks ViewportPointToRay / ScreenPointToRay, camera stays still", function(v)
    if v then
        silentHook.blocked = false
        installSilentHooks()
    end
end)
toggleWidget(combatPage, CFG.combat, "requireEquip", "Only with a tool equipped", "Leave off outside Tool-based games")
toggleWidget(combatPage, CFG.combat, "autofire", "Auto fire", "mouse1click, needs executor support")
sliderWidget(combatPage, CFG.combat, "fireDelay", "Fire delay (s)", 0.02, 1, 2, nil)
sliderWidget(combatPage, CFG.combat, "firePx", "Fire tolerance (px)", 0.5, 12, 1, nil)
toggleWidget(combatPage, CFG.combat, "trigger", "Triggerbot", "Fires as soon as the crosshair covers an enemy, camera untouched")
toggleWidget(combatPage, CFG.combat, "triggerAds", "Trigger only while aiming", "Untick to fire without right click (Always mode = continuous fire)")
toggleWidget(combatPage, CFG.combat, "fovCircle", "Draw FOV circle", nil)

local visualPage = newPage("Visuals")
heading(visualPage, "Wallhack", "ESP independent of the game engine through the Drawing API.")
toggleWidget(visualPage, CFG.visuals, "enabled", "Enable ESP", nil)
toggleWidget(visualPage, CFG.visuals, "box", "Box", nil)
toggleWidget(visualPage, CFG.visuals, "boxFill", "Fill", nil)
toggleWidget(visualPage, CFG.visuals, "name", "Pseudo", nil)
toggleWidget(visualPage, CFG.visuals, "health", "Health bar", nil)
toggleWidget(visualPage, CFG.visuals, "distance", "Distance", nil)
toggleWidget(visualPage, CFG.visuals, "tracer", "Traits", nil)
toggleWidget(visualPage, CFG.visuals, "skeleton", "Squelette", nil)
toggleWidget(visualPage, CFG.visuals, "chams", "Chams (Highlight)", nil)
toggleWidget(visualPage, CFG.visuals, "headDot", "Head dot", "Marks the exact part the aimbot locks")
toggleWidget(visualPage, CFG.visuals, "losColor", "Dim occluded targets", "Dims a target behind a wall (1 raycast / 120 ms per player)")
toggleWidget(visualPage, CFG.visuals, "teamCheck", "Ignore teammates", nil)
dropdownWidget(visualPage, CFG.visuals, "tracerFrom", "Tracer origin", {"Bottom", "Center"})
sliderWidget(visualPage, CFG.visuals, "maxDist", "Max distance", 50, 5000, 0, nil)
sliderWidget(visualPage, CFG.visuals, "textSize", "Text size", 8, 22, 0, nil)
sliderWidget(visualPage, CFG.visuals, "divisor", "Refresh every N frames", 1, 6, 0, nil)

local movePage = newPage("Movement")
heading(movePage, "Movement", "Fly, speed, jump, noclip.")
toggleWidget(movePage, CFG.movement, "fly", "Fly", "W/A/S/D + Space / Left Ctrl", function(v)
    if not v then stopFly() end
end)
sliderWidget(movePage, CFG.movement, "flySpeed", "Fly speed", 10, 300, 0, nil)
toggleWidget(movePage, CFG.movement, "speed", "Change walk speed", nil)
sliderWidget(movePage, CFG.movement, "speedValue", "Walk speed", 16, 120, 0, nil)
toggleWidget(movePage, CFG.movement, "jump", "Change jump", nil)
sliderWidget(movePage, CFG.movement, "jumpPower", "Jump power", 50, 300, 0, nil)
toggleWidget(movePage, CFG.movement, "infJump", "Infinite jump", nil)
toggleWidget(movePage, CFG.movement, "noclip", "Noclip", nil)

local miscPage = newPage("Misc")
heading(miscPage, "Misc", "Anti-AFK, anti-fling, keybind management.")
toggleWidget(miscPage, CFG.misc, "antiAfk", "Anti-AFK", nil)
toggleWidget(miscPage, CFG.misc, "antiFling", "Anti-fling", nil)
toggleWidget(miscPage, CFG.misc, "watermark", "On-screen watermark", nil)
keybindWidget(miscPage, CFG.keys, "gui", "Menu key")
keybindWidget(miscPage, CFG.keys, "aimToggle", "Aimbot key")
keybindWidget(miscPage, CFG.keys, "farmToggle", "Farm key")
keybindWidget(miscPage, CFG.keys, "panic", "Panic (unload)")

heading(miscPage, "Interface", "The menu resizes without losing its place; the Z button stays reachable when it is closed.")
sliderWidget(miscPage, CFG.gui, "scale", "Menu scale", 0.8, 1.4, 2, function(v)
    applyGuiScale(v)
end)
toggleWidget(miscPage, CFG.gui, "floatBtn", "Floating button", "Z badge on the left when the menu is closed", function()
    if applyFloat then applyFloat() end
end)
toggleWidget(miscPage, CFG.gui, "accent", "Animated gradients", "slow rotation of the menu gradients")

heading(miscPage, "Detection", "Exact PlaceId = 200 pts · API name or alias = 120 · Workspace signature = 8 (cap 40). Recognition threshold: 100.")
toggleWidget(miscPage, CFG.detect, "auto", "Detection automatique", "at load; RE-DETECT button on the Games page")
toggleWidget(miscPage, CFG.detect, "apply", "Apply the detected profile", "once per game: your aim settings stay intact afterwards")
toggleWidget(miscPage, CFG.detect, "startFarm", "Start the farm when an RPG is detected", "Grimoires Era recognised = farm on at load")

end -- pages de base (9 / 9b)

--====================================================================
-- 9c. pages farm / remotes (module 6c)
--====================================================================

-- les trois boutons de la page Config sont câblés en section 14
local saveBtn, loadBtn, panicBtn

do

local function pageBox(page, height)
    pageOrder[page] = pageOrder[page] + 1
    local f = make("Frame", {
        Size = UDim2.new(1, -8, 0, height),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        LayoutOrder = pageOrder[page],
    }, page)
    round(f, 12)
    outline(f, C.line, 1, 0.78)
    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(12, 32, 41)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 18, 24)),
        }),
        Rotation = 20,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.15),
            NumberSequenceKeypoint.new(1, 0.55),
        }),
    }, f)
    return f
end

local function actionButton(page, title, desc, text, color, cb)
    local f = row(page, title, desc, 66)
    local b = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(170, 28),
        BackgroundColor3 = color or C.purple,
        BackgroundTransparency = 0.15,
        Text = text,
        TextColor3 = (color == C.cyan) and C.bg or C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(b, 8)
    outline(b, C.line, 1, 0.55)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(cb)
        if not ok then Farm.lastErr = tostring(err) end
    end)
    return b
end

-- ---- page Farm ------------------------------------------------------
local farmPage = newPage("Farm")

heading(farmPage, "Auto farm", "Scans living NPCs (Workspace.Enemies first), walks to the target, turns the camera and hits. The Attack slot (Remotes page) is replayed every cycle.")

actionButton(farmPage, "Blox Fruit profile", "Workspace.Enemies mobs, ground fruit, chests, weapon equipped automatically", "LOAD", C.green, function()
    local g = gameByKey("bloxfruits")
    if not g then return end
    if g.preset and Farm.applyPreset then Farm.applyPreset(g.preset) end
    if g.load then applyLoadSet(g.load) end
    Farm.lastErr = "Blox Fruit profile loaded · F2 to farm"
end)

actionButton(farmPage, "Steal An Egg profile", "eggs and nests in the Workspace, prompt fired in range, egg ESP", "LOAD", C.green, function()
    local g = gameByKey("stealanegg")
    if not g then return end
    if g.load then applyLoadSet(g.load) end
    Farm.lastErr = "Steal An Egg profile loaded · F2 to farm"
end)

toggleWidget(farmPage, CFG.farm, "enabled", "Enable farm",
    "off at load: turn it on once in game", function(v)
        if v then Farm.attackAt = 0 end
    end)

dropdownWidget(farmPage, CFG.farm, "mode", "Attack", {"Click", "Remote", "Both"}, nil,
    "Remote replays the captured call · Both = click + remote")

dropdownWidget(farmPage, CFG.farm, "shape", "Object sent to the remote",
    {"Humanoid", "Character", "HumanoidRootPart", "Head"}, nil,
    "shape of the first Instance argument (what the game expects)")

sliderWidget(farmPage, CFG.farm, "range", "Search range (studs)", 20, 600, 0, nil)
sliderWidget(farmPage, CFG.farm, "interval", "Attack interval (s)", 0.05, 1, 2, nil)

dropdownWidget(farmPage, CFG.farm, "clickMode", "Click sent to the game",
    {"Activate", "Click", "Both"}, nil,
    "Activate = Tool:Activate · Click = VirtualUser, the desktop cursor stays put")
sliderWidget(farmPage, CFG.farm, "hitRange", "Hit range (studs)", 4, 40, 0, nil)
sliderWidget(farmPage, CFG.farm, "walkEvery", "Walk: one step every (s)", 0.1, 1, 2, nil)

toggleWidget(farmPage, CFG.farm, "eggs", "Egg mode (Steal An Egg)",
    "replaces the combat loop: egg scan, walk, prompt, ESP")
toggleWidget(farmPage, CFG.farm, "prompts", "Trigger ProximityPrompts", "pickup without contact")
toggleWidget(farmPage, CFG.farm, "hatch", "Open around the player", "fires the prompt on eggs within 20 studs, 1x/s")

toggleWidget(farmPage, CFG.farm, "walk", "Walk to target", "MoveTo when the target is beyond hit range")
toggleWidget(farmPage, CFG.farm, "aim", "Aim at target", "writes the camera before the click (the aimbot keeps priority)")
toggleWidget(farmPage, CFG.farm, "tp", "Teleport to target", "3 studs behind the target, no MoveTo (fling risk)")
toggleWidget(farmPage, CFG.farm, "wallCheck", "Wall check", "raycast: skips NPCs without line of sight")
toggleWidget(farmPage, CFG.farm, "autoSlot", "Auto-assign attack", "an attack/hit/damage remote becomes the Attack slot")

toggleWidget(farmPage, CFG.farm, "autoQuest", "Auto quest", "replays the Quest slot in a loop")
sliderWidget(farmPage, CFG.farm, "questEvery", "Quest every (s)", 1, 60, 0, nil)
toggleWidget(farmPage, CFG.farm, "autoSell", "Auto sell", "replays the Sell slot in a loop")
sliderWidget(farmPage, CFG.farm, "sellEvery", "Sell every (s)", 5, 300, 0, nil)

heading(farmPage, "Collection", "Parts, Tools and Models whose name contains chest/coffer/crate/treasure, then fruit/orb/coin/gold/crystal… Simulated contact, teleport as fallback.")

toggleWidget(farmPage, CFG.collect, "enabled", "Enable collection", "chests, fruit and ground items")
toggleWidget(farmPage, CFG.collect, "chest", "Chests", "chest · coffer · crate · treasure · barrel")
sliderWidget(farmPage, CFG.collect, "chestRange", "Chest range (studs)", 10, 1000, 0, nil)
toggleWidget(farmPage, CFG.collect, "orb", "Fruit and loot", "fruit · orb · coin · gold · crystal · gem · soul…")
sliderWidget(farmPage, CFG.collect, "orbRange", "Loot range (studs)", 10, 1000, 0, nil)
toggleWidget(farmPage, CFG.collect, "tp", "Teleport fallback", "when firetouchinterest is missing in the executor")
sliderWidget(farmPage, CFG.collect, "every", "Collect frequency (s)", 0.5, 3, 1, nil)
actionButton(farmPage, "Collect now", "forces one collection cycle", "COLLECT", C.cyan, function()
    Farm.collectAt = 0
    Farm.lastErr = "collection forced"
end)

heading(farmPage, "NPC ESP", "Box + name + distance, on the same Drawing layer as the player wallhack (CoreGui fallback when Drawing is missing).")

toggleWidget(farmPage, CFG.mobEsp, "enabled", "NPC ESP", nil)
sliderWidget(farmPage, CFG.mobEsp, "range", "ESP range (studs)", 20, 1500, 0, nil)
sliderWidget(farmPage, CFG.mobEsp, "textSize", "Text size", 8, 22, 0, nil)

do
    local box = pageBox(farmPage, 54)
    make("TextLabel", {
        Position = UDim2.fromOffset(14, 8),
        Size = UDim2.new(1, -28, 0, 16),
        BackgroundTransparency = 1,
        Text = "STATUS",
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextColor3 = C.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, box)
    Farm.statusLbl = make("TextLabel", {
        Position = UDim2.fromOffset(14, 25),
        Size = UDim2.new(1, -28, 0, 20),
        BackgroundTransparency = 1,
        Text = "farm inactif",
        Font = Enum.Font.Code,
        TextSize = 11,
        TextColor3 = C.white,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, box)
end

-- ---- page Remotes ---------------------------------------------------
local remotePage = newPage("Remotes")

heading(remotePage, "Espion NameCall", "1. Enable the spy. 2. Hit a mob once by hand. 3. The call shows up below, click it. 4. Assign it to the Attack slot. The farm replays it on the nearest target.")

toggleWidget(remotePage, CFG.spy, "enabled", "Espion actif", "hook __namecall · FireServer / InvokeServer", function(v)
    if v then Farm.installSpy() end
end)

do
    local box = pageBox(remotePage, 96)
    Farm.slotLbl = make("TextLabel", {
        Position = UDim2.fromOffset(14, 10),
        Size = UDim2.new(1, -28, 0, 54),
        BackgroundTransparency = 1,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextColor3 = C.white,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        Text = "Attack: —\nQuest: —\nSell: —",
    }, box)
    local hint = make("TextLabel", {
        Position = UDim2.fromOffset(14, 68),
        Size = UDim2.new(1, -28, 0, 18),
        BackgroundTransparency = 1,
        Text = "no call selected yet",
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextColor3 = C.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, box)
    Farm.listHint = hint
end

actionButton(remotePage, "Assign to the Attack slot", "the main farm action", "ATTAQUE", C.purple, function()
    Farm.assignSlot("attack", Farm.selected)
end)
actionButton(remotePage, "Assign to the Quest slot", "replayed par Auto quest", "QUEST", C.purple, function()
    Farm.assignSlot("quest", Farm.selected)
end)
actionButton(remotePage, "Assign to the Sell slot", "replayed par Auto sell", "VENTE", C.purple, function()
    Farm.assignSlot("sell", Farm.selected)
end)
actionButton(remotePage, "Test on the target", "replays the Attack slot on the nearest NPC", "TESTER", C.cyan, Farm.testRemote)

do
    pageOrder[remotePage] = pageOrder[remotePage] + 1
    local wrapFrame = make("Frame", {
        -- 7 lignes de 26 px + 6 gouttières de 5 + 8 de padding haut et bas
        Size = UDim2.new(1, -8, 0, 236),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = pageOrder[remotePage],
    }, remotePage)
    round(wrapFrame, 12)
    outline(wrapFrame, C.line, 1, 0.7)
    make("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, wrapFrame)
    make("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, wrapFrame)
    Farm.list = wrapFrame
end

local cfgPage = newPage("Config")
heading(cfgPage, "Config", "Saved per PlaceId, reloaded on next launch.")

do
    local f = row(cfgPage, "Save", "JSON file in the executor workspace", 66)
    saveBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(96, 26),
        BackgroundColor3 = C.purple,
        Text = "SAVE",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(saveBtn, 8)

    local f2 = row(cfgPage, "Chargement", "Reads the file back and applies the values", 66)
    loadBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(96, 26),
        BackgroundColor3 = C.cyan,
        Text = "LOAD",
        TextColor3 = C.bg,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f2)
    round(loadBtn, 8)

    local f3 = row(cfgPage, "Panic", "Cuts everything: ESP, aimbot, fly, GUI", 66)
    panicBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(96, 26),
        BackgroundColor3 = C.red,
        Text = "UNLOAD",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f3)
    round(panicBtn, 8)
end

-- ------------------------------------------------------------------
-- licence : lecture seule ici, le générateur s'ouvre en surcouche
-- ------------------------------------------------------------------
do
    local LIC = genv.ZYON_LIC

    local licRow = row(cfgPage, "Licence", nil, 78)
    local licKey = make("TextLabel", {
        Position = UDim2.fromOffset(16, 32),
        Size = UDim2.new(1, -150, 0, 16),
        BackgroundTransparency = 1,
        Text = "—",
        TextColor3 = C.ice,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, licRow)
    local licMeta = make("TextLabel", {
        Position = UDim2.fromOffset(16, 50),
        Size = UDim2.new(1, -150, 0, 14),
        BackgroundTransparency = 1,
        Text = "—",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, licRow)
    local licRemain = make("TextLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(112, 30),
        BackgroundColor3 = C.panel3,
        Text = "—",
        TextColor3 = C.cyan,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        BorderSizePixel = 0,
    }, licRow)
    round(licRemain, 8)
    outline(licRemain, C.line, 1, 0.55)

    local function refreshLicence()
        local lic = genv.ZYON_LICENSE
        if not lic then
            licKey.Text = "no key"
            licMeta.Text = "restart the hub to enter a key"
            licRemain.Text = "—"
            return
        end
        licKey.Text = lic.key
        licMeta.Text = "HWID " .. tostring(LIC and LIC.hwid or "—")
        local left = LIC and LIC.human(lic.exp) or "—"
        licRemain.Text = left:upper()
        local exp = tonumber(lic.exp) or 0
        local soon = exp > 0 and (exp - os.time()) < 3 * 86400
        licRemain.BackgroundColor3 = soon and Color3.fromRGB(64, 40, 30) or C.panel3
        licRemain.TextColor3 = soon and C.amber or C.cyan
    end
    refreshLicence()

    task.spawn(function()
        while guiState and guiState.visible ~= nil do
            task.wait(5)
            pcall(refreshLicence)
        end
    end)

    local genRow = row(cfgPage, "Key generator", "custom duration · master password", 66)
    local genBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(126, 28),
        BackgroundColor3 = C.purple,
        Text = "GENERATE",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, genRow)
    round(genBtn, 8)

    -- surcouche du générateur, construite une fois puis réutilisée
    local genUI
    local function openKeygen()
        if genUI then genUI.back.Visible = true return end
        if not (LIC and type(LIC.generate) == "function") then
            guiState.notify("Generator unavailable: key API missing.", "err")
            return
        end

        local back = make("Frame", {
            Name = "KeygenOverlay",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = C.bg,
            BackgroundTransparency = 0.35,
            BorderSizePixel = 0,
            ZIndex = 70,
            Active = true,
        }, main)

        local panel = make("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(520, 490),
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            ZIndex = 71,
        }, back)
        round(panel, 16)
        outline(panel, C.purple, 1, 0.35)
        make("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 56, 70)),
                ColorSequenceKeypoint.new(0.45, C.panel),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 20, 26)),
            }),
            Rotation = 22,
            Transparency = NumberSequence.new(0.35),
        }, panel)

        make("TextLabel", {
            Position = UDim2.fromOffset(22, 16),
            Size = UDim2.new(1, -80, 0, 24),
            BackgroundTransparency = 1,
            Text = "KEY GENERATOR",
            TextColor3 = C.ice,
            Font = Enum.Font.GothamBlack,
            TextSize = 16,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 72,
        }, panel)
        make("TextLabel", {
            Position = UDim2.fromOffset(22, 40),
            Size = UDim2.new(1, -80, 0, 14),
            BackgroundTransparency = 1,
            Text = "key bound to the first HWID that uses it · duration starts now",
            TextColor3 = C.muted,
            Font = Enum.Font.Gotham,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 72,
        }, panel)

        local closeK = make("TextButton", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 12),
            Size = UDim2.fromOffset(28, 28),
            BackgroundColor3 = C.panel3,
            Text = "×",
            TextColor3 = C.muted,
            Font = Enum.Font.GothamBold,
            TextSize = 17,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, panel)
        round(closeK, 9)
        closeK.MouseButton1Click:Connect(function() back.Visible = false end)
        back.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                back.Visible = false
            end
        end)

        -- ---- porte : mot de passe maître ----------------------------
        local gate = make("Frame", {
            Position = UDim2.fromOffset(22, 74),
            Size = UDim2.new(1, -44, 0, 200),
            BackgroundTransparency = 1,
            ZIndex = 72,
        }, panel)

        make("TextLabel", {
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 0, 14),
            BackgroundTransparency = 1,
            Text = "MASTER PASSWORD",
            TextColor3 = C.muted,
            Font = Enum.Font.GothamBold,
            TextSize = 8,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, gate)
        local passField = make("TextBox", {
            Position = UDim2.fromOffset(0, 20),
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = C.panel2,
            BorderSizePixel = 0,
            Text = "",
            PlaceholderText = "••••••••",
            ClearTextOnFocus = false,
            Font = Enum.Font.Code,
            TextSize = 15,
            TextColor3 = C.ice,
            ZIndex = 72,
        }, gate)
        round(passField, 9)
        outline(passField, C.line, 1, 0.6)
        make("UIPadding", {PaddingLeft = UDim.new(0, 12)}, passField)

        local passBtn = make("TextButton", {
            Position = UDim2.fromOffset(0, 70),
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = C.panel3,
            Text = "ENTRER",
            TextColor3 = C.ice,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, gate)
        round(passBtn, 9)
        local passNote = make("TextLabel", {
            Position = UDim2.fromOffset(0, 112),
            Size = UDim2.new(1, 0, 0, 16),
            BackgroundTransparency = 1,
            Text = "hub owner only",
            TextColor3 = C.muted,
            Font = Enum.Font.Gotham,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, gate)

        -- ---- panneau de génération ----------------------------------
        local box = make("Frame", {
            Position = UDim2.fromOffset(22, 74),
            Size = UDim2.new(1, -44, 0, 400),
            BackgroundTransparency = 1,
            Visible = false,
            ZIndex = 72,
        }, panel)

        make("TextLabel", {
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 0, 14),
            BackgroundTransparency = 1,
            Text = "DURATION",
            TextColor3 = C.muted,
            Font = Enum.Font.GothamBold,
            TextSize = 8,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, box)

        local durations = {
            {"1 H", 1 / 24}, {"1 J", 1}, {"3 J", 3}, {"7 J", 7},
            {"15 J", 15}, {"30 J", 30}, {"90 J", 90}, {"LIFETIME", 0},
        }
        local chosen = 7
        local chips = {}

        local function paintChips()
            for i, chip in ipairs(chips) do
                local on = (i == chosen)
                tween(chip, 0.16, {
                    BackgroundColor3 = on and C.purple or C.panel2,
                    BackgroundTransparency = on and 0.05 or 0.15,
                }, Enum.EasingStyle.Quint)
                chip.TextColor3 = on and C.white or C.muted
            end
        end

        for i, spec in ipairs(durations) do
            local col = (i - 1) % 4
            local line = math.floor((i - 1) / 4)
            local chip = make("TextButton", {
                Position = UDim2.fromOffset(col * 118, 20 + line * 36),
                Size = UDim2.fromOffset(110, 30),
                BackgroundColor3 = C.panel2,
                Text = spec[1],
                TextColor3 = C.muted,
                Font = Enum.Font.GothamBold,
                TextSize = 10,
                AutoButtonColor = false,
                BorderSizePixel = 0,
                ZIndex = 72,
            }, box)
            round(chip, 8)
            outline(chip, C.line, 1, 0.6)
            chips[i] = chip
            chip.MouseButton1Click:Connect(function()
                chosen = i
                paintChips()
            end)
        end
        paintChips()

        make("TextLabel", {
            Position = UDim2.fromOffset(0, 100),
            Size = UDim2.new(1, 0, 0, 14),
            BackgroundTransparency = 1,
            Text = "QUANTITY",
            TextColor3 = C.muted,
            Font = Enum.Font.GothamBold,
            TextSize = 8,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, box)

        local amount = 1
        local minus = make("TextButton", {
            Position = UDim2.fromOffset(0, 118),
            Size = UDim2.fromOffset(34, 30),
            BackgroundColor3 = C.panel2,
            Text = "−",
            TextColor3 = C.ice,
            Font = Enum.Font.GothamBold,
            TextSize = 16,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, box)
        round(minus, 8)
        local qty = make("TextLabel", {
            Position = UDim2.fromOffset(40, 118),
            Size = UDim2.fromOffset(54, 30),
            BackgroundColor3 = C.panel2,
            Text = "1",
            TextColor3 = C.white,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, box)
        round(qty, 8)
        local plus = make("TextButton", {
            Position = UDim2.fromOffset(100, 118),
            Size = UDim2.fromOffset(34, 30),
            BackgroundColor3 = C.panel2,
            Text = "+",
            TextColor3 = C.ice,
            Font = Enum.Font.GothamBold,
            TextSize = 16,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, box)
        round(plus, 8)

        local function setQty(v)
            amount = math.clamp(v, 1, 50)
            qty.Text = tostring(amount)
        end
        minus.MouseButton1Click:Connect(function() setQty(amount - 1) end)
        plus.MouseButton1Click:Connect(function() setQty(amount + 1) end)

        local makeBtn = make("TextButton", {
            Position = UDim2.fromOffset(0, 158),
            Size = UDim2.new(1, 0, 0, 38),
            BackgroundColor3 = C.purple,
            Text = "GENERATE KEYS",
            TextColor3 = C.white,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, box)
        round(makeBtn, 9)

        local outList = make("ScrollingFrame", {
            Position = UDim2.fromOffset(0, 204),
            Size = UDim2.new(1, 0, 0, 118),
            BackgroundColor3 = C.panel2,
            BackgroundTransparency = 0.35,
            BorderSizePixel = 0,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = C.purple,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ZIndex = 72,
        }, box)
        round(outList, 9)
        local outLayout = make("UIListLayout", {
            Padding = UDim.new(0, 2),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, outList)
        make("UIPadding", {
            PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8),
        }, outList)
        outLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            outList.CanvasSize = UDim2.new(0, 0, 0, outLayout.AbsoluteContentSize.Y + 12)
        end)

        local lastJson = nil
        local copyAll = make("TextButton", {
            Position = UDim2.fromOffset(0, 330),
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundColor3 = C.panel3,
            Text = "COPY THE LIST JSON",
            TextColor3 = C.cyan,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 72,
        }, box)
        round(copyAll, 8)

        make("TextLabel", {
            Position = UDim2.fromOffset(0, 368),
            Size = UDim2.new(1, 0, 0, 26),
            BackgroundTransparency = 1,
            Text = "the JSON is pasted into a gist/pastebin; put its URL in KEY_URL so clients read the list",
            TextColor3 = C.muted,
            Font = Enum.Font.Gotham,
            TextSize = 9,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 72,
        }, box)

        local function renderMade(made)
            for _, child in ipairs(outList:GetChildren()) do
                if child:IsA("TextButton") then child:Destroy() end
            end
            for i, item in ipairs(made) do
                local line = make("TextButton", {
                    Size = UDim2.new(1, -4, 0, 22),
                    BackgroundTransparency = 1,
                    Text = "",
                    AutoButtonColor = false,
                    LayoutOrder = i,
                    ZIndex = 72,
                }, outList)
                make("TextLabel", {
                    Size = UDim2.new(1, -96, 1, 0),
                    BackgroundTransparency = 1,
                    Text = item.key,
                    TextColor3 = C.ice,
                    Font = Enum.Font.Code,
                    TextSize = 10,
                    TextXAlignment = Enum.TextXAlignment.Left,
                }, line)
                make("TextLabel", {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, 0, 0, 0),
                    Size = UDim2.fromOffset(92, 22),
                    BackgroundTransparency = 1,
                    Text = (LIC.human(item.exp)):upper(),
                    TextColor3 = C.cyan,
                    Font = Enum.Font.GothamBold,
                    TextSize = 9,
                    TextXAlignment = Enum.TextXAlignment.Right,
                }, line)
                line.MouseButton1Click:Connect(function()
                    if type(setclipboard) == "function" then
                        pcall(setclipboard, item.key)
                        guiState.notify("Key copied: " .. item.key, "ok")
                    end
                end)
            end
        end

        makeBtn.MouseButton1Click:Connect(function()
            local spec = durations[chosen]
            local made, payload = LIC.generate(spec[2], amount)
            lastJson = payload
            renderMade(made or {})
            guiState.notify(string.format("%d key(s) · %s", #(made or {}), spec[1]), "ok")
        end)

        copyAll.MouseButton1Click:Connect(function()
            if not lastJson then
                guiState.notify("Generate a key first.", "warn")
                return
            end
            if type(setclipboard) == "function" then
                pcall(setclipboard, lastJson)
                guiState.notify("JSON list copied.", "ok")
            else
                guiState.notify("Clipboard unavailable on this executor.", "err")
            end
        end)

        local function tryPass()
            if LIC.normalize and LIC.normalize(passField.Text) == LIC.normalize(LIC.pass) then
                gate.Visible = false
                box.Visible = true
                passNote.Text = ""
            else
                passNote.Text = "wrong password"
                passNote.TextColor3 = C.red
                tween(passField, 0.12, {BackgroundColor3 = Color3.fromRGB(46, 24, 32)})
                tween(passField, 0.24, {BackgroundColor3 = C.panel2}, Enum.EasingStyle.Quint)
            end
        end
        passBtn.MouseButton1Click:Connect(tryPass)
        passField.FocusLost:Connect(function(enter) if enter then tryPass() end end)

        genUI = {back = back}
        guiState.notify("Generator opened.", "ok")
    end

    genBtn.MouseButton1Click:Connect(openKeygen)
    genBtn.MouseEnter:Connect(function()
        tween(genBtn, 0.14, {BackgroundTransparency = 0.12})
    end)
    genBtn.MouseLeave:Connect(function()
        tween(genBtn, 0.16, {BackgroundTransparency = 0})
    end)
end

-- ------------------------------------------------------------------
-- mise à jour du hub : build locale, source distante, relance à chaud
-- ------------------------------------------------------------------
do
    local upRow = row(cfgPage, "Update", nil, 88)

    guiState.updLbl = make("TextLabel", {
        Position = UDim2.fromOffset(16, 32),
        Size = UDim2.new(1, -252, 0, 16),
        BackgroundTransparency = 1,
        Text = string.format("build %s  ·  %s  ·  %s", BUILD.tag, BUILD.id, BUILD.date),
        TextColor3 = C.ice,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, upRow)

    guiState.updSub = make("TextLabel", {
        Position = UDim2.fromOffset(16, 54),
        Size = UDim2.new(1, -252, 0, 16),
        BackgroundTransparency = 1,
        Text = "never checked",
        TextColor3 = C.muted,
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, upRow)

    local chk = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -124, 0.5, 0),
        Size = UDim2.fromOffset(104, 26),
        BackgroundColor3 = C.panel3,
        Text = "CHECK",
        TextColor3 = C.ice,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, upRow)
    round(chk, 8)
    chk.MouseButton1Click:Connect(function()
        UPDATE.check(false)
    end)

    local upBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(104, 26),
        BackgroundColor3 = C.purple,
        Text = "INSTALLER",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, upRow)
    round(upBtn, 8)
    upBtn.MouseButton1Click:Connect(function()
        local ok, err = pcall(guiState.updateNow)
        if not ok then guiState.notify("Update failed: " .. tostring(err), "err") end
    end)
end

-- URL raw de la build : posée par le loader dans getgenv().ZYON_URL, mais
-- éditable ici quand le hub est chargé à la main. Sans elle, CHECK et
-- INSTALLER ne trouvent aucune source.
do
    local uRow = row(cfgPage, "Update source",
        "Raw .lua URL — empty = the loader one", 96)

    local field = make("TextBox", {
        Position = UDim2.fromOffset(14, 48),
        Size = UDim2.new(1, -28, 0, 32),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        Text = (type(CFG.update.url) == "string") and CFG.update.url or "",
        PlaceholderText = "https://files.catbox.moe/xxxxxx.lua",
        ClearTextOnFocus = false,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextColor3 = C.ice,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, uRow)
    round(field, 8)
    outline(field, C.line, 1, 0.6)
    make("UIPadding", {
        PaddingLeft = UDim.new(0, 10),
        PaddingRight = UDim.new(0, 10),
    }, field)

    local function commitUrl()
        local v = tostring(field.Text or ""):gsub("%s+", "")
        CFG.update.url = v
        UPDATE.state = "idle"
        UPDATE.remoteId, UPDATE.remoteBody = nil, nil
        UPDATE.paint()
        if #v > 5 then
            guiState.notify("Source saved · CHECK to test", "ok")
        else
            guiState.notify("Source cleared · the loader takes over", "warn")
        end
    end
    field.FocusLost:Connect(commitUrl)
end

toggleWidget(cfgPage, CFG.update, "auto", "Auto check",
    "the hub re-reads its source and offers the new build", nil)
sliderWidget(cfgPage, CFG.update, "every", "Check interval (s)", 30, 900, 0, nil)

--====================================================================
-- page Theme — accent réglable en RGB, aperçu vivant
--====================================================================
local themePage = newPage("Theme")
heading(themePage, "Theme",
    "Hub accent in RGB, adjustable animation, synced ESP. The hue is rewritten on the gradients already placed: nothing is rebuilt, no click is intercepted.")

do
    local prev = pageBox(themePage, 144)

    local swatch = make("Frame", {
        Position = UDim2.fromOffset(16, 16),
        Size = UDim2.new(1, -32, 0, 56),
        BackgroundColor3 = C.purple,
        BorderSizePixel = 0,
    }, prev)
    round(swatch, 10)
    guiState.previewGrad = make("UIGradient", {
        Color = ColorSequence.new(C.violet, C.ice),
        Rotation = 24,
    }, swatch)
    guiState.animGrad(guiState.previewGrad, {speed = 0.60, spread = 0.22, sat = 0.82, val = 1.00})

    make("TextLabel", {
        Position = UDim2.fromOffset(16, 78),
        Size = UDim2.new(1, -32, 0, 14),
        BackgroundTransparency = 1,
        Text = "LIVE PREVIEW  ·  the hue cycles ~18 times per second",
        TextColor3 = C.ice,
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, prev)

    local palettes = {
        {"CYAN",   52, 214, 240},
        {"VIOLET", 150, 110, 255},
        {"ROSE",   255, 96, 180},
        {"VERT",   66, 232, 158},
        {"OR",     255, 196, 74},
        {"BLEU",   86, 140, 255},
    }
    for i, p in ipairs(palettes) do
        local chip = make("TextButton", {
            Position = UDim2.fromOffset(16 + (i - 1) * 78, 100),
            Size = UDim2.fromOffset(70, 26),
            BackgroundColor3 = Color3.fromRGB(p[2], p[3], p[4]),
            Text = p[1],
            TextColor3 = Color3.fromRGB(8, 16, 20),
            Font = Enum.Font.GothamBold,
            TextSize = 9,
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, prev)
        round(chip, 8)
        chip.MouseButton1Click:Connect(function()
            local rgb = CFG.theme.rgb
            rgb[1], rgb[2], rgb[3] = p[2], p[3], p[4]
            guiState.applyTheme()
            refreshValue(rgb, 1)
            refreshValue(rgb, 2)
            refreshValue(rgb, 3)
            guiState.notify("Palette " .. p[1] .. " appliede.", "ok")
        end)
    end
end

do
    local rgb = CFG.theme.rgb
    local function onRgb() guiState.applyTheme() end
    sliderWidget(themePage, rgb, 1, "Red (R)  0-255", 0, 255, 0, onRgb)
    sliderWidget(themePage, rgb, 2, "Green (G)  0-255", 0, 255, 0, onRgb)
    sliderWidget(themePage, rgb, 3, "Blue (B)  0-255", 0, 255, 0, onRgb)
end

dropdownWidget(themePage, CFG.theme, "mode", "Accent animation",
    {"Rainbow", "Breathing", "Static"},
    function() guiState.applyTheme() end,
    "Rainbow = drifting hue · Breathing = short pulse · Static = still accent")

do
    local function onAnim() guiState.applyTheme() end
    sliderWidget(themePage, CFG.theme, "speed", "Animation speed (x)", 0, 3, 2, onAnim)
    sliderWidget(themePage, CFG.theme, "sat", "Saturation", 0, 1, 2, onAnim)
    sliderWidget(themePage, CFG.theme, "val", "Brightness", 0.2, 1, 2, onAnim)
end

toggleWidget(themePage, CFG.theme, "followEsp", "ESP colour",
    "boxes, tracers and head dots take the current hue", function(v)
        if v and CFG.visuals.colorBox then
            local rgb = CFG.theme.rgb
            CFG.visuals.colorBox[1] = rgb[1]
            CFG.visuals.colorBox[2] = rgb[2]
            CFG.visuals.colorBox[3] = rgb[3]
        end
    end)

actionButton(themePage, "Reset the accent",
    "back to the house cyan (52, 214, 240), rainbow animation",
    "RESET", C.cyan, function()
        local rgb = CFG.theme.rgb
        rgb[1], rgb[2], rgb[3] = 52, 214, 240
        CFG.theme.mode, CFG.theme.speed, CFG.theme.sat, CFG.theme.val = "Rainbow", 1.00, 0.70, 0.96
        CFG.theme.followEsp = true
        guiState.applyTheme()
        refreshValue(rgb, 1)
        refreshValue(rgb, 2)
        refreshValue(rgb, 3)
        refreshValue(CFG.theme, "mode")
        refreshValue(CFG.theme, "speed")
        refreshValue(CFG.theme, "sat")
        refreshValue(CFG.theme, "val")
        refreshValue(CFG.theme, "followEsp")
        guiState.notify("Theme reset.", "ok")
    end)

end -- 9c. pages Farm / Remotes / Config

--====================================================================
-- 9d. dedicated page per supported game
--====================================================================
-- Every catalog game gets its own page and its own nav entry: aim, ESP, farm
-- and collection controls for that game in one place, no cross-game pile.
do

local function applyProfileRow(page, entry)
    local f, desc = row(page, "Profile",
        "preset + recommended cheats for " .. entry.name, 66)
    local btn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(150, 28),
        BackgroundColor3 = C.purple,
        BackgroundTransparency = 0.12,
        Text = "APPLY PROFILE",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, f)
    round(btn, 8)
    outline(btn, C.line, 1, 0.55)
    btn.MouseButton1Click:Connect(function()
        chooseGame(entry)
        desc.Text = entry.farm
            and "profile loaded - F2 starts the farm"
            or "profile loaded - combat settings are live"
        desc.TextColor3 = C.green
        btn.Text = "LOADED"
        task.delay(1.4, function()
            if btn.Parent then btn.Text = "APPLY PROFILE" end
        end)
    end)
end

local function detectRow(page, entry)
    local _, desc = row(page, "Detection", "reading the running place...", 60)
    onDetect(function(d)
        if not d then return end
        if d.key == entry.key then
            desc.Text = string.format("detected - score %d", d.score or 0)
            desc.TextColor3 = C.green
        elseif d.name then
            desc.Text = string.format("current place looks like %s - this page stays manual", d.name)
            desc.TextColor3 = C.muted
        else
            desc.Text = "not detected - the profile below works anyway"
            desc.TextColor3 = C.muted
        end
    end)
end

local function combatSection(page)
    heading(page, "Aim", "Shared with the Combat page: one config, two views.")
    toggleWidget(page, CFG.combat, "aimbot", "Enable aimbot", "Z toggles it in game", function(v)
        if v and CFG.combat.fovCircle then ensureFovCircle() end
    end)
    dropdownWidget(page, CFG.combat, "mode", "Mode", {"ADS", "Hold", "Toggle", "Always"}, nil,
        "ADS = lock only while aiming (right click) or firing (left click)")
    dropdownWidget(page, CFG.combat, "part", "Target part", {"Head", "HumanoidRootPart", "Nearest"})
    dropdownWidget(page, CFG.combat, "mouseAim", "Aim channel", {"Auto", "Camera", "Mouse"}, nil,
        "Auto picks camera or mouse depending on what the game honours")
    sliderWidget(page, CFG.combat, "fov", "FOV (pixels)", 20, 500, 0, nil)
    sliderWidget(page, CFG.combat, "aimDist", "Aim range (studs)", 50, 2000, 0, nil)
    sliderWidget(page, CFG.combat, "smooth", "Smoothing", 0.02, 1, 2, nil)
    sliderWidget(page, CFG.combat, "prediction", "Prediction", 0, 1.5, 2, nil)
    toggleWidget(page, CFG.combat, "teamCheck", "Ignore teammates", "Off by default: most shooters put everyone on one team")
    toggleWidget(page, CFG.combat, "wallCheck", "Line of sight check", "Raycast before locking")
    toggleWidget(page, CFG.combat, "sticky", "Sticky target", "Keeps the target instead of jumping between players")
    toggleWidget(page, CFG.combat, "silent", "Silent aim", "Hooks ViewportPointToRay / ScreenPointToRay", function(v)
        if v then silentHook.blocked = false; installSilentHooks() end
    end)
    toggleWidget(page, CFG.combat, "fovCircle", "Draw FOV circle", nil)
end

local function visualSection(page)
    heading(page, "Visuals", "ESP for this game, same renderer as the Visuals page.")
    toggleWidget(page, CFG.visuals, "enabled", "Enable ESP", nil)
    toggleWidget(page, CFG.visuals, "box", "Box", nil)
    toggleWidget(page, CFG.visuals, "name", "Name", nil)
    toggleWidget(page, CFG.visuals, "health", "Health bar", nil)
    toggleWidget(page, CFG.visuals, "distance", "Distance", nil)
    toggleWidget(page, CFG.visuals, "tracer", "Tracers", nil)
    toggleWidget(page, CFG.visuals, "skeleton", "Skeleton", nil)
    toggleWidget(page, CFG.visuals, "chams", "Chams (Highlight)", nil)
    toggleWidget(page, CFG.visuals, "headDot", "Head dot", "Marks the part the aimbot locks")
    dropdownWidget(page, CFG.visuals, "tracerFrom", "Tracer origin", {"Bottom", "Center"})
    sliderWidget(page, CFG.visuals, "maxDist", "Max distance", 50, 5000, 0, nil)
end

local function farmSection(page, entry)
    if not entry.farm then return end
    heading(page, "Farm", "Auto farm tuned for " .. entry.name .. ".")
    toggleWidget(page, CFG.farm, "enabled", "Enable farm", "off at load - turn it on in game", function(v)
        if v then Farm.attackAt = 0 end
    end)
    dropdownWidget(page, CFG.farm, "mode", "Attack", {"Click", "Remote", "Both"}, nil,
        "Remote replays the captured call - Both = click + remote")
    dropdownWidget(page, CFG.farm, "clickMode", "Click sent to the game", {"Activate", "Click", "Both"}, nil,
        "Activate = Tool:Activate - Click = VirtualUser, the desktop cursor stays put")
    sliderWidget(page, CFG.farm, "range", "Search range (studs)", 20, 600, 0, nil)
    sliderWidget(page, CFG.farm, "interval", "Attack interval (s)", 0.05, 1, 2, nil)
    sliderWidget(page, CFG.farm, "hitRange", "Hit range (studs)", 4, 40, 0, nil)
    toggleWidget(page, CFG.farm, "walk", "Walk to target", nil)
    toggleWidget(page, CFG.farm, "tp", "Teleport to target", "3 studs behind the target, no MoveTo")
    if entry.load and entry.load.farm and entry.load.farm.eggs then
        toggleWidget(page, CFG.farm, "eggs", "Egg mode", "scan eggs, walk, prompt, ESP instead of combat")
    end
    toggleWidget(page, CFG.farm, "prompts", "Trigger ProximityPrompts", "pickup without contact")
    toggleWidget(page, CFG.farm, "autoQuest", "Auto quest", "replays the Quest slot")
    toggleWidget(page, CFG.farm, "autoSell", "Auto sell", "replays the Sell slot")
end

local function collectSection(page)
    heading(page, "Collection", "Ground loot, chests and fruit for this game.")
    toggleWidget(page, CFG.collect, "enabled", "Enable collection", "chests, fruit and ground items")
    toggleWidget(page, CFG.collect, "chest", "Chests", "chest - coffer - crate - treasure - barrel")
    sliderWidget(page, CFG.collect, "chestRange", "Chest range (studs)", 10, 1000, 0, nil)
    toggleWidget(page, CFG.collect, "orb", "Fruit and loot", "fruit - orb - coin - gold - crystal - gem - soul")
    sliderWidget(page, CFG.collect, "orbRange", "Loot range (studs)", 10, 1000, 0, nil)
    toggleWidget(page, CFG.collect, "tp", "Teleport fallback", "used when firetouchinterest is missing")
    sliderWidget(page, CFG.collect, "every", "Collect frequency (s)", 0.5, 3, 1, nil)
end

local function mobSection(page)
    heading(page, "NPC ESP", "Boxes on mobs for this game.")
    toggleWidget(page, CFG.mobEsp, "enabled", "NPC ESP", nil)
    sliderWidget(page, CFG.mobEsp, "range", "ESP range (studs)", 20, 1500, 0, nil)
    sliderWidget(page, CFG.mobEsp, "textSize", "Text size", 8, 22, 0, nil)
end

for _, entry in ipairs(GAME_CATALOG) do
    local page = newPage(entry.name)
    heading(page, entry.name, string.format("%s  ·  %s",
        entry.genre or "Game", entry.note or ""))
    applyProfileRow(page, entry)
    detectRow(page, entry)
    textBlock(page, "CHEATS", table.concat(entry.cheats or {}, "  ·  "), 96)
    combatSection(page)
    visualSection(page)
    if entry.farm then
        farmSection(page, entry)
        collectSection(page)
    end
    if entry.load and entry.load.mobEsp then mobSection(page) end
end

end

--====================================================================
-- 10. navigation
--====================================================================

-- Groupes et openPage ne servent qu'ici : bloc refermé après l'ouverture de
-- la page d'accueil.
do

-- Quatre sections au lieu d'une liste plate : on retrouve un réglage en
-- sachant où il vit, pas en relisant douze lignes identiques.
-- Four sections plus one dynamic group: every supported game has its own
-- entry, so a setting is found on the page it belongs to.
local navGroups = {
    {"GAME",    {{"Home", "⌂"}, {"Game", "▣"}, {"Games", "◈"}}},
    {"COMBAT",  {{"Combat", "◎"}, {"Visuals", "▦"}, {"Movement", "➤"}}},
    {"AUTO",    {{"Farm", "❖"}, {"Remotes", "⇄"}}},
    {"SYSTEM",  {{"Misc", "✦"}, {"Theme", "◐"}, {"Config", "⚙"}}},
}

do
    local games = {}
    for _, entry in ipairs(GAME_CATALOG) do
        games[#games + 1] = {entry.name, "◆"}
    end
    if #games > 0 then
        table.insert(navGroups, 2, {"PER GAME", games})
    end
end

-- The sidebar list scrolls: the catalog grows, the window does not.
-- Selection is carried by the row itself (background + label colour), so no
-- sliding pill has to track a scroll offset.
local navY = {}

openPage = function(name)
    if activePage and pages[activePage] and activePage ~= name then
        pages[activePage].Visible = false
    end
    activePage = name
    local page = pages[name]
    page.Visible = true
    page.CanvasPosition = Vector2.zero
    -- glissement latéral : la page arrive de la droite, elle ne clignote pas
    page.Position = UDim2.fromOffset(20, 0)
    tween(page, 0.30, {Position = UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quint)

    -- balayage d'accent en haut du contenu : marque le changement de page
    if guiState.sweep then
        local s = guiState.sweep
        s.Size = UDim2.new(0, 0, 0, 2)
        s.BackgroundTransparency = 0.1
        tween(s, 0.50, {Size = UDim2.new(1, 0, 0, 2), BackgroundTransparency = 1},
            Enum.EasingStyle.Quint)
    end

    -- keep the active row visible in the scrolled list
    local target = navY[name] or 0
    local maxScroll = math.max(0, (navHolder.CanvasSize.Y.Offset or 0) - navHolder.AbsoluteSize.Y)
    tween(navHolder, 0.24, {
        CanvasPosition = Vector2.new(0, math.clamp(target - 80, 0, maxScroll)),
    }, Enum.EasingStyle.Quint)

    for pageName, button in pairs(navButtons) do
        local selected = pageName == name
        -- the selected row keeps its own background: no pill, no scroll drift
        tween(button, 0.18, {
            BackgroundTransparency = selected and 0 or 1,
            BackgroundColor3 = C.panel3,
        }, Enum.EasingStyle.Quad)
        local label = button:FindFirstChild("NavLabel")
        if label then
            tween(label, 0.20, {
                TextColor3 = selected and C.white or Color3.fromRGB(178, 214, 226),
            }, Enum.EasingStyle.Quad)
        end
        local iconLbl = button:FindFirstChild("NavIcon")
        if iconLbl then
            tween(iconLbl, 0.20, {
                TextColor3 = selected and C.cyan or C.violet,
            }, Enum.EasingStyle.Quad)
        end
    end
end

local order = 0
local y = 0
for _, group in ipairs(navGroups) do
    order = order + 1
    local cap = make("TextLabel", {
        LayoutOrder = order,
        Size = UDim2.new(1, 0, 0, 14),
        BackgroundTransparency = 1,
        Text = group[1],
        TextColor3 = C.muted,
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, navHolder)
    make("UIPadding", {PaddingLeft = UDim.new(0, 6)}, cap)
    y = y + 16

    for _, item in ipairs(group[2]) do
        local name, icon = item[1], item[2]
        order = order + 1
        local b = make("TextButton", {
            LayoutOrder = order,
            Size = UDim2.new(1, 0, 0, 26),
            BackgroundColor3 = C.panel2,
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 1,
        }, navHolder)
        round(b, 9)
        local iconLbl = make("TextLabel", {
            Name = "NavIcon",
            Position = UDim2.fromOffset(12, 0),
            Size = UDim2.fromOffset(22, 26),
            BackgroundTransparency = 1,
            Text = icon,
            TextColor3 = C.violet,
            Font = Enum.Font.GothamBold,
            TextSize = 14,
            ZIndex = 2,
        }, b)
        local textLbl = make("TextLabel", {
            Name = "NavLabel",
            Position = UDim2.fromOffset(40, 0),
            Size = UDim2.new(1, -48, 1, 0),
            BackgroundTransparency = 1,
            Text = name,
            TextColor3 = Color3.fromRGB(178, 214, 226),
            Font = Enum.Font.GothamSemibold,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, b)

        -- survol : le fond apparaît, l'icône s'allume, le label avance de 4 px.
        -- Sur la page active, le fond reste transparent : c'est la pilule qui
        -- tient le rôle, deux fonds se battraient.
        b.MouseEnter:Connect(function()
            if activePage ~= name then
                tween(b, 0.14, {BackgroundTransparency = 0}, Enum.EasingStyle.Quad)
                tween(textLbl, 0.16, {Position = UDim2.fromOffset(44, 0)},
                    Enum.EasingStyle.Quint)
                tween(textLbl, 0.14, {TextColor3 = C.white})
                tween(iconLbl, 0.14, {TextColor3 = C.cyan})
            end
        end)
        b.MouseLeave:Connect(function()
            if activePage ~= name then
                tween(b, 0.18, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad)
                tween(textLbl, 0.20, {Position = UDim2.fromOffset(40, 0)},
                    Enum.EasingStyle.Quint)
                tween(textLbl, 0.18, {TextColor3 = Color3.fromRGB(178, 214, 226)})
                tween(iconLbl, 0.18, {TextColor3 = C.violet})
            end
        end)

        navY[name] = y
        y = y + 28
        navButtons[name] = b
        b.MouseButton1Click:Connect(function() openPage(name) end)
    end
end
openPage("Home")

end

--====================================================================
-- 11. window drag / minimize / close
--====================================================================

local dragging, dragStart, startPos
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = main.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UIS.InputChanged:Connect(function(input)
    if not dragging then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

local restore = make("TextButton", {
    Size = UDim2.fromOffset(52, 52),
    Position = UDim2.new(0, 20, 0.5, -26),
    BackgroundColor3 = C.purple,
    Text = "Z",
    TextColor3 = C.white,
    Font = Enum.Font.GothamBlack,
    TextSize = 24,
    Visible = false,
    AutoButtonColor = false,
    BorderSizePixel = 0,
}, gui)
round(restore, 16)
outline(restore, C.cyan, 1.5, 0.1)

local function setGuiVisible(v)
    guiState.visible = v
    if v then
        main.Visible = true
        restore.Visible = false
        main.Size = UDim2.fromOffset(832, 570)
        tween(main, 0.26, {Size = UDim2.fromOffset(880, 600)}, Enum.EasingStyle.Quint)
    else
        tween(main, 0.14, {Size = UDim2.fromOffset(832, 570)}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        task.delay(0.14, function()
            if guiState.visible then return end
            main.Visible = false
            restore.Visible = CFG.gui.floatBtn and true or false
        end)
    end
end

applyFloat = function()
    if not guiState.visible then
        restore.Visible = CFG.gui.floatBtn and true or false
    end
end

toggleGui = function()
    setGuiVisible(not guiState.visible)
end

minimize.MouseButton1Click:Connect(function() setGuiVisible(false) end)
restore.MouseButton1Click:Connect(function() setGuiVisible(true) end)

--====================================================================
-- 12. watermark
--====================================================================

local watermark
local function ensureWatermark()
    if watermark and watermark.Parent then return watermark end
    watermark = make("TextLabel", {
        Position = UDim2.new(0, 16, 0, 12),
        Size = UDim2.fromOffset(220, 18),
        BackgroundTransparency = 1,
        Text = "ZYON HUB v3",
        TextColor3 = C.white,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextStrokeTransparency = 0.6,
    }, overlayGui())
    return watermark
end

--====================================================================
-- 13. keybinds
--====================================================================

local miscConns = {}
-- Suivi de la taille du viewport et des remplacements de caméra.
local viewportConn
local function bindMenuViewport()
    if viewportConn then viewportConn:Disconnect() end
    local camera = Workspace.CurrentCamera
    if camera then
        viewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            applyGuiScale(CFG.gui.scale)
        end)
    end
    applyGuiScale(CFG.gui.scale)
end
table.insert(miscConns, Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindMenuViewport))
table.insert(miscConns, {Disconnect = function()
    if viewportConn then viewportConn:Disconnect(); viewportConn = nil end
end})
bindMenuViewport()

local keyConn = UIS.InputBegan:Connect(function(input, gp)
    if gp or UIS:GetFocusedTextBox() then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local name = input.KeyCode.Name
    if name == CFG.keys.gui then
        toggleGui()
    elseif name == CFG.keys.aimToggle then
        if CFG.combat.mode == "Toggle" then
            aim.toggle = not aim.toggle
        else
            CFG.combat.aimbot = not CFG.combat.aimbot
        end
        if CFG.combat.aimbot and CFG.combat.fovCircle then ensureFovCircle() end
    elseif name == CFG.keys.farmToggle then
        CFG.farm.enabled = not CFG.farm.enabled
        Farm.attackAt = 0
        refreshValue(CFG.farm, "enabled")
    elseif name == CFG.keys.panic then
        if genv.ZYON_V3 and genv.ZYON_V3.unload then genv.ZYON_V3.unload() end
    end
end)
table.insert(miscConns, keyConn)

table.insert(miscConns, UIS.JumpRequest:Connect(function()
    if not CFG.movement.infJump then return end
    local _, hum = getChar(LP)
    if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end) end
end))

table.insert(miscConns, LP.Idled:Connect(function()
    if not CFG.misc.antiAfk then return end
    local ok, vu = pcall(function() return cloneref(game:GetService("VirtualUser")) end)
    if ok and vu then
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end))

-- nouvelle caméra = nouveaux hooks silent à poser
table.insert(miscConns, Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    silentHook.installed = false
    silentHook.blocked = false
    silentHook.cam = nil
end))

--====================================================================
-- 14. config io
--====================================================================

local cfgPath = "zyon_v3_" .. tostring(game.PlaceId) .. ".json"

local function deepMerge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then
            deepMerge(dst[k], v)
        else
            dst[k] = v
        end
    end
end

local function saveConfig()
    if type(writefile) ~= "function" then return false end
    local ok, enc = pcall(function() return HttpService:JSONEncode(CFG) end)
    if not ok or not enc then return false end
    local ok2 = pcall(function() writefile(cfgPath, enc) end)
    return ok2
end

local function loadConfig()
    if type(readfile) ~= "function" then return false end
    if type(isfile) == "function" and not isfile(cfgPath) then return false end
    local ok, raw = pcall(function() return readfile(cfgPath) end)
    if not ok or not raw then return false end
    local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok2 or type(data) ~= "table" then return false end
    -- version différente = config d'une ancienne build : on l'ignore au lieu
    -- d'écraser les défauts actuels avec des valeurs périmées
    if data.version ~= CFG.version then return false end
    deepMerge(CFG, data)
    return true
end

-- retour homogène : un toast dit ce qui s'est passé, le libellé du bouton ne
-- porte plus seul l'information (illisible sur un 26 px)
local function toast(text, kind)
    if guiState and type(guiState.notify) == "function" then
        pcall(guiState.notify, text, kind)
    end
end

if saveBtn then
    saveBtn.MouseButton1Click:Connect(function()
        if saveConfig() then
            saveBtn.Text = "OK"
            task.delay(1, function() saveBtn.Text = "SAVE" end)
            toast("Config saved (place " .. tostring(game.PlaceId) .. ").", "ok")
        else
            saveBtn.Text = "N/A"
            task.delay(1, function() saveBtn.Text = "SAVE" end)
            toast("Save failed: writefile missing or refused.", "err")
        end
    end)
end

if loadBtn then
    loadBtn.MouseButton1Click:Connect(function()
        if loadConfig() then
            loadBtn.Text = "OK"
            task.delay(1, function() loadBtn.Text = "LOAD" end)
            toast("Config reloaded and applied.", "ok")
        else
            loadBtn.Text = "N/A"
            task.delay(1, function() loadBtn.Text = "LOAD" end)
            toast("No valid config for this build.", "warn")
        end
    end)
end

if panicBtn then
    panicBtn.MouseButton1Click:Connect(function()
        toast("Hub unloaded. Run the script again to come back.", "warn")
        if genv.ZYON_V3 and genv.ZYON_V3.unload then genv.ZYON_V3.unload() end
    end)
end

pcall(loadConfig)
-- le thème relu s'applique aux widgets déjà construits et aux ESP
pcall(function()
    guiState.applyTheme()
    local rgb = CFG.theme.rgb
    refreshValue(rgb, 1)
    refreshValue(rgb, 2)
    refreshValue(rgb, 3)
    for _, k in ipairs({"mode", "speed", "sat", "val", "followEsp"}) do
        refreshValue(CFG.theme, k)
    end
    refreshValue(CFG.update, "auto")
    refreshValue(CFG.update, "every")
end)
-- le choix de jeu se refait à chaque lancement : l'écran de sélection revient
CFG.detect.chosen = ""
applyGuiScale(CFG.gui.scale)

-- Detection différée : l'API doit avoir répondu pour que le nom serve. Le
-- second passage ne tourne que si le premier n'a rien reconnu (scan lancé
-- avant la réponse, nom encore générique).
if CFG.detect.auto then
    task.spawn(function()
        task.wait(0.8)
        pcall(detectNow)
        task.wait(3.5)
        if not DETECT.key then pcall(detectNow) end
    end)
end

--====================================================================
-- 15. main loop
--====================================================================

local connections = {}
local function add(c) table.insert(connections, c) return c end

local frame = 0
local fpsFrames, lastStatus = 0, tick()
local pulse = false

-- Rendu ESP exécuté *après* l'aimbot : sinon les boîtes sont calculées avec la
-- caméra d'avant la correction et glissent à côté des personnages dès que la
-- visée tourne.
local function espFrame()
    -- Amorce différée : on ne dessine pas pendant que l'interface se construit
    -- et que l'exécuteur digère l'injection. Un pic de création de formes juste
    -- après le load est le moment où les clients tombent.
    guiState.bootAt = guiState.bootAt or os.clock()
    if os.clock() - guiState.bootAt < 1.5 then return end
    frame = frame + 1
    if CFG.visuals.enabled and (frame % math.max(1, math.floor(CFG.visuals.divisor)) == 0) then
        renderEsp()
    elseif not CFG.visuals.enabled then
        for _, s in pairs(espStates) do hideEsp(s) end
        for _, h in pairs(chamStates) do h.Enabled = false end
    end
    renderFov()
    -- NPC ESP du module ferme : même frame, même correction caméra
    pcall(Farm.renderMobEsp)
    -- ESP des œufs (Steal An Egg) : pool séparé, même frame
    pcall(Farm.renderEggEsp)
end

local AIM_PRIORITY = nil

-- Dernière erreur d'exécution de l'aim : avalée par pcall, elle rendait
-- l'aimbot muet sans explication. Déclarée ici parce que le repli RenderStepped
-- plus bas l'écrit avant le bind principal.
local aimFault = nil

add(RunService.RenderStepped:Connect(function(dt)
    -- Repli si BindToRenderStep n'est pas disponible dans l'exécuteur : sans
    -- ça l'aimbot ne tournait jamais et rien ne le signalait.
    -- Chaque étage est isolé : une erreur par image dans une connexion nue
    -- crache des milliers de lignes par minute, et c'est l'exécuteur qui
    -- tombe sous le flot, pas le script.
    if not AIM_PRIORITY then
        local fine, err = pcall(aimStep, dt)
        if not fine then aimFault = tostring(err) end
        pcall(espFrame)
    end
    pcall(flyStep)

    local wm = watermark
    if wm then
        pcall(function()
            wm.Text = string.format("ZYON HUB v3  ·  aim %s  ·  farm %s",
                CFG.combat.aimbot and "on" or "off",
                CFG.farm.enabled and "on" or "off")
        end)
    end
end))

add(RunService.Stepped:Connect(function()
    pcall(applyMovement)
end))

-- L'aimbot tourne en dernier (RenderPriority.Last) : les jeux FPS écrivent leur
-- caméra à Camera/Character priority, donc tout ce qui est avant est écrasé.
local AIM_BIND = "ZYON_aim_" .. RN

local function bindAim()
    pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
    local priorities = {
        Enum.RenderPriority.Last.Value,
        Enum.RenderPriority.Last.Value - 10,
        Enum.RenderPriority.Camera.Value + 5,
    }
    for _, prio in ipairs(priorities) do
        local ok = pcall(function()
            RunService:BindToRenderStep(AIM_BIND, prio, function(dt)
                local fine, err = pcall(aimStep, dt)
                if not fine then aimFault = tostring(err) end
                if AIM_PRIORITY then pcall(espFrame) end
            end)
        end)
        if ok then return prio end
    end
    return nil
end

AIM_PRIORITY = bindAim()

add(RunService.Heartbeat:Connect(function()
    pcall(Farm.farmTick)
    fpsFrames = fpsFrames + 1

    -- Cyan animé : l'animation tourne à la fréquence des frames, pas au rythme
    -- du compteur de statut (1 s). Le voile balaie l'en-tête et la barre
    -- latérale par décalage d'offset, le titre tourne. Chaque écriture est
    -- isolée : une propriété refusée par le build du jeu ne coupe plus la boucle.
    if CFG.gui.accent and guiState.visible then
        local at = os.clock()
        pcall(function()
            local hg = guiState.headerGrad
            if hg then
                hg.Offset = Vector2.new(math.sin(at * 0.55) * 0.55, 0)
                hg.Rotation = (at * 9) % 360
            end
            local sg = guiState.sideGrad
            if sg then
                sg.Offset = Vector2.new(0, math.sin(at * 0.38 + 1.2) * 0.55)
            end
            if logoGrad then logoGrad.Rotation = (at * 60) % 360 end
            local tg = guiState.title
            if tg then tg.Rotation = (at * 35) % 360 end
            if bgGrad then bgGrad.Rotation = (at * 7) % 360 end
            local hl = headerLine and headerLine:FindFirstChildOfClass("UIGradient")
            if hl then hl.Offset = Vector2.new(math.sin(at * 1.2) * 0.45, 0) end
            -- teinte vivante : plafonnée à ~18 Hz, sinon la même seconde
            -- alloue soixante ColorSequence pour un décalage invisible
            if guiState.paintAnim and not (guiState.nextHue and at < guiState.nextHue) then
                guiState.nextHue = at + 0.055
                guiState.paintAnim(at)
            end
        end)
    end

    local now = tick()
    if now - lastStatus >= 1 then
        local fps = math.floor(fpsFrames / math.max(now - lastStatus, 0.001))
        local ping = math.floor(getPing() * 1000)
        headerStatus.Text = string.format("●  %d FPS  ·  %d ms", fps, ping)
        fpsFrames = 0
        lastStatus = now

        pulse = not pulse
        tween(headerStatus, 0.55, {TextColor3 = pulse and Color3.fromRGB(160, 255, 210) or C.green}, Enum.EasingStyle.Sine)

        if CFG.misc.watermark then ensureWatermark() end
        if watermark then watermark.Visible = CFG.misc.watermark end

        if sideFarmLbl then
            sideFarmLbl.Text = string.format("farm: %s  ·  spy: %s",
                CFG.farm.enabled and "on" or "off", CFG.spy.enabled and "on" or "off")
            sideFarmLbl.TextColor3 = CFG.farm.enabled and C.green or C.muted
        end
        if farmBadge then
            farmBadge.Text = CFG.farm.enabled and "FARM  ·  ON" or "FARM  ·  OFF"
            farmBadge.TextColor3 = CFG.farm.enabled and C.cyan or C.muted
            farmBadge.BackgroundColor3 = CFG.farm.enabled and Color3.fromRGB(26, 54, 64) or Color3.fromRGB(18, 36, 45)
        end
        if Farm.statusLbl and Farm.statusLbl.Parent then
            local ftgt = Farm.target and Farm.target.Name or "—"
            if CFG.farm.eggs then
                local e = Farm.eggTarget
                ftgt = e and (e.label or e.part.Name) or "—"
                Farm.statusLbl.Text = string.format("%s · egg mode · %d egg(s) · target %s%s",
                    CFG.farm.enabled and "ON" or "off", #Farm.eggs, tostring(ftgt),
                    Farm.lastErr and (" · " .. tostring(Farm.lastErr):sub(1, 44)) or "")
            else
                Farm.statusLbl.Text = string.format("%s · %d PNJ · cible %s · atk %s · %d call(s)%s",
                    CFG.farm.enabled and "ON" or "off", #Farm.mobs, ftgt,
                    Farm.slots.attack and "ok" or "—", #Farm.spy,
                    Farm.lastErr and (" · " .. tostring(Farm.lastErr):sub(1, 44)) or "")
            end
            Farm.lastErr = nil
        end
        if diagLbl then
            local cam = Workspace.CurrentCamera
            local camPos = cam and cam.CFrame.Position or Vector3.zero
            local limit = CFG.visuals.maxDist > 0 and CFG.visuals.maxDist or math.huge
            local seen = 0
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LP then
                    local c, _, r = getChar(plr)
                    if c and r and (r.Position - camPos).Magnitude <= limit then
                        seen = seen + 1
                    end
                end
            end
            local tgt = aim.target and aim.target.Name or "aucune"
            local part = aim.part and aim.part.Name or "-"
            local path
            if CFG.combat.silent then
                path = "silent"
            elseif mouseAimOn() then
                path = string.format("souris ×%.2f", mousAim.kx or 1)
            elseif not mousAim.avail then
                path = "camera (no mousemoverel)"
            elseif mousAim.mode == "camera" then
                path = "camera (mouse skipped)"
            else
                path = "camera"
            end
            local tdist = 0
            if aim.part and aim.part.Parent then
                tdist = math.floor((aim.part.Position - camPos).Magnitude)
            end
            local warn = ""
            if aimFault then
                warn = " · ERREUR aim: " .. tostring(aimFault):sub(1, 60)
            elseif mousAim.mode == "camera" and mousAim.avail
                and CFG.combat.mouseAim == "Auto" then
                warn = " · mousemoverel had no effect, camera channel"
            end
            -- locked/frames : preuve que la boucle tourne et qu'elle verrouille.
            -- frames figé = l'aim n'est pas appelé ; frames qui monte, locked à
            -- 0 et trigger open = aucune cible retenue (FOV, distance,
            -- ligne de vue). « sans vue » = cibles dans le FOV rejetées par le
            -- raycast : décocher « Line of sight check ».
            local gate = aimGate() and "trigger open" or "trigger closed"
            if aim.onTarget then gate = gate .. " · centre" end
            local hide = (aim.hidden or 0) > 0 and string.format(" · %d without line of sight", aim.hidden) or ""
            diagLbl.Text = string.format(
                "target %s (%s) %dm · gap %.1f° / %d px · %d player(s) · %s · %s · %s · %d/%d%s%s",
                tgt, part, tdist, aim.err or 0, math.floor(aim.px or 0), seen,
                HAS_DRAWING and "drawing" or "coregui",
                path, gate, aim.locked or 0, aim.frames or 0, hide, warn)
        end
    end
end))

add(LP.CharacterAdded:Connect(function()
    savedWalk = 16
    if CFG.movement.fly then
        stopFly()
        task.wait(1)
        if CFG.movement.fly then startFly() end
    end
end))

--====================================================================
-- 16. unload
--====================================================================

local function unload()
    guiState.alive = false
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(miscConns) do pcall(function() c:Disconnect() end) end

    pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)

    CFG.combat.silent = false
    aim.target, aim.part, aim.point, aim.active = nil, nil, nil, false
    aim.gateOn = false
    if type(restorefunction) == "function" then
        if silentHook.view then pcall(restorefunction, silentHook.view) end
        if silentHook.screen then pcall(restorefunction, silentHook.screen) end
    end
    silentHook.installed = false

    stopFly()

    -- module ferme : couper l'espion avant la GUI, sinon le hook reste posé
    CFG.farm.enabled = false
    CFG.spy.enabled = false
    pcall(Farm.removeSpy)
    pcall(Farm.clearMobEsp)
    pcall(Farm.clearEggEsp)

    for plr in pairs(espStates) do killEsp(plr) end
    for plr, h in pairs(chamStates) do
        pcall(function() h:Destroy() end)
        chamStates[plr] = nil
    end

    if fovCircle then fovCircle:remove() end
    if watermark then pcall(function() watermark:Destroy() end) end
    if Overlay then pcall(function() Overlay:Destroy() end) end
    if gui then pcall(function() gui:Destroy() end) end

    local _, hum = getChar(LP)
    if hum then
        pcall(function()
            hum.WalkSpeed = savedWalk
            hum.PlatformStand = false
        end)
    end

    genv.ZYON_V3 = nil
end

genv.ZYON_V3 = {
    cfg = CFG,
    unload = unload,
    espStates = espStates,
    fly = fly,
    aim = aim,
    farm = Farm,
    spyHook = Farm.spyHook,
    game = gameInfo,
    refreshGame = refreshGameInfo,
    -- détection : état, catalogue, relance, application du profil courant
    detect = detectNow,
    detectState = DETECT,
    catalog = GAME_CATALOG,
    profile = function() return gameByKey(DETECT.key) end,
    applyProfile = applyDetectedProfile,
}

--====================================================================
-- 15. mise à jour à chaud
--====================================================================
-- La source téléchargée est compilée avant tout démontage : si elle ne
-- compile pas, le hub en cours reste en place et la GUI reste utilisable.
guiState.updateNow = function()
    local body = UPDATE.body
    if type(body) ~= "string" or #body < 200000 then
        UPDATE.check(false)
        pcall(guiState.notify, "Check the source first (CHECK button).", "warn")
        return false
    end
    local chunk, cerr = loadstring(body, "=ZYON_HUB_V3")
    if type(chunk) ~= "function" then
        pcall(guiState.notify, "Source rejected by the compiler: " .. tostring(cerr), "err")
        return false
    end

    pcall(saveConfig)
    pcall(guiState.notify, "Installing build " .. tostring(UPDATE.remoteId or "?") .. " · rechargement…", "ok")

    task.spawn(function()
        task.wait(0.35)
        guiState.alive = false
        pcall(unload)
        task.wait(0.25)
        local ok, err = pcall(chunk)
        if not ok then
            warn("[ZYON HUB] reload failed: " .. tostring(err))
        end
    end)
    return true
end

UPDATE.paint()

if CFG.update.auto then
    task.spawn(function()
        task.wait(8)
        while guiState.alive do
            pcall(UPDATE.check, true)
            local every = tonumber(CFG.update.every) or 120
            task.wait(math.clamp(every, 30, 900))
        end
    end)
end

print(string.format("[ZYON HUB v3] loaded - drawing=%s place=%d", tostring(HAS_DRAWING), game.PlaceId))

end

scene2()
-- tail: typographie + farm
