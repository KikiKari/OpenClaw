// abstraction-provenance: {"artifact_sha256": "b0b5d523acfbd511c0da45969943395d270335896c3dbef2e69070eca0af1eef", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "java"}
// index.html — portiert nach java
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.io.PrintWriter;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;

public class IndexHtmlGenerator {

    public static void main(String[] args) {
        if (args.length != 1) {
            System.err.println("Usage: java IndexHtmlGenerator <output-file-path>");
            System.exit(1);
        }

        String outputPath = args[0];
        Path path = Paths.get(outputPath);

        try {
            String html = generateHtml();
            Files.writeString(path, html);
        } catch (IOException e) {
            System.err.println("Error writing file: " + e.getMessage());
            System.exit(2);
        }
    }

    private static String generateHtml() {
        StringBuilder sb = new StringBuilder();

        // DOCTYPE
        sb.append("<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\">\n");

        // HTML root
        sb.append("<html>\n");

        // HEAD
        sb.append("<head>\n");
        sb.append("\t<title>Tcl/Tk 8.6 Manual</title>\n");
        sb.append("\t<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n");
        sb.append("\t<link rel=\"stylesheet\" href=\"/devsite.css\" type=\"text/css\" media=\"all\">\n");
        sb.append("</head>\n");

        // BODY
        sb.append("<body bgcolor=\"white\" text=\"black\">\n");

        // Top table
        sb.append("\t<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n");
        sb.append("\t    <tr>\n");
        sb.append("\t    <td valign=\"top\" align=\"left\"><a href=\"/\"><img src=\"/images/plume.png\" width=\"60\" height=\"55\"\n");
        sb.append("border=\"0\" alt=\"Tcl Home\" /><img src=\"/images/Developer.gif\" width=\"355\" height=\"55\"\n");
        sb.append("border=\"0\" alt=\"Tcl Home\" title=\"Tcl Developer Xchange\" /></a></td>\n");
        sb.append("\t    <td valign=\"top\" align=\"right\"><a href=\"/siteinfo.html\"><font size=1>Hosted by</font></a><br><a href=\"http://www.ActiveState.com/products/tcl\"><img src=\"/images/aslogo.gif\"\n");
        sb.append("border=\"0\" alt=\"ActiveState\"\n");
        sb.append("title=\"This site is hosted by ActiveState\" /></a></td>\n");
        sb.append("\t    </tr>\n");
        sb.append("\t</table>\n");

        // Global navigation
        sb.append("    <div id=\"globalnav\"><ul>\n");
        sb.append("<li><a href=\"/\">HOME</a></li>\n");
        sb.append("<li><a href=\"/about/\">ABOUT TCL/TK</a></li>\n");
        sb.append("<li><a href=\"/software/tcltk/\">SOFTWARE</a></li>\n");
        sb.append("<li><a href=\"/community/coreteam/\">CORE DEVELOPMENT</a></li>\n");
        sb.append("<li><a href=\"/community/\">COMMUNITY</a></li>\n");
        sb.append("<li><a href=\"/doc/\" class=\"here\">DOCUMENTATION</a></li>\n");
        sb.append("</ul></div>\n");
        sb.append("<br clear=\"all\" />\n");

        // Top border
        sb.append("<DIV style=\"border-top: 2px solid #3163CE; width: 780px\"></DIV>\n");

        // Search and title table
        sb.append("<table border=\"0\" cellpadding=\"2\" cellspacing=\"0\" width=\"780\">\n");
        sb.append("\t    <tr><td align=\"left\" valign=\"middle\">\n");
        sb.append("<!-- SiteSearch Google -->\n");
        sb.append("\t<div style=\"display:table-cell; vertical-align:middle; margin:0px\">\n");
        sb.append("<FORM method=\"GET\" action=\"https://www.google.com/search\">\n");
        sb.append("<A HREF=\"https://www.google.com/\"><IMG src=\"/images/Search.gif\" border=\"0\"\n");
        sb.append("ALT=\"Google SiteSearch\" /></A>\n");
        sb.append("<INPUT TYPE=\"text\" name=\"q\" size=\"20\" maxlength=\"255\" value=\"\">\n");
        sb.append("<INPUT type=\"image\" value=\"submit\" name=\"btnG\" src=\"/images/Go.gif\">\n");
        sb.append("<input type=\"hidden\" name=\"ie\" value=\"UTF-8\">\n");
        sb.append("<input type=\"hidden\" name=\"oe\" value=\"UTF-8\">\n");
        sb.append("<input type=\"hidden\" name=\"domains\" value=\"tcl.tk\">\n");
        sb.append("<input type=\"hidden\" name=\"sitesearch\" value=\"tcl.tk\">\n");
        sb.append("</FORM></div>\n");
        sb.append("<!-- SiteSearch Google -->\n");
        sb.append("</td><td \n");
        sb.append("\t    align=\"right\"><p class=\"banner\">Tcl/Tk 8.6 Manual</p></td></tr></table>\n");

        // Yellow border
        sb.append("\t<DIV style=\"border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px\"></DIV>\n");

        // Main content table
        sb.append("<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">\n");
        sb.append("<tr><td>\n");
        sb.append("<DL class=\"keylist\">\n");

        // List items
        sb.append("<DT><A HREF=\"UserCmd/contents.htm\">Tcl/Tk Applications</A></DT>\n");
        sb.append("<DD>The interpreters which implement Tcl and Tk.</DD>\n");

        sb.append("<DT><A HREF=\"TclCmd/contents.htm\">Tcl Commands</A></DT>\n");
        sb.append("<DD>The commands which the <B>tclsh</B> interpreter implements.</DD>\n");

        sb.append("<DT><A HREF=\"TkCmd/contents.htm\">Tk Commands</A></DT>\n");
        sb.append("<DD>The additional commands which the <B>wish</B> interpreter implements.</DD>\n");

        sb.append("<DT><A HREF=\"ItclCmd/contents.htm\">[incr Tcl] Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the [incr Tcl] package.</DD>\n");

        sb.append("<DT><A HREF=\"SqliteCmd/contents.htm\">SQLite Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the SQLite package.</DD>\n");

        sb.append("<DT><A HREF=\"TdbcCmd/contents.htm\">TDBC Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the TDBC package.</DD>\n");

        sb.append("<DT><A HREF=\"TdbcmysqlCmd/contents.htm\">tdbc::mysql Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the tdbc::mysql package.</DD>\n");

        sb.append("<DT><A HREF=\"TdbcodbcCmd/contents.htm\">tdbc::odbc Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the tdbc::odbc package.</DD>\n");

        sb.append("<DT><A HREF=\"TdbcpostgresCmd/contents.htm\">tdbc::postgres Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the tdbc::postgres package.</DD>\n");

        sb.append("<DT><A HREF=\"TdbcsqliteCmd/contents.htm\">tdbc::sqlite3 Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the tdbc::sqlite3 package.</DD>\n");

        sb.append("<DT><A HREF=\"ThreadCmd/contents.htm\">Thread Package Commands</A></DT>\n");
        sb.append("<DD>The additional commands provided by the Thread package.</DD>\n");

        sb.append("<DT><A HREF=\"TclLib/contents.htm\">Tcl Library</A></DT>\n");
        sb.append("<DD>The C functions which a Tcl extended C program may use.</DD>\n");

        sb.append("<DT><A HREF=\"TkLib/contents.htm\">Tk Library</A></DT>\n");
        sb.append("<DD>The additional C functions which a Tk extended C program may use.</DD>\n");

        sb.append("<DT><A HREF=\"ItclLib/contents.htm\">[incr Tcl] Package Library</A></DT>\n");
        sb.append("<DD>The additional C functions provided by the [incr Tcl] package.</DD>\n");

        sb.append("<DT><A HREF=\"TdbcLib/contents.htm\">TDBC Package Library</A></DT>\n");
        sb.append("<DD>The additional C functions provided by the TDBC package.</DD>\n");

        sb.append("<DT><A HREF=\"Keywords/contents.htm\">Keywords</A>\n");
        sb.append("<DD>The keywords from the Tcl/Tk man pages.\n");
        sb.append("<!--\n");
        sb.append("<DT><A HREF=\"tutorial/tcltutorial.html\">Tcl Tutorial</A></DT>\n");
        sb.append("<DD>Tutorial for Tcl features.</DD>\n");
        sb.append("-->\n");

        sb.append("</DL>\n");

        sb.append("<br clear=\"all\" />\n");

        // Footer
        sb.append("<p align=\"center\" class=\"footer\">\n");
        sb.append("\t\t\t    <small><b>\n");
        sb.append("\t\t\t    This is the main Tcl Developer Xchange site,\n");
        sb.append("\t\t\t    www.tcl-lang.org .\n");
        sb.append("\t\t\t    </b></small>\n");
        sb.append("\t\t&nbsp;&nbsp;\n");
        sb.append("<a href=\"/siteinfo.html\">About this Site</a> |\n");
        sb.append("<a href=\"/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d\"><span class=\"__cf_email__\" data-cfemail=\"95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2\">[email&#160;protected]</span></a>\n");
        sb.append("<br>\n");
        sb.append("<a href=\"/\">Home</a> | \n");
        sb.append("<a href=\"/about/\">About Tcl/Tk</a> |\n");
        sb.append("<a href=\"/software/tcltk/\">Software</a> | \n");
        sb.append("<a href=\"/community/coreteam/\">Core Development</a> |\n");
        sb.append("<a href=\"/community/\">Community</a> |\n");
        sb.append("<a href=\"/doc/\">Documentation</a>\n");
        sb.append("</p>\n");

        sb.append("</td></tr></table>\n");

        // Cloudflare script
        sb.append("<script data-cfasync=\"false\" src=\"/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js\" defer></script></body></html>\n");

        return sb.toString();
    }
}
