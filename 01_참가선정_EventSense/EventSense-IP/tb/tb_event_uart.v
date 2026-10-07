`timescale 1ns / 1ps

// Self-checking testbench for event_uart_streamer + uart_tx.
// Uses a small CLKS_PER_BIT to keep simulation short; the receiver below
// decodes the serial line at the same bit rate and checks packet bytes.
module tb_event_uart;

    localparam CPB = 20;  // clocks per bit for simulation speed

    reg clk = 0;
    reg rst = 1;
    reg event_valid = 0;
    reg signed [15:0] event_value = 0;
    wire tx;
    wire [7:0] drop_count;

    event_uart_streamer #(.CLKS_PER_BIT(CPB)) dut (
        .clk(clk),
        .rst(rst),
        .event_valid(event_valid),
        .event_value(event_value),
        .tx(tx),
        .drop_count(drop_count)
    );

    always #5 clk = ~clk;  // 100 MHz

    // ---- Serial receiver ----
    reg [7:0] rx_bytes [0:15];
    integer rx_count = 0;

    task recv_byte;
        integer b;
        reg [7:0] value;
        begin
            @(negedge tx);                       // start bit edge
            repeat (CPB + CPB / 2) @(posedge clk);  // middle of bit 0
            for (b = 0; b < 8; b = b + 1) begin
                value[b] = tx;
                repeat (CPB) @(posedge clk);
            end
            if (tx !== 1'b1) begin
                $display("FAIL: missing stop bit");
                $fatal(1);
            end
            rx_bytes[rx_count] = value;
            rx_count = rx_count + 1;
            $display("[%0t] rx byte %0d = %h", $time, rx_count, value);
        end
    endtask

    task send_event(input signed [15:0] v);
        begin
            @(posedge clk);
            event_value <= v;
            event_valid <= 1'b1;
            @(posedge clk);
            event_valid <= 1'b0;
        end
    endtask

    task check_packet(input integer base, input signed [15:0] v);
        begin
            if (rx_bytes[base] !== 8'hA5 ||
                rx_bytes[base + 1] !== v[15:8] ||
                rx_bytes[base + 2] !== v[7:0]) begin
                $display("FAIL: packet %0d = %h %h %h, expected A5 %h %h",
                         base / 3, rx_bytes[base], rx_bytes[base + 1],
                         rx_bytes[base + 2], v[15:8], v[7:0]);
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

        send_event(16'sd913);          // positive press event
        wait (rx_count == 3);
        // The receiver samples mid-stop-bit, so the streamer is still busy
        // here; wait for it to go idle (real events are >= 1 ms apart, far
        // longer than one 3-byte packet).
        wait (dut.state == 2'd0);
        send_event(-16'sd870);         // negative release event
        wait (rx_count == 6);

        check_packet(0, 16'sd913);
        check_packet(3, -16'sd870);

        if (drop_count !== 8'd0) begin
            $display("FAIL: unexpected drops %0d", drop_count);
            $fatal(1);
        end

        $display("PASS: 2 event packets received intact (A5 + signed 16-bit value)");
        $finish;
    end

    initial begin
        #200000;
        $display("FAIL: timeout (rx_count=%0d, dut state=%0d, tx=%b, busy=%b)",
                 rx_count, dut.state, tx, dut.tx_busy);
        $fatal(1);
    end

endmodule
