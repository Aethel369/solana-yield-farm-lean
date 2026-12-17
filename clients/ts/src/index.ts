// Cliente TypeScript mínimo para YieldFarm (devnet/mainnet).
//
//   npm install && npm run build
//   node dist/index.js demo
//   node dist/index.js show <farm> [--position <position>]
//   node dist/index.js verify <farm>
//   node dist/index.js demo-active   (deja una granja con 2 posiciones activas y owed > 0)
//   node dist/index.js open   --farm-key <path> --stake-mint <pk> --reward-mint <pk> --rate <n> --start <n> --stop <n>
//   node dist/index.js deposit --farm <pk> --position-key <path> --stake-mint <pk> --amount <n>
//   node dist/index.js withdraw|exit --farm <pk> --position-key <path> --stake-mint <pk> --amount <n>
//   node dist/index.js claim  --farm <pk> --position-key <path> --reward-mint <pk>
//   node dist/index.js harvest --farm <pk>
//
// Entorno: RPC_URL (devnet por defecto), PROGRAM_ID, KEYPAIR (billetera que paga y firma).

import {
  Connection,
  Keypair,
  PublicKey,
  SystemProgram,
  Transaction,
  TransactionInstruction,
  sendAndConfirmTransaction,
} from "@solana/web3.js";
import {
  TOKEN_PROGRAM_ID,
  createMint,
  getOrCreateAssociatedTokenAccount,
  mintTo,
} from "@solana/spl-token";
import bs58 from "bs58";
import fs from "fs";
import os from "os";
import path from "path";

const RPC_URL = process.env.RPC_URL ?? "https://api.devnet.solana.com";
const PROGRAM_ID = new PublicKey(
  process.env.PROGRAM_ID ?? "GRdQarykjCwknaiwR22ugo8PQ3V1KJC4cKPPYmhAPigi",
);
const FARM_SIZE = 152;
const POS_SIZE = 104;
const FARM_MAGIC = 0x3130304d52414659n; // "YFARM001" little-endian
const S = (1n << 64n) - 1n; // 2^64 - 1, la escala del acumulador

// ---------------------------------------------------------------- utilidades

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

function loadPayer(): Keypair {
  const file = process.env.KEYPAIR ?? path.join(os.homedir(), ".config/solana/id.json");
  return Keypair.fromSecretKey(Uint8Array.from(JSON.parse(fs.readFileSync(file, "utf8"))));
}

function loadOrCreateKeypair(file: string): Keypair {
  if (fs.existsSync(file)) {
    return Keypair.fromSecretKey(Uint8Array.from(JSON.parse(fs.readFileSync(file, "utf8"))));
  }
  const k = Keypair.generate();
  fs.writeFileSync(file, JSON.stringify(Array.from(k.secretKey)), { mode: 0o600 });
  return k;
}

function flag(args: string[], name: string, required = true): string {
  const i = args.indexOf(`--${name}`);
  const v = i >= 0 ? args[i + 1] : undefined;
  if (!v && required) throw new Error(`falta --${name}`);
  return v ?? "";
}

function pubkey(s: string): PublicKey {
  return new PublicKey(s);
}

function u64(n: bigint | number): Buffer {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt(n));
  return b;
}

function authorityOf(farm: PublicKey): PublicKey {
  return PublicKey.findProgramAddressSync(
    [Buffer.from("farm"), farm.toBuffer()],
    PROGRAM_ID,
  )[0];
}

async function send(
  conn: Connection,
  build: () => TransactionInstruction[],
  signers: Keypair[],
  payer: Keypair,
): Promise<string> {
  let lastErr: unknown;
  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      const tx = new Transaction().add(...build());
      tx.feePayer = payer.publicKey;
      tx.recentBlockhash = (await conn.getLatestBlockhash("confirmed")).blockhash;
      tx.sign(payer, ...signers);
      return await sendAndConfirmTransaction(conn, tx, [payer, ...signers], {
        commitment: "confirmed",
        maxRetries: 3,
      });
    } catch (e) {
      lastErr = e;
      await sleep(1_000 * (attempt + 1));
    }
  }
  throw lastErr;
}

function explorer(sig: string): string {
  const q = RPC_URL.includes("mainnet") ? "" : "?cluster=devnet";
  return `https://explorer.solana.com/tx/${sig}${q}`;
}

// ---------------------------------------------------------------- estado

interface FarmState {
  key: PublicKey;
  bump: number;
  stakeVault: PublicKey;
  rewardVault: PublicKey;
  rate: bigint;
  start: bigint;
  stop: bigint;
  last: bigint;
  accF: bigint;
  accW: bigint;
  total: bigint;
  paid: bigint;
}

function parseFarm(key: PublicKey, d: Buffer): FarmState {
  if (d.length !== FARM_SIZE) throw new Error(`farm con ${d.length} bytes`);
  if (d.readBigUInt64LE(0) !== FARM_MAGIC) throw new Error("la cuenta no es una granja YieldFarm");
  return {
    key,
    bump: d[8],
    stakeVault: new PublicKey(d.subarray(16, 48)),
    rewardVault: new PublicKey(d.subarray(48, 80)),
    rate: d.readBigUInt64LE(80),
    start: d.readBigUInt64LE(88),
    stop: d.readBigUInt64LE(96),
    last: d.readBigUInt64LE(112),
    accF: d.readBigUInt64LE(120),
    accW: d.readBigUInt64LE(128),
    total: d.readBigUInt64LE(136),
    paid: d.readBigUInt64LE(144),
  };
}

async function readFarm(conn: Connection, key: PublicKey): Promise<FarmState> {
  const info = await conn.getAccountInfo(key, "confirmed");
  if (!info) throw new Error(`la granja ${key.toBase58()} no existe`);
  return parseFarm(key, Buffer.from(info.data));
}

interface PosState {
  farm: PublicKey;
  owner: PublicKey;
  amount: bigint;
  markF: bigint;
  markW: bigint;
  rewards: bigint;
}

function parsePos(d: Buffer): PosState {
  if (d.length !== POS_SIZE) throw new Error(`posición con ${d.length} bytes`);
  if (d.readBigUInt64LE(0) === 0n) throw new Error("posición sin inicializar");
  return {
    farm: new PublicKey(d.subarray(8, 40)),
    owner: new PublicKey(d.subarray(40, 72)),
    amount: d.readBigUInt64LE(72),
    markF: d.readBigUInt64LE(80),
    markW: d.readBigUInt64LE(88),
    rewards: d.readBigUInt64LE(96),
  };
}

// ---------------------------------------------------------------- instrucciones

function initIx(
  farm: PublicKey,
  funder: PublicKey,
  funderTok: PublicKey,
  rewardVault: PublicKey,
  rewardMint: PublicKey,
  authority: PublicKey,
  stakeVault: PublicKey,
  bump: number,
  rate: bigint,
  start: bigint,
  stop: bigint,
): TransactionInstruction {
  return new TransactionInstruction({
    programId: PROGRAM_ID,
    keys: [
      { pubkey: farm, isSigner: true, isWritable: true },
      { pubkey: funder, isSigner: true, isWritable: false },
      { pubkey: funderTok, isSigner: false, isWritable: true },
      { pubkey: rewardVault, isSigner: false, isWritable: true },
      { pubkey: rewardMint, isSigner: false, isWritable: false },
      { pubkey: authority, isSigner: false, isWritable: false },
      { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },
      { pubkey: stakeVault, isSigner: false, isWritable: false },
    ],
    data: Buffer.concat([Buffer.from([0, bump]), u64(rate), u64(start), u64(stop)]),
  });
}

/// op 1 deposit, 2 withdraw, 4 claim, 5 exit, 3 harvest.
function posIx(
  op: 1 | 2 | 3 | 4 | 5,
  farm: PublicKey,
  pos: PublicKey,
  user: PublicKey,
  userTok: PublicKey,
  vault: PublicKey,
  mint: PublicKey,
  authority: PublicKey,
  amount?: bigint,
  posSigner = false,
): TransactionInstruction {
  if (op === 3) {
    return new TransactionInstruction({
      programId: PROGRAM_ID,
      keys: [{ pubkey: farm, isSigner: false, isWritable: true }],
      data: Buffer.from([3]),
    });
  }
  const data =
    op === 4 || op === 5
      ? Buffer.from([op])
      : Buffer.concat([Buffer.from([op]), u64(amount ?? 0n)]);
  return new TransactionInstruction({
    programId: PROGRAM_ID,
    keys: [
      { pubkey: farm, isSigner: false, isWritable: true },
      { pubkey: pos, isSigner: posSigner, isWritable: true },
      { pubkey: user, isSigner: true, isWritable: false },
      { pubkey: userTok, isSigner: false, isWritable: true },
      { pubkey: vault, isSigner: false, isWritable: true },
      { pubkey: mint, isSigner: false, isWritable: false },
      { pubkey: authority, isSigner: false, isWritable: false },
      { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },
    ],
    data,
  });
}

// ---------------------------------------------------------------- comandos

interface OpenOpts {
  farmKey: PublicKey;
  signer: Keypair;
  stakeMint: PublicKey;
  rewardMint: PublicKey;
  rate: bigint;
  start: bigint;
  stop: bigint;
}

async function openFarm(conn: Connection, payer: Keypair, o: OpenOpts) {
  const [authority, bump] = PublicKey.findProgramAddressSync(
    [Buffer.from("farm"), o.farmKey.toBuffer()],
    PROGRAM_ID,
  );
  const stakeVault = (
    await getOrCreateAssociatedTokenAccount(conn, payer, o.stakeMint, authority, true)
  ).address;
  const rewardVault = (
    await getOrCreateAssociatedTokenAccount(conn, payer, o.rewardMint, authority, true)
  ).address;
  const funderTok = (
    await getOrCreateAssociatedTokenAccount(conn, payer, o.rewardMint, payer.publicKey)
  ).address;
  const budget = o.rate * (o.stop - o.start);
  if (budget === 0n) throw new Error("presupuesto cero (rate·(stop-start))");
  const bal = BigInt((await conn.getTokenAccountBalance(funderTok, "confirmed")).value.amount);
  if (bal < budget) throw new Error(`la cuenta de recompensas tiene ${bal} y se necesita ${budget}`);
  const rent = await conn.getMinimumBalanceForRentExemption(FARM_SIZE);
  const sig = await send(
    conn,
    () => [
      SystemProgram.createAccount({
        fromPubkey: payer.publicKey,
        newAccountPubkey: o.farmKey,
        lamports: rent,
        space: FARM_SIZE,
        programId: PROGRAM_ID,
      }),
      initIx(
        o.farmKey,
        payer.publicKey,
        funderTok,
        rewardVault,
        o.rewardMint,
        authority,
        stakeVault,
        bump,
        o.rate,
        o.start,
        o.stop,
      ),
    ],
    [o.signer],
    payer,
  );
  return { sig, authority, stakeVault, rewardVault, budget };
}

async function ensurePosAccount(
  conn: Connection,
  payer: Keypair,
  ixOut: TransactionInstruction[],
  signersOut: Keypair[],
  posKey: Keypair,
): Promise<boolean> {
  const info = await conn.getAccountInfo(posKey.publicKey, "confirmed");
  if (!info) {
    const rent = await conn.getMinimumBalanceForRentExemption(POS_SIZE);
    ixOut.push(
      SystemProgram.createAccount({
        fromPubkey: payer.publicKey,
        newAccountPubkey: posKey.publicKey,
        lamports: rent,
        space: POS_SIZE,
        programId: PROGRAM_ID,
      }),
    );
    signersOut.push(posKey);
    return true;
  }
  if (info.data.every((b) => b === 0)) {
    signersOut.push(posKey);
    return true;
  }
  return false;
}

async function depositCmd(
  conn: Connection,
  payer: Keypair,
  farmKey: PublicKey,
  positionKey: Keypair,
  stakeMint: PublicKey,
  amount: bigint,
) {
  const farm = await readFarm(conn, farmKey);
  const authority = authorityOf(farmKey);
  const userStake = (
    await getOrCreateAssociatedTokenAccount(conn, payer, stakeMint, payer.publicKey)
  ).address;
  const ixs: TransactionInstruction[] = [];
  const signers: Keypair[] = [];
  const posSigner = await ensurePosAccount(conn, payer, ixs, signers, positionKey);
  ixs.push(
    posIx(
      1,
      farmKey,
      positionKey.publicKey,
      payer.publicKey,
      userStake,
      farm.stakeVault,
      stakeMint,
      authority,
      amount,
      posSigner,
    ),
  );
  return send(conn, () => ixs, signers, payer);
}

async function withdrawCmd(
  conn: Connection,
  payer: Keypair,
  farmKey: PublicKey,
  posKey: PublicKey,
  stakeMint: PublicKey,
  amount: bigint,
) {
  const farm = await readFarm(conn, farmKey);
  const authority = authorityOf(farmKey);
  const userStake = (
    await getOrCreateAssociatedTokenAccount(conn, payer, stakeMint, payer.publicKey)
  ).address;
  return send(
    conn,
    () => [
      posIx(
        2,
        farmKey,
        posKey,
        payer.publicKey,
        userStake,
        farm.stakeVault,
        stakeMint,
        authority,
        amount,
      ),
    ],
    [],
    payer,
  );
}

async function exitCmd(
  conn: Connection,
  payer: Keypair,
  farmKey: PublicKey,
  posKey: PublicKey,
  stakeMint: PublicKey,
) {
  const farm = await readFarm(conn, farmKey);
  const authority = authorityOf(farmKey);
  const userStake = (
    await getOrCreateAssociatedTokenAccount(conn, payer, stakeMint, payer.publicKey)
  ).address;
  return send(
    conn,
    () => [
      posIx(5, farmKey, posKey, payer.publicKey, userStake, farm.stakeVault, stakeMint, authority),
    ],
    [],
    payer,
  );
}

async function claimCmd(
  conn: Connection,
  payer: Keypair,
  farmKey: PublicKey,
  posKey: PublicKey,
  rewardMint: PublicKey,
) {
  const farm = await readFarm(conn, farmKey);
  const authority = authorityOf(farmKey);
  const userReward = (
    await getOrCreateAssociatedTokenAccount(conn, payer, rewardMint, payer.publicKey)
  ).address;
  return send(
    conn,
    () => [
      posIx(4, farmKey, posKey, payer.publicKey, userReward, farm.rewardVault, rewardMint, authority),
    ],
    [],
    payer,
  );
}

async function harvestCmd(conn: Connection, payer: Keypair, farmKey: PublicKey) {
  return send(conn, () => [posIx(3, farmKey, PublicKey.default, payer.publicKey, PublicKey.default, PublicKey.default, PublicKey.default, PublicKey.default)], [], payer);
}

async function showCmd(conn: Connection, farmKey: PublicKey, posKey?: PublicKey) {
  const farm = await readFarm(conn, farmKey);
  const budget = farm.rate * (farm.stop - farm.start);
  const [authority] = PublicKey.findProgramAddressSync(
    [Buffer.from("farm"), farmKey.toBuffer()],
    PROGRAM_ID,
  );
  const stakeBal = (await conn.getTokenAccountBalance(farm.stakeVault, "confirmed")).value.amount;
  const rewardBal = (await conn.getTokenAccountBalance(farm.rewardVault, "confirmed")).value.amount;
  const slot = await conn.getSlot("confirmed");
  console.log("granja            ", farmKey.toBase58());
  console.log("autoridad (PDA)   ", authority.toBase58());
  console.log("stake vault       ", farm.stakeVault.toBase58(), `saldo ${stakeBal}`);
  console.log("reward vault      ", farm.rewardVault.toBase58(), `saldo ${rewardBal}`);
  console.log("rate / start / stop", farm.rate.toString(), farm.start.toString(), farm.stop.toString());
  console.log("slot actual       ", slot);
  console.log("last / total / paid", farm.last.toString(), farm.total.toString(), farm.paid.toString());
  console.log("accW / accF       ", farm.accW.toString(), farm.accF.toString());
  console.log("presupuesto       ", budget.toString());
  console.log("invariante stake  ", BigInt(stakeBal) === farm.total ? "OK" : "FALLA");
  console.log("invariante reward ", BigInt(rewardBal) + farm.paid === budget ? "OK" : "FALLA");
  if (posKey) {
    const info = await conn.getAccountInfo(posKey, "confirmed");
    if (!info) throw new Error(`la posición ${posKey.toBase58()} no existe`);
    const p = parsePos(Buffer.from(info.data));
    console.log("posición          ", posKey.toBase58());
    console.log("farm / owner      ", p.farm.toBase58(), p.owner.toBase58());
    console.log("amount / rewards  ", p.amount.toString(), p.rewards.toString());
    console.log("markW / markF     ", p.markW.toString(), p.markF.toString());
  }
}

// ---------------------------------------------------------------- verify (invariantes on-chain)

/// Mismo modelo que YieldFarm/Model.lean (aritmética BigInt, sin desbordamiento):
/// acumulador en punto fijo 1/S llevado hasta `now` y lo debido a una posición.
function accrueAt(farm: FarmState, now: bigint): { accW: bigint; accF: bigint } {
  const t = now < farm.stop ? now : farm.stop;
  if (t <= farm.last) return { accW: farm.accW, accF: farm.accF };
  if (farm.total === 0n) return { accW: farm.accW, accF: farm.accF };
  const r = farm.rate * (t - farm.last);
  const frac = ((r % farm.total) * S) / farm.total;
  const w = farm.accW + r / farm.total;
  if (frac >= S - farm.accF) {
    return { accW: w + 1n, accF: frac - (S - farm.accF) };
  }
  return { accW: w, accF: farm.accF + frac };
}

function owedAt(p: PosState, accW: bigint, accF: bigint): bigint {
  let d = accW - p.markW;
  let df: bigint;
  if (accF >= p.markF) {
    df = accF - p.markF;
  } else {
    d -= 1n;
    df = S - (p.markF - accF);
  }
  if (d < 0n) return -1n;
  return p.rewards + p.amount * d + (p.amount * df) / S;
}

async function fetchPositions(conn: Connection, farmKey: PublicKey) {
  let lastErr: unknown;
  for (let attempt = 0; attempt < 6; attempt++) {
    try {
      return await conn.getProgramAccounts(PROGRAM_ID, {
        commitment: "confirmed",
        filters: [
          { memcmp: { offset: 0, bytes: bs58.encode(Buffer.from("YFPOS001")) } },
          { memcmp: { offset: 8, bytes: farmKey.toBase58() } },
        ],
        dataSlice: { offset: 0, length: POS_SIZE },
      });
    } catch (e) {
      lastErr = e;
      await sleep(1_000 * (attempt + 1));
    }
  }
  throw lastErr;
}

async function verifyCmd(conn: Connection, farmKey: PublicKey): Promise<number> {
  const farm = await readFarm(conn, farmKey);
  const slot = BigInt(await conn.getSlot("confirmed"));
  const acc = accrueAt(farm, slot);
  const raw = await fetchPositions(conn, farmKey);
  let sumAmount = 0n;
  let sumOwed = 0n;
  let marksBad = 0;
  for (const { account } of raw) {
    const p = parsePos(Buffer.from(account.data));
    if (!p.farm.equals(farmKey)) continue;
    const owed = owedAt(p, acc.accW, acc.accF);
    if (owed < 0n) {
      marksBad += 1;
    } else {
      sumOwed += owed;
    }
    sumAmount += p.amount;
  }
  const stakeBal = BigInt((await conn.getTokenAccountBalance(farm.stakeVault, "confirmed")).value.amount);
  const rewardBal = BigInt((await conn.getTokenAccountBalance(farm.rewardVault, "confirmed")).value.amount);
  const budget = farm.rate * (farm.stop - farm.start);
  const checks: [string, boolean, string][] = [
    [
      "stake vault == total == Σ amounts",
      stakeBal === farm.total && farm.total === sumAmount,
      `vault ${stakeBal}, total ${farm.total}, Σ amounts ${sumAmount}`,
    ],
    [
      "reward vault >= Σ owed",
      rewardBal >= sumOwed,
      `vault ${rewardBal}, Σ owed ${sumOwed}`,
    ],
    [
      "paid + Σ owed <= presupuesto",
      farm.paid + sumOwed <= budget,
      `paid ${farm.paid} + owed ${sumOwed} <= ${budget}`,
    ],
    [
      "reward vault + paid == presupuesto",
      rewardBal + farm.paid === budget,
      `${rewardBal} + ${farm.paid} == ${budget}`,
    ],
    [
      "mark <= acc en todas las posiciones",
      marksBad === 0,
      `${marksBad} posiciones con mark > acc`,
    ],
  ];
  const fracScaled = (acc.accF * 10000n + S / 2n) / S;
  const fracStr = (Number(fracScaled) / 10000).toFixed(4);
  console.log("verify granja", farmKey.toBase58(), "— slot", slot.toString(), "— posiciones", raw.length);
  console.log("acc alcanzado   accW", acc.accW.toString(), "accF", acc.accF.toString(), `(accF/S = ${fracStr})`);
  let failed = 0;
  for (const [name, ok, detail] of checks) {
    if (!ok) failed += 1;
    console.log(`${ok ? "ok  " : "FAIL"} ${name} (${detail})`);
  }
  console.log(failed === 0 ? "OK: invariantes verificadas on-chain" : `FALLOS: ${failed}`);
  return failed;
}

// ---------------------------------------------------------------- demo completa

async function demo() {
  const payer = loadPayer();
  const conn = new Connection(RPC_URL, "confirmed");
  console.log("RPC", RPC_URL);
  console.log("programa", PROGRAM_ID.toBase58());
  console.log("payer", payer.publicKey.toBase58());

  const rate = 100_000n;
  const depositAmount = 1_000_000n;
  const withdrawAmount = 400_000n;

  const stakeMint = await createMint(conn, payer, payer.publicKey, null, 6);
  const rewardMint = await createMint(conn, payer, payer.publicKey, null, 6);
  console.log("stake mint", stakeMint.toBase58());
  console.log("reward mint", rewardMint.toBase58());
  const userStake = await getOrCreateAssociatedTokenAccount(conn, payer, stakeMint, payer.publicKey);
  const userReward = await getOrCreateAssociatedTokenAccount(conn, payer, rewardMint, payer.publicKey);
  await mintTo(conn, payer, stakeMint, userStake.address, payer, depositAmount);

  // La ventana empieza 60 slots después de la medición: margen para que el mint y la tx de
  // apertura lleguen a devnet (con posibles reintentos por 429) todavía con start en el futuro.
  const slot = await conn.getSlot("confirmed");
  const start = BigInt(slot + 60);
  const stop = start + 30n;
  const budget = rate * (stop - start);

  const farmKeypair = Keypair.generate();
  await mintTo(conn, payer, rewardMint, userReward.address, payer, budget);
  const opened = await openFarm(conn, payer, {
    farmKey: farmKeypair.publicKey,
    signer: farmKeypair,
    stakeMint,
    rewardMint,
    rate,
    start,
    stop,
  });
  console.log("[0] InitializeFarm", opener(opened.sig));
  console.log("    farm", farmKeypair.publicKey.toBase58(), "presupuesto", opened.budget.toString());

  const positionKeypair = Keypair.generate();
  const sigDep = await depositCmd(conn, payer, farmKeypair.publicKey, positionKeypair, stakeMint, depositAmount);
  const afterDeposit = await readFarm(conn, farmKeypair.publicKey);
  console.log("[1] Deposit", opener(sigDep));
  console.log("    total", afterDeposit.total.toString(), "stake vault", (await conn.getTokenAccountBalance(afterDeposit.stakeVault, "confirmed")).value.amount);
  if (afterDeposit.total !== depositAmount) throw new Error("total tras deposit incorrecto");

  // Esperar a que avance el reloj (al menos 4 slots) sin pasarse de stop.
  const target = start + 4n;
  const deadline = Date.now() + 120_000;
  while (BigInt(await conn.getSlot("confirmed")) < target) {
    if (Date.now() > deadline) throw new Error("timeout esperando slots de devnet");
    await sleep(500);
  }
  const now = BigInt(await conn.getSlot("confirmed"));
  console.log("    slot de cosecha", now.toString(), "(stop", stop.toString() + ")");

  const sigHarvest = await harvestCmd(conn, payer, farmKeypair.publicKey);
  const afterHarvest = await readFarm(conn, farmKeypair.publicKey);
  console.log("[3] Harvest", opener(sigHarvest));
  console.log("    last", afterHarvest.last.toString(), "accW", afterHarvest.accW.toString(), "accF", afterHarvest.accF.toString());

  const rewardBefore = BigInt((await conn.getTokenAccountBalance(userReward.address, "confirmed")).value.amount);
  const sigClaim = await claimCmd(conn, payer, farmKeypair.publicKey, positionKeypair.publicKey, rewardMint);
  const afterClaim = await readFarm(conn, farmKeypair.publicKey);
  const rewardAfter = BigInt((await conn.getTokenAccountBalance(userReward.address, "confirmed")).value.amount);
  const paidDelta = rewardAfter - rewardBefore;
  console.log("[4] ClaimRewards", opener(sigClaim));
  console.log("    cobrado", paidDelta.toString(), "paid", afterClaim.paid.toString());
  if (paidDelta <= 0n) throw new Error("el claim no pagó nada");
  if (paidDelta !== afterClaim.paid) throw new Error("paid del farm != lo transferido al usuario");

  const sigWithdraw = await withdrawCmd(conn, payer, farmKeypair.publicKey, positionKeypair.publicKey, stakeMint, withdrawAmount);
  const afterWithdraw = await readFarm(conn, farmKeypair.publicKey);
  console.log("[2] Withdraw", opener(sigWithdraw), "parcial", withdrawAmount.toString());
  console.log("    total", afterWithdraw.total.toString());

  const sigExit = await exitCmd(conn, payer, farmKeypair.publicKey, positionKeypair.publicKey, stakeMint);
  const afterExit = await readFarm(conn, farmKeypair.publicKey);
  const stakeFinal = BigInt((await conn.getTokenAccountBalance(userStake.address, "confirmed")).value.amount);
  console.log("[5] EmergencyExit", opener(sigExit));
  console.log("    total", afterExit.total.toString(), "stake del usuario", stakeFinal.toString());
  if (afterExit.total !== 0n) throw new Error("total tras exit != 0");
  if (stakeFinal !== depositAmount) throw new Error("el usuario no recuperó todo su stake");

  const rewardVault = BigInt((await conn.getTokenAccountBalance(afterExit.rewardVault, "confirmed")).value.amount);
  if (rewardVault + afterExit.paid !== budget) throw new Error("reward vault + paid != presupuesto");
  if (BigInt((await conn.getTokenAccountBalance(afterExit.stakeVault, "confirmed")).value.amount) !== 0n)
    throw new Error("stake vault != 0 tras exit");
  console.log("OK: demo completa");
  console.log("  farm     ", farmKeypair.publicKey.toBase58());
  console.log("  position ", positionKeypair.publicKey.toBase58());
  console.log("  stake mint", stakeMint.toBase58(), "reward mint", rewardMint.toBase58());
  console.log("  cobrado  ", paidDelta.toString(), "de presupuesto", budget.toString());
}


async function demoActive() {
  const payer = loadPayer();
  const conn = new Connection(RPC_URL, "confirmed");
  const stakeMint = await createMint(conn, payer, payer.publicKey, null, 6);
  const rewardMint = await createMint(conn, payer, payer.publicKey, null, 6);
  const userStake = await getOrCreateAssociatedTokenAccount(conn, payer, stakeMint, payer.publicKey);
  const userReward = await getOrCreateAssociatedTokenAccount(conn, payer, rewardMint, payer.publicKey);
  await mintTo(conn, payer, stakeMint, userStake.address, payer, 2_000_000n);

  const rate = 100_000n;
  const slot = await conn.getSlot("confirmed");
  const start = BigInt(slot + 60);
  const stop = start + 40n;
  const budget = rate * (stop - start);
  await mintTo(conn, payer, rewardMint, userReward.address, payer, budget);

  const farmKeypair = Keypair.generate();
  const opened = await openFarm(conn, payer, {
    farmKey: farmKeypair.publicKey,
    signer: farmKeypair,
    stakeMint,
    rewardMint,
    rate,
    start,
    stop,
  });
  console.log("[0] InitializeFarm", opener(opened.sig), "presupuesto", opened.budget.toString());

  const pos1 = Keypair.generate();
  const pos2 = Keypair.generate();
  const sig1 = await depositCmd(conn, payer, farmKeypair.publicKey, pos1, stakeMint, 1_000_000n);
  const sig2 = await depositCmd(conn, payer, farmKeypair.publicKey, pos2, stakeMint, 500_000n);
  console.log("[1] Deposit pos1 (1 000 000)", opener(sig1));
  console.log("[1] Deposit pos2 (500 000)", opener(sig2));

  const target = start + 5n;
  const deadline = Date.now() + 180_000;
  while (BigInt(await conn.getSlot("confirmed")) < target) {
    if (Date.now() > deadline) throw new Error("timeout esperando slots de devnet");
    await sleep(500);
  }
  const now = BigInt(await conn.getSlot("confirmed"));
  console.log("    slot de cosecha", now.toString(), "(stop", stop.toString() + ")");
  const sigH = await harvestCmd(conn, payer, farmKeypair.publicKey);
  console.log("[3] Harvest", opener(sigH));
  const sigC = await claimCmd(conn, payer, farmKeypair.publicKey, pos1.publicKey, rewardMint);
  console.log("[4] ClaimRewards pos1", opener(sigC));

  const farm = await readFarm(conn, farmKeypair.publicKey);
  const rewardBal = BigInt((await conn.getTokenAccountBalance(userReward.address, "confirmed")).value.amount);
  console.log("farm", farmKeypair.publicKey.toBase58());
  console.log("pos1", pos1.publicKey.toBase58());
  console.log("pos2", pos2.publicKey.toBase58());
  console.log("stake mint", stakeMint.toBase58(), "reward mint", rewardMint.toBase58());
  console.log("total", farm.total.toString(), "paid", farm.paid.toString(), "reward cobrado pos1", rewardBal.toString());
  if (farm.total !== 1_500_000n) throw new Error("total esperado 1 500 000");
  console.log("OK: demo-active (2 posiciones activas, pos2 con recompensas pendientes)");
  console.log("ahora ejecuta: node dist/index.js verify " + farmKeypair.publicKey.toBase58());
}

function opener(sig: string): string {
  return `${sig} ${explorer(sig)}`;
}

// ---------------------------------------------------------------- main

async function main() {
  const [cmd, ...args] = process.argv.slice(2);
  const conn = new Connection(RPC_URL, "confirmed");
  const payer = loadPayer();
  switch (cmd) {
    case "demo":
      await demo();
      break;
    case "show": {
      const farm = pubkey(args[0] ?? "");
      if (!args[0]) throw new Error("uso: show <farm> [--position <pk>]");
      const pos = flag(args.slice(1), "position", false);
      await showCmd(conn, farm, pos ? pubkey(pos) : undefined);
      break;
    }
    case "demo-active":
      await demoActive();
      break;
    case "verify": {
      if (!args[0]) throw new Error("uso: verify <farm>");
      const failed = await verifyCmd(conn, pubkey(args[0]));
      if (failed > 0) process.exitCode = 1;
      break;
    }
    case "open": {
      const keyFile = flag(args, "farm-key");
      const k = loadOrCreateKeypair(keyFile);
      const res = await openFarm(conn, payer, {
        farmKey: k.publicKey,
        signer: k,
        stakeMint: pubkey(flag(args, "stake-mint")),
        rewardMint: pubkey(flag(args, "reward-mint")),
        rate: BigInt(flag(args, "rate")),
        start: BigInt(flag(args, "start")),
        stop: BigInt(flag(args, "stop")),
      });
      console.log("InitializeFarm", opener(res.sig));
      console.log("farm", k.publicKey.toBase58(), "vaults", res.stakeVault.toBase58(), res.rewardVault.toBase58());
      break;
    }
    case "deposit": {
      const posKey = loadOrCreateKeypair(flag(args, "position-key"));
      const sig = await depositCmd(
        conn,
        payer,
        pubkey(flag(args, "farm")),
        posKey,
        pubkey(flag(args, "stake-mint")),
        BigInt(flag(args, "amount")),
      );
      console.log("Deposit", opener(sig));
      break;
    }
    case "withdraw": {
      const posKey = loadOrCreateKeypair(flag(args, "position-key"));
      const sig = await withdrawCmd(
        conn,
        payer,
        pubkey(flag(args, "farm")),
        posKey.publicKey,
        pubkey(flag(args, "stake-mint")),
        BigInt(flag(args, "amount")),
      );
      console.log("Withdraw", opener(sig));
      break;
    }
    case "claim": {
      const posKey = loadOrCreateKeypair(flag(args, "position-key"));
      const sig = await claimCmd(
        conn,
        payer,
        pubkey(flag(args, "farm")),
        posKey.publicKey,
        pubkey(flag(args, "reward-mint")),
      );
      console.log("ClaimRewards", opener(sig));
      break;
    }
    case "exit": {
      const posKey = loadOrCreateKeypair(flag(args, "position-key"));
      const sig = await exitCmd(
        conn,
        payer,
        pubkey(flag(args, "farm")),
        posKey.publicKey,
        pubkey(flag(args, "stake-mint")),
      );
      console.log("EmergencyExit", opener(sig));
      break;
    }
    case "harvest": {
      const sig = await harvestCmd(conn, payer, pubkey(flag(args, "farm")));
      console.log("Harvest", opener(sig));
      break;
    }
    default:
      console.error(
        "comandos: demo | show | open | deposit | withdraw | claim | exit | harvest (ver cabecera de src/index.ts)",
      );
      process.exit(1);
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
