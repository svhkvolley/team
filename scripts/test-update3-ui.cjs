const fs=require('node:fs'),assert=require('node:assert/strict'),{chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROMIUM_EXECUTABLE||chromium.executablePath(),headless:true,args:['--no-sandbox']});
 try{
 const page=await browser.newPage({viewport:{width:393,height:873},deviceScaleFactor:1,isMobile:true,hasTouch:true});
 // Never use real accounts or send a fixture to the live service.
 await page.route('**/*',r=>r.abort());
 const errors=[];page.on('pageerror',err=>errors.push(err.message));
 let html=fs.readFileSync('connect-app.html','utf8').replace(/^\(async\(\)=>\{const h=new URLSearchParams\(location.hash.slice\(1\)\).*$/m,'');
 await page.setContent(html);
 await page.evaluate(()=>{
  token='fixture';user={id:'u1'};isAdmin=false;v9ActualAdmin=true;membership={status:'approved',display_name:'Test Person'};
  const dt=new Date();let fri=new Date(dt);fri.setUTCDate(dt.getUTCDate()+((5-dt.getUTCDay()+7)%7||7));fri.setUTCHours(19,0,0,0);
  const mon=new Date(fri);mon.setUTCDate(fri.getUTCDate()-4);if(mon<=dt)mon.setUTCDate(mon.getUTCDate()+7);
  const end=t=>new Date(t.getTime()+7200000).toISOString();
  db={connect_profiles:[{id:'p1',display_name:'Test Person',user_id:'u1'},{id:'p2',display_name:'Test Coach',user_id:'u2'}],connect_teams:[{id:'vinke',name:'Vinke',kind:'freizeit'}],connect_team_members:[],connect_halls:[{id:'h',name:'Testhalle',active:true,field_count:3}],connect_trainings:[{id:'mon',title:'Volleyball Freizeit',starts_at:mon.toISOString(),ends_at:end(mon),hall_id:'h',access_mode:'groups',allowed_teams:['vinke'],cancelled:false},{id:'fri',title:'Training Offen',starts_at:fri.toISOString(),ends_at:end(fri),hall_id:'h',access_mode:'all',allowed_teams:[],cancelled:false}],connect_fields:[{id:'f0',training_id:'mon',field_no:1,capacity:12,access_mode:'inherit',purpose:'Freies Spiel'},{id:'f1',training_id:'fri',field_no:1,capacity:12,access_mode:'inherit',purpose:'Freies Spiel'},{id:'f2',training_id:'fri',field_no:2,capacity:12,access_mode:'inherit',purpose:'Technik-Basics mit René'},{id:'f3',training_id:'fri',field_no:3,capacity:12,access_mode:'inherit',purpose:'Technik-Intensiv mit Felix'}],connect_bookings:[{training_id:'mon',user_id:'u1',status:'no'},{training_id:'fri',user_id:'u1',field_id:'f2',status:'yes'}],field_access:[{field_id:'f0',can_book:false,confirmed:0},{field_id:'f1',can_book:true,confirmed:0},{field_id:'f2',can_book:true,confirmed:1},{field_id:'f3',can_book:true,confirmed:0}],connect_v150_requests:[{id:'q1',user_id:'u1',kind:'feedback',topic:'idee',body:'Mein Feedback',status:'new',created_at:dt.toISOString()},{id:'q2',user_id:'u2',kind:'feedback',topic:'problem',body:'Fremdes Feedback',status:'new',created_at:dt.toISOString()}],connect_v150_permissions:[{profile_id:'p2',permission:'coach_training'}],connect_v151_coaches:[{topic:'basics',profile_id:'p2'}],connect_v151_wishes:[{id:'wish',training_id:'fri',field_id:'f2',user_id:'u1',body:'Aufschlag üben'}],connect_v150_birthdays:[{profile_id:'p1',month:2,day:26,visible:true},{profile_id:'p2',month:1,day:4,visible:true}],connect_posts:[{id:'event',title:'Weihnachtsturnier',category:'event',event_start:'2026-12-19T13:00:00Z',status:'published',visibility:'members',created_at:dt.toISOString()},{id:'news',title:'Neues Trainingsjahr',category:'news',status:'published',visibility:'members',created_at:'2027-01-03T13:00:00Z'},{id:'draft',title:'Geheim',category:'news',status:'draft',visibility:'members',created_at:dt.toISOString()}],connect_media:[{id:'cover',post_id:'event',kind:'cover',bucket_id:'connect-private',object_path:'event-cover.jpg',created_at:dt.toISOString(),caption:'Titelbild'},{id:'gallery',post_id:'event',kind:'gallery',bucket_id:'connect-private',object_path:'event-gallery.jpg',created_at:dt.toISOString(),caption:'Galeriefoto'},{id:'newsimg',post_id:'news',kind:'cover',bucket_id:'connect-private',object_path:'news-cover.jpg',created_at:dt.toISOString()},{id:'draftimg',post_id:'draft',kind:'cover',bucket_id:'connect-private',object_path:'draft.jpg',created_at:dt.toISOString()}],v151GalleryIds:[{media_id:'cover'},{media_id:'gallery'},{media_id:'newsimg'}],connect_v151_gallery_settings:[],connect_v150_albums:[],connect_notifications:[],connect_v9_preferences:[],connect_v150_training_days:[]};
 loadPortraits=async()=>{};v9Badge=()=>{};v10Brand=()=>{};v123RenderInstall=()=>{};page='v150Feedback';render();
 });
 assert.equal(await page.locator('[data-v150-request-filter]').count(),0);
 assert(await page.getByText('Mein Feedback',{exact:true}).isVisible());
 assert.equal(await page.getByText('Fremdes Feedback',{exact:true}).count(),0);
 await page.evaluate(()=>{isAdmin=true;render()});
 assert(await page.locator('[data-v150-request-filter]').isVisible());
 assert(await page.getByText('Fremdes Feedback',{exact:true}).isVisible());
 await page.evaluate(()=>{isAdmin=false;page='v150Birthdays';render();message('Geburtstag gespeichert.');});
 assert.equal(await page.locator('form[data-kind="v150Birthday"]').count(),0);
 const months=await page.locator('.v151-month').allTextContents();assert.deepEqual(months,['Januar','Februar']);
 await page.evaluate(()=>{page='v150Feedback';render()});assert.equal(await page.locator('#notice').textContent(),'');
 await page.evaluate(()=>{page='home';render();app.innerHTML=v119TrainingLine(v118ItemData().find(t=>t.id==='mon'))+v119TrainingLine(v118ItemData().find(t=>t.id==='fri'));});
 assert.equal(await page.getByText('Bestehende Rückmeldung absagen').count(),0);
 assert(await page.getByText('Persönlich abgesagt',{exact:false}).isVisible());
 await page.locator('[data-action="trainingDetail"][data-id="mon"]').click();
 assert(await page.locator('#overlay').evaluate(x=>x.open));
 await page.evaluate(()=>{document.getElementById('overlay').close();page='training';render();openModal('Training Offen',v8TrainingDetail(rows('connect_trainings').find(t=>t.id==='fri')));});
 assert.equal(await page.locator('form[data-kind="v151Wish"]').count(),1);
 assert.equal(await page.locator('form[data-kind="v151Wish"]').getAttribute('data-id'),'f2');
 assert.equal(await page.locator('form[data-kind="v151Wish"] textarea').inputValue(),'Aufschlag üben');
 await page.evaluate(()=>{document.getElementById('overlay').close();db.connect_bookings[1].field_id='f1';openModal('Training Offen',v8TrainingDetail(rows('connect_trainings').find(t=>t.id==='fri')));});
 assert.equal(await page.locator('form[data-kind="v151Wish"]').count(),0);
 await page.evaluate(()=>{document.getElementById('overlay').close();page='v150Gallery';render()});
 assert(await page.getByText('Weihnachtsturnier',{exact:true}).isVisible());
 assert(await page.getByText('Neues Trainingsjahr',{exact:true}).isVisible());
 assert.equal(await page.getByText('Geheim',{exact:true}).count(),0);
 assert(await page.getByText('Turniere & Events',{exact:true}).isVisible());
 assert.equal(await page.evaluate(()=>v151AlbumCover(v151GetAlbum('post|event'),v150AlbumPhotos('post|event')).id),'cover');
 await page.locator('#v150GalleryYear').selectOption('2026');
 assert.equal(await page.getByText('Neues Trainingsjahr',{exact:true}).count(),0);
 await page.getByText('Weihnachtsturnier',{exact:true}).click();
 assert(await page.locator('#overlay').evaluate(x=>x.open));
 assert.equal(await page.locator('#overlay .v150-gallery-grid figure').count(),2);
 await page.evaluate(()=>{document.getElementById('overlay').close();isAdmin=true;v150GalleryYear='';render();});
 assert(await page.getByText('Geheim',{exact:true}).isVisible());
 assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),false);
 assert.deepEqual(errors,[]);
 console.log('PASS mobile Chromium: feedback mode, birthday saved/notice scope, training details and no giant button, field-specific wish, free play, gallery categories/year/cover and admin draft visibility');
 } finally{await browser.close();}
})().catch(err=>{console.error(err);process.exit(1)});
