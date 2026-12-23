#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "3e71fc8dd144e4a07f5447f64ebb9f5b6a41b312c1f4e7f3a3c6d4842739c51b", "source_sha256": "83117e76f05b08bc4554d3f4feb0f928c62429bbccc6f556ec336643a33b2a1a", "target_language": "python"}
# TikTok-Live-Viewer.html — portiert nach python
# Quelle: html, Projects@Telegram-Monitor:TikTok-Live-Viewer.html
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die TikTok Live Viewer HTML-Datei programmatisch.
"""

import argparse
import sys
from html import escape
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Union


class AttrDict(dict):
    """Dictionary mit Attribut-Zugriff für saubere HTML-Attribute."""
    def __getattr__(self, name: str) -> Any:
        try:
            return self[name]
        except KeyError:
            raise AttributeError(name)

    def __setattr__(self, name: str, value: Any) -> None:
        self[name] = value


class Node:
    """Basisknoten für den HTML-Baum."""
    def __init__(self, tag: str, attrs: Optional[Dict[str, str]] = None,
                 children: Optional[List[Union['Node', str]]] = None,
                 void: bool = False):
        self.tag = tag
        self.attrs = attrs or {}
        self.children = children or []
        self.void = void

    def add(self, *items: Union['Node', str]) -> 'Node':
        self.children.extend(items)
        return self

    def render(self, indent: int = 0, indent_str: str = '  ') -> str:
        pad = indent_str * indent
        attrs = ' '.join(f'{k}="{escape(v, quote=True)}"' for k, v in self.attrs.items())
        attrs = f' {attrs}' if attrs else ''
        if self.void:
            return f'{pad}<{self.tag}{attrs}>'
        inner = ''.join(
            child.render(indent + 1, indent_str) if isinstance(child, Node)
            else escape(str(child))
            for child in self.children
        )
        if not self.children:
            return f'{pad}<{self.tag}{attrs}></{self.tag}>'
        if all(not isinstance(c, Node) for c in self.children):
            return f'{pad}<{self.tag}{attrs}>{inner}</{self.tag}>'
        return f'{pad}<{self.tag}{attrs}>\n{inner}\n{pad}</{self.tag}>'


def tag(name: str, void: bool = False) -> Callable[..., Node]:
    """Factory für Tag-Funktionen."""
    def maker(*children: Union[Node, str], **attrs: Any) -> Node:
        clean_attrs = {k.replace('_', '-'): v for k, v in attrs.items() if v is not None}
        return Node(name, clean_attrs, list(children), void=void)
    return maker


# --- Tag-Fabriken ---
html = tag('html')
head = tag('head')
body = tag('body')
meta = tag('meta', void=True)
title = tag('title')
style = tag('style')
div = tag('div')
header = tag('header')
h1 = tag('h1')
span = tag('span')
input_ = tag('input', void=True)
button = tag('button')
select = tag('select')
option = tag('option')
p = tag('p')
a = tag('a')
code = tag('code')
script = tag('script')
iframe = tag('iframe', void=True)
strong = tag('strong')
h2 = tag('h2')


def build_html() -> Node:
    """Baut den kompletten HTML-Baum auf."""
    return html(
        head(
            meta(charset='utf-8'),
            meta(name='viewport', content='width=device-width, initial-scale=1'),
            title('TikTok Live Companion — Viewer'),
            style(CSS),
        ),
        body(
            div(class_='wrap')(
                header(
                    h1('TikTok Live Companion — Viewer'),
                    span(class_='badge', id='badge')(
                        span(class_='dot'),
                        span(id='badgeText', **{'data-text': 'bereit'})('bereit')
                    ),
                    span(class_='meta', id='checked'),
                ),
                div(class_='row')(
                    input_(id='user', placeholder='@name eingeben — beliebiges öffentliches Konto', autofocus=True),
                    button(class_='primary', id='go')('Anzeigen'),
                    button(id='clear')('Leeren'),
                    select(id='every')(
                        option(value='0', selected=True)('Status: nur manuell'),
                        option(value='60')('Status alle 60 s'),
                        option(value='120')('alle 2 min'),
                        option(value='300')('alle 5 min'),
                    ),
                    input_(id='api', value='http://127.0.0.1:8765', placeholder='Monitor-Adresse', style='min-width:250px'),
                ),
                div(class_='grid')(
                    div(
                        div(class_='player', id='player')(
                            div(class_='ph', id='ph')(
                                div(style='font-size:34px')('📺'),
                                div(id='phText')('Namen eintragen und „Anzeigen“ drücken —\n', 'der Player startet sofort.'),
                            ),
                        ),
                        p(class_='hint')(
                            'Eingebettet wird der offizielle TikTok-Live-Player ',
                            code(id='curUrl')('tiktok.com/embed/live/@name'),
                            ' — ',
                            strong('keine Anmeldung, keine Geschenk- oder Kauf-Oberfläche'),
                            '. Ist das Konto offline, zeigt der Rahmen eine Fehlerseite von TikTok; das ist das Offline-Zeichen.',
                        ),
                    ),
                    div(
                        div(class_='card')(
                            h2('Aufruf'),
                            div(class_='meta', id='links')('noch kein Konto gewählt'),
                        ),
                        div(class_='card', style='margin-top:12px')(
                            h2('Status'),
                            div(class_='meta', id='status')(
                                'Läuft gerade / seit wann / letzte Sendungen kommen aus dem lokalen Monitor. ',
                                'Ohne ihn zeigt diese Seite nur den Player — eine lokale Datei darf im ',
                                'Browser keine fremden Server abfragen.'
                            ),
                            div(class_='hint')(
                                'Monitor starten: ',
                                code('python server.py --poll-interval 120'),
                                ' im Projektordner, dann oben ',
                                code('http://127.0.0.1:8765'),
                                ' eintragen und „Anzeigen“ drücken.'
                            ),
                        ),
                        div(class_='card', style='margin-top:12px')(
                            h2('Letzte Sendungen'),
                            div(class_='meta', id='streams')('—'),
                        ),
                    ),
                ),
            ),
            script(JAVASCRIPT),
        ),
        lang='de',
    )


CSS = r"""
:root{
  --bg:#0f1115; --card:#171a21; --line:#262b36; --text:#f2f4f8; --muted:#9aa3b2;
  --tt:#fe2c55; --ok:#22c55e; --warn:#f59e0b;
  color-scheme: dark;
}
@media (prefers-color-scheme: light){
  :root{ --bg:#f6f7f9; --card:#fff; --line:#e3e6ea; --text:#16191d; --muted:#6b7280; }
}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);
     font:15px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
.wrap{max-width:1180px;margin:0 auto;padding:16px}
header{display:flex;gap:12px;align-items:center;flex-wrap:wrap;margin-bottom:12px}
h1{font-size:17px;margin:0;font-weight:650}
.badge{display:inline-flex;align-items:center;gap:6px;font-size:11.5px;font-weight:700;
       padding:3px 10px;border-radius:99px;background:#2a2f3a;color:var(--muted)}
.badge.live{background:var(--tt);color:#fff}
.badge .dot{width:6px;height:6px;border-radius:50%;background:currentColor}
.badge.live .dot{animation:pulse 1.6s infinite}
@keyframes pulse{0%,100%{opacity:1}50%{opacity:.25}}
input,select,button{font:inherit;border-radius:8px;border:1px solid var(--line);
                    background:var(--card);color:var(--text);padding:9px 12px}
input{min-width:220px}
button{cursor:pointer;font-weight:600}
button.primary{background:var(--tt);border-color:var(--tt);color:#fff}
.row{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-bottom:10px}
.grid{display:grid;grid-template-columns:minmax(0,2fr) minmax(280px,1fr);gap:14px}
@media (max-width:900px){ .grid{grid-template-columns:1fr} }
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px}
.player{position:relative;width:100%;aspect-ratio:9/16;max-height:80vh;background:#000;
        border-radius:12px;overflow:hidden;border:1px solid var(--line)}
.player iframe{position:absolute;inset:0;width:100%;height:100%;border:0}
.ph{position:absolute;inset:0;display:flex;flex-direction:column;gap:10px;
    align-items:center;justify-content:center;color:var(--muted);text-align:center;padding:26px}
h2{font-size:11.5px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted);
   margin:0 0 8px;font-weight:650}
.meta{color:var(--muted);font-size:13px}
.strong{color:var(--text);font-weight:600}
.stream{display:flex;gap:10px;padding:6px 0;border-bottom:1px solid var(--line);font-size:13px}
.stream:last-child{border-bottom:0}
.stream .when{color:var(--muted);white-space:nowrap;font-variant-numeric:tabular-nums}
.stream .t{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.stream.now{color:var(--tt);font-weight:650}
.hint{font-size:12.5px;color:var(--muted);line-height:1.45;margin-top:10px}
a{color:var(--tt)} a:hover{text-decoration:underline}
code{background:rgba(127,127,127,.15);padding:1px 5px;border-radius:4px;font-size:12.5px;
     font-family:ui-monospace,SFMono-Regular,Menlo,monospace}
"""


JAVASCRIPT = r"""
const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"]/g, c =>
  ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const num = n => n == null ? '?' : Number(n).toLocaleString('de-DE');
const clean = s => String(s || '').trim()
  .replace(/^https?:\/\/(www\.)?tiktok\.com\/@?/i, '')
  .replace(/\/live.*$/i, '').replace(/^@/, '').trim();

let timer = null;

function embedUrl(user){
  return 'https://www.tiktok.com/embed/live/@' + encodeURIComponent(user);
}

function mount(user){
  const holder = $('#player');
  holder.querySelectorAll('iframe').forEach(f => f.remove());
  const f = document.createElement('iframe');
  f.src = embedUrl(user);
  f.allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen';
  f.referrerPolicy = 'origin';
  f.title = 'TikTok Live von @' + user;
  holder.appendChild(f);
  $('#ph').style.display = 'none';
  $('#curUrl').textContent = 'tiktok.com/embed/live/@' + user;
  $('#links').innerHTML =
    '<div class="strong">@' + esc(user) + '</div>' +
    '<div style="margin-top:6px">' +
    '<a href="https://www.tiktok.com/@' + esc(user) + '/live" target="_blank" rel="noopener">Live-Seite</a> · ' +
    '<a href="https://www.tiktok.com/@' + esc(user) + '" target="_blank" rel="noopener">Profil</a> · ' +
    '<a href="' + esc(embedUrl(user)) + '" target="_blank" rel="noopener">Player einzeln</a></div>';
}

function setBadge(live){
  $('#badge').className = 'badge' + (live === true ? ' live' : '');
  $('#badgeText').textContent = live === true ? 'LIVE'
    : (live === false ? 'offline' : 'Status unbekannt');
}

async function fetchStatus(user){
  const base = $('#api').value.trim().replace(/\/+$/, '');
  if(!base){ setBadge(null); return; }
  try{
    const r = await fetch(base + '/api/tiktok/status?users=' + encodeURIComponent(user),
                          { cache: 'no-store' });
    if(!r.ok) throw new Error('HTTP ' + r.status);
    const d = await r.json();
    const st = (d.accounts || [])[0];
    if(!st) throw new Error('keine Daten');
    render(st);
  }catch(e){
    setBadge(null);
    $('#status').innerHTML = '<span style="color:var(--warn)">Monitor nicht erreichbar (' +
      esc(e.message) + ').</span><br>Der Player oben läuft davon unabhängig weiter.';
  }
}

function render(st){
  setBadge(st.live);
  $('#checked').textContent = st.checked_at
    ? 'geprüft ' + new Date(st.checked_at).toLocaleTimeString('de-DE') : '';
  $('#status').innerHTML =
    (st.title ? '<div class="strong">' + esc(st.title) + '</div>' : '') +
    (st.started_at ? '<div>Beginn ' + esc(st.started_at.replace('T',' ')) +
      (st.since ? ' · seit ca. ' + esc(st.since) : '') + '</div>' : '') +
    (st.last_seen ? '<div>zuletzt gesehen ' + esc(st.last_seen) + '</div>' : '') +
    (st.streams_total ? '<div>' + num(st.streams_total) + ' Sendungen · ' +
      esc(st.airtime || '') + ' · ' + num(st.active_days) + ' aktive Tage</div>' : '');
  $('#streams').innerHTML = (st.streams || []).length
    ? st.streams.slice(0, 12).map(s =>
        '<div class="stream' + (s.is_live ? ' now' : '') + '">' +
        '<span class="when">' + esc(String(s.day).slice(5)) + ' ' + esc(s.time || '') + '</span>' +
        '<span class="t">' + esc(s.title || '(ohne Titel)') + '</span>' +
        '<span class="when">' + esc(s.duration || '') + '</span></div>').join('')
    : 'keine Daten';
}

function start(){
  const user = clean($('#user').value);
  if(!user){ $('#user').focus(); return; }
  $('#user').value = user;
  try{
    localStorage.setItem('ttv.user', user);
    localStorage.setItem('ttv.api', $('#api').value.trim());
  }catch(e){}
  mount(user);
  fetchStatus(user);
  if(timer) clearInterval(timer);
  const every = parseInt($('#every').value, 10);
  if(every > 0) timer = setInterval(() => fetchStatus(user), every * 1000);
}

$('#go').onclick = start;
$('#user').addEventListener('keydown', e => { if(e.key === 'Enter') start(); });
$('#every').addEventListener('change', start);
$('#clear').onclick = () => {
  if(timer) clearInterval(timer);
  document.querySelectorAll('#player iframe').forEach(f => f.remove());
  $('#ph').style.display = '';
  $('#user').value = '';
  $('#links').textContent = 'noch kein Konto gewählt';
  $('#streams').textContent = '—';
  $('#curUrl').textContent = 'tiktok.com/embed/live/@name';
  setBadge(null);
  try{ localStorage.removeItem('ttv.user'); }catch(e){}
  $('#user').focus();
};

try{
  const savedApi = localStorage.getItem('ttv.api');
  if(savedApi) $('#api').value = savedApi;
  const savedUser = localStorage.getItem('ttv.user');
  if(savedUser){ $('#user').value = savedUser; start(); }
}catch(e){}
"""


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description='Erzeugt die TikTok Live Viewer HTML-Datei.'
    )
    parser.add_argument(
        '-o', '--output',
        type=Path,
        default=Path('TikTok-Live-Viewer.html'),
        help='Zieldatei (Standard: TikTok-Live-Viewer.html)'
    )
    args = parser.parse_args(argv)

    doc = build_html()
    html_output = '<!DOCTYPE html>\n' + doc.render()

    args.output.write_text(html_output, encoding='utf-8')
    print(f'Geschrieben: {args.output.resolve()}', file=sys.stderr)
    return 0


if __name__ == '__main__':
    sys.exit(main())
