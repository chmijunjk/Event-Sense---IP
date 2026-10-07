`timescale 1ns/1ps

module tb_dvs_world_mapper;

    reg clk;
    reg rst_n;
    reg pkt_valid;
    wire pkt_ready;
    reg [31:0] pkt_data;

    reg signed [15:0] cfg_cos_q14;
    reg signed [15:0] cfg_sin_q14;
    reg [11:0] cfg_world_cx;
    reg [10:0] cfg_world_cy;

    wire mem_valid;
    reg mem_ready;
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

    integer expected_write;
    integer expected_read;
    integer timeout_cycles;
    reg [11:0] expected_x [0:31];
    reg [10:0] expected_y [0:31];
    reg expected_pol [0:31];
    reg [7:0] expected_frame [0:31];

    reg prior_stall;
    reg [22:0] stalled_addr;
    reg stalled_pol;
    reg [7:0] stalled_frame;

    dvs_world_mapper_top dut (
        .clk(clk),
        .rst_n(rst_n),
        .pkt_valid(pkt_valid),
        .pkt_ready(pkt_ready),
        .pkt_data(pkt_data),
        .cfg_cos_q14(cfg_cos_q14),
        .cfg_sin_q14(cfg_sin_q14),
        .cfg_world_cx(cfg_world_cx),
        .cfg_world_cy(cfg_world_cy),
        .mem_valid(mem_valid),
        .mem_ready(mem_ready),
        .mem_addr(mem_addr),
        .mem_world_x(mem_world_x),
        .mem_world_y(mem_world_y),
        .mem_polarity(mem_polarity),
        .mem_frame(mem_frame),
        .packet_count(packet_count),
        .decoded_event_count(decoded_event_count),
        .mapped_event_count(mapped_event_count),
        .dropped_event_count(dropped_event_count),
        .format_error_count(format_error_count)
    );

    initial clk = 1'b0;
    always #2.5 clk = ~clk;

    function automatic [31:0] column_word;
        input integer column;
        input integer frame_number;
        input integer mirror;
        begin
            column_word = (32'd1 << 26) |
                          ((mirror & 1) << 23) |
                          ((frame_number & 255) << 11) |
                          (column & 2047);
        end
    endfunction

    function automatic [31:0] sgroup_word;
        input integer group_address;
        input integer off_mask;
        input integer on_mask;
        begin
            sgroup_word = 32'h8000_0000 |
                          ((group_address & 127) << 18) |
                          ((off_mask & 255) << 8) |
                          (on_mask & 255);
        end
    endfunction

    task automatic send_packet;
        input [31:0] word;
        begin
            @(negedge clk);
            pkt_data = word;
            pkt_valid = 1'b1;
            while (pkt_ready !== 1'b1)
                @(negedge clk);
            @(posedge clk);
            @(negedge clk);
            pkt_valid = 1'b0;
            pkt_data = 32'd0;
        end
    endtask

    task automatic expect_event;
        input integer x;
        input integer y;
        input integer polarity;
        input integer frame_number;
        begin
            expected_x[expected_write] = x;
            expected_y[expected_write] = y;
            expected_pol[expected_write] = polarity;
            expected_frame[expected_write] = frame_number;
            expected_write = expected_write + 1;
        end
    endtask

    task automatic wait_for_outputs;
        input integer target;
        begin
            timeout_cycles = 0;
            while (expected_read < target) begin
                @(negedge clk);
                timeout_cycles = timeout_cycles + 1;
                if (timeout_cycles > 500)
                    $fatal(1, "Timed out waiting for output %0d", target);
            end
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            expected_read <= 0;
            prior_stall <= 1'b0;
            stalled_addr <= 23'd0;
            stalled_pol <= 1'b0;
            stalled_frame <= 8'd0;
        end else begin
            if (prior_stall) begin
                if (!mem_valid)
                    $fatal(1, "mem_valid dropped under backpressure");
                if ((mem_addr !== stalled_addr) ||
                    (mem_polarity !== stalled_pol) ||
                    (mem_frame !== stalled_frame))
                    $fatal(1, "Memory request changed under backpressure");
            end

            prior_stall <= mem_valid && !mem_ready;
            if (mem_valid && !mem_ready) begin
                stalled_addr <= mem_addr;
                stalled_pol <= mem_polarity;
                stalled_frame <= mem_frame;
            end

            if (mem_valid && mem_ready) begin
                if (expected_read >= expected_write)
                    $fatal(1, "Unexpected mapped event");
                if ((mem_world_x !== expected_x[expected_read]) ||
                    (mem_world_y !== expected_y[expected_read]) ||
                    (mem_polarity !== expected_pol[expected_read]) ||
                    (mem_frame !== expected_frame[expected_read])) begin
                    $fatal(1,
                           "Mismatch %0d exp=(%0d,%0d,%0d,%0d) got=(%0d,%0d,%0d,%0d)",
                           expected_read,
                           expected_x[expected_read], expected_y[expected_read],
                           expected_pol[expected_read], expected_frame[expected_read],
                           mem_world_x, mem_world_y, mem_polarity, mem_frame);
                end
                if (mem_addr !== {expected_y[expected_read], expected_x[expected_read]})
                    $fatal(1, "Linear world address mismatch");
                expected_read <= expected_read + 1;
            end
        end
    end

    initial begin
        $dumpfile("reports/rtl_sim/dvs_world_mapper.vcd");
        $dumpvars(0, tb_dvs_world_mapper);

        rst_n = 1'b0;
        pkt_valid = 1'b0;
        pkt_data = 32'd0;
        mem_ready = 1'b1;
        cfg_cos_q14 = 16'sd16384;
        cfg_sin_q14 = 16'sd0;
        cfg_world_cx = 12'd2048;
        cfg_world_cy = 11'd1024;
        expected_write = 0;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // Zero-degree mapping: sensor center and a +10 x displacement.
        expect_event(2048, 1024, 1, 7);
        send_packet(column_word(480, 7, 0));
        send_packet(sgroup_word(45, 0, 1));
        wait_for_outputs(1);

        expect_event(2058, 1024, 0, 8);
        send_packet(column_word(490, 8, 0));
        send_packet(sgroup_word(45, 1, 0));
        wait_for_outputs(2);

        // Ninety-degree mapping: the same +10 x displacement rotates to +y.
        cfg_cos_q14 = 16'sd0;
        cfg_sin_q14 = 16'sd16384;
        expect_event(2048, 1034, 1, 9);
        send_packet(column_word(490, 9, 0));
        send_packet(sgroup_word(45, 0, 1));

        // Exercise output backpressure while the request is resident.
        repeat (2) @(posedge clk);
        mem_ready = 1'b0;
        repeat (4) @(posedge clk);
        mem_ready = 1'b1;
        wait_for_outputs(3);

        // Place the world origin at zero.  The left sensor edge maps outside
        // the world and must increment the drop count without a write.
        cfg_cos_q14 = 16'sd16384;
        cfg_sin_q14 = 16'sd0;
        cfg_world_cx = 12'd0;
        cfg_world_cy = 11'd360;
        send_packet(column_word(0, 10, 0));
        send_packet(sgroup_word(45, 0, 1));

        timeout_cycles = 0;
        while (dropped_event_count != 1) begin
            @(negedge clk);
            timeout_cycles = timeout_cycles + 1;
            if (timeout_cycles > 100)
                $fatal(1, "Out-of-world event was not dropped");
        end

        repeat (6) @(posedge clk);
        if (expected_read != expected_write)
            $fatal(1, "Scoreboard not empty");
        if (packet_count != 8)
            $fatal(1, "Packet count mismatch: %0d", packet_count);
        if (decoded_event_count != 4)
            $fatal(1, "Decoded event count mismatch: %0d", decoded_event_count);
        if (mapped_event_count != 3)
            $fatal(1, "Mapped event count mismatch: %0d", mapped_event_count);
        if (format_error_count != 0)
            $fatal(1, "Unexpected format errors: %0d", format_error_count);

        $display("WORLD_MAPPER_TEST_PASS packets=%0d decoded=%0d mapped=%0d dropped=%0d",
                 packet_count, decoded_event_count,
                 mapped_event_count, dropped_event_count);
        $finish;
    end

    initial begin
        repeat (2000) @(posedge clk);
        $fatal(1, "Global timeout");
    end

endmodule
