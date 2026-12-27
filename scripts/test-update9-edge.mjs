import fs from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {stripTypeScriptTypes} from 'node:module';
const endpoint='https://fcm.googleapis.com/fcm/send/mock-1';
const otherEndpoint='https://fcm.googleapis.com/fcm/send/mock-2';
const devices=[{user_id:'u1',endpoint,p256dh:'mock-key',auth_secret:'mock-auth'},{user_id:'u2',endpoint:otherEndpoint,p256dh:'mock-key',auth_secret:'mock-auth'}];
function boot(file,{active=true,slot=true}={}){
 let handler,backgroundWork,timer,filter=[],requests=[],payloads=[],finished=[],slotCalls=0;
 const webpush={setVapidDetails(){},generateRequestDetails(sub,payload,opts){payloads.push({sub,payload:JSON.parse(payload),opts});return {endpoint:sub.endpoint,headers:{},body:new Uint8Array([0])};}};
 const createClient=()=>({auth:{getUser:async()=>active?{data:{user:{id:'u1'}}}:{data:{user:null},error:true}},from(name){assert.equal(name,'connect_push_subscriptions');filter=[];const q={select(){return q},eq(k,v){filter.push([k,v]);return q},async limit(){return {data:devices.filter(d=>filter.every(([k,v])=>d[k]===v))}}};return q},rpc:async(name,body)=>{if(name==='connect_v117_push_test_slot'){slotCalls++;assert.equal(body.p_user,'u1');return {data:slot}}if(name==='connect_v103_sync_vapid')return {data:true};if(name==='connect_claim_push')return {data:[{...devices[0],job_id:'j1',attempt_no:1}]};if(name==='connect_finish_push'){finished.push(body);return {data:true}}throw Error(name)}});
 const code=stripTypeScriptTypes(fs.readFileSync(file,'utf8').replace(/^import .*;\s*$/gm,''));
 const ctx={Deno:{env:{get:k=>k==='CONNECT_CRON_SECRET'?'mock-secret':'mock-env'},serve:f=>handler=f},EdgeRuntime:{waitUntil:p=>backgroundWork=p},setTimeout:(fn,delay)=>{assert.equal(delay,30000);timer=fn;},createClient,webpush,URL,Request,Response,AbortSignal,Uint8Array,console,fetch:async(url)=>{requests.push(url);return new Response(null,{status:201})}};
 vm.runInNewContext(code,ctx);
 return {requests,payloads,finished,async request(body={},secret=null){const headers=secret?{'x-connect-cron-key':secret}:{Authorization:'Bearer fake'};return handler(new Request('https://example.invalid',{method:'POST',headers,body:JSON.stringify(body)}))},finish:async()=>{timer();await backgroundWork;},get slotCalls(){return slotCalls}};
}
const auto=boot('supabase/functions/connect-push-auto/index.ts');
assert.equal((await auto.request({},'wrong')).status,403);
assert.equal((await auto.request({},'mock-secret')).status,200);
assert.equal(auto.requests.length,1);assert.equal(auto.payloads[0].opts.urgency,'high');assert.equal(auto.payloads[0].opts.TTL,3600);assert.equal(auto.finished[0].p_outcome,'sent');
const test=boot('supabase/functions/connect-push/index.ts');
let r=await test.request({endpoint,background:true});assert.equal(r.status,200);assert.equal((await r.json()).scheduled,true);
assert.equal(test.requests.length,0);await test.finish();assert.deepEqual(test.requests,[endpoint]);assert.equal(test.payloads[0].opts.urgency,'high');assert.equal(test.payloads[0].opts.TTL,3600);assert.equal(test.payloads[0].payload.background,true);
r=await test.request({endpoint:otherEndpoint,background:true});assert.equal((await r.json()).scheduled,undefined);assert.deepEqual(test.requests,[endpoint]);
r=await test.request({endpoint,background:false});assert.equal((await r.json()).sent,1);assert.equal(test.requests.length,2);
assert.equal((await boot('supabase/functions/connect-push/index.ts',{slot:false}).request({endpoint,background:true})).status,429);
assert.equal((await boot('supabase/functions/connect-push/index.ts',{active:false}).request({endpoint,background:true})).status,401);
console.log('PASS Edge: high urgency, one-hour retention, background self-test delayed, device ownership, rate limit, authentication, existing cron protection');
