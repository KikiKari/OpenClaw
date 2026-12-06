// abstraction-provenance: {"artifact_sha256": "cc30f1b4bb61fbfd51025fed4b01e44bfe502084db6c2fdb9a3bc354e259fbc5", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "c"}
// index.html — portiert nach c
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void write_html(FILE *out) {
    fprintf(out, "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\">\n");
    fprintf(out, "<html>\n");
    fprintf(out, "<head>\n");
    fprintf(out, "\t<title>Tcl/Tk 8.6 Manual</title>\n");
    fprintf(out, "\t<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n");
    fprintf(out, "\t<link rel=\"stylesheet\" href=\"/devsite.css\" type=\"text/css\" media=\"all\">\n");
    fprintf(out, "</head>\n");
    fprintf(out, "<body bgcolor=\"white\" text=\"black\">\n\n");

    fprintf(out, "\t<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n");
    fprintf(out, "\t    <tr>\n");
    fprintf(out, "\t    <td valign=\"top\" align=\"left\"><a href=\"/\"><img src=\"/images/plume.png\" width=\"60\" height=\"55\"\n");
    fprintf(out, "border=\"0\" alt=\"Tcl Home\" /><img src=\"/images/Developer.gif\" width=\"355\" height=\"55\"\n");
    fprintf(out, "border=\"0\" alt=\"Tcl Home\" title=\"Tcl Developer Xchange\" /></a></td>\n");
    fprintf(out, "\t    <td valign=\"top\" align=\"right\"><a href=\"/siteinfo.html\"><font size=1>Hosted by</font></a><br><a href=\"http://www.ActiveState.com/products/tcl\"><img src=\"/images/aslogo.gif\"\n");
    fprintf(out, "border=\"0\" alt=\"ActiveState\"\n");
    fprintf(out, "title=\"This site is hosted by ActiveState\" /></a></td>\n");
    fprintf(out, "\t    </tr>\n");
    fprintf(out, "\t</table>\n");

    fprintf(out, "    <div id=\"globalnav\"><ul>\n");
    fprintf(out, "<li><a href=\"/\">HOME</a></li>\n");
    fprintf(out, "<li><a href=\"/about/\">ABOUT TCL/TK</a></li>\n");
    fprintf(out, "<li><a href=\"/software/tcltk/\">SOFTWARE</a></li>\n");
    fprintf(out, "<li><a href=\"/community/coreteam/\">CORE DEVELOPMENT</a></li>\n");
    fprintf(out, "<li><a href=\"/community/\">COMMUNITY</a></li>\n");
    fprintf(out, "<li><a href=\"/doc/\" class=\"here\">DOCUMENTATION</a></li>\n");
    fprintf(out, "</ul></div>\n");
    fprintf(out, "<br clear=\"all\" />\n");

    fprintf(out, "<DIV style=\"border-top: 2px solid #3163CE; width: 780px\"></DIV>\n");

    fprintf(out, "<table border=\"0\" cellpadding=\"2\" cellspacing=\"0\" width=\"780\">\n");
    fprintf(out, "\t\t<tr><td align=\"left\" valign=\"middle\">\n");
    fprintf(out, "<!-- SiteSearch Google -->\n");
    fprintf(out, "\t<div style=\"display:table-cell; vertical-align:middle; margin:0px\">\n");
    fprintf(out, "<FORM method=\"GET\" action=\"https://www.google.com/search\">\n");
    fprintf(out, "<A HREF=\"https://www.google.com/\"><IMG src=\"/images/Search.gif\" border=\"0\"\n");
    fprintf(out, "ALT=\"Google SiteSearch\" /></A>\n");
    fprintf(out, "<INPUT TYPE=\"text\" name=\"q\" size=\"20\" maxlength=\"255\" value=\"\">\n");
    fprintf(out, "<INPUT type=\"image\" value=\"submit\" name=\"btnG\" src=\"/images/Go.gif\">\n");
    fprintf(out, "<input type=\"hidden\" name=\"ie\" value=\"UTF-8\">\n");
    fprintf(out, "<input type=\"hidden\" name=\"oe\" value=\"UTF-8\">\n");
    fprintf(out, "<input type=\"hidden\" name=\"domains\" value=\"tcl.tk\">\n");
    fprintf(out, "<input type=\"hidden\" name=\"sitesearch\" value=\"tcl.tk\">\n");
    fprintf(out, "</FORM></div>\n");
    fprintf(out, "<!-- SiteSearch Google -->\n");
    fprintf(out, "</td><td \n");
    fprintf(out, "\t    align=\"right\"><p class=\"banner\">Tcl/Tk 8.6 Manual</p></td></tr></table>\n");

    fprintf(out, "\t<DIV style=\"border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px\"></DIV>\n");

    fprintf(out, "<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n");
    fprintf(out, "<tr><td>\n");
    fprintf(out, "<DL class=\"keylist\">\n");

    const char *items[] = {
        "UserCmd/contents.htm|Tcl/Tk Applications|The interpreters which implement Tcl and Tk.",
        "TclCmd/contents.htm|Tcl Commands|The commands which the <B>tclsh</B> interpreter implements.",
        "TkCmd/contents.htm|Tk Commands|The additional commands which the <B>wish</B> interpreter implements.",
        "ItclCmd/contents.htm|[incr Tcl] Package Commands|The additional commands provided by the [incr Tcl] package.",
        "SqliteCmd/contents.htm|SQLite Package Commands|The additional commands provided by the SQLite package.",
        "TdbcCmd/contents.htm|TDBC Package Commands|The additional commands provided by the TDBC package.",
        "TdbcmysqlCmd/contents.htm|tdbc::mysql Package Commands|The additional commands provided by the tdbc::mysql package.",
        "TdbcodbcCmd/contents.htm|tdbc::odbc Package Commands|The additional commands provided by the tdbc::odbc package.",
        "TdbcpostgresCmd/contents.htm|tdbc::postgres Package Commands|The additional commands provided by the tdbc::postgres package.",
        "TdbcsqliteCmd/contents.htm|tdbc::sqlite3 Package Commands|The additional commands provided by the tdbc::sqlite3 package.",
        "ThreadCmd/contents.htm|Thread Package Commands|The additional commands provided by the Thread package.",
        "TclLib/contents.htm|Tcl Library|The C functions which a Tcl extended C program may use.",
        "TkLib/contents.htm|Tk Library|The additional C functions which a Tk extended C program may use.",
        "ItclLib/contents.htm|[incr Tcl] Package Library|The additional C functions provided by the [incr Tcl] package.",
        "TdbcLib/contents.htm|TDBC Package Library|The additional C functions provided by the TDBC package.",
        "Keywords/contents.htm|Keywords|The keywords from the Tcl/Tk man pages."
    };

    size_t n_items = sizeof(items) / sizeof(items[0]);
    for (size_t i = 0; i < n_items; i++) {
        char *item = strdup(items[i]);
        char *p = strchr(item, '|');
        if (!p) { free(item); continue; }
        *p = '\0';
        const char *href = item;
        const char *title = p + 1;
        p = strchr(title, '|');
        if (!p) { free(item); continue; }
        *p = '\0';
        const char *desc = p + 1;

        fprintf(out, "<DT><A HREF=\"%s\">%s</A></DT>\n", href, title);
        fprintf(out, "<DD>%s</DD>\n", desc);
        free(item);
    }

    fprintf(out, "<DT><A HREF=\"Keywords/contents.htm\">Keywords</A>\n");
    fprintf(out, "<DD>The keywords from the Tcl/Tk man pages.\n");
    fprintf(out, "<!--\n");
    fprintf(out, "<DT><A HREF=\"tutorial/tcltutorial.html\">Tcl Tutorial</A></DT>\n");
    fprintf(out, "<DD>Tutorial for Tcl features.</DD>\n");
    fprintf(out, "-->\n");
    fprintf(out, "</DL>\n\n");

    fprintf(out, "<br clear=\"all\" />\n");
    fprintf(out, "<p align=\"center\" class=\"footer\">\n");
    fprintf(out, "\t\t\t\t<small><b>\n");
    fprintf(out, "\t\t\t\tThis is the main Tcl Developer Xchange site,\n");
    fprintf(out, "\t\t\t\twww.tcl-lang.org .\n");
    fprintf(out, "\t\t\t\t</b></small>\n");
    fprintf(out, "\t\t&nbsp;&nbsp;\n");
    fprintf(out, "<a href=\"/siteinfo.html\">About this Site</a> |\n");
    fprintf(out, "<a href=\"/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d\"><span class=\"__cf_email__\" data-cfemail=\"95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2\">[email&#160;protected]</span></a>\n");
    fprintf(out, "<br>\n");
    fprintf(out, "<a href=\"/\">Home</a> | \n");
    fprintf(out, "<a href=\"/about/\">About Tcl/Tk</a> |\n");
    fprintf(out, "<a href=\"/software/tcltk/\">Software</a> | \n");
    fprintf(out, "<a href=\"/community/coreteam/\">Core Development</a> |\n");
    fprintf(out, "<a href=\"/community/\">Community</a> |\n");
    fprintf(out, "<a href=\"/doc/\">Documentation</a>\n");
    fprintf(out, "</p>\n");

    fprintf(out, "</td></tr></table>\n");
    fprintf(out, "<script data-cfasync=\"false\" src=\"/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js\" defer></script></body></html>\n");
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s <output_file>\n", argv[0]);
        return 1;
    }

    FILE *out = fopen(argv[1], "w");
    if (!out) {
        perror("fopen");
        return 1;
    }

    write_html(out);
    fclose(out);
    return 0;
}
