// abstraction-provenance: {"artifact_sha256": "686f4fc2dec1ba45aa2947890fdc4e2c409f380c475b24fa47375fd3d497873c", "source_sha256": "e7fd0186c81e698f59895dc87d98d60489bddd55b4ee6f4ba864c23613d06f6b", "target_language": "c"}
// irc_bot_syntax.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/irc_bot_syntax.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/irc_bot_syntax.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

/**
 * IRC Bot command syntax for pbot (Perl), Limnoria (Python), and Eggdrop (Tcl).
 * Fetches syntax from documentation sources.
 */

typedef struct {
    char* bot;
    char* command;
    char* syntax;
    char* example;
    char* description;
    char* permission;
} BotCommand;

/**
 * IRC Bot command syntax reference.
 * Sources:
 * - pbot: https://github.com/pragma-/pbot
 * - Limnoria: https://docs.limnoria.net/
 * - Eggdrop: https://docs.eggheads.org/
 */

// Helper function to create BotCommand
BotCommand* create_bot_command(char* bot, char* command, char* syntax, 
                              char* example, char* description, char* permission) {
    BotCommand* cmd = malloc(sizeof(BotCommand));
    cmd->bot = strdup(bot);
    cmd->command = strdup(command);
    cmd->syntax = strdup(syntax);
    cmd->example = strdup(example);
    cmd->description = strdup(description);
    cmd->permission = permission ? strdup(permission) : NULL;
    return cmd;
}

// Helper function to free BotCommand
void free_bot_command(BotCommand* cmd) {
    if (cmd) {
        free(cmd->bot);
        free(cmd->command);
        free(cmd->syntax);
        free(cmd->example);
        free(cmd->description);
        if (cmd->permission) free(cmd->permission);
        free(cmd);
    }
}

// Helper function to duplicate string
char* strdup(const char* s) {
    size_t len = strlen(s) + 1;
    char* dup = malloc(len);
    memcpy(dup, s, len);
    return dup;
}

// Pbot commands
static BotCommand* PBOT_COMMANDS[] = {
    &(BotCommand){"pbot", "keyword add", "keyword add <keyword> <text>", 
                  "keyword add hello Hello, World!", "Add a keyword trigger", "admin"},
    &(BotCommand){"pbot", "fact add", "fact add <channel> <subject> <text>", 
                  "fact add #channel python Python is a programming language", 
                  "Add a factoid", " whitelisted"},
    &(BotCommand){"pbot", "ban", "ban <nick|mask> [duration] [reason]", 
                  "ban spambot 1h Spamming", "Ban a user", "op"},
    NULL
};

// Limnoria commands
static BotCommand* LIMNORIA_COMMANDS[] = {
    &(BotCommand){"limnoria", "config channel", 
                  "config channel <#channel> <plugin>.<variable> <value>", 
                  "config channel #bot supybot.plugins.Channel.enabled True", 
                  "Configure channel-specific settings", "admin"},
    &(BotCommand){"limnoria", "load", "load <plugin>", "load User", 
                  "Load a plugin", "owner"},
    &(BotCommand){"limnoria", "aka add", "aka add <name> <command>", 
                  "aka add hi say Hello $nick!", "Create command alias", "admin"},
    NULL
};

// Eggdrop commands
static BotCommand* EGGDROP_COMMANDS[] = {
    &(BotCommand){"eggdrop", "bind", "bind <type> <flags> <keyword> <proc>", 
                   "bind pub - !hello pub_hello", "Bind a command to a Tcl procedure", 
                   "n/a (script)"},
    &(BotCommand){"eggdrop", "putserv", "putserv <text>", 
                   "putserv PRIVMSG #channel :Hello World", "Send raw IRC command", 
                   "n/a (script)"},
    &(BotCommand){"eggdrop", "setudef", "setudef <type> <name>", 
                   "setudef str bot_setting", "Define user-defined variable", 
                   "n/a (script)"},
    NULL
};

// Get command by bot and command name
BotCommand* get_command(char* bot, char* command) {
    // Convert to lowercase
    char lower_bot[64];
    char lower_cmd[256];
    strncpy(lower_bot, bot, sizeof(lower_bot) - 1);
    lower_bot[sizeof(lower_bot) - 1] = '\0';
    for (int i = 0; lower_bot[i]; i++) lower_bot[i] = tolower(lower_bot[i]);
    
    strncpy(lower_cmd, command, sizeof(lower_cmd) - 1);
    lower_cmd[sizeof(lower_cmd) - 1] = '\0';
    for (int i = 0; lower_cmd[i]; i++) lower_cmd[i] = tolower(lower_cmd[i]);
    
    BotCommand** commands = NULL;
    if (strcmp(lower_bot, "pbot") == 0) {
        commands = PBOT_COMMANDS;
    } else if (strcmp(lower_bot, "limnoria") == 0) {
        commands = LIMNORIA_COMMANDS;
    } else if (strcmp(lower_bot, "eggdrop") == 0) {
        commands = EGGDROP_COMMANDS;
    }
    
    if (commands) {
        for (int i = 0; commands[i] != NULL; i++) {
            char cmd_lower[256];
            strncpy(cmd_lower, commands[i]->command, sizeof(cmd_lower) - 1);
            cmd_lower[sizeof(cmd_lower) - 1] = '\0';
            for (int j = 0; cmd_lower[j]; j++) cmd_lower[j] = tolower(cmd_lower[j]);
            
            if (strcmp(cmd_lower, lower_cmd) == 0) {
                return commands[i];
            }
        }
    }
    
    return NULL;
}

// List commands for a bot
void list_commands(char* bot) {
    printf("{\n");
    if (bot) {
        printf("  \"%s\": [", bot);
        BotCommand** commands = NULL;
        if (strcmp(bot, "pbot") == 0) {
            commands = PBOT_COMMANDS;
        } else if (strcmp(bot, "limnoria") == 0) {
            commands = LIMNORIA_COMMANDS;
        } else if (strcmp(bot, "eggdrop") == 0) {
            commands = EGGDROP_COMMANDS;
        }
        
        if (commands) {
            int first = 1;
            for (int i = 0; commands[i] != NULL; i++) {
                if (!first) printf(", ");
                printf("\"%s\"", commands[i]->command);
                first = 0;
            }
        }
        printf("]\n");
    } else {
        printf("  \"pbot\": [");
        int first = 1;
        for (int i = 0; PBOT_COMMANDS[i] != NULL; i++) {
            if (!first) printf(", ");
            printf("\"%s\"", PBOT_COMMANDS[i]->command);
            first = 0;
        }
        printf("],\n");
        
        printf("  \"limnoria\": [");
        first = 1;
        for (int i = 0; LIMNORIA_COMMANDS[i] != NULL; i++) {
            if (!first) printf(", ");
            printf("\"%s\"", LIMNORIA_COMMANDS[i]->command);
            first = 0;
        }
        printf("],\n");
        
        printf("  \"eggdrop\": [");
        first = 1;
        for (int i = 0; EGGDROP_COMMANDS[i] != NULL; i++) {
            if (!first) printf(", ");
            printf("\"%s\"", EGGDROP_COMMANDS[i]->command);
            first = 0;
        }
        printf("]\n");
    }
    printf("}\n");
}

// Generate script template
void generate_script_template(char* bot, char* purpose) {
    char* template_str = NULL;
    
    if (strcmp(bot, "pbot") == 0) {
        printf("# pbot applet - %s\n", purpose);
        printf("# Place in ~/.pbot/applets/\n\n");
        printf("use strict;\n");
        printf("use warnings;\n\n");
        printf("sub %s {\n", purpose);
        printf("    my ($self, $from, $to, $args) = @_;    \n");
        printf("    \n");
        printf("    # Your code here\n");
        printf("    return \"Result: $args\";\n");
        printf("}\n\n");
        printf("1;\n");
    } else if (strcmp(bot, "limnoria") == 0) {
        printf("# Limnoria plugin - %s\n", purpose);
        printf("# Place in plugins/%s/\n\n", purpose);
        printf("from supybot import utils, plugins, ircutils, callbacks\n");
        printf("from supybot.commands import *\n\n");
        printf("class %s(callbacks.Plugin):\n", purpose);
        printf("    \"\"\"%s\"\"\"\n", purpose);
        printf("    \n");
        printf("    threaded = True\n");
        printf("    \n");
        printf("    def %s(self, irc, msg, args):\n", purpose);
        printf("        \"\"\"<args>\"\"\"\n");
        printf("        irc.reply(\"Hello from %s!\")\n", purpose);
        printf("    \n");
        printf("Class = %s\n", purpose);
    } else if (strcmp(bot, "eggdrop") == 0) {
        printf("# Eggdrop Tcl script - %s\n", purpose);
        printf("# Add to eggdrop.conf: source scripts/%s.tcl\n\n", purpose);
        printf("proc %s {nick uhost hand chan arg} {\n", purpose);
        printf("    putserv \"PRIVMSG $chan :Hello $nick, this is %s!\"\n", purpose);
        printf("}\n\n");
        printf("bind pub - !%s %s\n", purpose, purpose);
    } else {
        printf("# Unknown bot\n");
    }
}

int main(int argc, char* argv[]) {
    if (argc < 3) {
        fprintf(stderr, "Usage: %s --bot <bot> [--command <command>] [--list] [--template <purpose>]\n", argv[0]);
        return 1;
    }
    
    char* bot = NULL;
    char* command = NULL;
    int list_flag = 0;
    char* template_purpose = NULL;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--bot") == 0 && i + 1 < argc) {
            bot = argv[++i];
        } else if (strcmp(argv[i], "--command") == 0 && i + 1 < argc) {
            command = argv[++i];
        } else if (strcmp(argv[i], "--list") == 0) {
            list_flag = 1;
        } else if (strcmp(argv[i], "--template") == 0 && i + 1 < argc) {
            template_purpose = argv[++i];
        }
    }
    
    if (!bot) {
        fprintf(stderr, "Error: --bot parameter is required\n");
        return 1;
    }
    
    if (list_flag) {
        list_commands(bot);
    } else if (command) {
        BotCommand* cmd = get_command(bot, command);
        if (cmd) {
            printf("Bot: %s\n", cmd->bot);
            printf("Command: %s\n", cmd->command);
            printf("Syntax: %s\n", cmd->syntax);
            printf("Example: %s\n", cmd->example);
            printf("Description: %s\n", cmd->description);
            if (cmd->permission) {
                printf("Permission: %s\n", cmd->permission);
            }
        } else {
            printf("Command not found: %s\n", command);
            printf("Available commands:\n");
            list_commands(bot);
        }
    } else if (template_purpose) {
        generate_script_template(bot, template_purpose);
    }
    
    return 0;
}
