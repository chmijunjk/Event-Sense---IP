// Verilator harness for dvs_world_mapper_top.
//
// Streams a big-endian DELTA word file back-to-back (pkt_valid held high),
// applies a per-frame orientation table, optionally stalls mem_ready at
// random, and records every memory request.  The table is indexed by the
// global frame unwrapped from accepted COLUMN words.  An event enters the
// mapper only while the decoder masks are non-empty, i.e. never on a cycle
// that accepts a packet, so the frame tracked on the input side is exactly
// the decoder's current_frame for every event that samples the cfg ports.

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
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

// CSV columns: gframe,cos_q14,sin_q14,world_cx,world_cy[,...]
std::vector<CfgRow> read_cfg(const std::string& path, long* first_gframe) {
    std::vector<CfgRow> rows;
    std::ifstream in(path);
    if (!in) {
        std::fprintf(stderr, "cannot open %s\n", path.c_str());
        std::exit(2);
    }
    std::string line;
    std::getline(in, line);  // header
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

}  // namespace

int main(int argc, char** argv) {
    std::string words_path, cfg_path, out_path, map_path;
    double stall = 0.0;
    unsigned seed = 1;
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        auto next = [&]() -> std::string { return (i + 1 < argc) ? argv[++i] : ""; };
        if (arg == "--words") words_path = next();
        else if (arg == "--cfg") cfg_path = next();
        else if (arg == "--out") out_path = next();
        else if (arg == "--map") map_path = next();
        else if (arg == "--stall") stall = std::atof(next().c_str());
        else if (arg == "--seed") seed = unsigned(std::atoi(next().c_str()));
    }
    if (words_path.empty()) {
        std::fprintf(stderr,
                     "usage: %s --words stream.dvs [--cfg cfg.csv] [--out out.u32] "
                     "[--map map.u32] [--stall p] [--seed n]\n", argv[0]);
        return 2;
    }

    const std::vector<uint32_t> words = read_words(words_path);
    long cfg_base = 0;
    std::vector<CfgRow> cfg;
    if (!cfg_path.empty()) cfg = read_cfg(cfg_path, &cfg_base);
    if (cfg.empty()) cfg.push_back({16384, 0, 2048, 1024});

    // Same unwrapping rule as delta_stream.py: the first COLUMN frame is the
    // base, and words before it use the first frame's orientation.
    long gframe = cfg_base;
    int last_frame8 = -1;
    for (uint32_t w : words) {
        if (!(w >> 31) && ((w >> 26) & 0x3F) == 1) {
            gframe = long((w >> 11) & 0xFF);
            break;
        }
    }
    auto cfg_at = [&](long g) -> const CfgRow& {
        long index = g - cfg_base;
        if (index < 0) index = 0;
        if (index >= long(cfg.size())) index = long(cfg.size()) - 1;
        return cfg[size_t(index)];
    };

    auto contextp = std::make_unique<VerilatedContext>();
    contextp->commandArgs(argc, argv);
    auto top = std::make_unique<Vdvs_world_mapper_top>(contextp.get());

    std::FILE* out = out_path.empty() ? nullptr : std::fopen(out_path.c_str(), "wb");
    std::vector<uint32_t> world_on, world_off;
    if (!map_path.empty()) {
        world_on.assign(size_t(4096) * 2048, 0);
        world_off.assign(size_t(4096) * 2048, 0);
    }
    std::mt19937_64 rng(seed);
    std::uniform_real_distribution<double> uni(0.0, 1.0);

    auto tick = [&]() {
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    };

    top->clk = 0;
    top->rst_n = 0;
    top->pkt_valid = 0;
    top->pkt_data = 0;
    top->mem_ready = 1;
    const CfgRow& c0 = cfg_at(gframe);
    top->cfg_cos_q14 = uint16_t(c0.cos_q14);
    top->cfg_sin_q14 = uint16_t(c0.sin_q14);
    top->cfg_world_cx = c0.world_cx;
    top->cfg_world_cy = c0.world_cy;
    top->eval();
    for (int i = 0; i < 5; ++i) tick();
    top->rst_n = 1;
    top->eval();

    size_t next_word = 0;
    uint64_t cycles = 0, outputs = 0, stall_cycles = 0, idle_tail = 0;
    uint64_t fnv = 1469598103934665603ULL;
    uint64_t last_output_cycle = 0;
    while (true) {
        const bool have_word = next_word < words.size();
        top->pkt_valid = have_word ? 1 : 0;
        top->pkt_data = have_word ? words[next_word] : 0;
        top->mem_ready = (stall > 0.0 && uni(rng) < stall) ? 0 : 1;
        const CfgRow& c = cfg_at(gframe);
        top->cfg_cos_q14 = uint16_t(c.cos_q14);
        top->cfg_sin_q14 = uint16_t(c.sin_q14);
        top->cfg_world_cx = c.world_cx;
        top->cfg_world_cy = c.world_cy;
        top->eval();

        const bool pkt_fire = top->pkt_valid && top->pkt_ready;
        const bool mem_fire = top->mem_valid && top->mem_ready;
        if (top->mem_valid && !top->mem_ready) ++stall_cycles;
        if (mem_fire) {
            const uint32_t packed = (uint32_t(top->mem_frame) << 24) |
                                    (uint32_t(top->mem_polarity & 1) << 23) |
                                    (uint32_t(top->mem_world_y & 0x7FF) << 12) |
                                    uint32_t(top->mem_world_x & 0xFFF);
            if (top->mem_addr != ((uint32_t(top->mem_world_y) << 12) | top->mem_world_x)) {
                std::fprintf(stderr, "mem_addr does not match {y,x} at output %llu\n",
                             (unsigned long long)outputs);
                return 1;
            }
            if (out) std::fwrite(&packed, sizeof(packed), 1, out);
            for (int b = 0; b < 4; ++b) {
                fnv ^= (packed >> (8 * b)) & 0xFF;
                fnv *= 1099511628211ULL;
            }
            if (!world_on.empty()) {
                (top->mem_polarity ? world_on : world_off)[top->mem_addr]++;
            }
            ++outputs;
            last_output_cycle = cycles + 1;
        }

        tick();
        ++cycles;

        if (pkt_fire) {
            const uint32_t w = words[next_word++];
            if (!(w >> 31) && ((w >> 26) & 0x3F) == 1) {
                const int frame8 = int((w >> 11) & 0xFF);
                if (last_frame8 >= 0) gframe += (frame8 - last_frame8 + 256) % 256;
                last_frame8 = frame8;
            }
        }
        if (!have_word) {
            idle_tail = (top->mem_valid || !top->pkt_ready) ? 0 : idle_tail + 1;
            if (idle_tail > 16) break;
        }
    }
    top->final();
    if (out) std::fclose(out);

    if (!map_path.empty()) {
        std::FILE* m = std::fopen(map_path.c_str(), "wb");
        std::fwrite(world_on.data(), sizeof(uint32_t), world_on.size(), m);
        std::fwrite(world_off.data(), sizeof(uint32_t), world_off.size(), m);
        std::fclose(m);
    }

    const double events = double(top->decoded_event_count);
    std::printf("RTL_WORLDMAP words=%zu packets=%u decoded=%u mapped=%u dropped=%u "
                "format_errors=%u outputs=%llu\n",
                words.size(), top->packet_count, top->decoded_event_count,
                top->mapped_event_count, top->dropped_event_count, top->format_error_count,
                (unsigned long long)outputs);
    std::printf("RTL_CYCLES cycles_to_last_output=%llu stall_cycles=%llu "
                "events_per_cycle=%.4f mevents_per_s_at_200MHz=%.2f\n",
                (unsigned long long)last_output_cycle, (unsigned long long)stall_cycles,
                events / double(last_output_cycle), 200.0 * events / double(last_output_cycle));
    std::printf("RTL_STREAM_FNV1A64=%016llx\n", (unsigned long long)fnv);
    return (top->packet_count == words.size()) ? 0 : 1;
}
