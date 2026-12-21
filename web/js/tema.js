// Tema por clã: clas.tema (jsonb) → variáveis CSS. Arquivos (logo, ícones, manifest) em web/temas/<slug>/.
// Formato aceito de clas.tema: { fundo, superficie, texto, destaque, logo, nome_curto } — cores em #rrggbb.
// Valores fora do formato são ignorados (sem injeção de CSS).

const HEX = /^#[0-9a-f]{6}$/i;
const ARQ = /^[a-z0-9][a-z0-9._-]{0,60}$/i;

function rgb(hex) { return [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)); }
function lum([r, g, b]) {
  const f = (c) => { c /= 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
}
export function contraste(a, b) {
  const [l1, l2] = [lum(rgb(a)), lum(rgb(b))].sort((x, y) => y - x);
  return (l1 + 0.05) / (l2 + 0.05);
}
function paraHex([r, g, b]) { return "#" + [r, g, b].map((c) => Math.round(c).toString(16).padStart(2, "0")).join(""); }
function misturar(a, b, t) { const A = rgb(a), B = rgb(b); return paraHex(A.map((c, i) => c + (B[i] - c) * t)); }

/** Clareia a cor de destaque até ter contraste AA (4.5) como texto sobre o fundo. */
export function destaqueLegivel(destaque, fundo) {
  let c = destaque;
  for (let t = 0; t <= 1 && contraste(c, fundo) < 4.5; t += 0.05) c = misturar(destaque, "#ffffff", t);
  return c;
}

export const MODOS = ["escuro", "claro"];

/** Liga o modo (escuro/claro) no <html>. As cores de cada modo ficam no CSS. */
export function aplicarModo(modo) {
  const m = MODOS.includes(modo) ? modo : "escuro";
  document.documentElement.dataset.tema = m;
  return m;
}

export function aplicarTema(cla, slug) {
  const tema = (cla && cla.tema) || {};
  const raiz = document.documentElement.style;
  const modo = aplicarModo(cla?.config?.tema_modo);
  const claro = modo === "claro";
  // No claro, as superfícies vêm do CSS; o clã só escolhe o azul de destaque.
  const fundo = claro ? "#F3F5F9" : (HEX.test(tema.fundo || "") ? tema.fundo : "#070708");
  const destaque = HEX.test(tema.destaque || "") ? tema.destaque : "#077DFC";
  for (const v of ["--fundo", "--superficie", "--superficie-2", "--superficie-3", "--texto", "--destaque", "--destaque-texto", "--destaque-fundo", "--sobre-destaque"]) raiz.removeProperty(v);
  if (!claro) {
    raiz.setProperty("--fundo", fundo);
    raiz.setProperty("--destaque", destaque);
    raiz.setProperty("--destaque-texto", destaqueLegivel(destaque, fundo));
    raiz.setProperty("--destaque-fundo", `${destaque}29`);
    raiz.setProperty("--sobre-destaque", contraste("#ffffff", destaque) >= 4.5 ? "#ffffff" : "#0b0b0d");
    if (HEX.test(tema.superficie || "")) {
      raiz.setProperty("--superficie", tema.superficie);
      raiz.setProperty("--superficie-2", misturar(tema.superficie, "#ffffff", 0.04));
      raiz.setProperty("--superficie-3", misturar(tema.superficie, "#ffffff", 0.09));
    }
    if (HEX.test(tema.texto || "")) raiz.setProperty("--texto", tema.texto);
  }

  const pasta = ARQ.test(slug || "") ? `temas/${slug}` : "temas/lobo";
  const logo = logoDoCla(cla, slug);
  const img = document.getElementById("logo-cla");
  if (img) img.src = logo;
  document.getElementById("link-favicon")?.setAttribute("href", `${pasta}/favicon-64.png`);
  document.getElementById("link-apple")?.setAttribute("href", `${pasta}/apple-touch-icon.png`);
  document.getElementById("link-manifest")?.setAttribute("href", `${pasta}/manifest.json`);
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", fundo);

  const nome = (cla && (tema.nome_curto || cla.nome)) || "Clã";
  const el = document.getElementById("nome-cla");
  if (el) el.textContent = nome;
  document.title = nome;
  return { logo, nome };
}

export function logoDoCla(cla, slug) {
  const tema = (cla && cla.tema) || {};
  const pasta = ARQ.test(slug || "") ? `temas/${slug}` : "temas/lobo";
  const claro = (cla?.config?.tema_modo || document.documentElement.dataset.tema) === "claro";
  const arquivo = claro ? (tema.logo_claro || tema.logo) : (tema.logo_escuro || tema.logo);
  return ARQ.test(arquivo || "") ? `${pasta}/${arquivo}` : `${pasta}/logo.png`;
}
