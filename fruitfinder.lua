-- AUTO FARM v9 | Chop a Tree and Grow an Egg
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
local farmMode, picked, zonePick, giant, zones = "semua", {}, {}, nil, {}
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
                    local num = text:match("zone%s*(%d+)") or text:match("zona%s*(%d+)")
                        or text:match("wilayah%s*(%d+)")
                    if num then zones[tonumber(num)] = pos end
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

local function treeText(tree)
    local t = {tree.Name}
    for k, v in pairs(tree:GetAttributes()) do table.insert(t, k .. " " .. tostring(v)) end
    for _, o in ipairs(tree:GetDescendants()) do
        table.insert(t, o:IsA("TextLabel") and o.Text or o.Name)
        local m = o:GetAttribute("Mutation")
        if m then table.insert(t, tostring(m)) end
    end
    
    return table.concat(t, " "):lower()
end
local function matches(tree, base)
    if farmMode == "semua" then return true end
    if farmMode == "coklat" then return isChoco(tree, base) end
    if next(zonePick) then
        local along, zone, last = (base - gate):Dot(dir), nil, -math.huge
        for num, pos in pairs(zones) do
            local a = (pos - gate):Dot(dir)
            if a <= along and a > last then zone, last = num, a end
        end
        if not zonePick[zone] then return false end
    end
    local text = treeText(tree)
    if giant then
        local pct = tonumber(text:match("%+(%d+)%%"))
        if not pct or pct < giant[1] or pct > giant[2] then return false end
    end
    if not next(picked) then return true end
    for name in pairs(picked) do
        if text:find("%f[%a]" .. name:lower() .. "%f[%A]") then return true end
        if name == "Chocolate" and isChoco(tree, base) then return true end
    end
    return false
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
        if ok and (skip[o] or 0) < os.clock() and not isDecor(base) and matches(o, base) then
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
        or farmMode ~= "semua" and "Belum ada pohon yang cocok" or "Menunggu pohon tumbuh"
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
-- jelajahi farm supaya zona jauh ikut dimuat game
local patrolAt, empty = 0, 0
local function patrol(char)
    local root = char:FindFirstChild("HumanoidRootPart")
    if not (root and gate and dir) then task.wait(2) return end
    patrolAt += 150
    local point = gate + dir * patrolAt
    local near = false
    root.Anchored = false
    char:PivotTo(CFrame.new(point + Vector3.new(0, 20, 0)))
    task.wait(0.2)
    root.Anchored = true
    status("Mencari... jarak " .. patrolAt)
    task.wait(1.2)
    cache.treeTime, cache.signTime = -99, -99
    refresh()
    for _, t in ipairs(cache.trees) do
        if t.Parent and math.abs((t:GetPivot().Position - point):Dot(dir)) < 200 then near = true break end
    end
    empty = near and 0 or empty + 1
    if empty >= 5 or patrolAt > 12000 then patrolAt, empty = 0, 0 end
end
local function unanchor()
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if root then root.Anchored = false end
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
                unanchor()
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
                if farmMode ~= "semua" and workspace.StreamingEnabled and active() then
                    patrol(char)
                else
                    task.wait(2)
                end
            end
        end
        task.wait()
    end
end

---------------- UI ----------------
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local gui = Instance.new("ScreenGui")
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
env.TF_GUI = gui

local OFF, ON = Color3.fromRGB(55, 58, 70), Color3.fromRGB(40, 140, 70)
local function make(class, parent, text, w, h, color)
    local o = Instance.new(class, parent)
    o.Size = UDim2.fromOffset(w, h)
    o.BackgroundColor3, o.BorderSizePixel = color or OFF, 0
    if text then
        o.Text, o.TextColor3, o.TextWrapped = text, Color3.new(1, 1, 1), true
        o.Font, o.TextSize = Enum.Font.GothamBold, 12
    end
    Instance.new("UICorner", o)
    return o
end

local main = make("Frame", gui, nil, 200, 300, Color3.fromRGB(20, 22, 30))
main.Position = UDim2.new(0.5, -100, 0, 30)
main.Active, main.Draggable = true, true
local scale = Instance.new("UIScale", main)
scale.Scale = math.min(1, workspace.CurrentCamera.ViewportSize.Y * 0.8 / 300)
local function at(o, x, y) o.Position = UDim2.fromOffset(x, y) return o end
at(make("TextLabel", main, "AUTO FARM v9", 130, 26), 6, 6)
local hide = at(make("TextButton", main, "_", 26, 26), 140, 6)
local close = at(make("TextButton", main, "X", 26, 26, Color3.fromRGB(180, 50, 50)), 170, 6)
local label = at(make("TextLabel", main, "Siap", 188, 32), 6, 36)
status = function(t) label.Text = t end
local body = at(make("ScrollingFrame", main, nil, 188, 202, main.BackgroundColor3), 6, 72)
body.CanvasSize, body.AutomaticCanvasSize, body.ScrollBarThickness = UDim2.new(), Enum.AutomaticSize.Y, 4
local layout = Instance.new("UIListLayout", body)
layout.Padding, layout.SortOrder = UDim.new(0, 4), Enum.SortOrder.LayoutOrder
local order = 0
local function item(class, text, color, parent, h)
    order += 1
    local o = make(class, parent or body, text, 180, h or 28, color)
    o.LayoutOrder = order
    return o
end
local function toggle(button, name, on)
    button.Text = name .. (on and ": ON" or ": OFF")
    button.BackgroundColor3 = on and ON or OFF
end
local function input(hint, apply)
    local box = item("TextBox", "")
    box.PlaceholderText, box.ClearTextOnFocus = hint, false
    box.FocusLost:Connect(function() apply(box.Text) skip = {} end)
end

local modeBtns = {
    semua = item("TextButton", "Farm Semua: OFF"),
    coklat = item("TextButton", "Farm Coklat: OFF"),
}
item("TextLabel", "— Farm Fruit —", main.BackgroundColor3, body, 20)
input("Zona, mis. 1,27 (kosong=semua)", function(t)
    zonePick = {}
    for n in t:gmatch("%d+") do zonePick[tonumber(n)] = true end
end)
input("Giant %, mis. 500-1000", function(t)
    local a, b = t:match("(%d+)%D+(%d+)")
    giant = a and {tonumber(a), tonumber(b)}
end)
local grid = item("Frame", nil, main.BackgroundColor3, body, 8 * 26)
local cells = Instance.new("UIGridLayout", grid)
cells.CellSize, cells.CellPadding = UDim2.fromOffset(88, 22), UDim2.fromOffset(4, 4)
for _, name in ipairs({"Giant","Shiny","Bloom","Gold","Wet","Toxic","Frozen","Electric","Chocolate",
    "Volcanic","Diamond","Rainbow","Void","Dark Matter","Astral","Divine"}) do
    local b = make("TextButton", grid, name, 88, 22)
    b.MouseButton1Click:Connect(function()
        picked[name] = not picked[name] or nil
        b.BackgroundColor3 = picked[name] and ON or OFF
        skip = {}
    end)
end
modeBtns.pilih = item("TextButton", "Farm Fruit: OFF")

local mode
local names = {semua = "Farm Semua", coklat = "Farm Coklat", pilih = "Farm Fruit"}
local function setMode(new)
    mode = new
    farming, farmMode = new ~= nil, new or "semua"
    env.TF_RUN = os.clock()
    for key, b in pairs(modeBtns) do toggle(b, names[key], key == new) end
    unanchor()
    freezeCamera(farming)
    if farming then
        skip, tries, patrolAt, empty = {}, {}, 0, 0
        cache.treeTime, cache.signTime = -99, -99
        task.spawn(farmLoop, env.TF_RUN)
    else
        status("Berhenti")
    end
end
for key, b in pairs(modeBtns) do
    b.MouseButton1Click:Connect(function() setMode(mode ~= key and key or nil) end)
end

item("TextLabel", "— Lainnya —", main.BackgroundColor3, body, 20)
local camBtn = item("TextButton", "Kamera Diam: ON", ON)
local decorBtn = item("TextButton", "Abaikan pohon terdekat")
input("Strength, mis. 10.2Dc", function(t) manualStrength = toNumber(t) end)
local noclipBtn = item("TextButton", "NoClip: OFF")
local espBtn = item("TextButton", "ESP: OFF")
local colorBtn = item("TextButton", "Warna ESP: Putih")
local serverBtn = item("TextButton", "Server Sepi")

-- NoClip
local noclip, changed = nil, {}
local function setNoclip(on)
    if noclip then noclip:Disconnect() noclip = nil end
    for part in pairs(changed) do part.CanCollide = true end
    changed = {}
    if on then
        noclip = game:GetService("RunService").Stepped:Connect(function()
            for _, o in ipairs(player.Character and player.Character:GetDescendants() or {}) do
                if o:IsA("BasePart") and o.CanCollide then
                    changed[o] = true
                    o.CanCollide = false
                end
            end
        end)
    end
    toggle(noclipBtn, "NoClip", on)
end

-- ESP: siluet berwarna dan nama pemain
local COLORS = {{"Putih", Color3.new(1, 1, 1)}, {"Merah", Color3.new(1, 0.2, 0.2)},
    {"Hijau", Color3.new(0.2, 1, 0.3)}, {"Kuning", Color3.new(1, 0.9, 0.1)},
    {"Biru", Color3.new(0.2, 0.6, 1)}, {"Ungu", Color3.new(0.8, 0.3, 1)}}
local color, esp, marks = 1, false, {}
local function clearMarks()
    for _, m in pairs(marks) do m.h:Destroy() m.tag:Destroy() end
    marks = {}
end
local function drawEsp()
    clearMarks()
    if not esp then return end
    for _, other in ipairs(Players:GetPlayers()) do
        local char = other ~= player and other.Character
        local head = char and char:FindFirstChild("Head")
        if head then
            local h = Instance.new("Highlight", gui)
            h.Adornee, h.FillColor, h.FillTransparency = char, COLORS[color][2], 0.3
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            local tag = Instance.new("BillboardGui", gui)
            tag.Adornee, tag.AlwaysOnTop = head, true
            tag.Size, tag.StudsOffset = UDim2.fromOffset(220, 30), Vector3.new(0, 3, 0)
            local t = Instance.new("TextLabel", tag)
            t.Size, t.BackgroundTransparency = UDim2.fromScale(1, 1), 1
            t.Text, t.TextColor3, t.TextSize = other.DisplayName, COLORS[color][2], 22
            t.Font, t.TextStrokeTransparency = Enum.Font.GothamBold, 0
            marks[other] = {h = h, tag = tag}
        end
    end
end
task.spawn(function()
    while alive() do
        if esp then drawEsp() end
        task.wait(2)
    end
end)
espBtn.MouseButton1Click:Connect(function()
    esp = not esp
    toggle(espBtn, "ESP", esp)
    drawEsp()
end)
colorBtn.MouseButton1Click:Connect(function()
    color = color % #COLORS + 1
    colorBtn.Text = "Warna ESP: " .. COLORS[color][1]
    drawEsp()
end)
noclipBtn.MouseButton1Click:Connect(function() setNoclip(noclip == nil) end)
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

serverBtn.MouseButton1Click:Connect(smallServer)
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

-- sembunyikan menjadi logo bulat
local logo = make("TextButton", gui, "AF", 44, 44, ON)
logo.Position, logo.Visible, logo.Draggable = main.Position, false, true
logo:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
hide.MouseButton1Click:Connect(function() logo.Position, logo.Visible, main.Visible = main.Position, true, false end)
logo.MouseButton1Click:Connect(function() main.Position, main.Visible, logo.Visible = logo.Position, true, false end)

-- tarik sudut kanan bawah untuk mengubah ukuran
local grip = at(make("TextButton", main, "◢", 24, 20), 172, 277)
local from, startScale
grip.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        from, startScale, main.Draggable = i.Position, scale.Scale, false
    end
end)
local moved = Input.InputChanged:Connect(function(i)
    if from and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
        local d = i.Position - from
        scale.Scale = math.clamp(startScale + (d.X + d.Y) / 400, 0.6, 1.8)
    end
end)
local ended = Input.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        from, main.Draggable = nil, true
    end
end)

close.MouseButton1Click:Connect(function()
    setMode(nil)
    setNoclip(false)
    esp = false
    clearMarks()
    moved:Disconnect()
    ended:Disconnect()
    env.TF_ID = nil
    gui:Destroy()
end)
