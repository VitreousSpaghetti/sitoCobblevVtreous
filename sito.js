// Pagine a sezioni: se ne vede una alla volta, scelta dall'indirizzo (#ancora). Senza questo script si vedono tutte, una sotto l'altra.
const sezioni = [...document.querySelectorAll(".sez")], menu = [...document.querySelectorAll(".sezioni a")];
const cerca = document.getElementById("cerca"), voci = [...document.querySelectorAll(".q[data-k]")];
let attiva;

const VUOTE = new Set("ad al alla ai in ho mio riesco voglio vorrei posso che chi come con cosa cui dei del della delle dove gli hanno il io la le lo mi mia mie miei mio nel nella non per perche piu qual quale quali quando quanto questa questo se si sono sta sto su sul tra un una uno the pokemon".split(" "));
// senza accenti e senza vocale finale: "leggendario" trova "leggendari"
const parole = s => s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").split(/[^a-z0-9]+/)
  .filter(p => p && !VUOTE.has(p)).map(p => p.length > 4 ? p.replace(/[aeiou]+$/, "") : p);
const conta = (chiavi, testo) => chiavi.filter(c => testo.some(p => p === c || (c.length > 2 && p.startsWith(c)))).length;
const indice = voci.map(v => [parole(v.querySelector("h3").textContent + " " + v.dataset.k), parole(v.textContent)]);
function trova(testo) {
  const chiavi = parole(testo);
  if (!chiavi.length) return testo.trim() ? [] : voci;
  for (const campo of [0, 1]) {
    const punti = indice.map(x => conta(chiavi, x[campo])), max = Math.max(...punti);
    if (max) return voci.filter((_, i) => punti[i] === max);
  }
  return [];
}

// testo vuoto: tutte le domande della sezione attiva; altrimenti solo quelle trovate, da tutte le sezioni
function filtra(testo) {
  const ok = new Set(testo.trim() ? trova(testo) : voci), cercando = Boolean(testo.trim());
  for (const v of voci) v.hidden = !ok.has(v);
  for (const e of document.querySelectorAll(".indice")) e.hidden = cercando;
  document.getElementById("vuoto").hidden = ok.size > 0;
  document.getElementById("quante").textContent = cercando && ok.size ? (ok.size === 1 ? "1 risposta trovata" : ok.size + " risposte trovate") : "";
  if (cercando) { for (const s of sezioni) s.hidden = !s.querySelector(".q:not([hidden])"); segna(null); }
}
const segna = s => menu.forEach(a => s && a.hash === "#" + s.id ? a.setAttribute("aria-current", "true") : a.removeAttribute("aria-current"));

function mostra(primaVolta) {
  const el = document.getElementById(decodeURIComponent(location.hash.slice(1)));
  const testo = !location.hash && cerca ? new URLSearchParams(location.search).get("q") || "" : "";
  if (cerca) { cerca.value = testo; filtra(testo); }
  if (testo) return;
  attiva = el?.closest(".sez") || (el && attiva) || sezioni[0];
  for (const s of sezioni) s.hidden = s !== attiva;
  segna(attiva);
  if (el) {
    for (let d = el.closest("details"); d; d = d.parentElement.closest("details")) d.open = true;
    el.scrollIntoView({ behavior: "instant" });
    if (el === attiva) el.querySelector("h2").focus({ preventScroll: true }); // chi usa lettore di schermo o tastiera riparte dal titolo
  } else if (!primaVolta) scrollTo({ top: 0, behavior: "instant" });
}

if (sezioni.length) {
  for (const s of sezioni) s.querySelector("h2").tabIndex = -1;
  document.documentElement.classList.add("js");
  mostra(true);
  addEventListener("hashchange", () => mostra());
  // un link all'ancora già nell'indirizzo non fa scattare hashchange
  addEventListener("click", e => { const a = e.target.closest?.('a[href^="#"]'); if (a && a.hash === location.hash) { e.preventDefault(); mostra(); } });
  cerca?.addEventListener("input", () => {
    history.replaceState(null, "", location.pathname + (cerca.value.trim() ? "?q=" + encodeURIComponent(cerca.value) : ""));
    if (cerca.value.trim()) filtra(cerca.value);
    else { const v = cerca.value; filtra(""); attiva ||= sezioni[0]; for (const s of sezioni) s.hidden = s !== attiva; segna(attiva); cerca.value = v; }
  });
}

// filmati brevi: partono da soli quando si vedono, come una gif; chi ha chiesto meno movimento li avvia a mano
if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
  const occhio = new IntersectionObserver(v => v.forEach(({ target, isIntersecting }) => isIntersecting ? target.play().catch(() => {}) : target.pause()), { threshold: .5 });
  document.querySelectorAll("video[data-gif]").forEach(v => occhio.observe(v));
}
