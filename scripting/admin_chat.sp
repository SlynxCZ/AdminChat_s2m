/**
 * vim: set ts=4 sw=4 tw=99 noet:
 * =============================================================================
 * AdminChat_s2m
 * Copyright (C) 2026 Michal "Slynx (˙·٠● S l y n x ●٠·˙)" Přikryl.
 * =============================================================================
 *
 * This program is free software; you can redistribute it and/or modify it under
 * the terms of the GNU General Public License, version 3.0, as published by the
 * Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful, but WITHOUT
 * ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
 * FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more
 * details.
 *
 * You should have received a copy of the GNU General Public License along with
 * this program.  If not, see <http://www.gnu.org/licenses/>.
 *
 * As a special exception, Michal "Slynx (˙·٠● S l y n x ●٠·˙)" Přikryl gives
 * you permission to link the code of this program (as well as its derivative
 * works) to "Counter-Strike 2," "Source 2," "Steam," and any Game MODs or
 * server software running on software by Valve Corporation. You must obey the
 * GNU General Public License in all respects for all other code used.
 *
 * Additionally, this exception applies to all derivative works unless
 * otherwise stated in LICENSE.txt.
 *
 * Authors:
 *   - Michal "Slynx (˙·٠● S l y n x ●٠·˙)" Přikryl
 *
 * Project: AdminChat_s2m
 */

/*
 * Admin messages on Source2Mod, in SourcePawn: what SourceMod's basechat does.
 *
 *   sm_say <message>             -> everybody's chat, as an admin message
 *   sm_csay <message>            -> the center of everybody's screen
 *   sm_hsay <message>            -> the center HTML panel (CS2's hint)
 *   sm_chat <message>            -> the admins only
 *   sm_psay <target> <message>   -> one player (and the admins see it too)
 *
 * And SourceMod's chat shortcuts, typed in chat:
 *
 *   say_team @message  -> to the admins, from anybody (a player asking for help)
 *   say @message       -> sm_say       \
 *   say @@target text  -> sm_psay       > admins only; for anybody else the
 *   say @@@message     -> sm_csay      /  line is ordinary chat
 *
 * Who is an admin here is the core's permission admin.chat
 * (configs/permissions.json). Every message is logged with who sent it.
 */

#include <source2mod/api>

// Generated from plugin-metadata.json by tools/version_gen.py.
#include "version_gen"

#pragma semicolon 1
#pragma newdecls required

public Plugin myinfo =
{
	name = PLUGIN_DISPLAY_NAME,
	author = PLUGIN_AUTHOR,
	description = PLUGIN_DESCRIPTION,
	version = PLUGIN_FULL_VERSION,
	url = PLUGIN_URL
};

#define MAX_PLAYERS 64
#define MAX_NAME_LENGTH 128
#define MAX_MESSAGE 384

#define PERM_CHAT "admin.chat"

/* ============================================================================
 *   Config (configs/admin_chat/config.json)
 * ========================================================================== */

enum struct Settings
{
	bool showNames;         // the admin's name on sm_say / sm_csay / sm_hsay, else "ADMIN"
	int hintSeconds;        // how long sm_hsay stays
	bool teamChatToAdmins;  // say_team @message reaches the admins
	bool chatShortcuts;     // say @ / @@ / @@@ for admins
}

Settings g_Settings;

public void OnPluginStart()
{
	Source2ModTranslations.LoadPhraseFile("common.phrases");
	Source2ModTranslations.LoadPhraseFile("admin_chat.phrases");

	RegisterConfig();

	RegisterChatCommand("say", Cmd_Say);
	RegisterChatCommand("csay", Cmd_CSay);
	RegisterChatCommand("hsay", Cmd_HSay);
	RegisterChatCommand("chat", Cmd_Chat);
	RegisterChatCommand("psay", Cmd_PSay);

	Source2ModHooks.Hook(HookPoint_PlayerChat, OnPlayerChat, false);
}

// sm_<name> on the console (and "!sm_say" in chat), and the bare name in chat
// only: "!say", "/chat". The bare names go through Cmd_ChatOnly, without a
// permission on the listener: "say" is the command every chat line is, and a
// core before v1.0.68 hands a chat listener the console command of the same
// name too -- with the permission there, every player's chat would be
// answered "no access". Cmd_ChatOnly drops all but chat and checks admin.chat
// itself.
void RegisterChatCommand(const char[] name, Source2ModChatHandler handler)
{
	char prefixed[32];
	Source2ModApi.Format(prefixed, sizeof(prefixed), "sm_%s", name);
	Source2ModCommands.RegisterConCommand(prefixed, handler, PERM_CHAT);
	Source2ModCommands.RegisterChatListener(name, Cmd_ChatOnly);
}

public void Cmd_ChatOnly(Source2ModCommandContext ctx, Source2ModCommandArgs args, bool post)
{
	if (!ctx.IsFromChat())
		return;
	int slot = ctx.GetPlayerSlot().Get();
	if (!IsChatAdmin(slot))
	{
		// The core's own answer, as for any command without the permission.
		Reply(ctx, "%t", "No Access");
		return;
	}

	char name[32];
	args.Arg(0, name, sizeof(name));
	int start = (name[0] == '!' || name[0] == '/') ? 1 : 0;
	if (Source2ModUtils.Equal(name[start], "say", false))       Cmd_Say(ctx, args, post);
	else if (Source2ModUtils.Equal(name[start], "csay", false)) Cmd_CSay(ctx, args, post);
	else if (Source2ModUtils.Equal(name[start], "hsay", false)) Cmd_HSay(ctx, args, post);
	else if (Source2ModUtils.Equal(name[start], "chat", false)) Cmd_Chat(ctx, args, post);
	else if (Source2ModUtils.Equal(name[start], "psay", false)) Cmd_PSay(ctx, args, post);
}

void RegisterConfig()
{
	Source2ModConfigDefaults defaults = new Source2ModConfigDefaults();
	defaults.AddBool("ShowNames", true, "The admin's name on sm_say, sm_csay and sm_hsay (false: \"ADMIN\")");
	defaults.AddInt("HintSeconds", 5, "How long sm_hsay stays on the screen");
	defaults.AddBool("TeamChatToAdmins", true, "say_team @message goes to the admins, from anybody");
	defaults.AddBool("ChatShortcuts", true, "say @ (sm_say), @@ (sm_psay) and @@@ (sm_csay) for admins");

	// The handle lives as long as the plugin; OnConfig gets it on every reload.
	defaults.Register("config", OnConfig);
	delete defaults;
}

public void OnConfig(Source2ModConfig config, ConfigChange reason)
{
	g_Settings.showNames = CfgBool(config, "/ShowNames", true);
	g_Settings.hintSeconds = Clamp(CfgInt(config, "/HintSeconds", 5), 1, 60);
	g_Settings.teamChatToAdmins = CfgBool(config, "/TeamChatToAdmins", true);
	g_Settings.chatShortcuts = CfgBool(config, "/ChatShortcuts", true);
}

int CfgInt(Source2ModConfig config, const char[] pointer, int def)
{
	ISource2ModJSONValue value = config.Find(pointer);
	return value != null ? value.AsInt(def) : def;
}

bool CfgBool(Source2ModConfig config, const char[] pointer, bool def)
{
	ISource2ModJSONValue value = config.Find(pointer);
	return value != null ? value.AsBool(def) : def;
}

int Clamp(int value, int lo, int hi)
{
	return value < lo ? lo : (value > hi ? hi : value);
}

/* ============================================================================
 *   Who and to whom
 * ========================================================================== */

CCSPlayerController Human(int slot)
{
	CCSPlayerController player = CCSPlayerController.FromSlot(CPlayerSlot(slot));
	if (player == NULL_ENTITY || player.IsBot())
		return view_as<CCSPlayerController>(NULL_ENTITY);
	return player;
}

bool IsChatAdmin(int slot)
{
	return Human(slot) != NULL_ENTITY && Source2ModPermissions.PlayerHasPermission(CPlayerSlot(slot), PERM_CHAT);
}

// The sender's name: a player's, or "Console".
void SenderName(int slot, char[] buffer, int maxlen)
{
	CCSPlayerController player = CCSPlayerController.FromSlot(CPlayerSlot(slot));
	if (slot >= 0 && player != NULL_ENTITY)
		player.GetPlayerName(buffer, maxlen);
	else
		Source2ModUtils.Copy(buffer, maxlen, "Console");
}

// What a reader sees as the sender of an announcement: the name, or "ADMIN"
// in their language (the sender always sees their own name).
void ShownSender(int sender, int reader, char[] buffer, int maxlen)
{
	if (g_Settings.showNames || sender == reader)
		SenderName(sender, buffer, maxlen);
	else
		Source2ModTranslations.Translate("Anonymous Admin", CPlayerSlot(reader), buffer, maxlen);
}

/**
 * One chat line: a coloured label, then the message as it was typed.
 * The leading space keeps the client from dropping the first colour code.
 */
void ChatLine(int reader, const char[] color, const char[] label, const char[] message)
{
	CCSPlayerController player = Human(reader);
	if (player == NULL_ENTITY)
		return;
	char line[640];
	Source2ModApi.Format(line, sizeof(line), " %s%s%s %s", color, label, CHAT_DEFAULT, message);
	player.PrintToChat(line);
}

void LogMessage(int sender, const char[] kind, const char[] message)
{
	char name[MAX_NAME_LENGTH], steamId[32];
	SenderName(sender, name, sizeof(name));
	if (Human(sender) != NULL_ENTITY)
		Source2ModPermissions.GetPlayerSteamID(CPlayerSlot(sender), steamId, sizeof(steamId));
	else
		Source2ModUtils.Copy(steamId, sizeof(steamId), "console");
	Source2ModApi.Log("[%s] %s (%s): %s", kind, name, steamId, message);
}

/* ============================================================================
 *   The messages
 * ========================================================================== */

void SendSay(int sender, const char[] message)
{
	char who[MAX_NAME_LENGTH], label[192];
	for (int i = 0; i < MaxClients && i < MAX_PLAYERS; i++)
	{
		if (Human(i) == NULL_ENTITY)
			continue;
		ShownSender(sender, i, who, sizeof(who));
		Source2ModTranslations.FormatPhrase(label, sizeof(label), CPlayerSlot(i), "Say Label", who);
		ChatLine(i, CHAT_GREEN, label, message);
	}
	LogMessage(sender, "say", message);
}

void SendCenter(int sender, const char[] message, bool html)
{
	char who[MAX_NAME_LENGTH], text[640];
	for (int i = 0; i < MaxClients && i < MAX_PLAYERS; i++)
	{
		CCSPlayerController player = Human(i);
		if (player == NULL_ENTITY)
			continue;
		ShownSender(sender, i, who, sizeof(who));
		if (html)
		{
			// The panel takes HTML: the name in colour, the message escaped.
			char escaped[MAX_MESSAGE * 2];
			EscapeHtml(message, escaped, sizeof(escaped));
			Source2ModApi.Format(text, sizeof(text), "<font color='#7CFC00'>%s:</font> %s", who, escaped);
			player.PrintToCenterHtml(text, g_Settings.hintSeconds);
		}
		else
		{
			Source2ModApi.Format(text, sizeof(text), "%s: %s", who, message);
			player.PrintToCenter(text);
		}
	}
	LogMessage(sender, html ? "hsay" : "csay", message);
}

// < > & as entities: a message is text, not markup.
void EscapeHtml(const char[] text, char[] buffer, int maxlen)
{
	int out = 0;
	for (int i = 0; text[i] != '\0' && out < maxlen - 6; i++)
	{
		switch (text[i])
		{
			case '<': out += Source2ModUtils.Copy(buffer[out], maxlen - out, "&lt;");
			case '>': out += Source2ModUtils.Copy(buffer[out], maxlen - out, "&gt;");
			case '&': out += Source2ModUtils.Copy(buffer[out], maxlen - out, "&amp;");
			default: buffer[out++] = text[i];
		}
	}
	buffer[out] = '\0';
}

// Admin chat: every admin, and the sender (who may be no admin: say_team @).
void SendToAdmins(int sender, const char[] message, bool fromPlayer)
{
	char who[MAX_NAME_LENGTH], label[192];
	SenderName(sender, who, sizeof(who));
	for (int i = 0; i < MaxClients && i < MAX_PLAYERS; i++)
	{
		if (i != sender && !IsChatAdmin(i))
			continue;
		Source2ModTranslations.FormatPhrase(label, sizeof(label), CPlayerSlot(i), fromPlayer ? "To Admins Label" : "Admins Label", who);
		ChatLine(i, fromPlayer ? CHAT_LIGHTRED : CHAT_LIME, label, message);
	}
	if (Human(sender) == NULL_ENTITY)
		Source2ModApi.ConPrintf("(ADMINS) %s: %s\n", who, message);
	LogMessage(sender, fromPlayer ? "to admins" : "admins", message);
}

// To one player; the sender and every admin see it as well, so a private
// message is never hidden from the other admins.
void SendPrivate(int sender, int target, const char[] message)
{
	char who[MAX_NAME_LENGTH], to[MAX_NAME_LENGTH], label[256];
	SenderName(sender, who, sizeof(who));
	SenderName(target, to, sizeof(to));
	for (int i = 0; i < MaxClients && i < MAX_PLAYERS; i++)
	{
		if (i != target && i != sender && !IsChatAdmin(i))
			continue;
		Source2ModTranslations.FormatPhrase(label, sizeof(label), CPlayerSlot(i), "Private Label", who, to);
		ChatLine(i, CHAT_ORANGE, label, message);
	}
	if (Human(sender) == NULL_ENTITY)
		Source2ModApi.ConPrintf("(Private to %s) %s: %s\n", to, who, message);

	char kind[MAX_NAME_LENGTH + 16];
	Source2ModApi.Format(kind, sizeof(kind), "private to %s", to);
	LogMessage(sender, kind, message);
}

/* ============================================================================
 *   Arguments
 *
 * Split here rather than by the engine: its tokenizer breaks at ':' as well,
 * so "sm_say meet at 20:00" would lose the time. ArgS() is the line after the
 * command as it was typed; it is split on spaces, a "quoted" part kept whole.
 * ========================================================================== */

bool FindArg(const char[] line, int index, int &start, int &length)
{
	int pos = 0, current = 0;
	while (line[pos] != '\0')
	{
		while (line[pos] == ' ' || line[pos] == '\t')
			pos++;
		if (line[pos] == '\0')
			break;

		current++;
		bool quoted = line[pos] == '"';
		int begin = quoted ? pos + 1 : pos;
		int end = begin;
		while (line[end] != '\0' && (quoted ? line[end] != '"' : (line[end] != ' ' && line[end] != '\t')))
			end++;

		if (current == index)
		{
			start = begin;
			length = end - begin;
			return true;
		}
		pos = (quoted && line[end] == '"') ? end + 1 : end;
	}
	return false;
}

int CountArgsIn(const char[] line)
{
	int count = 0, start, length;
	while (FindArg(line, count + 1, start, length))
		count++;
	return count;
}

void GetArgIn(const char[] line, int index, char[] buffer, int maxlen)
{
	int start, length;
	buffer[0] = '\0';
	if (!FindArg(line, index, start, length))
		return;
	int n = length < maxlen - 1 ? length : maxlen - 1;
	for (int i = 0; i < n; i++)
		buffer[i] = line[start + i];
	buffer[n] = '\0';
}

// The message from argument `from` on: one "quoted" argument without its
// quotes, else the rest of the line as typed.
void MessageIn(const char[] line, int from, char[] buffer, int maxlen)
{
	int start, length;
	buffer[0] = '\0';
	if (!FindArg(line, from, start, length))
		return;
	if (CountArgsIn(line) == from)
	{
		GetArgIn(line, from, buffer, maxlen);
		return;
	}
	if (start > 0 && line[start - 1] == '"')
		start--;
	Source2ModUtils.Copy(buffer, maxlen, line[start]);
}

void Reply(Source2ModCommandContext ctx, const char[] format, any ...)
{
	char text[512], line[600];
	CPlayerSlot slot = ctx.GetPlayerSlot();
	Source2ModTranslations.SetFormatTarget(slot);
	Source2ModApi.Format(text, sizeof(text), format, ...);
	Source2ModTranslations.SetFormatTarget(SOURCE2MOD_LANG_SERVER);

	CCSPlayerController player = Human(slot.Get());
	if (player == NULL_ENTITY)
	{
		Source2ModCommands.ReplyToCommand(ctx, "%s", text);
		return;
	}
	char prefix[64];
	Source2ModTranslations.Translate("Prefix", slot, prefix, sizeof(prefix));
	Source2ModApi.Format(line, sizeof(line), " %s%s%s %s", CHAT_GREEN, prefix, CHAT_DEFAULT, text);
	player.PrintToChat(line);
}

// The message of a one-argument command, or its usage line. @return false on an error
bool ReadMessage(Source2ModCommandContext ctx, Source2ModCommandArgs args, const char[] usage, char[] message, int maxlen)
{
	char line[MAX_MESSAGE + 64];
	args.ArgS(line, sizeof(line));
	MessageIn(line, 1, message, maxlen);
	if (message[0] == '\0')
	{
		Reply(ctx, "%t", usage);
		return false;
	}
	return true;
}

/* ============================================================================
 *   Commands
 * ========================================================================== */

public void Cmd_Say(Source2ModCommandContext ctx, Source2ModCommandArgs args, bool post)
{
	char message[MAX_MESSAGE];
	if (ReadMessage(ctx, args, "Say Usage", message, sizeof(message)))
		SendSay(ctx.GetPlayerSlot().Get(), message);
}

public void Cmd_CSay(Source2ModCommandContext ctx, Source2ModCommandArgs args, bool post)
{
	char message[MAX_MESSAGE];
	if (ReadMessage(ctx, args, "CSay Usage", message, sizeof(message)))
		SendCenter(ctx.GetPlayerSlot().Get(), message, false);
}

public void Cmd_HSay(Source2ModCommandContext ctx, Source2ModCommandArgs args, bool post)
{
	char message[MAX_MESSAGE];
	if (ReadMessage(ctx, args, "HSay Usage", message, sizeof(message)))
		SendCenter(ctx.GetPlayerSlot().Get(), message, true);
}

public void Cmd_Chat(Source2ModCommandContext ctx, Source2ModCommandArgs args, bool post)
{
	char message[MAX_MESSAGE];
	if (ReadMessage(ctx, args, "Chat Usage", message, sizeof(message)))
		SendToAdmins(ctx.GetPlayerSlot().Get(), message, false);
}

public void Cmd_PSay(Source2ModCommandContext ctx, Source2ModCommandArgs args, bool post)
{
	char line[MAX_MESSAGE + 64], pattern[128], message[MAX_MESSAGE];
	args.ArgS(line, sizeof(line));
	GetArgIn(line, 1, pattern, sizeof(pattern));
	MessageIn(line, 2, message, sizeof(message));
	if (pattern[0] == '\0' || message[0] == '\0')
	{
		Reply(ctx, "%t", "PSay Usage");
		return;
	}
	int target;
	char error[128];
	if (!FindPrivateTarget(ctx.GetPlayerSlot(), pattern, target, error, sizeof(error)))
	{
		Reply(ctx, "%t", error);
		return;
	}
	SendPrivate(ctx.GetPlayerSlot().Get(), target, message);
}

/**
 * One human for a private message; immunity does not matter, it is only a
 * message. On a miss `error` is the common.phrases phrase that says why.
 */
bool FindPrivateTarget(CPlayerSlot caller, const char[] pattern, int &target, char[] error, int maxlen)
{
	CPlayerSlot found;
	int result = Source2ModTargeting.FindTarget(pattern, caller, Target_NoBots | Target_NoMulti | Target_NoImmunity, found);
	if (result <= 0)
	{
		Source2ModTargeting.GetTargetErrorPhrase(result, error, maxlen);
		return false;
	}
	target = found.Get();
	return true;
}

/* ============================================================================
 *   The @ shortcuts in chat
 * ========================================================================== */

public Source2ModAction OnPlayerChat(PlayerChatContext ctx, bool post)
{
	CCSPlayerController player = ctx.controller;
	if (player == NULL_ENTITY || player.IsBot())
		return Action_Ignore;

	char text[MAX_MESSAGE];
	ctx.GetMessage(text, sizeof(text));
	if (text[0] != '@')
		return Action_Ignore;

	int slot = player.GetSlot();

	// say_team @message: anybody to the admins.
	if (ctx.teamOnly)
	{
		if (!g_Settings.teamChatToAdmins || text[1] == '\0')
			return Action_Ignore;
		SendToAdmins(slot, text[SkipSpaces(text, 1)], !IsChatAdmin(slot));
		return Action_Supersede;
	}

	if (!g_Settings.chatShortcuts || !IsChatAdmin(slot))
		return Action_Ignore;

	int ats = 1;
	while (ats < 3 && text[ats] == '@')
		ats++;
	int start = SkipSpaces(text, ats);
	if (text[start] == '\0')
		return Action_Ignore;

	switch (ats)
	{
		case 1: SendSay(slot, text[start]);
		case 3: SendCenter(slot, text[start], false);
		case 2:
		{
			// @@target message
			char pattern[128], message[MAX_MESSAGE];
			GetArgIn(text[start], 1, pattern, sizeof(pattern));
			MessageIn(text[start], 2, message, sizeof(message));
			if (message[0] == '\0')
				return Action_Ignore;
			int target;
			char error[128];
			if (!FindPrivateTarget(CPlayerSlot(slot), pattern, target, error, sizeof(error)))
			{
				char line[256];
				Source2ModTranslations.FormatPhrase(line, sizeof(line), CPlayerSlot(slot), error);
				ChatLine(slot, CHAT_LIGHTRED, "", line);
				return Action_Supersede;
			}
			SendPrivate(slot, target, message);
		}
	}
	return Action_Supersede;
}

int SkipSpaces(const char[] text, int from)
{
	while (text[from] == ' ')
		from++;
	return from;
}
