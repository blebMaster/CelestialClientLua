--[[
    CelestialVisuals  -  визуальные функции на CelestialLib (LocalScript / executor)

    Функции (раздел Visuals):
      1. Ночь               время суток на клиенте: плавно / резко / мерцание
      2. Target ESP         "призраки" или круг вокруг игрока под курсором (модуль TargetESP)
      3. FOV                свой угол обзора, плавность, расширение при беге
      4. Цветокоррекция     насыщенность, контраст, яркость, оттенок, bloom
      5. Туман              дальность и цвет тумана
      6. Цвет мира          цвет окружающего света (Ambient / OutdoorAmbient)
      7. Прыжковые круги    расширяющееся кольцо под ногами при прыжке
      8. Следы              световой шлейф за персонажем
      9. Нимб / Шляпа       кольцо или "китайская шляпа" над головой

    Всё только косметика на стороне клиента: ничего не показывается сквозь стены и не даёт
    преимущества в игре. Другие игроки эти эффекты не видят.

    Кроме того: раздел Configs (сохранение / загрузка конфигов в папку CelestialVisuals) и раздел Themes.
    Файлы конфигов работают только там, где есть writefile / readfile / listfiles (executor).
]]

-- 1) Подключение библиотек (CelestialLib и TargetESP лежат рядом с этим скриптом как ModuleScript)
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/blebMaster/CelestialClientLua/refs/heads/main/CelestialLibrary"))()
local TargetESP = loadstring(game:HttpGet("https://raw.githubusercontent.com/blebMaster/CelestialClientLua/refs/heads/main/TargetESP.lua"))()

-- Для executor вместо двух строк выше:
--   local Library = loadstring(readfile("CelestialLib.lua"))()
--   local TargetESP = loadstring(readfile("TargetESP.lua"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer

-- 2) Окно
local Window = Library:CreateWindow({
    Name = "Celestial",
    ToggleKey = Enum.KeyCode.Z,
    Strings = {
        Search = "Поиск функции...",
        Enabled = "Включено",
        Disabled = "Выключено",
        NoResults = "Ничего не найдено",
        NoSettings = "Нет настроек",
        Exit = "Выйти",
        BindNone = "НЕТ",
        Themes = "Темы",
        ThemeSelected = "Выбрана",
        ThemeApply = "Нажмите, чтобы применить",
    },
    Logo = "rbxassetid://132565077273663",
})

local Visuals = Window:AddSection({ Name = "Visuals",Category = "Main" })
Window:AddDivider()
local Configs = Window:AddSection({ Name = "Configs", NoConfig = true }) -- кнопки конфигов сами в конфиг не попадают

-- 3) Общие помощники ------------------------------------------------------------------------------------

-- что нужно выключить при закрытии окна (кнопка "Выйти"): время, FOV, туман и т.д. возвращаются как были
local cleanups = {}
local function onCleanup(fn)
    cleanups[#cleanups + 1] = fn
end

local function charParts()
    local char = LocalPlayer.Character
    if not char then
        return nil
    end
    return char, char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
end

-- папка под камерой: то, что в ней лежит, существует только на этом клиенте
local fxFolder
local function getFxFolder()
    if not fxFolder then
        fxFolder = Instance.new("Folder")
        fxFolder.Name = "CelestialVisualFX"
    end
    local cam = Workspace.CurrentCamera
    if cam and fxFolder.Parent ~= cam then
        fxFolder.Parent = cam
    end
    return fxFolder
end
onCleanup(function()
    if fxFolder then
        fxFolder:Destroy()
        fxFolder = nil
    end
end)

local function newBlock(parent, size)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Massless = true
    p.Material = Enum.Material.Neon
    p.Size = size
    p.Parent = parent
    return p
end

-- цвета эффектов: градиент темы окна / радуга / белый (f = 0..1 положение в градиенте, t = время)
local COLOR_MODES = { "Тема", "Радуга", "Белый" }
local function modeColor(mode, f, t)
    if mode == "Радуга" then
        return Color3.fromHSV((t * 0.15 + f * 0.6) % 1, 0.75, 1)
    elseif mode == "Белый" then
        return Color3.new(1, 1, 1)
    end
    local theme = Window.Theme
    return theme.Accent:Lerp(theme.Accent2, f)
end

-- одиночные цвета для тумана и цвета мира
local PRESET_NAMES = { "Тема", "Белый", "Чёрный", "Красный", "Зелёный", "Синий", "Фиолетовый", "Радуга" }
local PRESETS = {
    ["Белый"] = Color3.fromRGB(255, 255, 255),
    ["Чёрный"] = Color3.fromRGB(0, 0, 0),
    ["Красный"] = Color3.fromRGB(220, 50, 50),
    ["Зелёный"] = Color3.fromRGB(70, 200, 90),
    ["Синий"] = Color3.fromRGB(60, 110, 230),
    ["Фиолетовый"] = Color3.fromRGB(150, 80, 220),
}
local function presetColor(name, t)
    if name == "Тема" then
        return Window.Theme.Accent2
    elseif name == "Радуга" then
        return Color3.fromHSV((t * 0.1) % 1, 0.7, 1)
    end
    return PRESETS[name] or Color3.new(1, 1, 1)
end

-- 4) Функции -------------------------------------------------------------------------------------------

-- ===== 1. Ночь =====
do
    local original, loop, restoring
    local modeDD, timeSl, flickerSl

    -- кратчайшая разница между двумя временами суток (часы по кругу 0..24)
    local function wrap(a, b)
        return ((b - a + 12) % 24) - 12
    end

    local function stop()
        if loop then
            loop:Disconnect()
            loop = nil
        end
        restoring = false
    end

    local function step(dt)
        local mode = modeDD:Get()
        if restoring then
            if mode == "Резко" then
                Lighting.ClockTime = original
                stop()
                return
            end
            local diff = wrap(Lighting.ClockTime, original)
            if math.abs(diff) < 0.02 then
                Lighting.ClockTime = original
                stop()
                return
            end
            Lighting.ClockTime = (Lighting.ClockTime + diff * math.min(1, dt * 4)) % 24
            return
        end

        local target = timeSl:Get()
        if mode == "Резко" then
            Lighting.ClockTime = target
        elseif mode == "Мерцание" then
            Lighting.ClockTime = (target + math.sin(os.clock() * flickerSl:Get()) * 1.5) % 24
        else -- Плавно
            local diff = wrap(Lighting.ClockTime, target)
            if math.abs(diff) < 0.01 then
                Lighting.ClockTime = target
            else
                Lighting.ClockTime = (Lighting.ClockTime + diff * math.min(1, dt * 4)) % 24
            end
        end
    end

    local feature = Visuals:AddFunction({
        Name = "Ночь",
        Description = "Night: время суток на клиенте",
        Callback = function(on)
            if on then
                if not loop then
                    original = Lighting.ClockTime
                    loop = RunService.RenderStepped:Connect(step)
                end
                restoring = false
            elseif loop then
                restoring = true -- цикл плавно вернёт прежнее время и сам остановится
            end
        end,
    })
    modeDD = feature:AddDropdown({
        Name = "Режим",
        Options = { "Плавно", "Резко", "Мерцание" },
        Default = "Плавно",
        Callback = function(value)
            flickerSl.Show = (value == "Мерцание") -- настройка видна только в режиме мерцания
        end,
    })
    timeSl = feature:AddSlider({ Name = "Время суток", Min = 0, Max = 24, Default = 0, Increment = 0.5, Suffix = " ч" })
    flickerSl = feature:AddSlider({
        Name = "Скорость мерцания", Min = 1, Max = 10, Default = 4, Increment = 1, Show = false,
    })

    onCleanup(function()
        if loop then
            Lighting.ClockTime = original
            stop()
        end
    end)
end

-- ===== 2. Target ESP =====
do
    local _, esp = TargetESP.Attach(Visuals, {})
    onCleanup(function()
        esp:Destroy()
    end)
end

-- ===== 3. FOV =====
do
    local original, loop, restoring
    local fovSl, smoothTg, speedSl, dynTg, gainSl

    local function stop()
        if loop then
            loop:Disconnect()
            loop = nil
        end
        restoring = false
    end

    local function target()
        local base = fovSl:Get()
        if dynTg:Get() then
            local _, root = charParts()
            if root then
                local v = root.AssemblyLinearVelocity
                local speed = Vector3.new(v.X, 0, v.Z).Magnitude
                base = base + math.clamp(speed / 16, 0, 1.5) * gainSl:Get()
            end
        end
        return base
    end

    local function step(dt)
        local cam = Workspace.CurrentCamera
        if not cam then
            return
        end
        local goal = restoring and original or target()
        local cur = cam.FieldOfView
        if smoothTg:Get() or restoring then
            cur = cur + (goal - cur) * math.min(1, dt * speedSl:Get())
        else
            cur = goal
        end
        if restoring and math.abs(cur - original) < 0.05 then
            cam.FieldOfView = original
            stop()
            return
        end
        cam.FieldOfView = cur
    end

    local feature = Visuals:AddFunction({
        Name = "FOV",
        Description = "Свой угол обзора камеры",
        Callback = function(on)
            if on then
                if not loop then
                    local cam = Workspace.CurrentCamera
                    original = cam and cam.FieldOfView or 70
                    loop = RunService.RenderStepped:Connect(step)
                end
                restoring = false
            elseif loop then
                restoring = true
            end
        end,
    })
    fovSl = feature:AddSlider({ Name = "Угол обзора", Min = 30, Max = 120, Default = 90, Increment = 1 })
    smoothTg = feature:AddToggle({
        Name = "Плавно", Default = true,
        Callback = function(value)
            speedSl.Show = value
        end,
    })
    speedSl = feature:AddSlider({ Name = "Скорость перехода", Min = 1, Max = 20, Default = 6, Increment = 1 })
    dynTg = feature:AddToggle({
        Name = "Расширение при беге", Default = false,
        Callback = function(value)
            gainSl.Show = value
        end,
    })
    gainSl = feature:AddSlider({ Name = "Прирост FOV", Min = 0, Max = 30, Default = 12, Increment = 1, Show = false })

    onCleanup(function()
        if loop then
            local cam = Workspace.CurrentCamera
            if cam then
                cam.FieldOfView = original
            end
            stop()
        end
    end)
end

-- ===== 4. Цветокоррекция =====
do
    local cc, bloom
    local satSl, conSl, briSl, tintDD, bloomTg, bloomSl
    local TINTS = {
        ["Красный"] = Color3.fromRGB(255, 175, 175),
        ["Зелёный"] = Color3.fromRGB(180, 255, 190),
        ["Синий"] = Color3.fromRGB(175, 205, 255),
        ["Фиолетовый"] = Color3.fromRGB(220, 185, 255),
        ["Оранжевый"] = Color3.fromRGB(255, 215, 170),
    }

    local function tint()
        local name = tintDD:Get()
        if name == "Тема" then
            return Window.Theme.Accent2:Lerp(Color3.new(1, 1, 1), 0.7)
        end
        return TINTS[name] or Color3.new(1, 1, 1)
    end

    local function apply()
        if not cc then
            return
        end
        cc.Saturation = satSl:Get()
        cc.Contrast = conSl:Get()
        cc.Brightness = briSl:Get()
        cc.TintColor = tint()
        bloom.Enabled = bloomTg:Get()
        bloom.Intensity = bloomSl:Get()
    end

    local function destroy()
        if cc then
            cc:Destroy()
            cc = nil
        end
        if bloom then
            bloom:Destroy()
            bloom = nil
        end
    end

    local feature = Visuals:AddFunction({
        Name = "Цветокоррекция",
        Description = "Насыщенность, контраст, оттенок, bloom",
        Callback = function(on)
            if on then
                if not cc then
                    cc = Instance.new("ColorCorrectionEffect")
                    cc.Name = "CelestialColor"
                    cc.Parent = Lighting
                    bloom = Instance.new("BloomEffect")
                    bloom.Name = "CelestialBloom"
                    bloom.Size = 24
                    bloom.Threshold = 1
                    bloom.Parent = Lighting
                end
                apply()
            else
                destroy()
            end
        end,
    })
    satSl = feature:AddSlider({
        Name = "Насыщенность", Min = -1, Max = 1.5, Default = 0.25, Increment = 0.05, Callback = apply,
    })
    conSl = feature:AddSlider({ Name = "Контраст", Min = -1, Max = 1, Default = 0.1, Increment = 0.05, Callback = apply })
    briSl = feature:AddSlider({
        Name = "Яркость", Min = -0.5, Max = 0.5, Default = 0, Increment = 0.05, Callback = apply,
    })
    tintDD = feature:AddDropdown({
        Name = "Оттенок",
        Options = { "Нет", "Тема", "Красный", "Зелёный", "Синий", "Фиолетовый", "Оранжевый" },
        Default = "Нет",
        Callback = apply,
    })
    bloomTg = feature:AddToggle({
        Name = "Свечение (bloom)", Default = true,
        Callback = function(value)
            bloomSl.Show = value
            apply()
        end,
    })
    bloomSl = feature:AddSlider({
        Name = "Сила свечения", Min = 0, Max = 3, Default = 0.6, Increment = 0.1, Callback = apply,
    })

    Window:OnThemeChanged(apply) -- оттенок "Тема" следует за темой окна
    onCleanup(destroy)
end

-- ===== 5. Туман =====
do
    local original, loop
    local startSl, endSl, colorDD

    local function step()
        local s = startSl:Get()
        Lighting.FogStart = s
        Lighting.FogEnd = math.max(endSl:Get(), s + 10)
        Lighting.FogColor = presetColor(colorDD:Get(), os.clock())
    end

    local function restore()
        if loop then
            loop:Disconnect()
            loop = nil
            Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = original[1], original[2], original[3]
        end
    end

    local feature = Visuals:AddFunction({
        Name = "Туман",
        Description = "Fog: дальность и цвет тумана",
        Callback = function(on)
            if on then
                if not loop then
                    original = { Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor }
                    loop = RunService.RenderStepped:Connect(step)
                end
            else
                restore()
            end
        end,
    })
    startSl = feature:AddSlider({ Name = "Начало", Min = 0, Max = 1000, Default = 20, Increment = 5, Suffix = " st" })
    endSl = feature:AddSlider({ Name = "Конец", Min = 50, Max = 3000, Default = 250, Increment = 10, Suffix = " st" })
    colorDD = feature:AddDropdown({ Name = "Цвет", Options = PRESET_NAMES, Default = "Тема" })

    onCleanup(restore)
end

-- ===== 6. Цвет мира =====
do
    local original, loop
    local colorDD, strengthSl

    local function step()
        local c = presetColor(colorDD:Get(), os.clock())
        c = c:Lerp(Color3.new(0, 0, 0), 1 - strengthSl:Get())
        Lighting.Ambient = c
        Lighting.OutdoorAmbient = c
    end

    local function restore()
        if loop then
            loop:Disconnect()
            loop = nil
            Lighting.Ambient, Lighting.OutdoorAmbient = original[1], original[2]
        end
    end

    local feature = Visuals:AddFunction({
        Name = "Цвет мира",
        Description = "World Color: цвет окружающего света",
        Callback = function(on)
            if on then
                if not loop then
                    original = { Lighting.Ambient, Lighting.OutdoorAmbient }
                    loop = RunService.RenderStepped:Connect(step)
                end
            else
                restore()
            end
        end,
    })
    colorDD = feature:AddDropdown({ Name = "Цвет", Options = PRESET_NAMES, Default = "Тема" })
    strengthSl = feature:AddSlider({ Name = "Интенсивность", Min = 0.2, Max = 1, Default = 0.6, Increment = 0.05 })

    onCleanup(restore)
end

-- ===== 7. Прыжковые круги =====
do
    local rings = {}
    local loop, container
    local conns = {}
    local radiusSl, durSl, thickSl, colorDD
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local SEGMENTS = 32

    local function updateRing(ring)
        local t = math.clamp(ring.Age / ring.Duration, 0, 1)
        local e = 1 - (1 - t) ^ 3 -- быстро расширяется и замедляется
        local R = 0.8 + (ring.R1 - 0.8) * e
        local chord = 2 * R * math.sin(math.pi / SEGMENTS)
        local apothem = R * math.cos(math.pi / SEGMENTS)
        local transparency = 0.1 + 0.9 * t ^ 1.5 -- к концу растворяется
        for _, seg in ipairs(ring.Segs) do
            seg.Part.Size = Vector3.new(chord * 1.05, ring.Thick, ring.Thick * 1.5)
            seg.Part.CFrame = CFrame.new(ring.Center + seg.Radial * apothem) * seg.Rot
            seg.Part.Transparency = transparency
        end
    end

    local function spawnRing()
        local char, root = charParts()
        if not char or not root then
            return
        end
        rayParams.FilterDescendantsInstances = { char }
        local hit = Workspace:Raycast(root.Position, Vector3.new(0, -15, 0), rayParams)
        local center = hit and (hit.Position + Vector3.new(0, 0.06, 0)) or (root.Position - Vector3.new(0, 3, 0))

        if not container then
            container = Instance.new("Folder")
            container.Name = "JumpCircles"
            container.Parent = getFxFolder()
        end
        local folder = Instance.new("Folder")
        folder.Parent = container
        local ring = {
            Age = 0, Duration = durSl:Get(), R1 = radiusSl:Get(), Thick = thickSl:Get(),
            Center = center, Folder = folder, Segs = {},
        }
        local now = os.clock()
        for i = 1, SEGMENTS do
            local ang = (i - 0.5) / SEGMENTS * math.pi * 2
            local radial = Vector3.new(math.cos(ang), 0, math.sin(ang))
            local part = newBlock(folder, Vector3.new(0.2, ring.Thick, ring.Thick * 1.5))
            part.Color = modeColor(colorDD:Get(), 0.5 + 0.5 * math.cos(ang), now)
            ring.Segs[i] = { Part = part, Radial = radial, Rot = CFrame.lookAt(Vector3.new(0, 0, 0), radial) }
        end
        rings[#rings + 1] = ring
        updateRing(ring)
    end

    local function step(dt)
        for i = #rings, 1, -1 do
            local ring = rings[i]
            ring.Age = ring.Age + dt
            if ring.Age >= ring.Duration then
                ring.Folder:Destroy()
                table.remove(rings, i)
            else
                updateRing(ring)
            end
        end
    end

    local function hook(char)
        local hum = char:WaitForChild("Humanoid", 5)
        if not hum then
            return
        end
        if conns.state then
            conns.state:Disconnect()
        end
        conns.state = hum.StateChanged:Connect(function(_, new)
            if new == Enum.HumanoidStateType.Jumping then
                spawnRing()
            end
        end)
    end

    local function disable()
        if loop then
            loop:Disconnect()
            loop = nil
        end
        for key, conn in pairs(conns) do
            conn:Disconnect()
            conns[key] = nil
        end
        for i = #rings, 1, -1 do
            rings[i].Folder:Destroy()
            rings[i] = nil
        end
        if container then
            container:Destroy()
            container = nil
        end
    end

    local feature = Visuals:AddFunction({
        Name = "Прыжковые круги",
        Description = "Jump Circles: кольцо под ногами при прыжке",
        Callback = function(on)
            if on then
                if not loop then
                    loop = RunService.RenderStepped:Connect(step)
                    conns.added = LocalPlayer.CharacterAdded:Connect(function(char)
                        task.spawn(hook, char)
                    end)
                    if LocalPlayer.Character then
                        task.spawn(hook, LocalPlayer.Character)
                    end
                end
            else
                disable()
            end
        end,
    })
    radiusSl = feature:AddSlider({ Name = "Радиус", Min = 3, Max = 15, Default = 7, Increment = 0.5, Suffix = " st" })
    durSl = feature:AddSlider({ Name = "Длительность", Min = 0.3, Max = 2, Default = 0.8, Increment = 0.1, Suffix = " с" })
    thickSl = feature:AddSlider({ Name = "Толщина", Min = 0.05, Max = 0.5, Default = 0.15, Increment = 0.05 })
    colorDD = feature:AddDropdown({ Name = "Цвет", Options = COLOR_MODES, Default = "Тема" })

    onCleanup(disable)
end

-- ===== 8. Следы =====
do
    local trail, a0, a1, loop, charConn
    local lifeSl, heightSl, alphaSl, colorDD
    local acc = 0

    local function trailColor()
        local mode = colorDD:Get()
        if mode == "Радуга" then
            local t = os.clock() * 0.15
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromHSV(t % 1, 0.75, 1)),
                ColorSequenceKeypoint.new(0.5, Color3.fromHSV((t + 0.2) % 1, 0.75, 1)),
                ColorSequenceKeypoint.new(1, Color3.fromHSV((t + 0.4) % 1, 0.75, 1)),
            })
        elseif mode == "Белый" then
            return ColorSequence.new(Color3.new(1, 1, 1))
        end
        return ColorSequence.new(Window.Theme.Accent, Window.Theme.Accent2)
    end

    local function apply()
        if not trail then
            return
        end
        local h = heightSl:Get()
        a0.Position = Vector3.new(0, h * 0.5, 0)
        a1.Position = Vector3.new(0, -h * 0.5, 0)
        trail.Lifetime = lifeSl:Get()
        trail.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, alphaSl:Get()),
            NumberSequenceKeypoint.new(1, 1),
        })
        trail.Color = trailColor()
    end

    local function destroy()
        for _, inst in ipairs({ trail, a0, a1 }) do
            inst:Destroy()
        end
        trail, a0, a1 = nil, nil, nil
    end

    local function build(char)
        if trail then
            destroy()
        end
        local root = char:WaitForChild("HumanoidRootPart", 5)
        if not root then
            return
        end
        a0 = Instance.new("Attachment")
        a0.Name = "CelestialTrailA0"
        a0.Parent = root
        a1 = Instance.new("Attachment")
        a1.Name = "CelestialTrailA1"
        a1.Parent = root
        trail = Instance.new("Trail")
        trail.Name = "CelestialTrail"
        trail.Attachment0 = a0
        trail.Attachment1 = a1
        trail.FaceCamera = true
        trail.LightEmission = 1
        trail.LightInfluence = 0
        trail.MinLength = 0.05
        trail.Parent = root
        apply()
    end

    local function disable()
        if loop then
            loop:Disconnect()
            loop = nil
        end
        if charConn then
            charConn:Disconnect()
            charConn = nil
        end
        if trail then
            destroy()
        end
    end

    local feature = Visuals:AddFunction({
        Name = "Следы",
        Description = "Trails: световой шлейф за персонажем",
        Callback = function(on)
            if on then
                if not loop then
                    loop = RunService.RenderStepped:Connect(function(dt)
                        if trail and colorDD:Get() == "Радуга" then
                            acc = acc + dt
                            if acc > 0.1 then
                                acc = 0
                                trail.Color = trailColor()
                            end
                        end
                    end)
                    charConn = LocalPlayer.CharacterAdded:Connect(function(char)
                        task.spawn(build, char)
                    end)
                    if LocalPlayer.Character then
                        task.spawn(build, LocalPlayer.Character)
                    end
                end
            else
                disable()
            end
        end,
    })
    lifeSl = feature:AddSlider({
        Name = "Длина", Min = 0.2, Max = 3, Default = 0.8, Increment = 0.1, Suffix = " с", Callback = apply,
    })
    heightSl = feature:AddSlider({ Name = "Высота ленты", Min = 0.5, Max = 6, Default = 3, Increment = 0.5, Callback = apply })
    alphaSl = feature:AddSlider({
        Name = "Прозрачность", Min = 0, Max = 0.9, Default = 0.2, Increment = 0.05, Callback = apply,
    })
    colorDD = feature:AddDropdown({ Name = "Цвет", Options = COLOR_MODES, Default = "Тема", Callback = apply })

    Window:OnThemeChanged(apply)
    onCleanup(disable)
end

-- ===== 9. Нимб / Шляпа =====
do
    local model, parts, loop
    local dirty, angle, colorTimer = false, 0, 0
    local styleDD, radiusSl, heightSl, speedSl, colorDD
    parts = {}

    local function clear()
        if model then
            model:Destroy()
            model = nil
        end
        parts = {}
    end

    local function addRing(radius, y, f)
        local n = math.clamp(math.floor(radius * 14 + 0.5), 12, 48)
        local chord = 2 * radius * math.sin(math.pi / n)
        local apothem = radius * math.cos(math.pi / n)
        for i = 1, n do
            local ang = (i - 0.5) / n * math.pi * 2
            local radial = Vector3.new(math.cos(ang), 0, math.sin(ang))
            local part = newBlock(model, Vector3.new(chord * 1.06, 0.07, 0.12))
            part.CFrame = CFrame.new(radial * apothem + Vector3.new(0, y, 0)) * CFrame.lookAt(Vector3.new(0, 0, 0), radial)
            parts[#parts + 1] = { Part = part, F = f, Ang = ang }
        end
    end

    local function applyColors()
        local hat = styleDD:Get() == "Шляпа"
        local mode = colorDD:Get()
        local now = os.clock()
        for _, p in ipairs(parts) do
            local f = hat and p.F or (0.5 + 0.5 * math.cos(p.Ang))
            p.Part.Color = modeColor(mode, f, now)
        end
    end

    local function build()
        clear()
        model = Instance.new("Model")
        model.Name = "Halo"
        local R = radiusSl:Get()
        if styleDD:Get() == "Шляпа" then
            -- "китайская шляпа": кольца всё меньшего радиуса одно над другим образуют конус
            local layers = 8
            local H = R * 0.55
            for i = 0, layers - 1 do
                local f = i / layers
                addRing(math.max(0.15, R * (1 - f)), H * f, f)
            end
        else
            addRing(R, 0, 0)
        end
        model.WorldPivot = CFrame.new(0, 0, 0)
        model.Parent = getFxFolder()
        applyColors()
    end

    local function step(dt)
        if dirty then
            dirty = false
            build() -- перестройка не чаще раза за кадр, даже если двигать слайдер
        end
        if not model then
            return
        end
        local char = LocalPlayer.Character
        local head = char and char:FindFirstChild("Head")
        if not head then
            return
        end
        angle = angle + dt * speedSl:Get()
        local pos = head.Position + Vector3.new(0, head.Size.Y * 0.5 + heightSl:Get(), 0)
        model:PivotTo(CFrame.new(pos) * CFrame.Angles(0, angle, 0))
        if colorDD:Get() == "Радуга" then
            colorTimer = colorTimer + dt
            if colorTimer > 0.1 then
                colorTimer = 0
                applyColors()
            end
        end
    end

    local function disable()
        if loop then
            loop:Disconnect()
            loop = nil
        end
        clear()
    end

    local function markDirty()
        dirty = true
    end

    local feature = Visuals:AddFunction({
        Name = "Нимб / Шляпа",
        Description = "Halo / China Hat над головой",
        Callback = function(on)
            if on then
                if not loop then
                    build()
                    loop = RunService.RenderStepped:Connect(step)
                end
            else
                disable()
            end
        end,
    })
    styleDD = feature:AddDropdown({
        Name = "Вид", Options = { "Нимб", "Шляпа" }, Default = "Нимб",
        Callback = function()
            if loop then
                markDirty()
            end
        end,
    })
    radiusSl = feature:AddSlider({
        Name = "Радиус", Min = 0.5, Max = 3.5, Default = 1.2, Increment = 0.1,
        Callback = function()
            if loop then
                markDirty()
            end
        end,
    })
    heightSl = feature:AddSlider({ Name = "Высота над головой", Min = -0.5, Max = 3, Default = 0.6, Increment = 0.1 })
    speedSl = feature:AddSlider({ Name = "Вращение", Min = 0, Max = 6, Default = 1.5, Increment = 0.1 })
    colorDD = feature:AddDropdown({
        Name = "Цвет", Options = COLOR_MODES, Default = "Тема",
        Callback = function()
            if model then
                applyColors()
            end
        end,
    })

    Window:OnThemeChanged(function()
        if model then
            applyColors()
        end
    end)
    onCleanup(disable)
end

-- 5) Конфиги (папка CelestialVisuals) ------------------------------------------------------------------------
local FOLDER = "CelestialVisuals"
local EXT = ".json"
-- отдельный файл автозагрузки: CelestialVisuals/AutoConfigRead.json = { "Enabled": true, "Config": "имя" }
local AUTO_NAME = "AutoConfigRead"
local AUTO_FILE = FOLDER .. "/" .. AUTO_NAME .. EXT

-- файловые функции есть только в executor
local hasFiles = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
    and type(isfolder) == "function" and type(makefolder) == "function" and type(listfiles) == "function"

local ConfigNameInput, ConfigListDropdown, AutoReadFunction, AutoReadDropdown
local saveConfig, loadConfig, listConfigs
local suppressAutoWrite = false -- true: изменения списка / значений не записываются в файл автозагрузки

local function ensureFolder()
    if not isfolder(FOLDER) then
        makefolder(FOLDER)
    end
end

-- имя файла без символов, которых нет в именах файлов; nil, если имя пустое
local function cleanName(name)
    name = tostring(name or "")
    name = name:gsub("[\\/:*?\"<>|]", "_")
    name = name:gsub("^%s+", "")
    name = name:gsub("%s+$", "")
    if name == "" then
        return nil
    end
    return name
end

-- имя файла автозагрузки зарезервировано: это не конфиг, его нельзя ни сохранить, ни загрузить как конфиг
local function isAutoName(name)
    return name ~= nil and string.lower(name) == string.lower(AUTO_NAME)
end

function listConfigs()
    if not hasFiles then
        return {}
    end
    ensureFolder()
    local names = {}
    for _, path in ipairs(listfiles(FOLDER)) do
        local file = path:match("([^/\\]+)$") -- только имя файла
        if file and file:sub(-#EXT) == EXT then
            local name = file:sub(1, -#EXT - 1)
            if not isAutoName(name) then
                names[#names + 1] = name
            end
        end
    end
    table.sort(names)
    return names
end

-- обновляет оба списка конфигов (загрузка и автозагрузка), выбранные значения сохраняются
local function refreshConfigLists()
    local names = listConfigs()
    suppressAutoWrite = true -- это не выбор пользователя: файл автозагрузки не трогаем
    ConfigListDropdown:SetOptions(names)
    AutoReadDropdown:SetOptions(names)
    suppressAutoWrite = false
end

function saveConfig(name)
    if not hasFiles then
        Window:Notify("Save Config Error", "Нет доступа к файлам (нужен executor)", 5)
        return false
    end
    ensureFolder()
    local file = cleanName(name)
    if not file then
        Window:Notify("Save Config Error", "пустое имя конфига", 4)
        return false
    end
    if isAutoName(file) then
        Window:Notify("Save Config Error", "имя " .. AUTO_NAME .. " зарезервировано", 5)
        return false
    end
    local ok, json = pcall(HttpService.JSONEncode, HttpService, Window:GetConfigSettings())
    if not ok then
        Window:Notify("Save Config Error", "не удалось записать", 4)
        return false
    end
    writefile(FOLDER .. "/" .. file .. EXT, json)
    Window:Notify("Конфиг", "Сохранён: " .. file, 2.5, true)
    return true
end

function loadConfig(name)
    if not hasFiles then
        Window:Notify("Load Config Error", "Нет доступа к файлам (нужен executor)", 5)
        return false
    end
    local file = cleanName(name)
    if not file then
        Window:Notify("Load Config Error", "выбери конфиг в списке", 4)
        return false
    end
    if isAutoName(file) then
        Window:Notify("Load Config Error", AUTO_NAME .. " - служебный файл, а не конфиг", 5)
        return false
    end
    local path = FOLDER .. "/" .. file .. EXT
    if not isfile(path) then
        Window:Notify("Load Config Error", "файл не найден: " .. path, 7)
        return false
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, readfile(path))
    if not ok then
        Window:Notify("Load Config Error", "файл повреждён", 5)
        return false
    end
    local loaded, err = Window:LoadConfig(data)
    if not loaded then
        Window:Notify("Load Config Error", tostring(err), 5)
        return false
    end
    Window:Notify("Конфиг", "Загружен: " .. file, 2.5, true)
    return true
end

-- файл автозагрузки: 1) читать ли конфиг при запуске, 2) какой именно
local function writeAutoConfig(enabled, name)
    if not hasFiles then
        return false
    end
    ensureFolder()
    local ok, json = pcall(HttpService.JSONEncode, HttpService, { Enabled = enabled and true or false, Config = name or "" })
    if not ok then
        return false
    end
    writefile(AUTO_FILE, json)
    return true
end

local function readAutoConfig()
    if not hasFiles or not isfile(AUTO_FILE) then
        return nil
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, readfile(AUTO_FILE))
    if not ok or type(data) ~= "table" then
        return nil
    end
    return { Enabled = data.Enabled == true, Config = type(data.Config) == "string" and data.Config or "" }
end

local SaveConfigButton = Configs:AddButton({
    Name = "Сохранить конфиг",
    Description = "Запоминает текущие настройки",
    Callback = function()
        if saveConfig(ConfigNameInput:Get()) then
            refreshConfigLists()
            ConfigListDropdown:Set(cleanName(ConfigNameInput:Get())) -- сразу выбрать только что сохранённый
        end
    end,
})

ConfigNameInput = SaveConfigButton:AddInput({
    Name = "Название конфига",
    Placeholder = "Введите текст...",
    MaxLength = 20,
})

local LoadConfigButton = Configs:AddButton({
    Name = "Загрузить конфиг",
    Description = "Загружает сохранённые настройки",
    Callback = function()
        loadConfig(ConfigListDropdown:Get())
    end,
})

ConfigListDropdown = LoadConfigButton:AddDropdown({
    Name = "Выбери конфиг",
    Options = listConfigs(),
})

-- Auto read config: при запуске скрипта читает выбранный конфиг. Включение / выключение и выбор конфига
-- записываются в отдельный файл AutoConfigRead, в сами конфиги они не попадают (NoConfig).
local function onAutoChanged()
    if suppressAutoWrite then
        return
    end
    local enabled = AutoReadFunction:Get()
    local name = AutoReadDropdown:Get() or ""
    if not writeAutoConfig(enabled, name) then
        Window:Notify("Auto read config", "Не удалось записать файл (нужен executor)", 5)
        return
    end
    if not enabled then
        Window:Notify("Auto read config", "Выключено", 2)
    elseif name == "" then
        Window:Notify("Auto read config", "Выбери конфиг в списке", 3)
    else
        Window:Notify("Auto read config", "При запуске: " .. name, 2.5, true)
    end
end

AutoReadFunction = Configs:AddFunction({
    Name = "Auto read config",
    Description = "Читать выбранный конфиг при запуске скрипта",
    NoConfig = true,
    Callback = onAutoChanged,
})

AutoReadDropdown = AutoReadFunction:AddDropdown({
    Name = "Конфиг при запуске",
    Options = listConfigs(),
    Callback = onAutoChanged,
})

Configs:AddButton({
    Name = "обновить список конфигов",
    Description = "Принудительно обновляет список конфигов",
    Callback = refreshConfigLists,
})

-- 6) Темы -----------------------------------------------------------------------------------------------
Window:AddThemesSection({ Name = "Themes" })

-- 7) Закрытие окна кнопкой "Выйти": всё возвращается как было ----------------------------------------------
Window.Gui.Destroying:Connect(function()
    for i = #cleanups, 1, -1 do
        pcall(cleanups[i])
    end
end)

-- 8) Автозагрузка конфига: в самом конце, когда все функции и настройки уже созданы
do
    local auto = readAutoConfig()
    if auto then
        -- показать в окне то, что записано в файле (без записи обратно в файл)
        suppressAutoWrite = true
        AutoReadFunction:Set(auto.Enabled, true)
        AutoReadDropdown:Set(auto.Config, true) -- сработает, только если такой конфиг есть в списке
        suppressAutoWrite = false

        if auto.Enabled then
            if auto.Config == "" then
                Window:Notify("Auto read config", "конфиг не выбран", 4)
            else
                loadConfig(auto.Config)
            end
        end
    end
end





function enableCanQueryForAllPlayers()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character then
			for _, descendant in ipairs(character:GetDescendants()) do
				if descendant:IsA("BasePart") then
					descendant.CanQuery = true
				end
			end
		end
	end
end

task.spawn(function()
    while task.wait(2) do
        enableCanQueryForAllPlayers()
    end
end)
