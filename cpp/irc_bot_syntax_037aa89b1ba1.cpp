// abstraction-provenance: {"artifact_sha256": "6195c4d642b91df39794ff9d7f85383f67a9be05274c31ae5c1c8c77709a8048", "source_sha256": "e7fd0186c81e698f59895dc87d98d60489bddd55b4ee6f4ba864c23613d06f6b", "target_language": "cpp"}
// irc_bot_syntax.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/irc_bot_syntax.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/irc_bot_syntax.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <unordered_map>
#include <optional>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

struct BotCommand {
    std::string bot;
    std::string command;
    std::string syntax;
    std::string example;
    std::string description;
    std::optional<std::string> permission;
};

class IRCBotSyntax {
private:
    std::unordered_map<std::string, std::unordered_map<std::string, BotCommand>> ALL_COMMANDS;

    void initializeCommands() {
        // PBOT Commands
        std::unordered_map<std::string, BotCommand> pbot_commands;
        pbot_commands["keyword add"] = {"pbot", "keyword add", "keyword add <keyword> <text>", 
                                         "keyword add hello Hello, World!", "Add a keyword trigger", "admin"};
        pbot_commands["fact add"] = {"pbot", "fact add", "fact add <channel> <subject> <text>", 
                                     "fact add #channel python Python is a programming language", "Add a factoid", " whitelisted"};
        pbot_commands["ban"] = {"pbot", "ban", "ban <nick|mask> [duration] [reason]", 
                                "ban spambot 1h Spamming", "Ban a user", "op"};
        
        ALL_COMMANDS["pbot"] = pbot_commands;

        // LIMNORIA Commands
        std::unordered_map<std::string, BotCommand> limnoria_commands;
        limnoria_commands["config channel"] = {"limnoria", "config channel", "config channel <#channel> <plugin>.<variable> <value>", 
                                               "config channel #bot supybot.plugins.Channel.enabled True", "Configure channel-specific settings", "admin"};
        limnoria_commands["load"] = {"limnoria", "load", "load <plugin>", 
                                     "load User", "Load a plugin", "owner"};
        limnoria_commands["aka add"] = {"limnoria", "aka add", "aka add <name> <command>", 
                                       "aka add hi say Hello $nick!", "Create command alias", "admin"};
        
        ALL_COMMANDS["limnoria"] = limnoria_commands;

        // EGGDROP Commands
        std::unordered_map<std::string, BotCommand> eggdrop_commands;
        eggdrop_commands["bind"] = {"eggdrop", "bind", "bind <type> <flags> <keyword> <proc>", 
                                    "bind pub - !hello pub_hello", "Bind a command to a Tcl procedure", "n/a (script)"};
        eggdrop_commands["putserv"] = {"eggdrop", "putserv", "putserv <text>", 
                                       "putserv PRIVMSG #channel :Hello World", "Send raw IRC command", "n/a (script)"};
        eggdrop_commands["setudef"] = {"eggdrop", "setudef", "setudef <type> <name>", 
                                       "setudef str bot_setting", "Define user-defined variable", "n/a (script)"};
        
        ALL_COMMANDS["eggdrop"] = eggdrop_commands;
    }

public:
    IRCBotSyntax() {
        initializeCommands();
    }

    std::optional<BotCommand> getCommand(const std::string& bot, const std::string& command) {
        std::string lower_bot = bot;
        std::transform(lower_bot.begin(), lower_bot.end(), lower_bot.begin(), ::tolower);
        
        std::string lower_command = command;
        std::transform(lower_command.begin(), lower_command.end(), lower_command.begin(), ::tolower);
        
        auto bot_it = ALL_COMMANDS.find(lower_bot);
        if (bot_it != ALL_COMMANDS.end()) {
            auto cmd_it = bot_it->second.find(lower_command);
            if (cmd_it != bot_it->second.end()) {
                return cmd_it->second;
            }
        }
        return std::nullopt;
    }

    std::unordered_map<std::string, std::vector<std::string>> listCommands(const std::optional<std::string>& bot = std::nullopt) {
        std::unordered_map<std::string, std::vector<std::string>> result;
        
        if (bot.has_value()) {
            std::string lower_bot = bot.value();
            std::transform(lower_bot.begin(), lower_bot.end(), lower_bot.begin(), ::tolower);
            
            auto it = ALL_COMMANDS.find(lower_bot);
            if (it != ALL_COMMANDS.end()) {
                std::vector<std::string> commands;
                for (const auto& pair : it->second) {
                    commands.push_back(pair.first);
                }
                result[lower_bot] = commands;
            }
        } else {
            for (const auto& bot_pair : ALL_COMMANDS) {
                std::vector<std::string> commands;
                for (const auto& cmd_pair : bot_pair.second) {
                    commands.push_back(cmd_pair.first);
                }
                result[bot_pair.first] = commands;
            }
        }
        
        return result;
    }

    std::string generateScriptTemplate(const std::string& bot, const std::string& purpose) {
        std::string lower_bot = bot;
        std::transform(lower_bot.begin(), lower_bot.end(), lower_bot.begin(), ::tolower);
        
        std::string sanitized_purpose;
        for (char c : purpose) {
            if (c != ' ') sanitized_purpose += c;
        }
        
        std::string underscore_purpose;
        for (char c : purpose) {
            if (c == ' ') underscore_purpose += '_';
            else underscore_purpose += c;
        }
        
        if (lower_bot == "pbot") {
            return "# pbot applet - " + purpose + "\n"
                   "# Place in ~/.pbot/applets/\n\n"
                   "use strict;\n"
                   "use warnings;\n\n"
                   "sub " + underscore_purpose + " {\n"
                   "    my ($self, $from, $to, $args) = @_;    \n"
                   "    # Your code here\n"
                   "    return \"Result: $args\";\n"
                   "}\n\n"
                   "1;\n";
        } else if (lower_bot == "limnoria") {
            std::string class_name;
            for (size_t i = 0; i < sanitized_purpose.length(); ++i) {
                if (i == 0 || sanitized_purpose[i-1] == ' ') {
                    class_name += std::toupper(sanitized_purpose[i]);
                } else {
                    class_name += sanitized_purpose[i];
                }
            }
            
            return "# Limnoria plugin - " + purpose + "\n"
                   "# Place in plugins/" + sanitized_purpose + "/\n\n"
                   "from supybot import utils, plugins, ircutils, callbacks\n"
                   "from supybot.commands import *\n\n"
                   "class " + class_name + "(callbacks.Plugin):\n"
                   "    \"\"\"" + purpose + "\"\"\"\n"    
                   "    \n"
                   "    threaded = True\n"
                   "    \n"
                   "    def " + underscore_purpose + "(self, irc, msg, args):\n"
                   "        \"\"\"<args>\"\"\"\n"
                   "        irc.reply(\"Hello from " + purpose + "!\")\n"
                   "    \n"
                   "Class = " + class_name + "\n";
        } else if (lower_bot == "eggdrop") {
            return "# Eggdrop Tcl script - " + purpose + "\n"
                   "# Add to eggdrop.conf: source scripts/" + underscore_purpose + ".tcl\n\n"
                   "proc " + underscore_purpose + " {nick uhost hand chan arg} {\n"
                   "    putserv \"PRIVMSG $chan :Hello $nick, this is " + purpose + "!\"\n"
                   "}\n\n"
                   "bind pub - !" + underscore_purpose + " " + underscore_purpose + "\n";
        } else {
            return "# Unknown bot";
        }
    }
};

void printCommand(const BotCommand& cmd) {
    std::cout << "Bot: " << cmd.bot << "\n";
    std::cout << "Command: " << cmd.command << "\n";
    std::cout << "Syntax: " << cmd.syntax << "\n";
    std::cout << "Example: " << cmd.example << "\n";
    std::cout << "Description: " << cmd.description << "\n";
    if (cmd.permission.has_value()) {
        std::cout << "Permission: " << cmd.permission.value() << "\n";
    }
}

int main(int argc, char* argv[]) {
    if (argc < 3) {
        std::cerr << "Usage: " << argv[0] << " --bot <bot> [--command <command>] [--list] [--template <purpose>]\n";
        return 1;
    }
    
    std::string bot;
    std::optional<std::string> command;
    bool list_commands = false;
    std::optional<std::string> template_purpose;
    
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--bot" && i + 1 < argc) {
            bot = argv[++i];
        } else if (arg == "--command" && i + 1 < argc) {
            command = argv[++i];
        } else if (arg == "--list") {
            list_commands = true;
        } else if (arg == "--template" && i + 1 < argc) {
            template_purpose = argv[++i];
        }
    }
    
    IRCBotSyntax syntax;
    
    if (list_commands) {
        auto commands = syntax.listCommands(bot);
        json j;
        for (const auto& pair : commands) {
            j[pair.first] = pair.second;
        }
        std::cout << j.dump(2) << "\n";
    } else if (command.has_value()) {
        auto cmd = syntax.getCommand(bot, command.value());
        if (cmd.has_value()) {
            printCommand(cmd.value());
        } else {
            std::cout << "Command not found: " << command.value() << "\n";
            std::cout << "Available commands:\n";
            auto cmds = syntax.listCommands(bot);
            json j;
            for (const auto& pair : cmds) {
                j[pair.first] = pair.second;
            }
            std::cout << j.dump(2) << "\n";
        }
    } else if (template_purpose.has_value()) {
        std::string template_str = syntax.generateScriptTemplate(bot, template_purpose.value());
        std::cout << template_str;
    }
    
    return 0;
}
