Config = {}
Config.Debug = true

Config.Framework = {
    qb = {
        ResourceName = "qb-core",
        PlayerLoaded = "QBCore:Client:OnPlayerLoaded",
        PlayerUnload = "QBCore:Client:OnPlayerUnload",
        OnJobUpdate = "QBCore:Client:OnJobUpdate",
    },
    esx = {
        ResourceName = "es_extended",
        PlayerLoaded = "esx:playerLoaded",
        PlayerUnload = "esx:playerDropped",
        OnJobUpdate = "esx:setJob",
    },
    qbx = {
        ResourceName = "qbx_core",
        PlayerLoaded = "QBCore:Client:OnPlayerLoaded",
        PlayerUnload = "QBCore:Client:OnPlayerUnload",
        OnJobUpdate = "QBCore:Client:OnJobUpdate",
    },
}

Config.System = 'ox_target' -- OPTIONS: 'ox_target, qb-target, textui'

Config.QboxHasItemFix = false -- Set to true if using QBox

-- Gulag Integration (requires flake_gulag resource)
-- When enabled, buried/dumped players are sent to gulag instead of character deletion
-- Config.DeleteCharacter and Config.DeletePlayerOwnedVehicle are ignored when GulagScript = true
Config.GulagScript = false -- Set to true to use flake_gulag integration
Config.GulagTime = 1440 -- Time in minutes to send player to gulag

Config.Distance = 2.5 -- Distance
Config.CheckDistance = 3.0 -- Distance to check for dead players

Config.BodyBagProp = 'xm_prop_body_bag' -- Prop for the body bag
Config.WeightedCoffinProp = 'hei_prop_carrier_crate_01a' -- Prop for the weighted coffin

--# Funeral Announcement
Config.FuneralAnnouncementTitle = "Funeral Announcement"
Config.FuneralAnnouncementMessage = "Unfortunately, we have lost another soul"
Config.FuneralAnnouncementBottomMessage = "Rest in peace"
Config.FuneralAnnouncementTime = 10 -- in seconds


Config.AdminGroups = { 'admin', 'leadadmin', 'management', 'superadmin', 'god' }
Config.CKCommand = 'ck' -- Command to character kill
Config.UnCKCommand = 'unck' -- Command to un-character kill (admin only)

--#
Config.BodyBagItem = {
    Enabled = true,
    ItemName = 'bodybag',
    item = 'bodybag', -- New field for consistency
    ItemAmount = 1,
    remove = true,
}

Config.CoffinItem = {
    required = true, -- true =  coffin is required | false = no coffin item is required
    remove = true,
    item = 'coffin', -- Item name for the coffin
}

--Bury
Config.Shovel = {
    required = true, -- true =  shovel is required to bury a body | false = no shovel item is required
    remove = true,
    ShovelItem = 'dkshovel', -- item name for shovel (legacy)
    item = 'dkshovel' -- item name for shovel (new field for consistency)
}

--Bodybag
Config.BodyBag = {
    time = 4000, -- Time in milliseconds
    label = 'Placing inside Body Bag...',
    useWhileDead = false,
    canCancel = false,
    anim = {
        dict = 'missexile3',
        clip = 'ex03_dingy_search_case_base_michael',
        flag = 1
    },
    disable = {
        move = true,
        car = true,
        combat = true,
    }
}

Config.RemoveBodyBag = {
    time = 5000, -- Time in milliseconds
    label = 'Removing Body Bag...',
    useWhileDead = false,
    canCancel = false,
    anim = {
        dict = 'missexile3',
        clip = 'ex03_dingy_search_case_base_michael',
        flag = 1
    },
    disable = {
        move = true,
        car = true,
        combat = true,
    }
}

-- Deletion Settings
Config.DeletePlayerOwnedVehicle = true                 -- Should player-owned vehicles be deleted?
Config.DeleteCharacter = true                          -- Should the character be deleted?


-- SQL Tables
Config.ESXUsersTable       = 'users'
Config.ESXVehiclesTable    = 'owned_vehicles'
Config.QBCorePlayersTable  = 'players'
Config.QBCoreVehiclesTable = 'player_vehicles'
