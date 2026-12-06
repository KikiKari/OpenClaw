#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "bb32c69b4a470fe496ab9cc406ed0bc1335df46438af16f287e45cd69acab927", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "perl6"}
# index.html — portiert nach perl6
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

sub MAIN(Str $file = 'index.html') {
    my $doc = render-document();
    spurt $file, $doc;
    note "Geschrieben nach $file";
}

sub void-tag(Str $name, @attrs, Int $indent --> Str) {
    my $pad = '  ' x $indent;
    my $a = @attrs.map({ .key ~ '="' ~ .value ~ '"' }).join(' ');
    return $pad ~ '<' ~ $name ~ ' ' ~ $a ~ ' />';
}

sub render-head(--> Array) {
    my @lines;
    @lines.push('  <head>');
    @lines.push(void-tag('meta', [charset => 'utf-8'], 2));
    @lines.push(void-tag('link', [rel => 'icon', href => '/favicon.ico'], 2));
    @lines.push(void-tag('meta', [name => 'viewport', content => 'width=device-width, initial-scale=1'], 2));
    @lines.push(void-tag('meta', [name => 'theme-color', content => '#0b1020'], 2));
    @lines.push('    <meta');
    @lines.push('      name="description"');
    @lines.push('      content="OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch."');
    @lines.push('    />');
    @lines.push(void-tag('link', [rel => 'apple-touch-icon', href => '/logo192.png'], 2));
    @lines.push('    <!--');
    @lines.push('      manifest.json provides metadata used when your web app is installed on a');
    @lines.push("      user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/");
    @lines.push('    -->');
    @lines.push(void-tag('link', [rel => 'manifest', href => '/manifest.json'], 2));
    @lines.push('    <title>OpenClaw</title>');
    @lines.push('  </head>');
    return @lines;
}

sub render-body(--> Array) {
    my @lines;
    @lines.push('  <body>');
    @lines.push('    <noscript>You need to enable JavaScript to run this app.</noscript>');
    @lines.push('    <div id="root"></div>');
    @lines.push('    <!--');
    @lines.push('      This HTML file is a template.');
    @lines.push('      If you open it directly in the browser, you will see an empty page.');
    @lines.push('');
    @lines.push('      You can add webfonts, meta tags, or analytics to this file.');
    @lines.push('      The build step will place the bundled scripts into the <body> tag.');
    @lines.push('');
    @lines.push('      To begin the development, run `npm start` or `yarn start`.');
    @lines.push('      To create a production bundle, use `npm run build` or `yarn build`.');
    @lines.push('    -->');
    @lines.push('  </body>');
    return @lines;
}

sub render-document(--> Str) {
    my @lines;
    @lines.push('<!DOCTYPE html>');
    @lines.push('<html lang="de">');
    @lines.append(render-head());
    @lines.append(render-body());
    @lines.push('  <script type="module" src="/src/index.jsx"></script>');
    @lines.push('</html>');
    return @lines.join("\n") ~ "\n";
}
