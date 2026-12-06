'use strict';
const view=document.querySelector('#view'),search=document.querySelector('#search');
const money=n=>Number(n).toLocaleString('en-US',{style:'currency',currency:'USD'});
let generation=0,page=1;
let session=sessionStorage.getItem('freeside-admin-session')||'';
let basic='';
function clearSession(){advancedValues={};advancedSubmitted=false;session='';basic='';sessionStorage.removeItem('freeside-admin-session');document.querySelector('#employee-name').textContent='Profile';}
function loginScreen(message='Sign in to Freeside Admin'){++generation;view.replaceChildren();const form=el('form',undefined,'panel'),user=el('input'),pass=el('input'),submit=el('button','Sign in'),status=el('p',message);user.placeholder='Username';user.autocomplete='username';user.required=true;pass.type='password';pass.placeholder='Password';pass.autocomplete='current-password';pass.required=true;submit.type='submit';add(form,el('h1','Sign in'),status,add(el('label'),el('span','Username'),user),add(el('label'),el('span','Password'),pass),submit);view.append(form);form.addEventListener('submit',async e=>{e.preventDefault();submit.disabled=true;try{const auth='Basic '+btoa(String.fromCharCode(...new TextEncoder().encode(user.value+':'+pass.value)));const r=await fetch('api/login',{method:'POST',headers:{Authorization:auth},cache:'no-store'});if(!r.ok)throw Error('Sign in failed (HTTP '+r.status+')');const d=await r.json();if(d.username!==user.value)throw Error('Apache returned a different employee identity. Use a private browser window.');session=d.token;basic=auth;document.querySelector('#employee-name').textContent=d.username;sessionStorage.setItem('freeside-admin-session',session);pass.value='';render()}catch(e){status.textContent=e.message;pass.value=''}finally{submit.disabled=false}})}
function el(tag,value,cls){const e=document.createElement(tag);if(value!==undefined)e.textContent=value;if(cls)e.className=cls;return e}
function add(parent,...children){parent.append(...children);return parent}
function card(label,value){return add(el('div',undefined,'card'),el('div',label,'muted'),el('div',value,'value'))}
function link(label,href){const a=el('a',label);a.href=href;return a}
function table(rows){const t=el('table'),head=el('thead'),tr=el('tr'),body=el('tbody');for(const h of ['Customer','Status','Balance'])tr.append(el('th',h));head.append(tr);t.append(head,body);for(const c of rows){const r=el('tr');r.append(add(el('td'),link(c.name,'#customer/'+c.id),el('div','#'+c.id,'muted')),el('td',c.status),el('td',money(c.balance)));body.append(r)}return add(el('div',undefined,'panel'),t,...(!rows.length?[el('p','No matching customers.')]:[]))}
async function api(path){const r=await fetch('api/'+path,{cache:'no-store',credentials:'same-origin',headers:{'X-Freeside-Session':session,...(basic?{Authorization:basic}:{})}});if(r.status===401){clearSession();loginScreen('Session expired or authentication required');throw Error('Login required')}if(!r.ok)throw Error('Request failed (HTTP '+r.status+'). Check credentials, permissions or service logs.');return r.json()}
function button(label,fn,disabled=false){const b=el('button',label);b.disabled=disabled;b.addEventListener('click',fn);return b}
let advancedValues={},advancedSubmitted=false;
function advancedForm(agents,out){
 const form=el('form',undefined,'panel');let fields=el('div',undefined,'advanced-grid');
 function field(key,label,options){
  const input=el(options?'select':'input');input.name=key;
  if(options)for(const [v,t] of options){const o=el('option',t);o.value=v;input.append(o)}
  else {input.maxLength=200;input.type='text'}
  input.value=advancedValues[key]??(options?options[0][0]:'');
  fields.append(add(el('label'),el('span',label),input));
 }
 add(form,el('h2','Customer identification'),fields);
 for(const [k,l] of [['custnum','Customer number'],['agent_custid','Agent customer ID'],['first','First name'],['last','Last name'],['company','Company'],['contact','Contact name'],['phone','Telephone'],['email','Email']])field(k,l);
 fields=el('div',undefined,'advanced-grid');add(form,el('h2','Address information'),fields);
 field('address_type','Address type',[['both','Billing or service'],['billing','Billing'],['service','Service']]);
 for(const [k,l] of [['address1','Street address'],['address2','Address line 2'],['city','City'],['state','State / Province'],['zip','ZIP / Postal code']])field(k,l);
 fields=el('div',undefined,'advanced-grid');add(form,el('h2','Account filters'),fields);
 field('status','Status',[['','All statuses'],...['prospect','ordered','active','inactive','suspended','cancelled'].map(v=>[v,v])]);
 field('agent','Agent',[['','All permitted agents'],...agents.map(a=>[String(a.id),a.name])]);
 field('match','Matching method',[['partial','Partial'],['exact','Exact'],['prefix','Starts with']]);
 field('sort','Sort by',[['name','Name'],['number','Customer number'],['company','Company'],['newest','Newest first']]);
 field('size','Results per page',[['50','50'],['25','25'],['100','100']]);
 const cancelled=el('input');cancelled.type='checkbox';cancelled.name='cancelled';cancelled.value='1';cancelled.checked=advancedValues.cancelled==='1';
 const submit=el('button','Search customers');submit.type='submit';
 const clear=button('Clear filters',()=>{advancedValues={};advancedSubmitted=false;page=1;render()});clear.type='button';
 add(form,add(el('label',undefined,'advanced-check'),cancelled,el('span','Include canceled customers')),add(el('div',undefined,'advanced-actions'),clear,submit));
 form.addEventListener('submit',e=>{e.preventDefault();advancedValues=Object.fromEntries(new FormData(form));advancedSubmitted=true;page=1;render()});out.append(form);
}
async function render(){if(!session){loginScreen();return}const token=++generation,route=location.hash.slice(1)||'dashboard';document.querySelectorAll('nav a').forEach(a=>{if(a.hash==='#'+route)a.setAttribute('aria-current','page');else a.removeAttribute('aria-current')});view.replaceChildren(el('p','Loading…','muted'));const out=el('div');try{const profile=await api('profile');if(token!==generation)return;document.querySelector('#employee-name').textContent=profile.username;
if(route==='profile'){const d=profile;add(out,el('h1','Employee profile'),card('Username',d.username),card('View customer permission',d.view_customer?'Granted':'Denied'),el('h2','Preferences'),button('Switch to '+(root.dataset.theme==='dark'?'light':'dark')+' theme',()=>{root.dataset.theme=root.dataset.theme==='dark'?'light':'dark';try{localStorage.setItem('theme',root.dataset.theme)}catch{}render()}),el('h2','Session'),button('Log out',logout))}
else if(route==='dashboard'){const d=await api('dashboard');add(out,el('h1','Operations dashboard'),el('p','Accounts visible to your employee profile','muted'),add(el('div',undefined,'cards'),card('Customers',d.count),card('Positive account balances',money(d.owed))),el('h2','Recent customers'),table(d.recent))}
else if(route==='advanced-customers'){const agents=await api('advanced-agents');add(out,el('h1','Advanced Customer Search'),el('p','Combine criteria to narrow customer accounts.','muted'));advancedForm(agents,out);if(advancedSubmitted){const d=await api('advanced-customers?'+new URLSearchParams({...advancedValues,page}));add(out,el('h2','Search results'),table(d.rows),add(el('div'),button('Previous',()=>{page--;render()},page===1),el('span',' Page '+d.page+' '),button('Next',()=>{page++;render()},!d.more)))}}
else if(route==='customers'){const d=await api('customers?'+new URLSearchParams({q:search.value,page}));add(out,el('h1','Customers'),table(d.rows),add(el('div'),button('Previous',()=>{page--;render()},page===1),el('span',' Page '+d.page+' '),button('Next',()=>{page++;render()},!d.more)))}
else if(/^customer\/[0-9]+$/.test(route)){const d=await api('customers/'+route.split('/')[1]);add(out,link('← Customers','#customers'),el('h1',d.name),el('p','Customer #'+d.id,'muted'),add(el('div',undefined,'cards'),card('Status',d.status),card('Balance',money(d.balance))),el('h2','Packages and services'));for(const p of d.packages){const panel=add(el('div',undefined,'panel'),el('h2',p.name),el('p','#'+p.id+' · '+p.status,'muted'));for(const s of p.services)panel.append(el('p',s.name+' · #'+s.id));out.append(panel)}}
else{add(out,el('h1',({billing:'Billing',services:'Services',operations:'Operations'})[route]||'Page not found'),el('p','Dedicated module planned for a future release. Customer balances and services are available from customer records.'))}
}catch(e){out.replaceChildren(el('h1','Unable to load data'),el('p',e.message),button('Retry',render))}if(token===generation)view.replaceChildren(out)}
let timer;search.addEventListener('input',()=>{page=1;clearTimeout(timer);timer=setTimeout(()=>{if(location.hash!=='#customers')location.hash='customers';else render()},300)});window.addEventListener('hashchange',()=>{page=1;render()});document.querySelector('#menu').addEventListener('click',e=>{document.body.classList.toggle('collapsed');e.currentTarget.setAttribute('aria-expanded',String(!document.body.classList.contains('collapsed')))});const root=document.documentElement;try{root.dataset.theme=localStorage.getItem('theme')||'light'}catch{}async function logout(){++generation;try{const r=await fetch('api/logout',{method:'POST',headers:{'X-Freeside-Session':session,...(basic?{Authorization:basic}:{})}});if(!r.ok)throw Error('Logout could not be confirmed (HTTP '+r.status+')');clearSession();loginScreen('Signed out of Freeside Admin')}catch(e){view.replaceChildren(el('p',e.message),button('Retry logout',logout))}}render();
