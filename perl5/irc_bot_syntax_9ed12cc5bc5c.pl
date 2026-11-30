#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "4ce4b698468573f0b8136fa54abb8bd4a493632d16cb4d06413ddc1d8e9c9b34", "source_sha256": "e7fd0186c81e698f59895dc87d98d60489bddd55b4ee6f4ba864c23613d06f6b", "target_language": "perl5"}
# irc_bot_syntax.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/irc_bot_syntax.py
# auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/irc_bot_syntax.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON;

# IRC Bot command syntax reference.
# Sources:
# - pbot: https://github.com/pragma-/pbot
# - Limnoria: https://docs.limnoria.net/
# - Eggdrop: https://docs.eggheads.org/

package BotCommand;
sub new {
    my ($class, %args) = @_;
    return bless {
        bot         => $args{bot},
        command     => $args{command},
        syntax      => $args{syntax},
        example     => $args{example},
        description => $args{description},
        permission  => $args{permission} // undef,
    }, $class;
}

package IRCBotSyntax;
sub new {
    my $class = shift;
    
    # pbot commands
    my %pbot_commands = (
        "keyword add" => BotCommand->new(
            bot         => "pbot",
            command     => "keyword add",
            syntax      => "keyword add <keyword> <text>",
            example     => "keyword add hello Hello, World!",
            description => "Add a keyword trigger",
            permission  => "admin"
        ),
        "fact add" => BotCommand->new(
            bot         => "pbot",
            command     => "fact add",
            syntax      => "fact add <channel> <subject> <text>",
            example     => "fact add #channel python Python is a programming language",
            description => "Add a factoid",
            permission  => " whitelisted"
        ),
        "ban" => BotCommand->new(
            bot         => "pbot",
            command     => "ban",
            syntax      => "ban <nick|mask> [duration] [reason]",
            example     => "ban spambot 1h Spamming",
            description => "Ban a user",
            permission  => "op"
        ),
    );
    
    # Limnoria commands
    my %limnoria_commands = (
        "config channel" => BotCommand->new(
            bot         => "limnoria",
            command     => "config channel",
            syntax      => "config channel <#channel> <plugin>.<variable> <value>",
            example     => "config channel #bot supybot.plugins.Channel.enabled True",
            description => "Configure channel-specific settings",
            permission  => "admin"
        ),
        "load" => BotCommand->new(
            bot         => "limnoria",
            command     => "load",
            syntax      => "load <plugin>",
            example     => "load User",
            description => "Load a plugin",
            permission  => "owner"
        ),
        "aka add" => BotCommand->new(
            bot         => "limnoria",
            command     => "aka add",
            syntax      => "aka add <name> <command>",
            example     => "aka add hi say Hello \$nick!",
            description => "Create command alias",
            permission  => "admin"
        ),
    );
    
    # Eggdrop commands
    my %eggdrop_commands = (
        "bind" => BotCommand->new(
            bot         => "eggdrop",
            command     => "bind",
            syntax      => "bind <type> <flags> <keyword> <proc>",
            example     => "bind pub - !hello pub_hello",
            description => "Bind a command to a Tcl procedure",
            permission  => "n/a (script)"
        ),
        "putserv" => BotCommand->new(
            bot         => "eggdrop",
            command     => "putserv",
            syntax      => "putserv <text>",
            example     => "putserv PRIVMSG #channel :Hello World",
            description => "Send raw IRC command",
            permission  => "n/a (script)"
        ),
        "setudef" => BotCommand->new(
            bot         => "eggdrop",
            command     => "setudef",
            syntax      => "setudef <type> <name>",
            example     => "setudef str bot_setting",
            description => "Define user-defined variable",
            permission  => "n/a (script)"
        ),
    );
    
    my %all_commands = (
        "pbot"      => \%pbot_commands,
        "limnoria"  => \%limnoria_commands,
        "eggdrop"   => \%eggdrop_commands,
    );
    
    return bless {
        ALL_COMMANDS => \%all_commands,
    }, $class;
}

sub get_command {
    my ($self, $bot, $command) = @_;
    $bot = lc($bot);
    $command = lc($command);
    
    my $bot_commands = $self->{ALL_COMMANDS}->{$bot} || {};
    return $bot_commands->{$command};
}

sub list_commands {
    my ($self, $bot) = @_;
    my %result;
    
    if ($bot) {
        $bot = lc($bot);
        my $commands = $self->{ALL_COMMANDS}->{$bot} || {};
        $result{$bot} = [sort keys %$commands];
    } else {
        for my $b (keys %{$self->{ALL_COMMANDS}}) {
            $result{$b} = [sort keys %{$self->{ALL_COMMANDS}->{$b}}];
        }
    }
    
    return \%result;
}

sub generate_script_template {
    my ($self, $bot, $purpose) = @_;
    $bot = lc($bot);
    
    if ($bot eq "pbot") {
        my $safe_purpose = $purpose;
        $safe_purpose =~ s/\s+/_/g;
        return "# pbot applet - $purpose\n# Place in ~/.pbot/applets/\n\nuse strict;\nuse warnings;\n\nsub ${safe_purpose} {\n    my (\$self, \$from, \$to, \$args) = \@_;\n    \n    # Your code here\n    return \"Result: \$args\";\n}\n\n1;\n";
    } elsif ($bot eq "limnoria") {
        my $safe_purpose = $purpose;
        $safe_purpose =~ s/\s+//g;
        my $title_purpose = ucfirst($safe_purpose);
        return "# Limnoria plugin - $purpose\n# Place in plugins/${safe_purpose}/\n\nfrom supybot import utils, plugins, ircutils, callbacks\nfrom supybot.commands import *\n\nclass ${title_purpose}(callbacks.Plugin):\n    \"\"\"$purpose\"\"\"\n    \n    threaded = True\n    \n    def ${\ $purpose =~ s/\s+/_/gr }(self, irc, msg, args):\n        \"\"\"<args>\"\"\"\n        irc.reply(\"Hello from $purpose!\")\n    \nClass = ${title_purpose}\n";
    } elsif ($bot eq "eggdrop") {
        my $safe_purpose = $purpose;
        $safe_purpose =~ s/\s+/_/g;
        return "# Eggdrop Tcl script - $purpose\n# Add to eggdrop.conf: source scripts/${safe_purpose}.tcl\n\nproc ${safe_purpose} {nick uhost hand chan arg} {\n    putserv \"PRIVMSG \$chan :Hello \$nick, this is $purpose!\"\n}\n\nbind pub - !${safe_purpose} ${safe_purpose}\n";
    } else {
        return "# Unknown bot";
    }
}

package main;
use Getopt::Long;

my ($bot, $command, $list, $template);
GetOptions(
    "bot=s"      => \$bot,
    "command=s"  => \$command,
    "list"       => \$list,
    "template=s" => \$template,
) or die "Error in command line arguments\n";

die "Bot is required\n" unless $bot;

my $syntax = IRCBotSyntax->new();

if ($list) {
    my $commands = $syntax->list_commands($bot);
    print to_json($commands, { pretty => 1 });
} elsif ($command) {
    my $cmd = $syntax->get_command($bot, $command);
    if ($cmd) {
        print "Bot: " . $cmd->{bot} . "\n";
        print "Command: " . $cmd->{command} . "\n";
        print "Syntax: " . $cmd->{syntax} . "\n";
        print "Example: " . $cmd->{example} . "\n";
        print "Description: " . $cmd->{description} . "\n";
        if (defined $cmd->{permission}) {
            print "Permission: " . $cmd->{permission} . "\n";
        }
    } else {
        print "Command not found: $command\n";
        print "Available commands:\n";
        my $cmds = $syntax->list_commands($bot);
        print to_json($cmds, { pretty => 1 });
    }
} elsif ($template) {
    my $tpl = $syntax->generate_script_template($bot, $template);
    print $tpl;
}
