-- Framework variables
local Framework = nil
local FrameworkName = nil

-- Initialize framework detection
local function InitializeFramework()
    -- Check for ESX framework
    if GetResourceState(Config.Framework.esx.ResourceName) == "started" then
        Framework = exports[Config.Framework.esx.ResourceName]:getSharedObject()
        FrameworkName = "esx"
        return
    end
    
    -- Check for QBX framework
    if GetResourceState(Config.Framework.qbx.ResourceName) == "started" then
        Framework = exports[Config.Framework.qbx.ResourceName]
        FrameworkName = "qbx"
        return
    end
    
    -- Check for QB framework
    if GetResourceState(Config.Framework.qb.ResourceName) == "started" then
        Framework = exports[Config.Framework.qb.ResourceName]:GetCoreObject()
        FrameworkName = "qb"
    end
end

CreateThread(InitializeFramework)

-- Broadcast news announcement function
local function ShowNewsAnnouncement(title, message, bottomMessage, displayTime)
    -- Load scaleform movie
    local scaleform = RequestScaleformMovie("breaking_news")
    while not HasScaleformMovieLoaded(scaleform) do
        Wait(10)
    end
    
    -- Use default values from config if not provided
    title = title or Config.FuneralAnnouncementTitle
    message = message or Config.FuneralAnnouncementMessage
    bottomMessage = bottomMessage or Config.FuneralAnnouncementBottomMessage
    displayTime = displayTime or Config.FuneralAnnouncementTime
    
    -- Set up scaleform
    PushScaleformMovieFunction(scaleform, "breaking_news")
    PopScaleformMovieFunctionVoid()
    
    -- Set text content
    BeginScaleformMovieMethod(scaleform, "SET_TEXT")
    PushScaleformMovieMethodParameterString(message)
    PushScaleformMovieMethodParameterString(bottomMessage)
    EndScaleformMovieMethod()
    
    -- Set scroll text
    BeginScaleformMovieMethod(scaleform, "SET_SCROLL_TEXT")
    PushScaleformMovieMethodParameterInt(0)
    PushScaleformMovieMethodParameterInt(0)
    PushScaleformMovieMethodParameterString(title)
    EndScaleformMovieMethod()
    
    -- Display scroll text
    BeginScaleformMovieMethod(scaleform, "DISPLAY_SCROLL_TEXT")
    PushScaleformMovieMethodParameterInt(0)
    PushScaleformMovieMethodParameterInt(0)
    EndScaleformMovieMethod()
    
    -- Display the announcement for specified duration
    Citizen.CreateThread(function()
        local duration = displayTime * 1000
        local startTime = GetGameTimer()
        
        while GetGameTimer() - startTime < duration do
            DrawScaleformMovieFullscreen(scaleform, 255, 255, 255, 255)
            Citizen.Wait(0)
        end
    end)
end

-- Trigger server broadcast
local function TriggerBroadcast(title, message, bottomMessage, displayTime)
    TriggerServerEvent("flake_bodybag:Server:Broadcast", title, message, bottomMessage, displayTime)
end

-- Register broadcast event handler
RegisterNetEvent("flake_bodybag:Client:Broadcast")
AddEventHandler("flake_bodybag:Client:Broadcast", function(title, message, bottomMessage, displayTime)
    ShowNewsAnnouncement(title, message, bottomMessage, displayTime)
end)

-- Zone state variables
local isInDumpZone = false
local isInBuryZone = false

-- Create blips for dump locations
if Config.DumpLocations.enabled and Config.DumpLocations.showBlips then
    for locationId, location in pairs(Config.DumpLocations.locations) do
        local blip = AddBlipForCoord(location.coords.x, location.coords.y, location.coords.z)
        SetBlipSprite(blip, Config.DumpLocations.blipSprite)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, Config.DumpLocations.blipScale)
        SetBlipColour(blip, Config.DumpLocations.blipColor)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString(Config.DumpLocations.blipName)
        EndTextCommandSetBlipName(blip)
    end
end

-- Create blips for bury locations
if Config.BuryLocations.enabled and Config.BuryLocations.showBlips then
    for locationId, location in pairs(Config.BuryLocations.locations) do
        local blip = AddBlipForCoord(location.coords.x, location.coords.y, location.coords.z)
        SetBlipSprite(blip, Config.BuryLocations.blipSprite)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, Config.BuryLocations.blipScale)
        SetBlipColour(blip, Config.BuryLocations.blipColor)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString(Config.BuryLocations.blipName)
        EndTextCommandSetBlipName(blip)
    end
end

-- Initialize dump locations
if Config.DumpLocations.enabled then
    if Config.System == "textui" then
        -- Set up text UI zones for dumping
        for locationId, location in pairs(Config.DumpLocations.locations) do
            lib.zones.sphere({
                coords = location.coords,
                radius = location.radius,
                debug = Config.Debug,
                onEnter = function()
                    isInDumpZone = true
                    Config.ShowTextUI("[E] Dump Body")
                end,
                onExit = function()
                    isInDumpZone = false
                    Config.HideTextUI()
                end
            })
        end
        
        -- Handle dump zone interactions
        CreateThread(function()
            while true do
                Wait(0)
                if isInDumpZone and IsControlJustReleased(0, 38) then
                    attemptDumpBodyBag()
                end
            end
        end)
    elseif Config.System == "qb-target" or Config.System == "ox_target" then
        -- For ox_target and qb-target, we only need to track if player is in dump zone
        -- The dump button will be on the coffin entity itself
        for locationId, location in pairs(Config.DumpLocations.locations) do
            lib.zones.sphere({
                coords = location.coords,
                radius = location.radius,
                debug = Config.Debug,
                onEnter = function()
                    isInDumpZone = true
                end,
                onExit = function()
                    isInDumpZone = false
                end
            })
        end
    end
end

-- Initialize bury locations
if Config.BuryLocations.enabled then
    if Config.System == "textui" then
        -- Set up text UI zones for burying
        for locationId, location in pairs(Config.BuryLocations.locations) do
            lib.zones.sphere({
                coords = location.coords,
                radius = location.radius,
                debug = Config.Debug,
                onEnter = function()
                    isInBuryZone = true
                    Config.ShowTextUI("[E] Bury the body")
                end,
                onExit = function()
                    isInBuryZone = false
                    Config.HideTextUI()
                end
            })
        end
        
        -- Handle bury zone interactions
        CreateThread(function()
            while true do
                Wait(0)
                if isInBuryZone and IsControlJustPressed(0, 38) then
                    attemptBuryBody()
                end
            end
        end)
    elseif Config.System == "qb-target" or Config.System == "ox_target" then
        -- For ox_target and qb-target, we only need to track if player is in bury zone
        -- The bury button will be on the bodybag/coffin entity itself
        for locationId, location in pairs(Config.BuryLocations.locations) do
            lib.zones.sphere({
                coords = location.coords,
                radius = location.radius,
                debug = Config.Debug,
                onEnter = function()
                    isInBuryZone = true
                end,
                onExit = function()
                    isInBuryZone = false
                end
            })
        end
    end
end

-- Bury body event handler
RegisterNetEvent("flake_bodybag:burybody")
AddEventHandler("flake_bodybag:burybody", function()
    attemptBuryBody()
end)

-- Attempt to bury a body
function attemptBuryBody()
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)

    -- Find nearby player
    local targetPlayer, targetDistance = getClosestPlayerWithin(Config.CheckDistance)
    if not targetPlayer then
        Config.Notify("No player nearby to bury!", "error")
        return
    end

    local targetServerId = GetPlayerServerId(targetPlayer)

    -- Check if target is in bodybag
    local isTargetBagged = lib.callback.await("flake_bodybag:isTargetBagged", false, targetServerId)
    if not isTargetBagged then
        Config.Notify("That player is not in a bodybag!", "error")
        return
    end

    -- Check if player has shovel (if required)
    if Config.Shovel.required and not HasRequiredItem(Config.Shovel.item, 1) then
        Config.Notify("You need a shovel!", "error")
        return
    end

    -- Start burying animation
    local success = lib.progressBar({
        duration = Config.Burying.time,
        label = Config.Burying.label,
        useWhileDead = Config.Burying.useWhileDead,
        canCancel = Config.Burying.canCancel,
        anim = Config.Burying.anim,
        prop = Config.Burying.prop,
        disable = Config.Burying.disable
    })

    if not success then
        Config.Notify("Bury was canceled.", "error")
        return
    end

    -- Trigger server event to handle burial (server will validate shovel again and send notification)
    TriggerServerEvent("flake_bodybag:serverBuryPlayer", targetServerId)
end

-- Dump body event handler
RegisterNetEvent("flake_bodybag:dumpBodyBag")
AddEventHandler("flake_bodybag:dumpBodyBag", function()
    attemptDumpBodyBag()
end)

-- Attempt to dump a body
function attemptDumpBodyBag()
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)

    -- Find nearby player
    local targetPlayer, targetDistance = getClosestPlayerWithin(Config.CheckDistance)
    if not targetPlayer then
        Config.Notify("No player nearby to dump!", "error")
        return
    end

    local targetServerId = GetPlayerServerId(targetPlayer)

    -- Check if target is in coffin
    local isInCoffin = Player(targetServerId).state.coffinNetId ~= nil
    if not isInCoffin then
        Config.Notify("That player is not in a coffin!", "error")
        return
    end

    -- Start pushing coffin animation
    local success = lib.progressBar({
        duration = Config.PushCoffin.time,
        label = Config.PushCoffin.label,
        useWhileDead = Config.PushCoffin.useWhileDead,
        canCancel = Config.PushCoffin.canCancel,
        anim = Config.PushCoffin.anim,
        disable = Config.PushCoffin.disable
    })

    if not success then
        Config.Notify("Dump canceled.", "error")
        return
    end

    -- Finish dumping process
    TriggerServerEvent("flake_bodybag:serverFinishDump", targetServerId)
end

-- Bodybag entity management events
RegisterNetEvent("flake_bodybag:AddBodybag")
AddEventHandler("flake_bodybag:AddBodybag", function(netId)
    if not IsNetworkIdValid(netId) then return end
    
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(entity) then return end
    
    OnBodybagCreated(entity)
end)

RegisterNetEvent("flake_bodybag:AddBodybagTargetOptions")
AddEventHandler("flake_bodybag:AddBodybagTargetOptions", function(netIds)
    local validNetIds = RemoveInvalidNetworkIds(netIds)
    if #validNetIds == 0 then return end
    
    Wait(100)
    
    -- Set up entity properties
    for _, netId in ipairs(validNetIds) do
        local entity = NetworkGetEntityFromNetworkId(netId)
        if DoesEntityExist(entity) then
            if NetworkGetEntityOwner(entity) == PlayerId() then
                PlaceObjectOnGroundProperly(entity)
            end
            FreezeEntityPosition(entity, true)
        end
    end
    
    AddRemoveBodybagOption(validNetIds)
end)

RegisterNetEvent("flake_bodybag:RemoveBodybag")
AddEventHandler("flake_bodybag:RemoveBodybag", function()
    OnBodybagRemoved()
end)

RegisterNetEvent("flake_bodybag:RemoveBodybagCoffin")
AddEventHandler("flake_bodybag:RemoveBodybagCoffin", function()
    OnBodybagCoffinRemoved()
end)

-- Entity state handlers
function OnBodybagCreated(entity)
    local playerPed = PlayerPedId()
    SetEntityVisible(playerPed, false, 0)
    SetEntityCollision(playerPed, false, true)
    FreezeEntityPosition(playerPed, true)
end

function OnBodybagRemoved()
    local playerPed = PlayerPedId()
    SetEntityCollision(playerPed, true, true)
    SetEntityVisible(playerPed, true, 0)
    FreezeEntityPosition(playerPed, false)
end

function OnBodybagCoffinRemoved()
    local playerPed = PlayerPedId()
    SetEntityCollision(playerPed, false, true)
    SetEntityVisible(playerPed, false, 0)
    FreezeEntityPosition(playerPed, true)
end

-- Target system integration
function AddRemoveBodybagOption(netIds)
    if GetResourceState("ox_target") == "started" then
        -- Add ox_target options
        exports.ox_target:addEntity(netIds, {
            {
                icon = "fas fa-cross",
                label = "Bury Body",
                distance = Config.Distance,
                canInteract = function(entity)
                    -- Only show if in bury zone and has shovel (if required)
                    if not isInBuryZone then
                        return false
                    end
                    if Config.Shovel.required then
                        return HasRequiredItem(Config.Shovel.item)
                    end
                    return true
                end,
                onSelect = function(data)
                    TriggerEvent("flake_bodybag:burybody")
                end
            },
            {
                icon = "fas fa-trash-can-arrow-up",
                label = Config.NotificationMessages.BodybagRemove,
                distance = Config.Distance,
                onSelect = function(data)
                    AttemptRemoveBodybag(data.entity)
                end
            },
            {
                icon = "fas fa-box",
                label = "Place in Coffin",
                distance = Config.Distance,
                onSelect = function(data)
                    -- Get the player in this bodybag
                    local bodybagNetId = NetworkGetNetworkIdFromEntity(data.entity)
                    TriggerServerEvent("flake_bodybag:requestCoffinPlacement", bodybagNetId)
                end
            }
        })
    elseif GetResourceState("qb-target") == "started" then
        -- Add qb-target options
        exports['qb-target']:AddTargetEntity(netIds, {
            options = {
                {
                    icon = "fas fa-cross",
                    label = "Bury Body",
                    action = function(entity)
                        if not isInBuryZone then
                            Config.Notify("You must be at a burial location!", "error")
                            return
                        end
                        if Config.Shovel.required and not HasRequiredItem(Config.Shovel.item) then
                            Config.Notify("You need a shovel!", "error")
                            return
                        end
                        TriggerEvent("flake_bodybag:burybody")
                    end
                },
                {
                    icon = "fas fa-trash-can-arrow-up",
                    label = Config.NotificationMessages.BodybagRemove,
                    action = function(entity)
                        AttemptRemoveBodybag(entity)
                    end
                },
                {
                    icon = "fas fa-box",
                    label = "Place in Coffin",
                    action = function(entity)
                        -- Get the player in this bodybag
                        local bodybagNetId = NetworkGetNetworkIdFromEntity(entity)
                        TriggerServerEvent("flake_bodybag:requestCoffinPlacement", bodybagNetId)
                    end
                }
            },
            distance = Config.Distance
        })
    end
end

-- Add coffin target options
RegisterNetEvent("flake_bodybag:AddCoffinTargetOptions")
AddEventHandler("flake_bodybag:AddCoffinTargetOptions", function(netId, targetId)
    if type(netId) ~= "number" then return end

    Wait(100)

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(entity) then return end

    -- Set up entity properties
    if NetworkGetEntityOwner(entity) == PlayerId() then
        PlaceObjectOnGroundProperly(entity)
    end
    FreezeEntityPosition(entity, true)

    -- Add target options
    if GetResourceState("ox_target") == "started" then
        exports.ox_target:addEntity(netId, {
            {
                icon = "fas fa-water",
                label = "Dump Coffin in Ocean",
                distance = Config.Distance,
                canInteract = function(entity)
                    return isInDumpZone
                end,
                onSelect = function(data)
                    TriggerEvent("flake_bodybag:dumpBodyBag")
                end
            },
            {
                icon = "fas fa-box-open",
                label = "Take out of Coffin",
                distance = Config.Distance,
                onSelect = function(data)
                    local coffinNetId = NetworkGetNetworkIdFromEntity(data.entity)
                    TriggerServerEvent("flake_bodybag:AttemptRemoveCoffin", coffinNetId)
                end
            }
        })
    elseif GetResourceState("qb-target") == "started" then
        exports['qb-target']:AddTargetEntity(netId, {
            options = {
                {
                    icon = "fas fa-water",
                    label = "Dump Coffin in Ocean",
                    action = function(entity)
                        if isInDumpZone then
                            TriggerEvent("flake_bodybag:dumpBodyBag")
                        else
                            Config.Notify("You must be at a dump location!", "error")
                        end
                    end
                },
                {
                    icon = "fas fa-box-open",
                    label = "Take out of Coffin",
                    action = function(entity)
                        local coffinNetId = NetworkGetNetworkIdFromEntity(entity)
                        TriggerServerEvent("flake_bodybag:AttemptRemoveCoffin", coffinNetId)
                    end
                }
            },
            distance = Config.Distance
        })
    end
end)

-- Attempt to remove bodybag
function AttemptRemoveBodybag(entity)
    local netId = NetworkGetNetworkIdFromEntity(entity)
    
    -- Start removal animation
    local success = lib.progressBar({
        duration = Config.RemoveBodyBag.time,
        label = Config.RemoveBodyBag.label,
        useWhileDead = Config.RemoveBodyBag.useWhileDead,
        canCancel = Config.RemoveBodyBag.canCancel,
        anim = Config.RemoveBodyBag.anim,
        disable = Config.RemoveBodyBag.disable
    })
    
    if not success then
        Config.Notify("Stopped Un-Bagging.", "error")
        return
    end
    
    TriggerServerEvent("flake_bodybag:AttemptRemoveBodybag", netId)
end

-- Bodybag item usage events
RegisterNetEvent("flake_bodybag:UseBodybagItem")
AddEventHandler("flake_bodybag:UseBodybagItem", function()
    -- Disable item usage if ox_target or qb-target is enabled
    if Config.System == "ox_target" or Config.System == "qb-target" then
        Config.Notify("Use the target system to bag players!", "error")
        return
    end

    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)

    -- Find nearby player
    local targetPlayer, targetDistance = getClosestPlayerWithin(Config.CheckDistance)
    if not targetPlayer then
        Config.Notify("No player nearby!", "error")
        return
    end

    local targetPed = GetPlayerPed(targetPlayer)
    local targetServerId = GetPlayerServerId(targetPlayer)
    local sourceServerId = GetPlayerServerId(PlayerId())

    -- Prevent self-targeting
    if targetServerId == sourceServerId then
        Config.Notify("No dead player nearby.", "error")
        return
    end

    -- Check if target is dead using the helper function
    local isDead = IsPlayerDead(targetServerId)

    if not isDead then
        Config.Notify("That player is not dead.", "error")
        return
    end

    -- Check if player has bodybag item (if required)
    if Config.BodyBagItem.Enabled and not HasRequiredItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount or 1) then
        Config.Notify("You need a bodybag!", "error")
        return
    end

    -- Start bagging animation
    local success = lib.progressBar({
        duration = Config.BodyBag.time,
        label = Config.BodyBag.label,
        useWhileDead = Config.BodyBag.useWhileDead,
        canCancel = Config.BodyBag.canCancel,
        anim = Config.BodyBag.anim,
        disable = Config.BodyBag.disable
    })

    if not success then
        Config.Notify("Stopped Bagging.", "error")
        return
    end

    TriggerServerEvent("flake_bodybag:AttemptUseBodybag", targetServerId)
end)

-- Coffin placement from bodybag entity
RegisterNetEvent("flake_bodybag:clientCoffinPlacementFromBag")
AddEventHandler("flake_bodybag:clientCoffinPlacementFromBag", function(targetServerId)
    local targetPlayer = GetPlayerFromServerId(targetServerId)
    if not targetPlayer or targetPlayer == -1 then
        Config.Notify("Player not found!", "error")
        return
    end

    local targetPed = GetPlayerPed(targetPlayer)
    if not DoesEntityExist(targetPed) then
        Config.Notify("Player not found!", "error")
        return
    end

    -- Use the coffin placement handler
    HandleCoffinPlacement(targetServerId, targetPed)
end)

-- Coffin item usage event
RegisterNetEvent("flake_bodybag:UseCoffinItem")
AddEventHandler("flake_bodybag:UseCoffinItem", function()
    -- Disable item usage if ox_target or qb-target is enabled
    if Config.System == "ox_target" or Config.System == "qb-target" then
        Config.Notify("Use the target system to place coffins!", "error")
        return
    end

    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)

    -- Find nearby player
    local targetPlayer, targetDistance = getClosestPlayerWithin(Config.CheckDistance)
    if not targetPlayer then
        Config.Notify("No player nearby!", "error")
        return
    end

    local targetPed = GetPlayerPed(targetPlayer)
    local targetServerId = GetPlayerServerId(targetPlayer)
    local sourceServerId = GetPlayerServerId(PlayerId())

    -- Prevent self-targeting
    if targetServerId == sourceServerId then
        Config.Notify("No dead player nearby.", "error")
        return
    end

    -- Check if target is dead using the helper function
    local isDead = IsPlayerDead(targetServerId)

    if not isDead then
        Config.Notify("That player is not dead.", "error")
        return
    end

    -- Check if target is in bodybag
    local inBag = lib.callback.await("flake_bodybag:isTargetBagged", false, targetServerId)
    if not inBag then
        Config.Notify("That player is not in a bodybag!", "error")
        return
    end

    -- Use the coffin placement handler
    HandleCoffinPlacement(targetServerId, targetPed)
end)

-- Gulag integration
RegisterNetEvent("flake_bodybag:useBodyBagGulag")
AddEventHandler("flake_bodybag:useBodyBagGulag", function()
    -- Disable item usage if ox_target or qb-target is enabled
    if Config.System == "ox_target" or Config.System == "qb-target" then
        Config.Notify("Use the target system to bag players!", "error")
        return
    end

    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)

    -- Find nearby player
    local targetPlayer, targetDistance = getClosestPlayerWithin(Config.CheckDistance)
    if not targetPlayer then
        Config.Notify("No player nearby!", "error")
        return
    end

    local targetPed = GetPlayerPed(targetPlayer)
    local targetServerId = GetPlayerServerId(targetPlayer)
    local sourceServerId = GetPlayerServerId(PlayerId())

    -- Prevent self-targeting
    if targetServerId == sourceServerId then
        Config.Notify("No dead player nearby.", "error")
        return
    end

    -- Check if target is dead using the helper function
    local isDead = IsPlayerDead(targetServerId)

    if not isDead then
        Config.Notify("That player is not dead.", "error")
        return
    end

    -- Start bagging animation
    local success = lib.progressBar({
        duration = Config.BodyBag.time,
        label = Config.BodyBag.label,
        useWhileDead = Config.BodyBag.useWhileDead,
        canCancel = Config.BodyBag.canCancel,
        anim = Config.BodyBag.anim,
        disable = Config.BodyBag.disable
    })

    if not success then
        Config.Notify("Stopped Bagging.", "error")
        return
    end

    -- Send to gulag
    TriggerServerEvent("flake_bodybag:bagAndGulag",
        GetPlayerServerId(PlayerId()),
        targetServerId,
        Config.GulagTime,
        "Body Bagged"
    )
end)

-- Helper functions
function HasRequiredItem(itemName, amount)
    amount = amount or 1

    -- Check if ox_inventory is available (works for ESX, QB, QBX with ox_inventory)
    if GetResourceState("ox_inventory") == "started" then
        local count = exports.ox_inventory:Search('count', itemName)
        return count >= amount
    end

    -- Fallback for QB-Core without ox_inventory
    if GetResourceState(Config.Framework.qb.ResourceName) == "started" then
        local QBCore = exports[Config.Framework.qb.ResourceName]:GetCoreObject()
        local PlayerData = QBCore.Functions.GetPlayerData()
        if PlayerData and PlayerData.items then
            local itemCount = 0
            for _, item in pairs(PlayerData.items) do
                if item and item.name == itemName then
                    itemCount = itemCount + (item.amount or 0)
                end
            end
            return itemCount >= amount
        end
    end

    -- Fallback for ESX without ox_inventory (legacy)
    if GetResourceState(Config.Framework.esx.ResourceName) == "started" then
        -- For legacy ESX, we need to use a callback
        -- Since we can't do async here, return true and let server validate
        return true
    end

    -- Default: let server validate
    return true
end

function RemoveItem(itemName, amount)
    amount = amount or 1
    TriggerServerEvent("flake_bodybag:serverRemoveItem", itemName, amount)
end

function getClosestPlayerWithin(maxDistance)
    if FrameworkName == "esx" then
        local playerId, distance = Framework.Game.GetClosestPlayer()
        if playerId ~= -1 and distance <= maxDistance then
            return playerId, distance
        end
        return nil, nil
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local players = Framework.Functions.GetPlayersFromCoords(playerCoords, maxDistance)
        
        if #players > 0 then
            local targetPlayer = players[1]
            local targetPed = GetPlayerPed(targetPlayer)
            local distance = #(playerCoords - GetEntityCoords(targetPed))
            
            if distance <= maxDistance then
                return targetPlayer, distance
            end
        end
        return nil, nil
    end
    return nil, nil
end

function IsNetworkIdValid(netId)
    local startTime = GetGameTimer()
    while not NetworkDoesNetworkIdExist(netId) do
        if GetGameTimer() - startTime >= 1000 then
            break
        end
        Wait(0)
    end
    return NetworkDoesNetworkIdExist(netId)
end

function RemoveInvalidNetworkIds(netIds)
    local validNetIds = {}
    
    if type(netIds) == "number" then
        netIds = {netIds}
    end
    
    for _, netId in ipairs(netIds) do
        if IsNetworkIdValid(netId) then
            table.insert(validNetIds, netId)
        end
    end
    
    return validNetIds
end

-- Initialize command suggestions
CreateThread(function()
    if Config.CKCommand and Config.CKCommand ~= "" then
        TriggerEvent("chat:addSuggestion",
            "/" .. Config.CKCommand,
            "kill a player character permanently",
            {
                {name = "id", help = "The ID of the target player to CK"}
            }
        )
    end
    if Config.UnCKCommand and Config.UnCKCommand ~= "" then
        TriggerEvent("chat:addSuggestion",
            "/" .. Config.UnCKCommand,
            "Revive a wrongfully CKed character (admin only)",
            {
                {name = "name", help = "Optional: filter by character name"}
            }
        )
    end
end)

-- Show list of CKed characters for admin to select and restore
RegisterNetEvent("flake_bodybag:showCkedList")
AddEventHandler("flake_bodybag:showCkedList", function(characters)
    if not characters or #characters == 0 then
        lib.notify({
            description = 'No CKed characters found',
            type = 'info',
            position = 'center-right'
        })
        return
    end

    table.sort(characters, function(a, b)
        local nameA = (a.firstname or "") .. " " .. (a.lastname or "")
        local nameB = (b.firstname or "") .. " " .. (b.lastname or "")
        return nameA < nameB
    end)

    local menuOptions = {}
    for _, char in ipairs(characters) do
        local fullName = (char.firstname or "Unknown") .. " " .. (char.lastname or "Unknown")
        local charId = char.id
        table.insert(menuOptions, {
            title = fullName,
            description = "CK'd on: " .. (char.ck_date or "Unknown") .. " | By: " .. (char.ck_by or "Unknown"),
            icon = 'user-xmark',
            onSelect = function()
                local alert = lib.alertDialog({
                    header = 'Confirm UnCK',
                    content = string.format('Are you sure you want to unCK **%s**?\n\nThis will restore their character and all vehicles.', fullName),
                    centered = true,
                    cancel = true,
                    labels = {
                        confirm = 'CONFIRM',
                        cancel = 'CANCEL'
                    }
                })
                if alert == 'confirm' then
                    TriggerServerEvent('flake_bodybag:enableCharacter', charId)
                end
            end
        })
    end

    lib.registerContext({
        id = 'flake_bodybag_unck_menu',
        title = 'CKed Characters (' .. #characters .. ')',
        options = menuOptions
    })

    lib.showContext('flake_bodybag_unck_menu')
end)

-- Coffin placement handler (defined early so it can be used by events)
function HandleCoffinPlacement(targetServerId, targetPed)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local targetCoords = GetEntityCoords(targetPed)

    if #(playerCoords - targetCoords) > Config.CheckDistance then
        Config.Notify("They are too far away!", "error")
        return
    end

    -- Check if target is already in coffin
    local isInCoffin = Player(targetServerId).state.coffinNetId ~= nil
    if isInCoffin then
        Config.Notify("That player is already in a coffin!", "error")
        return
    end

    -- Check if target is in bodybag
    local inBag = lib.callback.await("flake_bodybag:isTargetBagged", false, targetServerId)
    if not inBag then
        Config.Notify("That player is not in a bodybag!", "error")
        return
    end

    -- Check if player has coffin (if required)
    if Config.CoffinItem.required and not HasRequiredItem(Config.CoffinItem.item, 1) then
        Config.Notify("You need a coffin!", "error")
        return
    end

    -- Start coffin placement animation
    local success = lib.progressBar({
        duration = Config.Coffin.time,
        label = Config.Coffin.label,
        useWhileDead = Config.Coffin.useWhileDead,
        canCancel = Config.Coffin.canCancel,
        anim = Config.Coffin.anim,
        disable = Config.Coffin.disable
    })

    if not success then
        Config.Notify("Coffin placement canceled.", "error")
        return
    end

    -- Replace bodybag with coffin (server will validate again and remove item)
    TriggerServerEvent("flake_bodybag:serverReplaceWithCoffin", targetServerId)
end

-- Helper function to check if a player is dead
function IsPlayerDead(targetServerId)
    -- Check Wasabi Ambulance
    if GetResourceState("wasabi_ambulance") == "started" then
        local success, result = pcall(function()
            return exports.wasabi_ambulance:isPlayerDead(targetServerId)
        end)
        if success and result then return true end
    end

    -- Check AK47 AmbulanceJob
    if GetResourceState("ak47_ambulancejob") == "started" then
        local success, result = pcall(function()
            return exports.ak47_ambulancejob:IsPlayerDead(targetServerId)
        end)
        if success and result then return true end
    end

    -- Check AK47 QB AmbulanceJob
    if GetResourceState("ak47_qb_ambulancejob") == "started" then
        local success, result = pcall(function()
            return exports.ak47_qb_ambulancejob:IsPlayerDead(targetServerId)
        end)
        if success and result then return true end
    end

    -- Check Player State Bag (used by many ambulance scripts including qb-ambulancejob)
    local playerState = Player(targetServerId).state
    if playerState then
        -- Check for 'dead' state (string or boolean)
        if playerState.dead then
            if type(playerState.dead) == "string" then
                if playerState.dead == "dead" or playerState.dead == "laststand" then
                    return true
                end
            else
                if playerState.dead == true then
                    return true
                end
            end
        end

        -- Check for QBCore-specific state bags (qb-ambulancejob compatibility)
        if playerState.isDead == true or playerState.isLaststand == true then
            return true
        end

        -- Check for 'laststand' state
        if playerState.laststand == true or playerState.inlaststand == true then
            return true
        end
    end

    -- Fallback to native ped checks
    local playerId = GetPlayerFromServerId(targetServerId)
    if playerId and playerId ~= -1 then
        local targetPed = GetPlayerPed(playerId)
        if DoesEntityExist(targetPed) then
            return IsPedDeadOrDying(targetPed, true) or IsEntityDead(targetPed)
        end
    end

    return false
end

-- Setup global player targeting
if Config.System == "ox_target" then
    CreateThread(function()
        Wait(2000) -- Wait for ox_target to load

        exports.ox_target:addGlobalPlayer({
            {
                name = "bodybag_player",
                icon = "fas fa-user-injured",
                label = "Body Bag Player",
                distance = Config.Distance,
                canInteract = function(entity, distance, coords, name, bone)
                    local playerId = NetworkGetPlayerIndexFromPed(entity)
                    if playerId == -1 or playerId == PlayerId() then return false end

                    local targetServerId = GetPlayerServerId(playerId)
                    if not targetServerId or targetServerId == 0 then return false end

                    -- Check if already in bodybag
                    local isInBodybag = Player(targetServerId).state.bodybagNetId ~= nil
                    if isInBodybag then return false end

                    -- Check if already in coffin
                    local isInCoffin = Player(targetServerId).state.coffinNetId ~= nil
                    if isInCoffin then return false end

                    -- Check if target is dead
                    local isDead = IsPlayerDead(targetServerId)
                    if not isDead then return false end

                    return true
                end,
                onSelect = function(data)
                    local playerId = NetworkGetPlayerIndexFromPed(data.entity)
                    if playerId ~= -1 then
                        local targetServerId = GetPlayerServerId(playerId)

                        -- Check if player has bodybag item (if required)
                        if Config.BodyBagItem.Enabled and not HasRequiredItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount or 1) then
                            Config.Notify("You need a bodybag!", "error")
                            return
                        end

                        -- Play progress bar and animation
                        local success = lib.progressBar({
                            duration = Config.BodyBag.time,
                            label = Config.BodyBag.label,
                            useWhileDead = Config.BodyBag.useWhileDead,
                            canCancel = Config.BodyBag.canCancel,
                            anim = Config.BodyBag.anim,
                            disable = Config.BodyBag.disable
                        })

                        if not success then
                            Config.Notify("Stopped Bagging.", "error")
                            return
                        end

                        TriggerServerEvent("flake_bodybag:AttemptUseBodybag", targetServerId)
                    end
                end
            },
            {
                name = "place_in_coffin",
                icon = "fas fa-box",
                label = "Place in Coffin",
                distance = Config.Distance,
                canInteract = function(entity, distance, coords, name, bone)
                    local playerId = NetworkGetPlayerIndexFromPed(entity)
                    if playerId == -1 or playerId == PlayerId() then return false end

                    local targetServerId = GetPlayerServerId(playerId)
                    if not targetServerId or targetServerId == 0 then return false end

                    -- Check if in bodybag
                    local isInBodybag = Player(targetServerId).state.bodybagNetId ~= nil
                    if not isInBodybag then return false end

                    -- Don't show if already in coffin
                    local isInCoffin = Player(targetServerId).state.coffinNetId ~= nil
                    if isInCoffin then return false end

                    -- Check if target is dead
                    local isDead = IsPlayerDead(targetServerId)
                    if not isDead then return false end

                    return true
                end,
                onSelect = function(data)
                    local playerId = NetworkGetPlayerIndexFromPed(data.entity)
                    if playerId ~= -1 then
                        local targetServerId = GetPlayerServerId(playerId)
                        HandleCoffinPlacement(targetServerId, data.entity)
                    end
                end
            }
        })
    end)
elseif Config.System == "qb-target" then
    CreateThread(function()
        Wait(2000) -- Wait for qb-target to load

        exports['qb-target']:AddGlobalPlayer({
            options = {
                {
                    icon = "fas fa-user-injured",
                    label = "Body Bag Player",
                    action = function(entity)
                        local playerId = NetworkGetPlayerIndexFromPed(entity)
                        if playerId ~= -1 then
                            local targetServerId = GetPlayerServerId(playerId)

                            -- Check if player has bodybag item (if required)
                            if Config.BodyBagItem.Enabled and not HasRequiredItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount or 1) then
                                Config.Notify("You need a bodybag!", "error")
                                return
                            end

                            -- Play progress bar and animation
                            local success = lib.progressBar({
                                duration = Config.BodyBag.time,
                                label = Config.BodyBag.label,
                                useWhileDead = Config.BodyBag.useWhileDead,
                                canCancel = Config.BodyBag.canCancel,
                                anim = Config.BodyBag.anim,
                                disable = Config.BodyBag.disable
                            })

                            if not success then
                                Config.Notify("Stopped Bagging.", "error")
                                return
                            end

                            TriggerServerEvent("flake_bodybag:AttemptUseBodybag", targetServerId)
                        end
                    end,
                    canInteract = function(entity)
                        local playerId = NetworkGetPlayerIndexFromPed(entity)
                        if playerId == -1 or playerId == PlayerId() then return false end

                        local targetServerId = GetPlayerServerId(playerId)
                        if not targetServerId or targetServerId == 0 then return false end

                        local isInBodybag = Player(targetServerId).state.bodybagNetId ~= nil
                        if isInBodybag then return false end

                        local isInCoffin = Player(targetServerId).state.coffinNetId ~= nil
                        if isInCoffin then return false end

                        local isDead = IsPlayerDead(targetServerId)
                        if not isDead then return false end

                        return true
                    end
                },
                {
                    icon = "fas fa-box",
                    label = "Place in Coffin",
                    action = function(entity)
                        local playerId = NetworkGetPlayerIndexFromPed(entity)
                        if playerId ~= -1 then
                            local targetServerId = GetPlayerServerId(playerId)
                            HandleCoffinPlacement(targetServerId, entity)
                        end
                    end,
                    canInteract = function(entity)
                        local playerId = NetworkGetPlayerIndexFromPed(entity)
                        if playerId == -1 or playerId == PlayerId() then return false end

                        local targetServerId = GetPlayerServerId(playerId)
                        if not targetServerId or targetServerId == 0 then return false end

                        local isInBodybag = Player(targetServerId).state.bodybagNetId ~= nil
                        if not isInBodybag then return false end

                        local isInCoffin = Player(targetServerId).state.coffinNetId ~= nil
                        if isInCoffin then return false end

                        local isDead = IsPlayerDead(targetServerId)
                        if not isDead then return false end

                        return true
                    end
                }
            },
            distance = Config.Distance
        })
    end)
end

-- Note: Dead player tracking is now handled by addGlobalPlayer above
-- No need for manual tracking threads or zone management