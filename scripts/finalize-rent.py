#!/usr/bin/env python3
"""Calcula el rent del Finalize (Lean AMM v2) de un Fair Launch con quote SOL y sin protocolo.

Fórmulas tomadas de web/src/ammV2.js del sitio de Lean Launch (prepareRent / finalizeRent):
  prepareRent  = rent(1024) + rent(320) + rent(82) + 3*rent(165)
                 (pool, position, nft, wsol + ATA auth/nft + ATA lpDest/nft)
  finalizeRent = rent(165) + rent(170)
                 (vault quote del pool + ATA del pool authority para el mint $YL)
El rent se lee del sysvar Rent on-chain vía getMinimumBalanceForRentExemption (no constante).
Uso: python3 scripts/finalize-rent.py [--rpc URL] [--balance SOL]
"""
import json, sys, urllib.request

RPC = "https://api.mainnet-beta.solana.com"
BALANCE = None
args = sys.argv[1:]
while args:
    a = args.pop(0)
    if a == "--rpc": RPC = args.pop(0)
    elif a == "--balance": BALANCE = float(args.pop(0))

def rpc(method, params):
    req = urllib.request.Request(RPC, data=json.dumps({"jsonrpc":"2.0","id":1,"method":method,"params":params}).encode(),
                                 headers={"Content-Type":"application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        d = json.load(r)
    if "error" in d: raise SystemExit(f"RPC error: {d['error']}")
    return d["result"]

SIZES = [0, 82, 165, 170, 320, 1024]
rent = {n: int(rpc("getMinimumBalanceForRentExemption", [n])) for n in SIZES}
prepare = rent[1024] + rent[320] + rent[82] + 3 * rent[165]
finalize = rent[165] + rent[170]
total = prepare + finalize

def sol(l): return f"{l/1e9:.9f}"

print("Rent-exempt mainnet (lamports y SOL):")
for n in SIZES:
    print(f"  {n:>4} bytes: {rent[n]:>9}  {sol(rent[n])} SOL")
print()
print("Cuentas nuevas del Finalize AMM v2 (quote SOL, sin protocolo, token-2022 no custom):")
print(f"  paso 1 (prepare): pool 1024 + position 320 + nft 82 + wsol 165 + 2 ATA(165)  = {prepare} lamports ({sol(prepare)} SOL)")
print(f"  paso 2 (finalize): vault quote 165 + ATA pool authority del mint (170)       = {finalize} lamports ({sol(finalize)} SOL)")
print(f"  TOTAL rent                                                                  = {total} lamports ({sol(total)} SOL)")
print(f"  maxRentLamports recomendado (margen 5x): {total*5} ({sol(total*5)} SOL)")
if BALANCE is not None:
    b = int(BALANCE * 1e9)
    print(f"  saldo indicado: {sol(b)} SOL -> sobra {sol(b - total)} SOL tras el rent (sin contar fees ~0.00001 SOL)")
    print("  suficiente" if b > total + 1_000_000 else "  INSUFICIENTE: fondear o usar otra wallet como payer")
