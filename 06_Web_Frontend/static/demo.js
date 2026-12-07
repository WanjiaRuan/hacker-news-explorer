"use strict";
const $ = id => document.getElementById(id);
const esc = value => String(value ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const fmt = n => Number(n).toLocaleString("en-US");
const slides = ["A","B","C","D","E"];
const names = ["Acquisition","Database","Workload","Physical design","Query processing"];
const loaded = new Set();
let current, diagram, selectedTable = "COMMENTS", bench, trend, part = "lookup", trendVersion = 0, searchVersion = 0, term = new URLSearchParams(location.search).get("q")?.trim().slice(0,160) || "Claude Code";
$("term").value=term;
async function request(name, options) {
  const r = await fetch("/api/"+name, options);
  const data = await r.json();
  if (!r.ok) throw Error(data.error || "Request failed.");
  return data;
}
function scale() {
  const s = Math.min(innerWidth/1920, innerHeight/1080);
  $("stage").style.transform = "translate("+((innerWidth-1920*s)/2)+"px,"+((innerHeight-1080*s)/2)+"px) scale("+s+")";
}
function move(delta) {
  const next = slides[slides.indexOf(current)+delta];
  if (next) location.hash=next;
  else if (delta===1) location.href="/#home";
}
function route() {
  current = slides.includes(location.hash.slice(1).toUpperCase()) ? location.hash.slice(1).toUpperCase() : "A";
  for (const id of slides) {
    $(id).classList.toggle("active",id===current);
    $(id).inert = id!==current;
    const a=$("pages").querySelector('[href="#'+id+'"]');
    if (id===current) a.setAttribute("aria-current","step"); else a.removeAttribute("aria-current");
  }
  $("prev").disabled=current==="A";
  $("next").textContent=current==="E"?"Finish →":"Next →";
  document.title=current+" · "+names[slides.indexOf(current)]+" | HN Demo";
  if (["B","C","E"].includes(current) && !loaded.has(current)) loadSlide(current);
}
async function loadSlide(id) {
  loaded.add(id);
  const box = $(id==="B"?"table-purpose":id==="C"?"stats":"day-note");
  box.textContent="Loading from MySQL…";
  try {
    if (id==="B") {diagram=await request("demo-diagram");drawMap();}
    if (id==="C") await searchTerm($("term").value.trim());
    if (id==="E") await runDay();
  } catch(e) {loaded.delete(id);box.innerHTML=esc(e.message)+' <button type="button" class="retry">Retry</button>';box.querySelector("button").onclick=()=>loadSlide(id);}
}
async function searchTerm(value) {
  const version=++searchVersion;
  $("stats").textContent="Searching…";
  $("topic-link").hidden=true;
  try {
    const data=await request("demo-summary?"+new URLSearchParams({q:value}));
    if(version!==searchVersion)return;
    term=value;part="lookup";loaded.delete("E");
    const total=kind=>data.trend.reduce((sum,row)=>sum+(row.kind===kind?Number(row.n):0),0);
    const titles=total("title"), comments=total("comment"), leader=data.leader;
    const kpi=(n,label)=>'<div class="kpi"><b>'+fmt(n)+'</b><span>'+label+'</span></div>';
    $("stats").innerHTML='<h2 class="result-term">Mentions of “'+esc(term)+'”</h2><div class="kpis">'+kpi(titles,"Story titles")+kpi(comments,"Comments")+'</div>'+
      (leader?'<div class="share"><strong>'+fmt(100*leader.share)+'%</strong><div>of matching comments in the busiest thread<b>'+esc(leader.title||"Untitled story")+'</b><small>'+fmt(leader.matched_comments)+' of '+fmt(comments)+' comments</small></div></div>':'<div class="empty">'+(titles?'No matching comments.':'No matches in these seven days.')+'</div>');
    const link=$("topic-link");
    link.href="/#topic?"+new URLSearchParams({q:term,days:7,end:"2026-11-19"});
    link.textContent="Explore these results ↗";link.hidden=false;
    if(current==="E")loadSlide("E");
  } catch(e){if(version===searchVersion)$("stats").textContent=e.message;}
}
$("term-form").onsubmit=e=>{e.preventDefault();const v=$("term").value.trim();if(v)searchTerm(v);else $("term").focus();};
$("pages").innerHTML=slides.map((id,i)=>'<a href="#'+id+'">'+id+' · '+names[i]+'</a>').join("");
$("prev").onclick=()=>move(-1);$("next").onclick=()=>move(1);
addEventListener("resize",scale);addEventListener("hashchange",route);
addEventListener("keydown",e=>{
  if(e.altKey||e.ctrlKey||e.metaKey||$("detail").open||e.target.closest("select,input,textarea,pre"))return;
  if(["ArrowRight","ArrowLeft"].includes(e.key)){e.preventDefault();move(e.key==="ArrowRight"?1:-1);}
});
let touch;
addEventListener("touchstart",e=>{touch=e.touches.length===1&&!e.target.closest("button,select,pre,dialog,a")?[e.touches[0].clientX,e.touches[0].clientY]:null;},{passive:true});
addEventListener("touchend",e=>{if(!touch)return;const dx=e.changedTouches[0].clientX-touch[0],dy=e.changedTouches[0].clientY-touch[1];touch=null;if(Math.abs(dx)>50&&Math.abs(dx)>Math.abs(dy)*1.5)move(dx<0?1:-1);},{passive:true});

$("pipeline").onclick=async()=>{
  const button=$("pipeline"), cards=[...$("flow").children];
  button.disabled=true;
  cards.forEach(card=>{card.classList.remove("on");card.querySelector(".payload").textContent="Waiting…";});
  button.textContent="Running…";$("pipeline-status").textContent="";
  try {
    const d=await request("demo-pipeline",{method:"POST",headers:{"X-Explorer":"demo"}});
    const r=d.raw,s=d.staged;
    const payloads=[
      '<small>objectID / story_id</small>'+esc(r.objectID)+' / '+esc(r.story_id)+'<small>created_at_i</small>'+esc(r.created_at_i)+'<small>comment_text</small>'+esc(r.comment_text.slice(0,48))+'…',
      '<small>created_at · UTC</small>'+esc(s.created_at.replace("T"," "))+'<small>body</small>'+esc(s.body.slice(0,70))+'…',
      '<small>normalized_text</small><mark>'+esc(s.normalized_text)+'</mark><small>occurrence_count</small>'+fmt(s.occurrence_count),
      '<small>Temporary row · SELECT</small>#'+s.comment_id+'<small>Published row</small>'+(d.verified?'Matched · '+esc(d.stored.title):'Sample differs or is unavailable')
    ];
    for(let i=0;i<cards.length;i++){
      cards[i].classList.add("on");cards[i].querySelector(".payload").innerHTML=payloads[i];
      if(i!==cards.length-1&&!matchMedia("(prefers-reduced-motion: reduce)").matches)await new Promise(r=>setTimeout(r,600));
    }

  } catch(e){$("pipeline-status").textContent=e.message;}
  finally{button.disabled=false;button.textContent="Replay pipeline ↻";}
};

const positions={STORIES:[2,9],COMMENTS:[2,66],STORY_TERMS:[36,9],COMMENT_TERMS:[36,66],TERMS:[70,38]};
const edges=[
  ["STORIES","STORY_TERMS","M30 21 H36"],["COMMENTS","COMMENT_TERMS","M30 78 H36"],
  ["STORY_TERMS","TERMS","M64 21 H67 V46 H70"],["COMMENT_TERMS","TERMS","M64 78 H67 V55 H70"],
  ["STORIES","COMMENTS","M16 33 V66"],["COMMENTS","COMMENTS","M8 90 V95 H22 V90"]
];
function drawMap() {
  $("map").innerHTML='<svg aria-hidden="true" viewBox="0 0 100 100" preserveAspectRatio="none">'+edges.map(([a,b,d])=>'<path data-edge="'+a+':'+b+'" vector-effect="non-scaling-stroke" d="'+d+'"/>').join("")+'</svg>'+
    diagram.tables.map(t=>'<button class="entity" data-table="'+t.name+'" style="left:'+positions[t.name][0]+'%;top:'+positions[t.name][1]+'%"><b>'+t.name+'</b><small>'+fmt(t.rows)+' rows</small></button>').join("");
  for(const b of $("map").querySelectorAll("button")){
    const table=b.dataset.table;
    b.onmouseenter=b.onfocus=()=>highlight(table);

    b.onclick=()=>selectTable(table);
  }
  selectTable(selectedTable);
}
function highlight(name) {
  const path=new Set([name]);
  $("map").querySelectorAll("path").forEach(el=>{
    const [a,b]=el.dataset.edge.split(":");
    const active=[a,b].includes(name);
    if(active){path.add(a);path.add(b);}
    el.classList.toggle("hot",active);
  });
  for(const el of $("map").querySelectorAll("button")) el.classList.toggle("hot",path.has(el.dataset.table));
  const t=diagram.tables.find(t=>t.name===name);
  $("table-purpose").textContent=t.purpose;
  $("columns").innerHTML=t.columns.map(c=>'<button data-field="'+esc(c.field)+'">'+esc(c.field)+'</button>').join("");
  $("column-help").textContent= "";
  for(const b of $("columns").querySelectorAll("button")) b.onmouseenter=b.onfocus=b.onclick=()=>{
    $("column-help").textContent=fieldNotes[name+"."+b.dataset.field];
  };
}
function selectTable(name) {
  selectedTable=name;highlight(name);
  const t=diagram.tables.find(x=>x.name===name), sample=diagram.samples[name];
  $("sample-name").textContent=name;
  for(const el of $("map").querySelectorAll("button"))el.setAttribute("aria-pressed",el.dataset.table===name);
  $("record").innerHTML=t.columns.map(c=>{
    const description=fieldNotes[name+"."+c.field] || c.field;
    return '<button class="record-line" data-help="'+esc(description)+'"><code>'+esc(c.field)+(c.field_key==="PRI"?' · PK':'')+(c.target?' · FK':'')+'</code><span>'+esc(sample?sample[c.field]??"NULL":"—")+'</span></button>';
  }).join("");
  $("field-note").textContent=sample?"":"Sample is outside the current snapshot.";
  for(const b of $("record").querySelectorAll("button"))b.onfocus=b.onmouseenter=b.onclick=()=>{$("field-note").textContent=b.dataset.help;};
}

const cases={
  date:["COMMENTS · date & text","How many comments mentioned “from scratch” on Nov 18?","Comments containing the phrase",["Full table","Date","Context + date"]],
  story:["STORIES · open a post","Open Claude OAuth Failures","Story #50480936",["Without story ID index","With story ID index"]],
  replies:["COMMENTS · open replies","Load the replies to Claude OAuth Failures","Comments on story #50480936",["Without story index","With story index"]],
  term:["TERMS · resolve a phrase","Find the ID for “claude code”","Exact phrase in the dictionary",["Without text index","With text index"]],
  titles:["STORY_TERMS · title matches","Which titles mention “claude code”?","Indexed story titles",["Without term index","With term index"]],
  comments:["COMMENT_TERMS · comment matches","Which comments mention “claude code”?","Indexed comments",["Without term index","With term index"]]
};
$("case-select").innerHTML=Object.entries(cases).map(([id,c])=>'<option value="'+id+'">'+esc(c[0])+'</option>').join("");
function drawBench(){
  const id=$("case-select").value, [,question,unit,labels]=cases[id], results=bench?.[id];
  const max=Math.max(1,...(results||[]).map(r=>(r.candidates||0)*(r.loops||0)));
  const rows=labels.map((label,i)=>{
    const r=results?.[i],read=r?.candidates!=null?r.candidates*r.loops:null;
    const meter=read===null?'':'<span class="read-meter"><i style="width:'+100*read/max+'%"></i></span>';
    return '<tr><td>'+esc(label)+'</td><td class="num">'+(read===null?'—':((/rows=[\d.]+e[+-]?\d+ loops=/i.test(r.access)?'≈ ':'')+fmt(read)))+meter+'</td><td class="num">'+(r?fmt(r.matches):'—')+'</td><td class="num">'+(r?fmt(r.ms)+' ms':'—')+'</td><td>'+(r?'<button data-plan="'+i+'">Plan ↗</button>':'')+'</td></tr>';
  }).join("");
  const searchPath = ["term","titles","comments"].includes(id) ?
    '<div class="term-path" aria-label="Claude Code search path"><div><strong>TERMS</strong><small>normalized_text → term_id</small></div>'+
    '<span aria-hidden="true">→</span><div><p><strong>STORY_TERMS</strong> (term_id) → <strong>STORIES</strong> (story_id)</p>'+
    '<p><strong>COMMENT_TERMS</strong> (term_id) → <strong>COMMENTS</strong> (comment_id)</p></div></div>' : "";
  $("experiments").innerHTML='<div class="experiment-title"><span>'+esc(id==="date"?"COMMENTS":cases[id][0].split(" · ")[0])+'</span><h2>'+esc(question)+'</h2></div>'+searchPath+'<table><thead><tr><th>Index design</th><th class="num">Rows read</th><th class="num">Matches</th><th class="num">Time</th><th></th></tr></thead><tbody>'+rows+'</tbody></table>';
}
$("case-select").onchange=drawBench;
$("run-all").onclick=async()=>{
  const b=$("run-all");b.disabled=true;b.textContent="Running…";$("bench-status").textContent="";
  try{bench=await request("demo-benchmark");drawBench();}
  catch(e){$("bench-status").textContent=e.message;}
  finally{b.disabled=false;b.textContent="Run all →";}
};
function openDetail(title,text){
  $("plan-summary").hidden=true;
  $("plan-source").hidden=true;
  $("detail-body").hidden=false;
  $("detail-title").textContent=title;$("detail-body").textContent=text;$("detail").showModal();
}
$("experiments").onclick=e=>{
  const b=e.target.closest("[data-plan]");if(!b)return;
  const id=$("case-select").value,i=Number(b.dataset.plan),r=bench[id][i];
  openDetail(cases[id][3][i],r.sql+";\n\n"+r.plan);
};
$("day").innerHTML=Array.from({length:7},(_,i)=>'<option>2026-11-'+(12+i)+'</option>').join("");$("day").value="2026-11-18";
const stepTitles = {lookup:"Term lookup", titles:"Matching titles", comments:"Matching comments", group:"Daily counts"};
let pageIndex=0;
const pageSize=4;
function showRows(rows){
  const box=$("bars");
  if(!rows.length){
    box.textContent=part==="lookup"?"No indexed term. Titles and Comments use text search.":"0 rows";
    return;
  }
  if(part==="lookup"){
    box.innerHTML='<div class="resolved"><span>'+esc(rows[0].normalized_text)+'</span><strong>'+esc(rows[0].term_id)+'</strong><code>term_id</code></div>';
    return;
  }
  const cols=Object.keys(rows[0]), start=pageIndex*pageSize;
  const field=v=>esc(String(v??"NULL").replace(/^(\d{4}-\d{2}-\d{2})T/,"$1 "));
  box.innerHTML='<strong class="result-total">'+fmt(rows.length)+' rows</strong><table class="step-rows"><thead><tr>'+cols.map(c=>'<th>'+esc(c)+'</th>').join("")+'</tr></thead><tbody>'+
    rows.slice(start,start+pageSize).map(r=>'<tr>'+cols.map(c=>'<td>'+field(r[c])+'</td>').join("")+'</tr>').join("")+'</tbody></table>'+
    (rows.length>pageSize?'<div class="page-rows"><button data-offset="-1" aria-label="Previous rows" '+(start===0?'disabled':'')+'>←</button> '+(start+1)+'–'+Math.min(start+pageSize,rows.length)+' / '+fmt(rows.length)+' <button data-offset="1" aria-label="Next rows" '+(start+pageSize>=rows.length?'disabled':'')+'>→</button></div>':'');
}
$("bars").onclick=e=>{
  const b=e.target.closest("[data-offset]");
  if(b && trend?.rows){pageIndex+=Number(b.dataset.offset);showRows(trend.rows);}
};
async function runDay(execute=false){
  const version=++trendVersion;
  trend=null;pageIndex=0;
  $("trend-term").textContent=term;$("result-heading").textContent=stepTitles[part];
  $("bars").textContent=execute?"Running…":"—";
  $("day-note").textContent="";$("step-run").disabled=true;
  $("explain").disabled=true;$("full-sql").disabled=true;
  $("cte").hidden=part!=="group";
  if(!execute)$("code").textContent="";
  document.querySelectorAll("[data-part]").forEach(b=>b.setAttribute("aria-pressed",b.dataset.part===part));
  try{
    const d=await request("demo-step?"+new URLSearchParams({day:$("day").value,q:term,step:part,run:execute?"1":"0"}));
    if(version!==trendVersion)return;
    trend=d;$("code").textContent=d.visible+";";$("full-sql").disabled=false;
    if(execute){showRows(d.rows);$("explain").disabled=false;}
  }catch(e){if(version===trendVersion){$("bars").textContent="";$("day-note").textContent=e.message;}}
  finally{if(version===trendVersion)$("step-run").disabled=false;}
}
$("step-run").onclick=()=>runDay(true);
$("day").onchange=()=>runDay();
document.querySelector(".tabrow").onclick=e=>{const b=e.target.closest("[data-part]");if(b){part=b.dataset.part;runDay();}};
$("full-sql").onclick=$("cte").onclick=()=>{if(trend)openDetail("Full SQL",trend.sql+";");};
// Show index counts only for an observed term-first nested loop with a primary-key probe.
function termAccess(plan, key) {
  for (const branch of plan.split(/-> Nested loop inner join\b/i).slice(1)) {
    const index = branch.match(/-> Covering index lookup on l_q using term_id[^\n]*\(actual time=[^)]* rows=(\d+) loops=1\)/i);
    const primary = branch.split("\n").find(line =>
      line.includes("Single-row index lookup on d using PRIMARY (" + key + " = l_q." + key + ")"));
    const probes = primary?.match(/\(actual time=[^)]* loops=(\d+)\)/);
    if (index && probes && branch.indexOf(index[0]) < branch.indexOf(primary)) {
      return {links:Number(index[1]), probes:Number(probes[1])};
    }
  }
  return null;
}
function planNode(action, detail) {
  return '<div class="plan-node"><strong>'+esc(action)+'</strong><span>'+esc(detail)+'</span></div>';
}
function showExecutionPlan() {
  if (!trend?.plan) return;
  const {rows, plan} = trend;
  let flow;
  if (part === "lookup") {
    const result = rows.length ? "term_id = " + rows[0].term_id : "No indexed term";
    flow = planNode("Search TERMS", term) + planNode("Return dictionary entry", result);
  } else {
    const grouped = part === "group";
    const kinds = grouped ? ["title", "comment"] : [part === "titles" ? "title" : "comment"];
    let total = 0;
    const paths = kinds.map(kind => {
      const isTitle = kind === "title";
      const key = isTitle ? "story_id" : "comment_id";
      const access = termAccess(plan, key);
      const matches = grouped ? Number(rows.find(row => row.kind === kind)?.n ?? 0) : rows.length;
      total += matches;
      const steps = [];
      if (access) {
        steps.push(planNode(isTitle ? "STORY_TERMS" : "COMMENT_TERMS", "term_id → "+fmt(access.links)+" links"));
        steps.push(planNode(isTitle ? "Join STORIES" : "Join COMMENTS", "by "+key));
      }
      steps.push(planNode(access ? "Filter by UTC day" : "Filter by day · exclude context-only", fmt(matches)+(isTitle ? " matching titles" : " matching comments")));
      return '<div class="plan-path">'+steps.join("")+'</div>';
    }).join("");
    flow = '<div class="plan-input">'+esc(term)+' · '+esc($("day").value)+' UTC</div>';
    if (grouped) flow += '<div class="plan-fork" aria-hidden="true"></div>';
    flow += '<div class="plan-paths">'+paths+'</div>';
    if (grouped) {
      flow += '<div class="plan-merge" aria-hidden="true"></div>'+
        planNode("UNION ALL", fmt(total)+" rows") + planNode("GROUP BY day, kind", fmt(rows.length)+" groups");
    }
  }
  $("detail-title").textContent = stepTitles[part];
  $("plan-summary").innerHTML = '<div class="plan-flow">'+flow+'</div>';
  $("detail-body").hidden = true;
  $("plan-summary").hidden = false;
  $("raw-plan").textContent = plan;
  $("plan-source").open = false;
  $("plan-source").hidden = false;
  $("detail").showModal();
}
$("explain").onclick=showExecutionPlan;

const fieldNotes = {
  "STORIES.story_id": "Hacker News item ID for this story.",
  "STORIES.title": "Story title as collected and cleaned for reading.",
  "STORIES.author": "Username that submitted the story, when available.",
  "STORIES.created_at": "UTC time when the story was submitted.",
  "STORIES.score": "Story score reported by the source at collection time.",
  "STORIES.reported_comment_count": "Reply count reported by the source at collection time.",
  "STORIES.url": "Link submitted with the story, when present.",
  "STORIES.availability": "Whether the record came from the search index or from a context lookup with a visible or unavailable title.",
  "STORIES.context_only": "Whether the story was added to supply thread context.",
  "COMMENTS.comment_id": "Hacker News item ID for this comment.",
  "COMMENTS.story_id": "Story that owns this discussion.",
  "COMMENTS.parent_comment_id": "Parent comment linked in MySQL, when one was resolved.",
  "COMMENTS.source_parent_id": "Original parent item ID. A top-level comment points to the story itself.",
  "COMMENTS.body": "Comment text after HTML cleanup.",
  "COMMENTS.author": "Username that posted the comment, when available.",
  "COMMENTS.created_at": "UTC time when the comment was posted.",
  "COMMENTS.availability": "Whether this is an indexed comment or a context comment marked visible or hidden.",
  "COMMENTS.context_only": "Whether the comment was added to connect the thread. Context-only comments are excluded from mention counts.",
  "STORY_TERMS.story_id": "Story whose title contains this term.",
  "COMMENT_TERMS.comment_id": "Comment whose body contains this term.",
  "STORY_TERMS.term_id": "Link to the matching vocabulary entry in TERMS.",
  "COMMENT_TERMS.term_id": "Link to the matching vocabulary entry in TERMS.",
  "STORY_TERMS.occurrence_count": "Number of times the term occurs in this title or this comment.",
  "COMMENT_TERMS.occurrence_count": "Number of times the term occurs in this title or this comment.",
  "TERMS.term_id": "Internal ID for the word or phrase in this snapshot.",
  "TERMS.normalized_text": "Text used for matching, such as claude code.",
  "TERMS.term_type": "A single token or an indexed multiword phrase.",
  "TERMS.displayable": "Whether the term is eligible for topic and related-term displays."
};
scale();drawBench();route();
