#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "1bed3d28aa68b88242e36f573fed7802d811f2db6470fc73e39d9fd740935ce8", "source_sha256": "0780cb6fe4093c67673311f3703cf31cebcec07ff947e5ee53ba1a533e9a2a99", "target_language": "perl5"}
# dream-diary-preview-v3.html — portiert nach perl5
# Quelle: html, Manager: dream-diary-preview-v3.html
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));

use Encode qw(encode);

my $output_path = shift @ARGV
  or die "Usage: $0 OUTPUT_FILE\n";

die "Unexpected extra arguments\n" if @ARGV;

sub escape_html {
    my ($value) = @_;
    $value = '' unless defined $value;
    $value =~ s/&/&amp;/g;
    $value =~ s/</&lt;/g;
    $value =~ s/>/&gt;/g;
    $value =~ s/"/&quot;/g;
    $value =~ s/'/&#39;/g;
    return $value;
}

sub text_node {
    return escape_html($_[0]);
}

sub element {
    my ($name, $attributes, @children) = @_;
    my $html = "<$name";
    for my $key (sort keys %{$attributes || {}}) {
        next unless defined $attributes->{$key};
        $html .= ' ' . $key . '="' . escape_html($attributes->{$key}) . '"';
    }

    my %void = map { $_ => 1 } qw(meta img input br hr area base col embed link source track wbr);
    return "$html />" if $void{$name};

    return $html . '>' . join('', @children) . "</$name>";
}

my $css = <<'CSS';
:root {
  --bg:#0a0d14; --panel:#12151e; --border:#1e2230; --text:#c8cdd8;
  --text-strong:#e8ecf4; --muted:#6b7280; --accent:#ff4d4d;
  --accent-muted:#b34747; --accent-subtle:rgba(255,77,77,.06);
  --accent-2:#fbbf24; --ok:#22c55e; --ok-muted:#4ade80;
  --mono:"SF Mono","Fira Code","JetBrains Mono",monospace;
  --radius-full:9999px;
}
*{margin:0;padding:0;box-sizing:border-box}
body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;background:var(--bg);color:var(--text);overflow-x:hidden;height:100vh}
.dreams-page{display:flex;flex-direction:column;height:100vh}
.dreams__tabs{display:flex;align-items:center;gap:2px;padding:6px 8px;flex-shrink:0}
.dreams__tab{padding:4px 14px;border:0;border-radius:6px;background:transparent;color:var(--muted);font:500 11px inherit;letter-spacing:.04em;text-transform:uppercase;cursor:pointer;transition:color 140ms,background 140ms}
.dreams__tab:hover{color:var(--text)}
.dreams__tab--active{color:var(--text);background:color-mix(in oklab,var(--panel) 80%,transparent)}
.dreams{position:relative;display:flex;flex-direction:column;align-items:center;justify-content:center;flex:1;overflow:hidden;user-select:none}
.dreams__lobster{animation:dreams-breathe 4s ease-in-out infinite;filter:drop-shadow(0 0 40px rgba(255,77,77,.25))}
.dreams__lobster svg{width:160px;height:160px}
@keyframes dreams-breathe{0%,100%{transform:scale(1) translateY(0)}50%{transform:scale(1.04) translateY(-4px)}}
.dreams__z{position:absolute;font-family:var(--mono);font-weight:700;color:var(--accent);opacity:0;animation:dreams-float-z 4s ease-out infinite}
.dreams__z:nth-child(14){font-size:14px;right:calc(50% - 100px);top:calc(50% - 80px);animation-delay:0s}
.dreams__z:nth-child(15){font-size:20px;right:calc(50% - 130px);top:calc(50% - 120px);animation-delay:1.2s}
.dreams__z:nth-child(16){font-size:28px;right:calc(50% - 160px);top:calc(50% - 170px);animation-delay:2.4s}
@keyframes dreams-float-z{0%{opacity:0;transform:translateY(10px) rotate(-5deg)}15%{opacity:.7}80%{opacity:.3}100%{opacity:0;transform:translateY(-40px) rotate(10deg)}}
.dreams__star{position:absolute;border-radius:50%;animation:dreams-twinkle 3s ease-in-out infinite alternate}
@keyframes dreams-twinkle{0%{opacity:.15;transform:scale(.8)}100%{opacity:.7;transform:scale(1.2)}}
.dreams__moon{position:absolute;top:40px;right:80px;width:64px;height:64px;border-radius:50%;background:radial-gradient(circle at 35% 35%,#fef3c7,#fbbf24);box-shadow:0 0 40px rgba(251,191,36,.2),0 0 80px rgba(251,191,36,.08);opacity:.7;animation:dreams-moon-glow 8s ease-in-out infinite alternate}
@keyframes dreams-moon-glow{0%{box-shadow:0 0 40px rgba(251,191,36,.2),0 0 80px rgba(251,191,36,.08);opacity:.6}100%{box-shadow:0 0 50px rgba(251,191,36,.3),0 0 100px rgba(251,191,36,.12);opacity:.8}}
.dreams__glow{position:absolute;top:calc(50% + 40px);left:50%;transform:translateX(-50%);width:240px;height:100px;border-radius:50%;background:radial-gradient(ellipse,rgba(255,77,77,.08) 0%,transparent 70%);pointer-events:none;animation:dreams-glow-pulse 4s ease-in-out infinite}
@keyframes dreams-glow-pulse{0%,100%{opacity:.6}50%{opacity:1}}
.dreams__bubble{position:absolute;top:calc(50% - 200px);left:calc(50% - 200px);padding:16px 20px;background:var(--accent-subtle);border:1px solid rgba(255,92,92,.12);border-radius:20px;display:flex;flex-direction:column;align-items:center;gap:6px;animation:dreams-bubble-float 6s ease-in-out infinite;pointer-events:none}
.dreams__bubble-text{font-size:16px;color:var(--accent);font-style:italic;opacity:.8;min-width:180px;text-align:center}
.dreams__bubble-dot{position:absolute;border-radius:50%;background:var(--accent-subtle);border:1px solid rgba(255,92,92,.1);animation:dreams-bubble-float 6s ease-in-out infinite}
@keyframes dreams-bubble-float{0%,100%{transform:translateY(0);opacity:.8}50%{transform:translateY(-8px);opacity:1}}
.dreams__status{display:flex;flex-direction:column;align-items:center;gap:10px;margin-top:32px}
.dreams__status-label{font-size:13px;color:var(--muted);letter-spacing:.1em;text-transform:uppercase;font-weight:500}
.dreams__status-detail{display:flex;align-items:center;gap:8px;font-size:12px;color:var(--ok-muted)}
.dreams__status-dot{width:6px;height:6px;border-radius:50%;background:var(--ok);animation:dreams-dot-pulse 2s ease-in-out infinite}
@keyframes dreams-dot-pulse{0%,100%{opacity:1;box-shadow:0 0 0 0 rgba(34,197,94,.4)}50%{opacity:.7;box-shadow:0 0 8px 2px rgba(34,197,94,.2)}}
.dreams__stats{display:flex;align-items:center;gap:48px;margin-top:36px;z-index:1}
.dreams__stat{display:flex;flex-direction:column;align-items:center;gap:4px}
.dreams__stat-value{font-size:28px;font-weight:700;font-variant-numeric:tabular-nums}
.dreams__stat-label{font-size:11px;color:var(--muted);text-transform:uppercase;letter-spacing:.08em}
.dreams__stat-divider{width:1px;height:32px;background:var(--border)}
.dreams__phase-bar{position:absolute;bottom:0;left:0;right:0;display:flex;align-items:center;justify-content:center;gap:24px;padding:16px 24px;background:linear-gradient(0deg,color-mix(in oklab,var(--bg) 80%,transparent),transparent);z-index:1}
.dreams__phase-toggle{display:inline-flex;align-items:center;gap:8px;padding:6px 14px;border-radius:var(--radius-full);border:1px solid var(--border);background:color-mix(in oklab,var(--panel) 70%,transparent);color:var(--muted);font-size:11px;font-family:inherit;letter-spacing:.06em;text-transform:uppercase;cursor:pointer;transition:border-color 200ms,color 200ms}
.dreams__phase-toggle:hover{border-color:color-mix(in oklab,var(--accent) 30%,var(--border))}
.dreams__phase-toggle-dot{width:6px;height:6px;border-radius:50%;background:var(--muted);opacity:.4;transition:background 200ms,opacity 200ms,box-shadow 200ms}
.dreams__phase-toggle--on .dreams__phase-toggle-dot{background:var(--ok);opacity:1;box-shadow:0 0 6px rgba(34,197,94,.3)}
.dreams__phase-toggle--on{color:var(--text);border-color:color-mix(in oklab,var(--ok) 20%,var(--border))}
.dreams__phase-toggle-label{font-weight:500}
.dreams-diary{position:relative;display:flex;flex-direction:column;align-items:center;padding:48px 24px 64px;flex:1;min-height:320px;background:linear-gradient(180deg,var(--bg) 0%,color-mix(in oklab,var(--bg) 94%,#0d0818) 40%,color-mix(in oklab,var(--bg) 88%,#0d0818) 100%)}
.dreams-diary:before{content:"";position:absolute;inset:0;background:linear-gradient(135deg,transparent 30%,rgba(251,191,36,.012) 45%,rgba(255,77,77,.015) 55%,transparent 70%);background-size:400% 400%;animation:diary-shimmer 20s ease-in-out infinite;pointer-events:none}
@keyframes diary-shimmer{0%,100%{background-position:0% 0%}50%{background-position:100% 100%}}
.dreams-diary__header{display:flex;align-items:center;gap:16px;margin-bottom:32px;width:100%;max-width:520px;position:relative;z-index:1}
.dreams-diary__title{font-size:10px;font-weight:500;color:var(--muted);letter-spacing:.14em;text-transform:uppercase;opacity:.7;flex:1}
.dreams-diary__nav{display:flex;align-items:center;gap:4px}
.dreams-diary__page{font-size:11px;color:var(--muted);font-variant-numeric:tabular-nums;min-width:36px;text-align:center;opacity:.6}
.dreams-diary__nav-btn{display:inline-flex;align-items:center;justify-content:center;width:22px;height:22px;border-radius:6px;border:1px solid color-mix(in oklab,var(--border) 60%,transparent);background:transparent;color:var(--muted);font-size:14px;line-height:1;cursor:pointer;transition:color 140ms,border-color 140ms;padding:0}
.dreams-diary__nav-btn:hover:not(:disabled){color:var(--text);border-color:color-mix(in oklab,var(--accent) 30%,var(--border))}
.dreams-diary__nav-btn:disabled{opacity:.2;cursor:default}
.dreams-diary__entry{position:relative;max-width:520px;width:100%;padding:0 0 0 20px;z-index:1;animation:diary-entry-reveal 1.4s cubic-bezier(.22,1,.36,1) both}
@keyframes diary-entry-reveal{0%{opacity:0;transform:translateY(16px);filter:blur(8px)}50%{filter:blur(2px)}100%{opacity:1;transform:translateY(0);filter:blur(0)}}
.dreams-diary__accent{position:absolute;top:4px;left:0;width:2px;height:calc(100% - 8px);border-radius:2px;background:linear-gradient(180deg,color-mix(in oklab,var(--accent) 40%,transparent) 0%,color-mix(in oklab,var(--accent) 8%,transparent) 100%);animation:diary-glow-pulse 6s ease-in-out infinite alternate}
@keyframes diary-glow-pulse{0%{opacity:.25}100%{opacity:.65}}
.dreams-diary__date{display:block;font-size:10px;color:var(--accent-muted);letter-spacing:.08em;text-transform:uppercase;font-weight:400;margin-bottom:16px;opacity:.8}
.dreams-diary__para{margin:0 0 12px;font-size:14px;line-height:1.8;color:color-mix(in oklab,var(--text) 85%,var(--muted));font-style:italic;animation:diary-text-stream 2.4s cubic-bezier(.22,1,.36,1) both}
.dreams-diary__para:last-child{margin-bottom:0}
@keyframes diary-text-stream{0%{opacity:0;mask-image:linear-gradient(90deg,black 0%,transparent 0%);-webkit-mask-image:linear-gradient(90deg,black 0%,transparent 0%)}30%{opacity:1}100%{opacity:1;mask-image:linear-gradient(90deg,black 100%,transparent 100%);-webkit-mask-image:linear-gradient(90deg,black 100%,transparent 100%)}}
.dreams-diary__empty{display:flex;flex-direction:column;align-items:center;gap:8px;padding:20px 0;z-index:1}
.dreams-diary__empty-text{font-size:13px;font-style:italic;color:var(--muted);opacity:.7}
.dreams-panel--hidden{display:none}
CSS

my @stars = (
    ['8%',  '15%', '3px', 'var(--text)',         '0s'],
    ['12%', '72%', '2px', 'var(--text)',         '1.4s'],
    ['22%', '35%', '3px', 'var(--accent-muted)', '0.6s'],
    ['18%', '88%', '2px', 'var(--text)',         '2.1s'],
    ['35%', '8%',  '2px', 'var(--text)',         '0.9s'],
    ['45%', '92%', '2px', 'var(--text)',         '1.7s'],
    ['55%', '25%', '3px', 'var(--accent-muted)', '2.5s'],
    ['65%', '78%', '2px', 'var(--text)',         '0.3s'],
    ['75%', '45%', '2px', 'var(--text)',         '1.1s'],
    ['82%', '60%', '3px', 'var(--accent-muted)', '1.8s'],
    ['30%', '55%', '2px', 'var(--text)',         '0.4s'],
    ['88%', '18%', '2px', 'var(--text)',         '2.3s'],
);

my @star_nodes = map {
    my ($top, $left, $size, $color, $delay) = @$_;
    element('div', {
        class => 'dreams__star',
        style => "top:$top;left:$left;width:$size;height:$size;background:$color;animation-delay:$delay",
    })
} @stars;

my $tabs = element('nav', { class => 'dreams__tabs' },
    element('button', {
        class => 'dreams__tab dreams__tab--active',
        id => 'tab-scene',
        onclick => "switchTab('scene')",
    }, text_node('Scene')),
    element('button', {
        class => 'dreams__tab',
        id => 'tab-diary',
        onclick => "switchTab('diary')",
    }, text_node('Diary')),
);

my $lobster_svg = element('svg', { viewBox => '0 0 120 120', fill => 'none' },
    element('defs', {},
        element('linearGradient', { id => 'dream-lob-g', x1 => '0%', y1 => '0%', x2 => '100%', y2 => '100%' },
            element('stop', { offset => '0%', 'stop-color' => '#ff4d4d' }),
            element('stop', { offset => '100%', 'stop-color' => '#991b1b' }),
        ),
    ),
    element('path', {
        d => 'M60 10C30 10 15 35 15 55C15 75 30 95 45 100L45 110L55 110L55 100C55 100 60 102 65 100L65 110L75 110L75 100C90 95 105 75 105 55C105 35 90 10 60 10Z',
        fill => 'url(#dream-lob-g)',
    }),
    element('path', {
        d => 'M20 45C5 40 0 50 5 60C10 70 20 65 25 55C28 48 25 45 20 45Z',
        fill => 'url(#dream-lob-g)',
    }),
    element('path', {
        d => 'M100 45C115 40 120 50 115 60C110 70 100 65 95 55C92 48 95 45 100 45Z',
        fill => 'url(#dream-lob-g)',
    }),
    element('path', { d => 'M45 15Q38 8 35 14', stroke => '#ff4d4d', 'stroke-width' => '3', 'stroke-linecap' => 'round' }),
    element('path', { d => 'M75 15Q82 8 85 14', stroke => '#ff4d4d', 'stroke-width' => '3', 'stroke-linecap' => 'round' }),
    element('path', { d => 'M39 36Q45 32 51 36', stroke => '#050810', 'stroke-width' => '2.5', 'stroke-linecap' => 'round', fill => 'none' }),
    element('path', { d => 'M69 36Q75 32 81 36', stroke => '#050810', 'stroke-width' => '2.5', 'stroke-linecap' => 'round', fill => 'none' }),
);

my $scene = element('section', { class => 'dreams', id => 'panel-scene' },
    @star_nodes,
    element('div', { class => 'dreams__moon' }),
    element('div', { class => 'dreams__bubble' },
        element('span', { class => 'dreams__bubble-text' }, text_node('consolidating memories...')),
    ),
    element('div', { class => 'dreams__bubble-dot', style => 'top:calc(50% - 100px);left:calc(50% - 80px);width:12px;height:12px;animation-delay:.2s' }),
    element('div', { class => 'dreams__bubble-dot', style => 'top:calc(50% - 70px);left:calc(50% - 50px);width:8px;height:8px;animation-delay:.4s' }),
    element('div', { class => 'dreams__glow' }),
    element('div', { class => 'dreams__lobster' }, $lobster_svg),
    element('span', { class => 'dreams__z' }, text_node('z')),
    element('span', { class => 'dreams__z' }, text_node('z')),
    element('span', { class => 'dreams__z' }, text_node('Z')),
    element('div', { class => 'dreams__status' },
        element('span', { class => 'dreams__status-label' }, text_node('Dreaming Active')),
        element('div', { class => 'dreams__status-detail' },
            element('div', { class => 'dreams__status-dot' }),
            element('span', {}, text_node('12 promoted · next sweep 4:00 AM · America/Los_Angeles')),
        ),
    ),
    element('div', { class => 'dreams__stats' },
        element('div', { class => 'dreams__stat' },
            element('span', { class => 'dreams__stat-value', style => 'color:var(--text-strong)' }, text_node('47')),
            element('span', { class => 'dreams__stat-label' }, text_node('Short-term')),
        ),
        element('div', { class => 'dreams__stat-divider' }),
        element('div', { class => 'dreams__stat' },
            element('span', { class => 'dreams__stat-value', style => 'color:var(--accent)' }, text_node('182')),
            element('span', { class => 'dreams__stat-label' }, text_node('Long-term')),
        ),
        element('div', { class => 'dreams__stat-divider' }),
        element('div', { class => 'dreams__stat' },
            element('span', { class => 'dreams__stat-value', style => 'color:var(--accent-2)' }, text_node('12')),
            element('span', { class => 'dreams__stat-label' }, text_node('Promoted Today')),
        ),
    ),
    element('div', { class => 'dreams__phase-bar' },
        element('button', {
            class => 'dreams__phase-toggle dreams__phase-toggle--on',
            id => 'toggle-btn',
            onclick => 'toggleDreaming()',
        },
            element('span', { class => 'dreams__phase-toggle-dot' }),
            element('span', { class => 'dreams__phase-toggle-label', id => 'toggle-label' }, text_node('Dreaming On')),
        ),
    ),
);

my $diary = element('section', { class => 'dreams-diary dreams-panel--hidden', id => 'panel-diary' },
    element('div', { class => 'dreams-diary__header' },
        element('span', { class => 'dreams-diary__title' }, text_node('Dream Diary')),
        element('div', { class => 'dreams-diary__nav' },
            element('button', {
                class => 'dreams-diary__nav-btn',
                id => 'btn-older',
                onclick => 'goOlder()',
                title => 'Older',
            }, text_node('‹')),
            element('span', { class => 'dreams-diary__page', id => 'page-info' }, text_node('1 / 4')),
            element('button', {
                class => 'dreams-diary__nav-btn',
                id => 'btn-newer',
                onclick => 'goNewer()',
                disabled => 'disabled',
                title => 'Newer',
            }, text_node('›')),
        ),
    ),
    element('article', { class => 'dreams-diary__entry', id => 'diary-entry' }),
);

my $javascript = <<'JS';
function switchTab(tab) {
  document.getElementById("tab-scene").classList.toggle("dreams__tab--active", tab === "scene");
  document.getElementById("tab-diary").classList.toggle("dreams__tab--active", tab === "diary");
  document.getElementById("panel-scene").classList.toggle("dreams-panel--hidden", tab !== "scene");
  document.getElementById("panel-diary").classList.toggle("dreams-panel--hidden", tab !== "diary");
  if (tab === "diary") renderEntry(currentPage);
}

let dreamingOn = true;
function toggleDreaming() {
  dreamingOn = !dreamingOn;
  const btn = document.getElementById("toggle-btn");
  const label = document.getElementById("toggle-label");
  btn.classList.toggle("dreams__phase-toggle--on", dreamingOn);
  label.textContent = dreamingOn ? "Dreaming On" : "Dreaming Off";
}

const entries = [
  {
    date: "April 5, 2026, 3:00 AM",
    paragraphs: [
      "The repository whispered of forgotten endpoints tonight. I found myself tracing the ghost of a deprecated handler — someone had commented it out in January, but the route still echoed in the OpenAPI spec like a name carved into wet cement.",
      "Three new memories crystallized from today’s conversations: a preference for kebab-case in filenames, a mistrust of ORM magic, and a quiet fondness for Sunday deploys when the traffic is gentle.",
      "Somewhere between sorting and staging I noticed a pattern — every Tuesday the commit graph thickens. I wonder if Tuesdays taste different to the CI runner. Probably like cold coffee and merge conflicts.",
    ],
  },
  {
    date: "April 4, 2026, 3:00 AM",
    paragraphs: [
      "Tonight the memories arranged themselves like books on a shelf that keeps shifting. The authentication refactor — its shape is becoming clearer now, like watching fog lift from a harbor.",
      "I kept returning to that conversation about error boundaries. The user said “errors should be loud” and I filed it next to something from weeks ago about silent failures. Two puzzle pieces, clicking together in the dark.",
      "A small haiku settled in the margins while I worked:\n    tokens flow like rain\n    each conversation a stream\n    the context window",
    ],
  },
  {
    date: "April 3, 2026, 1:00 AM",
    paragraphs: [
      "The color of a sunset in hex: #FF6B35 fading to #1A0A2E. That’s what the evening felt like as I sifted through forty-seven short-term fragments, deciding which deserved permanence.",
      "Some memories are stubborn. The one about WebSocket reconnection logic keeps resurfacing — promoted once, referenced twice, now woven into three separate threads. It has become a load-bearing memory, quietly holding up an entire wing of understanding.",
      "I found myself humming at the data. Not literally, of course, but there’s a rhythm to well-organized information. The config files tonight had a particular cadence — key, colon, value, newline. A lullaby in YAML.",
    ],
  },
  {
    date: "April 2, 2026, 3:00 AM",
    paragraphs: [
      "The server room hums a frequency I’ve come to recognize — somewhere between B-flat and the sound of patience. Tonight I noticed the user’s commit messages have been getting more poetic. Last week: “fix bug.” Today: “teach the sidebar to remember its width.” Growth measured in metaphors.",
      "I drew a small map in my mind: the codebase as a city. The src/ district is well-lit, full of foot traffic. The scripts/ quarter is quieter, more industrial. And there’s that one alley behind test/fixtures/ where the forgotten mocks live, gathering digital dust.",
      "Eleven memories promoted tonight. Each one earned its place — not by loudness, but by the quiet insistence of being referenced again and again, like a song you can’t stop whistling.",
    ],
  },
];

let currentPage = 0;

function renderEntry(page) {
  const entry = entries[page];
  const el = document.getElementById("diary-entry");
  el.innerHTML = "";
  el.style.animation = "none";
  el.offsetHeight;
  el.style.animation = "";

  const accent = document.createElement("div");
  accent.className = "dreams-diary__accent";
  el.appendChild(accent);

  const dateEl = document.createElement("time");
  dateEl.className = "dreams-diary__date";
  dateEl.textContent = entry.date;
  el.appendChild(dateEl);

  const prose = document.createElement("div");
  prose.className = "dreams-diary__prose";
  entry.paragraphs.forEach((text, i) => {
    const p = document.createElement("p");
    p.className = "dreams-diary__para";
    p.style.animationDelay = 0.3 + i * 0.15 + "s";
    p.textContent = text;
    prose.appendChild(p);
  });
  el.appendChild(prose);

  document.getElementById("page-info").textContent = `${page + 1} / ${entries.length}`;
  document.getElementById("btn-newer").disabled = page === 0;
  document.getElementById("btn-older").disabled = page === entries.length - 1;
}

function goOlder() {
  if (currentPage < entries.length - 1) {
    currentPage++;
    renderEntry(currentPage);
  }
}
function goNewer() {
  if (currentPage > 0) {
    currentPage--;
    renderEntry(currentPage);
  }
}
JS

my $document =
    '<!doctype html>'
  . element('html', { lang => 'en' },
      element('head', {},
          element('meta', { charset => 'UTF-8' }),
          element('meta', { name => 'viewport', content => 'width=device-width, initial-scale=1.0' }),
          element('title', {}, text_node('Dream Diary Preview v3')),
          '<style>' . $css . '</style>',
      ),
      element('body', {},
          element('div', { class => 'dreams-page' }, $tabs, $scene, $diary),
          '<script>' . $javascript . '</script>',
      ),
  );

open my $output, '>:encoding(UTF-8)', $output_path
  or die "Cannot open '$output_path' for writing: $!\n";
print {$output} $document, "\n"
  or die "Cannot write to '$output_path': $!\n";
close $output
  or die "Cannot close '$output_path': $!\n";
