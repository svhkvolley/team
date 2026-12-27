const fs=require('node:fs'),assert=require('node:assert/strict'),{chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROMIUM_EXECUTABLE||'/usr/bin/chromium',headless:true,args:['--no-sandbox']});
 try{
 const pg=await browser.newPage({viewport:{width:393,height:873},deviceScaleFactor:1,isMobile:true,hasTouch:true});
 await pg.route('**/*',r=>r.abort()); // exclusively fictional fixture data
 const errors=[];pg.on('pageerror',err=>errors.push(err.message));
 let html=fs.readFileSync('connect-app.html','utf8').replace(/^\(async\(\)=>\{const h=new URLSearchParams\(location.hash.slice\(1\)\).*$/m,'');
 await pg.setContent(html);
 await pg.evaluate(()=>{
  token='fixture';user={id:'u1'};isAdmin=false;v9ActualAdmin=true;membership={status:'approved',display_name:'Test Person'};
  const now=Date.now(),future=new Date(now+86400000).toISOString(),past=new Date(now-86400000).toISOString();
  const election=(id,title,closed,closes_at)=>({id,title,closed,closes_at,category_id:'c1',candidate_ids:['p1','p2'],source_label:'Manuell auswählen',created_at:past});
  db={connect_profiles:[{id:'p1',display_name:'Test Person',user_id:'u1'},{id:'p2',display_name:'Test Coach',user_id:'u2'}],connect_teams:[],connect_team_members:[],connect_v9_award_categories:[{id:'c1',title:'Finanzgenie',icon:'💰'},{id:'c2',title:'Teamplayer',icon:'🤝'}],connect_awards_v7:[{id:'a1',title:'Kassenwart des Jahres',description:'Verliehen für ehrenamtliches Engagement.',profile_id:'p1',v9_category_id:'c1',v9_election_id:'e2',awarded_on:'2026-12-27'},{id:'a2',title:'Besonderer Teamgeist',description:'Danke für deinen Einsatz.',profile_id:'p1',v9_category_id:'c2',awarded_on:'2025-11-01'},{id:'a3',title:'Ein sehr langer Auszeichnungstitel für besonders engagierte Mitglieder',description:'Lange Testauszeichnung',profile_id:'p2',v9_category_id:'c2',awarded_on:'2026-02-01'}],connect_v9_elections:[election('e1','Aktuelle Wahl',false,future),election('e2','Vorbei und verliehen',true,past),election('e3','Vorbei noch offen',false,past),election('e4','Nicht stimmberechtigt',false,future)],connect_v9_voters:['e1','e2','e3'].map(election_id=>({election_id,user_id:'u1'})).concat([{election_id:'e4',user_id:'u2'}]),connect_v9_ballots:[],v9Results:[{election_id:'e3',candidate_id:'p1',total:3}],connect_notifications:[],connect_v9_preferences:[],connect_v150_training_days:[],connect_posts:[]};
  loadPortraits=async()=>{};v9Badge=()=>{};v10Brand=()=>{};v123RenderInstall=()=>{};page='fame';render();
 });
 assert.equal(await pg.locator('.v159-board-tile').count(),3);
 assert.equal(await pg.locator('.v159-year-group').count(),2);
 assert(await pg.getByText('Kassenwart des Jahres',{exact:true}).isVisible());
 assert(await pg.locator('.v159-medal').first().isVisible());
 assert(await pg.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth+1),'board has horizontal overflow');
 if(process.env.SCREENSHOT_PATH)await pg.screenshot({path:process.env.SCREENSHOT_PATH,fullPage:true});
 await pg.locator('#v159-fame-year').selectOption('2025');
 assert.equal(await pg.locator('.v159-board-tile').count(),1);assert(await pg.getByText('Besonderer Teamgeist',{exact:true}).isVisible());
 await pg.locator('#v159-fame-year').selectOption('all');
 await pg.locator('.v159-board-button[data-id="a1"]').click();
 assert(await pg.locator('dialog[open]').getByText('Verliehen für ehrenamtliches Engagement.').isVisible());
 await pg.locator('dialog[open] [data-action="closeModal"]').click();
 await pg.locator('.v159-fame-nav [data-id="v9Elections"]').click();
 assert(await pg.getByText('Aktuelle Wahl',{exact:true}).isVisible());
 assert(await pg.getByRole('button',{name:'Stimme speichern'}).isVisible());
 assert.equal(await pg.getByText('Vorbei und verliehen',{exact:true}).count(),0);
 assert.equal(await pg.getByText('Vorbei noch offen',{exact:true}).count(),0);
 assert.equal(await pg.getByText('Nicht stimmberechtigt',{exact:true}).count(),0);
 assert.equal(await pg.locator('.v159-board-tile').count(),0);
 assert.equal(await pg.locator('.v159-election-admin').count(),0);
 assert.equal(await pg.getByText('Manuell auswählen',{exact:false}).count(),0);
 await pg.evaluate(()=>{isAdmin=true;render()});
 assert(await pg.getByText('Nicht stimmberechtigt',{exact:true}).isVisible());
 const past=pg.locator('.v159-election-admin').filter({hasText:'Beendete Wahlen'});
 assert(await past.isVisible());
 assert(!(await past.locator('[data-action="v156DeleteElection"]').first().isVisible()));
 await past.locator('summary').click();
 assert(await past.getByText('Vorbei und verliehen',{exact:true}).isVisible());
 assert(await past.getByText('Vorbei noch offen',{exact:true}).isVisible());
 assert(await past.locator('[data-action="v156DeleteElection"]').first().isVisible());
 assert(await past.locator('[data-action="v9Winner"]').first().isVisible());
 await pg.evaluate(()=>{isAdmin=false;render();openModal('Test Person',playerDetail(profile('p1')));});
 assert.equal(await pg.locator('.v159-player-badge').count(),2);
 assert.equal(await pg.locator('.v159-player-badges .portrait').count(),0);
 assert(!(await pg.locator('.v159-badge-detail').first().isVisible()));
 await pg.locator('.v159-player-badge summary').first().click();
 assert(await pg.locator('.v159-player-badge[open] .v159-badge-detail').isVisible());
 assert(await pg.locator('.v159-player-badge[open]').getByText('Verliehen für ehrenamtliches Engagement.').isVisible());
 assert(await pg.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth+1),'profile has horizontal overflow');
 assert.equal(errors.length,0,errors.join('; '));
 console.log('PASS Update 11 UI: medal wall/year filter/detail, live-only elections, private eligibility, admin past archive/publish/delete, tappable compact profile badges, no horizontal overflow');
 }finally{await browser.close();}
})().catch(err=>{console.error(err);process.exit(1);});
