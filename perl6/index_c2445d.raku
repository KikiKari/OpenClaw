#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "b25ada382285f81e65ac49798d0883d5dc09cbc01c2a28a88f6ffed50ab81893", "source_sha256": "c2445d9bf4b0ccf8c05eb944692addc1436cc68504dfc0ab9e6677d90ced3ec9", "target_language": "perl6"}
# index.html — portiert nach perl6
# Quelle: html, workspace@local:skills/github-clones/openclaw/ui/index.html
# auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/ui/index.html
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

class HtmlText {
    has Str $.value is required;
}

class HtmlRaw {
    has Str $.value is required;
}

class HtmlNode {
    has Str $.name is required;
    has @.attrs;
    has @.children;
    has Bool $.void = False;
}

sub text(Str $value --> HtmlText) {
    HtmlText.new(:$value)
}

sub raw(Str $value --> HtmlRaw) {
    HtmlRaw.new(:$value)
}

sub el(Str $name, :@attrs = [], *@children --> HtmlNode) {
    my @void-elements = <meta link>;
    HtmlNode.new(
        :$name,
        :@attrs,
        :@children,
        void => $name eq any(@void-elements),
    )
}

sub escape-html(Str $value --> Str) {
    $value
        .subst('&', '&amp;', :g)
        .subst('<', '&lt;', :g)
        .subst('>', '&gt;', :g)
        .subst('"', '&quot;', :g)
        .subst("'", '&#39;', :g)
}

multi sub render(HtmlText $node --> Str) {
    escape-html($node.value)
}

multi sub render(HtmlRaw $node --> Str) {
    $node.value
}

multi sub render(HtmlNode $node --> Str) {
    my $attributes = $node.attrs.map(-> $attribute {
        ' ' ~ $attribute[0] ~ '="' ~ escape-html($attribute[1]) ~ '"'
    }).join;

    my $opening = '<' ~ $node.name ~ $attributes;

    return $opening ~ ' />' if $node.void;

    $opening ~ '>' ~ $node.children.map({ render($_) }).join
        ~ '</' ~ $node.name ~ '>'
}

my $theme-script = q:to/JS/;
(function () {
  var THEMES = { claw: 1, knot: 1, dash: 1 };
  var MODES = { system: 1, light: 1, dark: 1 };
  var LEGACY = {
    dark: "claw:dark",
    light: "claw:light",
    openknot: "knot:dark",
    fieldmanual: "dash:dark",
    clawdash: "dash:light",
    system: "claw:system",
  };
  try {
    var keys = Object.keys(localStorage);
    var raw;
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].indexOf("openclaw.control.settings.v1") === 0) {
        raw = localStorage.getItem(keys[i]);
        if (raw) break;
      }
    }
    if (!raw) return;
    var s = JSON.parse(raw);
    var t = s && s.theme;
    var m = s && s.themeMode;
    if (typeof t !== "string") t = "";
    if (typeof m !== "string") m = "";
    var legacy = LEGACY[t];
    var theme = THEMES[t] ? t : legacy ? legacy.split(":")[0] : "claw";
    var mode = MODES[m] ? m : legacy ? legacy.split(":")[1] : "system";
    if (mode === "system") {
      mode = window.matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark";
    }
    var resolved =
      theme === "knot"
        ? mode === "light"
          ? "openknot-light"
          : "openknot"
        : theme === "dash"
          ? mode === "light"
            ? "dash-light"
            : "dash"
          : mode === "light"
            ? "light"
            : "dark";
    document.documentElement.setAttribute("data-theme", resolved);
    document.documentElement.setAttribute(
      "data-theme-mode",
      resolved.indexOf("light") !== -1 ? "light" : "dark",
    );
  } catch (e) {}
})();
JS

my $document = '<!doctype html>'
    ~ render(
        el(
            'html',
            :attrs([['lang', 'en']]),
            el(
                'head',
                el('meta', :attrs([['charset', 'UTF-8']])),
                el('meta', :attrs([
                    ['name', 'viewport'],
                    ['content', 'width=device-width, initial-scale=1.0'],
                ])),
                el('title', text('OpenClaw Control')),
                el('meta', :attrs([
                    ['name', 'color-scheme'],
                    ['content', 'dark light'],
                ])),
                el('link', :attrs([
                    ['rel', 'icon'],
                    ['type', 'image/svg+xml'],
                    ['href', '/favicon.svg'],
                ])),
                el('link', :attrs([
                    ['rel', 'icon'],
                    ['type', 'image/png'],
                    ['sizes', '32x32'],
                    ['href', '/favicon-32.png'],
                ])),
                el('link', :attrs([
                    ['rel', 'apple-touch-icon'],
                    ['sizes', '180x180'],
                    ['href', '/apple-touch-icon.png'],
                ])),
                el('script', raw("\n$theme-script\n")),
            ),
            el(
                'body',
                el('openclaw-app'),
                el('script', :attrs([
                    ['type', 'module'],
                    ['src', '/src/main.ts'],
                ])),
            ),
        ),
    )
    ~ "\n";

my $output-path = @*ARGS[0] // die "Usage: raku index.raku <output-file>\n";
spurt($output-path, $document);
