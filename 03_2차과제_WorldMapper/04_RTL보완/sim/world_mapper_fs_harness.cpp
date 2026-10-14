// Verilator harness for the frame-synchronous revision of dvs_world_mapper_top.
//
// Streams a big-endian DELTA word file back-to-back and plays the host: when
// the DUT reports frame_start for global frame G it writes the orientation of
// frame G+1 (tag (G+1) mod 256) through cfg_wr_*, optionally after a delay or
// skipping every K-th frame.  Like a real host it sends the newest orientation
// that is ready (computed host_delay cycles after its frame_start); older
// ready ones that never got out are superseded.  The orientation of the first
// frame is written
// before the stream starts.  A reference model of orientation_frame_sync runs
// alongside and is compared with cfg_active_frame / cfg_miss_count /
// cfg_late_count after every frame start.  The orientation actually applied
// to each frame is written to --applied so the Python model can map the same
// events, and every memory request is written to --out.

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <fstream>
#include <memory>
#include <random>
#include <sstream>
#include <string>
#include <vector>

#include "Vdvs_world_mapper_top.h"
#include "verilated.h"

namespace {

struct CfgRow {
    int16_t cos_q14;
    int16_t sin_q14;
    uint16_t world_cx;
    uint16_t world_cy;
};

std::vector<uint32_t> read_words(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) {
        std::fprintf(stderr, "cannot open %s\n", path.c_str());
        std::exit(2);
    }
    std::vector<unsigned char> bytes((std::istreambuf_iterator<char>(in)), {});
    std::vector<uint32_t> words(bytes.size() / 4);
    for (size_t i = 0; i < words.size(); ++i) {
        words[i] = (uint32_t(bytes[4 * i]) << 24) | (uint32_t(bytes[4 * i + 1]) << 16) |
                   (uint32_t(bytes[4 * i + 2]) << 8) | uint32_t(bytes[4 * i + 3]);
    }
    return words;
}

std::vector<CfgRow> read_cfg(const std::string& path, long* first_gframe) {
    std::vector<CfgRow> rows;
    std::ifstream in(path);
    if (!in) {
        std::fprintf(stderr, "cannot open %s\n", path.c_str());
        std::exit(2);
    }
    std::string line;
    std::getline(in, line);
    long expected = 0;
    while (std::getline(in, line)) {
        if (line.empty()) continue;
        std::stringstream ss(line);
        std::string field;
        long v[5];
        for (long& value : v) {
            std::getline(ss, field, ',');
            value = std::strtol(field.c_str(), nullptr, 10);
        }
        if (rows.empty()) {
            *first_gframe = v[0];
            expected = v[0];
        }
        if (v[0] != expected++) {
            std::fprintf(stderr, "cfg gframe must be consecutive\n");
            std::exit(2);
        }
        rows.push_back({int16_t(v[1]), int16_t(v[2]), uint16_t(v[3]), uint16_t(v[4])});
    }
    return rows;
}

bool is_column(uint32_t w) { return !(w >> 31) && ((w >> 26) & 0x3F) == 1; }

// Reference model of orientation_frame_sync, in global frame numbers.
struct RefSync {
    bool pending = false;
    int tag = 0;
    long pending_global = -1;
    bool started = false;
    long active_global = -1;  // -1: reset orientation
    int active_tag = 0;
    int miss = 0;
    int late = 0;

    // Called with the state before the edge.  The apply uses the entry that
    // was pending before the edge; a write on the same edge becomes the next
    // pending entry, and a write always replaces an unapplied one.
    void edge(bool frame_start, int frame8, bool write, int write_tag, long write_global) {
        if (frame_start) {
            const int ahead = (tag - frame8) & 0xFF;
            const bool future = ahead != 0 && ahead < 128;
            if (pending && (!started || !future)) {
                if (started && tag != frame8 && late < 255) ++late;
                active_global = pending_global;
                active_tag = tag;
                pending = false;
            } else if (miss < 255) {
                ++miss;
            }
            started = true;
        }
        if (write) {
            pending = true;
            tag = write_tag;
            pending_global = write_global;
        }
    }
};

struct Write {
    long target;
    uint64_t due;
};

}  // namespace

int main(int argc, char** argv) {
    std::string words_path, cfg_path, out_path, applied_path;
    double stall = 0.0;
    unsigned seed = 1;
    long host_delay = 0;
    long drop_every = 0;
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        auto next = [&]() -> std::string { return (i + 1 < argc) ? argv[++i] : ""; };
        if (arg == "--words") words_path = next();
        else if (arg == "--cfg") cfg_path = next();
        else if (arg == "--out") out_path = next();
        else if (arg == "--applied") applied_path = next();
        else if (arg == "--stall") stall = std::atof(next().c_str());
        else if (arg == "--seed") seed = unsigned(std::atoi(next().c_str()));
        else if (arg == "--host-delay") host_delay = std::atol(next().c_str());
        else if (arg == "--drop-every") drop_every = std::atol(next().c_str());
    }
    if (words_path.empty() || cfg_path.empty()) {
        std::fprintf(stderr,
                     "usage: %s --words stream.dvs --cfg cfg.csv [--out out.u32] "
                     "[--applied applied.csv] [--stall p] [--seed n] [--host-delay cycles] "
                     "[--drop-every k]\n", argv[0]);
        return 2;
    }

    const std::vector<uint32_t> words = read_words(words_path);
    long cfg_base = 0;
    const std::vector<CfgRow> cfg = read_cfg(cfg_path, &cfg_base);
    auto cfg_at = [&](long g) -> const CfgRow& {
        long index = g - cfg_base;
        if (index < 0) index = 0;
        if (index >= long(cfg.size())) index = long(cfg.size()) - 1;
        return cfg[size_t(index)];
    };

    long first_global = cfg_base;
    for (uint32_t w : words) {
        if (is_column(w)) {
            first_global = long((w >> 11) & 0xFF);
            break;
        }
    }

    auto contextp = std::make_unique<VerilatedContext>();
    contextp->commandArgs(argc, argv);
    auto top = std::make_unique<Vdvs_world_mapper_top>(contextp.get());
    std::FILE* out = out_path.empty() ? nullptr : std::fopen(out_path.c_str(), "wb");
    std::FILE* applied = applied_path.empty() ? nullptr : std::fopen(applied_path.c_str(), "w");
    if (applied) std::fprintf(applied, "gframe,applied_gframe\n");
    std::mt19937_64 rng(seed);
    std::uniform_real_distribution<double> uni(0.0, 1.0);

    auto tick = [&]() {
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    };
    auto drive_write = [&](bool valid, long target) {
        top->cfg_wr_valid = valid ? 1 : 0;
        const CfgRow& c = cfg_at(valid ? target : cfg_base);
        top->cfg_wr_frame = uint8_t(target & 0xFF);
        top->cfg_wr_cos_q14 = uint16_t(c.cos_q14);
        top->cfg_wr_sin_q14 = uint16_t(c.sin_q14);
        top->cfg_wr_world_cx = c.world_cx;
        top->cfg_wr_world_cy = c.world_cy;
    };

    top->clk = 0;
    top->rst_n = 0;
    top->pkt_valid = 0;
    top->pkt_data = 0;
    top->mem_ready = 1;
    drive_write(false, 0);
    top->eval();
    for (int i = 0; i < 5; ++i) tick();
    top->rst_n = 1;
    top->eval();

    RefSync ref;
    std::deque<Write> writes;
    writes.push_back({first_global, 0});  // first frame, before the stream
    bool streaming = false;

    size_t next_word = 0;
    long global = first_global;
    int last_frame8 = -1;
    uint64_t cycles = 0, outputs = 0, last_output_cycle = 0, frame_starts = 0;
    uint64_t policy_errors = 0, idle_tail = 0;
    bool check_pending = false;
    long check_global = 0;

    while (true) {
        const bool have_word = streaming && next_word < words.size();
        top->pkt_valid = have_word ? 1 : 0;
        top->pkt_data = have_word ? words[next_word] : 0;
        top->mem_ready = (stall > 0.0 && uni(rng) < stall) ? 0 : 1;
        // Host: send the newest orientation that is ready; older ready ones
        // are superseded (ready times are monotonic, so they form a prefix).
        while (writes.size() >= 2 && writes[1].due <= cycles) writes.pop_front();
        const bool write_due = !writes.empty() && writes.front().due <= cycles;
        drive_write(write_due, write_due ? writes.front().target : 0);
        top->eval();

        const bool pkt_fire = top->pkt_valid && top->pkt_ready;
        const bool wr_fire = top->cfg_wr_valid && top->cfg_wr_ready;
        const bool mem_fire = top->mem_valid && top->mem_ready;
        bool new_frame = false;
        int frame8 = 0;
        if (pkt_fire && is_column(words[next_word])) {
            frame8 = int((words[next_word] >> 11) & 0xFF);
            new_frame = (last_frame8 < 0) || (frame8 != last_frame8);
        }
        if (mem_fire) {
            const uint32_t packed = (uint32_t(top->mem_frame) << 24) |
                                    (uint32_t(top->mem_polarity & 1) << 23) |
                                    (uint32_t(top->mem_world_y & 0x7FF) << 12) |
                                    uint32_t(top->mem_world_x & 0xFFF);
            if (out) std::fwrite(&packed, sizeof(packed), 1, out);
            ++outputs;
            last_output_cycle = cycles + 1;
        }
        // Host side: the DUT's registered frame_start is visible one cycle
        // after the frame begins; schedule the next orientation from it.  The
        // reference is compared before it consumes this cycle's inputs.
        if (top->frame_start) {
            if (!check_pending) {
                std::fprintf(stderr, "frame_start output without a frame start\n");
                ++policy_errors;
            }
            const long target = check_global + 1;
            const bool drop = drop_every > 0 && ((target - first_global) % drop_every) == 0;
            // The orientation of G+1 becomes ready host_delay cycles later.
            if (!drop) writes.push_back({target, cycles + uint64_t(host_delay)});
            // Compare the DUT policy state with the reference.
            const int dut_active = top->cfg_active_frame;
            const int ref_active = ref.active_tag;
            if (dut_active != ref_active || top->cfg_miss_count != ref.miss ||
                top->cfg_late_count != ref.late || top->frame_id != (check_global & 0xFF)) {
                if (policy_errors < 10)
                    std::fprintf(stderr,
                                 "policy mismatch at frame %ld: active %d/%d miss %d/%d late %d/%d\n",
                                 check_global, dut_active, ref_active, top->cfg_miss_count,
                                 ref.miss, top->cfg_late_count, ref.late);
                ++policy_errors;
            }
            if (applied) std::fprintf(applied, "%ld,%ld\n", check_global, ref.active_global);
            check_pending = false;
        }
        const long write_target = wr_fire ? writes.front().target : 0;
        ref.edge(new_frame, frame8, wr_fire, int(write_target & 0xFF), write_target);

        tick();
        ++cycles;

        if (wr_fire) {
            writes.pop_front();
            streaming = true;  // the first orientation is in; start the stream
        }
        if (pkt_fire) {
            const uint32_t w = words[next_word++];
            if (is_column(w)) {
                const int f8 = int((w >> 11) & 0xFF);
                if (last_frame8 >= 0) global += (f8 - last_frame8 + 256) % 256;
                if (new_frame) {
                    ++frame_starts;
                    check_pending = true;
                    check_global = global;
                }
                last_frame8 = f8;
            }
        }
        if (streaming && next_word >= words.size()) {
            idle_tail = (top->mem_valid || !top->pkt_ready) ? 0 : idle_tail + 1;
            if (idle_tail > 16) break;
        }
        if (cycles > 50ull * words.size() + 1000000ull) {
            std::fprintf(stderr, "harness timeout\n");
            return 1;
        }
    }
    top->final();
    if (out) std::fclose(out);
    if (applied) std::fclose(applied);

    const double events = double(top->decoded_event_count);
    std::printf("RTL_WORLDMAP words=%zu packets=%u decoded=%u mapped=%u dropped=%u "
                "format_errors=%u outputs=%llu\n",
                words.size(), top->packet_count, top->decoded_event_count,
                top->mapped_event_count, top->dropped_event_count, top->format_error_count,
                (unsigned long long)outputs);
    std::printf("RTL_CYCLES cycles_to_last_output=%llu events_per_cycle=%.4f "
                "mevents_per_s_at_200MHz=%.2f\n",
                (unsigned long long)last_output_cycle, events / double(last_output_cycle),
                200.0 * events / double(last_output_cycle));
    std::printf("FRAME_SYNC frame_starts=%llu miss=%u late=%u ref_miss=%d ref_late=%d "
                "policy_errors=%llu host_delay=%ld drop_every=%ld\n",
                (unsigned long long)frame_starts, top->cfg_miss_count, top->cfg_late_count,
                ref.miss, ref.late, (unsigned long long)policy_errors, host_delay, drop_every);
    return (top->packet_count == words.size() && policy_errors == 0) ? 0 : 1;
}
