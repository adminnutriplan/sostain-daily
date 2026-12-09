// Edge Function: kirim Web Push saat ada komentar baru.
// Deploy dengan: supabase functions deploy send-push --no-verify-jwt
// Secrets: VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT, WEBHOOK_SECRET
// (SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY tersedia otomatis)
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
webpush.setVapidDetails(
  Deno.env.get("VAPID_SUBJECT") ?? "mailto:admin@example.com",
  Deno.env.get("VAPID_PUBLIC_KEY")!,
  Deno.env.get("VAPID_PRIVATE_KEY")!,
);

Deno.serve(async (req) => {
  if (req.headers.get("x-webhook-secret") !== Deno.env.get("WEBHOOK_SECRET")) {
    return new Response("unauthorized", { status: 401 });
  }
  const { comment_id, announcement_id } = await req.json().catch(() => ({}));
  if (!comment_id && !announcement_id) return new Response("bad request", { status: 400 });

  let payload: string;
  let subs: { endpoint: string; p256dh: string; auth: string }[] | null;
  const cut = (t: string) => (t.length > 140 ? t.slice(0, 137) + "..." : t);

  if (announcement_id) {
    const { data: a } = await sb.from("announcements").select("*").eq("id", announcement_id).single();
    if (!a) return new Response("not found", { status: 404 });
    const { data: author } = await sb.from("profiles").select("full_name").eq("id", a.author_id).single();
    const r = await sb.from("push_subscriptions").select("endpoint,p256dh,auth,profiles!inner(role,active)")
      .eq("profiles.role", "employee").eq("profiles.active", true);
    subs = r.data;
    payload = JSON.stringify({
      title: `Memo dari ${author?.full_name ?? "Manajer"}`,
      body: cut(a.body), tag: `ann-${a.id}`, url: "./",
    });
  } else {
    const { data: c } = await sb.from("comments").select("*").eq("id", comment_id).single();
    if (!c) return new Response("not found", { status: 404 });
    if (c.reply_to) return new Response("reply: tidak dikirim push");
    const { data: author } = await sb.from("profiles").select("full_name").eq("id", c.author_id).single();
    const r = await sb.from("push_subscriptions").select("*").eq("user_id", c.employee_id);
    subs = r.data;
    payload = JSON.stringify({
      title: `Komentar dari ${author?.full_name ?? "Manajer"}`,
      body: cut(c.body), tag: `comment-${c.id}`, url: "./?tab=plan",
    });
  }
  if (!subs?.length) return new Response("no subscriptions");

  let sent = 0;
  await Promise.all(subs.map(async (s) => {
    try {
      await webpush.sendNotification(
        { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
        payload,
        { TTL: 60 * 60 * 24, urgency: "high" },
      );
      sent++;
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) await sb.from("push_subscriptions").delete().eq("endpoint", s.endpoint);
      else console.error("push gagal", code, (e as Error).message);
    }
  }));
  return new Response(JSON.stringify({ sent }), { headers: { "Content-Type": "application/json" } });
});
