PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin
LIBEXECDIR ?= $(PREFIX)/libexec

.PHONY: build install uninstall clean

build: build/keepawake-watch

build/keepawake-watch: src/keepawake-watch.swift
	@mkdir -p build
	swiftc -O $< -framework CoreWLAN -framework IOKit -o $@

install: build
	install -d "$(BINDIR)" "$(LIBEXECDIR)"
	install -m 755 bin/keepawake "$(BINDIR)/keepawake"
	install -m 755 bin/keepawake-worker "$(BINDIR)/keepawake-worker"
	install -m 755 build/keepawake-watch "$(LIBEXECDIR)/keepawake-watch"

uninstall:
	rm -f "$(BINDIR)/keepawake" "$(BINDIR)/keepawake-worker" "$(LIBEXECDIR)/keepawake-watch"

clean:
	rm -rf build
