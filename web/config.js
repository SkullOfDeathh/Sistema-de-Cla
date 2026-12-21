// Mapa hostname → projeto Supabase do clã.
// A chave aqui é a PUBLISHABLE (pública por design: quem protege os dados é a RLS).
// NUNCA coloque service_role ou qualquer segredo neste arquivo.
export const SITES = {
  "lobo-piloto.vercel.app": {
    supabaseUrl: "https://povnptjxzuaprnuklyhb.supabase.co",
    supabaseKey: "sb_publishable_GFIk7EPfY9nxJ1LUU9O45g_q2SQJ0bE",
    slug: "lobo",
  },
};
SITES["cla-piloto.vercel.app"] = SITES["lobo-piloto.vercel.app"];

// Em desenvolvimento (localhost / 127.0.0.1) o clã vem de ?cla=slug.
const LOCAL = {
  lobo: SITES["lobo-piloto.vercel.app"],
};

export function resolverSite(loc = window.location) {
  const host = loc.hostname;
  if (SITES[host]) return SITES[host];
  // prévias da Vercel (cla-piloto-git-<branch>-….vercel.app) usam o mesmo clã
  if (/^cla-piloto-.+\.vercel\.app$/.test(host)) return SITES["cla-piloto.vercel.app"];
  if (host === "localhost" || host === "127.0.0.1" || host.endsWith(".localhost")) {
    const slug = new URLSearchParams(loc.search).get("cla") || "lobo";
    const base = LOCAL[slug] || LOCAL.lobo;
    return { ...base, slug };
  }
  return null;
}
