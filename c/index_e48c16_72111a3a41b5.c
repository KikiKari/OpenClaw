// abstraction-provenance: {"artifact_sha256": "9925d76c5dcfe88da9f35ab6d57d3e7d1ee267f3b95030f18dbd6d64fcc59627", "source_sha256": "e48c1623d8fdce193daf72caa7d76d4da5acf28c8842186c21c07f8cfddb5613", "target_language": "c"}
// index.html — portiert nach c
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/index.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Hilfsfunktion zum Schreiben von HTML-Text mit Escape-Sequenzen
static void write_escaped_text(FILE *fp, const char *text) {
    while (*text) {
        switch (*text) {
            case '&': fputs("&amp;", fp); break;
            case '<': fputs("&lt;", fp); break;
            case '>': fputs("&gt;", fp); break;
            case '"': fputs("&quot;", fp); break;
            case '\'': fputs("&#x27;", fp); break;
            case '/': fputs("&#x2F;", fp); break;
            default: fputc(*text, fp); break;
        }
        text++;
    }
}

// Hilfsfunktion zum Schreiben von Attributen
static void write_attr(FILE *fp, const char *name, const char *value) {
    fprintf(fp, " %s=\"", name);
    write_escaped_text(fp, value);
    fprintf(fp, "\"");
}

// Hilfsfunktion zum Schreiben eines Elements mit Inhalt
static void write_element_with_content(FILE *fp, const char *tag, const char *content, int escape) {
    fprintf(fp, "<%s>", tag);
    if (escape) {
        write_escaped_text(fp, content);
    } else {
        fputs(content, fp);
    }
    fprintf(fp, "</%s>", tag);
}

// Hilfsfunktion zum Schreiben eines leeren Elements
static void write_empty_element(FILE *fp, const char *tag, int self_closing) {
    fprintf(fp, "<%s", tag);
    if (self_closing) {
        fprintf(fp, " />");
    } else {
        fprintf(fp, ">");
    }
}

// Hilfsfunktion zum Schreiben eines Elements mit Attributen
static void write_element_with_attrs(FILE *fp, const char *tag, const char *attrs, const char *content, int escape) {
    fprintf(fp, "<%s%s", tag, attrs);
    if (content && *content) {
        fprintf(fp, ">");
        if (escape) {
            write_escaped_text(fp, content);
        } else {
            fputs(content, fp);
        }
        fprintf(fp, "</%s>", tag);
    } else {
        fprintf(fp, " />");
    }
}

// Hilfsfunktion zum Schreiben eines Elements mit Attributen und Inhalt
static void write_element_with_attrs_and_content(FILE *fp, const char *tag, const char *attrs, const char *content, int escape) {
    fprintf(fp, "<%s%s", tag, attrs);
    fprintf(fp, ">");
    if (escape) {
        write_escaped_text(fp, content);
    } else {
        fputs(content, fp);
    }
    fprintf(fp, "</%s>", tag);
}

// Hilfsfunktion zum Schreiben eines Links
static void write_link(FILE *fp, const char *href, const char *title, const char *content) {
    fprintf(fp, "<a");
    if (href && *href) {
        write_attr(fp, "href", href);
    }
    if (title && *title) {
        write_attr(fp, "title", title);
    }
    fprintf(fp, ">");
    write_escaped_text(fp, content);
    fprintf(fp, "</a>");
}

// Hilfsfunktion zum Schreiben eines Formulars
static void write_search_form(FILE *fp) {
    fprintf(fp, "<form class=\"search\" action=\"search.html\" method=\"get\">\n");
    fprintf(fp, "    <input type=\"text\" name=\"q\" />\n");
    fprintf(fp, "    <input type=\"submit\" value=\"Go\" />\n");
    fprintf(fp, "</form>\n");
}

// Hilfsfunktion zum Schreiben eines Kapitels
static void write_section(FILE *fp, const char *id, const char *title, const char *content) {
    fprintf(fp, "<section id=\"%s\">\n", id);
    fprintf(fp, "<h1>%s", title);
    fprintf(fp, "<a class=\"headerlink\" href=\"#%s\" title=\"Link to this heading\">¶</a>", id);
    fprintf(fp, "</h1>\n");
    if (content) {
        fprintf(fp, "%s\n", content);
    }
    fprintf(fp, "</section>\n");
}

// Hilfsfunktion zum Schreiben eines Unterkapitels
static void write_subsection(FILE *fp, const char *id, const char *title, const char *content) {
    fprintf(fp, "<section id=\"%s\">\n", id);
    fprintf(fp, "<h2>%s", title);
    fprintf(fp, "<a class=\"headerlink\" href=\"#%s\" title=\"Link to this heading\">¶</a>", id);
    fprintf(fp, "</h2>\n");
    if (content) {
        fprintf(fp, "%s\n", content);
    }
    fprintf(fp, "</section>\n");
}

// Hilfsfunktion zum Schreiben eines Unter-Unterkapitels
static void write_subsubsection(FILE *fp, const char *id, const char *title, const char *content) {
    fprintf(fp, "<section id=\"%s\">\n", id);
    fprintf(fp, "<h3>%s", title);
    fprintf(fp, "<a class=\"headerlink\" href=\"#%s\" title=\"Link to this heading\">¶</a>", id);
    fprintf(fp, "</h3>\n");
    if (content) {
        fprintf(fp, "%s\n", content);
    }
    fprintf(fp, "</section>\n");
}

// Hilfsfunktion zum Schreiben einer Liste
static void write_list(FILE *fp, const char *items[], int count) {
    fprintf(fp, "<ul>\n");
    for (int i = 0; i < count; i++) {
        fprintf(fp, "<li>%s</li>\n", items[i]);
    }
    fprintf(fp, "</ul>\n");
}

// Hilfsfunktion zum Schreiben einer Liste mit Links
static void write_list_with_links(FILE *fp, const char *links[], const char *titles[], int count) {
    fprintf(fp, "<ul>\n");
    for (int i = 0; i < count; i++) {
        fprintf(fp, "<li>");
        if (links[i] && *links[i]) {
            write_link(fp, links[i], NULL, titles[i]);
        } else {
            write_escaped_text(fp, titles[i]);
        }
        fprintf(fp, "</li>\n");
    }
    fprintf(fp, "</ul>\n");
}

// Hilfsfunktion zum Schreiben einer verschachtelten Liste
static void write_nested_list(FILE *fp, const char *parent_link, const char *parent_title,
                              const char *children[][2], int child_count) {
    fprintf(fp, "<li class=\"toctree-l1\">");
    if (parent_link && *parent_link) {
        write_link(fp, parent_link, NULL, parent_title);
    } else {
        write_escaped_text(fp, parent_title);
    }
    fprintf(fp, "<ul>\n");
    for (int i = 0; i < child_count; i++) {
        fprintf(fp, "<li class=\"toctree-l2\">");
        if (children[i][0] && *children[i][0]) {
            write_link(fp, children[i][0], NULL, children[i][1]);
        } else {
            write_escaped_text(fp, children[i][1]);
        }
        fprintf(fp, "</li>\n");
    }
    fprintf(fp, "</ul>\n");
    fprintf(fp, "</li>\n");
}

// Hilfsfunktion zum Schreiben einer TOC-Struktur
static void write_toc_section(FILE *fp, const char *caption, const char *items[][3], int count) {
    fprintf(fp, "<div class=\"toctree-wrapper compound\">\n");
    fprintf(fp, "<p class=\"caption\" role=\"heading\"><span class=\"caption-text\">%s</span></p>\n", caption);
    fprintf(fp, "<ul>\n");
    for (int i = 0; i < count; i++) {
        write_nested_list(fp, items[i][0], items[i][1], (const char(*)[2])&items[i][2], 1);
    }
    fprintf(fp, "</ul>\n");
    fprintf(fp, "</div>\n");
}

// Hilfsfunktion zum Schreiben der gesamten Navigation
static void write_navigation(FILE *fp) {
    fprintf(fp, "<div class=\"rel\" role=\"navigation\" aria-label=\"related navigation\">\n");
    write_link(fp, "install/readme.html", "README", "next");
    fprintf(fp, "</div>\n");
}

// Hilfsfunktion zum Schreiben der Footer-Informationen
static void write_footer(FILE *fp) {
    fprintf(fp, "<div class=\"footer-wrapper\">\n");
    fprintf(fp, "  <div class=\"footer\">\n");
    fprintf(fp, "    <div class=\"left\">\n");
    fprintf(fp, "      <div role=\"navigation\" aria-label=\"related navigaton\">\n");
    write_link(fp, "install/readme.html", "README", "next");
    fprintf(fp, "      </div>\n");
    fprintf(fp, "      <div role=\"note\" aria-label=\"source link\">\n");
    fprintf(fp, "      </div>\n");
    fprintf(fp, "    </div>\n\n");
    fprintf(fp, "    <div class=\"right\">\n");
    fprintf(fp, "      <div class=\"footer\" role=\"contentinfo\">\n");
    fprintf(fp, "        &#169; Copyright 2025, Eggheads.\n");
    fprintf(fp, "      Last updated on Aug 15, 2025.\n");
    fprintf(fp, "      Created using <a href=\"https://www.sphinx-doc.org/\">Sphinx</a> 8.2.3.\n");
    fprintf(fp, "      </div>\n");
    fprintf(fp, "    </div>\n");
    fprintf(fp, "    <div class=\"clearer\"></div>\n");
    fprintf(fp, "  </div>\n");
    fprintf(fp, "</div>\n");
}

// Hauptfunktion zum Erzeugen der HTML-Datei
int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s <output_file>\n", argv[0]);
        return 1;
    }

    FILE *fp = fopen(argv[1], "w");
    if (!fp) {
        perror("fopen");
        return 1;
    }

    // DOCTYPE
    fprintf(fp, "<!DOCTYPE html>\n\n");

    // HTML-Tag
    fprintf(fp, "<html lang=\"en\" data-content_root=\"./\">\n");

    // HEAD
    fprintf(fp, "  <head>\n");
    fprintf(fp, "    <meta charset=\"utf-8\" />\n");
    fprintf(fp, "    <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\" /><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />\n\n");
    fprintf(fp, "    <title>Eggdrop, an open source IRC bot &#8212; Eggdrop 1.10.1 documentation</title>\n");
    fprintf(fp, "    <link rel=\"stylesheet\" type=\"text/css\" href=\"_static/pygments.css?v=03e43079\" />\n");
    fprintf(fp, "    <link rel=\"stylesheet\" type=\"text/css\" href=\"_static/eggdrop.css?v=ab48a1b6\" />\n");
    fprintf(fp, "    <script src=\"_static/documentation_options.js?v=290de6c6\"></script>\n");
    fprintf(fp, "    <script src=\"_static/doctools.js?v=9bcbadda\"></script>\n");
    fprintf(fp, "    <script src=\"_static/sphinx_highlight.js?v=dc90522c\"></script>\n");
    fprintf(fp, "    <link rel=\"search\" title=\"Search\" href=\"search.html\" />\n");
    fprintf(fp, "    <link rel=\"next\" title=\"README\" href=\"install/readme.html\" /> \n");
    fprintf(fp, "  </head><body>\n");

    // Header-Wrapper
    fprintf(fp, "    <div class=\"header-wrapper\" role=\"banner\">\n");
    fprintf(fp, "      <div class=\"header\">\n");
    fprintf(fp, "        <div class=\"headertitle\"><a\n");
    fprintf(fp, "          href=\"#\">Eggdrop 1.10.1 documentation</a></div>\n");
    write_navigation(fp);
    fprintf(fp, "       </div>\n");
    fprintf(fp, "    </div>\n\n");

    // Content-Wrapper
    fprintf(fp, "    <div class=\"content-wrapper\">\n");
    fprintf(fp, "      <div class=\"content\">\n");

    // Sidebar
    fprintf(fp, "        <div class=\"sidebar\">\n");
    
    // Table of Contents
    fprintf(fp, "          <h3>Table of Contents</h3>\n");
    fprintf(fp, "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Installing Eggdrop</span></p>\n");
    fprintf(fp, "<ul>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"install/readme.html\">README</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"install/install.html\">Installing Eggdrop</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"install/upgrading.html\">Upgrading Eggdrop</a></li>\n");
    fprintf(fp, "</ul>\n");
    fprintf(fp, "<p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Using Eggdrop</span></p>\n");
    fprintf(fp, "<ul>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/features.html\">Eggdrop Features</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/core.html\">Eggdrop Core Settings</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/partyline.html\">The Party Line</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/autoscripts.html\">Eggdrop Autoscripts</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/users.html\">Users and Flags</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/bans.html\">Bans, Invites, and Exempts</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/botnet.html\">Botnet Sharing and Linking</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/ipv6.html\">IPv6 support</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/tls.html\">TLS support</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/ircv3.html\">IRCv3 support</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/accounts.html\">Account tracking in Eggdrop</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/pbkdf2info.html\">Encryption/Hashing</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/python.html\">Using the Python Module</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/twitchinfo.html\">Twitch</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/tricks.html\">Advanced Tips</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/text-sub.html\">Textfile Substitutions</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/tcl-commands.html\">Eggdrop Tcl Commands</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/twitch-tcl-commands.html\">Eggdrop Twitch Tcl Commands</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"using/patch.html\">Patching Eggdrop</a></li>\n");
    fprintf(fp, "</ul>\n");
    fprintf(fp, "<p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Tutorials</span></p>\n");
    fprintf(fp, "<ul>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"tutorials/setup.html\">Setting Up Eggdrop</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"tutorials/firststeps.html\">Common First Steps</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"tutorials/tlssetup.html\">Enabling TLS Security on Eggdrop</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"tutorials/userfilesharing.html\">Sharing Userfiles</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"tutorials/firstscript.html\">Writing an Eggdrop Tcl Script</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"tutorials/module.html\">Writing a Basic Eggdrop Module</a></li>\n");
    fprintf(fp, "</ul>\n");
    fprintf(fp, "<p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Eggdrop Modules</span></p>\n");
    fprintf(fp, "<ul>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"modules/index.html\">Eggdrop Module Information</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"modules/included.html\">Modules included with Eggdrop</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"modules/writing.html\">How to Write an Eggdrop Module</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"modules/internals.html\">Eggdrop Bind Internals</a></li>\n");
    fprintf(fp, "</ul>\n");
    fprintf(fp, "<p class=\"caption\" role=\"heading\"><span class=\"caption-text\">About Eggdrop</span></p>\n");
    fprintf(fp, "<ul>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"about/about.html\">About Eggdrop</a></li>\n");
    fprintf(fp, "<li class=\"toctree-l1\"><a class=\"reference internal\" href=\"about/legal.html\">Boring legal stuff</a></li>\n");
    fprintf(fp, "</ul>\n\n");

    // Search
    fprintf(fp, "          <div role=\"search\">\n");
    fprintf(fp, "            <h3 style=\"margin-top: 1.5em;\">Search</h3>\n");
    write_search_form(fp);
    fprintf(fp, "          </div>\n\n");

    fprintf(fp, "        </div>\n");

    // Document
    fprintf(fp, "        <div class=\"document\">\n");
    fprintf(fp, "            \n");
    fprintf(fp, "      <div class=\"documentwrapper\">\n");
    fprintf(fp, "        <div class=\"bodywrapper\">\n");
    fprintf(fp, "          <div class=\"body\" role=\"main\">\n");
    fprintf(fp, "            \n");

    // Hauptinhalt
    fprintf(fp, "  <section id=\"eggdrop-an-open-source-irc-bot\">\n");
    fprintf(fp, "<h1>Eggdrop, an open source IRC bot<a class=\"headerlink\" href=\"#eggdrop-an-open-source-irc-bot\" title=\"Link to this heading\">¶</a></h1>\n");
    fprintf(fp, "<p>Eggdrop is a free, open source software program built to assist in managing an IRC channel. It is the world’s oldest actively-maintained IRC bot and was designed to be easily used and expanded on via it’s ability to run Tcl scripts. Eggdrop can join IRC channels and perorm automated tasks such as protecting the channel from abuse, assisting users obtain their op/voice status, provide information and greetings, host games, etc.</p>\n");
    fprintf(fp, "<section id=\"some-things-you-can-do-with-eggdrop\">\n");
    fprintf(fp, "<h2>Some things you can do with Eggdrop<a class=\"headerlink\" href=\"#some-things-you-can-do-with-eggdrop\" title=\"Link to this heading\">¶</a></h2>\n");
    fprintf(fp, "<p>Eggdrop has a large number of features, such as:</p>\n");
    fprintf(fp, "<ul class=\"simple\">\n");
    fprintf(fp, "<li><a class=\"reference external\" href=\"using/users.html\">Channel Management</a></li>\n");
    fprintf(fp, "<li>Running Tcl Scripts</li>\n");
    fprintf(fp, "<li><a class=\"reference external\" href=\"using/ircv3.html\">Integration of the most current IRCv3 capabilities</a></li>\n");
    fprintf(fp, "<li><a class=\"reference external\" href=\"using/botnet.html\">The ability to link multiple Eggdrops together and share userfiles</a></li>\n");
    fprintf(fp, "<li><a class=\"reference external\" href=\"using/tls.html\">TLS Support</a></li>\n");
    fprintf(fp, "<li><a class=\"reference external\" href=\"using/ipv6.html\">IPv6 Support</a></li>\n");
    fprintf(fp, "<li><a class=\"reference external\" href=\"using/twitchinfo.html\">Twitch Support</a></li>\n");
    fprintf(fp, "<li>… and much much more!</li>\n");
    fprintf(fp, "</ul>\n");
    fprintf(fp, "</section>\n");
    fprintf(fp, "<section id=\"how-to-get-eggdrop\">\n");
    fprintf(fp, "<h2>How to get Eggdrop<a class=\"headerlink\" href=\"#how-to-get-eggdrop\" title=\"Link to this heading\">¶</a></h2>\n");
    fprintf(fp, "<p>The Eggdrop project source code is hosted at <a class=\"reference external\" href=\"https://github.com/eggheads/eggdrop\">https://github.com/eggheads/eggdrop</a>. You can clone it via git, or alternatively a copy of the current stable snapshot is located at <a class=\"reference external\" href=\"https://geteggdrop.com\">https://geteggdrop.com</a>. Additional information can be found on the official Eggdrop webpage at <a class=\"reference external\" href=\"https://www.eggheads.org\">https://www.eggheads.org</a>. For more information, see <a class=\"reference external\" href=\"install/install.html\">Installing Eggdrop</a></p>\n");
    fprintf(fp, "</section>\n");
    fprintf(fp, "<section id=\"how-to-install-eggdrop\">\n");
    fprintf(fp, "<h2>How to install Eggdrop<a class=\"headerlink\" href=\"#how-to-install-eggdrop\" title=\"Link to this heading\">¶</a></h2>\n");
    fprintf(fp, "<section id=\"installation-pre-requisites\">\n");
    fprintf(fp, "<h3>Installation Pre-requisites<a class=\"headerlink\" href=\"#installation-pre-requisites\" title=\"Link to this heading\">¶</a></h3>\n");
    fprintf(fp, "<p>Eggdrop requires Tcl (and its development header files) to be present on the system it is compiled on. It is also strongly encouraged to install openssl (and its development header files) to enable TLS-protected network communication.</p>\n");
    fprintf(fp, "</section>\n");
    fprintf(fp, "<section id=\"installation\">\n");
    fprintf(fp, "<h3>Installation<a class=\"headerlink\" href=\"#installation\" title=\"Link to this heading\">¶</a></h3>\n");
    fprintf(fp, "<p>A guide to quickly installing Eggdrop can be found here.</p>\n");
    fprintf(fp, "</section>\n");
    fprintf(fp, "</section>\n");
    fprintf(fp, "<section id=\"where-to-find-more-help\">\n");
    fprintf(fp, "<h2>Where to find more help<a class=\"headerlink\" href=\"#where-to-find-more-help\" title=\"Link to this heading\">¶</a></h2>\n");
    fprintf(fp, "<p>The Eggheads development team can be found lurking on #eggdrop on the Libera network (irc.libera.chat).</p>\n");
    fprintf(fp, "</section>\n");

    // TOC-Strukturen
    const char *install_items[][3] = {
        {"install/readme.html", "README", (const char*[2]){"install/readme.html#notice", "Notice"}},
        {"install/install.html", "Installing Eggdrop", (const char*[2]){"install/install.html#quick-startup", "Quick Startup"}},
        {"install/upgrading.html", "Upgrading Eggdrop", (const char*[2]){"install/upgrading.html#how-to-upgrade", "How to Upgrade"}}
    };
    write_toc_section(fp, "Installing Eggdrop", install_items, 3);

    const char *using_items[][3] = {
        {"using/features.html", "Eggdrop Features", (const char*[2]){"", ""}},
        {"using/core.html", "Eggdrop Core Settings", (const char*[2]){"using/core.html#executable-path", "Executable Path"}},
        {"using/partyline.html", "The Party Line", (const char*[2]){"", ""}},
        {"using/autoscripts.html", "Eggdrop Autoscripts", (const char*[2]){"using/autoscripts.html#autoscripts-usage", "Autoscripts usage"}},
        {"using/users.html", "Users and Flags", (const char*[2]){"", ""}},
        {"using/bans.html", "Bans, Invites, and Exempts", (const char*[2]){"", ""}},
        {"using/botnet.html", "Botnet Sharing and Linking", (const char*[2]){"using/botnet.html#what-is-a-botnet", "What is a botnet?"}},
        {"using/ipv6.html", "IPv6 support", (const char*[2]){"using/ipv6.html#about", "About"}},
        {"using/tls.html", "TLS support", (const char*[2]){"using/tls.html#about", "About"}},
        {"using/ircv3.html", "IRCv3 support", (const char*[2]){"using/ircv3.html#about", "About"}},
        {"using/accounts.html", "Account tracking in Eggdrop", (const char*[2]){"using/accounts.html#required-server-capabilities", "Required Server Capabilities"}},
        {"using/pbkdf2info.html", "Encryption/Hashing", (const char*[2]){"using/pbkdf2info.html#background", "Background"}},
        {"using/python.html", "Using the Python Module", (const char*[2]){"using/python.html#system-requirements", "System Requirements"}},
        {"using/twitchinfo.html", "Twitch", (const char*[2]){"using/twitchinfo.html#disclaimer", "Disclaimer"}},
        {"using/tricks.html", "Advanced Tips", (const char*[2]){"using/tricks.html#renaming-commands", "Renaming commands"}},
        {"using/text-sub.html", "Textfile Substitutions", (const char*[2]){"", ""}},
        {"using/tcl-commands.html", "Eggdrop Tcl Commands", (const char*[2]){"using/tcl-commands.html#output-commands", "Output Commands"}},
        {"using/twitch-tcl-commands.html", "Eggdrop Twitch Tcl Commands", (const char*[2]){"using/twitch-tcl-commands.html#commands", "Commands"}},
        {"using/patch.html", "Patching Eggdrop", (const char*[2]){"using/patch.html#submitting-a-patch-via-github", "Submitting a patch via GitHub"}}
    };
    write_toc_section(fp, "Using Eggdrop", using_items, 20);

    const char *tutorials_items[][3] = {
        {"tutorials/setup.html", "Setting Up Eggdrop", (const char*[2]){"tutorials/setup.html#prerequisites", "Prerequisites"}},
        {"tutorials/firststeps.html", "Common First Steps", (const char*[2]){"tutorials/firststeps.html#log-on-to-the-partyline", "Log on to the partyline"}},
        {"tutorials/tlssetup.html", "Enabling TLS Security on Eggdrop", (const char*[2]){"tutorials/tlssetup.html#pre-requisites", "Pre-requisites"}},
        {"tutorials/userfilesharing.html", "Sharing Userfiles", (const char*[2]){"tutorials/userfilesharing.html#how-to-share-userfiles-the-super-short-version", "How to share userfiles- the super-short version"}},
        {"tutorials/firstscript.html", "Writing an Eggdrop Tcl Script", (const char*[2]){"", ""}},
        {"tutorials/module.html", "Writing a Basic Eggdrop Module", (const char*[2]){"tutorials/module.html#module-header", "Module Header"}}
    };
    write_toc_section(fp, "Tutorials", tutorials_items, 6);

    const char *modules_items[][3] = {
        {"modules/index.html", "Eggdrop Module Information", (const char*[2]){"modules/index.html#what-are-modules", "What are modules?"}},
        {"modules/included.html", "Modules included with Eggdrop", (const char*[2]){"modules/mod/assoc.html", "Assoc Module"}},
        {"modules/writing.html", "How to Write an Eggdrop Module", (const char*[2]){"modules/writing.html#module-requirements", "Module requirements"}},
        {"modules/internals.html", "Eggdrop Bind Internals", (const char*[2]){"modules/internals.html#general-workflow-to-create-a-new-bind", "General Workflow To Create a New Bind"}}
    };
    write_toc_section(fp, "Eggdrop Modules", modules_items, 4);

    const char *about_items[][3] = {
        {"about/about.html", "About Eggdrop", (const char*[2]){"", ""}},
        {"about/legal.html", "Boring legal stuff", (const char*[2]){"", ""}}
    };
    write_toc_section(fp, "About Eggdrop", about_items, 2);

    fprintf(fp, "            <div class=\"clearer\"></div>\n");
    fprintf(fp, "          </div>\n");
    fprintf(fp, "        </div>\n");
    fprintf(fp, "      </div>\n");
    fprintf(fp, "        </div>\n");
    fprintf(fp, "        <div class=\"clearer\"></div>\n");
    fprintf(fp, "      </div>\n");
    fprintf(fp, "    </div>\n");

    // Footer
    write_footer(fp);

    // HTML-Ende
    fprintf(fp, "  </body>\n");
    fprintf(fp, "</html>\n");

    fclose(fp);
    return 0;
}
