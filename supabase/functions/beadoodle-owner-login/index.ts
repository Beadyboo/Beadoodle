const allowedOrigin = "https://beadyboo.github.io";
const corsHeaders = {
  "Access-Control-Allow-Origin": allowedOrigin,
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

Deno.serve(async (request) => {
  const origin = request.headers.get("origin");
  if (origin && origin !== allowedOrigin) {
    return new Response(JSON.stringify({ message: "Origin not allowed." }), {
      status: 403,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") {
    return new Response(JSON.stringify({ message: "Method not allowed." }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
  try {
    const { username, password } = await request.json();
    const expectedUsername = Deno.env.get("BEADOODLE_OWNER_USERNAME") || "Beadoodle";
    const ownerEmail = Deno.env.get("BEADOODLE_OWNER_EMAIL");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const keyBundle = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") || "{}");
    const anonKey = keyBundle.default || Object.values(keyBundle)[0];
    if (!ownerEmail || !supabaseUrl || !anonKey) throw new Error("Seller sign-in is not configured yet.");
    if (String(username || "").trim().toLowerCase() !== expectedUsername.toLowerCase()) {
      return new Response(JSON.stringify({ message: "Username or password is incorrect." }), {
        status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (typeof password !== "string" || password.length < 1 || password.length > 1024) {
      return new Response(JSON.stringify({ message: "Enter your password." }), {
        status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const authResponse = await fetch(`${supabaseUrl.replace(/\/$/, "")}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: anonKey, "Content-Type": "application/json" },
      body: JSON.stringify({ email: ownerEmail, password }),
    });
    const result = await authResponse.json();
    if (!authResponse.ok) {
      return new Response(JSON.stringify({ message: "Username or password is incorrect." }), {
        status: authResponse.status, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    return new Response(JSON.stringify(result), {
      status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (error) {
    return new Response(JSON.stringify({ message: error instanceof Error ? error.message : "Sign-in failed." }), {
      status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});