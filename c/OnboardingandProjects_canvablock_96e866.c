// abstraction-provenance: {"artifact_sha256": "ce6cca2d0b1c202737b80d6e53aaad7e7a184163a3530f4fcacb88add5d7a9c8", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "c"}
// OnboardingandProjects_canvablock.html — portiert nach c
// Quelle: html, Manager: OnboardingandProjects_canvablock.html
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static FILE *out;

static void raw(const char *s)
{
    fputs(s, out);
}

static void text(const char *s)
{
    for (; *s; ++s) {
        switch (*s) {
        case '&': raw("&amp;"); break;
        case '<': raw("&lt;"); break;
        case '>': raw("&gt;"); break;
        case '"': raw("&quot;"); break;
        case '\'': raw("&#39;"); break;
        default: fputc((unsigned char)*s, out); break;
        }
    }
}

static void open_tag(const char *tag, const char *attrs)
{
    fprintf(out, "<%s%s%s>", tag, attrs && *attrs ? " " : "",
            attrs && *attrs ? attrs : "");
}

static void close_tag(const char *tag)
{
    fprintf(out, "</%s>", tag);
}

static void element(const char *tag, const char *attrs, const char *content)
{
    open_tag(tag, attrs);
    text(content);
    close_tag(tag);
}

static void image_slot(const char *id, const char *shape, const char *placeholder,
                       const char *style)
{
    fprintf(out, "<image-slot id=\"%s\" shape=\"%s\" fit=\"cover\" "
                 "placeholder=\"%s\" style=\"%s\"></image-slot>",
            id, shape, placeholder, style);
}

static void button(const char *href, const char *kind, const char *label)
{
    fprintf(out,
            "<a data-component=\"Button\" data-variant=\"%s\" href=\"%s\" "
            "class=\"button %s\">",
            kind, href, kind);
    text(label);
    raw("</a>");
}

static void feature_card(const char *title, const char *description,
                         const char *slug, const char *color)
{
    raw("<a data-component=\"FeatureCard\" data-reveal href=\"#funktionen\" "
        "class=\"feature-card\"><span class=\"feature-icon\" style=\"color:");
    text(color);
    raw("\"><svg width=\"20\" height=\"20\" viewBox=\"0 0 20 20\" "
        "fill=\"none\"><circle cx=\"10\" cy=\"10\" r=\"7\" "
        "stroke=\"currentColor\" stroke-width=\"1.5\"/></svg></span><h3>");
    text(title);
    raw("</h3><p>");
    text(description);
    raw("</p><span class=\"feature-link\">/");
    text(slug);
    raw(" <span>&rarr;</span></span></a>");
}

static void step_item(const char *number, const char *title,
                      const char *description, const char *delay)
{
    fprintf(out, "<div data-component=\"StepItem\" data-reveal "
                 "data-reveal-delay=\"%s\" class=\"step\"><span class=\"step-no\">",
            delay);
    text(number);
    raw("</span><h3>");
    text(title);
    raw("</h3><p>");
    text(description);
    raw("</p></div>");
}

static void footer_column(const char *title, const char *a, const char *ah,
                          const char *b, const char *bh,
                          const char *c, const char *ch)
{
    raw("<div data-component=\"FooterCol\"><h4>");
    text(title);
    raw("</h4><ul>");
    fprintf(out, "<li><a href=\"%s\">", ah);
    text(a);
    raw("</a></li>");
    fprintf(out, "<li><a href=\"%s\">", bh);
    text(b);
    raw("</a></li>");
    fprintf(out, "<li><a href=\"%s\">", ch);
    text(c);
    raw("</a></li></ul></div>");
}

static void write_document(void)
{
    raw("<!DOCTYPE html>\n<html lang=\"de\"><head>\n");
    raw("<title>Onboarding and Projects</title>\n"
        "<meta charset=\"utf-8\">\n"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
        "<link rel=\"preconnect\" href=\"https://fonts.googleapis.com\">\n"
        "<link rel=\"preconnect\" href=\"https://fonts.gstatic.com\" crossorigin>\n"
        "<link href=\"https://fonts.googleapis.com/css2?family=Newsreader:ital,opsz,wght@0,6..72,300;0,6..72,400;0,6..72,500;1,6..72,400;1,6..72,500&family=Hanken+Grotesk:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500&display=swap\" rel=\"stylesheet\">\n");
    raw("<style>\n"
        ":root{--bg:#FAF8F4;--surface:#FFF;--surface-2:#F1EEE7;"
        "--ink:#1B1A17;--ink-2:#3C3A34;--muted:#6E6A61;--line:#E5E1D8;"
        "--line-strong:#D4CFC3;--accent:#A8542F;--accent-press:#8E4526;"
        "--accent-tint:#F1E5DD;--on-accent:#FFF;--accent-2:#2E7D7B;"
        "--accent-3:#C77D2E;--footer-bg:#191815;--footer-fg:#EFEAE0;"
        "--footer-muted:#9A958A;--font-display:'Newsreader',Georgia,serif;"
        "--font-sans:'Hanken Grotesk',system-ui,sans-serif;"
        "--font-mono:'JetBrains Mono',ui-monospace,monospace;"
        "--radius-sm:6px;--radius-md:10px;--radius-lg:18px;"
        "--radius-pill:999px;--shadow-sm:0 1px 2px rgba(27,26,23,.06);"
        "--shadow-md:0 10px 30px -16px rgba(27,26,23,.22)}"
        "*{box-sizing:border-box}html,body{margin:0;padding:0}"
        "body{background:var(--bg);font-family:var(--font-sans);color:var(--ink)}"
        "a{color:inherit}.container{max-width:1200px;margin:0 auto;padding:0 24px}"
        "header{position:sticky;top:0;z-index:50;background:rgba(250,248,244,.88);"
        "backdrop-filter:blur(10px);border-bottom:1px solid var(--line)}"
        ".header-inner{display:flex;align-items:center;justify-content:space-between;"
        "gap:24px;padding-top:14px;padding-bottom:14px}"
        ".logo{display:flex;align-items:center;gap:10px;text-decoration:none}"
        ".logo-mark{width:18px;height:18px;background:var(--accent);"
        "border-radius:3px;transform:rotate(45deg)}"
        ".logo-name{font:21px var(--font-display)}nav{display:flex;gap:30px}"
        "nav a,.login{text-decoration:none}.header-actions{display:flex;align-items:center;gap:14px}"
        ".button{display:inline-flex;align-items:center;gap:8px;padding:14px 24px;"
        "border-radius:var(--radius-pill);text-decoration:none;font-weight:500;"
        "transition:transform .2s,background .2s}.button:hover{transform:translateY(-1px)}"
        ".button.primary{background:var(--accent);color:var(--on-accent);box-shadow:var(--shadow-sm)}"
        ".button.primary:hover{background:var(--accent-press)}"
        ".button.secondary{background:var(--surface);border:1px solid var(--line-strong)}"
        ".hero{position:relative;overflow:hidden;min-height:660px;display:flex;"
        "align-items:center;background:linear-gradient(165deg,#e8ebde,#eee9dc 55%,#f6f2e9)}"
        ".hero:before{content:'';position:absolute;inset:0;background:"
        "radial-gradient(46% 54% at 14% 70%,rgba(38,132,128,.4),transparent 56%),"
        "radial-gradient(50% 56% at 88% 80%,rgba(205,120,40,.4),transparent 58%),"
        "radial-gradient(60% 56% at 50% 124%,rgba(96,122,58,.45),transparent 60%)}"
        ".hero-inner{position:relative;width:100%;z-index:1;padding-top:92px;padding-bottom:76px;"
        "display:flex;flex-direction:column;align-items:center;gap:34px;text-align:center}"
        ".badge,.eyebrow{font:12px var(--font-mono);letter-spacing:.16em;text-transform:uppercase;color:var(--muted)}"
        "h1,h2,h3,p{margin-top:0}.hero h1{font:400 clamp(40px,6vw,80px)/1 var(--font-display);"
        "letter-spacing:-.022em;margin:0;max-width:18ch}.hero h1 em{color:var(--accent)}"
        ".hero-grid{display:flex;flex-wrap:wrap;gap:32px;align-items:center;justify-content:center;width:100%}"
        ".hero-stage{position:relative;flex:2 1 360px;max-width:560px;aspect-ratio:1;display:grid;place-items:center}"
        ".orb{position:relative;width:86%;aspect-ratio:1;border-radius:50%;overflow:hidden;"
        "background:radial-gradient(circle at 36% 28%,rgba(255,255,255,.8),rgba(255,255,255,.15) 55%,rgba(46,125,123,.4));"
        "box-shadow:inset 0 8px 36px rgba(255,255,255,.6),0 40px 70px -34px rgba(45,55,40,.45);"
        "animation:orbFloat 7s ease-in-out infinite}.orb:after{content:'';position:absolute;inset:-10%;"
        "background:conic-gradient(transparent,rgba(50,245,150,.6),transparent,rgba(200,80,255,.5),transparent);"
        "filter:blur(12px);animation:spin 26s linear infinite}"
        ".hero-copy{text-align:center;max-width:760px}.hero-copy p{font-size:18px;line-height:1.6;color:var(--ink-2)}"
        ".button-row{display:flex;gap:14px;flex-wrap:wrap;justify-content:center}"
        ".section{padding:96px 0}.section-header{max-width:60ch;margin-bottom:48px}"
        ".section h2{font:400 clamp(30px,4vw,46px)/1.08 var(--font-display);letter-spacing:-.02em;margin:14px 0}"
        ".section-header p{font-size:17px;line-height:1.6;color:var(--ink-2)}"
        ".feature-grid,.step-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:20px}"
        ".feature-card{display:flex;flex-direction:column;gap:16px;padding:28px;border:1px solid var(--line);"
        "border-radius:var(--radius-lg);background:var(--surface);text-decoration:none;color:inherit;"
        "transition:transform .25s,box-shadow .25s}.feature-card:hover{transform:translateY(-4px);box-shadow:var(--shadow-md)}"
        ".feature-icon{width:46px;height:46px;border-radius:var(--radius-md);background:var(--surface-2);"
        "border:1px solid var(--line);display:grid;place-items:center}"
        ".feature-card h3,.step h3{font:400 24px var(--font-display);margin:0}"
        ".feature-card p,.step p{font-size:15px;line-height:1.6;color:var(--muted);margin:0}"
        ".feature-link,.step-no{font:12px var(--font-mono);color:var(--accent);letter-spacing:.04em}"
        ".spotlight{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:56px;"
        "align-items:center;padding:40px;border:1px solid var(--line);border-radius:var(--radius-lg);background:var(--surface)}"
        ".spotlight p{line-height:1.6;color:var(--ink-2)}.spotlight ul{line-height:2;color:var(--ink-2)}"
        ".steps-section{background:var(--surface-2);border-top:1px solid var(--line);border-bottom:1px solid var(--line)}"
        ".step{border-top:1px solid var(--line-strong);padding-top:20px;display:flex;flex-direction:column;gap:10px}"
        ".cta-section{padding:120px 0;text-align:center;background:"
        "radial-gradient(80% 100% at 50% 0%,rgba(46,125,123,.12),transparent 58%),"
        "radial-gradient(70% 90% at 82% 100%,rgba(199,125,46,.13),transparent 60%)}"
        ".cta-inner{max-width:760px;display:flex;flex-direction:column;align-items:center;gap:24px}"
        ".cta-inner h2{font:400 clamp(34px,5.2vw,60px)/1.04 var(--font-display);margin:0}"
        "footer{background:var(--footer-bg);color:var(--footer-fg)}.footer-grid{display:grid;"
        "grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:40px}"
        "footer h4{font:11px var(--font-mono);letter-spacing:.14em;text-transform:uppercase;"
        "color:var(--footer-muted);margin:0 0 16px}footer ul{list-style:none;padding:0;margin:0;"
        "display:flex;flex-direction:column;gap:12px;font-size:14px}footer a{text-decoration:none}"
        ".footer-bottom{display:flex;justify-content:space-between;gap:16px;flex-wrap:wrap;"
        "margin-top:48px;padding-top:24px;border-top:1px solid rgba(255,255,255,.1);"
        "font:11px var(--font-mono);color:var(--footer-muted)}"
        "image-slot{display:block;position:relative;overflow:hidden;background:rgba(0,0,0,.04);"
        "min-height:180px;border-radius:var(--radius-md);cursor:pointer}"
        "image-slot img{display:block;width:100%;height:100%;min-height:inherit;object-fit:cover}"
        "image-slot .slot-caption{position:absolute;inset:0;display:grid;place-items:center;"
        "padding:12px;text-align:center;color:rgba(0,0,0,.55);font-size:13px}"
        "image-slot[data-filled] .slot-caption{display:none}"
        "[data-reveal]{animation:verbIn .8s both}"
        "@keyframes verbIn{from{opacity:0;transform:translateY(18px)}to{opacity:1;transform:none}}"
        "@keyframes orbFloat{0%,100%{transform:translateY(0)}50%{transform:translateY(-9px)}}"
        "@keyframes spin{to{transform:rotate(360deg)}}"
        "@media(max-width:760px){nav{display:none}.header-actions .login{display:none}"
        ".hero-inner{padding-top:60px;padding-bottom:60px}.section{padding:64px 0}"
        ".spotlight{padding:24px;gap:28px}.hero-stage{flex-basis:280px}}\n"
        "</style>\n</head><body>\n");

    raw("<header><div class=\"container header-inner\">"
        "<a class=\"logo\" href=\"#top\"><span class=\"logo-mark\"></span>"
        "<span class=\"logo-name\">Projekt</span></a>"
        "<nav><a href=\"#funktionen\">Projekt</a><a href=\"#funktionen\">Funktionen</a>"
        "<a href=\"#schritte\">Ressourcen</a></nav><div class=\"header-actions\">"
        "<a class=\"login\" href=\"#cta\">Anmelden</a>");
    button("#cta", "primary", "Ausprobieren");
    raw("</div></div></header>\n");

    raw("<main><section class=\"hero\" id=\"top\"><div class=\"container hero-inner\">"
        "<span class=\"badge\">Platzhalter &mdash; Projekt</span>"
        "<h1>Ihr Projekt <em id=\"rotating-verb\">recherchiert</em></h1>"
        "<div class=\"hero-grid\"><div class=\"hero-stage\" aria-hidden=\"true\">"
        "<div class=\"orb\"></div>");
    image_slot("hero-meadow", "rect",
               "Wiesen-Bild ablegen (für echtes Loop-Video: Datei liefern)",
               "position:absolute;inset:0;width:100%;height:100%;opacity:.18");
    raw("</div></div><div class=\"hero-copy\"><p>Eine editoriale Platzhalter-Subline, "
        "die das Projektversprechen in einem ruhigen Satz zusammenfasst. "
        "Den finalen Text fügen Sie später ein.</p><div class=\"button-row\">");
    button("#cta", "primary", "Jetzt starten &rarr;");
    button("#funktionen", "secondary", "Mehr erfahren");
    raw("</div></div></div></section>\n");

    raw("<section class=\"section\" id=\"funktionen\"><div class=\"container\">"
        "<div class=\"section-header\" data-reveal><span class=\"eyebrow\">Funktionen</span>"
        "<h2>Bausteine, die sich wiederverwenden lassen.</h2>"
        "<p>Platzhalter-Beschreibung der Funktionsebene. Jede Karte ist eine "
        "wiederverwendbare Komponente mit Icon, Titel, Kurztext und internem Link.</p></div>"
        "<div class=\"feature-grid\">");
    feature_card("Feature Eins",
                 "Kurzer Platzhalter-Text, der den Nutzen dieses Bausteins in ein bis zwei Sätzen beschreibt.",
                 "funktion-eins", "var(--accent-2)");
    feature_card("Feature Zwei",
                 "Kurzer Platzhalter-Text, der den Nutzen dieses Bausteins in ein bis zwei Sätzen beschreibt.",
                 "funktion-zwei", "var(--accent-3)");
    feature_card("Feature Drei",
                 "Kurzer Platzhalter-Text, der den Nutzen dieses Bausteins in ein bis zwei Sätzen beschreibt.",
                 "funktion-drei", "var(--accent)");
    raw("</div></div></section>\n");

    raw("<section class=\"section\" style=\"padding-top:24px\"><div class=\"container\">"
        "<div class=\"spotlight\"><div data-reveal><span class=\"eyebrow\">Im Detail</span>"
        "<h2>Ein hervorgehobener Funktionsblock.</h2>"
        "<p>Platzhalter-Absatz für eine tiefer gehende Funktion. Hier steht später "
        "eine genauere Beschreibung mit konkretem Nutzen.</p><ul>"
        "<li>Platzhalter-Vorteil eins</li><li>Platzhalter-Vorteil zwei</li>"
        "<li>Platzhalter-Vorteil drei</li></ul>"
        "<a href=\"#funktionen\">/mehr-erfahren &rarr;</a></div><div data-reveal>");
    image_slot("spotlight-shot", "rounded", "Bild ablegen — produkt-shot",
               "width:100%;aspect-ratio:4/3");
    raw("</div></div></div></section>\n");

    raw("<section class=\"section steps-section\" id=\"schritte\"><div class=\"container\">"
        "<div class=\"section-header\" data-reveal><span class=\"eyebrow\">Schritte</span>"
        "<h2>Wie es funktioniert</h2></div><div class=\"step-grid\">");
    step_item("01", "Schritt eins",
              "Platzhalter-Text, der den ersten Schritt in ein bis zwei Sätzen erklärt.",
              "0");
    step_item("02", "Schritt zwei",
              "Platzhalter-Text, der den zweiten Schritt in ein bis zwei Sätzen erklärt.",
              "100");
    step_item("03", "Schritt drei",
              "Platzhalter-Text, der den dritten Schritt in ein bis zwei Sätzen erklärt.",
              "200");
    raw("</div></div></section>\n");

    raw("<section class=\"cta-section\" id=\"cta\"><div class=\"container cta-inner\">"
        "<span class=\"eyebrow\">Loslegen</span><h2>Bereit für den nächsten Schritt?</h2>"
        "<p>Platzhalter-Schlusssatz, der zur Handlung auffordert.</p><div class=\"button-row\">");
    button("#top", "primary", "Jetzt starten &rarr;");
    button("#funktionen", "secondary", "Demo ansehen");
    raw("</div></div></section></main>\n");

    raw("<footer><div class=\"container\" style=\"padding-top:64px;padding-bottom:32px\">"
        "<div class=\"footer-grid\"><div style=\"max-width:30ch\">"
        "<a class=\"logo\" href=\"#top\"><span class=\"logo-mark\"></span>"
        "<span class=\"logo-name\">Projekt</span></a>"
        "<p style=\"font-size:14px;line-height:1.6;color:var(--footer-muted);margin-top:16px\">"
        "Platzhalter-Tagline für das Projekt.</p></div>");
    footer_column("Projekt", "Funktionen", "#funktionen", "Schritte", "#schritte",
                  "Preise", "#cta");
    footer_column("Unternehmen", "Über uns", "#", "Blog", "#", "Kontakt", "#");
    footer_column("Rechtliches", "Datenschutz", "#", "Impressum", "#", "AGB", "#");
    raw("</div><div class=\"footer-bottom\"><span>&copy; 2026 PRODUKT &mdash; PLATZHALTER</span>"
        "<span>AN / AUS</span></div></div></footer>\n");

    raw("<script>\n"
        "(()=>{const verbs=['recherchiert','verbindet','erstellt','analysiert','übersetzt'];"
        "let i=0;const node=document.getElementById('rotating-verb');"
        "if(node)setInterval(()=>{i=(i+1)%verbs.length;node.textContent=verbs[i];"
        "node.animate([{opacity:0,transform:'translateY(.5em)'},{opacity:1,transform:'none'}],"
        "{duration:600,easing:'cubic-bezier(.22,.61,.36,1)'})},2400);"
        "const key='image-slots.state.json';"
        "customElements.define('image-slot',class extends HTMLElement{"
        "constructor(){super();this.attachShadow({mode:'open'});"
        "this.shadowRoot.innerHTML='<style>:host{display:block;position:relative;width:100%;"
        "height:100%;min-height:inherit;overflow:hidden;background:rgba(0,0,0,.04);"
        "border-radius:var(--radius-md);font:13px system-ui;color:rgba(0,0,0,.55)}"
        "img{width:100%;height:100%;min-height:inherit;object-fit:cover}."
        "caption{position:absolute;inset:0;display:grid;place-items:center;padding:12px;"
        "text-align:center}.tools{position:absolute;right:6px;bottom:6px}button{cursor:pointer}"
        "</style><img hidden><div class=caption></div><div class=tools>"
        "<button type=button>Bild wählen</button><button type=button>Entfernen</button>"
        "</div><input type=file accept=\"image/png,image/jpeg,image/webp,image/avif\" hidden>';"
        "this.img=this.shadowRoot.querySelector('img');this.input=this.shadowRoot.querySelector('input');"
        "this.cap=this.shadowRoot.querySelector('.caption');"
        "this.cap.textContent=this.getAttribute('placeholder')||'Drop an image';"
        "this.input.onchange=()=>{const f=this.input.files&&this.input.files[0];if(!f)return;"
        "if(!['image/png','image/jpeg','image/webp','image/avif'].includes(f.type))return;"
        "const r=new FileReader();r.onload=()=>this.store(String(r.result));r.readAsDataURL(f)};"
        "this.shadowRoot.querySelectorAll('button')[0].onclick=()=>this.input.click();"
        "this.shadowRoot.querySelectorAll('button')[1].onclick=()=>{this.img.hidden=true;"
        "this.img.removeAttribute('src');this.toggleAttribute('data-filled',false);this.save(null)};"
        "this.addEventListener('dragover',e=>{e.preventDefault()});"
        "this.addEventListener('drop',e=>{e.preventDefault();const f=e.dataTransfer.files[0];"
        "if(f&&f.type.startsWith('image/')){const r=new FileReader();"
        "r.onload=()=>this.store(String(r.result));r.readAsDataURL(f)}})}"
        "connectedCallback(){try{const d=JSON.parse(localStorage.getItem(key)||'{}');"
        "if(d[this.id])this.store(d[this.id],false)}catch(e){}}"
        "store(url,persist=true){this.img.src=url;this.img.hidden=false;"
        "this.toggleAttribute('data-filled',true);if(persist)this.save(url)}"
        "save(url){if(!this.id)return;try{const d=JSON.parse(localStorage.getItem(key)||'{}');"
        "if(url)d[this.id]=url;else delete d[this.id];localStorage.setItem(key,JSON.stringify(d))}"
        "catch(e){}}});})();\n"
        "</script>\n</body></html>\n");
}

int main(int argc, char **argv)
{
    const char *path = argc > 1 ? argv[1] : "OnboardingandProjects_canvablock.html";
    out = fopen(path, "wb");
    if (!out) {
        perror(path);
        return EXIT_FAILURE;
    }

    write_document();

    if (fclose(out) != 0) {
        perror(path);
        return EXIT_FAILURE;
    }
    return EXIT_SUCCESS;
}
