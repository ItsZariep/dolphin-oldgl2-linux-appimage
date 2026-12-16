# Build workarounds

This document lists the **build-time workarounds and source modifications** applied by the build script to get Dolphin 3.5 compiling and running with the Wheezy x86_64 toolchain (GCC 4.7).

`build-appdir.sh` applies these changes to the 3.5 source before compiling, and checks that each one applied:

| Patch | Why |
| --- | --- |
| `FileUtil.cpp`: implement `GetExeDirectory()` through `/proc/self/exe` and load `sys/` from `<exe dir>/../share/dolphin-emu/sys` | On Linux, 3.5 compiles an absolute data path into the binary, which cannot work from an AppImage mounted at a random path |
| `FileUtil.h`: declare `GetExeDirectory()` on Linux too | It is only declared on Windows in 3.5 |
| `Main.cpp`: copy the default `user/` files from `<exe dir>/../share/dolphin-emu/user` | Same reason as above |

Build choices, not patches:

- No wx development package is installed (Wheezy only has 2.8, Dolphin wants 2.9.3 or newer), so CMake builds the bundled **wxWidgets 2.9.4** statically. The script aborts if CMake picks anything else.
- The release tarball has no `.git`, so the revision info CMake normally asks git for is passed on the command line.
- `ENCODE_FRAMEDUMPS=OFF`, to avoid the libav dependency (2012 API against Wheezy's).
