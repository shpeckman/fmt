PREFIX ?= $(HOME)/.local
BINARY = fmt
BIN_DIR = $(PREFIX)/bin
FLAGS = --release --no-debug

.PHONY: build install uninstall

build:
	shards build $(FLAGS)

install: build
	install -D -m 755 bin/$(BINARY) $(BIN_DIR)/$(BINARY)

uninstall:
	rm -f $(BIN_DIR)/$(BINARY)
