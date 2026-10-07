// Flat-address AER arbitration core for the V0/V1 FIFO-depth-0 comparison.
//
// Request contract:
//   * req[row*N_COLS + col] denotes the head event for that source.
//   * A source holds req high through a rising edge on which req_ack is high.
//   * Keeping req high after an acknowledged edge denotes another event from
//     the same source; any deeper source queue or coalescing is external.
//
// Output contract:
//   * req_ack is a combinational one-hot acceptance indication sampled at the
//     rising edge. Acceptance means the event enters the one-entry elastic
//     output register; it does not mean the downstream transfer is complete.
//   * The output entry transfers when aer_valid && aer_ready.
//   * A transfer and replacement acceptance may occur on the same edge.
//   * Once aer_valid is asserted, aer_valid and aer_addr remain stable while
//     aer_ready is low. An empty slot may still accept a request when ready=0.
//
// Supported comparison configurations use square, power-of-two dimensions
// (8x8, 16x16, or 32x32). In those configurations the binary request index is
// exactly the packed flat address {row, col}.

module aer_flat_core #(
    parameter integer N_ROWS     = 16,
    parameter integer N_COLS     = 16,
    parameter integer ROW_W      = $clog2(N_ROWS),
    parameter integer COL_W      = $clog2(N_COLS),
    parameter integer N_REQ      = N_ROWS * N_COLS,
    parameter integer ADDR_W     = ROW_W + COL_W,
    parameter integer ARB_POLICY = 0
) (
    input  wire                  clk,
    input  wire                  rst,

    input  wire [N_REQ-1:0]      req,
    output wire [N_REQ-1:0]      req_ack,

    output reg                   aer_valid,
    input  wire                  aer_ready,
    output reg  [ADDR_W-1:0]     aer_addr
);

    localparam integer ARB_FIXED = 0;
    localparam integer ARB_RR    = 1;

    wire                  grant_valid;
    wire [ADDR_W-1:0]     grant_addr;
    wire [N_REQ-1:0]      grant_onehot;

    // rr_ptr is the first request index considered by the next round-robin
    // arbitration. It is optimized away from the fixed-priority instance.
    reg [ADDR_W-1:0] rr_ptr;

    generate
        if (ARB_POLICY == ARB_FIXED) begin : gen_fixed_priority
            reg                  fixed_valid;
            reg [ADDR_W-1:0]     fixed_addr;
            integer              fixed_index;

            always @* begin
                fixed_valid = 1'b0;
                fixed_addr  = {ADDR_W{1'b0}};

                // Lowest flat index wins. For the supported address mapping,
                // this is lowest row first and then lowest column.
                for (fixed_index = 0;
                     fixed_index < N_REQ;
                     fixed_index = fixed_index + 1) begin
                    if (!fixed_valid && req[fixed_index]) begin
                        fixed_valid = 1'b1;
                        fixed_addr  = fixed_index;
                    end
                end
            end

            assign grant_valid = fixed_valid;
            assign grant_addr  = fixed_addr;
        end else begin : gen_round_robin
            reg                  rr_valid;
            reg [ADDR_W-1:0]     rr_addr;
            integer              rr_index;

            always @* begin
                rr_valid = 1'b0;
                rr_addr  = {ADDR_W{1'b0}};

                // First scan the non-wrapped suffix [rr_ptr, N_REQ). Keeping
                // req[] indexes static avoids synthesizing N_REQ independent
                // variable-index multiplexers for a rotated request vector.
                for (rr_index = 0;
                     rr_index < N_REQ;
                     rr_index = rr_index + 1) begin
                    if (!rr_valid && (rr_index >= rr_ptr) &&
                        req[rr_index]) begin
                        rr_valid = 1'b1;
                        rr_addr  = rr_index;
                    end
                end

                // If the suffix was empty, wrap and choose the lowest set
                // request. The first scan guarantees any remaining request
                // lies below rr_ptr.
                for (rr_index = 0;
                     rr_index < N_REQ;
                     rr_index = rr_index + 1) begin
                    if (!rr_valid && req[rr_index]) begin
                        rr_valid = 1'b1;
                        rr_addr  = rr_index;
                    end
                end
            end

            assign grant_valid = rr_valid;
            assign grant_addr  = rr_addr;
        end
    endgenerate

    // Decode the selected address once, instead of carrying an N_REQ-bit
    // one-hot value through every priority-mux iteration. This keeps the
    // arbitration behavior identical while giving synthesis a compact,
    // regular decoder structure.
    genvar grant_index;
    generate
        for (grant_index = 0;
             grant_index < N_REQ;
             grant_index = grant_index + 1) begin : gen_grant_onehot
            localparam [ADDR_W-1:0] GRANT_INDEX_VALUE = grant_index;
            assign grant_onehot[grant_index] =
                grant_valid && (grant_addr == GRANT_INDEX_VALUE);
        end
    endgenerate

    // The elastic entry may accept when empty or when its current event is
    // being consumed. This permits simultaneous consume-and-replace.
    wire slot_open;
    wire accept_req;

    assign slot_open  = !aer_valid || aer_ready;
    assign accept_req = !rst && slot_open && grant_valid;
    assign req_ack    = accept_req ? grant_onehot : {N_REQ{1'b0}};

    always @(posedge clk) begin
        if (rst) begin
            aer_valid <= 1'b0;
            aer_addr  <= {ADDR_W{1'b0}};
            rr_ptr    <= {ADDR_W{1'b0}};
        end else begin
            if (slot_open) begin
                if (grant_valid) begin
                    aer_valid <= 1'b1;
                    aer_addr  <= grant_addr;
                end else begin
                    aer_valid <= 1'b0;
                end
            end

            // Advance on upstream acceptance, not downstream completion.
            // With a one-entry ordered output this is also the service order.
            if ((ARB_POLICY == ARB_RR) && accept_req) begin
                if (grant_addr == (N_REQ - 1)) begin
                    rr_ptr <= {ADDR_W{1'b0}};
                end else begin
                    rr_ptr <= grant_addr + 1'b1;
                end
            end
        end
    end

endmodule
