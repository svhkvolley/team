import fs from 'node:fs';import vm from 'node:vm';import assert from 'node:assert/strict';
const html=fs.readFileSync('connect-app.html','utf8');let code=[...html.matchAll(/<script(?: [^>]*)?>([\s\S]*?)<\/script>/g)].at(-1)[1];code=code.replace(/^\(async\(\)=>\{const h=new URLSearchParams\(location.hash.slice\(1\)\).*$/m,'');
const el={addEventListener(){},querySelector(){return null},querySelectorAll(){return []},classList:{toggle(){},add(){},remove(){}},style:{},contains(){return true},closest(){return null},append(){},innerHTML:'',dataset:{}};
const document={getElementById(){return el},querySelector(){return null},querySelectorAll(){return []},addEventListener(){},body:el,hidden:false};const store={getItem(){return null},setItem(){},removeItem(){}};const window={addEventListener(){},matchMedia(){return {matches:false,addEventListener(){}}},scrollTo(){}};const loc={href:'https://example.invalid/connect-app.html',search:'',hash:'',pathname:'/connect-app.html',protocol:'https:'};const ctx={document,window,location:loc,history:{},navigator:{},localStorage:store,sessionStorage:store,URL,URLSearchParams,Intl,Date,Map,Set,Promise,console,crypto:globalThis.crypto,setInterval(){},setTimeout(){},clearTimeout(){},CSS:{escape:x=>x},Element:class{},HTMLInputElement:class{},FormData:class{},confirm:()=>true};ctx.globalThis=ctx;vm.createContext(ctx);
try{vm.runInContext(code,ctx)}catch(e){console.error('BOOT TEST',e);throw e}
const run=s=>vm.runInContext(s,ctx);
run(`
token='fixture';user={id:'u1'};membership={status:'approved'};isAdmin=false;v9ActualAdmin=false;
const p10={id:'p1',display_name:'Polty',user_id:'u1',photo_path:'portrait.jpg'};
const award10={id:'a1',title:'Kassenwart des Jahres',description:'Von den Wahlberechtigten gewählt. Manuell auswählen',v9_category_id:'c1',profile_id:'p1',awarded_on:'2026-12-27'};
db.connect_v9_award_categories=[{id:'c1',title:'Finanzgenie',icon:'💰'}];
db.connect_profiles=[p10];db.connect_awards_v7=[award10];
`);
const card=run('awardList([award10],false,true)');
assert(card.includes('💰')&&card.includes('v158-player-award')&&card.includes('Kassenwart des Jahres'));
assert(!/class="portrait|portrait.jpg|Manuell auswählen/.test(card));
assert(card.includes('Von den Wahlberechtigten gewählt.'));
assert(run('awardList([award10])').includes('portrait'));
assert(run('awardList([{...award10,v9_category_id:null}],false,true)').includes('🏆'));
assert.equal(run('v158AwardDescription({...award10,description:"Eigene Beschreibung: Manuell auswählen"})'),'Eigene Beschreibung: Manuell auswählen');
assert.equal(run('v158AwardDescription({...award10,description:"Von den Wahlberechtigten gewählt. Event · Turnier"})'),'Von den Wahlberechtigten gewählt. Event · Turnier');
assert(html.includes("v114ProfileBlock('Hall of Fame','trophy',awardList(awards,false,true))"));
console.log('PASS Update 10: personal award icon instead of portrait, fallback trophy, exact legacy text cleanup, general Hall of Fame unchanged');
