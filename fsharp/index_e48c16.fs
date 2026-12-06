// abstraction-provenance: {"artifact_sha256": "548d92ec4b6ce9bb55f3b2abbad0005981eb17ddeed0b35b77397e98bbfbcf01", "source_sha256": "e48c1623d8fdce193daf72caa7d76d4da5acf28c8842186c21c07f8cfddb5613", "target_language": "fsharp"}
// index.html — portiert nach fsharp
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/index.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO

/// Represents an HTML element with attributes and children
type HtmlElement =
    | Text of string
    | Element of string * (string * string) list * HtmlElement list

/// Helper to create an element with attributes
let el name attrs children = Element(name, attrs, children)

/// Helper to create a self-closing tag
let selfClosing name attrs = Element(name, attrs, [])

/// Helper to create text content
let txt s = Text s

/// Escapes HTML special characters
let escapeHtml (s: string) =
    s.Replace("&", "&amp;")
     .Replace("<", "&lt;")
     .Replace(">", "&gt;")
     .Replace("\"", "&quot;")
     .Replace("'", "&#x27;")

/// Renders an HTML element to a string
let rec render (elem: HtmlElement) =
    match elem with
    | Text s -> escapeHtml s
    | Element (tag, attrs, children) ->
        let attrStr =
            attrs
            |> List.map (fun (k, v) -> sprintf "%s=\"%s\"" (escapeHtml k) (escapeHtml v))
            |> String.concat " "
        let childrenStr =
            children
            |> List.map render
            |> String.concat ""
        if String.IsNullOrEmpty childrenStr && tag <> "script" && tag <> "textarea" && tag <> "style" then
            sprintf "<%s%s />" tag (if String.IsNullOrEmpty attrStr then "" else " " + attrStr)
        else
            sprintf "<%s%s>%s</%s>" tag (if String.IsNullOrEmpty attrStr then "" else " " + attrStr) childrenStr tag

/// Generates the full HTML document
let generateHtml () =
    let head =
        el "head" [] [
            el "meta" [("charset", "utf-8")] []
            el "meta" [("name", "viewport"); ("content", "width=device-width, initial-scale=1.0")] []
            el "meta" [("name", "viewport"); ("content", "width=device-width, initial-scale=1")] []
            el "title" [] [txt "Eggdrop, an open source IRC bot &#8212; Eggdrop 1.10.1 documentation"]
            el "link" [("rel", "stylesheet"); ("type", "text/css"); ("href", "_static/pygments.css?v=03e43079")] []
            el "link" [("rel", "stylesheet"); ("type", "text/css"); ("href", "_static/eggdrop.css?v=ab48a1b6")] []
            el "script" [("src", "_static/documentation_options.js?v=290de6c6")] []
            el "script" [("src", "_static/doctools.js?v=9bcbadda")] []
            el "script" [("src", "_static/sphinx_highlight.js?v=dc90522c")] []
            el "link" [("rel", "search"); ("title", "Search"); ("href", "search.html")] []
            el "link" [("rel", "next"); ("title", "README"); ("href", "install/readme.html")] []
        ]

    let sidebar =
        el "div" [("class", "sidebar")] [
            el "h3" [] [txt "Table of Contents"]
            el "p" [("role", "heading")] [txt "Installing Eggdrop"]
            el "ul" [] [
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "install/readme.html")] [txt "README"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "install/install.html")] [txt "Installing Eggdrop"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "install/upgrading.html")] [txt "Upgrading Eggdrop"]]
            ]
            el "p" [("role", "heading")] [txt "Using Eggdrop"]
            el "ul" [] [
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/features.html")] [txt "Eggdrop Features"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/core.html")] [txt "Eggdrop Core Settings"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/partyline.html")] [txt "The Party Line"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/autoscripts.html")] [txt "Eggdrop Autoscripts"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/users.html")] [txt "Users and Flags"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/bans.html")] [txt "Bans, Invites, and Exempts"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/botnet.html")] [txt "Botnet Sharing and Linking"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/ipv6.html")] [txt "IPv6 support"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/tls.html")] [txt "TLS support"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/ircv3.html")] [txt "IRCv3 support"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/accounts.html")] [txt "Account tracking in Eggdrop"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/pbkdf2info.html")] [txt "Encryption/Hashing"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/python.html")] [txt "Using the Python Module"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/twitchinfo.html")] [txt "Twitch"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/tricks.html")] [txt "Advanced Tips"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/text-sub.html")] [txt "Textfile Substitutions"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/tcl-commands.html")] [txt "Eggdrop Tcl Commands"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/twitch-tcl-commands.html")] [txt "Eggdrop Twitch Tcl Commands"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "using/patch.html")] [txt "Patching Eggdrop"]]
            ]
            el "p" [("role", "heading")] [txt "Tutorials"]
            el "ul" [] [
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "tutorials/setup.html")] [txt "Setting Up Eggdrop"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "tutorials/firststeps.html")] [txt "Common First Steps"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "tutorials/tlssetup.html")] [txt "Enabling TLS Security on Eggdrop"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "tutorials/userfilesharing.html")] [txt "Sharing Userfiles"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "tutorials/firstscript.html")] [txt "Writing an Eggdrop Tcl Script"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "tutorials/module.html")] [txt "Writing a Basic Eggdrop Module"]]
            ]
            el "p" [("role", "heading")] [txt "Eggdrop Modules"]
            el "ul" [] [
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "modules/index.html")] [txt "Eggdrop Module Information"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "modules/included.html")] [txt "Modules included with Eggdrop"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "modules/writing.html")] [txt "How to Write an Eggdrop Module"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "modules/internals.html")] [txt "Eggdrop Bind Internals"]]
            ]
            el "p" [("role", "heading")] [txt "About Eggdrop"]
            el "ul" [] [
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "about/about.html")] [txt "About Eggdrop"]]
                el "li" [("class", "toctree-l1")] [el "a" [("class", "reference internal"); ("href", "about/legal.html")] [txt "Boring legal stuff"]]
            ]
            el "div" [("role", "search")] [
                el "h3" [("style", "margin-top: 1.5em;")] [txt "Search"]
                el "form" [("class", "search"); ("action", "search.html"); ("method", "get")] [
                    el "input" [("type", "text"); ("name", "q")] []
                    el "input" [("type", "submit"); ("value", "Go")] []
                ]
            ]
        ]

    let content =
        el "div" [("class", "document")] [
            el "div" [("class", "documentwrapper")] [
                el "div" [("class", "bodywrapper")] [
                    el "div" [("class", "body"); ("role", "main")] [
                        el "section" [("id", "eggdrop-an-open-source-irc-bot")] [
                            el "h1" [] [
                                txt "Eggdrop, an open source IRC bot"
                                el "a" [("class", "headerlink"); ("href", "#eggdrop-an-open-source-irc-bot"); ("title", "Link to this heading")] [txt "¶"]
                            ]
                            el "p" [] [txt "Eggdrop is a free, open source software program built to assist in managing an IRC channel. It is the world’s oldest actively-maintained IRC bot and was designed to be easily used and expanded on via it’s ability to run Tcl scripts. Eggdrop can join IRC channels and perorm automated tasks such as protecting the channel from abuse, assisting users obtain their op/voice status, provide information and greetings, host games, etc."]
                        ]
                        el "section" [("id", "some-things-you-can-do-with-eggdrop")] [
                            el "h2" [] [
                                txt "Some things you can do with Eggdrop"
                                el "a" [("class", "headerlink"); ("href", "#some-things-you-can-do-with-eggdrop"); ("title", "Link to this heading")] [txt "¶"]
                            ]
                            el "p" [] [txt "Eggdrop has a large number of features, such as:"]
                            el "ul" [("class", "simple")] [
                                el "li" [] [el "a" [("class", "reference external"); ("href", "using/users.html")] [txt "Channel Management"]]
                                el "li" [] [txt "Running Tcl Scripts"]
                                el "li" [] [el "a" [("class", "reference external"); ("href", "using/ircv3.html")] [txt "Integration of the most current IRCv3 capabilities"]]
                                el "li" [] [el "a" [("class", "reference external"); ("href", "using/botnet.html")] [txt "The ability to link multiple Eggdrops together and share userfiles"]]
                                el "li" [] [el "a" [("class", "reference external"); ("href", "using/tls.html")] [txt "TLS Support"]]
                                el "li" [] [el "a" [("class", "reference external"); ("href", "using/ipv6.html")] [txt "IPv6 Support"]]
                                el "li" [] [el "a" [("class", "reference external"); ("href", "using/twitchinfo.html")] [txt "Twitch Support"]]
                                el "li" [] [txt "... and much much more!"]
                            ]
                        ]
                        el "section" [("id", "how-to-get-eggdrop")] [
                            el "h2" [] [
                                txt "How to get Eggdrop"
                                el "a" [("class", "headerlink"); ("href", "#how-to-get-eggdrop"); ("title", "Link to this heading")] [txt "¶"]
                            ]
                            el "p" [] [
                                txt "The Eggdrop project source code is hosted at "
                                el "a" [("class", "reference external"); ("href", "https://github.com/eggheads/eggdrop")] [txt "https://github.com/eggheads/eggdrop"]
                                txt ". You can clone it via git, or alternatively a copy of the current stable snapshot is located at "
                                el "a" [("class", "reference external"); ("href", "https://geteggdrop.com")] [txt "https://geteggdrop.com"]
                                txt ". Additional information can be found on the official Eggdrop webpage at "
                                el "a" [("class", "reference external"); ("href", "https://www.eggheads.org")] [txt "https://www.eggheads.org"]
                                txt ". For more information, see "
                                el "a" [("class", "reference external"); ("href", "install/install.html")] [txt "Installing Eggdrop"]
                            ]
                        ]
                        el "section" [("id", "how-to-install-eggdrop")] [
                            el "h2" [] [
                                txt "How to install Eggdrop"
                                el "a" [("class", "headerlink"); ("href", "#how-to-install-eggdrop"); ("title", "Link to this heading")] [txt "¶"]
                            ]
                            el "section" [("id", "installation-pre-requisites")] [
                                el "h3" [] [
                                    txt "Installation Pre-requisites"
                                    el "a" [("class", "headerlink"); ("href", "#installation-pre-requisites"); ("title", "Link to this heading")] [txt "¶"]
                                ]
                                el "p" [] [txt "Eggdrop requires Tcl (and its development header files) to be present on the system it is compiled on. It is also strongly encouraged to install openssl (and its development header files) to enable TLS-protected network communication."]
                            ]
                            el "section" [("id", "installation")] [
                                el "h3" [] [
                                    txt "Installation"
                                    el "a" [("class", "headerlink"); ("href", "#installation"); ("title", "Link to this heading")] [txt "¶"]
                                ]
                                el "p" [] [txt "A guide to quickly installing Eggdrop can be found here."]
                            ]
                        ]
                        el "section" [("id", "where-to-find-more-help")] [
                            el "h2" [] [
                                txt "Where to find more help"
                                el "a" [("class", "headerlink"); ("href", "#where-to-find-more-help"); ("title", "Link to this heading")] [txt "¶"]
                            ]
                            el "p" [] [txt "The Eggheads development team can be found lurking on #eggdrop on the Libera network (irc.libera.chat)."]
                        ]
                        // Generating the nested TOC sections programmatically
                        let generateTocSection (title: string) (items: (string * string * (string * string) list) list) =
                            el "div" [("class", "toctree-wrapper"); ("compound", "")] [
                                el "p" [("role", "heading")] [txt title]
                                el "ul" [] [
                                    for (href, text, subItems) in items do
                                        let liChildren =
                                            [el "a" [("class", "reference internal"); ("href", href)] [txt text]]
                                        let ulChildren =
                                            subItems
                                            |> List.map (fun (subHref, subText) ->
                                                el "li" [("class", "toctree-l2")] [
                                                    el "a" [("class", "reference internal"); ("href", subHref)] [txt subText]
                                                ]
                                            )
                                        if not (List.isEmpty ulChildren) then
                                            liChildren <- liChildren @ [el "ul" [] ulChildren]
                                        el "li" [("class", "toctree-l1")] liChildren
                                ]
                            ]

                        let installingEggdropToc =
                            generateTocSection "Installing Eggdrop" [
                                ("install/readme.html", "README", [
                                    ("install/readme.html#notice", "Notice")
                                    ("install/readme.html#what-is-eggdrop", "What is Eggdrop?")
                                    ("install/readme.html#how-to-get-eggdrop", "How to Get Eggdrop")
                                    ("install/readme.html#system-pre-requisites", "System Pre-Requisites")
                                    ("install/readme.html#minimum-requirements", "Minimum Requirements")
                                    ("install/readme.html#quick-startup", "Quick Startup")
                                    ("install/readme.html#upgrading", "Upgrading")
                                    ("install/readme.html#command-line", "Command Line")
                                    ("install/readme.html#auto-starting-eggdrop", "Auto-starting Eggdrop")
                                    ("install/readme.html#documentation", "Documentation")
                                    ("install/readme.html#obtaining-help", "Obtaining Help")
                                ])
                                ("install/install.html", "Installing Eggdrop", [
                                    ("install/install.html#quick-startup", "Quick Startup")
                                    ("install/install.html#cygwin-requirements-windows", "Cygwin Requirements (Windows)")
                                    ("install/install.html#modules", "Modules")
                                ])
                                ("install/upgrading.html", "Upgrading Eggdrop", [
                                    ("install/upgrading.html#how-to-upgrade", "How to Upgrade")
                                    ("install/upgrading.html#must-read-changes-for-eggdrop-v1-10", "Must-read changes for Eggdrop v1.10")
                                ])
                            ]

                        let usingEggdropToc =
                            generateTocSection "Using Eggdrop" [
                                ("using/features.html", "Eggdrop Features", [])
                                ("using/core.html", "Eggdrop Core Settings", [
                                    ("using/core.html#executable-path", "Executable Path")
                                    ("using/core.html#basic-settings", "Basic Settings")
                                    ("using/core.html#log-files", "Log Files")
                                    ("using/core.html#console-settings", "Console Settings")
                                    ("using/core.html#file-and-directory-settings", "File and Directory Settings")
                                    ("using/core.html#botnet-dcc-telnet-settings", "Botnet/Dcc/Telnet Settings")
                                    ("using/core.html#advanced-settings", "Advanced Settings")
                                    ("using/core.html#ssl-settings", "SSL Settings")
                                    ("using/core.html#modules", "Modules")
                                    ("using/core.html#scripts", "Scripts")
                                ])
                                ("using/partyline.html", "The Party Line", [])
                                ("using/autoscripts.html", "Eggdrop Autoscripts", [
                                    ("using/autoscripts.html#autoscripts-usage", "Autoscripts usage")
                                    ("using/autoscripts.html#autoscripts-file-structure", "Autoscripts File Structure")
                                    ("using/autoscripts.html#development-hints", "Development hints")
                                    ("using/autoscripts.html#tcl-commands", "Tcl Commands")
                                ])
                                ("using/users.html", "Users and Flags", [])
                                ("using/bans.html", "Bans, Invites, and Exempts", [])
                                ("using/botnet.html", "Botnet Sharing and Linking", [
                                    ("using/botnet.html#what-is-a-botnet", "What is a botnet?")
                                    ("using/botnet.html#terms", "Terms")
                                    ("using/botnet.html#example-bottrees", "Example bottrees")
                                    ("using/botnet.html#bot-flags", "Bot Flags")
                                    ("using/botnet.html#adding-and-linking-bots", "Adding and linking bots")
                                    ("using/botnet.html#using-botflags", "Using botflags")
                                    ("using/botnet.html#making-bots-share-user-records", "Making bots share user records")
                                    ("using/botnet.html#using-certificates-to-authenticate-eggdrops", "Using certificates to authenticate Eggdrops")
                                ])
                                ("using/ipv6.html", "IPv6 support", [
                                    ("using/ipv6.html#about", "About")
                                    ("using/ipv6.html#installation", "Installation")
                                    ("using/ipv6.html#usage", "Usage")
                                    ("using/ipv6.html#ctcp-chat-chat4-chat6", "CTCP CHAT/CHAT4/CHAT6")
                                    ("using/ipv6.html#settings", "Settings")
                                ])
                                ("using/tls.html", "TLS support", [
                                    ("using/tls.html#about", "About")
                                    ("using/tls.html#installation", "Installation")
                                    ("using/tls.html#usage", "Usage")
                                    ("using/tls.html#keys-certificates-and-authentication", "Keys, certificates and authentication")
                                    ("using/tls.html#ssl-tls-settings", "SSL/TLS Settings")
                                ])
                                ("using/ircv3.html", "IRCv3 support", [
                                    ("using/ircv3.html#about", "About")
                                    ("using/ircv3.html#usage", "Usage")
                                    ("using/ircv3.html#supported-cap-capabilities", "Supported CAP capabilities")
                                    ("using/ircv3.html#errata", "Errata")
                                ])
                                ("using/accounts.html", "Account tracking in Eggdrop", [
                                    ("using/accounts.html#required-server-capabilities", "Required Server Capabilities")
                                    ("using/accounts.html#enabling-eggdrop-account-tracking", "Enabling Eggdrop Account Tracking")
                                    ("using/accounts.html#checking-account-tracking-status", "Checking Account-tracking Status")
                                    ("using/accounts.html#determining-if-a-server-supports-account-capabilities", "Determining if a Server Supports Account Capabilities")
                                    ("using/accounts.html#best-effort-account-tracking", "Best-Effort Account Tracking")
                                    ("using/accounts.html#using-accounts-with-tcl-scripts", "Using Accounts with Tcl Scripts")
                                ])
                                ("using/pbkdf2info.html", "Encryption/Hashing", [
                                    ("using/pbkdf2info.html#background", "Background")
                                    ("using/pbkdf2info.html#usage", "Usage")
                                    ("using/pbkdf2info.html#tcl-interface", "Tcl Interface")
                                ])
                                ("using/python.html", "Using the Python Module", [
                                    ("using/python.html#system-requirements", "System Requirements")
                                    ("using/python.html#loading-python", "Loading Python")
                                    ("using/python.html#reloading-python-scripts", "Reloading Python Scripts")
                                    ("using/python.html#multithreading-and-async", "Multithreading and async")
                                    ("using/python.html#eggdrop-python-commands", "Eggdrop Python Commands")
                                    ("using/python.html#writing-an-eggdrop-python-script", "Writing an Eggdrop Python script")
                                ])
                                ("using/twitchinfo.html", "Twitch", [
                                    ("using/twitchinfo.html#disclaimer", "Disclaimer")
                                    ("using/twitchinfo.html#registering-with-twitch", "Registering with Twitch")
                                    ("using/twitchinfo.html#editing-the-config-file", "Editing the config file")
                                    ("using/twitchinfo.html#twitch-web-ui-functions", "Twitch web UI functions")
                                    ("using/twitchinfo.html#twitch-irc-limitations", "Twitch IRC limitations")
                                ])
                                ("using/tricks.html", "Advanced Tips", [
                                    ("using/tricks.html#renaming-commands", "Renaming commands")
                                    ("using/tricks.html#keeping-logs", "Keeping Logs")
                                    ("using/tricks.html#self-logging", "Self-logging")
                                    ("using/tricks.html#modifying-default-strings", "Modifying Default Strings")
                                    ("using/tricks.html#modularizing-your-config-file", "Modularizing Your Config File")
                                    ("using/tricks.html#variables-in-your-config", "Variables in Your Config")
                                ])
                                ("using/text-sub.html", "Textfile Substitutions", [])
                                ("using/tcl-commands.html", "Eggdrop Tcl Commands", [
                                    ("using/tcl-commands.html#output-commands", "Output Commands")
                                    ("using/tcl-commands.html#user-record-manipulation-commands", "User Record Manipulation Commands")
                                    ("using/tcl-commands.html#channel-commands", "Channel Commands")
                                    ("using/tcl-commands.html#dcc-commands", "DCC Commands")
                                    ("using/tcl-commands.html#notes-module", "Notes Module")
                                    ("using/tcl-commands.html#assoc-module", "Assoc Module")
                                    ("using/tcl-commands.html#compress-module", "Compress Module")
                                    ("using/tcl-commands.html#filesys-module", "Filesys Module")
                                    ("using/tcl-commands.html#pbkdf2-module", "PBKDF2 Module")
                                    ("using/tcl-commands.html#miscellaneous-commands", "Miscellaneous Commands")
                                    ("using/tcl-commands.html#global-variables", "Global Variables")
                                    ("using/tcl-commands.html#binds", "Binds")
                                    ("using/tcl-commands.html#control-procedures", "Control Procedures")
                                    ("using/tcl-commands.html#tcp-connections", "TCP Connections")
                                    ("using/tcl-commands.html#match-characters", "Match Characters")
                                ])
                                ("using/twitch-tcl-commands.html", "Eggdrop Twitch Tcl Commands", [
                                    ("using/twitch-tcl-commands.html#commands", "Commands")
                                    ("using/twitch-tcl-commands.html#binds", "Binds")
                                ])
                                ("using/patch.html", "Patching Eggdrop", [
                                    ("using/patch.html#submitting-a-patch-via-github", "Submitting a patch via GitHub")
                                ])
                            ]

                        let tutorialsToc =
                            generateTocSection "Tutorials" [
                                ("tutorials/setup.html", "Setting Up Eggdrop", [
                                    ("tutorials/setup.html#prerequisites", "Prerequisites")
                                    ("tutorials/setup.html#the-super-short-version", "The super-short version")
                                    ("tutorials/setup.html#getting-the-source", "Getting the source")
                                    ("tutorials/setup.html#installation", "Installation")
                                    ("tutorials/setup.html#configuration", "Configuration")
                                    ("tutorials/setup.html#starting-the-eggdrop", "Starting the Eggdrop")
                                ])
                                ("tutorials/firststeps.html", "Common First Steps", [
                                    ("tutorials/firststeps.html#log-on-to-the-partyline", "Log on to the partyline")
                                    ("tutorials/firststeps.html#id1", "Common first steps")
                                    ("tutorials/firststeps.html#automatically-restarting-an-eggdrop", "Automatically restarting an Eggdrop")
                                    ("tutorials/firststeps.html#authenticating-with-nickserv", "Authenticating with NickServ")
                                    ("tutorials/firststeps.html#setting-up-sasl-authentication", "Setting up SASL authentication")
                                ])
                                ("tutorials/tlssetup.html", "Enabling TLS Security on Eggdrop", [
                                    ("tutorials/tlssetup.html#pre-requisites", "Pre-requisites")
                                    ("tutorials/tlssetup.html#connecting-to-a-tls-enabled-irc-server", "Connecting to a TLS-enabled IRC server")
                                    ("tutorials/tlssetup.html#protecting-botnet-communications", "Protecting Botnet Communications")
                                    ("tutorials/tlssetup.html#additional-information", "Additional Information")
                                ])
                                ("tutorials/userfilesharing.html", "Sharing Userfiles", [
                                    ("tutorials/userfilesharing.html#how-to-share-userfiles-the-super-short-version", "How to share userfiles- the super-short version")
                                    ("tutorials/userfilesharing.html#explaining-the-linking-sharing-process", "Explaining the Linking/Sharing Process")
                                ])
                                ("tutorials/firstscript.html", "Writing an Eggdrop Tcl Script", [])
                                ("tutorials/module.html", "Writing a Basic Eggdrop Module", [
                                    ("tutorials/module.html#module-header", "Module Header")
                                    ("tutorials/module.html#required-code", "Required Code")
                                    ("tutorials/module.html#adding-a-partyline-command", "Adding a Partyline Command")
                                    ("tutorials/module.html#adding-a-tcl-command", "Adding a Tcl Command")
                                    ("tutorials/module.html#adding-a-tcl-bind", "Adding a Tcl Bind")
                                ])
                            ]

                        let modulesToc =
                            generateTocSection "Eggdrop Modules" [
                                ("modules/index.html", "Eggdrop Module Information", [
                                    ("modules/index.html#what-are-modules", "What are modules?")
                                    ("modules/index.html#how-to-install-a-module", "How to install a module")
                                    ("modules/index.html#can-i-compile-eggdrop-without-dynamic-modules-static-compile", "Can I compile Eggdrop without dynamic modules? (Static compile)")
                                ])
                                ("modules/included.html", "Modules included with Eggdrop", [
                                    ("modules/mod/assoc.html", "Assoc Module")
                                    ("modules/mod/blowfish.html", "Blowfish Module")
                                    ("modules/mod/channels.html", "Channels Module")
                                    ("modules/mod/compress.html", "Compress Module")
                                    ("modules/mod/console.html", "Console Module")
                                    ("modules/mod/ctcp.html", "CTCP Module")
                                    ("modules/mod/dns.html", "DNS Module")
                                    ("modules/mod/filesys.html", "Filesys Module")
                                    ("modules/mod/ident.html", "Ident Module")
                                    ("modules/mod/irc.html", "IRC Module")
                                    ("modules/mod/notes.html", "Notes Module")
                                    ("modules/mod/pbkdf2.html", "PBKDF2 Module")
                                    ("modules/mod/python.html", "Python Module")
                                    ("modules/mod/seen.html", "Seen Module")
                                    ("modules/mod/server.html", "Server Module")
                                    ("modules/mod/share.html", "Share Module")
                                    ("modules/mod/transfer.html", "Transfer Module")
                                    ("modules/mod/twitch.html", "Twitch Module")
                                    ("modules/mod/woobie.html", "Woobie Module")
                                    ("modules/mod/uptime.html", "Uptime Module")
                                ])
                                ("modules/writing.html", "How to Write an Eggdrop Module", [
                                    ("modules/writing.html#module-requirements", "Module requirements")
                                    ("modules/writing.html#what-to-do-with-a-module", "What to do with a module?")
                                ])
                                ("modules/internals.html", "Eggdrop Bind Internals", [
                                    ("modules/internals.html#general-workflow-to-create-a-new-bind", "General Workflow To Create a New Bind")
                                    ("modules/internals.html#adding-a-new-bind-type-to-the-bind-table", "Adding a New Bind Type to the Bind Table")
                                    ("modules/internals.html#adding-bind-functionality", "Adding Bind Functionality")
                                    ("modules/internals.html#using-the-bind-in-tcl", "Using the Bind in Tcl")
                                    ("modules/internals.html#triggering-any-bind", "Triggering any Bind")
                                    ("modules/internals.html#c-binding", "C Binding")
                                    ("modules/internals.html#c-handler", "C Handler")
                                    ("modules/internals.html#summary", "Summary")
                                ])
                            ]

                        let aboutToc =
                            generateTocSection "About Eggdrop" [
                                ("about/about.html", "About Eggdrop", [])
                                ("about/legal.html", "Boring legal stuff", [])
                            ]

                        installingEggdropToc :: usingEggdropToc :: tutorialsToc :: modulesToc :: aboutToc :: []
                    ]
                ]
            ]
        ]

    let header =
        el "div" [("class", "header-wrapper"); ("role", "banner")] [
            el "div" [("class", "header")] [
                el "div" [("class", "headertitle")] [
                    el "a" [("href", "#")] [txt "Eggdrop 1.10.1 documentation"]
                ]
                el "div" [("class", "rel"); ("role", "navigation"); ("aria-label", "related navigation")] [
                    el "a" [("href", "install/readme.html"); ("title", "README"); ("accesskey", "N")] [txt "next"]
                ]
            ]
        ]

    let contentWrapper =
        el "div" [("class", "content-wrapper")] [
            el "div" [("class", "content")] [
                sidebar
                content
                el "div" [("class", "clearer")] []
            ]
        ]

    let footer =
        el "div" [("class", "footer-wrapper")] [
            el "div" [("class", "footer")] [
                el "div" [("class", "left")] [
                    el "div" [("role", "navigation"); ("aria-label", "related navigaton")] [
                        el "a" [("href", "install/readme.html"); ("title", "README")] [txt "next"]
                    ]
                    el "div" [("role", "note"); ("aria-label", "source link")] []
                ]
                el "div" [("class", "right")] [
                    el "div" [("class", "footer"); ("role", "contentinfo")] [
                        txt "© Copyright 2025, Eggheads."
                        txt " Last updated on Aug 15, 2025."
                        txt " Created using "
                        el "a" [("href", "https://www.sphinx-doc.org/")] [txt "Sphinx"]
                        txt " 8.2.3."
                    ]
                ]
                el "div" [("class", "clearer")] []
            ]
        ]

    let html =
        el "html" [("lang", "en"); ("data-content_root", "./")] [
            head
            el "body" [] [
                header
                contentWrapper
                footer
            ]
        ]

    render html

[<EntryPoint>]
let main args =
    if args.Length <> 1 then
        eprintfn "Usage: generateHtml <output-file>"
        1
    else
        let outputPath = args.[0]
        try
            let htmlContent = generateHtml()
            File.WriteAllText(outputPath, htmlContent)
            printfn "HTML file generated successfully at: %s" outputPath
            0
        with ex ->
            eprintfn "Error writing file: %s" ex.Message
            1
