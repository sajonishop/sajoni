// Supabase Edge Function: sj-reset-request
// কাজ: ফোন/ইমেইল নিয়ে ক্রেতার ইমেইলে ৬ সংখ্যার কোড পাঠানো (Gmail SMTP দিয়ে)।
// Secrets: GMAIL_USER (আপনার Gmail), GMAIL_APP_PASSWORD (Google App Password)
import { SMTPClient } from "https://deno.land/x/denomailer@1.6.0/mod.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const { identifier } = await req.json();
    if (!identifier || String(identifier).length > 120) return reply({ ok: true });
    const url = Deno.env.get("SUPABASE_URL")!, key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const r = await fetch(`${url}/rest/v1/rpc/_sj_make_otp`, {
      method: "POST",
      headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_ident: String(identifier) }),
    });
    const d = await r.json();
    // অ্যাকাউন্ট থাকুক বা না থাকুক, উত্তর একই (কারও তথ্য ফাঁস হয় না)
    if (d && d.email && d.code) {
      const user = Deno.env.get("GMAIL_USER")!, pass = Deno.env.get("GMAIL_APP_PASSWORD")!;
      const client = new SMTPClient({ connection: { hostname: "smtp.gmail.com", port: 465, tls: true, auth: { username: user, password: pass } } });
      await client.send({
        from: `সাজনী <${user}>`,
        to: d.email,
        subject: "সাজনী: পাসওয়ার্ড রিসেট কোড",
        content: `আপনার কোড: ${d.code}\nএটি ১০ মিনিট পর্যন্ত চলবে। আপনি না চাইলে এই মেইল উপেক্ষা করুন।`,
        html: `<div style="font-family:sans-serif;max-width:420px;margin:auto;padding:20px;border:1px solid #f3c6d8;border-radius:16px"><h2 style="color:#D81B60;margin:0 0 8px">সাজনী</h2><p>হ্যালো ${String(d.name || "").replace(/[<>&]/g, "")}, পাসওয়ার্ড রিসেটের কোড:</p><p style="font-size:34px;letter-spacing:8px;font-weight:700;color:#B3124D;text-align:center;background:#fdecf3;border-radius:12px;padding:12px">${d.code}</p><p style="color:#666;font-size:13px">কোডটি ১০ মিনিট চলবে। আপনি না চাইলে এই মেইল উপেক্ষা করুন।</p></div>`,
      });
      await client.close();
    }
    return reply({ ok: true });
  } catch (_e) {
    return reply({ ok: false }, 200);
  }
});
