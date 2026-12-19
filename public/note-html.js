'use strict';
// Rebuild a restricted HTML fragment from inert template content.
// Never attach parsed nodes or copy arbitrary attributes to the live DOM.
function formattedNote(value) {
  const result=document.createElement('div');
  result.className='note-text rich-note';
  const template=document.createElement('template');
  template.innerHTML=String(value??'');
  const tags=new Set('p br div span b strong i em u s strike del sub sup h1 h2 h3 h4 h5 h6 ul ol li blockquote pre code hr table caption thead tbody tfoot tr th td a font'.split(' '));
  const drop=new Set('script style iframe object embed svg math form input button textarea select template img video audio source link meta base'.split(' '));
  const color=/^(?:#[0-9a-f]{3}(?:[0-9a-f]{3})?|[a-z]{1,20}|rgba?\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}(?:\s*,\s*(?:0(?:\.\d+)?|1))?\s*\))$/i;
  function style(target,key,value) {
    value=String(value||'').trim();
    if ((key==='color'||key==='background-color')&&color.test(value)) target.style.setProperty(key,value);
    else if(key==='font-size'&&/^(?:[8-9]|[12][0-9]|3[0-2])(?:px|pt)$|^(?:small|medium|large|x-small|x-large)$/.test(value)) target.style.setProperty(key,value);
    else if(key==='text-align'&&/^(left|right|center|justify)$/.test(value)) target.style.setProperty(key,value);
    else if(key==='font-weight'&&/^(normal|bold|[1-9]00)$/.test(value)) target.style.setProperty(key,value);
    else if(key==='font-style'&&/^(normal|italic|oblique)$/.test(value)) target.style.setProperty(key,value);
    else if(key==='text-decoration'&&/^(none|underline|line-through)$/.test(value)) target.style.setProperty(key,value);
  }
  function copy(node,parent,depth) {
    if(depth>80)return;
    if(node.nodeType===3){parent.append(document.createTextNode(node.data));return}
    if(node.nodeType!==1||node.namespaceURI!=='http://www.w3.org/1999/xhtml')return;
    const tag=node.localName;
    if(drop.has(tag))return;
    if(!tags.has(tag)){for(const child of node.childNodes)copy(child,parent,depth+1);return}
    const target=document.createElement(tag==='font'?'span':tag);
    if(tag==='a'){
      const href=(node.getAttribute('href')||'').trim();
      try {const url=new URL(href);if(['https:','http:','mailto:'].includes(url.protocol)){target.href=url.href;target.target='_blank';target.rel='noopener noreferrer'}}catch{}
    }
    if(tag==='td'||tag==='th')for(const attr of ['colspan','rowspan']){const v=node.getAttribute(attr);if(v&&/^[1-9][0-9]?$/.test(v))target.setAttribute(attr,v)}
    for(const key of ['color','background-color','font-size','text-align','font-weight','font-style','text-decoration'])style(target,key,node.style.getPropertyValue(key));
    if(tag==='font'){style(target,'color',node.getAttribute('color'));const size=node.getAttribute('size');if(/^[1-7]$/.test(size||''))style(target,'font-size',[10,12,14,16,18,24,32][Number(size)-1]+'px')}
    style(target,'text-align',node.getAttribute('align'));
    for(const child of node.childNodes)copy(child,target,depth+1);
    parent.append(target);
  }
  for(const child of template.content.childNodes)copy(child,result,0);
  // Keep literal line breaks in notes with no rendered HTML elements.
  if (!result.firstElementChild) result.classList.remove('rich-note');
  return result;
}
