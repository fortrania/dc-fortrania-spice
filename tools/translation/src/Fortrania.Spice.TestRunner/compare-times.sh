#!/bin/sh
# Times the test families of two builds of the runner against each other:
# the two run in turn, the order turned each round, on the one machine, and
# each family's times are set side by side. Two runs on two machines, or
# one after the other's rounds, say nothing: a hosted machine differs from
# the next by half, and a machine from itself as it warms.
#
# usage: compare-times.sh <base runner's dll> <head runner's dll> <rounds> <work folder> [the runner's arguments]
#
# The runner's arguments are given to both; --jobs 1 has each family
# timed alone. The same build given twice says how far two runs of one
# build differ here, which is what a difference between two is read
# against. It ends with a failure where a family failed in any round.
set -u

[ $# -ge 4 ] || { echo "usage: $0 <base dll> <head dll> <rounds> <work folder> [the runner's arguments]" >&2; exit 2; }
base=$1; head=$2; rounds=$3; work=$4; shift 4
mkdir -p "$work"
tab=$(printf '\t')
failed=0

first=base; second=head
round=1
while [ "$round" -le "$rounds" ]; do
    for side in $first $second; do
        case $side in base) program=$base ;; *) program=$head ;; esac
        dotnet "$program" --times "$work/$side-$round.tsv" "$@" > "$work/$side-$round.txt" 2>&1 || failed=1
        echo "$side, round $round: $(tail -n 1 "$work/$side-$round.txt")"
    done
    swap=$first; first=$second; second=$swap
    round=$((round + 1))
done

# A family's fastest round and its middle one, for each build: the lines
# of a family and a build come together and in order of time, so the
# first is the fastest and the middle one the median. A family that did
# not pass in every round of both is left out.
for side in base head; do
    round=1
    while [ "$round" -le "$rounds" ]; do
        awk -F "$tab" -v side="$side" '$2 == "passed" { print $1 "\t" side "\t" $3 }' "$work/$side-$round.tsv"
        round=$((round + 1))
    done
done | sort -t "$tab" -k1,1 -k2,2 -k3,3n | awk -F "$tab" -v rounds="$rounds" '
    function close_group() {
        if (count == rounds) { fastest[family, side] = time[1]; median[family, side] = time[int((count + 1) / 2)]; }
    }
    { key = $1 "\t" $2 }
    key != last { if (last != "") { close_group(); } last = key; family = $1; side = $2; count = 0; names[$1] = 1 }
    { time[++count] = $3 }
    END {
        close_group()
        for (name in names) {
            if ((name, "base") in fastest && (name, "head") in fastest) {
                print name "\t" fastest[name, "base"] "\t" fastest[name, "head"] "\t" median[name, "base"] "\t" median[name, "head"]
            }
        }
    }' | sort > "$work/compared.tsv"

{
    awk -F "$tab" '
        { n++; bf += $2; hf += $3; bm += $4; hm += $5; if ($3 < $2) { faster++ } }
        END {
            if (n == 0) { print "No family passed in every round of both."; exit }
            printf "%d families, each in every round of both builds.\n\n", n
            printf "| Summed over the families | Base | Head | Head to base |\n|---|---:|---:|---:|\n"
            printf "| each family'\''s fastest round | %.1f s | %.1f s | %.3f |\n", bf, hf, hf / bf
            printf "| each family'\''s middle round | %.1f s | %.1f s | %.3f |\n\n", bm, hm, hm / bm
            printf "The head is the faster in %d of the %d by their fastest rounds.\n", faster, n
        }' "$work/compared.tsv"
    awk -F "$tab" '$2 >= 0.5 { print $3 / $2 }' "$work/compared.tsv" | sort -n | awk '
        { ratio[NR] = $1 }
        END { if (NR > 0) { printf "Of the %d families of half a second and more, the middle ratio is %.3f, the least %.3f and the greatest %.3f.\n", NR, ratio[int((NR + 1) / 2)], ratio[1], ratio[NR] } }'
    echo
    echo "The ten whose fastest rounds differ most, in seconds:"
    echo
    echo '```'
    awk -F "$tab" '{ d = $3 - $2; if (d < 0) { d = -d } printf "%.3f\t%s\t%.3f\t%.3f\t%+.0f%%\n", d, $1, $2, $3, 100 * ($3 / $2 - 1) }' "$work/compared.tsv" \
        | sort -t "$tab" -k1,1nr | head -n 10 | cut -f 2-
    echo '```'
} | tee "$work/compared.md"

exit "$failed"
