// Dependency-free DOM fixture test; not a real browser rendering test.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),path=require('node:path');
class Element{
 constructor(tag){this.tagName=tag;this.children=[];this.events={};this.attrs={};this.textContent='';this.value='';this.hidden=false;this.disabled=false}
 append(...children){for(const child of children){child.parent=this;this.children.push(child)}}
 get lastElementChild(){return this.children.at(-1)}
 setAttribute(k,v){this.attrs[k]=v}
 addEventListener(k,fn){(this.events[k]??=[]).push(fn)}
 fire(k){let prevented=false;for(const fn of this.events[k]||[])fn({target:this,preventDefault(){prevented=true}});return prevented}
 showModal(){this.open=true}
 close(){this.open=false;this.fire('close')}
 remove(){this.parent.children=this.parent.children.filter(c=>c!==this)}
}
function all(node,pred){return [ ...(pred(node)?[node]:[]),...node.children.flatMap(child=>all(child,pred)) ]}
function button(node,label){return all(node,n=>n.tagName==='button'&&n.textContent===label)[0]}
function field(node,label){return all(node,n=>n.tagName==='label'&&n.children[0]?.textContent===label)[0]}
const document={querySelector(){return new Element('div')},createElement(tag){return new Element(tag)}};
const source=fs.readFileSync(path.join(__dirname,'../public/app.js'),'utf8');
const ctx=vm.createContext({document,sessionStorage:{getItem(){return ''}},fetch(){throw Error('Unexpected network request')}});
vm.runInContext(source.slice(0,source.indexOf('let timer;')),ctx);
const p={id:10,name:'Example package',status:'active',quantity:2,management_actions:['Change package','Customize'],service_definitions:[],services:[],
 edit:{discounts:[],invoice_details:[],comments:[],salesnum:3,salesperson:'Example',can_add_discount:1,can_change_quantity:1,can_change_salesperson:1,can_edit_invoice_details:1,can_edit_comments:1}};
const display={group_by_location:true,show_pkgnum:false,edit_options:{discounts:[{id:1,label:'10% discount'}],custom_discount:1,salespeople:[{id:3,label:'Example'}]}};
let panel=ctx.packagePanel(p,display);
function open(label){const trigger=button(panel,label);assert(trigger&&!trigger.disabled);trigger.fire('click');const dialog=all(panel,n=>n.tagName==='dialog')[0];assert(dialog.open);assert(button(dialog,'Save').disabled);assert(all(dialog,n=>n.tagName==='form')[0].fire('submit'));return dialog}
let d=open('Add discount');
const discount=field(d,'Discount').children[1];
assert.equal(discount.children.length,3);
const type=field(d,'Discount type').children[1];
assert(field(d,'Discount type').parent.hidden);
discount.value='-1';discount.fire('change');assert(!field(d,'Discount type').parent.hidden);
type.value='Amount';type.fire('change');assert(!field(d,'Discount amount ($)').hidden);assert(field(d,'Discount percentage').hidden);
type.value='Percentage';type.fire('change');assert(field(d,'Discount amount ($)').hidden);assert(!field(d,'Discount percentage').hidden);
button(d,'Cancel').fire('click');assert.equal(all(panel,n=>n.tagName==='dialog').length,0);
d=open('Change quantity');const q=field(d,'Quantity').children[1];assert.equal(q.value,2);q.value='5';button(d,'Close').fire('click');
d=open('Change quantity');assert.equal(field(d,'Quantity').children[1].value,2);button(d,'Close').fire('click');
d=open('Change salesperson');assert.equal(field(d,'Salesperson').children[1].value,'3');button(d,'Close').fire('click');
for(const [action,label] of [['Add invoice details','Invoice detail'],['Add comments','Comment']]){
 d=open(action);const input=field(d,label+' 1').children[1];input.value='Example';input.fire('input');assert.equal(field(d,label+' 2').children[1].maxLength,65);button(d,'Close').fire('click');
}
p.edit.discounts=[{description:'Existing discount',remaining_months:2}];p.edit.can_add_discount=0;p.edit.can_remove_discount=1;p.edit.invoice_details=['Saved line'];p.edit.comments=['Saved comment'];
panel=ctx.packagePanel(p,display);assert(!button(panel,'Add discount'));assert(button(panel,'Remove discount').disabled);
assert(all(panel,n=>n.textContent==='Existing discount (2 months remaining)').length);
d=open('Edit invoice details');assert.equal(field(d,'Invoice detail 1').children[1].value,'Saved line');button(d,'Close').fire('click');
d=open('Edit comments');assert.equal(field(d,'Comment 1').children[1].value,'Saved comment');button(d,'Close').fire('click');
p.edit.discounts=[];p.edit.can_add_discount=1;p.edit.setup_only=1;panel=ctx.packagePanel(p,display);d=open('Add discount');assert(!field(d,'Discount duration (months)'));button(d,'Close').fire('click');
p.edit.can_add_discount=0;p.edit.can_change_quantity=0;p.edit.can_change_salesperson=0;p.edit.can_edit_invoice_details=0;p.edit.can_edit_comments=0;panel=ctx.packagePanel(p,display);
for(const label of ['Add discount','Change quantity','Change salesperson','Edit invoice details','Edit comments'])assert(!button(panel,label));
console.log('Package modal DOM fixture tests passed');
