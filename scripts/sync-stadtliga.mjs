import { chromium } from 'playwright';
import fs from 'node:fs/promises';
const now=new Date(), base='https://stadtliga-stralsund.de/#/';
const year=now.getUTCMonth()>=7?now.getUTCFullYear():now.getUTCFullYear()-1;
const season=process.env.STADTLIGA_SEASON||year+'-'+(year+1);
const monthMap={jan:1,feb:2,mar:3,'mär':3,mrz:3,apr:4,may:5,mai:5,jun:6,jul:7,aug:8,sep:9,oct:10,okt:10,nov:11,dec:12,dez:12};
const browser=await chromium.launch({headless:true});
try {
 const page=await browser.newPage({locale:'en-US',timezoneId:'Europe/Berlin'});
 await page.goto(base+season+'/Liga/Mix/Tabelle',{waitUntil:'domcontentloaded'});
 await page.locator('table tbody tr').first().waitFor({timeout:45000});
 const groups=await page.evaluate(()=>[...document.querySelectorAll('table')].map(t=>{
  const label=t.getAttribute('aria-labelledby'),h=label&&document.getElementById(label);
  const title=(h?.textContent||t.getAttribute('aria-label')||t.parentElement.querySelector('h2')?.textContent||'').trim();
  const raw=[...t.querySelectorAll('tbody tr')].map(r=>[...r.querySelectorAll('td')].map(c=>c.textContent.trim().replace(/\s+/g,' '))).filter(r=>r.length>=11 && /^\d+\.?$/.test(r[0]));
  return {name:title.replace('Playoffs for 1st place','Platzierungsrunde 1–6').replace('Playoffs for 7th place','Platzierungsrunde 7–12').replace('Group','Gruppe'),start_rank:Number.parseInt(raw[0]?.[0])||1,rows:raw.map(r=>[r[1],r[2],r[3],r[4],r[5],r[6],r[8],r[10]])};
 }).filter(g=>g.rows.length&&g.name));
 if(!groups.length||groups.some(g=>g.rows.some(r=>!r[0]||!/^\d+$/.test(r[1])||!/^\d+\s*:\s*\d+$/.test(r[5]))))throw Error('Unerwartete Tabellenstruktur – alter Datenstand bleibt bestehen.');
 await page.goto(base+season+'/Liga/Mix/Spiele',{waitUntil:'domcontentloaded'});
 await page.locator('match-summary[data-match],match-preview[data-match]').first().waitFor({timeout:45000});
 await page.locator('match-summary[data-match]').first().waitFor({timeout:45000}).catch(()=>{});
 const raw=await page.evaluate(()=>{
  let prev={year:'',month:'',day:''};
  return [...document.querySelectorAll('.preview-center')].map(center=>{
   const e=center.parentElement,q=s=>e.querySelector(s)?.textContent.trim()||'';
   const month=q('.date.month'),year=q('.date.year'),day=q('.date.day');
   if(month)prev={month,year:year||prev.year,day};else if(day)prev={...prev,day,year:year||prev.year};
   const names=s=>[...e.querySelectorAll(s+' .mvp-name')].map(n=>{const c=n.cloneNode(true);c.querySelectorAll('avatar').forEach(x=>x.remove());return c.textContent.trim().replace(/\s+/g,' ')}).filter(Boolean);
   const score=q('.preview-body-center').replace(/\s/g,''),played=/^\d+:\d+$/.test(score);
   if(!e.dataset.match||!['MATCH-SUMMARY','MATCH-PREVIEW'].includes(e.tagName))return null;
   const time=q('.preview-footer-center').match(/(\d{1,2})(?::(\d{2}))?\s*Uhr/i);
   return {id:e.dataset.match,home:q('.preview-body-left'),away:q('.preview-body-right'),score:played?score:'',sets:[...e.querySelectorAll('.preview-footer-center .set')].map(x=>x.textContent.replace(/\s/g,'')).filter(x=>/^\d+:\d+$/.test(x)),homeMvp:names('.preview-footer-left'),awayMvp:names('.preview-footer-right'),...prev,location:q('.location'),time:time?time[1].padStart(2,'0')+':'+(time[2]||'00'):'',rank:q('.rank')};
  }).filter(Boolean);
 });
 const matches=raw.map(x=>{
  const month=monthMap[x.month.toLowerCase().replace(/\./g,'').slice(0,3)],year=Number(x.year),day=parseInt(x.day);
  if(!month||!year||!x.home||!x.away)throw Error('Unvollständige Spielkarte '+x.id);
  const ym=year+'-'+String(month).padStart(2,'0');
  if(!x.score&&(!day||!x.time))throw Error('Termin ohne eindeutiges Datum '+x.id);
  return {id:x.id,home:x.home,away:x.away,score:x.score,sets:x.sets,homeMvp:x.homeMvp,awayMvp:x.awayMvp,month:ym,date:day?ym+'-'+String(day).padStart(2,'0'):'',time:x.time,location:x.location,rank:x.rank};
 });
 if(!matches.length||new Set(matches.map(m=>m.id)).size!==matches.length)throw Error('Leere oder doppelte Spieldaten – keine Veröffentlichung.');
 const snapshot={schema:1,season:season.replace('-','/'),capturedAt:new Date().toISOString(),source:'https://stadtliga-stralsund.de/',groups,matches};
 await fs.writeFile('stadtliga-feed.json',JSON.stringify(snapshot,null,2)+'\n');
 console.log('Stadtliga exportiert:',matches.length,'Spiele,',groups.length,'Gruppen');
}finally{await browser.close();}
