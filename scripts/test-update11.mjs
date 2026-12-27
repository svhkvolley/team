import fs from 'node:fs';import vm from 'node:vm';import assert from 'node:assert/strict';
const html=fs.readFileSync('connect-app.html','utf8');let code=[...html.matchAll(/<script(?: [^>]*)?>([\s\S]*?)<\/script>/g)].at(-1)[1];code=code.replace(/^\(async\(\)=>\{const h=new URLSearchParams\(location.hash.slice\(1\)\).*$/m,'');
const el={addEventListener(){},querySelector(){return null},querySelectorAll(){return []},classList:{toggle(){},add(){},remove(){}},style:{},contains(){return true},closest(){return null},append(){},innerHTML:'',dataset:{}};
const document={getElementById(){return el},querySelector(){return null},querySelectorAll(){return []},addEventListener(){},body:el,hidden:false};const store={getItem(){return null},setItem(){},removeItem(){}};const window={addEventListener(){},matchMedia(){return {matches:false,addEventListener(){}}},scrollTo(){}};const loc={href:'https://example.invalid/connect-app.html',search:'',hash:'',pathname:'/connect-app.html',protocol:'https:'};const ctx={document,window,location:loc,history:{},navigator:{},localStorage:store,sessionStorage:store,URL,URLSearchParams,Intl,Date,Map,Set,Promise,console,crypto:globalThis.crypto,setInterval(){},setTimeout(){},clearTimeout(){},CSS:{escape:x=>x},Element:class{},HTMLInputElement:class{},FormData:class{},confirm:()=>true};ctx.globalThis=ctx;vm.createContext(ctx);
try{vm.runInContext(code,ctx)}catch(e){console.error('BOOT TEST',e);throw e}
const run=s=>vm.runInContext(s,ctx);
run(`
token='fixture';user={id:'u1'};membership={status:'approved'};isAdmin=false;v9ActualAdmin=true;
const award11={id:'a1',title:'Kassenwart des Jahres',description:'Verliehen für ehrenamtliches Engagement.',profile_id:'p1',v9_category_id:'c1',v9_election_id:'e2',awarded_on:'2026-12-27'};
const now11=Date.now(),future11=new Date(now11+86400000).toISOString(),past11=new Date(now11-86400000).toISOString();
const election11=(id,title,closed,closes_at)=>({id,title,closed,closes_at,category_id:'c1',candidate_ids:['p1','p2'],source_label:'Manuell auswählen'});
db.connect_profiles=[{id:'p1',display_name:'Test Person',user_id:'u1'},{id:'p2',display_name:'Test Coach',user_id:'u2'}];
db.connect_v9_award_categories=[{id:'c1',title:'Finanzgenie',icon:'💰'},{id:'c2',title:'Teamplayer',icon:'🤝'}];
db.connect_awards_v7=[award11,{id:'a2',title:'Besonderer Teamgeist',description:'Danke!',profile_id:'p1',v9_category_id:'c2',awarded_on:'2025-11-01'}];
db.connect_v9_elections=[election11('e1','Aktuelle Wahl',false,future11),election11('e2','Vorbei und verliehen',true,past11),election11('e3','Vorbei noch offen',false,past11),election11('e4','Nicht stimmberechtigt',false,future11)];
db.connect_v9_voters=['e1','e2','e3'].map(election_id=>({election_id,user_id:'u1'})).concat([{election_id:'e4',user_id:'u2'}]);
db.connect_v9_ballots=[];db.v9Results=[{election_id:'e3',candidate_id:'p1',total:3}];
`);
const board=run('famePage()');
assert(board.includes('Ehrentafel')&&board.includes('Kassenwart des Jahres')&&board.includes('Besonderer Teamgeist')&&board.includes('v159-medal'));
assert.equal((board.match(/class="v159-year-group"/g)||[]).length,2);
assert(!board.includes('Vorbei und verliehen')&&!board.includes('Aktuelle Wahl</h2>'));
const filtered=run("v159FameYear='2025';famePage()");
assert(filtered.includes('Besonderer Teamgeist')&&!filtered.includes('Kassenwart des Jahres'));
assert(run('v159AwardDetail(award11)').includes('27. Dezember 2026'));
const member=run('v9ElectionsPage()');
assert(member.includes('Aktuelle Wahl</h2>')&&member.includes('Stimme speichern'));
for(const excluded of ['Vorbei und verliehen','Vorbei noch offen','Nicht stimmberechtigt','Manuell auswählen','Kassenwart des Jahres','v159-election-admin'])assert(!member.includes(excluded),excluded);
const admin=run('isAdmin=true;v9ElectionsPage()');
for(const included of ['Nicht stimmberechtigt','Beendete Wahlen (2)','1 noch zu verleihen','Vorbei und verliehen','Vorbei noch offen','v156DeleteElection','v9Winner'])assert(admin.includes(included),included);
assert(run("isAdmin=false;db.connect_v9_elections=db.connect_v9_elections.filter(e=>e.id!=='e1');v9ElectionsPage()").includes('Gerade laufen keine Auszeichnungswahlen.'));
const badges=run('v159PlayerBadges(db.connect_awards_v7)');
assert(badges.includes('<details class="v159-player-badge">')&&badges.includes('💰')&&badges.includes('Verliehen für ehrenamtliches Engagement.')&&!badges.includes('portrait'));
assert(run('v159FameBoard([])').includes('Noch keine Auszeichnungen verliehen.'));
// Regression: the global modal rule hides native details summaries, so the player-badge exception must win.
assert.match(html,/\.modal-body details>summary\{display:none\}/);
assert.match(html,/\.modal-body details\.v159-player-badge>summary\{display:flex\}/);
assert.match(html,/\.modal-body details\.v159-player-badge\{border:1px solid/);
const profileCard=run("personOverview(profile('p1'),true)");
assert(profileCard.includes('Hall of Fame')&&profileCard.includes('Kassenwart des Jahres')&&profileCard.includes('💰'));

console.log('PASS Update 11: annual medal board, filtering, local formatting, live-only elections, eligibility, admin archive and compact player badges.');
