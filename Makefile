IMAGE_NAME := dolphin-35
HOST_UID := $(shell id -u)
HOST_GID := $(shell id -g)
OUT_DIR := $(CURDIR)/out
SRC_DIR := $(CURDIR)/src-dolphin
VERSION := 3.5
ARCH := x86_64

.PHONY: all prepare build debug dirs clean appimage

all: build

prepare:
	docker build -t $(IMAGE_NAME) .

dirs:
	@mkdir -p "$(OUT_DIR)" "$(SRC_DIR)"

build: prepare dirs
	docker run --rm \
		-e HOST_UID="$(HOST_UID)" \
		-e HOST_GID="$(HOST_GID)" \
		-e JOBS="$(shell nproc)" \
		-v "$(OUT_DIR):/out" \
		-v "$(SRC_DIR):/src/dolphin" \
		$(IMAGE_NAME)

# keeps symbols, for debugging crashes
debug: prepare dirs
	docker run --rm \
		-e BUILD_TYPE=Debug \
		-e HOST_UID="$(HOST_UID)" \
		-e HOST_GID="$(HOST_GID)" \
		-e JOBS="$(shell nproc)" \
		-v "$(OUT_DIR):/out" \
		-v "$(SRC_DIR):/src/dolphin" \
		$(IMAGE_NAME)

# run on the host after `make`; needs appimagetool in PATH
appimage:
	ARCH=$(ARCH) appimagetool out/Dolphin.AppDir Dolphin-$(VERSION)-$(ARCH).AppImage

clean:
	rm -rf "$(OUT_DIR)"
