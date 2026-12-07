"use strict";
const main = document.querySelector("#main");
const notice = document.querySelector("#notice");
let generation = 0;
const fmt = n => Number(n).toLocaleString("en-US");
const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
function route() {
  const [view, query] = location.hash.slice(1).split("?");
  return {view:view || "home", p:Object.fromEntries(new URLSearchParams(query))};
}
function href(view, params = {}) {
  const clean = Object.entries(params).filter(([,v]) => v !== "" && v != null);
  return "#" + view + (clean.length ? "?" + new URLSearchParams(clean) : "");
}
function link(view, params, label, cls="") {
  return '<a class="'+cls+'" href="'+esc(href(view,params))+'">'+esc(label)+'</a>';
}
async function api(name, params = {}, options = {}) {
  const search = new URLSearchParams(params).toString();
  const r = await fetch("/api/"+name+(search ? "?"+search : ""),options);
  if (!r.headers.get("Content-Type")?.includes("application/json")) throw Error("Local server returned HTTP "+r.status+". Reload the page and try again.");
  const data = await r.json();
  if (!r.ok) throw Error(data.error || "Request failed");
  return data;
}
function search(p) {
  return '<form class="search" id="search"><label for="q">Search:</label><input type="search" id="q" name="q" maxlength="160" required placeholder="Search titles and comments" value="'+esc(p.q)+'"><button>Search</button></form>';
}
function tabs(view,p,key,choices,selected,clear={}) {
  return '<span class="tabs">'+choices.map(([val,label])=>val===selected?'<b>'+esc(label)+'</b>':link(view,{...p,...clear,[key]:val},label)).join('<span>|</span>')+'</span>';
}
function rankLine(i, title, sub) {
  return '<li><span class="rank">'+(i+1)+'.</span><div><div class="rowtitle">'+title+'</div><div class="meta">'+sub+'</div></div></li>';
}
function highlights(text,terms) {
  const valid=[...new Set(terms.filter(Boolean))].sort((a,b)=>b.length-a.length);
  if(!valid.length)return esc(text);
  const escapePattern=s=>s.replace(/[.*+?^${}()|[\]\\]/g,"\\$&");
  return String(text || "").split(new RegExp("("+valid.map(escapePattern).join("|")+")","gi"))
    .map((s,i)=>i%2?"<mark>"+esc(s)+"</mark>":esc(s)).join("");
}
const windows=[["7","7 days"],["30","30 days"]];
const sources=[["overall","overall"],["title","titles"],["comment","comments"]];
function addDays(day,offset) {
  const date=new Date(day.slice(0,10)+"T00:00:00Z");
  date.setUTCDate(date.getUTCDate()+offset);
  return date.toISOString().slice(0,10);
}
function scopeNav(p) {
  return '<div class="toolbar">'+tabs("topic",p,"source",sources,p.source||"overall",{day:""})+tabs("topic",p,"days",windows,p.days||"7",{day:""})+'</div>';
}
async function home(p,meta) {
  const mode=p.mode||"rising", days=p.days||"7";
  const rows=await api("heat",{mode,days});
  const rising=mode==="rising", metric=r=>rising?r.gain:r.total;
  const peak=Math.max(1,...rows.map(metric));
  const termLink=(r,label)=>link("topic",{q:r.term,days},label);
  // Place the strongest terms near the center of a four-line typographic cloud.
  const cloudOrder=[[19,12,6,9,16,22],[18,7,1,3,10,20],[15,5,0,2,11,21],[23,14,8,4,13,17]];
  const cloud=cloudOrder.map(line=>{
    const links=line.filter(i=>i<rows.length).map(i=>{
      const r=rows[i], weight=Math.max(0,metric(r)/peak);
      const tier=i===0?"lead":i<5?"major":i<12?"middle":"minor";
      return '<a class="cloud-term '+tier+'" style="--weight:'+weight.toFixed(3)+'" title="'+esc(r.term+" · "+fmt(r.total)+" mentions")+'" href="'+esc(href("topic",{q:r.term,days}))+'">'+esc(r.term)+'</a>';
    });
    return '<div class="cloud-line">'+links.join(" ")+'</div>';
  }).join("");
  const top=rows.map((r,i)=>{
    const measure=rising?"+"+fmt(Math.round(r.gain*10)/10)+" above daily average":fmt(r.total)+" mentions";
    const detail=rising?fmt(r.latest)+" on the last day":"active on "+r.active_days+" of "+days+" days";
    return '<li class="heat-row"><span class="rank">'+(i+1)+'.</span><div class="heat-copy"><div class="rowtitle">'+termLink(r,r.term)+'</div><div class="meta">'+measure+' · '+detail+'</div></div><span aria-hidden="true" class="meter"><i style="width:'+Math.max(1,100*metric(r)/peak)+'%"></i></span></li>';
  }).join("");
  const end=addDays(meta.end_exclusive,-1);
  return '<section class="searcharea"><h1>Discussion explorer</h1><div class="search-tools">'+search(p)+'<div class="meta">Try '+["Claude Code","GitHub Copilot","Raspberry Pi"].map(q=>link("topic",{q,days},q)).join(" · ")+'</div></div></section>'+
    '<div class="toolbar"><div>'+tabs("home",p,"mode",[["rising","rising"],["steady","steady"]],mode)+'</div>'+tabs("home",p,"days",windows,days)+'</div>'+
    '<div class="sectionhead cloudhead"><h2>Topic cloud</h2><span class="meta">'+addDays(end,1-Number(days))+' – '+end+' UTC</span></div><div class="cloud">'+(rows.length?cloud:"No matching terms.")+'</div>'+
    '<div class="block layout home-layout"><section><h2>'+(rising?"Rising terms":"Steady terms")+'</h2><ol class="ranklist">'+top+'</ol></section>'+
    '<aside class="side"><h2>Snapshot</h2><table class="data"><tbody>'+[["Titles collected",meta.raw_stories],["Comments collected",meta.raw_comments],["Indexed terms",meta.rows.TERMS]].map(([k,v])=>'<tr><td>'+k+'</td><td class="num">'+fmt(v)+'</td></tr>').join("")+'</tbody></table><p class="meta">30 complete UTC days through '+end+'.</p>'+((meta.start<='2026-11-12' && meta.end_exclusive>='2026-11-19')?link("topic",{q:"Claude Code",days:"7",end:"2026-11-19"},"Demo · Claude Code, Nov 12–18","inline-link"):"")+'</aside></div>';
}
function chart(p,data) {
  const days=new Map();
  for(let d=data.start;d<data.end;d=addDays(d,1))days.set(d,{title:0,comment:0});
  data.trend.forEach(r=>{if(days.has(r.day))days.get(r.day)[r.kind]=r.n;});
  const max=Math.max(1,...[...days.values()].flatMap(x=>[x.title,x.comment]));
  const totals=new Map();
  for(const row of data.daily_totals || data.trend){
    if(!totals.has(row.day))totals.set(row.day,{title:0,comment:0});
    totals.get(row.day)[row.kind]=row.n;
  }
  const bars=[...days].map(([d,x],i)=>{
    const counts=totals.get(d)||{title:0,comment:0};
    const tip=d+" · "+fmt(counts.title)+" titles · "+fmt(counts.comment)+" comments";
    const bar=(k,cls)=>'<i class="bar '+cls+'" style="height:'+ (x[k]?Math.max(1.5,98*x[k]/max):0)+'%"></i>';
    return '<a class="day '+(d===p.day?"active":"")+'" href="'+esc(href("topic",{...p,day:p.day===d?"":d}))+'" data-day="'+d+'" data-titles="'+counts.title+'" data-comments="'+counts.comment+'" aria-label="'+tip+'"><span class="plot">'+bar("title","titles")+bar("comment","comments")+'</span>'+((days.size<10||i%3===0)?d.slice(8):"·")+'</a>';
  }).join("");
  return '<h2>Daily mentions</h2><div class="legend">Count by UTC day <i class="titles"></i>titles <i class="comments"></i>comments</div><div class="daily-chart"><div class="bars">'+bars+'</div><div class="chart-tooltip" hidden></div></div>';
}
async function topic(p) {
  const data=await api("topic",p);
  const totals=data.trend.reduce((a,r)=>(a[r.kind]+=r.n,a),{title:0,comment:0});
  const storyList=data.stories.map((r,i)=>{
    const title=r.title==="原帖标题不可用"?"[story title unavailable]":r.title;
    const target=href("thread",{...p,sid:r.story_id,cid:r.comment_id||""});
    const matchLabel=r.title_hit?(r.comment_id?"Title and comment match":"Title match"):"Comment match";
    const excerpt=r.comment_excerpt?'<a class="comment-excerpt" href="'+esc(target)+'"><b>Comment</b> '+highlights(r.comment_excerpt,[p.q,p.extra])+'</a>':'';
    return rankLine(i,'<a href="'+esc(target)+'">'+highlights(title,[p.q,p.extra])+'</a>',
      '<span class="match-kind">'+matchLabel+'</span> · '+fmt(r.matched_comments)+" matching comments · "+
      (r.reported_comment_count==null?"total unknown":fmt(r.reported_comment_count)+" total comments")+" · "+esc((r.created_at||"").slice(0,10))+excerpt);
  }).join("");
  const related=data.related.map((r,i)=>'<tr><td class="rank">'+(i+1)+'.</td><td>'+link("topic",{...p,extra:r.term,matched:"",minimum:""},r.term)+'</td><td class="num">'+fmt(r.shared_docs)+'</td></tr>').join("");
  const lead=data.concentration[0];
  return link("home",{days:p.days},"‹ Topic cloud","back")+'<h1>'+esc(p.q)+(p.extra?' <small>+ '+esc(p.extra)+' · '+link("topic",{...p,extra:""},"remove")+'</small>':"")+'</h1>'+search(p)+scopeNav(p)+
    '<div class="layout topic-layout"><button class="mobile-panel standard" aria-expanded="false">Related terms &amp; concentration</button><section>'+chart(p,data)+'<p class="meta">'+fmt(totals.title)+' titles · '+fmt(totals.comment)+' comments across this window</p>'+
    '<div class="block sectionhead"><h2>Matching stories</h2><span class="meta">'+(p.day?esc(p.day)+' · '+link("topic",{...p,day:""},"clear date"):"all days")+'</span></div>'+
    '<form class="controls" id="filters"><label>Min. matching comments <input name="matched" type="number" min="0" value="'+esc(p.matched||0)+'"></label><label>Min. total comments <input name="minimum" type="number" min="0" value="'+esc(p.minimum||0)+'"></label><button>Apply</button></form>'+
    '<ol class="ranklist">'+(storyList||'<li class="empty">No stories match these filters.</li>')+'</ol>'+(data.stories.length===100?'<p class="meta">Showing the first 100 stories.</p>':'')+'</section>'+
    '<aside class="side"><h2>Related terms</h2><p class="meta">Select a term to require both in the same title or comment.</p><table class="data"><thead><tr><th></th><th>Term</th><th class="num">Shared</th></tr></thead><tbody>'+related+'</tbody></table>'+
    (lead?'<div class="block"><h2>Discussion concentration</h2><p><b>'+fmt(Math.round(lead.share*10000)/100)+'%</b> of matching comments in the top story.</p><div class="meta">'+fmt(lead.matched_comments)+' matching comments · '+link("thread",{...p,sid:lead.story_id,cid:data.stories.find(s=>s.story_id===lead.story_id)?.comment_id||""},"read story")+'</div></div>':'')+'</aside></div>';
}
async function thread(p) {
  const data=await api("thread",{sid:p.sid,full:p.full||"0"});
  const children=new Map(), known=new Set(data.nodes.map(n=>n.comment_id));
  for (const n of data.nodes) {
    const parent=known.has(n.parent_id)?n.parent_id:0;
    if(!children.has(parent))children.set(parent,[]);
    children.get(parent).push(n);
  }
  const seen=new Set(), output=[];
  function visit(n, depth) {
    if(seen.has(n.comment_id))return;
    seen.add(n.comment_id);
    const hit=String(n.comment_id)===p.cid;
    output.push('<article tabindex="-1" id="c'+Number(n.comment_id)+'" class="thread '+(hit?"hit":"")+'" style="margin-left:'+Math.min(depth,7)*11+'px"><div class="comment-head">'+esc(n.author||"[unavailable]")+' · #'+Number(n.comment_id)+(hit?' · selected match':'')+(known.has(n.parent_id)?' · <button class="linkbutton" data-jump="'+Number(n.parent_id)+'">parent</button>':'')+'</div><p>'+highlights(n.hidden?"[comment unavailable]":n.body,[p.q,p.extra])+'</p></article>');
    for(const child of children.get(n.comment_id)||[])visit(child,depth+1);
  }
  for(const root of children.get(0)||[])visit(root,0);
  for(const n of data.nodes)if(!seen.has(n.comment_id))visit(n,0);
  const branches=data.branches.map((r,i)=>rankLine(i,'<button class="linkbutton" data-jump="'+Number(r.root_id)+'">'+esc(r.opening||"[unavailable]")+'</button>',fmt(r.readable_replies??r.descendant_replies)+' replies · depth '+fmt(r.max_depth))).join("");
  const {sid,cid,full,...filters}=p;
  return link("topic",filters,"‹ Matching stories","back")+'<h1>'+highlights(data.story.title||"[story title unavailable]",[p.q,p.extra])+'</h1>'+
    '<div class="meta">'+esc(data.story.author)+' · '+esc((data.story.created_at||"").slice(0,10))+' · <a href="https://news.ycombinator.com/item?id='+Number(sid)+'" target="_blank" rel="noreferrer">original on HN</a></div>'+
    '<div class="toolbar"><span class="meta">'+esc(data.scope)+' · '+fmt(data.nodes.length)+' comments loaded'+(data.missing?' · '+fmt(data.missing)+' unavailable':'')+'</span>'+
    (data.scope==="MySQL snapshot"?link("thread",{...p,full:"1"},"Load full HN thread","inline-link"):"")+'</div>'+
    (cid&&!seen.has(Number(cid))?'<p class="notice">The selected comment is unavailable in this thread.</p>':'')+
    '<div class="layout"><button class="mobile-panel standard" aria-expanded="false">Most active branches</button><section><h2>Comments</h2>'+(output.join("")||'<p class="empty">No comments in this snapshot.</p>')+'</section><aside class="side"><h2>Most active branches</h2><ol class="ranklist">'+(branches||'<li class="empty">No branches available.</li>')+'</ol></aside></div>';
}
function jump(id,focus=false) {
  const node=document.getElementById("c"+Number(id));
  if(node){node.scrollIntoView({block:"center"});if(focus)node.focus({preventScroll:true});}
}
async function render() {
  const current=++generation,{view,p}=route();
  main.setAttribute("aria-busy","true");
  main.innerHTML='<p class="meta">Loading '+(view==="thread"&&p.full==="1"?"full comment tree from Hacker News":"discussion data")+'…</p>';
  window.scrollTo(0,0);
  try {
    const meta=await api("meta");
    let html;
    if(view==="topic"&&p.q)html=await topic(p);
    else if(view==="thread"&&p.sid)html=await thread(p);
    else if(view==="database")html=await databasePage();
    else if(view==="lab")html=liveLaboratory();
    else html=await home(p,meta);
    if(current!==generation)return;
    main.innerHTML=html;
    document.querySelector("#coverage").textContent="MySQL snapshot · "+meta.start+" to "+addDays(meta.end_exclusive,-1)+" UTC";
    document.title=(view==="topic"?p.q:view==="thread"?"Comment thread":view==="lab"?"Index experiment":view==="database"?"Database":"Discussion explorer")+" | Hacker News";
    if(view==="thread"&&p.cid)jump(p.cid);
  } catch(err) {
    if(current!==generation)return;
    main.innerHTML='<p>'+esc(err.message)+'</p><button id="retry" class="standard">Retry</button> '+link("home",{},"Return to explore");
  } finally {if(current===generation)main.setAttribute("aria-busy","false");}
}
function showDayTip(day) {
  const chart=day.closest(".daily-chart"), tip=chart.querySelector(".chart-tooltip");
  const counts=day.dataset;
  tip.innerHTML='<strong>'+esc(counts.day)+'</strong><span><i class="titles"></i>Titles <b>'+fmt(counts.titles)+'</b></span><span><i class="comments"></i>Comments <b>'+fmt(counts.comments)+'</b></span>';
  tip.hidden=false;
  const bounds=chart.getBoundingClientRect(), anchor=day.getBoundingClientRect();
  const center=anchor.left-bounds.left+anchor.width/2;
  tip.style.left=Math.max(0,Math.min(center-tip.offsetWidth/2,bounds.width-tip.offsetWidth))+"px";
}
for(const event of ["pointerover","focusin"]){
  main.addEventListener(event,e=>{
    const day=e.target.closest(".day");
    if(day)showDayTip(day);
  });
}
for(const event of ["pointerout","focusout"]){
  main.addEventListener(event,e=>{
    const day=e.target.closest(".day");
    if(day&&!day.contains(e.relatedTarget))day.closest(".daily-chart").querySelector(".chart-tooltip").hidden=true;
  });
}
main.addEventListener("submit",e=>{
  e.preventDefault();
  const {p}=route(), data=Object.fromEntries(new FormData(e.target));
  if(e.target.id==="search"&&data.q.trim())location.hash=href("topic",{q:data.q.trim(),days:p.days||"7"});
  if(e.target.id==="filters")location.hash=href("topic",{...p,...data});
});
main.addEventListener("click",e=>{
  const panel=e.target.closest(".mobile-panel");
  if(panel)panel.setAttribute("aria-expanded",String(panel.getAttribute("aria-expanded")!=="true"));
  const jumpButton=e.target.closest("[data-jump]");
  if(jumpButton)jump(jumpButton.dataset.jump,true);
  if(e.target.id==="retry")render();
});
const refreshButton=document.querySelector("#refresh");
async function refreshStatus(state) {
  notice.hidden=false;
  notice.textContent=state.message;
  refreshButton.disabled=state.status==="running";
  if(state.status==="running") {
    await new Promise(resolve=>setTimeout(resolve,2500));
    return refreshStatus(await api("refresh"));
  }
  if(state.status==="done")await render();
}
refreshButton.addEventListener("click",async()=>{
  refreshButton.disabled=true;
  try {await refreshStatus(await api("refresh",{},{method:"POST",headers:{"X-Explorer":"refresh"}}));}
  catch(err){notice.hidden=false;notice.textContent=err.message;refreshButton.disabled=false;}
});
window.addEventListener("hashchange",render);
render();
api("refresh").then(state=>{if(state.status==="running")return refreshStatus(state);}).catch(()=>{});
