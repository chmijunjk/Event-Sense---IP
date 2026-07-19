`timescale 1ns / 1ps

// Streams every processed 1 kHz sample for physical characterization.
// Packet (9 bytes): A5 5A, sample_index[15:8], sample_index[7:0],
// {4'b0, adc_raw[11:8]}, adc_raw[7:0], corrected[15:8], corrected[7:0],
// {6'b0, freeze_baseline, event_flag}.
//
// At 115200 baud one packet takes about 0.78 ms, below the 1 ms sample
// period. This module belongs to the characterization build only; the
// verified event-only demo remains unchanged.
module characterization_uart_streamer #(
    parameter CLKS_PER_BIT = 868
) (
    input wire clk,
    input wire rst,
    input wire sample_valid,
    input wire [11:0] adc_raw,
    input wire signed [15:0] corrected,
    input wire event_flag,
    input wire freeze_baseline,
    output wire tx,
    output reg [15:0] drop_count
);

    localparam STATE_IDLE = 2'd0;
    localparam STATE_BYTE = 2'd1;
    localparam STATE_WAIT = 2'd2;

    reg [1:0] state;
    reg [3:0] byte_idx;
    reg [15:0] sample_index;
    reg [15:0] index_r;
    reg [11:0] adc_r;
    reg signed [15:0] corrected_r;
    reg event_r;
    reg freeze_r;
    reg tx_start;
    reg [7:0] tx_data;
    wire tx_busy;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart_tx (
        .clk(clk),
        .rst(rst),
        .tx_start(tx_start),
        .tx_data(tx_data),
        .tx_busy(tx_busy),
        .tx(tx)
    );

    always @(posedge clk) begin
        if (rst) begin
            state <= STATE_IDLE;
            byte_idx <= 4'd0;
            sample_index <= 16'd0;
            index_r <= 16'd0;
            adc_r <= 12'd0;
            corrected_r <= 16'sd0;
            event_r <= 1'b0;
            freeze_r <= 1'b0;
            tx_start <= 1'b0;
            tx_data <= 8'd0;
            drop_count <= 16'd0;
        end else begin
            tx_start <= 1'b0;

            if (sample_valid) begin
                sample_index <= sample_index + 1'b1;
            end

            case (state)
                STATE_IDLE: begin
                    if (sample_valid) begin
                        index_r <= sample_index;
                        adc_r <= adc_raw;
                        corrected_r <= corrected;
                        event_r <= event_flag;
                        freeze_r <= freeze_baseline;
                        byte_idx <= 4'd0;
                        state <= STATE_BYTE;
                    end
                end

                STATE_BYTE: begin
                    case (byte_idx)
                        4'd0: tx_data <= 8'hA5;
                        4'd1: tx_data <= 8'h5A;
                        4'd2: tx_data <= index_r[15:8];
                        4'd3: tx_data <= index_r[7:0];
                        4'd4: tx_data <= {4'b0000, adc_r[11:8]};
                        4'd5: tx_data <= adc_r[7:0];
                        4'd6: tx_data <= corrected_r[15:8];
                        4'd7: tx_data <= corrected_r[7:0];
                        default: tx_data <= {6'b000000, freeze_r, event_r};
                    endcase
                    tx_start <= 1'b1;
                    state <= STATE_WAIT;
                end

                STATE_WAIT: begin
                    if (sample_valid) begin
                        drop_count <= drop_count + 1'b1;
                    end
                    if (!tx_start && !tx_busy) begin
                        if (byte_idx == 4'd8) begin
                            state <= STATE_IDLE;
                        end else begin
                            byte_idx <= byte_idx + 1'b1;
                            state <= STATE_BYTE;
                        end
                    end
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
