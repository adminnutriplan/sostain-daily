// Edge Function: Manajer mereset sandi karyawan dan menonaktifkan/mengaktifkan akun karyawan.
// Deploy dengan: supabase functions deploy admin-users
// (JANGAN pakai --no-verify-jwt: fungsi ini mewajibkan pengguna login, lalu memeriksa perannya.)
// SUPABASE_URL, SUPABASE_ANON_KEY, dan SUPABASE_SERVICE_ROLE_KEY tersedia otomatis.
import { createClient } from "npm:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const admin = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (o: unknown, status = 200) =>
  new Response(JSON.stringify(o), { status, headers: { ...cors, "Content-Type": "application/json" } });

// Tanpa karakter yang mudah tertukar (0/O, 1/l/I)
const ALPHA = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789";
function tempPassword(n = 10) {
  const b = new Uint32Array(n);
  crypto.getRandomValues(b);
  return Array.from(b, (x) => ALPHA[x % ALPHA.length]).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Metode tidak didukung" }, 405);

  // 1) Pemanggil harus login dan berperan Manajer
  const auth = req.headers.get("Authorization") ?? "";
  const caller = createClient(URL_, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: auth } } });
  const { data: u } = await caller.auth.getUser();
  if (!u?.user) return json({ error: "Belum login" }, 401);
  const { data: me } = await admin.from("profiles").select("role,active").eq("id", u.user.id).single();
  if (!me || me.role !== "manager" || me.active === false) return json({ error: "Hanya Manajer yang boleh" }, 403);

  const body = await req.json().catch(() => ({}));
  const { action, user_id } = body as { action?: string; user_id?: string; active?: boolean };
  if (!user_id || typeof user_id !== "string") return json({ error: "Karyawan belum dipilih" }, 400);

  // 2) Hanya akun karyawan yang boleh diubah (Manajer lewat dashboard Supabase)
  const { data: target } = await admin.from("profiles").select("id,role,full_name").eq("id", user_id).single();
  if (!target) return json({ error: "Karyawan tidak ditemukan" }, 404);
  if (target.role !== "employee") return json({ error: "Hanya akun karyawan yang bisa diubah di sini" }, 403);

  if (action === "reset_password") {
    const password = tempPassword();
    const r = await admin.auth.admin.updateUserById(user_id, { password });
    if (r.error) return json({ error: "Gagal mereset sandi" }, 500);
    return json({ password });
  }

  if (action === "set_active") {
    const active = (body as { active?: boolean }).active;
    if (typeof active !== "boolean") return json({ error: "Status tidak valid" }, 400);
    const a = await admin.auth.admin.updateUserById(user_id, { ban_duration: active ? "none" : "876000h" });
    if (a.error) return json({ error: "Gagal mengubah status akun" }, 500);
    const p = await admin.from("profiles").update({ active }).eq("id", user_id);
    if (p.error) return json({ error: "Gagal menyimpan status akun" }, 500);
    return json({ ok: true, active });
  }

  return json({ error: "Aksi tidak dikenal" }, 400);
});
