#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "23e3824b40eaa610a76eb03951ce30a60ff46800220229a0febed96af92f0c8e", "source_sha256": "e48c1623d8fdce193daf72caa7d76d4da5acf28c8842186c21c07f8cfddb5613", "target_language": "perl5"}
# index.html — portiert nach perl5
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use open ':std', ':encoding(UTF-8)';

# Check command line arguments
if (@ARGV != 1) {
    die "Usage: $0 <output_file.html>\n";
}

my $output_file = $ARGV[0];

# Open output file
open my $fh, '>:encoding(UTF-8)', $output_file or die "Cannot open '$output_file': $!\n";

# Helper function to escape HTML entities
sub escape_html {
    my ($text) = @_;
    $text =~ s/&/&amp;/g;
    $text =~ s/</&lt;/g;
    $text =~ s/>/&gt;/g;
    $text =~ s/"/&quot;/g;
    $text =~ s/'/&#39;/g;
    return $text;
}

# Helper function to generate list items recursively
sub generate_list_items {
    my ($items_ref, $level) = @_;
    $level //= 1;
    my $indent = '  ' x $level;
    my $result = '';
    
    for my $item (@$items_ref) {
        $result .= "${indent}<li";
        if (ref $item eq 'HASH' && exists $item->{class}) {
            $result .= " class=\"$item->{class}\"";
        }
        $result .= ">";
        
        if (ref $item eq 'HASH') {
            # Link item
            $result .= "<a";
            $result .= " class=\"$item->{ref_class}\"" if exists $item->{ref_class};
            $result .= " href=\"$item->{href}\"";
            $result .= ">$item->{text}</a>";
            
            # Nested list if exists
            if (exists $item->{nested} && @$item->{nested}) {
                $result .= "\n" . generate_nested_list($item->{nested}, $level + 1);
                $result .= "${indent}</li>\n";
            } else {
                $result .= "</li>\n";
            }
        } else {
            # Plain text item
            $result .= escape_html($item);
            $result .= "</li>\n";
        }
    }
    
    return $result;
}

# Helper function to generate nested lists
sub generate_nested_list {
    my ($items_ref, $level) = @_;
    $level //= 1;
    my $indent = '  ' x $level;
    my $result = "${indent}<ul>\n";
    $result .= generate_list_items($items_ref, $level + 1);
    $result .= "${indent}</ul>\n";
    return $result;
}

# Helper function to generate section
sub generate_section {
    my ($section) = @_;
    my $result = '';
    
    # Section start
    $result .= "  <section";
    $result .= " id=\"$section->{id}\"" if exists $section->{id};
    $result .= ">\n";
    
    # Heading
    $result .= "  <h$section->{level}";
    $result .= " id=\"$section->{heading_id}\"" if exists $section->{heading_id};
    $result .= ">";
    $result .= escape_html($section->{heading});
    
    if (exists $section->{headerlink}) {
        $result .= "<a class=\"headerlink\" href=\"#";
        $result .= $section->{heading_id} // $section->{id};
        $result .= "\" title=\"Link to this heading\">¶</a>";
    }
    $result .= "</h$section->{level}>\n";
    
    # Content
    if (exists $section->{content}) {
        $result .= "  " . $section->{content} . "\n";
    }
    
    # Nested sections
    if (exists $section->{sections} && @$section->{sections}) {
        for my $sub_section (@{$section->{sections}}) {
            $result .= generate_section($sub_section);
        }
    }
    
    # Section end
    $result .= "  </section>\n";
    
    return $result;
}

# Helper function to generate TOC wrapper
sub generate_toc_wrapper {
    my ($caption, $items_ref) = @_;
    my $result = '<div class="toctree-wrapper compound">' . "\n";
    $result .= '<p class="caption" role="heading"><span class="caption-text">' . escape_html($caption) . '</span></p>' . "\n";
    $result .= generate_nested_list($items_ref, 2);
    $result .= '</div>' . "\n";
    return $result;
}

# Build the document structure
my @head_links = (
    { rel => 'stylesheet', type => 'text/css', href => '_static/pygments.css?v=03e43079' },
    { rel => 'stylesheet', type => 'text/css', href => '_static/eggdrop.css?v=ab48a1b6' },
    { rel => 'search', title => 'Search', href => 'search.html' },
    { rel => 'next', title => 'README', href => 'install/readme.html' },
);

my @scripts = (
    { src => '_static/documentation_options.js?v=290de6c6' },
    { src => '_static/doctools.js?v=9bcbadda' },
    { src => '_static/sphinx_highlight.js?v=dc90522c' },
);

my @meta_tags = (
    { charset => 'utf-8' },
    { name => 'viewport', content => 'width=device-width, initial-scale=1.0' },
    { name => 'viewport', content => 'width=device-width, initial-scale=1' },
);

# Table of contents data
my @toc_chapters = (
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'install/readme.html',
        text => 'README',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'install/install.html',
        text => 'Installing Eggdrop',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'install/upgrading.html',
        text => 'Upgrading Eggdrop',
    },
);

my @toc_using = (
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/features.html',
        text => 'Eggdrop Features',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/core.html',
        text => 'Eggdrop Core Settings',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/partyline.html',
        text => 'The Party Line',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/autoscripts.html',
        text => 'Eggdrop Autoscripts',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/users.html',
        text => 'Users and Flags',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/bans.html',
        text => 'Bans, Invites, and Exempts',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/botnet.html',
        text => 'Botnet Sharing and Linking',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/ipv6.html',
        text => 'IPv6 support',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/tls.html',
        text => 'TLS support',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/ircv3.html',
        text => 'IRCv3 support',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/accounts.html',
        text => 'Account tracking in Eggdrop',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/pbkdf2info.html',
        text => 'Encryption/Hashing',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/python.html',
        text => 'Using the Python Module',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/twitchinfo.html',
        text => 'Twitch',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/tricks.html',
        text => 'Advanced Tips',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/text-sub.html',
        text => 'Textfile Substitutions',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/tcl-commands.html',
        text => 'Eggdrop Tcl Commands',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/twitch-tcl-commands.html',
        text => 'Eggdrop Twitch Tcl Commands',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'using/patch.html',
        text => 'Patching Eggdrop',
    },
);

my @toc_tutorials = (
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'tutorials/setup.html',
        text => 'Setting Up Eggdrop',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'tutorials/firststeps.html',
        text => 'Common First Steps',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'tutorials/tlssetup.html',
        text => 'Enabling TLS Security on Eggdrop',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'tutorials/userfilesharing.html',
        text => 'Sharing Userfiles',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'tutorials/firstscript.html',
        text => 'Writing an Eggdrop Tcl Script',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'tutorials/module.html',
        text => 'Writing a Basic Eggdrop Module',
    },
);

my @toc_modules = (
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'modules/index.html',
        text => 'Eggdrop Module Information',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'modules/included.html',
        text => 'Modules included with Eggdrop',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'modules/writing.html',
        text => 'How to Write an Eggdrop Module',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'modules/internals.html',
        text => 'Eggdrop Bind Internals',
    },
);

my @toc_about = (
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'about/about.html',
        text => 'About Eggdrop',
    },
    {
        class => 'toctree-l1',
        ref_class => 'reference internal',
        href => 'about/legal.html',
        text => 'Boring legal stuff',
    },
);

# Main content sections
my @main_sections = (
    {
        id => 'eggdrop-an-open-source-irc-bot',
        level => 1,
        heading => 'Eggdrop, an open source IRC bot',
        heading_id => 'eggdrop-an-open-source-irc-bot',
        headerlink => 1,
        content => '<p>Eggdrop is a free, open source software program built to assist in managing an IRC channel. It is the world’s oldest actively-maintained IRC bot and was designed to be easily used and expanded on via it’s ability to run Tcl scripts. Eggdrop can join IRC channels and perorm automated tasks such as protecting the channel from abuse, assisting users obtain their op/voice status, provide information and greetings, host games, etc.</p>',
        sections => [
            {
                id => 'some-things-you-can-do-with-eggdrop',
                level => 2,
                heading => 'Some things you can do with Eggdrop',
                heading_id => 'some-things-you-can-do-with-eggdrop',
                headerlink => 1,
                content => '<p>Eggdrop has a large number of features, such as:</p>',
                sections => [
                    {
                        id => undef,
                        level => 3,
                        heading => undef,
                        content => '<ul class="simple">' .
                                   '<li><a class="reference external" href="using/users.html">Channel Management</a></li>' .
                                   '<li>Running Tcl Scripts</li>' .
                                   '<li><a class="reference external" href="using/ircv3.html">Integration of the most current IRCv3 capabilities</a></li>' .
                                   '<li><a class="reference external" href="using/botnet.html">The ability to link multiple Eggdrops together and share userfiles</a></li>' .
                                   '<li><a class="reference external" href="using/tls.html">TLS Support</a></li>' .
                                   '<li><a class="reference external" href="using/ipv6.html">IPv6 Support</a></li>' .
                                   '<li><a class="reference external" href="using/twitchinfo.html">Twitch Support</a></li>' .
                                   '<li>… and much much more!</li>' .
                                   '</ul>',
                    },
                ],
            },
            {
                id => 'how-to-get-eggdrop',
                level => 2,
                heading => 'How to get Eggdrop',
                heading_id => 'how-to-get-eggdrop',
                headerlink => 1,
                content => '<p>The Eggdrop project source code is hosted at <a class="reference external" href="https://github.com/eggheads/eggdrop">https://github.com/eggheads/eggdrop</a>. You can clone it via git, or alternatively a copy of the current stable snapshot is located at <a class="reference external" href="https://geteggdrop.com">https://geteggdrop.com</a>. Additional information can be found on the official Eggdrop webpage at <a class="reference external" href="https://www.eggheads.org">https://www.eggheads.org</a>. For more information, see <a class="reference external" href="install/install.html">Installing Eggdrop</a></p>',
            },
            {
                id => 'how-to-install-eggdrop',
                level => 2,
                heading => 'How to install Eggdrop',
                heading_id => 'how-to-install-eggdrop',
                headerlink => 1,
                sections => [
                    {
                        id => 'installation-pre-requisites',
                        level => 3,
                        heading => 'Installation Pre-requisites',
                        heading_id => 'installation-pre-requisites',
                        headerlink => 1,
                        content => '<p>Eggdrop requires Tcl (and its development header files) to be present on the system it is compiled on. It is also strongly encouraged to install openssl (and its development header files) to enable TLS-protected network communication.</p>',
                    },
                    {
                        id => 'installation',
                        level => 3,
                        heading => 'Installation',
                        heading_id => 'installation',
                        headerlink => 1,
                        content => '<p>A guide to quickly installing Eggdrop can be found here.</p>',
                    },
                ],
            },
            {
                id => 'where-to-find-more-help',
                level => 2,
                heading => 'Where to find more help',
                heading_id => 'where-to-find-more-help',
                headerlink => 1,
                content => '<p>The Eggheads development team can be found lurking on #eggdrop on the Libera network (irc.libera.chat).</p>',
            },
        ],
    },
);

# Generate the HTML document
print $fh "<!DOCTYPE html>\n";
print $fh "<html lang=\"en\" data-content_root=\"./\">\n";
print $fh "  <head>\n";
print $fh "    <meta charset=\"utf-8\" />\n";
for my $meta (@meta_tags) {
    print $fh "    <meta";
    for my $attr (keys %$meta) {
        print $fh " $attr=\"$meta->{$attr}\"";
    }
    print $fh " />\n";
}
print $fh "    <title>Eggdrop, an open source IRC bot &#8212; Eggdrop 1.10.1 documentation</title>\n";
for my $link (@head_links) {
    print $fh "    <link";
    for my $attr (keys %$link) {
        print $fh " $attr=\"$link->{$attr}\"";
    }
    print $fh " />\n";
}
for my $script (@scripts) {
    print $fh "    <script src=\"$script->{src}\"></script>\n";
}
print $fh "  </head>\n";
print $fh "  <body>\n";
print $fh "    <div class=\"header-wrapper\" role=\"banner\">\n";
print $fh "      <div class=\"header\">\n";
print $fh "        <div class=\"headertitle\"><a\n";
print $fh "          href=\"#\">Eggdrop 1.10.1 documentation</a></div>\n";
print $fh "        <div class=\"rel\" role=\"navigation\" aria-label=\"related navigation\">\n";
print $fh "          <a href=\"install/readme.html\" title=\"README\"\n";
print $fh "             accesskey=\"N\">next</a>\n";
print $fh "        </div>\n";
print $fh "       </div>\n";
print $fh "    </div>\n";
print $fh "    <div class=\"content-wrapper\">\n";
print $fh "      <div class=\"content\">\n";
print $fh "        <div class=\"sidebar\">\n";
print $fh "          \n";
print $fh "          <h3>Table of Contents</h3>\n";
print $fh "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Installing Eggdrop</span></p>\n";
print $fh generate_nested_list(\@toc_chapters, 2);
print $fh "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Using Eggdrop</span></p>\n";
print $fh generate_nested_list(\@toc_using, 2);
print $fh "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Tutorials</span></p>\n";
print $fh generate_nested_list(\@toc_tutorials, 2);
print $fh "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">Eggdrop Modules</span></p>\n";
print $fh generate_nested_list(\@toc_modules, 2);
print $fh "          <p class=\"caption\" role=\"heading\"><span class=\"caption-text\">About Eggdrop</span></p>\n";
print $fh generate_nested_list(\@toc_about, 2);
print $fh "          \n";
print $fh "          <div role=\"search\">\n";
print $fh "            <h3 style=\"margin-top: 1.5em;\">Search</h3>\n";
print $fh "            <form class=\"search\" action=\"search.html\" method=\"get\">\n";
print $fh "                <input type=\"text\" name=\"q\" />\n";
print $fh "                <input type=\"submit\" value=\"Go\" />\n";
print $fh "            </form>\n";
print $fh "          </div>\n";
print $fh "        </div>\n";
print $fh "        <div class=\"document\">\n";
print $fh "            \n";
print $fh "      <div class=\"documentwrapper\">\n";
print $fh "        <div class=\"bodywrapper\">\n";
print $fh "          <div class=\"body\" role=\"main\">\n";
print $fh "            \n";

# Generate main sections
for my $section (@main_sections) {
    print $fh generate_section($section);
}

print $fh "            <div class=\"clearer\"></div>\n";
print $fh "          </div>\n";
print $fh "        </div>\n";
print $fh "      </div>\n";
print $fh "        </div>\n";
print $fh "        <div class=\"clearer\"></div>\n";
print $fh "      </div>\n";
print $fh "    </div>\n";
print $fh "    <div class=\"footer-wrapper\">\n";
print $fh "      <div class=\"footer\">\n";
print $fh "        <div class=\"left\">\n";
print $fh "          <div role=\"navigation\" aria-label=\"related navigaton\">\n";
print $fh "            <a href=\"install/readme.html\" title=\"README\"\n";
print $fh "              >next</a>\n";
print $fh "          </div>\n";
print $fh "          <div role=\"note\" aria-label=\"source link\">\n";
print $fh "          </div>\n";
print $fh "        </div>\n";
print $fh "        <div class=\"right\">\n";
print $fh "          \n";
print $fh "    <div class=\"footer\" role=\"contentinfo\">\n";
print $fh "    &#169; Copyright 2025, Eggheads.\n";
print $fh "      Last updated on Aug 15, 2025.\n";
print $fh "      Created using <a href=\"https://www.sphinx-doc.org/\">Sphinx</a> 8.2.3.\n";
print $fh "    </div>\n";
print $fh "        </div>\n";
print $fh "        <div class=\"clearer\"></div>\n";
print $fh "      </div>\n";
print $fh "    </div>\n";
print $fh "  </body>\n";
print $fh "</html>\n";

close $fh;
