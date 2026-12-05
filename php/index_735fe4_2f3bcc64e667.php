<?php
// abstraction-provenance: {"artifact_sha256": "344382030e34624a93e3d7900ff9ec00e1e68864c80ca3136c8321109e4d8a4c", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "php"}
// index.html — portiert nach php
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

$outputPath = $argv[1] ?? ($_GET['out'] ?? 'index.html');

$doc = new DOMDocument('1.0', 'UTF-8');
$doc->formatOutput = true;

$doctype = $doc->implementation->createDocumentType('html');
$doc->appendChild($doctype);

$html = $doc->createElement('html');
$html->setAttribute('lang', 'de');
$doc->appendChild($html);

$head = $doc->createElement('head');
$html->appendChild($head);

$metaCharset = $doc->createElement('meta');
$metaCharset->setAttribute('charset', 'utf-8');
$head->appendChild($metaCharset);

$linkIcon = $doc->createElement('link');
$linkIcon->setAttribute('rel', 'icon');
$linkIcon->setAttribute('href', '/favicon.ico');
$head->appendChild($linkIcon);

$metaViewport = $doc->createElement('meta');
$metaViewport->setAttribute('name', 'viewport');
$metaViewport->setAttribute('content', 'width=device-width, initial-scale=1');
$head->appendChild($metaViewport);

$metaTheme = $doc->createElement('meta');
$metaTheme->setAttribute('name', 'theme-color');
$metaTheme->setAttribute('content', '#0b1020');
$head->appendChild($metaTheme);

$metaDescription = $doc->createElement('meta');
$metaDescription->setAttribute('name', 'description');
$metaDescription->setAttribute(
    'content',
    'OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch.'
);
$head->appendChild($metaDescription);

$linkApple = $doc->createElement('link');
$linkApple->setAttribute('rel', 'apple-touch-icon');
$linkApple->setAttribute('href', '/logo192.png');
$head->appendChild($linkApple);

$head->appendChild($doc->createComment(
    "\n      manifest.json provides metadata used when your web app is installed on a\n      user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/\n    "
));

$linkManifest = $doc->createElement('link');
$linkManifest->setAttribute('rel', 'manifest');
$linkManifest->setAttribute('href', '/manifest.json');
$head->appendChild($linkManifest);

$title = $doc->createElement('title');
$title->appendChild($doc->createTextNode('OpenClaw'));
$head->appendChild($title);

$body = $doc->createElement('body');
$html->appendChild($body);

$noscript = $doc->createElement('noscript');
$noscript->appendChild($doc->createTextNode('You need to enable JavaScript to run this app.'));
$body->appendChild($noscript);

$root = $doc->createElement('div');
$root->setAttribute('id', 'root');
$body->appendChild($root);

$body->appendChild($doc->createComment(
    "\n      This HTML file is a template.\n      If you open it directly in the browser, you will see an empty page.\n\n      You can add webfonts, meta tags, or analytics to this file.\n      The build step will place the bundled scripts into the <body> tag.\n\n      To begin the development, run `npm start` or `yarn start`.\n      To create a production bundle, use `npm run build` or `yarn build`.\n    "
));

$script = $doc->createElement('script');
$script->setAttribute('type', 'module');
$script->setAttribute('src', '/src/index.jsx');
$html->appendChild($script);

file_put_contents($outputPath, $doc->saveHTML());
