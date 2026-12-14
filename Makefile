SHELL := /bin/bash

UUID = layout-switcher@tsv-tech
BUNDLE = $(UUID).shell-extension.zip

SCHEMA_DIR = schemas
SCHEMA_XML = $(SCHEMA_DIR)/org.gnome.shell.extensions.layout-switcher.gschema.xml

# Только модули самого расширения (без install.sh)
EXTRA_SOURCES = layoutSwitcherService.js

.PHONY: all schemas pack check install enable disable uninstall nested clean

all: pack

schemas:
	@if [ -d "$(SCHEMA_DIR)" ] && compgen -G "$(SCHEMA_DIR)/*.gschema.xml" > /dev/null; then \
		glib-compile-schemas "$(SCHEMA_DIR)"; \
		echo "Схема скомпилирована: $(SCHEMA_DIR)/gschemas.compiled"; \
	else \
		echo "Схемы GSettings не найдены, пропускаем компиляцию."; \
	fi

pack: schemas
	@SCHEMA_ARG=""; \
	if [ -f "$(SCHEMA_XML)" ]; then \
		SCHEMA_ARG="--schema=$(SCHEMA_XML)"; \
	elif [ -d "$(SCHEMA_DIR)" ] && compgen -G "$(SCHEMA_DIR)/*.gschema.xml" > /dev/null; then \
		FIRST_SCHEMA=$$(echo $(SCHEMA_DIR)/*.gschema.xml | awk '{print $$1}'); \
		SCHEMA_ARG="--schema=$$FIRST_SCHEMA"; \
	fi; \
	EXTRA_ARGS=""; \
	for item in $(EXTRA_SOURCES); do \
		if [ -e "$$item" ]; then \
			EXTRA_ARGS="$$EXTRA_ARGS --extra-source=$$item"; \
		fi; \
	done; \
	gnome-extensions pack \
		--force \
		$$SCHEMA_ARG \
		$$EXTRA_ARGS \
		.
	@echo "Архив готов: $(BUNDLE)"

check: pack
	@echo "--- Содержимое $(BUNDLE) ---"
	@unzip -l $(BUNDLE)

install: pack
	gnome-extensions install --force $(BUNDLE)
	@echo "Установлено в ~/.local/share/gnome-shell/extensions/$(UUID)"

nested: install
	dbus-run-session -- gnome-shell --nested --wayland

enable:
	gnome-extensions enable $(UUID)

disable:
	gnome-extensions disable $(UUID)

uninstall:
	gnome-extensions uninstall $(UUID)

clean:
	rm -f $(BUNDLE)
	rm -f $(SCHEMA_DIR)/gschemas.compiled