# Dolphin 3.5 for OpenGL 2.1 Hardware

Build scripts and compatibility patches to compile **Dolphin 3.5** (64-bit x86) inside a Debian Wheezy (`amd64`) container and bundle it into a portable `AppDir` for modern Linux systems with older OpenGL 2.1 GPUs.

Tested on hardware such as **Intel Core 2 Duo P8600 + GMA 4500**, software is **Arch Linux x86_64** with latest kernel, glibc, wayland/xwayland, etc.

<p align="center">
<img src="re4.webp" alt="Resident Evil 4 for Gamecube" width="48%" />
</p>

## Why This Exists

Dolphin 3.5 (Dec 2012) is the last release whose OpenGL backend only needs plain OpenGL 2.x (with Cg/ARB shaders). Newer Dolphin drops that:

- From September 2013, it needs extensions such as uniform buffers and sampler objects, which real GL 2.1 drivers (like GMA 4500) do not expose.
- Since November 2014 (4.0-4282) there is an explicit OpenGL 3.0 check, so later releases, refuse to start on GL 2.1.

3.5 is also 2012 code: it expects wxWidgets 2.9.x and the toolchain of its time, which are awkward to piece together on current distros. This project provides a reproducible build environment (Wheezy's GCC 4.7 and CMake 2.8) and a few targeted source patches, without bundling Dolphin's own source code.

This is obviously mostly aiming to play very light 3D GameCube games (Wii is heavier and I haven't had luck booting Wii games) because most GL2 class hardware would have a very poor 3D performance.

## Downloads

Pre-built AppImages are available on [Releases page](https://github.com/ItsZariep/dolphin-oldgl2-linux-appimage/releases), you can use `--appimage-extract` for a tarball-like set

## Requirements

### Build host
- `docker` (with `buildx`)

### Runtime dependencies (Arch Linux)

The AppImage is 64-bit and bundles the old GTK2/pango/cairo stack, GLEW 1.7 and the Cg runtime. glibc, libstdc++, Mesa/GL, X11 and ALSA come from the host:

```sh
sudo pacman -S --needed mesa libx11 libxext libxxf86vm libxcb libdrm alsa-lib libpulse ttf-dejavu
```

> `ttf-dejavu` matters: the bundled fontconfig prefers DejaVu Sans, then Noto Sans, then Liberation Sans.

## Build

Builds are assisted by a Makefile. The Dolphin 3.5 source is downloaded into `./src-dolphin` on the first run and reused afterwards.

### Release

```sh
make
```

### Debug build

Includes debug symbols (`-ggdb`):

```sh
make debug
```

The resulting bundle is written to `./out/Dolphin.AppDir`. Run it with:

```sh
./out/Dolphin.AppDir/AppRun
```

### Package (AppImage)

Needs `appimagetool` on the host:

```sh
make appimage
```

This writes `Dolphin-3.5-x86_64.AppImage`.

## Disclaimer

This repository contains only build scripts, runtime wrappers, and source patches. It does not distribute Dolphin source code, binaries, or GameCube/Wii files.

## PCSX2

Most of this was easier because of my previous similar work with [PCSX2 0.8.0](https://github.com/ItsZariep/pcsx2-oldgl2-linux-appimage)