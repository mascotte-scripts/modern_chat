# ModernChat

ModernChat is a modern, lightweight and framework-compatible chat theme for FiveM, designed to enhance the existing chat resource without replacing it.

## Features

- Modern, animated chat interface
- Character names and headshots
- Standalone, QBCore, NDCore and custom framework support
- Colour-coded chat channels
- Local roleplay commands
- Anonymous messaging through The Grapevine
- Message reporting and moderation
- Player muting
- Admin announcements with notification sounds
- Message cooldowns and duplicate prevention
- Optional profanity filtering
- Discord message and report logging
- Configurable settings

## Installation

1. Download ModernChat.
2. Place the `modern_chat` folder in your server's resources directory.
3. Add the following to your `server.cfg`:

```cfg
ensure chat
ensure modern_chat
```

ModernChat requires the original FiveM chat resource.

## Framework Support

ModernChat supports the following frameworks:

| Framework | Convar Value |
|---|---|
| Standalone | `standalone` |
| QBCore | `qbcore` |
| NDCore | `ndcore` |
| Custom | `custom` |

Select your framework in `server.cfg`:

```cfg
set chat_framework "standalone"
```

Ensure your framework starts before ModernChat.

For unsupported frameworks, select `custom` and modify the `getCustomName()` function in `exports.lua` to return the character's first and last name.

Standalone mode uses the player's FiveM name.

## Discord Integration

ModernChat supports separate Discord webhooks for message logs and player reports, using styled embeds.

Add the following to your `server.cfg`:

```cfg
set chat_webhook ""
set chat_reports_webhook ""
set chat_webhook_icon ""
set chat_webhook_brand "ModernChat"
set chat_webhook_debug 0
```

| Convar | Description |
|---|---|
| `chat_webhook` | Message logging webhook |
| `chat_reports_webhook` | Player report webhook |
| `chat_webhook_icon` | Public URL to your server logo |
| `chat_webhook_brand` | Server name displayed on embeds |
| `chat_webhook_debug` | Enable webhook diagnostics |

Discord integration is optional. Leave the webhook URLs empty to disable it.

Keep webhook URLs private and use `set`, not `setr` or `sets`.

## Commands

| Command | Description |
|---|---|
| `/ooc [message]` | Out-of-character chat |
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

The `command.admin` permission provides access to admin announcements and chat clearing. The `command.delmsg` permission provides access to message deletion and incoming player reports.

## Configuration

Additional settings can be modified in `config.lua`, including:

- Message length
- Message cooldowns
- Profanity filtering
- Roleplay distance
- Action display duration
- Notification sounds
- Moderation history
- Report cooldowns

## Exports

### Get Character Name

```lua
local name = exports.modern_chat:GetCharacterName(source)
```

### Send a Message

```lua
exports.modern_chat:addMessage(-1, {
    type = 'system',
    args = { 'Welcome to the server!' }
})
```

### Register a Message Hook

```lua
exports.modern_chat:registerMessageHook(function(playerId, message, ref)
    -- Custom message handling
end)
```

## Author

Developed by **Mascotte45**.
