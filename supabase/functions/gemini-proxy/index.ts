// Supabase Edge Function: gemini-proxy
// Deploy with: supabase functions deploy gemini-proxy
// Required secret: GEMINI_API_KEY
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
    const authHeader = req.headers.get("Authorization") || "";
    const token = authHeader.replace(/^Bearer\s+/i, "");
    if (!token || token === authHeader) return reply({ error: "تسجيل الدخول مطلوب." }, 401);

    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const geminiKey = Deno.env.get("GEMINI_API_KEY");
    if (!url || !anonKey || !serviceKey || !geminiKey) {
      return reply({ error: "إعدادات الخدمة الخلفية غير مكتملة." }, 500);
    }

    const authClient = createClient(url, anonKey, { auth: { persistSession: false } });
    const { data: { user }, error: authError } = await authClient.auth.getUser(token);
    if (authError || !user) return reply({ error: "جلسة الدخول غير صالحة؛ سجّل الدخول مجدداً." }, 401);

    let input: any;
    try { input = await req.json(); } catch { return reply({ error: "صيغة الطلب غير صحيحة." }, 400); }
    const action = input?.action;
    const payload = input?.payload;
    if (!["generateContent", "embedContent", "batchEmbedContents"].includes(action) || !payload || typeof payload !== "object") {
      return reply({ error: "نوع الطلب غير مسموح." }, 400);
    }
    const serialized = JSON.stringify(payload);
    if (serialized.length > 180000) return reply({ error: "حجم الطلب أكبر من الحد المسموح." }, 413);

    const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
    const { data: allowed, error: quotaError } = await admin.rpc("furat_consume_ai_quota", {
      p_user_id: user.id,
      p_daily_limit: 60,
    });
    if (quotaError) {
      console.error("Quota check failed:", quotaError.message);
      return reply({ error: "تعذر التحقق من حصة الاستخدام. يرجى المحاولة لاحقاً." }, 503);
    }
    if (allowed !== true) return reply({ error: "بلغت الحد اليومي المسموح به لهذا الحساب. حاول غداً." }, 429);

    let model = "";
    if (action === "generateContent") {
      model = String(input.model || "gemini-3.8-flash");
      if (!/^[a-zA-Z0-9._-]{1,100}$/.test(model)) return reply({ error: "اسم النموذج غير صالح." }, 400);
    } else {
      model = "gemini-embedding-2";
    }

    const endpoint = action === "batchEmbedContents"
      ? `https://generativelanguage.googleapis.com/v1beta/models/${model}:batchEmbedContents`
      : `https://generativelanguage.googleapis.com/v1beta/models/${model}:${action}`;

    const upstream = await fetch(endpoint, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": geminiKey },
      body: serialized,
    });
    const raw = await upstream.text();
    return new Response(raw, {
      status: upstream.status,
      headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (error) {
    console.error("gemini-proxy error:", error);
    return reply({ error: "حدث خطأ داخلي أثناء معالجة الطلب." }, 500);
  }
});
