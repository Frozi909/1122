-- =========================================================
-- Universal: ESP + Fly (Speed Slider) + NoClip + Fling
-- =========================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local Config = {
    ESP = false,
    Fly = false,
    NoClip = false,
    FlingMode = false,
    FlySpeed = 80,
    FlySmoothness = 10,
    ESPDistance = 1000,
}

local FlyAnimId  = "rbxassetid://619543231"
local IdleAnimId = "rbxassetid://616006778"
local MenuIconId = "rbxassetid://104582539983683"

local ESPColor = Color3.fromRGB(160, 32, 240)

local espObjects = {}
local flyConn, antiGrav
local flyTrack, idleTrack
local animState = "idle"
local currentVelocity = Vector3.zero
local zoneMoveZ = 0
local zoneMoveX = 0
local zoneContainer = nil
local noclipBtnRef = nil

-- Переменные флинга
local flingConn = nil
local flingSpin = nil
local selectedTarget = nil
local savedPosition = nil 
local savedRotation = nil
local hasFlinged = false 
local flingReturnTask = nil

-- ===== ESP =====
local function clearESP()
    for _, obj in pairs(espObjects) do if obj and obj.Parent then obj:Destroy() end end
    espObjects = {}
end

local function updateESP()
    if not Config.ESP then return end
    local lpChar = LocalPlayer.Character
    local lpRoot = lpChar and lpChar:FindFirstChild("HumanoidRootPart")
    if not lpRoot then return end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local char = plr.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChild("Humanoid")
            
            if char and root and hum and hum.Health > 0 then
                local inRange = (root.Position - lpRoot.Position).Magnitude <= Config.ESPDistance
                if inRange then
                    if not espObjects[plr] or not espObjects[plr].Parent then
                        local hl = Instance.new("Highlight")
                        hl.Name = "Universal_ESP"
                        hl.Adornee = char
                        hl.FillColor = ESPColor
                        hl.FillTransparency = 0.55
                        hl.OutlineColor = ESPColor
                        hl.OutlineTransparency = 0
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.Parent = char
                        espObjects[plr] = hl
                    end
                elseif espObjects[plr] then
                    espObjects[plr]:Destroy()
                    espObjects[plr] = nil
                end
            elseif espObjects[plr] then
                espObjects[plr]:Destroy()
                espObjects[plr] = nil
            end
        end
    end
end

-- ===== FLY (Без регдола) =====
local function loadAnim(animator, id, priority)
    local ok, track = pcall(function()
        local anim = Instance.new("Animation")
        anim.AnimationId = id
        return animator:LoadAnimation(anim)
    end)
    if ok and track then
        track.Looped = true
        track.Priority = priority
        return track
    end
    return nil
end

local function setAnimState(state)
    if animState == state then return end
    animState = state
    if state == "fly" then
        if idleTrack and idleTrack.IsPlaying then idleTrack:Stop(0.2) end
        if flyTrack and not flyTrack.IsPlaying then flyTrack:Play(0.2) end
    else
        if flyTrack and flyTrack.IsPlaying then flyTrack:Stop(0.2) end
        if idleTrack and not idleTrack.IsPlaying then idleTrack:Play(0.2) end
    end
end

local function startFly()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChild("Humanoid")
    if not hrp or not hum then return end

    -- ОТКЛЮЧАЕМ РЕГДОЛ
    hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
    hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
    hum:ChangeState(Enum.HumanoidStateType.Running)
    
    -- НЕ ВКЛЮЧАЕМ PlatformStand (из-за него бывает регдол)
    -- hum.PlatformStand = true 

    hrp.AssemblyLinearVelocity = Vector3.zero

    antiGrav = Instance.new("BodyForce")
    antiGrav.Force = Vector3.new(0, workspace.Gravity * hrp.AssemblyMass, 0)
    antiGrav.Parent = hrp

    currentVelocity = Vector3.zero
    zoneMoveZ = 0
    zoneMoveX = 0

    flyTrack, idleTrack = nil, nil
    local animator = hum:FindFirstChildOfClass("Animator")
    if animator then
        flyTrack  = loadAnim(animator, FlyAnimId,  Enum.AnimationPriority.Action4)
        idleTrack = loadAnim(animator, IdleAnimId, Enum.AnimationPriority.Action4)
    end
    animState = "idle"
    if idleTrack then idleTrack:Play(0.2) end

    flyConn = RunService.RenderStepped:Connect(function(dt)
        if not Config.Fly or not antiGrav then return end
        local c = LocalPlayer.Character
        if not c then return end
        local root = c:FindFirstChild("HumanoidRootPart")
        if not root then return end

        root.AssemblyLinearVelocity = Vector3.zero
        antiGrav.Force = Vector3.new(0, workspace.Gravity * root.AssemblyMass, 0)

        local cam = workspace.CurrentCamera
        local targetVel = Vector3.zero

        if zoneMoveZ ~= 0 or zoneMoveX ~= 0 then
            local look = cam.CFrame.LookVector
            local right = cam.CFrame.RightVector
            local dir = look * zoneMoveZ + right * zoneMoveX
            if dir.Magnitude > 0.01 then
                targetVel = dir.Unit * Config.FlySpeed
            end
        end

        if targetVel.Magnitude > 0.1 then setAnimState("fly") else setAnimState("idle") end

        currentVelocity = currentVelocity:Lerp(targetVel, math.clamp(Config.FlySmoothness * dt, 0, 1))
        root.CFrame = root.CFrame + (currentVelocity * dt)
    end)
end

local function stopFly()
    if flyConn then flyConn:Disconnect() flyConn = nil end
    if antiGrav then antiGrav:Destroy() antiGrav = nil end
    if flyTrack and flyTrack.IsPlaying then flyTrack:Stop(0.3) end
    if idleTrack and idleTrack.IsPlaying then idleTrack:Stop(0.3) end
    flyTrack, idleTrack = nil, nil
    currentVelocity = Vector3.zero
    animState = "none"
    zoneMoveZ = 0
    zoneMoveX = 0
    local char = LocalPlayer.Character
    if char then
        local hum = char:FindFirstChild("Humanoid")
        if hum then 
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            hum.WalkSpeed = 16
        end
    end
end

-- ===== FLING =====
local function returnToSavedPosition()
    if savedPosition then
        local char = LocalPlayer.Character
        if char then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp then
                hrp.AssemblyAngularVelocity = Vector3.zero
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = CFrame.new(savedPosition, savedPosition + (savedRotation or Vector3.new(0,0,-1)))
            end
        end
    end
end

local function startFling()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    savedPosition = hrp.Position
    savedRotation = hrp.CFrame.LookVector

    if flingSpin then flingSpin:Destroy() end
    flingSpin = Instance.new("BodyAngularVelocity")
    flingSpin.AngularVelocity = Vector3.new(999999, 999999, 999999)
    flingSpin.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    flingSpin.Parent = hrp

    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            part.CanCollide = false
        end
    end

    if flingConn then flingConn:Disconnect() end
    flingConn = hrp.Touched:Connect(function(hit)
        if not Config.FlingMode or hasFlinged then return end
        local plr = Players:GetPlayerFromCharacter(hit.Parent)
        if plr and plr == selectedTarget then
            local eRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if eRoot then
                eRoot.AssemblyLinearVelocity = Vector3.new(0, 1000, 0)
                local eSpin = Instance.new("BodyAngularVelocity")
                eSpin.AngularVelocity = Vector3.new(999999, 999999, 999999)
                eSpin.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
                eSpin.Parent = eRoot
                
                task.delay(2, function()
                    if eSpin then eSpin:Destroy() end
                end)

                hasFlinged = true

                flingReturnTask = task.delay(4, function()
                    stopFling()
                    returnToSavedPosition()
                end)
            end
        end
    end)
end

local function stopFling()
    if flingConn then flingConn:Disconnect() flingConn = nil end
    if flingSpin then flingSpin:Destroy() flingSpin = nil end
    if flingReturnTask then task.cancel(flingReturnTask) flingReturnTask = nil end
    hasFlinged = false

    local char = LocalPlayer.Character
    if char then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = true
            end
        end
        local hum = char:FindFirstChild("Humanoid")
        if hum then
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
end

-- ===== СЕНСОРНЫЕ ЗОНЫ =====
local function createMoveZones(parentGui)
    if zoneContainer then zoneContainer:Destroy() end
    zoneContainer = Instance.new("Frame")
    zoneContainer.Name = "ZoneFrame"
    zoneContainer.Size = UDim2.new(0, 220, 0, 220)
    zoneContainer.Position = UDim2.new(0, 20, 1, -250)
    zoneContainer.BackgroundTransparency = 1
    zoneContainer.Visible = false
    zoneContainer.ZIndex = 5
    zoneContainer.Parent = parentGui

    local function setupBtn(btn, z, x)
        btn.MouseButton1Down:Connect(function() if z then zoneMoveZ = z end if x then zoneMoveX = x end end)
        btn.MouseButton1Up:Connect(function() if z then zoneMoveZ = 0 end if x then zoneMoveX = 0 end end)
        btn.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch then if z then zoneMoveZ = z end if x then zoneMoveX = x end end end)
        btn.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch then if z then zoneMoveZ = 0 end if x then zoneMoveX = 0 end end end)
    end

    local upBtn = Instance.new("TextButton")
    upBtn.Size = UDim2.new(1, 0, 0.45, 0); upBtn.Position = UDim2.new(0, 0, 0, 0)
    upBtn.BackgroundTransparency = 0.8; upBtn.BackgroundColor3 = Color3.fromRGB(40, 140, 80)
    upBtn.Parent = zoneContainer; setupBtn(upBtn, 1, nil)

    local downBtn = Instance.new("TextButton")
    downBtn.Size = UDim2.new(1, 0, 0.45, 0); downBtn.Position = UDim2.new(0, 0, 0.55, 0)
    downBtn.BackgroundTransparency = 0.8; downBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
    downBtn.Parent = zoneContainer; setupBtn(downBtn, -1, nil)

    local leftBtn = Instance.new("TextButton")
    leftBtn.Size = UDim2.new(0.45, 0, 0.45, 0); leftBtn.Position = UDim2.new(0, 0, 0.275, 0)
    leftBtn.BackgroundTransparency = 0.8; leftBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 140)
    leftBtn.Parent = zoneContainer; setupBtn(leftBtn, nil, -1)

    local rightBtn = Instance.new("TextButton")
    rightBtn.Size = UDim2.new(0.45, 0, 0.45, 0); rightBtn.Position = UDim2.new(0.55, 0, 0.275, 0)
    rightBtn.BackgroundTransparency = 0.8; rightBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 140)
    rightBtn.Parent = zoneContainer; setupBtn(rightBtn, nil, 1)
end

-- ===== GUI =====
local function createGUI()
    local gui = Instance.new("ScreenGui")
    gui.Name = "Universal_MiniGUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

    local toggle = Instance.new("TextButton")
    toggle.Size = UDim2.new(0, 56, 0, 56)
    toggle.Position = UDim2.new(0, 15, 0.5, -28)
    toggle.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
    toggle.Text = ""
    toggle.AutoButtonColor = false
    toggle.Active = true
    toggle.ZIndex = 2
    toggle.Parent = gui
    Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 16)

    local toggleImg = Instance.new("ImageLabel")
    toggleImg.Size = UDim2.new(1, -6, 1, -6)
    toggleImg.Position = UDim2.new(0, 3, 0, 3)
    toggleImg.BackgroundTransparency = 1
    toggleImg.Image = MenuIconId
    toggleImg.ZIndex = 3
    toggleImg.Parent = toggle
    Instance.new("UICorner", toggleImg).CornerRadius = UDim.new(0, 14)

    local menu = Instance.new("Frame")
    menu.Size = UDim2.new(0, 170, 0, 215)
    menu.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
    menu.Visible = false
    menu.ZIndex = 2
    menu.Parent = gui
    Instance.new("UICorner", menu).CornerRadius = UDim.new(0, 16)

    -- ===== ПОЛЗУНОК СКОРОСТИ (ВЫШЕ, ПОД FLY) =====
    local speedLabel = Instance.new("TextLabel")
    speedLabel.Size = UDim2.new(0, 146, 0, 20); speedLabel.Position = UDim2.new(0, 12, 0, 68)
    speedLabel.BackgroundTransparency = 1
    speedLabel.Text = "Speed: " .. tostring(Config.FlySpeed)
    speedLabel.TextColor3 = Color3.new(1, 1, 1)
    speedLabel.TextXAlignment = Enum.TextXAlignment.Left
    speedLabel.TextSize = 12
    speedLabel.Font = Enum.Font.Gotham
    speedLabel.ZIndex = 3; speedLabel.Parent = menu

    local sliderBg = Instance.new("Frame")
    sliderBg.Size = UDim2.new(0, 146, 0, 10); sliderBg.Position = UDim2.new(0, 12, 0, 90)
    sliderBg.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
    sliderBg.ZIndex = 3; sliderBg.Parent = menu
    Instance.new("UICorner", sliderBg).CornerRadius = UDim.new(0, 5)

    local sliderFill = Instance.new("Frame")
    sliderFill.Size = UDim2.new(0.14, 0, 1, 0)
    sliderFill.BackgroundColor3 = Color3.fromRGB(40, 140, 80)
    sliderFill.ZIndex = 4; sliderFill.Parent = sliderBg
    Instance.new("UICorner", sliderFill).CornerRadius = UDim.new(0, 5)

    local sliderKnob = Instance.new("Frame")
    sliderKnob.Size = UDim2.new(0, 16, 0, 16)
    sliderKnob.Position = UDim2.new(0.14, -8, 0.5, -8)
    sliderKnob.BackgroundColor3 = Color3.new(1, 1, 1)
    sliderKnob.ZIndex = 5; sliderKnob.Parent = sliderBg
    Instance.new("UICorner", sliderKnob).CornerRadius = UDim.new(0, 8)

    -- Логика ползунка
    local draggingSlider = false
    local minSpeed = 10
    local maxSpeed = 500

    local function updateSlider(input)
        local mouseX = input.Position.X
        local sliderPos = sliderBg.AbsolutePosition.X
        local sliderSize = sliderBg.AbsoluteSize.X
        
        local percent = math.clamp((mouseX - sliderPos) / sliderSize, 0, 1)
        local newSpeed = math.floor(minSpeed + (maxSpeed - minSpeed) * percent)
        
        Config.FlySpeed = newSpeed
        speedLabel.Text = "Speed: " .. tostring(newSpeed)
        
        sliderFill.Size = UDim2.new(percent, 0, 1, 0)
        sliderKnob.Position = UDim2.new(percent, -8, 0.5, -8)
    end

    sliderBg.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
            updateSlider(input)
        end
    end)

    sliderBg.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateSlider(input)
        end
    end)

    -- ===== ОСТАЛЬНЫЕ КНОПКИ (СДВИНУТЫ ВНИЗ) =====
    local espBtn = Instance.new("TextButton")
    espBtn.Size = UDim2.new(0, 146, 0, 25); espBtn.Position = UDim2.new(0, 12, 0, 10)
    espBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
    espBtn.Text = "ESP: OFF"; espBtn.TextColor3 = Color3.new(1, 1, 1)
    espBtn.ZIndex = 3; espBtn.Parent = menu
    Instance.new("UICorner", espBtn).CornerRadius = UDim.new(0, 8)

    local flyBtn = Instance.new("TextButton")
    flyBtn.Size = UDim2.new(0, 146, 0, 25); flyBtn.Position = UDim2.new(0, 12, 0, 40)
    flyBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
    flyBtn.Text = "Fly: OFF"; flyBtn.TextColor3 = Color3.new(1, 1, 1)
    flyBtn.ZIndex = 3; flyBtn.Parent = menu
    Instance.new("UICorner", flyBtn).CornerRadius = UDim.new(0, 8)

    local noclipBtn = Instance.new("TextButton")
    noclipBtn.Size = UDim2.new(0, 146, 0, 25); noclipBtn.Position = UDim2.new(0, 12, 0, 105)
    noclipBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
    noclipBtn.Text = "NoClip: OFF"; noclipBtn.TextColor3 = Color3.new(1, 1, 1)
    noclipBtn.ZIndex = 3; noclipBtn.Parent = menu
    Instance.new("UICorner", noclipBtn).CornerRadius = UDim.new(0, 8)
    noclipBtnRef = noclipBtn

    local flingBtn = Instance.new("TextButton")
    flingBtn.Size = UDim2.new(0, 146, 0, 25); flingBtn.Position = UDim2.new(0, 12, 0, 140)
    flingBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
    flingBtn.Text = "Fling: OFF"; flingBtn.TextColor3 = Color3.new(1, 1, 1)
    flingBtn.ZIndex = 3; flingBtn.Parent = menu
    Instance.new("UICorner", flingBtn).CornerRadius = UDim.new(0, 8)

    -- Список игроков (сдвинут еще ниже)
    local playerListFrame = Instance.new("Frame")
    playerListFrame.Name = "PlayerList"
    playerListFrame.Size = UDim2.new(1, 0, 0, 40)
    playerListFrame.Position = UDim2.new(0, 0, 0, 170)
    playerListFrame.BackgroundTransparency = 1
    playerListFrame.ZIndex = 4
    playerListFrame.Parent = menu

    local playerScroll = Instance.new("ScrollingFrame")
    playerScroll.Size = UDim2.new(1, 0, 1, 0)
    playerScroll.BackgroundTransparency = 1
    playerScroll.ScrollBarThickness = 2
    playerScroll.ScrollingDirection = Enum.ScrollingDirection.X
    playerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    playerScroll.ZIndex = 4
    playerScroll.Parent = playerListFrame

    local playerLayout = Instance.new("UIListLayout")
    playerLayout.FillDirection = Enum.FillDirection.Horizontal
    playerLayout.Padding = UDim.new(0, 4)
    playerLayout.Parent = playerScroll

    local function updatePlayerList()
        for _, child in ipairs(playerScroll:GetChildren()) do
            if child:IsA("TextButton") then child:Destroy() end
        end

        local count = 0
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                count += 1
                local btn = Instance.new("TextButton")
                btn.Size = UDim2.new(0, 70, 0, 25)
                btn.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
                btn.Text = plr.Name
                btn.TextColor3 = Color3.new(1, 1, 1)
                btn.TextScaled = true
                btn.Active = true
                btn.ZIndex = 5
                btn.Parent = playerScroll
                Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
                
                btn.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        for _, other in ipairs(playerScroll:GetChildren()) do
                            if other:IsA("TextButton") then
                                other.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
                            end
                        end
                        btn.BackgroundColor3 = Color3.fromRGB(200, 100, 50)
                        selectedTarget = plr
                    end
                end)
            end
        end
        playerScroll.CanvasSize = UDim2.new(0, (count * 74), 0, 0)
    end

    task.spawn(function()
        while task.wait(2) do
            if menu.Visible then
                updatePlayerList()
            end
        end
    end)

    -- Открытие меню
    local open = false
    local function setOpen(s)
        open = s
        menu.Visible = open
        if open then
            updatePlayerList()
            local p = toggle.Position
            menu.Position = UDim2.new(p.X.Scale, p.X.Offset + 64, p.Y.Scale, p.Y.Offset - 26)
        end
    end

    -- Перетаскивание
    local dragging = false
    local dragStart, startPos
    local clickStart = 0

    toggle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = toggle.Position
            clickStart = tick()
        end
    end)

    toggle.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            if tick() - clickStart < 0.2 and (input.Position - dragStart).Magnitude < 10 then
                setOpen(not open)
            end
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            toggle.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            if open then
                menu.Position = UDim2.new(toggle.Position.X.Scale, toggle.Position.X.Offset + 64, toggle.Position.Y.Scale, toggle.Position.Y.Offset - 26)
            end
        end
    end)

    espBtn.MouseButton1Click:Connect(function()
        Config.ESP = not Config.ESP
        espBtn.Text = "ESP: " .. (Config.ESP and "ON" or "OFF")
        espBtn.BackgroundColor3 = Config.ESP and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(50, 50, 65)
        if not Config.ESP then clearESP() end
    end)

    flyBtn.MouseButton1Click:Connect(function()
        Config.Fly = not Config.Fly
        flyBtn.Text = "Fly: " .. (Config.Fly and "ON" or "OFF")
        flyBtn.BackgroundColor3 = Config.Fly and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(50, 50, 65)
        if Config.Fly then startFly(); if zoneContainer then zoneContainer.Visible = true end
        else stopFly(); if zoneContainer then zoneContainer.Visible = false end end
    end)

    noclipBtn.MouseButton1Click:Connect(function()
        Config.NoClip = not Config.NoClip
        noclipBtn.Text = "NoClip: " .. (Config.NoClip and "ON" or "OFF")
        noclipBtn.BackgroundColor3 = Config.NoClip and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(50, 50, 65)
    end)

    flingBtn.MouseButton1Click:Connect(function()
        if not selectedTarget then
            flingBtn.Text = "Select Target!"
            task.wait(1)
            flingBtn.Text = "Fling: OFF"
            return
        end

        Config.FlingMode = not Config.FlingMode
        flingBtn.Text = "Fling: " .. (Config.FlingMode and "ON" or "OFF")
        flingBtn.BackgroundColor3 = Config.FlingMode and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(50, 50, 65)
        
        if Config.FlingMode then
            startFling()
        else
            stopFling()
            returnToSavedPosition()
        end
    end)

    createMoveZones(gui)
end

createGUI()

RunService.Stepped:Connect(function()
    if Config.ESP then updateESP() end
    
    if Config.NoClip then
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end
    end
end)

LocalPlayer.CharacterAdded:Connect(function()
    clearESP()
    
    Config.NoClip = false
    if noclipBtnRef then
        noclipBtnRef.Text = "NoClip: OFF"
        noclipBtnRef.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
    end
    
    if Config.Fly then
        stopFly()
        task.wait(0.5)
        if Config.Fly then startFly() end
    end
    
    if Config.FlingMode then
        stopFling()
    end
end)