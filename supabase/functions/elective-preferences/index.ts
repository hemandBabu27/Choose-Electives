import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json"
};
const reply = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: cors });
const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const db = createClient(url, service, { auth: { persistSession: false } });

const validPrefs = (v: unknown) => Array.isArray(v) && v.length === 1 && v.every(x => typeof x === "string" && ["24ERE644","24ERE664","24ERE625","24ERE655"].includes(x)) && new Set(v).size === v.length;
const normRoll = (s: unknown) => String(s ?? "").trim().toUpperCase();
const isAdmin = async (req: Request) => {
  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return false;
  const authClient = createClient(url, anon, { global: { headers: { Authorization: "Bearer " + token } }, auth: { persistSession: false } });
  const { data, error } = await authClient.auth.getUser(token);
  return !error && data.user?.email?.toLowerCase() === "admin@gmail.com";
};
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  try {
    const body = await req.json();
    const action = String(body.action || "");
    if (action.startsWith("admin_") || action === "admin_stats") {
      if (!(await isAdmin(req))) return reply({ error: "Administrator access required" }, 403);
      if (action === "admin_list") {
        const { data, error } = await db.from("elective_preferences").select("id,roll_number,student_name,pe1_preferences,pe2_preferences,created_at,updated_at,deleted_at").is("deleted_at", null).order("created_at", { ascending: false });
        if (error) throw error;
        return reply({ submissions: data });
      }
      if (action === "admin_deleted") {
        const { data, error } = await db.from("elective_preferences").select("id,roll_number,student_name,pe1_preferences,pe2_preferences,created_at,updated_at,deleted_at").not("deleted_at", "is", null).order("deleted_at", { ascending: false });
        if (error) throw error;
        return reply({ submissions: data });
      }
      if (action === "admin_permanent_delete") {
        if (!body.id) return reply({ error: "Missing submission ID" }, 400);
        const { data, error } = await db
          .from("elective_preferences")
          .delete()
          .eq("id", body.id)
          .not("deleted_at", "is", null)
          .select("id")
          .maybeSingle();
        if (error) throw error;
        if (!data) return reply({ error: "Deleted submission not found." }, 404);
        return reply({ ok: true });
      }
      if (action === "admin_restore") {
        const { error } = await db.from("elective_preferences").update({ deleted_at: null, deleted_by: null, updated_at: new Date().toISOString() }).eq("id", body.id).not("deleted_at", "is", null);
        if (error) throw error;
        return reply({ ok: true });
      }
      if (action === "admin_update") {
        const { id, student_name, roll_number, pe1_preferences, pe2_preferences } = body;
        if (!id || !student_name || !validPrefs(pe1_preferences) || !validPrefs(pe2_preferences)) return reply({ error: "Invalid record details" }, 400);
        const { error } = await db.from("elective_preferences").update({ student_name: String(student_name).trim(), roll_number: normRoll(roll_number), pe1_preferences, pe2_preferences, updated_at: new Date().toISOString() }).eq("id", id);
        if (error) throw error;
        return reply({ ok: true });
      }
      if (action === "admin_delete") {
        const { error } = await db.from("elective_preferences").update({ deleted_at: new Date().toISOString(), deleted_by: "admin@gmail.com" }).eq("id", body.id).is("deleted_at", null);
        if (error) throw error;
        return reply({ ok: true });
      }
      if (action === "admin_stats") {
        const { data, error } = await db.from("elective_preferences").select("pe1_preferences,pe2_preferences,created_at").is("deleted_at", null);
        if (error) throw error;
        return reply({ total: data.length, pe1: data.reduce((a,r) => { const k=String(r.pe1_preferences?.[0]||"Unranked"); a[k]=(a[k]||0)+1; return a; }, {} as Record<string,number>), pe2: data.reduce((a,r) => { const k=String(r.pe2_preferences?.[0]||"Unranked"); a[k]=(a[k]||0)+1; return a; }, {} as Record<string,number>) });
      }
      // Never let an admin request fall through into student roll-number validation.
      return reply({ error: "Unsupported admin action: " + action }, 400);
    }
    const roll = normRoll(body.roll_number);
    if (!/^[A-Z0-9-]{3,30}$/.test(roll)) return reply({ error: "Enter a valid roll number." }, 400);
    if (action === "submit") {
      const { data: existing } = await db.from("elective_preferences").select("id").eq("roll_number", roll).is("deleted_at", null).maybeSingle();
      if (existing) return reply({ error: "A submission already exists for this roll number. Use Retrieve / Edit." }, 409);
      if (typeof body.student_name !== "string" || body.student_name.trim().length < 2 || !validPrefs(body.pe1_preferences) || !validPrefs(body.pe2_preferences)) return reply({ error: "Enter a name and select exactly one valid course in each elective basket." }, 400);
      const { error } = await db.from("elective_preferences").insert({ roll_number: roll, student_name: body.student_name.trim(), pe1_preferences: body.pe1_preferences, pe2_preferences: body.pe2_preferences });
      if (error) throw error;
      return reply({ ok: true });
    }
    if (action === "retrieve") {
      const { data, error } = await db.from("elective_preferences").select("student_name,roll_number,pe1_preferences,pe2_preferences,created_at,updated_at").eq("roll_number", roll).is("deleted_at", null).maybeSingle();
      if (error) throw error;
      if (!data) return reply({ error: "No submission found for this roll number." }, 404);
      return reply({ submission: data });
    }
    return reply({ error: "Unknown action" }, 400);
  } catch (e) {
    console.error(e);
    return reply({ error: "Request could not be completed" }, 500);
  }
});