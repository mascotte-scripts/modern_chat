# ModernChat

![Preview](https://gcdnb.pbrd.co/images/q9O9IS7DQmaE.png)

ModernChat is a modern, lightweight chat theme for FiveM, designed to enhance the default chat interface with improved visuals, roleplay features and moderation tools.

## Features

- Modern, animated chat interface
- Character names and headshots
- Standalone and multi-framework support
- Colour-coded chat channels
- Message grouping, timestamps and IDs
- Local roleplay commands
- Anonymous messaging
- Player muting
- Message reporting and deletion
- Admin announcements and notification sounds
- Spam prevention and profanity filtering
- Discord logging with styled embeds

## Installation

1. Download ModernChat.
2. Place `modern_chat` in your server's resources directory.
3. Configure your preferred settings.
4. Add the following to your `server.cfg`:

```cfg
ensure chat
ensure modern_chat
```

## Framework Support

Add the appropriate convar to your `server.cfg` before starting ModernChat.

| Framework | Convar |
|---|---|
| Standalone | `set chat_framework "standalone"` |
| QBCore | `set chat_framework "qbcore"` |
| NDCore | `set chat_framework "ndcore"` |
| Custom | `set chat_framework "custom"` |

Standalone mode uses FiveM usernames. Framework integrations use character names.

For custom framework support, configure `getCustomName()` in `exports.lua`.

## Discord Integration

Discord integration is optional and supports separate webhooks for message logs and player reports.

| Convar | Description |
|---|---|
| `set chat_webhook ""` | Message logging webhook |
| `set chat_reports_webhook ""` | Message reporting webhook |
| `set chat_webhook_icon ""` | Server logo URL |
| `set chat_webhook_brand "ModernChat"` | Embed branding |
| `set chat_webhook_debug 0` | Webhook diagnostics |

Leave the webhook URLs empty to disable Discord logging.

## Commands

| Command | Description |
|---|---|
| `/ooc [message]` | Out-of-character chat |
| `/me [action]` | Display an action above your character |
| `/do [description]` | Describe a nearby roleplay scene |
| `/anon [message]` | Send an anonymous message |
| `/mute [playerId]` | Mute a player |
| `/unmute [playerId]` | Unmute a player |
| `/report [msgId] [reason]` | Report a message |

### Admin Commands

| Command | Description |
|---|---|
| `/admin [message]` | Broadcast an announcement |
| `/delmsg [msgId]` | Delete a message |
| `/clearchat` | Clear the chat for everyone |

## Permissions

```cfg
add_ace group.admin command.admin allow
add_ace group.admin command.delmsg allow
```

## Configuration

Additional settings, including message limits, cooldowns, profanity filtering, roleplay distances and notification sounds, can be customised in `config.lua`.

## Requirements

- FiveM's default `chat` resource.

## Author

Developed by **Mascotte45**.
