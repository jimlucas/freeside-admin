'use strict';
const view=document.querySelector('#view'),search=document.querySelector('#search');
const money=n=>Number(n).toLocaleString('en-US',{style:'currency',currency:'USD'});
let generation=0,page=1;
let session=sessionStorage.getItem('freeside-admin-session')||'';
let basic='';
function clearSession(){showDisabled=false;showOlderPackages=false;advancedValues={};advancedSubmitted=false;advancedSort='name';advancedDirection='asc';advancedSize='50';session='';basic='';sessionStorage.removeItem('freeside-admin-session');document.querySelector('#employee-name').textContent='Profile';}
function loginScreen(message='Sign in to Freeside Admin'){++generation;view.replaceChildren();const form=el('form',undefined,'panel'),user=el('input'),pass=el('input'),submit=el('button','Sign in'),status=el('p',message);user.placeholder='Username';user.autocomplete='username';user.required=true;pass.type='password';pass.placeholder='Password';pass.autocomplete='current-password';pass.required=true;submit.type='submit';add(form,el('h1','Sign in'),status,add(el('label'),el('span','Username'),user),add(el('label'),el('span','Password'),pass),submit);view.append(form);form.addEventListener('submit',async e=>{e.preventDefault();submit.disabled=true;try{const auth='Basic '+btoa(String.fromCharCode(...new TextEncoder().encode(user.value+':'+pass.value)));const r=await fetch('api/login',{method:'POST',headers:{Authorization:auth},cache:'no-store'});if(!r.ok)throw Error('Sign in failed (HTTP '+r.status+')');const d=await r.json();if(d.username!==user.value)throw Error('Apache returned a different employee identity. Use a private browser window.');session=d.token;basic=auth;document.querySelector('#employee-name').textContent=d.username;sessionStorage.setItem('freeside-admin-session',session);pass.value='';render()}catch(e){status.textContent=e.message;pass.value=''}finally{submit.disabled=false}})}
function el(tag,value,cls){const e=document.createElement(tag);if(value!==undefined)e.textContent=value;if(cls)e.className=cls;return e}
function add(parent,...children){parent.append(...children);return parent}
function card(label,value){return add(el('div',undefined,'card'),el('div',label,'muted'),el('div',value,'value'))}
function link(label,href){const a=el('a',label);a.href=href;return a}
function table(rows,sortable=false){const t=el('table'),head=el('thead'),tr=el('tr'),body=el('tbody');for(const [key,h] of [['name','Customer'],['status','Status'],['balance','Balance']]){const th=el('th');if(sortable){const active=advancedSort===key;th.setAttribute('aria-sort',active?(advancedDirection==='asc'?'ascending':'descending'):'none');th.append(button(h+(active?(advancedDirection==='asc'?' ▲':' ▼'):' ↕'),()=>{advancedDirection=active&&advancedDirection==='asc'?'desc':'asc';advancedSort=key;page=1;render()}));th.firstChild.className='sort-header'}else th.textContent=h;tr.append(th)}head.append(tr);t.append(head,body);for(const c of rows){const r=el('tr');r.append(add(el('td'),link(c.name,'#customer/'+c.id),el('div','#'+c.id,'muted')),el('td',c.status),el('td',money(c.balance)));body.append(r)}return add(el('div',undefined,'panel'),t,...(!rows.length?[el('p','No matching customers.')]:[]))}
async function api(path){const r=await fetch('api/'+path,{cache:'no-store',credentials:'same-origin',headers:{'X-Freeside-Session':session,...(basic?{Authorization:basic}:{})}});if(r.status===401){clearSession();loginScreen('Session expired or authentication required');throw Error('Login required')}if(!r.ok)throw Error('Request failed (HTTP '+r.status+'). Check credentials, permissions or service logs.');return r.json()}
function button(label,fn,disabled=false){const b=el('button',label);b.disabled=disabled;b.addEventListener('click',fn);return b}
let advancedValues={},advancedSubmitted=false,advancedSort='name',advancedDirection='asc',advancedSize='50';
function advancedForm(agents,out){
 const form=el('form',undefined,'panel');let fields=el('div',undefined,'advanced-grid');
 function field(key,label,options){
  const input=el(options?'select':'input');input.name=key;
  if(options)for(const [v,t] of options){const o=el('option',t);o.value=v;input.append(o)}
  else {input.maxLength=200;input.type='text'}
  input.value=advancedValues[key]??(options?options[0][0]:'');
  fields.append(add(el('label'),el('span',label),input));
 }
 add(form,el('h2','Account filters'),fields);
 field('status','Status',[['','All statuses'],...['prospect','ordered','active','inactive','suspended','cancelled'].map(v=>[v,v])]);
 field('agent','Agent',[['','All permitted agents'],...agents.map(a=>[String(a.id),a.name])]);
 fields=el('div',undefined,'advanced-grid');add(form,el('h2','Customer identification'),fields);
 for(const [k,l] of [['custnum','Customer number'],['agent_custid','Agent customer ID'],['first','First name'],['last','Last name'],['company','Company'],['contact','Contact name'],['phone','Telephone'],['email','Email']])field(k,l);
 fields=el('div',undefined,'advanced-grid');add(form,el('h2','Address information'),fields);
 field('address_type','Address type',[['both','Billing or service'],['billing','Billing'],['service','Service']]);
 for(const [k,l] of [['address1','Street address'],['address2','Address line 2'],['city','City'],['state','State / Province'],['zip','ZIP / Postal code']])field(k,l);
 fields=el('div',undefined,'advanced-grid');add(form,el('h2','Search options'),fields);
 field('match','Matching method',[['partial','Partial'],['exact','Exact'],['prefix','Starts with']]);
 const cancelled=el('input');cancelled.type='checkbox';cancelled.name='cancelled';cancelled.value='1';cancelled.checked=advancedValues.cancelled==='1';
 const submit=el('button','Search customers');submit.type='submit';
 const clear=button('Clear filters',()=>{advancedValues={};advancedSubmitted=false;page=1;render()});clear.type='button';
 add(form,add(el('label',undefined,'advanced-check'),cancelled,el('span','Include canceled customers')),add(el('div',undefined,'advanced-actions'),clear,submit));
 form.addEventListener('submit',e=>{e.preventDefault();advancedValues=Object.fromEntries(new FormData(form));advancedSubmitted=true;page=1;render()});out.append(form);
}
function advancedPagination(d){const size=el('select');size.setAttribute('aria-label','Results per page');for(const n of ['25','50','100']){const o=el('option',n);o.value=n;size.append(o)}size.value=advancedSize;size.addEventListener('change',()=>{advancedSize=size.value;page=1;render()});return add(el('div',undefined,'advanced-pagination'),add(el('label'),el('span','Results per page'),size),button('Previous',()=>{page--;render()},page===1),el('span','Page '+d.page),button('Next',()=>{page++;render()},!d.more))}
let showDisabled=false,showOlderPackages=false;
function dateText(n){return n?new Date(n*1000).toLocaleDateString():'Not recorded'}
function details(items){const dl=el('dl',undefined,'workspace-details');for(const [k,v] of items){dl.append(el('dt',k),el('dd',v===undefined||v===null||v===''?'—':String(v)))}return dl}
function addressPanel(title,l){const p=add(el('div',undefined,'panel'),el('h2',title));if(!l)return add(p,el('p','No location recorded','muted'));if(l.locationname)p.append(el('strong',l.locationname));for(const line of [l.address1,l.address2,[l.city,l.state].filter(Boolean).join(', ')+' '+(l.zip||''),l.country].filter(x=>x&&x.trim()))p.append(el('div',line));p.append(el('p','Location #'+l.locationnum+(l.disabled?' · Disabled':''),'muted'));return p}
function locationTable(rows){const t=el('table'),h=el('tr');for(const v of ['Location','Street address','City','State','ZIP','Country'])h.append(el('th',v));t.append(add(el('thead'),h));const b=el('tbody');for(const l of rows)b.append(add(el('tr'),...[(l.locationname?l.locationname+' · ':'')+'#'+l.locationnum,[l.address1,l.address2].filter(Boolean).join(', '),l.city,l.state,l.zip,l.country].map(v=>el('td',v))));t.append(b);return add(el('div',undefined,'panel workspace-table'),rows.length?t:el('p','No locations in this category.','muted'))}
function accountContact(c){return add(el('div',undefined,'panel'),el('h2','Account contact'),details([['Name',c.name||c.contact],...(c.phones||[]).map(p=>[p.type,p.number]),['Invoice email',(c.emails||[]).join(', ')]]))}
function serviceAction(label,context){
 const action=el('button',label,'service-action');
 action.type='button';action.disabled=true;
 action.title='Unavailable in read-only mode';
 action.setAttribute('aria-label',label+' '+context+' (read-only)');
 return action;
}
function packageAddress(location,source){
 const address=el('div',undefined,'package-address');
 if(!location)return add(address,el('div',source==='unavailable'?'Service address unavailable':'No service address recorded','muted'));
 if(location.locationname)address.append(el('div',location.locationname,'package-location-name'));
 for(const line of [location.address1,location.address2,[location.city,location.state].filter(Boolean).join(', ')+(location.zip?' '+location.zip:''),location.country].filter(v=>v&&v.trim()))address.append(el('div',line));
 if(location.disabled)address.append(el('div','Disabled location','muted'));
 return address;
}
function packageDate(n,display){
 return n?(display.display_times?new Date(n*1000).toLocaleString([], {year:'numeric',month:'short',day:'numeric',hour:'numeric',minute:'2-digit'}):dateText(n)):'—';
}
function packageDateRows(d,display){
 const dl=el('dl',undefined,'package-date-list');
 for(const [label,value] of [['Order',d.order],['Setup',d.setup],[d.prepaid?'Renewed':'Last bill',d.last_bill],[d.prepaid?'Prepaid until':'Next bill',d.next_bill]]){
  dl.append(el('dt',label),el('dd',packageDate(value,display)));
 }
 return dl;
}
function packageActionList(labels,p){
 const actions=el('div',undefined,'package-action-list');
 for(const label of labels||[])actions.append(serviceAction(label,'package #'+p.id));
 return actions;
}
function packageHistoryModal(p,display){
 const dialog=el('dialog',undefined,'package-history-modal');
 const heading=el('h2','Package history');
 heading.id='package-history-title-'+p.id;
 dialog.setAttribute('aria-labelledby',heading.id);
 const close=el('button','Close','package-history-close');close.type='button';
 close.addEventListener('click',()=>dialog.close());
 dialog.addEventListener('click',event=>{if(event.target===dialog)dialog.close()});
 const head=add(el('div',undefined,'package-history-modal-heading'),heading,close);
 const table=el('table',undefined,'package-history-table'),thead=el('thead'),tr=el('tr'),body=el('tbody');
 for(const label of ['Date changed','Changed by','Changed from']){
  const th=el('th',label);th.scope='col';tr.append(th);
 }
 thead.append(tr);table.append(thead,body);
 for(const old of p.history||[]){
  body.append(add(el('tr'),el('td',packageDate(old.change_date,display)),el('td',old.changed_by||'Unknown'),el('td',old.id+': '+old.name)));
 }
 dialog.append(head,add(el('div',undefined,'workspace-table'),table));
 return dialog;
}
function packageTimeline(p,display){
 const timeline=el('div',undefined,'package-timeline');
 const header=add(el('div',undefined,'package-timeline-heading'),el('h3','Important dates'));
 if(p.management_actions?.includes('Edit dates'))header.append(serviceAction('Edit dates','package #'+p.id));
 timeline.append(header,packageDateRows(p.dates||{},display));
 if(p.lifecycle_actions?.length)timeline.append(packageActionList(p.lifecycle_actions,p));
 const history=p.history||[];
 if(p.change_date||history.length){
  timeline.append(el('hr',undefined,'package-history-divider'));
  const change=el('dl',undefined,'package-change-list');
  change.append(el('dt','Package changed'),el('dd',packageDate(p.change_date,display)));
  change.append(el('dt','Changed from'),el('dd',history.length?history[0].id+': '+history[0].name:'Not available'));
  timeline.append(change);
  if(history.length){
   const dialog=packageHistoryModal(p,display);
   const open=el('button','History','package-history-open');open.type='button';
   open.setAttribute('aria-haspopup','dialog');
   open.addEventListener('click',()=>dialog.showModal());
   timeline.append(open,dialog);
  }
 }
 return timeline;
}
// Native-style package forms are rendered locally. No form submission or
// legacy navigation is possible during the read-only development phase.
function packageEditModal(p,display,kind,title){
 const edit=p.edit,options=display.edit_options||{};
 const dialog=el('dialog',undefined,'package-edit-modal');
 const heading=el('h2',title);heading.id='package-edit-title-'+p.id;
 dialog.setAttribute('aria-labelledby',heading.id);
 const close=button('Close',()=>dialog.close());close.type='button';
 const form=el('form',undefined,'package-edit-form');
 form.addEventListener('submit',event=>event.preventDefault());
 const current=(display.show_pkgnum?p.id+': ':'')+p.name+(edit.definition_comment?' – '+edit.definition_comment:'');
 form.append(details([['Package',current],...(['invoice','comments'].includes(kind)?[['Status',p.status]]:[])]));
 function field(label,control){
  return add(el('label',undefined,'package-edit-field'),el('span',label),control);
 }
 function input(type,value){
  const control=el('input');control.type=type;control.value=value??'';return control;
 }
 function select(choices,value){
  const control=el('select');
  for(const entry of choices){const o=el('option',entry.label);o.value=String(entry.id);control.append(o)}
  control.value=String(value??'');return control;
 }
 if(kind==='quantity'){
  const quantity=input('number',p.quantity);quantity.min='1';quantity.step='1';
  form.append(field('Quantity',quantity));
 }else if(kind==='salesperson'){
  const choices=[{id:'',label:'(none)'},...(options.salespeople||[])];
  if(edit.salesnum&&!choices.some(o=>Number(o.id)===edit.salesnum)){
   choices.push({id:edit.salesnum,label:(edit.salesperson||'Current salesperson')+' (current; unavailable)'});
  }
  form.append(field('Salesperson',select(choices,edit.salesnum||'')));
 }else if(kind==='discount'){
  const choices=[{id:'',label:'Select discount'},...(options.discounts||[])];
  if(options.custom_discount)choices.push({id:-1,label:'Custom discount'});
  const discount=select(choices,'');
  form.append(field('Discount',discount));
  if(choices.length===1)form.append(el('p','No selectable discounts are configured.','muted'));
  if(options.custom_discount){
   const custom=el('div',undefined,'package-edit-custom');
   const type=select([{id:'',label:'Select discount type'},{id:'Amount',label:'Amount'},{id:'Percentage',label:'Percentage'}],'');
   const amount=input('number','0.00');amount.min='0';amount.step='0.01';
   const percent=input('number','0');percent.min='0';percent.max='100';percent.step='0.01';
   const amountRow=field('Discount amount ('+(options.money_char||'$')+')',amount);
   const percentRow=field('Discount percentage',percent);
   custom.append(field('Discount type',type),amountRow,percentRow);
   if(!edit.setup_only){
    const months=input('number','');months.min='0';months.step='any';months.placeholder='Blank for non-expiring discount';
    const setup=input('checkbox','Y');
    custom.append(field('Discount duration (months)',months),add(el('label',undefined,'package-edit-check'),setup,el('span','Apply discount to setup fee')));
   }else custom.append(el('p','Applies to setup fee.','muted'));
   const update=()=>{custom.hidden=discount.value!=='-1';amountRow.hidden=type.value!=='Amount';percentRow.hidden=type.value!=='Percentage'};
   discount.addEventListener('change',update);type.addEventListener('change',update);update();form.append(custom);
  }
 }else{
  const lines=el('div',undefined,'package-edit-lines');
  const addLine=value=>{
   const control=input('text',value);control.maxLength=65;
   const row=field((kind==='invoice'?'Invoice detail':'Comment')+' '+(lines.children.length+1),control);
   lines.append(row);
   control.addEventListener('input',()=>{if(control.value.trim()&&lines.lastElementChild===row)addLine('')});
  };
  for(const value of (kind==='invoice'?edit.invoice_details:edit.comments)||[])addLine(value);
  addLine('');
  form.append(lines,el('p','Up to 65 characters per line. A new blank line appears as you type.','muted'));
 }
 const save=el('button','Save');save.type='submit';save.disabled=true;save.title='Unavailable in read-only mode';
 const cancel=button('Cancel',()=>dialog.close());cancel.type='button';
 form.append(el('p','Read-only preview. Changes cannot be saved.','muted'),add(el('div',undefined,'package-edit-footer'),cancel,save));
 dialog.append(add(el('div',undefined,'package-history-modal-heading'),heading,close),form);
 dialog.addEventListener('close',()=>dialog.remove());
 return dialog;
}
function packageEditControls(p,display){
 const edit=p.edit,section=el('div',undefined,'package-edit-controls');
 if(!edit)return section;
 const open=(kind,label)=>{
  const control=el('button',label,'package-edit-link');control.type='button';
  control.setAttribute('aria-haspopup','dialog');
  control.addEventListener('click',()=>{const dialog=packageEditModal(p,display,kind,label);section.append(dialog);dialog.showModal()});
  return control;
 };
 const row=(...nodes)=>section.append(add(el('div',undefined,'package-edit-row'),...nodes));
 if(edit.discounts?.length){
  for(const discount of edit.discounts){
   const remaining=discount.remaining_months;
   const description=discount.description+(remaining==null?'':' ('+remaining+' month'+(remaining===1?'':'s')+' remaining)');
   row(add(el('span'),el('strong','Discount: '),el('span',description)),...(edit.can_remove_discount?[serviceAction('Remove discount','package #'+p.id)]:[]));
  }
 }else if(edit.can_add_discount)row(open('discount','Add discount'));
 if(edit.can_change_quantity)row(open('quantity','Change quantity'));
 if(edit.salesperson||edit.can_change_salesperson)row(...(edit.salesperson?[add(el('span'),el('strong','Salesperson: '),el('span',edit.salesperson))]:[]),...(edit.can_change_salesperson?[open('salesperson','Change salesperson')]:[]));
 for(const [kind,label,values,canEdit] of [['invoice','invoice details',edit.invoice_details,edit.can_edit_invoice_details],['comments','comments',edit.comments,edit.can_edit_comments]]){
  if(values?.length){
   row(el('strong',kind==='invoice'?'Invoice details':'Comments'),...(canEdit?[open(kind,'Edit '+label)]:[]));
   const list=el('ul',undefined,'package-edit-details');for(const value of values)list.append(el('li',value));section.append(list);
  }else if(canEdit)row(open(kind,'Add '+label));
 }
 return section;
}
function packagePanel(p,display={}){
 const heading=add(el('div',undefined,'package-heading'),el('h2',(display.show_pkgnum?p.id+': ':'')+p.name),el('span',p.status,'package-status'));
 const meta=add(el('div',undefined,'package-meta'),heading);
 if(!display.group_by_location)meta.append(add(el('div',undefined,'package-address-block'),el('h3','Service address'),packageAddress(p.location,p.location_source)));
 if(p.location_source==='default_service')meta.append(el('p','Using default service address (no assigned location)','muted'));
 if(p.quantity>1)meta.append(el('p','Package quantity: '+p.quantity,'muted'));
 if(p.cancelled&&p.cancel_date)meta.append(el('p','Cancelled '+packageDate(p.cancel_date,display),'muted'));
 const management=(p.management_actions||[]).filter(label=>label!=='Edit dates');
 if(management.length)meta.append(packageActionList(management,p));
 if(p.edit)meta.append(packageEditControls(p,display));
 const services=add(el('div',undefined,'package-service-panel'),el('h3','Services'));
 const panel=add(el('div',undefined,'panel package-row'),meta,packageTimeline(p,display),services);
 if(!p.service_definitions.length){services.append(el('p','No configured or provisioned services.','muted'));return panel}
 const grouped=new Map();
 for(const svc of p.services){
  if(!grouped.has(svc.svcpart))grouped.set(svc.svcpart,[]);
  grouped.get(svc.svcpart).push(svc);
 }
 const t=el('table',undefined,'package-service-table'),head=el('tr'),body=el('tbody');
 for(const label of ['Provisioned / allowed','Service','Actions']){
  const h=el('th',label);h.scope='col';head.append(h);
 }
 t.append(add(el('thead',undefined,'package-service-head'),head),body);
 for(const d of p.service_definitions){
  const name=add(el('th',undefined,'package-service-name'),el('strong',d.name));name.scope='row';
  if(!d.configured)name.append(el('div','No longer configured','muted'));
  else if(d.provisioned>d.allowed)name.append(el('div','Over configured allowance','muted'));
  const actions=el('td',undefined,'package-service-actions');
  if(!p.cancelled&&d.remaining>0)actions.append(serviceAction('Add',d.name));
  body.append(add(el('tr',undefined,'package-service-definition'),el('td','('+d.provisioned+'/'+d.allowed+')','package-service-count'),name,actions));
  for(const svc of grouped.get(d.svcpart)||[]){
   const detail=add(el('td',undefined,'package-service-instance'),el('span',svc.label||'Service #'+svc.id));
   if(svc.label)detail.append(el('span',' · #'+svc.id,'muted'));
   body.append(add(el('tr',undefined,'package-service-detail'),el('td'),detail,add(el('td',undefined,'package-service-actions'),serviceAction('Edit','service #'+svc.id),serviceAction('Delete','service #'+svc.id))));
  }
 }
 services.append(add(el('div',undefined,'workspace-table'),t));
 return panel;
}
function packageLocationGroups(packages,defaultLocation,defaultAddress){
 const groups=new Map();
 const defaultId=Number(defaultLocation||0);
 for(const p of packages){
  const id=Number(p.location?.locationnum||p.locationnum||0);
  const key=p.location?'location:'+id:'missing:'+id;
  if(!groups.has(key))groups.set(key,{id,location:p.location,source:p.location_source,packages:[],active:false});
  const g=groups.get(key);
  g.packages.push(p);if(!p.cancelled)g.active=true;
 }
 // The default service address is a service location even with no packages.
 if(defaultId&&![...groups.values()].some(g=>g.id===defaultId)){
  const key=(defaultAddress?'location:':'missing:')+defaultId;
  groups.set(key,{id:defaultId,location:defaultAddress,source:defaultAddress?'default_service':'unavailable',packages:[],active:false});
 }
 // Default service location first, then locations with non-cancelled packages.
 // Within each group the server's existing package ordering is preserved.
 return [...groups.values()].sort((a,b)=>{
  const rank=g=>defaultId&&g.id===defaultId?0:g.active?1:2;
  return rank(a)-rank(b)||a.id-b.id;
 });
}
function packageLocationHeader(group){
 const loc=group.location;
 const address=loc?(loc.header_label||'No service address recorded'):(group.source==='unavailable'?'Service address unavailable':'No service address recorded');
 const label=address+(loc?.disabled?' · Disabled location':'');
 const heading=el('h2',label,'package-location-label');
 heading.title=label;
 const header=add(el('div',undefined,'package-location-header'),heading);
 if(loc&&(loc.can_edit_location||loc.can_disable_location)){
  const actions=el('div',undefined,'package-location-actions');
  if(loc.can_edit_location)actions.append(serviceAction('Edit location','#'+loc.locationnum));
  if(loc.can_disable_location)actions.append(serviceAction('Disable location','#'+loc.locationnum));
  header.append(actions);
 }
 return header;
}
function renderPackages(out,packages,display){
 if(display.group_by_location){
  for(const group of packageLocationGroups(packages,display.default_locationnum,display.default_location)){
   const section=add(el('section',undefined,'package-location-section'),packageLocationHeader(group));
   for(const p of group.packages)section.append(packagePanel(p,display));
   if(!group.packages.length&&packages.length)section.append(el('p','No packages at this location.','muted'));
   out.append(section);
  }
 }else for(const p of packages)out.append(packagePanel(p,display));
}
function customerWorkspace(out,id,tab,response){
 const d=response.data,c=response.summary;
 add(out,link('← Customers','#customers'),el('h1',c.name),el('p','Customer #'+id,'muted'),add(el('div',undefined,'cards'),card('Status',c.status),card('Account balance',money(c.balance))));
 const tabs=el('nav',undefined,'workspace-tabs');tabs.setAttribute('aria-label','Customer workspace');
 for(const t of ['overview','contacts','locations','packages','billing','history','notes']){const a=link(t[0].toUpperCase()+t.slice(1),'#customer/'+id+'/'+t);if(t===tab)a.setAttribute('aria-current','page');tabs.append(a)}out.append(tabs);
 if(tab==='overview'){add(out,add(el('div',undefined,'workspace-grid'),add(el('div',undefined,'panel'),el('h2','Customer information'),details([['Customer number',id],['Agent customer ID',d.agent_id],['Company',d.company],['Agent',d.agent],['Customer class',d.class],['Signup date',dateText(d.signup)]])),accountContact(d)),add(el('div',undefined,'workspace-grid'),addressPanel('Billing address',d.billing),addressPanel('Default service address',d.service)))}
 else if(tab==='contacts'){out.append(accountContact(d.account));for(const c of d.contacts){out.append(add(el('div',undefined,'panel'),el('h2',c.name),details([['Contact class',c.class],['Email',c.emails.join(', ')],...c.phones.map(p=>['Telephone',[p.countrycode?'+'+p.countrycode:'',p.number,p.extension?'ext. '+p.extension:''].filter(Boolean).join(' ')]),['Self-service access',c.selfservice?'Enabled':'Disabled'],['Invoice recipient',c.invoice==null?'Not available':c.invoice?'Yes':'No'],['Message recipient',c.message==null?'Not available':c.message?'Yes':'No']])))}if(!d.contacts.length)out.append(el('p','No additional contact records.','muted'))}
 else if(tab==='locations'){add(out,add(el('div',undefined,'workspace-grid'),addressPanel('Active billing address',d.billing),addressPanel('Default service address',d.service)),el('h2','Additional active service addresses'),locationTable(d.active));const toggle=button(showDisabled?'Hide deactivated service addresses':'Show deactivated service addresses',()=>{showDisabled=!showDisabled;render()});toggle.className='workspace-link';toggle.setAttribute('aria-expanded',String(showDisabled));out.append(toggle);if(showDisabled)add(out,el('h2','Deactivated service addresses'),locationTable(d.disabled))}
 else if(tab==='notes'){if(d.comments)add(out,add(el('div',undefined,'panel'),el('h2','Account comments'),el('div',d.comments,'note-text')));for(const n of d.notes)add(out,add(el('div',undefined,'panel'),el('h2',(n.sticky?'Pinned · ':'')+(n.class||'Customer note')),el('p',[dateText(n.date),n.author].filter(Boolean).join(' · '),'muted'),formattedNote(n.comments)));if(!d.notes.length&&!d.comments)out.append(el('p','No customer notes.','muted'))}
 else if(tab==='packages'||tab==='services'){
  const controls=el('div',undefined,'package-controls');
  controls.append(el('p','Package editing forms are read-only previews. Saving and service modifications are disabled.','muted'));
  if(d.older_cancelled_count||showOlderPackages){
   const toggle=button((showOlderPackages?'Hide':'Show')+' older cancelled packages ('+d.older_cancelled_count+')',()=>{showOlderPackages=!showOlderPackages;render()});
   toggle.className='workspace-link';toggle.setAttribute('aria-expanded',String(showOlderPackages));controls.append(toggle);
  }
  out.append(controls);
  renderPackages(out,d.packages,d.package_display||{});
  if(!d.packages.length)out.append(el('p',d.older_cancelled_count&&!showOlderPackages?'No packages within the default display period.':'No packages.','muted'));
 }
 else out.append(el('p','Detailed '+tab+' information is planned for a future release.','muted'));
}
async function render(){if(!session){loginScreen();return}const token=++generation,route=location.hash.slice(1)||'dashboard';document.querySelectorAll('nav a').forEach(a=>{if(a.hash==='#'+route)a.setAttribute('aria-current','page');else a.removeAttribute('aria-current')});view.replaceChildren(el('p','Loading…','muted'));const out=el('div');try{const profile=await api('profile');if(token!==generation)return;document.querySelector('#employee-name').textContent=profile.username;
if(route==='profile'){const d=profile;add(out,el('h1','Employee profile'),card('Username',d.username),card('View customer permission',d.view_customer?'Granted':'Denied'),el('h2','Preferences'),button('Switch to '+(root.dataset.theme==='dark'?'light':'dark')+' theme',()=>{root.dataset.theme=root.dataset.theme==='dark'?'light':'dark';try{localStorage.setItem('theme',root.dataset.theme)}catch{}render()}),el('h2','Session'),button('Log out',logout))}
else if(route==='dashboard'){const d=await api('dashboard');add(out,el('h1','Operations dashboard'),el('p','Accounts visible to your employee profile','muted'),add(el('div',undefined,'cards'),card('Customers',d.count),card('Positive account balances',money(d.owed))),el('h2','Recent customers'),table(d.recent))}
else if(route==='advanced-customers'){const agents=await api('advanced-agents');add(out,el('h1','Advanced Customer Search'),el('p','Combine criteria to narrow customer accounts.','muted'));advancedForm(agents,out);if(advancedSubmitted){const d=await api('advanced-customers?'+new URLSearchParams({...advancedValues,page,sort:advancedSort,direction:advancedDirection,size:advancedSize}));add(out,el('h2','Search results'),table(d.rows,true),advancedPagination(d))}}
else if(route==='customers'){const d=await api('customers?'+new URLSearchParams({q:search.value,page}));add(out,el('h1','Customers'),table(d.rows),add(el('div'),button('Previous',()=>{page--;render()},page===1),el('span',' Page '+d.page+' '),button('Next',()=>{page++;render()},!d.more)))}
else if(/^customer\/[0-9]+(?:\/(?:overview|contacts|locations|notes|packages|services|billing|history))?$/.test(route)){const [,id,requested='overview']=route.split('/');const tab=requested==='services'?'packages':requested;const d=await api('customers/'+id+'/workspace/'+tab+(tab==='locations'&&showDisabled?'?disabled=1':tab==='packages'&&showOlderPackages?'?show_old=1':''));customerWorkspace(out,id,tab,d)} 
else{add(out,el('h1',({billing:'Billing',services:'Services',operations:'Operations'})[route]||'Page not found'),el('p','Dedicated module planned for a future release. Customer balances and services are available from customer records.'))}
}catch(e){out.replaceChildren(el('h1','Unable to load data'),el('p',e.message),button('Retry',render))}if(token===generation)view.replaceChildren(out)}
let timer;search.addEventListener('input',()=>{page=1;clearTimeout(timer);timer=setTimeout(()=>{if(location.hash!=='#customers')location.hash='customers';else render()},300)});window.addEventListener('hashchange',()=>{page=1;showDisabled=false;showOlderPackages=false;render()});document.querySelector('#menu').addEventListener('click',e=>{document.body.classList.toggle('collapsed');e.currentTarget.setAttribute('aria-expanded',String(!document.body.classList.contains('collapsed')))});const root=document.documentElement;try{root.dataset.theme=localStorage.getItem('theme')||'light'}catch{}async function logout(){++generation;try{const r=await fetch('api/logout',{method:'POST',headers:{'X-Freeside-Session':session,...(basic?{Authorization:basic}:{})}});if(!r.ok)throw Error('Logout could not be confirmed (HTTP '+r.status+')');clearSession();loginScreen('Signed out of Freeside Admin')}catch(e){view.replaceChildren(el('p',e.message),button('Retry logout',logout))}}render();
