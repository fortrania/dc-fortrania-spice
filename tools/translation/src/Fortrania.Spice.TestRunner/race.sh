#!/bin/sh
# Runs the toolkit's own test program twice over and times each: built
# natively by the reference compiler, gfortran, from NAIF's sources, and
# translated. Both run every family one after another in one process, with
# their files on disk in a folder of their own, which is how NAIF's program
# runs when it is started with nothing on its command line.
#
# Run from the repository root, on Linux, after building this project in
# Release and with the toolkit's sources in cache/N0067. The native build
# takes the options of NAIF's own script and a level of optimization; it is
# made once and kept in cache/race until its folder is removed.
#
#     sh tools/translation/src/Fortrania.Spice.TestRunner/race.sh [rounds] [levels]
#
# rounds: how often each is run, in turn, 3 unless said. levels: the levels
# of optimization the native build is made at, O2 unless said, as "O2 O0".
# A level takes more of the compiler's options after it, each behind a plus
# sign and without its hyphen: "O3+march=native" is -O3 -march=native.
#
# For each run it writes the time by the clock, the processor's time in the
# program and in the kernel, and the most memory held, as GNU time reads
# them; and a table of them to the standard output, as Markdown. What each
# program wrote is kept beside its times, in cache/race/<name>/<round>.
# The translation says how long the platform took to compile it as it ran
# and to collect, which a table takes out of its time in the program: a
# native build was compiled before it ran.
#
# It ends with 0 when everything ran, whatever the families found, and 2
# when something needed is missing or a build fails.
set -eu

ROUNDS=${1:-3}
LEVELS=${2:-O2}
ROOT=$(pwd)
PROGRAM=tools/translation/src/Fortrania.Spice.TestRunner
SOURCES="$ROOT/cache/N0067/PC_Linux_64bit/src"
OUT="$ROOT/cache/race"
RUNNER="$ROOT/$PROGRAM/bin/Release/net10.0/Fortrania.Spice.TestRunner.dll"

fail() {
    echo "$1" >&2
    exit 2
}

[ -x /usr/bin/time ] || fail "GNU time is not at /usr/bin/time."
command -v gfortran > /dev/null 2>&1 || fail "gfortran is not on the path."
[ -d "$SOURCES/tspice" ] || fail "The toolkit's sources are not in cache/N0067."
[ -f "$RUNNER" ] || fail "The test runner is not built: dotnet build $PROGRAM -c Release."

# Builds NAIF's test program natively at one level, where that is not done.
build_native() {
    level=$1
    folder="$OUT/native-$level"
    [ -x "$folder/test-program" ] && return 0

    echo "Building natively at -$level, once." >&2
    options="-m64 -c -std=legacy -w -$(echo "$level" | sed 's/+/ -/g')"
    rm -rf "$folder"
    mkdir -p "$folder"
    for lib in spicelib support testutil tspice; do
        mkdir -p "$folder/$lib"
        ( cd "$folder/$lib" && ls "$SOURCES/$lib"/*.f | xargs -P 8 -n 20 gfortran $options -I"$SOURCES/$lib" ) \
            || fail "gfortran failed on $lib at -$level."
    done

    # From inside each folder, so that the command line holds names and not
    # paths: there are some 1,500 of them.
    for lib in spicelib support testutil tspice; do
        ( cd "$folder/$lib" && ar crs "../$lib.a" ./*.o ) || fail "ar failed on $lib at -$level."
    done

    gfortran $options -x f77 -I"$SOURCES/tspice" "$SOURCES/tspice/tspice.pgm" -o "$folder/main.o" \
        && gfortran -m64 -static -o "$folder/test-program" "$folder/main.o" "$folder/tspice.a" "$folder/testutil.a" "$folder/support.a" "$folder/spicelib.a" \
        || fail "The test program did not build at -$level."
}

# Runs one program in a folder of its own and notes its times: the name it
# goes by, the round, and the command.
run_timed() {
    name=$1
    round=$2
    shift 2
    folder="$OUT/$name/$round"
    rm -rf "$folder"
    mkdir -p "$folder"
    status=0
    ( cd "$folder" && /usr/bin/time -f '%e\t%U\t%S\t%M' -o times.txt "$@" > out.txt 2>&1 ) || status=$?
    printf '%s\t%s\t%s\t%s\n' "$name" "$round" "$(tail -n 1 "$folder/times.txt")" "$status" >> "$OUT/times.tsv"
    echo "$name, round $round: $(tail -n 1 "$folder/times.txt" | tr '\t' ' ') (seconds by the clock, in the program, in the kernel; kilobytes), ended with $status." >&2
}

mkdir -p "$OUT"
rm -f "$OUT/times.tsv"
for level in $LEVELS; do
    build_native "$level"
done

round=1
while [ "$round" -le "$ROUNDS" ]; do
    for level in $LEVELS; do
        run_timed "native-$level" "$round" "$OUT/native-$level/test-program"
    done
    run_timed translated "$round" dotnet "$RUNNER" --disk --local-buffers balanced
    round=$((round + 1))
done

# The table: every run, then the fastest of each by the clock.
echo "| Program | Round | By the clock | In the program | In the kernel | Most memory | Ended with |"
echo "|---|---|---|---|---|---|---|"
awk -F '\t' '{ printf "| %s | %s | %s s | %s s | %s s | %.0f MB | %s |\n", $1, $2, $3, $4, $5, $6 / 1024, $7 }' "$OUT/times.tsv"
echo
echo "| Program | Fastest by the clock | In the program | In the kernel |"
echo "|---|---|---|---|"
sort -t "$(printf '\t')" -k1,1 -k3,3n "$OUT/times.tsv" | awk -F '\t' '!seen[$1]++ { printf "| %s | %s s | %s s | %s s |\n", $1, $3, $4, $5 }'
echo
# What the platform's own work is of the translation's time, each round: the
# runner's line before its last has the two figures.
echo "| Translated, round | In the program | Compiling | Collecting | What is left |"
echo "|---|---|---|---|---|"
awk -F '\t' '$1 == "translated" { print $2, $4 }' "$OUT/times.tsv" | while read -r round program; do
    line=$(grep '^The platform compiled' "$OUT/translated/$round/out.txt" | tail -n 1)
    compiling=$(echo "$line" | sed -n 's/.* methods in \([0-9.]*\) s.*/\1/p')
    collecting=$(echo "$line" | sed -n 's/.* for \([0-9.]*\) s to collect.*/\1/p')
    methods=$(echo "$line" | sed -n 's/.*compiled \([0-9]*\) methods.*/\1/p')
    if [ -n "$compiling" ] && [ -n "$collecting" ]; then
        left=$(awk -v p="$program" -v c="$compiling" -v g="$collecting" 'BEGIN { printf "%.1f", p - c - g }')
        echo "| $round | $program s | $compiling s, $methods methods | $collecting s | $left s |"
    else
        echo "| $round | $program s | not said | not said | |"
    fi
done
echo
# What each found, in its first round: NAIF's program says it family by
# family, and the runner of the translation in its last line.
echo "| Program | What its families found |"
echo "|---|---|"
for name in $(cut -f 1 "$OUT/times.tsv" | sort -u); do
    out="$OUT/$name/1/out.txt"
    case "$name" in
        native-*)
            tested=$(grep -c '^Testing --- Test Family' "$out" || true)
            passed=$(grep -c '^Passed  --- Test Family' "$out" || true)
            failed=$(grep '^FAILURE for Test Family' "$out" | sed 's/.*: //' | tr '\n' ' ' || true)
            echo "| $name | $tested families, $passed passed${failed:+; failed: $failed}|"
            ;;
        *)
            echo "| $name | $(tail -n 1 "$out") |"
            ;;
    esac
done
