#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "8dd8899a8184927aaff674bb1fae7014d1fed536ed7d3bf4ada0a3ca9a52e916", "source_sha256": "e48c1623d8fdce193daf72caa7d76d4da5acf28c8842186c21c07f8cfddb5613", "target_language": "tcl"}
# index.html — portiert nach tcl
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

# Generate index.html from structured data
# Usage: tclsh generate_index.tcl > index.html

proc generate_html {outputFile} {
    # Define the document structure as nested lists for easier maintenance
    set navSections {
        {
            Installing Eggdrop {
                {README install/readme.html}
                {Installing Eggdrop install/install.html}
                {Upgrading Eggdrop install/upgrading.html}
            }
        }
        {
            Using Eggdrop {
                {Eggdrop Features using/features.html}
                {Eggdrop Core Settings using/core.html}
                {The Party Line using/partyline.html}
                {Eggdrop Autoscripts using/autoscripts.html}
                {Users and Flags using/users.html}
                {Bans, Invites, and Exempts using/bans.html}
                {Botnet Sharing and Linking using/botnet.html}
                {IPv6 support using/ipv6.html}
                {TLS support using/tls.html}
                {IRCv3 support using/ircv3.html}
                {Account tracking in Eggdrop using/accounts.html}
                {Encryption/Hashing using/pbkdf2info.html}
                {Using the Python Module using/python.html}
                {Twitch using/twitchinfo.html}
                {Advanced Tips using/tricks.html}
                {Textfile Substitutions using/text-sub.html}
                {Eggdrop Tcl Commands using/tcl-commands.html}
                {Eggdrop Twitch Tcl Commands using/twitch-tcl-commands.html}
                {Patching Eggdrop using/patch.html}
            }
        }
        {
            Tutorials {
                {Setting Up Eggdrop tutorials/setup.html}
                {Common First Steps tutorials/firststeps.html}
                {Enabling TLS Security on Eggdrop tutorials/tlssetup.html}
                {Sharing Userfiles tutorials/userfilesharing.html}
                {Writing an Eggdrop Tcl Script tutorials/firstscript.html}
                {Writing a Basic Eggdrop Module tutorials/module.html}
            }
        }
        {
            Eggdrop Modules {
                {Eggdrop Module Information modules/index.html}
                {Modules included with Eggdrop modules/included.html}
                {How to Write an Eggdrop Module modules/writing.html}
                {Eggdrop Bind Internals modules/internals.html}
            }
        }
        {
            About Eggdrop {
                {About Eggdrop about/about.html}
                {Boring legal stuff about/legal.html}
            }
        }
    }

    # Subsections for compound TOC wrappers
    set subsections {
        install {
            {Notice install/readme.html#notice}
            {What is Eggdrop? install/readme.html#what-is-eggdrop}
            {How to Get Eggdrop install/readme.html#how-to-get-eggdrop}
            {System Pre-Requisites install/readme.html#system-pre-requisites}
            {Minimum Requirements install/readme.html#minimum-requirements}
            {Quick Startup install/readme.html#quick-startup}
            {Upgrading install/readme.html#upgrading}
            {Command Line install/readme.html#command-line}
            {Auto-starting Eggdrop install/readme.html#auto-starting-eggdrop}
            {Documentation install/readme.html#documentation}
            {Obtaining Help install/readme.html#obtaining-help}
        }
        using {
            {Executable Path using/core.html#executable-path}
            {Basic Settings using/core.html#basic-settings}
            {Log Files using/core.html#log-files}
            {Console Settings using/core.html#console-settings}
            {File and Directory Settings using/core.html#file-and-directory-settings}
            {Botnet/Dcc/Telnet Settings using/core.html#botnet-dcc-telnet-settings}
            {Advanced Settings using/core.html#advanced-settings}
            {SSL Settings using/core.html#ssl-settings}
            {Modules using/core.html#modules}
            {Scripts using/core.html#scripts}
            {The Party Line using/partyline.html}
            {Autoscripts usage using/autoscripts.html#autoscripts-usage}
            {Autoscripts File Structure using/autoscripts.html#autoscripts-file-structure}
            {Development hints using/autoscripts.html#development-hints}
            {Tcl Commands using/autoscripts.html#tcl-commands}
            {Users and Flags using/users.html}
            {Bans, Invites, and Exempts using/bans.html}
            {What is a botnet? using/botnet.html#what-is-a-botnet}
            {Terms using/botnet.html#terms}
            {Example bottrees using/botnet.html#example-bottrees}
            {Bot Flags using/botnet.html#bot-flags}
            {Adding and linking bots using/botnet.html#adding-and-linking-bots}
            {Using botflags using/botnet.html#using-botflags}
            {Making bots share user records using/botnet.html#making-bots-share-user-records}
            {Using certificates to authenticate Eggdrops using/botnet.html#using-certificates-to-authenticate-eggdrops}
            {About using/ipv6.html#about}
            {Installation using/ipv6.html#installation}
            {Usage using/ipv6.html#usage}
            {CTCP CHAT/CHAT4/CHAT6 using/ipv6.html#ctcp-chat-chat4-chat6}
            {Settings using/ipv6.html#settings}
            {About using/tls.html#about}
            {Installation using/tls.html#installation}
            {Usage using/tls.html#usage}
            {Keys, certificates and authentication using/tls.html#keys-certificates-and-authentication}
            {SSL/TLS Settings using/tls.html#ssl-tls-settings}
            {About using/ircv3.html#about}
            {Usage using/ircv3.html#usage}
            {Supported CAP capabilities using/ircv3.html#supported-cap-capabilities}
            {Errata using/ircv3.html#errata}
            {Required Server Capabilities using/accounts.html#required-server-capabilities}
            {Enabling Eggdrop Account Tracking using/accounts.html#enabling-eggdrop-account-tracking}
            {Checking Account-tracking Status using/accounts.html#checking-account-tracking-status}
            {Determining if a Server Supports Account Capabilities using/accounts.html#determining-if-a-server-supports-account-capabilities}
            {Best-Effort Account Tracking using/accounts.html#best-effort-account-tracking}
            {Using Accounts with Tcl Scripts using/accounts.html#using-accounts-with-tcl-scripts}
            {Background using/pbkdf2info.html#background}
            {Usage using/pbkdf2info.html#usage}
            {Tcl Interface using/pbkdf2info.html#tcl-interface}
            {System Requirements using/python.html#system-requirements}
            {Loading Python using/python.html#loading-python}
            {Reloading Python Scripts using/python.html#reloading-python-scripts}
            {Multithreading and async using/python.html#multithreading-and-async}
            {Eggdrop Python Commands using/python.html#eggdrop-python-commands}
            {Writing an Eggdrop Python script using/python.html#writing-an-eggdrop-python-script}
            {Disclaimer using/twitchinfo.html#disclaimer}
            {Registering with Twitch using/twitchinfo.html#registering-with-twitch}
            {Editing the config file using/twitchinfo.html#editing-the-config-file}
            {Twitch web UI functions using/twitchinfo.html#twitch-web-ui-functions}
            {Twitch IRC limitations using/twitchinfo.html#twitch-irc-limitations}
            {Renaming commands using/tricks.html#renaming-commands}
            {Keeping Logs using/tricks.html#keeping-logs}
            {Self-logging using/tricks.html#self-logging}
            {Modifying Default Strings using/tricks.html#modifying-default-strings}
            {Modularizing Your Config File using/tricks.html#modularizing-your-config-file}
            {Variables in Your Config using/tricks.html#variables-in-your-config}
            {Textfile Substitutions using/text-sub.html}
            {Output Commands using/tcl-commands.html#output-commands}
            {User Record Manipulation Commands using/tcl-commands.html#user-record-manipulation-commands}
            {Channel Commands using/tcl-commands.html#channel-commands}
            {DCC Commands using/tcl-commands.html#dcc-commands}
            {Notes Module using/tcl-commands.html#notes-module}
            {Assoc Module using/tcl-commands.html#assoc-module}
            {Compress Module using/tcl-commands.html#compress-module}
            {Filesys Module using/tcl-commands.html#filesys-module}
            {PBKDF2 Module using/tcl-commands.html#pbkdf2-module}
            {Miscellaneous Commands using/tcl-commands.html#miscellaneous-commands}
            {Global Variables using/tcl-commands.html#global-variables}
            {Binds using/tcl-commands.html#binds}
            {Control Procedures using/tcl-commands.html#control-procedures}
            {TCP Connections using/tcl-commands.html#tcp-connections}
            {Match Characters using/tcl-commands.html#match-characters}
            {Commands using/twitch-tcl-commands.html#commands}
            {Binds using/twitch-tcl-commands.html#binds}
            {Submitting a patch via GitHub using/patch.html#submitting-a-patch-via-github}
        }
        tutorials {
            {Prerequisites tutorials/setup.html#prerequisites}
            {The super-short version tutorials/setup.html#the-super-short-version}
            {Getting the source tutorials/setup.html#getting-the-source}
            {Installation tutorials/setup.html#installation}
            {Configuration tutorials/setup.html#configuration}
            {Starting the Eggdrop tutorials/setup.html#starting-the-eggdrop}
            {Log on to the partyline tutorials/firststeps.html#log-on-to-the-partyline}
            {Common first steps tutorials/firststeps.html#id1}
            {Automatically restarting an Eggdrop tutorials/firststeps.html#automatically-restarting-an-eggdrop}
            {Authenticating with NickServ tutorials/firststeps.html#authenticating-with-nickserv}
            {Setting up SASL authentication tutorials/firststeps.html#setting-up-sasl-authentication}
            {Pre-requisites tutorials/tlssetup.html#pre-requisites}
            {Connecting to a TLS-enabled IRC server tutorials/tlssetup.html#connecting-to-a-tls-enabled-irc-server}
            {Protecting Botnet Communications tutorials/tlssetup.html#protecting-botnet-communications}
            {Additional Information tutorials/tlssetup.html#additional-information}
            {How to share userfiles- the super-short version tutorials/userfilesharing.html#how-to-share-userfiles-the-super-short-version}
            {Explaining the Linking/Sharing Process tutorials/userfilesharing.html#explaining-the-linking-sharing-process}
            {Writing an Eggdrop Tcl Script tutorials/firstscript.html}
            {Module Header tutorials/module.html#module-header}
            {Required Code tutorials/module.html#required-code}
            {Adding a Partyline Command tutorials/module.html#adding-a-partyline-command}
            {Adding a Tcl Command tutorials/module.html#adding-a-tcl-command}
            {Adding a Tcl Bind tutorials/module.html#adding-a-tcl-bind}
        }
        modules {
            {What are modules? modules/index.html#what-are-modules}
            {How to install a module modules/index.html#how-to-install-a-module}
            {Can I compile Eggdrop without dynamic modules? (Static compile) modules/index.html#can-i-compile-eggdrop-without-dynamic-modules-static-compile}
            {Assoc Module modules/mod/assoc.html}
            {Blowfish Module modules/mod/blowfish.html}
            {Channels Module modules/mod/channels.html}
            {Compress Module modules/mod/compress.html}
            {Console Module modules/mod/console.html}
            {CTCP Module modules/mod/ctcp.html}
            {DNS Module modules/mod/dns.html}
            {Filesys Module modules/mod/filesys.html}
            {Ident Module modules/mod/ident.html}
            {IRC Module modules/mod/irc.html}
            {Notes Module modules/mod/notes.html}
            {PBKDF2 Module modules/mod/pbkdf2.html}
            {Python Module modules/mod/python.html}
            {Seen Module modules/mod/seen.html}
            {Server Module modules/mod/server.html}
            {Share Module modules/mod/share.html}
            {Transfer Module modules/mod/transfer.html}
            {Twitch Module modules/mod/twitch.html}
            {Woobie Module modules/mod/woobie.html}
            {Uptime Module modules/mod/uptime.html}
            {Module requirements modules/writing.html#module-requirements}
            {What to do with a module? modules/writing.html#what-to-do-with-a-module}
            {General Workflow To Create a New Bind modules/internals.html#general-workflow-to-create-a-new-bind}
            {Adding a New Bind Type to the Bind Table modules/internals.html#adding-a-new-bind-type-to-the-bind-table}
            {Adding Bind Functionality modules/internals.html#adding-bind-functionality}
            {Using the Bind in Tcl modules/internals.html#using-the-bind-in-tcl}
            {Triggering any Bind modules/internals.html#triggering-any-bind}
            {C Binding modules/internals.html#c-binding}
            {C Handler modules/internals.html#c-handler}
            {Summary modules/internals.html#summary}
        }
        about {
            {About Eggdrop about/about.html}
            {Boring legal stuff about/legal.html}
        }
    }

    # Helper to generate nested list HTML
    proc generate_list {items {level 0}} {
        set indent [string repeat "  " $level]
        set result "<ul>\n"
        foreach item $items {
            if {[llength $item] == 2} {
                lassign $item caption href
                append result "${indent}  <li class=\"toctree-l$level\"><a class=\"reference internal\" href=\"$href\">$caption</a></li>\n"
            } else {
                lassign $item caption subitems
                append result "${indent}  <li class=\"toctree-l$level\"><a class=\"reference internal\" href=\"[lindex $subitems 0 1]\">$caption</a>\n"
                append result [generate_list $subitems [expr {$level + 1}]]
                append result "${indent}  </li>\n"
            }
        }
        append result "${indent}</ul>"
        return $result
    }

    # Helper to generate compound TOC wrappers
    proc generate_compound {sectionName subsections} {
        set result "<div class=\"toctree-wrapper compound\">\n<p class=\"caption\" role=\"heading\"><span class=\"caption-text\">$sectionName</span></p>\n"
        append result [generate_list $subsections 0]
        append result "</div>\n"
        return $result
    }

    # Generate the full HTML
    set html "<!DOCTYPE html>\n"
    append html "<html lang=\"en\" data-content_root=\"./\">\n"
    append html "  <head>\n"
    append html "    <meta charset=\"utf-8\" />\n"
    append html "    <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\" /><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />\n"
    append html "    <title>Eggdrop, an open source IRC bot &#8212; Eggdrop 1.10.1 documentation</title>\n"
    append html "    <link rel=\"stylesheet\" type=\"text/css\" href=\"_static/pygments.css?v=03e43079\" />\n"
    append html "    <link rel=\"stylesheet\" type=\"text/css\" href=\"_static/eggdrop.css?v=ab48a1b6\" />\n"
    append html "    <script src=\"_static/documentation_options.js?v=290de6c6\"></script>\n"
    append html "    <script src=\"_static/doctools.js?v=9bcbadda\"></script>\n"
    append html "    <script src=\"_static/sphinx_highlight.js?v=dc90522c\"></script>\n"
    append html "    <link rel=\"search\" title=\"Search\" href=\"search.html\" />\n"
    append html "    <link rel=\"next\" title=\"README\" href=\"install/readme.html\" /> \n"
    append html "  </head><body>\n"
    append html "    <div class=\"header-wrapper\" role=\"banner\">\n"
    append html "      <div class=\"header\">\n"
    append html "        <div class=\"headertitle\"><a\n"
    append html "          href=\"#\">Eggdrop 1.10.1 documentation</a></div>\n"
    append html "        <div class=\"rel\" role=\"navigation\" aria-label=\"related navigation\">\n"
    append html "          <a href=\"install/readme.html\" title=\"README\"\n"
    append html "             accesskey=\"N\">next</a>\n"
    append html "        </div>\n"
    append html "       </div>\n"
    append html "    </div>\n"
    append html "    <div class=\"content-wrapper\">\n"
    append html "      <div class=\"content\">\n"
    append html "        <div class=\"sidebar\">\n"
    append html "          \n"
    append html "          <h3>Table of Contents</h3>\n"
    
    # Generate main navigation
    foreach section $navSections {
        lassign $section caption items
        append html "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">$caption</span></p>\n"
        append html [generate_list $items 0]
    }
    
    append html "          <div role=\"search\">\n"
    append html "            <h3 style=\"margin-top: 1.5em;\">Search</h3>\n"
    append html "            <form class=\"search\" action=\"search.html\" method=\"get\">\n"
    append html "                <input type=\"text\" name=\"q\" />\n"
    append html "                <input type=\"submit\" value=\"Go\" />\n"
    append html "            </form>\n"
    append html "          </div>\n"
    append html "        </div>\n"
    append html "        <div class=\"document\">\n"
    append html "            \n"
    append html "      <div class=\"documentwrapper\">\n"
    append html "        <div class=\"bodywrapper\">\n"
    append html "          <div class=\"body\" role=\"main\">\n"
    append html "            \n"
    append html "  <section id=\"eggdrop-an-open-source-irc-bot\">\n"
    append html "<h1>Eggdrop, an open source IRC bot<a class=\"headerlink\" href=\"#eggdrop-an-open-source-irc-bot\" title=\"Link to this heading\">¶</a></h1>\n"
    append html "<p>Eggdrop is a free, open source software program built to assist in managing an IRC channel. It is the world’s oldest actively-maintained IRC bot and was designed to be easily used and expanded on via it’s ability to run Tcl scripts. Eggdrop can join IRC channels and perorm automated tasks such as protecting the channel from abuse, assisting users obtain their op/voice status, provide information and greetings, host games, etc.</p>\n"
    append html "<section id=\"some-things-you-can-do-with-eggdrop\">\n"
    append html "<h2>Some things you can do with Eggdrop<a class=\"headerlink\" href=\"#some-things-you-can-do-with-eggdrop\" title=\"Link to this heading\">¶</a></h2>\n"
    append html "<p>Eggdrop has a large number of features, such as:</p>\n"
    append html "<ul class=\"simple\">\n"
    append html "<li><p><a class=\"reference external\" href=\"using/users.html\">Channel Management</a></p></li>\n"
    append html "<li><p>Running Tcl Scripts</p></li>\n"
    append html "<li><p><a class=\"reference external\" href=\"using/ircv3.html\">Integration of the most current IRCv3 capabilities</a></p></li>\n"
    append html "<li><p><a class=\"reference external\" href=\"using/botnet.html\">The ability to link multiple Eggdrops together and share userfiles</a></p></li>\n"
    append html "<li><p><a class=\"reference external\" href=\"using/tls.html\">TLS Support</a></p></li>\n"
    append html "<li><p><a class=\"reference external\" href=\"using/ipv6.html\">IPv6 Support</a></p></li>\n"
    append html "<li><p><a class=\"reference external\" href=\"using/twitchinfo.html\">Twitch Support</a></p></li>\n"
    append html "<li><p>… and much much more!</p></li>\n"
    append html "</ul>\n"
    append html "</section>\n"
    append html "<section id=\"how-to-get-eggdrop\">\n"
    append html "<h2>How to get Eggdrop<a class=\"headerlink\" href=\"#how-to-get-eggdrop\" title=\"Link to this heading\">¶</a></h2>\n"
    append html "<p>The Eggdrop project source code is hosted at <a class=\"reference external\" href=\"https://github.com/eggheads/eggdrop\">https://github.com/eggheads/eggdrop</a>. You can clone it via git, or alternatively a copy of the current stable snapshot is located at <a class=\"reference external\" href=\"https://geteggdrop.com\">https://geteggdrop.com</a>. Additional information can be found on the official Eggdrop webpage at <a class=\"reference external\" href=\"https://www.eggheads.org\">https://www.eggheads.org</a>. For more information, see <a class=\"reference external\" href=\"install/install.html\">Installing Eggdrop</a></p>\n"
    append html "</section>\n"
    append html "<section id=\"how-to-install-eggdrop\">\n"
    append html "<h2>How to install Eggdrop<a class=\"headerlink\" href=\"#how-to-install-eggdrop\" title=\"Link to this heading\">¶</a></h2>\n"
    append html "<section id=\"installation-pre-requisites\">\n"
    append html "<h3>Installation Pre-requisites<a class=\"headerlink\" href=\"#installation-pre-requisites\" title=\"Link to this heading\">¶</a></h3>\n"
    append html "<p>Eggdrop requires Tcl (and its development header files) to be present on the system it is compiled on. It is also strongly encouraged to install openssl (and its development header files) to enable TLS-protected network communication.</p>\n"
    append html "</section>\n"
    append html "<section id=\"installation\">\n"
    append html "<h3>Installation<a class=\"headerlink\" href=\"#installation\" title=\"Link to this heading\">¶</a></h3>\n"
    append html "<p>A guide to quickly installing Eggdrop can be found here.</p>\n"
    append html "</section>\n"
    append html "</section>\n"
    append html "<section id=\"where-to-find-more-help\">\n"
    append html "<h2>Where to find more help<a class=\"headerlink\" href=\"#where-to-find-more-help\" title=\"Link to this heading\">¶</a></h2>\n"
    append html "<p>The Eggheads development team can be found lurking on #eggdrop on the Libera network (irc.libera.chat).</p>\n"
    
    # Generate compound TOC wrappers
    foreach {sectionName subsectionsList} {
        "Installing Eggdrop" $subsections(install)
        "Using Eggdrop" $subsections(using)
        "Tutorials" $subsections(tutorials)
        "Eggdrop Modules" $subsections(modules)
        "About Eggdrop" $subsections(about)
    } {
        append html [generate_compound $sectionName $subsectionsList]
    }
    
    append html "</section>\n"
    append html "</section>\n"
    append html "\n"
    append html "            <div class=\"clearer\"></div>\n"
    append html "          </div>\n"
    append html "        </div>\n"
    append html "      </div>\n"
    append html "        </div>\n"
    append html "        <div class=\"clearer\"></div>\n"
    append html "      </div>\n"
    append html "    </div>\n"
    append html "    <div class=\"footer-wrapper\">\n"
    append html "      <div class=\"footer\">\n"
    append html "        <div class=\"left\">\n"
    append html "          <div role=\"navigation\" aria-label=\"related navigaton\">\n"
    append html "            <a href=\"install/readme.html\" title=\"README\"\n"
    append html "              >next</a>\n"
    append html "          </div>\n"
    append html "          <div role=\"note\" aria-label=\"source link\">\n"
    append html "          </div>\n"
    append html "        </div>\n"
    append html "\n"
    append html "        <div class=\"right\">\n"
    append html "          \n"
    append html "    <div class=\"footer\" role=\"contentinfo\">\n"
    append html "    &#169; Copyright 2025, Eggheads.\n"
    append html "      Last updated on Aug 15, 2025.\n"
    append html "      Created using <a href=\"https://www.sphinx-doc.org/\">Sphinx</a> 8.2.3.\n"
    append html "    </div>\n"
    append html "        </div>\n"
    append html "        <div class=\"clearer\"></div>\n"
    append html "      </div>\n"
    append html "    </div>\n"
    append html "\n"
    append html "  </body>\n"
    append html "</html>\n"

    # Write to file
    set f [open $outputFile w]
    puts -nonewline $f $html
    close $f
}

# Main execution
if {$argc != 1} {
    puts stderr "Usage: $argv0 <output-file>"
    exit 1
}
generate_html [lindex $argv 0]
