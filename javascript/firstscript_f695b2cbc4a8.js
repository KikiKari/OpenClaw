#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "de76e085a88d5589c834cf29d53b9876c461a5a2d9c7cd60c1ff83c3d6dbd074", "source_sha256": "4f983e18647beafe2b9b2b47b22a387ea65bb995eabb76e5206fc5b0ebb175d2", "target_language": "javascript"}
// firstscript.html — portiert nach javascript
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/firstscript.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/firstscript.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

// Get the directory name equivalent to __dirname in CommonJS
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

/**
 * Generates the HTML content for the Eggdrop Tcl Script documentation page.
 * This function builds the DOM structure programmatically instead of using a raw string.
 * @param {string} contentRoot - The relative path to the content root (e.g., "../")
 * @returns {string} The complete HTML document as a string.
 */
function generateHtml(contentRoot) {
  // Helper to create an element with attributes and children
  function createEl(tag, attrs = {}, children = []) {
    const el = { tag, attrs, children };
    return el;
  }

  // Helper to create a text node
  function text(str) {
    return { type: 'text', content: str };
  }

  // Helper to create a self-closing tag
  function selfClosing(tag, attrs = {}) {
    return { tag, attrs, children: [] };
  }

  // Helper to recursively convert our structure to a string
  function render(node) {
    if (node.type === 'text') {
      return node.content;
    }

    const attrs = Object.entries(node.attrs)
      .map(([key, val]) => {
        // Convert class array to string
        if (key === 'class' && Array.isArray(val)) {
          return `class="${val.join(' ')}"`;
        }
        return `${key}="${val}"`;
      })
      .join(' ');

    const openingTag = attrs ? `<${node.tag} ${attrs}>` : `<${node.tag}>`;
    const closingTag = `</${node.tag}>`;

    if (node.tag === 'meta' || node.tag === 'link' || node.tag === 'script') {
      // Self-closing tags for HTML5
      return openingTag.slice(0, -1) + ' />';
    }

    const innerContent = node.children.map(render).join('');
    return `${openingTag}${innerContent}${closingTag}`;
  }

  // Build the document structure
  const docType = '<!DOCTYPE html>';
  const html = createEl('html', { lang: 'en', 'data-content_root': contentRoot }, [
    createEl('head', [], [
      selfClosing('meta', { charset: 'utf-8' }),
      selfClosing('meta', { name: 'viewport', content: 'width=device-width, initial-scale=1.0' }),
      selfClosing('meta', { name: 'viewport', content: 'width=device-width, initial-scale=1' }),
      createEl('title', [], [
        text('Writing an Eggdrop Tcl Script &#8212; Eggdrop 1.10.1rc2 documentation')
      ]),
      createEl('link', { rel: 'stylesheet', type: 'text/css', href: `${contentRoot}_static/pygments.css?v=03e43079` }),
      createEl('link', { rel: 'stylesheet', type: 'text/css', href: `${contentRoot}_static/eggdrop.css?v=ab48a1b6` }),
      createEl('script', { src: `${contentRoot}_static/documentation_options.js?v=290de6c6` }),
      createEl('script', { src: `${contentRoot}_static/doctools.js?v=9bcbadda` }),
      createEl('script', { src: `${contentRoot}_static/sphinx_highlight.js?v=dc90522c` }),
      createEl('link', { rel: 'search', title: 'Search', href: `${contentRoot}search.html` }),
      createEl('link', { rel: 'next', title: 'Writing a Basic Eggdrop Module', href: 'module.html' }),
      createEl('link', { rel: 'prev', title: 'Sharing Userfiles', href: 'userfilesharing.html' })
    ]),
    createEl('body', [], [
      createEl('div', { class: 'header-wrapper', role: 'banner' }, [
        createEl('div', { class: 'header' }, [
          createEl('div', { class: 'headertitle' }, [
            createEl('a', { href: `${contentRoot}index.html` }, [
              text('Eggdrop 1.10.1rc2 documentation')
            ])
          ]),
          createEl('div', { class: 'rel', role: 'navigation', 'aria-label': 'related navigation' }, [
            createEl('a', { href: 'userfilesharing.html', title: 'Sharing Userfiles', accesskey: 'P' }, [
              text('previous')
            ]),
            text(' | '),
            createEl('a', { href: 'module.html', title: 'Writing a Basic Eggdrop Module', accesskey: 'N' }, [
              text('next')
            ])
          ])
        ])
      ]),
      createEl('div', { class: 'content-wrapper' }, [
        createEl('div', { class: 'content' }, [
          createEl('div', { class: 'sidebar' }, [
            createEl('h3', [], [text('Table of Contents')]),
            createEl('p', { class: 'caption', role: 'heading' }, [
              createEl('span', { class: 'caption-text' }, [text('Installing Eggdrop')])
            ]),
            createEl('ul', [], [
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}install/readme.html` }, [text('README')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}install/install.html` }, [text('Installing Eggdrop')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}install/upgrading.html` }, [text('Upgrading Eggdrop')])
              ])
            ]),
            createEl('p', { class: 'caption', role: 'heading' }, [
              createEl('span', { class: 'caption-text' }, [text('Using Eggdrop')])
            ]),
            createEl('ul', [], [
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/features.html` }, [text('Eggdrop Features')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/core.html` }, [text('Eggdrop Core Settings')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/partyline.html` }, [text('The Party Line')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/autoscripts.html` }, [text('Eggdrop Autoscripts')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/users.html` }, [text('Users and Flags')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/bans.html` }, [text('Bans, Invites, and Exempts')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/botnet.html` }, [text('Botnet Sharing and Linking')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/ipv6.html` }, [text('IPv6 support')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/tls.html` }, [text('TLS support')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/ircv3.html` }, [text('IRCv3 support')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/accounts.html` }, [text('Account tracking in Eggdrop')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/pbkdf2info.html` }, [text('Encryption/Hashing')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/python.html` }, [text('Using the Python Module')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/twitchinfo.html` }, [text('Twitch')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/tricks.html` }, [text('Advanced Tips')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/text-sub.html` }, [text('Textfile Substitutions')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/tcl-commands.html` }, [text('Eggdrop Tcl Commands')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/twitch-tcl-commands.html` }, [text('Eggdrop Twitch Tcl Commands')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}using/patch.html` }, [text('Patching Eggdrop')])
              ])
            ]),
            createEl('p', { class: 'caption', role: 'heading' }, [
              createEl('span', { class: 'caption-text' }, [text('Tutorials')])
            ]),
            createEl('ul', { class: 'current' }, [
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: 'setup.html' }, [text('Setting Up Eggdrop')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: 'firststeps.html' }, [text('Common First Steps')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: 'tlssetup.html' }, [text('Enabling TLS Security on Eggdrop')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: 'userfilesharing.html' }, [text('Sharing Userfiles')])
              ]),
              createEl('li', { class: 'toctree-l1 current' }, [
                createEl('a', { class: 'current reference internal', href: '#' }, [text('Writing an Eggdrop Tcl Script')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: 'module.html' }, [text('Writing a Basic Eggdrop Module')])
              ])
            ]),
            createEl('p', { class: 'caption', role: 'heading' }, [
              createEl('span', { class: 'caption-text' }, [text('Eggdrop Modules')])
            ]),
            createEl('ul', [], [
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}modules/index.html` }, [text('Eggdrop Module Information')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}modules/included.html` }, [text('Modules included with Eggdrop')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}modules/writing.html` }, [text('How to Write an Eggdrop Module')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}modules/internals.html` }, [text('Eggdrop Bind Internals')])
              ])
            ]),
            createEl('p', { class: 'caption', role: 'heading' }, [
              createEl('span', { class: 'caption-text' }, [text('About Eggdrop')])
            ]),
            createEl('ul', [], [
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}about/about.html` }, [text('About Eggdrop')])
              ]),
              createEl('li', { class: 'toctree-l1' }, [
                createEl('a', { class: 'reference internal', href: `${contentRoot}about/legal.html` }, [text('Boring legal stuff')])
              ])
            ]),
            createEl('div', { role: 'search' }, [
              createEl('h3', { style: 'margin-top: 1.5em;' }, [text('Search')]),
              createEl('form', { class: 'search', action: `${contentRoot}search.html`, method: 'get' }, [
                createEl('input', { type: 'text', name: 'q' }),
                createEl('input', { type: 'submit', value: 'Go' })
              ])
            ])
          ]),
          createEl('div', { class: 'document' }, [
            createEl('div', { class: 'documentwrapper' }, [
              createEl('div', { class: 'bodywrapper' }, [
                createEl('div', { class: 'body', role: 'main' }, [
                  createEl('section', { id: 'writing-an-eggdrop-tcl-script' }, [
                    createEl('h1', [], [
                      text('Writing an Eggdrop Tcl Script'),
                      createEl('a', { class: 'headerlink', href: '#writing-an-eggdrop-tcl-script', title: 'Link to this heading' }, [text('¶')])
                    ]),
                    text('So you want to write an Eggdrop Tcl script, but you don’t really know where to begin. This file will give you a very basic idea about what Eggdrop scripting is like, using a <em>very</em> simple script that may help you get started with your own scripts.'),
                    text('This guide assumes you know a bit about Eggdrops and IRC. You should have already installed Eggdrop. The bot should not be on any important or busy channels (development bots can be annoying if your script has bugs). If you plan on doing a lot of development, enable the .tcl and .set commands, and make sure nobody else has access to your bot. The .tcl and .set commands are helpful in debugging and testing your code.'),
                    text('First, read through the script. Very few commands are listed here intentionally, but as you want to develop more advanced scripts, you will definitely want to get familiar with the <a class="reference external" href="https://www.tcl.tk/man/tcl8.6/TclCmd/contents.htm">core Tcl language commands</a>, especially the string- and list-related commands, as well as Eggdrop’s own library of custom Tcl commands, located in <a class="reference external" href="https://docs.eggheads.org/using/tcl-commands.html">tcl-commands.doc</a>'),
                    text('If you have the .tcl command enabled, you can load a script by typing ‘.tcl source script/file.tcl’ to load it. Otherwise, add it to your config file like normal (examples to do so are at the bottom of the config file) and ‘.rehash’ or ‘.restart’ your bot.'),
                    text('Let’s look at a very basic example script that greets users as they join a channel:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('# GreetScript.tcl\n# Version: 1.0\n# Author: Geo &lt;geo@eggheads.org&gt;\n#\n# Description:\n# A simple script that greets users as they join a channel\n#\n### Config Section ###\n# How would you like the bot to gree users?\n# 0 - via public message to channel\n# 1 - via private message\nset pmsg 0\n# What message would you like to send to users when they join?\nset greetmsg "Hi! Welcome to the channel!"\n### DO NOT EDIT BELOW HERE UNLESS YOU KNOW WHAT YOU ARE DOING! ###\n\nbind join - * greet\n\nproc greet {nick uhost hand chan} {\n  global pmsg\n  global greetmsg\n  if {$pmsg} {\n    putserv "PRIVMSG $nick :$greetmsg"\n  } else {\n    putserv "PRIVMSG $chan :$greetmsg"\n  }\n}\n\nputlog "greetscript.tcl v1.0 by Geo"')
                        ])
                      ])
                    ]),
                    text('Whew! There’s a lot going on here. You’ll generally see scripts broken into a few key parts- the header, the config section, and the code section. Ok, let’s go over this piece by piece. First, the header of the script:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('# GreetScript.tcl\n# Version: 1.0\n# Author: Geo &lt;geo@eggheads.org&gt; or #eggdrop on Libera\n#\n# Description:\n# A simple script that greets users as they join a channel')
                        ])
                      ])
                    ]),
                    text('Any line prefixed by a # means it is comment, and thus ignored. You can type whatever you want, and it won’t matter. When writing scripts (especially if you want to give them to other people, it is good to use comments in the code to show what you’re doing. Here though, we use it to describe what the script is and, most importantly, who wrote it! Let’s give credit where credit is due, right? You may want to give users a way to contact you as well.'),
                    text('Next, let’s look at the configuration section:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('### Config Section ###\n# How would you like the bot to gree users?\n# 0 - via public message to channel\n# 1 - via private message\nset pmsg 0\n# What message would you like to send to users when they join?\nset greetmsg "Hi! Welcome to the channel!"\n### DO NOT EDIT BELOW HERE UNLESS YOU KNOW WHAT YOU ARE DOING! ###')
                        ])
                      ])
                    ]),
                    text('To make scripts easy to use, you’ll want to have a section that allows users to easily change the way the script operates, without having to edit the script itself. Here, we have two settings: one that controls which method the Eggdrop uses to greet a user, and a second with the message to greet the user with. Sure, we could hard-code that into the code section below, but in larger scripts that makes things harder to find, and also forces you to potentially have to make the same change multiple times in code. Why not make it simple and do it once, up top? Notice the settings do not have #s in front of them- they are variables that will be used by the script later on. And of course, the standard ominous warning not to change anything below!'),
                    text('Now, let’s look start to dissect the actual code!:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('bind join - * greet')
                        ])
                      ])
                    ]),
                    text('This is a bind. This sets up an action that Eggdrop will react to. You can read <a class="reference external" href="https://docs.eggheads.org/using/tcl-commands.html">all the binds that Eggdrop uses here.</a> Generally, we like to place all binds towards the top of the script so that they are together and easy to find. Now, let’s look at documentation of the bind join together.'),
                    createEl('table', { class: 'docutils align-default' }, [
                      createEl('thead', [], [
                        createEl('tr', { class: 'row-odd' }, [
                          createEl('th', { class: 'head', colspan: '2' }, [text('bind JOIN')])
                        ])
                      ]),
                      createEl('tbody', [], [
                        createEl('tr', { class: 'row-even' }, [
                          createEl('td', { colspan: '2' }, [text('bind join &lt;flags&gt; &lt;mask&gt; &lt;proc&gt;')])
                        ]),
                        createEl('tr', { class: 'row-odd' }, [
                          createEl('td', { colspan: '2' }, [text('procname &lt;nick&gt; &lt;user@host&gt; &lt;handle&gt; &lt;channel&gt;')])
                        ]),
                        createEl('tr', { class: 'row-even' }, [
                          createEl('td', { colspan: '2' }, [text('Description: triggered by someone joining the channel. The mask in the bind is matched against "#channel nick!user@host" and can contain wildcards.')])
                        ])
                      ])
                    ]),
                    text('So here, we can start to match the bind listed in the code to how it is described in the documentation. The first term after the bind command is ‘join’, showing that it is a join bind, which means the action we define here will take place each time a user joins a channel. The next term is ‘mask’, and it says it is in the form “#channel nick!user@host”. This is where we can start to refine exactly when this bind is triggered. If we want it to work for every person joining every channel Eggdrop is on, then a simple ‘*’ will suffice here- that will match everything. If we wanted this bind to only work in #foo, then the mask would be “#foo *”. If we wanted to greet users on every channel, but only those who are on AOL, the mask would be “* *!*@*.aol.com”. Finally the ‘proc’ argument is the name of the Tcl proc we want to call, where the code that actually <em>does stuff</em> is located.'),
                    text('So to sum up this line from the example script: When a user joins on any channel and with any hostmask, run the code located in proc ‘greet’.'),
                    text('Now that we told the Eggdrop what action to look for, we need to tell it what to do when that action occurs!:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('proc greet {nick uhost hand chan} {')
                        ])
                      ])
                    ]),
                    text('This is how we declare a Tcl proc. As we said above, this is where the magic happens. To set up the proc (this will look differently for different binds), lets refer back to the bind JOIN documentation. The second line shows <code class="docutils literal notranslate">procname &lt;nick&gt; &lt;user@host&gt; &lt;handle&gt; &lt;channel&gt;</code>. Eggdrop does a lot of stuff in the background when a bind is triggered, and this is telling you how Eggdrop will present that information to you. Here, Eggdrop is telling you it is going to pass the proc you created four variables: One that contains the nickname of the person who triggered the bind (in this case, the user who joined), the user@host of that user, the handle of that user (if the user has one on the bot), and the channel that the bind was triggered on.'),
                    text('So let’s say someone with the nickname Geo with a hostmask of <a class="reference external" href="mailto:awesome@aol.com">awesome@aol.com</a> joined #sexystuff and that person is not added to the bot as a user. Eggdrop will pass 4 values to the variables you set up in that proc: The first variable will get the value “Geo”, the second “<a class="reference external" href="mailto:awesome@aol.com">awesome@aol.com</a>”, the third “*”, and the fourth “#sexystuff”. (That third value was a trick, we didn’t talk about that- if the user is not added to the bot, handle will get a “*” as a value). Now, let’s use those variables!:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('global pmsg\nglobal greetmsg')
                        ])
                      ])
                    ]),
                    text('This is a simple one- because we’re using variables declared in the main body of the script (remember way up top?), we have to tell this proc to use that variable, not not create a new local variable for this proc.'),
                    text('And finally, let’s actually send a message to the user:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('if {pmsg}\n  putserv "PRIVMSG $nick :$greetmsg"\n} else {\n  putserv "PRIVMSG $chan :$greetmsg"\n}')
                        ])
                      ])
                    ]),
                    text('Here, we’re going to check if pmsg is true (any value that is not 0) and, if yes, send a private message to the user. If pmsg is not true (it is 0), then we will send the message to the channel. You can see that the first putserv message sends a PRIVMSG message to $nick - this is the nickname of the user that joined, and that Eggdrop stored for us in the first variable of the proc, which we called ‘nick’. The second putserv message will send a PRIVMSG message to the $chan - this is the channel the user joined, and that Eggdrop stored for us in the fourth variable of the proc, which we called ‘chan’.'),
                    text('And finally: get the credit you deserve when the script loads!:'),
                    createEl('div', { class: 'highlight-default notranslate' }, [
                      createEl('div', { class: 'highlight' }, [
                        createEl('pre', [], [
                          text('putlog "greetscript.tcl v1.0 by Geo"')
                        ])
                      ])
                    ]),
                    text('Like your variables at the top of the script, this line is not inside a Tcl proc and will execute when the script is loaded. You can put this or any other initialization code you want to run.'),
                    text('And there you have it- your first script! Take this, modify it and experiment. A few challenges for you:'),
                    createEl('ul', { class: 'simple' }, [
                      createEl('li', [], [text('How can you configure which channel it should run on, without hard-coding it into the bind? (Maybe with a variable...)')]),
                      createEl('li', [], [text('How can you configure it to only message a user with the nickname "FancyPants"? (Sounds like something a bind could handle)')]),
                      createEl('li', [], [text('How can you delay the message from sending by 5 seconds? (Hint: utimer)')]),
                      createEl('li', [], [text('How can you send different messages to different channels? (A new setting may be in order...)')]),
                      createEl('li', [], [text('How can you get the bot to not greet itself when it joins the channel? (Eggdrop stores its own nickname in a variable called $botnick)')]),
                      createEl('li', [], [text('How can you add the person joining the channel’s nickname to the greet message? (You can put variables inside variables...)')])
                    ]),
                    text('If you want to try these out, join #eggdrop on Libera and check your answers (and remember, there are dozens of ways to do this, so a) don’t be defensive of your choices, and b) take others’ answers with a grain of salt!)'),
                    text('Copyright (C) 2003 - 2025 Eggheads Development Team')
                  ])
                ])
              ])
            ])
          ])
        ])
      ]),
      createEl('div', { class: 'footer-wrapper' }, [
        createEl('div', { class: 'footer' }, [
          createEl('div', { class: 'left' }, [
            createEl('div', { role: 'navigation', 'aria-label': 'related navigaton' }, [
              createEl('a', { href: 'userfilesharing.html', title: 'Sharing Userfiles' }, [text('previous')]),
              text(' | '),
              createEl('a', { href: 'module.html', title: 'Writing a Basic Eggdrop Module' }, [text('next')])
            ]),
            createEl('div', { role: 'note', 'aria-label': 'source link' })
          ]),
          createEl('div', { class: 'right' }, [
            createEl('div', { class: 'footer', role: 'contentinfo' }, [
              text('© Copyright 2025, Eggheads.'),
              text(' Last updated on Aug 15, 2025.'),
              text(' Created using '),
              createEl('a', { href: 'https://www.sphinx-doc.org/' }, [text('Sphinx')]),
              text(' 8.2.3.')
            ])
          ])
        ])
      ])
    ])
  ]);

  return docType + '\n' + render(html);
}

// Main execution
const args = process.argv.slice(2);
if (args.length < 1) {
  console.error('Usage: node generate-html.js <output-file.html>');
  process.exit(1);
}

const outputFile = args[0];
const contentRoot = args[1] || '../';

const htmlContent = generateHtml(contentRoot);

fs.writeFileSync(outputFile, htmlContent, 'utf8');
console.log(`HTML file generated successfully: ${outputFile}`);
