(function () {
  const C = window.YL_CONFIG;
  if (!C) return;
  const $ = (id) => document.getElementById(id);
  const short = (s, n = 4) => s.slice(0, n) + "…" + s.slice(-4);
  const exTx = (sig) => "https://explorer.solana.com/tx/" + sig;

  // ----- addresses & links -----
  const setLink = (id, href, text) => {
    const el = $(id);
    if (!el) return;
    el.href = href;
    if (text) el.textContent = text;
  };
  setLink("aProgram", C.links.explorerProgram, C.program);
  setLink("aMint", C.links.explorerMint, C.mint);
  setLink("aPresale", C.links.explorerPresale, C.presale);
  setLink("tProgram", C.links.explorerProgram, C.program);
  $("tHash").textContent = C.buildHash;
  $("tSize").textContent = C.programSize + " bytes · slot " + C.deploySlot;
  ["linkPresale", "linkPresale2", "fPresale"].forEach((id) => setLink(id, C.links.presale));
  ["linkRepo", "fRepo"].forEach((id) => setLink(id, C.links.repo));
  ["linkProof", "fProof"].forEach((id) => setLink(id, C.links.proofPage));
  setLink("linkPresaleProof", C.links.presaleProof);
  setLink("linkDoc", C.links.fairLaunchDoc);
  setLink("fDoc", C.links.fairLaunchDoc);
  setLink("linkThreat", C.links.threatModel);
  setLink("fThreat", C.links.threatModel);
  setLink("fAudit", C.links.auditDoc);
  setLink("fToken", C.links.tokenPage);
  setLink("fX", C.links.x);

  document.querySelectorAll("[data-bounty]").forEach((el) => {
    const b = C.bounties[Number(el.dataset.bounty)];
    if (!b) return;
    const field = el.dataset.field;
    if (field === "vault") {
      el.href = "https://leanclient.app/bounties/" + b.vault;
      el.textContent = short(b.vault, 5);
      el.title = b.vault;
    } else if (field === "tx") {
      el.href = exTx(b.tx);
      el.textContent = short(b.tx, 5);
      el.title = b.tx;
    } else if (field === "verdict") {
      el.href = exTx(b.tx);
      el.textContent = short(b.verdict, 5);
      el.title = "verdict " + b.verdict;
    }
  });

  // ----- copy buttons -----
  document.querySelectorAll("[data-copy]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const text = $(btn.dataset.copy)?.textContent ?? "";
      const prev = btn.textContent;
      try {
        if (navigator.clipboard && window.isSecureContext) await navigator.clipboard.writeText(text);
        else {
          const ta = document.createElement("textarea");
          ta.value = text; ta.style.position = "fixed"; ta.style.opacity = "0";
          document.body.appendChild(ta); ta.select(); document.execCommand("copy"); ta.remove();
        }
        btn.textContent = lang === "en" ? "copied" : "copiado";
      } catch {
        btn.textContent = "✗";
      }
      setTimeout(() => { btn.textContent = prev; }, 1400);
    });
  });

  // ----- language -----
  let lang = localStorage.getItem("yl-lang") || "es";
  const T = {
    es: {
      title: "Yield Lean — yield farming verificable en Solana",
      copy: "copiar",
      phaseNotice: "Anunciado — abre el 21 dic 2026, 16:00 UTC",
      phaseOpen: "Abierto — participa antes del 28 dic 2026, 16:00 UTC",
      phaseClosed: "Cerrado — pendiente de Finalize (refunds desde el 30 dic 16:00 UTC)",
      phaseRefund: "Refunds abiertos desde el 30 dic 2026, 16:00 UTC",
      pillNotice: "upcoming", pillOpen: "live", pillClosed: "closed", pillRefund: "refund",
      subNotice: "Raise 20–50 SOL · límite 1 SOL por wallet · ventana de 7 días",
      subOpen: "First-come · límite 1 SOL por wallet aplicado on-chain",
      subClosed: "El settlement se hace en la página del presale (dos pasos)",
      subRefund: "Si no se finalizó a tiempo, reclama tu SOL en la página del presale",
      cd: (p) => ({ notice: "Abre en", open: "Cierra en", closed: "Cerrado", refund: "Refunds" }[p])
    },
    en: {
      title: "Yield Lean — verifiable yield farming on Solana",
      copy: "copy",
      phaseNotice: "Announced — opens 21 Dec 2026, 16:00 UTC",
      phaseOpen: "Live — contribute before 28 Dec 2026, 16:00 UTC",
      phaseClosed: "Closed — awaiting Finalize (refunds from 30 Dec 16:00 UTC)",
      phaseRefund: "Refunds open from 30 Dec 2026, 16:00 UTC",
      pillNotice: "upcoming", pillOpen: "live", pillClosed: "closed", pillRefund: "refund",
      subNotice: "Raise 20–50 SOL · 1 SOL limit per wallet · 7-day window",
      subOpen: "First-come · 1 SOL limit per wallet enforced on-chain",
      subClosed: "Settlement is done on the presale page (two steps)",
      subRefund: "If not finalized in time, claim your SOL on the presale page",
      cd: (p) => ({ notice: "Opens in", open: "Closes in", closed: "Closed", refund: "Refunds" }[p])
    }
  };

  function applyLang(next) {
    lang = next;
    localStorage.setItem("yl-lang", lang);
    document.documentElement.lang = lang;
    document.title = T[lang].title;
    $("langEs").classList.toggle("active", lang === "es");
    $("langEn").classList.toggle("active", lang === "en");
    document.querySelectorAll("[data-en]").forEach((el) => {
      if (el.dataset.es === undefined) el.dataset.es = el.innerHTML;
      el.innerHTML = lang === "en" ? el.dataset.en : el.dataset.es;
    });
    document.querySelectorAll("[data-copy]").forEach((b) => { if (!b.dataset.busy) b.textContent = T[lang].copy; });
    renderPhase();
  }
  $("langEs").addEventListener("click", () => applyLang("es"));
  $("langEn").addEventListener("click", () => applyLang("en"));

  // ----- countdown & phase -----
  const opens = new Date(C.opens).getTime();
  const closes = new Date(C.closes).getTime();
  const refunds = new Date(C.refunds).getTime();
  const pad = (n) => String(Math.floor(n)).padStart(2, "0");

  function currentPhase(now) {
    if (now < opens) return "notice";
    if (now < closes) return "open";
    if (now < refunds) return "closed";
    return "refund";
  }
  function renderPhase() {
    const now = Date.now();
    const phase = currentPhase(now);
    const t = T[lang];
    const pill = $("phasePill");
    pill.textContent = t["pill" + phase.charAt(0).toUpperCase() + phase.slice(1)];
    pill.className = "pill " + (phase === "open" ? "ok" : phase === "notice" ? "warn" : "");
    $("phaseText").textContent = t["phase" + phase.charAt(0).toUpperCase() + phase.slice(1)];
    $("phaseSub").textContent = t["sub" + phase.charAt(0).toUpperCase() + phase.slice(1)];
    const label = document.getElementById("cdLabel");
    let target = phase === "notice" ? opens : phase === "open" ? closes : phase === "closed" ? refunds : 0;
    const diff = Math.max(0, target - now);
    $("cdD").textContent = pad(diff / 86400000);
    $("cdH").textContent = pad((diff % 86400000) / 3600000);
    $("cdM").textContent = pad((diff % 3600000) / 60000);
    $("cdS").textContent = pad((diff % 60000) / 1000);
    document.querySelectorAll("#countdown span").forEach((s, i) => {
      if (phase === "refund") { s.textContent = ""; return; }
      const base = i === 0 ? (lang === "en" ? "days" : "días") : i === 1 ? (lang === "en" ? "hours" : "horas") : i === 2 ? "min" : (lang === "en" ? "sec" : "seg");
      s.textContent = base;
    });
    document.querySelectorAll("#countdown b").forEach((b) => { b.textContent = phase === "refund" ? "00" : b.textContent; });
    if (label) label.textContent = t.cd(phase);
  }

  applyLang(lang);
  renderPhase();
  setInterval(renderPhase, 1000);
})();
