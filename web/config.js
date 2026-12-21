// Mapa hostname → projeto Supabase do clã.
// A chave aqui é a PUBLISHABLE (pública por design: quem protege os dados é a RLS).
// NUNCA coloque service_role ou qualquer segredo neste arquivo.
export const SITES = {
  "dead-piloto.vercel.app": {
    supabaseUrl: "https://povnptjxzuaprnuklyhb.supabase.co",
    supabaseKey: "sb_publishable_GFIk7EPfY9nxJ1LUU9O45g_q2SQJ0bE",
    slug: "dead",
  },
};

// Em desenvolvimento (localhost / 127.0.0.1) o clã vem de ?cla=slug.
const LOCAL = {
  dead: SITES["dead-piloto.vercel.app"],
};

export function resolverSite(loc = window.location) {
  const host = loc.hostname;
  if (SITES[host]) return SITES[host];
  if (host === "localhost" || host === "127.0.0.1" || host.endsWith(".localhost")) {
    const slug = new URLSearchParams(loc.search).get("cla") || "dead";
    const base = LOCAL[slug] || LOCAL.dead;
    return { ...base, slug };
  }
  return null;
}
