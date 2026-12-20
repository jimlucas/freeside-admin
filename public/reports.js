'use strict';
// The reports workspace shares the existing application's authentication,
// DOM construction, routing and theme variables. Never insert report data
// as HTML. A report's ID is a server allowlist key, not a URL or SQL query.
let reportState={};
function clearReportState(){reportState={};}
function reportStatus(status){
 return ({native:'Native screen',related:'Related screen',pending:'Not yet ported',blocked:'Read-only restriction'})[status]||'Unavailable';
}
function reportsCatalog(out,entries){
 const title=el('h1','Reports');
 const filter=el('input');filter.type='search';filter.placeholder='Find a report';filter.setAttribute('aria-label','Find a report');
 const show=el('select');show.setAttribute('aria-label','Report availability');
 for(const [v,t] of [['all','All authorized reports'],['native','Native screens'],['pending','Not yet ported']]){
  const option=el('option',t);option.value=v;show.append(option);
 }
 const controls=add(el('div',undefined,'report-toolbar'),filter,show);
 const results=el('div',undefined,'report-catalog');
 out.append(title,el('p','Browse customer, service, billing and financial reports available to your employee account.','muted'),controls,results);
 const update=()=>{
  results.replaceChildren();
  const q=filter.value.trim().toLowerCase();
  const visible=entries.filter(e=>(!q||[e.category,e.title,e.description].some(v=>(v||'').toLowerCase().includes(q)))&&(show.value==='all'||e.status===show.value));
  const groups=new Map();
  for(const e of visible){
   if(!groups.has(e.category))groups.set(e.category,[]);
   groups.get(e.category).push(e);
  }
  for(const [name,list] of groups){
   const section=add(el('section',undefined,'panel report-category'),el('h2',name));
   for(const e of list){
    const href=e.status==='related'?'#'+e.route:'#reports/'+e.id;
    const a=link(e.title,href);
    const row=add(el('div',undefined,'report-catalog-row'),a,el('span',reportStatus(e.status),'report-status report-status-'+e.status));
    if(e.description)row.append(el('div',e.description,'muted report-description'));
    section.append(row);
   }
   results.append(section);
  }
  if(!visible.length)results.append(el('p',entries.length?'No matching reports.':'No reports are available for your employee account.','muted'));
 };
 filter.addEventListener('input',update);show.addEventListener('change',update);update();
}
function reportForm(def,values){
 const form=el('form',undefined,'panel report-form'),grid=el('div',undefined,'advanced-grid');
 const make=(key,label,type,options,initial)=>{
  const input=el(type==='select'?'select':'input');input.name=key;
  if(type==='select'){
   for(const [v,t] of options||[]){const o=el('option',t);o.value=v;input.append(o)}
  }else{input.type=type;input.maxLength=200;if(type==='number'){input.step='any';}}
  const val=values[key]??initial??'';
  if(type==='checkbox'){input.checked=String(val)==='1';input.value='1';}
  else input.value=String(val);
  const field=type==='checkbox'?add(el('label',undefined,'advanced-check'),input,el('span',label)):add(el('label'),el('span',label),input);
  grid.append(field);
 };
 for(const f of def.fields||[]){
  if(f.type==='dates'||f.type==='amount'){
   make(f.key+'_from',f.label+' from',f.type==='dates'?'date':'number');
   make(f.key+'_to',f.label+' through',f.type==='dates'?'date':'number');
  }else{
   const type=f.type==='agent'||f.type==='select'?'select':f.type==='integer'?'number':f.type==='checkbox'?'checkbox':f.type==='date'?'date':'text';
   make(f.key,f.label,type,f.options,f.default);
  }
 }
 const run=el('button','Run report');run.type='submit';
 const reset=button('Reset filters',()=>{delete reportState[def.id];render()});reset.type='button';
 form.append(el('h2','Report filters'),grid,add(el('div',undefined,'advanced-actions'),reset,run));
 form.addEventListener('submit',event=>{
  event.preventDefault();
  const vals=Object.fromEntries(new FormData(form));
  for(const f of def.fields||[])if(f.type==='checkbox'&&!Object.hasOwn(vals,f.key))vals[f.key]='0';
  reportState[def.id]={values:vals,page:1,size:50,sort:'',direction:'asc',submitted:true};
  render();
 });
 return form;
}
function reportFormat(value,type,sign){
 if(value===null||value===undefined||value==='')return '—';
 if(type==='money')return sign+Number(value).toLocaleString('en-US',{minimumFractionDigits:2,maximumFractionDigits:2});
 if(type==='date')return Number(value)?dateText(Number(value)):'—';
 return String(value);
}
function reportCsvValue(value){
 // Prevent spreadsheet formula injection. Quoting alone is insufficient.
 let text=String(value??'');
 if(/^[\s\u0000-\u001f]*[=+@-]/.test(text)&&!/^[-+]?\d+(?:\.\d+)?$/.test(text))text="'"+text;
 return '"'+text.replaceAll('"','""')+'"';
}
function downloadReport(data,id){
 const lines=[data.columns.map(c=>reportCsvValue(c.label)).join(',')];
 for(const row of data.rows)lines.push(data.columns.map(c=>{
  const v=row[c.key];return reportCsvValue(c.type==='date'&&v?dateText(Number(v)):v);
 }).join(','));
 const url=URL.createObjectURL(new Blob(['\ufeff'+lines.join('\r\n')],{type:'text/csv;charset=utf-8'}));
 const a=el('a');a.href=url;a.download=id+'.csv';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
function reportGraph(data){
 if(!data.graph||!data.rows.length)return null;
 const options=data.columns.filter(c=>c.key!=='period');
 const select=el('select');select.setAttribute('aria-label','Chart metric');
 for(const c of options){const o=el('option',c.label);o.value=c.key;select.append(o)}
 const panel=add(el('section',undefined,'panel report-graph'),el('h2','Period chart'),select);
 const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('viewBox','0 0 720 230');svg.setAttribute('role','img');
 const draw=()=>{
  svg.replaceChildren();
  const c=options.find(c=>c.key===select.value),values=data.rows.map(r=>Number(r[c.key])||0);
  const min=Math.min(0,...values),max=Math.max(0,...values),span=max-min||1;
  const plotTop=15,plotHeight=166,baseline=plotTop+(max/span)*plotHeight,step=660/values.length;
  svg.setAttribute('aria-label',c.label+' by period, with exact values in the table below');
  const create=(tag,attrs,txt)=>{const e=document.createElementNS(svg.namespaceURI,tag);for(const [k,v] of Object.entries(attrs))e.setAttribute(k,v);if(txt!==undefined)e.textContent=txt;svg.append(e);return e};
  create('line',{x1:45,x2:705,y1:baseline,y2:baseline,stroke:'currentColor','stroke-opacity':'.4'});
  for(let i=0;i<values.length;i++){
   const val=values[i],h=Math.abs(val)/span*plotHeight,x=45+i*step+step*.12;
   const rect=create('rect',{x,y:val>=0?baseline-h:baseline,width:step*.76,height:h,rx:2,fill:'var(--accent)'});
   const t=document.createElementNS(svg.namespaceURI,'title');t.textContent=data.rows[i].period+': '+reportFormat(val,c.type,data.money_char);rect.append(t);
   if(values.length<=12||i%Math.ceil(values.length/12)===0)create('text',{x:x+step*.38,y:210,'text-anchor':'middle','font-size':11,fill:'currentColor'},data.rows[i].period);
  }
  create('text',{x:5,y:15,'font-size':11,fill:'currentColor'},max.toLocaleString('en-US',{maximumFractionDigits:0}));
  if(min<0)create('text',{x:5,y:180,'font-size':11,fill:'currentColor'},min.toLocaleString('en-US',{maximumFractionDigits:0}));
 };
 select.addEventListener('change',draw);panel.append(svg);draw();return panel;
}
function reportResults(out,def,state,data,token){
 const panel=add(el('section',undefined,'panel workspace-table'),el('h2','Report results'));
 const controls=add(el('div',undefined,'report-toolbar'),el('p',data.total.toLocaleString()+' matching rows','muted'));
 const size=el('select');size.setAttribute('aria-label','Rows per page');
 for(const n of [25,50,100]){const o=el('option',n);o.value=n;size.append(o)}
 size.value=state.size;size.addEventListener('change',()=>{state.size=Number(size.value);state.page=1;render()});
 const csv=button('Export CSV',async()=>{
  csv.disabled=true;
  try{
   const exported=data.graph?data:await api('reports/'+def.id+'/run?'+new URLSearchParams({...state.values,sort:state.sort,direction:state.direction,export:'1'}));
   if(token!==generation)return;
   if(exported.more){controls.append(el('p','Export exceeds 10,000 rows. Narrow the report filters first.','muted'));return;}
   downloadReport(exported,def.id);
  }catch(e){if(token===generation)controls.append(el('p',e.message,'muted'))}finally{csv.disabled=false}
 });
 if(!data.graph)controls.append(add(el('label'),el('span','Rows per page '),size));
 controls.append(csv);panel.append(controls);
 const t=el('table'),head=el('tr'),body=el('tbody');
 for(const c of data.columns){
  const th=el('th');th.scope='col';
  if(data.graph){th.textContent=c.label;}else{
   const active=state.sort===c.key;th.setAttribute('aria-sort',active?(state.direction==='asc'?'ascending':'descending'):'none');
   const sort=button(c.label+(active?(state.direction==='asc'?' ▲':' ▼'):' ↕'),()=>{
    state.direction=active&&state.direction==='asc'?'desc':'asc';state.sort=c.key;state.page=1;render()
   });sort.className='sort-header';th.append(sort);
  }
  head.append(th);
 }
 t.append(add(el('thead'),head),body);
 for(const r of data.rows){
  const tr=el('tr');
  for(const c of data.columns){
   const text=reportFormat(r[c.key],c.type,data.money_char);
   const td=el('td');if(c.type==='money'||c.type==='integer')td.className='report-number';
   if(data.customer_links&&c.type==='customer'&&/^\d+$/.test(String(r[c.key])))td.append(link(text,'#customer/'+r[c.key]));else td.textContent=text;
   tr.append(td);
  }
  body.append(tr);
 }
 if(data.rows.length&&Object.keys(data.totals||{}).length){
  const total=el('tr',undefined,'report-total');
  for(let i=0;i<data.columns.length;i++){
   const c=data.columns[i];total.append(el('td',Object.hasOwn(data.totals,c.key)?reportFormat(data.totals[c.key],c.type,data.money_char):i===0?'Total (all matches)':''));
  }
  t.append(add(el('tfoot'),total));
 }
 panel.append(data.rows.length?t:el('p','No matching rows.','muted'));
 if(!data.graph)panel.append(add(el('div',undefined,'advanced-pagination'),button('Previous',()=>{state.page--;render()},state.page===1),el('span','Page '+state.page),button('Next',()=>{state.page++;render()},!data.more)));
 const chart=reportGraph(data);if(chart)out.append(chart);
 out.append(panel);
}
async function renderReports(out,route,token){
 if(route==='reports'){reportsCatalog(out,await api('reports'));return}
 const id=route.split('/')[1],def=await api('reports/'+id);
 out.append(link('Reports','#reports'),el('h1',def.title),el('p',def.category,'muted'));
 if(def.status!=='native'){
  const message=def.status==='blocked'?'This report involves operations excluded from the read-only development scope.':def.status==='related'?'The existing Admin screen covers some of this report’s functionality.':'The report has been inventoried, but its native form and result engine have not yet been implemented.';
  const panel=add(el('div',undefined,'panel'),el('h2',reportStatus(def.status)),el('p',message));
  if(def.route)panel.append(link('Open related screen','#'+def.route));
  out.append(panel);return;
 }
 if(def.note)out.append(el('p',def.note,'muted'));
 const state=reportState[id]||{values:{},page:1,size:50,sort:'',direction:'asc',submitted:false};
 out.append(reportForm(def,state.values));
 if(state.submitted){
  try{
   const data=await api('reports/'+id+'/run?'+new URLSearchParams({...state.values,page:state.page,size:state.size,sort:state.sort,direction:state.direction}));
   reportResults(out,def,state,data,token);
  }catch(e){out.append(add(el('div',undefined,'panel'),el('h2','Unable to run report'),el('p',e.message),button('Retry',render)))}
 }
}
