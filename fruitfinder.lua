-- Auto Farm Pohon | Chop a Tree and Grow an Egg
repeat task.wait() until game:IsLoaded()
local player = game:GetService("Players").LocalPlayer
local env = (getgenv and getgenv()) or _G
local ID = tostring(os.clock())
env.TF_ID = ID
local function alive() return env.TF_ID == ID end
if env.TF_GUI then env.TF_GUI:Destroy() end

local MUTATIONS = {"Giant","Shiny","Bloom","Gold","Wet","Toxic","Frozen","Electric","Chocolate",
    "Volcanic","Diamond","Rainbow","Void","Dark Matter","Astral","Divine"}
local chopping = false
local status = function() end

local MIN_HEIGHT = 8 -- lebih pendek dari ini dianggap tunggul
local function visible(m)
    if not m.Parent then return false end
    local low, high = math.huge, -math.huge
    for _, p in ipairs(m:GetDescendants()) do
        if p:IsA("BasePart") and p.Transparency < 0.9 then
            local c, h = p.CFrame, p.Size / 2
            local half = math.abs(c.RightVector.Y) * h.X + math.abs(c.UpVector.Y) * h.Y
                + math.abs(c.LookVector.Y) * h.Z
            low, high = math.min(low, p.Position.Y - half), math.max(high, p.Position.Y + half)
        end
    end
    return high - low >= MIN_HEIGHT
end
local LEBAR = 100   -- setengah lebar koridor farm (stud)
local MACET = 12    -- detik sebelum pohon dianggap terlalu keras / macet
local skip, fails, hard = {}, {}, {}

local function isTree(o)
    local n = o.Name:lower()
    if not (o:IsA("Model") and n:find("tree")) or n:find("christmas") or n:find("xmas") then return false end
    local up = o:FindFirstAncestorWhichIsA("Model")
    return not (up and up.Name:lower():find("tree$"))
end
local function kind(m) -- nama jenis pohon tanpa mutasi
    local n = m.Name:lower()
    for _, w in ipairs(MUTATIONS) do n = n:gsub(w:lower(), "") end
    return (n:gsub("[%d%p%s]", ""))
end
local gate -- papan "New trees" di gerbang farm
local function findGate()
    for _, root in ipairs({workspace, player.PlayerGui}) do
        for _, o in ipairs(root:GetDescendants()) do
            if o:IsA("TextLabel") and o.Text:lower():find("new trees") then
                local g = o:FindFirstAncestorWhichIsA("SurfaceGui") or o:FindFirstAncestorWhichIsA("BillboardGui")
                local part = g and (g.Adornee or g:FindFirstAncestorWhichIsA("BasePart"))
                if part then return part.Position end
            end
        end
    end
end
local function trees()
    gate = gate or findGate()
    local all, sum = {}, Vector3.zero
    for _, o in ipairs(workspace:GetDescendants()) do
        if isTree(o) then
            table.insert(all, o)
            sum += o:GetPivot().Position
        end
    end
    local dir
    if gate and #all > 0 then
        local d = sum / #all - gate
        dir = math.abs(d.X) > math.abs(d.Z) and Vector3.new(math.sign(d.X), 0, 0)
            or Vector3.new(0, 0, math.sign(d.Z))
    end
    if not dir then status("Gerbang farm tidak ditemukan") return {} end
    local list, now = {}, os.clock()
    for _, o in ipairs(all) do
        local ok = (skip[o] or 0) < now and (hard[kind(o)] or 0) < now
        if ok and dir then
            local r = o:GetPivot().Position - gate
            local along = r:Dot(dir)
            local side = Vector3.new(r.X, 0, r.Z) - dir * along
            ok = along > 0 and side.Magnitude <= LEBAR
        end
        if ok and visible(o) then table.insert(list, o) end
    end
    return list
end
local function nearest(list, from)
    local best, dist = nil, math.huge
    for _, t in ipairs(list) do
        local d = (t:GetPivot().Position - from).Magnitude
        if d < dist then best, dist = t, d end
    end
    return best
end
local function axe(char)
    for _, box in ipairs({char, player.Backpack}) do
        for _, t in ipairs(box:GetChildren()) do
            if t:IsA("Tool") and t.Name:lower():find("axe") then return t end
        end
    end
    return player.Backpack:FindFirstChildOfClass("Tool") or char:FindFirstChildOfClass("Tool")
end
local function chop()
    while chopping and alive() do
        local char = player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local tree = hum and hum.Health > 0 and nearest(trees(), char:GetPivot().Position)
        if tree then
            status("Menebang: " .. tree.Name)
            local start, k = os.clock(), kind(tree)
            while chopping and alive() and char.Parent and visible(tree) and os.clock() - start < MACET do
                local pos = tree:GetPivot().Position
                local front = pos + Vector3.new(0, 3, 5)
                char:PivotTo(CFrame.lookAt(front, Vector3.new(pos.X, front.Y, pos.Z)))
                local tool = axe(char)
                if tool then
                    if tool.Parent ~= char then hum:EquipTool(tool) end
                    tool:Activate()
                end
                for _, p in ipairs(tree:GetDescendants()) do
                    if p:IsA("ProximityPrompt") and fireproximityprompt then fireproximityprompt(p) end
                end
                task.wait(0.25)
            end
            if not visible(tree) then
                fails[k] = 0
            elseif os.clock() - start >= MACET then
                skip[tree] = os.clock() + 120
                fails[k] = (fails[k] or 0) + 1
                -- 2 kali gagal berturut-turut: jenis ini dihindari 5 menit
                if fails[k] >= 2 then hard[k], fails[k] = os.clock() + 300, 0 end
            end
        else
            if gate then status("Menunggu pohon...") end
            task.wait(2)
        end
        task.wait(0.2)
    end
end

---------------- GUI ----------------
local gui = Instance.new("ScreenGui")
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
env.TF_GUI = gui

local function new(class, parent, y, h, text, color)
    local o = Instance.new(class, parent)
    o.Position, o.Size = UDim2.fromOffset(8, y), UDim2.new(1, -16, 0, h)
    o.BackgroundColor3, o.BorderSizePixel = color, 0
    o.Text, o.TextColor3 = text, Color3.new(1, 1, 1)
    o.Font, o.TextSize, o.TextWrapped = Enum.Font.GothamBold, 13, true
    Instance.new("UICorner", o)
    return o
end

local main = Instance.new("Frame", gui)
main.Position, main.Size = UDim2.new(0.5, -100, 0, 60), UDim2.fromOffset(200, 122)
main.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
main.Active, main.Draggable = true, true
Instance.new("UICorner", main)

local OFF, ON = Color3.fromRGB(60, 62, 75), Color3.fromRGB(40, 140, 70)
local btn = new("TextButton", main, 8, 36, "Auto Farm: OFF", OFF)
local label = new("TextLabel", main, 50, 28, "Siap", Color3.fromRGB(32, 35, 46))
local copy = new("TextButton", main, 84, 30, "Salin data pohon", OFF)
status = function(t) label.Text = t end

btn.MouseButton1Click:Connect(function()
    chopping = not chopping
    btn.Text = "Auto Farm: " .. (chopping and "ON" or "OFF")
    btn.BackgroundColor3 = chopping and ON or OFF
    if chopping then task.spawn(chop) else status("Berhenti") end
end)

-- berdiri di dekat tunggul, tekan, lalu tempel hasilnya di chat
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
