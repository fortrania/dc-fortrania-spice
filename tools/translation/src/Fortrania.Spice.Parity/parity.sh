#!/bin/sh
# Compares what the toolkit computes in its translation with what it computes
# built natively by the reference compiler, gfortran, at -O0 and at -O2. This
# repository's program, fortran/parity.pgm, prints some 8,600 values; each
# build's go to cache/parity/<build>/out.txt, which git ignores, and each
# native output is compared with the translation's byte for byte.
#
# Run from the repository root, after building this project in Release. A
# native build is made once, from the sources in cache/N0067, and kept until
# its folder is removed. On Windows the native build takes Windows' copy of
# ZZPLATFM, as the translation does, so that the text kernels it writes are
# read back.
#
# The native build does not take the sine and the cosine in double precision
# from the system's mathematical library: the translation's are rounded
# correctly, the same on every system, and no system's library rounds every
# one so. It is linked with the functions the runtime's are ported from, the
# CORE-MATH project's, built from their C by the C compiler that comes with
# the reference compiler, under the names the program calls. Their source is
# fetched as it was at one commit, from where its authors publish it, into
# cache/parity/core-math, and is kept nowhere else: it is theirs, under the
# MIT licence, and nothing of it is copied into this repository by this.
# Where CORE_MATH names a clone of it that the machine has already, the
# commit's files are taken from the clone, and what the clone has checked
# out is neither read nor changed.
#
# Without gfortran on the path, or without the toolkit's sources, as on a
# pipeline's runner, the translation is compared with the native outputs
# kept beside this script, reference/<system>-<processor>/gfortran-<level>.txt,
# for the system it runs on; a level that has neither a native build nor a
# kept output is skipped and said so, and the script then fails, since
# it compared nothing there. The kept outputs are written by
#
#     sh tools/translation/src/Fortrania.Spice.Parity/parity.sh --keep
#
# on a machine that has the compiler, and say in their first lines what made
# them. A kept output is compared without regard to how its lines end, since
# git checks a text file out as each machine asks.
#
# It ends with 0 when every level was compared and is the same, 1 when one
# differs, 2 when something needed is missing or a native build fails, and 3
# when nothing differs and a level was skipped.
set -eu

ROOT=$(pwd)
SOURCES="$ROOT/cache/N0067/PC_Linux_64bit/src"
WINDOWS="$ROOT/cache/N0067/PC_Windows_64bit/src"
OUT="$ROOT/cache/parity"
PROGRAM="$ROOT/tools/translation/src/Fortrania.Spice.Parity"
TRANSLATED="$PROGRAM/bin/Release/net10.0/Fortrania.Spice.Parity.dll"

# The commit of the CORE-MATH project the functions are taken at: the one
# the runtime's are ported from.
ROUNDED_COMMIT=441f0ee772d5643ff21b223ebdaf320505302694
ROUNDED_ORIGIN=https://gitlab.inria.fr/core-math/core-math.git
ROUNDED="$OUT/core-math"

keep=0
case "${1:-}" in
    --keep) keep=1 ;;
    "") ;;
    *) echo "parity.sh takes --keep or nothing."; exit 2 ;;
esac

[ -f "$TRANSLATED" ] || { echo "Build the project first: dotnet build $PROGRAM -c Release"; exit 2; }

# The system and processor this runs on, as the kept outputs are filed: what
# the mathematical library gives to the last digit is the system's.
case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) system=windows ;;
    Linux) system=linux ;;
    Darwin) system=macos ;;
    *) system=$(uname -s | tr '[:upper:]' '[:lower:]') ;;
esac
case "$(uname -m)" in
    x86_64 | amd64) processor=x64 ;;
    aarch64 | arm64) processor=arm64 ;;
    *) processor=$(uname -m) ;;
esac
REFERENCE="$PROGRAM/reference/$system-$processor"

# The translation's output, made again on every run.
mkdir -p "$OUT/translated"
( cd "$OUT/translated" && rm -f ./* && dotnet "$TRANSLATED" > out.txt )

fail() {
    echo "$1"
    exit 2
}

# What the compiler is told at a level of optimization, beyond -m64 and
# -std=legacy. At -O2 it is kept from two things FORTRAN allows it and that
# change the last digits by the machine it targets: computing a product and
# a sum in one rounded step, where the processor has the instruction, and
# vectorizing. Seen on Linux, where both together moved seven values in
# ten; the translation does neither. It is also told to write every MATMUL
# in line, as it does a small one at -O2: its library adds several products
# at once, in an order it chooses for the processor as the program runs,
# and its line adds them one after another, as the definition has it and the
# translation does. What is left of -O2 is what the comparison is for: that
# no two arguments are taken to be the same storage. DESIGN.md, The
# translation is checked against the reference compiler's build, has what
# was measured.
options_at() {
    case "$1" in
        O2) echo "-O2 -ffp-contract=off -fno-tree-vectorize -finline-matmul-limit=2147483647" ;;
        *) echo "-$1" ;;
    esac
}

# Fetches the source of the functions that are rounded correctly, once: 0
# when it is there, 1 when there is no git to fetch it with.
fetch_rounded() {
    [ "$(cat "$ROUNDED/commit.txt" 2> /dev/null)" = "$ROUNDED_COMMIT" ] && return 0
    command -v git > /dev/null 2>&1 || return 1

    echo "Fetching the functions that are rounded correctly, once."
    rm -rf "$ROUNDED"
    mkdir -p "$ROUNDED"
    if [ -n "${CORE_MATH:-}" ]; then
        git -C "$CORE_MATH" cat-file -e "$ROUNDED_COMMIT^{commit}" 2> /dev/null \
            || git -C "$CORE_MATH" fetch --quiet "$ROUNDED_ORIGIN" \
            || fail "The commit of the functions was not fetched into the clone CORE_MATH names."
        git -C "$CORE_MATH" archive "$ROUNDED_COMMIT" src/generic/support src/binary64/sin src/binary64/cos src/binary64/sincos \
            | tar -x -C "$ROUNDED" || fail "The functions were not taken from the clone CORE_MATH names."
    else
        # The one commit where the host gives it alone, the whole history
        # where it does not.
        git init --quiet "$ROUNDED"
        git -C "$ROUNDED" fetch --quiet --depth 1 "$ROUNDED_ORIGIN" "$ROUNDED_COMMIT" 2> /dev/null \
            || git -C "$ROUNDED" fetch --quiet "$ROUNDED_ORIGIN" \
            || fail "The functions were not fetched."
        git -C "$ROUNDED" -c advice.detachedHead=false checkout --quiet "$ROUNDED_COMMIT" || fail "The functions were not fetched."
    fi
    printf '%s' "$ROUNDED_COMMIT" > "$ROUNDED/commit.txt"
}

# Builds the functions that are rounded correctly into one folder, each
# under the name a program built by the reference compiler calls: the sine,
# the cosine, and the two at once, which the compiler calls at -O2 where a
# program takes both of one angle. Built for the processor it runs on, as
# their authors build them; what they give is the same on every processor.
build_rounded() {
    folder=$1
    for name in sin cos sincos; do
        "${CC:-gcc}" -m64 -c -O3 -march=native -fno-builtin "-Dcr_$name=$name" \
            -I "$ROUNDED/src/generic/support" -I "$ROUNDED/src/binary64/$name" \
            "$ROUNDED/src/binary64/$name/$name.c" -o "$folder/rounded-$name.o" \
            || fail "The C compiler failed on the function $name."
    done
}

# Builds the toolkit's libraries and the program natively at one level of
# optimization, and runs the program, where that is not done already: 0 when
# there is an output, 1 when there is none and no gfortran or no sources to
# make one from. A
# step that fails stops the script, and leaves no output to be taken for one.
build_native() {
    level=$1
    folder="$OUT/native-$level"
    level_options="$(options_at "$level")"
    [ -f "$folder/out.txt" ] && [ "$(cat "$folder/options.txt" 2> /dev/null)" = "$level_options" ] \
        && [ "$(cat "$folder/functions.txt" 2> /dev/null)" = "$ROUNDED_COMMIT" ] && return 0
    command -v gfortran > /dev/null 2>&1 || return 1
    [ -d "$SOURCES/spicelib" ] || return 1
    fetch_rounded || return 1

    echo "Building natively at -$level, once."
    options="-m64 -c -std=legacy -w $level_options"
    rm -rf "$folder"
    mkdir -p "$folder"
    for lib in spicelib support testutil; do
        mkdir -p "$folder/$lib"
        ( cd "$folder/$lib" && ls "$SOURCES/$lib"/*.f | grep -v '/zzplatfm\.f$' | xargs -P 8 -n 20 gfortran $options -I"$SOURCES/$lib" ) \
            || fail "gfortran failed on $lib at -$level."
    done

    case "$system" in
        windows) platform="$WINDOWS/spicelib/zzplatfm.for" ;;
        *) platform="$SOURCES/spicelib/zzplatfm.f" ;;
    esac
    ( cd "$folder/spicelib" && gfortran $options -x f77 -I"$SOURCES/spicelib" "$platform" -o zzplatfm.o ) \
        || fail "gfortran failed on ZZPLATFM at -$level."

    # From inside each folder, so that the command line holds names and not
    # paths: there are some 1,500 of them.
    for lib in spicelib support testutil; do
        ( cd "$folder/$lib" && rm -f "../$lib.a" && ar crs "../$lib.a" ./*.o ) || fail "ar failed on $lib at -$level."
    done

    # The functions' objects are named before the libraries, so that the
    # program is linked with them and the system's library is not looked in
    # for those three names.
    build_rounded "$folder"
    gfortran -m64 -std=legacy -w $level_options -x f77 -c "$PROGRAM/fortran/parity.pgm" -o "$folder/parity.o" \
        && gfortran -m64 -static -o "$folder/parity" "$folder/parity.o" \
            "$folder/rounded-sin.o" "$folder/rounded-cos.o" "$folder/rounded-sincos.o" \
            "$folder/testutil.a" "$folder/support.a" "$folder/spicelib.a" \
        || fail "The program did not build at -$level."
    ( cd "$folder" && ./parity > out.partial && mv out.partial out.txt ) || fail "The program failed at -$level."

    # What made it, for the first lines of an output that is kept.
    printf '%s, %s' "$(gfortran -dumpfullversion)" "$(gfortran -dumpmachine)" > "$folder/compiler.txt"
    printf '%s' "$level_options" > "$folder/options.txt"
    printf '%s' "$ROUNDED_COMMIT" > "$folder/functions.txt"
}

# An output as its lines alone: without the lines that say what made a kept
# one, and without regard to how a line ends.
lines_of() {
    grep -v '^#' "$1" | tr -d '\r'
}

# Whether a kept output and an output of this run hold the same lines.
same_lines() {
    lines_of "$1" > "$OUT/kept.lines"
    lines_of "$2" > "$OUT/made.lines"
    cmp -s "$OUT/kept.lines" "$OUT/made.lines"
}

# Prints how many lines of two outputs differ, and the first of them.
show_differences() {
    diff "$1" "$2" > "$OUT/differences.txt" || true
    echo "$(grep -c '^<' "$OUT/differences.txt") lines differ"
    head -n 24 "$OUT/differences.txt"
}

# Writes a native output of this machine beside the script, to be kept.
keep_output() {
    level=$1
    folder="$OUT/native-$level"
    [ -f "$folder/compiler.txt" ] || fail "The native build at -$level was made before this script recorded its compiler: remove $folder and run again."
    toolkit=$(sed -n 's:.*<ToolkitVersion>\([0-9]*\)</ToolkitVersion>.*:\1:p' "$ROOT/libraries/Toolkit.props")
    mkdir -p "$REFERENCE"
    {
        echo "# What fortran/parity.pgm prints when the reference compiler builds it with the toolkit, kept so that"
        echo "# a machine without that compiler can compare the translation with it. Written by parity.sh --keep,"
        echo "# and not by hand; a line that begins with # is no part of the output."
        echo "#"
        printf '# Toolkit:  N%04d\n' "$toolkit"
        echo "# Compiler: GNU Fortran $(cat "$folder/compiler.txt")"
        echo "# Options:  -m64 -std=legacy $(cat "$folder/options.txt")"
        echo "# Sine and cosine: CORE-MATH, commit $(cat "$folder/functions.txt")"
        echo "# System:   $system-$processor"
        tr -d '\r' < "$folder/out.txt"
    } > "$REFERENCE/gfortran-$level.txt"
    echo "-$level: kept as reference/$system-$processor/gfortran-$level.txt"
}

status=0
skipped=0
for level in O0 O2; do
    kept="$REFERENCE/gfortran-$level.txt"
    if build_native "$level"; then
        if cmp -s "$OUT/native-$level/out.txt" "$OUT/translated/out.txt"; then
            echo "-$level: the same, $(wc -l < "$OUT/translated/out.txt" | tr -d ' ') values"
        else
            echo "-$level: DIFFERENT; the first lines that differ, the native build's and then the translation's:"
            show_differences "$OUT/native-$level/out.txt" "$OUT/translated/out.txt"
            status=1
        fi

        if [ "$keep" = 1 ]; then
            keep_output "$level"
        elif [ -f "$kept" ] && ! same_lines "$kept" "$OUT/native-$level/out.txt"; then
            echo "-$level: the output kept in reference/$system-$processor is not what this machine's build prints; --keep writes it again."
        fi
    elif [ "$keep" = 1 ]; then
        fail "--keep needs gfortran and git on the path and the toolkit's sources in cache/N0067, which a build of libraries/toolkit with -p:FortraniaTranslate=always downloads; or a native build already made."
    elif [ -f "$kept" ]; then
        if same_lines "$kept" "$OUT/translated/out.txt"; then
            echo "-$level: the same as the kept output, $(wc -l < "$OUT/translated/out.txt" | tr -d ' ') values"
        else
            echo "-$level: DIFFERENT from the kept output; the first lines that differ, the kept output's and then the translation's:"
            show_differences "$OUT/kept.lines" "$OUT/made.lines"
            status=1
        fi
    else
        echo "-$level: skipped, nothing to build natively with and no output kept for $system-$processor"
        skipped=1
    fi
done

[ "$status" = 0 ] && [ "$skipped" = 1 ] && exit 3
exit $status
