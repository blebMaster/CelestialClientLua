if not game:IsLoaded() then
	game.Loaded:Wait()
end


local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/blebMaster/CelestialClientLua/refs/heads/main/CelestialLibrary"))()
local TargetESP = loadstring(game:HttpGet("https://raw.githubusercontent.com/blebMaster/CelestialClientLua/refs/heads/main/TargetESP.lua"))()


local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local camera = workspace.CurrentCamera
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local PlayerScripts = Players.LocalPlayer.PlayerScripts.Client
local World = require(PlayerScripts.WorldView.World)
local Controller = require(PlayerScripts.Player.Controller)
local Hands = require(PlayerScripts.Player.Hands)
local Net = require(PlayerScripts.Core.Net)
local Input = require(PlayerScripts.Core.Input)
local Config = require(ReplicatedStorage.GameShared.Settings.Config)
local BLOCK = Config.BLOCK
local triggerBot = false
local nextTriggerBotAtack = 0
local TriggerBotAttackCooldown = 0.5
local nextKillAuraAttack = 0
local KillAuraAttackCooldown = 0.5
local OnlyCritsForTriggerBot = false    
local MaceAutoSwapTriggerBot = false
local weapons = {"netherite_sword","mace","netherite_spear","diamond_spear","netherite_axe","trident_in_hand","diamond_sword","iron_sword"}
local HitBoxExpansion = 1
local ReachDist = 0
local AutoTotem = false
local lastSwap = 0
local WindchargeUnderfoot = false
local WindchargeJumpBeforeUse = false


--AIM ASSIST
local MAX_DISTANCE = 30
local FOV_RADIUS = 200
local SMOOTHNESS = 0.15 
local TARGET_PART = "Head" 



local HttpService = game:GetService("HttpService")


local FOLDER = "CelestialConfigs"
local EXT = ".json"

local function ensureFolder()
    if not isfolder(FOLDER) then
        makefolder(FOLDER)
    end
end
ensureFolder()


local function cleanName(name)
    name = tostring(name or ""):gsub("[\\/:*?\"<>|]", "_"):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then
        return nil
    end
    return name
end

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
    },
    Logo = "rbxassetid://132565077273663",
})

local Combat = Window:AddSection({ Name = "Combat", Icon = "rbxassetid://128213719489915", Category = "Основнные" })
local Visual = Window:AddSection({ Name = "Render", Icon = "rbxassetid://83655991816770" })
local Utils = Window:AddSection({ Name = "Utils", Icon = "rbxassetid://115091939700575" })
local Configs = Window:AddSection({ Name = "Configs", Category = "Другие", Icon = "rbxassetid://139989978481768" })
local Themes = Window:AddThemesSection({ Name = "Themes" , Icon = "rbxassetid://83838194351904"})
TargetESP.Attach(Visual)

for i, upval in ipairs(getupvalues(Net.send)) do
    if typeof(upval) == "function" then
        hookfunction(upval, newcclosure(function()
            return false
        end))
        print("foreignCaller пропатчен")
        break
    end
end



local TriggerBotFunc,OnlyCritsTriggerBotToggle,MaceAutoSwapToggle,MinALVSpeedSlider
TriggerBotFunc = Combat:AddFunction({
    Name = "Trigger Bot",
    Description = "Автоматически бьет цель при наведении",
    Callback = function(state)
        triggerBot = state
    end,
})

OnlyCritsTriggerBotToggle = TriggerBotFunc:AddToggle({
    Name = "Only Crits",    
    Default = OnlyCritsForTriggerBot,
    Callback = function(value)
        OnlyCritsForTriggerBot = value
    end,
})



MaceAutoSwapToggle = TriggerBotFunc:AddToggle({
    Name = "Auto swaps to mace",
    Default = MaceAutoSwapTriggerBot,
    Callback = function(value)
        MaceAutoSwapTriggerBot = value
    end,
})

HitBoxExpansionFunc = Combat:AddFunction({
    Name = "Hitbox Size",
    Description = "меняет размер хитбоксов у сущностей",
    Callback = function(state)
        if state then HitBoxExpansion = HitBoxExpansionSlider:Get() else HitBoxExpansion = 1 end
    end,
})


HitBoxExpansionSlider = HitBoxExpansionFunc:AddSlider({
    Name = "Size",
    Min = 1, Max = 5, Default = HitBoxExpansion, Increment = 1,
    Callback = function(value)
        if HitBoxExpansionFunc:Get() then HitBoxExpansion = value end
    end,
})


ReachFunc = Combat:AddFunction({
    Name = "Reach",
    Description = "меняет размер хитбоксов у сущностей",
    Callback = function(state)
        if state then ReachDist = ReachSlider:Get() else ReachDist = 0 end
    end,
})

ReachSlider = ReachFunc:AddSlider({
    Name = "Distance",
    Min = 0, Max = 1.5, Default = ReachDist, Increment = 0.25,
    Callback = function(value)
        if ReachFunc:Get() then ReachDist = value end
    end,
})


AimAssist = Combat:AddFunction({
    Name = "Aim Assist",
    Description = "помогает наводиться на противника",
})

SmoothnessSlider = AimAssist:AddSlider({
    Name = "Strength/SMOOTHNESS",
    Min = 0, Max = 1, Default = SMOOTHNESS, Increment = 0.05,
    Callback = function(value)
        SMOOTHNESS = value
    end,
})
AimAssistDistSlider = AimAssist:AddSlider({
    Name = "Distance",
    Min = 5, Max = 100, Default = MAX_DISTANCE, Increment = 5,
    Callback = function(value)
        MAX_DISTANCE = value
    end,
})
FovAimAssistSlider = AimAssist:AddSlider({
    Name = "Fov",
    Min = 5, Max = 360, Default = FOV_RADIUS, Increment = 5,
    Callback = function(value)
        FOV_RADIUS = value
    end,
})


KillAura = Combat:AddFunction({
    Name = "Kill Aura",
    Description = "та самая имбовая килл аура целки",
})

OnlyCritKillAura = KillAura:AddToggle({
    Name = "Only Crits",
    Default = false,
})
KillAuraDist = KillAura:AddSlider({
    Name = "Distance",
    Min = 5, Max = 15, Default = 10, Increment = 1,
})
KillAuraRotationMode = KillAura:AddDropdown({
    Name = "Выбери конфиг",
    Options = {"Snap", "Silent"},
    Default = "Snap"
})


local function getClosestCharacter(dist)
	local closestTarget = nil
	local shortestDistance = dist or math.huge

	local myRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if not myRoot then
		return nil
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player == plr then
			continue
		end

		local character = player.Character
		local targetPart = character and character:FindFirstChild("HumanoidRootPart")
		if targetPart and character:GetAttribute("Alive") then
			local distToTarget = (targetPart.Position - myRoot.Position).Magnitude
			if distToTarget <= shortestDistance then
				shortestDistance = distToTarget
				closestTarget = character
			end
		end
	end


	local gameWorld = Workspace:FindFirstChild("GameWorld")
	local dummiesFolder = gameWorld and gameWorld:FindFirstChild("Dummies")

	if dummiesFolder then
		for _, dummy in ipairs(dummiesFolder:GetChildren()) do
			local targetPart = dummy:FindFirstChild("HumanoidRootPart")
	
			if targetPart and dummy:GetAttribute("Alive") then
				local distToTarget = (targetPart.Position - myRoot.Position).Magnitude
				if distToTarget <= shortestDistance then
					shortestDistance = distToTarget
					closestTarget = dummy
				end
			end
		end
	end
	return closestTarget
end


local function anglesToLookVector(yaw, pitch)
    return CFrame.fromEulerAnglesYXZ(pitch, yaw, 0).LookVector
end

local function worldPosToAngles(targetWorldPos)
    local eyeBlockPos = Controller.eye()
    if not eyeBlockPos then return end

    local eyeWorldPos = eyeBlockPos * BLOCK
    local targetDir = (targetWorldPos - eyeWorldPos).Unit
    local currentDir = Controller.look()


    local currentCF = CFrame.lookAt(Vector3.zero, currentDir)
    local targetCF = CFrame.lookAt(Vector3.zero, targetDir)
    local newDir = currentCF:Lerp(targetCF, 1).LookVector
    local newYaw =  math.atan2(-newDir.X, -newDir.Z)
    local newPitch =  math.asin(math.clamp(newDir.Y, -1, 1))
    return newYaw, newPitch
end

local function worldPosToLookVector(targetWorldPos)
    local eyeBlockPos = Controller.eye()
    if not eyeBlockPos then 
        return nil 
    end

    local eyeWorldPos = eyeBlockPos * BLOCK
    

    return (targetWorldPos - eyeWorldPos).Unit
end




local function LookAt(targetWorldPos)
    local eyeBlockPos = Controller.eye()
    if not eyeBlockPos then return end

    local eyeWorldPos = eyeBlockPos * BLOCK
    local targetDir = (targetWorldPos - eyeWorldPos).Unit
    local currentDir = Controller.look()


    local currentCF = CFrame.lookAt(Vector3.zero, currentDir)
    local targetCF = CFrame.lookAt(Vector3.zero, targetDir)
    local newDir = currentCF:Lerp(targetCF, 1).LookVector
    local newYaw =  math.atan2(-newDir.X, -newDir.Z)
    local newPitch =  math.asin(math.clamp(newDir.Y, -1, 1))
    Controller.yaw = newYaw
    Controller.pitch = newPitch
    return newYaw, newPitch
end





--Kill aura RunService
RunService.Heartbeat:Connect(function()
    if not KillAura:Get() then return end
    local time = os.clock()
    if time < nextKillAuraAttack then return end
    local EnemyChar = getClosestCharacter(KillAuraDist:Get())
    if not EnemyChar or not EnemyChar:GetAttribute("Alive") then return end
    if not (Hands.strength() > 0.92) then return end
    if not CharHaveWeapon() then return end
    local HRP = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
    if not HRP then return end
    local falling =  HRP.AssemblyLinearVelocity.Y < -1
    if OnlyCritKillAura:Get() and not falling then return end
    local sprint =  Controller.state.sprinting
    local state = Controller.state
    Controller.state.sprinting = false
    local enemyPos = EnemyChar:FindFirstChild("HumanoidRootPart").Position
    nextKillAuraAttack = time + KillAuraAttackCooldown
    if KillAuraRotationMode:Get() == "Snap" then
        LookAt(enemyPos)
        mouse1click()
    elseif  KillAuraRotationMode:Get() == "Silent" then
        local yaw,pitch = worldPosToAngles(enemyPos)
        if not yaw or not pitch then return end
        local targetLook = anglesToLookVector(yaw,pitch)
        local CorrectSt = {
            pos = state.pos,
            vel = state.vel,
            look = targetLook,
            ground = state.onGround,
            sprint = false,
            gliding = state.gliding,
            water = state.inWater,
            fall = state.fallDistance,
            predicted = true,
            swap = false
        }
    end    
    local targetlook = worldPosToLookVector(enemyPos)
    state.look = targetlook
   
    Net.send({
        a = "attack",
        target = EnemyChar:GetAttribute("EntityId"),
        st = CorrectSt
    })
    task.delay(0.1 ,function() Controller.state.sprinting = sprint end)
    
end)    


RunService.RenderStepped:Connect(function()
    if not triggerBot then return end
    local time = os.clock()
    if time < nextTriggerBotAtack then return end
    local char = plr.Character
    if not char or not char:GetAttribute("Alive") then return end
    if not Controller.state or Input.mouseFree or Hands.using then return end
    local eye = Controller.eye()
    local look = Controller.look()
    if not eye or not look then return end
    local target, dist = World.pick(eye, look, Config.REACH+ReachDist)
    local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
    if target then
        local webHit = World.blockRay(eye, look, 4.5, { "Webs" })
        if webHit and webHit.dist <= dist then
            return
        end
        local sprint =  Controller.state.sprinting
        if MaceAutoSwapTriggerBot then
            local Falling = Controller.state and Controller.state.fallDistance >= 1.5
            if Falling then 
                local MaceSlot = getSlotByName("mace")
                local SlotNow = Hands.inv.selected
                if not MaceSlot then return end
                if MaceSlot ~= SlotNow then 
                    Hands.select(MaceSlot)
                    task.delay(0.1,function() Hands.select(SlotNow) end)
                end
                mouse1click()
                nextTriggerBotAtack = time + TriggerBotAttackCooldown
                return
            else
                if not CharHaveWeapon() then return end
                if not (Hands.strength() > 0.92) then return end
                if OnlyCritsForTriggerBot then
                    if hrp and hrp.AssemblyLinearVelocity.Y < -1 then
                        Controller.state.sprinting = false
                        mouse1click()
                        nextTriggerBotAtack = time + TriggerBotAttackCooldown
                        task.delay(0.1 ,function() Controller.state.sprinting = sprint end)
                        return
                    end
                else
                    if not (Hands.strength() > 0.92) then return end
                    mouse1click()
                    nextTriggerBotAtack = time + TriggerBotAttackCooldown
                    return
                end
            end
        else    
            if not CharHaveWeapon() then return end
            if not (Hands.strength() > 0.92) then return end
            if OnlyCritsForTriggerBot then
                if hrp and hrp.AssemblyLinearVelocity.Y < -1 then
                    Controller.state.sprinting = false
                    mouse1click()
                    nextTriggerBotAtack = time + TriggerBotAttackCooldown
                    task.delay(0.1 ,function() Controller.state.sprinting = sprint end)
                    return
                end    
            else
                mouse1click()
                nextTriggerBotAtack = time + TriggerBotAttackCooldown
                return
            end
        end
    end    
end)



local oldPick = World.pick
World.pick = function(origin, dir, reach, padding)
    local newReach = reach + ReachDist
    return oldPick(origin, dir, newReach, padding)
end



local oldRayBox = World.rayBox
World.rayBox = function(origin, dir, feet, height, padding, width)
    local newHeight = height * HitBoxExpansion
    local newWidth = (width or 0.6) * HitBoxExpansion
    return oldRayBox(origin, dir, feet, newHeight, padding, newWidth)
   
    
end


SpeedMultiplierFunc = Utils:AddFunction({
    Name = "Speed Multiplier",
    Description = "изменяет скорость",
    Callback = function(state)
         if state then 
            if plr.Character and plr.Character:GetAttribute("SpeedMult") then
                plr.Character:SetAttribute("SpeedMult",SpeedMultiplierSlider:Get())
            end
        end
    end,
})

SpeedMultiplierSlider = SpeedMultiplierFunc:AddSlider({
    Name = "Size",
    Min = 1, Max = 3, Default = 1, Increment = 0.5,
    Callback = function(value)
        if SpeedMultiplierFunc:Get() then 
            if plr.Character and plr.Character:GetAttribute("SpeedMult") then
                plr.Character:SetAttribute("SpeedMult",value)
            end
         end
    end,
})



AutoTotemFunc = Utils:AddFunction({
    Name = "Auto Totem",
    Description = "берёт тотем в правую руку если есть в хотбаре",
    Callback = function(state)
        AutoTotem = state
    end,
})

RunService.Heartbeat:Connect(function()
    if not AutoTotem then return end
    local char = plr.Character
    if not char or not char:GetAttribute("Alive") then return end
    local offhand = Hands.inv.offhand
    if offhand and offhand.id:find("totem") then
        return
    end
    if os.clock() - lastSwap < 0.2 then return end
    for slot = 1, 9 do
        local item = Hands.inv.hotbar[slot]
        if item and item.id:find("totem") then
            lastSwap = os.clock()
            local prevSlot = Hands.inv.selected
            if slot ~= prevSlot then
                Hands.select(slot)
            end
            task.wait(0.1)
            Net.send({ a = "swap" })
            local temp = Hands.inv.hotbar[slot]
            Hands.inv.hotbar[slot] = Hands.inv.offhand
            Hands.inv.offhand = temp
            if slot ~= prevSlot then
                Hands.select(prevSlot)
            end
            break
        end
    end
end)

ElytraSwapFunc = Utils:AddFunction({
    Name = "Elytra Swap",
    Description = "При нажатии на горячую клавишу меняет броню на нагрудник/элитру",
})

local ElytraSwapBind =  ElytraSwapFunc:AddKeybind({
    Name = "Кнопка свапа",
    Pressed = function() 
        if ElytraSwapFunc:Get() then ElytraSwap() end
    end,
})


function ElytraSwap()
    local prevSlot = Hands.inv.selected
    local wearingElytra = Hands.inv.armor and Hands.inv.armor.chest and Hands.inv.armor.chest.id == "elytra"
    local targetName = wearingElytra and "chestplate" or "elytra"
    for slot = 1, 9 do
        local item = Hands.inv.hotbar[slot]
        if item and item.id:find(targetName) then
            if slot ~= prevSlot then
                Hands.select(slot)
            end

            Net.send({
                a = "use",
                hand = "main",
                look = Controller.look(),
                item = item.id,
                pressMs = math.floor(os.clock() * 1000 + 0.5)
            })
            if item.id == "elytra" then
                Controller.elytraPutOn()
            else
                Controller.elytraTakenOff()
            end

            if slot ~= prevSlot then
                Hands.select(prevSlot)
            end
            return
        end
    end
    Window:Notify({
    "Elytra Swap",
    "Elytra Swap doesnt find"..targetName .."in your hotbar",
    3
})
end

FireworkBindFunc = Utils:AddFunction({
    Name = "Firework Key Bind",
    Description = "При нажатии на горячую клавишу использует фейерверк",
})

FireworkBind = FireworkBindFunc:AddKeybind({
    Name = "Кнопка активации",
    Pressed = function() 
        if FireworkBindFunc:Get() then UseFirework() end
    end,
})


function UseFirework()
    local wearingElytra = Hands.inv.armor and Hands.inv.armor.chest and Hands.inv.armor.chest.id == "elytra"
    if not wearingElytra then
        Window:Notify({
        "firework Bind",
        "Equip Elytra before using this bind",
        5,
        })
        return
    end
    local prevSlot = Hands.inv.selected
    for slot = 1, 9 do
        local item = Hands.inv.hotbar[slot]
        if item and item.id:find("firework") then
            if slot ~= prevSlot then
                Hands.select(slot)
            end
              
            Net.send({
                a = "use",
                hand = "main",
                look = Controller.look(),
                item = item.id,
                pressMs = math.floor(os.clock() * 1000 + 0.5),
                item = "firework_rocket",
                gliiding = true
            })
            if slot ~= prevSlot then
                Hands.select(prevSlot)
            end
            return
        end
    end
    Window:Notify({
    "Firework Bind",
    "Firework Bind doesnt find Fireworks in your hotbar",
    3,
})
end



PearlCatchFunc = Utils:AddFunction({
    Name = "PearlCatch Key Bind",
    Description = "При нажатии на горячую клавишу делает pearl catch по направлению взгяда",
})

PearlCatchBind = PearlCatchFunc:AddKeybind({
    Name = "Кнопка активации",
    Pressed = function() 
        if PearlCatchFunc:Get() then AutoPearlCatch() end
    end,
})


function AutoPearlCatch()
    local prevSlot = Hands.inv.selected
    local EnderPearlSlot = getSlotByName("pearl")
    local windChargeSlot = getSlotByName("wind_charge")
    if not EnderPearlSlot then 
        Window:Notify({
            title = "Pearl Catch Bind",
            content = "You dont have Ender Pearls in hotbar",
            duration = 5,
        })
        return
    end
    if not windChargeSlot then 
        Window:Notify({
            title = "Pearl Catch Bind",
            content = "You dont have Wind Charges in hotbar",
            duration = 5,
        })
        return
    end
    local Controllerlook = Controller.look()
    if EnderPearlSlot ~= prevSlot then  Hands.select(EnderPearlSlot) end
    Net.send({
        a = "use",
        hand = "main",
        look = Controllerlook,
        item = "ender_pearl",
        pressMs = math.floor(os.clock() * 1000 + 0.5)
    })
    Hands.select(windChargeSlot)
    task.wait(0.1)
    Net.send({
        a = "use",
        hand = "main",
        look = Controllerlook,
        item = "wind_charge",
        pressMs = math.floor(os.clock() * 1000 + 0.5),
        predictWind = false
    })
    Hands.select(prevSlot)
end


SpearDashFunc = Utils:AddFunction({
    Name = "Spear Dash",
    Description = "При нажатии на горячую клавишу делает рывок копьем",
})

SpearDashBind = SpearDashFunc:AddKeybind({
    Name = "Кнопка активации",
    Pressed = function() 
        if SpearDashFunc:Get() then AutoSpearDash() end
    end,
})

function AutoSpearDash()
    local prevSlot = Hands.inv.selected
    local spearSlot = getSlotByName("spear","lunge")
    if not spearSlot then 
        Window:Notify({
            title = "Spear Dash Bind",
            content = "You dont have Spear with lunge in hotbar",
            duration = 5,
        })
        return
    end
    if spearSlot ~= prevSlot then  Hands.select(spearSlot) end
    Net.send({
        a = "jab",
        st =  Controller.state
    })
    Hands.select(prevSlot)
end




WindchargeBindFunc = Utils:AddFunction({
    Name = "Wind charge Key Bind",
    Description = "При нажатии на горячую клавишу использует заряд ветра",
})

WindchargeBind = WindchargeBindFunc:AddKeybind({
    Name = "Кнопка активации",
    Pressed = function() 
        if WindchargeBindFunc:Get() then  UseWindCharge() end
    end,
})

WindchargeUnderfootToggle = WindchargeBindFunc:AddToggle({
    Name = "Auto Undefoot",    
    Default = WindchargeUnderfoot,
    Callback = function(value)
        WindchargeUnderfoot = value
    end,
})

WindchargeJumpBeforeUseToggle =WindchargeBindFunc:AddToggle({
    Name = "Auto Jump",    
    Default = WindchargeJumpBeforeUse,
    Callback = function(value)
        WindchargeJumpBeforeUse = value
    end,
})



function UseWindCharge()
    local prevSlot = Hands.inv.selected
    local windChargeSlot = getSlotByName("wind_charge")
    if not windChargeSlot then 
        Window:Notify({
            title = "Wind Charge Bind",
            content = "You dont have Wind Charges in hotbar",
            duration = 5,
        })
        return
    end
    local Controllerlook = Controller.look()
    if WindchargeUnderfoot then
        Controllerlook = Vector3.new(0, -1, 0)
    end  
    if windChargeSlot ~= prevSlot then  Hands.select(windChargeSlot) end
      

    Net.send({
        a = "use",
        hand = "main",
        look = Controllerlook,
        item = "wind_charge",
        pressMs = math.floor(os.clock() * 1000 + 0.5),
        predictWind = false
    })

    if WindchargeJumpBeforeUse then
    task.delay(0.2, function()
        
    end)
    end
    
    Hands.select(prevSlot)
end



PearlBindFunc = Utils:AddFunction({
    Name = "Ender Pearl Key Bind",
    Description = "При нажатии на горячую клавишу использует жемчуг края",
})

PearlBind = PearlBindFunc:AddKeybind({
    Name = "Кнопка активации",
    Pressed = function() 
        if PearlBindFunc:Get() then UsePearl() end
    end,
})



function UsePearl()
    local prevSlot = Hands.inv.selected
    local EnderPearlSlot = getSlotByName("pearl")
    if not EnderPearlSlot then 
        Window:Notify({
            title = "Pearl Catch Bind",
            content = "You dont have Ender Pearls in hotbar",
            duration = 5,
        })
        return
    end
    local Controllerlook = Controller.look()
    if EnderPearlSlot ~= prevSlot then  Hands.select(EnderPearlSlot) end
    Net.send({
        a = "use",
        hand = "main",
        look = Controllerlook,
        item = "ender_pearl",
        pressMs = math.floor(os.clock() * 1000 + 0.5)
    })
    Hands.select(prevSlot)
end



local NightFunc, TimeSlider
NightFunc = Visual:AddFunction({
    Name = "Time Change",
    Description = "Меняет время суток на выбранное время",
    Callback = function(state)
        Lighting.ClockTime = state and TimeSlider:Get() or 14
    end,
})

TimeSlider = NightFunc:AddSlider({
    Name = "Время",
    Min = 0, Max = 24, Default = 0, Increment = 1,
    Callback = function(value)
        if NightFunc:Get() then
            Lighting.ClockTime = value
        end
    end,
})


local ConfigNameInput

local SaveConfigButton = Configs:AddButton({
    Name = "Сохранить конфиг",
    Description = "Запоминает текущие настройки",
    Callback = function()
        saveConfig(ConfigNameInput:Get())
        ConfigListDropdown:SetOptions(listConfigs())
    end,
})

ConfigNameInput = SaveConfigButton:AddInput({
    Name = "Название конфига",
    Placeholder = "Введите текст...",
    MaxLength = 20,
})

function saveConfig(name)
    ensureFolder()
    local file = cleanName(name)
    if not file then
        Window:Notify("Save Config Error", "пустое имя конфига")
        return false
    end
    local ok, json = pcall(HttpService.JSONEncode, HttpService, Window:GetConfigSettings())
    if not ok then
        Window:Notify("Save Config Error", "не удалось записать")
        return false
    end
    writefile(FOLDER .. "/" .. file .. EXT, json)
    return true
end


local LoadConfigButton = Configs:AddButton({
    Name = "Загрузить конфиг",
    Description = "Загружает сохранённые настройки",
    Callback = function()
        loadConfig(ConfigListDropdown:Get())
    end,
})

function loadConfig(name)
    local path = FOLDER .. "/" .. cleanName(name) .. EXT
    print(path)
    if not isfile(path) then
        print("Error файла нету")
        Window:Notify("Load Config Error",  "файл не найден: " .. path, 7)
        return
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, readfile(path))
    if not ok then
        print("Error файл повреждён")
        Window:Notify("Load Config Error",  "файл повреждён" , 5)
        return
    end
    return Window:LoadConfig(data)
end

function listConfigs()
    ensureFolder()
    local names = {}
    for _, path in ipairs(listfiles(FOLDER)) do
        local file = path:match("([^/\\]+)$") -- только имя файла
        if file and file:sub(-#EXT) == EXT then
            names[#names + 1] = file:sub(1, -#EXT - 1)
        end
    end
    table.sort(names)
    return names
end
ConfigListDropdown = LoadConfigButton:AddDropdown({
    Name = "Выбери конфиг",
    Options = listConfigs(),
})

local UpdateConfigList = Configs:AddButton({
    Name = "обновить список конфигов",
    Description = "Принудительно обновляет список конфигов",
    Callback = function()
        ConfigListDropdown:SetOptions(listConfigs())
    end,
})

function CharHaveWeapon()
    if not plr.Character then return false end
    local haveWeapon = false
    for i,v in pairs(weapons) do
        if not plr.Character then break
        elseif plr.Character and plr.Character:FindFirstChild(v) then 
        haveWeapon = true
        break
        end
    end
    return haveWeapon
end


function getSlotByName(ItemName,lookingForEnch)
    for slot = 1, 9 do
        local item = Hands.inv.hotbar[slot]
        if item and item.id:find(ItemName) then
            if lookingForEnch and item.ench and item.ench[lookingForEnch] then
                return slot
            else
                continue
            end
            return slot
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


local function getClosestTarget()
	local closestTarget = nil
	local shortestDistance = FOV_RADIUS
	local screenCenter = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)

	for _, player in ipairs(Players:GetPlayers()) do
        if player == plr then continue end
		if player.Character then
			local targetPart = player.Character:FindFirstChild(TARGET_PART)
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")

			if targetPart and humanoid and humanoid.Health > 0 and player.Character:GetAttribute("Alive") then
				local worldDistance = (targetPart.Position - camera.CFrame.Position).Magnitude
				
				if worldDistance <= MAX_DISTANCE then
					local screenPoint, onScreen = camera:WorldToViewportPoint(targetPart.Position)
					
					if onScreen then
						local screenVector = Vector2.new(screenPoint.X, screenPoint.Y)
						local distanceFromCenter = (screenVector - screenCenter).Magnitude

						if distanceFromCenter < shortestDistance then
							shortestDistance = distanceFromCenter
							closestTarget = targetPart
						end
					end
				end
			end
		end
	end
	return closestTarget
end


local function wrapAngle(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end


RunService:BindToRenderStep("AimAssistStep", Enum.RenderPriority.Camera.Value, function()
	if not AimAssist:Get() then
		return
	end

	local target = getClosestTarget()
	if not target then
		return
	end

	local lookCF = CFrame.lookAt(camera.CFrame.Position, target.Position)
	local targetPitch, targetYaw = lookCF:ToEulerAnglesYXZ()

	local dyaw = wrapAngle(targetYaw - Controller.yaw)
	Controller.yaw = Controller.yaw + dyaw * SMOOTHNESS
	Controller.pitch = math.clamp(
		Controller.pitch + (targetPitch - Controller.pitch) * SMOOTHNESS,
		-math.pi / 2,
		math.pi / 2
	)
    print(SMOOTHNESS)
end)



task.spawn(function()
    while task.wait(2) do
        enableCanQueryForAllPlayers()
    end
end)


print("запущенно")
