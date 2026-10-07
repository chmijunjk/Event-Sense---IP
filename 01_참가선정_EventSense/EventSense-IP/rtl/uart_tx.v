`timescale 1ns / 1ps

// Minimal UART transmitter, 8N1.
// CLKS_PER_BIT = clk frequency / baud rate (100 MHz / 115200 = 868).
module uart_tx #(
    parameter CLKS_PER_BIT = 868
) (
    input wire clk,
    input wire rst,
    input wire tx_start,
    input wire [7:0] tx_data,
    output reg tx_busy,
    output reg tx
);

    localparam STATE_IDLE  = 2'd0;
    localparam STATE_START = 2'd1;
    localparam STATE_DATA  = 2'd2;
    localparam STATE_STOP  = 2'd3;

    reg [1:0] state;
    reg [$clog2(CLKS_PER_BIT)-1:0] clk_cnt;
    reg [2:0] bit_idx;
    reg [7:0] data_r;

    wire bit_done = (clk_cnt == CLKS_PER_BIT - 1);

    always @(posedge clk) begin
        if (rst) begin
            state <= STATE_IDLE;
            tx <= 1'b1;
            tx_busy <= 1'b0;
            clk_cnt <= 0;
            bit_idx <= 3'd0;
            data_r <= 8'd0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    tx <= 1'b1;
                    clk_cnt <= 0;
                    bit_idx <= 3'd0;
                    if (tx_start) begin
                        data_r <= tx_data;
                        tx_busy <= 1'b1;
                        state <= STATE_START;
                    end
                end

                STATE_START: begin
                    tx <= 1'b0;
                    if (bit_done) begin
                        clk_cnt <= 0;
                        state <= STATE_DATA;
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                STATE_DATA: begin
                    tx <= data_r[bit_idx];
                    if (bit_done) begin
                        clk_cnt <= 0;
                        if (bit_idx == 3'd7) begin
                            state <= STATE_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1'b1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                STATE_STOP: begin
                    tx <= 1'b1;
                    if (bit_done) begin
                        clk_cnt <= 0;
                        tx_busy <= 1'b0;
                        state <= STATE_IDLE;
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
