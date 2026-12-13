.PHONY: install backend frontend build install-service uninstall-service start stop restart status logs

SERVICE := yt-summarizer
CONFIG_HOME := $(or $(XDG_CONFIG_HOME),$(HOME)/.config)
DATA_HOME := $(or $(XDG_DATA_HOME),$(HOME)/.local/share)
UNIT_DIR := $(CONFIG_HOME)/systemd/user
# 0.0.0.0 makes the app reachable from the LAN; HOST=127.0.0.1 keeps it on this machine.
HOST ?= 0.0.0.0
PORT ?= 8642
PYTHON ?= $(shell python3 -c 'import os, sys; print(os.path.realpath(sys.executable))' 2>/dev/null)

install:
	$(if $(PYTHON),,$(error python3 not found: put it on PATH, or pass PYTHON=/path/to/python3))
	$(PYTHON) -m venv --clear .venv
	.venv/bin/pip install -r backend/requirements.txt
	cd frontend && pnpm install

# --- Development (auto-reload, tied to the terminal) --------------------------
backend:
	cd backend && ../.venv/bin/uvicorn app.main:app --reload --port $(PORT)

frontend:
	cd frontend && BACKEND_PORT=$(PORT) pnpm run dev

# --- Always-on (systemd user service, Linux) -----------------------------------
build:
	cd frontend && pnpm run build

install-service: install build
	mkdir -p $(UNIT_DIR)
	sed -e 's|@CHECKOUT@|$(CURDIR)|g' -e 's|@HOST@|$(HOST)|g' -e 's|@PORT@|$(PORT)|g' \
		-e 's|@CONFIG_HOME@|$(CONFIG_HOME)|g' -e 's|@DATA_HOME@|$(DATA_HOME)|g' \
		deploy/$(SERVICE).service > $(UNIT_DIR)/$(SERVICE).service
	systemctl --user daemon-reload
	systemctl --user enable $(SERVICE)
	systemctl --user restart $(SERVICE)
	loginctl enable-linger

uninstall-service:
	systemctl --user disable --now $(SERVICE)
	rm -f $(UNIT_DIR)/$(SERVICE).service
	systemctl --user daemon-reload

start stop restart:
	systemctl --user $@ $(SERVICE)

status:
	-systemctl --user status $(SERVICE)

logs:
	journalctl --user -u $(SERVICE) -f
