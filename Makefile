.PHONY: build check

build:
	blood pkg fetch
	bash scripts/build

check:
	bash scripts/check
