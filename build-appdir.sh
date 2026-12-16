#!/bin/bash
# Runs INSIDE the Wheezy amd64 container. Produces /out/Dolphin.AppDir

set -euo pipefail

SRC=${SRC:-/src/dolphin}
APPDIR=${APPDIR:-/out/Dolphin.AppDir}
JOBS=${JOBS:-2}
BUILD_TYPE="${BUILD_TYPE:-Release}"
DOLPHIN_REF="${DOLPHIN_REF:-tags/3.5}"

# Dolphin's CMake already adds -fomit-frame-pointer for Release. the JIT does not need ebp/rbp).
export CFLAGS="-O2 -w ${EXTRA_FLAGS:-}"
export CXXFLAGS="-O2 -w ${EXTRA_FLAGS:-}"

## fetch ##

if [ ! -d "$SRC" ] || [ -z "$(ls -A "$SRC" 2>/dev/null)" ]; then
	mkdir -p "$SRC"
	URL="https://codeload.github.com/dolphin-emu/dolphin/tar.gz/refs/$DOLPHIN_REF"
	echo ">> downloading $URL"
	# wheezy's CA bundle is too old for github. skip verification for this download only
	wget --no-check-certificate -O /tmp/dolphin.tar.gz "$URL"
	tar -xzf /tmp/dolphin.tar.gz -C "$SRC" --strip-components=1
else
	echo ">> using pre-existing source in $SRC"
fi
cd "$SRC"

## source patches ##

## Relocatable Sys/ and shared User/ data ##


#	On Linux, 3.5 compiles DATA_DIR (an absolute install path) into the binary.
#	An AppImage is mounted at a random path, so:
#	implement GetExeDirectory() via /proc/self/exe and resolve data relative to it
#	(<exe dir>/../share/dolphin-emu/{sys,user}, which is where `make install` puts them).

F=Source/Core/Common/Src/FileUtil.cpp
if ! grep -q 'DOLPHIN_APPIMAGE' "$F"; then
	perl -0pi -e '
		s{(#include "StringUtil.h"\n)}{$1\n// DOLPHIN_APPIMAGE\n#if !defined(_WIN32) && !defined(__APPLE__)\n#include <unistd.h>\n#endif\n} or die "FileUtil include anchor";
		s{(std::string GetSysDirectory\(\)\n\{)}{#if !defined(_WIN32) && !defined(__APPLE__)\nstd::string &GetExeDirectory()\n{\n\tstatic std::string DolphinPath;\n\tif (DolphinPath.empty())\n\t{\n\t\tchar buf[4096];\n\t\tssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);\n\t\tif (n > 0)\n\t\t{\n\t\t\tbuf[n] = 0;\n\t\t\tDolphinPath = buf;\n\t\t\tDolphinPath = DolphinPath.substr(0, DolphinPath.find_last_of(\x27/\x27));\n\t\t}\n\t}\n\treturn DolphinPath;\n}\n#endif\n\n$1} or die "GetSysDirectory anchor";
		s{\tsysDir = SYSDATA_DIR;}{\tsysDir = GetExeDirectory() + "/../share/dolphin-emu/sys";} or die "sysDir anchor";
	' "$F"
fi

# FileUtil.h only declares GetExeDirectory() on Windows.
F=Source/Core/Common/Src/FileUtil.h
if ! grep -q 'defined(_WIN32) || !defined(__APPLE__)' "$F"; then
	perl -0pi -e 's{#ifdef _WIN32\nstd::string &GetExeDirectory\(\);\n#endif}{#if defined(_WIN32) || !defined(__APPLE__)\nstd::string &GetExeDirectory();\n#endif} or die "FileUtil.h anchor";' "$F"
fi
F=Source/Core/DolphinWX/Src/Main.cpp
if ! grep -q 'share/dolphin-emu/user' "$F"; then
	perl -0pi -e '
		my $n = s{std::string\(SHARED_USER_DIR\s+(\w+)\s+DIR_SEP\)}{(File::GetExeDirectory() + "/../share/dolphin-emu/user/" + std::string($1 DIR_SEP))}g;
		die "Main.cpp: expected 5 SHARED_USER_DIR uses, patched $n" unless $n == 5;
	' "$F"
fi
echo ">> data-dir patches:"; grep -n 'GetExeDirectory' Source/Core/Common/Src/FileUtil.h; grep -n 'share/dolphin-emu' Source/Core/Common/Src/FileUtil.cpp Source/Core/DolphinWX/Src/Main.cpp | cut -c1-150

[ "${PATCH_ONLY:-0}" = 1 ] && { echo ">> PATCH_ONLY set, stopping"; exit 0; }

## configure ##

mkdir -p "build-$BUILD_TYPE" && cd "build-$BUILD_TYPE"
# - No libwx dev package is installed, so CMake uses Externals/wxWidgets3 (2.9.4, static).
# - ENCODE_FRAMEDUMPS=OFF: avoids the libav dependency.
cmake .. \
	-DCMAKE_BUILD_TYPE="$BUILD_TYPE" \
	-DCMAKE_INSTALL_PREFIX=/usr \
	-DENCODE_FRAMEDUMPS=OFF \
	-DDOLPHIN_WC_REVISION="$DOLPHIN_REF" \
	-DDOLPHIN_WC_DESCRIBE="${DOLPHIN_REF#tags/}" \
	-DDOLPHIN_WC_BRANCH=stable \
	-DDOLPHIN_IS_STABLE=1 \
	-Wno-dev \
	-DCMAKE_CXX_FLAGS="$CXXFLAGS" -DCMAKE_C_FLAGS="$CFLAGS" 2>&1 | tee cmake.log
if ! grep -q 'Using static wxWidgets from Externals' cmake.log; then
	echo "!! expected CMake to use the bundled wxWidgets 2.9.4; it picked something else:"; grep -i wxwidgets cmake.log
	exit 3
fi
make -j"$JOBS"

## install into the AppDir ##

rm -rf "$APPDIR"
make install DESTDIR="$APPDIR"
BIN="$APPDIR/usr/bin/dolphin-emu"
[ -x "$BIN" ] || { echo "!! $BIN missing after make install"; find "$APPDIR" -maxdepth 3 | sort; exit 2; }
for d in sys user; do
	[ -d "$APPDIR/usr/share/dolphin-emu/$d" ] || { echo "!! share/dolphin-emu/$d missing"; exit 2; }
done
echo ">> main binary: $BIN"
mkdir -p "$APPDIR/usr/lib-deps"

## bundle shared libs ##

# Everything the binary needs, libGLEW 1.7 and libCg are NOT on new systems, so they are bundled.

EXCLUDE='^(libc|libm|libdl|libpthread|librt|libutil|libresolv|libnsl|ld-linux-x86-64|libGL|libGLX|libGLU|libEGL|libGLESv2|libdrm|libX11|libxcb|libXau|libXdmcp|libXext|libXxf86vm|libX11-xcb|libgcc_s|libstdc\+\+|libgbm|libwayland|libnvidia|libasound|libudev|libattr|libacl|libglapi|libxcb-[a-z0-9-]+|linux-vdso)[.-]'

for f in "$BIN"; do
	ldd "$f" 2>/dev/null | awk '/=> \//{print $3}' || true
done | sort -u | while read -r lib; do
	base=$(basename "$lib")
	if echo "$base" | grep -Eq "$EXCLUDE"; then continue; fi
	cp -nL "$lib" "$APPDIR/usr/lib-deps/"
done
if ldd "$BIN" | grep -q 'not found'; then echo "!! unresolved libs:"; ldd "$BIN" | grep 'not found'; exit 2; fi

# PulseAudio: libpulse dlopens libpulsecommon-*.so, which ldd does not list
PC=$(find /usr/lib -name 'libpulsecommon-*.so' | head -n1 || true)
[ -n "$PC" ] && cp -nL "$PC" "$APPDIR/usr/lib-deps/" || echo "warn: libpulsecommon not found"

# Cg runtime (the OpenGL backend compiles its shaders with it; may be dlopen'ed by name)
for l in libCg.so libCgGL.so; do
	p=$(find /usr/lib /usr/lib64 -name "$l*" 2>/dev/null | head -n1 || true)
	[ -n "$p" ] && cp -nL "$p" "$APPDIR/usr/lib-deps/" || echo "warn: $l not found"
done

# fontconfig: private minimal config (old fontconfig can't parse modern ones)
mkdir -p "$APPDIR/usr/etc/fonts"
cat > "$APPDIR/usr/etc/fonts/fonts.conf" <<'FONTS'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
	<dir>/usr/share/fonts</dir>
	<dir>/usr/local/share/fonts</dir>
	<dir>~/.fonts</dir>
	<dir>~/.local/share/fonts</dir>
	<cachedir>~/.cache/dolphin-appimage-fontconfig</cachedir>
	<alias><family>sans-serif</family><prefer><family>DejaVu Sans</family><family>Noto Sans</family><family>Liberation Sans</family></prefer></alias>
	<alias><family>monospace</family><prefer><family>DejaVu Sans Mono</family><family>Liberation Mono</family></prefer></alias>
</fontconfig>
FONTS

# GTK2: bundled engines (the bundled GTK2 cannot load the host's)
ENG=$(find /usr/lib -type d -path '*gtk-2.0/2.10.0/engines' | head -n1 || true)
mkdir -p "$APPDIR/usr/lib/gtk-2.0/2.10.0" "$APPDIR/usr/lib/gio-empty"
[ -n "$ENG" ] && cp -a "$ENG" "$APPDIR/usr/lib/gtk-2.0/2.10.0/" || { echo "!! gtk2 engines not found (install gtk2-engines)"; exit 2; }
[ -f "$APPDIR/usr/lib/gtk-2.0/2.10.0/engines/libclearlooks.so" ] || { echo "!! libclearlooks.so missing from the bundled engines"; ls "$APPDIR/usr/lib/gtk-2.0/2.10.0/engines"; exit 2; }

# the engine itself links GTK/cairo: bundle whatever it needs
for e in "$APPDIR"/usr/lib/gtk-2.0/2.10.0/engines/*.so; do
	ldd "$e" 2>/dev/null | awk '/=> \//{print $3}'
done | sort -u | while read -r lib; do
	base=$(basename "$lib")
	if echo "$base" | grep -Eq "$EXCLUDE"; then continue; fi
	cp -nL "$lib" "$APPDIR/usr/lib-deps/"
done

# small dark theme
mkdir -p "$APPDIR/usr/share/themes/Dolphin-Dark/gtk-2.0"
cat > "$APPDIR/usr/share/themes/Dolphin-Dark/gtk-2.0/gtkrc" <<'THEME'
style "dark"
{
	bg[NORMAL]      = "#2a2a2a"
	bg[PRELIGHT]    = "#3a3a3a"
	bg[ACTIVE]      = "#222222"
	bg[SELECTED]    = "#666666"
	bg[INSENSITIVE] = "#2a2a2a"

	fg[NORMAL]      = "#e0e0e0"
	fg[PRELIGHT]    = "#eeeeee"
	fg[ACTIVE]      = "#e0e0e0"
	fg[SELECTED]    = "#eeeeee"
	fg[INSENSITIVE] = "#808080"

	base[NORMAL]      = "#1a1a1a"
	base[PRELIGHT]    = "#1a1a1a"
	base[ACTIVE]      = "#666666"
	base[SELECTED]    = "#666666"
	base[INSENSITIVE] = "#262626"

	text[NORMAL]      = "#e0e0e0"
	text[PRELIGHT]    = "#eeeeee"
	text[ACTIVE]      = "#eeeeee"
	text[SELECTED]    = "#eeeeee"
	text[INSENSITIVE] = "#808080"

	engine "clearlooks" { }
}
style "tooltip" = "dark" { bg[NORMAL] = "#3a3a3a" fg[NORMAL] = "#e0e0e0" }

class "GtkWidget" style "dark"
widget "gtk-tooltip*" style "tooltip"
THEME

# Pango 1.30 loads its shaping modules dynamically
PMOD=$(find /usr/lib -type d -path '*pango/1.6.0/modules' | head -n1 || true)
if [ -n "$PMOD" ]; then
	mkdir -p "$APPDIR/usr/lib/pango/1.6.0"
	cp -a "$PMOD" "$APPDIR/usr/lib/pango/1.6.0/"
	for m in "$APPDIR"/usr/lib/pango/1.6.0/modules/*.so; do
		ldd "$m" 2>/dev/null | awk '/=> \//{print $3}'
	done | sort -u | while read -r lib; do
		base=$(basename "$lib")
		if echo "$base" | grep -Eq "$EXCLUDE"; then continue; fi
		cp -nL "$lib" "$APPDIR/usr/lib-deps/"
	done

	# module list with a placeholder path (AppRun rewrites it at launch)
	PQ=$(command -v pango-querymodules || find /usr/bin /usr/lib -name 'pango-querymodules*' -type f | head -n1)
	"$PQ" "$PMOD"/*.so | sed "s#$PMOD#@PANGO_MODS@#g" > "$APPDIR/usr/lib/pango/pango.modules.in"
	echo ">> pango modules:"; grep -c '@PANGO_MODS@' "$APPDIR/usr/lib/pango/pango.modules.in" || true
else
	echo "warn: pango modules dir not found"
fi

## AppImage metadata ##

install -m755 /opt/AppRun "$APPDIR/AppRun"
cat > "$APPDIR/dolphin-emu.desktop" <<'DESK'
[Desktop Entry]
Type=Application
Name=Dolphin 3.5 (OpenGL 2.1)
Exec=AppRun
Icon=dolphin-emu
Categories=Game;Emulator;
DESK

ICON_SRC="$SRC/Source/Core/DolphinWX/resources/Dolphin.xpm"
if command -v convert >/dev/null && [ -f "$ICON_SRC" ] && convert "$ICON_SRC" -background none -resize 128x128 "$APPDIR/dolphin-emu.png"; then
	:
else
	echo "warn: could not make a PNG icon, using a 1x1 placeholder"
	printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\0\x01\0\0\0\x01\x08\x06\0\0\0\x1f\x15\xc4\x89\0\0\0\rIDATx\x9cc\xf8\xff\xff?\0\x05\xfe\x02\xfe\xa7\x9a\xa0\xa0\0\0\0\0IEND\xaeB`\x82' > "$APPDIR/dolphin-emu.png"
fi

echo ">> Bundled libs:"; ls "$APPDIR/usr/lib-deps" | wc -l
if [ -n "${HOST_UID:-}" ]; then
	chown -R "$HOST_UID:${HOST_GID:-$HOST_UID}" "$APPDIR"
fi

echo ">> AppDir ready at $APPDIR"
