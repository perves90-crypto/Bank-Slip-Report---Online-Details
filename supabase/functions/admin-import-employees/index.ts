// Supabase Edge Function: secure bulk employee provisioning/import.
// Deploy with: supabase functions deploy admin-import-employees
// Required secret: SUPABASE_SERVICE_ROLE_KEY (set by Supabase environment).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    if (!url || !serviceKey) throw new Error("Supabase function secrets are not configured.");

    const authHeader = req.headers.get("Authorization") || "";
    const jwt = authHeader.replace(/^Bearer\s+/i, "");
    if (!jwt) return reply({ error: "Authentication required." }, 401);

    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: authData, error: authError } = await admin.auth.getUser(jwt);
    if (authError || !authData.user) return reply({ error: "Invalid or expired session." }, 401);

    const { data: caller, error: callerError } = await admin.from("profiles")
      .select("user_id,employee_id,role,is_active").eq("user_id", authData.user.id).maybeSingle();
    if (callerError) {
      console.error("Admin profile lookup failed:", callerError.message, "auth user:", authData.user.id);
      return reply({ error: "ADMIN_PROFILE_LOOKUP_FAILED: " + callerError.message }, 403);
    }
    if (!caller) {
      console.error("No profile found for authenticated user:", authData.user.id);
      return reply({ error: "ADMIN_PROFILE_NOT_FOUND: Auth UID " + authData.user.id }, 403);
    }
    if (caller.role !== "ADMIN" || caller.is_active !== true) {
      console.error("Authenticated user is not active ADMIN:", JSON.stringify({ auth_uid: authData.user.id, profile_uid: caller.user_id, role: caller.role, is_active: caller.is_active }));
      return reply({ error: "ADMIN_ROLE_CHECK_FAILED: role=" + caller.role + ", is_active=" + caller.is_active + ", auth_uid=" + authData.user.id }, 403);
    }

    const payload = await req.json();
    const mode = payload.mode;
    const rows = payload.rows;
    if (!["changes", "full", "demo"].includes(mode) || !Array.isArray(rows) || rows.length < 1 || rows.length > 2000) {
      return reply({ error: "Invalid import mode or row count. Upload between 1 and 2000 rows." }, 400);
    }

    const seen = new Set<string>();
    for (const row of rows) {
      row.employee_id = String(row.employee_id || "").trim();
      row.employee_name = String(row.employee_name || "").trim();
      row.email = String(row.email || "").trim().toLowerCase();
      row.role = String(row.role || "").trim().toUpperCase();
      row.status = String(row.status || "").trim().toUpperCase();
      if (!row.employee_id || !row.employee_name || !row.role) throw new Error("Employee ID, Name and Role are required for every row.");
      if (!["RSM", "ASM", "SO", "DB"].includes(row.role)) throw new Error(`Invalid role for ${row.employee_id}. Allowed: RSM, ASM, SO, DB.`);
      if (row.status && !["ACTIVE", "INACTIVE"].includes(row.status)) throw new Error(`Invalid Status for ${row.employee_id}. Use Active or Inactive.`);
      if (seen.has(row.employee_id.toLowerCase())) throw new Error(`Duplicate Employee ID in file: ${row.employee_id}`);
      seen.add(row.employee_id.toLowerCase());
      for (const key of ["region", "area", "db_point", "db_name", "db_code", "mobile_number"]) row[key] = row[key] == null ? null : String(row[key]).trim() || null;
      if (mode !== "demo" && row.status === "ACTIVE" && !row.email) {
        const { data: existing } = await admin.from("profiles").select("user_id").eq("employee_id", row.employee_id).maybeSingle();
        if (!existing) throw new Error(`Email is required for a new active employee: ${row.employee_id}`);
      }
      if (row.email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(row.email)) throw new Error(`Invalid email for ${row.employee_id}`);
    }

    if (mode === "demo") {
      const { data: existingDemo, error: demoReadError } = await admin.from("demo_employees").select("employee_id");
      if (demoReadError) throw new Error("Demo table is not ready. Run the demo setup SQL first: " + demoReadError.message);
      const oldIds = new Set((existingDemo || []).map((p: any) => String(p.employee_id).toLowerCase()));
      const demoRows = rows.map((row: any) => ({
        employee_id: row.employee_id,
        employee_name: row.employee_name,
        role: row.role,
        region: row.region,
        area: row.area,
        db_point: row.db_point,
        db_name: row.db_name,
        db_code: row.db_code,
        mobile_number: row.mobile_number,
        status: row.status || "ACTIVE",
        is_demo: true,
        updated_at: new Date().toISOString(),
      }));
      const { error: demoSaveError } = await admin.from("demo_employees").upsert(demoRows, { onConflict: "employee_id" });
      if (demoSaveError) throw demoSaveError;
      const created = demoRows.filter((r: any) => !oldIds.has(r.employee_id.toLowerCase())).length;
      return reply({ success: true, mode, results: { created, updated: demoRows.length - created, inactivated: 0, unchanged: 0 }, message: "Demo employees saved separately. No Auth users or email invitations were created." });
    }

    const results = { created: 0, updated: 0, inactivated: 0, unchanged: 0, errors: [] as string[] };
    const { data: existingProfiles, error: listError } = await admin.from("profiles")
      .select("user_id,employee_id,employee_name,role,region,area,db_point,db_name,db_code,mobile_number,is_active");
    if (listError) throw listError;
    const byEmployee = new Map((existingProfiles || []).map((p: any) => [String(p.employee_id).toLowerCase(), p]));

    for (const row of rows) {
      const old: any = byEmployee.get(row.employee_id.toLowerCase());
      const active = row.status ? row.status === "ACTIVE" : (mode === "full" ? true : (old?.is_active ?? true));
      if (!active && !old) { results.unchanged++; continue; }

      let userId = old?.user_id;
      if (!old && active) {
        if (!row.email) throw new Error(`Email is required to invite new employee ${row.employee_id}.`);
        const { data: authUsers, error: usersError } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 });
        if (usersError) throw usersError;
        const existingAuthUser = authUsers.users.find((u) => u.email?.toLowerCase() === row.email);
        if (existingAuthUser) {
          userId = existingAuthUser.id;
        } else {
          const { data: invited, error: inviteError } = await admin.auth.admin.inviteUserByEmail(row.email, {
            data: { employee_id: row.employee_id, employee_name: row.employee_name },
          });
          if (inviteError) throw new Error(`Auth invite failed for ${row.employee_id}: ${inviteError.message}`);
          userId = invited.user?.id;
          if (!userId) throw new Error(`Auth user was not returned for ${row.employee_id}.`);
        }
      } else if (old && row.email) {
        const { data: authUser, error: getUserError } = await admin.auth.admin.getUserById(userId);
        if (getUserError) throw getUserError;
        if (authUser.user?.email?.toLowerCase() !== row.email) {
          throw new Error(`Email mismatch for existing Employee ID ${row.employee_id}. Update Auth email separately before importing.`);
        }
      }

      const profile = {
        user_id: userId,
        employee_id: row.employee_id,
        employee_name: row.employee_name,
        role: row.role,
        region: row.region ?? old?.region ?? null,
        area: row.area ?? old?.area ?? null,
        db_point: row.db_point ?? old?.db_point ?? null,
        db_name: row.db_name ?? old?.db_name ?? null,
        db_code: row.db_code ?? old?.db_code ?? null,
        mobile_number: row.mobile_number ?? old?.mobile_number ?? null,
        is_active: active,
        updated_at: new Date().toISOString(),
      };
      const { error: saveError } = await admin.from("profiles").upsert(profile, { onConflict: "user_id" });
      if (saveError) throw new Error(`Profile save failed for ${row.employee_id}: ${saveError.message}`);
      if (!old && active) results.created++;
      else if (old && old.is_active !== active) {
        if (!active) results.inactivated++; else results.updated++;
      } else if (old) results.updated++;
    }

    if (mode === "full") {
      const present = new Set(rows.map((r: any) => String(r.employee_id).toLowerCase()));
      for (const p of existingProfiles || []) {
        if (p.role !== "ADMIN" && p.is_active && !present.has(String(p.employee_id).toLowerCase())) {
          const { error } = await admin.from("profiles").update({ is_active: false, updated_at: new Date().toISOString() }).eq("user_id", p.user_id);
          if (error) throw new Error(`Could not deactivate missing employee ${p.employee_id}: ${error.message}`);
          results.inactivated++;
        }
      }
    }
    return reply({ success: true, mode, results, message: "Employee import completed. Existing payment and audit history was not deleted." });
  } catch (error) {
    return reply({ error: error instanceof Error ? error.message : String(error) }, 400);
  }
});
