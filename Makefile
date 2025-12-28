PREFIX ?= $(HOME)/bin
BIN ?= xcb
ZSH_COMPLETIONS ?= $(HOME)/.zsh/completions
BASH_COMPLETIONS ?= $(HOME)/.bash_completion.d

.PHONY: build install install-completions

build:
	swift build -c release

install: build
	mkdir -p "$(PREFIX)"
	cp .build/release/$(BIN) "$(PREFIX)/$(BIN)"
	@echo "Installed $(BIN) to $(PREFIX)/$(BIN)"

install-completions:
	mkdir -p "$(ZSH_COMPLETIONS)"
	cp completions/zsh/_xcb "$(ZSH_COMPLETIONS)/_xcb"
	mkdir -p "$(BASH_COMPLETIONS)"
	cp completions/bash/xcb "$(BASH_COMPLETIONS)/xcb"
	@echo "Installed zsh completion to $(ZSH_COMPLETIONS)/_xcb"
	@echo "Installed bash completion to $(BASH_COMPLETIONS)/xcb"
