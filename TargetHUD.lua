--[[
    TargetHUD  -  рамка цели (фото по голову, имя, здоровье с полосой). Не зависит от CelestialLib.

    Минимум, что нужно сделать в другом проекте - передать функцию GetTarget, которая возвращает
    Player (или nil, если цели нет):

        local TargetHUD = require(path.to.TargetHUD)
        local hud = TargetHUD.new({
            GetTarget = function() return myTargetEsp:GetTarget() end,   -- <- единственное обязательное
        })
        hud:Start()      -- показать (рамка появляется, пока GetTarget возвращает игрока)
        hud:Stop()       -- убрать совсем

    Необязательные настройки (можно менять на лету через hud:Set(ключ, значение)):
        X, Y          положение центра рамки, % экрана           (50, 66)
        Scale         масштаб                                     (1)
        BarColor      "Health" (зелёный -> красный) или "Theme"   ("Health")
        Colors        { Accent, Accent2, Background, Card, Border, Track }  цвета рамки (hud:Set("Colors", {...}))
        FontFamily    путь к шрифту                               (Montserrat)
        DisplayOrder  порядок ScreenGui                           (99)
        Parent        куда положить ScreenGui (по умолчанию gethui() или PlayerGui)

    Здоровье берётся из player.Character.Humanoid, фото - Players:GetUserThumbnailAsync (HeadShot),
    имя - player.DisplayName.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local TargetHUD = {}
TargetHUD.__index = TargetHUD

local GUI_NAME = "CelestialTargetHUD"

local DEFAULTS = {
    GetTarget = nil,
    Parent = nil,
    X = 50,
    Y = 66,
    Scale = 1,
    BarColor = "Health",
    FontFamily = "rbxasset://fonts/families/Montserrat.json",
    DisplayOrder = 99,
    Colors = {
        Accent = Color3.fromRGB(128, 66, 196),
        Accent2 = Color3.fromRGB(228, 76, 132),
        Background = Color3.fromRGB(8, 8, 10),
        Card = Color3.fromRGB(14, 14, 17),
        Border = Color3.fromRGB(28, 28, 34),
        Track = Color3.fromRGB(32, 32, 40),
    },
}

local function merge(base, extra)
    local out = {}
    for k, v in pairs(base) do
        out[k] = v
    end
    if extra then
        for k, v in pairs(extra) do
            out[k] = v
        end
    end
    return out
end

local function make(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props) do
        inst[k] = v
    end
    inst.Parent = parent
    return inst
end

local function resolveParent(custom)
    if custom then
        return custom
    end
    local env = getfenv and getfenv() or {}
    if type(env.gethui) == "function" then
        local ok, hui = pcall(env.gethui)
        if ok and hui then
            return hui
        end
    end
    return Players.LocalPlayer:WaitForChild("PlayerGui")
end

function TargetHUD.new(opts)
    opts = opts or {}
    assert(type(opts.GetTarget) == "function", "[TargetHUD] GetTarget (a function that returns a Player or nil) is required")
    local self = setmetatable({}, TargetHUD)
    self.Config = merge(DEFAULTS, opts)
    self.Config.Colors = merge(DEFAULTS.Colors, opts.Colors)
    self._alpha = 0
    self._shown = nil
    self._current = nil
    self._thumbs = {} -- UserId -> фото (чтобы не грузить заново)
    return self
end

function TargetHUD:IsRunning()
    return self._gui ~= nil
end

function TargetHUD:Start()
    if self._gui then
        return
    end
    self:_build()
    self._loop = RunService.RenderStepped:Connect(function(dt)
        self:_step(dt)
    end)
end

function TargetHUD:Stop()
    if self._loop then
        self._loop:Disconnect()
        self._loop = nil
    end
    if self._gui then
        self._gui:Destroy()
        self._gui = nil
    end
    self._ui = nil
    self._current, self._alpha, self._shown = nil, 0, nil
end
TargetHUD.Destroy = TargetHUD.Stop

-- hud:Set("X", 40) / hud:Set("BarColor", "Theme") / hud:Set("Colors", { Accent = ..., Accent2 = ... })
function TargetHUD:Set(key, value)
    if key == "Colors" then
        self.Config.Colors = merge(self.Config.Colors, value)
        self:_applyColors()
        return
    end
    self.Config[key] = value
    if key == "Scale" and self._ui then
        self._ui.Scale.Scale = value
    end
end

function TargetHUD:_applyColors()
    local ui = self._ui
    if not ui then
        return
    end
    local c = self.Config.Colors
    ui.StrokeGradient.Color = ColorSequence.new(c.Accent, c.Accent2)
    ui.FillGradient.Color = ColorSequence.new(c.Accent, c.Accent2)
    ui.Body.BackgroundColor3 = c.Background
    ui.Avatar.BackgroundColor3 = c.Card
    ui.AvatarStroke.Color = c.Border
    ui.BarBg.BackgroundColor3 = c.Track
end

function TargetHUD:_basePosition(slide)
    return UDim2.new(self.Config.X / 100, 0, self.Config.Y / 100, slide or 0)
end

function TargetHUD:_build()
    local cfg = self.Config
    local c = cfg.Colors
    local parent = resolveParent(cfg.Parent)
    local stale = parent:FindFirstChild(GUI_NAME) -- остаток от прошлого запуска
    if stale then
        stale:Destroy()
    end
    local function font(weight)
        return Font.new(cfg.FontFamily, weight, Enum.FontStyle.Normal)
    end
    local ui = {}
    self._ui = ui

    local gui = Instance.new("ScreenGui")
    gui.Name = GUI_NAME
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = cfg.DisplayOrder

    -- CanvasGroup: вся рамка плавно появляется и исчезает
    ui.Hud = make("CanvasGroup", {
        Name = "HUD", AnchorPoint = Vector2.new(0.5, 0.5), Position = self:_basePosition(), Size = UDim2.fromOffset(254, 78),
        BackgroundTransparency = 1, GroupTransparency = 1, Visible = false,
    }, gui)
    ui.Scale = make("UIScale", { Scale = cfg.Scale }, ui.Hud)

    ui.Body = make("Frame", {
        Name = "Body", Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4),
        BackgroundColor3 = c.Background, BorderSizePixel = 0,
    }, ui.Hud)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, ui.Body)
    local stroke = make("UIStroke", {
        Color = Color3.new(1, 1, 1), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, ui.Body)
    ui.StrokeGradient = make("UIGradient", { Color = ColorSequence.new(c.Accent, c.Accent2) }, stroke)

    -- фото игрока по голову
    ui.Avatar = make("ImageLabel", {
        Name = "Avatar", Position = UDim2.fromOffset(10, 9), Size = UDim2.fromOffset(56, 56),
        BackgroundColor3 = c.Card, BorderSizePixel = 0, Image = "",
    }, ui.Body)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, ui.Avatar)
    ui.AvatarStroke = make("UIStroke", {
        Color = c.Border, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, ui.Avatar)

    ui.Name = make("TextLabel", {
        Name = "Name", Position = UDim2.fromOffset(76, 7), Size = UDim2.new(1, -86, 0, 18),
        BackgroundTransparency = 1, Text = "", TextColor3 = Color3.new(1, 1, 1), TextSize = 15,
        FontFace = font(Enum.FontWeight.Bold), TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, ui.Body)
    -- сколько здоровья: текст над полосой (например 100/100)
    ui.HP = make("TextLabel", {
        Name = "HP", Position = UDim2.fromOffset(76, 27), Size = UDim2.new(1, -86, 0, 14),
        BackgroundTransparency = 1, Text = "", TextColor3 = Color3.fromRGB(205, 205, 215), TextSize = 12,
        FontFace = font(Enum.FontWeight.SemiBold), TextXAlignment = Enum.TextXAlignment.Left,
    }, ui.Body)
    ui.BarBg = make("Frame", {
        Name = "BarBg", Position = UDim2.fromOffset(76, 46), Size = UDim2.new(1, -86, 0, 12),
        BackgroundColor3 = c.Track, BorderSizePixel = 0,
    }, ui.Body)
    make("UICorner", { CornerRadius = UDim.new(0, 6) }, ui.BarBg)
    ui.Fill = make("Frame", {
        Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
    }, ui.BarBg)
    make("UICorner", { CornerRadius = UDim.new(0, 6) }, ui.Fill)
    ui.FillGradient = make("UIGradient", { Color = ColorSequence.new(c.Accent, c.Accent2) }, ui.Fill)

    gui.Parent = parent
    self._gui = gui
end

function TargetHUD:_setPlayer(plr)
    local ui = self._ui
    self._current = plr
    ui.Name.Text = plr.DisplayName
    self._shown = nil -- полоса сразу встаёт на здоровье нового игрока
    local id = plr.UserId
    if self._thumbs[id] then
        ui.Avatar.Image = self._thumbs[id]
        return
    end
    ui.Avatar.Image = ""
    task.spawn(function()
        local ok, content = pcall(Players.GetUserThumbnailAsync, Players, id,
            Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        if ok and content then
            self._thumbs[id] = content
            if self._ui and self._current and self._current.UserId == id then
                self._ui.Avatar.Image = content
            end
        end
    end)
end

-- здоровье игрока: player.Character.Humanoid
local function healthOf(plr)
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then
        return 0, 100
    end
    local max = hum.MaxHealth
    if max <= 0 then
        max = 100
    end
    return math.clamp(hum.Health, 0, max), max
end

function TargetHUD:_step(dt)
    local ui = self._ui
    if not ui then
        return
    end
    local cfg = self.Config
    local ok, plr = pcall(cfg.GetTarget)
    if not ok then
        plr = nil -- ошибка в GetTarget не ломает HUD
    end
    if plr and plr ~= self._current then
        self:_setPlayer(plr)
    end

    self._alpha = math.clamp(self._alpha + (plr and 1 or -1) * dt * 6, 0, 1)
    local eased = self._alpha * self._alpha * (3 - 2 * self._alpha)
    if self._alpha <= 0 then
        ui.Hud.Visible = false
        return
    end
    ui.Hud.Visible = true
    ui.Hud.GroupTransparency = 1 - eased
    ui.Hud.Position = self:_basePosition((1 - eased) * 10)
    if not self._current then
        return
    end

    local hp, max = healthOf(self._current)
    local frac = (max == math.huge) and 1 or (hp / max)
    if self._shown == nil then
        self._shown = frac
    else
        self._shown = self._shown + (frac - self._shown) * math.min(1, dt * 10) -- плавно, а не скачком
    end
    self._shown = math.clamp(self._shown, 0, 1)
    ui.Fill.Size = UDim2.fromScale(self._shown, 1)
    ui.HP.Text = tostring(math.floor(hp + 0.5)) .. "/" .. tostring(math.floor(max + 0.5))
    if cfg.BarColor == "Health" then
        ui.FillGradient.Enabled = false
        ui.Fill.BackgroundColor3 = Color3.fromHSV(0.33 * self._shown, 0.75, 0.95) -- зелёный -> красный
    else
        ui.FillGradient.Enabled = true
        ui.Fill.BackgroundColor3 = Color3.new(1, 1, 1)
    end
end

return TargetHUD
