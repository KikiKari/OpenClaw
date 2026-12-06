// abstraction-provenance: {"artifact_sha256": "9c8b464024f88b67fadff3359cae50bd163499941b50900105d607af5a1e7dc9", "source_sha256": "f17deae3e31b89fd76d250bd20903b36591af417c97b34d987e923632be9ac37", "target_language": "java"}
// index.html — portiert nach java
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/raku/index.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/raku/index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedWriter;
import java.io.FileWriter;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

public class HtmlGenerator {

    public static void main(String[] args) {
        if (args.length < 1) {
            System.out.println("Usage: java HtmlGenerator <output_file_path>");
            return;
        }
        String filePath = args[0];
        try {
            generateIndexHtml(filePath);
            System.out.println("Successfully generated: " + filePath);
        } catch (IOException e) {
            System.err.println("Error writing to file: " + e.getMessage());
        }
    }

    public static void generateIndexHtml(String filePath) throws IOException {
        try (BufferedWriter writer = new BufferedWriter(new FileWriter(filePath))) {
            writeLine(writer, "<!DOCTYPE html>");
            writeLine(writer, "<html lang=\"en\" class=\"fontawesome-i2svg-active fontawesome-i2svg-complete\" style=\"scroll-padding-top:60px\">");
            writeHead(writer);
            writeLine(writer, "<body class=\"has-navbar-fixed-top\">");
            writeLine(writer, "<div id=\"Raku_Documentation\" class=\"top-of-page\"></div>");
            writeNavbar(writer);
            writeHeroSection(writer);
            writeCardsSection(writer);
            writeLinksBlock(writer);
            writeFooter(writer);
            writeLine(writer, "</body>");
            writeLine(writer, "</html>");
        }
    }

    private static void writeHead(BufferedWriter writer) throws IOException {
        writeLine(writer, "<head>");
        writeLine(writer, "    <title>Raku Documentation | Raku Documentation</title>");
        writeLine(writer, "    <meta charset=\"UTF-8\" />");
        writeLine(writer, "    <link href=\"/assets/images/Camelia.ico\" rel=\"icon\" type=\"image/x-icon\"/>");
        
        // Stylesheets
        String[] stylesheets = {
            "/assets/css/Website.css", "/assets/css/css/filtered-toc-dark.css", "/assets/css/css/filtered-toc-light.css",
            "/assets/css/css/rainbow-dark.css", "/assets/css/css/rainbow-light.css", "/assets/css/tm-styling.css",
            "/assets/css/tm-light.css", "/assets/css/tm-dark.css", "/assets/css/all.min.css",
            "/assets/css/listf-styling-light.css", "/assets/css/listf-styling-dark.css", "/assets/css/typegraph-styling.css",
            "/assets/css/typegraph-dark.css", "/assets/css/typegraph-light.css", "/assets/css/css/page-styling-main.css",
            "/assets/css/css/page-styling-dark.css", "/assets/css/css/page-styling-light.css", "/assets/css/css/chyronToggle-dark.css",
            "/assets/css/css/chyronToggle-light.css", "/assets/css/css/centreToggle-dark.css", "/assets/css/css/centreToggle-light.css",
            "/assets/css/css/options-search-light.css", "/assets/css/css/options-search-dark.css"
        };

        for (String css : stylesheets) {
            String titleAttr = css.contains("dark") ? " title=\"dark\"" : (css.contains("light") ? " title=\"light\"" : "");
            writeLine(writer, "    <link rel=\"stylesheet\" href=\"" + css + "\"" + titleAttr + "/>");
        }

        // External CSS
        writeLine(writer, "    <link rel=\"stylesheet\" href=\"https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/atom-one-light.min.css\" title=\"light\" />");
        writeLine(writer, "    <link rel=\"stylesheet\" href=\"https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/atom-one-dark.min.css\" title=\"dark\" />");
        writeLine(writer, "    <link rel=\"stylesheet\" href=\"https://cdn.jsdelivr.net/npm/@tarekraafat/autocomplete.js@10.2.7/dist/css/autoComplete.min.css\" />");

        // Scripts
        writeLine(writer, "    <script src=\"https://ajax.googleapis.com/ajax/libs/jquery/3.6.0/jquery.min.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/all.min.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/tableManager.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/filter-script.js\"></script>");
        writeLine(writer, "    <script src=\"https://cdn.jsdelivr.net/npm/fuzzysort@2.0.4/fuzzysort.min.js\"></script>");
        writeLine(writer, "    <script src=\"https://cdn.jsdelivr.net/npm/@tarekraafat/autocomplete.js@10.2.7/dist/autoComplete.min.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/filtered-toc.js\"></script>");
        writeLine(writer, "    <script src=\"https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js\"></script>");
        writeLine(writer, "    <script src=\"https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/haskell.min.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/options-search.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/page-styling.js\"></script>");
        writeLine(writer, "    <script src=\"/assets/scripts/rainbow.js\"></script>");
        writeLine(writer, "</head>");
    }

    private static void writeNavbar(BufferedWriter writer) throws IOException {
        writeLine(writer, "<nav class=\"navbar is-fixed-top is-flex-touch\" role=\"navigation\" aria-label=\"main navigation\">");
        writeLine(writer, "    <div class=\"container is-justify-content-space-around\">");
        writeLine(writer, "        <div class=\"navbar-brand\">");
        writeLine(writer, "            <div class=\"navbar-logo\">");
        writeLine(writer, "                <a class=\"navbar-item\" href=\"/\">");
        writeLine(writer, "                    <img src=\"/assets/images/camelia-recoloured.png\" alt=\"Raku\" width=\"52.83\" height=\"38\">");
        writeLine(writer, "                </a>");
        writeLine(writer, "                <span class=\"navbar-logo-tm\">tm</span>");
        writeLine(writer, "            </div>");
        writeLine(writer, "            <a role=\"button\" class=\"navbar-burger burger\" aria-label=\"menu\" aria-expanded=\"false\" data-target=\"navMenu\">");
        writeLine(writer, "                <span aria-hidden=\"true\"></span><span aria-hidden=\"true\"></span><span aria-hidden=\"true\"></span>");
        writeLine(writer, "            </a>");
        writeLine(writer, "        </div>");
        
        writeLine(writer, "        <div id=\"navMenu\" class=\"navbar-menu\">");
        writeLine(writer, "            <div class=\"navbar-start\">");
        writeNavLinks(writer);
        writeLine(writer, "                <div class=\"navbar-item has-dropdown is-hoverable\">");
        writeLine(writer, "                    <a class=\"navbar-link\">More</a>");
        writeLine(writer, "                    <div class=\"navbar-dropdown is-right is-rounded\">");
        writeLine(writer, "                        <hr class=\"navbar-divider\">");
        writeLine(writer, "                        <a class=\"navbar-item js-modal-trigger\" data-target=\"download-ebook\">Download E-Book (epub)</a>");
        writeLine(writer, "                        <hr class=\"navbar-divider\">");
        writeLine(writer, "                        <a class=\"navbar-item\" href=\"/about\">About</a>");
        writeLine(writer, "                        <hr class=\"navbar-divider\">");
        writeLine(writer, "                        <a class=\"navbar-item has-text-red\" href=\"https://github.com/raku/doc-website/issues\">Report an issue with this site</a>");
        writeLine(writer, "                        <hr class=\"navbar-divider\">");
        writeLine(writer, "                        <a class=\"navbar-item\" href=\"https://github.com/raku/doc/issues\">Report an issue with the documentation content</a>");
        writeLine(writer, "                    </div>");
        writeLine(writer, "                </div>");
        writeLine(writer, "            </div>");
        writeLine(writer, "            <div class=\"navbar-end navbar-search-wrapper\">");
        writeLine(writer, "                <div class=\"navbar-item\">");
        writeLine(writer, "                    <div class=\"field has-addons\">");
        writeLine(writer, "                        <div class=\"autoComplete_options\">");
        writeLine(writer, "                            <input class=\"control input\" id=\"autoComplete\" type=\"search\" dir=\"ltr\" spellcheck=\"false\" autocorrect=\"off\" autocomplete=\"off\" autocapitalize=\"off\" placeholder=\"🔍 Type f to search for ...\">");
        writeLine(writer, "                        </div>");
        writeLine(writer, "                        <div class=\"control\" title=\"Search options\">");
        writeLine(writer, "                            <a class=\"button is-primary js-modal-trigger\" data-target=\"options-search-info\">");
        writeLine(writer, "                                <span class=\"icon\"><i class=\"fas fa-cogs\"></i></span>");
        writeLine(writer, "                            </a>");
        writeLine(writer, "                        </div>");
        writeLine(writer, "                    </div>");
        writeLine(writer, "                </div>");
        writeLine(writer, "            </div>");
        writeLine(writer, "        </div>");

        // Modals
        writeSearchModal(writer);
        writeDownloadModal(writer);

        writeLine(writer, "    </div>");
        writeLine(writer, "</nav>");
    }

    private static void writeNavLinks(BufferedWriter writer) throws IOException {
        String[][] links = {
            {"/introduction", "Getting started, Tutorials, Migration guides"},
            {"/reference", "Fundamentals, General reference"},
            {"/miscellaneous", "Programs, Experimental"},
            {"/types", "The core types (classes) available"},
            {"/routines", "Searchable table of routines"},
            {"https://raku.org", "Home page for community"},
            {"https://web.libera.chat/#raku", "IRC live chat"}
        };
        for (String[] link : links) {
            String text = link[0].startsWith("http") ? "Raku<sup>®</sup>" : link[0].substring(1).substring(0, 1).toUpperCase() + link[0].substring(1).substring(1);
            if (link[0].equals("https://raku.org")) text = "Raku<sup>®</sup>";
            if (link[0].equals("https://web.libera.chat/#raku")) text = "Chat";
            if (link[0].equals("/introduction")) text = "Introduction";
            if (link[0].equals("/reference")) text = "Reference";
            if (link[0].equals("/miscellaneous")) text = "Miscellaneous";
            if (link[0].equals("/types")) text = "Types";
            if (link[0].equals("/routines")) text = "Routines";
            
            writeLine(writer, "                        <a class=\"navbar-item\" href=\"" + link[0] + "\" title=\"" + link[1] + "\">" + text + "</a>");
        }
    }

    private static void writeSearchModal(BufferedWriter writer) throws IOException {
        writeLine(writer, "        <div id=\"options-search-info\" class=\"modal\">");
        writeLine(writer, "            <div class=\"modal-background\"></div>");
        writeLine(writer, "            <div class=\"modal-content\"><div class=\"box\">");
        writeLine(writer, "                <p>The last search was: <span id=\"selected-candidate\" class=\"ss-selected\"></span></p>");
        writeLine(writer, "                <div class=\"control is-grouped is-grouped-centered options-search-controls\">");
        
        String[][] toggles = {
            {"options-search-extra", "Extra info", "Include extra information (Alt-E)", "yes", "no"},
            {"options-search-loose", "Search type", "Search engine type Strict/Loose (Alt-L)", "loose", "strict"},
            {"options-search-headings", "Headings", "Search in headings (Alt-H)", "yes", "no"},
            {"options-search-indexed", "Indexed", "Search indexed items (Alt-I)", "yes", "no"},
            {"options-search-composite", "Composite", "Search composite pages (Alt-C)", "yes", "no"},
            {"options-search-primary", "Primary", "Search primary sources (Alt-P)", "yes", "no"},
            {"options-search-newtab", "New tab", "Open in new tab (Alt-Q)", "yes", "no"}
        };

        for (String[] t : toggles) {
            writeLine(writer, "                    <label class=\"centreToggle\" title=\"" + t[2] + "\" style=\"--switch-width: 10.5\">");
            writeLine(writer, "                       <input id=\"" + t[0] + "\" type=\"checkbox\">");
            writeLine(writer, "                       <span class=\"text\">" + t[1] + "</span>");
            writeLine(writer, "                       <span class=\"on\">" + t[3] + "</span>");
            writeLine(writer, "                       <span class=\"off\">" + t[4] + "</span>");
            writeLine(writer, "                    </label>");
            writeLine(writer, "                    <p>" + t[2].split(" \\(")[0] + "</p>"); // Simplified description logic
        }

        writeLine(writer, "                    <button class=\"button is-warning\" id=\"options-search-reset-defaults\">Clear options, reset to defaults</button>");
        writeLine(writer, "                    <p>Exit this page by pressing &lt;Escape&gt;, or clicking on X or on the background.</p>");
        writeLine(writer, "                </div>");
        writeLine(writer, "            </div></div>");
        writeLine(writer, "            <button class=\"modal-close is-large\" aria-label=\"close\"></button>");
        writeLine(writer, "        </div>");
    }

    private static void writeDownloadModal(BufferedWriter writer) throws IOException {
        writeLine(writer, "        <div id=\"download-ebook\" class=\"modal\">");
        writeLine(writer, "            <div class=\"modal-background\"></div>");
        writeLine(writer, "            <div class=\"modal-content\"><div class=\"box\">");
        writeLine(writer, "                <p><a href=\"/RakuDocumentation.epub\" download>RakuDocumentation.epub</a> is a work in progress e-book. It targets the <a href=\"https://www.w3.org/publishing/epub3/\">EPUB v3 specification</a>. It needs testing on a variety of ereaders. The CSS definitely needs enhancing. The Ebook opens in a Calibre reader.</p>");
        writeLine(writer, "                <p>Suggestions are welcome and should be addressed by opening an issue on the Raku/doc-website repository</p>");
        writeLine(writer, "                <p>Exit this popup by pressing &lt;Escape&gt;, or clicking on X or on the background.</p>");
        writeLine(writer, "            </div></div>");
        writeLine(writer, "            <button class=\"modal-close is-large\" aria-label=\"close\"></button>");
        writeLine(writer, "        </div>");
    }

    private static void writeHeroSection(BufferedWriter writer) throws IOException {
        writeLine(writer, "<div id=\"wrapper\">");
        writeLine(writer, "    <section class=\"hero is-medium is-primary\">");
        writeLine(writer, "        <div class=\"hero-body\">");
        writeLine(writer, "            <div class=\"container\">");
        writeLine(writer, "                <h1 class=\"title is-1 is-size-2-mobile has-text-centered\"> Raku documentation </h1>");
        writeLine(writer, "                <h2 class=\"subtitle is-4 has-text-centered mt-3\"> Welcome to the official documentation of the Raku<sup>®</sup> programming language! </h2>");
        writeLine(writer, "            </div>");
        writeLine(writer, "        </div>");
        writeLine(writer, "    </section>");
    }

    private static void writeCardsSection(BufferedWriter writer) throws IOException {
        writeLine(writer, "    <section class=\"section\">");
        writeLine(writer, "        <div class=\"container px-4\">");
        writeLine(writer, "            <div class=\"columns is-multiline\">");
        
        // Card 1
        writeCard(writer, "/introduction", "Getting started, Migration guides from other languages, &amp; Tutorials", "Documents introducing the language for various audiences.", "fas fa-graduation-cap", "is-one-half");
        // Card 2
        writeCard(writer, "/reference", "Language References", "Documents explaining the various conceptual parts of the language.", "fas fa-book", "is-one-half");
        // Card 3
        writeCard(writer, "/types", "Type Reference", "Index of built-in classes, roles and enums.", "fas fa-layer-group", "is-one-third");
        // Card 4
        writeCard(writer, "/routines", "Routine Reference", "Index of built-in subroutines and methods.", "fas fa-paperclip", "is-one-third");
        // Card 5
        writeCard(writer, "/miscellaneous", "Miscellaneous", "Documents explaining experimental topics and Raku programs rather than the language itself.", "fas fa-code", "is-one-third");
        // Card 6 (FAQ)
        writeCard(writer, "/language/faq", "FAQs (Frequently Asked Questions)", "A collection of questions that have cropped up often, along with answers.", "fa-question-circle", "is-one-half", true);
        // Card 7 (Community)
        writeCard(writer, "/language/community", "Community", "Information about the Raku development community, email lists, IRC and IRC bots, and blogs.", "fa-user-friends", "is-one-half", true);

        writeLine(writer, "            </div>");
        writeLine(writer, "        </div>");
        writeLine(writer, "    </section>");
    }

    private static void writeCard(BufferedWriter writer, String href, String title, String desc, String iconClass, String colClass) throws IOException {
        writeCard(writer, href, title, desc, iconClass, colClass, false);
    }

    private static void writeCard(BufferedWriter writer, String href, String title, String desc, String iconClass, String colClass, boolean isSvg) throws IOException {
        writeLine(writer, "                <div class=\"column " + colClass + "\">");
        writeLine(writer, "                    <div class=\"card card-home\">");
        writeLine(writer, "                        <div class=\"card-content\">");
        writeLine(writer, "                            <div class=\"has-text-centered\">");
        writeLine(writer, "                                <a href=\"" + href + "\"><span class=\"icon is-large has-text-primary\">");
        if (isSvg) {
            writeLine(writer, "                                    <svg class=\"svg-inline--fa " + iconClass + " fa-w-16 icon-large\" aria-hidden=\"true\" role=\"img\" xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 512 512\"><path fill=\"currentColor\" d=\"M504 256c0 136.997-111.043 248-248 248S8 392.997 8 256C8 119.083 119.043 8 256 8s248 111.083 248 248zM262.655 90c-54.497 0-89.255 22.957-116.549 63.758-3.536 5.286-2.353 12.415 2.715 16.258l34.699 26.31c5.205 3.947 12.621 3.008 16.665-2.122 17.864-22.658 30.113-35.797 57.303-35.797 20.429 0 45.698 13.148 45.698 32.958 0 14.976-12.363 22.667-32.534 33.976C247.128 238.528 216 254.941 216 296v4c0 6.627 5.373 12 12 12h56c6.627 0 12-5.373 12-12v-1.333c0-28.462 83.186-29.647 83.186-106.667 0-58.002-60.165-102-116.531-102zM256 338c-25.365 0-46 20.635-46 46 0 25.364 20.635 46 46 46s46-20.636 46-46c0-25.365-20.635-46-46-46z\"></path></svg>");
        } else {
            writeLine(writer, "                                    <i class=\"" + iconClass + " icon-large\"></i>");
        }
        writeLine(writer, "                                </span></a>");
        writeLine(writer, "                            </div>");
        writeLine(writer, "                            <div class=\"content has-text-centered\"><p class=\"title is-5 has-text-primary\"><a href=\"" + href + "\">" + title + "</a></p></div>");
        writeLine(writer, "                            <div class=\"content has-text-centered\">" + desc + "</div>");
        writeLine(writer, "                            <div class=\"has-text-centered\"><a class=\"button is-primary\" href=\"" + href + "\"><strong>Learn more</strong></a></div>");
        writeLine(writer, "                        </div>");
        writeLine(writer, "                    </div>");
        writeLine(writer, "                </div>");
    }

    private static void writeLinksBlock(BufferedWriter writer) throws IOException {
        writeLine(writer, "    <div class=\"raku links-block\">");
        writeLine(writer, "        <div class=\"container px-4 py-5\">");
        writeLine(writer, "            <div class=\"columns is-vcentered\">");
        writeLine(writer, "                <div class=\"column is-one-third has-text-centered\">");
        writeLine(writer, "                    <div class=\"pt-5\"><span class=\"icon is-large\"><svg class=\"svg-inline--fa fa-hashtag fa-w-14 icon-large\" aria-hidden=\"true\" role=\"img\" xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 448 512\"><path fill=\"currentColor\" d=\"M440.667 182.109l7.143-40c1.313-7.355-4.342-14.109-11.813-14.109h-74.81l14.623-81.891C377.123 38.754 371.468 32 363.997 32h-40.632a12 12 0 0 0-11.813 9.891L296.175 128H197.54l14.623-81.891C213.477 38.754 207.822 32 200.35 32h-40.632a12 12 0 0 0-11.813 9.891L132.528 128H53.432a12 12 0 0 0-11.813 9.891l-7.143 40C33.163 185.246 38.818 192 46.289 192h74.81L98.242 320H19.146a12 12 0 0 0-11.813 9.891l-7.143 40C-1.123 377.246 4.532 384 12.003 384h74.81L72.19 465.891C70.877 473.246 76.532 480 84.003 480h40.632a12 12 0 0 0 11.813-9.891L151.826 384h98.634l-14.623 81.891C234.523 473.246 240.178 480 247.65 480h40.632a12 12 0 0 0 11.813-9.891L315.472 384h79.096a12 12 0 0 0 11.813-9.891l7.143-40c1.313-7.355-4.342-14.109-11.813-14.109h-74.81l22.857-128h79.096a12 12 0 0 0 11.813-9.891zM261.889 320h-98.634l22.857-128h98.634l-22.857 128z\"></path></svg></span></div>");
        writeLine(writer, "                </div>");
        writeLine(writer, "                <div class=\"column is-two-thirds\">");
        writeLine(writer, "                    <div class=\"columns px-4\">");
        
        writeLinkColumn(writer, "Community", new String[][]{{"https://www.reddit.com/r/rakulang/", "Reddit"}, {"https://fosstodon.org/@rakulang", "Mastodon"}, {"https://www.facebook.com/groups/1595443877388632/", "Facebook"}, {"https://stackoverflow.com/questions/tagged/raku", "Stack Overflow"}});
        writeLinkColumn(writer, "Resources", new String[][]{{"https://raku.guide/", "The Raku Guide"}, {"https://perl6book.com/", "Books"}, {"https://www.raku.org/community/rosettacode", "Rosetta Code"}});
        writeLinkColumn(writer, "Explore", new String[][]{{"https://planet.raku.org/", "Raku Blog Aggregator"}, {"https://rakudoweekly.blog/", "Rakudo Weekly"}, {"https://perlweeklychallenge.org/", "The Weekly Challenge"}, {"https://raku-advent.blog/", "Raku Advent Calendar"}});

        writeLine(writer, "                    </div>");
        writeLine(writer, "                </div>");
        writeLine(writer, "            </div>");
        writeLine(writer, "        </div>");
        writeLine(writer, "    </div>");
    }

    private static void writeLinkColumn(BufferedWriter writer, String head, String[][] links) throws IOException {
        writeLine(writer, "                    <div class=\"column\">");
        writeLine(writer, "                        <p class=\"head\">" + head + "</p>");
        writeLine(writer, "                        <ul>");
        for (String[] link : links) {
            writeLine(writer, "                            <li><a href=\"" + link[0] + "\">" + link[1] + "</a></li>");
        }
        writeLine(writer, "                        </ul>");
        writeLine(writer, "                    </div>");
    }

    private static void writeFooter(BufferedWriter writer) throws IOException {
        writeLine(writer, "<footer class=\"footer main-footer\">");
        writeLine(writer, "  <div class=\"container px-4\">");
        writeLine(writer, "    <nav class=\"level\">");
        writeLine(writer, "      <div class=\"level-left\">");
        writeLine(writer, "        <div class=\"level-item\"><a href=\"/about\">About</a></div>");
        writeLine(writer, "        <div class=\"level-item\"><a id=\"toggle-theme\">Toggle theme</a></div>");
        writeLine(writer, "        <div class=\"level-item\" title=\"0ead45c 2026-04-04\"><a href=\"#\">Commit</a></div>");
        writeLine(writer, "      </div>");
        writeLine(writer, "      <div class=\"level-right\">");
        writeLine(writer, "        <div class=\"level-item\"><a href=\"/license\">License</a></div>");
        writeLine(writer, "      </div>");
        writeLine(writer, "    </nav>");
        writeLine(writer, "  </div>");
        writeLine(writer, "</footer>");
    }

    private static void writeLine(BufferedWriter writer, String line) throws IOException {
        writer.write(line);
        writer.newLine();
    }
}
