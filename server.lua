local lastMessageTimeByPlayer = {}
local lastCooldownNoticeTimeByPlayer = {}
local messageHooks = {}
local lastChannelTimeByPlayer = {}
local recentMessagesByPlayer = {}
local playerSessions = {}
local nextSessionId = 0
local nextMessageId = 0
local moderationRecords = {}
local moderationMessageIds = {}
local lastReportTimeByPlayer = {}
local discordWebhookQueues = {}
local discordGlobalRetryAt = 0

local function getOrCreatePlayerSession(playerId)
    if not playerSessions[playerId] then
        nextSessionId = nextSessionId + 1
        playerSessions[playerId] = tostring(nextSessionId)
    end
    return playerSessions[playerId]
end

local function sendPlayerNotice(playerId, message)
    TriggerClientEvent('modern_chat:notice', playerId, message)
end

local function hasModerationPermission(playerId)
    return playerId == 0 or IsPlayerAceAllowed(playerId, 'command.delmsg')
end

local function getDiscordResponseHeader(headers, name)
    for key, value in pairs(headers or {}) do
        if type(key) == 'string' and key:lower() == name then
            return type(value) == 'table' and value[1] or value
        end
    end
    return nil
end

local function getDiscordRetryDelay(body, headers)
    local response
    if type(body) == 'string' and body ~= '' then
        local decoded, value = pcall(json.decode, body)
        if decoded and type(value) == 'table' then
            response = value
        end
    end

    local retryAfter = response and tonumber(response.retry_after)
    retryAfter = retryAfter or tonumber(getDiscordResponseHeader(headers, 'retry-after'))
    retryAfter = retryAfter or tonumber(getDiscordResponseHeader(headers, 'x-ratelimit-reset-after'))
    if not retryAfter or retryAfter < 0 or retryAfter ~= retryAfter or retryAfter == math.huge then
        retryAfter = 1
    end

    local global = (response and response.global == true)
        or getDiscordResponseHeader(headers, 'x-ratelimit-global') == 'true'
    return math.max(1, math.ceil(retryAfter * 1000)), global
end

local function processDiscordLogQueue(queue)
    if queue.inProgress or queue.waiting or #queue.entries == 0 then
        return
    end

    local now = GetGameTimer()
    local delay = math.max(queue.retryAt, discordGlobalRetryAt) - now
    if delay > 0 then
        queue.waiting = true
        SetTimeout(delay, function()
            queue.waiting = false
            processDiscordLogQueue(queue)
        end)
        return
    end

    local entry = table.remove(queue.entries, 1)
    queue.inProgress = true
    local requestStarted = GetGameTimer()
    local queuedTime = requestStarted - entry.queuedAt

    PerformHttpRequest(entry.webhook, function(status, body, headers)
        local completedAt = GetGameTimer()
        local responseTime = completedAt - requestStarted
        local label = entry.isReport and 'Reports' or 'Logs'

        if GetConvar('chat_webhook_debug', '0') == '1' then
            print(('[WEBHOOK] %s | HTTP %s | Queue: %dms | HTTP: %dms | Total: %dms'):format(
                label, tostring(status), queuedTime, responseTime, completedAt - entry.queuedAt
            ))
        end

        if status == 429 then
            local retryDelay, global = getDiscordRetryDelay(body, headers)
            queue.retryAt = completedAt + retryDelay
            if global then
                discordGlobalRetryAt = math.max(discordGlobalRetryAt, queue.retryAt)
            end

            if entry.retries < 2 then
                entry.retries = entry.retries + 1
                table.insert(queue.entries, 1, entry)
            else
                print(('[WEBHOOK] %s | Discord rate limit retry limit reached.'):format(label))
            end
        elseif type(status) ~= 'number' or status < 200 or status >= 300 then
            print(('[WEBHOOK] %s | Delivery failed (HTTP %s)'):format(label, tostring(status)))
        end

        -- Respect the rate-limit bucket before sending the next request.
        local remaining = tonumber(getDiscordResponseHeader(headers, 'x-ratelimit-remaining'))
        local resetAfter = tonumber(getDiscordResponseHeader(headers, 'x-ratelimit-reset-after'))
        if remaining == 0 and resetAfter and resetAfter > 0 and resetAfter < math.huge then
            queue.retryAt = math.max(queue.retryAt, completedAt + math.ceil(resetAfter * 1000))
        end

        queue.inProgress = false
        processDiscordLogQueue(queue)
    end, 'POST', json.encode(entry.payload), { ['Content-Type'] = 'application/json' })
end

local function queueDiscordLog(embed, isReport)
    local webhook = GetConvar(
        isReport and 'chat_reports_webhook' or 'chat_webhook',
        ''
    )

    if webhook == '' then
        return
    end

    -- One queue per URL so distinct webhooks never block each other locally.
    local queue = discordWebhookQueues[webhook]
    if not queue then
        queue = { entries = {}, inProgress = false, waiting = false, retryAt = 0 }
        discordWebhookQueues[webhook] = queue
    end

    if #queue.entries >= 250 then
        print('Discord webhook queue is full.')
        return
    end

    local logo = GetConvar('chat_webhook_icon', '')

    embed.timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ')
    embed.footer = {
        text = GetConvar('chat_webhook_brand', 'ModernChat')
    }

    local payload = {
        username = isReport and 'Chat Reports' or 'Chat Logs',
        embeds = { embed },
        allowed_mentions = { parse = {} }
    }

    if logo ~= '' then
        payload.avatar_url = logo
        embed.footer.icon_url = logo
        embed.thumbnail = { url = logo }
    end

    local entry = {
        webhook = webhook,
        retries = 0,
        queuedAt = GetGameTimer(),
        isReport = isReport == true,
        payload = payload
    }

    -- Preserve arrival order within each webhook.
    queue.entries[#queue.entries + 1] = entry
    processDiscordLogQueue(queue)
end

local function logModerationAction(action, playerId, id, kind, text)
    local username = playerId == 0 and 'Console'
        or (GetPlayerName(playerId) or 'Disconnected player')

    local name = playerId == 0 and username
        or getCharacterDisplayName(playerId, username)

    local line = ('[%s] ID: #%s  | %s (%s) | %s'):format(
        action, id, name, playerId, text
    )

    print(line)

    queueDiscordLog({
        title = action == 'DELETE'
            and '🗑️ Message Deleted' or '💬 Message Log',
        description = action == 'DELETE'
            and 'A message was deleted by a moderator.'
            or 'A player sent a message in chat.',
        color = 0x3DA9E8,
        fields = {
            {
                name = '👤 Player',
                value = ('%s (%s)'):format(name, playerId),
                inline = true
            },
            {
                name = '🏷️ Channel',
                value = kind,
                inline = true
            },
            {
                name = '#️⃣ Message ID',
                value = '#' .. id,
                inline = true
            },
            {
                name = '💬 Message',
                value = '```\n' .. tostring(text):gsub('`', '`\226\128\139') .. '\n```',
                inline = false
            }
        }
    })
end


local function storeMessageForModeration(message, playerId, rawText)
    nextMessageId = nextMessageId + 1
    message.chatId = nextMessageId
    local senderName = playerId == 0 and 'System' or (GetPlayerName(playerId) or 'Disconnected player')
    local characterName = playerId == 0 and senderName or getCharacterDisplayName(playerId, senderName)
    moderationRecords[nextMessageId] = {
        kind = message.type or 'message',
        sender = playerId,
        senderName = senderName,
        characterName = characterName,
        text = rawText or '',
        reports = {}
    }
    moderationMessageIds[#moderationMessageIds + 1] = nextMessageId
    while #moderationMessageIds > CHAT_CONFIG.MODERATION_HISTORY_LIMIT do
        moderationRecords[table.remove(moderationMessageIds, 1)] = nil
    end
end

local function filterProfanity(value)
    if not CHAT_CONFIG.FILTER_PROFANITY then
        return value
    end
    for _, word in ipairs(CHAT_CONFIG.PROFANITY_WORDS) do
        if type(word) == 'string' and word ~= '' then
            local pattern = word:gsub('.', function(c)
                if c:match('%a') then
                    return '[' .. c:lower() .. c:upper() .. ']'
                end
                return c:gsub('(%W)', '%%%1')
            end)
            value = value:gsub('%f[%w_]' .. pattern .. '%f[^%w_]', function(match)
                return string.rep('*', #match)
            end)
        end
    end
    return value
end

local function formatChatMessage(message)
    local kind = message.type or 'message'
    local tags = { ooc = 'OOC', toxic = 'TOXIC', system = 'SYSTEM', txadmin = 'TXADMIN', me = 'ME', ['do'] = 'DO', admin = 'ADMIN ANNOUNCEMENT', anon = 'The Grapevine', report = 'ADMIN REPORT' }
    if kind ~= 'message' and not tags[kind] then kind = 'message' end
    local id = tonumber(message.chatId) or 0
    local session = tonumber(message.senderSession) or 0
    local tag = tags[kind] and ('<span class="css-tag">%s</span>'):format(tags[kind]) or ''
    local args = message.args or {}
    if type(message.message) == 'string' then
        args = message.author and { message.author, message.message } or { message.message }
    end
    local body = #args > 1 and '<span class="css-author"><span>{0}</span></span><span class="css-body">{1}</span>' or '<span>{0}</span>'
    for index = 3, #args do body = body .. (' <span>{%d}</span>'):format(index - 1) end
    local template = ('<div class="css-card css-%s" data-chat-id="%d" data-session="%d">%s<span class="css-content">%s</span></div>'):format(kind, id, session, tag, body)
    if message.template or message.templateId then
        -- Keep resource-supplied formatting rather than replacing it.
        local original = message.template or '@default'
        template = ('<div class="css-card css-%s" data-chat-id="%d" data-session="%d">%s<span class="css-content">%s</span></div>'):format(kind, id, session, tag, original)
    end
    message.template = template
    message.args = args
    message.multiline = true
    if kind == 'admin' or kind == 'report' then message.mode = '_global' end
    return message
end

local function sendMessageToClients(target, message)
    if type(target) == 'table' or type(target) == 'string' then
        message = target
        target = -1
    end
    if type(target) ~= 'number' or (type(message) ~= 'table' and type(message) ~= 'string') then
        return
    end
    if type(message) == 'string' then message = { args = { message } } end
    if not message.cssChatFormatted then
        formatChatMessage(message)
        message.cssChatFormatted = true
    end
    exports.chat:addMessage(target, message)
end

exports('addMessage', function(target, message)
    if type(target) == 'table' or type(target) == 'string' then
        message = target
        target = -1
    end
    if type(target) ~= 'number' then
        return
    end
    if type(message) == 'string' then
        message = { args = { message } }
    end
    if type(message) ~= 'table' then
        return
    end
    local copy = {}
    for key, value in pairs(message) do
        copy[key] = value
    end
    local body = type(copy.message) == 'string' and copy.message or ''
    if body == '' and type(copy.args) == 'table' then
        local parts = {}
        for _, arg in ipairs(copy.args) do
            if type(arg) == 'string' or type(arg) == 'number' then
                parts[#parts + 1] = tostring(arg)
            end
        end
        body = table.concat(parts, ' ')
    end
    -- Keep webhook entries bounded even for messages produced by other resources.
    if #body > 600 then
        local boundary = utf8.offset(body, 151)
        body = boundary and body:sub(1, boundary - 1) or body:sub(1, 150)
    end
    storeMessageForModeration(copy, 0, body)
    sendMessageToClients(target, copy)
end)

exports('registerMessageHook', function(callback)
    if type(callback) ~= 'function' then
        return
    end
    messageHooks[#messageHooks + 1] = { resource = GetInvokingResource(), callback = callback }
end)

local function validatePlayerMessage(playerId, text, kind)
    if playerId <= 0 or type(text) ~= 'string' or #text > CHAT_CONFIG.MAX_LENGTH * 4 then
        return
    end
    if kind == 'admin' and not IsPlayerAceAllowed(playerId, 'command.admin') then
        return
    end
    text = text:gsub('%c', ' '):match('^%s*(.-)%s*$')
    local length = utf8.len(text)
    if not length or length == 0 or length > CHAT_CONFIG.MAX_LENGTH then
        return
    end
    local now = GetGameTimer()
    local perChannel = lastChannelTimeByPlayer[playerId] or {}
    lastChannelTimeByPlayer[playerId] = perChannel
    local remaining = math.max(0, lastMessageTimeByPlayer[playerId]
        and CHAT_CONFIG.MESSAGE_COOLDOWN_MS - (now - lastMessageTimeByPlayer[playerId]) or 0)
    if kind == 'anon' and perChannel.anon then
        remaining = math.max(remaining,
            CHAT_CONFIG.ANONYMOUS_MESSAGE_COOLDOWN_MS - (now - perChannel.anon))
    end
    if remaining > 0 then
        if not lastCooldownNoticeTimeByPlayer[playerId] or now - lastCooldownNoticeTimeByPlayer[playerId] >= 1000 then
            lastCooldownNoticeTimeByPlayer[playerId] = now
            TriggerClientEvent('modern_chat:cooldown', playerId, remaining)
        end
        return
    end
    lastMessageTimeByPlayer[playerId] = now
    local normalized = text:lower():gsub('%s+', ' ')
    local recent = recentMessagesByPlayer[playerId] or {}
    recentMessagesByPlayer[playerId] = recent
    for key, at in pairs(recent) do
        if now - at >= CHAT_CONFIG.DUPLICATE_MESSAGE_WINDOW_MS then
            recent[key] = nil
        end
    end
    if recent[normalized] then
        sendPlayerNotice(playerId, 'Duplicate message blocked.')
        return
    end
    local rawText = text
    text = filterProfanity(text)
    local name = GetPlayerName(playerId)
    if not name then
        return
    end
    return text, rawText, name, recent, normalized, perChannel, now
end

local function getNearbyRoleplayPlayers(playerId)
    local ped = GetPlayerPed(playerId)
    if ped == 0 or not DoesEntityExist(ped) then
        return
    end

    local position = GetEntityCoords(ped)
    local bucket = GetPlayerRoutingBucket(playerId)
    local nearby = {}
    for _, player in ipairs(GetPlayers()) do
        local target = tonumber(player)
        if target and GetPlayerRoutingBucket(target) == bucket then
            local targetPed = GetPlayerPed(target)
            if targetPed ~= 0 and DoesEntityExist(targetPed)
                and #(GetEntityCoords(targetPed) - position) <= CHAT_CONFIG.ROLEPLAY_DISTANCE then
                nearby[#nearby + 1] = target
            end
        end
    end
    return nearby, ped
end

local function publishPlayerMessage(playerId, text, kind)
    local filtered, rawText, name, recent, normalized, perChannel, now = validatePlayerMessage(playerId, text, kind)
    if not filtered then return end
    text = filtered
    local isRoleplay = kind == 'me' or kind == 'do'
    local nearbyPlayers
    local senderPed
    if isRoleplay then
        nearbyPlayers, senderPed = getNearbyRoleplayPlayers(playerId)
        if not nearbyPlayers then
            sendPlayerNotice(playerId, 'You must be in the city to use this command.')
            return
        end
    end
    local anonymous = kind == 'admin' or kind == 'anon'
    if not anonymous then
        TriggerEvent('chatMessage', playerId, name, text)
        if WasEventCanceled() then
            return
        end
    end
    local displayName = anonymous and '' or getCharacterDisplayName(playerId, name)
    local message = { type = kind, args = { displayName, text } }
    local cancelled = false
    local routing = -1
    local ace = nil
    local ref = {
        updateMessage = function(update)
            if type(update) ~= 'table' then
                return
            end
            for key, value in pairs(update) do
                message[key] = value
            end
        end,
        cancel = function()
            cancelled = true
        end,
        setRouting = function(value)
            routing = value
        end,
        setSeObject = function(value)
            ace = value
        end
    }
    for _, hook in ipairs(messageHooks) do
        local hookSucceeded
        local hookError
        hookSucceeded, hookError = pcall(hook.callback, playerId, message, ref)
        if not hookSucceeded then
            print(('Message hook failed: %s'):format(hookError))
            return
        end
        if cancelled then
            return
        end
    end
    if anonymous then
        -- Only send the channel and message body to clients, never sender metadata.
        local body = message.message or (type(message.args) == 'table' and message.args[2]) or text
        if type(body) ~= 'string' then
            return
        end
        message = { type = kind, args = { body } }
    else
        message.senderId = playerId
        message.senderSession = getOrCreatePlayerSession(playerId)
    end
    local overheadText
    local senderNetworkId
    if kind == 'me' then
        overheadText = message.message or (type(message.args) == 'table' and message.args[2])
        if type(overheadText) ~= 'string' or #overheadText > CHAT_CONFIG.MAX_LENGTH * 4 then
            return
        end
        overheadText = overheadText:gsub('%c', ' '):match('^%s*(.-)%s*$')
        local length = utf8.len(overheadText)
        if not length or length == 0 or length > CHAT_CONFIG.MAX_LENGTH then
            return
        end
        senderNetworkId = NetworkGetNetworkIdFromEntity(senderPed)
        if senderNetworkId == 0 then
            return
        end
    end
    recent[normalized] = now
    perChannel[kind] = now
    storeMessageForModeration(message, playerId, rawText)
    logModerationAction('MESSAGE', playerId, message.chatId, kind, rawText)
    if type(ace) ~= 'string' then
        ace = nil
    end
    if isRoleplay then
        local allowedTargets = {}
        if type(routing) == 'table' then
            for _, target in ipairs(routing) do
                local targetId = tonumber(target)
                if targetId then
                    allowedTargets[targetId] = true
                end
            end
        elseif routing ~= -1 then
            local targetId = tonumber(routing)
            if targetId then
                allowedTargets[targetId] = true
            end
        end
        for _, target in ipairs(nearbyPlayers) do
            if (routing == -1 or allowedTargets[target]) and (not ace or IsPlayerAceAllowed(target, ace)) then
                if kind == 'me' then
                    TriggerClientEvent('modern_chat:showAction', target, {
                        id = message.chatId,
                        sender = playerId,
                        networkId = senderNetworkId,
                        session = message.senderSession,
                        text = overheadText
                    })
                else
                    sendMessageToClients(target, message)
                end
            end
        end
        return
    end
    if type(routing) == 'number' and routing == -1 and not ace then
        sendMessageToClients(-1, message)
    else
        local targets = type(routing) == 'table' and routing or (routing == -1 and GetPlayers() or { routing })
        for _, target in ipairs(targets) do
            target = tonumber(target)
            if target and target > 0 and (not ace or IsPlayerAceAllowed(target, ace)) then
                sendMessageToClients(target, message)
            end
        end
    end
end

local function registerStockMessageHook()
    exports.chat:registerMessageHook(function(playerId, message, ref)
        if playerId <= 0 or type(message.args) ~= 'table' then
            return
        end

        local mode = message.mode
        if mode and mode ~= '' and mode ~= 'all' and mode ~= '_global' then
            return
        end

        local body = message.args[#message.args]

        ref.cancel()
        publishPlayerMessage(playerId, body, CHAT_CONFIG.DEFAULT_MESSAGE_TYPE)
    end)
end

registerStockMessageHook()
AddEventHandler('onResourceStart', function(resource)
    if resource == 'chat' then registerStockMessageHook() end
end)

local lastCommandRefreshTimeByPlayer = {}
local function sendPlayerCommandSuggestions(player)
    if CHAT_CONFIG.ENABLE_OOC then
        TriggerClientEvent('chat:addSuggestion', player, '/ooc', 'Out of character chat', { { name = 'message', help = 'Your message' } })
    end
    TriggerClientEvent('chat:addSuggestion', player, '/do', 'Describe a nearby roleplay scene', { { name = 'description', help = 'What can be observed?' } })
    TriggerClientEvent('chat:addSuggestion', player, '/me', 'Display an action above your character', { { name = 'action', help = 'What is your character doing?' } })
    TriggerClientEvent('chat:addSuggestion', player, '/mute', 'Mute a player locally', { { name = 'id', help = 'Player server ID' } })
    TriggerClientEvent('chat:addSuggestion', player, '/unmute', 'Unmute a player locally', { { name = 'id', help = 'Player server ID' } })
    if hasModerationPermission(player) then
        TriggerClientEvent('chat:addSuggestion', player, '/delmsg', 'Delete a message for everyone', { { name = 'id', help = 'Message ID shown beside the timestamp' } })
    else
        TriggerClientEvent('chat:removeSuggestion', player, '/delmsg')
    end
    TriggerClientEvent('chat:addSuggestion', player, '/report', 'Privately report a chat message to administrators', { { name = 'msgId', help = 'Message ID (shown beside the timestamp)' }, { name = 'reason', help = 'Why you are reporting this message' } })
    TriggerClientEvent('chat:addSuggestion', player, '/anon', 'Post anonymously to The Grapevine', { { name = 'message', help = 'Your anonymous message' } })
    if IsPlayerAceAllowed(player, 'command.admin') then
        TriggerClientEvent('chat:addSuggestion', player, '/admin', 'Broadcast an anonymous admin announcement', { { name = 'message', help = 'Your announcement' } })
        TriggerClientEvent('chat:addSuggestion', player, '/clearchat', 'Clear chat for all players', {})
    else
        TriggerClientEvent('chat:removeSuggestion', player, '/admin')
        TriggerClientEvent('chat:removeSuggestion', player, '/clearchat')
    end
end

RegisterNetEvent('chat:init', function()
    local player = source
    if player <= 0 then
        return
    end
    local now = GetGameTimer()
    if lastCommandRefreshTimeByPlayer[player] and now - lastCommandRefreshTimeByPlayer[player] < 2000 then
        return
    end
    lastCommandRefreshTimeByPlayer[player] = now
    sendPlayerCommandSuggestions(player)
end)
AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() and resource ~= 'chat' then return end
    SetTimeout(1000, function()
        for _, player in ipairs(GetPlayers()) do
            sendPlayerCommandSuggestions(tonumber(player))
        end
    end)
end)

if CHAT_CONFIG.ENABLE_OOC then
    RegisterCommand('ooc', function(playerId, _, rawCommand)
        publishPlayerMessage(playerId, rawCommand:sub(5), 'ooc')
    end, false)
end

RegisterCommand('do', function(playerId, _, rawCommand)
    publishPlayerMessage(playerId, rawCommand:sub(3), 'do')
end, false)

RegisterCommand('me', function(playerId, _, rawCommand)
    publishPlayerMessage(playerId, rawCommand:sub(3), 'me')
end, false)

RegisterCommand('admin', function(playerId, _, rawCommand)
    publishPlayerMessage(playerId, rawCommand:sub(6), 'admin')
end, true)

RegisterCommand('clearchat', function(playerId)
    if playerId ~= 0 and not IsPlayerAceAllowed(playerId, 'command.admin') then
        return
    end

    TriggerClientEvent('chat:clear', -1)

    local name = playerId == 0 and 'Console'
        or getCharacterDisplayName(playerId, GetPlayerName(playerId) or 'Disconnected player')

    print(('[CLEAR CHAT] %s (%s) cleared the chat.'):format(name, playerId))
end, false)

RegisterCommand('anon', function(playerId, _, rawCommand)
    publishPlayerMessage(playerId, rawCommand:sub(5), 'anon')
end, false)
local function setPlayerMuteState(playerId, args, muted)
    if playerId <= 0 then
        return
    end
    local target = tonumber(args[1])
    if not target or target < 1 or target % 1 ~= 0 or not GetPlayerName(target) or target == playerId then
        sendPlayerNotice(playerId, 'Enter a valid server ID belonging to another connected player.')
        return
    end
    TriggerClientEvent('modern_chat:mute', playerId, getOrCreatePlayerSession(target), muted, GetPlayerName(target))
end

RegisterCommand('mute', function(playerId, args)
    setPlayerMuteState(playerId, args, true)
end, false)

RegisterCommand('unmute', function(playerId, args)
    setPlayerMuteState(playerId, args, false)
end, false)

RegisterCommand('report', function(playerId, args, rawCommand)
    if playerId <= 0 or not GetPlayerName(playerId) then
        return
    end
    local idText = args[1] or ''
    local id = idText:match('^#?(%d+)$')
    id = id and tonumber(id)
    local reason = type(rawCommand) == 'string' and rawCommand:match('^%S+%s+%S+%s+(.+)$') or ''
    if #reason > CHAT_CONFIG.REPORT_MAX_LENGTH * 4 then
        sendPlayerNotice(playerId, 'Report reason is too long.')
        return
    end
    reason = reason:gsub('%c', ' '):match('^%s*(.-)%s*$')
    local length = utf8.len(reason)
    if not id or not length or length == 0 or length > CHAT_CONFIG.REPORT_MAX_LENGTH then
        sendPlayerNotice(playerId, 'Usage: /report [msgId] [reason]')
        return
    end
    local session = getOrCreatePlayerSession(playerId)
    local record = moderationRecords[id]
    if not record then
        sendPlayerNotice(playerId, 'Message not found or no longer available to report.')
        return
    end
    if record.reports[session] then
        sendPlayerNotice(playerId, 'You have already reported this message.')
        return
    end
    local now = GetGameTimer()
    if lastReportTimeByPlayer[playerId]
        and now - lastReportTimeByPlayer[playerId] < CHAT_CONFIG.REPORT_COOLDOWN_MS then
        sendPlayerNotice(playerId, ('Please wait %ds before submitting another report.'):format(
            math.ceil((CHAT_CONFIG.REPORT_COOLDOWN_MS - (now - lastReportTimeByPlayer[playerId])) / 1000)
        ))
        return
    end
    lastReportTimeByPlayer[playerId] = now
    record.reports[session] = true
    local reporter = GetPlayerName(playerId)
    local reporterCharacterName = getCharacterDisplayName(playerId, reporter)
    local reportedCharacterName = record.characterName or record.senderName
    local report = {
        id = id,
        reporter = reporterCharacterName,
        reporterId = playerId,
        reportedPlayer = reportedCharacterName,
        reportedPlayerId = record.sender,
        reason = reason,
        original = record.text
    }
    for _, player in ipairs(GetPlayers()) do
        local target = tonumber(player)
        if hasModerationPermission(target) then
            TriggerClientEvent('modern_chat:adminReport', target, report)
        end
    end
    local line = ('[REPORT] ID: #%s | Reported by: %s (%s) | Reported player: %s (%s) | Reason: %s | Original message: %s'):format(
        id,
        reporterCharacterName,
        playerId,
        reportedCharacterName,
        record.sender,
        reason,
        record.text
    )
    print(line)

    queueDiscordLog({
        title = '⚠️ Message Report',
        description = 'A player has reported a chat message for review.',
        color = 0xEF5C52,
        fields = {
            {
                name = '👤 Reported By',
                value = ('%s (%s)'):format(reporterCharacterName, playerId),
                inline = true
            },
            {
                name = '🎯 Reported Player',
                value = ('%s (%s)'):format(reportedCharacterName, record.sender),
                inline = true
            },
            {
                name = '#️⃣ Message ID',
                value = '#' .. id,
                inline = true
            },
            {
                name = '🚩 Reason',
                value = reason,
                inline = false
            },
            {
                name = '💬 Original Message',
                value = '```\n' .. tostring(record.text):gsub('`', '`\226\128\139') .. '\n```',
                inline = false
            }
        }
    }, true)
    sendPlayerNotice(playerId, ('Report for message #%d submitted.'):format(id))
end, false)

RegisterCommand('delmsg', function(playerId, args)
    if not hasModerationPermission(playerId) then
        return
    end
    local id = tonumber(args[1])
    local record = id and moderationRecords[id]
    if not record or record.deleted then
        if playerId > 0 then
            sendPlayerNotice(playerId, 'Message not found or already deleted.')
        end
        return
    end
    record.deleted = true
    TriggerClientEvent('modern_chat:deleteMessage', -1, id)
    logModerationAction('DELETE', playerId, id, record.kind, record.text)
    if playerId > 0 then
        sendPlayerNotice(playerId, ('Message #%d deleted.'):format(id))
    end
end, true)

AddEventHandler('playerDropped', function()
    lastReportTimeByPlayer[source] = nil
    playerSessions[source] = nil
    lastChannelTimeByPlayer[source] = nil
    recentMessagesByPlayer[source] = nil
    lastCommandRefreshTimeByPlayer[source] = nil
    lastMessageTimeByPlayer[source] = nil
    lastCooldownNoticeTimeByPlayer[source] = nil
end)

AddEventHandler('onResourceStop', function(resource)
    for i = #messageHooks, 1, -1 do
        if messageHooks[i].resource == resource then
            table.remove(messageHooks, i)
        end
    end
end)
