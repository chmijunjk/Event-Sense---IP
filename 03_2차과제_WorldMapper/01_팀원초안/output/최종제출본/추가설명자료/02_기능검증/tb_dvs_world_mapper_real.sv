`timescale 1ns/1ps

module tb_dvs_world_mapper_real;
    `include "real_vector_meta.svh"

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg pkt_valid = 1'b0;
    wire pkt_ready;
    reg [31:0] pkt_data = 32'd0;
    wire mem_valid;
    wire mem_ready;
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

    reg [31:0] packets [0:REAL_PACKET_COUNT-1];
    reg [31:0] expected [0:REAL_EXPECTED_COUNT-1];
    integer packet_index;
    integer expected_index;
    integer cycle_count;
    integer timeout_cycles;

    assign mem_ready = (cycle_count[3:0] != 4'h5) &&
                       (cycle_count[3:0] != 4'hb);

    dvs_world_mapper_top dut (
        .clk(clk), .rst_n(rst_n),
        .pkt_valid(pkt_valid), .pkt_ready(pkt_ready), .pkt_data(pkt_data),
        .cfg_cos_q14(16'sd16384), .cfg_sin_q14(16'sd0),
        .cfg_world_cx(12'd2048), .cfg_world_cy(11'd1024),
        .mem_valid(mem_valid), .mem_ready(mem_ready), .mem_addr(mem_addr),
        .mem_world_x(mem_world_x), .mem_world_y(mem_world_y),
        .mem_polarity(mem_polarity), .mem_frame(mem_frame),
        .packet_count(packet_count), .decoded_event_count(decoded_event_count),
        .mapped_event_count(mapped_event_count),
        .dropped_event_count(dropped_event_count),
        .format_error_count(format_error_count)
    );

    always #2.5 clk = ~clk;

    always @(posedge clk) begin
        if (!rst_n) begin
            cycle_count <= 0;
            expected_index <= 0;
        end else begin
            cycle_count <= cycle_count + 1;
            if (mem_valid && mem_ready) begin
                if (expected_index >= REAL_EXPECTED_COUNT)
                    $fatal(1, "Unexpected real-data output");
                if ({mem_frame, mem_polarity, mem_world_y, mem_world_x} !==
                    expected[expected_index]) begin
                    $fatal(1,
                           "Real-data mismatch index=%0d expected=%08x got=%08x",
                           expected_index, expected[expected_index],
                           {mem_frame, mem_polarity, mem_world_y, mem_world_x});
                end
                if (mem_addr !== {mem_world_y, mem_world_x})
                    $fatal(1, "Real-data address mismatch");
                expected_index <= expected_index + 1;
            end
        end
    end

    initial begin
        $readmemh("vectors/delta_packets.hex", packets);
        $readmemh("vectors/delta_expected.hex", expected);
        repeat (5) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        for (packet_index = 0; packet_index < REAL_PACKET_COUNT;
             packet_index = packet_index + 1) begin
            @(negedge clk);
            pkt_data = packets[packet_index];
            pkt_valid = 1'b1;
            while (!pkt_ready) @(negedge clk);
            @(posedge clk);
            @(negedge clk);
            pkt_valid = 1'b0;
        end

        timeout_cycles = 0;
        while (expected_index < REAL_EXPECTED_COUNT) begin
            @(negedge clk);
            timeout_cycles = timeout_cycles + 1;
            if (timeout_cycles > 2000)
                $fatal(1, "Real-data drain timeout");
        end
        repeat (10) @(posedge clk);

        if (packet_count != REAL_PACKET_COUNT)
            $fatal(1, "Real packet count mismatch");
        if (mapped_event_count != REAL_EXPECTED_COUNT)
            $fatal(1, "Real mapped count mismatch");
        if (dropped_event_count != 0)
            $fatal(1, "Unexpected real-data coordinate drops");

        $display("WORLD_MAPPER_REAL_DATA_PASS packets=%0d events=%0d errors=%0d",
                 packet_count, mapped_event_count, format_error_count);
        $finish;
    end

    initial begin
        repeat (250000) @(posedge clk);
        $fatal(1, "Real-data global timeout");
    end
endmodule
