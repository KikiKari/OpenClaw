// abstraction-provenance: {"artifact_sha256": "90295fb162f0b9ab814814443817889dd6df3cd92a086b0b9d7bd2f300df7e52", "source_sha256": "e7fd0186c81e698f59895dc87d98d60489bddd55b4ee6f4ba864c23613d06f6b", "target_language": "fsharp"}
// irc_bot_syntax.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/irc_bot_syntax.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/irc_bot_syntax.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace IrcBotSyntax

open System
open System.Collections.Generic
open Newtonsoft.Json

/// <summary>
/// IRC Bot command syntax for pbot (Perl), Limnoria (Python), and Eggdrop (Tcl).
/// Fetches syntax from documentation sources.
/// </summary>

type BotCommand = {
    Bot: string
    Command: string
    Syntax: string
    Example: string
    Description: string
    Permission: string option
}

type IRCBotSyntax() =
    /// <summary>
    /// IRC Bot command syntax reference.
    /// Sources:
    /// - pbot: https://github.com/pragma-/pbot
    /// - Limnoria: https://docs.limnoria.net/
    /// - Eggdrop: https://docs.eggheads.org/
    /// </summary>
    
    static let pbotCommands = dict [
        ("keyword add", {
            Bot = "pbot"
            Command = "keyword add"
            Syntax = "keyword add <keyword> <text>"
            Example = "keyword add hello Hello, World!"
            Description = "Add a keyword trigger"
            Permission = Some "admin"
        })
        ("fact add", {
            Bot = "pbot"
            Command = "fact add"
            Syntax = "fact add <channel> <subject> <text>"
            Example = "fact add #channel python Python is a programming language"
            Description = "Add a factoid"
            Permission = Some " whitelisted"
        })
        ("ban", {
            Bot = "pbot"
            Command = "ban"
            Syntax = "ban <nick|mask> [duration] [reason]"
            Example = "ban spambot 1h Spamming"
            Description = "Ban a user"
            Permission = Some "op"
        })
    ]
    
    static let limnoriaCommands = dict [
        ("config channel", {
            Bot = "limnoria"
            Command = "config channel"
            Syntax = "config channel <#channel> <plugin>.<variable> <value>"
            Example = "config channel #bot supybot.plugins.Channel.enabled True"
            Description = "Configure channel-specific settings"
            Permission = Some "admin"
        })
        ("load", {
            Bot = "limnoria"
            Command = "load"
            Syntax = "load <plugin>"
            Example = "load User"
            Description = "Load a plugin"
            Permission = Some "owner"
        })
        ("aka add", {
            Bot = "limnoria"
            Command = "aka add"
            Syntax = "aka add <name> <command>"
            Example = "aka add hi say Hello $nick!"
            Description = "Create command alias"
            Permission = Some "admin"
        })
    ]
    
    static let eggdropCommands = dict [
        ("bind", {
            Bot = "eggdrop"
            Command = "bind"
            Syntax = "bind <type> <flags> <keyword> <proc>"
            Example = "bind pub - !hello pub_hello"
            Description = "Bind a command to a Tcl procedure"
            Permission = Some "n/a (script)"
        })
        ("putserv", {
            Bot = "eggdrop"
            Command = "putserv"
            Syntax = "putserv <text>"
            Example = "putserv PRIVMSG #channel :Hello World"
            Description = "Send raw IRC command"
            Permission = Some "n/a (script)"
        })
        ("setudef", {
            Bot = "eggdrop"
            Command = "setudef"
            Syntax = "setudef <type> <name>"
            Example = "setudef str bot_setting"
            Description = "Define user-defined variable"
            Permission = Some "n/a (script)"
        })
    ]
    
    static let allCommands = dict [
        ("pbot", pbotCommands)
        ("limnoria", limnoriaCommands)
        ("eggdrop", eggdropCommands)
    ]
    
    member this.GetCommand(bot: string, command: string): BotCommand option =
        let bot = bot.ToLower()
        let command = command.ToLower()
        
        match allCommands.TryGetValue(bot) with
        | true, botCommands ->
            match botCommands.TryGetValue(command) with
            | true, cmd -> Some cmd
            | false, _ -> None
        | false, _ -> None
    
    member this.ListCommands(?bot: string): Dictionary<string, List<string>> =
        let result = Dictionary<string, List<string>>()
        
        match bot with
        | Some b ->
            let b = b.ToLower()
            match allCommands.TryGetValue(b) with
            | true, botCommands ->
                result.Add(b, List(botCommands.Keys))
            | false, _ -> ()
        | None ->
            for kvp in allCommands do
                result.Add(kvp.Key, List(kvp.Value.Keys))
        
        result
    
    member this.GenerateScriptTemplate(bot: string, purpose: string): string =
        let templates = dict [
            ("pbot", sprintf """# pbot applet - %s
# Place in ~/.pbot/applets/

use strict;
use warnings;

sub %s {{
    my ($self, $from, $to, $args) = @_;
    
    # Your code here
    return "Result: $args";
}}

1;
""" purpose (purpose.Replace(" ", "_")))
            
            ("limnoria", sprintf """# Limnoria plugin - %s
# Place in plugins/%s/

from supybot import utils, plugins, ircutils, callbacks
from supybot.commands import *

class %s(callbacks.Plugin):
    \"\"\"%s\"\"\"
    
    threaded = True
    
    def %s(self, irc, msg, args):
        \"\"\"<args>\"\"\"
        irc.reply("Hello from %s!")
    
Class = %s
""" purpose (purpose.Replace(" ", "")) (purpose.Replace(" ", "").[0].ToString().ToUpper() + purpose.Replace(" ", "").Substring(1)) purpose (purpose.Replace(" ", "_")) purpose (purpose.Replace(" ", "").[0].ToString().ToUpper() + purpose.Replace(" ", "").Substring(1)))
            
            ("eggdrop", sprintf """# Eggdrop Tcl script - %s
# Add to eggdrop.conf: source scripts/%s.tcl

proc %s {{nick uhost hand chan arg}} {{
    putserv "PRIVMSG $chan :Hello $nick, this is %s!"
}}

bind pub - !%s %s
""" purpose (purpose.Replace(" ", "_")) (purpose.Replace(" ", "_")) purpose (purpose.Replace(" ", "_")) (purpose.Replace(" ", "_")))
        ]
        
        match templates.TryGetValue(bot.ToLower()) with
        | true, template -> template
        | false, _ -> "# Unknown bot"

module Program =
    open System
    
    [<EntryPoint>]
    let main argv =
        let bot = ref ""
        let command = ref ""
        let list = ref false
        let template = ref ""
        
        // Simple argument parsing (could be enhanced with a proper library)
        let rec parseArgs args index =
            if index < args.Length then
                match args.[index] with
                | "--bot" when index + 1 < args.Length ->
                    bot := args.[index + 1]
                    parseArgs args (index + 2)
                | "--command" when index + 1 < args.Length ->
                    command := args.[index + 1]
                    parseArgs args (index + 2)
                | "--list" ->
                    list := true
                    parseArgs args (index + 1)
                | "--template" when index + 1 < args.Length ->
                    template := args.[index + 1]
                    parseArgs args (index + 2)
                | _ -> parseArgs args (index + 1)
            else
                ()
        
        parseArgs argv 0
        
        let syntax = IRCBotSyntax()
        
        if !list then
            let commands = syntax.ListCommands(if String.IsNullOrEmpty(!bot) then None else Some !bot)
            printfn "%s" (JsonConvert.SerializeObject(commands, Formatting.Indented))
        elif not (String.IsNullOrEmpty(!command)) then
            match syntax.GetCommand(!bot, !command) with
            | Some cmd ->
                printfn "Bot: %s" cmd.Bot
                printfn "Command: %s" cmd.Command
                printfn "Syntax: %s" cmd.Syntax
                printfn "Example: %s" cmd.Example
                printfn "Description: %s" cmd.Description
                match cmd.Permission with
                | Some perm -> printfn "Permission: %s" perm
                | None -> ()
            | None ->
                printfn "Command not found: %s" !command
                printfn "Available commands:"
                let cmds = syntax.ListCommands(Some !bot)
                printfn "%s" (JsonConvert.SerializeObject(cmds, Formatting.Indented))
        elif not (String.IsNullOrEmpty(!template)) then
            let templateStr = syntax.GenerateScriptTemplate(!bot, !template)
            printfn "%s" templateStr
        else
            printfn "No action specified. Use --help for usage information."
        
        0
