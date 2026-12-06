// abstraction-provenance: {"artifact_sha256": "1fa7d9b46c802d9186707969ddbf4cb7f7d501adb480b5c404f4fe1fd4d8952f", "source_sha256": "0f3530ed5a95fa71241e65119ede0362d09d6dbde8fbabfc84d844298613edb6", "target_language": "java"}
// language.html — portiert nach java
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/raku/language.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/raku/language.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedWriter;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Arrays;
import java.util.List;

public class LanguageHtmlGenerator {

    private static final String NEWLINE = System.lineSeparator();
    private static final String INDENT = "    ";

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java LanguageHtmlGenerator <output-file-path>");
            System.exit(1);
        }

        String outputPath = args[0];
        Path outputFile = Paths.get(outputPath);

        try {
            String html = generateHtml();
            try (BufferedWriter writer = Files.newBufferedWriter(outputFile)) {
                writer.write(html);
            }
            System.out.println("HTML file generated successfully at: " + outputPath);
        } catch (IOException e) {
            System.err.println("Error writing file: " + e.getMessage());
            System.exit(2);
        }
    }

    private static String generateHtml() {
        StringBuilder sb = new StringBuilder();

        // DOCTYPE
        sb.append("<!DOCTYPE html>").append(NEWLINE);

        // <html> tag
        sb.append("<html lang=\"en\"")
          .append(NEWLINE)
          .append("    class=\"fontawesome-i2svg-active fontawesome-i2svg-complete\"")
          .append(NEWLINE)
          .append("    style=\"scroll-padding-top:60px\">").append(NEWLINE);

        // <head>
        sb.append(INDENT).append("<head>").append(NEWLINE);
        sb.append(INDENT).append("    <title>404 | Raku Documentation</title>").append(NEWLINE);
        sb.append(INDENT).append("    <meta charset=\"UTF-8\" />").append(NEWLINE);
        sb.append(NEWLINE);

        // Icons and stylesheets
        sb.append(INDENT).append("<link href=\"/assets/images/Camelia.ico\" rel=\"icon\" type=\"image/x-icon\"/>").append(NEWLINE);
        sb.append(NEWLINE);

        List<String> stylesheets = Arrays.asList(
            "/assets/css/Website.css",
            "/assets/css/css/filtered-toc-dark.css",
            "/assets/css/css/filtered-toc-light.css",
            "/assets/css/css/rainbow-dark.css",
            "/assets/css/css/rainbow-light.css",
            "/assets/css/tm-styling.css",
            "/assets/css/tm-light.css",
            "/assets/css/tm-dark.css",
            "/assets/css/all.min.css",
            "/assets/css/listf-styling-light.css",
            "/assets/css/listf-styling-dark.css",
            "/assets/css/typegraph-styling.css",
            "/assets/css/typegraph-dark.css",
            "/assets/css/typegraph-light.css",
            "/assets/css/css/page-styling-main.css",
            "/assets/css/css/page-styling-dark.css",
            "/assets/css/css/page-styling-light.css",
            "/assets/css/css/chyronToggle-dark.css",
            "/assets/css/css/chyronToggle-light.css",
            "/assets/css/css/centreToggle-dark.css",
            "/assets/css/css/centreToggle-light.css",
            "/assets/css/css/options-search-light.css",
            "/assets/css/css/options-search-dark.css",
            "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/atom-one-light.min.css",
            "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/atom-one-dark.min.css",
            "https://cdn.jsdelivr.net/npm/@tarekraafat/autocomplete.js@10.2.7/dist/css/autoComplete.min.css"
        );

        for (String href : stylesheets) {
            String title = href.contains("dark") || href.contains("dark.css") ? "title=\"dark\"" : "title=\"light\"";
            sb.append(INDENT).append("<link rel=\"stylesheet\" href=\"").append(href).append("\" ").append(title).append("/>").append(NEWLINE);
        }

        // Scripts
        List<String> scripts = Arrays.asList(
            "https://ajax.googleapis.com/ajax/libs/jquery/3.6.0/jquery.min.js",
            "/assets/scripts/all.min.js",
            "/assets/scripts/tableManager.js",
            "/assets/scripts/filter-script.js",
            "https://cdn.jsdelivr.net/npm/fuzzysort@2.0.4/fuzzysort.min.js",
            "https://cdn.jsdelivr.net/npm/@tarekraafat/autocomplete.js@10.2.7/dist/autoComplete.min.js",
            "/assets/scripts/filtered-toc.js",
            "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js",
            "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/haskell.min.js",
            "/assets/scripts/options-search.js",
            "/assets/scripts/page-styling.js",
            "/assets/scripts/rainbow.js"
        );

        for (String src : scripts) {
            sb.append(INDENT).append("<script src=\"").append(src).append("\"></script>");
        }
        sb.append(NEWLINE).append(INDENT).append("</head>").append(NEWLINE);

        // <body>
        sb.append(NEWLINE).append(INDENT).append("<body class=\"has-navbar-fixed-top\">").append(NEWLINE);

        // Top anchor
        sb.append(INDENT).append("<div id=\"404\" class=\"top-of-page\"></div>").append(NEWLINE);

        // Navbar
        sb.append(INDENT).append("<nav class=\"navbar is-fixed-top is-flex-touch\" role=\"navigation\" aria-label=\"main navigation\">").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"navbar-item\" style=\"margin-left: auto;\">").append(NEWLINE);
        sb.append(INDENT).append("          <div class=\"left-bar-toggle\" title=\"Toggle Table of Contents & Index\">").append(NEWLINE);
        sb.append(INDENT).append("      <label class=\"chyronToggle left\">").append(NEWLINE);
        sb.append(INDENT).append("          <input id=\"navbar-left-toggle\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("          <span class=\"text\">Contents</span>").append(NEWLINE);
        sb.append(INDENT).append("      </label>").append(NEWLINE);
        sb.append(INDENT).append("  </div>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"container is-justify-content-space-around\">").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"navbar-brand\">").append(NEWLINE);
        sb.append(INDENT).append("  <div class=\"navbar-logo\">").append(NEWLINE);
        sb.append(INDENT).append("    <a class=\"navbar-item\" href=\"/\">").append(NEWLINE);
        sb.append(INDENT).append("      <img src=\"/assets/images/camelia-recoloured.png\" alt=\"Raku\" width=\"52.83\" height=\"38\">").append(NEWLINE);
        sb.append(INDENT).append("    </a>").append(NEWLINE);
        sb.append(INDENT).append("    <span class=\"navbar-logo-tm\">tm</span>").append(NEWLINE);
        sb.append(INDENT).append("  </div>").append(NEWLINE);
        sb.append(INDENT).append("  <a role=\"button\" class=\"navbar-burger burger\" aria-label=\"menu\" aria-expanded=\"false\" data-target=\"navMenu\">").append(NEWLINE);
        sb.append(INDENT).append("    <span aria-hidden=\"true\"></span>").append(NEWLINE);
        sb.append(INDENT).append("    <span aria-hidden=\"true\"></span>").append(NEWLINE);
        sb.append(INDENT).append("    <span aria-hidden=\"true\"></span>").append(NEWLINE);
        sb.append(INDENT).append("  </a>").append(NEWLINE);
        sb.append(INDENT).append("</div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("          <div id=\"navMenu\" class=\"navbar-menu\">").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"navbar-start\">").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"/introduction\" title=\"Getting started, Tutorials, Migration guides\">").append(NEWLINE);
        sb.append(INDENT).append("            Introduction").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"/reference\" title=\"Fundamentals, General reference\">").append(NEWLINE);
        sb.append(INDENT).append("            Reference").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"/miscellaneous\" title=\"Programs, Experimental\">").append(NEWLINE);
        sb.append(INDENT).append("            Miscellaneous").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"/types\" title=\"The core types (classes) available\">").append(NEWLINE);
        sb.append(INDENT).append("            Types").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"/routines\" title=\"Searchable table of routines\">").append(NEWLINE);
        sb.append(INDENT).append("            Routines").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"https://raku.org\" title=\"Home page for community\">").append(NEWLINE);
        sb.append(INDENT).append("            Raku<sup>®</sup>").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <a class=\"navbar-item\" href=\"https://web.libera.chat/#raku\" title=\"IRC live chat\">").append(NEWLINE);
        sb.append(INDENT).append("            Chat").append(NEWLINE);
        sb.append(INDENT).append("        </a>").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"navbar-item has-dropdown is-hoverable\">").append(NEWLINE);
        sb.append(INDENT).append("          <a class=\"navbar-link\">").append(NEWLINE);
        sb.append(INDENT).append("            More").append(NEWLINE);
        sb.append(INDENT).append("          </a>").append(NEWLINE);
        sb.append(INDENT).append("          <div class=\"navbar-dropdown is-right is-rounded\">").append(NEWLINE);
        sb.append(INDENT).append("            ").append(NEWLINE);
        sb.append(INDENT).append("            <hr class=\"navbar-divider\">").append(NEWLINE);
        sb.append(INDENT).append("            <a class=\"navbar-item js-modal-trigger\" data-target=\"download-ebook\">").append(NEWLINE);
        sb.append(INDENT).append("              Download E-Book (epub)").append(NEWLINE);
        sb.append(INDENT).append("            </a>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("            <hr class=\"navbar-divider\">").append(NEWLINE);
        sb.append(INDENT).append("            <a class=\"navbar-item\" href=\"/about\">").append(NEWLINE);
        sb.append(INDENT).append("              About").append(NEWLINE);
        sb.append(INDENT).append("            </a>").append(NEWLINE);
        sb.append(INDENT).append("            <hr class=\"navbar-divider\">").append(NEWLINE);
        sb.append(INDENT).append("            <a class=\"navbar-item has-text-red\" href=\"https://github.com/raku/doc-website/issues\">").append(NEWLINE);
        sb.append(INDENT).append("              Report an issue with this site").append(NEWLINE);
        sb.append(INDENT).append("            </a>").append(NEWLINE);
        sb.append(INDENT).append("            <hr class=\"navbar-divider\">").append(NEWLINE);
        sb.append(INDENT).append("            <a class=\"navbar-item\" href=\"https://github.com/raku/doc/issues\">").append(NEWLINE);
        sb.append(INDENT).append("              Report an issue with the documentation content").append(NEWLINE);
        sb.append(INDENT).append("            </a>").append(NEWLINE);
        sb.append(INDENT).append("            ").append(NEWLINE);
        sb.append(INDENT).append("          </div>").append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"navbar-end navbar-search-wrapper\">").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"navbar-item\">").append(NEWLINE);
        sb.append(INDENT).append("            <div class=\"field has-addons\">").append(NEWLINE);
        sb.append(INDENT).append("                <div class=\"autoComplete_options\">").append(NEWLINE);
        sb.append(INDENT).append("                    <input class=\"control input\" id=\"autoComplete\" type=\"search\" dir=\"ltr\" spellcheck=false autocorrect=\"off\" autocomplete=\"off\" autocapitalize=\"off\" placeholder=\"🔍 Type f to search for ...\">").append(NEWLINE);
        sb.append(INDENT).append("                </div>").append(NEWLINE);
        sb.append(INDENT).append("                <div class=\"control\" title=\"Search options\">").append(NEWLINE);
        sb.append(INDENT).append("                    <a class=\"button is-primary js-modal-trigger\"").append(NEWLINE);
        sb.append(INDENT).append("                        data-target=\"options-search-info\">").append(NEWLINE);
        sb.append(INDENT).append("                        <span class=\"icon\">").append(NEWLINE);
        sb.append(INDENT).append("                            <i class=\"fas fa-cogs\"></i>").append(NEWLINE);
        sb.append(INDENT).append("                        </span>").append(NEWLINE);
        sb.append(INDENT).append("                    </a>").append(NEWLINE);
        sb.append(INDENT).append("                </div>").append(NEWLINE);
        sb.append(INDENT).append("            </div>").append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("    <div id=\"options-search-info\" class=\"modal\">").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"modal-background\"></div>").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"modal-content\">").append(NEWLINE);
        sb.append(INDENT).append("            <div class=\"box\">").append(NEWLINE);
        sb.append(INDENT).append("                <p>The last search was: <span id=\"selected-candidate\" class=\"ss-selected\"></span></p>").append(NEWLINE);
        sb.append(INDENT).append("                <div class=\"control is-grouped is-grouped-centered options-search-controls\">").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Include extra information (Alt-E)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-extra\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">Extra info</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">yes</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">no</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                <p>The search response can be shortened by excluding the extra information line (Alt-E)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Search engine type Strict/Loose (Alt-L)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-loose\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">Search type</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">loose</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">strict</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                <p> The search engine can perform a strict search (only the characters in the search").append(NEWLINE);
        sb.append(INDENT).append("                box) or a loose search (Alt-L)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Search in headings (Alt-H)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-headings\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">Headings</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">yes</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">no</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>Search through headings in all web-pages (Alt-H)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Search indexed items (Alt-I)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-indexed\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">Indexed</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">yes</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">no</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>Search through all indexed items (Alt-I)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Search composite pages (Alt-C)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-composite\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">Composite</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">yes</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">no</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>Search in the names of composite pages, which combine similar information from").append(NEWLINE);
        sb.append(INDENT).append("                    the main web pages (Alt-C)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Search primary sources (Alt-P)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-primary\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">Primary</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">yes</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">no</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>Search through the names of the main web pages (Alt-P)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <label class=\"centreToggle\" title=\"Open in new tab (Alt-Q)\" style=\"--switch-width: 10.5\">").append(NEWLINE);
        sb.append(INDENT).append("                       <input id=\"options-search-newtab\" type=\"checkbox\">").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"text\">New tab</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"on\">yes</span>").append(NEWLINE);
        sb.append(INDENT).append("                       <span class=\"off\">no</span>").append(NEWLINE);
        sb.append(INDENT).append("                    </label>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>Once a search candidate has been chosen, it can be opened in a new tab or in the current").append(NEWLINE);
        sb.append(INDENT).append("                    tab (Alt-Q)</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>If all else fails, an item is added to use the Google search engine on the whole site</p>").append(NEWLINE);
        sb.append(INDENT).append("                    <button class=\"button is-warning\" id=\"options-search-reset-defaults\">Clear options, reset to defaults</button>").append(NEWLINE);
        sb.append(INDENT).append("                    <p>Exit this page by pressing &lt;Escape&gt;, or clicking on X or on the background.</p>").append(NEWLINE);
        sb.append(INDENT).append("                </div>").append(NEWLINE);
        sb.append(INDENT).append("            </div>").append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("        <button class=\"modal-close is-large\" aria-label=\"close\"></button>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("  </div>").append(NEWLINE);
        sb.append(INDENT).append("         <div id=\"download-ebook\" class=\"modal\">").append(NEWLINE);
        sb.append(INDENT).append("                    <div class=\"modal-background\"></div>").append(NEWLINE);
        sb.append(INDENT).append("                    <div class=\"modal-content\">").append(NEWLINE);
        sb.append(INDENT).append("                        <div class=\"box\">").append(NEWLINE);
        sb.append(INDENT).append("                            <p><a href=\"/RakuDocumentation.epub\" download>RakuDocumentation.epub</a> is a work in").append(NEWLINE);
        sb.append(INDENT).append("                            progress e-book. It targets the <a href=\"https://www.w3.org/publishing/epub3/\">EPUB v3 specification</a>.").append(NEWLINE);
        sb.append(INDENT).append("                            It needs testing on a variety of ereaders (some of which may still implicitly expect").append(NEWLINE);
        sb.append(INDENT).append("                            compliance with EPUB v2). The CSS definitely needs enhancing (especially for code snippets).").append(NEWLINE);
        sb.append(INDENT).append("                            The Ebook opens in a Calibre reader, which is available on all operating systems.</p>").append(NEWLINE);
        sb.append(INDENT).append("                            <p>Suggestions are welcome and should be addressed by opening an issue on").append(NEWLINE);
        sb.append(INDENT).append("                            the Raku/doc-website repository</p>").append(NEWLINE);
        sb.append(INDENT).append("                            <p>Exit this popup by pressing &lt;Escape&gt;, or clicking on X or on the background.</p>").append(NEWLINE);
        sb.append(INDENT).append("                        </div>").append(NEWLINE);
        sb.append(INDENT).append("                    </div>").append(NEWLINE);
        sb.append(INDENT).append("                    <button class=\"modal-close is-large\" aria-label=\"close\"></button>").append(NEWLINE);
        sb.append(INDENT).append("                </div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("</nav>").append(NEWLINE);

        // Main content
        sb.append(NEWLINE).append(INDENT).append("<div class=\"tile is-ancestor section\">").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"page-edit\">").append(NEWLINE);
        sb.append(INDENT).append("    <a class=\"button page-edit-button\"").append(NEWLINE);
        sb.append(INDENT).append("       href=\"https://github.com/Raku/doc-website/edit/main/Website/structure-sources/404.rakudoc\"").append(NEWLINE);
        sb.append(INDENT).append("       title=\"Edit this page.&#13;Commit: 0ead45c 2026-04-04\">").append(NEWLINE);
        sb.append(INDENT).append("      <span class=\"icon is-right\">").append(NEWLINE);
        sb.append(INDENT).append("        <i class=\"fas fa-pen-alt is-medium\"></i>").append(NEWLINE);
        sb.append(INDENT).append("      </span>").append(NEWLINE);
        sb.append(INDENT).append("    </a>").append(NEWLINE);
        sb.append(INDENT).append("  </div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("    <div id=\"left-column\" class=\"tile is-parent is-2 is-hidden\">").append(NEWLINE);
        sb.append(INDENT).append("        <div id=\"left-col-inner\">").append(NEWLINE);
        sb.append(INDENT).append("                <input type=\"checkbox\" id=\"No-TOC\"").append(NEWLINE);
        sb.append(INDENT).append("        checked=\"checked\"").append(NEWLINE);
        sb.append(INDENT).append("        style=\"visibility: collapse;\">").append(NEWLINE);
        sb.append(INDENT).append("    </input>").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"content\">No Table of Contents or Index available</div>").append(NEWLINE);
        sb.append(INDENT).append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("    <div id=\"main-column\" class=\"tile is-parent\" style=\"overflow-x: hidden;\">").append(NEWLINE);
        sb.append(INDENT).append("        <div id=\"main-col-inner\">").append(NEWLINE);
        sb.append(INDENT).append("            <section class=\"raku page-header\">").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"container px-4\">").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"raku page-title has-text-centered\">").append(NEWLINE);
        sb.append(INDENT).append("        404").append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"raku page-subtitle has-text-centered\">").append(NEWLINE);
        sb.append(INDENT).append("        ").append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("</section>").append(NEWLINE);
        sb.append(INDENT).append("<section class=\"raku page-content\"><div class=\"container px-4\"><div class=\"columns one-col\"><img src=\"/assets/images/Camelia-404.png\" class=\"camelia\">").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("<h2 id=\"404:_Page_Not_Found\" class=\"raku-h2\"><a href=\"#404\" title=\"go to top of document\">404: Page Not Found<a class=\"raku-anchor\" title=\"direct link\" href=\"#404:_Page_Not_Found\">§</a></a></h2>").append(NEWLINE);
        sb.append(INDENT).append("<p>We're sorry, but the content you tried to reach wasn't found.</p><p>While we do review server logs to catch these issues, we recently deployed a new version of the site, so please feel free to <a href=\"https://github.com/Raku/doc-website/issues/\">report any issues</a>.</p><p>Thanks!</p>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("</div></div></section>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("        </div>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("</div>").append(NEWLINE);

        // Footer
        sb.append(NEWLINE).append(INDENT).append("<footer class=\"footer main-footer\">").append(NEWLINE);
        sb.append(INDENT).append("  <div class=\"container px-4\">").append(NEWLINE);
        sb.append(INDENT).append("    <nav class=\"level\">").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"level-left\">").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"level-item\">").append(NEWLINE);
        sb.append(INDENT).append("      <a href=\"/about\">About</a>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"level-item\">").append(NEWLINE);
        sb.append(INDENT).append("      <a id=\"toggle-theme\">Toggle theme</a>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("        <div class=\"level-item\" title=\"0ead45c 2026-04-04\">").append(NEWLINE);
        sb.append(INDENT).append("      <a>Commit</a>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("</div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"level-right\">").append(NEWLINE);
        sb.append(INDENT).append("    <div class=\"level-item\">").append(NEWLINE);
        sb.append(INDENT).append("      <a href=\"/license\">License</a>").append(NEWLINE);
        sb.append(INDENT).append("    </div>").append(NEWLINE);
        sb.append(INDENT).append("</div>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("    </nav>").append(NEWLINE);
        sb.append(INDENT).append("  </div>").append(NEWLINE);
        sb.append(INDENT).append("</footer>").append(NEWLINE);
        sb.append(NEWLINE);
        sb.append(INDENT).append("</body>").append(NEWLINE);
        sb.append("</html>");

        return sb.toString();
    }
}
