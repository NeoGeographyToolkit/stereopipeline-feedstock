#!/bin/bash

# These can be turned on when building each package by hand. This is recommended
# before building with conda, while using the same dependencies, to ensure
# no issues later.
# export SRC_DIR=$HOME/projects # temporary
# export PREFIX=$CONDA_PREFIX # temporary

# Only ASP is built here. VisionWorkbench, ISIS, ALE, USGSCSM, theia, voxblox,
# texrecon, cgal_tools, libnabo, libpointmatcher, fgr, the s2p and libelas stereo
# plugins, and the geoids come as prebuilt conda packages (see meta.yaml).

# Build StereoPipeline with ISIS and without OpenEXR.
# cmake source dir is the repo root (has CMakeLists.txt), NOT a src/ subdir.
# The source code has been fetched by conda-build based on meta.yaml.
cd $SRC_DIR
mkdir -p build
cd build
# -Wl,--allow-shlib-undefined is GNU ld (Linux); macOS ld64 rejects it. Mac
# links clean without extra flags, so use them on Linux only.
# -L${PREFIX}/lib is required so -lfmt resolves: these flags also apply to
# ASP's cmake compiler ABI check (TryCompile), which has no other -L path
# (the aarch64 conda gcc does not search $PREFIX/lib by default), so without it
# the build dies at "ld: cannot find -lfmt" before any ASP source is compiled.
if [ "$(uname)" = "Linux" ]; then
    ASP_LINK_FLAGS="-Wl,--allow-shlib-undefined -L${PREFIX}/lib -lfmt -lm"
else
    ASP_LINK_FLAGS=""
fi
cmake ..                             \
    -DCMAKE_PREFIX_PATH=${PREFIX}    \
    -DCMAKE_INSTALL_PREFIX=${PREFIX} \
    -DASP_DEPS_DIR=${PREFIX}         \
    -DUSE_ISIS=ON                    \
    -DUSE_OPENEXR=OFF                \
    -DCMAKE_VERBOSE_MAKEFILE=ON      \
    -DCMAKE_EXE_LINKER_FLAGS="${ASP_LINK_FLAGS}" \
    -DCMAKE_SHARED_LINKER_FLAGS="${ASP_LINK_FLAGS}"
make -j${CPU_COUNT} install

# Remove libtbbmalloc_proxy from all ASP/VW binaries and shared libs.
# tbb-devel drags in libtbbmalloc_proxy.so.2 which replaces glibc's
# malloc/free with TBB's scalable allocator. At exit time, C++ static
# destructors in ISIS/USGSCSM/protobuf/abseil free memory allocated by
# TBB after TBB has shut down, causing SIGSEGV or "free(): invalid size".
if [ "$(uname)" = "Linux" ]; then
    echo "Stripping libtbbmalloc_proxy from installed ELF files..."
    for f in ${PREFIX}/bin/* ${PREFIX}/libexec/* ${PREFIX}/lib/libAsp*.so ${PREFIX}/lib/libVw*.so; do
        if [ -f "$f" ] && readelf -d "$f" 2>/dev/null | grep -q libtbbmalloc_proxy; then
            patchelf --remove-needed libtbbmalloc_proxy.so.2 "$f"
        fi
    done
fi

# Set ISISROOT on environment activation, as ISIS PR 6180 does in the USGS ISIS
# recipe. ISIS programs need it, and ASP finds the USGSCSM plugin with it. The
# isis package of the 3.8.0 release lacks this hook, so ASP ships it. The file
# names differ from the ones of the isis package, so both can be installed.
mkdir -p "$PREFIX/etc/conda/activate.d" "$PREFIX/etc/conda/deactivate.d"
cat > "$PREFIX/etc/conda/activate.d/stereo-pipeline-isisroot.sh" <<'EOS'
#!/usr/bin/env sh
export ISISROOT=$CONDA_PREFIX
EOS
cat > "$PREFIX/etc/conda/deactivate.d/stereo-pipeline-isisroot.sh" <<'EOS'
#!/usr/bin/env sh
unset ISISROOT
EOS
cat > "$PREFIX/etc/conda/activate.d/stereo-pipeline-isisroot.csh" <<'EOS'
#!/usr/bin/env csh
setenv ISISROOT $CONDA_PREFIX
EOS
cat > "$PREFIX/etc/conda/deactivate.d/stereo-pipeline-isisroot.csh" <<'EOS'
#!/usr/bin/env csh
unsetenv ISISROOT
EOS
cat > "$PREFIX/etc/conda/activate.d/stereo-pipeline-isisroot.fish" <<'EOS'
#!/usr/bin/env fish
set -gx ISISROOT $CONDA_PREFIX
EOS
cat > "$PREFIX/etc/conda/deactivate.d/stereo-pipeline-isisroot.fish" <<'EOS'
#!/usr/bin/env fish
set -e ISISROOT
EOS
