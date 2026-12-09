-- Server-side framework bridge. All framework-specific identity code lives here.
-- Select the adapter with: set chat_framework "standalone|qbcore|ndcore|custom"

local function getStandaloneName(playerId)
    return GetPlayerName(playerId)
end

local function getQBCoreName(playerId)
    if GetResourceState('qb-core') ~= 'started' then
        return nil
    end
    local core = exports['qb-core']:GetCoreObject()
    local player = core.Functions.GetPlayer(playerId)
    local identity = player and player.PlayerData and player.PlayerData.charinfo
    if identity then
        return identity.firstname, identity.lastname
    end
end

local function getNDCoreName(playerId)
    if GetResourceState('ND_Core') ~= 'started' then
        return nil
    end
    local player = exports['ND_Core']:getPlayer(playerId)
    if player then
        return player.firstname, player.lastname
    end
end

local function getCustomName(playerId)
    -- Example: replace this function with your own framework's identity API.
    -- Return first and last names, or a single full name. Return nil if unloaded.
    if GetResourceState('core') ~= 'started' then
        return nil
    end
    local character = exports.core:GetIdentity(playerId)
    if character then
        return character.first_name, character.last_name
    end
end

local adapters = {
    standalone = getStandaloneName,
    qbcore = getQBCoreName,
    ndcore = getNDCoreName,
    custom = getCustomName
}

local reportedErrors = {}

---@param playerId number|string Server ID, not character ID
---@param fallbackName? string
---@return string
function getCharacterDisplayName(playerId, fallbackName)
    playerId = tonumber(playerId)
    if not playerId or playerId < 1 or playerId % 1 ~= 0 then
        return fallbackName or 'System'
    end
    local fallback = fallbackName or GetPlayerName(playerId) or 'Disconnected player'
    local framework = GetConvar('chat_framework', 'standalone'):lower()
    local adapter = adapters[framework]
    if not adapter then
        if not reportedErrors[framework] then
            reportedErrors[framework] = true
            print('[FRAMEWORK] Unknown chat_framework; using standalone names.')
        end
        return fallback
    end

    -- An optional framework can be restarting or a character may not be loaded.
    -- Never let an unavailable integration interrupt chat delivery.
    local ok, firstName, lastName = pcall(adapter, playerId)
    if not ok then
        if not reportedErrors[framework] then
            reportedErrors[framework] = true
            print(('[FRAMEWORK] %s adapter failed; using FiveM names. Check exports.lua.'):format(framework))
        end
        return fallback
    end
    reportedErrors[framework] = nil
    if type(firstName) ~= 'string' then
        return fallback
    end
    local fullName = firstName
    if type(lastName) == 'string' then
        fullName = fullName .. ' ' .. lastName
    end
    fullName = fullName:match('^%s*(.-)%s*$')
    return fullName ~= '' and fullName or fallback
end

exports('GetCharacterName', getCharacterDisplayName)
