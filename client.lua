local function sendNotice(message)
    exports.chat:addMessage({
        template = '<div class="css-card css-system"><span class="css-tag">SYSTEM</span><span class="css-content"><span>{0}</span></span></div>',
        args = { message },
        multiline = true,
        mode = '_global'
    })
end

local function sendThemeControl(action, value)
    exports.chat:addMessage({
        cssChatControl = { action = action, value = value },
        template = '<span class="css-control"></span>',
        args = { '' }
    })
end

local portraitQueue = {}
local activeHeadshots = {}
local activeHeadshotCount = 0
local isPortraitWorkerRunning = false
local nextPortraitToken = 0

local function releaseHeadshot(handle)
    if not activeHeadshots[handle] then
        return
    end
    UnregisterPedheadshot(handle)
    activeHeadshots[handle] = nil
    activeHeadshotCount = activeHeadshotCount - 1
end

local function captureCharacterPortrait(request)
    local player = GetPlayerFromServerId(request.sender)
    local ped
    if request.sender == GetPlayerServerId(PlayerId()) then
        ped = PlayerPedId()
    else
        if player == -1 or not NetworkIsPlayerActive(player) then
            return
        end
        ped = GetPlayerPed(player)
    end
    if ped == 0 or not DoesEntityExist(ped) then
        return
    end

    local handle = RegisterPedheadshot(ped)
    if not handle or handle < 0 then
        print(('[modern_chat] Could not register headshot for message #%d'):format(request.id))
        return
    end
    activeHeadshots[handle] = true
    activeHeadshotCount = activeHeadshotCount + 1

    local deadline = GetGameTimer() + 3000
    while GetGameTimer() < deadline and not (IsPedheadshotReady(handle) and IsPedheadshotValid(handle)) do
        Wait(25)
    end

    if not IsPedheadshotReady(handle) or not IsPedheadshotValid(handle) then
        print(('[modern_chat] Headshot did not become ready for message #%d'):format(request.id))
        releaseHeadshot(handle)
        return
    end

    local txd = GetPedheadshotTxdString(handle)
    if not txd or txd == '' then
        print(('[modern_chat] Empty headshot texture for message #%d'):format(request.id))
        releaseHeadshot(handle)
        return
    end

    nextPortraitToken = nextPortraitToken + 1
    if CHAT_CONFIG.PORTRAIT_DEBUG then
        print(('[modern_chat] Captured headshot %s for message #%d'):format(txd, request.id))
    end
    sendThemeControl('portrait', {
        id = request.id,
        txd = txd,
        token = ('%d-%d'):format(GetGameTimer(), nextPortraitToken),
        debug = CHAT_CONFIG.PORTRAIT_DEBUG == true
    })

    -- The theme runs inside chat, not modern_chat. Keep the texture alive long
    -- enough for CEF to copy it without a cross-resource NUI callback.
    SetTimeout(9000, function()
        releaseHeadshot(handle)
    end)
end

local function queueCharacterPortrait(message)
    local id = message.chatId
    local sender = message.senderId
    if message.type == 'admin' or message.type == 'anon' or message.type == 'report' then
        return
    end
    if type(id) ~= 'number' or id <= 0 or id % 1 ~= 0 then
        return
    end
    if type(sender) ~= 'number' or sender <= 0 or sender % 1 ~= 0 then
        return
    end
    if #portraitQueue >= 24 then
        return
    end

    portraitQueue[#portraitQueue + 1] = { id = id, sender = sender }
    if isPortraitWorkerRunning then
        return
    end

    isPortraitWorkerRunning = true
    CreateThread(function()
        while #portraitQueue > 0 do
            if activeHeadshotCount >= 4 then
                Wait(50)
            else
                captureCharacterPortrait(table.remove(portraitQueue, 1))
            end
        end
        isPortraitWorkerRunning = false
    end)
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    for handle in pairs(activeHeadshots) do
        releaseHeadshot(handle)
    end
end)

local function playAdminAlertSound()
    local sound = CHAT_CONFIG.ADMIN_ALERT_SOUND
    if sound then PlaySoundFrontend(-1, sound.NAME, sound.SET, true) end
end

RegisterNetEvent('modern_chat:notice', function(message)
    if source == 65535 and type(message) == 'string' then sendNotice(message) end
end)

RegisterNetEvent('modern_chat:cooldown', function(remaining)
    if source == 65535 and type(remaining) == 'number' and remaining > 0 then
        sendNotice(('Please wait %.1fs before sending another message.'):format(remaining / 1000))
    end
end)

RegisterNetEvent('modern_chat:adminReport', function(report)
    if source ~= 65535 or type(report) ~= 'table' or type(report.id) ~= 'number' then return end
    if type(report.reporter) ~= 'string' or type(report.reportedPlayer) ~= 'string' or type(report.reason) ~= 'string' then return end
    local body = ('Message #%d\nReported by: %s [%s]\nReported player: %s [%s]\nReason: %s\nMessage: %s'):format(report.id, report.reporter, report.reporterId, report.reportedPlayer, report.reportedPlayerId, report.reason, report.original or '')
    playAdminAlertSound()
    exports.chat:addMessage({
        template = '<div class="css-card css-report"><span class="css-tag">ADMIN REPORT</span><span class="css-content"><span>{0}</span></span></div>',
        args = { body }, multiline = true, mode = '_global'
    })
end)

-- Observe server messages for portraits and audio; stock chat renders them.
RegisterNetEvent('chat:addMessage', function(message)
    if source ~= 65535 or type(message) ~= 'table' then
        return
    end
    if message.type == 'admin' then
        playAdminAlertSound()
    else
        queueCharacterPortrait(message)
    end
end)

local activeActions = {}
local mutedActionSessions = {}
local isActionRendererRunning = false

local function wrapActionText(text)
    local lines = {}
    local line = ''
    local count = 0
    -- Keep native text components under their byte limit, without splitting UTF-8.
    -- Prevent player-supplied GTA formatting codes from changing the HUD text.
    text = text:gsub('~', '～')
    for _, codepoint in utf8.codes(text) do
        local character = utf8.char(codepoint)
        if count >= 42 or #line + #character > 90 then
            lines[#lines + 1] = line
            line = ''
            count = 0
        end
        line = line .. character
        count = count + 1
    end
    if line ~= '' then
        lines[#lines + 1] = line
    end
    return lines
end

local function drawActionLine(text, x, y, scale, alpha)
    SetTextFont(0)
    SetTextScale(0.0, scale)
    SetTextColour(255, 255, 255, alpha)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

local function drawCharacterAction(action, ped, distance)
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    local visible, x, y = GetScreenCoordFromWorldCoord(head.x, head.y, head.z + 0.35)
    if not visible then
        return
    end

    local scale = math.max(0.24, 0.38 - distance * 0.008)
    local spacing = scale * 0.065
    local firstY = y - #action.lines * spacing
    for index, line in ipairs(action.lines) do
        drawActionLine(line, x, firstY + (index - 1) * spacing, scale, 255)
    end
    drawActionLine(('#%d'):format(action.id), x, y, scale * 0.7, 180)
end

local function startActionRenderer()
    if isActionRendererRunning then
        return
    end
    isActionRendererRunning = true
    CreateThread(function()
        while next(activeActions) do
            local now = GetGameTimer()
            local position = GetEntityCoords(PlayerPedId())
            local drewAction = false
            for sender, action in pairs(activeActions) do
                if now >= action.expiresAt or mutedActionSessions[action.session] then
                    activeActions[sender] = nil
                else
                    local player = GetPlayerFromServerId(sender)
                    if player ~= -1 and NetworkIsPlayerActive(player) then
                        local ped = GetPlayerPed(player)
                        if ped ~= 0 and DoesEntityExist(ped) and NetworkGetNetworkIdFromEntity(ped) == action.networkId then
                            local distance = #(position - GetEntityCoords(ped))
                            if distance <= CHAT_CONFIG.ROLEPLAY_DISTANCE then
                                drawCharacterAction(action, ped, distance)
                                drewAction = true
                            end
                        end
                    end
                end
            end
            Wait(drewAction and 0 or 100)
        end
        isActionRendererRunning = false
    end)
end

RegisterNetEvent('modern_chat:showAction', function(action)
    if source ~= 65535 or type(action) ~= 'table' then
        return
    end
    if type(action.id) ~= 'number' or action.id < 1 or action.id % 1 ~= 0
        or type(action.sender) ~= 'number' or action.sender < 1 or action.sender % 1 ~= 0
        or type(action.networkId) ~= 'number' or action.networkId < 1 or action.networkId % 1 ~= 0
        or type(action.session) ~= 'string' or mutedActionSessions[action.session]
        or type(action.text) ~= 'string' or #action.text > CHAT_CONFIG.MAX_LENGTH * 4 then
        return
    end
    local length = utf8.len(action.text)
    if not length or length == 0 or length > CHAT_CONFIG.MAX_LENGTH then
        return
    end
    action.lines = wrapActionText(action.text)
    action.expiresAt = GetGameTimer() + CHAT_CONFIG.ME_DISPLAY_TIME_MS
    activeActions[action.sender] = action
    startActionRenderer()
end)

RegisterNetEvent('modern_chat:mute', function(session, muted, name)
    if source ~= 65535 or type(session) ~= 'string' or type(name) ~= 'string' then return end
    mutedActionSessions[session] = muted == true or nil
    sendThemeControl('mute', { session = session, muted = muted == true })
    sendNotice(('%s: %s'):format(name, muted and 'Muted' or 'Unmuted'))
end)

RegisterNetEvent('modern_chat:deleteMessage', function(id)
    if source ~= 65535 or type(id) ~= 'number' then
        return
    end
    for sender, action in pairs(activeActions) do
        if action.id == id then
            activeActions[sender] = nil
        end
    end
    sendThemeControl('delete', id)
end)

exports('addMessage', function(message) exports.chat:addMessage(message) end)
exports('addSuggestion', function(name, help, params) exports.chat:addSuggestion(name, help, params) end)
exports('removeSuggestion', function(name) TriggerEvent('chat:removeSuggestion', name) end)
