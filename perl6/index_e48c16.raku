#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "3a811f49fa4bb4a2810a36f2dc8ba8a9ab02e684a7582a066639973dc54d30da", "source_sha256": "e48c1623d8fdce193daf72caa7d76d4da5acf28c8842186c21c07f8cfddb5613", "target_language": "perl6"}
# index.html — portiert nach perl6
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/index.html
# auch in: workspace@local:git/skills/scripting-utils/references/eggdrop/index.html
# auch in: workspace@local:skills/scripting-utils/references/eggdrop/index.html
# auch in: 4 weiteren Fundstellen
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

class HTMLNode {
    has Str $.tag;
    has %.attrs;
    has @.children;
}

class TOCPage {
    has Str $.url;
    has Str $.title;
    has @!subs;

    method add-sub(Str $fragment, Str $title) {
        @!subs.push([$fragment, $title]);
    }

    method subs {
        @!subs
    }
}

class TOCGroup {
    has Str $.title;
    has @!pages;

    method add-page(TOCPage $page) {
        @!pages.push($page);
    }

    method pages {
        @!pages
    }
}

sub el(Str $tag, $attrs, *@children) {
    HTMLNode.new(:$tag, :attrs($attrs), :children(@children));
}

sub escape-html($text) {
    $text.Str
        .subst('&', '&amp;', :g)
        .subst('<', '&lt;', :g)
        .subst('>', '&gt;', :g)
        .subst('"', '&quot;', :g);
}

sub render($item) {
    return escape-html($item) unless $item ~~ HTMLNode;

    my $tag = $item.tag;
    my $attrs = $item.attrs.map({
        ' ' ~ .key ~ '="' ~ escape-html(.value) ~ '"'
    }).join;

    my %void = meta => True, link => True, input => True;
    return "<$tag$attrs />" if %void{$tag};

    '<' ~ $tag ~ $attrs ~ '>'
        ~ $item.children.map({ render($_) }).join
        ~ "</$tag>";
}

my $toc-data = q:to/END_TOC/;
G	Installing Eggdrop
P	install/readme.html	README
S	#notice	Notice
S	#what-is-eggdrop	What is Eggdrop?
S	#how-to-get-eggdrop	How to Get Eggdrop
S	#system-pre-requisites	System Pre-Requisites
S	#minimum-requirements	Minimum Requirements
S	#quick-startup	Quick Startup
S	#upgrading	Upgrading
S	#command-line	Command Line
S	#auto-starting-eggdrop	Auto-starting Eggdrop
S	#documentation	Documentation
S	#obtaining-help	Obtaining Help
P	install/install.html	Installing Eggdrop
S	#quick-startup	Quick Startup
S	#cygwin-requirements-windows	Cygwin Requirements (Windows)
S	#modules	Modules
P	install/upgrading.html	Upgrading Eggdrop
S	#how-to-upgrade	How to Upgrade
S	#must-read-changes-for-eggdrop-v1-10	Must-read changes for Eggdrop v1.10
G	Using Eggdrop
P	using/features.html	Eggdrop Features
P	using/core.html	Eggdrop Core Settings
S	#executable-path	Executable Path
S	#basic-settings	Basic Settings
S	#log-files	Log Files
S	#console-settings	Console Settings
S	#file-and-directory-settings	File and Directory Settings
S	#botnet-dcc-telnet-settings	Botnet/Dcc/Telnet Settings
S	#advanced-settings	Advanced Settings
S	#ssl-settings	SSL Settings
S	#modules	Modules
S	#scripts	Scripts
P	using/partyline.html	The Party Line
P	using/autoscripts.html	Eggdrop Autoscripts
S	#autoscripts-usage	Autoscripts usage
S	#autoscripts-file-structure	Autoscripts File Structure
S	#development-hints	Development hints
S	#tcl-commands	Tcl Commands
P	using/users.html	Users and Flags
P	using/bans.html	Bans, Invites, and Exempts
P	using/botnet.html	Botnet Sharing and Linking
S	#what-is-a-botnet	What is a botnet?
S	#terms	Terms
S	#example-bottrees	Example bottrees
S	#bot-flags	Bot Flags
S	#adding-and-linking-bots	Adding and linking bots
S	#using-botflags	Using botflags
S	#making-bots-share-user-records	Making bots share user records
S	#using-certificates-to-authenticate-eggdrops	Using certificates to authenticate Eggdrops
P	using/ipv6.html	IPv6 support
S	#about	About
S	#installation	Installation
S	#usage	Usage
S	#ctcp-chat-chat4-chat6	CTCP CHAT/CHAT4/CHAT6
S	#settings	Settings
P	using/tls.html	TLS support
S	#about	About
S	#installation	Installation
S	#usage	Usage
S	#keys-certificates-and-authentication	Keys, certificates and authentication
S	#ssl-tls-settings	SSL/TLS Settings
P	using/ircv3.html	IRCv3 support
S	#about	About
S	#usage	Usage
S	#supported-cap-capabilities	Supported CAP capabilities
S	#errata	Errata
P	using/accounts.html	Account tracking in Eggdrop
S	#required-server-capabilities	Required Server Capabilities
S	#enabling-eggdrop-account-tracking	Enabling Eggdrop Account Tracking
S	#checking-account-tracking-status	Checking Account-tracking Status
S	#determining-if-a-server-supports-account-capabilities	Determining if a Server Supports Account Capabilities
S	#best-effort-account-tracking	Best-Effort Account Tracking
S	#using-accounts-with-tcl-scripts	Using Accounts with Tcl Scripts
P	using/pbkdf2info.html	Encryption/Hashing
S	#background	Background
S	#usage	Usage
S	#tcl-interface	Tcl Interface
P	using/python.html	Using the Python Module
S	#system-requirements	System Requirements
S	#loading-python	Loading Python
S	#reloading-python-scripts	Reloading Python Scripts
S	#multithreading-and-async	Multithreading and async
S	#eggdrop-python-commands	Eggdrop Python Commands
S	#writing-an-eggdrop-python-script	Writing an Eggdrop Python script
P	using/twitchinfo.html	Twitch
S	#disclaimer	Disclaimer
S	#registering-with-twitch	Registering with Twitch
S	#editing-the-config-file	Editing the config file
S	#twitch-web-ui-functions	Twitch web UI functions
S	#twitch-irc-limitations	Twitch IRC limitations
P	using/tricks.html	Advanced Tips
S	#renaming-commands	Renaming commands
S	#keeping-logs	Keeping Logs
S	#self-logging	Self-logging
S	#modifying-default-strings	Modifying Default Strings
S	#modularizing-your-config-file	Modularizing Your Config File
S	#variables-in-your-config	Variables in Your Config
P	using/text-sub.html	Textfile Substitutions
P	using/tcl-commands.html	Eggdrop Tcl Commands
S	#output-commands	Output Commands
S	#user-record-manipulation-commands	User Record Manipulation Commands
S	#channel-commands	Channel Commands
S	#dcc-commands	DCC Commands
S	#notes-module	Notes Module
S	#assoc-module	Assoc Module
S	#compress-module	Compress Module
S	#filesys-module	Filesys Module
S	#pbkdf2-module	PBKDF2 Module
S	#miscellaneous-commands	Miscellaneous Commands
S	#global-variables	Global Variables
S	#binds	Binds
S	#control-procedures	Control Procedures
S	#tcp-connections	TCP Connections
S	#match-characters	Match Characters
P	using/twitch-tcl-commands.html	Eggdrop Twitch Tcl Commands
S	#commands	Commands
S	#binds	Binds
P	using/patch.html	Patching Eggdrop
S	#submitting-a-patch-via-github	Submitting a patch via GitHub
G	Tutorials
P	tutorials/setup.html	Setting Up Eggdrop
S	#prerequisites	Prerequisites
S	#the-super-short-version	The super-short version
S	#getting-the-source	Getting the source
S	#installation	Installation
S	#configuration	Configuration
S	#starting-the-eggdrop	Starting the Eggdrop
P	tutorials/firststeps.html	Common First Steps
S	#log-on-to-the-partyline	Log on to the partyline
S	#id1	Common first steps
S	#automatically-restarting-an-eggdrop	Automatically restarting an Eggdrop
S	#authenticating-with-nickserv	Authenticating with NickServ
S	#setting-up-sasl-authentication	Setting up SASL authentication
P	tutorials/tlssetup.html	Enabling TLS Security on Eggdrop
S	#pre-requisites	Pre-requisites
S	#connecting-to-a-tls-enabled-irc-server	Connecting to a TLS-enabled IRC server
S	#protecting-botnet-communications	Protecting Botnet Communications
S	#additional-information	Additional Information
P	tutorials/userfilesharing.html	Sharing Userfiles
S	#how-to-share-userfiles-the-super-short-version	How to share userfiles- the super-short version
S	#explaining-the-linking-sharing-process	Explaining the Linking/Sharing Process
P	tutorials/firstscript.html	Writing an Eggdrop Tcl Script
P	tutorials/module.html	Writing a Basic Eggdrop Module
S	#module-header	Module Header
S	#required-code	Required Code
S	#adding-a-partyline-command	Adding a Partyline Command
S	#adding-a-tcl-command	Adding a Tcl Command
S	#adding-a-tcl-bind	Adding a Tcl Bind
G	Eggdrop Modules
P	modules/index.html	Eggdrop Module Information
S	#what-are-modules	What are modules?
S	#how-to-install-a-module	How to install a module
S	#can-i-compile-eggdrop-without-dynamic-modules-static-compile	Can I compile Eggdrop without dynamic modules? (Static compile)
P	modules/included.html	Modules included with Eggdrop
S	modules/mod/assoc.html	Assoc Module
S	modules/mod/blowfish.html	Blowfish Module
S	modules/mod/channels.html	Channels Module
S	modules/mod/compress.html	Compress Module
S	modules/mod/console.html	Console Module
S	modules/mod/ctcp.html	CTCP Module
S	modules/mod/dns.html	DNS Module
S	modules/mod/filesys.html	Filesys Module
S	modules/mod/ident.html	Ident Module
S	modules/mod/irc.html	IRC Module
S	modules/mod/notes.html	Notes Module
S	modules/mod/pbkdf2.html	PBKDF2 Module
S	modules/mod/python.html	Python Module
S	modules/mod/seen.html	Seen Module
S	modules/mod/server.html	Server Module
S	modules/mod/share.html	Share Module
S	modules/mod/transfer.html	Transfer Module
S	modules/mod/twitch.html	Twitch Module
S	modules/mod/woobie.html	Woobie Module
S	modules/mod/uptime.html	Uptime Module
P	modules/writing.html	How to Write an Eggdrop Module
S	#module-requirements	Module requirements
S	#what-to-do-with-a-module	What to do with a module?
P	modules/internals.html	Eggdrop Bind Internals
S	#general-workflow-to-create-a-new-bind	General Workflow To Create a New Bind
S	#adding-a-new-bind-type-to-the-bind-table	Adding a New Bind Type to the Bind Table
S	#adding-bind-functionality	Adding Bind Functionality
S	#using-the-bind-in-tcl	Using the Bind in Tcl
S	#triggering-any-bind	Triggering any Bind
S	#c-binding	C Binding
S	#c-handler	C Handler
S	#summary	Summary
G	About Eggdrop
P	about/about.html	About Eggdrop
P	about/legal.html	Boring legal stuff
END_TOC

my @groups;
my $current-group;
my $current-page;

for $toc-data.lines -> $line {
    next unless $line.chars;
    my @fields = $line.split("\t", 3);

    if @fields[0] eq 'G' {
        $current-group = TOCGroup.new(:title(@fields[1]));
        @groups.push($current-group);
        $current-page = Nil;
    }
    elsif @fields[0] eq 'P' {
        $current-page = TOCPage.new(
            :url(@fields[1]),
            :title(@fields[2])
        );
        $current-group.add-page($current-page);
    }
    elsif @fields[0] eq 'S' {
        $current-page.add-sub(@fields[1], @fields[2]);
    }
}

my @head = (
    el('meta', { charset => 'utf-8' }),
    el('meta', { name => 'viewport', content => 'width=device-width, initial-scale=1.0' }),
    el('meta', { name => 'viewport', content => 'width=device-width, initial-scale=1' }),
    el('title', {}, 'Eggdrop, an open source IRC bot — Eggdrop 1.10.1 documentation'),
    el('link', { rel => 'stylesheet', type => 'text/css', href => '_static/pygments.css?v=03e43079' }),
    el('link', { rel => 'stylesheet', type => 'text/css', href => '_static/eggdrop.css?v=ab48a1b6' }),
    el('script', { src => '_static/documentation_options.js?v=290de6c6' }),
    el('script', { src => '_static/doctools.js?v=9bcbadda' }),
    el('script', { src => '_static/sphinx_highlight.js?v=dc90522c' }),
    el('link', { rel => 'search', title => 'Search', href => 'search.html' }),
    el('link', { rel => 'next', title => 'README', href => 'install/readme.html' })
);

my @sidebar;
for @groups -> $group {
    @sidebar.push(
        el('h3', {}, 'Table of Contents'),
        el('p', { class => 'caption', role => 'heading' },
            el('span', { class => 'caption-text' }, $group.title)
        )
    );
    my @links;
    for $group.pages -> $page {
        @links.push(
            el('li', { class => 'toctree-l1' },
                el('a', {
                    class => 'reference internal',
                    href => $page.url
                }, $page.title)
            )
        );
    }
    @sidebar.push(el('ul', {}, @links));
}

@sidebar.push(
    el('div', { role => 'search' },
        el('h3', { style => 'margin-top: 1.5em;' }, 'Search'),
        el('form', { class => 'search', action => 'search.html', method => 'get' },
            el('input', { type => 'text', name => 'q' }),
            el('input', { type => 'submit', value => 'Go' })
        )
    )
);

my @compound-toc;
for @groups -> $group {
    my @pages;
    for $group.pages -> $page {
        my @page-children = el('a', {
            class => 'reference internal',
            href => $page.url
        }, $page.title);

        if $page.subs {
            my @sub-links;
            for $page.subs -> $sub {
                my $href = $sub[0].starts-with('#')
                    ?? $page.url ~ $sub[0]
                    !! $sub[0];
                @sub-links.push(
                    el('li', { class => 'toctree-l2' },
                        el('a', {
                            class => 'reference internal',
                            href => $href
                        }, $sub[1])
                    )
                );
            }
            @page-children.push(el('ul', {}, @sub-links));
        }

        @pages.push(
            el('li', { class => 'toctree-l1' }, @page-children)
        );
    }

    @compound-toc.push(
        el('div', { class => 'toctree-wrapper compound' },
            el('p', { class => 'caption', role => 'heading' },
                el('span', { class => 'caption-text' }, $group.title)
            ),
            el('ul', {}, @pages)
        )
    );
}

my @feature-list = (
    el('li', {}, el('p', {}, el('a', { class => 'reference external', href => 'using/users.html' }, 'Channel Management'))),
    el('li', {}, el('p', {}, 'Running Tcl Scripts')),
    el('li', {}, el('p', {}, el('a', { class => 'reference external', href => 'using/ircv3.html' }, 'Integration of the most current IRCv3 capabilities'))),
    el('li', {}, el('p', {}, el('a', { class => 'reference external', href => 'using/botnet.html' }, 'The ability to link multiple Eggdrops together and share userfiles'))),
    el('li', {}, el('p', {}, el('a', { class => 'reference external', href => 'using/tls.html' }, 'TLS Support'))),
    el('li', {}, el('p', {}, el('a', { class => 'reference external', href => 'using/ipv6.html' }, 'IPv6 Support'))),
    el('li', {}, el('p', {}, el('a', { class => 'reference external', href => 'using/twitchinfo.html' }, 'Twitch Support'))),
    el('li', {}, el('p', {}, '… and much much more!'))
);

my @article = (
    el('section', { id => 'eggdrop-an-open-source-irc-bot' },
        el('h1', {},
            'Eggdrop, an open source IRC bot',
            el('a', {
                class => 'headerlink',
                href => '#eggdrop-an-open-source-irc-bot',
                title => 'Link to this heading'
            }, '¶')
        ),
        el('p', {},
            'Eggdrop is a free, open source software program built to assist in managing an IRC channel. It is the world’s oldest actively-maintained IRC bot and was designed to be easily used and expanded on via it’s ability to run Tcl scripts. Eggdrop can join IRC channels and perorm automated tasks such as protecting the channel from abuse, assisting users obtain their op/voice status, provide information and greetings, host games, etc.'
        ),
        el('section', { id => 'some-things-you-can-do-with-eggdrop' },
            el('h2', {},
                'Some things you can do with Eggdrop',
                el('a', {
                    class => 'headerlink',
                    href => '#some-things-you-can-do-with-eggdrop',
                    title => 'Link to this heading'
                }, '¶')
            ),
            el('p', {}, 'Eggdrop has a large number of features, such as:'),
            el('ul', { class => 'simple' }, @feature-list)
        ),
        el('section', { id => 'how-to-get-eggdrop' },
            el('h2', {},
                'How to get Eggdrop',
                el('a', {
                    class => 'headerlink',
                    href => '#how-to-get-eggdrop',
                    title => 'Link to this heading'
                }, '¶')
            ),
            el('p', {},
                'The Eggdrop project source code is hosted at ',
                el('a', { class => 'reference external', href => 'https://github.com/eggheads/eggdrop' }, 'https://github.com/eggheads/eggdrop'),
                '. You can clone it via git, or alternatively a copy of the current stable snapshot is located at ',
                el('a', { class => 'reference external', href => 'https://geteggdrop.com' }, 'https://geteggdrop.com'),
                '. Additional information can be found on the official Eggdrop webpage at ',
                el('a', { class => 'reference external', href => 'https://www.eggheads.org' }, 'https://www.eggheads.org'),
                '. For more information, see ',
                el('a', { class => 'reference external', href => 'install/install.html' }, 'Installing Eggdrop')
            )
        ),
        el('section', { id => 'how-to-install-eggdrop' },
            el('h2', {},
                'How to install Eggdrop',
                el('a', {
                    class => 'headerlink',
                    href => '#how-to-install-eggdrop',
                    title => 'Link to this heading'
                }, '¶')
            ),
            el('section', { id => 'installation-pre-requisites' },
                el('h3', {},
                    'Installation Pre-requisites',
                    el('a', {
                        class => 'headerlink',
                        href => '#installation-pre-requisites',
                        title => 'Link to this heading'
                    }, '¶')
                ),
                el('p', {}, 'Eggdrop requires Tcl (and its development header files) to be present on the system it is compiled on. It is also strongly encouraged to install openssl (and its development header files) to enable TLS-protected network communication.')
            ),
            el('section', { id => 'installation' },
                el('h3', {},
                    'Installation',
                    el('a', {
                        class => 'headerlink',
                        href => '#installation',
                        title => 'Link to this heading'
                    }, '¶')
                ),
                el('p', {}, 'A guide to quickly installing Eggdrop can be found here.')
            )
        ),
        el('section', { id => 'where-to-find-more-help' },
            el('h2', {},
                'Where to find more help',
                el('a', {
                    class => 'headerlink',
                    href => '#where-to-find-more-help',
                    title => 'Link to this heading'
                }, '¶')
            ),
            el('p', {}, 'The Eggheads development team can be found lurking on #eggdrop on the Libera network (irc.libera.chat).'),
            @compound-toc
        )
    )
);

my $root = el('html', { lang => 'en', 'data-content_root' => './' },
    el('head', {}, @head),
    el('body', {},
        el('div', { class => 'header-wrapper', role => 'banner' },
            el('div', { class => 'header' },
                el('div', { class => 'headertitle' },
                    el('a', { href => '#' }, 'Eggdrop 1.10.1 documentation')
                ),
                el('div', { class => 'rel', role => 'navigation', 'aria-label' => 'related navigation' },
                    el('a', { href => 'install/readme.html', title => 'README', accesskey => 'N' }, 'next')
                )
            )
        ),
        el('div', { class => 'content-wrapper' },
            el('div', { class => 'content' },
                el('div', { class => 'sidebar' }, @sidebar),
                el('div', { class => 'document' },
                    el('div', { class => 'documentwrapper' },
                        el('div', { class => 'bodywrapper' },
                            el('div', { class => 'body', role => 'main' },
                                @article,
                                el('div', { class => 'clearer' })
                            )
                        )
                    )
                ),
                el('div', { class => 'clearer' })
            )
        ),
        el('div', { class => 'footer-wrapper' },
            el('div', { class => 'footer' },
                el('div', { class => 'left' },
                    el('div', { role => 'navigation', 'aria-label' => 'related navigaton' },
                        el('a', { href => 'install/readme.html', title => 'README' }, 'next')
                    ),
                    el('div', { role => 'note', 'aria-label' => 'source link' })
                ),
                el('div', { class => 'right' },
                    el('div', { class => 'footer', role => 'contentinfo' },
                        '© Copyright 2025, Eggheads. Last updated on Aug 15, 2025. Created using ',
                        el('a', { href => 'https://www.sphinx-doc.org/' }, 'Sphinx'),
                        ' 8.2.3.'
                    )
                ),
                el('div', { class => 'clearer' })
            )
        )
    )
);

my $output = '<!DOCTYPE html>' ~ render($root) ~ "\n";
my $path = @*ARGS[0] // 'index.html';
spurt $path, $output;
