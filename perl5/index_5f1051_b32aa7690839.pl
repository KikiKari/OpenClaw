#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "5926fa085ca8a436962202fba1aacce0f2f4a218a6df7629ddc88d23dfe75d96", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "perl5"}
# index.html — portiert nach perl5
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Basename;

# Usage: perl generate_index.pl output_file.html
my $output_file = shift @ARGV;
die "Usage: $0 output_file.html\n" unless defined $output_file;

# Open output file
open my $fh, '>', $output_file or die "Cannot open '$output_file': $!";

# Helper function to print HTML elements
sub print_doctype {
    print $fh '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN">' . "\n";
}

sub print_html_start {
    print $fh "<html>\n";
}

sub print_head {
    print $fh "<head>\n";
    print $fh "\t<title>Tcl/Tk 8.6 Manual</title>\n";
    print $fh "\t<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n";
    print $fh "\t<link rel=\"stylesheet\" href=\"/devsite.css\" type=\"text/css\" media=\"all\">\n";
    print $fh "</head>\n";
}

sub print_body_start {
    print $fh "<body bgcolor=\"white\" text=\"black\">\n";
}

sub print_table_header {
    print $fh "\t<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n";
    print $fh "\t    <tr>\n";
    print $fh "\t    <td valign=\"top\" align=\"left\"><a href=\"/\"><img src=\"/images/plume.png\" width=\"60\" height=\"55\"\n";
    print $fh "border=\"0\" alt=\"Tcl Home\" /><img src=\"/images/Developer.gif\" width=\"355\" height=\"55\"\n";
    print $fh "border=\"0\" alt=\"Tcl Home\" title=\"Tcl Developer Xchange\" /></a></td>\n";
    print $fh "\t    <td valign=\"top\" align=\"right\"><a href=\"/siteinfo.html\"><font size=1>Hosted by</font></a><br><a href=\"http://www.ActiveState.com/products/tcl\"><img src=\"/images/aslogo.gif\"\n";
    print $fh "border=\"0\" alt=\"ActiveState\"\n";
    print $fh "title=\"This site is hosted by ActiveState\" /></a></td>\n";
    print $fh "\t    </tr>\n";
    print $fh "\t</table>\n";
}

sub print_globalnav {
    print $fh '    <div id="globalnav"><ul>' . "\n";
    print $fh "<li><a href=\"/\">HOME</a></li>\n";
    print $fh "<li><a href=\"/about/\">ABOUT TCL/TK</a></li>\n";
    print $fh "<li><a href=\"/software/tcltk/\">SOFTWARE</a></li>\n";
    print $fh "<li><a href=\"/community/coreteam/\">CORE DEVELOPMENT</a></li>\n";
    print $fh "<li><a href=\"/community/\">COMMUNITY</a></li>\n";
    print $fh '<li><a href="/doc/" class="here">DOCUMENTATION</a></li>' . "\n";
    print $fh "</ul></div>\n";
    print $fh "<br clear=\"all\" />\n";
}

sub print_divider {
    my ($color, $width, $margin) = @_;
    my $style = "border-top: " . ($color eq '#FFCE00' ? '1px' : '2px') . " solid $color; " . 
                ($margin ? "margin-bottom: 2px; " : "") . "width: $width";
    print $fh "<DIV style=\"$style\"></DIV>\n";
}

sub print_search_form {
    print $fh "\t<table border=\"0\" cellpadding=\"2\" cellspacing=\"0\" width=\"780\">\n";
    print $fh "\t    <tr><td align=\"left\" valign=\"middle\">\n";
    print $fh "<!-- SiteSearch Google -->\n";
    print $fh "\t<div style=\"display:table-cell; vertical-align:middle; margin:0px\">\n";
    print $fh "<FORM method=\"GET\" action=\"https://www.google.com/search\">\n";
    print $fh '<A HREF="https://www.google.com/"><IMG src="/images/Search.gif" border="0"' . "\n";
    print $fh 'ALT="Google SiteSearch" /></A>' . "\n";
    print $fh '<INPUT TYPE="text" name="q" size="20" maxlength="255" value="">' . "\n";
    print $fh '<INPUT type="image" value="submit" name="btnG" src="/images/Go.gif">' . "\n";
    print $fh '<input type="hidden" name="ie" value="UTF-8">' . "\n";
    print $fh '<input type="hidden" name="oe" value="UTF-8">' . "\n";
    print $fh '<input type="hidden" name="domains" value="tcl.tk">' . "\n";
    print $fh '<input type="hidden" name="sitesearch" value="tcl.tk">' . "\n";
    print $fh "</FORM></div>\n";
    print $fh "<!-- SiteSearch Google -->\n";
    print $fh "</td><td \n";
    print $fh "\t    align=\"right\"><p class=\"banner\">Tcl/Tk 8.6 Manual</p></td></tr></table>\n";
}

sub print_content_list {
    print $fh "\t<DIV style=\"border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px\"></DIV><table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n";
    print $fh "<tr><td>\n";
    print $fh "<DL class=\"keylist\">\n";
    
    print $fh "<DT><A HREF=\"UserCmd/contents.htm\">Tcl/Tk Applications</A></DT>\n";
    print $fh "<DD>The interpreters which implement Tcl and Tk.</DD>\n";
    
    print $fh "<DT><A HREF=\"TclCmd/contents.htm\">Tcl Commands</A></DT>\n";
    print $fh "<DD>The commands which the <B>tclsh</B> interpreter implements.</DD>\n";
    
    print $fh "<DT><A HREF=\"TkCmd/contents.htm\">Tk Commands</A></DT>\n";
    print $fh "<DD>The additional commands which the <B>wish</B> interpreter implements.</DD>\n";
    
    print $fh "<DT><A HREF=\"ItclCmd/contents.htm\">[incr Tcl] Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the [incr Tcl] package.</DD>\n";
    
    print $fh "<DT><A HREF=\"SqliteCmd/contents.htm\">SQLite Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the SQLite package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TdbcCmd/contents.htm\">TDBC Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the TDBC package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TdbcmysqlCmd/contents.htm\">tdbc::mysql Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the tdbc::mysql package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TdbcodbcCmd/contents.htm\">tdbc::odbc Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the tdbc::odbc package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TdbcpostgresCmd/contents.htm\">tdbc::postgres Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the tdbc::postgres package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TdbcsqliteCmd/contents.htm\">tdbc::sqlite3 Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the tdbc::sqlite3 package.</DD>\n";
    
    print $fh "<DT><A HREF=\"ThreadCmd/contents.htm\">Thread Package Commands</A></DT>\n";
    print $fh "<DD>The additional commands provided by the Thread package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TclLib/contents.htm\">Tcl Library</A></DT>\n";
    print $fh "<DD>The C functions which a Tcl extended C program may use.</DD>\n";
    
    print $fh "<DT><A HREF=\"TkLib/contents.htm\">Tk Library</A></DT>\n";
    print $fh "<DD>The additional C functions which a Tk extended C program may use.</DD>\n";
    
    print $fh "<DT><A HREF=\"ItclLib/contents.htm\">[incr Tcl] Package Library</A></DT>\n";
    print $fh "<DD>The additional C functions provided by the [incr Tcl] package.</DD>\n";
    
    print $fh "<DT><A HREF=\"TdbcLib/contents.htm\">TDBC Package Library</A></DT>\n";
    print $fh "<DD>The additional C functions provided by the TDBC package.</DD>\n";
    
    print $fh "<DT><A HREF=\"Keywords/contents.htm\">Keywords</A>\n";
    print $fh "<DD>The keywords from the Tcl/Tk man pages.\n";
    print $fh "<!--\n";
    print $fh "<DT><A HREF=\"tutorial/tcltutorial.html\">Tcl Tutorial</A></DT>\n";
    print $fh "<DD>Tutorial for Tcl features.</DD>\n";
    print $fh "-->\n";
    
    print $fh "</DL>\n";
    print $fh "\n";
    print $fh "<br clear=\"all\" />\n";
}

sub print_footer {
    print $fh '<p align="center" class="footer">' . "\n";
    print $fh "\t\t\t\t<small><b>\n";
    print $fh "\t\t\t\tThis is the main Tcl Developer Xchange site,\n";
    print $fh "\t\t\t\twww.tcl-lang.org .\n";
    print $fh "\t\t\t\t</b></small>\n";
    print $fh "\t\t&nbsp;&nbsp;\n";
    print $fh '<a href="/siteinfo.html">About this Site</a> |' . "\n";
    print $fh '<a href="/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d"><span class="__cf_email__" data-cfemail="95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2">[email&#160;protected]</span></a>' . "\n";
    print $fh "<br>\n";
    print $fh '<a href="/">Home</a> | ' . "\n";
    print $fh '<a href="/about/">About Tcl/Tk</a> | ' . "\n";
    print $fh '<a href="/software/tcltk/">Software</a> | ' . "\n";
    print $fh '<a href="/community/coreteam/">Core Development</a> | ' . "\n";
    print $fh '<a href="/community/">Community</a> | ' . "\n";
    print $fh '<a href="/doc/">Documentation</a>' . "\n";
    print $fh "</p>\n";
}

sub print_script {
    print $fh '<script data-cfasync="false" src="/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js" defer></script>' . "\n";
}

# Generate the HTML
print_doctype();
print_html_start();
print_head();
print_body_start();

print_table_header();
print_globalnav();
print_divider('#3163CE', '780px');
print_search_form();
print_divider('#FFCE00', '780px');
print_content_list();
print_footer();
print_script();

print $fh "</body>\n";
print $fh "</html>\n";

close $fh or die "Cannot close '$output_file': $!";
