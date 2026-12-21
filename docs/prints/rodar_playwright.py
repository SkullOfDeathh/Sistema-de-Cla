"""Playwright: abre o PWA (modo demo e modo real sem rede) em 360/390/420px, tira prints e coleta erros de console."""
import sys, json, os
from playwright.sync_api import sync_playwright

BASE = os.environ.get("BASE", "http://localhost:8765/")
SAIDA = os.environ.get("SAIDA", "/tmp/teste/prints")
os.makedirs(SAIDA, exist_ok=True)
SUPA_UMD = "/tmp/vendor/package/dist/umd/supabase.js"

LOCAL = {"@supabase/supabase-js": "/tmp/vendor/package", "tesseract.js": "/tmp/vendor/tjs/package", "tesseract.js-core": "/tmp/vendor/tcore/package", "@tesseract.js-data/eng": "/tmp/vendor/teng/package"}
import re, mimetypes
def jsdelivr(route):
    m = re.match(r"https://cdn.jsdelivr.net/npm/(@[^/]+/[^@/]+|[^@/]+)@[^/]+/?(.*)$", route.request.url)
    if not m or m.group(1) not in LOCAL:
        return route.fulfill(status=404, body="nao")
    caminho = os.path.join(LOCAL[m.group(1)], m.group(2).split("?")[0])
    if not os.path.isfile(caminho):
        return route.fulfill(status=404, body="nao")
    tipo = "application/wasm" if caminho.endswith(".wasm") else (mimetypes.guess_type(caminho)[0] or "application/octet-stream")
    if caminho.endswith(".js"): tipo = "application/javascript"
    route.fulfill(status=200, content_type=tipo, path=caminho, headers={"Access-Control-Allow-Origin": "*"})

def preparar(page, erros, rotulo):
    def con(msg):
        if msg.type in ("error",) and not ("Failed to load resource" in msg.text and rotulo.startswith("real")):
            erros.append(f"[{rotulo}] console.{msg.type}: {msg.text}")
    page.on("console", con)
    page.on("pageerror", lambda e: erros.append(f"[{rotulo}] pageerror: {e}"))
    # rede externa bloqueada no sandbox: fontes viram CSS vazio; supabase-js vem do pacote npm local
    page.route("https://fonts.googleapis.com/**", lambda r: r.fulfill(status=200, content_type="text/css", body=""))
    page.route("https://cdn.jsdelivr.net/**", jsdelivr)

def main():
    cenarios = json.loads(sys.argv[1])
    larguras = [int(x) for x in os.environ.get("LARGURAS", "360,390,420").split(",")]
    erros = []
    with sync_playwright() as p:
        b = p.chromium.launch(headless=True)
        for w in larguras:
            for c in cenarios:
                ctx = b.new_context(viewport={"width": w, "height": 800}, device_scale_factor=1, has_touch=True, is_mobile=True)
                page = ctx.new_page()
                rot = f"{c['nome']}@{w}"
                preparar(page, erros, rot)
                if c.get("rotas_supabase"):
                    page.route("https://povnptjxzuaprnuklyhb.supabase.co/**", lambda r: r.fulfill(status=c.get("status", 404), content_type="application/json", body=json.dumps({"code": "PGRST205", "message": "Could not find the table 'public.clas' in the schema cache"})))
                page.goto(BASE + c["url"])
                page.wait_for_timeout(c.get("espera", 900))
                for passo in c.get("passos", []):
                    tipo = passo[0]
                    if tipo == "clicar": page.click(passo[1])
                    elif tipo == "preencher": page.fill(passo[1], passo[2])
                    elif tipo == "ir": page.evaluate(f"location.hash = {json.dumps(passo[1])}")
                    elif tipo == "botao": page.get_by_role("button", name=passo[1], exact=True).first.click()
                    elif tipo == "marcar": page.check(passo[1])
                    elif tipo == "texto":
                        if passo[1] not in page.inner_text("main"): erros.append(f"[{rot}] faltou texto: {passo[1]!r} em {page.url}")
                    elif tipo == "esperar": page.wait_for_timeout(passo[1])
                    elif tipo == "print":
                        page.wait_for_timeout(400)
                        page.screenshot(path=f"{SAIDA}/{passo[1]}-{w}.png", full_page=True)
                    elif tipo == "arquivo": page.set_input_files(passo[1], passo[2])
                    elif tipo == "checar":
                        sw = page.evaluate("document.documentElement.scrollWidth")
                        if sw > w: erros.append(f"[{rot}] transborda: scrollWidth={sw} > {w} em {page.url}")
                        pequenos = page.evaluate("""() => Array.from(document.querySelectorAll('a,button,input,select,textarea,summary')).filter(e => { const r = e.getBoundingClientRect(); const st = getComputedStyle(e); return r.width>0 && r.height>0 && st.visibility!=='hidden' && (r.height < 44 && !(e.type==='checkbox') && !e.classList.contains('pular') && !(e.tagName==='A' && e.closest('p'))); }).map(e => (e.tagName+'.'+e.className+':'+(e.textContent||e.name||'').trim().slice(0,30)+' h='+Math.round(e.getBoundingClientRect().height)))""")
                        for x in pequenos: erros.append(f"[{rot}] alvo<44px: {x} em {page.url}")
                if c.get("print_final"):
                    page.wait_for_timeout(400)
                    page.screenshot(path=f"{SAIDA}/{c['print_final']}-{w}.png", full_page=True)
                ctx.close()
        b.close()
    print("\n".join(sorted(set(erros))) if erros else "SEM ERROS")

main()
