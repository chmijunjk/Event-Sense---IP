from pathlib import Path
import gzip
import hashlib
import io
import json
import zipfile
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / '01_팀원초안'
results = {}
with zipfile.ZipFile(ROOT.parent / '99_로컬보관/원본/digital.zip') as outer:
    for archive_name in ['2026-09-15-14-27-41-DELTA.zip', '2026-09-22-16-42-32-DELTA.zip', '2026-09-22-16-42-44-DELTA.zip']:
        with zipfile.ZipFile(io.BytesIO(outer.read('digital/' + archive_name))) as inner:
            member = next(n for n in inner.namelist() if n.endswith('.dvs'))
            words = np.frombuffer(inner.read(member), dtype='>u4')
            types = words >> 26
            groups = words[(words & 0x80000000) != 0]
            pop = np.array([i.bit_count() for i in range(256)], dtype=np.uint8)
            events = int(pop[groups & 255].sum(dtype=np.uint64) + pop[(groups >> 8) & 255].sum(dtype=np.uint64))
            stamps = words[types == 2] & 0x3ffffff
            results[archive_name] = {
                'packet_words': len(words),
                'frame_end_words': int((types == 3).sum()),
                'mask_events_using_draft_format': events,
                'timestamp_count': len(stamps),
                'timestamp_first_12_raw': stamps[:12].tolist(),
                'timestamp_last_12_raw': stamps[-12:].tolist(),
                'ideal_decoder_mevents_per_second_at_200mhz': 200 * events / (len(words) + events),
            }
            if archive_name.startswith('2026-09-15'):
                first = int(np.flatnonzero(types == 1)[0])
                provided = np.array([int(l, 16) for l in (SRC / 'vectors/delta_packets.hex').read_text().splitlines()], dtype=np.uint32)
                results['provided_vector'] = {
                    'start_word': first,
                    'packet_count': len(provided),
                    'exact_raw_input_match': bool(np.array_equal(provided, words[first:first+len(provided)])),
                    'mask_events': sum(int(w & 255).bit_count() + int((w >> 8) & 255).bit_count() for w in provided if w >> 31),
                    'groups_with_offset': sum(1 for w in provided if w >> 31 and (w >> 26) & 31),
                    'mirror_column_words': sum(1 for w in provided if w >> 26 == 1 and (w >> 23) & 1),
                    'best_case_cycles_packet_plus_events': len(provided) + 3321,
                    'ideal_decoder_mevents_per_second_at_200mhz': 200 * 3321 / (len(provided)+3321),
                }

with zipfile.ZipFile(SRC / 'output/NEXUS_2차_최종제출본.zip') as submission:
    names = submission.namelist()
    results['submission'] = {
        'file_count': len(names),
        'timing_summary_members': [n for n in names if 'timing_setup' in n or 'timing_hold' in n],
        'video_members': [n for n in names if n.lower().endswith(('.mp4', '.mov', '.wmv', '.avi', '.webm'))],
        'run_script_members': [n for n in names if n.endswith('.csh')],
        'vector_meta_members': [n for n in names if n.endswith('real_vector_meta.svh')],
        'pdf_same_as_inspected': all(hashlib.sha256(submission.read(n)).digest() == hashlib.sha256((SRC / 'output/pdf' / Path(n).name).read_bytes()).digest() for n in names if n.endswith('.pdf')),
    }
print(json.dumps(results, ensure_ascii=False, indent=2))
(ROOT / '02_검토자료/source_audit.json').write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding='utf-8')
