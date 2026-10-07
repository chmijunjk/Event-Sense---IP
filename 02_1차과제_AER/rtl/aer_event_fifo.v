// Parameterized ready/valid FIFO used by the queued AER variants.
//
// The storage depth counts only entries in this module. A producer may have
// an additional registered holding stage of its own. Simultaneous pop/push is
// accepted even when the FIFO starts the cycle full, so a continuously ready
// consumer does not introduce an avoidable bubble.

module aer_event_fifo #(
    parameter integer WIDTH   = 8,
    parameter integer DEPTH   = 4
) (
    input  wire                   clk,
    input  wire                   rst,

    input  wire                   in_valid,
    output wire                   in_ready,
    input  wire [WIDTH-1:0]       in_data,

    output wire                   out_valid,
    input  wire                   out_ready,
    output wire [WIDTH-1:0]       out_data,

    output wire [$clog2(DEPTH+1)-1:0] level
);

    localparam integer PTR_W   = (DEPTH <= 1) ? 1 : $clog2(DEPTH);
    localparam integer COUNT_W = $clog2(DEPTH + 1);

    // Invalid configurations deliberately elaborate an undefined module.
    // Valid production configurations remove this generate branch entirely,
    // so the guard has no synthesized hardware cost.
    generate
        if ((WIDTH < 1) || (DEPTH < 1)) begin : gen_invalid_configuration
            AER_EVENT_FIFO_REQUIRES_POSITIVE_WIDTH_AND_DEPTH invalid_parameters();
        end
    endgenerate

    reg [WIDTH-1:0] memory [0:DEPTH-1];
    reg [PTR_W-1:0] read_ptr;
    reg [PTR_W-1:0] write_ptr;
    reg [COUNT_W-1:0] count;

    wire push;
    wire pop;

    assign out_valid = (count != 0);
    assign out_data  = memory[read_ptr];

    // When full, the entry being consumed on this edge creates space for one
    // replacement. This keeps the FIFO at one transfer per cycle.
    assign in_ready = (count < DEPTH) || (out_valid && out_ready);
    assign push = in_valid && in_ready;
    assign pop  = out_valid && out_ready;
    assign level = count;

    always @(posedge clk) begin
        if (rst) begin
            read_ptr  <= {PTR_W{1'b0}};
            write_ptr <= {PTR_W{1'b0}};
            count     <= {COUNT_W{1'b0}};
        end else begin
            if (push) begin
                memory[write_ptr] <= in_data;
                if (write_ptr == (DEPTH - 1)) begin
                    write_ptr <= {PTR_W{1'b0}};
                end else begin
                    write_ptr <= write_ptr + 1'b1;
                end
            end

            if (pop) begin
                if (read_ptr == (DEPTH - 1)) begin
                    read_ptr <= {PTR_W{1'b0}};
                end else begin
                    read_ptr <= read_ptr + 1'b1;
                end
            end

            case ({push, pop})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: count <= count;
            endcase
        end
    end

endmodule
