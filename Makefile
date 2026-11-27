SHELL := /bin/bash
.PHONY: tools deps test lint fmt smoke dev

# Go 1.25.9 or newer, for building the Gno toolchain. Override if it is not on
# PATH: make GO=/path/to/go tools
GO ?= go

# Address namespace the realm is published under.
NS := g1zjumaghw5cgzhyj46eygvd452p6the6n56dppx
REALM := gno.land/r/$(NS)/admitone/v1
REGISTRY := gno.land/r/$(NS)/lamplighter/registry/v2

# Build gno, gnokey and gnodev at the version the Onyx testnet runs, into
# .tools/, and fetch the Lamplighter registry the realm uses.
tools:
	GO="$(GO)" ./scripts/tools.sh
	./scripts/deps.sh

deps:
	./scripts/deps.sh

test:
	source env.sh && cd gno.land && gno test ./r/$(NS)/admitone/...

lint:
	source env.sh && cd gno.land && gno lint ./r/$(NS)/admitone/...

fmt:
	source env.sh && cd gno.land && gno fmt -w ./r/$(NS)/admitone/...

# End-to-end run with real transactions on a throwaway local chain: a paid
# event with a resale and no-shows settled by a Lamplighter job, a cancelled
# event, and a free one. Takes about three minutes.
smoke:
	./scripts/smoke.sh

# Local chain with gnoweb at http://127.0.0.1:8899. The ports stay clear of a
# real node listening on 26657.
dev:
	source env.sh && gnodev local -C gno.land \
		-node-rpc-listener 127.0.0.1:36657 -web-listener 127.0.0.1:8899 \
		-empty-blocks=true -add-account $(NS)=10000000000ugnot -deploy-key $(NS) \
		-paths $(REGISTRY),$(REALM)
