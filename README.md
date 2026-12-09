````
# ModernChat

ModernChat is a modern, lightweight and framework-compatible chat theme for FiveM that enhances the existing chat resource without replacing it.

## Features

- Modern chat interface with animated messages
- Character names and headshots
- Multiple framework integrations
- Colour-coded chat channels
- Local roleplay commands
- Anonymous messaging through The Grapevine
- Message reporting and moderation
- Local player muting
- Admin announcements with notification sounds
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

## Framework Integration

ModernChat supports the following frameworks:

| Framework | Convar |
|---|---|
| Standalone | `standalone` |
| QBCore | `qbcore` |
| NDCore | `ndcore` |
| Custom | `custom` |

Select your framework in `server.cfg`:

```cfg
set chat_framework "standalone"
```

Standalone mode uses the player's FiveM username.

For custom frameworks, edit `getCustomName()` in `exports.lua` to retrieve character names using your framework's identity system.

Ensure your framework starts before ModernChat.

## Discord Integration

ModernChat supports separate webhooks for chat logs and player reports, with styled embeds containing character names, message IDs, timestamps and report information.

```cfg
set chat_webhook ""
set chat_reports_webhook ""
set chat_webhook_icon ""
set chat_webhook_brand "ModernChat"
set chat_webhook_debug 0
```

| Convar | Description |
|---|---|
| `chat_webhook` | Message logging webhook URL |
| `chat_reports_webhook` | Message reporting webhook URL |
| `chat_webhook_icon` | Public URL to your server logo |
| `chat_webhook_brand` | Branding displayed on Discord embeds |
| `chat_webhook_debug` | Enable webhook diagnostics |

Discord integration is optional. Leave the webhook URLs empty to disable it.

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
| `command.delmsg` | Message deletion and incoming reports |

## Configuration

Additional settings can be modified in `config.lua`, including:

- Maximum message length
- Message cooldowns
- Duplicate message prevention
- Profanity filtering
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

Send a formatted message to a specific player or all players.

```lua
exports.modern_chat:addMessage(-1, {
    type = 'system',
    args = { 'Welcome to the server!' }
})
```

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
````
