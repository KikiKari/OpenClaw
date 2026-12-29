#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "00d34567183a50c50bbd3fa0acfd29b52defc88ee065ab18757926fb6e0f99e3", "source_sha256": "32c553ff84db01353f38346d4062c20eca53266e73641dd91fab7299527d9d37", "target_language": "lua"}
-- eval-review.html — portiert nach lua
-- Quelle: html, Manager: eval-review.html
-- Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

local output_path = arg[1]
if not output_path or output_path == "" then
  io.stderr:write("Verwendung: lua eval-review.lua <Ausgabedatei> [Datendatei.json]\n")
  os.exit(1)
end

local function json_escape(value)
  return value:gsub('[%z\1-\31\\"]', function(char)
    local escapes = {
      ['\\'] = '\\\\',
      ['"'] = '\\"',
      ['\b'] = '\\b',
      ['\f'] = '\\f',
      ['\n'] = '\\n',
      ['\r'] = '\\r',
      ['\t'] = '\\t'
    }
    return escapes[char] or string.format("\\u%04x", char:byte())
  end)
end

local function json_encode(value)
  local kind = type(value)
  if kind == "nil" then
    return "null"
  elseif kind == "boolean" or kind == "number" then
    return tostring(value)
  elseif kind == "string" then
    return '"' .. json_escape(value) .. '"'
  elseif kind == "table" then
    local is_array = true
    local count = 0
    for key in pairs(value) do
      if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
        is_array = false
        break
      end
      count = count + 1
    end
    if is_array then
      for index = 1, count do
        if value[index] == nil then
          is_array = false
          break
        end
      end
    end
    local parts = {}
    if is_array then
      for index = 1, count do
        parts[#parts + 1] = json_encode(value[index])
      end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    for key, item in pairs(value) do
      parts[#parts + 1] = json_encode(tostring(key)) .. ":" .. json_encode(item)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  error("Nicht unterstützter JSON-Datentyp: " .. kind)
end

local data = {
  skill_name = "python-hardener",
  runs = {},
  previous_feedback = {},
  previous_outputs = {},
  benchmark = {
    skill_name = "python-hardener",
    iteration = 1,
    configurations = {}
  }
}

if arg[2] then
  local file, err = io.open(arg[2], "rb")
  if not file then
    io.stderr:write("Datendatei kann nicht geöffnet werden: " .. tostring(err) .. "\n")
    os.exit(1)
  end
  local source = file:read("*a")
  file:close()
  local ok, decoded = pcall(function()
    local chunk = load("return " .. source, "embedded-json", "t", {
      json = nil
    })
    if chunk then
      return chunk()
    end
    error("Die Datendatei muss als Lua-Tabelle vorliegen.")
  end)
  if ok and type(decoded) == "table" then
    data = decoded
  else
    io.stderr:write("Datendatei konnte nicht gelesen werden. Erwartet wird eine Lua-Tabelle.\n")
    os.exit(1)
  end
end

local function escape_html(value)
  return tostring(value or "")
    :gsub("&", "&amp;")
    :gsub("<", "&lt;")
    :gsub(">", "&gt;")
    :gsub('"', "&quot;")
    :gsub("'", "&#39;")
end

local function element(tag, attributes, children, raw)
  local parts = {"<", tag}
  for name, value in pairs(attributes or {}) do
    if value == true then
      parts[#parts + 1] = " " .. name
    elseif value ~= false and value ~= nil then
      parts[#parts + 1] = " " .. name .. '="' .. escape_html(value) .. '"'
    end
  end
  parts[#parts + 1] = ">"
  if raw then
    parts[#parts + 1] = children or ""
  elseif type(children) == "table" then
    for _, child in ipairs(children) do
      parts[#parts + 1] = child
    end
  elseif children then
    parts[#parts + 1] = escape_html(children)
  end
  parts[#parts + 1] = "</" .. tag .. ">"
  return table.concat(parts)
end

local function void_element(tag, attributes)
  local parts = {"<", tag}
  for name, value in pairs(attributes or {}) do
    if value == true then
      parts[#parts + 1] = " " .. name
    elseif value ~= false and value ~= nil then
      parts[#parts + 1] = " " .. name .. '="' .. escape_html(value) .. '"'
    end
  end
  parts[#parts + 1] = ">"
  return table.concat(parts)
end

local css = [=[
:root{--bg:#faf9f5;--surface:#fff;--border:#e8e6dc;--text:#141413;--muted:#b0aea5;--accent:#d97757;--green:#788c5d;--red:#c44;--radius:6px}
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:Lora,Georgia,serif;background:var(--bg);color:var(--text);height:100vh;display:flex;flex-direction:column}
button,textarea{font:inherit}
.header{background:#141413;color:var(--bg);padding:1rem 2rem;display:flex;justify-content:space-between;align-items:center;flex-shrink:0}
.header h1,.section-header,.view-tab,.nav-btn,.done-btn{font-family:Poppins,sans-serif}
.header h1{font-size:1.25rem}.instructions{font-size:.8rem;opacity:.7;margin-top:.25rem}.progress{text-align:right;opacity:.8}
.view-tabs{display:none;padding:0 2rem;border-bottom:1px solid var(--border)}
.view-tab{padding:.625rem 1.25rem;border:0;background:none;color:var(--muted);cursor:pointer;border-bottom:2px solid transparent}
.view-tab.active{color:var(--accent);border-bottom-color:var(--accent)}
.view-panel{display:none}.view-panel.active{display:flex;flex-direction:column;flex:1;overflow:hidden}
.main{flex:1;overflow-y:auto;padding:1.5rem 2rem;display:flex;flex-direction:column;gap:1.25rem}
.section{background:var(--surface);border:1px solid var(--border);border-radius:var(--radius);flex-shrink:0}
.section-header{padding:.75rem 1rem;font-size:.75rem;font-weight:500;text-transform:uppercase;letter-spacing:.05em;color:var(--muted);border-bottom:1px solid var(--border);background:var(--bg)}
.section-body{padding:1rem}.prompt-text{white-space:pre-wrap;font-size:.9375rem;line-height:1.6}
.config-badge{display:inline-block;margin-left:.75rem;padding:.2rem .625rem;border-radius:9999px;font-size:.6875rem;font-weight:600}
.config-primary{background:#e3f2fd;color:#1976d2}.config-baseline{background:#fff5d6;color:#f57f17}
.output-file{border:1px solid var(--border);border-radius:var(--radius);overflow:hidden}.output-file+.output-file{margin-top:1rem}
.output-file-header{padding:.5rem .75rem;font-size:.8rem;font-weight:600;color:var(--muted);background:var(--bg);border-bottom:1px solid var(--border);display:flex;justify-content:space-between}
.dl-btn{font-size:.7rem;color:var(--accent);text-decoration:none}.output-file-content{padding:.75rem;overflow-x:auto}
pre{font: .8125rem/1.5 monospace;white-space:pre-wrap;word-break:break-word}.output-file-content img{max-width:100%;height:auto}
.output-file-content iframe{width:100%;height:600px;border:0}.empty-state,.benchmark-empty{color:var(--muted);font-style:italic;text-align:center;padding:2rem}
.feedback-textarea{width:100%;min-height:100px;padding:.75rem;border:1px solid var(--border);border-radius:4px;font-size:.9375rem;resize:vertical}
.feedback-textarea:focus{outline:none;border-color:var(--accent)}.feedback-status{font-size:.75rem;color:var(--muted);margin-top:.5rem;min-height:1.1em}
.prev-feedback{margin-top:.75rem;padding:.625rem .75rem;background:var(--bg);border:1px solid var(--border);color:var(--muted);font-size:.8125rem}
.grades-toggle{cursor:pointer}.grades-content{display:none;padding:1rem}.grades-content.open{display:block}
.assertion-item{padding:.625rem 0;border-bottom:1px solid var(--border);font-size:.8125rem}
.assertion-status.pass{color:var(--green)}.assertion-status.fail{color:var(--red)}
.nav{display:flex;justify-content:space-between;align-items:center;padding:1rem 2rem;border-top:1px solid var(--border);background:var(--surface)}
.nav-btn,.done-btn{padding:.5rem 1.25rem;border:1px solid var(--border);border-radius:var(--radius);background:var(--surface);cursor:pointer}
.nav-btn:disabled{opacity:.4;cursor:not-allowed}.done-btn.ready{background:var(--accent);color:white;border:0}
.benchmark-view{padding:1.5rem 2rem;overflow-y:auto;flex:1}.benchmark-table{border-collapse:collapse;background:white;width:100%;margin-bottom:1.5rem;font-size:.8125rem}
.benchmark-table th,.benchmark-table td{padding:.625rem .75rem;text-align:left;border:1px solid var(--border)}
.benchmark-table th{background:#141413;color:var(--bg);font-family:Poppins,sans-serif}
.done-overlay{display:none;position:fixed;inset:0;background:#0008;z-index:100;justify-content:center;align-items:center}
.done-overlay.visible{display:flex}.done-card{background:white;border-radius:12px;padding:2rem 3rem;text-align:center;max-width:500px}
.done-card p{color:var(--muted);margin:1rem 0}.toast{position:fixed;bottom:5rem;left:50%;transform:translateX(-50%);background:#141413;color:white;padding:.625rem 1.25rem;opacity:0}
]=]

local script = [=[
const EMBEDDED_DATA = __DATA__;

let feedbackMap = {};
let currentIndex = 0;
let visitedRuns = new Set();

function byId(id){return document.getElementById(id);}
function escapeHtml(text){const el=document.createElement("div");el.textContent=String(text??"");return el.innerHTML;}
function downloadUri(file){
  if(file.data_uri)return file.data_uri;
  if(file.data_b64)return "data:application/octet-stream;base64,"+file.data_b64;
  if(file.type==="text")return "data:text/plain;charset=utf-8,"+encodeURIComponent(file.content||"");
  return "#";
}
function renderFile(file){
  const box=document.createElement("div");box.className="output-file";
  const header=document.createElement("div");header.className="output-file-header";
  const name=document.createElement("span");name.textContent=file.name||"Output";header.appendChild(name);
  const link=document.createElement("a");link.className="dl-btn";link.textContent="Download";link.download=file.name||"output";link.href=downloadUri(file);header.appendChild(link);
  box.appendChild(header);
  const content=document.createElement("div");content.className="output-file-content";
  if(file.type==="text"||file.type==="error"){const pre=document.createElement("pre");pre.textContent=file.content||"";content.appendChild(pre);}
  else if(file.type==="image"){const img=document.createElement("img");img.src=file.data_uri||"";img.alt=file.name||"";content.appendChild(img);}
  else if(file.type==="pdf"){const frame=document.createElement("iframe");frame.src=file.data_uri||"";content.appendChild(frame);}
  else{const a=document.createElement("a");a.className="dl-btn";a.href=downloadUri(file);a.download=file.name||"output";a.textContent="Download "+(file.name||"output");content.appendChild(a);}
  box.appendChild(content);return box;
}
function renderOutputs(run){
  const target=byId("outputs-body");target.replaceChildren();
  const outputs=run.outputs||[];
  if(!outputs.length){const empty=document.createElement("div");empty.className="empty-state";empty.textContent="No output files found";target.appendChild(empty);return;}
  outputs.forEach(file=>target.appendChild(renderFile(file)));
}
function renderGrades(run){
  const section=byId("grades-section"),content=byId("grades-content");
  if(!run.grading){section.style.display="none";return;}
  section.style.display="block";content.classList.remove("open");
  const grading=run.grading, assertions=(grading.assertions||[]);
  content.replaceChildren();
  const list=document.createElement("ul");list.className="assertion-list";
  assertions.forEach(item=>{
    const li=document.createElement("li");li.className="assertion-item";
    const status=document.createElement("strong");status.className="assertion-status "+(item.passed?"pass":"fail");status.textContent=item.passed?"✓":"✗";
    li.append(status,document.createTextNode(" "+(item.text||"")));
    if(item.evidence){const evidence=document.createElement("div");evidence.className="assertion-evidence";evidence.textContent=item.evidence;li.appendChild(evidence);}
    list.appendChild(li);
  });
  content.appendChild(list);
}
function showRun(index){
  const runs=EMBEDDED_DATA.runs||[];
  if(!runs.length){byId("progress").textContent="0 of 0";byId("prompt-text").textContent="No review runs available.";renderOutputs({});return;}
  currentIndex=index;const run=runs[index];
  byId("progress").textContent=(index+1)+" of "+runs.length;
  byId("prompt-text").textContent=run.prompt||"";
  const match=(run.id||"").match(/(with_skill|without_skill|new_skill|old_skill)/);
  const badge=byId("config-badge");
  if(match){badge.textContent=match[1].replace(/_/g," ");badge.className="config-badge "+(["without_skill","old_skill"].includes(match[1])?"config-baseline":"config-primary");badge.style.display="inline-block";}
  else badge.style.display="none";
  renderOutputs(run);renderGrades(run);
  const previous=(EMBEDDED_DATA.previous_feedback||{})[run.id];
  byId("prev-feedback").style.display=previous?"block":"none";
  byId("prev-feedback-text").textContent=previous||"";
  byId("feedback").value=feedbackMap[run.id]||"";
  byId("feedback-status").textContent="";
  byId("prev-btn").disabled=index===0;byId("next-btn").disabled=index===runs.length-1;
  visitedRuns.add(index);
  if(visitedRuns.size>=runs.length)byId("done-btn").classList.add("ready");
  document.querySelector(".main").scrollTop=0;
}
function saveCurrentFeedback(){
  const runs=EMBEDDED_DATA.runs||[];if(!runs.length)return;
  const run=runs[currentIndex],text=byId("feedback").value;
  if(text.trim())feedbackMap[run.id]=text;else delete feedbackMap[run.id];
  const reviews=Object.entries(feedbackMap).filter(([,value])=>value.trim()).map(([run_id,feedback])=>({run_id,feedback,timestamp:new Date().toISOString()}));
  fetch("/api/feedback",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({reviews,status:"in_progress"})})
    .then(()=>byId("feedback-status").textContent="Saved")
    .catch(()=>byId("feedback-status").textContent="Will download on submit");
}
function navigate(delta){const next=currentIndex+delta;if(next>=0&&next<(EMBEDDED_DATA.runs||[]).length){saveCurrentFeedback();showRun(next);}}
function showDoneDialog(){
  const runs=EMBEDDED_DATA.runs||[];
  if(runs.length){const run=runs[currentIndex],text=byId("feedback").value;if(text.trim())feedbackMap[run.id]=text;else delete feedbackMap[run.id];}
  const timestamp=new Date().toISOString();
  const reviews=runs.map(run=>({run_id:run.id,feedback:feedbackMap[run.id]||"",timestamp}));
  const payload=JSON.stringify({reviews,status:"complete"},null,2);
  fetch("/api/feedback",{method:"POST",headers:{"Content-Type":"application/json"},body:payload})
    .catch(()=>{const a=document.createElement("a");a.href=URL.createObjectURL(new Blob([payload],{type:"application/json"}));a.download="feedback.json";a.click();URL.revokeObjectURL(a.href);})
    .finally(()=>byId("done-overlay").classList.add("visible"));
}
function closeDoneDialog(){saveCurrentFeedback();byId("done-overlay").classList.remove("visible");}
function switchView(view){
  document.querySelectorAll(".view-tab").forEach(tab=>tab.classList.remove("active"));
  document.querySelectorAll(".view-panel").forEach(panel=>panel.classList.remove("active"));
  document.querySelector('[data-view="'+view+'"]').classList.add("active");
  byId("panel-"+view).classList.add("active");
}
function renderBenchmark(){
  const benchmark=EMBEDDED_DATA.benchmark;
  if(!benchmark)return;
  byId("view-tabs").style.display="flex";
  const panel=byId("benchmark-content");
  const empty=document.createElement("div");empty.className="benchmark-empty";
  empty.textContent="No benchmark data available. Run a benchmark to see quantitative results here.";
  panel.replaceChildren(empty);
}
document.addEventListener("keydown",event=>{
  if(event.target.tagName==="TEXTAREA")return;
  if(["ArrowLeft","ArrowUp"].includes(event.key)){event.preventDefault();navigate(-1);}
  if(["ArrowRight","ArrowDown"].includes(event.key)){event.preventDefault();navigate(1);}
});
byId("feedback").addEventListener("input",()=>{
  byId("feedback-status").textContent="";
  clearTimeout(window.feedbackSaveTimeout);
  window.feedbackSaveTimeout=setTimeout(saveCurrentFeedback,800);
});
byId("prev-btn").addEventListener("click",()=>navigate(-1));
byId("next-btn").addEventListener("click",()=>navigate(1));
byId("done-btn").addEventListener("click",showDoneDialog);
byId("done-ok").addEventListener("click",closeDoneDialog);
byId("grades-toggle").addEventListener("click",()=>byId("grades-content").classList.toggle("open"));
document.querySelectorAll(".view-tab").forEach(tab=>tab.addEventListener("click",()=>switchView(tab.dataset.view)));
byId("skill-name").textContent=EMBEDDED_DATA.skill_name||"";
showRun(0);
renderBenchmark();
]=]

script = script:gsub("__DATA__", json_encode(data))

local style_element = element("style", {}, css, true)
local head = element("head", {}, {
  void_element("meta", {charset = "UTF-8"}),
  void_element("meta", {name = "viewport", content = "width=device-width, initial-scale=1.0"}),
  element("title", {}, "Eval Review"),
  void_element("link", {rel = "preconnect", href = "https://fonts.googleapis.com"}),
  void_element("link", {rel = "preconnect", href = "https://fonts.gstatic.com", crossorigin = true}),
  void_element("link", {
    href = "https://fonts.googleapis.com/css2?family=Poppins:wght@500;600&family=Lora:wght@400;500&display=swap",
    rel = "stylesheet"
  }),
  void_element("script", {
    src = "https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js",
    integrity = "sha384-EnyY0/GSHQGSxSgMwaIPzSESbqoOLSexfnSMN2AP+39Ckmn92stwABZynq1JyzdT",
    crossorigin = "anonymous"
  }),
  style_element
})

local header = element("div", {class = "header"}, {
  element("div", {}, {
    element("h1", {}, {"Eval Review: ", element("span", {id = "skill-name"}, "")}),
    element("div", {class = "instructions"}, "Review each output and leave feedback below. Navigate with arrow keys or buttons. When done, copy feedback and paste into Claude Code.")
  }),
  element("div", {class = "progress", id = "progress"}, "")
})

local tabs = element("div", {class = "view-tabs", id = "view-tabs"}, {
  element("button", {class = "view-tab active", ["data-view"] = "outputs"}, "Outputs"),
  element("button", {class = "view-tab", ["data-view"] = "benchmark"}, "Benchmark")
})

local prompt_section = element("div", {class = "section"}, {
  element("div", {class = "section-header"}, {
    "Prompt ",
    element("span", {class = "config-badge", id = "config-badge", style = "display:none;"}, "")
  }),
  element("div", {class = "section-body"}, element("div", {class = "prompt-text", id = "prompt-text"}, ""))
})

local outputs_section = element("div", {class = "section"}, {
  element("div", {class = "section-header"}, "Output"),
  element("div", {class = "section-body", id = "outputs-body"}, element("div", {class = "empty-state"}, "No output files found"))
})

local prev_section = element("div", {class = "section", id = "prev-outputs-section", style = "display:none;"}, {
  element("div", {class = "section-header"}, "Previous Output"),
  element("div", {class = "grades-content", id = "prev-outputs-content"}, "")
})

local grades_section = element("div", {class = "section", id = "grades-section", style = "display:none;"}, {
  element("div", {class = "section-header"}, element("div", {class = "grades-toggle", id = "grades-toggle"}, {
    element("span", {class = "arrow", id = "grades-arrow"}, "▶"),
    " Formal Grades"
  })),
  element("div", {class = "grades-content", id = "grades-content"}, "")
})

local feedback_section = element("div", {class = "section"}, {
  element("div", {class = "section-header"}, "Your Feedback"),
  element("div", {class = "section-body"}, {
    element("textarea", {
      class = "feedback-textarea",
      id = "feedback",
      placeholder = "What do you think of this output? Any issues, suggestions, or things that look great?"
    }, ""),
    element("div", {class = "feedback-status", id = "feedback-status"}, ""),
    element("div", {class = "prev-feedback", id = "prev-feedback", style = "display:none;"}, {
      element("div", {class = "prev-feedback-label"}, "Previous feedback"),
      element("div", {id = "prev-feedback-text"}, "")
    })
  })
})

local navigation = element("div", {class = "nav", id = "outputs-nav"}, {
  element("button", {class = "nav-btn", id = "prev-btn"}, "← Previous"),
  element("button", {class = "done-btn", id = "done-btn"}, "Submit All Reviews"),
  element("button", {class = "nav-btn", id = "next-btn"}, "Next →")
})

local outputs_panel = element("div", {class = "view-panel active", id = "panel-outputs"}, {
  element("div", {class = "main"}, {
    prompt_section,
    outputs_section,
    prev_section,
    grades_section,
    feedback_section
  }),
  navigation
})

local benchmark_panel = element("div", {class = "view-panel", id = "panel-benchmark"}, {
  element("div", {class = "benchmark-view", id = "benchmark-content"}, {
    element("div", {class = "benchmark-empty"}, "No benchmark data available. Run a benchmark to see quantitative results here.")
  })
})

local app = element("div", {id = "app", style = "height:100vh; display:flex; flex-direction:column;"}, {
  header,
  tabs,
  outputs_panel,
  benchmark_panel
})

local overlay = element("div", {class = "done-overlay", id = "done-overlay"}, {
  element("div", {class = "done-card"}, {
    element("h2", {}, "Review Complete"),
    element("p", {}, "Your feedback has been saved. Go back to your Claude Code session and tell Claude you're done reviewing."),
    element("div", {class = "btn-row"}, element("button", {id = "done-ok"}, "OK"))
  })
})

local body = element("body", {}, {
  app,
  overlay,
  element("div", {class = "toast", id = "toast"}, ""),
  element("script", {}, script, true)
})

local document = "<!DOCTYPE html>\n" ..
  element("html", {lang = "en"}, {head, body})

local file, err = io.open(output_path, "wb")
if not file then
  io.stderr:write("Ausgabedatei kann nicht geschrieben werden: " .. tostring(err) .. "\n")
  os.exit(1)
end

file:write(document)
file:close()
