# make            compile the program: build/yield_farm.so (Lean 4.36, lean-toolchain; lean-solana-kit v0.2.0)
# make proofs     build program + model + theorems and print what the main theorems rest on
# make test       run build/yield_farm.so in LiteSVM (tests/, Rust): every instruction, every refusal, and a
#                 long random run checked against a model after each step (STEPS=, SEED=)
# make check      the structured fuzz twice (20 000 steps, seeds 1 and 7)
# make reproduce  clean build + SHA-256 check + proofs + test, logs saved in logs/ (scripts/reproduce.sh)
# make reproduce-long  the same plus 100k-step fuzz (seeds 1, 2) and 1M-step fuzz (seed 7)
# make deploy     print the devnet deploy commands (runs nothing)

LAKE ?= lake
SO   := build/yield_farm.so

.PHONY: all proofs test check reproduce reproduce-long deploy clean distclean

all: $(SO)

$(SO): YieldFarm/Program.lean lakefile.toml lean-toolchain
	$(LAKE) build YieldFarm.Program
	mkdir -p build
	$(LAKE) exe lean-svm build YieldFarm.Program YieldFarm.entrypoint -o $@

proofs:
	$(LAKE) build
	$(LAKE) env lean scripts/axioms.lean

test: all
	RUSTC_WRAPPER= cargo run --release --manifest-path tests/Cargo.toml

check: all
	RUSTC_WRAPPER= STEPS=20000 SEED=1 cargo run --release --manifest-path tests/Cargo.toml
	RUSTC_WRAPPER= STEPS=20000 SEED=7 cargo run --release --manifest-path tests/Cargo.toml

reproduce:
	./scripts/reproduce.sh

reproduce-long:
	./scripts/reproduce.sh --long

deploy: all
	@echo "solana program deploy $(SO) --program-id keys/yield_farm-keypair.json --url devnet"

clean:
	rm -rf build

distclean: clean
	cargo clean --manifest-path tests/Cargo.toml
