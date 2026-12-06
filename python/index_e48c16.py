#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "f3b09f87f5d365a47a89336766a5141a1fdbdc0a6f46f55ab3617028d49bf016", "source_sha256": "e48c1623d8fdce193daf72caa7d76d4da5acf28c8842186c21c07f8cfddb5613", "target_language": "python"}
# index.html — portiert nach python
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""
Generate the index.html file for the Eggdrop documentation.
This script creates the HTML structure programmatically and writes it to a file.
"""

import sys
from pathlib import Path


def generate_html(output_path: str) -> None:
    """
    Generate the HTML content for the Eggdrop documentation index page
    and write it to the specified output path.
    """
    # Define the document structure using nested lists for TOC entries
    # Each entry is a tuple: (title, href, children)
    # children is a list of similar tuples or None
    toc_entries = [
        ("Installing Eggdrop", None, [
            ("README", "install/readme.html", [
                ("Notice", "install/readme.html#notice", None),
                ("What is Eggdrop?", "install/readme.html#what-is-eggdrop", None),
                ("How to Get Eggdrop", "install/readme.html#how-to-get-eggdrop", None),
                ("System Pre-Requisites", "install/readme.html#system-pre-requisites", None),
                ("Minimum Requirements", "install/readme.html#minimum-requirements", None),
                ("Quick Startup", "install/readme.html#quick-startup", None),
                ("Upgrading", "install/readme.html#upgrading", None),
                ("Command Line", "install/readme.html#command-line", None),
                ("Auto-starting Eggdrop", "install/readme.html#auto-starting-eggdrop", None),
                ("Documentation", "install/readme.html#documentation", None),
                ("Obtaining Help", "install/readme.html#obtaining-help", None),
            ]),
            ("Installing Eggdrop", "install/install.html", [
                ("Quick Startup", "install/install.html#quick-startup", None),
                ("Cygwin Requirements (Windows)", "install/install.html#cygwin-requirements-windows", None),
                ("Modules", "install/install.html#modules", None),
            ]),
            ("Upgrading Eggdrop", "install/upgrading.html", [
                ("How to Upgrade", "install/upgrading.html#how-to-upgrade", None),
                ("Must-read changes for Eggdrop v1.10", "install/upgrading.html#must-read-changes-for-eggdrop-v1-10", None),
            ]),
        ]),
        ("Using Eggdrop", None, [
            ("Eggdrop Features", "using/features.html", None),
            ("Eggdrop Core Settings", "using/core.html", [
                ("Executable Path", "using/core.html#executable-path", None),
                ("Basic Settings", "using/core.html#basic-settings", None),
                ("Log Files", "using/core.html#log-files", None),
                ("Console Settings", "using/core.html#console-settings", None),
                ("File and Directory Settings", "using/core.html#file-and-directory-settings", None),
                ("Botnet/Dcc/Telnet Settings", "using/core.html#botnet-dcc-telnet-settings", None),
                ("Advanced Settings", "using/core.html#advanced-settings", None),
                ("SSL Settings", "using/core.html#ssl-settings", None),
                ("Modules", "using/core.html#modules", None),
                ("Scripts", "using/core.html#scripts", None),
            ]),
            ("The Party Line", "using/partyline.html", None),
            ("Eggdrop Autoscripts", "using/autoscripts.html", [
                ("Autoscripts usage", "using/autoscripts.html#autoscripts-usage", None),
                ("Autoscripts File Structure", "using/autoscripts.html#autoscripts-file-structure", None),
                ("Development hints", "using/autoscripts.html#development-hints", None),
                ("Tcl Commands", "using/autoscripts.html#tcl-commands", None),
            ]),
            ("Users and Flags", "using/users.html", None),
            ("Bans, Invites, and Exempts", "using/bans.html", None),
            ("Botnet Sharing and Linking", "using/botnet.html", [
                ("What is a botnet?", "using/botnet.html#what-is-a-botnet", None),
                ("Terms", "using/botnet.html#terms", None),
                ("Example bottrees", "using/botnet.html#example-bottrees", None),
                ("Bot Flags", "using/botnet.html#bot-flags", None),
                ("Adding and linking bots", "using/botnet.html#adding-and-linking-bots", None),
                ("Using botflags", "using/botnet.html#using-botflags", None),
                ("Making bots share user records", "using/botnet.html#making-bots-share-user-records", None),
                ("Using certificates to authenticate Eggdrops", "using/botnet.html#using-certificates-to-authenticate-eggdrops", None),
            ]),
            ("IPv6 support", "using/ipv6.html", [
                ("About", "using/ipv6.html#about", None),
                ("Installation", "using/ipv6.html#installation", None),
                ("Usage", "using/ipv6.html#usage", None),
                ("CTCP CHAT/CHAT4/CHAT6", "using/ipv6.html#ctcp-chat-chat4-chat6", None),
                ("Settings", "using/ipv6.html#settings", None),
            ]),
            ("TLS support", "using/tls.html", [
                ("About", "using/tls.html#about", None),
                ("Installation", "using/tls.html#installation", None),
                ("Usage", "using/tls.html#usage", None),
                ("Keys, certificates and authentication", "using/tls.html#keys-certificates-and-authentication", None),
                ("SSL/TLS Settings", "using/tls.html#ssl-tls-settings", None),
            ]),
            ("IRCv3 support", "using/ircv3.html", [
                ("About", "using/ircv3.html#about", None),
                ("Usage", "using/ircv3.html#usage", None),
                ("Supported CAP capabilities", "using/ircv3.html#supported-cap-capabilities", None),
                ("Errata", "using/ircv3.html#errata", None),
            ]),
            ("Account tracking in Eggdrop", "using/accounts.html", [
                ("Required Server Capabilities", "using/accounts.html#required-server-capabilities", None),
                ("Enabling Eggdrop Account Tracking", "using/accounts.html#enabling-eggdrop-account-tracking", None),
                ("Checking Account-tracking Status", "using/accounts.html#checking-account-tracking-status", None),
                ("Determining if a Server Supports Account Capabilities", "using/accounts.html#determining-if-a-server-supports-account-capabilities", None),
                ("Best-Effort Account Tracking", "using/accounts.html#best-effort-account-tracking", None),
                ("Using Accounts with Tcl Scripts", "using/accounts.html#using-accounts-with-tcl-scripts", None),
            ]),
            ("Encryption/Hashing", "using/pbkdf2info.html", [
                ("Background", "using/pbkdf2info.html#background", None),
                ("Usage", "using/pbkdf2info.html#usage", None),
                ("Tcl Interface", "using/pbkdf2info.html#tcl-interface", None),
            ]),
            ("Using the Python Module", "using/python.html", [
                ("System Requirements", "using/python.html#system-requirements", None),
                ("Loading Python", "using/python.html#loading-python", None),
                ("Reloading Python Scripts", "using/python.html#reloading-python-scripts", None),
                ("Multithreading and async", "using/python.html#multithreading-and-async", None),
                ("Eggdrop Python Commands", "using/python.html#eggdrop-python-commands", None),
                ("Writing an Eggdrop Python script", "using/python.html#writing-an-eggdrop-python-script", None),
            ]),
            ("Twitch", "using/twitchinfo.html", [
                ("Disclaimer", "using/twitchinfo.html#disclaimer", None),
                ("Registering with Twitch", "using/twitchinfo.html#registering-with-twitch", None),
                ("Editing the config file", "using/twitchinfo.html#editing-the-config-file", None),
                ("Twitch web UI functions", "using/twitchinfo.html#twitch-web-ui-functions", None),
                ("Twitch IRC limitations", "using/twitchinfo.html#twitch-irc-limitations", None),
            ]),
            ("Advanced Tips", "using/tricks.html", [
                ("Renaming commands", "using/tricks.html#renaming-commands", None),
                ("Keeping Logs", "using/tricks.html#keeping-logs", None),
                ("Self-logging", "using/tricks.html#self-logging", None),
                ("Modifying Default Strings", "using/tricks.html#modifying-default-strings", None),
                ("Modularizing Your Config File", "using/tricks.html#modularizing-your-config-file", None),
                ("Variables in Your Config", "using/tricks.html#variables-in-your-config", None),
            ]),
            ("Textfile Substitutions", "using/text-sub.html", None),
            ("Eggdrop Tcl Commands", "using/tcl-commands.html", [
                ("Output Commands", "using/tcl-commands.html#output-commands", None),
                ("User Record Manipulation Commands", "using/tcl-commands.html#user-record-manipulation-commands", None),
                ("Channel Commands", "using/tcl-commands.html#channel-commands", None),
                ("DCC Commands", "using/tcl-commands.html#dcc-commands", None),
                ("Notes Module", "using/tcl-commands.html#notes-module", None),
                ("Assoc Module", "using/tcl-commands.html#assoc-module", None),
                ("Compress Module", "using/tcl-commands.html#compress-module", None),
                ("Filesys Module", "using/tcl-commands.html#filesys-module", None),
                ("PBKDF2 Module", "using/tcl-commands.html#pbkdf2-module", None),
                ("Miscellaneous Commands", "using/tcl-commands.html#miscellaneous-commands", None),
                ("Global Variables", "using/tcl-commands.html#global-variables", None),
                ("Binds", "using/tcl-commands.html#binds", None),
                ("Control Procedures", "using/tcl-commands.html#control-procedures", None),
                ("TCP Connections", "using/tcl-commands.html#tcp-connections", None),
                ("Match Characters", "using/tcl-commands.html#match-characters", None),
            ]),
            ("Eggdrop Twitch Tcl Commands", "using/twitch-tcl-commands.html", [
                ("Commands", "using/twitch-tcl-commands.html#commands", None),
                ("Binds", "using/twitch-tcl-commands.html#binds", None),
            ]),
            ("Patching Eggdrop", "using/patch.html", [
                ("Submitting a patch via GitHub", "using/patch.html#submitting-a-patch-via-github", None),
            ]),
        ]),
        ("Tutorials", None, [
            ("Setting Up Eggdrop", "tutorials/setup.html", [
                ("Prerequisites", "tutorials/setup.html#prerequisites", None),
                ("The super-short version", "tutorials/setup.html#the-super-short-version", None),
                ("Getting the source", "tutorials/setup.html#getting-the-source", None),
                ("Installation", "tutorials/setup.html#installation", None),
                ("Configuration", "tutorials/setup.html#configuration", None),
                ("Starting the Eggdrop", "tutorials/setup.html#starting-the-eggdrop", None),
            ]),
            ("Common First Steps", "tutorials/firststeps.html", [
                ("Log on to the partyline", "tutorials/firststeps.html#log-on-to-the-partyline", None),
                ("Common first steps", "tutorials/firststeps.html#id1", None),
                ("Automatically restarting an Eggdrop", "tutorials/firststeps.html#automatically-restarting-an-eggdrop", None),
                ("Authenticating with NickServ", "tutorials/firststeps.html#authenticating-with-nickserv", None),
                ("Setting up SASL authentication", "tutorials/firststeps.html#setting-up-sasl-authentication", None),
            ]),
            ("Enabling TLS Security on Eggdrop", "tutorials/tlssetup.html", [
                ("Pre-requisites", "tutorials/tlssetup.html#pre-requisites", None),
                ("Connecting to a TLS-enabled IRC server", "tutorials/tlssetup.html#connecting-to-a-tls-enabled-irc-server", None),
                ("Protecting Botnet Communications", "tutorials/tlssetup.html#protecting-botnet-communications", None),
                ("Additional Information", "tutorials/tlssetup.html#additional-information", None),
            ]),
            ("Sharing Userfiles", "tutorials/userfilesharing.html", [
                ("How to share userfiles- the super-short version", "tutorials/userfilesharing.html#how-to-share-userfiles-the-super-short-version", None),
                ("Explaining the Linking/Sharing Process", "tutorials/userfilesharing.html#explaining-the-linking-sharing-process", None),
            ]),
            ("Writing an Eggdrop Tcl Script", "tutorials/firstscript.html", None),
            ("Writing a Basic Eggdrop Module", "tutorials/module.html", [
                ("Module Header", "tutorials/module.html#module-header", None),
                ("Required Code", "tutorials/module.html#required-code", None),
                ("Adding a Partyline Command", "tutorials/module.html#adding-a-partyline-command", None),
                ("Adding a Tcl Command", "tutorials/module.html#adding-a-tcl-command", None),
                ("Adding a Tcl Bind", "tutorials/module.html#adding-a-tcl-bind", None),
            ]),
        ]),
        ("Eggdrop Modules", None, [
            ("Eggdrop Module Information", "modules/index.html", [
                ("What are modules?", "modules/index.html#what-are-modules", None),
                ("How to install a module", "modules/index.html#how-to-install-a-module", None),
                ("Can I compile Eggdrop without dynamic modules? (Static compile)", "modules/index.html#can-i-compile-eggdrop-without-dynamic-modules-static-compile", None),
            ]),
            ("Modules included with Eggdrop", "modules/included.html", [
                ("Assoc Module", "modules/mod/assoc.html", None),
                ("Blowfish Module", "modules/mod/blowfish.html", None),
                ("Channels Module", "modules/mod/channels.html", None),
                ("Compress Module", "modules/mod/compress.html", None),
                ("Console Module", "modules/mod/console.html", None),
                ("CTCP Module", "modules/mod/ctcp.html", None),
                ("DNS Module", "modules/mod/dns.html", None),
                ("Filesys Module", "modules/mod/filesys.html", None),
                ("Ident Module", "modules/mod/ident.html", None),
                ("IRC Module", "modules/mod/irc.html", None),
                ("Notes Module", "modules/mod/notes.html", None),
                ("PBKDF2 Module", "modules/mod/pbkdf2.html", None),
                ("Python Module", "modules/mod/python.html", None),
                ("Seen Module", "modules/mod/seen.html", None),
                ("Server Module", "modules/mod/server.html", None),
                ("Share Module", "modules/mod/share.html", None),
                ("Transfer Module", "modules/mod/transfer.html", None),
                ("Twitch Module", "modules/mod/twitch.html", None),
                ("Woobie Module", "modules/mod/woobie.html", None),
                ("Uptime Module", "modules/mod/uptime.html", None),
            ]),
            ("How to Write an Eggdrop Module", "modules/writing.html", [
                ("Module requirements", "modules/writing.html#module-requirements", None),
                ("What to do with a module?", "modules/writing.html#what-to-do-with-a-module", None),
            ]),
            ("Eggdrop Bind Internals", "modules/internals.html", [
                ("General Workflow To Create a New Bind", "modules/internals.html#general-workflow-to-create-a-new-bind", None),
                ("Adding a New Bind Type to the Bind Table", "modules/internals.html#adding-a-new-bind-type-to-the-bind-table", None),
                ("Adding Bind Functionality", "modules/internals.html#adding-bind-functionality", None),
                ("Using the Bind in Tcl", "modules/internals.html#using-the-bind-in-tcl", None),
                ("Triggering any Bind", "modules/internals.html#triggering-any-bind", None),
                ("C Binding", "modules/internals.html#c-binding", None),
                ("C Handler", "modules/internals.html#c-handler", None),
                ("Summary", "modules/internals.html#summary", None),
            ]),
        ]),
        ("About Eggdrop", None, [
            ("About Eggdrop", "about/about.html", None),
            ("Boring legal stuff", "about/legal.html", None),
        ]),
    ]

    # Helper function to generate nested list HTML for TOC
    def generate_toc_html(entries, level=0):
        html_parts = []
        for title, href, children in entries:
            # Determine if this is a caption or a link
            if level == 0 and href is None:
                # This is a caption
                html_parts.append(f'<p class="caption" role="heading"><span class="caption-text">{title}</span></p>')
                if children:
                    html_parts.append('<ul>')
                    html_parts.extend(generate_toc_html(children, level + 1))
                    html_parts.append('</ul>')
            else:
                # This is a link
                li_class = 'toctree-l1' if level == 0 else f'toctree-l{level + 1}'
                ref_class = 'reference internal' if href else ''
                href_attr = f' href="{href}"' if href else ''
                html_parts.append(f'<li class="{li_class}"><a class="{ref_class}"{href_attr}>{title}</a>')
                if children:
                    html_parts.append('<ul>')
                    html_parts.extend(generate_toc_html(children, level + 1))
                    html_parts.append('</ul>')
                html_parts.append('</li>')
        return html_parts

    # Generate the full HTML document
    html_parts = [
        '<!DOCTYPE html>',
        '<html lang="en" data-content_root="./">',
        '<head>',
        '  <meta charset="utf-8" />',
        '  <meta name="viewport" content="width=device-width, initial-scale=1.0" />',
        '  <meta name="viewport" content="width=device-width, initial-scale=1" />',
        '  <title>Eggdrop, an open source IRC bot &#8212; Eggdrop 1.10.1 documentation</title>',
        '  <link rel="stylesheet" type="text/css" href="_static/pygments.css?v=03e43079" />',
        '  <link rel="stylesheet" type="text/css" href="_static/eggdrop.css?v=ab48a1b6" />',
        '  <script src="_static/documentation_options.js?v=290de6c6"></script>',
        '  <script src="_static/doctools.js?v=9bcbadda"></script>',
        '  <script src="_static/sphinx_highlight.js?v=dc90522c"></script>',
        '  <link rel="search" title="Search" href="search.html" />',
        '  <link rel="next" title="README" href="install/readme.html" />',
        '</head>',
        '<body>',
        '  <div class="header-wrapper" role="banner">',
        '    <div class="header">',
        '      <div class="headertitle"><a href="#">Eggdrop 1.10.1 documentation</a></div>',
        '      <div class="rel" role="navigation" aria-label="related navigation">',
        '        <a href="install/readme.html" title="README" accesskey="N">next</a>',
        '      </div>',
        '    </div>',
        '  </div>',
        '  <div class="content-wrapper">',
        '    <div class="content">',
        '      <div class="sidebar">',
        '        <h3>Table of Contents</h3>',
    ]

    # Add TOC entries
    html_parts.extend(generate_toc_html(toc_entries))

    # Add search form
    html_parts.extend([
        '        <div role="search">',
        '          <h3 style="margin-top: 1.5em;">Search</h3>',
        '          <form class="search" action="search.html" method="get">',
        '            <input type="text" name="q" />',
        '            <input type="submit" value="Go" />',
        '          </form>',
        '        </div>',
        '      </div>',
        '      <div class="document">',
        '        <div class="documentwrapper">',
        '          <div class="bodywrapper">',
        '            <div class="body" role="main">',
        '              <section id="eggdrop-an-open-source-irc-bot">',
        '                <h1>Eggdrop, an open source IRC bot<a class="headerlink" href="#eggdrop-an-open-source-irc-bot" title="Link to this heading">¶</a></h1>',
        '                <p>Eggdrop is a free, open source software program built to assist in managing an IRC channel. It is the world’s oldest actively-maintained IRC bot and was designed to be easily used and expanded on via it’s ability to run Tcl scripts. Eggdrop can join IRC channels and perorm automated tasks such as protecting the channel from abuse, assisting users obtain their op/voice status, provide information and greetings, host games, etc.</p>',
        '                <section id="some-things-you-can-do-with-eggdrop">',
        '                  <h2>Some things you can do with Eggdrop<a class="headerlink" href="#some-things-you-can-do-with-eggdrop" title="Link to this heading">¶</a></h2>',
        '                  <p>Eggdrop has a large number of features, such as:</p>',
        '                  <ul class="simple">',
        '                    <li><a class="reference external" href="using/users.html">Channel Management</a></li>',
        '                    <li>Running Tcl Scripts</li>',
        '                    <li><a class="reference external" href="using/ircv3.html">Integration of the most current IRCv3 capabilities</a></li>',
        '                    <li><a class="reference external" href="using/botnet.html">The ability to link multiple Eggdrops together and share userfiles</a></li>',
        '                    <li><a class="reference external" href="using/tls.html">TLS Support</a></li>',
        '                    <li><a class="reference external" href="using/ipv6.html">IPv6 Support</a></li>',
        '                    <li><a class="reference external" href="using/twitchinfo.html">Twitch Support</a></li>',
        '                    <li>… and much much more!</li>',
        '                  </ul>',
        '                </section>',
        '                <section id="how-to-get-eggdrop">',
        '                  <h2>How to get Eggdrop<a class="headerlink" href="#how-to-get-eggdrop" title="Link to this heading">¶</a></h2>',
        '                  <p>The Eggdrop project source code is hosted at <a class="reference external" href="https://github.com/eggheads/eggdrop">https://github.com/eggheads/eggdrop</a>. You can clone it via git, or alternatively a copy of the current stable snapshot is located at <a class="reference external" href="https://geteggdrop.com">https://geteggdrop.com</a>. Additional information can be found on the official Eggdrop webpage at <a class="reference external" href="https://www.eggheads.org">https://www.eggheads.org</a>. For more information, see <a class="reference external" href="install/install.html">Installing Eggdrop</a></p>',
        '                </section>',
        '                <section id="how-to-install-eggdrop">',
        '                  <h2>How to install Eggdrop<a class="headerlink" href="#how-to-install-eggdrop" title="Link to this heading">¶</a></h2>',
        '                  <section id="installation-pre-requisites">',
        '                    <h3>Installation Pre-requisites<a class="headerlink" href="#installation-pre-requisites" title="Link to this heading">¶</a></h3>',
        '                    <p>Eggdrop requires Tcl (and its development header files) to be present on the system it is compiled on. It is also strongly encouraged to install openssl (and its development header files) to enable TLS-protected network communication.</p>',
        '                  </section>',
        '                  <section id="installation">',
        '                    <h3>Installation<a class="headerlink" href="#installation" title="Link to this heading">¶</a></h3>',
        '                    <p>A guide to quickly installing Eggdrop can be found here.</p>',
        '                  </section>',
        '                </section>',
        '                <section id="where-to-find-more-help">',
        '                  <h2>Where to find more help<a class="headerlink" href="#where-to-find-more-help" title="Link to this heading">¶</a></h2>',
        '                  <p>The Eggheads development team can be found lurking on #eggdrop on the Libera network (irc.libera.chat).</p>',
    ])

    # Add TOC wrappers for each section
    def add_toc_wrappers(entries, caption):
        html_parts.append(f'<div class="toctree-wrapper compound">')
        html_parts.append(f'<p class="caption" role="heading"><span class="caption-text">{caption}</span></p>')
        html_parts.append('<ul>')
        for title, href, children in entries:
            if href:
                html_parts.append(f'<li class="toctree-l1"><a class="reference internal" href="{href}">{title}</a>')
                if children:
                    html_parts.append('<ul>')
                    for child_title, child_href, _ in children:
                        html_parts.append(f'<li class="toctree-l2"><a class="reference internal" href="{child_href}">{child_title}</a></li>')
                    html_parts.append('</ul>')
                html_parts.append('</li>')
        html_parts.append('</ul>')
        html_parts.append('</div>')

    # Add TOC wrappers for each main section
    add_toc_wrappers(toc_entries[0][2], "Installing Eggdrop")
    add_toc_wrappers(toc_entries[1][2], "Using Eggdrop")
    add_toc_wrappers(toc_entries[2][2], "Tutorials")
    add_toc_wrappers(toc_entries[3][2], "Eggdrop Modules")
    add_toc_wrappers(toc_entries[4][2], "About Eggdrop")

    # Close remaining HTML tags
    html_parts.extend([
        '                </section>',
        '              </section>',
        '            </div>',
        '          </div>',
        '        </div>',
        '        <div class="clearer"></div>',
        '      </div>',
        '    </div>',
        '    <div class="footer-wrapper">',
        '      <div class="footer">',
        '        <div class="left">',
        '          <div role="navigation" aria-label="related navigaton">',
        '            <a href="install/readme.html" title="README">next</a>',
        '          </div>',
        '          <div role="note" aria-label="source link"></div>',
        '        </div>',
        '        <div class="right">',
        '          <div class="footer" role="contentinfo">',
        '            &#169; Copyright 2025, Eggheads.',
        '            Last updated on Aug 15, 2025.',
        '            Created using <a href="https://www.sphinx-doc.org/">Sphinx</a> 8.2.3.',
        '          </div>',
        '        </div>',
        '        <div class="clearer"></div>',
        '      </div>',
        '    </div>',
        '  </body>',
        '</html>',
    ])

    # Write the HTML to the output file
    output_file = Path(output_path)
    output_file.parent.mkdir(parents=True, exist_ok=True)
    output_file.write_text('\n'.join(html_parts), encoding='utf-8')


def main():
    """Main function to handle command-line arguments and generate the HTML."""
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <output_file>", file=sys.stderr)
        sys.exit(1)
    
    output_path = sys.argv[1]
    generate_html(output_path)


if __name__ == "__main__":
    main()
