// abstraction-provenance: {"artifact_sha256": "11c35a3078a6b59269b71319dc680b5e091d36c8ca68b963ce88576b80c6ce28", "source_sha256": "e7fd0186c81e698f59895dc87d98d60489bddd55b4ee6f4ba864c23613d06f6b", "target_language": "java"}
// irc_bot_syntax.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/irc_bot_syntax.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/irc_bot_syntax.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.util.*;
import java.util.stream.Collectors;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.fasterxml.jackson.databind.node.ArrayNode;

/**
 * IRC Bot command syntax for pbot (Perl), Limnoria (Python), and Eggdrop (Tcl).
 * Fetches syntax from documentation sources.
 */
class BotCommand {
    public final String bot;
    public final String command;
    public final String syntax;
    public final String example;
    public final String description;
    public final String permission;

    public BotCommand(String bot, String command, String syntax, String example, String description, String permission) {
        this.bot = bot;
        this.command = command;
        this.syntax = syntax;
        this.example = example;
        this.description = description;
        this.permission = permission;
    }
}

class IRCBotSyntax {
    /**
     * IRC Bot command syntax reference.
     * Sources:
     * - pbot: https://github.com/pragma-/pbot
     * - Limnoria: https://docs.limnoria.net/
     * - Eggdrop: https://docs.eggheads.org/
     */

    private static final Map<String, BotCommand> PBOT_COMMANDS = new HashMap<>();
    private static final Map<String, BotCommand> LIMNORIA_COMMANDS = new HashMap<>();
    private static final Map<String, BotCommand> EGGDROP_COMMANDS = new HashMap<>();
    private static final Map<String, Map<String, BotCommand>> ALL_COMMANDS = new HashMap<>();

    static {
        PBOT_COMMANDS.put("keyword add", new BotCommand(
            "pbot",
            "keyword add",
            "keyword add <keyword> <text>",
            "keyword add hello Hello, World!",
            "Add a keyword trigger",
            "admin"
        ));
        PBOT_COMMANDS.put("fact add", new BotCommand(
            "pbot",
            "fact add",
            "fact add <channel> <subject> <text>",
            "fact add #channel python Python is a programming language",
            "Add a factoid",
            " whitelisted"
        ));
        PBOT_COMMANDS.put("ban", new BotCommand(
            "pbot",
            "ban",
            "ban <nick|mask> [duration] [reason]",
            "ban spambot 1h Spamming",
            "Ban a user",
            "op"
        ));

        LIMNORIA_COMMANDS.put("config channel", new BotCommand(
            "limnoria",
            "config channel",
            "config channel <#channel> <plugin>.<variable> <value>",
            "config channel #bot supybot.plugins.Channel.enabled True",
            "Configure channel-specific settings",
            "admin"
        ));
        LIMNORIA_COMMANDS.put("load", new BotCommand(
            "limnoria",
            "load",
            "load <plugin>",
            "load User",
            "Load a plugin",
            "owner"
        ));
        LIMNORIA_COMMANDS.put("aka add", new BotCommand(
            "limnoria",
            "aka add",
            "aka add <name> <command>",
            "aka add hi say Hello $nick!",
            "Create command alias",
            "admin"
        ));

        EGGDROP_COMMANDS.put("bind", new BotCommand(
            "eggdrop",
            "bind",
            "bind <type> <flags> <keyword> <proc>",
            "bind pub - !hello pub_hello",
            "Bind a command to a Tcl procedure",
            "n/a (script)"
        ));
        EGGDROP_COMMANDS.put("putserv", new BotCommand(
            "eggdrop",
            "putserv",
            "putserv <text>",
            "putserv PRIVMSG #channel :Hello World",
            "Send raw IRC command",
            "n/a (script)"
        ));
        EGGDROP_COMMANDS.put("setudef", new BotCommand(
            "eggdrop",
            "setudef",
            "setudef <type> <name>",
            "setudef str bot_setting",
            "Define user-defined variable",
            "n/a (script)"
        ));

        ALL_COMMANDS.put("pbot", PBOT_COMMANDS);
        ALL_COMMANDS.put("limnoria", LIMNORIA_COMMANDS);
        ALL_COMMANDS.put("eggdrop", EGGDROP_COMMANDS);
    }

    /**
     * Get command syntax for a specific bot.
     */
    public BotCommand getCommand(String bot, String command) {
        bot = bot.toLowerCase();
        command = command.toLowerCase();

        Map<String, BotCommand> botCommands = ALL_COMMANDS.getOrDefault(bot, new HashMap<>());
        return botCommands.get(command);
    }

    /**
     * List available commands for a bot or all bots.
     */
    public Map<String, List<String>> listCommands(String bot) {
        Map<String, List<String>> result = new HashMap<>();
        if (bot != null && !bot.isEmpty()) {
            Map<String, BotCommand> commands = ALL_COMMANDS.getOrDefault(bot.toLowerCase(), new HashMap<>());
            result.put(bot, new ArrayList<>(commands.keySet()));
        } else {
            for (Map.Entry<String, Map<String, BotCommand>> entry : ALL_COMMANDS.entrySet()) {
                result.put(entry.getKey(), new ArrayList<>(entry.getValue().keySet()));
            }
        }
        return result;
    }

    /**
     * Generate a script template for a bot.
     */
    public String generateScriptTemplate(String bot, String purpose) {
        Map<String, String> templates = new HashMap<>();
        String underscorePurpose = purpose.replace(" ", "_");
        String titlePurpose = Arrays.stream(purpose.split(" "))
                                    .map(word -> Character.toUpperCase(word.charAt(0)) + word.substring(1).toLowerCase())
                                    .collect(Collectors.joining(""));
        
        templates.put("pbot", String.format(
            "# pbot applet - %s\n" +
            "# Place in ~/.pbot/applets/\n\n" +
            "use strict;\n" +
            "use warnings;\n\n" +
            "sub %s {\n" +
            "    my ($self, $from, $to, $args) = @_;\n\n" +
            "    # Your code here\n" +
            "    return \"Result: $args\";\n" +
            "}\n\n" +
            "1;\n",
            purpose, underscorePurpose));

        templates.put("limnoria", String.format(
            "# Limnoria plugin - %s\n" +
            "# Place in plugins/%s/\n\n" +
            "from supybot import utils, plugins, ircutils, callbacks\n" +
            "from supybot.commands import *\n\n" +
            "class %s(callbacks.Plugin):\n" +
            "    \"\"\"%s\"\"\"\n\n" +
            "    threaded = True\n\n" +
            "    def %s(self, irc, msg, args):\n" +
            "        \"\"\"<args>\"\"\"\n" +
            "        irc.reply(\"Hello from %s!\")\n\n" +
            "Class = %s\n",
            purpose, underscorePurpose, titlePurpose, purpose, underscorePurpose, purpose, titlePurpose));

        templates.put("eggdrop", String.format(
            "# Eggdrop Tcl script - %s\n" +
            "# Add to eggdrop.conf: source scripts/%s.tcl\n\n" +
            "proc %s {nick uhost hand chan arg} {\n" +
            "    putserv \"PRIVMSG $chan :Hello $nick, this is %s!\"\n" +
            "}\n\n" +
            "bind pub - !%s %s\n",
            purpose, underscorePurpose, underscorePurpose, purpose, underscorePurpose, underscorePurpose));

        return templates.getOrDefault(bot.toLowerCase(), "# Unknown bot");
    }
}

public class IrcBotSyntax {
    public static void main(String[] args) {
        // Simple argument parsing
        String bot = null;
        String command = null;
        boolean listMode = false;
        String template = null;

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--bot":
                    if (i + 1 < args.length) {
                        bot = args[++i];
                    }
                    break;
                case "--command":
                    if (i + 1 < args.length) {
                        command = args[++i];
                    }
                    break;
                case "--list":
                    listMode = true;
                    break;
                case "--template":
                    if (i + 1 < args.length) {
                        template = args[++i];
                    }
                    break;
            }
        }

        if (bot == null) {
            System.err.println("Error: --bot is required");
            System.exit(1);
            return;
        }

        IRCBotSyntax syntax = new IRCBotSyntax();

        try {
            if (listMode) {
                Map<String, List<String>> commands = syntax.listCommands(bot);
                ObjectMapper mapper = new ObjectMapper();
                System.out.println(mapper.writerWithDefaultPrettyPrinter().writeValueAsString(commands));
            } else if (command != null) {
                BotCommand cmd = syntax.getCommand(bot, command);
                if (cmd != null) {
                    System.out.println("Bot: " + cmd.bot);
                    System.out.println("Command: " + cmd.command);
                    System.out.println("Syntax: " + cmd.syntax);
                    System.out.println("Example: " + cmd.example);
                    System.out.println("Description: " + cmd.description);
                    if (cmd.permission != null) {
                        System.out.println("Permission: " + cmd.permission);
                    }
                } else {
                    System.out.println("Command not found: " + command);
                    System.out.println("Available commands:");
                    Map<String, List<String>> cmds = syntax.listCommands(bot);
                    ObjectMapper mapper = new ObjectMapper();
                    System.out.println(mapper.writerWithDefaultPrettyPrinter().writeValueAsString(cmds));
                }
            } else if (template != null) {
                String templateContent = syntax.generateScriptTemplate(bot, template);
                System.out.println(templateContent);
            } else {
                System.err.println("Error: Must specify --list, --command, or --template");
                System.exit(1);
            }
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }
}
