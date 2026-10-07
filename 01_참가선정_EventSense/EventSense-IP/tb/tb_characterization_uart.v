`timescale 1ns / 1ps

module tb_characterization_uart;

    localparam CPB = 20;

    reg clk = 0;
    reg rst = 1;
    reg sample_valid = 0;
    reg [11:0] adc_raw = 0;
    reg signed [15:0] corrected = 0;
    reg event_flag = 0;
    reg freeze_baseline = 0;
    wire tx;
    wire [15:0] drop_count;

    characterization_uart_streamer #(.CLKS_PER_BIT(CPB)) dut (
        .clk(clk),
        .rst(rst),
        .sample_valid(sample_valid),
        .adc_raw(adc_raw),
        .corrected(corrected),
        .event_flag(event_flag),
        .freeze_baseline(freeze_baseline),
        .tx(tx),
        .drop_count(drop_count)
    );

    always #5 clk = ~clk;

    reg [7:0] rx_bytes [0:31];
    integer rx_count = 0;

    task recv_byte;
        integer b;
        reg [7:0] value;
        begin
            @(negedge tx);
            repeat (CPB + CPB / 2) @(posedge clk);
            for (b = 0; b < 8; b = b + 1) begin
                value[b] = tx;
                repeat (CPB) @(posedge clk);
            end
            if (tx !== 1'b1) $fatal(1, "missing UART stop bit");
            rx_bytes[rx_count] = value;
            rx_count = rx_count + 1;
        end
    endtask

    task send_sample;
        input [11:0] raw_v;
        input signed [15:0] corrected_v;
        input event_v;
        input freeze_v;
        begin
            wait (dut.state == 2'd0);
            @(posedge clk);
            adc_raw <= raw_v;
            corrected <= corrected_v;
            event_flag <= event_v;
            freeze_baseline <= freeze_v;
            sample_valid <= 1'b1;
            @(posedge clk);
            sample_valid <= 1'b0;
        end
    endtask

    task check_packet;
        input integer base;
        input [15:0] index_v;
        input [11:0] raw_v;
        input signed [15:0] corrected_v;
        input [1:0] flags_v;
        begin
            if (rx_bytes[base] !== 8'hA5 ||
                rx_bytes[base + 1] !== 8'h5A ||
                rx_bytes[base + 2] !== index_v[15:8] ||
                rx_bytes[base + 3] !== index_v[7:0] ||
                rx_bytes[base + 4] !== {4'b0000, raw_v[11:8]} ||
                rx_bytes[base + 5] !== raw_v[7:0] ||
                rx_bytes[base + 6] !== corrected_v[15:8] ||
                rx_bytes[base + 7] !== corrected_v[7:0] ||
                rx_bytes[base + 8] !== {6'b000000, flags_v}) begin
                $display("FAIL packet at byte %0d", base);
                $fatal(1);
            end
        end
    endtask

    initial begin : receiver
        forever recv_byte;
    end

    initial begin
        repeat (4) @(posedge clk);
        rst <= 0;
        repeat (4) @(posedge clk);

        send_sample(12'hABC, -16'sd123, 1'b0, 1'b1);
        wait (rx_count == 9);
        send_sample(12'h123, 16'sd456, 1'b1, 1'b0);
        wait (rx_count == 18);

        check_packet(0, 16'd0, 12'hABC, -16'sd123, 2'b10);
        check_packet(9, 16'd1, 12'h123, 16'sd456, 2'b01);

        if (drop_count !== 16'd0) $fatal(1, "unexpected drops: %0d", drop_count);
        $display("PASS: characterization UART emitted 2 intact 9-byte packets");
        $finish;
    end

    initial begin
        #500000;
        $fatal(1, "timeout rx_count=%0d", rx_count);
    end

endmodule
