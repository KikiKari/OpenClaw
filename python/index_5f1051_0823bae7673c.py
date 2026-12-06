#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "5ae81dbfacdcd9b855af2bfbfb60f18a8dac4bc281d7fd1c9e577a1c62121b40", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "python"}
# index.html — portiert nach python
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""
Generate the index.html file for the Tcl/Tk 8.6 Manual.
This script programmatically constructs the HTML structure and writes it to a file.
"""

import sys
from pathlib import Path


def generate_html():
    """Generate the HTML content as a string."""
    html_parts = []

    # DOCTYPE
    html_parts.append('<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN">')

    # <html> tag
    html_parts.append('<html>')

    # <head>
    html_parts.append('<head>')
    html_parts.append('\t<title>Tcl/Tk 8.6 Manual</title>')
    html_parts.append('\t<meta name="viewport" content="width=device-width, initial-scale=1">')
    html_parts.append('\t<link rel="stylesheet" href="/devsite.css" type="text/css" media="all">')
    html_parts.append('</head>')

    # <body>
    html_parts.append('<body bgcolor="white" text="black">')

    # Top table
    html_parts.append('\t<table border="0" cellpadding="0" cellspacing="0" width="780">')
    html_parts.append('\t    <tr>')
    html_parts.append('\t    <td valign="top" align="left"><a href="/"><img src="/images/plume.png" width="60" height="55"')
    html_parts.append('border="0" alt="Tcl Home" /><img src="/images/Developer.gif" width="355" height="55"')
    html_parts.append('border="0" alt="Tcl Home" title="Tcl Developer Xchange" /></a></td>')
    html_parts.append('\t    <td valign="top" align="right"><a href="/siteinfo.html"><font size=1>Hosted by</font></a><br><a href="http://www.ActiveState.com/products/tcl"><img src="/images/aslogo.gif"')
    html_parts.append('border="0" alt="ActiveState"')
    html_parts.append('title="This site is hosted by ActiveState" /></a></td>')
    html_parts.append('\t    </tr>')
    html_parts.append('\t</table>')

    # Global navigation
    html_parts.append('    <div id="globalnav"><ul>')
    html_parts.append('<li><a href="/">HOME</a></li>')
    html_parts.append('<li><a href="/about/">ABOUT TCL/TK</a></li>')
    html_parts.append('<li><a href="/software/tcltk/">SOFTWARE</a></li>')
    html_parts.append('<li><a href="/community/coreteam/">CORE DEVELOPMENT</a></li>')
    html_parts.append('<li><a href="/community/">COMMUNITY</a></li>')
    html_parts.append('<li><a href="/doc/" class="here">DOCUMENTATION</a></li>')
    html_parts.append('</ul></div>')
    html_parts.append('<br clear="all" />')

    # Top border
    html_parts.append('<DIV style="border-top: 2px solid #3163CE; width: 780px"></DIV>')

    # Search and title table
    html_parts.append('<table border="0" cellpadding="2" cellspacing="0" width="780">')
    html_parts.append('\t\t<tr><td align="left" valign="middle">')
    html_parts.append('<!-- SiteSearch Google -->')
    html_parts.append('\t<div style="display:table-cell; vertical-align:middle; margin:0px">')
    html_parts.append('<FORM method="GET" action="https://www.google.com/search">')
    html_parts.append('<A HREF="https://www.google.com/"><IMG src="/images/Search.gif" border="0"')
    html_parts.append('ALT="Google SiteSearch" /></A>')
    html_parts.append('<INPUT TYPE="text" name="q" size="20" maxlength="255" value="">')
    html_parts.append('<INPUT type="image" value="submit" name="btnG" src="/images/Go.gif">')
    html_parts.append('<input type="hidden" name="ie" value="UTF-8">')
    html_parts.append('<input type="hidden" name="oe" value="UTF-8">')
    html_parts.append('<input type="hidden" name="domains" value="tcl.tk">')
    html_parts.append('<input type="hidden" name="sitesearch" value="tcl.tk">')
    html_parts.append('</FORM></div>')
    html_parts.append('<!-- SiteSearch Google -->')
    html_parts.append('</td><td align="right"><p class="banner">Tcl/Tk 8.6 Manual</p></td></tr></table>')

    # Yellow border
    html_parts.append('\t<DIV style="border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px"></DIV>')

    # Main content table
    html_parts.append('<table border="0" cellpadding="0" cellspacing="0" width="780">')
    html_parts.append('<tr><td>')

    # Key list
    html_parts.append('<DL class="keylist">')
    html_parts.append('<DT><A HREF="UserCmd/contents.htm">Tcl/Tk Applications</A></DT>')
    html_parts.append('<DD>The interpreters which implement Tcl and Tk.</DD>')
    html_parts.append('<DT><A HREF="TclCmd/contents.htm">Tcl Commands</A></DT>')
    html_parts.append('<DD>The commands which the <B>tclsh</B> interpreter implements.</DD>')
    html_parts.append('<DT><A HREF="TkCmd/contents.htm">Tk Commands</A></DT>')
    html_parts.append('<DD>The additional commands which the <B>wish</B> interpreter implements.</DD>')
    html_parts.append('<DT><A HREF="ItclCmd/contents.htm">[incr Tcl] Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the [incr Tcl] package.</DD>')
    html_parts.append('<DT><A HREF="SqliteCmd/contents.htm">SQLite Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the SQLite package.</DD>')
    html_parts.append('<DT><A HREF="TdbcCmd/contents.htm">TDBC Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the TDBC package.</DD>')
    html_parts.append('<DT><A HREF="TdbcmysqlCmd/contents.htm">tdbc::mysql Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the tdbc::mysql package.</DD>')
    html_parts.append('<DT><A HREF="TdbcodbcCmd/contents.htm">tdbc::odbc Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the tdbc::odbc package.</DD>')
    html_parts.append('<DT><A HREF="TdbcpostgresCmd/contents.htm">tdbc::postgres Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the tdbc::postgres package.</DD>')
    html_parts.append('<DT><A HREF="TdbcsqliteCmd/contents.htm">tdbc::sqlite3 Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the tdbc::sqlite3 package.</DD>')
    html_parts.append('<DT><A HREF="ThreadCmd/contents.htm">Thread Package Commands</A></DT>')
    html_parts.append('<DD>The additional commands provided by the Thread package.</DD>')
    html_parts.append('<DT><A HREF="TclLib/contents.htm">Tcl Library</A></DT>')
    html_parts.append('<DD>The C functions which a Tcl extended C program may use.</DD>')
    html_parts.append('<DT><A HREF="TkLib/contents.htm">Tk Library</A></DT>')
    html_parts.append('<DD>The additional C functions which a Tk extended C program may use.</DD>')
    html_parts.append('<DT><A HREF="ItclLib/contents.htm">[incr Tcl] Package Library</A></DT>')
    html_parts.append('<DD>The additional C functions provided by the [incr Tcl] package.</DD>')
    html_parts.append('<DT><A HREF="TdbcLib/contents.htm">TDBC Package Library</A></DT>')
    html_parts.append('<DD>The additional C functions provided by the TDBC package.</DD>')
    html_parts.append('<DT><A HREF="Keywords/contents.htm">Keywords</A>')
    html_parts.append('<DD>The keywords from the Tcl/Tk man pages.')
    html_parts.append('<!--')
    html_parts.append('<DT><A HREF="tutorial/tcltutorial.html">Tcl Tutorial</A></DT>')
    html_parts.append('<DD>Tutorial for Tcl features.</DD>')
    html_parts.append('-->')
    html_parts.append('</DL>')

    html_parts.append('<br clear="all" />')

    # Footer
    html_parts.append('<p align="center" class="footer">')
    html_parts.append('\t\t\t\t<small><b>')
    html_parts.append('\t\t\t\tThis is the main Tcl Developer Xchange site,')
    html_parts.append('\t\t\t\twww.tcl-lang.org .')
    html_parts.append('\t\t\t\t</b></small>')
    html_parts.append('\t\t&nbsp;&nbsp;')
    html_parts.append('<a href="/siteinfo.html">About this Site</a> |')
    html_parts.append('<a href="/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d"><span class="__cf_email__" data-cfemail="95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2">[email&#160;protected]</span></a>')
    html_parts.append('<br>')
    html_parts.append('<a href="/">Home</a> |')
    html_parts.append('<a href="/about/">About Tcl/Tk</a> |')
    html_parts.append('<a href="/software/tcltk/">Software</a> |')
    html_parts.append('<a href="/community/coreteam/">Core Development</a> |')
    html_parts.append('<a href="/community/">Community</a> |')
    html_parts.append('<a href="/doc/">Documentation</a>')
    html_parts.append('</p>')

    html_parts.append('</td></tr></table>')

    # Cloudflare email decode script
    html_parts.append('<script data-cfasync="false" src="/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js" defer></script>')

    # Close tags
    html_parts.append('</body>')
    html_parts.append('</html>')

    return '\n'.join(html_parts)


def main():
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <output_file>", file=sys.stderr)
        sys.exit(1)

    output_path = Path(sys.argv[1])
    try:
        output_path.parent.mkdir(parents=True, exist_ok=True)
        html_content = generate_html()
        output_path.write_text(html_content, encoding='utf-8')
    except Exception as e:
        print(f"Error writing file: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
