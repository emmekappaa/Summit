# Summit -- a Garmin watch face.
#
#   make check      everything that can run without a simulator
#   make test       unit tests, in the simulator
#   make sim        build and run on a device
#
# DEVICE= picks the target; the default is a mid-range one that builds the
# (:detail) art. Use DEVICE=fenix5 to exercise the (:lite) path instead.

DEVICE ?= fenix7
# The SDK path has a space in it, which make's wildcard cannot cope with.
SDK ?= $(shell ls -d "$(HOME)/Library/Application Support/Garmin/ConnectIQ/Sdks"/connectiq-sdk-* 2>/dev/null | sort | tail -1)
KEY ?= $(HOME)/.garmin-keys/developer_key.der
BIN ?= bin

MONKEYC = "$(SDK)/bin/monkeyc"
MONKEYDO = "$(SDK)/bin/monkeydo"

.PHONY: all check test simulator build sim preview baselines lint sweep key doctor clean

all: check

# Everything answerable without a simulator: the Python mirrors still match
# source/, the rendering has not moved, and the always-on path is still inside
# Garmin's burn-in limits. Run this and `make test` before pushing -- there is
# no CI to catch what they would.
check:
	cd tools && python3 check_sync.py
	python3 tools/snapshot.py
	python3 tools/aod_check.py

# Unit tests need the simulator, which is a single GUI process: do not run two
# of these at once, they collide and report each other's results.
#
# When it is not already running, monkeydo fails with "Unable to connect to
# simulator", which reads like a broken test rather than a missing window, so
# it is started here instead.
test: simulator
	@mkdir -p $(BIN)
	$(MONKEYC) -o $(BIN)/$(DEVICE)-test.prg -f monkey.jungle -y $(KEY) -d $(DEVICE) -t
	@# monkeydo exits 1 even when every test passes, so the verdict is read out
	@# of its output instead of its status. Do not "fix" this by trusting $$?.
	@$(MONKEYDO) $(BIN)/$(DEVICE)-test.prg $(DEVICE) -t 2>&1 | tee $(BIN)/test.log || true
	@grep -q '^PASSED' $(BIN)/test.log \
		|| { echo "unit tests did not pass -- see $(BIN)/test.log"; exit 1; }

simulator:
	@pgrep -f "MacOS/simulator" >/dev/null \
		|| { echo "starting the simulator"; open -a "$(SDK)/bin/ConnectIQ.app"; sleep 12; }

build:
	$(MONKEYC) -o $(BIN)/$(DEVICE).prg -f monkey.jungle -y $(KEY) -d $(DEVICE)

sim: simulator build
	$(MONKEYDO) $(BIN)/$(DEVICE).prg $(DEVICE)

# Strict type checking: hundreds of findings, nearly all of them missing
# annotations on code that runs clean. A job worth doing, not a gate -- and
# the reason there is no CI, since the usual container compiles at this level.
# It needs a real output path; -o /dev/null fails on the launcher icon cache.
lint:
	@mkdir -p $(BIN)
	$(MONKEYC) -o $(BIN)/lint.prg -f monkey.jungle -y $(KEY) -d $(DEVICE) -l 3

# Every sheet docs/ uses. Copy the ones you want out of preview/ afterwards.
preview:
	python3 tools/preview.py
	python3 tools/preview.py --poses
	python3 tools/preview.py --weather
	python3 tools/preview.py --settings
	python3 tools/preview.py --weather --lite --out preview/lite

# Accept the current rendering as correct. Look at the diff before committing.
baselines:
	python3 tools/snapshot.py --update

# Every supported device, sequentially: parallel monkeyc processes fail
# spuriously on about one device in eight.
sweep:
	@mkdir -p $(BIN)
	@fail=0; for d in $$(grep -o 'iq:product id="[^"]*"' manifest.xml | cut -d'"' -f2); do \
		if $(MONKEYC) -o $(BIN)/$$d.prg -f monkey.jungle -y $(KEY) -d $$d >/dev/null 2>&1; \
		then echo "OK   $$d"; else echo "FAIL $$d"; fail=1; fi; \
	done; exit $$fail

key:
	@mkdir -p $(dir $(KEY))
	openssl genrsa -out /tmp/summit-key.pem 4096
	openssl pkcs8 -topk8 -inform PEM -outform DER -in /tmp/summit-key.pem -out $(KEY) -nocrypt
	@rm -f /tmp/summit-key.pem
	@echo "wrote $(KEY) -- back it up, a lost key cannot be replaced"

doctor:
	@echo "SDK:    $(SDK)"
	@test -x "$(SDK)/bin/monkeyc" && echo "        monkeyc ok" || echo "        MISSING monkeyc"
	@test -f "$(KEY)" && echo "key:    $(KEY)" || echo "key:    MISSING -- run make key"
	@python3 -c "import PIL; print('pillow: ok')" 2>/dev/null || echo "pillow: MISSING -- pip install pillow"

clean:
	rm -rf $(BIN) preview
	find . -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null || true
