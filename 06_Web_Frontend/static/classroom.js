"use strict";

function resultTable(rows) {
  if (!rows.length) return '<p>No matching rows in this snapshot.</p>';
  const fields = Object.keys(rows[0]);
  return '<div class="scroll"><table class="data"><thead><tr>' +
    fields.map(f => '<th>'+esc(f)+'</th>').join('')+'</tr></thead><tbody>'+
    rows.map(row => '<tr>'+fields.map(f => '<td>'+esc(row[f] ?? 'NULL')+'</td>').join('')+'</tr>').join('')+
    '</tbody></table></div>';
}
function details(label, content, open=false) {
  return '<details class="details"'+(open?' open':'')+'><summary>'+esc(label)+'</summary><pre>'+esc(content)+'</pre></details>';
}
async function databasePage() {
  const db = await api('schema');
  const cards = db.tables.map(t => {
    const fields = t.columns.map(c => '<tr><td>'+esc(c.field)+'</td><td>'+esc(c.datatype)+'</td><td>'+
      (c.field_key==='PRI'?'<b>PK</b> ':'')+(c.target?'FK → '+esc(c.target)+'.'+esc(c.target_field):'')+'</td></tr>').join('');
    return '<section class="schema-card"><h3>'+esc(t.name)+'</h3><div class="schema-count">'+fmt(t.rows)+' rows</div><p>'+esc(t.purpose)+'</p><table class="data"><tbody>'+fields+'</tbody></table></section>';
  }).join('');
  return '<h1>Database</h1><p><b>'+esc(db.database)+'</b> · 5 physical tables · approximately '+fmt(db.mib)+' MiB including indexes</p>'+
    '<div class="schema-map" aria-label="Term relationships">STORIES ← STORY_TERMS → TERMS ← COMMENT_TERMS → COMMENTS</div>'+
    '<p class="meta">Each comment belongs to one story. A nested reply can reference another comment. PK = primary key · FK = foreign key.</p><div class="schema-grid">'+cards+'</div>'+
    '<section class="block"><h2>Follow one comment</h2><p>Compare archived API input with its cleaned MySQL row and indexed phrase. <a class="inline-link" href="https://news.ycombinator.com/item?id=50481028" target="_blank" rel="noreferrer">Original on HN ↗</a></p>'+
    details('Archived API record · #50481028', JSON.stringify(db.raw,null,2),true)+details('SQL · source_comment.sql',db.sql,true)+
    '<button class="standard" data-run="source">Run source query</button><div class="run-output" aria-live="polite"></div></section>';
}

function liveLaboratory() {
  return '<h1>Index experiment</h1><p>How many comments contain “from scratch” on November 18, 2026?</p>'+
    '<p class="meta">Same rows and predicates in all three runs. The baseline disables invisible indexes. The other runs enable them for this connection and request the named index.</p>'+
    '<button class="standard" data-run="compare">Run comparison</button><div class="run-output" aria-live="polite"></div>'+
    '<section class="block"><h2>Other access paths</h2><p>Look up an individual comment, open a story’s discussion, find comments by phrase, or search story titles.</p>'+
    '<div class="controls"><label>Query <select id="case"><option value="comment">Comment primary key</option><option value="story">Comments by story ID</option><option value="term">Comments by indexed phrase</option><option value="title">Same day, story titles</option></select></label> '+
    '<button class="standard" data-run="selected">Run query</button><div class="run-output" aria-live="polite"></div></div></section>';
}

main.addEventListener('click',async e => {
  const button = e.target.closest('[data-run]');
  if (!button) return;
  const box = button.nextElementSibling;
  const queryCase = button.dataset.run==='selected'?document.querySelector('#case').value:button.dataset.run;
  button.disabled=true;
  box.textContent='Running on MySQL…';
  try {
    const results=await api('run',{case:queryCase});
    if(queryCase==='source') { box.innerHTML=resultTable(results); return; }
    let html = '';
    if(queryCase==='compare'){
      html=resultTable(results.map(x=>({Design:x.label,Matches:x.rows[0].matching_comments,'Elapsed (ms)':x.ms})));
    }
    box.innerHTML=html+results.map(x=>'<section class="run-plan"><h3>'+esc(x.label)+'</h3>'+
      (queryCase==='compare'?'':resultTable(x.rows))+details('SQL',x.sql,true)+details('Execution plan',x.plan,true)+'</section>').join('');
  } catch(err) {box.textContent=err.message;}
  finally {button.disabled=false;}
});
