-- Fruit Finder + Server Hop | Chop a Tree and Grow an Egg
-- Simpan dengan nama "fruitfinder.lua" di folder workspace executor.

repeat task.wait() until game:IsLoaded()

local env = (getgenv and getgenv()) or _G
if env.FruitFinderLoaded then return end
env.FruitFinderLoaded = true

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local StarterGui = game:GetService("StarterGui")
local player = Players.LocalPlayer

local MUTATIONS = {"Giant", "Shiny", "Gold", "Wet", "Toxic", "Frozen", "Electric",
    "Chocolate", "Volcanic", "Diamond", "Rainbow", "Void", "Dark Matter", "Astral", "Divine"}
-- Tambahkan nama buah lain yang ada di game
local FRUITS = {"Apple", "Banana", "Pear", "Mango", "Durian", "Chestnut", "Orange",
    "Coconut", "Cherry", "Peach", "Watermelon", "Pineapple", "Grape", "Lemon"}

local CFG_FILE = "fruitfinder_config.json"
local cfg = {selected = {}, running = false, visited = {}}

pcall(function()
    if isfile and isfile(CFG_FILE) then
        for k, v in pairs(HttpService:JSONDecode(readfile(CFG_FILE))) do cfg[k] = v end
    end
end)

local function save()
    pcall(function() writefile(CFG_FILE, HttpService:JSONEncode(cfg)) end)
end

local function notify(text)
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title = "Fruit Finder", Text = text, Duration = 8})
    end)
end

---------------- SCAN ----------------
local function hasWord(text, word)
    return text:find("%f[%a]" .. word:lower() .. "%f[%A]") ~= nil
end

local function getText(obj)
    if obj:IsA("TextLabel") then return obj.Text end
    if obj:IsA("ProximityPrompt") then return obj.ObjectText .. " " .. obj.ActionText end
    local mutation = obj:GetAttribute("Mutation")
    if mutation then return obj.Name .. " " .. tostring(mutation) end
    return obj.Name
end

local function match(obj)
    local text = getText(obj):gsub("<[^>]->", ""):lower()
    local isFruit = false
    for _, fruit in ipairs(FRUITS) do
        if hasWord(text, fruit) then isFruit = true break end
    end
    if not isFruit then return nil end
    for _, m in ipairs(MUTATIONS) do
        if cfg.selected[m] and hasWord(text, m) then return m, text end
    end
end

local function scan()
    for i, obj in ipairs(workspace:GetDescendants()) do
        local mutation, text = match(obj)
        if mutation then return obj, mutation, text end
        if i % 3000 == 0 then task.wait() end
    end
end

local function highlight(obj)
    local target = obj:FindFirstAncestorWhichIsA("Model") or obj:FindFirstAncestorWhichIsA("BasePart") or obj
    local h = Instance.new("Highlight")
    h.FillColor = Color3.fromRGB(255, 220, 0)
    h.Adornee = target
    h.Parent = target
end

---------------- SERVER HOP ----------------
local function queueSelf()
    local q = queue_on_teleport or (syn and syn.queue_on_teleport) or queueonteleport
    if q then
        q('loadstring(game:HttpGet("https://raw.githubusercontent.com/Xorpps/F/refs/heads/main/fruitfinder.lua"))()')
    else
        notify("Executor tidak mendukung queue_on_teleport. Pakai autoexec.")
    end
end

local function findServer()
    local cursor = ""
    for _ = 1, 3 do
        local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100&cursor=%s")
            :format(game.PlaceId, cursor)
        local ok, data = pcall(function() return HttpService:JSONDecode(game:HttpGet(url)) end)
        if not ok or not data.data then return nil end
        for _, s in ipairs(data.data) do
            if s.id ~= game.JobId and s.playing < s.maxPlayers and not cfg.visited[s.id] then
                return s.id
            end
        end
        cursor = data.nextPageCursor
        if not cursor then break end
    end
    cfg.visited = {} -- semua sudah dicek, ulangi dari awal
end

local queued = false
local function hop()
    cfg.visited[game.JobId] = true
    local id = findServer()
    if not id or not cfg.running then return end
    cfg.visited[id] = true
    save()
    if not queued then queueSelf() queued = true end
    pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, id, player) end)
end

---------------- LOOP ----------------
local busy = false
local function run()
    if busy then return end
    busy = true
    while cfg.running do
        local obj, mutation, text
        for _ = 1, 4 do -- beri waktu map memuat
            task.wait(2)
            if not cfg.running then break end
            obj, mutation, text = scan()
            if obj then break end
        end
        if obj then
            cfg.running = false
            save()
            highlight(obj)
            notify("DITEMUKAN " .. mutation .. ": " .. text)
            print("[FruitFinder]", text, obj:GetFullName())
        elseif cfg.running then
            notify("Tidak ada, pindah server...")
            hop()
            task.wait(12) -- kalau teleport gagal, loop mencoba lagi
        end
    end
    busy = false
end

---------------- GUI ----------------
local gui = Instance.new("ScreenGui")
gui.Name = "FruitFinder"
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.fromOffset(220, 300)
frame.Position = UDim2.new(0, 10, 0.5, -150)
frame.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
frame.Active = true
frame.Draggable = true

local function button(parent, text, size, pos)
    local b = Instance.new("TextButton", parent)
    b.Text, b.Size = text, size
    if pos then b.Position = pos end
    b.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font, b.TextSize = Enum.Font.GothamBold, 13
    return b
end

local list = Instance.new("ScrollingFrame", frame)
list.Size = UDim2.new(1, -10, 1, -80)
list.Position = UDim2.fromOffset(5, 5)
list.CanvasSize = UDim2.fromOffset(0, #MUTATIONS * 28)
list.BackgroundTransparency = 1
Instance.new("UIListLayout", list).Padding = UDim.new(0, 3)

for _, m in ipairs(MUTATIONS) do
    local b = button(list, m, UDim2.new(1, -10, 0, 25))
    local function paint()
        b.BackgroundColor3 = cfg.selected[m] and Color3.fromRGB(40, 140, 70) or Color3.fromRGB(60, 60, 70)
    end
    paint()
    b.MouseButton1Click:Connect(function()
        cfg.selected[m] = not cfg.selected[m] or nil
        paint()
        save()
    end)
end

local toggle = button(frame, "", UDim2.new(1, -10, 0, 32), UDim2.new(0, 5, 1, -70))
local debugBtn = button(frame, "DEBUG (cek nama buah)", UDim2.new(1, -10, 0, 28), UDim2.new(0, 5, 1, -33))

task.spawn(function()
    while gui.Parent do
        toggle.Text = cfg.running and "STOP" or "START"
        task.wait(0.3)
    end
end)

toggle.MouseButton1Click:Connect(function()
    if not cfg.running and next(cfg.selected) == nil then
        return notify("Pilih minimal satu mutasi.")
    end
    cfg.running = not cfg.running
    cfg.visited = {}
    save()
    if cfg.running then task.spawn(run) end
end)

-- Mencetak semua objek yang mengandung nama mutasi (lihat di console F9)
debugBtn.MouseButton1Click:Connect(function()
    local out = {}
    for _, obj in ipairs(workspace:GetDescendants()) do
        local text = getText(obj):lower()
        for _, m in ipairs(MUTATIONS) do
            if hasWord(text, m) then
                table.insert(out, obj.ClassName .. " | " .. text .. " | " .. obj:GetFullName())
                break
            end
        end
    end
    print(table.concat(out, "\n"))
    pcall(function() writefile("fruitfinder_debug.txt", table.concat(out, "\n")) end)
    notify(#out .. " objek dicatat.")
end)

if cfg.running then task.spawn(run) end
