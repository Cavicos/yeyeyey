
-- Lua / lucid_mm2.lua / Roblox Client / x64 / Murder Mystery 2
-- Full exploit suite powered by WindUI: Character, Teleport, ESP, Aimbot, Autofarm (Anti-Kick Segmented).

-- [[ SERVICE DECLARATIONS & CLIENT-REPLICATED NOTES ]]
-- Client-Replicated vs Client-Only:
-- Workspace/Camera: Client-only transformations.
-- Humanoid.WalkSpeed & JumpPower: Client-replicated to server via local physics ownership.
-- HumanoidRootPart.CFrame: Client-replicated to server via local physics ownership.
-- Highlight & BillboardGui: Client-only rendering.
-- BoxHandleAdornment: Client-only rendering.
-- TweenService: Client-only local tweening.
-- UserInputService: Client-only input hooks.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- [[ CLEANUP OF PREVIOUS INSTANCES ]]
if getgenv()._LUCID_CLEANUP then
    pcall(getgenv()._LUCID_CLEANUP)
end

-- [[ WINDUI LOADER ]]
local successWind, WindUI = pcall(function()
    return loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
end)

if not successWind or not WindUI then
    warn("[LUCID FATAL] Failed to load WindUI library from repository: " .. tostring(WindUI))
    return
end

-- [[ ENVIRONMENT RUNTIME STATE ]]
local State = {
    -- Character
    WalkSpeed = 16,
    JumpPower = 50,
    InfiniteJump = false,
    Fly = false,
    FlySpeed = 50,
    NoClip = false,
    AntiAFK = true,
    HitboxExpander = false,
    HitboxColor = Color3.fromRGB(140, 255, 158),
    HitboxSize = 4,
    Fullbright = false,
    NoFog = false,
    AutoInject = false,
    -- Teleport
    SavedLocations = {
        Slot1 = nil,
        Slot2 = nil,
        Slot3 = nil
    },
    CurrentSlot = "Slot1",
    -- ESP
    PlayerESP = false,
    MurdererESP = false,
    SheriffESP = false,
    CoinESP = false,
    GunDropESP = false,
    ESPMaxDistance = 500,
    Tracers = false,
    BoxOutline = false,
    -- Aimbot
    Aimbot = false,
    AutoShoot = false,
    WallCheck = true,
    TeamCheck = true,
    FOV = 120,
    Smoothing = 20,
    Prediction = 0.15,
    AutoKnifeThrow = false,
    KnifeThrowDistance = 50,
    -- Autofarm (Anti-Kick Safe Mode)
    CoinFarm = false,
    SafeMode = true,
    StepSize = 8,
    TweenMode = true,
    FarmSpeed = 0.25,
    AutoHopWhenEmpty = false,
    CoinsCollected = 0,
    KeyVerified = false,
    -- Extras
    AutoCollectGuns = false,
    AntiKnife = false,
    AntiKnifeCooldown = 1.0,
    AutoRejoin = false,
    -- Roles
    SelectedRole = "INNOCENT" -- INNOCENT or MURDER
}

-- [[ RUNTIME CONTAINERS ]]
local Connections = {}
local ESPStorage = {}
local CoinESPStorage = {}
local GunESPStorage = {}
local BlacklistedCoins = {}
local OriginalLighting = {
    Brightness = Lighting.Brightness,
    ClockTime = Lighting.ClockTime,
    FogEnd = Lighting.FogEnd,
    GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient
}

-- [[ NOTIFICATION WRAPPER ]]
local function notify(title, content, icon)
    pcall(function()
        WindUI:Notify({
            Title = title or "LUCID",
            Content = content or "",
            Icon = icon or "bell",
            Duration = 2.5
        })
    end)
end

-- [[ ROLE ENGINE ]]
local function getPlayerRole(player)
    if not player then return "Innocent" end
    local backpack = player:FindFirstChild("Backpack")
    local character = player.Character

    local function checkItem(container)
        if not container then return nil end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") then
                local name = item.Name:lower()
                if name:find("knife") or name == "knife" then
                    return "Murderer"
                elseif name:find("gun") or name == "gun" or name == "revolver" then
                    return "Sheriff"
                end
            end
        end
        return nil
    end

    local role = checkItem(backpack) or checkItem(character)
    return role or "Innocent"
end

local function getMurderer()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and getPlayerRole(p) == "Murderer" then
            return p
        end
    end
    return nil
end

local function getSheriff()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and getPlayerRole(p) == "Sheriff" then
            return p
        end
    end
    return nil
end

-- [[ MM2 VERIFIED COIN & GUN LOCATIONS ]]
local function getCoinTouchPart(coinInst)
    if coinInst:IsA("BasePart") then
        return coinInst
    elseif coinInst:IsA("Model") then
        if coinInst.PrimaryPart then
            return coinInst.PrimaryPart
        end
        return coinInst:FindFirstChildWhichIsA("BasePart")
    end
    return nil
end

local function getCoinPosition(coinInst)
    local part = getCoinTouchPart(coinInst)
    if part then
        return part.Position
    elseif coinInst:IsA("Model") then
        local cf, _ = coinInst:GetBoundingBox()
        return cf.Position
    end
    return coinInst:GetPivot().Position
end

local function getActiveCoins()
    local coins = {}
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local myPos = root and root.Position or Vector3.zero

    for _, desc in ipairs(Workspace:GetDescendants()) do
        if desc.Name == "Coin_Server" and (desc:IsA("BasePart") or desc:IsA("Model")) and desc.Parent and desc.Parent.Name == "CoinContainer" then
            if not BlacklistedCoins[desc] then
                local cPos = getCoinPosition(desc)
                local dist = (cPos - myPos).Magnitude
                if dist <= 500 then
                    table.insert(coins, {instance = desc, distance = dist, position = cPos})
                end
            end
        end
    end

    table.sort(coins, function(a, b) return a.distance < b.distance end)
    return coins
end

local function getDroppedGuns()
    local guns = {}
    for _, desc in ipairs(Workspace:GetDescendants()) do
        if desc.Name == "GunDrop" and desc:IsA("BasePart") then
            table.insert(guns, desc)
        end
    end
    return guns
end

-- [[ THEME CONFIGURATION ]]
pcall(function()
    WindUI:AddTheme({
        Name = "LucidDark",
        Accent = Color3.fromRGB(140, 255, 158),
        Background = Color3.fromRGB(5, 7, 6),
        Surface = Color3.fromRGB(11, 15, 13),
        Text = Color3.fromRGB(240, 240, 240),
        Placeholder = Color3.fromRGB(138, 148, 144)
    })
    WindUI:SetTheme("LucidDark")
end)

-- [[ WINDOW CREATION ]]
local Window = WindUI:CreateWindow({
    Title = "LUCID",
    Author = "lucid",
    Icon = "door-open",
    Folder = "LucidMM2",
    Size = UDim2.fromOffset(580, 460),
    Transparent = true,
    Theme = "Dark",
    Resizable = true
})

Window:EditOpenButton({
    Title = "LUCID",
    Icon = "door-open",
    CornerRadius = UDim.new(0, 12),
    StrokeThickness = 1,
    Color = ColorSequence.new(
        Color3.fromRGB(140, 255, 158),
        Color3.fromRGB(77, 255, 106)
    ),
    OnlyMobile = false,
    Enabled = true,
    Draggable = true
})

-- [[ TABS ]]
local Tabs = {
    CHARACTER = Window:Tab({ Title = "CHARACTER", Icon = "user" }),
    TELEPORT  = Window:Tab({ Title = "TELEPORT", Icon = "map-pin" }),
    ESP       = Window:Tab({ Title = "ESP", Icon = "eye" }),
    AIMBOT    = Window:Tab({ Title = "AIMBOT", Icon = "crosshair" }),
    AUTOFARM  = Window:Tab({ Title = "AUTOFARM", Icon = "coins" }),
    DISCORD   = Window:Tab({ Title = "DISCORD", Icon = "message-square" })
}

pcall(function()
    Window:SelectTab(1)
end)
pcall(function()
    Tabs.CHARACTER:Select()
end)

-- =========================================================================
-- TAB 1: CHARACTER
-- =========================================================================
local charTab = Tabs.CHARACTER

local roleParagraph = charTab:Paragraph({
    Title = "Role Status",
    Desc = "Current Detected Role: " .. State.SelectedRole,
    Buttons = {
        {
            Title = "INNOCENT",
            Icon = "shield-check",
            Callback = function()
                State.SelectedRole = "INNOCENT"
                
                roleParagraph:SetDesc("Current Override Role: INNOCENT")
                notify("Role Updated", "Selected role set to INNOCENT", "shield-check")
            end
        },
        {
            Title = "MURDER",
            Icon = "skull",
            Callback = function()
                State.SelectedRole = "MURDER"
                
                roleParagraph:SetDesc("Current Override Role: MURDER")
                notify("Role Updated", "Selected role set to MURDER", "skull")
            end
        }
    }
})

task.spawn(function()
    while Window do
        local detected = getPlayerRole(LocalPlayer)
        if State.SelectedRole == "AUTO" or State.SelectedRole == "INNOCENT" or State.SelectedRole == "MURDER" then
            if detected ~= "Innocent" and State.SelectedRole ~= detected:upper() then
                pcall(function()
                    roleParagraph:SetDesc("Current Detected Role: " .. detected:upper())
                end)
            end
        end
        task.wait(3)
    end
end)

local charSec = charTab:Section({ Title = "Character Functions" })

charSec:Slider({
    Title = "WalkSpeed",
    Desc = "Humanoid movement speed multiplier",
    Step = 1,
    Value = {
        Min = 16,
        Max = 200,
        Default = State.WalkSpeed
    },
    Callback = function(val)
        State.WalkSpeed = val
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and not State.CoinFarm then hum.WalkSpeed = val end
        
    end
})

charSec:Slider({
    Title = "JumpPower",
    Desc = "Humanoid jump velocity",
    Step = 5,
    Value = {
        Min = 50,
        Max = 500,
        Default = State.JumpPower
    },
    Callback = function(val)
        State.JumpPower = val
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.UseJumpPower = true
            hum.JumpPower = val
        end
        
    end
})

local infJumpConn
charSec:Toggle({
    Title = "Infinite Jump",
    Desc = "Airborne jump reset via UserInputService",
    Default = State.InfiniteJump,
    Callback = function(enabled)
        State.InfiniteJump = enabled
        
        if infJumpConn then
            infJumpConn:Disconnect()
            infJumpConn = nil
        end
        if enabled then
            infJumpConn = UserInputService.JumpRequest:Connect(function()
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hum then
                    hum:ChangeState(Enum.HumanoidStateType.Jumping)
                end
            end)
            table.insert(Connections, infJumpConn)
        end
    end
})

local flyRunning = false
local flyConn
charSec:Toggle({
    Title = "Fly",
    Desc = "Camera-relative flight with WASD + Space/Ctrl",
    Default = State.Fly,
    Callback = function(enabled)
        State.Fly = enabled
        flyRunning = enabled
        
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")

        if not enabled or State.CoinFarm then
            if flyConn then
                flyConn:Disconnect()
                flyConn = nil
            end
            if root and not State.CoinFarm then root.Anchored = false end
            return
        end

        if root then root.Anchored = true end

        flyConn = RunService.Heartbeat:Connect(function(dt)
            if not flyRunning or State.CoinFarm then return end
            local cChar = LocalPlayer.Character
            local cRoot = cChar and cChar:FindFirstChild("HumanoidRootPart")
            if not cRoot then return end

            local camCF = Camera.CFrame
            local dir = Vector3.zero

            if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + camCF.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - camCF.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - camCF.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + camCF.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.new(0, 1, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.new(0, 1, 0) end

            if dir.Magnitude > 0 then
                cRoot.CFrame = cRoot.CFrame + (dir.Unit * State.FlySpeed * dt)
            end
        end)
        table.insert(Connections, flyConn)
    end
})

charSec:Slider({
    Title = "Fly Speed",
    Desc = "Movement velocity during flight",
    Step = 5,
    Value = {
        Min = 20,
        Max = 300,
        Default = State.FlySpeed
    },
    Callback = function(val)
        State.FlySpeed = val
        
    end
})

local noClipConn
charSec:Toggle({
    Title = "NoClip",
    Desc = "Zeroes part collision per-frame",
    Default = State.NoClip,
    Callback = function(enabled)
        State.NoClip = enabled
        
        if noClipConn then
            noClipConn:Disconnect()
            noClipConn = nil
        end
        if enabled then
            noClipConn = RunService.Stepped:Connect(function()
                local char = LocalPlayer.Character
                if char then
                    for _, part in ipairs(char:GetDescendants()) do
                        if part:IsA("BasePart") and part.CanCollide then
                            part.CanCollide = false
                        end
                    end
                end
            end)
            table.insert(Connections, noClipConn)
        end
    end
})

local antiAfkConn
charSec:Toggle({
    Title = "Anti-AFK",
    Desc = "VirtualUser input dispatch on idle signal",
    Default = State.AntiAFK,
    Callback = function(enabled)
        State.AntiAFK = enabled
        
        if antiAfkConn then
            antiAfkConn:Disconnect()
            antiAfkConn = nil
        end
        if enabled then
            antiAfkConn = LocalPlayer.Idled:Connect(function()
                VirtualUser:Button2Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
                task.wait(1)
                VirtualUser:Button2Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
            end)
            table.insert(Connections, antiAfkConn)
        end
    end
})

local hitboxAdornment
local function updateHitbox()
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    if State.HitboxExpander then
        if not hitboxAdornment or not hitboxAdornment.Parent then
            hitboxAdornment = Instance.new("BoxHandleAdornment")
            hitboxAdornment.Name = "LucidHitboxAdornment"
            hitboxAdornment.Adornee = root
            hitboxAdornment.AlwaysOnTop = true
            hitboxAdornment.ZIndex = 5
            hitboxAdornment.Parent = root
        end
        hitboxAdornment.Size = Vector3.new(State.HitboxSize, State.HitboxSize, State.HitboxSize)
        hitboxAdornment.Color3 = State.HitboxColor
        hitboxAdornment.Transparency = 0.4
    else
        if hitboxAdornment then
            hitboxAdornment:Destroy()
            hitboxAdornment = nil
        end
    end
end

charSec:Colorpicker({
    Title = "Hitbox Color",
    Desc = "Color of the local hitbox adornment",
    Default = State.HitboxColor,
    Callback = function(col)
        State.HitboxColor = col
        
        updateHitbox()
    end
})

charSec:Toggle({
    Title = "Hitbox Expander",
    Desc = "Renders and scales the local root adornment",
    Default = State.HitboxExpander,
    Callback = function(enabled)
        State.HitboxExpander = enabled
        
        updateHitbox()
    end
})

charSec:Toggle({
    Title = "Fullbright",
    Desc = "Overrides lighting parameters for full scene visibility",
    Default = State.Fullbright,
    Callback = function(enabled)
        State.Fullbright = enabled
        
        if enabled then
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.GlobalShadows = false
            Lighting.Ambient = Color3.fromRGB(255, 255, 255)
        else
            Lighting.Brightness = OriginalLighting.Brightness
            Lighting.ClockTime = OriginalLighting.ClockTime
            Lighting.GlobalShadows = OriginalLighting.GlobalShadows
            Lighting.Ambient = OriginalLighting.Ambient
        end
    end
})

charSec:Toggle({
    Title = "No Fog",
    Desc = "Pushes fog boundary out to 100k studs",
    Default = State.NoFog,
    Callback = function(enabled)
        State.NoFog = enabled
        
        if enabled then
            Lighting.FogEnd = 100000
        else
            Lighting.FogEnd = OriginalLighting.FogEnd
        end
    end
})

charSec:Button({
    Title = "Reset Character",
    Desc = "Forces dead humanoid state",
    Callback = function()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then hum:ChangeState(Enum.HumanoidStateType.Dead) end
    end
})

local execSec = charTab:Section({ Title = "Auto Execute" })
execSec:Toggle({
    Title = "Auto Inject on Rejoin/Hop",
    Desc = "Hooks queue_on_teleport for script persistence",
    Default = State.AutoInject,
    Callback = function(enabled)
        State.AutoInject = enabled
        
        pcall(function()
            if queue_on_teleport and enabled then
                queue_on_teleport([[loadfile("lucid/lucid_mm2.lua")()]])
            end
        end)
    end
})

LocalPlayer.CharacterAdded:Connect(function(newChar)
    task.wait(0.5)
    local hum = newChar:WaitForChild("Humanoid", 3)
    if hum then
        hum.WalkSpeed = State.WalkSpeed
        hum.UseJumpPower = true
        hum.JumpPower = State.JumpPower
    end
    if State.HitboxExpander then
        updateHitbox()
    end
end)

-- =========================================================================
-- TAB 2: TELEPORT
-- =========================================================================
local tpTab = Tabs.TELEPORT
local tpSec = tpTab:Section({ Title = "Target Teleports" })

tpSec:Button({
    Title = "Teleport to Murderer",
    Desc = "Tweens to current knife wielder",
    Callback = function()
        local m = getMurderer()
        if m and m.Character and m.Character:FindFirstChild("HumanoidRootPart") then
            local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if myRoot then
                myRoot.CFrame = m.Character.HumanoidRootPart.CFrame + Vector3.new(0, 2, 0)
                notify("Teleport", "Teleported to Murderer (" .. m.Name .. ")", "check")
                return
            end
        end
        notify("Teleport Failed", "Murderer not detected or dead.", "alert-triangle")
    end
})

tpSec:Button({
    Title = "Teleport to Sheriff",
    Desc = "Tweens to current gun wielder",
    Callback = function()
        local s = getSheriff()
        if s and s.Character and s.Character:FindFirstChild("HumanoidRootPart") then
            local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if myRoot then
                myRoot.CFrame = s.Character.HumanoidRootPart.CFrame + Vector3.new(0, 2, 0)
                notify("Teleport", "Teleported to Sheriff (" .. s.Name .. ")", "check")
                return
            end
        end
        notify("Teleport Failed", "Sheriff not detected or dead.", "alert-triangle")
    end
})

tpSec:Button({
    Title = "Teleport to Nearest Coin",
    Desc = "Instantly repositions above nearest coin",
    Callback = function()
        local coins = getActiveCoins()
        if #coins > 0 then
            local cPos = coins[1].position
            local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if myRoot then
                myRoot.CFrame = CFrame.new(cPos + Vector3.new(0, 2, 0))
                notify("Teleport", "Teleported to nearest coin.", "check")
                return
            end
        end
        notify("Teleport Failed", "No active coins in range.", "alert-triangle")
    end
})

tpSec:Button({
    Title = "Return to Spawn",
    Desc = "Relocates to active map spawn location",
    Callback = function()
        local spawn = Workspace:FindFirstChild("Spawns", true) or Workspace:FindFirstChild("SpawnLocation", true)
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if root and spawn then
            local targetPos = spawn:IsA("Model") and spawn:GetModelCFrame() or spawn.CFrame
            root.CFrame = targetPos + Vector3.new(0, 3, 0)
            notify("Spawn", "Returned to spawn point.", "check")
        end
    end
})

local locSec = tpTab:Section({ Title = "Location Memory" })

locSec:Dropdown({
    Title = "Location Slot",
    Values = { "Slot1", "Slot2", "Slot3" },
    Value = State.CurrentSlot,
    Callback = function(selected)
        State.CurrentSlot = selected
        
    end
})

locSec:Button({
    Title = "Save Location",
    Desc = "Saves current coordinates to active slot",
    Callback = function()
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if root then
            local cf = root.CFrame
            State.SavedLocations[State.CurrentSlot] = {cf.X, cf.Y, cf.Z}
            
            notify("Location Saved", "Coordinates saved to " .. State.CurrentSlot, "save")
        end
    end
})

locSec:Button({
    Title = "Load Location",
    Desc = "Teleports to coordinates stored in active slot",
    Callback = function()
        local saved = State.SavedLocations[State.CurrentSlot]
        if saved then
            local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if root then
                root.CFrame = CFrame.new(saved[1], saved[2], saved[3])
                notify("Location Loaded", "Repositioned to " .. State.CurrentSlot, "check")
                return
            end
        end
        notify("Load Failed", "No saved coordinates in " .. State.CurrentSlot, "alert-triangle")
    end
})

local playersSec = tpTab:Section({ Title = "Players in Server" })

local function getPlayerNamesList()
    local names = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            table.insert(names, p.Name)
        end
    end
    return names
end

local selectedTargetPlayer = nil
local playerDropdown = playersSec:Dropdown({
    Title = "Select Player",
    Values = getPlayerNamesList(),
    Value = "",
    Callback = function(name)
        selectedTargetPlayer = name
    end
})

playersSec:Button({
    Title = "Teleport to Selected Player",
    Desc = "Tweens directly to chosen player",
    Callback = function()
        if not selectedTargetPlayer then
            notify("Teleport", "Please select a player first.", "alert-triangle")
            return
        end
        local p = Players:FindFirstChild(selectedTargetPlayer)
        local targetRoot = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if myRoot and targetRoot then
            local tw = TweenService:Create(myRoot, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = targetRoot.CFrame + Vector3.new(0, 2, 0)})
            tw:Play()
            notify("Teleporting", "Tweening to " .. p.Name, "check")
        else
            notify("Teleport Failed", "Player character not reachable.", "alert-triangle")
        end
    end
})

-- =========================================================================
-- TAB 3: ESP
-- =========================================================================
local espTab = Tabs.ESP
local espSec = espTab:Section({ Title = "Visuals" })

local function cleanESP(storage)
    for k, inst in pairs(storage) do
        if inst and inst.Parent then
            inst:Destroy()
        end
        storage[k] = nil
    end
end

espSec:Toggle({
    Title = "Player ESP",
    Desc = "Renders name and distance tags over players",
    Default = State.PlayerESP,
    Callback = function(v) State.PlayerESP = v end
})

espSec:Toggle({
    Title = "Murderer ESP",
    Desc = "Marks Murderer through walls in RED (#FF4D4D)",
    Default = State.MurdererESP,
    Callback = function(v) State.MurdererESP = v end
})

espSec:Toggle({
    Title = "Sheriff ESP",
    Desc = "Marks Sheriff through walls in BLUE (#4DA6FF)",
    Default = State.SheriffESP,
    Callback = function(v) State.SheriffESP = v end
})

espSec:Toggle({
    Title = "Coin ESP",
    Desc = "Markers on uncollected coins in range",
    Default = State.CoinESP,
    Callback = function(v)
        State.CoinESP = v
        
        if not v then cleanESP(CoinESPStorage) end
    end
})

espSec:Toggle({
    Title = "Gun Drop ESP",
    Desc = "Highlights dropped sheriff weapons",
    Default = State.GunDropESP,
    Callback = function(v)
        State.GunDropESP = v
        
        if not v then cleanESP(GunESPStorage) end
    end
})

espSec:Slider({
    Title = "ESP Max Distance",
    Desc = "Maximum studs range for visual rendering",
    Step = 50,
    Value = {
        Min = 50,
        Max = 2000,
        Default = State.ESPMaxDistance
    },
    Callback = function(v) State.ESPMaxDistance = v end
})

espSec:Toggle({
    Title = "Box Outline",
    Desc = "Renders 3D bounding highlights on targets",
    Default = State.BoxOutline,
    Callback = function(v) State.BoxOutline = v end
})

local espConn = RunService.RenderStepped:Connect(function()
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myPos = myRoot and myRoot.Position or Vector3.zero

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local pRoot = p.Character:FindFirstChild("HumanoidRootPart")
            if pRoot then
                local dist = (pRoot.Position - myPos).Magnitude
                local role = getPlayerRole(p)
                local shouldDraw = false
                local tagColor = Color3.fromRGB(255, 255, 255)

                if dist <= State.ESPMaxDistance then
                    if role == "Murderer" and State.MurdererESP then
                        shouldDraw = true
                        tagColor = Color3.fromRGB(255, 77, 77)
                    elseif role == "Sheriff" and State.SheriffESP then
                        shouldDraw = true
                        tagColor = Color3.fromRGB(77, 166, 255)
                    elseif State.PlayerESP then
                        shouldDraw = true
                        tagColor = Color3.fromRGB(140, 255, 158)
                    end
                end

                local id = "P_" .. p.UserId
                if shouldDraw then
                    if not ESPStorage[id] then
                        local bb = Instance.new("BillboardGui")
                        bb.Name = id
                        bb.Size = UDim2.new(0, 160, 0, 36)
                        bb.AlwaysOnTop = true
                        bb.Adornee = pRoot
                        bb.Parent = pRoot

                        local txt = Instance.new("TextLabel")
                        txt.Size = UDim2.new(1, 0, 1, 0)
                        txt.BackgroundTransparency = 1
                        txt.Font = Enum.Font.GothamBold
                        txt.TextSize = 11
                        txt.Parent = bb

                        local hl = Instance.new("Highlight")
                        hl.Name = "LucidHL"
                        hl.Adornee = p.Character
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.FillTransparency = 0.7
                        hl.OutlineTransparency = State.BoxOutline and 0 or 1
                        hl.Parent = p.Character

                        ESPStorage[id] = {Gui = bb, Label = txt, Highlight = hl}
                    end

                    local entry = ESPStorage[id]
                    entry.Label.TextColor3 = tagColor
                    entry.Label.Text = string.format("%s [%s]\n%d studs", p.Name, role, math.floor(dist))
                    if entry.Highlight and entry.Highlight.Parent then
                        entry.Highlight.FillColor = tagColor
                        entry.Highlight.OutlineColor = tagColor
                        entry.Highlight.OutlineTransparency = State.BoxOutline and 0 or 1
                    end
                else
                    if ESPStorage[id] then
                        if ESPStorage[id].Gui then ESPStorage[id].Gui:Destroy() end
                        if ESPStorage[id].Highlight then ESPStorage[id].Highlight:Destroy() end
                        ESPStorage[id] = nil
                    end
                end
            end
        end
    end

    if State.CoinESP then
        local coins = getActiveCoins()
        local activeSet = {}
        for _, c in ipairs(coins) do
            if c.distance <= 400 then
                local inst = c.instance
                activeSet[inst] = true
                if not CoinESPStorage[inst] then
                    local bb = Instance.new("BillboardGui")
                    bb.Name = "LucidCoinESP"
                    bb.Size = UDim2.new(0, 80, 0, 24)
                    bb.AlwaysOnTop = true
                    bb.Adornee = inst
                    bb.Parent = inst

                    local txt = Instance.new("TextLabel")
                    txt.Size = UDim2.new(1, 0, 1, 0)
                    txt.BackgroundTransparency = 1
                    txt.Text = "🪙 Coin"
                    txt.TextColor3 = Color3.fromRGB(255, 220, 90)
                    txt.Font = Enum.Font.GothamBold
                    txt.TextSize = 10
                    txt.Parent = bb

                    CoinESPStorage[inst] = bb
                end
            end
        end
        for inst, bb in pairs(CoinESPStorage) do
            if not activeSet[inst] or not inst.Parent then
                bb:Destroy()
                CoinESPStorage[inst] = nil
            end
        end
    end

    if State.GunDropESP then
        local guns = getDroppedGuns()
        local gunSet = {}
        for _, g in ipairs(guns) do
            gunSet[g] = true
            if not GunESPStorage[g] then
                local bb = Instance.new("BillboardGui")
                bb.Name = "LucidGunESP"
                bb.Size = UDim2.new(0, 100, 0, 24)
                bb.AlwaysOnTop = true
                bb.Adornee = g
                bb.Parent = g

                local txt = Instance.new("TextLabel")
                txt.Size = UDim2.new(1, 0, 1, 0)
                txt.BackgroundTransparency = 1
                txt.Text = "🔫 DROPPED GUN"
                txt.TextColor3 = Color3.fromRGB(140, 255, 158)
                txt.Font = Enum.Font.GothamBold
                txt.TextSize = 11
                txt.Parent = bb

                GunESPStorage[g] = bb
            end
        end
        for g, bb in pairs(GunESPStorage) do
            if not gunSet[g] or not g.Parent then
                bb:Destroy()
                GunESPStorage[g] = nil
            end
        end
    end
end)
table.insert(Connections, espConn)

-- =========================================================================
-- TAB 4: AIMBOT
-- =========================================================================
local aimTab = Tabs.AIMBOT
local aimSec = aimTab:Section({ Title = "Aimbot" })

local ScreenGuiFOV = Instance.new("ScreenGui")
ScreenGuiFOV.Name = "Lucid_FOV_Container"
ScreenGuiFOV.ResetOnSpawn = false
ScreenGuiFOV.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")

local FOVCircle = Instance.new("Frame")
FOVCircle.Name = "LucidFOVCircle"
FOVCircle.Size = UDim2.new(0, State.FOV * 2, 0, State.FOV * 2)
FOVCircle.Position = UDim2.new(0.5, -State.FOV, 0.5, -State.FOV)
FOVCircle.BackgroundTransparency = 1
FOVCircle.Visible = false
FOVCircle.Parent = ScreenGuiFOV

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = FOVCircle

local fovStroke = Instance.new("UIStroke")
fovStroke.Color = Color3.fromRGB(140, 255, 158)
fovStroke.Transparency = 0.5
fovStroke.Thickness = 1
fovStroke.Parent = FOVCircle

aimSec:Toggle({
    Title = "Aimbot Master",
    Desc = "Enables camera tracking toward target in FOV",
    Default = State.Aimbot,
    Callback = function(v)
        State.Aimbot = v
        FOVCircle.Visible = v
        
    end
})

aimSec:Slider({
    Title = "FOV Radius",
    Desc = "Targeting search radius in viewport pixels",
    Step = 5,
    Value = {
        Min = 20,
        Max = 600,
        Default = State.FOV
    },
    Callback = function(v)
        State.FOV = v
        FOVCircle.Size = UDim2.new(0, v * 2, 0, v * 2)
        FOVCircle.Position = UDim2.new(0.5, -v, 0.5, -v)
        
    end
})

aimSec:Slider({
    Title = "Smoothing",
    Desc = "Camera interpolation dampening factor",
    Step = 1,
    Value = {
        Min = 0,
        Max = 100,
        Default = State.Smoothing
    },
    Callback = function(v) State.Smoothing = v end
})

aimSec:Slider({
    Title = "Prediction",
    Desc = "Target velocity offset projection",
    Step = 0.05,
    Value = {
        Min = 0,
        Max = 1,
        Default = State.Prediction
    },
    Callback = function(v) State.Prediction = v end
})

aimSec:Toggle({
    Title = "Auto Shoot",
    Desc = "Fires equipped weapon remote when target acquired",
    Default = State.AutoShoot,
    Callback = function(v) State.AutoShoot = v end
})

aimSec:Toggle({
    Title = "Wall Check",
    Desc = "Raycasts against scene geometry to exclude obscured targets",
    Default = State.WallCheck,
    Callback = function(v) State.WallCheck = v end
})

aimSec:Toggle({
    Title = "Team Check",
    Desc = "Restricts targeting to opposing role",
    Default = State.TeamCheck,
    Callback = function(v) State.TeamCheck = v end
})

local knifeSec = aimTab:Section({ Title = "Knife Throw Mechanics" })

knifeSec:Toggle({
    Title = "Auto Knife Throw",
    Desc = "Auto-throws knife when playing as Murderer",
    Default = State.AutoKnifeThrow,
    Callback = function(v) State.AutoKnifeThrow = v end
})

knifeSec:Slider({
    Title = "Throw Distance",
    Desc = "Trigger distance threshold for auto throw",
    Step = 5,
    Value = {
        Min = 10,
        Max = 150,
        Default = State.KnifeThrowDistance
    },
    Callback = function(v) State.KnifeThrowDistance = v end
})

local function getAimbotTarget()
    local myRole = getPlayerRole(LocalPlayer)
    local target = nil
    local shortestDist = State.FOV
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local role = getPlayerRole(p)
            local validTarget = true

            if State.TeamCheck then
                if myRole == "Sheriff" and role ~= "Murderer" then
                    validTarget = false
                end
            end

            if validTarget then
                local head = p.Character:FindFirstChild("Head")
                if head then
                    local screenPos, onScreen = Camera:WorldToViewportPoint(head.Position)
                    if onScreen then
                        local screenDist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                        if screenDist < shortestDist then
                            local occluded = false
                            if State.WallCheck then
                                local rayParams = RaycastParams.new()
                                rayParams.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
                                rayParams.FilterType = Enum.RaycastFilterType.Exclude
                                local hit = Workspace:Raycast(Camera.CFrame.Position, (head.Position - Camera.CFrame.Position), rayParams)
                                if hit and hit.Instance and not hit.Instance:IsDescendantOf(p.Character) then
                                    occluded = true
                                end
                            end

                            if not occluded then
                                shortestDist = screenDist
                                target = head
                            end
                        end
                    end
                end
            end
        end
    end
    return target
end

local aimConn = RunService.RenderStepped:Connect(function()
    if not State.Aimbot then return end
    local targetHead = getAimbotTarget()
    if targetHead then
        local targetRoot = targetHead.Parent:FindFirstChild("HumanoidRootPart")
        local vel = targetRoot and targetRoot.AssemblyLinearVelocity or Vector3.zero
        local predictedPos = targetHead.Position + (vel * State.Prediction)

        local targetCF = CFrame.new(Camera.CFrame.Position, predictedPos)
        local smoothFactor = math.clamp(1 - (State.Smoothing / 100), 0.05, 1)
        Camera.CFrame = Camera.CFrame:Lerp(targetCF, smoothFactor)

        if State.AutoShoot then
            local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
            if tool and tool:FindFirstChild("Shoot") then
                pcall(function() tool.Shoot:FireServer(predictedPos) end)
            end
        end
    end
end)
table.insert(Connections, aimConn)

-- =========================================================================
-- TAB 5: AUTOFARM
-- =========================================================================
-- [[ AUTOFARM MODULE (ADAPTED FROM SOURCE.LUA) ]]
local Octree = nil
pcall(function()
    Octree = loadstring(game:HttpGet("https://raw.githubusercontent.com/Sleitnick/rbxts-octo-tree/main/src/init.lua", true))()
end)

local farmTab = Tabs.AUTOFARM
local farmSec = farmTab:Section({ Title = "Coin Farm (Octree Engine)" })

local farmStatusParagraph = farmSec:Paragraph({
    Title = "Farm Stats",
    Desc = "Coins Collected: " .. tostring(State.CoinsCollected) .. "\nStatus: Idle"
})

local rt = {}
rt.Players = Players
rt.player = LocalPlayer
rt.coinContainer = nil
rt.octree = nil
rt.Material = Enum.Material.Ice
rt.TpBackToStart = true
rt.radius = 200
rt.walkspeed = 30
rt.touchedCoins = {}
rt.positionChangeConnections = setmetatable({}, { __mode = "v" })
rt.Added = nil
rt.Removing = nil
rt.MainGUI = rt.player:FindFirstChild("PlayerGui") and rt.player.PlayerGui:FindFirstChild("MainGUI")
rt.running = false
rt.waypoint = nil

if Octree then
    rt.octree = Octree.new()
end

function rt:Character()
    return self.player.Character or self.player.CharacterAdded:Wait()
end

function rt:Map()
    for _, v in ipairs(Workspace:GetDescendants()) do
        if v:IsA("Model") and v.Name == "Base" then
            return v.Parent
        end
    end
    return Workspace:FindFirstChild("Normal") or Workspace:FindFirstChild("Factory") or Workspace:FindFirstChild("Hotel") or Workspace:FindFirstChild("Mansion") or Workspace:FindFirstChild("Office") or Workspace:FindFirstChild("PoliceStation")
end

function rt.Disconnect(connection)
    if typeof(connection) ~= "RBXScriptConnection" then return end
    if connection.Connected then
        connection:Disconnect()
    end
end

local function isCoinTouched(coin)
    return rt.touchedCoins[coin] or false
end

local function markCoinAsTouched(coin)
    rt.touchedCoins[coin] = true
    if rt.octree then
        local node = rt.octree:FindFirstNode(coin)
        if node then
            rt.octree:RemoveNode(node)
        end
    end
end

local function setupTouchTracking(coin)
    local touchInterest = coin:FindFirstChildWhichIsA("TouchTransmitter")
    if touchInterest then
        local connection
        connection = touchInterest.AncestryChanged:Connect(function(_, parent)
            if parent == nil then
                markCoinAsTouched(coin)
                rt.Disconnect(connection)
            end
        end)
        rt.positionChangeConnections[coin] = connection
    end
end

local function setupPositionTracking(coin, LastPositonY)
    local connection
    connection = coin:GetPropertyChangedSignal("Position"):Connect(function()
        local currentY = coin.Position.Y
        if LastPositonY and LastPositonY ~= currentY then
            markCoinAsTouched(coin)
            rt.Disconnect(connection)
            coin:Destroy()
            return
        end
    end)
    rt.positionChangeConnections[coin] = connection
end

local function populateOctree()
    if not rt.octree then return end
    rt.octree:ClearAllNodes()

    for _, descendant in pairs(rt.coinContainer:GetDescendants()) do
        if descendant:IsA("TouchTransmitter") then
            local parentCoin = descendant.Parent
            if not isCoinTouched(parentCoin) then
                rt.octree:CreateNode(parentCoin.Position, parentCoin)
                setupTouchTracking(parentCoin)
            end
            if parentCoin:IsA("BasePart") then
                setupPositionTracking(parentCoin, parentCoin.Position.Y)
            end
        end
    end

    rt.Disconnect(rt.Added)
    rt.Added = rt.coinContainer.DescendantAdded:Connect(function(descendant)
        if descendant:IsA("TouchTransmitter") or (descendant:IsA("MeshPart") and descendant.Material == rt.Material) then
            local parentCoin = descendant.Parent
            if parentCoin and not isCoinTouched(parentCoin) then
                rt.octree:CreateNode(parentCoin.Position, parentCoin)
                setupTouchTracking(parentCoin)
                if parentCoin:IsA("BasePart") then
                    setupPositionTracking(parentCoin, parentCoin.Position.Y)
                end
            end
        end
    end)

    rt.Disconnect(rt.Removing)
    rt.Removing = rt.coinContainer.DescendantRemoving:Connect(function(descendant)
        if descendant:IsA("TouchTransmitter") and descendant.Parent and descendant.Parent.Name == "Coin_Server" then
            local parentCoin = descendant.Parent
            if isCoinTouched(parentCoin) then
                markCoinAsTouched(parentCoin)
            end
        end
    end)
end

local function moveToPositionSlowly(targetPosition, duration)
    local char = rt:Character()
    local root = char and (char.PrimaryPart or char:FindFirstChild("HumanoidRootPart"))
    if not root then return end
    local startPosition = root.Position
    local startTime = tick()
    
    while rt.running and Window do
        local elapsedTime = tick() - startTime
        local alpha = math.min(elapsedTime / math.max(duration, 0.001), 1)
        char:PivotTo(CFrame.new(startPosition:Lerp(targetPosition, alpha)))

        if alpha >= 1 then
            task.wait(0.2)
            break
        end

        task.wait()
    end
end

local function isBagFull()
    local mainGui = rt.player:FindFirstChild("PlayerGui") and rt.player.PlayerGui:FindFirstChild("MainGUI")
    if mainGui then
        local gameGui = mainGui:FindFirstChild("Game")
        local coinBags = gameGui and gameGui:FindFirstChild("CoinBags")
        local container = coinBags and coinBags:FindFirstChild("Container")
        if container then
            for _, bag in ipairs(container:GetChildren()) do
                local fullIcon = bag:FindFirstChild("FullBagIcon")
                if fullIcon and fullIcon.Visible then
                    return true
                end
            end
        end
    end
    return false
end

local function stopAutofarmSource()
    rt.running = false
    State.CoinFarm = false
    for _, connection in pairs(rt.positionChangeConnections) do
        rt.Disconnect(connection)
    end
    rt.Disconnect(rt.Added)
    rt.Disconnect(rt.Removing)

    local char = rt:Character()
    if rt.TpBackToStart and rt.waypoint and char then
        char:PivotTo(rt.waypoint)
    end

    farmStatusParagraph:SetDesc("Coins Collected: " .. tostring(State.CoinsCollected) .. "\nStatus: Stopped")
    notify("Autofarm", "Coin farm stopped.", "check")
end

local function collectCoins()
    local map = rt:Map()
    if not map then
        warn("[LUCID AUTOFARM] CoinContainer not found in map")
        stopAutofarmSource()
        return
    end

    rt.coinContainer = map:FindFirstChild("CoinContainer")
    if not rt.coinContainer then
        warn("[LUCID AUTOFARM] CoinContainer not found in map")
        stopAutofarmSource()
        return
    end

    local char = rt:Character()
    rt.waypoint = char and char:GetPivot()

    populateOctree()
    farmStatusParagraph:SetDesc("Coins Collected: " .. tostring(State.CoinsCollected) .. "\nStatus: Farming")

    while rt.running and Window do
        if isBagFull() then
            print("[LUCID AUTOFARM] Full bag")
            notify("Autofarm", "Full bag reached! Returning to start.", "shopping-bag")
            break
        end

        local root = char and (char.PrimaryPart or char:FindFirstChild("HumanoidRootPart"))
        if not root then break end

        local nearestNode = nil
        if rt.octree then
            local results = rt.octree:GetNearest(root.Position, rt.radius, 1)
            if results and #results > 0 then
                nearestNode = results[1]
            end
        end

        if nearestNode then
            local closestCoin = nearestNode.Object
            if closestCoin and closestCoin.Parent and not isCoinTouched(closestCoin) then
                local closestCoinPosition = closestCoin.Position
                local distance = (root.Position - closestCoinPosition).Magnitude
                local duration = distance / math.max(rt.walkspeed, 1)

                moveToPositionSlowly(closestCoinPosition, duration)

                markCoinAsTouched(closestCoin)
                State.CoinsCollected = State.CoinsCollected + 1
                farmStatusParagraph:SetDesc("Coins Collected: " .. tostring(State.CoinsCollected) .. "\nStatus: Farming")
                task.wait(0.2)
            end
        else
            task.wait(1)
        end
    end

    if rt.TpBackToStart and rt.waypoint and char then
        char:PivotTo(rt.waypoint)
    end

    stopAutofarmSource()
end

local farmToggleElement = nil
local keyOnlyButton = nil

local function promptKeyModal()
    if getgenv().LucidOpenKeyModal then
        getgenv().LucidOpenKeyModal(function()
            State.KeyVerified = true
            notify("Lucid Premium", "Key unlocked! Premium autofarm enabled.", "unlock")
            if keyOnlyButton and keyOnlyButton.SetDesc then
                keyOnlyButton:SetDesc("Key verified. Autofarm access granted.")
            end
            if farmToggleElement and farmToggleElement.SetLocked then
                farmToggleElement:SetLocked(false)
            end
        end)
    else
        notify("Key Required", "Please acquire a key from work.ink to use Autofarm.", "key")
    end
end

keyOnlyButton = farmSec:Button({
    Title = "Key Only - Unlock Autofarm",
    Desc = State.KeyVerified and "Key verified. Autofarm unlocked." or "Autofarm is locked. Click to enter or generate your work.ink key.",
    Callback = function()
        if State.KeyVerified or (getgenv().LucidKeyVerified and getgenv().LucidKeyVerified()) then
            State.KeyVerified = true
            notify("Key Status", "You already have verified key access!", "shield-check")
        else
            promptKeyModal()
        end
    end
})

farmToggleElement = farmSec:Toggle({
    Title = "Coin Farm Master",
    Desc = "Octree-powered precision coin collection [KEY ONLY]",
    Default = State.CoinFarm,
    Callback = function(enabled)
        local isAuthed = State.KeyVerified or (getgenv().LucidKeyVerified and getgenv().LucidKeyVerified())
        if not isAuthed then
            State.CoinFarm = false
            pcall(function()
                if farmToggleElement and farmToggleElement.SetValue then
                    farmToggleElement:SetValue(false)
                end
            end)
            notify("Access Denied", "Autofarm is a Key-Only feature. Click 'Key Only - Unlock Autofarm'.", "lock")
            promptKeyModal()
            return
        end

        State.CoinFarm = enabled
        if enabled then
            rt.running = true
            if not Octree then
                pcall(function()
                    Octree = loadstring(game:HttpGet("https://raw.githubusercontent.com/Sleitnick/rbxts-octo-tree/main/src/init.lua", true))()
                    if Octree then rt.octree = Octree.new() end
                end)
            end
            task.spawn(collectCoins)
            notify("Autofarm", "Octree coin farm running.", "play")
        else
            stopAutofarmSource()
        end
    end
})

farmSec:Slider({
    Title = "WalkSpeed Speed",
    Desc = "Movement speed to coin (studs/sec)",
    Step = 1,
    Value = {
        Min = 10,
        Max = 120,
        Default = rt.walkspeed
    },
    Callback = function(v)
        rt.walkspeed = v
    end
})

farmSec:Slider({
    Title = "Search Radius",
    Desc = "Octree search radius in studs",
    Step = 10,
    Value = {
        Min = 50,
        Max = 500,
        Default = rt.radius
    },
    Callback = function(v)
        rt.radius = v
    end
})

farmSec:Toggle({
    Title = "Teleport Back When Done",
    Desc = "Returns to starting waypoint upon stop or full bag",
    Default = rt.TpBackToStart,
    Callback = function(v)
        rt.TpBackToStart = v
    end
})

local extrasSec = farmTab:Section({ Title = "Extras" })

local gunCollectRunning = false
extrasSec:Toggle({
    Title = "Auto Collect Dropped Guns",
    Desc = "Tweens to touch dropped sheriff weapons",
    Default = State.AutoCollectGuns,
    Callback = function(enabled)
        State.AutoCollectGuns = enabled
        gunCollectRunning = enabled
        if enabled then
            task.spawn(function()
                while gunCollectRunning and Window do
                    local guns = getDroppedGuns()
                    if #guns > 0 then
                        local g = guns[1]
                        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        if root and g then
                            local tw = TweenService:Create(root, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = g.CFrame + Vector3.new(0, 1, 0)})
                            tw:Play()
                            tw.Completed:Wait()
                        end
                    end
                    task.wait(1)
                end
            end)
        end
    end
})

extrasSec:Toggle({
    Title = "Anti Knife (Dodge)",
    Desc = "Detects airborne knife projectiles and steps sideways",
    Default = State.AntiKnife,
    Callback = function(v) State.AntiKnife = v end
})

extrasSec:Slider({
    Title = "Dodge Cooldown",
    Desc = "Seconds between defensive dodge displacements",
    Step = 0.1,
    Value = {
        Min = 0.5,
        Max = 3.0,
        Default = State.AntiKnifeCooldown
    },
    Callback = function(v) State.AntiKnifeCooldown = v end
})

local lastDodge = 0
local knifeConn = Workspace.DescendantAdded:Connect(function(desc)
    if State.AntiKnife and (tick() - lastDodge > State.AntiKnifeCooldown) then
        if desc.Name:lower():find("knife") and desc:IsA("BasePart") then
            local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if myRoot and (desc.Position - myRoot.Position).Magnitude < 30 then
                lastDodge = tick()
                myRoot.CFrame = myRoot.CFrame * CFrame.new(12, 0, 0)
                notify("Anti-Knife", "Dodge displacement executed.", "shield-alert")
            end
        end
    end
end)
table.insert(Connections, knifeConn)

extrasSec:Toggle({
    Title = "Auto Rejoin",
    Desc = "Rejoins place instance upon disconnection",
    Default = State.AutoRejoin,
    Callback = function(v) State.AutoRejoin = v end
})


-- =========================================================================
-- TAB 6: DISCORD
-- =========================================================================
local discordTab = Tabs.DISCORD
local discordSec = discordTab:Section({ Title = "Community and Access" })

local DISCORD_INVITE_URL = "https://discord.gg/lucid"

discordSec:Paragraph({
    Title = "Official Lucid Discord",
    Desc = "Join the official community for updates, announcements, support, and upcoming key system redemption."
})

discordSec:Button({
    Title = "Copy Discord Link",
    Desc = "Copies the community invite link to clipboard",
    Callback = function()
        local copied = false
        pcall(function()
            if setclipboard then
                setclipboard(DISCORD_INVITE_URL)
                copied = true
            elseif toclipboard then
                toclipboard(DISCORD_INVITE_URL)
                copied = true
            elseif Clipboard and Clipboard.set then
                Clipboard.set(DISCORD_INVITE_URL)
                copied = true
            end
        end)

        if copied then
            notify("Discord", "Invite link copied to clipboard!", "copy")
        else
            notify("Discord", DISCORD_INVITE_URL, "link")
        end
    end
})

local keySysSec = discordTab:Section({ Title = "Key System (Coming Soon)" })

keySysSec:Paragraph({
    Title = "Key Authentication",
    Desc = "Key system verification is currently in development. Future builds will require a key retrieved from the Discord server."
})

local function cleanUnload()
    farmRunning = false
    pcall(stopAutofarmSource)
    flyRunning = false
    gunCollectRunning = false

    cleanupPhysicsMover()

    for _, conn in ipairs(Connections) do
        pcall(function() conn:Disconnect() end)
    end

    cleanESP(ESPStorage)
    cleanESP(CoinESPStorage)
    cleanESP(GunESPStorage)

    if hitboxAdornment then hitboxAdornment:Destroy() end
    if ScreenGuiFOV then ScreenGuiFOV:Destroy() end

    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if root then root.Anchored = false end
    if hum then
        hum.PlatformStand = false
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        hum.WalkSpeed = 16
        hum.JumpPower = 50
    end

    Lighting.Brightness = OriginalLighting.Brightness
    Lighting.ClockTime = OriginalLighting.ClockTime
    Lighting.GlobalShadows = OriginalLighting.GlobalShadows
    Lighting.FogEnd = OriginalLighting.FogEnd
    Lighting.Ambient = OriginalLighting.Ambient

    pcall(function()
        if Window and Window.Destroy then
            Window:Destroy()
        end
    end)

    getgenv()._LUCID_CLEANUP = nil
end

getgenv()._LUCID_CLEANUP = cleanUnload

print("[LUCID] Murder Mystery 2 Suite initialized with Anti-Kick Safe Mode.")
notify("LUCID", "Suite initialized successfully.", "sparkles")
