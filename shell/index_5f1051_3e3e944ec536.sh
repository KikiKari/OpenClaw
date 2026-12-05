#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "0f0c6d9b54f2ef5f5a417d578719f0fadc2c1893192192d44d388dd58276d464", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "shell"}
# index.html — portiert nach shell
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Script to generate index.html for Tcl/Tk 8.6 Manual
# Usage: ./generate_index.sh <output_file>

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <output_file>" >&2
    exit 1
fi

output_file="$1"

# Ensure the output directory exists
output_dir="$(dirname "$output_file")"
if [[ -n "$output_dir" && "$output_dir" != "." ]]; then
    mkdir -p "$output_dir"
fi

# Generate the HTML content
{
    echo '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN">'
    echo '<html>'
    echo '<head>	<title>Tcl/Tk 8.6 Manual</title>'
    echo '	<meta name="viewport" content="width=device-width, initial-scale=1">'
    echo '	<link rel="stylesheet" href="/devsite.css" type="text/css" media="all">'
    echo '</head>'
    echo '<body bgcolor="white" text="black">'
    echo ''
    echo '	<table border="0" cellpadding="0" cellspacing="0" width="780">'
    echo '	    <tr>'
    echo '	    <td valign="top" align="left"><a href="/"><img src="/images/plume.png" width="60" height="55"'
    echo 'border="0" alt="Tcl Home" /><img src="/images/Developer.gif" width="355" height="55"'
    echo 'border="0" alt="Tcl Home" title="Tcl Developer Xchange" /></a></td>'
    echo '	    <td valign="top" align="right"><a href="/siteinfo.html"><font size=1>Hosted by</font></a><br><a href="http://www.ActiveState.com/products/tcl"><img src="/images/aslogo.gif"'
    echo 'border="0" alt="ActiveState"'
    echo 'title="This site is hosted by ActiveState" /></a></td>'
    echo '	    </tr>'
    echo '	</table>'
    echo '    <div id="globalnav"><ul>'
    echo '<li><a href="/">HOME</a></li>'
    echo '<li><a href="/about/">ABOUT TCL/TK</a></li>'
    echo '<li><a href="/software/tcltk/">SOFTWARE</a></li>'
    echo '<li><a href="/community/coreteam/">CORE DEVELOPMENT</a></li>'
    echo '<li><a href="/community/">COMMUNITY</a></li>'
    echo '<li><a href="/doc/" class="here">DOCUMENTATION</a></li>'
    echo '</ul></div>'
    echo '<br clear="all" />'
    echo '<DIV style="border-top: 2px solid #3163CE; width: 780px"></DIV>'
    echo '<table border="0" cellpadding="2" cellspacing="0" width="780">'
    echo '	    <tr><td align="left" valign="middle">'
    echo '<!-- SiteSearch Google -->'
    echo '	<div style="display:table-cell; vertical-align:middle; margin:0px">'
    echo '<FORM method="GET" action="https://www.google.com/search">'
    echo '<A HREF="https://www.google.com/"><IMG src="/images/Search.gif" border="0"'
    echo 'ALT="Google SiteSearch" /></A>'
    echo '<INPUT TYPE="text" name="q" size="20" maxlength="255" value="">'
    echo '<INPUT type="image" value="submit" name="btnG" src="/images/Go.gif">'
    echo '<input type="hidden" name="ie" value="UTF-8">'
    echo '<input type="hidden" name="oe" value="UTF-8">'
    echo '<input type="hidden" name="domains" value="tcl.tk">'
    echo '<input type="hidden" name="sitesearch" value="tcl.tk">'
    echo '</FORM></div>'
    echo '<!-- SiteSearch Google -->'
    echo '</td><td '
    echo '	    align="right"><p class="banner">Tcl/Tk 8.6 Manual</p></td></tr></table>'
    echo '	<DIV style="border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px"></DIV><table border="0" cellpadding="0" cellspacing="0" width="780">'
    echo '<tr><td>'
    echo '<DL class="keylist">'
    echo '<DT><A HREF="UserCmd/contents.htm">Tcl/Tk Applications</A></DT>'
    echo '<DD>The interpreters which implement Tcl and Tk.</DD>'
    echo '<DT><A HREF="TclCmd/contents.htm">Tcl Commands</A></DT>'
    echo '<DD>The commands which the <B>tclsh</B> interpreter implements.</DD>'
    echo '<DT><A HREF="TkCmd/contents.htm">Tk Commands</A></DT>'
    echo '<DD>The additional commands which the <B>wish</B> interpreter implements.</DD>'
    echo '<DT><A HREF="ItclCmd/contents.htm">[incr Tcl] Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the [incr Tcl] package.</DD>'
    echo '<DT><A HREF="SqliteCmd/contents.htm">SQLite Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the SQLite package.</DD>'
    echo '<DT><A HREF="TdbcCmd/contents.htm">TDBC Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the TDBC package.</DD>'
    echo '<DT><A HREF="TdbcmysqlCmd/contents.htm">tdbc::mysql Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the tdbc::mysql package.</DD>'
    echo '<DT><A HREF="TdbcodbcCmd/contents.htm">tdbc::odbc Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the tdbc::odbc package.</DD>'
    echo '<DT><A HREF="TdbcpostgresCmd/contents.htm">tdbc::postgres Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the tdbc::postgres package.</DD>'
    echo '<DT><A HREF="TdbcsqliteCmd/contents.htm">tdbc::sqlite3 Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the tdbc::sqlite3 package.</DD>'
    echo '<DT><A HREF="ThreadCmd/contents.htm">Thread Package Commands</A></DT>'
    echo '<DD>The additional commands provided by the Thread package.</DD>'
    echo '<DT><A HREF="TclLib/contents.htm">Tcl Library</A></DT>'
    echo '<DD>The C functions which a Tcl extended C program may use.</DD>'
    echo '<DT><A HREF="TkLib/contents.htm">Tk Library</A></DT>'
    echo '<DD>The additional C functions which a Tk extended C program may use.</DD>'
    echo '<DT><A HREF="ItclLib/contents.htm">[incr Tcl] Package Library</A></DT>'
    echo '<DD>The additional C functions provided by the [incr Tcl] package.</DD>'
    echo '<DT><A HREF="TdbcLib/contents.htm">TDBC Package Library</A></DT>'
    echo '<DD>The additional C functions provided by the TDBC package.</DD>'
    echo '<DT><A HREF="Keywords/contents.htm">Keywords</A>'
    echo '<DD>The keywords from the Tcl/Tk man pages.'
    echo '<!--'
    echo '<DT><A HREF="tutorial/tcltutorial.html">Tcl Tutorial</A></DT>'
    echo '<DD>Tutorial for Tcl features.</DD>'
    echo '-->'
    echo '</DL>'
    echo ''
    echo '<br clear="all" />'
    echo '<p align="center" class="footer">'
    echo '		    <small><b>'
    echo '		    This is the main Tcl Developer Xchange site,'
    echo '		    www.tcl-lang.org .'
    echo '		    </b></small>'
    echo '		&nbsp;&nbsp;'
    echo '<a href="/siteinfo.html">About this Site</a> |'
    echo '<a href="/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d"><span class="__cf_email__" data-cfemail="95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2">[email&#160;protected]</span></a>'
    echo '<br>'
    echo '<a href="/">Home</a> | '
    echo '<a href="/about/">About Tcl/Tk</a> |'
    echo '<a href="/software/tcltk/">Software</a> | '
    echo '<a href="/community/coreteam/">Core Development</a> |'
    echo '<a href="/community/">Community</a> |'
    echo '<a href="/doc/">Documentation</a>'
    echo '</p>'
    echo '</td></tr></table>'
    echo '<script data-cfasync="false" src="/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js" defer></script>'
    echo '</body>'
    echo '</html>'
} > "$output_file"
