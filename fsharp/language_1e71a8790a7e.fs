// abstraction-provenance: {"artifact_sha256": "dfbbb52321323aec6c242dc4b2246cffec04dce7125d5c8b325dcf7bd4789326", "source_sha256": "0f3530ed5a95fa71241e65119ede0362d09d6dbde8fbabfc84d844298613edb6", "target_language": "fsharp"}
// language.html — portiert nach fsharp
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/raku/language.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/raku/language.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO

/// Generates the 404 HTML page for the Raku documentation website
let generate404Page () : string =
    let docType = "<!DOCTYPE html>"
    let htmlLang = "en"
    let htmlClass = "fontawesome-i2svg-active fontawesome-i2svg-complete"
    let htmlStyle = "scroll-padding-top:60px"
    
    let headTitle = "404 | Raku Documentation"
    
    let metaCharset = "<meta charset=\"UTF-8\" />"
    
    let favicon = "<link href=\"/assets/images/Camelia.ico\" rel=\"icon\" type=\"image/x-icon\"/>"
    
    let styles =
        [ "/assets/css/Website.css"
          "/assets/css/css/filtered-toc-dark.css"
          "/assets/css/css/filtered-toc-light.css"
          "/assets/css/css/rainbow-dark.css"
          "/assets/css/css/rainbow-light.css"
          "/assets/css/tm-styling.css"
          "/assets/css/tm-light.css"
          "/assets/css/tm-dark.css"
          "/assets/css/all.min.css"
          "/assets/css/listf-styling-light.css"
          "/assets/css/listf-styling-dark.css"
          "/assets/css/typegraph-styling.css"
          "/assets/css/typegraph-dark.css"
          "/assets/css/typegraph-light.css"
          "/assets/css/css/page-styling-main.css"
          "/assets/css/css/page-styling-dark.css"
          "/assets/css/css/page-styling-light.css"
          "/assets/css/css/chyronToggle-dark.css"
          "/assets/css/css/chyronToggle-light.css"
          "/assets/css/css/centreToggle-dark.css"
          "/assets/css/css/centreToggle-light.css"
          "/assets/css/css/options-search-light.css"
          "/assets/css/css/options-search-dark.css"
          "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/atom-one-light.min.css"
          "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/atom-one-dark.min.css"
          "https://cdn.jsdelivr.net/npm/@tarekraafat/autocomplete.js@10.2.7/dist/css/autoComplete.min.css" ]
        |> List.map (fun href ->
            match href with
            | _ when href.Contains("atom-one") || href.Contains("autoComplete") -> 
                sprintf "<link rel=\"stylesheet\" href=\"%s\" />" href
            | _ when href.Contains("light") || href.Contains("dark") ->
                let title = if href.Contains("light") then "light" else "dark"
                sprintf "<link rel=\"stylesheet\" href=\"%s\" title=\"%s\"/>" href title
            | _ -> sprintf "<link rel=\"stylesheet\" href=\"%s\"/>" href)
        |> String.concat "\n    "
    
    let scripts =
        [ "https://ajax.googleapis.com/ajax/libs/jquery/3.6.0/jquery.min.js"
          "/assets/scripts/all.min.js"
          "/assets/scripts/tableManager.js"
          "/assets/scripts/filter-script.js"
          "https://cdn.jsdelivr.net/npm/fuzzysort@2.0.4/fuzzysort.min.js"
          "https://cdn.jsdelivr.net/npm/@tarekraafat/autocomplete.js@10.2.7/dist/autoComplete.min.js"
          "/assets/scripts/filtered-toc.js"
          "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js"
          "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/haskell.min.js"
          "/assets/scripts/options-search.js"
          "/assets/scripts/page-styling.js"
          "/assets/scripts/rainbow.js" ]
        |> List.map (fun src -> sprintf "<script src=\"%s\"></script>" src)
        |> String.concat ""
    
    let bodyClass = "has-navbar-fixed-top"
    
    let topOfPage = "<div id=\"404\" class=\"top-of-page\"></div>"
    
    let navbar =
        """<nav class="navbar is-fixed-top is-flex-touch" role="navigation" aria-label="main navigation">
        <div class="navbar-item" style="margin-left: auto;">
          <div class="left-bar-toggle" title="Toggle Table of Contents & Index">
      <label class="chyronToggle left">
          <input id="navbar-left-toggle" type="checkbox">
          <span class="text">Contents</span>
      </label>
  </div>

    </div>

    <div class="container is-justify-content-space-around">
        <div class="navbar-brand">
  <div class="navbar-logo">
    <a class="navbar-item" href="/">
      <img src="/assets/images/camelia-recoloured.png" alt="Raku" width="52.83" height="38">
    </a>
    <span class="navbar-logo-tm">tm</span>
  </div>
  <a role="button" class="navbar-burger burger" aria-label="menu" aria-expanded="false" data-target="navMenu">
    <span aria-hidden="true"></span>
    <span aria-hidden="true"></span>
    <span aria-hidden="true"></span>
  </a>
</div>

          <div id="navMenu" class="navbar-menu">
    <div class="navbar-start">
        <a class="navbar-item" href="/introduction" title="Getting started, Tutorials, Migration guides">
            Introduction
        </a>
        <a class="navbar-item" href="/reference" title="Fundamentals, General reference">
            Reference
        </a>
        <a class="navbar-item" href="/miscellaneous" title="Programs, Experimental">
            Miscellaneous
        </a>
        <a class="navbar-item" href="/types" title="The core types (classes) available">
            Types
        </a>
        <a class="navbar-item" href="/routines" title="Searchable table of routines">
            Routines
        </a>
        <a class="navbar-item" href="https://raku.org" title="Home page for community">
            Raku<sup>®</sup>
        </a>
        <a class="navbar-item" href="https://web.libera.chat/#raku" title="IRC live chat">
            Chat
        </a>
        <div class="navbar-item has-dropdown is-hoverable">
          <a class="navbar-link">
            More
          </a>
          <div class="navbar-dropdown is-right is-rounded">
            
            <hr class="navbar-divider">
            <a class="navbar-item js-modal-trigger" data-target="download-ebook">
              Download E-Book (epub)
            </a>
        
            <hr class="navbar-divider">
            <a class="navbar-item" href="/about">
              About
            </a>
            <hr class="navbar-divider">
            <a class="navbar-item has-text-red" href="https://github.com/raku/doc-website/issues">
              Report an issue with this site
            </a>
            <hr class="navbar-divider">
            <a class="navbar-item" href="https://github.com/raku/doc/issues">
              Report an issue with the documentation content
            </a>
            
          </div>
        </div>
    </div>
        <div class="navbar-end navbar-search-wrapper">
        <div class="navbar-item">
            <div class="field has-addons">
                <div class="autoComplete_options">
                    <input class="control input" id="autoComplete" type="search" dir="ltr" spellcheck=false autocorrect="off" autocomplete="off" autocapitalize="off" placeholder="🔍 Type f to search for ...">
                </div>
                <div class="control" title="Search options">
                    <a class="button is-primary js-modal-trigger"
                        data-target="options-search-info">
                        <span class="icon">
                            <i class="fas fa-cogs"></i>
                        </span>
                    </a>
                </div>
            </div>
        </div>
    </div>
    <div id="options-search-info" class="modal">
        <div class="modal-background"></div>
        <div class="modal-content">
            <div class="box">
                <p>The last search was: <span id="selected-candidate" class="ss-selected"></span></p>
                <div class="control is-grouped is-grouped-centered options-search-controls">
                    <label class="centreToggle" title="Include extra information (Alt-E)" style="--switch-width: 10.5">
                       <input id="options-search-extra" type="checkbox">
                       <span class="text">Extra info</span>
                       <span class="on">yes</span>
                       <span class="off">no</span>
                    </label>
                <p>The search response can be shortened by excluding the extra information line (Alt-E)</p>
                    <label class="centreToggle" title="Search engine type Strict/Loose (Alt-L)" style="--switch-width: 10.5">
                       <input id="options-search-loose" type="checkbox">
                       <span class="text">Search type</span>
                       <span class="on">loose</span>
                       <span class="off">strict</span>
                    </label>
                <p> The search engine can perform a strict search (only the characters in the search
                box) or a loose search (Alt-L)</p>
                    <label class="centreToggle" title="Search in headings (Alt-H)" style="--switch-width: 10.5">
                       <input id="options-search-headings" type="checkbox">
                       <span class="text">Headings</span>
                       <span class="on">yes</span>
                       <span class="off">no</span>
                    </label>
                    <p>Search through headings in all web-pages (Alt-H)</p>
                    <label class="centreToggle" title="Search indexed items (Alt-I)" style="--switch-width: 10.5">
                       <input id="options-search-indexed" type="checkbox">
                       <span class="text">Indexed</span>
                       <span class="on">yes</span>
                       <span class="off">no</span>
                    </label>
                    <p>Search through all indexed items (Alt-I)</p>
                    <label class="centreToggle" title="Search composite pages (Alt-C)" style="--switch-width: 10.5">
                       <input id="options-search-composite" type="checkbox">
                       <span class="text">Composite</span>
                       <span class="on">yes</span>
                       <span class="off">no</span>
                    </label>
                    <p>Search in the names of composite pages, which combine similar information from
                    the main web pages (Alt-C)</p>
                    <label class="centreToggle" title="Search primary sources (Alt-P)" style="--switch-width: 10.5">
                       <input id="options-search-primary" type="checkbox">
                       <span class="text">Primary</span>
                       <span class="on">yes</span>
                       <span class="off">no</span>
                    </label>
                    <p>Search through the names of the main web pages (Alt-P)</p>
                    <label class="centreToggle" title="Open in new tab (Alt-Q)" style="--switch-width: 10.5">
                       <input id="options-search-newtab" type="checkbox">
                       <span class="text">New tab</span>
                       <span class="on">yes</span>
                       <span class="off">no</span>
                    </label>
                    <p>Once a search candidate has been chosen, it can be opened in a new tab or in the current
                    tab (Alt-Q)</p>
                    <p>If all else fails, an item is added to use the Google search engine on the whole site</p>
                    <button class="button is-warning" id="options-search-reset-defaults">Clear options, reset to defaults</button>
                    <p>Exit this page by pressing &lt;Escape&gt;, or clicking on X or on the background.</p>
                </div>
            </div>
        </div>
        <button class="modal-close is-large" aria-label="close"></button>
    </div>

  </div>
         <div id="download-ebook" class="modal">
                    <div class="modal-background"></div>
                    <div class="modal-content">
                        <div class="box">
                            <p><a href="/RakuDocumentation.epub" download>RakuDocumentation.epub</a> is a work in
                            progress e-book. It targets the <a href="https://www.w3.org/publishing/epub3/">EPUB v3 specification</a>.
                            It needs testing on a variety of ereaders (some of which may still implicitly expect
                            compliance with EPUB v2). The CSS definitely needs enhancing (especially for code snippets).
                            The Ebook opens in a Calibre reader, which is available on all operating systems.</p>
                            <p>Suggestions are welcome and should be addressed by opening an issue on
                            the Raku/doc-website repository</p>
                            <p>Exit this popup by pressing &lt;Escape&gt;, or clicking on X or on the background.</p>
                        </div>
                    </div>
                    <button class="modal-close is-large" aria-label="close"></button>
                </div>
        
  

    </div>
</nav>"""
    
    let pageEdit =
        """<div class="tile is-ancestor section">
    <div class="page-edit">
    <a class="button page-edit-button"
       href="https://github.com/Raku/doc-website/edit/main/Website/structure-sources/404.rakudoc"
       title="Edit this page.&#13;Commit: 0ead45c 2026-04-04">
      <span class="icon is-right">
        <i class="fas fa-pen-alt is-medium"></i>
      </span>
    </a>
  </div>"""
    
    let leftColumn =
        """    <div id="left-column" class="tile is-parent is-2 is-hidden">
        <div id="left-col-inner">
                <input type="checkbox" id="No-TOC"
        checked="checked"
        style="visibility: collapse;">
    </input>
    <div class="content">No Table of Contents or Index available</div>

        </div>
    </div>"""
    
    let mainColumn =
        """    <div id="main-column" class="tile is-parent" style="overflow-x: hidden;">
        <div id="main-col-inner">
            <section class="raku page-header">
    <div class="container px-4">
        <div class="raku page-title has-text-centered">
        404
        </div>
        <div class="raku page-subtitle has-text-centered">
        
        </div>
    </div>
</section>
<section class="raku page-content"><div class="container px-4"><div class="columns one-col"><img src="/assets/images/Camelia-404.png" class="camelia">

<h2 id="404:_Page_Not_Found" class="raku-h2"><a href="#404" title="go to top of document">404: Page Not Found<a class="raku-anchor" title="direct link" href="#404:_Page_Not_Found">§</a></a></h2>
<p>We're sorry, but the content you tried to reach wasn't found.</p><p>While we do review server logs to catch these issues, we recently deployed a new version of the site, so please feel free to <a href="https://github.com/Raku/doc-website/issues/">report any issues</a>.</p><p>Thanks!</p>

</div></div></section>

        </div>
    </div>"""
    
    let footer =
        """<footer class="footer main-footer">
  <div class="container px-4">
    <nav class="level">
    <div class="level-left">
    <div class="level-item">
      <a href="/about">About</a>
    </div>
    <div class="level-item">
      <a id="toggle-theme">Toggle theme</a>
    </div>
        <div class="level-item" title="0ead45c 2026-04-04">
      <a>Commit</a>
    </div>

</div>

    <div class="level-right">
    <div class="level-item">
      <a href="/license">License</a>
    </div>
</div>

    </nav>
  </div>
</footer>"""
    
    let bodyContent = 
        [ topOfPage
          navbar
          pageEdit
          leftColumn
          mainColumn
          footer ]
        |> String.concat "\n"
    
    sprintf "<html lang=\"%s\" class=\"%s\" style=\"%s\">\n<head>\n    <title>%s</title>\n    %s\n    %s\n</head>\n\n<body class=\"%s\">\n%s\n</body>\n</html>"
        htmlLang htmlClass htmlStyle headTitle metaCharset favicon styles scripts bodyClass bodyContent

[<EntryPoint>]
let main args =
    // Check for command line argument for output file path
    let outputPath =
        match args with
        | [| path |] -> path
        | _ -> "language.html"
    
    try
        // Generate the HTML content
        let htmlContent = generate404Page()
        
        // Write to file
        File.WriteAllText(outputPath, htmlContent)
        
        printfn "Successfully generated HTML file: %s" outputPath
        0
    with ex ->
        eprintfn "Error: %s" ex.Message
        1
