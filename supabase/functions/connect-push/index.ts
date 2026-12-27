import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const cors = {
"Access-Control-Allow-Origin":
"https://svhkvolley.github.io",
"Access-Control-Allow-Headers":
"authorization, apikey, content-type, x-client-info",
"Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(data: unknown, status = 200) {
return new Response(JSON.stringify(data), {
status,
headers: {
...cors,
"Content-Type": "application/json",
"Cache-Control": "no-store",
},
});
}

Deno.serve(async (req) => {
if (req.method === "OPTIONS") {
return new Response(null, { headers: cors });
}

if (req.method !== "POST") {
return reply({ error: "Method not allowed" }, 405);
}

try {
const authorization = req.headers.get("Authorization");

if (!authorization?.startsWith("Bearer ")) {
return reply({ error: "Anmeldung erforderlich" }, 401);
}

const supabase = createClient(
Deno.env.get("SUPABASE_URL")!,
Deno.env.get("SUPABASE_ANON_KEY")!,
{
global: {
headers: { Authorization: authorization },
},
auth: {
persistSession: false,
autoRefreshToken: false,
},
}
);

const { data: { user }, error } =
await supabase.auth.getUser(
authorization.slice(7)
);

if (error || !user) {
return reply({ error: "Ungültige Anmeldung" }, 401);
}

// The delay is fixed on the server; only this user's subscription can be tested.
const request=await req.json().catch(()=>({}));
const background=request?.background===true;
const requestedEndpoint=typeof request?.endpoint==="string"?request.endpoint:null;
if(background&&!requestedEndpoint)return reply({error:"Bitte zuerst Push auf diesem Gerät aktivieren."},400);
const service=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false,autoRefreshToken:false}});
const slot=await service.rpc("connect_v117_push_test_slot",{p_user:user.id});
if(slot.error)return reply({error:"Test konnte nicht gestartet werden"},500);
if(!slot.data)return reply({error:"Kein Zugriff oder bitte 30 Sekunden bis zum nächsten Test warten."},429);
const publicKey = Deno.env.get("VAPID_PUBLIC_KEY");
const privateKey = Deno.env.get("VAPID_PRIVATE_KEY");
const subject = Deno.env.get("VAPID_SUBJECT");

if (!publicKey || !privateKey || !subject) {
return reply({
error: "Push-Schlüssel fehlen noch",
}, 503);
}

webpush.setVapidDetails(
subject, publicKey, privateKey
);

let deviceQuery=supabase.from("connect_push_subscriptions").select("endpoint, p256dh, auth_secret").eq("user_id",user.id);
if(requestedEndpoint)deviceQuery=deviceQuery.eq("endpoint",requestedEndpoint);
const { data: devices, error: deviceError } = await deviceQuery.limit(5);

if (deviceError) throw deviceError;

if(!devices?.length)return reply({devices:0,sent:0,failed:0,errors:["Dieses Gerät ist nicht registriert."]});
async function sendTest(){
let sent = 0;
let failed = 0;
const errors:string[]=[];

for (const device of devices ?? []) {
try {
const url = new URL(device.endpoint);

if (
!((url.origin === "https://fcm.googleapis.com" && url.pathname.startsWith("/fcm/send/")) ||
(url.origin === "https://web.push.apple.com" && url.pathname.startsWith("/")) ||
(url.origin === "https://updates.push.services.mozilla.com" && url.pathname.startsWith("/wpush/"))) ||
url.username || url.password
) {
failed++;errors.push('Nicht unterstützter Anbieter');
continue;
}

const details = webpush.generateRequestDetails(
{
endpoint: device.endpoint,
keys: {
p256dh: device.p256dh,
auth: device.auth_secret,
},
},
JSON.stringify({
title: "SVHK CONNECT",
body: "SVHK CONNECT Testnachricht",test:true,background,
url: "https://svhkvolley.github.io/team/connect-app.html?open=notices",
}),
{
TTL: 3600,
urgency: "high",
contentEncoding: "aes128gcm",
}
);

const response = await fetch(details.endpoint, {
method: "POST",
headers: details.headers,
body: new Uint8Array(details.body),
redirect: "error",
signal: AbortSignal.timeout(8000),
});

if (response.ok) sent++;
else {failed++;errors.push('HTTP '+response.status);}
await response.body?.cancel();
} catch {
failed++;errors.push('Verbindung oder Verschlüsselung fehlgeschlagen');
}
}

return {devices:devices?.length??0,sent,failed,errors};
}
if(background){
  // Supabase keeps the background promise alive after returning the response.
  // Never send a background test without the member explicitly requesting it.
  EdgeRuntime.waitUntil((async()=>{
    await new Promise(resolve=>setTimeout(resolve,30000));
    try{const result=await sendTest();console.info("Background push self-test",JSON.stringify({sent:result.sent,failed:result.failed}));}
    catch{console.warn("Background push self-test failed");}
  })());
  return reply({scheduled:true,delay_seconds:30,devices:devices.length});
}
return reply(await sendTest());

} catch {
return reply({
error: "Push-Versand fehlgeschlagen",
}, 500);
}
});
