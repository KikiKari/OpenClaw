#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "2bd99c2bbaa2ed46dc2d90d798d3dffed7d69ac1394904e807335757135de12c", "source_sha256": "5f1051ecfd7f7a7dbdb89449a4e356b1ff5b7daa5e21e2c82defb13ede719988", "target_language": "perl6"}
# index.html — portiert nach perl6
# Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/tcl/index.html
# auch in: OpenClaw@gateway2:skills/scripting-utils/references/tcl/index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use v6;

# Helper function to generate HTML attributes
sub attr(%attrs) {
    %attrs.kv.map(-> $k, $v { "$k=\"$v\"" }).join(' ');
}

# Helper function to generate HTML tags
sub tag($name, @content = (), %attrs = {}) {
    my $attr-str = %attrs ?? ' ' ~ attr(%attrs) !! '';
    my $content-str = @content.join('');
    return "<$name$attr-str>$content-str</$name>";
}

# Generate the full HTML document
sub generate-index-html() {
    my @html = [
        '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN">',
        tag('html', [
            tag('head', [
                tag('title', ['Tcl/Tk 8.6 Manual']),
                tag('meta', [], name => 'viewport', content => 'width=device-width, initial-scale=1'),
                tag('link', [], rel => 'stylesheet', href => '/devsite.css', type => 'text/css', media => 'all')
            ]),
            tag('body', [
                # Header table
                tag('table', [
                    tag('tr', [
                        tag('td', [
                            tag('a', [
                                tag('img', [], src => '/images/plume.png', width => '60', height => '55', border => '0', alt => 'Tcl Home'),
                                tag('img', [], src => '/images/Developer.gif', width => '355', height => '55', border => '0', alt => 'Tcl Home', title => 'Tcl Developer Xchange')
                            ], href => '/')
                        ], valign => 'top', align => 'left'),
                        tag('td', [
                            tag('a', ['Hosted by'], href => '/siteinfo.html', size => '1'),
                            tag('br'),
                            tag('a', [
                                tag('img', [], src => '/images/aslogo.gif', border => '0', alt => 'ActiveState', title => 'This site is hosted by ActiveState')
                            ], href => 'http://www.ActiveState.com/products/tcl')
                        ], valign => 'top', align => 'right')
                    ])
                ], border => '0', cellpadding => '0', cellspacing => '0', width => '780'),
                
                # Global navigation
                tag('div', [
                    tag('ul', [
                        tag('li', [tag('a', ['HOME'], href => '/')]),
                        tag('li', [tag('a', ['ABOUT TCL/TK'], href => '/about/')]),
                        tag('li', [tag('a', ['SOFTWARE'], href => '/software/tcltk/')]),
                        tag('li', [tag('a', ['CORE DEVELOPMENT'], href => '/community/coreteam/')]),
                        tag('li', [tag('a', ['COMMUNITY'], href => '/community/')]),
                        tag('li', [tag('a', ['DOCUMENTATION'], href => '/doc/', class => 'here')])
                    ])
                ], id => 'globalnav'),
                
                tag('br', [], clear => 'all'),
                
                # Top border
                tag('DIV', [], style => 'border-top: 2px solid #3163CE; width: 780px'),
                
                # Search and title table
                tag('table', [
                    tag('tr', [
                        tag('td', [
                            # SiteSearch Google
                            tag('div', [
                                tag('FORM', [
                                    tag('A', [
                                        tag('IMG', [], src => '/images/Search.gif', border => '0', ALT => 'Google SiteSearch')
                                    ], HREF => 'https://www.google.com/'),
                                    tag('INPUT', [], TYPE => 'text', name => 'q', size => '20', maxlength => '255', value => ''),
                                    tag('INPUT', [], type => 'image', value => 'submit', name => 'btnG', src => '/images/Go.gif'),
                                    tag('input', [], type => 'hidden', name => 'ie', value => 'UTF-8'),
                                    tag('input', [], type => 'hidden', name => 'oe', value => 'UTF-8'),
                                    tag('input', [], type => 'hidden', name => 'domains', value => 'tcl.tk'),
                                    tag('input', [], type => 'hidden', name => 'sitesearch', value => 'tcl.tk')
                                ], method => 'GET', action => 'https://www.google.com/search')
                            ], style => 'display:table-cell; vertical-align:middle; margin:0px')
                            # End SiteSearch Google
                        ]),
                        tag('td', [
                            tag('p', ['Tcl/Tk 8.6 Manual'], class => 'banner')
                        ], align => 'right')
                    ])
                ], border => '0', cellpadding => '2', cellspacing => '0', width => '780'),
                
                # Bottom border
                tag('DIV', [], style => 'border-top: 1px solid #FFCE00; margin-bottom: 2px; width: 780px'),
                
                # Main content table
                tag('table', [
                    tag('tr', [
                        tag('td', [
                            tag('DL', [
                                tag('DT', [tag('A', ['Tcl/Tk Applications'], href => 'UserCmd/contents.htm')]),
                                tag('DD', ['The interpreters which implement Tcl and Tk.']),
                                
                                tag('DT', [tag('A', ['Tcl Commands'], href => 'TclCmd/contents.htm')]),
                                tag('DD', ['The commands which the ', tag('B', ['tclsh']), ' interpreter implements.']),
                                
                                tag('DT', [tag('A', ['Tk Commands'], href => 'TkCmd/contents.htm')]),
                                tag('DD', ['The additional commands which the ', tag('B', ['wish']), ' interpreter implements.']),
                                
                                tag('DT', [tag('A', ['[incr Tcl] Package Commands'], href => 'ItclCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the [incr Tcl] package.']),
                                
                                tag('DT', [tag('A', ['SQLite Package Commands'], href => 'SqliteCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the SQLite package.']),
                                
                                tag('DT', [tag('A', ['TDBC Package Commands'], href => 'TdbcCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the TDBC package.']),
                                
                                tag('DT', [tag('A', ['tdbc::mysql Package Commands'], href => 'TdbcmysqlCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the tdbc::mysql package.']),
                                
                                tag('DT', [tag('A', ['tdbc::odbc Package Commands'], href => 'TdbcodbcCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the tdbc::odbc package.']),
                                
                                tag('DT', [tag('A', ['tdbc::postgres Package Commands'], href => 'TdbcpostgresCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the tdbc::postgres package.']),
                                
                                tag('DT', [tag('A', ['tdbc::sqlite3 Package Commands'], href => 'TdbcsqliteCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the tdbc::sqlite3 package.']),
                                
                                tag('DT', [tag('A', ['Thread Package Commands'], href => 'ThreadCmd/contents.htm')]),
                                tag('DD', ['The additional commands provided by the Thread package.']),
                                
                                tag('DT', [tag('A', ['Tcl Library'], href => 'TclLib/contents.htm')]),
                                tag('DD', ['The C functions which a Tcl extended C program may use.']),
                                
                                tag('DT', [tag('A', ['Tk Library'], href => 'TkLib/contents.htm')]),
                                tag('DD', ['The additional C functions which a Tk extended C program may use.']),
                                
                                tag('DT', [tag('A', ['[incr Tcl] Package Library'], href => 'ItclLib/contents.htm')]),
                                tag('DD', ['The additional C functions provided by the [incr Tcl] package.']),
                                
                                tag('DT', [tag('A', ['TDBC Package Library'], href => 'TdbcLib/contents.htm')]),
                                tag('DD', ['The additional C functions provided by the TDBC package.']),
                                
                                tag('DT', [tag('A', ['Keywords'], href => 'Keywords/contents.htm')]),
                                tag('DD', ['The keywords from the Tcl/Tk man pages.'])
                                # Tutorial section is commented out in original
                            ], class => 'keylist'),
                            
                            tag('br', [], clear => 'all'),
                            
                            # Footer
                            tag('p', [
                                tag('small', [
                                    tag('b', [
                                        'This is the main Tcl Developer Xchange site, www.tcl-lang.org .'
                                    ])
                                ])
                            ], align => 'center', class => 'footer'),
                            
                            tag('a', ['About this Site'], href => '/siteinfo.html'),
                            ' | ',
                            tag('a', ['[email protected]'], href => '/siteinfo.html'),
                            tag('br'),
                            tag('a', ['Home'], href => '/'),
                            ' | ',
                            tag('a', ['About Tcl/Tk'], href => '/about/'),
                            ' | ',
                            tag('a', ['Software'], href => '/software/tcltk/'),
                            ' | ',
                            tag('a', ['Core Development'], href => '/community/coreteam/'),
                            ' | ',
                            tag('a', ['Community'], href => '/community/'),
                            ' | ',
                            tag('a', ['Documentation'], href => '/doc/')
                        ])
                    ])
                ], border => '0', cellpadding => '0', cellspacing => '0', width => '780'),
                
                # Cloudflare email decode script
                tag('script', [], 'data-cfasync' => 'false', src => '/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js', defer => 'defer')
            ], bgcolor => 'white', text => 'black')
        ])
    ];
    
    return @html.join("\n");
}

# Main execution
sub MAIN($filename = 'index.html') {
    my $html-content = generate-index-html();
    spurt($filename, $html-content);
}
