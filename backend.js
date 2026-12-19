/* Beadoodle Supabase REST adapter. Table access is restricted by supabase-schema.sql RLS. */
(() => {
  const cfg = window.BEADOODLE_SUPABASE || {};
  const root = String(cfg.url || "").replace(/\/$/, "");
  const key = String(cfg.anonKey || "");
  const ready = /^https:\/\/.+\.supabase\.co$/.test(root) && key.length > 20;
  const sessionKey = "beadoodle_owner_session_v1";
  const readSession = () => { try { return JSON.parse(sessionStorage.getItem(sessionKey) || "null"); } catch { return null; } };
  const writeSession = value => sessionStorage.setItem(sessionKey, JSON.stringify(value));
  async function ownerSession() {
    let session = readSession();
    if (!session?.access_token) throw new Error("Please sign in to the Seller Centre.");
    if (session.refresh_token && session.expires_at && session.expires_at * 1000 < Date.now() + 60000) {
      const response = await fetch(`${root}/auth/v1/token?grant_type=refresh_token`, { method: "POST", headers: { apikey: key, "Content-Type": "application/json" }, body: JSON.stringify({ refresh_token: session.refresh_token }) });
      const data = await response.json();
      if (!response.ok) { sessionStorage.removeItem(sessionKey); throw new Error(data.msg || data.message || "Your session expired. Please sign in again."); }
      writeSession(data);
      session = data;
    }
    return session;
  }
  async function request(path, { method = "GET", body, owner = false, prefer } = {}) {
    if (!ready) throw new Error("Online order storage is not configured yet.");
    const session = owner ? await ownerSession() : null;
    const headers = { apikey: key, Authorization: `Bearer ${session?.access_token || key}` };
    if (body !== undefined) headers["Content-Type"] = "application/json";
    if (prefer) headers.Prefer = prefer;
    const response = await fetch(`${root}/rest/v1/${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
    const text = await response.text();
    if (!response.ok) {
      let message = text;
      try { message = JSON.parse(text).message || JSON.parse(text).error_description || text; } catch {}
      throw new Error(message || `Supabase returned ${response.status}.`);
    }
    return text ? JSON.parse(text) : null;
  }
  window.beadoodleBackend = {
    ready,
    configured: () => ready,
    signedIn: () => Boolean(readSession()?.access_token),
    async signIn(username, password) {
      if (!ready) throw new Error("Add your Supabase project settings first.");
      const response = await fetch(`${root}/functions/v1/beadoodle-owner-login`, { method: "POST", headers: { apikey: key, "Content-Type": "application/json" }, body: JSON.stringify({ username, password }) });
      const data = await response.json();
      if (!response.ok) throw new Error(data.msg || data.message || data.error_description || "Sign-in failed.");
      writeSession(data);
    },
    signOut() { sessionStorage.removeItem(sessionKey); },
    listPublicProducts() { return request("products?select=*&status=eq.Active&order=created.desc"); },
    listOwnerProducts() { return request("products?select=*&order=created.desc", { owner: true }); },
    listOrders() { return request("orders?select=*&order=created.desc", { owner: true }); },
    addOrder(order) { return request("orders", { method: "POST", body: order, prefer: "return=minimal" }); },
    upsertOrder(order) { return request("orders?on_conflict=id", { method: "POST", body: order, owner: true, prefer: "resolution=merge-duplicates,return=minimal" }); },
    async deleteOrder(id) {
      const deleted = await request(`orders?id=eq.${encodeURIComponent(id)}&stock_deducted=is.false&select=id`, {
        method: "DELETE", owner: true, prefer: "return=representation"
      });
      if (deleted?.length !== 1) throw new Error("Order was not deleted. Check Seller Centre permissions and stock status.");
    },
    updateOrder(id, changes) { return request(`orders?id=eq.${encodeURIComponent(id)}`, { method: "PATCH", body: changes, owner: true, prefer: "return=minimal" }); },
    upsertProduct(product) { return request("products?on_conflict=id", { method: "POST", body: product, owner: true, prefer: "resolution=merge-duplicates,return=minimal" }); }
  };
})();
