import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

function reply(data: unknown, status = 200) {
return new Response(JSON.stringify(data), {
status,
headers: {
"Content-Type": "application/json",
"Cache-Control": "no-store",
},
});
}

Deno.serve(async (req) => {
if (req.method !== "POST") {
return reply({ error: "Method not allowed" }, 405);
}

const secret = Deno.env.get("CONNECT_CRON_SECRET");
const supplied = req.headers.get("x-connect-cron-key");

if (!secret || !supplied || supplied !== secret) {
return reply({ error: "Kein Zugriff" }, 403);
}

try {
const supabase = createClient(
Deno.env.get("SUPABASE_URL")!,
Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
{
auth: {
persistSession: false,
autoRefreshToken: false,
},
}
);

const publicKey = Deno.env.get("VAPID_PUBLIC_KEY");
const privateKey = Deno.env.get("VAPID_PRIVATE_KEY");
const subject = Deno.env.get("VAPID_SUBJECT");
if (!publicKey || !privateKey || !subject) return reply({error:"Push-Schlüssel fehlen"},503);
webpush.setVapidDetails(subject,publicKey,privateKey);
const {data: synced,error: syncError}=await supabase.rpc("connect_v103_sync_vapid",{p_public:publicKey});
if(syncError || !synced) return reply({error:"Öffentlicher Push-Schlüssel konnte nicht synchronisiert werden"},500);

const { data: jobs, error } =
await supabase.rpc("connect_claim_push");

if (error) throw error;

let sent = 0;
let retry = 0;
let failed = 0;

for (const job of jobs ?? []) {
let outcome = "retry";

try {
const url = new URL(job.endpoint);

if (
!((url.origin === "https://fcm.googleapis.com" && url.pathname.startsWith("/fcm/send/")) ||
(url.origin === "https://web.push.apple.com" && url.pathname.startsWith("/")) ||
(url.origin === "https://updates.push.services.mozilla.com" && url.pathname.startsWith("/wpush/"))) ||
url.username || url.password
) {
outcome = "failed";
} else {
const details = webpush.generateRequestDetails(
{
endpoint: job.endpoint,
keys: {
p256dh: job.p256dh,
auth: job.auth_secret,
},
},
JSON.stringify({
title: "SVHK CONNECT",
body: "Du hast eine neue Meldung.",
url: "https://svhkvolley.github.io/team/connect-app.html?open=notices",
}),
{
// All jobs are user-visible, opted-in notifications, not silent sync.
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

if (!response.ok) console.warn("Push provider HTTP",response.status,"attempt",job.attempt_no);
if (response.ok) {
outcome = "sent";
} else if (
[400, 404, 410, 413].includes(response.status)
) {
outcome = "failed";
} else {
outcome = "retry";
}

await response.body?.cancel();
}
} catch(e) {
console.warn("Push transport failure",e?.name||"Error");
outcome = "retry";
}

const { error: finishError } = await supabase.rpc(
"connect_finish_push",
{
p_job: job.job_id,
p_attempt: job.attempt_no,
p_outcome: outcome,
}
);

if (finishError) throw finishError;

if (outcome === "sent") sent++;
else if (outcome === "retry") retry++;
else failed++;
}

return reply({
processed: jobs?.length ?? 0,
sent,
retry,
failed,
});

} catch {
return reply({
error: "Automatischer Versand fehlgeschlagen",
}, 500);
}
});
