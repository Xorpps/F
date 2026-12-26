-- AUTO FARM v8 | Chop a Tree and Grow an Egg
repeat task.wait() until game:IsLoaded()
local player = game:GetService("Players").LocalPlayer
local env = (getgenv and getgenv()) or _G
local ID = tostring(os.clock())
env.TF_ID = ID
if env.TF_GUI then env.TF_GUI:Destroy() end
workspace.CurrentCamera.CameraType = Enum.CameraType.Custom

local MIN_TINGGI = 8  -- di bawah ini dianggap tunggul
local LEBAR = 100     -- setengah lebar area farm
local JEDA = 0.1      -- detik di tiap pohon sebelum pindah
local BARIS = 15      -- pohon dalam rentang jarak ini dianggap satu baris
local MAKS = 5        -- tidak tumbang sebanyak ini = dianggap hiasan

local farming, useAxe = false, true
local chocoOnly = false
local chocoLabels = {}
local sprinkles = {}
local manualStrength
local gate, dir
local skip, tries = {}, {}
local cache = {trees = {}, signs = {}, treeTime = -99, signTime = -99}
local status = function() end
local function alive() return env.TF_ID == ID end

---------------- HIASAN DAN KAMERA ----------------
local Http = game:GetService("HttpService")
local FILE = "autofarm_hiasan.json"
local decor = {}
pcall(function() decor = Http:JSONDecode(readfile(FILE)) end)
local function isDecor(base)
    for _, d in ipairs(decor) do
        if (Vector3.new(d[1], base.Y, d[2]) - base).Magnitude < 6 then return true end
    end
    return false
end
local stillCamera = true
local function freezeCamera(on)
    local cam = workspace.CurrentCamera
    cam.CameraType = (on and stillCamera) and Enum.CameraType.Scriptable or Enum.CameraType.Custom
end

---------------- ANGKA ----------------
local UNIT = {k = 1e3, m = 1e6, b = 1e9, t = 1e12, qa = 1e15, qd = 1e15, qi = 1e18,
    qn = 1e18, sx = 1e21, sp = 1e24, oc = 1e27, no = 1e30, dc = 1e33}
local function toNumber(text)
    local n, u = tostring(text):gsub(",", ""):lower():match("([%d%.]+)%s*(%a*)")
    n = tonumber(n)
    if not n then return nil end
    if u == "" then return n end
    return UNIT[u] and n * UNIT[u]
end
local function myStrength()
    if manualStrength then return manualStrength end
    local stats = player:FindFirstChild("leaderstats")
    for _, v in ipairs(stats and stats:GetChildren() or {}) do
        if v.Name:lower():find("strength") then return toNumber(v.Value) end
    end
end

---------------- GERBANG DAN ZONA ----------------
local function guiPosition(label)
    local g = label:FindFirstAncestorWhichIsA("SurfaceGui") or label:FindFirstAncestorWhichIsA("BillboardGui")
    local part = g and (g.Adornee or g:FindFirstAncestorWhichIsA("BasePart"))
    if part and part:IsA("BasePart") then return part.Position, g end
end
local function readSigns()
    local signs, found = {}, {}
    for _, root in ipairs({workspace, player.PlayerGui}) do
        for _, o in ipairs(root:GetDescendants()) do
            if o:IsA("TextLabel") then
                local text = o.Text:gsub("<[^>]->", ""):lower()
                local pos, g = guiPosition(o)
                if pos then
                    if text:find("new trees") or text:find("pohon baru") then found.gate = pos end
                    if text:find("strength") and not signs[g] then
                        local all = ""
                        for _, l in ipairs(g:GetDescendants()) do
                            if l:IsA("TextLabel") then all = all .. " " .. l.Text:gsub("<[^>]->", "") end
                        end
                        -- angka bersatuan terbesar di papan, misalnya 10K
                        local need
                        for num in all:gmatch("[%d%.,]+%a+") do
                            local v = toNumber(num)
                            if v and (not need or v > need) then need = v end
                        end
                        if need then signs[g] = {pos = pos, need = need} end
                    end
                end
            end
        end
    end
    return found.gate, signs
end

---------------- POHON ----------------
-- kotak pembungkus dari bagian pohon yang terlihat
local function bounds(m)
    local lo, hi
    for _, p in ipairs(m:GetDescendants()) do
        if p:IsA("BasePart") and p.Transparency < 0.9 then
            local c, s = p.CFrame, p.Size / 2
            local r, u, l = c.RightVector, c.UpVector, c.LookVector
            local e = Vector3.new(
                math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
                math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
                math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z)
            lo = lo and lo:Min(p.Position - e) or p.Position - e
            hi = hi and hi:Max(p.Position + e) or p.Position + e
        end
    end
    return lo, hi
end
local function standing(m)
    if not m.Parent then return false end
    local lo, hi = bounds(m)
    if not lo or hi.Y - lo.Y < MIN_TINGGI then return false end
    return true, Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
end
local function isTree(o)
    if not o:IsA("Model") then return false end
    local n = o.Name:lower()
    if not n:find("tree") or n:find("christmas") or n:find("xmas") then return false end
    -- abaikan folder/model besar yang berisi banyak pohon
    for _, c in ipairs(o:GetChildren()) do
        if c:IsA("Model") and c.Name:lower():find("tree") then return false end
    end
    return true
end

-- deteksi mutasi coklat
local function hasChoco(text)
    text = tostring(text):lower()
    return text:find("chocolate") or text:find("coklat") or text:find("cokelat")
end
-- meses: batang kecil memanjang berwarna merah atau hijau
local function sprinkleColor(p)
    local v = p.Size
    local big = math.max(v.X, v.Y, v.Z)
    local mid = v.X + v.Y + v.Z - big - math.min(v.X, v.Y, v.Z)
    if big > 4 or big < mid * 1.8 then return nil end
    local c = p.Color
    if c.R > 0.6 and c.G < 0.35 and c.B < 0.35 then return "red" end
    if c.G > 0.5 and c.R < 0.45 and c.B < 0.55 then return "green" end
end
local function hasSprinkles(lo, hi)
    local n, red, green = 0, false, false
    for _, e in ipairs(sprinkles) do
        local q = e.pos
        if q.X >= lo.X - 2 and q.X <= hi.X + 2 and q.Y >= (lo.Y + hi.Y) / 2 and q.Y <= hi.Y + 3
            and q.Z >= lo.Z - 2 and q.Z <= hi.Z + 2 then
            n += 1
            if e.color == "red" then red = true else green = true end
        end
    end
    return n >= 6 and red and green
end
-- daun coklat tua: sebagian besar bagian atas pohon berwarna coklat
local function brownCanopy(tree, lo, hi)
    local middle, brown, total = (lo.Y + hi.Y) / 2, 0, 0
    for _, o in ipairs(tree:GetDescendants()) do
        if o:IsA("BasePart") and o.Transparency < 0.9 and o.Position.Y > middle then
            local volume = o.Size.X * o.Size.Y * o.Size.Z
            local h, sat, val = o.Color:ToHSV()
            total += volume
            if h > 0.03 and h < 0.1 and sat > 0.5 and val > 0.2 and val < 0.75 then
                brown += volume
            end
        end
    end
    return total > 0 and brown / total > 0.7
end

local function isChoco(tree, base)
    if hasChoco(tree.Name) then return true end
    for k, v in pairs(tree:GetAttributes()) do
        if hasChoco(v) or (hasChoco(k) and v == true) then return true end
    end
    for _, o in ipairs(tree:GetDescendants()) do
        if hasChoco(o.Name) or (o:IsA("TextLabel") and hasChoco(o.Text)) then return true end
        local m = o:GetAttribute("Mutation")
        if m and hasChoco(m) then return true end
    end
    -- label yang berada di luar model pohon
    for _, pos in ipairs(chocoLabels) do
        if Vector3.new(pos.X - base.X, 0, pos.Z - base.Z).Magnitude < 8 then return true end
    end
    local lo, hi = bounds(tree)
    return lo ~= nil and (hasSprinkles(lo, hi) or brownCanopy(tree, lo, hi))
end

local function refresh()
    local now = os.clock()
    if now - cache.signTime > 15 then
        local foundGate, signs = readSigns()
        gate = gate or foundGate
        cache.signs, cache.signTime = signs, now
    end
    if now - cache.treeTime > 3 then
        local all = {}
        chocoLabels, sprinkles = {}, {}
        for _, o in ipairs(workspace:GetDescendants()) do
            if isTree(o) then table.insert(all, o) end
            if o:IsA("BasePart") and o.Transparency < 0.9 then
                local color = sprinkleColor(o)
                if color then table.insert(sprinkles, {pos = o.Position, color = color}) end
            end
            if o:IsA("TextLabel") and hasChoco(o.Text) and o.Text:lower():find("tree") then
                local pos = guiPosition(o)
                if pos then table.insert(chocoLabels, pos) end
            end
        end
        cache.trees, cache.treeTime = all, now
    end
end

local function pickTree(from)
    refresh()
    if not gate then
        cache.signTime = -99
        return nil, "Gerbang belum terbaca, dekati gerbang farm"
    end
    if not dir then
        local sum, n = Vector3.zero, 0
        for _, o in ipairs(cache.trees) do
            if o.Parent then
                sum += o:GetPivot().Position
                n += 1
            end
        end
        if n == 0 then return nil, "Model pohon tidak ditemukan" end
        local d = sum / n - gate
        dir = math.abs(d.X) > math.abs(d.Z) and Vector3.new(math.sign(d.X), 0, 0)
            or Vector3.new(0, 0, math.sign(d.Z))
    end
    local power = myStrength()
    local list, first, weak = {}, math.huge, 0
    for _, o in ipairs(cache.trees) do
        local ok, base = standing(o)
        if ok and (skip[o] or 0) < os.clock() and not isDecor(base) and (not chocoOnly or isChoco(o, base)) then
            local rel = base - gate
            local along = rel:Dot(dir)
            local side = (Vector3.new(rel.X, 0, rel.Z) - dir * along).Magnitude
            if along > -10 and side <= LEBAR then
                local need, last = 0, -math.huge
                for _, sign in pairs(cache.signs) do
                    local a = (sign.pos - gate):Dot(dir)
                    if a <= along and a > last then need, last = sign.need, a end
                end
                if power and need > power then
                    weak += 1
                else
                    table.insert(list, {tree = o, base = base, along = along})
                    first = math.min(first, along)
                end
            end
        end
    end
    -- hanya pilih dari baris terdepan (paling dekat gerbang)
    local best, bestDist = nil, math.huge
    for _, e in ipairs(list) do
        local dist = (e.base - from).Magnitude
        if e.along <= first + BARIS and dist < bestDist then best, bestDist = e, dist end
    end
    if best then return best.tree, best.base end
    return nil, weak > 0 and ("Sisa " .. weak .. " pohon butuh strength lebih")
        or chocoOnly and "Belum ada pohon coklat" or "Menunggu pohon tumbuh"
end

---------------- TEBANG ----------------
local function equipAxe(char, hum)
    local held = char:FindFirstChildOfClass("Tool")
    if held and held.Name:lower():find("axe") then return held end
    if useAxe then
        for _, t in ipairs(player.Backpack:GetChildren()) do
            if t:IsA("Tool") and t.Name:lower():find("axe") then
                hum:EquipTool(t)
                return t
            end
        end
    end
    return held
end
local function moveTo(char, hum, tree, base)
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local front = base + Vector3.new(0, 0, 4)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {char, tree}
    local hit = workspace:Raycast(front + Vector3.new(0, 8, 0), Vector3.new(0, -30, 0), params)
    local y = (hit and hit.Position.Y or base.Y) + hum.HipHeight + root.Size.Y / 2
    local pos = Vector3.new(front.X, y, front.Z)
    if (root.Position - pos).Magnitude > 2 then
        char:PivotTo(CFrame.lookAt(pos, Vector3.new(base.X, y, base.Z)))
    end
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
end
local function farmLoop(token)
    local function active() return farming and alive() and env.TF_RUN == token end
    while active() do
        local char = player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            local tree, info = pickTree(char:GetPivot().Position)
            if tree and active() then
                status("Menebang: " .. tree.Name)
                local base, start = info, os.clock()
                moveTo(char, hum, tree, base)
                local tool = equipAxe(char, hum)
                if tool then tool:Activate() else status("Kapak tidak ditemukan") end
                while active() and standing(tree) and os.clock() - start < JEDA do
                    task.wait()
                end
                if standing(tree) then
                    tries[tree] = (tries[tree] or 0) + 1
                    if tries[tree] >= MAKS then skip[tree], tries[tree] = os.clock() + 600, 0 end
                else
                    tries[tree] = nil
                end
            else
                status(info or "Berhenti")
                task.wait(2)
            end
        end
        task.wait()
    end
end

---------------- UI ----------------
local gui = Instance.new("ScreenGui")
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
env.TF_GUI = gui

local OFF, ON = Color3.fromRGB(55, 58, 70), Color3.fromRGB(40, 140, 70)
local function make(class, parent, x, y, w, h, text, color)
    local o = Instance.new(class, parent)
    o.Position, o.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
    o.BackgroundColor3, o.BorderSizePixel = color or OFF, 0
    if text then
        o.Text, o.TextColor3, o.TextWrapped = text, Color3.new(1, 1, 1), true
        o.Font, o.TextSize = Enum.Font.GothamBold, 12
    end
    Instance.new("UICorner", o)
    return o
end

local main = make("Frame", gui, 0, 0, 170, 312, nil, Color3.fromRGB(20, 22, 30))
main.Position = UDim2.new(0.5, -85, 0, 40)
main.Active, main.Draggable = true, true
local scale = Instance.new("UIScale", main)
scale.Scale = math.min(1, workspace.CurrentCamera.ViewportSize.Y * 0.8 / 312)

make("TextLabel", main, 6, 6, 128, 26, "AUTO FARM v8")
local close = make("TextButton", main, 138, 6, 26, 26, "X", Color3.fromRGB(180, 50, 50))
local allBtn = make("TextButton", main, 6, 38, 158, 32, "Farm Semua: OFF")
local chocoBtn = make("TextButton", main, 6, 74, 158, 32, "Farm Coklat: OFF")
local camBtn = make("TextButton", main, 6, 110, 158, 26, "Kamera Diam: ON", ON)
local decorBtn = make("TextButton", main, 6, 140, 158, 26, "Abaikan pohon terdekat")
local box = make("TextBox", main, 6, 170, 158, 26, "")
box.PlaceholderText, box.ClearTextOnFocus = "Strength, mis. 10.2Dc", false
local label = make("TextLabel", main, 6, 200, 158, 46, "Siap")
status = function(t) label.Text = t end

-- mode: "semua", "coklat", atau nil (berhenti)
local mode
local function setMode(new)
    mode = new
    farming, chocoOnly = new ~= nil, new == "coklat"
    env.TF_RUN = os.clock()
    allBtn.Text = "Farm Semua: " .. (new == "semua" and "ON" or "OFF")
    allBtn.BackgroundColor3 = new == "semua" and ON or OFF
    chocoBtn.Text = "Farm Coklat: " .. (new == "coklat" and "ON" or "OFF")
    chocoBtn.BackgroundColor3 = new == "coklat" and ON or OFF
    freezeCamera(farming)
    if farming then
        skip, tries = {}, {}
        cache.treeTime, cache.signTime = -99, -99
        task.spawn(farmLoop, env.TF_RUN)
    else
        status("Berhenti")
    end
end
allBtn.MouseButton1Click:Connect(function() setMode(mode ~= "semua" and "semua" or nil) end)
chocoBtn.MouseButton1Click:Connect(function() setMode(mode ~= "coklat" and "coklat" or nil) end)
local noclipBtn = make("TextButton", main, 6, 252, 77, 26, "NoClip: OFF")
local espBtn = make("TextButton", main, 87, 252, 77, 26, "ESP: OFF")
local serverBtn = make("TextButton", main, 6, 282, 158, 24, "Server Sepi")

-- NoClip
local noclip, changed = nil, {}
local function setNoclip(on)
    if noclip then noclip:Disconnect() noclip = nil end
    for part in pairs(changed) do part.CanCollide = true end
    changed = {}
    if on then
        noclip = game:GetService("RunService").Stepped:Connect(function()
            if not alive() then return setNoclip(false) end
            for _, o in ipairs(player.Character and player.Character:GetDescendants() or {}) do
                if o:IsA("BasePart") and o.CanCollide then
                    changed[o] = true
                    o.CanCollide = false
                end
            end
        end)
    end
    noclipBtn.Text = "NoClip: " .. (on and "ON" or "OFF")
    noclipBtn.BackgroundColor3 = on and ON or OFF
end

-- ESP player: siluet putih tembus tembok
local Players = game:GetService("Players")
local esp, marks = false, {}
local function setEsp(on)
    esp = on
    espBtn.Text = "ESP: " .. (on and "ON" or "OFF")
    espBtn.BackgroundColor3 = on and ON or OFF
    if not on then
        for _, h in pairs(marks) do h:Destroy() end
        marks = {}
    end
end
task.spawn(function()
    while alive() do
        if esp then
            for _, other in ipairs(Players:GetPlayers()) do
                local char = other ~= player and other.Character
                if char and (not marks[other] or marks[other].Adornee ~= char or not marks[other].Parent) then
                    if marks[other] then marks[other]:Destroy() end
                    local h = Instance.new("Highlight")
                    h.FillColor, h.OutlineColor = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
                    h.FillTransparency = 0.3
                    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    h.Adornee, h.Parent = char, gui
                    marks[other] = h
                end
            end
        end
        task.wait(1)
    end
end)

-- pindah ke server paling sepi
local SCRIPT_URL = "https://raw.githubusercontent.com/Xorpps/F/refs/heads/main/fruitfinder.lua"
local queued = false
local function smallServer()
    status("Mencari server sepi...")
    local ok, data = pcall(function()
        return Http:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId
            .. "/servers/Public?sortOrder=Asc&limit=100"))
    end)
    if not ok or not data.data then return status("Gagal mengambil daftar server, coba lagi") end
    local best
    for _, sv in ipairs(data.data) do
        if sv.id ~= game.JobId and sv.playing and sv.playing < sv.maxPlayers
            and (not best or sv.playing < best.playing) then
            best = sv
        end
    end
    if not best or best.playing >= #Players:GetPlayers() then
        return status("Tidak ada server yang lebih sepi")
    end
    local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
    if queue and not queued then
        queue(('loadstring(game:HttpGet("%s"))()'):format(SCRIPT_URL))
        queued = true
    end
    status("Pindah ke server " .. best.playing .. " pemain")
    local sent = pcall(function()
        game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, best.id, player)
    end)
    if not sent then status("Gagal pindah server, coba lagi") end
end

noclipBtn.MouseButton1Click:Connect(function() setNoclip(noclip == nil) end)
espBtn.MouseButton1Click:Connect(function() setEsp(not esp) end)
serverBtn.MouseButton1Click:Connect(smallServer)

close.MouseButton1Click:Connect(function()
    setMode(nil)
    setNoclip(false)
    setEsp(false)
    env.TF_ID = nil
    gui:Destroy()
end)
camBtn.MouseButton1Click:Connect(function()
    stillCamera = not stillCamera
    camBtn.Text = "Kamera Diam: " .. (stillCamera and "ON" or "OFF")
    camBtn.BackgroundColor3 = stillCamera and ON or OFF
    freezeCamera(farming)
end)
decorBtn.MouseButton1Click:Connect(function()
    local char = player.Character
    if not char then return end
    local pos = char:GetPivot().Position
    local best, dist = nil, 20
    for _, o in ipairs(workspace:GetDescendants()) do
        if isTree(o) then
            local ok, base = standing(o)
            if ok and not isDecor(base) and (base - pos).Magnitude < dist then
                best, dist = base, (base - pos).Magnitude
            end
        end
    end
    if not best then return status("Tidak ada pohon di dekatmu") end
    table.insert(decor, {best.X, best.Z})
    pcall(function() writefile(FILE, Http:JSONEncode(decor)) end)
    status("Pohon diabaikan (" .. #decor .. ")")
end)
box.FocusLost:Connect(function()
    manualStrength = toNumber(box.Text)
    skip = {}
end)
