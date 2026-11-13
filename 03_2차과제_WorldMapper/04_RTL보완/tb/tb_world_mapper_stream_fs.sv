`timescale 1ns/1ps

// Streaming testbench for the frame-synchronous revision (RTL or post-route).
//
// Plusargs (same as ../../03_월드맵/sim/tb_world_mapper_stream.sv, plus host)
//   +WORDS=<file.dvs>    raw big-endian DELTA words (read with $fread)
//   +CFG=<file.hex>      per-frame orientation table, one 64-bit row per frame:
//                        {cos_q14[15:0], sin_q14[15:0], world_cx[15:0], world_cy[15:0]}
//   +CFG_FIRST=<n>       global frame number of the first table row
//   +CFG_ROWS=<n>        number of table rows
//   +OUT=<file.hex>      every memory request as {frame, pol, y, x} hex
//   +APPLIED=<file.csv>  per frame, the global frame whose orientation was applied
//   +STALL=<0..100>      mem_ready=0 probability in percent (default 0)
//   +SEED=<n>            random seed for the stalls
//   +HOST_DELAY=<n>      cycles from frame_start until the host's next orientation
//                        is ready (default 0)
//
// The bench plays the host: it writes the first frame's orientation before the
// stream, and after frame_start for global frame G it writes the orientation
// of G+1 (tag (G+1) mod 256) once ready, always sending the newest ready one.
// I/O timing follows constraints.sdc (5 ns clock, 0.5 ns input and output
// delay): inputs change 0.5 ns after the rising edge and outputs are sampled
// 0.5 ns before the next one, so the bench also runs on a post-route netlist
// with SDF.  X on a handshake or on a written output, or 200,000 cycles without
// progress, stops the run.  Compare the output with
// ../../03_월드맵/scripts/compare_stream_out.py compare --design frame_sync.
module tb_world_mapper_stream_fs;
    localparam integer MAX_CFG = 8192;
    localparam integer MAX_JOBS = 64;
    localparam real IN_DELAY = 0.5;      // ns after the rising edge
    localparam real SAMPLE_AT = 4.5;     // ns after the rising edge
    localparam integer STUCK_CYCLES = 200000;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg pkt_valid = 1'b0;
    wire pkt_ready;
    reg [31:0] pkt_data = 32'd0;
    reg cfg_wr_valid = 1'b0;
    wire cfg_wr_ready;
    reg [7:0] cfg_wr_frame = 8'd0;
    reg signed [15:0] cfg_wr_cos_q14 = 16'sd0;
    reg signed [15:0] cfg_wr_sin_q14 = 16'sd0;
    reg [11:0] cfg_wr_world_cx = 12'd0;
    reg [10:0] cfg_wr_world_cy = 11'd0;
    wire frame_start;
    wire [7:0] frame_id;
    wire [7:0] cfg_active_frame;
    wire [7:0] cfg_miss_count;
    wire [7:0] cfg_late_count;
    wire mem_valid;
    reg mem_ready = 1'b1;
    wire [22:0] mem_addr;
    wire [11:0] mem_world_x;
    wire [10:0] mem_world_y;
    wire mem_polarity;
    wire [7:0] mem_frame;
    wire [31:0] packet_count;
    wire [31:0] decoded_event_count;
    wire [31:0] mapped_event_count;
    wire [31:0] dropped_event_count;
    wire [31:0] format_error_count;

    dvs_world_mapper_top dut (
        .clk(clk), .rst_n(rst_n),
        .pkt_valid(pkt_valid), .pkt_ready(pkt_ready), .pkt_data(pkt_data),
        .cfg_wr_valid(cfg_wr_valid), .cfg_wr_ready(cfg_wr_ready),
        .cfg_wr_frame(cfg_wr_frame), .cfg_wr_cos_q14(cfg_wr_cos_q14),
        .cfg_wr_sin_q14(cfg_wr_sin_q14), .cfg_wr_world_cx(cfg_wr_world_cx),
        .cfg_wr_world_cy(cfg_wr_world_cy),
        .frame_start(frame_start), .frame_id(frame_id),
        .cfg_active_frame(cfg_active_frame), .cfg_miss_count(cfg_miss_count),
        .cfg_late_count(cfg_late_count),
        .mem_valid(mem_valid), .mem_ready(mem_ready), .mem_addr(mem_addr),
        .mem_world_x(mem_world_x), .mem_world_y(mem_world_y),
        .mem_polarity(mem_polarity), .mem_frame(mem_frame),
        .packet_count(packet_count), .decoded_event_count(decoded_event_count),
        .mapped_event_count(mapped_event_count),
        .dropped_event_count(dropped_event_count),
        .format_error_count(format_error_count)
    );

    // The clock starts once the asynchronous reset has settled the netlist, so
    // a gate-level run does not flag the time-zero X settling against the
    // first clock edge.
    initial begin
        #20;
        forever #2.5 clk = ~clk;
    end

    reg [63:0] cfg_table [0:MAX_CFG-1];
    integer cfg_rows = 0;
    integer cfg_first = 0;
    integer stall_pct = 0;
    integer seed = 1;
    integer host_delay = 0;
    integer fd_words, fd_out, fd_applied, n_read, ignore;
    reg [31:0] next_word;
    reg have_word;
    reg streaming = 1'b0;
    reg pkt_fire, mem_fire, wr_fire;
    string words_path, cfg_path, out_path, applied_path;
    longint unsigned cycles = 0, outputs = 0, last_output_cycle = 0, last_progress = 0;
    integer idle_tail = 0;
    integer x_outputs = 0;

    // Host state, in global frame numbers.
    integer first_global = 0;
    integer frame_global = 0;     // global frame of the last frame_start seen
    integer last_frame8 = -1;
    integer tag_global [0:255];   // global frame last written with each tag
    integer job_target [0:MAX_JOBS-1];
    longint unsigned job_ready [0:MAX_JOBS-1];
    integer job_head = 0, job_tail = 0;
    integer i, row, applied_global, frame_starts = 0;

    task automatic load_row(input integer target);
        begin
            row = target - cfg_first;
            if (row < 0) row = 0;
            if (row >= cfg_rows) row = cfg_rows - 1;
            cfg_wr_frame = target[7:0];
            cfg_wr_cos_q14 = cfg_table[row][63:48];
            cfg_wr_sin_q14 = cfg_table[row][47:32];
            cfg_wr_world_cx = cfg_table[row][27:16];
            cfg_wr_world_cy = cfg_table[row][10:0];
        end
    endtask

    task automatic fetch_word;
        begin
            n_read = $fread(next_word, fd_words);
            have_word = (n_read == 4);
        end
    endtask

    task automatic find_first_frame;
        integer fd, n;
        reg [31:0] w;
        begin
            fd = $fopen(words_path, "rb");
            n = 4;
            while (n == 4) begin
                n = $fread(w, fd);
                if (n == 4 && !w[31] && w[31:26] == 6'd1) begin
                    first_global = w[18:11];
                    n = 0;
                end
            end
            $fclose(fd);
        end
    endtask

    initial begin
        if (!$value$plusargs("WORDS=%s", words_path)) $fatal(1, "+WORDS=<file.dvs> required");
        if (!$value$plusargs("CFG=%s", cfg_path)) $fatal(1, "+CFG=<table.hex> required");
        if (!$value$plusargs("CFG_FIRST=%d", cfg_first)) $fatal(1, "+CFG_FIRST required");
        if (!$value$plusargs("CFG_ROWS=%d", cfg_rows)) $fatal(1, "+CFG_ROWS required");
        if (!$value$plusargs("OUT=%s", out_path)) out_path = "stream_out.hex";
        if (!$value$plusargs("APPLIED=%s", applied_path)) applied_path = "stream_applied.csv";
        ignore = $value$plusargs("STALL=%d", stall_pct);
        ignore = $value$plusargs("SEED=%d", seed);
        ignore = $value$plusargs("HOST_DELAY=%d", host_delay);
        if (cfg_rows > MAX_CFG) $fatal(1, "cfg table larger than MAX_CFG");
        $readmemh(cfg_path, cfg_table, 0, cfg_rows - 1);
        for (i = 0; i < 256; i = i + 1) tag_global[i] = -1;
        find_first_frame();
        fd_words = $fopen(words_path, "rb");
        fd_out = $fopen(out_path, "w");
        fd_applied = $fopen(applied_path, "w");
        if (fd_words == 0 || fd_out == 0 || fd_applied == 0) $fatal(1, "cannot open files");
        $fwrite(fd_applied, "gframe,applied_gframe\n");
        fetch_word();
        // The first frame's orientation is sent before the stream starts.
        job_target[0] = first_global;
        job_ready[0] = 0;
        job_tail = 1;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        @(posedge clk);

        forever begin
            #(IN_DELAY);
            // Newest ready job wins; older ready ones are superseded.
            while ((job_tail - job_head) >= 2 && job_ready[(job_head + 1) % MAX_JOBS] <= cycles)
                job_head = job_head + 1;
            cfg_wr_valid = (job_tail > job_head) && (job_ready[job_head % MAX_JOBS] <= cycles);
            if (cfg_wr_valid) load_row(job_target[job_head % MAX_JOBS]);
            pkt_valid = streaming && have_word;
            pkt_data = pkt_valid ? next_word : 32'd0;
            mem_ready = (stall_pct > 0) ? ((($random(seed) & 32'h7fffffff) % 100) >= stall_pct) : 1'b1;
            #(SAMPLE_AT - IN_DELAY);
            if ((^{pkt_ready, cfg_wr_ready, mem_valid, frame_start}) === 1'bx)
                $fatal(1, "X on a handshake output at cycle %0d", cycles);
            pkt_fire = pkt_valid && pkt_ready;
            wr_fire = cfg_wr_valid && cfg_wr_ready;
            mem_fire = mem_valid && mem_ready;
            if (mem_fire) begin
                $fwrite(fd_out, "%08x\n", {mem_frame, mem_polarity, mem_world_y, mem_world_x});
                if ((^{mem_frame, mem_polarity, mem_world_y, mem_world_x}) === 1'bx) begin
                    if (x_outputs < 5) $display("STREAM_TB_X output %0d cycle %0d", outputs, cycles);
                    x_outputs = x_outputs + 1;
                end else if (mem_addr !== {mem_world_y, mem_world_x}) begin
                    $fatal(1, "mem_addr != {y,x}");
                end
                outputs = outputs + 1;
            end
            // Registered frame_start: the frame began on the previous edge and
            // the orientation it uses is already in cfg_active_frame.
            if (frame_start) begin
                if (last_frame8 < 0) frame_global = first_global;
                else frame_global = frame_global + ((frame_id - last_frame8 + 256) % 256);
                last_frame8 = frame_id;
                frame_starts = frame_starts + 1;
                applied_global = tag_global[cfg_active_frame];
                $fwrite(fd_applied, "%0d,%0d\n", frame_global, applied_global);
                if ((job_tail - job_head) >= MAX_JOBS) $fatal(1, "host job queue overflow");
                job_target[job_tail % MAX_JOBS] = frame_global + 1;
                job_ready[job_tail % MAX_JOBS] = cycles + host_delay;
                job_tail = job_tail + 1;
            end
            @(posedge clk);
            cycles = cycles + 1;
            if (mem_fire) last_output_cycle = cycles;
            if (mem_fire || pkt_fire) last_progress = cycles;
            if (cycles - last_progress > STUCK_CYCLES)
                $fatal(1, "no progress for %0d cycles (outputs=%0d)", STUCK_CYCLES, outputs);
            if (wr_fire) begin
                tag_global[cfg_wr_frame] = job_target[job_head % MAX_JOBS];
                job_head = job_head + 1;
                streaming = 1'b1;
            end
            if (pkt_fire) fetch_word();
            if (streaming && !have_word) begin
                idle_tail = (mem_valid || !pkt_ready) ? 0 : idle_tail + 1;
                if (idle_tail > 16) begin
                    $fclose(fd_out);
                    $fclose(fd_applied);
                    $display("STREAM_TB packets=%0d decoded=%0d mapped=%0d dropped=%0d format_errors=%0d outputs=%0d",
                             packet_count, decoded_event_count, mapped_event_count,
                             dropped_event_count, format_error_count, outputs);
                    $display("STREAM_TB_FRAME_SYNC frame_starts=%0d miss=%0d late=%0d",
                             frame_starts, cfg_miss_count, cfg_late_count);
                    $display("STREAM_TB_CYCLES cycles_to_last_output=%0d", last_output_cycle);
                    $display("STREAM_TB_X_OUTPUTS %0d", x_outputs);
                    $display("STREAM_TB_DONE");
                    $finish;
                end
            end
        end
    end
endmodule
