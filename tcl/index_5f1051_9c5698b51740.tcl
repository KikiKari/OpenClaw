#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "d0bf104fbd3df568ed240f0259c1fa6665a35ddaa77d069260678d88bd2647bd", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "tcl"}
# index.html — portiert nach tcl
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

# Generate index.html from Tcl 8.6
# Usage: ./generate_index.tcl > index.html

proc generateHeader {} {
    puts "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\">"
    puts "<html>"
    puts "<head>"
    puts "	<title>Tcl/Tk 8.6 Manual</title>"
    puts "	<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
    puts "	<link rel=\"stylesheet\" href=\"/devsite.css\" type=\"text/css\" media=\"all\">"
    puts "</head>"
    puts "<body bgcolor=\"white\" text=\"black\">"
}

proc generateHeaderTable {} {
    puts "\t<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">"
    puts "	    <tr>"
    puts "	    <td valign=\"top\" align=\"left\"><a href=\"/\"><img src=\"/images/plume.png\" width=\"60\" height=\"55\""
    puts "border=\"0\" alt=\"Tcl Home\" /><img src=\"/images/Developer.gif\" width=\"355\" height=\"55\""
    puts "border=\"0\" alt=\"Tcl Home\" title=\"Tcl Developer Xchange\" /></a></td>"
    puts "	    <td valign=\"top\" align=\"right\"><a href=\"/siteinfo.html\"><font size=1>Hosted by</font></a><br><a href=\"http://www.ActiveState.com/products/tcl\"><img src=\"/images/aslogo.gif\""
    puts "border=\"0\" alt=\"ActiveState\""
    puts "title=\"This site is hosted by ActiveState\" /></a></td>"
    puts "	    </tr>"
    puts "	</table>"
}

proc generateGlobalNav {} {
    puts "    <div id=\"globalnav\"><ul>"
    puts "<li><a href=\"/\">HOME</a></li>"
    puts "<li><a href=\"/about/\">ABOUT TCL/TK</a></li>"
    puts "<li><a href=\"/software/tcltk/\">SOFTWARE</a></li>"
    puts "<li><a href=\"/community/coreteam/\">CORE DEVELOPMENT</a></li>"
    puts "<li><a href=\"/community/\">COMMUNITY</a></li>"
    puts "<li><a href=\"/doc/\" class=\"here\">DOCUMENTATION</a></li>"
    puts "</ul></div>"
    puts "<br clear=\"all\" />"
}

proc generateSearchBar {} {
    puts "<DIV style=\"border-top: 2px solid #3163CE; width: 780px\"></DIV>"
    puts "<table border=\"0\" cellpadding=\"2\" cellspacing=\"0\" width=\"780\">"
    puts "	    <tr><td align=\"left\" valign=\"middle\">"
    puts "<!-- SiteSearch Google -->"
    puts "	<div style=\"display:table-cell; vertical-align:middle; margin:0px\">"
    puts "<FORM method=\"GET\" action=\"https://www.google.com/search\">"
    puts "<A HREF=\"https://www.google.com/\"><IMG src=\"/images/Search.gif\" border=\"0\""
    puts "ALT=\"Google SiteSearch\" /></A>"
    puts "<INPUT TYPE=\"text\" name=\"q\" size=\"20\" maxlength=\"255\" value=\"\">"
    puts "<INPUT type=\"image\" value=\"submit\" name=\"btnG\" src=\"/images/Go.gif\">"
    puts "<input type=\"hidden\" name=\"ie\" value=\"UTF-8\">"
    puts "<input type=\"hidden\" name=\"oe\" value=\"UTF-8\">"
    puts "<input type=\"hidden\" name=\"domains\" value=\"tcl.tk\">"
    puts "<input type=\"hidden\" name=\"sitesearch\" value=\"tcl.tk\">"
    puts "</FORM></div>"
    puts "<!-- SiteSearch Google -->"
    puts "</td><td"
    puts "	    align=\"right\"><p class=\"banner\">Tcl/Tk 8.6 Manual</p></td></tr></table>"
    puts "	<DIV style=\"border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px\"></DIV>"
}

proc generateContent {} {
    puts "<table border=\"0\" cellpadding=\"0\" cellspacing=\"0\" width=\"780\">"
    puts "<tr><td>"
    puts "<DL class=\"keylist\">"
    
    set items {
        {UserCmd/contents.htm "Tcl/Tk Applications" "The interpreters which implement Tcl and Tk."}
        {TclCmd/contents.htm "Tcl Commands" "The commands which the <B>tclsh</B> interpreter implements."}
        {TkCmd/contents.htm "Tk Commands" "The additional commands which the <B>wish</B> interpreter implements."}
        {ItclCmd/contents.htm "[incr Tcl] Package Commands" "The additional commands provided by the [incr Tcl] package."}
        {SqliteCmd/contents.htm "SQLite Package Commands" "The additional commands provided by the SQLite package."}
        {TdbcCmd/contents.htm "TDBC Package Commands" "The additional commands provided by the TDBC package."}
        {TdbcmysqlCmd/contents.htm "tdbc::mysql Package Commands" "The additional commands provided by the tdbc::mysql package."}
        {TdbcodbcCmd/contents.htm "tdbc::odbc Package Commands" "The additional commands provided by the tdbc::odbc package."}
        {TdbcpostgresCmd/contents.htm "tdbc::postgres Package Commands" "The additional commands provided by the tdbc::postgres package."}
        {TdbcsqliteCmd/contents.htm "tdbc::sqlite3 Package Commands" "The additional commands provided by the tdbc::sqlite3 package."}
        {ThreadCmd/contents.htm "Thread Package Commands" "The additional commands provided by the Thread package."}
        {TclLib/contents.htm "Tcl Library" "The C functions which a Tcl extended C program may use."}
        {TkLib/contents.htm "Tk Library" "The additional C functions which a Tk extended C program may use."}
        {ItclLib/contents.htm "[incr Tcl] Package Library" "The additional C functions provided by the [incr Tcl] package."}
        {TdbcLib/contents.htm "TDBC Package Library" "The additional C functions provided by the TDBC package."}
        {Keywords/contents.htm "Keywords" "The keywords from the Tcl/Tk man pages."}
    }
    
    foreach item $items {
        lassign $item href title desc
        puts "<DT><A HREF=\"$href\">$title</A></DT>"
        puts "<DD>$desc</DD>"
    }
    
    puts "<DT><A HREF=\"Keywords/contents.htm\">Keywords</A>"
    puts "<DD>The keywords from the Tcl/Tk man pages."
    puts "<!--"
    puts "<DT><A HREF=\"tutorial/tcltutorial.html\">Tcl Tutorial</A></DT>"
    puts "<DD>Tutorial for Tcl features.</DD>"
    puts "-->"
    puts "</DL>"
    
    puts "<br clear=\"all\" />"
}

proc generateFooter {} {
    puts "<p align=\"center\" class=\"footer\">"
    puts "		    <small><b>"
    puts "		    This is the main Tcl Developer Xchange site,"
    puts "		    www.tcl-lang.org ."
    puts "		    </b></small>"
    puts "		&nbsp;&nbsp;"
    puts "<a href=\"/siteinfo.html\">About this Site</a> |"
    puts "<a href=\"/cdn-cgi/l/email-protection#7a0d1f18171b090e1f083a0e191657161b141d5415081d\"><span class=\"__cf_email__\" data-cfemail=\"95e2f0f7f8f4e6e1f0e7d5e1f6f9b8f9f4fbf2bbfae7f2\">[email&#160;protected]</span></a>"
    puts "<br>"
    puts "<a href=\"/\">Home</a> |"
    puts "<a href=\"/about/\">About Tcl/Tk</a> |"
    puts "<a href=\"/software/tcltk/\">Software</a> |"
    puts "<a href=\"/community/coreteam/\">Core Development</a> |"
    puts "<a href=\"/community/\">Community</a> |"
    puts "<a href=\"/doc/\">Documentation</a>"
    puts "</p>"
    puts "</td></tr></table>"
}

proc generateScripts {} {
    puts "<script data-cfasync=\"false\" src=\"/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js\" defer></script>"
}

proc generateBody {} {
    generateHeaderTable
    generateGlobalNav
    generateSearchBar
    generateContent
    generateFooter
}

# Main execution
generateHeader
puts "<body bgcolor=\"white\" text=\"black\">"
generateBody
generateScripts
puts "</body>"
puts "</html>"
