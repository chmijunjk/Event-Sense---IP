`timescale 1ns/1ps

// Gate-level smoke test.  The SDF file is applied from the xrun command.
module tb_dvs_world_mapper_postsim;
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
    integer wait_cycles;

    dvs_world_mapper_top dut (
        .clk(clk), .rst_n(rst_n), .pkt_valid(pkt_valid),
        .pkt_ready(pkt_ready), .pkt_data(pkt_data),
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

    task automatic send_word(input [31:0] word);
        begin
            @(negedge clk);
            pkt_data = word;
            pkt_valid = 1'b1;
            while (!pkt_ready) @(negedge clk);
            @(posedge clk);
            @(negedge clk);
            pkt_valid = 1'b0;
        end
    endtask

    initial begin
        repeat (5) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        send_word((32'd1 << 26) | (32'd12 << 11) | 32'd480);
        send_word(32'h8000_0000 | (32'd45 << 18) | 32'd1);

        wait_cycles = 0;
        while (!mem_valid) begin
            @(negedge clk);
            wait_cycles = wait_cycles + 1;
            if (wait_cycles > 200) $fatal(1, "Post-sim timeout");
        end
        if ((mem_world_x !== 12'd2048) ||
            (mem_world_y !== 11'd1024) ||
            (mem_addr !== {11'd1024, 12'd2048}) ||
            (mem_polarity !== 1'b1) ||
            (mem_frame !== 8'd12))
            $fatal(1, "Post-sim mapped event mismatch");

        @(posedge clk);
        repeat (5) @(posedge clk);
        $display("WORLD_MAPPER_POSTSIM_PASS addr=%0d", {11'd1024, 12'd2048});
        $finish;
    end

    initial begin
        repeat (1000) @(posedge clk);
        $fatal(1, "Post-sim global timeout");
    end
endmodule
