// Migrador temporário: aplica os .sql embutidos, em ordem, cada um numa transação.
// Protegido por token de uso único; depois é substituído por um stub que só responde 410.
import postgres from "npm:postgres@3.4.4";

const TOKEN = Deno.env.get("MIGRADOR_TOKEN_INLINE") ?? "__TOKEN__";

Deno.serve(async (req) => {
  if (req.headers.get("x-migrador") !== TOKEN) return new Response("nope", { status: 403 });
  const { arquivos } = await req.json() as { arquivos: string[] };
  const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { max: 1, prepare: false });
  const log: unknown[] = [];
  try {
    await sql`create schema if not exists supabase_migrations`;
    await sql`create table if not exists supabase_migrations.schema_migrations (version text primary key, statements text[], name text)`;
    for (const nome of arquivos) {
      const versao = nome.split("_")[0];
      const ja = await sql`select 1 from supabase_migrations.schema_migrations where version = ${versao}`;
      if (ja.length) { log.push({ nome, status: "ja_aplicada" }); continue; }
      const texto = await Deno.readTextFile(new URL(`./sql/${nome}`, import.meta.url));
      try {
        await sql.begin(async (tx) => {
          await tx.unsafe(texto);
          await tx`insert into supabase_migrations.schema_migrations(version, name, statements) values (${versao}, ${nome.replace(/\.sql$/, "")}, ${[texto]})`;
        });
        log.push({ nome, status: "ok" });
      } catch (e) {
        log.push({ nome, status: "erro", erro: String((e as Error).message ?? e) });
        break;
      }
    }
  } finally {
    await sql.end();
  }
  return new Response(JSON.stringify(log), { headers: { "content-type": "application/json" } });
});
