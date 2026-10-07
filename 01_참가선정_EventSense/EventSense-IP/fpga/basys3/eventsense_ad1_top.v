`timescale 1ns / 1ps

// Board top for the real-sensor demo: FSR + divider -> Pmod AD1 (JA port)
// -> EventSense IP -> LED/7-seg display + UART event packets.
//
// Same display map as the switch demo top:
// - sw[15:14] selects 7-seg/LED value: 00 smooth, 01 baseline, 10 corrected,
//   11 event value
// - sw[13] freezes the numeric display so a rapidly changing sensor value can
//   be read by eye. With sw[13] low, the display is refreshed at 10 Hz while
//   the ADC and EventSense pipeline continue running at 1 kHz.
// - led[12] out_valid, led[13] freeze, led[14] event (held), led[15] sign
// - UART: 3-byte packet (0xA5, value hi, value lo) per event, 115200 8N1
module eventsense_ad1_top #(
    // 100 MHz / 100_000 = 1 kHz sample rate (one ADC conversion per tick)
    parameter SAMPLE_DIV = 100_000,
    parameter UART_CLKS_PER_BIT = 868  // 115200 baud at 100 MHz
) (
    input wire clk,
    input wire btnC,
    input wire [15:0] sw,
    output wire [15:0] led,
    output reg [6:0] seg,
    output wire dp,
    output reg [3:0] an,
    // Pmod AD1 on JA (top row): JA1 cs_n, JA2 d0, JA3 d1, JA4 sclk
    output wire ad1_cs_n,
    input wire ad1_sdata0,
    input wire ad1_sdata1,
    output wire ad1_sclk,
    // USB-UART bridge (FPGA -> PC)
    output wire uart_txd
);

    // btnC is asynchronous; synchronize it before using it as reset.
    reg [1:0] rst_sync;
    always @(posedge clk) begin
        rst_sync <= {rst_sync[0], btnC};
    end
    wire rst = rst_sync[1];

    reg [$clog2(SAMPLE_DIV)-1:0] sample_cnt;
    reg sample_tick;
    always @(posedge clk) begin
        if (rst) begin
            sample_cnt <= 0;
            sample_tick <= 1'b0;
        end else if (sample_cnt == SAMPLE_DIV - 1) begin
            sample_cnt <= 0;
            sample_tick <= 1'b1;
        end else begin
            sample_cnt <= sample_cnt + 1'b1;
            sample_tick <= 1'b0;
        end
    end

    wire spi_done;
    wire [11:0] adc_data0;
    wire [11:0] adc_data1;

    pmod_ad1_spi #(.CLK_DIV(10)) u_spi (
        .clk(clk),
        .rst(rst),
        .start(sample_tick),
        .busy(),
        .done(spi_done),
        .data0(adc_data0),
        .data1(adc_data1),
        .cs_n(ad1_cs_n),
        .sclk(ad1_sclk),
        .sdata0(ad1_sdata0),
        .sdata1(ad1_sdata1)
    );

    wire out_valid;
    wire [11:0] smooth_out;
    wire signed [15:0] baseline_out;
    wire signed [15:0] corrected_out;
    wire freeze_baseline;
    wire event_flag;
    wire signed [15:0] event_value;

    eventsense_top u_eventsense_top (
        .clk(clk),
        .rst(rst),
        .in_valid(spi_done),
        .sample_in(adc_data0),
        .out_valid(out_valid),
        .smooth_out(smooth_out),
        .baseline_out(baseline_out),
        .corrected_out(corrected_out),
        .freeze_baseline(freeze_baseline),
        .event_flag(event_flag),
        .event_value(event_value)
    );

    event_uart_streamer #(.CLKS_PER_BIT(UART_CLKS_PER_BIT)) u_streamer (
        .clk(clk),
        .rst(rst),
        .event_valid(out_valid & event_flag),
        .event_value(event_value),
        .tx(uart_txd),
        .drop_count()
    );

    reg [23:0] event_hold;
    always @(posedge clk) begin
        if (rst) begin
            event_hold <= 24'd0;
        end else if (out_valid & event_flag) begin
            event_hold <= 24'hFFFFFF;
        end else if (event_hold != 24'd0) begin
            event_hold <= event_hold - 24'd1;
        end
    end

    reg signed [15:0] display_source;
    always @(*) begin
        case (sw[15:14])
            2'b00: display_source = {4'd0, smooth_out};
            2'b01: display_source = baseline_out;
            2'b10: display_source = corrected_out;
            default: display_source = event_value;
        endcase
    end

    // Human-readable display path. Decimating only this path preserves the
    // 1 kHz sensor-processing and event-detection behavior.
    reg signed [15:0] display_value;
    reg [6:0] display_decim;
    reg [1:0] display_hold_sync;
    wire display_hold = display_hold_sync[1];

    always @(posedge clk) begin
        if (rst) begin
            display_value <= 16'sd0;
            display_decim <= 7'd0;
            display_hold_sync <= 2'b00;
        end else begin
            display_hold_sync <= {display_hold_sync[0], sw[13]};

            if (!display_hold && out_valid) begin
                if (display_decim == 7'd99) begin
                    display_decim <= 7'd0;
                    display_value <= display_source;
                end else begin
                    display_decim <= display_decim + 1'b1;
                end
            end
        end
    end

    assign led[11:0] = display_value[11:0];
    assign led[12] = out_valid;
    assign led[13] = freeze_baseline;
    assign led[14] = (event_hold != 24'd0);
    assign led[15] = display_value[15];

    reg [16:0] refresh_counter;
    always @(posedge clk) begin
        if (rst) begin
            refresh_counter <= 17'd0;
        end else begin
            refresh_counter <= refresh_counter + 17'd1;
        end
    end

    reg [3:0] hex_digit;
    always @(*) begin
        case (refresh_counter[16:15])
            2'b00: begin
                an = 4'b1110;
                hex_digit = display_value[3:0];
            end
            2'b01: begin
                an = 4'b1101;
                hex_digit = display_value[7:4];
            end
            2'b10: begin
                an = 4'b1011;
                hex_digit = display_value[11:8];
            end
            default: begin
                an = 4'b0111;
                hex_digit = display_value[15:12];
            end
        endcase
    end

    always @(*) begin
        case (hex_digit)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;
            4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;
            4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;
            default: seg = 7'b0001110;
        endcase
    end

    assign dp = 1'b1;

endmodule
