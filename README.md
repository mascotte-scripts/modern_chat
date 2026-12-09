# ModernChat

A modern, framework-compatible FiveM chat theme and moderation resource by **Mascotte45**.

ModernChat extends the original `chat` resource instead of launching a replacement NUI. The stock chat continues to own its input, focus, history, visibility controls and command execution. ModernChat supplies themed cards, identity resolution, roleplay commands and moderation.

## Features

- Character names for supported frameworks, with a FiveM-name fallback.
- Character headshots for streamed-in peds, with initials when a portrait is unavailable.
- Colour-coded cards, timestamps, message IDs, grouped messages and slide-in animations.
- Local `/me` actions in white above the character and nearby `/do` descriptions.
- Anonymous Grapevine messages and administrator announcements.
- Player muting, private reports, message deletion and global chat clearing.
- Server-side message limits, cooldowns, duplicate detection and optional profanity filtering.
- Separate blue Discord message-log embeds and red report embeds, with rate-limit-aware delivery queues.

## Installation

1. Extract the `modern_chat` folder into your FiveM server's `resources` directory.
2. Stop and remove the previous `css_chat` resource if upgrading. Do not run two chat themes together.
3. Keep the original FiveM `chat` resource installed and enabled. Do not replace its files.
4. Add the configuration below to `server.cfg`. Start your selected framework before ModernChat. No framework is required for standalone mode.
5. Restart the server (recommended when switching from a previous theme). For later configuration changes, run `restart modern_chat` after applying the convars.

```cfg
# Choose one framework: standalone, qbcore, ndcore, custom
set chat_framework "standalone"

# Optional Discord logging (leave blank to disable)
set chat_webhook ""
set chat_reports_webhook ""
set chat_webhook_icon ""
set chat_webhook_brand "ModernChat"
set chat_webhook_debug 0

# ACE permissions (adjust group.admin to match your server)
add_ace group.admin command.admin allow
add_ace group.admin command.delmsg allow

ensure chat
# Ensure qb-core, ND_Core or your custom framework here if selected.
ensure modern_chat
```

Remove any old `ensure css_chat` entry and any chat-console filters added specifically for the old theme. Do not use `setr` or `sets` for webhook URLs: keep the secrets server-side. Never publish your actual webhook URLs in a repository or public configuration.

## Framework integration

Select one adapter using the `chat_framework` convar. The selection is case-insensitive. All framework-specific code is in the server-only `exports.lua` file. No database or framework files need to be modified.

| Value | Name source | Required resource |
| --- | --- | --- |
| `standalone` | `GetPlayerName(source)` | None |
| `qbcore` | QBCore player data: `charinfo.firstname` and `charinfo.lastname` | `qb-core` |
| `ndcore` | NDCore active player: `firstname` and `lastname` | `ND_Core` |
| `custom` | Custom identity adapter | Your own framework (example: `core`) |

### QBCore

```cfg
set chat_framework "qbcore"
ensure chat
ensure qb-core
ensure modern_chat
```

The adapter uses `exports['qb-core']:GetCoreObject()` followed by `core.Functions.GetPlayer(source)` and `PlayerData.charinfo`. See the [QBCore player data documentation](https://github.com/qbcore-framework/qb-docs/blob/main/qb-core/player-data.md).

### NDCore

```cfg
set chat_framework "ndcore"
ensure chat
ensure ND_Core
ensure modern_chat
```

The adapter uses `exports['ND_Core']:getPlayer(source)` and the active character's `firstname` and `lastname`. See the [NDCore server functions](https://ndcore.dev/core/server/functions) and [player data](https://ndcore.dev/core/playerdata) documentation.

### Custom framework

```cfg
set chat_framework "custom"
ensure chat
ensure core
ensure modern_chat
```

Edit `getCustomName()` in `exports.lua` to match your framework. The included example uses the Mimesis-style `core:GetIdentity()` export:

```lua
local function getCustomName(playerId)
    if GetResourceState('core') ~= 'started' then
        return nil
    end
    local character = exports.core:GetIdentity(playerId)
    if character then
        return character.first_name, character.last_name
    end
end
```

Return the first and last names as separate strings, or return one full-name string. Return `nil` if there is no active character. `playerId` is the server ID, not a database character ID. A missing framework, unloaded character, invalid adapter or adapter error falls back to the FiveM name; an adapter exception is logged once until recovery. The resolver reads the active character at use time, so character switches do not require a ModernChat restart. The character name recorded at message time is retained for later reports.

Other server resources can use the name resolver directly:

```lua
local name = exports.modern_chat:GetCharacterName(source)
```

## Convars

Set these on the server before starting ModernChat. Blank webhook values disable only the corresponding destination. Use separate Discord webhooks if you want logs and reports to reach separate channels.

| Convar | Default | Description |
| --- | --- | --- |
| `chat_framework` | `standalone` | Identity adapter: `standalone`, `qbcore`, `ndcore`, `custom` |
| `chat_webhook` | Empty | Discord webhook URL for player messages and deletions |
| `chat_reports_webhook` | Empty | Discord webhook URL for player reports |
| `chat_webhook_icon` | Empty | Public HTTPS logo image used for webhook avatars, thumbnails and footer icons |
| `chat_webhook_brand` | `ModernChat` | Discord embed footer text (e.g. your server name) |
| `chat_webhook_debug` | `0` | Set to `1` for queue and HTTP response timing in the server console |

### Discord setup

In Discord, create a webhook in each intended channel under **Edit Channel → Integrations → Webhooks**. Copy the URLs to the relevant server-only convars. The message log uses blue embeds and the report log uses red embeds. Each includes the character name, server ID and message ID; reports also include the reason and original message. Anonymous senders remain anonymous in public chat, but are identifiable in private moderation logs. Restrict access to those channels accordingly.

Requests dispatch immediately when their queue is ready. Different URLs use independent queues; Discord rate-limit headers and `retry_after` determine when to resume. The queue is in memory, bounded to 250 pending entries per URL, and retries HTTP 429 responses up to two times. Other HTTP failures are logged, not retried. Restarting the resource loses queued items and moderation history. Discord logs contain uncensored original text for moderation even when the displayed text is filtered.

## Configuration

`config.lua` contains the shared gameplay settings. Common options:

| Setting | Default | Purpose |
| --- | --- | --- |
| `MAX_LENGTH` | 150 | Maximum player message length |
| `MESSAGE_COOLDOWN_MS` | 2000 | Delay between messages |
| `ANONYMOUS_MESSAGE_COOLDOWN_MS` | 10000 | Additional Grapevine cooldown |
| `DUPLICATE_MESSAGE_WINDOW_MS` | 30000 | Duplicate-message detection window |
| `FILTER_PROFANITY` | false | Enable the whole-word, case-insensitive filter |
| `PROFANITY_WORDS` | Example list | Words to censor when filtering is enabled |
| `ENABLE_OOC` | true | Enable `/ooc` |
| `ROLEPLAY_DISTANCE` | 15.0 | Range of `/me` and `/do` in game metres |
| `ME_DISPLAY_TIME_MS` | 7000 | Overhead action duration |
| `MODERATION_HISTORY_LIMIT` | 1000 | Number of retained reportable records |
| `REPORT_COOLDOWN_MS` | 15000 | Report cooldown |
| `REPORT_MAX_LENGTH` | 150 | Maximum report reason length |
| `ADMIN_ALERT_SOUND` | GTA phone tone | Sound for admin announcements and reports |
| `PORTRAIT_DEBUG` | false | Additional client/NUI portrait diagnostics |
| `DEFAULT_MESSAGE_TYPE` | `message` | Channel for normal stock chat messages |

The bundled theme uses a 30-second grouping window and 5-second priority-alert window in `html/app.js`. Stock chat controls native history and visibility; the legacy `MAX_HISTORY`, `VISIBLE_TIME_MS`, `GROUP_WINDOW_MS` and `SOUNDS_ENABLED_BY_DEFAULT` keys are retained in the configuration for compatibility but do not configure those native/theme behaviours.

## Commands

| Command | Description | Permission |
| --- | --- | --- |
| `/ooc <message>` | Global out-of-character chat | Everyone (when enabled) |
| `/do <description>` | Nearby green description card | Everyone |
| `/me <action>` | Nearby white overhead text | Everyone |
| `/anon <message>` | Anonymous Grapevine message | Everyone |
| `/mute <server ID>` | Hide another player's messages locally | Everyone |
| `/unmute <server ID>` | Undo local mute | Everyone |
| `/report <message ID> <reason>` | Send a private moderation report | Everyone |
| `/admin <message>` | Anonymous administrator announcement | `command.admin` |
| `/clearchat` | Clear visible chat for all players | `command.admin` or console |
| `/delmsg <message ID>` | Delete a specific message | `command.delmsg` or console |

The stock chat owns its keybinds. `/clearchat` does not erase the moderation records or Discord logs. Reports are shown in-game only to users with `command.delmsg`. Local roleplay messages respect routing buckets and distance. Message IDs and moderation records are session-local and reset on resource restart; restart the server or clear stale chat history when upgrading.

## Exports

Server-side:

```lua
local name = exports.modern_chat:GetCharacterName(source)

exports.modern_chat:addMessage(-1, {
    type = 'system',
    args = { 'Welcome to the server.' }
})

exports.modern_chat:registerMessageHook(function(playerId, message, ref)
    -- ref.updateMessage(table), ref.cancel(), ref.setRouting(targets),
    -- and ref.setSeObject(acePermission) are available.
end)
```

The `addMessage` server export assigns a moderation ID. The client export `addMessage` delegates to the original chat. Client-side `addSuggestion` and `removeSuggestion` also delegate to stock chat. These exports do not replace the original `chat` exports.

## Troubleshooting and compatibility

- **Two chat interfaces:** remove other replacement chats/themes and the old `css_chat` resource. ModernChat has no independent `ui_page`.
- **FiveM names instead of character names:** verify `chat_framework`, framework resource names, load order and the active character. For custom frameworks, edit only `exports.lua`.
- **Headshot shows initials:** the sender's ped must be streamed in on the receiving client, and CEF must be able to read the headshot texture. Enable `PORTRAIT_DEBUG` and check F8 for details.
- **No Discord posts:** check server-only convars and webhook permissions. Enable `chat_webhook_debug` and inspect HTTP status codes. HTTP 204 indicates Discord accepted the request.
- **Duplicate console messages:** ModernChat intercepts the stock global message hook and delivers through `chat:addMessage` rather than the native global routing path. Other registered chat modes are left to their owning resource. Avoid conflicting routing hooks, duplicate roleplay commands or other resources that independently print player messages.
- **Admin command access:** ensure your administrator principals have the relevant ACE permissions. ModernChat does not automatically map framework roles to ACE groups.
- **Other resources:** the `modern_chat:*` network event names replace the old `css_chat:*` names. Update direct references in custom resources to the new names and change export calls to `exports.modern_chat`.

The native `chat` resource remains required. Other frameworks and their versions may change their identity APIs; adapt `exports.lua` as needed. No live FiveM/Discord test is included in this package; verify on your server before public deployment.

## Author

Mascotte45
