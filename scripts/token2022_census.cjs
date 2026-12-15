const fs = require("fs");
const RPC = process.env.RPC_URL || "https://api.mainnet-beta.solana.com";
const TOKEN_2022 = "TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb";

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

function parseExtTypes(data) {
  if (data.length < 170 || data[165] !== 1) return [];
  const types = [];
  let off = 166;
  while (off + 4 <= data.length) {
    const t = data.readUInt16LE(off);
    const l = data.readUInt16LE(off + 2);
    if (t === 0) break;
    types.push(t);
    off += 4 + l;
    if (types.length > 64) break;
  }
  return types;
}

(async () => {
  const list = JSON.parse(fs.readFileSync("/tmp/jup.json", "utf8"));
  const t22 = list.filter((x) => x.tokenProgram === TOKEN_2022);
  const rows = [];
  const typesCount = {};
  let noExt = 0, allowedOnly = 0, rejectedAny = 0, truncatedBad = 0;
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
      const okOwner = acc.owner === TOKEN_2022;
      const types = parseExtTypes(data);
      const badTypes = types.filter((t) => !(t >= 18 && t <= 23));
      if (types.length === 0) noExt++;
      if (types.length > 0 && badTypes.length === 0) allowedOnly++;
      if (badTypes.length > 0) rejectedAny++;
      for (const t of types) typesCount[t] = (typesCount[t] || 0) + 1;
      rows.push({ mint: tok.id, symbol: tok.symbol, ownerOk: okOwner, dataLen: data.length, types, acceptedByFarm: types.length === 0 || badTypes.length === 0 });
    }
    await sleep(250);
    if (i % 500 === 0) process.stderr.write(`...${i}/${t22.length}\n`);
  }
  const summary = {
    observed: new Date().toISOString(),
    rpc: RPC,
    population: "Jupiter verified token list (https://lite-api.jup.ag/tokens/v2/tag?query=verified)",
    totalVerifiedTokens: list.length,
    token2022Mints: t22.length,
    token2022ShareOfVerified: +(t22.length / list.length * 100).toFixed(2),
    mintsWithoutMintExtensions: noExt,
    mintsWithOnlyExtensions18to23: allowedOnly,
    mintsWithAnyExtensionOutside18to23: rejectedAny,
    extensionTypeCounts: typesCount,
  };
  fs.writeFileSync(process.argv[2] || "/tmp/token2022-census.json", JSON.stringify({ summary, rows }, null, 1));
  console.log(JSON.stringify(summary, null, 2));
})().catch((e) => { console.error(e); process.exit(1); });
