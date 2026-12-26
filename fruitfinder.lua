-- Tree Finder + Auto Tebang | Chop a Tree and Grow an Egg
local DB_URL = "" -- isi URL Firebase, contoh: "https://xxxx-default-rtdb.firebaseio.com"
local SCRIPT_URL = "https://raw.githubusercontent.com/Xorpps/F/refs/heads/main/fruitfinder.lua"

repeat task.wait() until game:IsLoaded()
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local TP = game:GetService("TeleportService")
local player = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
local ID = tostring(os.clock())
env.TF_ID = ID
local function alive() return env.TF_ID == ID end
if env.TF_GUI then env.TF_GUI:Destroy() end

local request = request or http_request or (syn and syn.request)
local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)

local MUTATIONS = {"Giant","Shiny","Bloom","Gold","Wet","Toxic","Frozen","Electric","Chocolate",
    "Volcanic","Diamond","Rainbow","Void","Dark Matter","Astral","Divine"}
local FRUITS = {"Apple","Banana","Pear","Mango","Durian","Chestnut","Orange","Coconut","Cherry",
    "Peach","Watermelon","Melon","Pineapple","Grape","Lemon","Dragonfruit"}

local FILE = "treefinder.json"
local cfg = {scout = false, visited = {}}
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(FILE))) do cfg[k] = v end end)
local function save() pcall(function() writefile(FILE, Http:JSONEncode(cfg)) end) end

---------------- DETEKSI ----------------
local function has(text, word)
    return text:lower():find("%f[%a]" .. word:lower() .. "%f[%A]") ~= nil
end
local function textOf(o)
    if o:IsA("TextLabel") then return (o.Text:gsub("<[^>]->", "")) end
    local m = o:GetAttribute("Mutation")
    return m and (tostring(m) .. " " .. o.Name) or o.Name
end
local function anyOf(text, list)
    for _, w in ipairs(list) do if has(text, w) then return true end end
    return false
end
local function scan()
    local found, seen = {}, {}
    for i, o in ipairs(workspace:GetDescendants()) do
        local t = textOf(o)
        if #t < 60 and anyOf(t, FRUITS) and anyOf(t, MUTATIONS) and not seen[t] then
            seen[t] = true
            table.insert(found, t)
        end
        if i % 3000 == 0 then task.wait() end
    end
    return found
end

---------------- DATABASE ----------------
local function db(method, path, body)
    if DB_URL == "" or not request then return end
    local ok, res = pcall(request, {Url = DB_URL .. path .. ".json", Method = method,
        Headers = {["Content-Type"] = "application/json"}, Body = body and Http:JSONEncode(body)})
    if ok and res.StatusCode == 200 then
        local good, data = pcall(function() return Http:JSONDecode(res.Body) end)
        return good and data or nil
    end
end
local items = {}
local function refresh()
    local mine, now = scan(), os.time()
    local job = game.JobId
    if #mine > 0 then db("PUT", "/trees/" .. job, {t = now, place = game.PlaceId, list = mine})
    else db("DELETE", "/trees/" .. job) end
    local data = db("GET", "/trees") or {}
    data[job] = #mine > 0 and {t = now, place = game.PlaceId, list = mine} or nil
    items = {}
    for id, s in pairs(data) do
        if type(s) == "table" and s.place == game.PlaceId and now - (tonumber(s.t) or 0) < 180 then
            for _, name in pairs(s.list or {}) do
                table.insert(items, {name = tostring(name), job = id, t = s.t})
            end
        end
    end
    table.sort(items, function(a, b) return a.t > b.t end)
end

---------------- SERVER ----------------
local queued = false
local function join(job)
    if job == game.JobId then return end
    if queue and not queued then
        queue(('loadstring(game:HttpGet("%s"))()'):format(SCRIPT_URL))
        queued = true
    end
    pcall(function() TP:TeleportToPlaceInstance(game.PlaceId, job, player) end)
end
local function hop()
    cfg.visited[game.JobId] = true
    local ok, data = pcall(function()
        return Http:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId ..
            "/servers/Public?sortOrder=Desc&limit=100"))
    end)
    if not ok or not data.data then return end
    for _, s in ipairs(data.data) do
        if s.playing < s.maxPlayers and not cfg.visited[s.id] then
            cfg.visited[s.id] = true
            save()
            return join(s.id)
        end
    end
    cfg.visited = {}
end

---------------- AUTO TEBANG ----------------
local chopping = false
local function visible(m)
    if not m.Parent then return false end
    for _, p in ipairs(m:GetDescendants()) do
        if p:IsA("BasePart") and p.Transparency < 1 then return true end
    end
    return false
end
local function inFarm(pos)
    local a, b = cfg.cornerA, cfg.cornerB
    if not (a and b) then return false end
    return pos.X >= math.min(a[1], b[1]) and pos.X <= math.max(a[1], b[1])
        and pos.Z >= math.min(a[2], b[2]) and pos.Z <= math.max(a[2], b[2])
end
local function trees()
    local list = {}
    for _, o in ipairs(workspace:GetDescendants()) do
        local n = o.Name:lower()
        if o:IsA("Model") and n:find("tree") and not n:find("christmas") and not n:find("xmas")
            and inFarm(o:GetPivot().Position) and visible(o) then
            local nested = o:FindFirstAncestorWhichIsA("Model")
            if not (nested and nested.Name:lower():find("tree$")) then table.insert(list, o) end
        end
    end
    return list
end
local function chop()
    while chopping and alive() do
        local list = trees()
        if #list == 0 then print("[TreeFinder] pohon tidak ditemukan") end
        for _, tree in ipairs(list) do
            local start = os.clock()
            while chopping and alive() and visible(tree) and os.clock() - start < 30 do
                local char = player.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local pos = tree:GetPivot().Position
                    local front = pos + Vector3.new(0, 3, 5)
                    char:PivotTo(CFrame.lookAt(front, Vector3.new(pos.X, front.Y, pos.Z)))
                    local tool = char:FindFirstChildOfClass("Tool")
                        or player.Backpack:FindFirstChildOfClass("Tool")
                    if tool then hum:EquipTool(tool) tool:Activate() end
                    for _, p in ipairs(tree:GetDescendants()) do
                        if p:IsA("ProximityPrompt") and fireproximityprompt then fireproximityprompt(p) end
                    end
                end
                task.wait(0.25)
            end
            if not chopping then break end
        end
        task.wait(1)
    end
end

---------------- GUI ----------------
local gui = Instance.new("ScreenGui")
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
env.TF_GUI = gui
local DARK, CARD, BLUE = Color3.fromRGB(18,20,28), Color3.fromRGB(32,35,46), Color3.fromRGB(50,170,210)

local function new(class, parent, x, y, w, h, text, color)
    local o = Instance.new(class, parent)
    o.Position, o.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
    o.BackgroundColor3, o.BorderSizePixel = color or CARD, 0
    if text then
        o.Text, o.TextColor3 = text, Color3.new(1, 1, 1)
        o.Font, o.TextSize = Enum.Font.GothamBold, 12
    end
    Instance.new("UICorner", o)
    return o
end

local open = new("TextButton", gui, 10, 80, 44, 30, "TF", BLUE)
local main = new("Frame", gui, 70, 30, 420, 300, nil, DARK)
main.Active, main.Draggable = true, true
open.MouseButton1Click:Connect(function() main.Visible = not main.Visible end)
local title = new("TextLabel", main, 10, 6, 125, 26, "Tree Finder", DARK)
local farmBtn = new("TextButton", main, 136, 6, 90, 26, "Set Farm")
local scale = Instance.new("UIScale", main)
scale.Scale = math.min(1, workspace.CurrentCamera.ViewportSize.Y * 0.75 / 300)
farmBtn.MouseButton1Click:Connect(function()
    local char = player.Character
    if not char then return end
    local p = char:GetPivot().Position
    if not cfg.cornerA or cfg.cornerB then
        cfg.cornerA, cfg.cornerB = {p.X, p.Z}, nil
        farmBtn.Text = "Set sudut 2"
    else
        cfg.cornerB = {p.X, p.Z}
        farmBtn.Text = "Farm disimpan"
    end
    save()
end)
title.TextXAlignment = Enum.TextXAlignment.Left
local scoutBtn = new("TextButton", main, 230, 6, 90, 26, "")
local chopBtn = new("TextButton", main, 324, 6, 90, 26, "Tebang: OFF")
local search = new("TextBox", main, 8, 38, 404, 26, "")
search.PlaceholderText, search.ClearTextOnFocus = "Cari buah / mutasi / server", false

local function scroller(y, h)
    local s = new("ScrollingFrame", main, 8, y, 404, h, nil, DARK)
    s.CanvasSize, s.ScrollBarThickness = UDim2.new(), 4
    return s, Instance.new("UIListLayout", s)
end
local chips, chipLayout = scroller(68, 30)
chipLayout.FillDirection = Enum.FillDirection.Horizontal
chipLayout.Padding = UDim.new(0, 4)
chips.AutomaticCanvasSize, chips.ScrollingDirection = Enum.AutomaticSize.X, Enum.ScrollingDirection.X
local list, layout = scroller(102, 190)
layout.Padding = UDim.new(0, 4)
list.AutomaticCanvasSize = Enum.AutomaticSize.Y

local filter
local function render()
    for _, c in ipairs(list:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
    local shown = 0
    for _, it in ipairs(items) do
        local key = it.name .. " " .. it.job
        if shown < 60 and (not filter or has(it.name, filter))
            and key:lower():find(search.Text:lower(), 1, true) then
            shown += 1
            local row = new("Frame", list, 0, 0, 394, 42)
            local label = new("TextLabel", row, 8, 2, 300, 38, ("%s\nServer %s - %ds lalu%s"):format(
                it.name, it.job:sub(1, 8), os.time() - it.t, it.job == game.JobId and " (di sini)" or ""))
            label.TextXAlignment = Enum.TextXAlignment.Left
            local b = new("TextButton", row, 320, 8, 66, 26, "Join", BLUE)
            b.MouseButton1Click:Connect(function() join(it.job) end)
        end
    end
    title.Text = ("Tree Finder (%d)%s"):format(shown, DB_URL == "" and " - DB kosong" or "")
    scoutBtn.Text = "Scout: " .. (cfg.scout and "ON" or "OFF")
end

for _, m in ipairs(MUTATIONS) do
    local b = new("TextButton", chips, 0, 0, 80, 24, m)
    b.MouseButton1Click:Connect(function()
        filter = filter ~= m and m or nil
        for _, c in ipairs(chips:GetChildren()) do
            if c:IsA("TextButton") then c.BackgroundColor3 = c.Text == filter and BLUE or CARD end
        end
        render()
    end)
end
search:GetPropertyChangedSignal("Text"):Connect(render)
scoutBtn.MouseButton1Click:Connect(function()
    cfg.scout, cfg.visited = not cfg.scout, {}
    save()
    render()
end)
chopBtn.MouseButton1Click:Connect(function()
    if not cfg.cornerB then farmBtn.Text = "Set 2 sudut!" return end
    chopping = not chopping
    chopBtn.Text = "Tebang: " .. (chopping and "ON" or "OFF")
    if chopping then task.spawn(chop) end
end)

render()
task.spawn(function()
    local joined = os.clock()
    while alive() do
        refresh()
        render()
        if cfg.scout and not chopping and os.clock() - joined > 20 then hop() end
        task.wait(10)
    end
end)
