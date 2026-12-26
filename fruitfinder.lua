-- AUTO FARM v5 | Chop a Tree and Grow an Egg
repeat task.wait() until game:IsLoaded()
local player = game:GetService("Players").LocalPlayer
local env = (getgenv and getgenv()) or _G
local ID = tostring(os.clock())
env.TF_ID = ID
if env.TF_GUI then env.TF_GUI:Destroy() end
workspace.CurrentCamera.CameraType = Enum.CameraType.Custom

local MIN_TINGGI = 8  -- di bawah ini dianggap tunggul
local LEBAR = 100     -- setengah lebar area farm
local JEDA = 0.3      -- detik di tiap pohon sebelum pindah
local BARIS = 15      -- pohon dalam rentang jarak ini dianggap satu baris
local MAKS = 5        -- tidak tumbang sebanyak ini = dianggap hiasan

local farming, useAxe = false, true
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

local function refresh()
    local now = os.clock()
    if now - cache.signTime > 15 then
        local foundGate, signs = readSigns()
        gate = gate or foundGate
        cache.signs, cache.signTime = signs, now
    end
    if now - cache.treeTime > 3 then
        local all = {}
        for _, o in ipairs(workspace:GetDescendants()) do
            if isTree(o) then table.insert(all, o) end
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
        if ok and (skip[o] or 0) < os.clock() and not isDecor(base) then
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
    return nil, weak > 0 and ("Sisa " .. weak .. " pohon butuh strength lebih") or "Menunggu pohon tumbuh"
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
local main = Instance.new("Frame", gui)
main.Position, main.Size = UDim2.new(0.5, -90, 0, 40), UDim2.fromOffset(180, 302)
main.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
main.Active, main.Draggable = true, true
Instance.new("UICorner", main)
local layout = Instance.new("UIListLayout", main)
layout.Padding, layout.SortOrder = UDim.new(0, 5), Enum.SortOrder.LayoutOrder
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center

local order = 0
local function item(class, text, h)
    order += 1
    local o = Instance.new(class, main)
    o.LayoutOrder, o.Size = order, UDim2.new(1, -12, 0, h)
    o.BackgroundColor3, o.BorderSizePixel = OFF, 0
    o.TextColor3, o.Font, o.TextSize = Color3.new(1, 1, 1), Enum.Font.GothamBold, 12
    o.Text, o.TextWrapped = text, true
    Instance.new("UICorner", o)
    return o
end

item("TextLabel", "AUTO FARM v5", 24)
local farmBtn = item("TextButton", "Farm Otomatis: OFF", 34)
local axeBtn = item("TextButton", "Auto Kapak: ON", 30)
axeBtn.BackgroundColor3 = ON
local camBtn = item("TextButton", "Kamera Diam: ON", 30)
camBtn.BackgroundColor3 = ON
local decorBtn = item("TextButton", "Abaikan pohon terdekat", 30)
local box = item("TextBox", "", 30)
box.PlaceholderText, box.ClearTextOnFocus = "Strength, mis. 1.17K", false
local label = item("TextLabel", "Siap", 44)
local copy = item("TextButton", "Salin data pohon", 30)
status = function(t) label.Text = t end

farmBtn.MouseButton1Click:Connect(function()
    farming = not farming
    farmBtn.Text = "Farm Otomatis: " .. (farming and "ON" or "OFF")
    farmBtn.BackgroundColor3 = farming and ON or OFF
    if farming then
        skip, tries = {}, {}
        cache.treeTime, cache.signTime = -99, -99
        env.TF_RUN = os.clock()
        freezeCamera(true)
        task.spawn(farmLoop, env.TF_RUN)
    else
        freezeCamera(false)
        status("Berhenti")
    end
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
axeBtn.MouseButton1Click:Connect(function()
    useAxe = not useAxe
    axeBtn.Text = "Auto Kapak: " .. (useAxe and "ON" or "OFF")
    axeBtn.BackgroundColor3 = useAxe and ON or OFF
end)
box.FocusLost:Connect(function()
    manualStrength = toNumber(box.Text)
    skip = {}
end)
copy.MouseButton1Click:Connect(function()
    local char = player.Character
    if not (char and setclipboard) then return status("Tidak bisa menyalin") end
    local pos, out = char:GetPivot().Position, {}
    for _, o in ipairs(workspace:GetDescendants()) do
        if o:IsA("Model") and (o:GetPivot().Position - pos).Magnitude < 25 then
            table.insert(out, o:GetFullName())
            for k, v in pairs(o:GetAttributes()) do table.insert(out, "  " .. k .. " = " .. tostring(v)) end
        end
    end
    setclipboard(table.concat(out, "\n"))
    status("Tersalin: " .. #out .. " baris")
end)
