#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "c235b291fdc2f8a0656e6dde8b2b8a1d6240a8ce48f7cb9d10fc1170f622f296", "source_sha256": "3d7a7b0aa71c3512fc49596db32d25164fd3579fa1ec65bf661daa85dd427813", "target_language": "perl5"}
# vision-check.css — portiert nach perl5
# Quelle: css, Projects@abstractions:css/vision-check.css
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Getopt::Long;
use File::Basename;

# CSS content generator for vision-check.css
# This script generates the CSS file based on structured data and writes it to a specified file.

sub generate_css {
    my @css = ();

    # Provenance and metadata comments
    push @css, <<'END_COMMENT';
/* abstraction-provenance: {"artifact_sha256": "26d54b6189263fca70a987480abd3d406685216d2b32f7bd6521d34cce86a82a", "source_sha256": "ba25e0062f053531eb81db51a723bac0eba81b1baba5991a6851f1aeb7114dd7", "target_language": "css"} */
/* vision-check.html — portiert nach css */
/* Quelle: html, Projects@Vision-Check:Vision-Check/vision-check.html */
/* auch in: Onboarding@main:docs/reference-library/examples/vision-check.html */
/* Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py */
END_COMMENT

    # Root and theme variables
    push @css, ":root,[data-theme=\"dark\"]{\n";
    push @css, "  --color-bg:#0e1117;--color-surface:#161b22;--color-surface-2:#1c2230;\n";
    push @css, "  --color-surface-offset:#1f2937;--color-border:#30363d;--color-divider:#21262d;\n";
    push @css, "  --color-text:#e6edf3;--color-text-muted:#8b949e;--color-text-faint:#484f58;\n";
    push @css, "  --color-primary:#3fb950;--color-primary-hover:#2ea043;--color-primary-highlight:#0d2c14;\n";
    push @css, "  --color-accent:#58a6ff;--color-accent-hover:#388bfd;--color-warning:#d29922;\n";
    push @css, "  --color-error:#f85149;--color-purple:#bc8cff;\n";
    push @css, "  --font-body:'Inter',system-ui,sans-serif;\n";
    push @css, "  --font-mono:'JetBrains Mono',monospace;\n";
    push @css, "  --text-xs:clamp(0.75rem,0.7rem + 0.25vw,0.875rem);\n";
    push @css, "  --text-sm:clamp(0.875rem,0.8rem + 0.35vw,1rem);\n";
    push @css, "  --text-base:clamp(1rem,0.95rem + 0.25vw,1.125rem);\n";
    push @css, "  --text-lg:clamp(1.125rem,1rem + 0.75vw,1.5rem);\n";
    push @css, "  --text-xl:clamp(1.5rem,1.2rem + 1.25vw,2.25rem);\n";
    push @css, "  --space-1:0.25rem;--space-2:0.5rem;--space-3:0.75rem;--space-4:1rem;\n";
    push @css, "  --space-5:1.25rem;--space-6:1.5rem;--space-8:2rem;--space-10:2.5rem;\n";
    push @css, "  --space-12:3rem;--space-16:4rem;\n";
    push @css, "  --radius-sm:0.375rem;--radius-md:0.5rem;--radius-lg:0.75rem;--radius-xl:1rem;\n";
    push @css, "  --radius-full:9999px;\n";
    push @css, "  --transition:180ms cubic-bezier(0.16,1,0.3,1);\n";
    push @css, "  --shadow-md:0 4px 12px rgba(0,0,0,0.4);--shadow-lg:0 12px 32px rgba(0,0,0,0.5);\n";
    push @css, "}\n";

    push @css, "[data-theme=\"light\"]{\n";
    push @css, "  --color-bg:#f0f6ff;--color-surface:#ffffff;--color-surface-2:#f6f8fa;\n";
    push @css, "  --color-surface-offset:#eaeef2;--color-border:#d0d7de;--color-divider:#e1e4e8;\n";
    push @css, "  --color-text:#1f2328;--color-text-muted:#57606a;--color-text-faint:#8c959f;\n";
    push @css, "  --color-primary:#1a7f37;--color-primary-hover:#116329;--color-primary-highlight:#d4efdb;\n";
    push @css, "  --color-accent:#0969da;--color-accent-hover:#0550ae;--color-warning:#9a6700;\n";
    push @css, "  --color-error:#cf222e;--color-purple:#8250df;\n";
    push @css, "  --shadow-md:0 4px 12px rgba(0,0,0,0.1);--shadow-lg:0 12px 32px rgba(0,0,0,0.15);\n";
    push @css, "}\n";

    # Global resets and base styles
    push @css, "*,*::before,*::after{box-sizing:border-box;margin:0;padding:0}\n";
    push @css, "html{-webkit-font-smoothing:antialiased;scroll-behavior:smooth}\n";
    push @css, "body{min-height:100dvh;font-family:var(--font-body);font-size:var(--text-base);\n";
    push @css, "  color:var(--color-text);background:var(--color-bg);line-height:1.6}\n";
    push @css, "img,canvas,video{display:block;max-width:100%;height:auto}\n";
    push @css, "button{cursor:pointer;background:none;border:none;font:inherit;color:inherit;\n";
    push @css, "  transition:color var(--transition),background var(--transition),border-color var(--transition),box-shadow var(--transition)}\n";
    push @css, "a{color:var(--color-accent);text-decoration:none}\n";
    push @css, "a:hover{text-decoration:underline}\n";

    # Layout section
    push @css, "\n/* ─── LAYOUT ─── */\n";
    push @css, ".app{display:flex;flex-direction:column;min-height:100dvh}\n";
    push @css, "header{background:var(--color-surface);border-bottom:1px solid var(--color-border);\n";
    push @css, "  padding:var(--space-3) var(--space-6);display:flex;align-items:center;\n";
    push @css, "  gap:var(--space-4);position:sticky;top:0;z-index:100;box-shadow:var(--shadow-md)}\n";
    push @css, ".logo{display:flex;align-items:center;gap:var(--space-3);flex:1}\n";
    push @css, ".logo-svg{width:36px;height:36px;flex-shrink:0}\n";
    push @css, ".logo-title{font-size:var(--text-lg);font-weight:700;letter-spacing:-0.02em;line-height:1}\n";
    push @css, ".logo-sub{font-size:var(--text-xs);color:var(--color-text-muted);font-family:var(--font-mono)}\n";
    push @css, ".header-actions{display:flex;align-items:center;gap:var(--space-2)}\n";
    push @css, ".btn-icon{width:36px;height:36px;border-radius:var(--radius-md);display:flex;\n";
    push @css, "  align-items:center;justify-content:center;color:var(--color-text-muted);\n";
    push @css, "  border:1px solid transparent}\n";
    push @css, ".btn-icon:hover{background:var(--color-surface-offset);color:var(--color-text);\n";
    push @css, "  border-color:var(--color-border)}\n";
    push @css, "main{flex:1;padding:var(--space-6);max-width:1400px;margin:0 auto;width:100%}\n";
    push @css, ".status-bar{background:var(--color-surface);border:1px solid var(--color-border);\n";
    push @css, "  border-radius:var(--radius-lg);padding:var(--space-3) var(--space-5);\n";
    push @css, "  margin-bottom:var(--space-6);display:flex;align-items:center;gap:var(--space-3);\n";
    push @css, "  font-size:var(--text-sm);font-family:var(--font-mono)}\n";
    push @css, ".status-dot{width:8px;height:8px;border-radius:50%;background:var(--color-warning);\n";
    push @css, "  flex-shrink:0;animation:pulse 2s ease-in-out infinite}\n";
    push @css, ".status-dot.ready{background:var(--color-primary);animation:none}\n";
    push @css, ".status-dot.analyzing{background:var(--color-accent);animation:pulse 1s ease-in-out infinite}\n";
    push @css, ".status-dot.error{background:var(--color-error);animation:none}\n";
    push @css, "\@keyframes pulse{0%,100%{opacity:1}50%{opacity:0.4}}\n";
    push @css, ".grid{display:grid;grid-template-columns:1fr 380px;gap:var(--space-6);align-items:start}\n";
    push @css, "\@media(max-width:900px){.grid{grid-template-columns:1fr}}\n";

    # Panels
    push @css, "\n/* ─── PANELS ─── */\n";
    push @css, ".panel{background:var(--color-surface);border:1px solid var(--color-border);\n";
    push @css, "  border-radius:var(--radius-xl);overflow:hidden}\n";
    push @css, ".panel-header{padding:var(--space-4) var(--space-5);border-bottom:1px solid var(--color-divider);\n";
    push @css, "  display:flex;align-items:center;justify-content:space-between}\n";
    push @css, ".panel-title{font-size:var(--text-sm);font-weight:600;color:var(--color-text-muted);\n";
    push @css, "  text-transform:uppercase;letter-spacing:0.08em;font-family:var(--font-mono)}\n";
    push @css, ".panel-body{padding:var(--space-5)}\n";

    # Camera / Canvas
    push @css, "\n/* ─── CAMERA / CANVAS ─── */\n";
    push @css, ".capture-area{position:relative;background:var(--color-bg);border-radius:var(--radius-lg);\n";
    push @css, "  overflow:hidden;aspect-ratio:16/9;display:flex;align-items:center;justify-content:center}\n";
    push @css, "#videoEl{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}\n";
    push @css, "#annotationCanvas{position:absolute;inset:0;width:100%;height:100%;pointer-events:none}\n";
    push @css, ".capture-placeholder{display:flex;flex-direction:column;align-items:center;gap:var(--space-3);\n";
    push @css, "  color:var(--color-text-faint);text-align:center;padding:var(--space-8)}\n";
    push @css, ".capture-placeholder svg{opacity:0.4}\n";
    push @css, ".capture-placeholder p{font-size:var(--text-sm);max-width:30ch}\n";
    push @css, ".upload-drop-zone{border:2px dashed var(--color-border);border-radius:var(--radius-lg);\n";
    push @css, "  padding:var(--space-8);text-align:center;cursor:pointer;transition:border-color var(--transition),background var(--transition)}\n";
    push @css, ".upload-drop-zone:hover{border-color:var(--color-accent);background:rgba(88,166,255,0.05)}\n";
    push @css, ".upload-drop-zone.dragover{border-color:var(--color-primary);background:rgba(63,185,80,0.05)}\n";
    push @css, "#uploadedCanvas{border-radius:var(--radius-lg);width:100%;height:auto;display:none}\n";
    push @css, ".upscale-controls{margin-top:var(--space-4);display:flex;align-items:center;gap:var(--space-3);flex-wrap:wrap}\n";
    push @css, ".slider-wrap{flex:1;min-width:200px}\n";
    push @css, "label.field-label{display:block;font-size:var(--text-xs);color:var(--color-text-muted);\n";
    push @css, "  margin-bottom:var(--space-1);font-family:var(--font-mono)}\n";
    push @css, "input[type=range]{width:100%;accent-color:var(--color-accent);cursor:pointer}\n";
    push @css, ".badge{display:inline-flex;align-items:center;gap:4px;padding:2px 8px;\n";
    push @css, "  border-radius:var(--radius-full);font-size:var(--text-xs);font-weight:600;\n";
    push @css, "  font-family:var(--font-mono)}\n";
    push @css, ".badge-green{background:var(--color-primary-highlight);color:var(--color-primary)}\n";
    push @css, ".badge-blue{background:rgba(88,166,255,0.15);color:var(--color-accent)}\n";
    push @css, ".badge-yellow{background:rgba(210,153,34,0.15);color:var(--color-warning)}\n";
    push @css, ".badge-red{background:rgba(248,81,73,0.15);color:var(--color-error)}\n";
    push @css, ".badge-purple{background:rgba(188,140,255,0.15);color:var(--color-purple)}\n";

    # Buttons
    push @css, "\n/* ─── BUTTONS ─── */\n";
    push @css, ".btn{display:inline-flex;align-items:center;justify-content:center;gap:var(--space-2);\n";
    push @css, "  padding:var(--space-2) var(--space-5);border-radius:var(--radius-md);\n";
    push @css, "  font-size:var(--text-sm);font-weight:600;border:1px solid transparent;\n";
    push @css, "  transition:background var(--transition),border-color var(--transition),box-shadow var(--transition)}\n";
    push @css, ".btn:disabled{opacity:0.4;cursor:not-allowed}\n";
    push @css, ".btn-primary{background:var(--color-primary);color:#fff;border-color:var(--color-primary)}\n";
    push @css, ".btn-primary:hover:not(:disabled){background:var(--color-primary-hover)}\n";
    push @css, ".btn-secondary{background:var(--color-surface-offset);color:var(--color-text);\n";
    push @css, "  border-color:var(--color-border)}\n";
    push @css, ".btn-secondary:hover:not(:disabled){border-color:var(--color-accent);color:var(--color-accent)}\n";
    push @css, ".btn-danger{background:rgba(248,81,73,0.1);color:var(--color-error);border-color:var(--color-error)}\n";
    push @css, ".btn-danger:hover:not(:disabled){background:rgba(248,81,73,0.2)}\n";
    push @css, ".btn-group{display:flex;gap:var(--space-2);flex-wrap:wrap;margin-top:var(--space-4)}\n";

    # Tabs
    push @css, "\n/* ─── TABS ─── */\n";
    push @css, ".tabs{display:flex;gap:2px;background:var(--color-surface-offset);padding:3px;\n";
    push @css, "  border-radius:var(--radius-md);margin-bottom:var(--space-5)}\n";
    push @css, ".tab{flex:1;padding:var(--space-2) var(--space-3);border-radius:calc(var(--radius-md) - 2px);\n";
    push @css, "  font-size:var(--text-xs);font-weight:600;color:var(--color-text-muted);\n";
    push @css, "  transition:background var(--transition),color var(--transition)}\n";
    push @css, ".tab.active{background:var(--color-surface);color:var(--color-text);box-shadow:var(--shadow-md)}\n";
    push @css, ".tab:hover:not(.active){color:var(--color-text)}\n";
    push @css, ".tab-content{display:none}.tab-content.active{display:block}\n";

    # Results
    push @css, "\n/* ─── RESULTS ─── */\n";
    push @css, ".result-list{display:flex;flex-direction:column;gap:var(--space-2)}\n";
    push @css, ".result-item{background:var(--color-surface-2);border:1px solid var(--color-border);\n";
    push @css, "  border-radius:var(--radius-md);padding:var(--space-3) var(--space-4);\n";
    push @css, "  display:flex;align-items:flex-start;gap:var(--space-3)}\n";
    push @css, ".result-item.highlight{border-color:var(--color-primary);background:var(--color-primary-highlight)}\n";
    push @css, ".result-icon{font-size:1.4em;flex-shrink:0;line-height:1}\n";
    push @css, ".result-info{flex:1;min-width:0}\n";
    push @css, ".result-name{font-weight:600;font-size:var(--text-sm)}\n";
    push @css, ".result-meta{font-size:var(--text-xs);color:var(--color-text-muted);font-family:var(--font-mono);margin-top:2px}\n";
    push @css, ".result-conf{font-size:var(--text-xs);font-family:var(--font-mono);font-weight:700;color:var(--color-primary)}\n";
    push @css, ".conf-bar-wrap{margin-top:var(--space-1);height:3px;background:var(--color-surface-offset);\n";
    push @css, "  border-radius:var(--radius-full);overflow:hidden}\n";
    push @css, ".conf-bar{height:100%;background:var(--color-primary);border-radius:var(--radius-full);\n";
    push @css, "  transition:width 0.5s ease}\n";
    push @css, ".empty-state{display:flex;flex-direction:column;align-items:center;gap:var(--space-3);\n";
    push @css, "  padding:var(--space-10) var(--space-6);color:var(--color-text-faint);text-align:center}\n";
    push @css, ".empty-state svg{opacity:0.3}\n";
    push @css, ".empty-state p{font-size:var(--text-sm);max-width:28ch}\n";

    # AI Prompt Area
    push @css, "\n/* ─── AI PROMPT AREA ─── */\n";
    push @css, ".ai-result{background:var(--color-surface-2);border:1px solid var(--color-border);\n";
    push @css, "  border-radius:var(--radius-md);padding:var(--space-4);margin-top:var(--space-3);\n";
    push @css, "  font-size:var(--text-sm);line-height:1.7;max-height:400px;overflow-y:auto;\n";
    push @css, "  white-space:pre-wrap;font-family:var(--font-mono)}\n";
    push @css, ".ai-result.loading{color:var(--color-text-muted)}\n";
    push @css, "textarea.prompt-input{width:100%;background:var(--color-surface-offset);\n";
    push @css, "  border:1px solid var(--color-border);border-radius:var(--radius-md);\n";
    push @css, "  padding:var(--space-3);color:var(--color-text);font-size:var(--text-sm);\n";
    push @css, "  font-family:var(--font-body);resize:vertical;min-height:80px;\n";
    push @css, "  transition:border-color var(--transition)}\n";
    push @css, "textarea.prompt-input:focus{outline:none;border-color:var(--color-accent)}\n";
    push @css, "select.select-input{width:100%;background:var(--color-surface-offset);\n";
    push @css, "  border:1px solid var(--color-border);border-radius:var(--radius-md);\n";
    push @css, "  padding:var(--space-2) var(--space-3);color:var(--color-text);\n";
    push @css, "  font-size:var(--text-sm);appearance:none;cursor:pointer;\n";
    push @css, "  transition:border-color var(--transition)}\n";
    push @css, "select.select-input:focus{outline:none;border-color:var(--color-accent)}\n";
    push @css, ".form-row{margin-bottom:var(--space-4)}\n";
    push @css, ".api-key-wrap{position:relative}\n";
    push @css, "input.text-input{width:100%;background:var(--color-surface-offset);\n";
    push @css, "  border:1px solid var(--color-border);border-radius:var(--radius-md);\n";
    push @css, "  padding:var(--space-2) var(--space-3);color:var(--color-text);font-size:var(--text-sm);\n";
    push @css, "  transition:border-color var(--transition)}\n";
    push @css, "input.text-input:focus{outline:none;border-color:var(--color-accent)}\n";

    # Pixel Inspector
    push @css, "\n/* ─── PIXEL INSPECTOR ─── */\n";
    push @css, ".pixel-inspector{display:flex;flex-direction:column;gap:var(--space-3)}\n";
    push @css, ".magnifier-wrap{position:relative;cursor:crosshair}\n";
    push @css, "#magnifierCanvas{width:100%;border-radius:var(--radius-md);border:1px solid var(--color-border);\n";
    push @css, "  background:var(--color-bg)}\n";
    push @css, ".pixel-info{background:var(--color-surface-2);border:1px solid var(--color-border);\n";
    push @css, "  border-radius:var(--radius-md);padding:var(--space-3);font-family:var(--font-mono);\n";
    push @css, "  font-size:var(--text-xs);display:grid;grid-template-columns:1fr 1fr;gap:var(--space-2)}\n";
    push @css, ".pixel-info-item span:first-child{color:var(--color-text-muted)}\n";
    push @css, ".pixel-info-item span:last-child{color:var(--color-text);font-weight:600}\n";
    push @css, ".color-swatch{width:24px;height:24px;border-radius:var(--radius-sm);\n";
    push @css, "  border:1px solid var(--color-border);display:inline-block;vertical-align:middle;margin-right:6px}\n";

    # Progress
    push @css, "\n/* ─── PROGRESS ─── */\n";
    push @css, ".progress-wrap{margin-top:var(--space-3)}\n";
    push @css, ".progress-label{font-size:var(--text-xs);color:var(--color-text-muted);font-family:var(--font-mono);\n";
    push @css, "  margin-bottom:var(--space-1);display:flex;justify-content:space-between}\n";
    push @css, ".progress-bar-bg{height:4px;background:var(--color-surface-offset);border-radius:var(--radius-full);overflow:hidden}\n";
    push @css, ".progress-bar-fill{height:100%;background:linear-gradient(90deg,var(--color-accent),var(--color-primary));\n";
    push @css, "  border-radius:var(--radius-full);transition:width 0.3s ease;width:0%}\n";
    push @css, ".shimmer{background:linear-gradient(90deg,var(--color-surface-offset) 25%,var(--color-surface-2) 50%,var(--color-surface-offset) 75%);\n";
    push @css, "  background-size:200% 100%;animation:shimmer 1.5s ease-in-out infinite;border-radius:var(--radius-sm)}\n";
    push @css, "\@keyframes shimmer{0%{background-position:-200% 0}100%{background-position:200% 0}}\n";
    push @css, ".skeleton-line{height:1em;margin-bottom:var(--space-2)}\n";
    push @css, ".model-badge{display:inline-flex;align-items:center;gap:4px;padding:1px 6px;\n";
    push @css, "  border-radius:3px;font-size:10px;font-weight:700;font-family:var(--font-mono);\n";
    push @css, "  background:rgba(88,166,255,0.15);color:var(--color-accent);margin-left:6px}\n";
    push @css, ".divider{height:1px;background:var(--color-divider);margin:var(--space-4) 0}\n";
    push @css, ".help-text{font-size:var(--text-xs);color:var(--color-text-faint);margin-top:var(--space-1);line-height:1.5}\n";
    push @css, ".chip-row{display:flex;flex-wrap:wrap;gap:var(--space-2);margin-top:var(--space-3)}\n";
    push @css, ".chip{padding:3px 10px;background:var(--color-surface-offset);border:1px solid var(--color-border);\n";
    push @css, "  border-radius:var(--radius-full);font-size:var(--text-xs);cursor:pointer;\n";
    push @css, "  transition:background var(--transition),border-color var(--transition)}\n";
    push @css, ".chip:hover{border-color:var(--color-accent);color:var(--color-accent)}\n";
    push @css, ".chip.active{background:rgba(88,166,255,0.15);border-color:var(--color-accent);color:var(--color-accent)}\n";
    push @css, "footer{padding:var(--space-4) var(--space-6);border-top:1px solid var(--color-border);\n";
    push @css, "  display:flex;align-items:center;justify-content:space-between;font-size:var(--text-xs);\n";
    push @css, "  color:var(--color-text-faint);font-family:var(--font-mono);background:var(--color-surface)}\n";

    return join("", @css);
}

# Main program
my $output_file = 'vision-check.css';

GetOptions(
    'output|o=s' => \$output_file,
) or die "Usage: $0 [--output FILE]\n";

# Generate CSS content
my $css_content = generate_css();

# Write to file
open(my $fh, '>', $output_file) or die "Cannot open file '$output_file' for writing: $!";
print $fh $css_content;
close($fh);

print "CSS written to $output_file\n" unless $output_file eq '/dev/null'; # suppress output if redirected to null
