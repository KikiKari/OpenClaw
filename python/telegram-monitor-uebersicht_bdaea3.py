#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "bdbb5b907a81abf6d4f26b528bc162ab6ff49fd9d0710b9f333fdea81eb352e6", "source_sha256": "bdaea3cd05017579d05e8b52ede1035ca4c79a0f4611b00db39ddc11d8950ab4", "target_language": "python"}
# telegram-monitor-uebersicht.html — portiert nach python
# Quelle: html, Manager: telegram-monitor-uebersicht.html
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

import argparse
import html
import json
from pathlib import Path
from typing import Any


def tag(name: str, *children: Any, **attrs: Any) -> str:
    rendered_attrs = []
    for key, value in attrs.items():
        if value is None or value is False:
            continue
        key = key.rstrip("_").replace("_", "-")
        if value is True:
            rendered_attrs.append(key)
        else:
            rendered_attrs.append(f'{key}="{html.escape(str(value), quote=True)}"')
    opening = "<" + name
    if rendered_attrs:
        opening += " " + " ".join(rendered_attrs)
    opening += ">"
    if name in {"meta", "img", "input", "link", "br", "hr"}:
        return opening[:-1] + ">"
    return opening + "".join(str(child) for child in children) + f"</{name}>"


def text(value: str) -> str:
    return html.escape(value, quote=False)


CSS = r"""
:root{
  --bg:#ffffff; --soft:#f6f7f9; --line:#e3e6ea; --text:#16191d; --muted:#6b7280;
  --accent:#2481cc; --accent-soft:#e8f2fb; --discord:#5865f2; --discord-soft:#eceefe;
  --ok:#15803d; --ok-soft:#e7f6ec; --err:#b91c1c; --err-soft:#fdeceb;
  --warn:#b45309; --warn-soft:#fdf3e3; color-scheme:light;
}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font:15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
.wrap{max-width:940px;margin:0 auto;padding:4px 2px 40px}
h1{font-size:20px;margin:0 0 4px}
h2{font-size:14px;margin:26px 0 10px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted);font-weight:650}
.sub{color:var(--muted);font-size:13px;margin:0 0 12px}
.bar{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:12px 0 6px}
select,input{font:inherit;border:1px solid var(--line);border-radius:8px;padding:7px 10px;background:var(--bg);color:var(--text)}
button{font:inherit;font-weight:600;border:1px solid var(--line);background:var(--bg);color:var(--text);border-radius:8px;padding:7px 13px;cursor:pointer}
button.primary{background:var(--accent);border-color:var(--accent);color:#fff}
button:disabled{opacity:.55;cursor:default}
.live{display:inline-flex;align-items:center;gap:7px;font-size:12.5px;color:var(--muted);font-weight:600}
.dot{width:9px;height:9px;border-radius:50%;background:var(--ok);animation:pulse 1.8s infinite}
.dot.paused{background:var(--muted);animation:none}.dot.err{background:var(--err);animation:none}
@keyframes pulse{0%,100%{opacity:1}50%{opacity:.3}}
.chips{display:flex;gap:6px;flex-wrap:wrap;margin:8px 0 4px}
.chip{font-size:11.5px;padding:3px 9px;border-radius:99px;background:var(--ok-soft);color:var(--ok);font-weight:650}
.chip.off{background:var(--soft);color:var(--muted)}.chip.mode{background:var(--accent-soft);color:var(--accent)}
.card{border:1px solid var(--line);border-radius:12px;padding:14px 16px;margin-bottom:10px}
.head{display:flex;gap:11px;align-items:flex-start}
.avatar{width:38px;height:38px;border-radius:50%;object-fit:cover;background:var(--soft);flex:none}
.title{font-weight:650;font-size:15px;display:flex;gap:7px;align-items:center;flex-wrap:wrap}
.meta{color:var(--muted);font-size:12.5px;margin-top:2px}
.desc{font-size:13.5px;margin-top:7px;white-space:pre-wrap}
.tag{font-size:11px;padding:2px 7px;border-radius:5px;background:var(--soft);color:var(--muted);font-weight:650}
.tag.tg{background:var(--accent-soft);color:var(--accent)}.tag.dc{background:var(--discord-soft);color:var(--discord)}
.tag.ok{background:var(--ok-soft);color:var(--ok)}.tag.no{background:var(--err-soft);color:var(--err)}
.score{font-variant-numeric:tabular-nums;font-size:11.5px;color:var(--muted);border:1px solid var(--line);border-radius:5px;padding:1px 6px}
.stream{max-height:430px;overflow:auto;border:1px solid var(--line);border-radius:10px;padding:4px 12px;margin-top:11px;background:var(--soft)}
.post{border-left:3px solid var(--accent-soft);padding:6px 8px 6px 11px;margin:9px 0;background:var(--bg);border-radius:0 6px 6px 0}
.post.fresh{border-left-color:var(--ok);background:#f3fbf5}
.when{color:var(--muted);font-size:12px}.txt{font-size:13.5px;white-space:pre-wrap;margin-top:3px;word-break:break-word}
.reac{font-size:12px;color:var(--muted);margin-top:4px}
.new-badge{background:var(--ok);color:#fff;font-size:10.5px;font-weight:700;padding:1px 6px;border-radius:4px;margin-left:6px}
.empty{color:var(--muted);border:1px dashed var(--line);border-radius:10px;padding:16px;text-align:center;font-size:13.5px}
.errbox{background:var(--err-soft);border:1px solid #f5c6c2;color:var(--err);padding:9px 12px;border-radius:8px;font-size:13px;margin-top:8px}
.note{background:var(--soft);border:1px solid var(--line);border-radius:10px;padding:12px 14px;font-size:13.5px;color:var(--muted);margin-top:18px}
.note b{color:var(--text)}code{background:var(--soft);padding:1px 5px;border-radius:4px;font-size:12.5px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace}
a{color:var(--accent);text-decoration:none}a:hover{text-decoration:underline}
details{margin-top:20px;border:1px solid var(--line);border-radius:12px;padding:12px 14px}
summary{cursor:pointer;font-weight:650;font-size:14px}
"""


BAKED = {
    "generated_at": "2026-07-25T14:59:25+00:00",
    "search": {
        "query": "creator",
        "methods_used": ["web", "discord"],
        "count": 2,
        "results": [
            {
                "platform": "telegram", "kind": "channel", "username": "creator",
                "title": "✨creator Lounge ✨",
                "description": "• Aktuelle Livestream-Updates & Ankündigungen 📣\n• Immer up to date: News & Highlights ✨\n• Authentische Einblicke: Behind-the-Scenes nur für meine Community 🎭",
                "url": "https://t.me/creator", "members": 747, "readable": True,
                "confidence": 0.8,
                "avatar_url": "https://cdn4.telesco.pe/file/h3VNXVClJ7Cj62wfayaWRyeOFgDu-yrttFww8TBdvFCAp-YEm8P88zgFaz16qOBH5GiQc6pIfIMWcPHpsEfwbws1wtURRXdFxGVVIC2up0VKPiOAzRkhsRfN-On9QPzcSVWbiZWFhE2gknW_nSeGD6Prrfch97qNp9Rd27Zj7smgx7xX6kttCNBWps8pDiZGgWefmKi7LQPJNCO52oKNukG6iwOxKVy2fio7KSNTGNR4RGrLRbRiPSeCL0Ey2f51QJ6IiCMeHHoH-K5QS-tv2z0xShRcPkFWHCykIvWTcxWdoiq-sRFdHkelJeTtSkvpYXbMy7JEkULkydl7FJaW7w.jpg",
            },
            {
                "platform": "telegram", "kind": "user", "username": "creator",
                "title": "Luisa",
                "description": "Wir alle wollen nur etwas, das bleibt, das länger da ist, als heute 💕",
                "url": "https://t.me/creator", "readable": False, "confidence": 0.6,
            },
        ],
    },
    "overview": {
        "entries": [
            {
                "platform": "telegram", "target": "creator", "note": "Testkanal",
                "channel": {
                    "platform": "telegram", "kind": "channel", "username": "creator",
                    "title": "✨creator Lounge ✨",
                    "description": "• Aktuelle Livestream-Updates & Ankündigungen 📣\n• Immer up to date: News & Highlights ✨\n• Authentische Einblicke: Behind-the-Scenes nur für meine Community 🎭",
                    "url": "https://t.me/creator", "members": 747, "readable": True,
                    "avatar_url": "https://cdn4.telesco.pe/file/h3VNXVClJ7Cj62wfayaWRyeOFgDu-yrttFww8TBdvFCAp-YEm8P88zgFaz16qOBH5GiQc6pIfIMWcPHpsEfwbws1wtURRXdFxGVVIC2up0VKPiOAzRkhsRfN-On9QPzcSVWbiZWFhE2gknW_nSeGD6Prrfch97qNp9Rd27Zj7smgx7xX6kttCNBWps8pDiZGgWefmKi7LQPJNCO52oKNukG6iwOxKVy2fio7KSNTGNR4RGrLRbRiPSeCL0Ey2f51QJ6IiCMeHHoH-K5QS-tv2z0xShRcPkFWHCykIvWTcxWdoiq-sRFdHkelJeTtSkvpYXbMy7JEkULkydl7FJaW7w.jpg",
                },
                "posts": [
                    {
                        "platform": "telegram", "channel": "creator", "id": "creator/280",
                        "url": "https://t.me/creator/280", "date": "2025-09-26T16:12:52+00:00",
                        "text": "https://vm.tiktok.com/ZNHWA5cEHWgjN-TVDmY",
                        "views": 1670, "seen_at": "2026-07-25T14:37:52+00:00",
                    },
                    {
                        "platform": "telegram", "channel": "creator", "id": "creator/279",
                        "url": "https://t.me/creator/279", "date": "2025-09-26T07:31:05+00:00",
                        "text": "Guten Morgen. ☀️ Wir sind auf WhatsApp bereits über 1k Follower. Daher machen wir diesen Channel am Sonntag zu. Alle nochmal rüber wechseln zu WhatsApp. Der Channel ist ebenfalls anonym.. keine Nummern, keine Namen, 100% kostenlos.\n\nRein da: 👉🏼\n\nhttps://whatsapp.com/channel/0029VbB68PU8KMqeo5pYLB0H",
                        "views": 1720, "seen_at": "2026-07-25T14:37:52+00:00",
                    },
                    {
                        "platform": "telegram", "channel": "creator", "id": "creator/278",
                        "url": "https://t.me/creator/278", "date": "2025-09-25T07:42:50+00:00",
                        "text": "https://vm.tiktok.com/ZNHWM5ng8X1ss-QC6hZ",
                        "views": 1390, "seen_at": "2026-07-25T14:37:52+00:00",
                    },
                ],
            },
            {
                "platform": "telegram", "target": "creator", "note": "Privates Profil",
                "channel": {
                    "platform": "telegram", "kind": "user", "username": "creator",
                    "title": "Luisa",
                    "description": "Wir alle wollen nur etwas, das bleibt, das länger da ist, als heute 💕",
                    "url": "https://t.me/creator", "readable": False,
                },
                "posts": [],
            },
        ],
    },
    "methods": [
        {"name": "telegram-web", "available": True, "reason": "Immer verfuegbar - benoetigt keinerlei Zugangsdaten."},
        {"name": "telegram-bot", "available": False, "reason": "Kein Bot-Token. Setze TELEGRAM_BOT_TOKEN oder telegram.bot_token in config.json."},
        {"name": "telegram-mtproto", "available": False, "reason": "Telethon fehlt - 'pip install telethon'."},
        {"name": "discord-bot", "available": False, "reason": "Kein Bot-Token - Invite-Lookup funktioniert trotzdem."},
    ],
}


JAVASCRIPT = r"""
const BAKED = __BAKED__;
const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const num = n => n == null ? '?' : Number(n).toLocaleString('de-DE');
const when = d => {
  if (!d) return '';
  const t = new Date(d);
  return isNaN(t) ? String(d) : t.toLocaleString('de-DE',{dateStyle:'medium',timeStyle:'short'});
};
const key = 'tgmon.live.v1';
function initialState() {
  try {
    const saved = localStorage.getItem(key);
    if (saved) return JSON.parse(saved);
  } catch (_) {}
  return {
    channels: (BAKED.overview.entries || []).map(e => ({
      platform:e.platform || 'telegram', target:e.target, channel:e.channel || null,
      posts:(e.posts || []).map(p => ({...p, seen_at:null})),
      last_poll:null, polls:0, error:null
    })),
    updated:BAKED.generated_at || null
  };
}
let ST = initialState(), mode = null, busy = false, paused = false, timer = null;
const save = () => { try { localStorage.setItem(key, JSON.stringify(ST)); } catch (_) {} };
const stamp = p => p.date ? when(p.date) : p.time ? p.time+' Uhr (Datum unbekannt)' : p.no ? 'Beitrag '+p.no : '';
function postHtml(p) {
  return `<div class="post${p.is_new?' fresh':''}"><div class="when">${esc(stamp(p))}${p.is_new?'<span class="new-badge">NEU</span>':''}${p.views?' · '+num(p.views)+' Aufrufe':''}${p.voters?' · '+num(p.voters)+' Stimmen':''}${p.author?' · '+esc(p.author):''}${p.url?' · <a href="'+esc(p.url)+'" target="_blank" rel="noopener">Beitrag</a>':''}</div><div class="txt">${esc((p.text||'(kein Text)').slice(0,900))}</div>${p.reactions?'<div class="reac">'+esc(p.reactions)+'</div>':''}${p.media?.length?'<div class="reac">Medien: '+esc(p.media.map(m=>m.type).join(', '))+'</div>':''}</div>`;
}
function channelHtml(ch) {
  const c=ch.channel||{}, posts=ch.posts||[];
  const avatar=c.avatar_url?`<img class="avatar" src="${esc(c.avatar_url)}" alt="">`:'<div class="avatar"></div>';
  return `<div class="card"><div class="head">${avatar}<div style="flex:1;min-width:0"><div class="title">${esc(c.title||ch.target)}<span class="tag tg">${esc(ch.platform)}</span>${c.kind?'<span class="tag">'+esc(c.kind)+'</span>':''}${c.readable===false?'<span class="tag no">nicht lesbar</span>':'<span class="tag ok">lesbar</span>'}<button data-drop="${esc(ch.target)}" style="margin-left:auto;padding:3px 9px;font-size:12px">entfernen</button></div><div class="meta">@${esc(ch.target)}${c.members?' · '+num(c.members)+' Abonnenten':''} · ${posts.length} Beiträge gesammelt · ${ch.polls||0} Abrufe${ch.last_poll?' · zuletzt geprüft '+esc(when(ch.last_poll)):''}</div>${c.description?'<div class="desc">'+esc(c.description.slice(0,260))+'</div>':''}${ch.error?'<div class="errbox">'+esc(ch.error)+'</div>':''}${posts.length?'<div class="stream">'+posts.map(postHtml).join('')+'</div>':'<div class="empty" style="margin-top:10px">'+esc(ch.skipped||'Noch keine Beiträge gesammelt — entweder keine öffentliche Vorschau oder der Kanal hat nichts veröffentlicht.')+'</div>'}</div></div></div>`;
}
function searchHtml(c) {
  return `<div class="card"><div class="head">${c.avatar_url?'<img class="avatar" src="'+esc(c.avatar_url)+'" alt="">':'<div class="avatar"></div>'}<div style="flex:1;min-width:0"><div class="title">${esc(c.title||c.username)}<span class="tag tg">${esc(c.platform)}</span><span class="tag">${esc(c.kind)}</span>${c.readable?'<span class="tag ok">lesbar</span>':'<span class="tag no">nicht lesbar</span>'}<span class="score">${Number(c.confidence||0).toFixed(2)}</span>${c.readable?'<button data-watch="'+esc(c.username)+'" style="margin-left:auto;padding:3px 9px;font-size:12px">beobachten</button>':''}</div><div class="meta">@${esc(c.username||'')} · ${num(c.members)} Abonnenten · <a href="${esc(c.url||'#')}" target="_blank" rel="noopener">öffnen</a></div>${c.description?'<div class="desc">'+esc(c.description.slice(0,240))+'</div>':''}</div></div></div>`;
}
function render() {
  document.getElementById('stand').textContent='Letzte Aktualisierung: '+(ST.updated?when(ST.updated):'noch keine')+' · neueste Beiträge oben · Verlauf wird in dieser Ansicht gesammelt';
  document.getElementById('live').innerHTML=ST.channels.length?ST.channels.map(channelHtml).join(''):'<div class="empty">Kein Kanal beobachtet — oben einen @namen eintragen.</div>';
  document.getElementById('modeChips').innerHTML=mode?'<span class="chip mode">Quelle: '+(mode==='lokal'?'lokales Werkzeug (exakte Zeitstempel)':'Web-Vorschau (nur Uhrzeit)')+'</span>':'';
  const s=BAKED.search||{};
  document.getElementById('searchmeta').textContent=s.query?'Suchbegriff "'+s.query+'" · '+(s.count||0)+' Treffer · Methoden: '+((s.methods_used||[]).join(', ')||'-'):'';
  document.getElementById('search').innerHTML=s.results?.length?s.results.map(searchHtml).join(''):'<div class="empty">Keine Suchtreffer im Datenstand.</div>';
  document.getElementById('chips').innerHTML=(BAKED.methods||[]).map(m=>'<span class="chip'+(m.available?'':' off')+'" title="'+esc(m.reason)+'">'+esc(m.name)+(m.available?' aktiv':' inaktiv')+'</span>').join('');
}
function setLive(label, kind='ok') {
  document.getElementById('liveLabel').textContent=label;
  document.getElementById('dot').className='dot'+(kind==='paused'?' paused':kind==='err'?' err':'');
}
async function fetchPreview(target) {
  const url='https://t.me/s/'+encodeURIComponent(target);
  const response=await fetch(url,{cache:'no-store'});
  if(!response.ok) throw new Error('Web-Vorschau: HTTP '+response.status);
  const doc=new DOMParser().parseFromString(await response.text(),'text/html');
  const posts=[];
  for(const node of doc.querySelectorAll('.tgme_widget_message')) {
    const text=node.querySelector('.tgme_widget_message_text')?.innerText||'';
    const link=node.querySelector('.tgme_widget_message_date')?.href||'';
    const date=node.querySelector('time')?.dateTime||null;
    const views=node.querySelector('.tgme_widget_message_views')?.innerText||'';
    const match=link.match(/\/(\d+)$/);
    posts.push({id:match?target+'/'+match[1]:target+'#'+text.slice(0,80),url:link,date,text,views:parseInt(views.replace(/\D/g,''),10)||null});
  }
  if(!posts.length) throw new Error('Web-Vorschau: keine Beiträge erkannt');
  return posts.reverse();
}
async function pollOne(ch) {
  if(ch.channel?.readable===false) {
    ch.last_poll=new Date().toISOString(); ch.polls=(ch.polls||0)+1; ch.error=null;
    ch.skipped='Privates Konto ohne öffentlichen Verlauf - nichts abzurufen.'; return 0;
  }
  try {
    const posts=await fetchPreview(ch.target);
    const known=new Set((ch.posts||[]).map(p=>p.id));
    const fresh=posts.filter(p=>!known.has(p.id));
    fresh.forEach(p=>{p.seen_at=new Date().toISOString();p.is_new=true;});
    (ch.posts||[]).forEach(p=>p.is_new=false);
    ch.posts=[...fresh,...(ch.posts||[])].slice(0,300);
    ch.last_poll=new Date().toISOString(); ch.polls=(ch.polls||0)+1; ch.error=null;
    mode='web'; return fresh.length;
  } catch(e) {
    ch.last_poll=new Date().toISOString(); ch.polls=(ch.polls||0)+1; ch.error=e.message;
    return 0;
  }
}
async function pollAll() {
  if(busy)return;
  busy=true;setLive('rufe ab ...','busy');let total=0;
  for(const ch of ST.channels){total+=await pollOne(ch);render();}
  ST.updated=new Date().toISOString();save();render();busy=false;
  setLive(total?total+' neue(r) Beitrag/Beiträge':'aktuell',total?'new':'ok');
}
function schedule() {
  if(timer)clearInterval(timer);
  const seconds=parseInt(document.getElementById('every').value,10);
  if(seconds&&!paused)timer=setInterval(()=>{if(!paused)pollAll();},seconds*1000);
}
document.getElementById('every').addEventListener('change',schedule);
document.getElementById('now').addEventListener('click',pollAll);
document.getElementById('pause').addEventListener('click',event=>{
  paused=!paused;event.target.textContent=paused?'Fortsetzen':'Pause';
  setLive(paused?'pausiert':'aktiv',paused?'paused':'ok');schedule();
});
document.getElementById('add').addEventListener('click',()=>{
  const target=document.getElementById('addName').value.trim().replace(/^@/,'').replace(/^https?:\/\/t\.me\/(s\/)?/,'').replace(/\/.*$/,'');
  if(!target||ST.channels.some(c=>c.target.toLowerCase()===target.toLowerCase()))return;
  ST.channels.push({platform:'telegram',target,channel:{title:target},posts:[],polls:0,last_poll:null,error:null});
  document.getElementById('addName').value='';save();render();pollAll();
});
document.getElementById('reset').addEventListener('click',()=>{
  localStorage.removeItem(key);ST=initialState();mode=null;save();render();
});
document.addEventListener('click',event=>{
  const drop=event.target.closest('button[data-drop]');
  if(drop){ST.channels=ST.channels.filter(c=>c.target!==drop.dataset.drop);save();render();}
  const watch=event.target.closest('button[data-watch]');
  if(watch&&!ST.channels.some(c=>c.target===watch.dataset.watch)){
    const target=watch.dataset.watch;
    ST.channels.push({platform:'telegram',target,channel:{title:target},posts:[],polls:0,last_poll:null,error:null});
    save();render();pollAll();
  }
});
render();schedule();pollAll();
"""


def build_document() -> str:
    baked_json = json.dumps(BAKED, ensure_ascii=False, separators=(",", ":"))
    script = JAVASCRIPT.replace("__BAKED__", baked_json)

    interval = tag(
        "select",
        tag("option", "alle 30 s", value="30"),
        tag("option", "alle 60 s", value="60", selected=True),
        tag("option", "alle 3 min", value="180"),
        tag("option", "alle 10 min", value="600"),
        tag("option", "nur manuell", value="0"),
        id="every",
    )
    toolbar = tag(
        "div",
        tag("span", tag("span", id="dot", class_="dot"), tag("span", "bereit", id="liveLabel"), class_="live"),
        interval,
        tag("button", "Jetzt abrufen", id="now", class_="primary"),
        tag("button", "Pause", id="pause"),
        tag("span", id="modeChips", class_="chips"),
        class_="bar",
    )
    add_bar = tag(
        "div",
        tag("input", id="addName", placeholder="@name eines öffentlichen Kanals", style="flex:1;min-width:200px"),
        tag("button", "Beobachten", id="add"),
        class_="bar",
        style="margin-top:0",
    )

    details_content = [
        tag("summary", "Wie die Live-Abfrage funktioniert"),
        tag(
            "p",
            "Diese Ansicht fragt jeden beobachteten Kanal im eingestellten Turnus selbst ab. "
            "Zwei Wege, automatisch in dieser Reihenfolge:",
            class_="sub",
            style="margin-top:10px",
        ),
        tag(
            "ol",
            tag("li", tag("b", "Lokales Werkzeug"), " (bevorzugt) — führt ",
                tag("code", "cli.py --json live <kanal> --once"), " im Projektordner aus. "
                "Liefert exakte Zeitstempel, Aufrufzahlen und einen dauerhaften Verlauf auf der Festplatte."),
            tag("li", tag("b", "Direktabruf der Web-Vorschau"), " — liest ",
                tag("code", "t.me/s/<kanal>"), " und wertet den Text aus. Funktioniert ohne das lokale Werkzeug, "
                "kennt aber nur die Uhrzeit, nicht das Datum eines Beitrags."),
            class_="sub",
        ),
        tag(
            "p",
            "Der gesammelte Verlauf bleibt in dieser Ansicht gespeichert und wächst mit jedem Durchlauf. "
            "Neue Beiträge werden grün markiert. Für Dauerbetrieb im Hintergrund: ",
            tag("code", "python server.py --poll-interval 120"),
            ".",
            class_="sub",
        ),
        tag("div", tag("button", "Verlauf in dieser Ansicht löschen", id="reset"), class_="bar"),
    ]

    note = tag(
        "div",
        tag("b", "Reichweite:"), " Öffentliche Kanäle sind vollständig lesbar. Private Nutzerkonten "
        "liefern nur Name und Bio — dort bleibt der Verlauf leer, das ist eine Telegram-Einschränkung. "
        "Für nicht-öffentliche Kanäle wird Methode ",
        tag("code", "mtproto"),
        " benötigt, für Discord-Nachrichten ein Bot-Token.",
        class_="note",
    )

    body = tag(
        "body",
        tag(
            "div",
            tag("h1", "Telegram Monitor"),
            tag("p", id="stand", class_="sub"),
            toolbar,
            tag("h2", "Beobachtete Kanäle"),
            add_bar,
            tag("div", id="live"),
            tag("h2", "Suchtreffer"),
            tag("p", id="searchmeta", class_="sub"),
            tag("div", id="search"),
            tag("h2", "Zugangsmethoden"),
            tag("div", id="chips", class_="chips"),
            tag("details", *details_content),
            note,
            class_="wrap",
        ),
        tag("script", script),
    )

    head = tag(
        "head",
        tag("meta", charset="utf-8"),
        tag("meta", name="viewport", content="width=device-width, initial-scale=1"),
        tag("title", "Telegram Monitor - Live"),
        tag("style", CSS),
    )
    return "<!DOCTYPE html>\n" + tag("html", head, body, lang="de") + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description="Erzeugt die Telegram-Monitor-Übersicht als HTML-Datei.")
    parser.add_argument("ausgabe", help="Pfad der zu erzeugenden HTML-Datei")
    args = parser.parse_args()
    output = Path(args.ausgabe)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(build_document(), encoding="utf-8")


if __name__ == "__main__":
    main()
