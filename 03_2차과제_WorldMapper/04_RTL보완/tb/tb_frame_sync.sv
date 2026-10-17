`timescale 1ns/1ps

// Directed test of the frame-synchronous orientation update.
//
// Every frame carries one COLUMN and one SGROUP with a single ON event, and
// every orientation written by the host has its own world centre, so the
// output coordinate shows which orientation each event was mapped with.
// Timeline (frame: orientation used, reason)
//   orphan group before any COLUMN : reset orientation
//   10 : A  (written before the stream with a future tag 20; the first
//            frame after reset applies any pending tag)
//   11 : B  (tag 11, on time)
//   12 : C  (tag 12 written in the middle of frame 11; frame 11 keeps B)
//   13 : C  miss #1 (nothing written)
//   14 : D  late #1 (tag 13 written after frame 13 began)
//   15 : D  miss #2 (pending tag 16 is in the future)
//   16 : E  (tag 16, on time)
//   17 : F  (90 deg; written on the very edge that applies E to frame 16,
//            so it stays pending for frame 17)
//   18 : L  (a stale K tagged 17 is written during frame 17 and replaced by
//            L tagged 18 before frame 18 starts)
//   254: G, 255: H, 0: I (on time across the 8-bit wrap)
//   1  : J  late #2 (tag 0 written during frame 0, compared modulo 256)
//   2  : K  (90 deg, on time) while four events of frame 1 are stuck in the
//            mapper behind a stalled memory (stages 1-4 full)
//   3  : L  same, with frame 2's last event alone in stage 3
//   4  : M  same, with frame 3's last event alone in stage 2
//   5  : N  same, with frame 4's last event alone in stage 1
// mem_ready is held low across the 12/13 and 1/2..4/5 boundaries to check
// that a stalled pipeline does not mix orientations.  From 1/2 on the
// orientation changes at each boundary, so a mapper that read the new values
// for an old event in any stage would fail.
module tb_frame_sync;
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

    always #2.5 clk = ~clk;

    // Bit-exact copy of the mapper arithmetic.
    function automatic [22:0] map_xy(input integer x, input integer y, input integer c,
                                     input integer s, input integer cx, input integer cy);
        longint u, v, p, q, r, wx, wy;
        begin
            u = x - 480;
            v = y - 360;
            p = c * (u + v);
            q = (s - c) * u;
            r = (s + c) * v;
            wx = cx + ((p - r + 8192) >>> 14);
            wy = cy + ((p + q + 8192) >>> 14);
            map_xy = {wy[10:0], wx[11:0]};
        end
    endfunction

    reg [31:0] expected [0:63];
    integer n_expected = 0;
    integer n_checked = 0;
    integer frame_pulses = 0;
    integer errors = 0;

    task automatic expect_event(input integer x, input integer y, input integer frame,
                                input integer c, input integer s, input integer cx,
                                input integer cy);
        begin
            expected[n_expected] = {frame[7:0], 1'b1, map_xy(x, y, c, s, cx, cy)};
            n_expected = n_expected + 1;
        end
    endtask

    always @(posedge clk) begin
        if (rst_n && mem_valid && mem_ready) begin
            if ({mem_frame, mem_polarity, mem_addr} !== expected[n_checked]) begin
                $display("MISMATCH event %0d: got frame=%0d x=%0d y=%0d expected frame=%0d x=%0d y=%0d",
                         n_checked, mem_frame, mem_world_x, mem_world_y,
                         expected[n_checked][31:24], expected[n_checked][11:0],
                         expected[n_checked][22:12]);
                errors = errors + 1;
            end
            n_checked = n_checked + 1;
        end
        if (rst_n && frame_start)
            frame_pulses = frame_pulses + 1;
    end

    task automatic send(input [31:0] word);
        begin
            @(negedge clk);
            pkt_data = word;
            pkt_valid = 1'b1;
            #1;
            while (!pkt_ready) begin
                @(negedge clk);
                #1;
            end
            @(posedge clk);
            #1;
            pkt_valid = 1'b0;
        end
    endtask

    // One frame: COLUMN (frame, x) followed by one ON event at (x, 360).
    task automatic frame_packet(input integer frame, input integer x);
        begin
            send((32'd1 << 26) | ((frame & 255) << 11) | x);
            send(32'h8000_0000 | (32'd45 << 18) | 32'd1);
        end
    endtask

    task automatic host_write(input integer frame, input integer c, input integer s,
                              input integer cx, input integer cy);
        begin
            @(negedge clk);
            cfg_wr_valid = 1'b1;
            cfg_wr_frame = frame;
            cfg_wr_cos_q14 = c;
            cfg_wr_sin_q14 = s;
            cfg_wr_world_cx = cx;
            cfg_wr_world_cy = cy;
            #1;
            while (!cfg_wr_ready) begin
                @(negedge clk);
                #1;
            end
            @(posedge clk);
            #1;
            cfg_wr_valid = 1'b0;
        end
    endtask

    task automatic check_status(input integer active, input integer miss, input integer late,
                                input [8*24-1:0] where);
        begin
            repeat (2) @(posedge clk);
            if (cfg_active_frame !== active[7:0] || cfg_miss_count !== miss[7:0] ||
                cfg_late_count !== late[7:0]) begin
                $display("STATUS MISMATCH at %0s: active=%0d miss=%0d late=%0d expected %0d/%0d/%0d",
                         where, cfg_active_frame, cfg_miss_count, cfg_late_count, active, miss, late);
                errors = errors + 1;
            end
        end
    endtask

    localparam integer ONE = 16384;

    task automatic stall_memory(input integer cycles);
        begin
            @(negedge clk);
            mem_ready = 1'b0;
            repeat (cycles) @(negedge clk);
            mem_ready = 1'b1;
        end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // Orphan group before any COLUMN: decoder context is column 0, frame 0.
        expect_event(0, 360, 0, ONE, 0, 2048, 1024);
        send(32'h8000_0000 | (32'd45 << 18) | 32'd1);

        // Frame 10 takes A although its tag (20) is in the future: first frame rule.
        host_write(20, ONE, 0, 1000, 1000);
        expect_event(490, 360, 10, ONE, 0, 1000, 1000);
        frame_packet(10, 490);
        check_status(20, 0, 0, "frame 10");

        host_write(11, ONE, 0, 1100, 1000);
        expect_event(491, 360, 11, ONE, 0, 1100, 1000);
        frame_packet(11, 491);
        // C for frame 12 is written in the middle of frame 11 ...
        host_write(12, ONE, 0, 1200, 1000);
        // ... and the rest of frame 11 still uses B, including a second
        // COLUMN of the same frame (which must not count as a frame start).
        expect_event(491, 360, 11, ONE, 0, 1100, 1000);
        send(32'h8000_0000 | (32'd45 << 18) | 32'd1);
        expect_event(492, 360, 11, ONE, 0, 1100, 1000);
        send((32'd1 << 26) | (32'd11 << 11) | 32'd492);
        send(32'h8000_0000 | (32'd45 << 18) | 32'd1);

        expect_event(493, 360, 12, ONE, 0, 1200, 1000);
        frame_packet(12, 493);
        check_status(12, 0, 0, "frame 12");

        // Stall the memory side across the 12/13 boundary.
        fork
            begin
                @(negedge clk);
                mem_ready = 1'b0;
                repeat (12) @(negedge clk);
                mem_ready = 1'b1;
            end
            begin
                expect_event(493, 360, 12, ONE, 0, 1200, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'd1);
                // Frame 13: nothing written -> miss, keeps C.
                expect_event(495, 360, 13, ONE, 0, 1200, 1000);
                frame_packet(13, 495);
            end
        join
        check_status(12, 1, 0, "frame 13");

        // D tagged 13 arrives after frame 13 began -> applied late at frame 14.
        host_write(13, ONE, 0, 1400, 1000);
        expect_event(496, 360, 14, ONE, 0, 1400, 1000);
        frame_packet(14, 496);
        check_status(13, 1, 1, "frame 14");

        // E tagged 16 is in the future when frame 15 starts -> miss, keeps D.
        host_write(16, ONE, 0, 1600, 1000);
        expect_event(497, 360, 15, ONE, 0, 1400, 1000);
        frame_packet(15, 497);
        check_status(13, 2, 1, "frame 15");

        // F (90 deg) for frame 17 lands on the edge that applies E to frame 16.
        // Let the mapper drain first: a design that holds a new frame's
        // COLUMN while older events are in flight would otherwise accept it
        // after the write.
        repeat (4) @(posedge clk);
        fork
            host_write(17, 0, ONE, 1700, 1000);
            begin
                expect_event(498, 360, 16, ONE, 0, 1600, 1000);
                frame_packet(16, 498);
            end
        join
        check_status(16, 2, 1, "frame 16");
        expect_event(490, 360, 17, 0, ONE, 1700, 1000);
        frame_packet(17, 490);
        check_status(17, 2, 1, "frame 17");

        // A stale entry is replaced by a newer write before the frame starts.
        host_write(17, ONE, 0, 1750, 1000);
        host_write(18, ONE, 0, 1800, 1000);
        expect_event(491, 360, 18, ONE, 0, 1800, 1000);
        frame_packet(18, 491);
        check_status(18, 2, 1, "frame 18");

        // Across the 8-bit wrap.
        host_write(254, ONE, 0, 2540, 1000);
        expect_event(491, 360, 254, ONE, 0, 2540, 1000);
        frame_packet(254, 491);
        host_write(255, ONE, 0, 2550, 1000);
        expect_event(492, 360, 255, ONE, 0, 2550, 1000);
        frame_packet(255, 492);
        host_write(0, ONE, 0, 3000, 1000);
        expect_event(493, 360, 0, ONE, 0, 3000, 1000);
        frame_packet(0, 493);
        check_status(0, 2, 1, "frame 0");
        // Tag 0 written during frame 0 is late for frame 1 (0 - 1 = -1 mod 256).
        host_write(0, ONE, 0, 3100, 1000);
        expect_event(494, 360, 1, ONE, 0, 3100, 1000);
        frame_packet(1, 494);
        check_status(0, 2, 2, "frame 1");

        // K (90 deg) for frame 2 while frame 1's last events wait in the mapper:
        // an SGROUP with four ON events, memory stalled, then frame 2.
        host_write(2, 0, ONE, 3200, 1000);
        fork
            begin
                @(negedge clk);
                mem_ready = 1'b0;
                repeat (16) @(negedge clk);
                mem_ready = 1'b1;
            end
            begin
                expect_event(494, 360, 1, ONE, 0, 3100, 1000);
                expect_event(494, 361, 1, ONE, 0, 3100, 1000);
                expect_event(494, 362, 1, ONE, 0, 3100, 1000);
                expect_event(494, 363, 1, ONE, 0, 3100, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'h0F);
                expect_event(495, 360, 2, 0, ONE, 3200, 1000);
                frame_packet(2, 495);
            end
        join
        check_status(2, 2, 2, "frame 2");

        // L for frame 3; frame 2 ends with two events of one group, so the
        // stall leaves its last event alone in stage 3.
        repeat (8) @(posedge clk);
        host_write(3, ONE, 0, 3300, 1000);
        fork
            stall_memory(16);
            begin
                expect_event(495, 360, 2, 0, ONE, 3200, 1000);
                expect_event(495, 361, 2, 0, ONE, 3200, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'h03);
                expect_event(496, 360, 3, ONE, 0, 3300, 1000);
                frame_packet(3, 496);
            end
        join
        check_status(3, 2, 2, "frame 3");

        // M (90 deg) for frame 4; two one-event groups leave a bubble, so the
        // last event of frame 3 waits alone in stage 2.
        repeat (8) @(posedge clk);
        host_write(4, 0, ONE, 3400, 1000);
        fork
            stall_memory(16);
            begin
                expect_event(496, 360, 3, ONE, 0, 3300, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'h01);
                expect_event(496, 360, 3, ONE, 0, 3300, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'h01);
                expect_event(497, 360, 4, 0, ONE, 3400, 1000);
                frame_packet(4, 497);
            end
        join
        check_status(4, 2, 2, "frame 4");

        // N for frame 5; a same-frame COLUMN between two one-event groups
        // leaves two bubbles, so the last event of frame 4 waits in stage 1.
        repeat (8) @(posedge clk);
        host_write(5, ONE, 0, 3500, 1000);
        fork
            stall_memory(16);
            begin
                expect_event(497, 360, 4, 0, ONE, 3400, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'h01);
                send((32'd1 << 26) | (32'd4 << 11) | 32'd498);
                expect_event(498, 360, 4, 0, ONE, 3400, 1000);
                send(32'h8000_0000 | (32'd45 << 18) | 32'h01);
                expect_event(499, 360, 5, ONE, 0, 3500, 1000);
                frame_packet(5, 499);
            end
        join
        check_status(5, 2, 2, "frame 5");

        repeat (20) @(posedge clk);
        if (n_checked != n_expected) begin
            $display("COUNT MISMATCH: checked %0d expected %0d", n_checked, n_expected);
            errors = errors + 1;
        end
        if (frame_pulses != 17) begin
            $display("FRAME_START pulses %0d, expected 17", frame_pulses);
            errors = errors + 1;
        end
        if (errors == 0)
            $display("FRAME_SYNC_TEST_PASS events=%0d frame_starts=%0d miss=%0d late=%0d",
                     n_checked, frame_pulses, cfg_miss_count, cfg_late_count);
        else
            $display("FRAME_SYNC_TEST_FAIL errors=%0d", errors);
        $finish;
    end

    initial begin
        repeat (5000) @(posedge clk);
        $fatal(1, "frame sync test timeout");
    end
endmodule
