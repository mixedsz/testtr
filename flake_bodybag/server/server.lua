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

-- Get player identifier by type (steam, discord, license)
local function GetPlayerIdentifier(playerId, idType)
    local identifiers = GetPlayerIdentifiers(playerId)
    for _, identifier in pairs(identifiers) do
        if string.find(identifier, idType .. ":") then
            return identifier
        end
    end
    return "Not Found"
end

-- Discord webhook logging
local function SendDiscordLog(color, title, message, footer)
    if not (Config.Logs and Config.Logs.enable and Config.Logs.webhook and Config.Logs.webhook ~= "") then
        return
    end

    local embeds = {
        {
            color = color,
            title = "**" .. title .. "**",
            description = message,
            footer = { text = footer }
        }
    }

    PerformHttpRequest(
        Config.Logs.webhook,
        function(err, text, headers)
            if Config.Debug then
                print("[flake_bodybag] Discord Webhook ERR:", err)
            end
        end,
        "POST",
        json.encode({
            username = title,
            embeds = embeds
        }),
        {["Content-Type"] = "application/json"}
    )
end

-- Register broadcast event
RegisterServerEvent("flake_bodybag:Server:Broadcast")
AddEventHandler("flake_bodybag:Server:Broadcast", function(title, message, bottomMessage, time)
    TriggerClientEvent("flake_bodybag:Client:Broadcast", -1, title, message, bottomMessage, time)
end)

-- Check if player is admin
local function IsPlayerAdmin(playerId)
    if FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(playerId)
        if player then
            local group = player.getGroup()
            if group then
                for _, adminGroup in ipairs(Config.AdminGroups) do
                    if string.lower(group) == string.lower(adminGroup) then
                        return true
                    end
                end
            end
        end
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        for _, adminGroup in ipairs(Config.AdminGroups) do
            if Framework.Functions.HasPermission(playerId, adminGroup) then
                return true
            end
        end
    end
    return false
end

-- Save full CK backup before deletion so it can be restored via /unck
local function SaveCKBackup(charIdentifier, charCitizenId, framework, firstName, lastName, adminName, ckTimestamp, callback)
    if not Config.DeleteCharacter then
        if callback then callback() end
        return
    end

    local function doBackup(charResult, vehicleResults)
        local identifier = (framework == "esx") and charIdentifier or nil
        local citizenid = (framework ~= "esx") and charCitizenId or nil
        exports.oxmysql:execute(
            "INSERT INTO `ck_backup` (identifier, citizenid, framework, firstname, lastname, character_data, vehicle_data, ck_date, ck_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            {identifier, citizenid, framework, firstName, lastName, json.encode(charResult or {}), json.encode(vehicleResults or {}), ckTimestamp, adminName},
            function()
                if Config.Debug then
                    print(string.format("[flake_bodybag] CK backup saved for %s %s", firstName, lastName))
                end
                if callback then callback() end
            end
        )
    end

    if framework == "esx" and charIdentifier then
        exports.oxmysql:fetch(
            string.format("SELECT * FROM `%s` WHERE identifier = ? LIMIT 1", Config.ESXUsersTable),
            {charIdentifier},
            function(charResults)
                local charResult = charResults and charResults[1] or nil
                if Config.DeletePlayerOwnedVehicle then
                    exports.oxmysql:fetch(
                        string.format("SELECT * FROM `%s` WHERE owner = ?", Config.ESXVehiclesTable),
                        {charIdentifier},
                        function(vehicleResults)
                            doBackup(charResult, vehicleResults)
                        end
                    )
                else
                    doBackup(charResult, {})
                end
            end
        )
    elseif (framework == "qbx" or framework == "qb") and charCitizenId then
        exports.oxmysql:fetch(
            string.format("SELECT * FROM `%s` WHERE citizenid = ? LIMIT 1", Config.QBCorePlayersTable),
            {charCitizenId},
            function(charResults)
                local charResult = charResults and charResults[1] or nil
                if Config.DeletePlayerOwnedVehicle then
                    exports.oxmysql:fetch(
                        string.format("SELECT * FROM `%s` WHERE citizenid = ?", Config.QBCoreVehiclesTable),
                        {charCitizenId},
                        function(vehicleResults)
                            doBackup(charResult, vehicleResults)
                        end
                    )
                else
                    doBackup(charResult, {})
                end
            end
        )
    else
        if callback then callback() end
    end
end

-- Handle player removal and cleanup
local function HandlePlayerRemoval(sourceId, targetId, actionType)
    -- Input validation
    if not sourceId or not targetId then
        if Config.Debug then print("[flake_bodybag] Invalid parameters in HandlePlayerRemoval") end
        return false
    end

    if not GetPlayerName(sourceId) or GetPlayerEndpoint(sourceId) == nil then
        if Config.Debug then print("[flake_bodybag] Invalid source player in HandlePlayerRemoval") end
        return false
    end

    if not GetPlayerName(targetId) then
        if Config.Debug then print("[flake_bodybag] Invalid target player in HandlePlayerRemoval") end
        return false
    end

    if sourceId == targetId then
        if Config.Debug then print("[flake_bodybag] Source cannot target themselves") end
        return false
    end

    -- Get current timestamp and player identifiers
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    
    local sourceIdentifiers = {
        steam = GetPlayerIdentifier(sourceId, "steam"),
        discord = GetPlayerIdentifier(sourceId, "discord"),
        license = GetPlayerIdentifier(sourceId, "license")
    }
    
    local targetIdentifiers = {
        steam = GetPlayerIdentifier(targetId, "steam"),
        discord = GetPlayerIdentifier(targetId, "discord"),
        license = GetPlayerIdentifier(targetId, "license")
    }

    -- Initialize player names and framework player
    local sourceName = "Unknown"
    local targetName = "Unknown"
    local targetFirstName = "Unknown"
    local targetLastName = "Unknown"
    local targetFrameworkPlayer = nil

    -- Get framework-specific player data
    if FrameworkName == "esx" then
        local sourcePlayer = Framework.GetPlayerFromId(sourceId)
        local targetPlayer = Framework.GetPlayerFromId(targetId)
        targetFrameworkPlayer = targetPlayer

        if sourcePlayer then
            local firstName = sourcePlayer.get("firstName") or sourcePlayer.get("firstname")
            local lastName = sourcePlayer.get("lastName") or sourcePlayer.get("lastname")
            if firstName and lastName then
                sourceName = firstName .. " " .. lastName
            else
                sourceName = sourcePlayer.getName()
            end
        end

        if targetPlayer then
            local firstName = targetPlayer.get("firstName") or targetPlayer.get("firstname")
            local lastName = targetPlayer.get("lastName") or targetPlayer.get("lastname")
            if firstName and lastName then
                targetName = firstName .. " " .. lastName
                targetFirstName = firstName
                targetLastName = lastName
            else
                targetName = targetPlayer.getName()
            end
        end
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        local sourcePlayer = Framework.Functions.GetPlayer(sourceId)
        local targetPlayer = Framework.Functions.GetPlayer(targetId)
        targetFrameworkPlayer = targetPlayer

        if sourcePlayer and sourcePlayer.PlayerData and sourcePlayer.PlayerData.charinfo then
            sourceName = (sourcePlayer.PlayerData.charinfo.firstname or "Unknown") .. " " .. 
                        (sourcePlayer.PlayerData.charinfo.lastname or "Unknown")
        end

        if targetPlayer and targetPlayer.PlayerData and targetPlayer.PlayerData.charinfo then
            targetFirstName = targetPlayer.PlayerData.charinfo.firstname or "Unknown"
            targetLastName = targetPlayer.PlayerData.charinfo.lastname or "Unknown"
            targetName = targetFirstName .. " " .. targetLastName
        end
    end

    if not targetFrameworkPlayer then
        return
    end

    -- Get character identifier based on framework
    local characterIdentifier = nil
    local citizenId = nil
    if FrameworkName == "esx" then
        characterIdentifier = targetFrameworkPlayer.getIdentifier()
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        citizenId = targetFrameworkPlayer.PlayerData and targetFrameworkPlayer.PlayerData.citizenid
    end

    -- Prepare log message
    local logTitle, logType, logColor, kickMessage
    if actionType == "bury" then
        logTitle = "Bury Logs"
        logType = "**Burying a Player**"
        kickMessage = "Your character has been buried."
        logColor = 65280
    elseif actionType == "dump" then
        logTitle = "Dump Logs"
        logType = "**Dumping a Player**"
        kickMessage = "Your character has been killed."
        logColor = 12370112
    else
        logTitle = "CK Logs"
        logType = "**Character Kill**"
        kickMessage = "You have been CKed."
        logColor = 16711680
    end

    -- Format log message
    local logMessage = string.format([[
%s

Player (Character): **%s**
Steam: %s
Discord: %s
License: %s

Victim (Character): **%s**
Steam: %s
Discord: %s
License: %s

Time: **%s**]], 
        logType,
        sourceName, sourceIdentifiers.steam, sourceIdentifiers.discord, sourceIdentifiers.license,
        targetName, targetIdentifiers.steam, targetIdentifiers.discord, targetIdentifiers.license,
        timestamp
    )

    -- Send discord log
    SendDiscordLog(logColor, logTitle, logMessage, logTitle)

    -- Broadcast death announcement (only for bury and ck, not dump)
    if actionType ~= "dump" then
        TriggerEvent("flake_bodybag:Server:Broadcast",
            Config.FuneralAnnouncementTitle,
            "Unfortunately, we have lost " .. targetName,
            Config.FuneralAnnouncementBottomMessage,
            Config.FuneralAnnouncementTime
        )
    end

    -- Kick player
    DropPlayer(targetId, kickMessage)

    -- Handle framework-specific cleanup (only for bury, not dump)
    if actionType == "dump" then
        -- For dump, just kick the player without deleting anything
        if Config.Debug then
            print(string.format("[flake_bodybag] Player dumped in ocean - kicked but not deleted"))
        end
        return true
    end

    -- Only delete character/vehicles for bury and ck actions
    local function performDeletion()
        if FrameworkName == "esx" and characterIdentifier then
            -- ESX cleanup
            local function cleanupCharacter()
                if Config.DeleteCharacter then
                    exports.oxmysql:execute(
                        string.format("DELETE FROM %s WHERE identifier = ?", Config.ESXUsersTable),
                        {characterIdentifier},
                        function()
                            if Config.Debug then
                                print(string.format("[flake_bodybag] (ESX) Deleted player record for %s", characterIdentifier))
                            end
                        end
                    )
                end
            end

            if Config.DeletePlayerOwnedVehicle then
                exports.oxmysql:fetch(
                    string.format("SELECT plate, vehicle FROM %s WHERE owner = ?", Config.ESXVehiclesTable),
                    {characterIdentifier},
                    function(results)
                        -- Process vehicle results
                        if results and #results > 0 then
                            for _, vehicle in ipairs(results) do
                                local plate = vehicle.plate or "Unknown"
                                local vehicleData = json.decode(vehicle.vehicle or "{}")
                                local model = vehicleData and vehicleData.model and tostring(vehicleData.model) or "UnknownModel"

                                if Config.Debug then
                                    print(string.format("[flake_bodybag] (ESX) Deleting veh plate=%s, model=%s", plate, model))
                                end
                            end

                            -- Delete vehicles
                            exports.oxmysql:execute(
                                string.format("DELETE FROM %s WHERE owner = ?", Config.ESXVehiclesTable),
                                {characterIdentifier},
                                function()
                                    cleanupCharacter()
                                    if Config.Debug then
                                        print(string.format("[flake_bodybag] (ESX) Deleted vehicles for %s", characterIdentifier))
                                    end
                                end
                            )
                        else
                            -- No vehicles found, still cleanup character if configured
                            cleanupCharacter()
                        end
                    end
                )
            else
                cleanupCharacter()
            end
        elseif (FrameworkName == "qbx" or FrameworkName == "qb") and citizenId then
            -- QB/QBX cleanup
            local function cleanupCharacter()
                if Config.DeleteCharacter then
                    exports.oxmysql:execute(
                        string.format("DELETE FROM %s WHERE citizenid = ?", Config.QBCorePlayersTable),
                        {citizenId},
                        function()
                            if Config.Debug then
                                print(string.format("[flake_bodybag] (QBCore) Deleted player record for %s", citizenId))
                            end
                        end
                    )
                end
            end

            if Config.DeletePlayerOwnedVehicle then
                exports.oxmysql:fetch(
                    string.format("SELECT plate, mods FROM %s WHERE citizenid = ?", Config.QBCoreVehiclesTable),
                    {citizenId},
                    function(results)
                        if results and #results > 0 then
                            for _, vehicle in ipairs(results) do
                                local plate = vehicle.plate or "Unknown"
                                local vehicleData = json.decode(vehicle.mods or "{}")
                                local model = vehicleData and vehicleData.model and tostring(vehicleData.model) or "UnknownModel"

                                if Config.Debug then
                                    print(string.format("[flake_bodybag] (QBCore) Deleting veh plate=%s, model=%s", plate, model))
                                end
                            end

                            exports.oxmysql:execute(
                                string.format("DELETE FROM %s WHERE citizenid = ?", Config.QBCoreVehiclesTable),
                                {citizenId},
                                function()
                                    cleanupCharacter()
                                    if Config.Debug then
                                        print(string.format("[flake_bodybag] (QBCore) Deleted vehicles for %s", citizenId))
                                    end
                                end
                            )
                        end
                    end
                )
            else
                cleanupCharacter()
            end
        end
    end

    if actionType == "ck" and Config.DeleteCharacter then
        SaveCKBackup(characterIdentifier, citizenId, FrameworkName, targetFirstName, targetLastName, sourceName, timestamp, performDeletion)
    else
        performDeletion()
    end
end

-- Create bodybag entity
function CreateBodybagEntity(coords)
    local hash = GetHashKey(Config.BodyBagProp)
    local obj = CreateObject(hash, coords.x, coords.y, coords.z, true, true, false)
    while not DoesEntityExist(obj) do Wait(10) end
    return obj
end

-- Create bodybag for player
function CreateBodybag(playerId)
    local coords = GetEntityCoords(GetPlayerPed(playerId))
    local bodybag = CreateBodybagEntity(coords)

    if not bodybag or not DoesEntityExist(bodybag) then return end

    local netId = NetworkGetNetworkIdFromEntity(bodybag)
    Player(playerId).state.bodybagNetId = netId

    TriggerClientEvent("flake_bodybag:AddBodybag", playerId, netId)
    TriggerClientEvent("flake_bodybag:AddBodybagTargetOptions", -1, netId)
end

-- Delete bodybag
function DeleteBodybag(playerId)
    local netId = Player(playerId).state.bodybagNetId
    if not netId then return end

    TriggerClientEvent("flake_bodybag:RemoveBodybag", playerId, netId)

    local entity = NetworkGetEntityFromNetworkId(netId)
    if DoesEntityExist(entity) then
        DeleteEntity(entity)
    end

    Player(playerId).state.bodybagNetId = nil
end

-- Item usage functions
local function UseBodybagItem(playerId)
    if not Config.BodyBagItem.Enabled then return true end

    if not Config.BodyBagItem.remove then return true end

    local hasItem = false
    if FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(playerId)
        if player then
            hasItem = player.hasItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
            if hasItem and Config.BodyBagItem.remove then
                player.removeInventoryItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
            end
        end
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        local player = Framework.Functions.GetPlayer(playerId)
        if player then
            if Config.QboxHasItemFix then
                hasItem = exports.ox_inventory:GetItemCount(playerId, Config.BodyBagItem.item) >= Config.BodyBagItem.ItemAmount
            else
                local item = player.Functions.GetItemByName(Config.BodyBagItem.item)
                hasItem = item and item.amount >= Config.BodyBagItem.ItemAmount
            end

            if hasItem and Config.BodyBagItem.remove then
                player.Functions.RemoveItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
            end
        end
    end

    if not hasItem then
        TriggerEvent("flake_bodybagSV:notify", playerId, Config.NotificationMessages.MissingItem, "error")
        return false
    end

    return true
end

-- Return bodybag item to player
local function ReturnBodybagItem(playerId)
    if not Config.BodyBagItem.Enabled or not Config.BodyBagItem.remove then return end

    if FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(playerId)
        if player then
            player.addInventoryItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
        end
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        local player = Framework.Functions.GetPlayer(playerId)
        if player then
            player.Functions.AddItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
        end
    end
end

-- Event handlers
RegisterServerEvent("flake_bodybag:AttemptUseBodybag")
AddEventHandler("flake_bodybag:AttemptUseBodybag", function(targetId)
    local source = source
    local sourceCoords = GetEntityCoords(GetPlayerPed(source))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetId))
    
    if #(sourceCoords - targetCoords) > Config.CheckDistance then
        TriggerEvent("flake_bodybagSV:notify", source, "They are too far away!", "error")
        return
    end
    
    if not UseBodybagItem(source) then return end
    
    if Player(targetId).state.bodybagNetId then
        TriggerEvent("flake_bodybagSV:notify", source, "That player is already in a bodybag!", "error")
        return
    end
    
    CreateBodybag(targetId)
end)

RegisterServerEvent("flake_bodybag:AttemptRemoveBodybag")
AddEventHandler("flake_bodybag:AttemptRemoveBodybag", function(netId)
    local source = source
    local removed = false

    for _, playerId in pairs(GetPlayers()) do
        playerId = tonumber(playerId)
        if Player(playerId).state.bodybagNetId == netId then
            if playerId == source then
                TriggerEvent("flake_bodybagSV:notify", source, "You cannot remove your own bodybag!", "error")
                return
            end

            DeleteBodybag(playerId)
            removed = true
            break
        end
    end

    if removed then
        ReturnBodybagItem(source)
        TriggerEvent("flake_bodybagSV:notify", source, "Bodybag removed!", "success")
    else
        TriggerEvent("flake_bodybagSV:notify", source, "No valid bodybag found!", "error")
    end
end)

RegisterServerEvent("flake_bodybag:AttemptRemoveCoffin")
AddEventHandler("flake_bodybag:AttemptRemoveCoffin", function(netId)
    local source = source
    local removed = false

    for _, playerId in pairs(GetPlayers()) do
        playerId = tonumber(playerId)
        if Player(playerId).state.coffinNetId == netId then
            if playerId == source then
                TriggerEvent("flake_bodybagSV:notify", source, "You cannot remove your own coffin!", "error")
                return
            end

            -- Delete coffin entity
            local coffin = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(coffin) then
                DeleteEntity(coffin)
            end

            -- Clear state
            Player(playerId).state.coffinNetId = nil

            -- Create bodybag instead
            CreateBodybag(playerId)

            removed = true
            break
        end
    end

    if removed then
        TriggerEvent("flake_bodybagSV:notify", source, "Removed from coffin!", "success")
    else
        TriggerEvent("flake_bodybagSV:notify", source, "No valid coffin found!", "error")
    end
end)

-- Gulag integration
RegisterServerEvent("flake_bodybag:bagAndGulag")
AddEventHandler("flake_bodybag:bagAndGulag", function(sourceId, targetId, time, reason)
    sourceId = sourceId or source
    
    local targetName = GetPlayerName(targetId) or "Unknown"
    
    -- Get framework-specific player name
    if FrameworkName == "esx" then
        local targetPlayer = Framework.GetPlayerFromId(targetId)
        if targetPlayer then
            local firstName = targetPlayer.get("firstName") or targetPlayer.get("firstname")
            local lastName = targetPlayer.get("lastName") or targetPlayer.get("lastname")
            if firstName and lastName then
                targetName = firstName .. " " .. lastName
            else
                targetName = targetPlayer.getName()
            end
        end
    elseif FrameworkName == "qbx" or FrameworkName == "qb" then
        local targetPlayer = Framework.Functions.GetPlayer(targetId)
        if targetPlayer and targetPlayer.PlayerData and targetPlayer.PlayerData.charinfo then
            targetName = (targetPlayer.PlayerData.charinfo.firstname or "Unknown") .. " " ..
                        (targetPlayer.PlayerData.charinfo.lastname or "Unknown")
        end
    end
    
    -- Handle gulag integration with flake_gulag
    if GetResourceState("flake_gulag") == "started" then
        -- Revive player first (required before sending to gulag)
        if GetResourceState("wasabi_ambulance") == "started" then
            exports.wasabi_ambulance:RevivePlayer(targetId)
        elseif GetResourceState("ak47_ambulancejob") == "started" then
            TriggerEvent("ak47_ambulancejob:revive", targetId)
        elseif GetResourceState("ak47_qb_ambulancejob") == "started" then
            TriggerEvent("ak47_qb_ambulancejob:revive", targetId)
        elseif GetResourceState("esx_ambulancejob") == "started" then
            TriggerClientEvent("esx_ambulancejob:revive", targetId)
        end

        -- Use flake_gulag's SendToGulag export
        -- Export signature: SendToGulag(source, targetId, minutes, reason)
        local success, err = pcall(function()
            exports.flake_gulag:SendToGulag(sourceId, targetId, time, reason)
        end)

        if success then
            if Config.Debug then
                print(string.format("[flake_bodybag] Player %s sent to gulag for %d minutes. Reason: %s", targetName, time, reason))
            end
        else
            if Config.Debug then
                print("[flake_bodybag] Failed to send player to gulag: " .. tostring(err))
            end
            TriggerEvent("flake_bodybagSV:notify", sourceId, "Failed to send player to gulag!", "error")
        end
    else
        if Config.Debug then
            print("[flake_bodybag] flake_gulag resource not found; cannot send to gulag.")
        end
        TriggerEvent("flake_bodybagSV:notify", sourceId, "Gulag system not available!", "error")
    end
end)

-- Bury player handler
RegisterServerEvent("flake_bodybag:serverBuryPlayer")
AddEventHandler("flake_bodybag:serverBuryPlayer", function(targetId)
    local source = source
    
    -- Validate players
    if not source or not targetId then
        if Config.Debug then print("[flake_bodybag] Invalid parameters in serverBuryPlayer") end
        return
    end
    
    if not GetPlayerName(source) or GetPlayerEndpoint(source) == nil then
        if Config.Debug then print("[flake_bodybag] Invalid source player in serverBuryPlayer") end
        return
    end
    
    if not GetPlayerName(targetId) then
        if Config.Debug then print("[flake_bodybag] Invalid target player in serverBuryPlayer") end
        return
    end
    
    if source == targetId then
        TriggerEvent("flake_bodybagSV:notify", source, "You cannot bury yourself!", "error")
        return
    end
    
    -- Check distance
    local sourceCoords = GetEntityCoords(GetPlayerPed(source))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetId))
    
    if #(sourceCoords - targetCoords) > Config.CheckDistance then
        TriggerEvent("flake_bodybagSV:notify", source, "They are too far away!", "error")
        return
    end
    
    -- Check if target is in bodybag
    if not Player(targetId).state.bodybagNetId then
        TriggerEvent("flake_bodybagSV:notify", source, "That player is not in a bodybag!", "error")
        return
    end
    
    -- Check for shovel if required
    if Config.Shovel.required then
        local hasItem = false

        if FrameworkName == "esx" then
            local player = Framework.GetPlayerFromId(source)
            if player then
                local item = player.getInventoryItem(Config.Shovel.item)
                hasItem = item and item.count > 0
            end
        elseif FrameworkName == "qbx" then
            hasItem = exports.ox_inventory:GetItemCount(source, Config.Shovel.item) > 0
        elseif FrameworkName == "qb" then
            local player = Framework.Functions.GetPlayer(source)
            if player then
                if Config.QboxHasItemFix then
                    hasItem = exports.ox_inventory:GetItemCount(source, Config.Shovel.item) > 0
                else
                    local item = player.Functions.GetItemByName(Config.Shovel.item)
                    hasItem = item and item.amount > 0
                end
            end
        end

        if not hasItem then
            TriggerEvent("flake_bodybagSV:notify", source, "You need a shovel!", "error")
            return
        end

        -- Remove shovel if configured
        if Config.Shovel.remove then
            if FrameworkName == "esx" then
                Framework.GetPlayerFromId(source).removeInventoryItem(Config.Shovel.item, 1)
            elseif FrameworkName == "qbx" or FrameworkName == "qb" then
                Framework.Functions.GetPlayer(source).Functions.RemoveItem(Config.Shovel.item, 1)
            end
        end
    end
    
    -- Remove bodybag
    DeleteBodybag(targetId)

    -- Handle gulag or player removal
    if Config.GulagScript then
        TriggerEvent("flake_bodybag:bagAndGulag", source, targetId, Config.GulagTime, "Buried")
        TriggerEvent("flake_bodybagSV:notify", source, "Player buried and sent to gulag!", "success")
    else
        HandlePlayerRemoval(source, targetId, "bury")
        TriggerEvent("flake_bodybagSV:notify", source, "You have buried the body.", "success")
    end
end)

-- Request coffin placement from bodybag entity
RegisterServerEvent("flake_bodybag:requestCoffinPlacement")
AddEventHandler("flake_bodybag:requestCoffinPlacement", function(bodybagNetId)
    local source = source

    -- Find the player in this bodybag
    local targetId = nil
    for _, playerId in pairs(GetPlayers()) do
        playerId = tonumber(playerId)
        if Player(playerId).state.bodybagNetId == bodybagNetId then
            targetId = playerId
            break
        end
    end

    if not targetId then
        TriggerEvent("flake_bodybagSV:notify", source, "No player found in this bodybag!", "error")
        return
    end

    -- Trigger the coffin placement on client
    TriggerClientEvent("flake_bodybag:clientCoffinPlacementFromBag", source, targetId)
end)

-- Replace with coffin handler
RegisterServerEvent("flake_bodybag:serverReplaceWithCoffin")
AddEventHandler("flake_bodybag:serverReplaceWithCoffin", function(targetId)
    local source = source

    -- Validate players
    if not source or not targetId then
        if Config.Debug then print("[flake_bodybag] Invalid parameters in serverReplaceWithCoffin") end
        return
    end

    if not GetPlayerName(source) or GetPlayerEndpoint(source) == nil then
        if Config.Debug then print("[flake_bodybag] Invalid source player in serverReplaceWithCoffin") end
        return
    end

    if not GetPlayerName(targetId) then
        if Config.Debug then print("[flake_bodybag] Invalid target player in serverReplaceWithCoffin") end
        return
    end

    -- Check if target is already in coffin
    if Player(targetId).state.coffinNetId then
        TriggerEvent("flake_bodybagSV:notify", source, "That player is already in a coffin!", "error")
        return
    end
    
    if source == targetId then
        TriggerEvent("flake_bodybagSV:notify", source, "You cannot dump yourself!", "error")
        return
    end
    
    -- Check distance
    local sourceCoords = GetEntityCoords(GetPlayerPed(source))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetId))
    
    if #(sourceCoords - targetCoords) > Config.CheckDistance then
        TriggerEvent("flake_bodybagSV:notify", source, "They are too far away!", "error")
        return
    end
    
    -- Check for bodybag
    local bodybagNetId = Player(targetId).state.bodybagNetId
    if not bodybagNetId then
        TriggerEvent("flake_bodybagSV:notify", source, "That player is not in a bodybag!", "error")
        return
    end
    
    -- Check for coffin item if required
    if Config.CoffinItem.required then
        local hasItem = false

        if FrameworkName == "esx" then
            local player = Framework.GetPlayerFromId(source)
            if player then
                hasItem = player.hasItem(Config.CoffinItem.item, 1)
            end
        elseif FrameworkName == "qbx" then
            hasItem = exports.ox_inventory:GetItemCount(source, Config.CoffinItem.item) > 0
        elseif FrameworkName == "qb" then
            local player = Framework.Functions.GetPlayer(source)
            if player then
                if Config.QboxHasItemFix then
                    hasItem = exports.ox_inventory:GetItemCount(source, Config.CoffinItem.item) > 0
                else
                    local item = player.Functions.GetItemByName(Config.CoffinItem.item)
                    hasItem = item and item.amount > 0
                end
            end
        end

        if not hasItem then
            TriggerEvent("flake_bodybagSV:notify", source, "You need a coffin!", "error")
            return
        end
    end

    -- Remove coffin item if configured
    if Config.CoffinItem.required and Config.CoffinItem.remove then
        if FrameworkName == "esx" then
            local player = Framework.GetPlayerFromId(source)
            if player then
                player.removeInventoryItem(Config.CoffinItem.item, 1)
            end
        elseif FrameworkName == "qbx" or FrameworkName == "qb" then
            Framework.Functions.GetPlayer(source).Functions.RemoveItem(Config.CoffinItem.item, 1)
        end
    end

    -- Replace bodybag with coffin
    local bodybag = NetworkGetEntityFromNetworkId(bodybagNetId)
    local bodybagCoords = GetEntityCoords(bodybag)

    if DoesEntityExist(bodybag) then
        DeleteEntity(bodybag)
    end

    Player(targetId).state.bodybagNetId = nil

    TriggerClientEvent("flake_bodybag:RemoveBodybagCoffin", targetId, bodybagNetId)

    -- Create coffin
    local coffinHash = GetHashKey(Config.WeightedCoffinProp)
    local coffin = CreateObject(coffinHash, bodybagCoords.x, bodybagCoords.y, bodybagCoords.z, true, true, false)

    while not DoesEntityExist(coffin) do Wait(10) end

    local coffinNetId = NetworkGetNetworkIdFromEntity(coffin)
    Player(targetId).state.coffinNetId = coffinNetId

    FreezeEntityPosition(coffin, true)

    TriggerClientEvent("flake_bodybag:AddCoffinTargetOptions", -1, coffinNetId, targetId)

    -- Send success notification to the player who placed the coffin
    TriggerEvent("flake_bodybagSV:notify", source, "Body placed in coffin.", "success")
end)

-- Finish dump handler
RegisterServerEvent("flake_bodybag:serverFinishDump")
AddEventHandler("flake_bodybag:serverFinishDump", function(targetId)
    local source = source
    
    -- Validate players
    if not source or not targetId then
        if Config.Debug then print("[flake_bodybag] Invalid parameters in serverFinishDump") end
        return
    end
    
    if not GetPlayerName(source) or GetPlayerEndpoint(source) == nil then
        if Config.Debug then print("[flake_bodybag] Invalid source player in serverFinishDump") end
        return
    end
    
    if not GetPlayerName(targetId) then
        if Config.Debug then print("[flake_bodybag] Invalid target player in serverFinishDump") end
        return
    end
    
    if source == targetId then
        TriggerEvent("flake_bodybagSV:notify", source, "You cannot dump yourself!", "error")
        return
    end
    
    -- Check distance
    local sourceCoords = GetEntityCoords(GetPlayerPed(source))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetId))
    
    if #(sourceCoords - targetCoords) > Config.CheckDistance then
        TriggerEvent("flake_bodybagSV:notify", source, "They are too far away!", "error")
        return
    end
    
    -- Check for coffin
    local coffinNetId = Player(targetId).state.coffinNetId
    if not coffinNetId then
        TriggerEvent("flake_bodybagSV:notify", source, "No coffin found for that player!", "error")
        return
    end
    
    -- Remove coffin entity
    local coffin = NetworkGetEntityFromNetworkId(coffinNetId)
    if DoesEntityExist(coffin) then
        DeleteEntity(coffin)
    end
    
    Player(targetId).state.coffinNetId = nil

    -- Handle gulag or player removal
    if Config.GulagScript then
        -- Send to gulag (no funeral announcement for dump)
        TriggerEvent("flake_bodybag:bagAndGulag", source, targetId, Config.GulagTime, "Dumped in Ocean")
        TriggerEvent("flake_bodybagSV:notify", source, "Coffin dumped! Player sent to gulag!", "success")
    else
        -- Just kick player (no character deletion for dump)
        HandlePlayerRemoval(source, targetId, "dump")
        TriggerEvent("flake_bodybagSV:notify", source, "You have dumped the coffin!", "success")
    end
end)

-- Resource start initialization
AddEventHandler("onResourceStart", function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    
    Wait(1000)
    
    -- Restore bodybag target options
    local bodybagNetIds = {}
    for _, playerId in pairs(GetPlayers()) do
        local netId = Player(playerId).state.bodybagNetId
        if netId then
            table.insert(bodybagNetIds, netId)
        end
    end
    
    TriggerClientEvent("flake_bodybag:AddBodybagTargetOptions", -1, bodybagNetIds)
end)

-- Player disconnect cleanup
AddEventHandler("playerDropped", function(reason)
    local source = source
    local state = Player(source).state
    
    -- Cleanup bodybag
    if state.bodybagNetId then
        local entity = NetworkGetEntityFromNetworkId(state.bodybagNetId)
        if DoesEntityExist(entity) then
            DeleteEntity(entity)
        end
        state.bodybagNetId = nil
    end
    
    -- Cleanup coffin
    if state.coffinNetId then
        local entity = NetworkGetEntityFromNetworkId(state.coffinNetId)
        if DoesEntityExist(entity) then
            DeleteEntity(entity)
        end
        state.coffinNetId = nil
    end
end)

-- Initialize usable items
CreateThread(function()
    Wait(1000)
    
    if FrameworkName == "esx" then
        if Config.GulagScript then
            -- ESX with gulag script
            Framework.RegisterUsableItem(Config.BodyBagItem.item, function(playerId)
                local player = Framework.GetPlayerFromId(playerId)
                if not player then return end
                
                if Config.BodyBagItem.remove then
                    local item = player.getInventoryItem(Config.BodyBagItem.item)
                    local count = item and item.count or 0
                    
                    if count < Config.BodyBagItem.ItemAmount then
                        TriggerClientEvent("flake_bodybag:notify", playerId, Config.NotificationMessages.MissingItem)
                        return
                    end
                    
                    player.removeInventoryItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
                end
                
                TriggerClientEvent("flake_bodybag:useBodyBagGulag", playerId)
            end)
        else
            -- ESX without gulag script
            Framework.RegisterUsableItem(Config.BodyBagItem.item, function(playerId)
                TriggerClientEvent("flake_bodybag:UseBodybagItem", playerId)
            end)
        end
    elseif FrameworkName == "qbx" then
        -- QBX registration
        exports.qbx_core:CreateUseableItem(Config.BodyBagItem.item, function(playerId, item)
            TriggerClientEvent(
                Config.GulagScript and "flake_bodybag:useBodyBagGulag" or "flake_bodybag:UseBodybagItem",
                playerId
            )
        end)
    elseif FrameworkName == "qb" then
        if Config.GulagScript then
            -- QB with gulag script
            Framework.Functions.CreateUseableItem(Config.BodyBagItem.item, function(playerId, item)
                local player = Framework.Functions.GetPlayer(playerId)
                if not player then return end
                
                if Config.BodyBagItem.remove then
                    local hasItem = false
                    if Config.QboxHasItemFix then
                        hasItem = exports.ox_inventory:GetItemCount(playerId, Config.BodyBagItem.item) >= Config.BodyBagItem.ItemAmount
                    else
                        local item = player.Functions.GetItemByName(Config.BodyBagItem.item)
                        hasItem = item and item.amount >= Config.BodyBagItem.ItemAmount
                    end
                    
                    if not hasItem then
                        TriggerClientEvent("flake_bodybag:notify", playerId, Config.NotificationMessages.MissingItem)
                        return
                    end
                    
                    player.Functions.RemoveItem(Config.BodyBagItem.item, Config.BodyBagItem.ItemAmount)
                end
                
                TriggerClientEvent("flake_bodybag:useBodyBagGulag", playerId)
            end)
        else
            -- QB without gulag script
            Framework.Functions.CreateUseableItem(Config.BodyBagItem.item, function(playerId, item)
                TriggerClientEvent("flake_bodybag:UseBodybagItem", playerId)
            end)
        end
    end

    -- Register coffin item if required
    if Config.CoffinItem.required then
        if FrameworkName == "esx" then
            Framework.RegisterUsableItem(Config.CoffinItem.item, function(playerId)
                TriggerClientEvent("flake_bodybag:UseCoffinItem", playerId)
            end)
        elseif FrameworkName == "qbx" then
            exports.qbx_core:CreateUseableItem(Config.CoffinItem.item, function(playerId, item)
                TriggerClientEvent("flake_bodybag:UseCoffinItem", playerId)
            end)
        elseif FrameworkName == "qb" then
            Framework.Functions.CreateUseableItem(Config.CoffinItem.item, function(playerId, item)
                TriggerClientEvent("flake_bodybag:UseCoffinItem", playerId)
            end)
        end
    end
end)

-- Register callback for checking if target is bagged
lib.callback.register("flake_bodybag:isTargetBagged", function(source, targetId)
    return Player(targetId).state.bodybagNetId ~= nil
end)

-- Register callback for checking if player has shovel
lib.callback.register("flake_bodybag:hasRequiredShovel", function(source)
    if not Config.Shovel.required then
        return true
    end

    local hasItem = false

    if FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(source)
        if player then
            local item = player.getInventoryItem(Config.Shovel.item)
            hasItem = item and item.count > 0
        end
    elseif FrameworkName == "qbx" then
        hasItem = exports.ox_inventory:GetItemCount(source, Config.Shovel.item) > 0
    elseif FrameworkName == "qb" then
        local player = Framework.Functions.GetPlayer(source)
        if player then
            if Config.QboxHasItemFix then
                hasItem = exports.ox_inventory:GetItemCount(source, Config.Shovel.item) > 0
            else
                local item = player.Functions.GetItemByName(Config.Shovel.item)
                hasItem = item and item.amount > 0
            end
        end
    end

    return hasItem
end)

-- Register callback for checking if player has bodybag
lib.callback.register("flake_bodybag:hasRequiredBodybag", function(source)
    if not Config.BodyBagItem.Enabled then
        return true
    end

    local hasItem = false

    if FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(source)
        if player then
            local item = player.getInventoryItem(Config.BodyBagItem.item)
            hasItem = item and item.count >= (Config.BodyBagItem.ItemAmount or 1)
        end
    elseif FrameworkName == "qbx" then
        hasItem = exports.ox_inventory:GetItemCount(source, Config.BodyBagItem.item) >= (Config.BodyBagItem.ItemAmount or 1)
    elseif FrameworkName == "qb" then
        local player = Framework.Functions.GetPlayer(source)
        if player then
            if Config.QboxHasItemFix then
                hasItem = exports.ox_inventory:GetItemCount(source, Config.BodyBagItem.item) >= (Config.BodyBagItem.ItemAmount or 1)
            else
                local item = player.Functions.GetItemByName(Config.BodyBagItem.item)
                hasItem = item and item.amount >= (Config.BodyBagItem.ItemAmount or 1)
            end
        end
    end

    return hasItem
end)

-- Register callback for checking if player has coffin
lib.callback.register("flake_bodybag:hasRequiredCoffin", function(source)
    if not Config.CoffinItem.required then
        return true
    end

    local hasItem = false

    if FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(source)
        if player then
            local item = player.getInventoryItem(Config.CoffinItem.item)
            hasItem = item and item.count > 0
        end
    elseif FrameworkName == "qbx" then
        hasItem = exports.ox_inventory:GetItemCount(source, Config.CoffinItem.item) > 0
    elseif FrameworkName == "qb" then
        local player = Framework.Functions.GetPlayer(source)
        if player then
            if Config.QboxHasItemFix then
                hasItem = exports.ox_inventory:GetItemCount(source, Config.CoffinItem.item) > 0
            else
                local item = player.Functions.GetItemByName(Config.CoffinItem.item)
                hasItem = item and item.amount > 0
            end
        end
    end

    return hasItem
end)

-- Register callback for checking if target is dead (QBCore metadata check)
lib.callback.register("flake_bodybag:isTargetDead", function(source, targetId)
    -- Check QBCore metadata for death states
    if GetResourceState("qb-ambulancejob") == "started" and (FrameworkName == "qb" or FrameworkName == "qbx") then
        local QBPlayer = nil
        if FrameworkName == "qbx" then
            QBPlayer = exports.qbx_core:GetPlayer(targetId)
        else
            QBPlayer = Framework.Functions.GetPlayer(targetId)
        end

        if QBPlayer and QBPlayer.PlayerData and QBPlayer.PlayerData.metadata then
            -- Check if player is dead or in last stand
            if QBPlayer.PlayerData.metadata.isdead == true or QBPlayer.PlayerData.metadata.inlaststand == true then
                return true
            end
        end
    end

    return false
end)

-- Sync QBCore metadata to state bags for better client-side access
if GetResourceState("qb-ambulancejob") == "started" and (FrameworkName == "qb" or FrameworkName == "qbx") then
    -- Monitor metadata changes and sync to state bags
    CreateThread(function()
        while true do
            Wait(1000) -- Check every second

            local players = GetPlayers()
            for _, playerId in ipairs(players) do
                local QBPlayer = nil
                if FrameworkName == "qbx" then
                    QBPlayer = exports.qbx_core:GetPlayer(tonumber(playerId))
                else
                    QBPlayer = Framework.Functions.GetPlayer(tonumber(playerId))
                end

                if QBPlayer and QBPlayer.PlayerData and QBPlayer.PlayerData.metadata then
                    local isDead = QBPlayer.PlayerData.metadata.isdead == true
                    local inLaststand = QBPlayer.PlayerData.metadata.inlaststand == true

                    -- Sync to state bags for client-side access
                    Player(tonumber(playerId)).state:set('isDead', isDead, true)
                    Player(tonumber(playerId)).state:set('inLaststand', inLaststand, true)
                end
            end
        end
    end)
end

-- Item removal handler
RegisterServerEvent("flake_bodybag:serverRemoveItem")
AddEventHandler("flake_bodybag:serverRemoveItem", function(itemName, amount)
    local source = source
    amount = amount or 1
    
    if FrameworkName == "qbx" or FrameworkName == "qb" then
        local player = Framework.Functions.GetPlayer(source)
        if player then
            local hasItem = false
            
            if FrameworkName == "qbx" or Config.QboxHasItemFix then
                hasItem = exports.ox_inventory:GetItemCount(source, itemName) >= amount
            else
                local item = player.Functions.GetItemByName(itemName)
                hasItem = item and item.amount >= amount
            end
            
            if hasItem then
                player.Functions.RemoveItem(itemName, amount)
                
                -- Show item box notification for QB
                if FrameworkName == "qb" and Framework.Shared and Framework.Shared.Items then
                    TriggerClientEvent("inventory:client:ItemBox", source, Framework.Shared.Items[itemName], "remove")
                end
            else
                TriggerEvent("flake_bodybagSV:notify", source, "You do not have enough " .. itemName .. "!", "error")
            end
        end
    elseif FrameworkName == "esx" then
        local player = Framework.GetPlayerFromId(source)
        if player then
            local item = player.getInventoryItem(itemName)
            if item and amount <= item.count then
                player.removeInventoryItem(itemName, amount)
            else
                TriggerEvent("flake_bodybagSV:notify", source, "You do not have enough " .. itemName .. "!", "error")
            end
        end
    end
end)

-- Auto-create CK backup table on resource start
CreateThread(function()
    Wait(500)
    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `ck_backup` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `identifier` varchar(60) DEFAULT NULL,
            `citizenid` varchar(50) DEFAULT NULL,
            `framework` varchar(10) NOT NULL DEFAULT 'esx',
            `firstname` varchar(50) DEFAULT NULL,
            `lastname` varchar(50) DEFAULT NULL,
            `character_data` longtext DEFAULT NULL,
            `vehicle_data` longtext DEFAULT NULL,
            `ck_date` varchar(50) DEFAULT NULL,
            `ck_by` varchar(100) DEFAULT NULL,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]], {})
end)

-- Register CK command
RegisterCommand(Config.CKCommand, function(source, args, raw)
    if not IsPlayerAdmin(source) then
        TriggerEvent("flake_bodybagSV:notify", source, "You are not authorized to use this command!", "error")
        return
    end
    
    local targetId = tonumber(args[1])
    if not targetId then
        TriggerEvent("flake_bodybagSV:notify", source, "Usage: /" .. Config.CKCommand .. " <id>", "error")
        return
    end
    
    if not GetPlayerName(targetId) then
        TriggerEvent("flake_bodybagSV:notify", source, "Invalid target ID!", "error")
        return
    end
    
    HandlePlayerRemoval(source, targetId, "ck")
    TriggerEvent("flake_bodybagSV:notify", source, "Player has been CKed.", "success")
end)

-- Register UnCK command (admin only) - fetches CKed characters and sends list to admin client
RegisterCommand(Config.UnCKCommand, function(source, args, raw)
    if not IsPlayerAdmin(source) then
        TriggerEvent("flake_bodybagSV:notify", source, "You are not authorized to use this command!", "error")
        return
    end

    local searchTerm = args[1] and table.concat(args, " ") or nil
    local query = "SELECT id, identifier, citizenid, framework, firstname, lastname, ck_date, ck_by FROM `ck_backup`"
    local params = {}

    if searchTerm and searchTerm ~= "" then
        query = query .. " WHERE LOWER(CONCAT(COALESCE(firstname,''), ' ', COALESCE(lastname,''))) LIKE LOWER(?)"
        params = {"%" .. searchTerm .. "%"}
    end

    query = query .. " ORDER BY ck_date DESC"

    exports.oxmysql:fetch(query, params, function(results)
        TriggerClientEvent("flake_bodybag:showCkedList", source, results or {})
    end)
end)

-- Restore a CKed character from backup
RegisterServerEvent("flake_bodybag:enableCharacter")
AddEventHandler("flake_bodybag:enableCharacter", function(backupId)
    local source = source
    if not IsPlayerAdmin(source) then
        TriggerEvent("flake_bodybagSV:notify", source, "You are not authorized!", "error")
        return
    end

    exports.oxmysql:fetch("SELECT * FROM `ck_backup` WHERE id = ? LIMIT 1", {backupId}, function(rows)
        local backup = rows and rows[1]
        if not backup then
            TriggerEvent("flake_bodybagSV:notify", source, "Backup not found!", "error")
            return
        end

        local charData = json.decode(backup.character_data or "{}")
        local vehicleData = json.decode(backup.vehicle_data or "[]")
        local framework = backup.framework
        local charTable = (framework == "esx") and Config.ESXUsersTable or Config.QBCorePlayersTable
        local vehicleTable = (framework == "esx") and Config.ESXVehiclesTable or Config.QBCoreVehiclesTable
        local fullName = (backup.firstname or "Unknown") .. " " .. (backup.lastname or "Unknown")

        local function finalize()
            exports.oxmysql:execute("DELETE FROM `ck_backup` WHERE id = ?", {backupId}, function()
                TriggerEvent("flake_bodybagSV:notify", source, fullName .. " has been revived!", "success")
                SendDiscordLog(65280, "UnCK Logs",
                    string.format("**Character Revived**\n\nCharacter: **%s**\nRevived by: **%s**\nOriginal CK by: **%s**\nCK Date: **%s**",
                        fullName,
                        GetPlayerName(source) or "Unknown",
                        backup.ck_by or "Unknown",
                        backup.ck_date or "Unknown"
                    ),
                    "UnCK Logs"
                )
                if Config.Debug then
                    print(string.format("[flake_bodybag] Character %s revived by %s", fullName, GetPlayerName(source)))
                end
            end)
        end

        local function restoreVehicles(cb)
            if not vehicleData or #vehicleData == 0 then
                if cb then cb() end
                return
            end
            local pending = #vehicleData
            local function checkDone()
                pending = pending - 1
                if pending <= 0 and cb then cb() end
            end
            for _, vehicle in ipairs(vehicleData) do
                local vcols, vplaceholders, vvals = {}, {}, {}
                for col, val in pairs(vehicle) do
                    table.insert(vcols, '`' .. col .. '`')
                    table.insert(vplaceholders, '?')
                    table.insert(vvals, val)
                end
                if #vcols > 0 then
                    exports.oxmysql:execute(
                        string.format('INSERT IGNORE INTO `%s` (%s) VALUES (%s)', vehicleTable, table.concat(vcols, ', '), table.concat(vplaceholders, ', ')),
                        vvals,
                        function() checkDone() end
                    )
                else
                    checkDone()
                end
            end
        end

        if not charData or next(charData) == nil then
            TriggerEvent("flake_bodybagSV:notify", source, "Character backup data is empty!", "error")
            return
        end

        local ccols, cplaceholders, cvals = {}, {}, {}
        for col, val in pairs(charData) do
            table.insert(ccols, '`' .. col .. '`')
            table.insert(cplaceholders, '?')
            table.insert(cvals, val)
        end

        exports.oxmysql:execute(
            string.format('INSERT IGNORE INTO `%s` (%s) VALUES (%s)', charTable, table.concat(ccols, ', '), table.concat(cplaceholders, ', ')),
            cvals,
            function()
                restoreVehicles(finalize)
            end
        )
    end)
end)