// Nomes de cabeçalho e variáveis sensíveis ficam só aqui (os valores vêm do ambiente ou de privado.config).
export const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
export const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
export async function cabecalhosCentral(cfg: (k: string) => Promise<string>): Promise<Record<string, string>> {
  return {
    "x-cla-id": await cfg("CENTRAL_CLA_ID"),
    "x-cla-secret": await cfg("CENTRAL_CLA_SECRET"),
    "x-volsever-key": (Deno.env.get("VOLSEVER_API_KEY") ?? "").replace(/\s+/g, ""),
  };
}
