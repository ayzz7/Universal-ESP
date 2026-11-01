local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

if _G.UniversalESP_Unload then
    pcall(_G.UniversalESP_Unload)
end

local FONT = Enum.Font.SourceSans
local FONT_BOLD = Enum.Font.SourceSansSemibold

local Theme = {
    Background = Color3.fromRGB(18, 18, 18),
    Surface = Color3.fromRGB(30, 30, 30),
    Track = Color3.fromRGB(50, 50, 50),
    Accent = Color3.fromRGB(45, 100, 250),
    Text = Color3.fromRGB(235, 235, 235),
    SubText = Color3.fromRGB(150, 150, 150),
    DangerSurface = Color3.fromRGB(60, 28, 28),
    DangerText = Color3.fromRGB(230, 120, 120),
}

local Settings = {
    BoxESP = false,
    NameESP = false,
    Chams = false,
    HealthChams = false,
    TeamCheck = false,
    DistanceLimit = true,
    MaxDistance = 300,
    BoxColor = Color3.fromRGB(255, 255, 255),
    ChamsColor = Color3.fromRGB(255, 0, 0),
}

local connections = {}
local cache = {}
local activeDrag = nil
local layoutOrder = 0

local function Connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function IsPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function IsPointerMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

local function New(className, props, parent)
    local instance = Instance.new(className)
    for key, value in pairs(props) do
        instance[key] = value
    end
    instance.Parent = parent
    return instance
end

local function Round(parent, radius)
    return New("UICorner", {CornerRadius = UDim.new(0, radius)}, parent)
end

local function NextOrder()
    layoutOrder += 1
    return layoutOrder
end

local ScreenGui = New("ScreenGui", {
    Name = "UniversalESP_NoLag_ayz",
    ResetOnSpawn = false,
}, LocalPlayer:WaitForChild("PlayerGui"))

local function DestroyEntry(player)
    local entry = cache[player]
    if entry then
        entry.folder:Destroy()
        cache[player] = nil
    end
end

local function Unload()
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)

    for player in pairs(cache) do
        DestroyEntry(player)
    end

    ScreenGui:Destroy()
    _G.UniversalESP_Unload = nil
end
_G.UniversalESP_Unload = Unload

local function CreateHighlight(entry)
    return New("Highlight", {
        Name = "Highlight",
        Adornee = entry.char,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
        FillTransparency = 0.5,
        OutlineTransparency = 1,
        Enabled = false,
    }, entry.folder)
end

local function CreateCornerGui(entry)
    local gui = New("BillboardGui", {
        Name = "CornerGui",
        Adornee = entry.hrp,
        Size = UDim2.new(4, 0, 5.5, 0),
        AlwaysOnTop = true,
        Enabled = false,
    })

    local thickness, length = 2, 0.15
    for _, ax in ipairs({0, 1}) do
        for _, ay in ipairs({0, 1}) do
            local anchor = Vector2.new(ax, ay)
            local position = UDim2.new(ax, 0, ay, 0)
            New("Frame", {
                Position = position,
                AnchorPoint = anchor,
                Size = UDim2.new(length, 0, 0, thickness),
                BackgroundColor3 = Settings.BoxColor,
                BorderSizePixel = 0,
            }, gui)
            New("Frame", {
                Position = position,
                AnchorPoint = anchor,
                Size = UDim2.new(0, thickness, length, 0),
                BackgroundColor3 = Settings.BoxColor,
                BorderSizePixel = 0,
            }, gui)
        end
    end

    gui.Parent = entry.folder
    return gui
end

local function CreateNameGui(entry)
    local gui = New("BillboardGui", {
        Name = "NameGui",
        Adornee = entry.hrp,
        Size = UDim2.new(0, 100, 0, 20),
        StudsOffset = Vector3.new(0, -3.5, 0),
        AlwaysOnTop = true,
        Enabled = false,
    })

    New("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = entry.player.Name,
        TextColor3 = Color3.new(1, 1, 1),
        Font = FONT_BOLD,
        TextSize = 14,
        TextStrokeTransparency = 0.5,
    }, gui)

    gui.Parent = entry.folder
    return gui
end

local function ResolveEntry(player)
    local char = player.Character
    if not char then
        DestroyEntry(player)
        return nil
    end

    local entry = cache[player]
    if entry and entry.char == char and entry.hum.Parent == char and entry.hrp.Parent == char then
        return entry
    end

    DestroyEntry(player)

    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not (hum and hrp) then
        return nil
    end

    local old = char:FindFirstChild("ESP_Folder")
    if old then
        old:Destroy()
    end

    entry = {
        player = player,
        char = char,
        hum = hum,
        hrp = hrp,
        folder = New("Folder", {Name = "ESP_Folder"}, char),
        shown = false,
    }
    cache[player] = entry
    return entry
end

local function HideEntry(entry)
    if not entry.shown then
        return
    end
    entry.shown = false
    if entry.highlight then entry.highlight.Enabled = false end
    if entry.cornerGui then entry.cornerGui.Enabled = false end
    if entry.nameGui then entry.nameGui.Enabled = false end
end

local function SetFeature(entry, field, enabled, create)
    local object = entry[field]
    if enabled then
        if not object then
            object = create(entry)
            entry[field] = object
        end
        object.Enabled = true
    elseif object then
        object.Enabled = false
    end
    return object
end

local function IsTeammate(player)
    return player.Team ~= nil and player.Team == LocalPlayer.Team
end

local function UpdatePlayer(player, origin, maxDistanceSquared)
    if Settings.TeamCheck and IsTeammate(player) then
        local cached = cache[player]
        if cached then
            HideEntry(cached)
        end
        return
    end

    local entry = ResolveEntry(player)
    if not entry then
        return
    end

    if entry.hum.Health <= 0 then
        HideEntry(entry)
        return
    end

    if origin then
        local offset = entry.hrp.Position - origin
        if offset:Dot(offset) > maxDistanceSquared then
            HideEntry(entry)
            return
        end
    end

    entry.shown = true

    local highlight = SetFeature(entry, "highlight", Settings.Chams, CreateHighlight)
    if highlight and Settings.Chams then
        local color = Settings.ChamsColor
        if Settings.HealthChams then
            local maxHealth = entry.hum.MaxHealth
            local ratio = maxHealth > 0 and math.clamp(entry.hum.Health / maxHealth, 0, 1) or 1
            color = Color3.fromHSV(ratio * 0.35, 1, 1)
        end
        if entry.color ~= color then
            entry.color = color
            highlight.FillColor = color
        end
    end

    SetFeature(entry, "cornerGui", Settings.BoxESP, CreateCornerGui)
    SetFeature(entry, "nameGui", Settings.NameESP, CreateNameGui)
end

local UPDATE_INTERVAL = 0.1
local accumulator = 0
local idle = true

Connect(RunService.Heartbeat, function(deltaTime)
    accumulator += deltaTime
    if accumulator < UPDATE_INTERVAL then
        return
    end
    accumulator = 0

    if not (Settings.BoxESP or Settings.NameESP or Settings.Chams) then
        if not idle then
            for _, entry in pairs(cache) do
                HideEntry(entry)
            end
            idle = true
        end
        return
    end
    idle = false

    local origin
    if Settings.DistanceLimit then
        local myChar = LocalPlayer.Character
        local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
        local camera = workspace.CurrentCamera
        origin = (myRoot and myRoot.Position) or (camera and camera.CFrame.Position)
    end
    local maxDistanceSquared = Settings.MaxDistance * Settings.MaxDistance

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            UpdatePlayer(player, origin, maxDistanceSquared)
        end
    end
end)

Connect(Players.PlayerRemoving, DestroyEntry)

local MainFrame = New("Frame", {
    Size = UDim2.new(0, 220, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    Position = UDim2.new(0.05, 0, 0.2, 0),
    BackgroundColor3 = Theme.Background,
    BorderSizePixel = 0,
    Active = true,
}, ScreenGui)
Round(MainFrame, 8)
New("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 6),
}, MainFrame)
New("UIPadding", {
    PaddingTop = UDim.new(0, 6),
    PaddingBottom = UDim.new(0, 10),
    PaddingLeft = UDim.new(0, 12),
    PaddingRight = UDim.new(0, 12),
}, MainFrame)

local Title = New("TextLabel", {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundTransparency = 1,
    Text = "Universal ESP",
    TextColor3 = Theme.Text,
    Font = FONT_BOLD,
    TextSize = 18,
    TextXAlignment = Enum.TextXAlignment.Left,
    Active = true,
    LayoutOrder = NextOrder(),
}, MainFrame)

local function CreateSection(name)
    New("TextLabel", {
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
        Text = name,
        TextColor3 = Theme.SubText,
        Font = FONT_BOLD,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Bottom,
        LayoutOrder = NextOrder(),
    }, MainFrame)
end

local function CreateGroup()
    local group = New("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = NextOrder(),
    }, MainFrame)
    New("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
    }, group)
    return group
end

local function CreateToggle(name, key, onChange)
    local button = New("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = Theme.Surface,
        AutoButtonColor = false,
        Font = FONT,
        TextSize = 15,
        LayoutOrder = NextOrder(),
    }, MainFrame)
    Round(button, 6)

    local function Refresh()
        local enabled = Settings[key]
        button.Text = name .. ": " .. (enabled and "ON" or "OFF")
        button.BackgroundColor3 = enabled and Theme.Accent or Theme.Surface
        button.TextColor3 = enabled and Color3.new(1, 1, 1) or Theme.SubText
    end
    Refresh()

    button.MouseButton1Click:Connect(function()
        Settings[key] = not Settings[key]
        Refresh()
        if onChange then
            onChange(Settings[key])
        end
    end)
end

local function CreateSlider(parent, name, accent, min, max, step, initial, onChange, format)
    format = format or tostring

    local row = New("Frame", {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundTransparency = 1,
        LayoutOrder = NextOrder(),
    }, parent)

    New("TextLabel", {
        Size = UDim2.new(0.5, 0, 0, 16),
        BackgroundTransparency = 1,
        Text = name,
        TextColor3 = Theme.Text,
        Font = FONT,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)

    local valueLabel = New("TextLabel", {
        Size = UDim2.new(0.5, 0, 0, 16),
        Position = UDim2.new(0.5, 0, 0, 0),
        BackgroundTransparency = 1,
        TextColor3 = Theme.SubText,
        Font = FONT,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, row)

    local track = New("Frame", {
        Size = UDim2.new(1, 0, 0, 4),
        Position = UDim2.new(0, 0, 0, 24),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
    }, row)
    Round(track, 2)

    local fill = New("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = accent,
        BorderSizePixel = 0,
    }, track)
    Round(fill, 2)

    local thumb = New("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = accent,
        BorderSizePixel = 0,
    }, track)
    Round(thumb, 6)

    local hit = New("TextButton", {
        Size = UDim2.new(1, 0, 0, 20),
        Position = UDim2.new(0, 0, 0, 16),
        BackgroundTransparency = 1,
        Text = "",
    }, row)

    local value = initial

    local function Apply(newValue)
        value = newValue
        local percent = (value - min) / (max - min)
        fill.Size = UDim2.new(percent, 0, 1, 0)
        thumb.Position = UDim2.new(percent, 0, 0.5, 0)
        valueLabel.Text = format(value)
    end
    Apply(initial)

    local function Drag(input)
        local percent = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local newValue = math.floor((min + percent * (max - min)) / step + 0.5) * step
        newValue = math.clamp(newValue, min, max)
        if newValue ~= value then
            Apply(newValue)
            onChange(newValue)
        end
    end

    hit.InputBegan:Connect(function(input)
        if IsPointer(input) then
            activeDrag = Drag
            Drag(input)
        end
    end)
end

CreateSection("ESP")
CreateToggle("Corner ESP", "BoxESP")
CreateToggle("Name ESP", "NameESP")
CreateToggle("Chams", "Chams")

CreateSection("CHAMS COLOR")
local colorGroup
CreateToggle("Health Based", "HealthChams", function(enabled)
    colorGroup.Visible = not enabled
end)
colorGroup = CreateGroup()
colorGroup.Visible = not Settings.HealthChams

local channels = {
    R = math.floor(Settings.ChamsColor.R * 255 + 0.5),
    G = math.floor(Settings.ChamsColor.G * 255 + 0.5),
    B = math.floor(Settings.ChamsColor.B * 255 + 0.5),
}

local function CreateChannelSlider(name, channel, accent)
    CreateSlider(colorGroup, name, accent, 0, 255, 1, channels[channel], function(value)
        channels[channel] = value
        Settings.ChamsColor = Color3.fromRGB(channels.R, channels.G, channels.B)
    end)
end
CreateChannelSlider("Red", "R", Color3.fromRGB(235, 80, 80))
CreateChannelSlider("Green", "G", Color3.fromRGB(80, 200, 80))
CreateChannelSlider("Blue", "B", Color3.fromRGB(80, 130, 255))

CreateSection("FILTERS")
CreateToggle("Team Check", "TeamCheck")
local distanceGroup
CreateToggle("Distance Limit", "DistanceLimit", function(enabled)
    distanceGroup.Visible = enabled
end)
distanceGroup = CreateGroup()
distanceGroup.Visible = Settings.DistanceLimit
CreateSlider(distanceGroup, "Max Distance", Theme.Accent, 50, 1000, 10, Settings.MaxDistance, function(value)
    Settings.MaxDistance = value
end, function(value)
    return value .. " studs"
end)

local UnloadButton = New("TextButton", {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = Theme.DangerSurface,
    AutoButtonColor = false,
    Text = "Unload",
    TextColor3 = Theme.DangerText,
    Font = FONT,
    TextSize = 15,
    LayoutOrder = NextOrder(),
}, MainFrame)
Round(UnloadButton, 6)
UnloadButton.MouseButton1Click:Connect(Unload)

local Footer = New("Frame", {
    Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1,
    LayoutOrder = NextOrder(),
}, MainFrame)
New("TextLabel", {
    Size = UDim2.new(0.6, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "Menu Key: Insert",
    TextColor3 = Theme.SubText,
    Font = FONT,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Footer)
New("TextLabel", {
    Size = UDim2.new(0.4, 0, 1, 0),
    Position = UDim2.new(0.6, 0, 0, 0),
    BackgroundTransparency = 1,
    Text = "ayz_7",
    TextColor3 = Theme.SubText,
    Font = FONT,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Right,
}, Footer)

Title.InputBegan:Connect(function(input)
    if not IsPointer(input) then
        return
    end
    local dragStart = input.Position
    local origin = MainFrame.Position
    activeDrag = function(moveInput)
        local delta = moveInput.Position - dragStart
        MainFrame.Position = UDim2.new(
            origin.X.Scale, origin.X.Offset + delta.X,
            origin.Y.Scale, origin.Y.Offset + delta.Y
        )
    end
end)

Connect(UserInputService.InputChanged, function(input)
    if activeDrag and IsPointerMove(input) then
        activeDrag(input)
    end
end)

Connect(UserInputService.InputEnded, function(input)
    if IsPointer(input) then
        activeDrag = nil
    end
end)

Connect(UserInputService.InputBegan, function(input, processed)
    if not processed and input.KeyCode == Enum.KeyCode.Insert then
        MainFrame.Visible = not MainFrame.Visible
    end
end)
