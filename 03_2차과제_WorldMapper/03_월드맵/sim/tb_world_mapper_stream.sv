`timescale 1ns/1ps

// Streaming testbench for dvs_world_mapper_top (RTL or post-route netlist).
//
// Plusargs
//   +WORDS=<file.dvs>   raw big-endian DELTA words (read with $fread)
//   +CFG=<file.hex>     optional per-frame cfg table, one 64-bit word per frame:
//                       {cos_q14[15:0], sin_q14[15:0], world_cx[15:0], world_cy[15:0]}
//   +CFG_FIRST=<n>      global frame number of the first table row
//   +CFG_ROWS=<n>       number of table rows
//   +OUT=<file.hex>     every memory request as {frame, pol, y, x} hex
//   +STALL=<0..100>     mem_ready=0 probability in percent (default 0)
//   +SEED=<n>           random seed for the stalls
//
// Inputs change on the falling edge and every handshake is decided 1 ns later,
// before the rising edge, so the bench is race free and also works with a
// post-route netlist and SDF.  Packets are presented back-to-back.  The cfg
// row follows the global frame unwrapped from accepted COLUMN words; the
// decoder never emits an event on a cycle that accepts a packet, so this frame
// equals the frame of every event that samples the cfg ports.  The output file
// is compared offline with the bit-exact model (scripts/compare_stream_out.py).
module tb_world_mapper_stream;
    localparam integer MAX_CFG = 8192;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg pkt_valid = 1'b0;
    wire pkt_ready;
    reg [31:0] pkt_data = 32'd0;
    reg signed [15:0] cfg_cos_q14 = 16'sd16384;
    reg signed [15:0] cfg_sin_q14 = 16'sd0;
    reg [11:0] cfg_world_cx = 12'd2048;
    reg [10:0] cfg_world_cy = 11'd1024;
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
        .cfg_cos_q14(cfg_cos_q14), .cfg_sin_q14(cfg_sin_q14),
        .cfg_world_cx(cfg_world_cx), .cfg_world_cy(cfg_world_cy),
        .mem_valid(mem_valid), .mem_ready(mem_ready), .mem_addr(mem_addr),
        .mem_world_x(mem_world_x), .mem_world_y(mem_world_y),
        .mem_polarity(mem_polarity), .mem_frame(mem_frame),
        .packet_count(packet_count), .decoded_event_count(decoded_event_count),
        .mapped_event_count(mapped_event_count),
        .dropped_event_count(dropped_event_count),
        .format_error_count(format_error_count)
    );

    always #2.5 clk = ~clk;

    reg [63:0] cfg_table [0:MAX_CFG-1];
    integer cfg_rows = 0;
    integer cfg_first = 0;
    integer gframe = 0;
    integer last_frame8 = -1;
    integer frame8;
    integer stall_pct = 0;
    integer seed = 1;
    integer fd_words, fd_out, n_read, ignore;
    reg [31:0] next_word;
    reg have_word;
    reg pkt_fire, mem_fire;
    string words_path, cfg_path, out_path;
    longint unsigned cycles = 0, outputs = 0, last_output_cycle = 0;
    integer idle_tail = 0;

    task automatic apply_cfg;
        integer row;
        begin
            if (cfg_rows > 0) begin
                row = gframe - cfg_first;
                if (row < 0) row = 0;
                if (row >= cfg_rows) row = cfg_rows - 1;
                cfg_cos_q14 = cfg_table[row][63:48];
                cfg_sin_q14 = cfg_table[row][47:32];
                cfg_world_cx = cfg_table[row][27:16];
                cfg_world_cy = cfg_table[row][10:0];
            end
        end
    endtask

    task automatic fetch_word;
        begin
            n_read = $fread(next_word, fd_words);
            have_word = (n_read == 4);
        end
    endtask

    // The first COLUMN frame is the unwrapping base (same rule as the model).
    task automatic find_first_frame;
        integer fd, n;
        reg [31:0] w;
        begin
            fd = $fopen(words_path, "rb");
            n = 4;
            while (n == 4) begin
                n = $fread(w, fd);
                if (n == 4 && !w[31] && w[31:26] == 6'd1) begin
                    gframe = w[18:11];
                    n = 0;
                end
            end
            $fclose(fd);
        end
    endtask

    initial begin
        if (!$value$plusargs("WORDS=%s", words_path)) $fatal(1, "+WORDS=<file.dvs> required");
        if (!$value$plusargs("OUT=%s", out_path)) out_path = "stream_out.hex";
        ignore = $value$plusargs("STALL=%d", stall_pct);
        ignore = $value$plusargs("SEED=%d", seed);
        if ($value$plusargs("CFG=%s", cfg_path)) begin
            if (!$value$plusargs("CFG_FIRST=%d", cfg_first)) $fatal(1, "+CFG_FIRST required");
            if (!$value$plusargs("CFG_ROWS=%d", cfg_rows)) $fatal(1, "+CFG_ROWS required");
            if (cfg_rows > MAX_CFG) $fatal(1, "cfg table larger than MAX_CFG");
            $readmemh(cfg_path, cfg_table, 0, cfg_rows - 1);
        end
        find_first_frame();
        apply_cfg();
        fd_words = $fopen(words_path, "rb");
        fd_out = $fopen(out_path, "w");
        if (fd_words == 0 || fd_out == 0) $fatal(1, "cannot open stream files");
        fetch_word();

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        forever begin
            @(negedge clk);
            pkt_valid = have_word;
            pkt_data = have_word ? next_word : 32'd0;
            mem_ready = (stall_pct > 0) ? ((($random(seed) & 32'h7fffffff) % 100) >= stall_pct) : 1'b1;
            apply_cfg();
            #1;
            pkt_fire = pkt_valid && pkt_ready;
            mem_fire = mem_valid && mem_ready;
            if (mem_fire) begin
                $fwrite(fd_out, "%08x\n", {mem_frame, mem_polarity, mem_world_y, mem_world_x});
                if (mem_addr !== {mem_world_y, mem_world_x}) $fatal(1, "mem_addr != {y,x}");
                outputs = outputs + 1;
            end
            @(posedge clk);
            cycles = cycles + 1;
            if (mem_fire) last_output_cycle = cycles;
            if (pkt_fire) begin
                if (!next_word[31] && next_word[31:26] == 6'd1) begin
                    frame8 = next_word[18:11];
                    if (last_frame8 >= 0) gframe = gframe + ((frame8 - last_frame8 + 256) % 256);
                    last_frame8 = frame8;
                end
                fetch_word();
            end
            if (!have_word) begin
                idle_tail = (mem_valid || !pkt_ready) ? 0 : idle_tail + 1;
                if (idle_tail > 16) begin
                    $fclose(fd_out);
                    $display("STREAM_TB packets=%0d decoded=%0d mapped=%0d dropped=%0d format_errors=%0d outputs=%0d",
                             packet_count, decoded_event_count, mapped_event_count,
                             dropped_event_count, format_error_count, outputs);
                    $display("STREAM_TB_CYCLES cycles_to_last_output=%0d", last_output_cycle);
                    $display("STREAM_TB_DONE");
                    $finish;
                end
            end
        end
    end
endmodule
