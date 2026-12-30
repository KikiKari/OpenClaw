#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "8271824f1f727eea7d21d385c49812f5cd6a83f706fc4345569e70c9e96ae6d4", "source_sha256": "284ec2c382680f4605fc6954ec4962a60c68e2698a3daa2fc72ac627fbe3a14b", "target_language": "perl6"}
# language.css — portiert nach perl6
# Quelle: css, Projects@abstractions:css/language.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

sub declaration(Str $name, Str $value --> Array) {
    [$name, $value]
}

sub rule($selectors, *@declarations --> Hash) {
    {
        kind         => 'rule',
        selectors    => ($selectors ~~ Array ?? $selectors !! [$selectors]),
        declarations => @declarations.Array,
    }
}

sub comment(Str $text --> Hash) {
    { kind => 'comment', text => $text }
}

sub media(Str $query, *@children --> Hash) {
    {
        kind     => 'media',
        query    => $query,
        children => @children.Array,
    }
}

sub render-node($node, Int $level = 0 --> Str) {
    my $indent = ' ' x $level;

    given $node<kind> {
        when 'comment' {
            return "$indent/* {$node<text>} */\n";
        }
        when 'rule' {
            my $selectors = $node<selectors>.join(', ');
            my $output = "$indent$selectors \{\n";
            for $node<declarations>.list -> $decl {
                $output ~= "$indent    {$decl[0]}: {$decl[1]};\n";
            }
            $output ~= "$indent\}\n\n";
            return $output;
        }
        when 'media' {
            my $output = "$indent\@media {$node<query>} \{\n";
            for $node<children>.list -> $child {
                $output ~= render-node($child, $level + 4);
            }
            $output ~= "$indent\}\n\n";
            return $output;
        }
        default {
            die "Unknown document node kind: {$node<kind>}";
        }
    }
}

my @document;

@document.push(comment('abstraction-provenance: {"artifact_sha256": "b0a58ce2ef77f0cb611635f6e0b3487157c5206699dab86314850b15197ec634", "source_sha256": "0f3530ed5a95fa71241e65119ede0362d09d6dbde8fbabfc84d844298613edb6", "target_language": "css"}'));
@document.push(comment('language.html — portiert nach css'));
@document.push(comment('Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/raku/language.html'));
@document.push(comment('auch in: OpenClaw@gateway2:skills/scripting-utils/references/raku/language.html'));
@document.push(comment('Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py'));
@document.push(comment('Base styles from HTML document'));

@document.push(rule('html',
    declaration('scroll-padding-top', '60px'),
));

@document.push(rule('body',
    declaration('font-family', 'Arial, sans-serif'),
    declaration('margin', '0'),
    declaration('padding', '0'),
    declaration('background-color', '#fff'),
    declaration('color', '#333'),
));

@document.push(comment('Navigation styles'));

@document.push(rule('.navbar',
    declaration('position', 'fixed'),
    declaration('top', '0'),
    declaration('width', '100%'),
    declaration('background-color', '#333'),
    declaration('z-index', '1000'),
    declaration('display', 'flex'),
    declaration('flex-wrap', 'wrap'),
    declaration('align-items', 'center'),
    declaration('justify-content', 'space-between'),
));

@document.push(rule('.navbar-item',
    declaration('padding', '0.5rem 1rem'),
));

@document.push(rule('.navbar-logo',
    declaration('display', 'flex'),
    declaration('align-items', 'center'),
));

@document.push(rule('.navbar-logo img',
    declaration('height', '38px'),
    declaration('width', '52.83px'),
));

@document.push(rule('.navbar-logo-tm',
    declaration('font-size', '0.8rem'),
    declaration('margin-left', '0.5rem'),
    declaration('color', '#fff'),
));

@document.push(rule('.navbar-menu',
    declaration('display', 'flex'),
    declaration('flex-grow', '1'),
    declaration('justify-content', 'space-between'),
));

@document.push(rule(['.navbar-start', '.navbar-end'],
    declaration('display', 'flex'),
    declaration('align-items', 'center'),
));

@document.push(rule('.navbar-dropdown',
    declaration('background-color', '#333'),
    declaration('border-radius', '4px'),
    declaration('display', 'none'),
    declaration('min-width', '160px'),
    declaration('position', 'absolute'),
    declaration('z-index', '1'),
));

@document.push(rule('.navbar-dropdown.is-right',
    declaration('right', '0'),
));

@document.push(rule('.navbar-dropdown.is-rounded',
    declaration('border-radius', '4px'),
));

@document.push(rule(['.navbar-link:hover + .navbar-dropdown', '.navbar-dropdown:hover'],
    declaration('display', 'block'),
));

@document.push(rule('.navbar-divider',
    declaration('background-color', '#666'),
    declaration('border', 'none'),
    declaration('height', '1px'),
    declaration('margin', '0.5rem 0'),
));

@document.push(rule('.navbar-item.has-dropdown',
    declaration('position', 'relative'),
));

@document.push(rule('.navbar-item.has-dropdown:hover .navbar-dropdown',
    declaration('display', 'block'),
));

@document.push(rule('.field.has-addons',
    declaration('display', 'flex'),
));

@document.push(rule('.control',
    declaration('position', 'relative'),
));

@document.push(rule('.input',
    declaration('padding', '0.5rem'),
    declaration('border', '1px solid #ccc'),
    declaration('border-radius', '4px'),
));

@document.push(rule('.button',
    declaration('padding', '0.5rem 1rem'),
    declaration('background-color', '#007bff'),
    declaration('color', 'white'),
    declaration('border', 'none'),
    declaration('border-radius', '4px'),
    declaration('cursor', 'pointer'),
));

@document.push(rule('.button:hover',
    declaration('background-color', '#0056b3'),
));

@document.push(comment('Modal styles'));

@document.push(rule('.modal',
    declaration('display', 'none'),
    declaration('position', 'fixed'),
    declaration('z-index', '1001'),
    declaration('left', '0'),
    declaration('top', '0'),
    declaration('width', '100%'),
    declaration('height', '100%'),
    declaration('overflow', 'auto'),
    declaration('background-color', 'rgba(0,0,0,0.4)'),
));

@document.push(rule('.modal-background',
    declaration('position', 'fixed'),
    declaration('top', '0'),
    declaration('left', '0'),
    declaration('width', '100%'),
    declaration('height', '100%'),
    declaration('background-color', 'rgba(0,0,0,0.4)'),
));

@document.push(rule('.modal-content',
    declaration('background-color', '#fefefe'),
    declaration('margin', '15% auto'),
    declaration('padding', '20px'),
    declaration('border', '1px solid #888'),
    declaration('width', '80%'),
    declaration('max-width', '600px'),
    declaration('border-radius', '4px'),
));

@document.push(rule('.modal-close',
    declaration('color', '#aaa'),
    declaration('float', 'right'),
    declaration('font-size', '28px'),
    declaration('font-weight', 'bold'),
    declaration('cursor', 'pointer'),
));

@document.push(rule(['.modal-close:hover', '.modal-close:focus'],
    declaration('color', 'black'),
));

@document.push(comment('Layout styles'));

@document.push(rule('.tile',
    declaration('display', 'flex'),
    declaration('flex-wrap', 'wrap'),
));

@document.push(rule('.tile.is-ancestor',
    declaration('margin', '0 -0.75rem'),
));

@document.push(rule('.tile.is-parent',
    declaration('padding', '0.75rem'),
));

@document.push(rule('.tile.is-2',
    declaration('flex', 'none'),
    declaration('width', '16.66667%'),
));

@document.push(rule('.tile.is-hidden',
    declaration('display', 'none'),
));

@document.push(rule('.section',
    declaration('padding', '3rem 0'),
));

@document.push(rule('.container',
    declaration('max-width', '1200px'),
    declaration('margin', '0 auto'),
    declaration('padding', '0 1rem'),
));

@document.push(rule('.columns',
    declaration('display', 'flex'),
    declaration('flex-wrap', 'wrap'),
));

@document.push(rule('.one-col',
    declaration('width', '100%'),
));

@document.push(comment('Content styles'));

@document.push(rule('.page-header',
    declaration('text-align', 'center'),
    declaration('padding', '2rem 0'),
));

@document.push(rule('.page-title',
    declaration('font-size', '2.5rem'),
    declaration('font-weight', 'bold'),
    declaration('margin-bottom', '1rem'),
));

@document.push(rule('.page-subtitle',
    declaration('font-size', '1.2rem'),
    declaration('color', '#666'),
));

@document.push(rule('.camelia',
    declaration('display', 'block'),
    declaration('margin', '2rem auto'),
    declaration('max-width', '300px'),
    declaration('height', 'auto'),
));

@document.push(rule('.raku-h2',
    declaration('font-size', '2rem'),
    declaration('margin', '2rem 0 1rem 0'),
    declaration('color', '#333'),
));

@document.push(rule('.raku-anchor',
    declaration('text-decoration', 'none'),
    declaration('color', '#007bff'),
    declaration('margin-left', '0.5rem'),
));

@document.push(rule('.raku-anchor:hover',
    declaration('text-decoration', 'underline'),
));

@document.push(comment('Footer styles'));

@document.push(rule('.footer',
    declaration('background-color', '#f8f9fa'),
    declaration('padding', '2rem 0'),
    declaration('border-top', '1px solid #dee2e6'),
));

@document.push(rule('.level',
    declaration('display', 'flex'),
    declaration('justify-content', 'space-between'),
    declaration('align-items', 'center'),
));

@document.push(rule(['.level-left', '.level-right'],
    declaration('display', 'flex'),
    declaration('align-items', 'center'),
));

@document.push(rule('.level-item',
    declaration('margin', '0 1rem'),
));

@document.push(comment('Toggle switches'));

@document.push(rule(['.chyronToggle', '.centreToggle'],
    declaration('display', 'inline-block'),
    declaration('position', 'relative'),
    declaration('width', 'var(--switch-width, 8em)'),
    declaration('height', '2em'),
    declaration('background-color', '#ddd'),
    declaration('border-radius', '1em'),
    declaration('cursor', 'pointer'),
));

@document.push(rule(['.chyronToggle input', '.centreToggle input'],
    declaration('opacity', '0'),
    declaration('width', '0'),
    declaration('height', '0'),
));

@document.push(rule(['.chyronToggle .text', '.centreToggle .text'],
    declaration('position', 'absolute'),
    declaration('top', '50%'),
    declaration('left', '50%'),
    declaration('transform', 'translate(-50%, -50%)'),
    declaration('font-size', '0.8rem'),
    declaration('font-weight', 'bold'),
    declaration('color', '#333'),
));

@document.push(rule(['.chyronToggle .on', '.chyronToggle .off', '.centreToggle .on', '.centreToggle .off'],
    declaration('position', 'absolute'),
    declaration('top', '50%'),
    declaration('transform', 'translateY(-50%)'),
    declaration('font-size', '0.7rem'),
    declaration('color', '#666'),
));

@document.push(rule(['.chyronToggle .on', '.centreToggle .on'],
    declaration('left', '0.5em'),
));

@document.push(rule(['.chyronToggle .off', '.centreToggle .off'],
    declaration('right', '0.5em'),
));

@document.push(comment('Search styles'));

@document.push(rule('.autoComplete_options',
    declaration('position', 'relative'),
));

@document.push(rule('.ss-selected',
    declaration('font-weight', 'bold'),
    declaration('color', '#007bff'),
));

@document.push(rule('.options-search-controls',
    declaration('display', 'flex'),
    declaration('flex-direction', 'column'),
    declaration('gap', '1rem'),
));

@document.push(comment('Edit button'));

@document.push(rule('.page-edit',
    declaration('position', 'absolute'),
    declaration('top', '1rem'),
    declaration('right', '1rem'),
    declaration('z-index', '100'),
));

@document.push(rule('.page-edit-button',
    declaration('background-color', '#007bff'),
    declaration('color', 'white'),
    declaration('border', 'none'),
    declaration('border-radius', '4px'),
    declaration('padding', '0.5rem'),
    declaration('cursor', 'pointer'),
    declaration('text-decoration', 'none'),
    declaration('display', 'inline-block'),
));

@document.push(rule('.page-edit-button:hover',
    declaration('background-color', '#0056b3'),
));

@document.push(rule('.icon',
    declaration('display', 'inline-block'),
));

@document.push(comment('Responsive adjustments'));

my @responsive-rules;
@responsive-rules.push(rule('.navbar-menu',
    declaration('flex-direction', 'column'),
));

@responsive-rules.push(rule(['.navbar-start', '.navbar-end'],
    declaration('flex-direction', 'column'),
    declaration('align-items', 'flex-start'),
));

@responsive-rules.push(rule('.tile.is-2',
    declaration('width', '100%'),
));

@document.push(media('screen and (max-width: 768px)', |@responsive-rules));

if @*ARGS.elems != 1 {
    note "Usage: {$*PROGRAM-NAME} OUTPUT_FILE";
    exit 2;
}

my $css = @document.map({ render-node($_) }).join;
spurt(@*ARGS[0], $css);
