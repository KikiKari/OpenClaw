// abstraction-provenance: {"artifact_sha256": "3f60ae7b5fec44d821e1c1d1f4cc2bf4d08f2800da82738d5ef50458b9a78c6e", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "go"}
// OnboardingandProjects_canvablock.html — portiert nach go
// Quelle: html, Manager: OnboardingandProjects_canvablock.html
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"html"
	"os"
	"sort"
	"strings"
)

type node struct {
	tag      string
	text     string
	raw      string
	attrs    map[string]string
	children []*node
}

func el(tag string, attrs map[string]string, children ...*node) *node {
	return &node{tag: tag, attrs: attrs, children: children}
}

func txt(s string) *node {
	return &node{text: s}
}

func raw(s string) *node {
	return &node{raw: s}
}

func attrs(kv ...string) map[string]string {
	m := make(map[string]string, len(kv)/2)
	for i := 0; i+1 < len(kv); i += 2 {
		m[kv[i]] = kv[i+1]
	}
	return m
}

func div(class, style string, children ...*node) *node {
	a := map[string]string{}
	if class != "" {
		a["class"] = class
	}
	if style != "" {
		a["style"] = style
	}
	return el("div", a, children...)
}

func heading(level, text, style string) *node {
	return el(level, attrs("style", style), txt(text))
}

func link(href, label, class string) *node {
	return el("a", attrs("href", href, "class", class), txt(label))
}

func render(b *strings.Builder, n *node) {
	if n == nil {
		return
	}
	if n.raw != "" {
		b.WriteString(n.raw)
		return
	}
	if n.tag == "" {
		b.WriteString(html.EscapeString(n.text))
		return
	}
	b.WriteByte('<')
	b.WriteString(n.tag)
	keys := make([]string, 0, len(n.attrs))
	for k := range n.attrs {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		b.WriteByte(' ')
		b.WriteString(k)
		b.WriteString(`="`)
		b.WriteString(html.EscapeString(n.attrs[k]))
		b.WriteByte('"')
	}
	b.WriteByte('>')
	switch n.tag {
	case "meta", "link", "img", "input", "br", "hr":
		return
	}
	for _, child := range n.children {
		render(b, child)
	}
	b.WriteString("</")
	b.WriteString(n.tag)
	b.WriteByte('>')
}

const baseCSS = `
:root{
--bg:#FAF8F4;--surface:#FFFFFF;--surface-2:#F1EEE7;--ink:#1B1A17;--ink-2:#3C3A34;
--muted:#6E6A61;--line:#E5E1D8;--line-strong:#D4CFC3;--accent:#A8542F;
--accent-press:#8E4526;--accent-tint:#F1E5DD;--on-accent:#FFFFFF;--accent-2:#2E7D7B;
--accent-3:#C77D2E;--footer-bg:#191815;--footer-fg:#EFEAE0;--footer-muted:#9A958A;
--font-display:'Newsreader',Georgia,'Times New Roman',serif;
--font-sans:'Hanken Grotesk',system-ui,-apple-system,sans-serif;
--font-mono:'JetBrains Mono',ui-monospace,monospace;
--radius-sm:6px;--radius-md:10px;--radius-lg:18px;--radius-pill:999px;
--shadow-sm:0 1px 2px rgba(27,26,23,.06);--shadow-md:0 10px 30px -16px rgba(27,26,23,.22)
}
*{box-sizing:border-box}
html,body{margin:0;padding:0}
body{background:var(--bg);font-family:var(--font-sans);color:var(--ink);line-height:1.5}
a{color:inherit}
.container{max-width:1200px;margin:0 auto;padding-left:24px;padding-right:24px}
header{position:sticky;top:0;z-index:10;background:rgba(250,248,244,.9);backdrop-filter:blur(10px);border-bottom:1px solid var(--line)}
.header-inner{display:flex;align-items:center;justify-content:space-between;gap:24px;padding-top:14px;padding-bottom:14px}
.logo{display:flex;align-items:center;gap:10px;text-decoration:none;font:21px var(--font-display)}
.logo-mark{width:18px;height:18px;background:var(--accent);border-radius:3px;transform:rotate(45deg)}
nav,.nav-actions{display:flex;align-items:center;gap:24px}
nav a,.nav-actions a{text-decoration:none}
.button{display:inline-flex;align-items:center;gap:8px;padding:12px 20px;border-radius:var(--radius-pill);background:var(--accent);color:var(--on-accent);text-decoration:none;font-weight:600}
.button:hover{background:var(--accent-press);transform:translateY(-1px)}
.button.secondary{background:var(--surface);color:var(--ink);border:1px solid var(--line-strong)}
.hero{position:relative;overflow:hidden;min-height:760px;display:flex;align-items:center;background:linear-gradient(165deg,#e8ebde,#eee9dc 55%,#f6f2e9)}
.hero::before{content:"";position:absolute;inset:-15%;background:radial-gradient(ellipse at 16% 70%,rgba(38,132,128,.5),transparent 38%),radial-gradient(ellipse at 86% 72%,rgba(205,120,40,.45),transparent 36%),radial-gradient(ellipse at 50% 110%,rgba(96,122,58,.5),transparent 40%);filter:blur(12px)}
.hero-content{position:relative;z-index:1;width:100%;padding-top:72px;padding-bottom:72px;text-align:center}
.eyebrow{font:12px var(--font-mono);letter-spacing:.16em;text-transform:uppercase;color:var(--muted)}
h1,h2,h3,p{margin-top:0}
h1,h2,h3{font-family:var(--font-display);font-weight:400}
h1{font-size:clamp(40px,6vw,80px);line-height:1;letter-spacing:-.025em;margin:25px auto;max-width:18ch}
h2{font-size:clamp(30px,4vw,46px);line-height:1.08;letter-spacing:-.02em}
.hero-copy{max-width:56ch;margin:24px auto;color:var(--ink-2);font-size:18px}
.hero-orb{width:min(42vw,410px);aspect-ratio:1;margin:32px auto;position:relative;border-radius:50%;background:radial-gradient(circle at 35% 25%,rgba(255,255,255,.95),rgba(110,200,190,.6) 35%,rgba(84,99,143,.8) 70%,rgba(27,40,70,.95));box-shadow:inset 0 8px 36px rgba(255,255,255,.7),0 40px 70px -34px rgba(45,55,40,.5);animation:float 6s ease-in-out infinite}
.hero-orb::after{content:"";position:absolute;inset:12%;border:1px solid rgba(255,255,255,.6);border-radius:50%;box-shadow:0 0 50px rgba(255,255,255,.5)}
.orbit{position:absolute;inset:-12%;border:1px solid rgba(46,125,123,.25);border-radius:50%;animation:spin 22s linear infinite}
.orbit-label{position:absolute;left:4%;top:15%;background:var(--bg);padding:5px 10px;border-radius:var(--radius-pill);font:11px var(--font-mono)}
.section{padding:96px 0}
.section-heading{max-width:60ch;margin-bottom:48px}
.section-heading p{font-size:17px;color:var(--ink-2);max-width:52ch}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:20px}
.card{padding:28px;border:1px solid var(--line);border-radius:var(--radius-lg);background:var(--surface);text-decoration:none;transition:transform .2s,box-shadow .2s}
.card:hover{transform:translateY(-4px);box-shadow:var(--shadow-md)}
.card-icon{width:46px;height:46px;border-radius:var(--radius-md);display:grid;place-items:center;background:var(--surface-2);color:var(--accent-2);font-size:22px}
.card h3{font-size:22px;margin:18px 0 8px}
.card p,.muted{color:var(--muted)}
.spotlight{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:48px;align-items:center;padding:40px;border:1px solid var(--line);border-radius:var(--radius-lg);background:var(--surface)}
.image-slot{display:grid;place-items:center;min-height:260px;width:100%;border:1px dashed rgba(0,0,0,.3);border-radius:var(--radius-md);background:linear-gradient(135deg,#e8ebde,#f1eee7);color:var(--muted);overflow:hidden}
.image-slot img{width:100%;height:100%;min-height:260px;object-fit:cover}
.steps{background:var(--surface-2);border-top:1px solid var(--line);border-bottom:1px solid var(--line)}
.step{border-top:1px solid var(--line-strong);padding-top:20px}
.step-number{font:13px var(--font-mono);color:var(--accent)}
.cta{text-align:center;background:radial-gradient(ellipse at 50% 0%,rgba(46,125,123,.12),transparent 60%),radial-gradient(ellipse at 82% 100%,rgba(199,125,46,.13),transparent 60%);padding:120px 0}
.cta p{font-size:18px;color:var(--ink-2);max-width:48ch;margin:0 auto 24px}
footer{background:var(--footer-bg);color:var(--footer-fg)}
footer a{text-decoration:none}
.footer-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:36px}
footer h4{font:11px var(--font-mono);letter-spacing:.14em;text-transform:uppercase;color:var(--footer-muted)}
footer p,footer li{color:var(--footer-muted);font-size:14px}
footer ul{list-style:none;padding:0;line-height:2}
.footer-bottom{border-top:1px solid rgba(255,255,255,.15);margin-top:40px;padding-top:20px;font:11px var(--font-mono);color:var(--footer-muted)}
[data-reveal]{opacity:0;transform:translateY(18px);transition:opacity .8s,transform .8s}
[data-reveal].visible{opacity:1;transform:none}
@keyframes float{50%{transform:translateY(-10px)}}
@keyframes spin{to{transform:rotate(360deg)}}
@media(max-width:760px){nav{display:none}.hero{min-height:0}.hero-content{padding:70px 0}.hero-orb{width:min(70vw,360px)}.section{padding:68px 0}.spotlight{padding:24px}}
@media(prefers-reduced-motion:reduce){*,*::before,*::after{animation-duration:.01ms!important;transition-duration:.01ms!important;scroll-behavior:auto!important}}
@media print{@page{margin:.5cm}section,article,figure,table{break-inside:avoid}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
`

const pageScript = `
document.addEventListener('DOMContentLoaded',()=>{
  const observer=new IntersectionObserver(entries=>entries.forEach(entry=>{
    if(entry.isIntersecting){entry.target.classList.add('visible');observer.unobserve(entry.target)}
  }),{threshold:.08});
  document.querySelectorAll('[data-reveal]').forEach(el=>observer.observe(el));
  const verbs=['recherchiert','verbindet','erstellt','analysiert','übersetzt'];
  const target=document.querySelector('[data-verb]');
  if(target){let i=0;setInterval(()=>{i=(i+1)%verbs.length;target.textContent=verbs[i]},2400)}
  document.querySelectorAll('image-slot').forEach(slot=>{
    slot.addEventListener('dragover',e=>{e.preventDefault();slot.style.outline='2px solid #A8542F'});
    slot.addEventListener('dragleave',()=>slot.style.outline='');
    slot.addEventListener('drop',e=>{
      e.preventDefault();slot.style.outline='';
      const file=e.dataTransfer.files[0];
      if(!file||!file.type.startsWith('image/'))return;
      const reader=new FileReader();
      reader.onload=()=>{slot.replaceChildren(Object.assign(document.createElement('img'),{src:reader.result,alt:''}))};
      reader.readAsDataURL(file);
    });
  });
});
`

func featureCard(icon, title, description, path string) *node {
	return el("a", attrs("class", "card", "data-reveal", "true", "href", "#funktionen"),
		div("card-icon", "", txt(icon)),
		heading("h3", title, ""),
		el("p", nil, txt(description)),
		el("span", attrs("class", "eyebrow"), txt(path+" →")),
	)
}

func makePage() *node {
	head := el("head", nil,
		el("meta", attrs("charset", "utf-8")),
		el("meta", attrs("name", "viewport", "content", "width=device-width, initial-scale=1")),
		el("meta", attrs("name", "theme-color", "content", "#FAF8F4")),
		el("title", nil, txt("Onboarding and Projects")),
		el("link", attrs("rel", "preconnect", "href", "https://fonts.googleapis.com")),
		el("link", attrs("rel", "preconnect", "href", "https://fonts.gstatic.com", "crossorigin", "")),
		el("link", attrs("rel", "stylesheet", "href", "https://fonts.googleapis.com/css2?family=Newsreader:ital,opsz,wght@0,6..72,300;0,6..72,400;0,6..72,500;1,6..72,400;1,6..72,500&family=Hanken+Grotesk:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500&display=swap")),
		el("style", nil, raw(baseCSS)),
	)
	header := el("header", nil,
		div("container header-inner", "",
			el("a", attrs("class", "logo", "href", "#top"),
				div("logo-mark", ""),
				txt("Projekt"),
			),
			el("nav", nil,
				link("#funktionen", "Projekt", ""),
				link("#funktionen", "Funktionen", ""),
				link("#schritte", "Ressourcen", ""),
			),
			div("nav-actions", "",
				link("#cta", "Anmelden", ""),
				el("a", attrs("class", "button", "href", "#cta"), txt("Ausprobieren")),
			),
		),
	)
	hero := el("section", attrs("class", "hero", "id", "top"),
		div("container hero-content", "",
			el("span", attrs("class", "eyebrow"), txt("Platzhalter — Projekt")),
			el("h1", nil,
				txt("Ihr Projekt "),
				el("em", attrs("style", "color:var(--accent)"), txt("")),
				el("span", attrs("data-verb", "true", "style", "color:var(--accent);font-style:italic"), txt("recherchiert")),
			),
			div("hero-orb", "",
				div("orbit", ""),
				el("span", attrs("class", "orbit-label"), txt("Projekt A")),
			),
			el("p", attrs("class", "hero-copy"), txt("Eine editoriale Platzhalter-Subline, die das Projektversprechen in einem ruhigen Satz zusammenfasst. Den finalen Text fügen Sie später ein.")),
			div("nav-actions", "justify-content:center;flex-wrap:wrap",
				el("a", attrs("class", "button", "href", "#cta"), txt("Jetzt starten →")),
				el("a", attrs("class", "button secondary", "href", "#funktionen"), txt("Mehr erfahren")),
			),
		),
	)
	features := el("section", attrs("class", "section", "id", "funktionen"),
		div("container", "",
			div("section-heading", "",
				el("span", attrs("class", "eyebrow"), txt("Funktionen")),
				heading("h2", "Bausteine, die sich wiederverwenden lassen.", ""),
				el("p", nil, txt("Platzhalter-Beschreibung der Funktionsebene. Jede Karte ist eine wiederverwendbare Komponente mit Icon, Titel, Kurztext und internem Link.")),
			),
			div("grid", "",
				featureCard("○", "Feature Eins", "Kurzer Platzhalter-Text, der den Nutzen dieses Bausteins in ein bis zwei Sätzen beschreibt.", "/funktion-eins"),
				featureCard("◇", "Feature Zwei", "Kurzer Platzhalter-Text, der den Nutzen dieses Bausteins in ein bis zwei Sätzen beschreibt.", "/funktion-zwei"),
				featureCard("+", "Feature Drei", "Kurzer Platzhalter-Text, der den Nutzen dieses Bausteins in ein bis zwei Sätzen beschreibt.", "/funktion-drei"),
			),
		),
	)
	spotlight := el("section", attrs("class", "section", "style", "padding-top:24px"),
		div("container", "",
			div("spotlight", "",
				div("", "",
					el("span", attrs("class", "eyebrow"), txt("Im Detail")),
					heading("h2", "Ein hervorgehobener Funktionsblock.", ""),
					el("p", attrs("class", "muted"), txt("Platzhalter-Absatz für eine tiefer gehende Funktion. Hier steht später eine genauere Beschreibung mit konkretem Nutzen.")),
					el("ul", nil,
						el("li", nil, txt("Platzhalter-Vorteil eins")),
						el("li", nil, txt("Platzhalter-Vorteil zwei")),
						el("li", nil, txt("Platzhalter-Vorteil drei")),
					),
					link("#funktionen", "/mehr-erfahren →", "eyebrow"),
				),
				el("image-slot", attrs("class", "image-slot", "id", "spotlight-shot", "aria-label", "Bild ablegen — produkt-shot"),
					txt("Bild ablegen — produkt-shot"),
				),
			),
		),
	)
	steps := el("section", attrs("class", "section steps", "id", "schritte"),
		div("container", "",
			div("section-heading", "",
				el("span", attrs("class", "eyebrow"), txt("Schritte")),
				heading("h2", "Wie es funktioniert", ""),
			),
			div("grid", "",
				step("01", "Schritt eins", "Platzhalter-Text, der den ersten Schritt in ein bis zwei Sätzen erklärt."),
				step("02", "Schritt zwei", "Platzhalter-Text, der den zweiten Schritt in ein bis zwei Sätzen erklärt."),
				step("03", "Schritt drei", "Platzhalter-Text, der den dritten Schritt in ein bis zwei Sätzen erklärt."),
			),
		),
	)
	cta := el("section", attrs("class", "cta", "id", "cta"),
		div("container", "",
			el("span", attrs("class", "eyebrow"), txt("Loslegen")),
			heading("h2", "Bereit für den nächsten Schritt?", ""),
			el("p", nil, txt("Platzhalter-Schlusssatz, der zur Handlung auffordert.")),
			div("nav-actions", "justify-content:center;flex-wrap:wrap",
				el("a", attrs("class", "button", "href", "#top"), txt("Jetzt starten →")),
				el("a", attrs("class", "button secondary", "href", "#funktionen"), txt("Demo ansehen")),
			),
		),
	)
	footer := el("footer", nil,
		div("container", "padding-top:64px;padding-bottom:32px",
			div("footer-grid", "",
				div("", "",
					el("a", attrs("class", "logo", "href", "#top"),
						div("logo-mark", ""), txt("Projekt"),
					),
					el("p", nil, txt("Platzhalter-Tagline für das Projekt.")),
				),
				footerColumn("Projekt", []string{"Funktionen", "Schritte", "Preise"}, []string{"#funktionen", "#schritte", "#cta"}),
				footerColumn("Unternehmen", []string{"Über uns", "Blog", "Kontakt"}, []string{"#", "#", "#"}),
				footerColumn("Rechtliches", []string{"Datenschutz", "Impressum", "AGB"}, []string{"#", "#", "#"}),
			),
			div("footer-bottom", "",
				txt("© 2026 PRODUKT — PLATZHALTER"),
			),
		),
	)
	body := el("body", nil, header, hero, features, spotlight, steps, cta, footer,
		el("script", nil, raw(pageScript)),
	)
	return el("html", attrs("lang", "de"), head, body)
}

func step(number, title, description string) *node {
	return div("step", "",
		el("span", attrs("class", "step-number"), txt(number)),
		heading("h3", title, "font-size:24px;margin:8px 0"),
		el("p", attrs("class", "muted"), txt(description)),
	)
}

func footerColumn(title string, labels, hrefs []string) *node {
	items := make([]*node, 0, len(labels))
	for i, label := range labels {
		href := "#"
		if i < len(hrefs) {
			href = hrefs[i]
		}
		items = append(items, el("li", nil, link(href, label, "")))
	}
	return div("", "",
		el("h4", nil, txt(title)),
		el("ul", nil, items...),
	)
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "Verwendung: generator <Ausgabedatei>")
		os.Exit(2)
	}
	var out strings.Builder
	out.WriteString("<!DOCTYPE html>")
	render(&out, makePage())
	if err := os.WriteFile(os.Args[1], []byte(out.String()), 0644); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
