#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "bc7d9b19aeba09cd0095509ed09534c5975bcc14b0f03b6c7f9cde891e8cfac7", "source_sha256": "1af3533731f49a592a9bf1403bd2219e023d0d8fc974ae8ed0223565071239ed", "target_language": "python"}
# 3d.html — portiert nach python
# Quelle: html, Projects@MCP-Server-Monitor:public/3d.html
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Erzeugt die Datei 3d.html (MCP-Server-Monitor — Interaktive Architektur)
als strukturiertes HTML-Dokument und schreibt sie in die übergebene Zieldatei.
"""

import argparse
import sys
from html import escape
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Union


class Tag:
    """Einfacher HTML-Tag-Builder mit Kontextmanager-Unterstützung."""

    __slots__ = ("name", "attrs", "children", "void", "_pretty", "_indent")

    def __init__(
        self,
        name: str,
        *,
        attrs: Optional[Dict[str, str]] = None,
        void: bool = False,
        pretty: bool = True,
        indent: int = 0,
    ) -> None:
        self.name = name
        self.attrs = attrs or {}
        self.children: List[Union["Tag", str]] = []
        self.void = void
        self._pretty = pretty
        self._indent = indent

    def __enter__(self) -> "Tag":
        return self

    def __exit__(self, *_) -> None:
        pass

    def add(self, child: Union["Tag", str]) -> "Tag":
        self.children.append(child)
        return self

    def text(self, txt: str) -> "Tag":
        self.children.append(escape(txt))
        return self

    def _render_attrs(self) -> str:
        if not self.attrs:
            return ""
        parts = []
        for k, v in self.attrs.items():
            if v is None or v is True:
                parts.append(k)
            elif v is not False:
                parts.append(f'{k}="{escape(str(v), quote=True)}"')
        return " " + " ".join(parts) if parts else ""

    def _render_children(self, indent: int) -> str:
        if not self.children:
            return ""
        if self._pretty:
            lines = []
            for ch in self.children:
                if isinstance(ch, Tag):
                    lines.append(ch._render(indent + 2))
                else:
                    lines.append(" " * (indent + 2) + ch)
            return "\n" + "\n".join(lines) + "\n" + " " * indent
        else:
            return "".join(
                ch._render(0) if isinstance(ch, Tag) else ch for ch in self.children
            )

    def _render(self, indent: int = 0) -> str:
        prefix = " " * indent if self._pretty else ""
        attrs = self._render_attrs()
        if self.void:
            return f"{prefix}<{self.name}{attrs} />"
        inner = self._render_children(indent)
        if self._pretty and self.children and any(
            isinstance(c, Tag) for c in self.children
        ):
            return f"{prefix}<{self.name}{attrs}>{inner}</{self.name}>"
        return f"{prefix}<{self.name}{attrs}>{inner}</{self.name}>"

    def __str__(self) -> str:
        return self._render(self._indent)


class HTMLDocument:
    """Baut das komplette 3d.html-Dokument programmatisch auf."""

    def __init__(self) -> None:
        self.root = Tag("html", attrs={"lang": "de"}, pretty=True)
        self._build()

    def _build(self) -> None:
        # <!DOCTYPE html> wird beim Schreiben vorangestellt
        head = Tag("head")
        head.add(Tag("meta", attrs={"charset": "utf-8"}, void=True))
        head.add(
            Tag(
                "meta",
                attrs={"name": "viewport", "content": "width=device-width, initial-scale=1"},
                void=True,
            )
        )
        head.add(Tag("title").text("MCP-Server-Monitor — Interaktive Architektur"))
        head.add(
            Tag(
                "meta",
                attrs={
                    "name": "description",
                    "content": "Warum fehlen die Tools? Vier Schichten von der Netz-Sonde bis zur Ausgabe — drehen, zoomen, Knoten auswählen.",
                },
                void=True,
            )
        )
        head.add(
            Tag("meta", attrs={"name": "theme-color", "content": "#6d5bd0"}, void=True)
        )
        head.add(Tag("style").text(self._css()))
        self.root.add(head)

        body = Tag("body")
        wrap = Tag("div", attrs={"class": "wrap"})
        body.add(wrap)

        wrap.add(Tag("p", attrs={"class": "technik"}).text("three.js · r128"))
        wrap.add(Tag("h1").text("MCP-Server-Monitor"))
        wrap.add(
            Tag("p", attrs={"class": "lede"}).text(
                "Warum fehlen die Tools? Vier Schichten von der Netz-Sonde bis zur Ausgabe — drehen, zoomen, Knoten auswählen."
            )
        )

        raster = Tag("div", attrs={"class": "raster"})
        wrap.add(raster)

        # --- Bühne (3D-Canvas) ---
        buehne = Tag("div", attrs={"class": "buehne", "id": "buehne"})
        raster.add(buehne)

        knoepfe = Tag("div", attrs={"class": "knoepfe"})
        buehne.add(knoepfe)
        knoepfe.add(
            Tag(
                "button",
                attrs={"id": "btn-plus", "title": "Näher"},
            ).text("+")
        )
        knoepfe.add(
            Tag(
                "button",
                attrs={"id": "btn-minus", "title": "Weiter weg"},
            ).text("−")
        )
        knoepfe.add(
            Tag("button", attrs={"id": "btn-reset"}).text("Zurücksetzen")
        )
        knoepfe.add(
            Tag(
                "button",
                attrs={"id": "btn-iso", "aria-pressed": "true", "title": "Isometrisch oder perspektivisch"},
            ).text("Iso")
        )

        # --- Sidebar-Karte ---
        karte = Tag("aside", attrs={"class": "karte"})
        raster.add(karte)
        karte.add(Tag("h2").text("Ausgewählter Knoten"))
        karte.add(Tag("h3", attrs={"id": "k-name"}).text("—"))
        karte.add(Tag("p", attrs={"class": "sub", "id": "k-sub"}).text("Knoten anklicken oder durchblättern"))

        feld1 = Tag("dl", attrs={"class": "feld"})
        karte.add(feld1)
        feld1.add(Tag("dt").text("Schicht"))
        feld1.add(Tag("dd", attrs={"id": "k-schicht"}).text("—"))

        feld2 = Tag("dl", attrs={"class": "feld"})
        karte.add(feld2)
        feld2.add(Tag("dt").text("ID"))
        feld2.add(Tag("dd", attrs={"id": "k-id"}).text("—"))

        blaettern = Tag("div", attrs={"class": "blaettern"})
        karte.add(blaettern)
        blaettern.add(
            Tag("button", attrs={"id": "btn-prev"}).text("←\nVorheriger")
        )
        blaettern.add(
            Tag("button", attrs={"id": "btn-next"}).text("Nächster\n→")
        )

        # --- Legende & Fuss ---
        wrap.add(Tag("div", attrs={"class": "legende", "id": "legende"}))
        wrap.add(
            Tag("p", attrs={"class": "fuss"}).text(
                "Schematische Dokumentationsansicht — Blockgrößen messen weder Datenmenge noch Leistung. "
                "Keine Telemetrie, keine Fernabfragen: Die Seite lädt einmalig three.js vom CDN und rechnet "
                "danach ausschließlich lokal."
            )
        )

        # --- Scripts ---
        body.add(
            Tag(
                "script",
                attrs={
                    "src": "https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"
                },
            )
        )
        body.add(Tag("script").text(self._js()))

        self.root.add(body)

    # ------------------------------------------------------------------ CSS
    def _css(self) -> str:
        return """
  :root{
    --bg:#fbfaf7; --panel:#fff; --line:#e6e3dc; --text:#16191d; --muted:#5f6773;
    --ac:#6d5bd0; --buehne:#0e1420; --buehne-line:#1d2739;
    color-scheme: light;
  }
  @media (prefers-color-scheme: dark){
    :root{ --bg:#0f1115; --panel:#171a21; --line:#262b36; --text:#f2f4f8; --muted:#9aa3b2;
           color-scheme: dark; }
  }
  *{box-sizing:border-box}
  body{margin:0;background:var(--bg);color:var(--text);
       font:15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
  .wrap{max-width:1240px;margin:0 auto;padding:34px 22px 60px}
  .technik{font-size:12px;font-weight:700;letter-spacing:.1em;text-transform:uppercase;
           color:var(--ac);margin:0 0 10px}
  h1{font-size:clamp(30px,5vw,52px);line-height:1.05;margin:0 0 14px;letter-spacing:-.03em}
  .lede{font-size:16.5px;color:var(--muted);max-width:62ch;margin:0 0 26px}
  .raster{display:grid;grid-template-columns:minmax(0,1fr) 288px;gap:18px;align-items:start}
  @media (max-width:880px){ .raster{grid-template-columns:1fr} }
  .buehne{position:relative;background:var(--buehne);border-radius:14px;overflow:hidden;
          min-height:520px;aspect-ratio:16/11}
  .buehne canvas{display:block;width:100%;height:100%}
  .knoepfe{position:absolute;top:14px;right:14px;display:flex;gap:8px;z-index:2}
  button{font:inherit;font-size:14px;font-weight:650;padding:9px 14px;border-radius:9px;
         border:1px solid var(--line);background:var(--panel);color:var(--text);cursor:pointer}
  button:hover{border-color:var(--ac)}
  button[aria-pressed="true"]{background:var(--ac);border-color:var(--ac);color:#fff}
  .karte{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:20px}
  .karte h2{font-size:11px;font-weight:700;letter-spacing:.09em;text-transform:uppercase;
            color:var(--muted);margin:0 0 12px}
  .karte h3{font-size:23px;margin:0 0 4px;letter-spacing:-.02em}
  .karte .sub{color:var(--muted);margin:0 0 18px;font-size:14.5px}
  .feld{border-top:1px solid var(--line);padding:12px 0 0;margin:0 0 12px}
  .feld dt{font-size:11px;font-weight:700;letter-spacing:.08em;text-transform:uppercase;
           color:var(--muted);margin:0 0 3px}
  .feld dd{margin:0;font-weight:650}
  .blaettern{display:flex;gap:8px;margin-top:16px}
  .blaettern button{flex:1;text-align:center;line-height:1.25;padding:11px 8px}
  .legende{display:flex;gap:22px;flex-wrap:wrap;margin:16px 0 0;font-size:13.5px;color:var(--muted)}
  .legende span{display:inline-flex;align-items:center;gap:9px}
  .strich{width:30px;height:0;border-top-width:3px;border-top-style:solid;display:inline-block}
  .fuss{margin:14px 0 0;font-size:13px;color:var(--muted);max-width:80ch}
  .fehler{padding:40px;text-align:center;color:var(--muted)}
  a{color:var(--ac)}
"""

    # ------------------------------------------------------------------ JavaScript
    def _js(self) -> str:
        return r"""
(function(){
  "use strict";
  var SPEC = {"schichten": [{"name": "Quellen", "farbe": "#5f6773", "blocks": [{"id": "mcp-domain", "name": "mcp.DOMAIN", "untertitel": "Streamable HTTP"}, {"id": "docs-mcp", "name": "docs/mcp", "untertitel": "Anbieterdoku"}, {"id": "well-known", "name": ".well-known", "untertitel": "OAuth-Metadaten"}, {"id": "config-json", "name": "config.json", "untertitel": "claude_desktop_config"}]}, {"name": "Sonde", "farbe": "#2481cc", "blocks": [{"id": "discovery-py", "name": "discovery.py", "untertitel": "sechs Pfade"}, {"id": "config-py", "name": "config.py", "untertitel": "MSIX-Falle"}]}, {"name": "Klassifikation", "farbe": "#6d5bd0", "blocks": [{"id": "state-py", "name": "state.py", "untertitel": "fuenf Zustaende"}]}, {"name": "Ausgabe", "farbe": "#15803d", "blocks": [{"id": "report-py", "name": "report.py", "untertitel": "Textausgabe"}, {"id": "server-py", "name": "server.py", "untertitel": "127.0.0.1"}, {"id": "index-html", "name": "index.html", "untertitel": "statische Seite"}]}], "kanten": [{"von": "mcp-domain", "nach": "discovery-py", "art": "fluss"}, {"von": "docs-mcp", "nach": "config-py", "art": "fluss"}, {"von": "well-known", "nach": "discovery-py", "art": "fluss"}, {"von": "config-json", "nach": "config-py", "art": "fluss"}, {"von": "discovery-py", "nach": "state-py", "art": "fluss"}, {"von": "config-py", "nach": "state-py", "art": "fluss"}, {"von": "state-py", "nach": "report-py", "art": "fluss"}], "kantenarten": [{"art": "fluss", "farbe": "#6d5bd0", "stil": "voll", "text": "Fluss von unten nach oben"}]};

  var buehne = document.getElementById("buehne");
  if (typeof THREE === "undefined"){
    buehne.insertAdjacentHTML("beforeend",
      '<div class="fehler">three.js konnte nicht geladen werden. ' +
      'Die Seite braucht einmalig Netzzugang zum CDN.</div>');
    return;
  }

  // ---------------------------------------------------------------- Szene ---
  var szene = new THREE.Scene();
  szene.background = new THREE.Color(0x0e1420);
  var renderer = new THREE.WebGLRenderer({antialias:true});
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  buehne.appendChild(renderer.domElement);

  var D = 26, radius = 82, aspekt = 1;
  var kameraIso = new THREE.OrthographicCamera(-D, D, D, -D, 0.1, 600);
  var kameraPersp = new THREE.PerspectiveCamera(42, 1, 0.1, 600);
  var kamera = kameraIso, iso = true;

  szene.add(new THREE.AmbientLight(0xffffff, 0.66));
  var licht = new THREE.DirectionalLight(0xffffff, 0.8);
  licht.position.set(30, 46, 26); szene.add(licht);
  var gegen = new THREE.DirectionalLight(0x8ea2ff, 0.3);
  gegen.position.set(-32, 16, -28); szene.add(gegen);

  var raster = new THREE.GridHelper(110, 34, 0x25324a, 0x1a2333);
  raster.position.y = -24; szene.add(raster);

  // ------------------------------------------------------------ Schilder ---
  // Text auf eine Textur, dann als Billboard — bleibt bei jeder Drehung lesbar.
  function schild(text, unter){
    var c = document.createElement("canvas"), x = c.getContext("2d");
    var f1 = "700 40px -apple-system,Segoe UI,Roboto,sans-serif";
    var f2 = "500 27px -apple-system,Segoe UI,Roboto,sans-serif";
    x.font = f1; var w1 = x.measureText(text).width;
    x.font = f2; var w2 = unter ? x.measureText(unter).width : 0;
    var w = Math.ceil(Math.max(w1, w2)) + 40, h = unter ? 96 : 62;
    c.width = w; c.height = h;
    x = c.getContext("2d");
    x.fillStyle = "rgba(255,255,255,.95)";
    if (x.roundRect){ x.beginPath(); x.roundRect(0,0,w,h,13); x.fill(); }
    else x.fillRect(0,0,w,h);
    x.fillStyle = "#16191d"; x.font = f1; x.textBaseline = "middle";
    x.fillText(text, 20, unter ? 32 : 31);
    if (unter){ x.fillStyle = "#5f6773"; x.font = f2; x.fillText(unter, 20, 68); }
    var t = new THREE.CanvasTexture(c); t.minFilter = THREE.LinearFilter;
    var s = new THREE.Sprite(new THREE.SpriteMaterial({map:t, transparent:true, depthTest:false}));
    s.scale.set(w/62*2.5, h/62*2.5, 1);
    s.renderOrder = 999;
    return s;
  }

  // -------------------------------------------------------------- Aufbau ---
  var BW = 7.4, BD = 4.2, BH = 1.7, LUFT = 1.3, ABSTAND = 11.4, START = -17;
  var knoten = [], nachId = {}, klickbar = [];
  var gruppe = new THREE.Group();

  SPEC.schichten.forEach(function(sch, si){
    var y = START + si * ABSTAND;
    var bl = sch.blocks.map(function(b){
      return (typeof b === "string") ? {id:null, name:b, untertitel:""} : b;
    });
    var spalten = Math.max(1, Math.ceil(bl.length / 2));
    var reihen = bl.length <= 1 ? 1 : 2;
    var gx = spalten*BW + (spalten-1)*LUFT, gz = reihen*BD + (reihen-1)*LUFT;

    var platte = new THREE.Mesh(
      new THREE.BoxGeometry(gx+3, 0.6, gz+3),
      new THREE.MeshLambertMaterial({color:new THREE.Color(sch.farbe).multiplyScalar(0.4)}));
    platte.position.set(0, y-1.7, 0); gruppe.add(platte);

    bl.forEach(function(b, i){
      var sp = i % spalten, re = Math.floor(i / spalten);
      var x = -gx/2 + BW/2 + sp*(BW+LUFT), z = -gz/2 + BD/2 + re*(BD+LUFT);
      var mat = new THREE.MeshLambertMaterial({color:sch.farbe});
      var m = new THREE.Mesh(new THREE.BoxGeometry(BW, BH, BD), mat);
      m.position.set(x, y, z);
      gruppe.add(m); klickbar.push(m);
      var kante = new THREE.LineSegments(new THREE.EdgesGeometry(m.geometry),
        new THREE.LineBasicMaterial({color:0x0e1420, transparent:true, opacity:.55}));
      kante.position.copy(m.position); gruppe.add(kante);

      var s = schild(b.name, b.untertitel);
      s.position.set(x, y + BH/2 + (b.untertitel ? 2.1 : 1.6), z);
      gruppe.add(s);

      var id = b.id || (b.name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, ""));
      var eintrag = {id:id, name:b.name, untertitel:b.untertitel||"", schicht:sch.name,
                     mesh:m, mat:mat, farbe:new THREE.Color(sch.farbe), pos:m.position};
      m.userData.index = knoten.length;
      knoten.push(eintrag); nachId[id] = eintrag;
    });
  });

  // -------------------------------------------------------------- Kanten ---
  var STIL = {};
  (SPEC.kantenarten || []).forEach(function(a){ STIL[a.art] = a; });

  (SPEC.kanten || []).forEach(function(k){
    var a = nachId[k.von], b = nachId[k.nach];
    if (!a || !b) return;
    var art = STIL[k.art] || {farbe:"#8ea2ff", stil:"voll"};
    var g = new THREE.BufferGeometry().setFromPoints([
      a.pos.clone().setY(a.pos.y + 0.9), b.pos.clone().setY(b.pos.y - 0.9)]);
    var linie;
    if (art.stil === "gestrichelt"){
      linie = new THREE.Line(g, new THREE.LineDashedMaterial(
        {color:art.farbe, dashSize:1.4, gapSize:1.0, transparent:true, opacity:.9}));
      linie.computeLineDistances();
    } else {
      linie = new THREE.Line(g, new THREE.LineBasicMaterial(
        {color:art.farbe, transparent:true, opacity:.85}));
    }
    gruppe.add(linie);
  });

  szene.add(gruppe);

  var leg = document.getElementById("legende");
  (SPEC.kantenarten || []).forEach(function(a){
    var s = document.createElement("span");
    s.innerHTML = '<i class="strich" style="border-top-color:' + a.farbe +
                  ';border-top-style:' + (a.stil === "gestrichelt" ? "dashed" : "solid") +
                  '"></i>' + a.text;
    leg.appendChild(s);
  });

  // ------------------------------------------------------------- Auswahl ---
  var aktiv = -1;
  function waehle(i){
    if (aktiv >= 0){
      knoten[aktiv].mat.color.copy(knoten[aktiv].farbe);
      knoten[aktiv].mat.emissive.setHex(0x000000);
      knoten[aktiv].mesh.scale.set(1,1,1);
    }
    aktiv = ((i % knoten.length) + knoten.length) % knoten.length;
    var k = knoten[aktiv];
    k.mat.emissive.setHex(0x333333);
    k.mesh.scale.set(1.1, 1.5, 1.1);
    document.getElementById("k-name").textContent = k.name;
    document.getElementById("k-sub").textContent = k.untertitel || "—";
    document.getElementById("k-schicht").textContent = k.schicht;
    document.getElementById("k-id").textContent = k.id;
  }

  var strahl = new THREE.Raycaster(), zeiger = new THREE.Vector2();
  renderer.domElement.addEventListener("click", function(e){
    if (gezogen) return;
    var r = renderer.domElement.getBoundingClientRect();
    zeiger.x = ((e.clientX - r.left) / r.width) * 2 - 1;
    zeiger.y = -((e.clientY - r.top) / r.height) * 2 + 1;
    strahl.setFromCamera(zeiger, kamera);
    var treffer = strahl.intersectObjects(klickbar, false);
    if (treffer.length) waehle(treffer[0].object.userData.index);
  });
  document.getElementById("btn-prev").addEventListener("click", function(){ waehle(aktiv - 1); });
  document.getElementById("btn-next").addEventListener("click", function(){ waehle(aktiv + 1); });

  // ------------------------------------------------------------- Kamera ----
  var azimut = Math.PI/4, elevation = 0.62, rotiert = true;
  function stelle(){
    var x = radius*Math.cos(elevation)*Math.sin(azimut);
    var y = radius*Math.sin(elevation);
    var z = radius*Math.cos(elevation)*Math.cos(azimut);
    kamera.position.set(x, y, z); kamera.lookAt(0, 0, 0);
  }
  var zieht = false, gezogen = false, lx = 0, ly = 0;
  renderer.domElement.addEventListener("pointerdown", function(e){
    zieht = true; gezogen = false; lx = e.clientX; ly = e.clientY;
  });
  window.addEventListener("pointermove", function(e){
    if (!zieht) return;
    if (Math.abs(e.clientX-lx) + Math.abs(e.clientY-ly) > 3){ gezogen = true; rotiert = false; }
    azimut -= (e.clientX - lx) * 0.006;
    elevation = Math.max(0.08, Math.min(1.45, elevation + (e.clientY - ly) * 0.005));
    lx = e.clientX; ly = e.clientY;
  });
  window.addEventListener("pointerup", function(){ zieht = false; setTimeout(function(){ gezogen = false; }, 0); });

  function zoom(f){
    if (iso){ D = Math.max(11, Math.min(54, D * f)); groesse(); }
    else { radius = Math.max(32, Math.min(160, radius * f)); }
  }
  document.getElementById("btn-plus").addEventListener("click", function(){ zoom(0.85); });
  document.getElementById("btn-minus").addEventListener("click", function(){ zoom(1.18); });
  renderer.domElement.addEventListener("wheel", function(e){
    e.preventDefault(); zoom(e.deltaY > 0 ? 1.08 : 0.93);
  }, {passive:false});
  document.getElementById("btn-reset").addEventListener("click", function(){
    azimut = Math.PI/4; elevation = 0.62; D = 26; radius = 82; rotiert = true;
    iso = true; kamera = kameraIso;
    document.getElementById("btn-iso").setAttribute("aria-pressed", "true");
    document.getElementById("btn-iso").textContent = "Iso";
    waehle(0); groesse();
  });
  document.getElementById("btn-iso").addEventListener("click", function(){
    iso = !iso; kamera = iso ? kameraIso : kameraPersp;
    this.setAttribute("aria-pressed", String(iso));
    this.textContent = iso ? "Iso" : "Persp";
    groesse();
  });

  function groesse(){
    var w = buehne.clientWidth, h = buehne.clientHeight;
    aspekt = w / h;
    kameraIso.left = -D*aspekt; kameraIso.right = D*aspekt;
    kameraIso.top = D; kameraIso.bottom = -D; kameraIso.updateProjectionMatrix();
    kameraPersp.aspect = aspekt; kameraPersp.updateProjectionMatrix();
    renderer.setSize(w, h, false);
  }
  window.addEventListener("resize", groesse);

  groesse();
  waehle(0);
  (function schleife(){
    requestAnimationFrame(schleife);
    if (rotiert) azimut += 0.003;
    stelle();
    renderer.render(szene, kamera);
  })();
})();
"""

    def write(self, path: Path) -> None:
        """Schreibt das Dokument mit DOCTYPE in die Zieldatei."""
        path.write_text("<!DOCTYPE html>\n" + str(self.root), encoding="utf-8")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt 3d.html (MCP-Server-Monitor) und schreibt sie in die angegebene Datei."
    )
    parser.add_argument(
        "output",
        type=Path,
        help="Zieldatei (z. B. 3d.html)",
    )
    args = parser.parse_args(argv)

    doc = HTMLDocument()
    doc.write(args.output)
    print(f"Geschrieben: {args.output}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
