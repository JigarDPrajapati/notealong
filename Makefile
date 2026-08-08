APP_NAME := NoteAlong
APP := build/$(APP_NAME).app
PREFIX ?= /Applications

.PHONY: all build install uninstall run clean setup

all: build

build:
	./build.sh release

install: build
	rm -rf "$(PREFIX)/$(APP_NAME).app"
	cp -R "$(APP)" "$(PREFIX)/$(APP_NAME).app"
	@echo "==> Installed NoteAlong to $(PREFIX)"

uninstall:
	rm -rf "$(PREFIX)/$(APP_NAME).app"
	@echo "==> Removed NoteAlong from $(PREFIX)"

run: build
	open "$(APP)"

setup:
	@echo "==> Setting up transcription engine (one-time)"
	./Scripts/setup_venv.sh

clean:
	rm -rf build .build
