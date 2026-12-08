// Edge Function: hapus file foto yang sudah lewat 7 hari dari Storage.
// (Menghapus baris storage.objects lewat SQL TIDAK menghapus file aslinya, jadi harus lewat API Storage.)
// Deploy: supabase functions deploy purge-photos --no-verify-jwt
// Memakai secret WEBHOOK_SECRET yang sama dengan send-push.
import { createClient } from "npm:@supabase/supabase-js@2";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

Deno.serve(async (req) => {
  if (req.headers.get("x-webhook-secret") !== Deno.env.get("WEBHOOK_SECRET")) {
    return new Response("unauthorized", { status: 401 });
  }
  let removed = 0;
  for (let round = 0; round < 10; round++) {
    const { data, error } = await sb.rpc("stale_photo_paths");
    if (error) return new Response(error.message, { status: 500 });
    const paths = (data ?? []) as string[];
    if (!paths.length) break;
    for (let i = 0; i < paths.length; i += 100) {
      const { error: e } = await sb.storage.from("result-photos").remove(paths.slice(i, i + 100));
      if (e) return new Response(e.message, { status: 500 });
      removed += Math.min(100, paths.length - i);
    }
  }
  return new Response(JSON.stringify({ removed }), { headers: { "Content-Type": "application/json" } });
});
