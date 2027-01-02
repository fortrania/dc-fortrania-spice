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
#     sh tools/translation/src/Fortrania.Spice.TestRunner/race.sh [rounds] [levels] [buffer] [identity]
#
# rounds: how often each is run, in turn, 3 unless said. levels: the levels
# of optimization the native build is made at, O2 unless said, as "O2 O0".
# A level takes more of the compiler's options after it, each behind a plus
# sign and without its hyphen: "O3+march=native" is -O3 -march=native.
# buffer: the bytes of the buffer the translation's files are given in a
# run of its own, 0 for none, beside the one with the buffer the runtime
# gives unless told; it is not made unless said. identity: "name" for a
# run of its own with the translation's files known by their names and
# not by what the system knows them by; not made unless said.
#
# For each run it writes the time by the clock, the processor's time in the
# program and in the kernel, and the most memory held, as GNU time reads
# them; and a table of them to the standard output, as Markdown. What each
# program wrote is kept beside its times, in cache/race/<name>/<round>.
# The translation says how long the platform took to compile it as it ran
# and to collect, which a table takes out of its time in the program: a
# native build was compiled before it ran.
#
# Each family's time is noted too: the translation's runner writes it, with
# what the platform compiled meanwhile, and NAIF's program says on its
# output when a family begins, which is read as it is said. Tables set the
# fastest round of each family side by side, for the translation and the
# native build at the first level named: the families furthest behind and
# ahead, and how the time is spread over them. All of them are in
# cache/race/families.tsv.
#
# It ends with 0 when everything ran, whatever the families found, and 2
# when something needed is missing or a build fails.
set -eu

ROUNDS=${1:-3}
LEVELS=${2:-O2}
BUFFER=${3:-}
IDENTITY=${4:-}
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
# PROBE: the compiler the native build is made by, gfortran unless
# RACE_COMPILER names another command, and the kind it is of.
FC=${RACE_COMPILER:-gfortran}
case "$FC" in
    *gfortran*) KIND=gfortran ;;
    *flang*) KIND=flang ;;
    *ifx*) KIND=ifx ;;
    *) fail "The compiler $FC is of no kind known here." ;;
esac
command -v "$FC" > /dev/null 2>&1 || fail "$FC is not on the path."
command -v perl > /dev/null 2>&1 || fail "perl is not on the path."
[ -d "$SOURCES/tspice" ] || fail "The toolkit's sources are not in cache/N0067."
[ -f "$RUNNER" ] || fail "The test runner is not built: dotnet build $PROGRAM -c Release."

# Builds NAIF's test program natively at one level, where that is not done.
build_native() {
    level=$1
    folder="$OUT/native-$level"
    [ -x "$folder/test-program" ] && return 0

    echo "Building natively at -$level, once." >&2
    case "$KIND" in
        gfortran) options="-m64 -c -std=legacy -w -$(echo "$level" | sed 's/+/ -/g')" ;;
        ifx) options="-c -w -assume byterecl -$(echo "$level" | sed 's/+/ -/g')" ;;
        *) options="-c -w -$(echo "$level" | sed 's/+/ -/g')" ;;
    esac
    rm -rf "$folder"
    mkdir -p "$folder"
    for lib in spicelib support testutil tspice; do
        mkdir -p "$folder/$lib"
        ( cd "$folder/$lib" && ls "$SOURCES/$lib"/*.f | xargs -P 8 -n 20 "$FC" $options -I"$SOURCES/$lib" ) \
            || fail "$FC failed on $lib at -$level."
    done

    # From inside each folder, so that the command line holds names and not
    # paths: there are some 1,500 of them.
    for lib in spicelib support testutil tspice; do
        ( cd "$folder/$lib" && ar crs "../$lib.a" ./*.o ) || fail "ar failed on $lib at -$level."
    done

    # The main program under a name every compiler reads as fixed form.
    cp "$SOURCES/tspice/tspice.pgm" "$folder/main.f"
    case "$KIND" in
        gfortran) link="-m64 -static" ;;
        ifx) link="-static-intel" ;;
        *) link="" ;;
    esac
    "$FC" $options -I"$SOURCES/tspice" "$folder/main.f" -o "$folder/main.o" \
        && "$FC" $link -o "$folder/test-program" "$folder/main.o" "$folder/tspice.a" "$folder/testutil.a" "$folder/support.a" "$folder/spicelib.a" \
        || fail "The test program did not build at -$level."
}

# Copies NAIF's program's output and notes how long each family took: from
# the line that says it begins to the next such line, or the end.
NOTE_FAMILIES='
use Time::HiRes qw(time);
open my $families, ">", $ENV{FAMILIES} or die;
my ($name, $began);
$| = 1;
while (my $line = <STDIN>) {
    print $line;
    next unless $line =~ /^Testing --- Test Family: (\S+)/;
    my $now = time;
    printf $families "%s\t%.3f\n", $name, $now - $began if defined $name;
    # The program spells two of its names its own way: one in small
    # letters, one with a full stop behind it.
    ($name, $began) = (uc $1 =~ s{\.$}{}r, $now);
}
printf $families "%s\t%.3f\n", $name, time - $began if defined $name;
'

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
    case "$name" in
        native-*)
            # Its output goes through a pipe to what notes when each family
            # begins, and is told not to wait in the program meanwhile.
            mkfifo "$folder/pipe"
            FAMILIES="$folder/families.tsv" perl -e "$NOTE_FAMILIES" < "$folder/pipe" > "$folder/out.txt" &
            ( cd "$folder" && GFORTRAN_UNBUFFERED_PRECONNECTED=y /usr/bin/time -f '%e\t%U\t%S\t%M' -o times.txt "$@" > pipe 2>&1 ) || status=$?
            wait
            rm -f "$folder/pipe"
            ;;
        *)
            ( cd "$folder" && /usr/bin/time -f '%e\t%U\t%S\t%M' -o times.txt "$@" --times families.tsv > out.txt 2>&1 ) || status=$?
            ;;
    esac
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
    if [ -n "$BUFFER" ]; then
        run_timed "translated-buffer-$BUFFER" "$round" dotnet "$RUNNER" --disk --local-buffers balanced --buffer-size "$BUFFER"
    fi
    if [ -n "$IDENTITY" ]; then
        run_timed "translated-identity-$IDENTITY" "$round" dotnet "$RUNNER" --disk --local-buffers balanced --file-identity "$IDENTITY"
    fi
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
# Family by family: the fastest round of each, for the native build at the
# first level named and for the translation, whose time is also given less
# what the platform compiled meanwhile. That takes too much out where the
# platform compiled on another thread as the family ran on, so the truth is
# between the two.
first=${LEVELS%% *}
round=1
while [ "$round" -le "$ROUNDS" ]; do
    awk -F '\t' '{ print "native\t" $1 "\t" $2 }' "$OUT/native-$first/$round/families.tsv" 2> /dev/null || true
    awk -F '\t' '{ print "translated\t" $1 "\t" $3 "\t" $4 }' "$OUT/translated/$round/families.tsv" 2> /dev/null || true
    round=$((round + 1))
done | awk -F '\t' '
    $1 == "native" { if (!($2 in native) || $3 < native[$2]) { native[$2] = $3 } }
    $1 == "translated" {
        if (!($2 in translated) || $3 < translated[$2]) { translated[$2] = $3 }
        less = $3 - $4; if (less < 0) { less = 0 }
        if (!($2 in apart) || less < apart[$2]) { apart[$2] = less }
    }
    END { for (name in native) { if (name in translated) { printf "%s\t%.3f\t%.3f\t%.3f\n", name, native[name], translated[name], apart[name] } } }' \
    | sort > "$OUT/families.tsv"

if [ -s "$OUT/families.tsv" ]; then
    row='{ printf "| %s | %.2f s | %.2f s | %.2f s | %s | %+.2f s |\n", $1, $2, $3, $4, ($2 >= 0.05 ? sprintf("%.2f", $4 / $2) : "too short"), $4 - $2 }'
    echo "| Furthest behind native-$first | Native | Translated | Less its compiling | To native | Apart |"
    echo "|---|---|---|---|---|---|"
    awk -F '\t' '{ printf "%.3f\t%s\n", $4 - $2, $0 }' "$OUT/families.tsv" | sort -t "$(printf '\t')" -k1,1nr | head -n 25 | cut -f 2- | awk -F '\t' "$row"
    echo
    echo "| Furthest ahead of native-$first | Native | Translated | Less its compiling | To native | Apart |"
    echo "|---|---|---|---|---|---|"
    awk -F '\t' '{ printf "%.3f\t%s\n", $4 - $2, $0 }' "$OUT/families.tsv" | sort -t "$(printf '\t')" -k1,1n | head -n 10 | cut -f 2- | awk -F '\t' "$row"
    echo
    echo "| Translated less its compiling, to native-$first | Families | Native | Translated | Less its compiling | Apart |"
    echo "|---|---|---|---|---|---|"
    awk -F '\t' '
        function band(before, after,    ratio) {
            if (before < 0.05) { return 7 }
            ratio = after / before
            return ratio < 0.8 ? 1 : ratio < 1 ? 2 : ratio < 1.25 ? 3 : ratio < 1.5 ? 4 : ratio < 2 ? 5 : 6
        }
        BEGIN {
            label[1] = "under 0.8"; label[2] = "0.8 to 1"; label[3] = "1 to 1.25"; label[4] = "1.25 to 1.5"
            label[5] = "1.5 to 2"; label[6] = "2 and over"; label[7] = "under 0.05 s natively"; label[8] = "all"
        }
        {
            for (at = band($2, $4); at != 0; at = (at == 8 ? 0 : 8)) {
                families[at]++; native[at] += $2; translated[at] += $3; apart[at] += $4
            }
        }
        END {
            for (at = 1; at <= 8; at++) {
                printf "| %s | %d | %.1f s | %.1f s | %.1f s | %+.1f s |\n", label[at], families[at], native[at], translated[at], apart[at], apart[at] - native[at]
            }
        }' "$OUT/families.tsv"
    echo
fi
# What another setting is worth to the translation, family by family: the
# fastest round of each with it and with the runtime's own.
#   set_beside <the run's name> <the file to write> <what the setting is>
set_beside() {
    round=1
    while [ "$round" -le "$ROUNDS" ]; do
        awk -F '\t' '{ print "own\t" $1 "\t" $3 }' "$OUT/translated/$round/families.tsv" 2> /dev/null || true
        awk -F '\t' '{ print "other\t" $1 "\t" $3 }' "$OUT/$1/$round/families.tsv" 2> /dev/null || true
        round=$((round + 1))
    done | awk -F '\t' '
        $1 == "own" { if (!($2 in own) || $3 < own[$2]) { own[$2] = $3 } }
        $1 == "other" { if (!($2 in other) || $3 < other[$2]) { other[$2] = $3 } }
        END { for (name in own) { if (name in other) { printf "%.3f\t%s\t%.3f\t%.3f\n", other[name] - own[name], name, own[name], other[name] } } }' \
        | sort -t "$(printf '\t')" -k1,1n > "$OUT/$2"
    echo "| The translation $3 | With the runtime's own | With it | With it to the runtime's own | Apart |"
    echo "|---|---|---|---|---|"
    { head -n 15 "$OUT/$2"; tail -n 5 "$OUT/$2"; } | awk -F '\t' '!seen[$2]++ { printf "| %s | %.2f s | %.2f s | %s | %+.2f s |\n", $2, $3, $4, ($3 >= 0.05 ? sprintf("%.2f", $4 / $3) : "too short"), $1 }'
    awk -F '\t' '{ own += $3; other += $4 } END { printf "| all %d | %.1f s | %.1f s | %.2f | %+.1f s |\n", NR, own, other, other / own, other - own }' "$OUT/$2"
    echo
}
if [ -n "$BUFFER" ]; then
    set_beside "translated-buffer-$BUFFER" buffered.tsv "with a buffer of $BUFFER bytes"
fi
if [ -n "$IDENTITY" ]; then
    set_beside "translated-identity-$IDENTITY" identity.tsv "with its files known by their $IDENTITY"
fi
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
