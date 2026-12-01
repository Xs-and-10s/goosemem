GOOSE ?= goose
BEND ?= bend
PYTHON ?= python3
GOOSE_HOME ?= $(CURDIR)/.cache/goose
POOL_BINARY := tests/pool_contract
ARENA_BINARY := tests/arena_contract
SCRATCH_BINARY := tests/scratch_contract
FIXED_BINARY := tests/fixed_contract
LAYOUT_BINARY := tests/layout_contract
LAYOUT_AUDIT_BINARY := tests/layout_fixed_audit
POOL_BENCH_BINARY := tests/pool_bench
ARENA_BENCH_BINARY := tests/arena_bench
SCRATCH_BENCH_BINARY := tests/scratch_bench
FIXED_BENCH_BINARY := tests/fixed_bench
LAYOUT_BENCH_BINARY := tests/layout_bench

.PHONY: verify proof check build test example audit bench clean

verify: proof check build test example

proof:
	cd bend && BEND_NO_TELEMETRY=1 $(BEND) PROOF.bend --check-only
	cd bend && BEND_NO_TELEMETRY=1 $(BEND) ARENA_PROOF.bend --check-only
	cd bend && BEND_NO_TELEMETRY=1 $(BEND) SCRATCH_PROOF.bend --check-only
	cd bend && BEND_NO_TELEMETRY=1 $(BEND) FIXED_PROOF.bend --check-only
	cd bend && BEND_NO_TELEMETRY=1 $(BEND) LAYOUT_PROOF.bend --check-only

check:
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/pool_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/arena_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/scratch_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/scratch_borrow.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/fixed_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/fixed_borrow.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/layout_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/layout_fixed_audit.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/pool_bench.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/arena_bench.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/scratch_bench.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/fixed_bench.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check tests/layout_bench.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) check examples/basic.goose --offline

build:
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(POOL_BINARY) tests/pool_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(ARENA_BINARY) tests/arena_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(SCRATCH_BINARY) tests/scratch_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(FIXED_BINARY) tests/fixed_contract.goose --offline
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(LAYOUT_BINARY) tests/layout_contract.goose --offline

test:
	$(PYTHON) tests/test_goosemem.py --binary $(POOL_BINARY)
	$(PYTHON) tests/test_arena.py --binary $(ARENA_BINARY)
	$(PYTHON) tests/test_scratch.py --binary $(SCRATCH_BINARY) --goose $(GOOSE) --goose-home $(GOOSE_HOME)
	$(PYTHON) tests/test_fixed.py --binary $(FIXED_BINARY) --goose $(GOOSE) --goose-home $(GOOSE_HOME)
	$(PYTHON) tests/test_layout.py --binary $(LAYOUT_BINARY) --goose $(GOOSE) --goose-home $(GOOSE_HOME)

example:
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) run examples/basic.goose --offline

audit:
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(POOL_BINARY) tests/pool_contract.goose --offline --stats --stacks --bce-lines
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(ARENA_BINARY) tests/arena_contract.goose --offline --stats --stacks --bce-lines
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(SCRATCH_BINARY) tests/scratch_contract.goose --offline --stats --stacks --bce-lines
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(FIXED_BINARY) tests/fixed_contract.goose --offline --stats --stacks --bce-lines
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(LAYOUT_BINARY) tests/layout_contract.goose --offline --stats --stacks --bce-lines
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(LAYOUT_AUDIT_BINARY) tests/layout_fixed_audit.goose --offline --stats --stacks --bce-lines

bench:
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(POOL_BENCH_BINARY) tests/pool_bench.goose --offline
	$(PYTHON) tests/benchmark.py --binary $(POOL_BENCH_BINARY)
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(ARENA_BENCH_BINARY) tests/arena_bench.goose --offline
	$(PYTHON) tests/arena_benchmark.py --binary $(ARENA_BENCH_BINARY)
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(SCRATCH_BENCH_BINARY) tests/scratch_bench.goose --offline
	$(PYTHON) tests/scratch_benchmark.py --binary $(SCRATCH_BENCH_BINARY)
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(FIXED_BENCH_BINARY) tests/fixed_bench.goose --offline
	$(PYTHON) tests/fixed_benchmark.py --binary $(FIXED_BENCH_BINARY)
	GOOSE_HOME=$(GOOSE_HOME) $(GOOSE) build -o $(LAYOUT_BENCH_BINARY) tests/layout_bench.goose --offline
	$(PYTHON) tests/layout_benchmark.py --binary $(LAYOUT_BENCH_BINARY)

clean:
	rm -f $(POOL_BINARY) $(ARENA_BINARY) $(SCRATCH_BINARY) $(FIXED_BINARY) $(LAYOUT_BINARY) $(LAYOUT_AUDIT_BINARY) $(POOL_BENCH_BINARY) $(ARENA_BENCH_BINARY) $(SCRATCH_BENCH_BINARY) $(FIXED_BENCH_BINARY) $(LAYOUT_BENCH_BINARY)
