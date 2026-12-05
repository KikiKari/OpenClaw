// abstraction-provenance: {"artifact_sha256": "cf0ae0c789a4d7020dd20ef2ab9d89ca2e3997ad429665495030b143351528f3", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "cpp"}
// index.html — portiert nach cpp
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>

void generateIndexHtml(std::ostream& out) {
    out << "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\">\n";
    out << "<html>\n";
    out << "<head>\n";
    out << "\t<title>Tcl/Tk 8.6 Manual</title>\n";
    out << "\t<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n";
    out << "\t<link rel=\"stylesheet\" href=\"/devsite.css\" type=\"text/css\" media=\"all\">\n";
    out << "</head>\n";
    out << "<body bgcolor=\"white\" text=\"black\">\n";
    out << "\n";
    out << "\t<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n";
    out << "\t    <tr>\n";
    out << "\t    <td valign=\"top\" align=\"left\"><a href=\\\"/\\\"><img src=\\\"/images/plume.png\\\" width=\\\"60\\\" height=\\\"55\\\"\n";
    out << "\tborder=\\\"0\\\" alt=\\\"Tcl Home\\\" /><img src=\\\"/images/Developer.gif\\\" width=\\\"355\\\" height=\\\"55\\\"\n";
    out << "\tborder=\\\"0\\\" alt=\\\"Tcl Home\\\" title=\\\"Tcl Developer Xchange\\\" /></a></td>\n";
    out << "\t    <td valign=\"top\" align=\\\"right\\\"><a href=\\\"/siteinfo.html\\\"><font size=1>Hosted by</font></a><br><a href=\\\"http://www.ActiveState.com/products/tcl\\\"><img src=\\\"/images/aslogo.gif\\\"\n";
    out << "\tborder=\\\"0\\\" alt=\\\"ActiveState\\\"\n";
    out << "\ttitle=\\\"This site is hosted by ActiveState\\\" /></a></td>\n";
    out << "\t    </tr>\n";
    out << "\t</table>\n";
    out << "    <div id=\\\"globalnav\\\"><ul>\n";
    out << "<li><a href=\\\"/\\\">HOME</a></li>\n";
    out << "<li><a href=\\\"/about/\\\">ABOUT TCL/TK</a></li>\n";
    out << "<li><a href=\\\"/software/tcltk/\\\">SOFTWARE</a></li>\n";
    out << "<li><a href=\\\"/community/coreteam/\\\">CORE DEVELOPMENT</a></li>\n";
    out << "<li><a href=\\\"/community/\\\">COMMUNITY</a></li>\n";
    out << "<li><a href=\\\"/doc/\\\" class=\\\"here\\\">DOCUMENTATION</a></li>\n";
    out << "</ul></div>\n";
    out << "<br clear=\\\"all\\\" />\n";
    out << "<DIV style=\\\"border-top: 2px solid #3163CE; width: 780px\\\"></DIV>\n";
    out << "<table border=\\\"0\\\" cellpadding=\\\"2\\\" cellspacing=\\\"0\\\" width=\\\"780\\\">\n";
    out << "\t\t    <tr><td align=\\\"left\\\" valign=\\\"middle\\\">\n";
    out << "<!-- SiteSearch Google -->\n";
    out << "\t<div style=\\\"display:table-cell; vertical-align:middle; margin:0px\\\">\n";
    out << "<FORM method=\\\"GET\\\" action=\\\"https://www.google.com/search\\\">\n";
    out << "<A HREF=\\\"https://www.google.com/\\\"><IMG src=\\\"/images/Search.gif\\\" border=\\\"0\\\"\n";
    out << "ALT=\\\"Google SiteSearch\\\" /></A>\n";
    out << "<INPUT TYPE=\\\"text\\\" name=\\\"q\\\" size=\\\"20\\\" maxlength=\\\"255\\\" value=\\\"\\\">\n";
    out << "<INPUT type=\\\"image\\\" value=\\\"submit\\\" name=\\\"btnG\\\" src=\\\"/images/Go.gif\\\">\n";
    out << "<input type=\\\"hidden\\\" name=\\\"ie\\\" value=\\\"UTF-8\\\">\n";
    out << "<input type=\\\"hidden\\\" name=\\\"oe\\\" value=\\\"UTF-8\\\">\n";
    out << "<input type=\\\"hidden\\\" name=\\\"domains\\\" value=\\\"tcl.tk\\\">\n";
    out << "<input type=\\\"hidden\\\" name=\\\"sitesearch\\\" value=\\\"tcl.tk\\\">\n";
    out << "</FORM></div>\n";
    out << "<!-- SiteSearch Google -->\n";
    out << "</td><td \n";
    out << "\t\talign=\\\"right\\\"><p class=\\\"banner\\\">Tcl/Tk 8.6 Manual</p></td></tr></table>\n";
    out << "\t<DIV style=\\\"border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px\\\"></DIV><table border=\\\"0\\\" cellpadding=\\\"0\\\" cellspacing=\\\"0\\\" width=\\\"780\\\">\n";
    out << "<tr><td>\n";
    out << "<DL class=\\\"keylist\\\">\n";
    out << "<DT><A HREF=\\\"UserCmd/contents.htm\\\">Tcl/Tk Applications</A></DT>\n";
    out << "<DD>The interpreters which implement Tcl and Tk.</DD>\n";
    out << "<DT><A HREF=\\\"TclCmd/contents.htm\\\">Tcl Commands</A></DT>\n";
    out << "<DD>The commands which the <B>tclsh</B> interpreter implements.</DD>\n";
    out << "<DT><A HREF=\\\"TkCmd/contents.htm\\\">Tk Commands</A></DT>\n";
    out << "<DD>The additional commands which the <B>wish</B> interpreter implements.</DD>\n";
    out << "<DT><A HREF=\\\"ItclCmd/contents.htm\\\">[incr Tcl] Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the [incr Tcl] package.</DD>\n";
    out << "<DT><A HREF=\\\"SqliteCmd/contents.htm\\\">SQLite Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the SQLite package.</DD>\n";
    out << "<DT><A HREF=\\\"TdbcCmd/contents.htm\\\">TDBC Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the TDBC package.</DD>\n";
    out << "<DT><A HREF=\\\"TdbcmysqlCmd/contents.htm\\\">tdbc::mysql Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the tdbc::mysql package.</DD>\n";
    out << "<DT><A HREF=\\\"TdbcodbcCmd/contents.htm\\\">tdbc::odbc Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the tdbc::odbc package.</DD>\n";
    out << "<DT><A HREF=\\\"TdbcpostgresCmd/contents.htm\\\">tdbc::postgres Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the tdbc::postgres package.</DD>\n";
    out << "<DT><A HREF=\\\"TdbcsqliteCmd/contents.htm\\\">tdbc::sqlite3 Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the tdbc::sqlite3 package.</DD>\n";
    out << "<DT><A HREF=\\\"ThreadCmd/contents.htm\\\">Thread Package Commands</A></DT>\n";
    out << "<DD>The additional commands provided by the Thread package.</DD>\n";
    out << "<DT><A HREF=\\\"TclLib/contents.htm\\\">Tcl Library</A></DT>\n";
    out << "<DD>The C functions which a Tcl extended C program may use.</DD>\n";
    out << "<DT><A HREF=\\\"TkLib/contents.htm\\\">Tk Library</A></DT>\n";
    out << "<DD>The additional C functions which a Tk extended C program may use.</DD>\n";
    out << "<DT><A HREF=\\\"ItclLib/contents.htm\\\">[incr Tcl] Package Library</A></DT>\n";
    out << "<DD>The additional C functions provided by the [incr Tcl] package.</DD>\n";
    out << "<DT><A HREF=\\\"TdbcLib/contents.htm\\\">TDBC Package Library</A></DT>\n";
    out << "<DD>The additional C functions provided by the TDBC package.</DD>\n";
    out << "<DT><A HREF=\\\"Keywords/contents.htm\\\">Keywords</A>\n";
    out << "<DD>The keywords from the Tcl/Tk man pages.\n";
    out << "<!--\n";
    out << "<DT><A HREF=\\\"tutorial/tcltutorial.html\\\">Tcl Tutorial</A></DT>\n";
    out << "<DD>Tutorial for Tcl features.</DD>\n";
    out << "-->\n";
    out << "</DL>\n";
    out << "\n";
    out << "<br clear=\\\"all\\\" />\n";
    out << "<p align=\\\"center\\\" class=\\\"footer\\\">\n";
    out << "\t\t\t    <small><b>\n";
    out << "\t\t\t    This is the main Tcl Developer Xchange site,\n";
    out << "\t\t\t    www.tcl-lang.org .\n";
    out << "\t\t\t    </b></small>\n";
    out << "\t\t&nbsp;&nbsp;\n";
    out << "<a href=\\\"/siteinfo.html\\\">About this Site</a> |\n";
    out << "<a href=\\\"/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d\\\"><span class=\\\"__cf_email__\\\" data-cfemail=\\\"95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2\\\">[email&#160;protected]</span></a>\n";
    out << "<br>\n";
    out << "<a href=\\\"/\\\">Home</a> | \n";
    out << "<a href=\\\"/about/\\\">About Tcl/Tk</a> |\n";
    out << "<a href=\\\"/software/tcltk/\\\">Software</a> | \n";
    out << "<a href=\\\"/community/coreteam/\\\">Core Development</a> |\n";
    out << "<a href=\\\"/community/\\\">Community</a> |\n";
    out << "<a href=\\\"/doc/\\\">Documentation</a>\n";
    out << "</p>\n";
    out << "</td></tr></table><script data-cfasync=\\\"false\\\" src=\\\"/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js\\\" defer></script></body></html>\n";
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " <output_file>\n";
        return 1;
    }

    std::ofstream out(argv[1]);
    if (!out) {
        std::cerr << "Error: Cannot open file '" << argv[1] << "' for writing.\n";
        return 1;
    }

    generateIndexHtml(out);
    out.close();

    return 0;
}
