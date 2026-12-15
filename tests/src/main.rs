//! YieldFarm en LiteSVM (el runtime de Agave, con el programa SPL Token real).
//!
//!     cargo run --release --manifest-path tests/Cargo.toml [STEPS=3000] [SEED=1]
//!
//! Prueba cada instrucción, sus negativas, y una ejecución aleatoria larga que tras cada paso compara los
//! registros de la cadena con un modelo escrito aquí (aritmética de 128 bits) y comprueba las invariantes:
//! stake vault == total, reward vault >= lo debido, paid + debido <= presupuesto.

use {
    litesvm::LiteSVM,
    solana_account::Account,
    solana_address::{address, Address},
    solana_clock::Clock,
    solana_instruction::{account_meta::AccountMeta, Instruction},
    solana_keypair::Keypair,
    solana_message::Message,
    solana_signer::Signer,
    solana_transaction::Transaction,
};

const TOKEN: Address = address!("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA");
const TOKEN_2022: Address = address!("TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb");
const SYSTEM: Address = address!("11111111111111111111111111111111");
const SOL: u64 = 1_000_000_000;
const FARM_SIZE: usize = 152;
const POS_SIZE: usize = 104;
const FARM_MAGIC: u64 = 0x3130304d52414659; // "YFARM001"
const TAG: &[u8] = b"farm";

fn rent(len: usize) -> u64 { (128 + len as u64) * 6960 }
fn meta(k: Address, signer: bool, writable: bool) -> AccountMeta {
    if writable { AccountMeta::new(k, signer) } else { AccountMeta::new_readonly(k, signer) }
}

// ---------------------------------------------------------------- la cadena

struct Chain {
    svm: LiteSVM,
    payer: Keypair,
    prog: Address,
}

impl Chain {
    fn new(so: &[u8]) -> Chain {
        let mut svm = LiteSVM::new();
        let payer = Keypair::new();
        let prog = Address::new_unique();
        svm.add_program(prog, so).expect("yield_farm.so no carga");
        svm.set_account(payer.pubkey(), Account { lamports: 1_000_000 * SOL, owner: SYSTEM, ..Default::default() }).unwrap();
        let mut c = Chain { svm, payer, prog };
        c.set_slot(1000);
        c
    }
    fn slot(&self) -> u64 { self.svm.get_sysvar::<Clock>().slot }
    fn set_slot(&mut self, s: u64) {
        let mut clock = self.svm.get_sysvar::<Clock>();
        clock.slot = s;
        self.svm.set_sysvar(&clock);
    }
    fn send(&mut self, ixs: &[Instruction], signers: &[&Keypair]) -> Result<(), String> {
        self.svm.expire_blockhash();
        let msg = Message::new(ixs, Some(&self.payer.pubkey()));
        let mut all: Vec<&Keypair> = vec![&self.payer];
        all.extend_from_slice(signers);
        let tx = Transaction::new(&all, msg, self.svm.latest_blockhash());
        match self.svm.send_transaction(tx) {
            Ok(_) => Ok(()),
            Err(e) => Err(format!("{:?}", e.err)),
        }
    }
    fn account(&self, a: &Address) -> Account { self.svm.get_account(a).unwrap_or_default() }
    fn data(&self, a: &Address) -> Vec<u8> { self.account(a).data }
    fn u64_at(&self, a: &Address, o: usize) -> u64 { u64::from_le_bytes(self.data(a)[o..o + 8].try_into().unwrap()) }
    fn key_at(&self, a: &Address, o: usize) -> Address { Address::try_from(&self.data(a)[o..o + 32]).unwrap() }
    fn balance(&self, a: &Address) -> u64 { self.u64_at(a, 64) }
    fn wallet(&mut self) -> Keypair {
        let k = Keypair::new();
        self.svm.set_account(k.pubkey(), Account { lamports: 10 * SOL, owner: SYSTEM, ..Default::default() }).unwrap();
        k
    }
    fn create_account(&self, to: &Address, len: usize, owner: &Address) -> Instruction {
        let mut d = vec![0u8; 4];
        d.extend_from_slice(&rent(len).to_le_bytes());
        d.extend_from_slice(&(len as u64).to_le_bytes());
        d.extend_from_slice(owner.as_ref());
        Instruction { program_id: SYSTEM, accounts: vec![meta(self.payer.pubkey(), true, true), meta(*to, true, true)], data: d }
    }
    fn fresh(&mut self, len: usize, owner: &Address) -> Keypair {
        let k = Keypair::new();
        let ix = self.create_account(&k.pubkey(), len, owner);
        self.send(&[ix], &[&k]).expect("la cuenta no se crea");
        k
    }
    fn mint(&mut self, decimals: u8) -> Address {
        let mint = Address::new_unique();
        self.svm.set_account(mint, Account { lamports: SOL, data: vec![0; 82], owner: TOKEN, ..Default::default() }).unwrap();
        let mut d = vec![20u8, decimals];
        d.extend_from_slice(self.payer.pubkey().as_ref());
        d.push(0);
        self.send(&[Instruction { program_id: TOKEN, accounts: vec![meta(mint, false, true)], data: d }], &[]).expect("el mint no se crea");
        mint
    }
    fn token_account(&mut self, mint: &Address, owner: &Address) -> Address {
        let a = Address::new_unique();
        self.svm.set_account(a, Account { lamports: rent(165), data: vec![0; 165], owner: TOKEN, ..Default::default() }).unwrap();
        let mut d = vec![18u8];
        d.extend_from_slice(owner.as_ref());
        self.send(&[Instruction { program_id: TOKEN, accounts: vec![meta(a, false, true), meta(*mint, false, false)], data: d }], &[]).expect("la cuenta de token no se crea");
        a
    }
    fn mint_to(&mut self, mint: &Address, to: &Address, amount: u64) {
        let mut d = vec![7u8];
        d.extend_from_slice(&amount.to_le_bytes());
        let ix = Instruction { program_id: TOKEN, accounts: vec![meta(*mint, false, true), meta(*to, false, true), meta(self.payer.pubkey(), true, false)], data: d };
        self.send(&[ix], &[]).expect("no se acuñan tokens");
    }
}

// ---------------------------------------------------------------- instrucciones

#[derive(Clone, Copy)]
struct Params { rate: u64, start: u64, end: u64 }
impl Params { fn budget(&self) -> u64 { self.rate * (self.end - self.start) } }

#[allow(clippy::too_many_arguments)]
fn open_ix(c: &Chain, farm: &Address, funder: &Address, funder_tok: &Address, reward_vault: &Address, reward_mint: &Address,
    auth: &Address, tok_prog: &Address, stake_vault: &Address, bump: u8, p: Params) -> Instruction {
    let mut d = vec![0u8, bump];
    for v in [p.rate, p.start, p.end] { d.extend_from_slice(&v.to_le_bytes()); }
    Instruction {
        program_id: c.prog,
        accounts: vec![meta(*farm, true, true), meta(*funder, true, false), meta(*funder_tok, false, true), meta(*reward_vault, false, true),
            meta(*reward_mint, false, false), meta(*auth, false, false), meta(*tok_prog, false, false), meta(*stake_vault, false, false)],
        data: d,
    }
}

fn authority(c: &Chain, farm: &Address) -> (Address, u8) { Address::find_program_address(&[TAG, farm.as_ref()], &c.prog) }

struct Farm { key: Address, auth: Address, bump: u8, stake_mint: Address, reward_mint: Address, stake_vault: Address, reward_vault: Address, p: Params }

impl Farm {
    fn budget(&self) -> u64 { self.p.rate * (self.p.end - self.p.start) }
    #[allow(clippy::too_many_arguments)]
    fn ix_with(&self, c: &Chain, pos: &Address, user: &Address, user_tok: &Address, vault: &Address, mint: &Address, tok_prog: &Address, pos_signs: bool, user_signs: bool, data: Vec<u8>) -> Instruction {
        Instruction { program_id: c.prog, accounts: vec![meta(self.key, false, true), meta(*pos, pos_signs, true), meta(*user, user_signs, false), meta(*user_tok, false, true),
            meta(*vault, false, true), meta(*mint, false, false), meta(self.auth, false, false), meta(*tok_prog, false, false)], data }
    }
    fn deposit_ix(&self, c: &Chain, pos: &Address, user: &Address, user_tok: &Address, amount: u64, pos_signs: bool) -> Instruction {
        let mut d = vec![1u8]; d.extend_from_slice(&amount.to_le_bytes());
        self.ix_with(c, pos, user, user_tok, &self.stake_vault, &self.stake_mint, &TOKEN, pos_signs, true, d)
    }
    fn withdraw_ix(&self, c: &Chain, pos: &Address, user: &Address, user_tok: &Address, amount: u64) -> Instruction {
        let mut d = vec![2u8]; d.extend_from_slice(&amount.to_le_bytes());
        self.ix_with(c, pos, user, user_tok, &self.stake_vault, &self.stake_mint, &TOKEN, false, true, d)
    }
    fn claim_ix(&self, c: &Chain, pos: &Address, user: &Address, user_tok: &Address) -> Instruction {
        self.ix_with(c, pos, user, user_tok, &self.reward_vault, &self.reward_mint, &TOKEN, false, true, vec![4])
    }
    fn exit_ix(&self, c: &Chain, pos: &Address, user: &Address, user_tok: &Address) -> Instruction {
        self.ix_with(c, pos, user, user_tok, &self.stake_vault, &self.stake_mint, &TOKEN, false, true, vec![5])
    }
    fn harvest_ix(&self, c: &Chain) -> Instruction { Instruction { program_id: c.prog, accounts: vec![meta(self.key, false, true)], data: vec![3] } }
}

struct Opening { farm: Keypair, funder: Keypair, funder_tok: Address, auth: Address, bump: u8, stake_mint: Address, reward_mint: Address, stake_vault: Address, reward_vault: Address, p: Params }

fn prepare(c: &mut Chain, stake_mint: &Address, reward_mint: &Address, p: Params) -> Opening {
    let prog = c.prog;
    let farm = c.fresh(FARM_SIZE, &prog);
    let (auth, bump) = authority(c, &farm.pubkey());
    let stake_vault = c.token_account(stake_mint, &auth);
    let reward_vault = c.token_account(reward_mint, &auth);
    let funder = c.wallet();
    let funder_tok = c.token_account(reward_mint, &funder.pubkey());
    c.mint_to(reward_mint, &funder_tok, p.rate.saturating_mul(p.end.saturating_sub(p.start)));
    Opening { farm, funder, funder_tok, auth, bump, stake_mint: *stake_mint, reward_mint: *reward_mint, stake_vault, reward_vault, p }
}
impl Opening {
    fn ix(&self, c: &Chain) -> Instruction {
        open_ix(c, &self.farm.pubkey(), &self.funder.pubkey(), &self.funder_tok, &self.reward_vault, &self.reward_mint, &self.auth, &TOKEN, &self.stake_vault, self.bump, self.p)
    }
    fn send(&self, c: &mut Chain) -> Result<(), String> { let ix = self.ix(c); c.send(&[ix], &[&self.farm, &self.funder]) }
    fn farm(&self) -> Farm {
        Farm { key: self.farm.pubkey(), auth: self.auth, bump: self.bump, stake_mint: self.stake_mint, reward_mint: self.reward_mint, stake_vault: self.stake_vault, reward_vault: self.reward_vault, p: self.p }
    }
}
fn make_farm(c: &mut Chain, p: Params) -> Farm {
    let (sm, rm) = (c.mint(6), c.mint(6));
    let o = prepare(c, &sm, &rm, p);
    o.send(c).expect("la granja no se abre");
    o.farm()
}

struct User { kp: Keypair, stake_tok: Address, reward_tok: Address, pos: Keypair }

fn make_user(c: &mut Chain, f: &Farm, tokens: u64) -> User {
    let kp = c.wallet();
    let stake_tok = c.token_account(&f.stake_mint, &kp.pubkey());
    let reward_tok = c.token_account(&f.reward_mint, &kp.pubkey());
    c.mint_to(&f.stake_mint, &stake_tok, tokens);
    let prog = c.prog;
    let pos = c.fresh(POS_SIZE, &prog);
    User { kp, stake_tok, reward_tok, pos }
}

fn deposit(c: &mut Chain, f: &Farm, u: &User, amount: u64) -> Result<(), String> {
    let new = c.u64_at(&u.pos.pubkey(), 0) == 0;
    let ix = f.deposit_ix(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.stake_tok, amount, new);
    let k = &u.kp;
    if new { let p = &u.pos; c.send(&[ix], &[k, p]) } else { c.send(&[ix], &[k]) }
}
fn withdraw(c: &mut Chain, f: &Farm, u: &User, amount: u64) -> Result<(), String> {
    let ix = f.withdraw_ix(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.stake_tok, amount);
    let k = &u.kp; c.send(&[ix], &[k])
}
fn claim(c: &mut Chain, f: &Farm, u: &User) -> Result<(), String> {
    let ix = f.claim_ix(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok);
    let k = &u.kp; c.send(&[ix], &[k])
}
fn exit(c: &mut Chain, f: &Farm, u: &User) -> Result<(), String> {
    let ix = f.exit_ix(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.stake_tok);
    let k = &u.kp; c.send(&[ix], &[k])
}
fn harvest(c: &mut Chain, f: &Farm) -> Result<(), String> {
    let ix = f.harvest_ix(c);
    c.send(&[ix], &[])
}

// ---------------------------------------------------------------- el modelo (idéntico a YieldFarm/Model.lean)

const S: u64 = u64::MAX;
type Acc = (u64, u64); // (fracción, entera)

#[derive(Clone, Copy, PartialEq, Debug)]
struct MFarm { rate: u64, start: u64, end: u64, last: u64, acc: Acc, total: u64, paid: u64 }
#[derive(Clone, Copy, PartialEq, Debug, Default)]
struct MPos { amount: u64, mark: Acc, rewards: u64 }

impl MFarm {
    fn new(p: Params) -> MFarm { MFarm { rate: p.rate, start: p.start, end: p.end, last: p.start, acc: (0, 0), total: 0, paid: 0 } }
    fn budget(&self) -> u64 { self.rate * (self.end - self.start) }
    fn accrue(&self, now: u64) -> Option<(u64, Acc)> {
        let t = now.min(self.end);
        if t <= self.last { return Some((self.last, self.acc)); }
        if self.total == 0 { return Some((t, self.acc)); }
        let r = self.rate.checked_mul(t - self.last)?;
        let f = u64::try_from((r % self.total) as u128 * S as u128 / self.total as u128).ok()?;
        let w = self.acc.1.checked_add(r / self.total)?;
        if f >= S - self.acc.0 { Some((t, (f - (S - self.acc.0), w.checked_add(1)?))) } else { Some((t, (self.acc.0 + f, w))) }
    }
    fn settle(&self, p: &MPos, acc: Acc) -> Option<u64> {
        let d = acc.1.checked_sub(p.mark.1)?;
        let (d, df) = if acc.0 >= p.mark.0 { (d, acc.0 - p.mark.0) } else { (d.checked_sub(1)?, S - (p.mark.0 - acc.0)) };
        let whole = p.amount.checked_mul(d)?;
        let frac = u64::try_from(p.amount as u128 * df as u128 / S as u128).ok()?;
        p.rewards.checked_add(whole.checked_add(frac)?)
    }
    fn deposit(&mut self, p: &mut MPos, amount: u64, now: u64) -> Option<()> {
        let (last, acc) = self.accrue(now)?;
        let rewards = self.settle(p, acc)?;
        let a = p.amount.checked_add(amount)?;
        let total = self.total.checked_add(amount)?;
        (self.last, self.acc, self.total) = (last, acc, total);
        *p = MPos { amount: a, mark: acc, rewards };
        Some(())
    }
    fn withdraw(&mut self, p: &mut MPos, amt: u64, now: u64) -> Option<()> {
        let (last, acc) = self.accrue(now)?;
        if amt > p.amount || amt > self.total { return None; }
        let rewards = self.settle(p, acc)?;
        (self.last, self.acc, self.total) = (last, acc, self.total - amt);
        *p = MPos { amount: p.amount - amt, mark: acc, rewards };
        Some(())
    }
    fn claim(&mut self, p: &mut MPos, now: u64) -> Option<u64> {
        let (last, acc) = self.accrue(now)?;
        let due = self.settle(p, acc)?;
        let paid = self.paid.checked_add(due)?;
        (self.last, self.acc, self.paid) = (last, acc, paid);
        p.mark = acc;
        p.rewards = 0;
        Some(due)
    }
    fn exit(&mut self, p: &mut MPos) -> Option<u64> {
        let a = p.amount;
        self.total = self.total.checked_sub(a)?;
        p.amount = 0;
        Some(a)
    }
    /// Lo que se le debe a `p` ahora mismo (sin mover el calendario del modelo).
    fn owed_at(&self, p: &MPos, now: u64) -> Option<u64> {
        let (_, acc) = self.accrue(now)?;
        self.settle(p, acc)
    }
}

fn chain_farm(c: &Chain, f: &Address) -> MFarm {
    MFarm { rate: c.u64_at(f, 80), start: c.u64_at(f, 88), end: c.u64_at(f, 96), last: c.u64_at(f, 112),
        acc: (c.u64_at(f, 120), c.u64_at(f, 128)), total: c.u64_at(f, 136), paid: c.u64_at(f, 144) }
}
fn chain_pos(c: &Chain, p: &Address) -> MPos { MPos { amount: c.u64_at(p, 72), mark: (c.u64_at(p, 80), c.u64_at(p, 88)), rewards: c.u64_at(p, 96) } }

// ---------------------------------------------------------------- informe

struct Report { passed: u32, failed: u32 }
impl Report {
    fn check(&mut self, what: &str, ok: bool, detail: String) {
        if ok { self.passed += 1 } else { self.failed += 1 }
        println!("{}  {what}{}", if ok { "ok  " } else { "FAIL" }, if detail.is_empty() { String::new() } else { format!(" ({detail})") });
    }
    fn ok(&mut self, what: &str, res: Result<(), String>) -> bool {
        let ok = res.is_ok();
        self.check(what, ok, if let Err(e) = res { e } else { String::new() });
        ok
    }
    fn refused(&mut self, what: &str, res: Result<(), String>, want: &str) {
        match res {
            Ok(_) => self.check(what, false, "pasó".into()),
            Err(e) => self.check(what, e.contains(want), format!("rechazado: {e}")),
        }
    }
    fn eq<T: PartialEq + std::fmt::Debug>(&mut self, what: &str, got: T, want: T) {
        let ok = got == want;
        self.check(what, ok, if ok { String::new() } else { format!("hay {got:?}, se esperaba {want:?}") });
    }
}

const P: Params = Params { rate: 1_000, start: 2_000, end: 12_000 };

// ---------------------------------------------------------------- pruebas

fn open_tests(r: &mut Report, c: &mut Chain) {
    let (sm, rm) = (c.mint(6), c.mint(6));
    let o = prepare(c, &sm, &rm, P);
    let before = c.balance(&o.funder_tok);
    r.ok("abrir: una granja se abre", o.send(c));
    let f = o.farm();
    r.check("abrir: el registro guarda vaults, calendario y estado vacío",
        c.u64_at(&f.key, 0) == FARM_MAGIC && c.u64_at(&f.key, 8) == f.bump as u64 && c.key_at(&f.key, 16) == f.stake_vault
            && c.key_at(&f.key, 48) == f.reward_vault && chain_farm(c, &f.key) == MFarm::new(P), String::new());
    r.eq("abrir: todo el presupuesto pasa del fundador al reward vault", (c.balance(&f.reward_vault), before - c.balance(&o.funder_tok)), (f.budget(), P.budget()));
    r.eq("abrir: el stake vault queda intacto", c.balance(&f.stake_vault), 0);
    r.refused("abrir: una granja abierta no se reabre", o.send(c), "AccountAlreadyInitialized");

    let o = prepare(c, &sm, &rm, Params { rate: 0, start: 2_000, end: 12_000 });
    r.refused("abrir: presupuesto cero se rechaza", o.send(c), "Custom(4)");
    let o = prepare(c, &sm, &rm, Params { rate: 1_000, start: 500, end: 12_000 });
    r.refused("abrir: start en el pasado se rechaza", o.send(c), "Custom(4)");
    let o = prepare(c, &sm, &rm, Params { rate: 1_000, start: 2_000, end: 2_000 });
    r.refused("abrir: end <= start se rechaza", o.send(c), "Custom(4)");

    let o = prepare(c, &sm, &rm, P);
    let mut ix = o.ix(c);
    ix.accounts[0] = meta(o.farm.pubkey(), false, true);
    r.refused("abrir: la cuenta farm debe firmar", c.send(&[ix], &[&o.funder]), "MissingRequiredSignature");
    let o = prepare(c, &sm, &rm, P);
    let mut ix = o.ix(c);
    ix.accounts[1] = meta(o.funder.pubkey(), false, false);
    r.refused("abrir: el fundador debe firmar", c.send(&[ix], &[&o.farm]), "MissingRequiredSignature");
}

fn flow_tests(r: &mut Report, c: &mut Chain) {
    c.set_slot(2_000);
    let f = make_farm(c, P);
    let u = make_user(c, &f, 10_000);
    let mut m = MFarm::new(P);
    let mut mp = MPos::default();

    r.ok("depositar: 1000 en la posición nueva", deposit(c, &f, &u, 1_000));
    m.deposit(&mut mp, 1_000, c.slot()).unwrap();
    r.eq("depositar: el farm de la cadena es el del modelo", chain_farm(c, &f.key), m);
    r.eq("depositar: la posición de la cadena es la del modelo", chain_pos(c, &u.pos.pubkey()), mp);
    r.eq("depositar: el stake vault tiene el total", c.balance(&f.stake_vault), 1_000);
    r.eq("depositar: el usuario tiene 9000", c.balance(&u.stake_tok), 9_000);

    c.set_slot(3_000);
    r.ok("depositar: 500 más en la misma posición", deposit(c, &f, &u, 500));
    m.deposit(&mut mp, 500, c.slot()).unwrap();
    r.eq("depositar: el farm coincide", chain_farm(c, &f.key), m);
    r.eq("depositar: la posición coincide", chain_pos(c, &u.pos.pubkey()), mp);

    c.set_slot(5_000);
    let want_due = m.owed_at(&mp, 5_000).unwrap();
    r.ok("reclamar: paga lo debido", claim(c, &f, &u));
    let due = m.claim(&mut mp, 5_000).unwrap();
    r.eq("reclamar: lo pagado es lo que dice el modelo", c.balance(&u.reward_tok), due);
    r.eq("reclamar: due del modelo == owed previo", due, want_due);
    r.eq("reclamar: el farm coincide", chain_farm(c, &f.key), m);
    r.eq("reclamar: la posición coincide", chain_pos(c, &u.pos.pubkey()), mp);
    let bal = c.balance(&u.reward_tok);
    r.ok("reclamar: un segundo claim en el mismo slot va bien", claim(c, &f, &u));
    r.eq("reclamar: el segundo claim en el mismo slot paga 0", c.balance(&u.reward_tok), bal);
    m.claim(&mut mp, 5_000).unwrap();

    c.set_slot(7_000);
    r.ok("retirar: 600 (parcial)", withdraw(c, &f, &u, 600));
    m.withdraw(&mut mp, 600, 7_000).unwrap();
    r.eq("retirar: el farm coincide", chain_farm(c, &f.key), m);
    r.eq("retirar: la posición coincide (mark := acc, rewards liquidados)", chain_pos(c, &u.pos.pubkey()), mp);
    r.eq("retirar: stake de vuelta al usuario", c.balance(&u.stake_tok), 8_500 + 600);
    r.eq("retirar: el stake vault baja 600", c.balance(&f.stake_vault), 900);
    let before_claim = c.balance(&u.reward_tok);
    c.set_slot(9_000);
    r.ok("retirar: reclamar tras retirar paga lo liquidado + lo nuevo", claim(c, &f, &u));
    let due2 = m.claim(&mut mp, 9_000).unwrap();
    r.eq("retirar: lo cobrado tras retirar es lo del modelo", c.balance(&u.reward_tok) - before_claim, due2);
    r.check("retirar: se cobra algo (las recompensas no se perdieron)", due2 > 0 && chain_pos(c, &u.pos.pubkey()) == mp, format!("due={due2}"));

    c.set_slot(10_000);
    let acc_before = chain_farm(c, &f.key).acc;
    let total_before = c.balance(&f.stake_vault);
    let bal_before = c.balance(&u.reward_tok);
    r.ok("harvest: con una sola cuenta (farm)", harvest(c, &f));
    let cf = chain_farm(c, &f.key);
    r.eq("harvest: last := slot", cf.last, 10_000);
    r.check("harvest: acc subió", cf.acc.1 > acc_before.1 || (cf.acc.1 == acc_before.1 && cf.acc.0 >= acc_before.0), String::new());
    r.check("harvest: no mueve stake ni pagos", c.balance(&f.stake_vault) == total_before && c.balance(&u.reward_tok) == bal_before && cf.paid == m.paid && cf.total == m.total, String::new());
    let (last_m, acc_m) = m.accrue(10_000).unwrap();
    m.last = last_m; m.acc = acc_m;
    r.eq("harvest: el farm coincide con el modelo", cf, m);
    r.ok("harvest: un segundo harvest en el mismo slot no cambia nada", harvest(c, &f));
    r.eq("harvest: idempotente", chain_farm(c, &f.key), cf);

    let stake_left = chain_pos(c, &u.pos.pubkey()).amount;
    r.ok("salida: emergencia devuelve el stake", exit(c, &f, &u));
    let out = m.exit(&mut mp).unwrap();
    r.eq("salida: devuelve exactamente el stake", out, stake_left);
    r.eq("salida: el usuario recupera su stake", c.balance(&u.stake_tok), 10_000);
    r.eq("salida: el stake vault queda a 0", c.balance(&f.stake_vault), 0);
    r.eq("salida: el farm coincide", chain_farm(c, &f.key), m);
    r.eq("salida: la posición queda a 0", chain_pos(c, &u.pos.pubkey()).amount, 0);
}

fn refusal_tests(r: &mut Report, c: &mut Chain) {
    c.set_slot(2_000);
    let f = make_farm(c, P);
    let u = make_user(c, &f, 5_000);
    r.ok("rechazos: depósito inicial", deposit(c, &f, &u, 1_000));
    let other = make_user(c, &f, 1_000);
    r.ok("rechazos: otro usuario con su posición", deposit(c, &f, &other, 100));

    r.refused("retirar: más que el stake se rechaza", withdraw(c, &f, &u, 1_001), "Custom(9)");
    r.refused("depositar: user que no es el dueño de la posición", {
        let ix = f.deposit_ix(c, &u.pos.pubkey(), &other.kp.pubkey(), &other.stake_tok, 1, false);
        let k = &other.kp; c.send(&[ix], &[k])
    }, "Custom(3)");
    r.refused("retirar: user que no es el dueño", {
        let ix = f.withdraw_ix(c, &u.pos.pubkey(), &other.kp.pubkey(), &other.stake_tok, 1);
        let k = &other.kp; c.send(&[ix], &[k])
    }, "Custom(3)");
    r.refused("reclamar: sin firma del usuario", {
        let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok, &f.reward_vault, &f.reward_mint, &TOKEN, false, false, vec![4]);
        c.send(&[ix], &[])
    }, "MissingRequiredSignature");
    r.refused("retirar: vault equivocado (el de recompensas)", {
        let mut d = vec![2u8]; d.extend_from_slice(&1u64.to_le_bytes());
        let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.stake_tok, &f.reward_vault, &f.stake_mint, &TOKEN, false, true, d);
        let k = &u.kp; c.send(&[ix], &[k])
    }, "Custom(1)");
    r.refused("reclamar: vault equivocado (el de stake)", {
        let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok, &f.stake_vault, &f.reward_mint, &TOKEN, false, true, vec![4]);
        let k = &u.kp; c.send(&[ix], &[k])
    }, "Custom(1)");
    r.refused("depositar: una posición sin inicializar no firma", {
        let prog = c.prog;
        let pos = c.fresh(POS_SIZE, &prog);
        let ix = f.deposit_ix(c, &pos.pubkey(), &u.kp.pubkey(), &u.stake_tok, 1, false);
        let k = &u.kp; c.send(&[ix], &[k])
    }, "MissingRequiredSignature");
    let f2 = make_farm(c, Params { rate: 10, start: 2_000, end: 12_000 });
    let u2 = make_user(c, &f2, 100);
    r.ok("rechazos: depósito en la segunda granja", deposit(c, &f2, &u2, 10));
    r.refused("reclamar: posición de otra granja", {
        let ix = f.claim_ix(c, &u2.pos.pubkey(), &u2.kp.pubkey(), &u2.reward_tok);
        let k = &u2.kp; c.send(&[ix], &[k])
    }, "Custom(2)");
    r.refused("instrucción desconocida (op 6)", {
        let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok, &f.reward_vault, &f.reward_mint, &TOKEN, false, true, vec![6]);
        let k = &u.kp; c.send(&[ix], &[k])
    }, "InvalidInstructionData");
    r.refused("datos de longitud incorrecta", {
        let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok, &f.reward_vault, &f.reward_mint, &TOKEN, false, true, vec![4, 0]);
        let k = &u.kp; c.send(&[ix], &[k])
    }, "InvalidInstructionData");
    r.refused("harvest con dos cuentas se rechaza", {
        let ix = Instruction { program_id: c.prog, accounts: vec![meta(f.key, false, true), meta(u.pos.pubkey(), false, false)], data: vec![3] };
        c.send(&[ix], &[])
    }, "NotEnoughAccountKeys");
    r.refused("harvest con una cuenta que no es la granja", {
        let ix = Instruction { program_id: c.prog, accounts: vec![meta(u.pos.pubkey(), false, true)], data: vec![3] };
        c.send(&[ix], &[])
    }, "InvalidAccountData");
}

fn zero_staked_tests(r: &mut Report, c: &mut Chain) {
    c.set_slot(2_000);
    let f = make_farm(c, P);
    c.set_slot(4_000);
    r.ok("vacío: harvest sin nadie en stake", harvest(c, &f));
    let cf = chain_farm(c, &f.key);
    r.check("vacío: last := 4000, acc := 0", cf.last == 4_000 && cf.acc == (0, 0), String::new());
    let u = make_user(c, &f, 1_000);
    r.ok("vacío: el primero entra", deposit(c, &f, &u, 1_000));
    let cp = chain_pos(c, &u.pos.pubkey());
    r.check("vacío: su mark es el acc actual (0)", cp.mark == (0, 0), format!("{:?}", cp));
    c.set_slot(5_000);
    let mut m = MFarm::new(P);
    let mut mp = MPos::default();
    m.last = 4_000;
    m.deposit(&mut mp, 1_000, 4_000).unwrap();
    let due = m.claim(&mut mp, 5_000).unwrap();
    r.ok("vacío: claim tras 1000 slots (4000→5000, 1000/slot)", claim(c, &f, &u));
    r.eq("vacío: se cobra sólo lo ganado desde que entró (1.000.000)", c.balance(&u.reward_tok), due);
    r.eq("vacío: due == 1.000.000", due, 1_000_000);
}


fn edge_overflow_tests(r: &mut Report, c: &mut Chain) {
    // Presupuesto máximo que cabe en u64 = (2^32-1)^2 y total = 1: el acumulador llega al borde
    // superior de u64 (accW = presupuesto, accF = 0) sin desbordar.
    let p = Params { rate: u32::MAX as u64, start: 2_000, end: 2_000 + u32::MAX as u64 };
    c.set_slot(1_000);
    let f = make_farm(c, p);
    let budget = p.budget();
    r.eq("borde: presupuesto máximo (2^32-1)^2 cabe en u64", budget, (u32::MAX as u64) * (u32::MAX as u64));
    let u = make_user(c, &f, 1);
    let mut m = MFarm::new(p);
    let mut mp = MPos::default();

    c.set_slot(2_000);
    r.ok("borde: depósito de 1 con presupuesto ~u64::MAX", deposit(c, &f, &u, 1));
    m.deposit(&mut mp, 1, 2_000).unwrap();
    r.eq("borde: el farm coincide tras el depósito", chain_farm(c, &f.key), m);

    let mid = 2_000 + (u32::MAX as u64) / 2;
    c.set_slot(mid);
    r.ok("borde: harvest a mitad del calendario", harvest(c, &f));
    let (last_m, acc_m) = m.accrue(mid).unwrap();
    m.last = last_m; m.acc = acc_m;
    r.eq("borde: el farm coincide a mitad (accW = rate·dt)", chain_farm(c, &f.key), m);

    c.set_slot(p.end);
    r.ok("borde: claim al final del calendario", claim(c, &f, &u));
    let due = m.claim(&mut mp, p.end).unwrap();
    r.eq("borde: due = presupuesto exacto", due, budget);
    r.eq("borde: el usuario cobra el presupuesto entero", c.balance(&u.reward_tok), budget);
    r.eq("borde: el reward vault queda a 0", c.balance(&f.reward_vault), 0);
    let cf = chain_farm(c, &f.key);
    r.eq("borde: acc = (0, presupuesto) en el tope de u64", cf.acc, (0, budget));
    r.check("borde: accW ≤ u64::MAX sin desbordar", cf.acc.1 == budget && cf.paid == budget && cf.acc.0 <= S, String::new());
    r.eq("borde: el farm coincide tras el claim", cf, m);
    r.ok("borde: retirar el stake de 1 tras vaciar el reward", withdraw(c, &f, &u, 1));
    r.eq("borde: stake vault a 0", c.balance(&f.stake_vault), 0);
    let bal = c.balance(&u.reward_tok);
    r.ok("borde: claim final (ya no queda nada)", claim(c, &f, &u));
    r.eq("borde: el claim final paga 0", c.balance(&u.reward_tok), bal);
}

// ---------------------------------------------------------------- Token-2022: filtro de extensiones


/// Cuenta de token "a mano" (165 bytes, dueña del SPL Token clásico) con `mint` y `owner`, para
/// pruebas de filtrado que no deben llegar a la CPI real.
fn raw_token_account(c: &mut Chain, mint: &Address, owner: &Address) -> Address {
    let a = Address::new_unique();
    let mut d = vec![0u8; 165];
    d[0..32].copy_from_slice(mint.as_ref());
    d[32..64].copy_from_slice(owner.as_ref());
    d[108] = 1; // state: initialized
    c.svm.set_account(a, Account { lamports: rent(165), data: d, owner: TOKEN, ..Default::default() }).unwrap();
    a
}

/// Mint falso de Token-2022 (170 bytes) con una extensión TLV de tipo `ext` y longitud 0 en el
/// offset 166. `mintExts` sólo permite los tipos 18..23 (metadatos/grupos); el resto debe dar
/// `Custom(7)` (badMint).
fn fake_ext_mint(c: &mut Chain, ext: u16) -> Address {
    let m = Address::new_unique();
    let mut data = vec![0u8; 170];
    data[44] = 6; // decimals (no se llega a usar en los rechazos)
    data[165] = 1; // AccountType::Mint
    data[166..168].copy_from_slice(&ext.to_le_bytes());
    data[168..170].copy_from_slice(&0u16.to_le_bytes());
    c.svm.set_account(m, Account { lamports: SOL, data, owner: TOKEN_2022, ..Default::default() }).unwrap();
    m
}

fn token2022_tests(r: &mut Report, c: &mut Chain) {
    c.set_slot(2_000);
    let f = make_farm(c, P);
    let u = make_user(c, &f, 5_000);
    r.ok("token-2022: depósito inicial para tener posición y cuenta de recompensa", deposit(c, &f, &u, 1_000));

    // InitializeFarm: el reward mint con extensión peligrosa se rechaza con Custom(7).
    let p = P;
    let fake = fake_ext_mint(c, 14); // TransferHook
    let prog = c.prog;
    let farm = c.fresh(FARM_SIZE, &prog);
    let (auth, bump) = authority(c, &farm.pubkey());
    let stake_vault = raw_token_account(c, &f.stake_mint, &auth);
    let reward_vault = raw_token_account(c, &fake, &auth);
    let funder = c.wallet();
    let funder_tok = raw_token_account(c, &fake, &funder.pubkey());
    let ix = open_ix(c, &farm.pubkey(), &funder.pubkey(), &funder_tok, &reward_vault, &fake, &auth, &TOKEN, &stake_vault, bump, p);
    r.refused("token-2022: InitializeFarm rechaza reward mint con transfer hook (Custom(7))",
        c.send(&[ix], &[&farm, &funder]), "Custom(7)");

    for (t, name) in [
        (1u16, "transfer fee"),
        (6, "default account state"),
        (10, "interest bearing"),
        (12, "permanent delegate"),
        (14, "transfer hook"),
        (15, "transfer hook account"),
    ] {
        let fake = fake_ext_mint(c, t);
        let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok, &f.reward_vault, &fake, &TOKEN_2022, false, true, vec![4]);
        let k = &u.kp;
        r.refused(&format!("token-2022: ClaimRewards rechaza extensión tipo {t} ({name}) con Custom(7)"),
            c.send(&[ix], &[k]), "Custom(7)");
    }

    // Los tipos 18..23 (metadatos/grupos) pasan el filtro: el fallo ya no es badMint, sino la CPI
    // (en este test la cuenta de usuario es de SPL Token clásico y no de Token-2022).
    let fake_meta = fake_ext_mint(c, 18); // MetadataPointer
    let ix = f.ix_with(c, &u.pos.pubkey(), &u.kp.pubkey(), &u.reward_tok, &f.reward_vault, &fake_meta, &TOKEN_2022, false, true, vec![4]);
    let k = &u.kp;
    let res = c.send(&[ix], &[k]);
    let not_badmint = match &res { Ok(_) => false, Err(e) => !e.contains("Custom(7)") };
    r.check("token-2022: la extensión 18 (metadata pointer) pasa el filtro de badMint", not_badmint, format!("cadena {:?}", res));
}

// ---------------------------------------------------------------- Token-2022: camino de éxito real

fn pk2(a: &Address) -> solana_pubkey::Pubkey {
    solana_pubkey::Pubkey::new_from_array(<[u8; 32]>::try_from(a.as_ref()).unwrap())
}

/// Convierte una instrucción de `spl-token-2022` (solana-instruction 2.x) a la de este arnés.
macro_rules! t22ix {
    ($e:expr) => {{
        let ix = $e.expect("ix token-2022");
        Instruction {
            program_id: Address::try_from(ix.program_id.as_ref()).unwrap(),
            accounts: ix.accounts.iter().map(|m| meta(Address::try_from(m.pubkey.as_ref()).unwrap(), m.is_signer, m.is_writable)).collect(),
            data: ix.data.clone(),
        }
    }};
}

/// Crea un mint Token-2022 real (6 decimales) con la extensión MetadataPointer (tipo 18)
/// inicializada: el mint pasa el filtro de `checkToken` y la CPI de transferencias funciona.
fn t22_metadata_mint(c: &mut Chain) -> Address {
    use spl_token_2022::{extension::ExtensionType, instruction as t22, state::Mint};
    let kp = Keypair::new();
    let len = ExtensionType::try_calculate_account_len::<Mint>(&[ExtensionType::MetadataPointer]).unwrap();
    let create = c.create_account(&kp.pubkey(), len, &TOKEN_2022);
    c.send(&[create], &[&kp]).expect("crea cuenta mint 2022");
    let init_ext = t22ix!(spl_token_2022::extension::metadata_pointer::instruction::initialize(
        &pk2(&TOKEN_2022), &pk2(&kp.pubkey()), None, Some(pk2(&kp.pubkey()))));
    let init_mint = t22ix!(t22::initialize_mint2(&pk2(&TOKEN_2022), &pk2(&kp.pubkey()), &pk2(&c.payer.pubkey()), None, 6));
    c.send(&[init_ext, init_mint], &[]).expect("inicializa mint 2022 con MetadataPointer");
    kp.pubkey()
}

fn t22_token_account(c: &mut Chain, mint: &Address, owner: &Address) -> Address {
    use spl_token_2022::instruction as t22;
    let kp = Keypair::new();
    let create = c.create_account(&kp.pubkey(), 165, &TOKEN_2022);
    c.send(&[create], &[&kp]).expect("crea cuenta token 2022");
    let init = t22ix!(t22::initialize_account3(&pk2(&TOKEN_2022), &pk2(&kp.pubkey()), &pk2(mint), &pk2(owner)));
    c.send(&[init], &[]).expect("inicializa cuenta token 2022");
    kp.pubkey()
}

fn t22_mint_to(c: &mut Chain, mint: &Address, to: &Address, amount: u64) {
    use spl_token_2022::instruction as t22;
    let ix = t22ix!(t22::mint_to(&pk2(&TOKEN_2022), &pk2(mint), &pk2(to), &pk2(&c.payer.pubkey()), &[], amount));
    c.send(&[ix], &[]).expect("mint_to token 2022");
}

fn token2022_success_tests(r: &mut Report, c: &mut Chain) {
    c.set_slot(1_000);
    let p = Params { rate: 1_000, start: 2_000, end: 2_200 };
    let budget = p.budget();
    let stake_mint = t22_metadata_mint(c);
    let reward_mint = t22_metadata_mint(c);

    let prog = c.prog;
    let farm = c.fresh(FARM_SIZE, &prog);
    let (auth, bump) = authority(c, &farm.pubkey());
    let stake_vault = t22_token_account(c, &stake_mint, &auth);
    let reward_vault = t22_token_account(c, &reward_mint, &auth);
    let payer = c.payer.pubkey();
    let funder_tok = t22_token_account(c, &reward_mint, &payer);
    let user_stake = t22_token_account(c, &stake_mint, &payer);
    let user_reward = t22_token_account(c, &reward_mint, &payer);
    t22_mint_to(c, &reward_mint, &funder_tok, budget);
    t22_mint_to(c, &stake_mint, &user_stake, 1_000);

    let mut d = vec![0u8, bump];
    for v in [p.rate, p.start, p.end] { d.extend_from_slice(&v.to_le_bytes()); }
    let open = Instruction { program_id: c.prog, accounts: vec![
        meta(farm.pubkey(), true, true), meta(payer, true, false), meta(funder_tok, false, true),
        meta(reward_vault, false, true), meta(reward_mint, false, false), meta(auth, false, false),
        meta(TOKEN_2022, false, false), meta(stake_vault, false, false)], data: d };
    r.ok("token-2022 real: InitializeFarm con mints MetadataPointer", c.send(&[open], &[&farm]));

    c.set_slot(2_000);
    let pos = c.fresh(POS_SIZE, &prog);
    let mut d = vec![1u8]; d.extend_from_slice(&1_000u64.to_le_bytes());
    let dep = Instruction { program_id: c.prog, accounts: vec![
        meta(farm.pubkey(), false, true), meta(pos.pubkey(), true, true), meta(payer, true, false),
        meta(user_stake, false, true), meta(stake_vault, false, true), meta(stake_mint, false, false),
        meta(auth, false, false), meta(TOKEN_2022, false, false)], data: d };
    r.ok("token-2022 real: Deposit (1000) por la CPI de Token-2022", c.send(&[dep], &[&pos]));
    r.eq("token-2022 real: el stake vault tiene 1000", c.balance(&stake_vault), 1_000);

    c.set_slot(2_100);
    let claim = Instruction { program_id: c.prog, accounts: vec![
        meta(farm.pubkey(), false, true), meta(pos.pubkey(), false, true), meta(payer, true, false),
        meta(user_reward, false, true), meta(reward_vault, false, true), meta(reward_mint, false, false),
        meta(auth, false, false), meta(TOKEN_2022, false, false)], data: vec![4] };
    r.ok("token-2022 real: ClaimRewards por la CPI de Token-2022", c.send(&[claim], &[]));
    r.eq("token-2022 real: cobra 100 000 (1000/slot × 100 slots)", c.balance(&user_reward), 100_000);

    let withdraw = Instruction { program_id: c.prog, accounts: vec![
        meta(farm.pubkey(), false, true), meta(pos.pubkey(), false, true), meta(payer, true, false),
        meta(user_stake, false, true), meta(stake_vault, false, true), meta(stake_mint, false, false),
        meta(auth, false, false), meta(TOKEN_2022, false, false)],
        data: { let mut d = vec![2u8]; d.extend_from_slice(&1_000u64.to_le_bytes()); d } };
    r.ok("token-2022 real: Withdraw (1000) por la CPI de Token-2022", c.send(&[withdraw], &[]));
    r.eq("token-2022 real: el usuario recupera su stake", c.balance(&user_stake), 1_000);
    r.eq("token-2022 real: stake vault a 0", c.balance(&stake_vault), 0);
}

fn rnd(state: &mut u64) -> u64 {
    *state ^= *state << 13;
    *state ^= *state >> 7;
    *state ^= *state << 17;
    *state
}

fn random_run(c: &mut Chain, steps: u32, seed: u64) -> u32 {
    c.set_slot(2_000);
    let f = make_farm(c, P);
    let mut m = MFarm::new(P);
    let mut users: Vec<(User, MPos)> = Vec::new();
    let mut rng: u64 = seed ^ 0x9E3779B97F4A7C15;
    let mut failures = 0u32;
    for step in 0..steps {
        c.set_slot(c.slot() + rnd(&mut rng) % 301);
        let now = c.slot();
        let op = rnd(&mut rng) % 10;
        if users.is_empty() || op == 0 {
            let u = make_user(c, &f, 5_000_000);
            let amount = rnd(&mut rng) % 10_000 + 1;
            let res = deposit(c, &f, &u, amount);
            let mut mp = MPos::default();
            let mres = m.deposit(&mut mp, amount, now);
            if res.is_ok() != mres.is_some() {
                failures += 1;
                println!("FAIL  random[{step}]: depósito nuevo, cadena {:?}, modelo {:?}", res, mres);
            }
            users.push((u, mp));
        } else {
            let idx = (rnd(&mut rng) as usize) % users.len();
            let (u, mp) = &mut users[idx];
            let mut do_amt = |_mp: &MPos, hi: u64| -> u64 { rnd(&mut rng) % hi.max(1) };
            let res: Result<(), String>;
            let mres: Result<(), ()>;
            match op {
                1..=3 => {
                    let amt = do_amt(mp, mp.amount + 1);
                    res = withdraw(c, &f, u, amt);
                    mres = m.withdraw(mp, amt, now).ok_or(());
                }
                4..=6 => {
                    res = claim(c, &f, u);
                    mres = m.claim(mp, now).map(|_| ()).ok_or(());
                }
                7 => {
                    res = exit(c, &f, u);
                    mres = m.exit(mp).map(|_| ()).ok_or(());
                }
                8 => {
                    res = harvest(c, &f);
                    mres = match m.accrue(now) { Some((l, a)) => { m.last = l; m.acc = a; Ok(()) }, None => Err(()) };
                }
                _ => {
                    let amt = rnd(&mut rng) % 100_000 + 1;
                    res = deposit(c, &f, u, amt);
                    mres = m.deposit(mp, amt, now).ok_or(());
                }
            }
            if res.is_ok() != mres.is_ok() {
                failures += 1;
                println!("FAIL  random[{step}] op={op}: cadena {:?}, modelo {:?}", res, mres);
            }
        }
        let cf = chain_farm(c, &f.key);
        if cf != m {
            failures += 1;
            println!("FAIL  random[{step}]: farm cadena {:?} != modelo {:?}", cf, m);
        }
        let mut sum_amt: u64 = 0;
        let mut sum_owed: u128 = 0;
        for (u, mp) in &users {
            let cp = chain_pos(c, &u.pos.pubkey());
            if cp != *mp {
                failures += 1;
                println!("FAIL  random[{step}]: posición cadena {:?} != modelo {:?}", cp, mp);
            }
            sum_amt += cp.amount;
            sum_owed += m.owed_at(&cp, now).unwrap_or(0) as u128;
        }
        let stake_bal = c.balance(&f.stake_vault) as u128;
        let reward_bal = c.balance(&f.reward_vault) as u128;
        let budget = m.budget() as u128;
        if stake_bal != sum_amt as u128 || stake_bal != cf.total as u128 {
            failures += 1;
            println!("FAIL  random[{step}]: solvencia de stake: vault {stake_bal} total {} suma {sum_amt}", cf.total);
        }
        if sum_owed > reward_bal {
            failures += 1;
            println!("FAIL  random[{step}]: el reward vault {reward_bal} no cubre lo debido {sum_owed}");
        }
        if (cf.paid as u128) + sum_owed > budget {
            failures += 1;
            println!("FAIL  random[{step}]: paid + debido > presupuesto: {} + {sum_owed} > {budget}", cf.paid);
        }
        if reward_bal + cf.paid as u128 != budget {
            failures += 1;
            println!("FAIL  random[{step}]: reward vault + paid != presupuesto: {reward_bal} + {} != {budget}", cf.paid);
        }
        if failures > 20 { println!("demasiados fallos, paro en el paso {step}"); break; }
    }
    failures
}

// ---------------------------------------------------------------- fuzzing estructurado

#[derive(Clone, Copy)]
struct FuzzProfile { label: &'static str, p: Params, user_tokens: u64 }

const FUZZ_PROFILES: [FuzzProfile; 6] = [
    FuzzProfile { label: "normal", p: Params { rate: 1_000, start: 2_000, end: 12_000 }, user_tokens: 5_000_000 },
    FuzzProfile { label: "largo", p: Params { rate: 1, start: 2_000, end: 2_000_000 }, user_tokens: 1 << 40 },
    FuzzProfile { label: "presupuesto~u64::MAX", p: Params { rate: u32::MAX as u64, start: 2_000, end: 2_000 + u32::MAX as u64 }, user_tokens: 1 << 60 },
    FuzzProfile { label: "rate_alto_1_slot", p: Params { rate: 1_000_000_000_000, start: 2_000, end: 2_001 }, user_tokens: 1 << 50 },
    FuzzProfile { label: "total_minimo_rate_max", p: Params { rate: u32::MAX as u64, start: 2_000, end: 2_000 + u32::MAX as u64 }, user_tokens: 64 },
    FuzzProfile { label: "total~u64::MAX", p: Params { rate: u32::MAX as u64, start: 2_000, end: 2_000 + u32::MAX as u64 }, user_tokens: u64::MAX / MAX_ACTORS as u64 },
];

const MAX_ACTORS: usize = 6;
const MAX_POSITIONS: usize = 16;

struct FuzzActor { kp: Keypair, stake_tok: Address, reward_tok: Address, stake_bal: u64, reward_bal: u64 }
struct FuzzPos { actor: usize, key: Keypair, mp: MPos }
struct FuzzFarm {
    label: &'static str,
    f: Farm,
    m: MFarm,
    actors: Vec<FuzzActor>,
    positions: Vec<FuzzPos>,
    ops_ok: [u64; 5],
    ops_refused: [u64; 5],
    peak_acc_w: u64,
    peak_total: u64,
    peak_paid: u64,
}

fn new_actor(c: &mut Chain, f: &Farm, tokens: u64) -> FuzzActor {
    let kp = c.wallet();
    let stake_tok = c.token_account(&f.stake_mint, &kp.pubkey());
    let reward_tok = c.token_account(&f.reward_mint, &kp.pubkey());
    c.mint_to(&f.stake_mint, &stake_tok, tokens);
    FuzzActor { kp, stake_tok, reward_tok, stake_bal: tokens, reward_bal: 0 }
}
fn new_pos(c: &mut Chain) -> Keypair {
    let prog = c.prog;
    c.fresh(POS_SIZE, &prog)
}
fn deposit_pos(c: &mut Chain, f: &Farm, a: &FuzzActor, pos: &Keypair, amount: u64) -> Result<(), String> {
    let new = c.u64_at(&pos.pubkey(), 0) == 0;
    let ix = f.deposit_ix(c, &pos.pubkey(), &a.kp.pubkey(), &a.stake_tok, amount, new);
    if new { c.send(&[ix], &[&a.kp, pos]) } else { c.send(&[ix], &[&a.kp]) }
}
fn withdraw_pos(c: &mut Chain, f: &Farm, a: &FuzzActor, pos: &Keypair, amount: u64) -> Result<(), String> {
    let ix = f.withdraw_ix(c, &pos.pubkey(), &a.kp.pubkey(), &a.stake_tok, amount);
    let k = &a.kp; c.send(&[ix], &[k])
}
fn claim_pos(c: &mut Chain, f: &Farm, a: &FuzzActor, pos: &Keypair) -> Result<(), String> {
    let ix = f.claim_ix(c, &pos.pubkey(), &a.kp.pubkey(), &a.reward_tok);
    let k = &a.kp; c.send(&[ix], &[k])
}
fn exit_pos(c: &mut Chain, f: &Farm, a: &FuzzActor, pos: &Keypair) -> Result<(), String> {
    let ix = f.exit_ix(c, &pos.pubkey(), &a.kp.pubkey(), &a.stake_tok);
    let k = &a.kp; c.send(&[ix], &[k])
}

/// Error que debe devolver un depósito rechazado, según el orden del programa:
/// primero los `checkedAdd` (a+amount, total+amount) y después la CPI al SPL Token.
fn deposit_err(amount: u64, prior: u64, total: u64, token_ok: bool, farm_ok: bool) -> Option<&'static str> {
    if prior.checked_add(amount).is_none() || total.checked_add(amount).is_none() {
        Some("ArithmeticOverflow")
    } else if !token_ok {
        Some("Custom(1)") // SPL Token: InsufficientFunds
    } else if !farm_ok {
        Some("ArithmeticOverflow")
    } else {
        None
    }
}

fn choose_u64(rng: &mut u64, xs: &[u64]) -> u64 {
    xs[(rnd(rng) as usize) % xs.len()]
}
/// Cantidades de depósito: aristas y valores aleatorios, SIN acotar por el saldo.
/// El modelo ahora lleva los saldos de token: si `amount > saldo`, la CPI a SPL Token falla
/// (InsufficientFunds) y tanto la cadena como el modelo deben rechazar sin cambiar estado.
fn deposit_amount(rng: &mut u64, bal: u64, total: u64) -> u64 {
    let mut xs = vec![0, 1, 2, 3, 1 << 20, 1 << 40, 1 << 60, total, total.saturating_add(1), total.saturating_sub(1),
        bal / 2, bal, bal.saturating_add(1), bal.saturating_sub(1), u64::MAX, u64::MAX - 1, rnd(rng) % 10_000 + 1];
    if bal > 0 {
        xs.push(rnd(rng) % (bal + 1));
        xs.push(rnd(rng) % (bal.min(1 << 40) + 1));
    }
    choose_u64(rng, &xs)
}
/// Cantidades de retiro: exactas, ±1 sobre el stake, sobre el total, y aristas de 64 bits
/// (las que superan el stake deben ser rechazadas por el programa y por el modelo).
fn withdraw_amount(rng: &mut u64, stake: u64, total: u64) -> u64 {
    let r = rnd(rng) % (stake.saturating_add(1));
    choose_u64(rng, &[0, 1, 2, stake / 2, stake.saturating_sub(1), stake, stake.saturating_add(1),
        total, total.saturating_add(1), u64::MAX, r])
}

fn next_slot(rng: &mut u64, now: u64, farms: &[FuzzFarm]) -> u64 {
    let mut xs = vec![now, now.saturating_add(1), now.saturating_add(2), now.saturating_add(10),
        now.saturating_add(rnd(rng) % 301), now.saturating_add(rnd(rng) % 1_000_000),
        1_999, 2_000, 2_001];
    for ff in farms {
        let e = ff.f.p.end;
        xs.push(e.saturating_sub(1));
        xs.push(e);
        xs.push(e.saturating_add(1));
        xs.push(ff.m.last);
    }
    let hi = now.saturating_add(10_000_000);
    let ok: Vec<u64> = xs.into_iter().filter(|&s| s >= now && s <= hi).collect();
    choose_u64(rng, &ok)
}

fn check_actor_tokens(c: &Chain, ff: &FuzzFarm, ai: usize, step: u32) -> u32 {
    let a = &ff.actors[ai];
    let mut failures = 0;
    let sb = c.balance(&a.stake_tok);
    if sb != a.stake_bal {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: saldo de stake del actor {ai}: cadena {sb} != modelo {}", ff.label, a.stake_bal);
    }
    let rb = c.balance(&a.reward_tok);
    if rb != a.reward_bal {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: saldo de recompensas del actor {ai}: cadena {rb} != modelo {}", ff.label, a.reward_bal);
    }
    failures
}

fn verify_fuzz(c: &Chain, ff: &mut FuzzFarm, now: u64, step: u32, touched: Option<usize>) -> u32 {
    let mut failures = 0;
    let cf = chain_farm(c, &ff.f.key);
    ff.peak_acc_w = ff.peak_acc_w.max(cf.acc.1);
    ff.peak_total = ff.peak_total.max(cf.total);
    ff.peak_paid = ff.peak_paid.max(cf.paid);
    if cf != ff.m {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: farm cadena {:?} != modelo {:?}", ff.label, cf, ff.m);
    }
    let mut sum_amt: u128 = 0;
    let mut sum_owed: u128 = 0;
    for p in &ff.positions {
        let cp = chain_pos(c, &p.key.pubkey());
        if cp != p.mp {
            failures += 1;
            println!("FAIL  fuzz[{step}] {}: posición cadena {:?} != modelo {:?}", ff.label, cp, p.mp);
        }
        sum_amt += cp.amount as u128;
        sum_owed += ff.m.owed_at(&cp, now).unwrap_or(0) as u128;
    }
    let stake_bal = c.balance(&ff.f.stake_vault) as u128;
    let reward_bal = c.balance(&ff.f.reward_vault) as u128;
    let budget = ff.m.budget() as u128;
    if stake_bal != sum_amt || stake_bal != cf.total as u128 {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: solvencia de stake: vault {stake_bal} total {} suma {sum_amt}", ff.label, cf.total);
    }
    if sum_owed > reward_bal {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: el reward vault {reward_bal} no cubre lo debido {sum_owed}", ff.label);
    }
    if (cf.paid as u128) + sum_owed > budget {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: paid + debido > presupuesto: {} + {sum_owed} > {budget}", ff.label, cf.paid);
    }
    if reward_bal + cf.paid as u128 != budget {
        failures += 1;
        println!("FAIL  fuzz[{step}] {}: reward vault + paid != presupuesto: {reward_bal} + {} != {budget}", ff.label, cf.paid);
    }
    if let Some(ai) = touched {
        failures += check_actor_tokens(c, ff, ai, step);
    }
    failures
}

fn fuzz_stats(r: &mut Report, farms: &[FuzzFarm], steps: u32, failures: u32) {
    for ff in farms {
        let n = |i: usize| format!("{}/{}", ff.ops_ok[i], ff.ops_ok[i] + ff.ops_refused[i]);
        println!("  {:<22} depósito {}  retiro {}  claim {}  salida {}  harvest {}  | pico accW {} total {} paid {}",
            ff.label, n(0), n(1), n(2), n(3), n(4), ff.peak_acc_w, ff.peak_total, ff.peak_paid);
    }
    r.check("fuzz: la ejecución estructurada coincide con el modelo y las invariantes tras cada paso",
        failures == 0, format!("{failures} fallos en {steps} pasos"));
}

fn fuzz_run(c: &mut Chain, steps: u32, seed: u64, r: &mut Report) {
    c.set_slot(1_000);
    let mut farms: Vec<FuzzFarm> = Vec::new();
    for prof in FUZZ_PROFILES {
        let f = make_farm(c, prof.p);
        farms.push(FuzzFarm { label: prof.label, f, m: MFarm::new(prof.p), actors: Vec::new(),
            positions: Vec::new(), ops_ok: [0; 5], ops_refused: [0; 5], peak_acc_w: 0, peak_total: 0, peak_paid: 0 });
    }
    let mut rng: u64 = seed ^ 0x9E3779B97F4A7C15;
    let mut failures = 0u32;
    for step in 0..steps {
        let ns = next_slot(&mut rng, c.slot(), &farms);
        c.set_slot(ns);
        let now = c.slot();
        let fi = (rnd(&mut rng) as usize) % farms.len();
        let prof = FUZZ_PROFILES[fi];
        let op = rnd(&mut rng) % 100;
        let ff = &mut farms[fi];
        let mut touched: Option<usize> = None;
        let force_new_pos = ff.positions.is_empty() && ff.actors.len() >= MAX_ACTORS;
        let op2 = if force_new_pos { 45 } else { op };
        let mut compare = |res: Result<(), String>, mres: bool, kind: &str, want_err: Option<&str>| {
            if res.is_ok() != mres {
                failures += 1;
                println!("FAIL  fuzz[{step}] {} op={op} ({kind}): cadena {:?}, modelo ok={mres}", ff.label, res);
            } else if let Some(w) = want_err {
                if let Err(ref e) = res {
                    if !e.contains(w) {
                        failures += 1;
                        println!("FAIL  fuzz[{step}] {} op={op} ({kind}): error esperado {w}, cadena {:?}", ff.label, res);
                    }
                }
            }
        };
        if !force_new_pos && (ff.positions.is_empty() || op < 16) {
            if ff.actors.len() < MAX_ACTORS && ff.positions.len() < MAX_POSITIONS {
                let amount = deposit_amount(&mut rng, prof.user_tokens, ff.m.total);
                let mut a = new_actor(c, &ff.f, prof.user_tokens);
                let pos = new_pos(c);
                let token_ok = amount <= a.stake_bal;
                let total_before = ff.m.total;
                let res = deposit_pos(c, &ff.f, &a, &pos, amount);
                let mut mp = MPos::default();
                let farm_ok = token_ok && ff.m.deposit(&mut mp, amount, now).is_some();
                if farm_ok { a.stake_bal -= amount; }
                let want = deposit_err(amount, 0, total_before, token_ok, farm_ok);
                compare(res, farm_ok, "depósito nuevo", want);
                if farm_ok { ff.ops_ok[0] += 1 } else { ff.ops_refused[0] += 1 }
                let ai = ff.actors.len();
                ff.actors.push(a);
                if farm_ok {
                    ff.positions.push(FuzzPos { actor: ai, key: pos, mp });
                    touched = Some(ai);
                }
            }
        } else {
            match op2 {
                16..=44 => {
                    let pi = (rnd(&mut rng) as usize) % ff.positions.len();
                    let ai = ff.positions[pi].actor;
                    let amount = deposit_amount(&mut rng, ff.actors[ai].stake_bal, ff.m.total);
                    let token_ok = amount <= ff.actors[ai].stake_bal;
                    let prior = ff.positions[pi].mp.amount;
                    let total_before = ff.m.total;
                    let res = deposit_pos(c, &ff.f, &ff.actors[ai], &ff.positions[pi].key, amount);
                    let farm_ok = token_ok && ff.m.deposit(&mut ff.positions[pi].mp, amount, now).is_some();
                    if farm_ok { ff.actors[ai].stake_bal -= amount; }
                    let want = deposit_err(amount, prior, total_before, token_ok, farm_ok);
                    compare(res, farm_ok, "depósito", want);
                    if farm_ok { ff.ops_ok[0] += 1 } else { ff.ops_refused[0] += 1 }
                    touched = Some(ai);
                }
                45..=49 | 0..=15 | 91..=99 if force_new_pos => {
                    if ff.positions.len() < MAX_POSITIONS {
                        let ai = (rnd(&mut rng) as usize) % ff.actors.len();
                        let amount = deposit_amount(&mut rng, ff.actors[ai].stake_bal, ff.m.total);
                        let token_ok = amount <= ff.actors[ai].stake_bal;
                        let total_before = ff.m.total;
                        let pos = new_pos(c);
                        let res = deposit_pos(c, &ff.f, &ff.actors[ai], &pos, amount);
                        let mut mp = MPos::default();
                        let farm_ok = token_ok && ff.m.deposit(&mut mp, amount, now).is_some();
                        if farm_ok { ff.actors[ai].stake_bal -= amount; }
                        let want = deposit_err(amount, 0, total_before, token_ok, farm_ok);
                        compare(res, farm_ok, "posición nueva", want);
                        if farm_ok { ff.ops_ok[0] += 1 } else { ff.ops_refused[0] += 1 }
                        if farm_ok {
                            ff.positions.push(FuzzPos { actor: ai, key: pos, mp });
                            touched = Some(ai);
                        }
                    }
                }
                50..=69 => {
                    let pi = (rnd(&mut rng) as usize) % ff.positions.len();
                    let ai = ff.positions[pi].actor;
                    let amount = withdraw_amount(&mut rng, ff.positions[pi].mp.amount, ff.m.total);
                    let res = withdraw_pos(c, &ff.f, &ff.actors[ai], &ff.positions[pi].key, amount);
                    let farm_ok = ff.m.withdraw(&mut ff.positions[pi].mp, amount, now).is_some();
                    if farm_ok {
                        ff.actors[ai].stake_bal = ff.actors[ai].stake_bal.checked_add(amount).expect("saldo stake modelo desborda");
                    }
                    compare(res, farm_ok, "retiro", if !farm_ok { Some("Custom(9)") } else { None });
                    if farm_ok { ff.ops_ok[1] += 1 } else { ff.ops_refused[1] += 1 }
                    touched = Some(ai);
                }
                70..=84 => {
                    let pi = (rnd(&mut rng) as usize) % ff.positions.len();
                    let ai = ff.positions[pi].actor;
                    let res = claim_pos(c, &ff.f, &ff.actors[ai], &ff.positions[pi].key);
                    let due = ff.m.claim(&mut ff.positions[pi].mp, now);
                    let farm_ok = due.is_some();
                    if let Some(d) = due {
                        ff.actors[ai].reward_bal = ff.actors[ai].reward_bal.checked_add(d).expect("saldo reward modelo desborda");
                    }
                    compare(res, farm_ok, "claim", None);
                    if farm_ok { ff.ops_ok[2] += 1 } else { ff.ops_refused[2] += 1 }
                    touched = Some(ai);
                }
                85..=90 => {
                    let pi = (rnd(&mut rng) as usize) % ff.positions.len();
                    let ai = ff.positions[pi].actor;
                    let res = exit_pos(c, &ff.f, &ff.actors[ai], &ff.positions[pi].key);
                    let out = ff.m.exit(&mut ff.positions[pi].mp);
                    let farm_ok = out.is_some();
                    if let Some(a) = out {
                        ff.actors[ai].stake_bal = ff.actors[ai].stake_bal.checked_add(a).expect("saldo stake modelo desborda");
                    }
                    compare(res, farm_ok, "salida", None);
                    if farm_ok { ff.ops_ok[3] += 1 } else { ff.ops_refused[3] += 1 }
                    touched = Some(ai);
                }
                _ => {
                    let res = harvest(c, &ff.f);
                    let mres = match ff.m.accrue(now) { Some((l, a)) => { ff.m.last = l; ff.m.acc = a; true }, None => false };
                    compare(res, mres, "harvest", None);
                    if mres { ff.ops_ok[4] += 1 } else { ff.ops_refused[4] += 1 }
                }
            }
        }
        failures += verify_fuzz(c, &mut farms[fi], now, step, touched);
        if failures > 20 { println!("demasiados fallos, paro en el paso {step}"); break; }
    }
    // Comprobación final de todos los saldos de token de todos los actores.
    for fi in 0..farms.len() {
        for ai in 0..farms[fi].actors.len() {
            failures += check_actor_tokens(c, &farms[fi], ai, steps);
        }
        let now = c.slot();
        failures += verify_fuzz(c, &mut farms[fi], now, steps, None);
    }
    fuzz_stats(r, &farms, steps, failures);
}

fn main() {
    let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let so = std::fs::read(root.join("build/yield_farm.so")).unwrap_or_else(|e| panic!("build/yield_farm.so: {e} (compílalo antes)"));
    assert_eq!(u32::from_le_bytes(so[48..52].try_into().unwrap()), 3, "no es sBPF v3");
    println!("yield_farm.so {} bytes\n", so.len());
    let mut r = Report { passed: 0, failed: 0 };
    let mut c = Chain::new(&so);
    open_tests(&mut r, &mut c);
    flow_tests(&mut r, &mut c);
    refusal_tests(&mut r, &mut c);
    zero_staked_tests(&mut r, &mut c);
    edge_overflow_tests(&mut r, &mut c);
    token2022_tests(&mut r, &mut c);
    token2022_success_tests(&mut r, &mut c);
    let steps: u32 = std::env::var("STEPS").ok().and_then(|s| s.parse().ok()).unwrap_or(3000);
    let seed: u64 = std::env::var("SEED").ok().and_then(|s| s.parse().ok()).unwrap_or(1);
    let mode = std::env::var("MODE").unwrap_or_else(|_| "fuzz".into());
    if mode == "uniform" {
        let fails = random_run(&mut c, steps, seed);
        r.check("random: la ejecución aleatoria coincide con el modelo tras cada paso", fails == 0, format!("{fails} fallos en {steps} pasos"));
    } else {
        fuzz_run(&mut c, steps, seed, &mut r);
    }
    println!("\n{} ok, {} fallos", r.passed, r.failed);
    std::process::exit(if r.failed == 0 { 0 } else { 1 });
}
