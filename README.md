# AdminChat_s2m

Admin messages for CS2 servers as one [Source2Mod](https://source2mod.net) SourcePawn plugin: announcements in chat, in the center of the screen and in the HTML hint panel, an admin-only chat, private messages, and SourceMod's `@` shortcuts in chat — what SourceMod's basechat does. The plugin is `admin_chat` (`admin_chat.smx`).

## Install

Drop the release's `addons/source2mod` next to the other Source2Mod files:

- `plugins/admin_chat.smx`
- `translations/admin_chat.phrases.txt`

Then give your admins the permission `admin.chat` in `addons/source2mod/configs/permissions.json` (Source2Mod's permissions).

On the first start Source2Mod writes `addons/source2mod/configs/admin_chat/config.json`; a change to it is picked up while the server runs.

| Key | Default | |
|---|---|---|
| `ShowNames` | `true` | the admin's name on `sm_say`, `csay` and `hsay`; `false` shows `ADMIN` (the admin still sees their own name) |
| `HintSeconds` | `5` | how long `hsay` stays on the screen |
| `TeamChatToAdmins` | `true` | `say_team @message` reaches the admins, from anybody |
| `ChatShortcuts` | `true` | `say @`, `@@` and `@@@` for admins (below) |

## Commands

Each command is its name on the console and `!<name>` / `/<name>` in chat. The engine already has `say`, so on the console that one is `sm_say`; in chat it is `!say` all the same (Source2Mod v1.0.70 or newer, which takes a chat command without its `sm_` prefix; an older core wants `!sm_say`). All take `admin.chat`; the server console may run them.

| Command | |
|---|---|
| `sm_say <message>` | everybody's chat, as `(ADMIN) name: message` |
| `csay <message>` | the center of everybody's screen |
| `hsay <message>` | the center HTML panel, CS2's hint (the message is shown as text, not as HTML) |
| `chat <message>` | the admins only, as `(ADMINS) name: message` |
| `psay <target> <message>` | one player; the sender and the other admins see it too, so no private message is hidden from them |

A message is the rest of the line as typed, colons included (`sm_say meet at 20:00`); a message in quotes loses them.

## In chat

| Typed | Who | Goes to |
|---|---|---|
| `say_team @message` | anybody | the admins, as `(TO ADMINS) name: message` — a player asking for help |
| `say @message` | an admin | everybody, as `sm_say` |
| `say @@target message` | an admin | one player, as `psay` |
| `say @@@message` | an admin | the center of the screen, as `csay` |

For a player without `admin.chat`, `say @...` is ordinary chat. A shortcut line itself does not show in chat; only the message it sends does.

Every message is logged with who sent it and their SteamID.

## Build

Against the Source2Mod SDK (`SOURCE2MOD_SDK`), same as the other Source2Mod plugins:

```bash
export SOURCE2MOD_SDK=/path/to/source2mod-sdk
# CMake
cmake -S . -B build -G Ninja && cmake --build build
# AMBuild (what the CI uses)
mkdir build && cd build && python ../configure.py && ambuild
```

The include set and spcomp come from the SDK (`SPCOMP` overrides spcomp). The plugin lands in `build/addons/source2mod/plugins/admin_chat.smx`, the phrases next to it in `translations/`.

A line appended to `pushbuild.txt` on `main` makes the CI cut the next tag and publish the release (one archive: a `.smx` is the same on Linux and Windows).

## Translations

`translations/admin_chat.phrases.txt` has every language of the core's `configs/languages.cfg` — the 32 SourceMod shipped for CS:GO, English and Czech included — in that one file; the targeting errors come from the core's `common.phrases`. A language of your own goes next to them in each phrase; a phrase it lacks falls back to English.

## License

GPLv3, with the same linking exception as Source2Mod. See `LICENSE`.
