#!/bin/csh -f
# Check one tb_world_mapper_stream_fs run on the 12-frame slice.
#   csh server/compare_slice.csh <run_dir> <label>
# <run_dir> holds the xrun log (stream.log or xrun.log), roll12.out.hex and
# roll12_applied.csv.  Writes <run_dir>/compare.txt and prints it; exits 1 if
# the outputs differ from the model, a frame used another frame's
# orientation, the bench did not finish, or a timing check fired.

set d = "$argv[1]"
set label = "$argv[2]"
set here = `cd $0:h && pwd`
set V = "$here/vectors"
set log = "$d/xrun.log"
if (-f "$d/stream.log") set log = "$d/stream.log"
set txt = "$d/compare.txt"
set ok = 1

echo "FS_CMP label=$label log=$log" > "$txt"
grep -h '^STREAM_TB' "$log" >> "$txt"
grep -q STREAM_TB_DONE "$log"
if ($status != 0) then
    echo "FS_CMP bench did not finish" >> "$txt"
    grep -h -i -E 'fatal|error' "$log" | head -5 >> "$txt"
    set ok = 0
endif

gzip -dc "$V/roll12_expected.hex.gz" > "$d/roll12_expected.hex"
set want = `wc -l < "$d/roll12_expected.hex"`
if (-f "$d/roll12.out.hex") then
    set got = `wc -l < "$d/roll12.out.hex"`
    cmp -s "$d/roll12_expected.hex" "$d/roll12.out.hex"
    if ($status == 0) then
        echo "FS_CMP outputs bit_exact=1 lines=$got" >> "$txt"
    else
        echo "FS_CMP outputs bit_exact=0 expected=$want got=$got (first differences below)" >> "$txt"
        diff "$d/roll12_expected.hex" "$d/roll12.out.hex" | head -12 >> "$txt"
        set ok = 0
    endif
else
    echo "FS_CMP no output file" >> "$txt"
    set ok = 0
endif

if (-f "$d/roll12_applied.csv") then
    awk -F, 'NR > 1 { n++; if ($1 != $2) bad++ } END { printf "FS_CMP applied frames=%d not_own=%d\n", n, bad; exit (bad > 0 || n != 12) }' "$d/roll12_applied.csv" >> "$txt"
    if ($status != 0) set ok = 0
else
    echo "FS_CMP no applied log" >> "$txt"
    set ok = 0
endif

grep -q 'SDF statistics' "$log"
if ($status == 0) then
    grep -h 'MTM control' "$log" >> "$txt"
    grep -h -A2 'SDF statistics' "$log" | grep -E 'Pathdelays|Tchecks' >> "$txt"
    set warn = `grep -c -E '\*W,SDF' "$log"`
    set viol = `grep -c 'Timing violation' "$log"`
    echo "FS_CMP sdf_warnings=$warn timing_violations=$viol" >> "$txt"
    if ($viol != 0) then
        grep -h -A2 'Timing violation' "$log" | head -9 >> "$txt"
        set ok = 0
    endif
endif

if ($ok == 1) then
    echo "FS_CMP_PASS $label" >> "$txt"
else
    echo "FS_CMP_FAIL $label" >> "$txt"
endif
cat "$txt"
if ($ok != 1) exit 1
exit 0
