# ModernChat

ModernChat is a lightweight, modern and framework-compatible chat theme for FiveM that enhances the existing chat resource without replacing it.

## Features

- Modern chat interface with animated messages
- Character names and headshots
- Standalone and multi-framework support
- Colour-coded chat channels
- Consecutive message grouping
- Message timestamps and unique IDs
- Local roleplay commands
- Anonymous messaging through The Grapevine
- Player muting and unmuting
- Message reporting and deletion
- Admin announcements with notification sounds
- Admin chat clearing
- Message cooldowns and duplicate prevention
- Optional profanity filtering
- Discord logging with styled embeds

## Installation

1. Download ModernChat.
2. Place the `modern_chat` folder in your resources directory.
3. Add the following to your `server.cfg`:

```cfg
ensure chat
ensure modern_chat
```

## Framework Support

Select your preferred framework by adding the corresponding convar to your `server.cfg`.

| Framework | Convar |
|---|---|
| Standalone | `set chat_framework "standalone"` |
| QBCore | `set chat_framework "qbcore"` |
| NDCore | `set chat_framework "ndcore"` |
| Custom | `set chat_framework "custom"` |

Standalone mode uses the player's FiveM username. Supported frameworks use the player's character name.

For custom framework integration, modify the `getCustomName()` function in `exports.lua` to retrieve character names from your framework.

Ensure your framework starts before ModernChat.

## Discord Integration

ModernChat supports separate Discord webhooks for message logs and player reports. Both use styled embeds containing relevant message information, character names, message IDs and timestamps.

Add the following convars to your `server.cfg`:

```cfg
set chat_webhook ""
set chat_reports_webhook ""
set chat_webhook_icon ""
set chat_webhook_brand "ModernChat"
set chat_webhook_debug 0
```

| Convar | Description |
|---|---|
| `set chat_webhook ""` | Message logging webhook URL |
| `set chat_reports_webhook ""` | Message reporting webhook URL |
| `set chat_webhook_icon ""` | Public image URL for your server logo |
| `set chat_webhook_brand "ModernChat"` | Branding displayed on Discord embeds |
| `set chat_webhook_debug 0` | Webhook performance diagnostics (0 = disabled, 1 = enabled) |

Discord integration is optional. Leave the webhook URLs empty to disable it.

Keep webhook URLs private and use `set` rather than `setr` or `sets`.

## Commands

| Command | Description |
|---|---|
| `/ooc [message]` | Send an out-of-character message |
| `/me [action]` | Display an action above your character |
| `/do [description]` | Describe a nearby roleplay scene |
| `/anon [message]` | Post anonymously to The Grapevine |
| `/mute [playerId]` | Mute a player locally |
| `/unmute [playerId]` | Unmute a player |
| `/report [msgId] [reason]` | Report a message to administrators |
| `/admin [message]` | Broadcast an admin announcement |
| `/delmsg [msgId]` | Delete a message |
| `/clearchat` | Clear the chat for all players |

## Permissions

ModernChat uses FiveM's ACE permission system.

```cfg
add_ace group.admin command.admin allow
add_ace group.admin command.delmsg allow
```

| Permission | Access |
|---|---|
| `command.admin` | Admin announcements and chat clearing |
| `command.delmsg` | Message deletion and incoming player reports |

## Configuration

Additional settings can be modified in `config.lua`.

- Maximum message length
- Message cooldowns
- Anonymous message cooldowns
- Duplicate message prevention
- Message grouping
- Profanity filtering and prohibited words
- Roleplay proximity distance
- Overhead action duration
- Notification sounds
- Moderation history limit
- Report cooldowns

## Exports

### Get Character Name

Returns the player's name using the configured framework.

```lua
local name = exports.modern_chat:GetCharacterName(source)
```

### Send a Message

Send a formatted message to a specific player or all connected players.

```lua
exports.modern_chat:addMessage(-1, {
    type = 'system',
    args = { 'Welcome to the server!' }
})
```

Use `-1` to broadcast a message to all players or provide a player's server ID to send it privately.

### Register a Message Hook

Register a callback to intercept and modify player messages.

```lua
exports.modern_chat:registerMessageHook(function(playerId, message, ref)
    -- Custom message handling
end)
```

## Dependencies

- FiveM's default `chat` resource.
- A supported framework (optional).

## Author

Developed by **Mascotte45**.
