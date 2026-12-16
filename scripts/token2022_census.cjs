const fs = require("fs");
const RPC = process.env.RPC_URL || "https://api.mainnet-beta.solana.com";
const TOKEN_2022 = "TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb";
const JUP_URL = process.env.JUP_URL || "https://lite-api.jup.ag/tokens/v2/tag?query=verified";
const OUT = process.argv[2] || "/tmp/token2022-census.json";

async function rpc(body) {
  for (let i = 0; i < 5; i++) {
    try {
      const r = await fetch(RPC, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      const j = await r.json();
      if (j.error) throw new Error(JSON.stringify(j.error));
      return j.result;
    } catch (e) {
      if (i === 4) throw e;
      await new Promise((res) => setTimeout(res, 1500 * (i + 1)));
    }
  }
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const allZero = (b) => b.length === 0 || b.every((x) => x === 0);
const u16 = (b, o) => b.readUInt16LE(o);
const i16 = (b, o) => b.readInt16LE(o);

// Parsea las entradas TLV (tipo u16 LE, longitud u16 LE, valor) desde 166.
function parseExt(data) {
  const exts = [];
  if (data.length < 170 || data[165] !== 1) return exts;
  let off = 166;
  while (off + 4 <= data.length) {
    const type = u16(data, off);
    const len = u16(data, off + 2);
    if (type === 0) break;
    const end = Math.min(data.length, off + 4 + len);
    exts.push({ type, len, value: data.subarray(off + 4, end), truncated: off + 4 + len > data.length });
    off += 4 + len;
    if (exts.length > 64) break;
  }
  return exts;
}

// inertNow: la configuración actual no altera las transferencias normales.
// immutableInert: además no hay autoridad en la extensión que la pueda activar.
function classify(type, v) {
  switch (type) {
    case 1: { // TransferFeeConfig (108 bytes)
      if (v.length < 108) return { inertNow: false, immutableInert: false, active: true, reason: "short-transfer-fee" };
      const bpsOld = u16(v, 88), bpsNew = u16(v, 106);
      const cfgAuth = !allZero(v.subarray(0, 32));
      const wdAuth = !allZero(v.subarray(32, 64));
      const feeZero = bpsOld === 0 && bpsNew === 0;
      return { inertNow: feeZero, immutableInert: feeZero && !cfgAuth, active: !feeZero,
        reason: `fee_bps=${bpsOld}/${bpsNew} cfgAuth=${cfgAuth} wdAuth=${wdAuth}`, authorityCanActivate: feeZero && cfgAuth };
    }
    case 3: { // MintCloseAuthority (32)
      const close = !allZero(v.subarray(0, 32));
      return { inertNow: !close, immutableInert: !close, active: close, reason: `closeAuthority=${close}`, authorityCanActivate: false };
    }
    case 4: { // ConfidentialTransferMint (65)
      if (v.length < 33) return { inertNow: false, immutableInert: false, active: true, reason: "short-confidential" };
      const auth = !allZero(v.subarray(0, 32));
      const auto = v[32] !== 0;
      const auditor = v.length >= 65 ? !allZero(v.subarray(33, 65)) : !allZero(v.subarray(33));
      const inert = !auth && !auto && !auditor;
      return { inertNow: inert, immutableInert: inert, active: !inert,
        reason: `authority=${auth} autoApprove=${auto} auditor=${auditor}`, authorityCanActivate: false };
    }
    case 6: { // DefaultAccountState (1)
      const st = v[0];
      const inert = st === 1;
      return { inertNow: inert, immutableInert: inert, active: !inert, reason: `state=${st}`, authorityCanActivate: false };
    }
    case 10: { // InterestBearingConfig (52)
      if (v.length < 52) return { inertNow: false, immutableInert: false, active: true, reason: "short-interest" };
      const auth = !allZero(v.subarray(0, 32));
      const pre = i16(v, 40), cur = i16(v, 50);
      const inert = pre === 0 && cur === 0;
      return { inertNow: inert, immutableInert: inert && !auth, active: !inert,
        reason: `pre=${pre} current=${cur} rateAuth=${auth}`, authorityCanActivate: inert && auth };
    }
    case 12: { // PermanentDelegate (32)
      const del = !allZero(v.subarray(0, 32));
      return { inertNow: !del, immutableInert: !del, active: del, reason: `delegate=${del}`, authorityCanActivate: false };
    }
    case 14: { // TransferHook (64)
      if (v.length < 64) return { inertNow: false, immutableInert: false, active: true, reason: "short-hook" };
      const auth = !allZero(v.subarray(0, 32));
      const prog = !allZero(v.subarray(32, 64));
      const inert = !prog;
      return { inertNow: inert, immutableInert: inert && !auth, active: prog,
        reason: `program=${prog} authority=${auth}`, authorityCanActivate: inert && auth };
    }
    case 16: { // ConfidentialTransferFeeConfig (>=73)
      const auth = !allZero(v.subarray(0, 32));
      const elg = v.length >= 64 ? !allZero(v.subarray(32, 64)) : false;
      const harvest = v.length >= 65 ? v[64] !== 0 : false;
      const withheldNonZero = v.length > 65 ? !allZero(v.subarray(65)) : false;
      const inert = !auth && !elg && !harvest && !withheldNonZero;
      return { inertNow: inert, immutableInert: inert, active: !inert,
        reason: `authority=${auth} elgamal=${elg} harvest=${harvest} withheld=${withheldNonZero}`, authorityCanActivate: false };
    }
    case 25: { // ScaledUiAmountConfig (56)
      if (v.length < 56) return { inertNow: false, immutableInert: false, active: true, reason: "short-scaled" };
      const auth = !allZero(v.subarray(0, 32));
      const cur = v.readDoubleLE(32), next = v.readDoubleLE(48);
      const inert = cur === 1 && next === 1;
      return { inertNow: inert, immutableInert: inert && !auth, active: !inert,
        reason: `multiplier=${cur} new=${next} authority=${auth}`, authorityCanActivate: inert && auth };
    }
    case 26: { // PausableConfig (33)
      if (v.length < 33) return { inertNow: false, immutableInert: false, active: true, reason: "short-pausable" };
      const auth = !allZero(v.subarray(0, 32));
      const paused = v[32] !== 0;
      const inert = !paused;
      return { inertNow: inert, immutableInert: inert && !auth, active: paused,
        reason: `paused=${paused} authority=${auth}`, authorityCanActivate: inert && auth };
    }
    case 28: { // ConfidentialMintBurn
      const inert = allZero(v);
      return { inertNow: inert, immutableInert: inert, active: !inert,
        reason: inert ? "all-zero" : "nonzero-confidential-supply", authorityCanActivate: false };
    }
    default:
      return { inertNow: false, immutableInert: false, active: true, reason: `unclassified-type-${type}`, authorityCanActivate: false };
  }
}

async function loadJupiter() {
  if (fs.existsSync("/tmp/jup.json")) return JSON.parse(fs.readFileSync("/tmp/jup.json", "utf8"));
  const r = await fetch(JUP_URL);
  if (!r.ok) throw new Error(`Jupiter ${r.status}`);
  const j = await r.json();
  fs.writeFileSync("/tmp/jup.json", JSON.stringify(j));
  return j;
}

(async () => {
  const list = await loadJupiter();
  const t22 = list.filter((x) => x.tokenProgram === TOKEN_2022);
  const rows = [];
  const typesCount = {}, lengthsByType = {}, configCountsByType = {};
  let noExt = 0, allowedOnly = 0, rejectedAny = 0;
  let rejectedAllInertNow = 0, rejectedAllInertImmutable = 0, rejectedHasActive = 0;
  const inertExamples = [];
  for (let i = 0; i < t22.length; i += 100) {
    const batch = t22.slice(i, i + 100);
    const res = await rpc({
      jsonrpc: "2.0", id: 1, method: "getMultipleAccounts",
      params: [batch.map((x) => x.id), { encoding: "base64", commitment: "confirmed" }],
    });
    if (!res || !res.value) throw new Error("respuesta rara");
    for (let k = 0; k < batch.length; k++) {
      const acc = res.value[k];
      const tok = batch[k];
      if (!acc) { rows.push({ mint: tok.id, symbol: tok.symbol, error: "missing" }); continue; }
      const data = Buffer.from(acc.data[0], "base64");
      const ownerOk = acc.owner === TOKEN_2022;
      const exts = parseExt(data);
      const types = exts.map((e) => e.type);
      const bad = exts.filter((e) => !(e.type >= 18 && e.type <= 23));
      if (types.length === 0) noExt++;
      if (types.length > 0 && bad.length === 0) allowedOnly++;
      if (bad.length > 0) rejectedAny++;
      for (const e of exts) {
        typesCount[e.type] = (typesCount[e.type] || 0) + 1;
        (lengthsByType[e.type] ||= {})[e.len] = ((lengthsByType[e.type] || {})[e.len] || 0) + 1;
      }
      const badDetails = bad.map((e) => ({ type: e.type, len: e.len, truncated: e.truncated, ...classify(e.type, e.value) }));
      for (const b of badDetails) {
        const c = (configCountsByType[b.type] ||= { total: 0, inertNow: 0, immutableInert: 0, active: 0, mutableLater: 0 });
        c.total++; if (b.inertNow) c.inertNow++; if (b.immutableInert) c.immutableInert++; if (b.active) c.active++; if (b.inertNow && !b.immutableInert) c.mutableLater++;
      }
      let allInertNow = false, allInertImmutable = false, hasActive = false;
      if (bad.length > 0) {
        allInertNow = badDetails.every((b) => b.inertNow);
        allInertImmutable = badDetails.every((b) => b.immutableInert);
        hasActive = badDetails.some((b) => b.active);
        if (allInertNow) {
          rejectedAllInertNow++;
          if (allInertImmutable) rejectedAllInertImmutable++;
          if (inertExamples.length < 30) inertExamples.push({ mint: tok.id, symbol: tok.symbol, bad: badDetails });
        }
        if (hasActive) rejectedHasActive++;
      }
      rows.push({
        mint: tok.id, symbol: tok.symbol, ownerOk, dataLen: data.length, types,
        acceptedByFarm: types.length === 0 || bad.length === 0,
        ...(bad.length > 0 ? { badDetails, allInertNow, allInertImmutable, hasActive } : {}),
      });
    }
    await sleep(250);
    if (i % 500 === 0) process.stderr.write(`...${i}/${t22.length}\n`);
  }
  const summary = {
    observed: new Date().toISOString(),
    rpc: RPC,
    population: "Jupiter verified token list (" + JUP_URL + ")",
    totalVerifiedTokens: list.length,
    token2022Mints: t22.length,
    token2022ShareOfVerified: +((t22.length / list.length) * 100).toFixed(2),
    mintsWithoutMintExtensions: noExt,
    mintsWithOnlyExtensions18to23: allowedOnly,
    mintsWithAnyExtensionOutside18to23: rejectedAny,
    extensionTypeCounts: typesCount,
    extensionLengthsByType: lengthsByType,
    rejectedMintsConfigSummary: {
      rejected: rejectedAny,
      allBadInertNow: rejectedAllInertNow,
      allBadInertImmutable: rejectedAllInertImmutable,
      hasActiveConfig: rejectedHasActive,
      couldAcceptWithInertConfigPolicy: +((rejectedAllInertNow / rejectedAny) * 100).toFixed(2),
      couldAcceptWithImmutableInertPolicy: +((rejectedAllInertImmutable / rejectedAny) * 100).toFixed(2),
      totalAcceptableInertNow: noExt + allowedOnly + rejectedAllInertNow,
      totalAcceptableImmutableInert: noExt + allowedOnly + rejectedAllInertImmutable,
    },
    configCountsByType,
    inertExamples,
  };
  fs.writeFileSync(OUT, JSON.stringify({ summary, rows }, null, 1));
  console.log(JSON.stringify(summary, null, 2));
})().catch((e) => { console.error(e); process.exit(1); });
