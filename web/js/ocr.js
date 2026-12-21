// OCR no navegador (Tesseract.js via jsdelivr), carregado SÓ quando usado.
// Regra 4: OCR só pré-preenche. Confiança < 70 → campo volta vazio (preenchimento manual).

const TESSERACT = "https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/tesseract.min.js";
const LANG_PATH = "https://cdn.jsdelivr.net/npm/@tesseract.js-data/eng@1.0.0/4.0.0_best_int";
export const CONFIANCA_MINIMA = 70;

let carregando = null;
function carregarTesseract() {
  if (window.Tesseract) return Promise.resolve(window.Tesseract);
  if (!carregando) {
    carregando = new Promise((ok, falha) => {
      const s = document.createElement("script");
      s.src = TESSERACT;
      s.crossOrigin = "anonymous";
      s.onload = () => ok(window.Tesseract);
      s.onerror = () => { carregando = null; falha(new Error("Leitor de print indisponível. Preenche na mão.")); };
      document.head.appendChild(s);
    });
  }
  return carregando;
}

async function reconhecer(arquivo, aoProgresso) {
  const T = await carregarTesseract();
  const worker = await T.createWorker("eng", 1, {
    langPath: LANG_PATH,
    logger: (m) => { if (aoProgresso && m.status === "recognizing text") aoProgresso(Math.round(m.progress * 100)); },
  });
  try {
    const { data } = await worker.recognize(arquivo);
    return data;
  } finally {
    await worker.terminate();
  }
}

// ---------- análise pura (testável sem navegador) ----------
const PALAVRAS_FORA = /\b(level|nivel|nível|lvl|clan|cl[ãa]|id|uid|server|servidor|exp|xp|online|perfil|profile|kills?|deaths?)\b/i;

function linhasDe(data) {
  return (data?.lines || []).map((l) => ({
    texto: (l.text || "").trim(),
    confianca: Number(l.confidence) || 0,
    palavras: (l.words || []).map((w) => ({ texto: (w.text || "").trim(), confianca: Number(w.confidence) || 0 })),
  })).filter((l) => l.texto);
}

/** data = resultado do Tesseract ({ lines:[{text, confidence, words:[{text, confidence}]}] }) */
export function extrairPerfil(data) {
  const linhas = linhasDe(data);
  let id = null, confId = 0, idxId = -1;
  // 1) "ID: 12345678" explícito
  linhas.forEach((l, i) => {
    if (id) return;
    const m = l.texto.match(/\b(?:id|uid)\s*[:#.]?\s*([0-9A-Z]{1,8}(?:-[0-9A-Z]{1,8}){1,5})\b/i);
    if (m) {
      id = m[1].toUpperCase();
      const w = l.palavras.find((p) => p.texto.includes(m[1]));
      confId = w ? w.confianca : l.confianca;
      idxId = i;
    }
  });
  // 2) senão, uma palavra no formato do ID (ex.: 02-LJ1-GR4)
  if (!id) {
    let melhor = null;
    linhas.forEach((l, i) => l.palavras.forEach((p) => {
      const m = p.texto.toUpperCase().match(/([0-9A-Z]{1,8}(?:-[0-9A-Z]{1,8}){1,5})/);
      if (m && (!melhor || m[1].length > melhor.v.length)) melhor = { v: m[1], c: p.confianca, i };
    }));
    if (melhor) { id = melhor.v; confId = melhor.c; idxId = melhor.i; }
  }
  // Nick: "Nick: X" / "Nome: X" / "Name: X"; senão a linha logo acima do ID; senão a primeira linha com letras.
  let nick = null, confNick = 0;
  for (const l of linhas) {
    const m = l.texto.match(/\b(?:nick|nome|name)\s*[:\-]\s*(.{2,24})$/i);
    if (m) { nick = m[1].trim(); confNick = l.confianca; break; }
  }
  const candidata = (l) => l && /[a-z]/i.test(l.texto) && l.texto.length >= 2 && l.texto.length <= 24 && !PALAVRAS_FORA.test(l.texto);
  if (!nick && idxId > 0 && candidata(linhas[idxId - 1])) { nick = linhas[idxId - 1].texto; confNick = linhas[idxId - 1].confianca; }
  if (!nick) {
    const l = linhas.find(candidata);
    if (l) { nick = l.texto; confNick = l.confianca; }
  }
  const confianca = Math.round(Math.min(id ? confId : 0, nick ? confNick : 0));
  return {
    nick: nick && confNick >= CONFIANCA_MINIMA ? nick : null,
    id: id && confId >= CONFIANCA_MINIMA ? id : null,
    confianca,
    lidos: { nick, id, confNick: Math.round(confNick), confId: Math.round(confId) },
  };
}

/** Números do print de entrega: [{ valor, confianca, contexto }] — só os com confiança ≥ 70. */
export function extrairNumeros(data) {
  const saida = [];
  for (const l of linhasDe(data)) {
    for (const p of l.palavras) {
      const limpo = p.texto.replace(/[.,](?=\d{3}\b)/g, "");
      const m = limpo.match(/^[x×]?([0-9]{1,7})$/i);
      if (m && p.confianca >= CONFIANCA_MINIMA) saida.push({ valor: Number(m[1]), confianca: Math.round(p.confianca), contexto: l.texto });
    }
  }
  const confianca = saida.length ? Math.round(saida.reduce((s, n) => s + n.confianca, 0) / saida.length) : 0;
  return { numeros: saida, confianca };
}

// ---------- API usada pelas telas ----------
export async function lerPerfil(arquivo, aoProgresso) {
  return extrairPerfil(await reconhecer(arquivo, aoProgresso));
}
export async function lerNumeros(arquivo, aoProgresso) {
  return extrairNumeros(await reconhecer(arquivo, aoProgresso));
}

// ---------- utilidades de arquivo ----------
/** SHA-256 do arquivo ORIGINAL (anti-fraude: mesmo print = mesmo hash). */
export async function hashArquivo(arquivo) {
  const buf = await arquivo.arrayBuffer();
  const dig = await crypto.subtle.digest("SHA-256", buf);
  return Array.from(new Uint8Array(dig)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Reduz para JPEG (lado maior ≤ 1600px) antes do upload. */
export async function paraJpeg(arquivo, lado = 1600, qualidade = 0.85) {
  const bmp = await createImageBitmap(arquivo);
  const escala = Math.min(1, lado / Math.max(bmp.width, bmp.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(bmp.width * escala);
  canvas.height = Math.round(bmp.height * escala);
  canvas.getContext("2d").drawImage(bmp, 0, 0, canvas.width, canvas.height);
  bmp.close?.();
  return new Promise((ok, falha) => canvas.toBlob((b) => (b ? ok(b) : falha(new Error("Não deu para ler a imagem."))), "image/jpeg", qualidade));
}

export function caminhoPrint(claId, userId) {
  return `${claId}/${userId}/${Date.now()}.jpg`;
}
