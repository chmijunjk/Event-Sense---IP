`timescale 1ns / 1ps

module tb_aer_v1_fifo #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer FIFO_DEPTH = 4
);

    localparam integer N_REQ = N_ROWS * N_COLS;
    localparam integer ADDR_W = $clog2(N_ROWS) + $clog2(N_COLS);
    localparam integer FIFO_COUNT_W = $clog2(FIFO_DEPTH + 1);
    localparam integer MAX_QUEUE = 4 * N_REQ;
    localparam integer RR_GRANTS = 2 * N_REQ;
    localparam integer VICTIM_INDEX = N_REQ - 1;
    localparam integer TIMEOUT_CYCLES = 32 * N_REQ + 2000;
    localparam integer CAPACITY_BASE = N_REQ / 4;
    localparam integer RESET_REQUEST_INDEX = N_REQ / 3;

    reg clk;
    reg rst;
    reg [N_REQ-1:0] req;
    wire [N_REQ-1:0] req_ack;
    wire aer_valid;
    reg aer_ready;
    wire [ADDR_W-1:0] aer_addr;
    wire [FIFO_COUNT_W-1:0] fifo_level;

    reg [ADDR_W-1:0] expected [0:MAX_QUEUE-1];
    integer queue_write;
    integer queue_read;
    integer accept_count;
    integer emit_count;
    integer service_count [0:N_REQ-1];
    integer decoded_ack;
    integer last_ack;
    integer monitor_index;
    integer test_index;
    integer wait_cycles;
    integer max_fifo_level;
    integer stall_cycles;
    reg prior_stall;
    reg [ADDR_W-1:0] stalled_addr;

    integer single_checks;
    integer directed_capacity;
    integer fairness_low;
    integer fairness_victim;
    integer reset_stall_checks;
    integer release_accepts_before;
    integer release_emits_before;

    aer_v1_fifo_top #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .clk(clk),
        .rst(rst),
        .req(req),
        .req_ack(req_ack),
        .aer_valid(aer_valid),
        .aer_ready(aer_ready),
        .aer_addr(aer_addr),
        .fifo_level(fifo_level)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    function automatic integer decode_onehot;
        input [N_REQ-1:0] value;
        integer bit_index;
        integer one_count;
        integer found_index;
        integer has_unknown;
        begin
            one_count = 0;
            found_index = -1;
            has_unknown = 0;
            for (bit_index = 0; bit_index < N_REQ; bit_index = bit_index + 1) begin
                if (value[bit_index] === 1'b1) begin
                    one_count = one_count + 1;
                    found_index = bit_index;
                end else if (value[bit_index] !== 1'b0) begin
                    has_unknown = 1;
                end
            end

            if (has_unknown != 0) begin
                decode_onehot = -2;
            end else if (one_count == 0) begin
                decode_onehot = -1;
            end else if (one_count == 1) begin
                decode_onehot = found_index;
            end else begin
                decode_onehot = -3;
            end
        end
    endfunction

    task automatic apply_reset;
        begin
            @(negedge clk);
            req = {N_REQ{1'b0}};
            aer_ready = 1'b0;
            rst = 1'b1;
            repeat (3) @(posedge clk);
            @(negedge clk);
            rst = 1'b0;
            aer_ready = 1'b1;
            @(negedge clk);
            if ((aer_valid !== 1'b0) || (fifo_level !== 0)) begin
                $fatal(1, "V1 FIFO did not return idle after reset");
            end
        end
    endtask

    task automatic wait_for_accepts;
        input integer target;
        integer local_wait;
        begin
            local_wait = 0;
            while (accept_count < target) begin
                @(negedge clk);
                local_wait = local_wait + 1;
                if (local_wait > TIMEOUT_CYCLES) begin
                    $fatal(1, "Timeout waiting for %0d accepts (got %0d)",
                           target, accept_count);
                end
            end
            if (accept_count != target) begin
                $fatal(1, "Accept count skipped target %0d (got %0d)",
                       target, accept_count);
            end
        end
    endtask

    task automatic wait_for_emits;
        input integer target;
        integer local_wait;
        begin
            local_wait = 0;
            while (emit_count < target) begin
                @(negedge clk);
                local_wait = local_wait + 1;
                if (local_wait > TIMEOUT_CYCLES) begin
                    $fatal(1, "Timeout waiting for %0d emits (got %0d)",
                           target, emit_count);
                end
            end
            if (emit_count != target) begin
                $fatal(1, "Emit count skipped target %0d (got %0d)",
                       target, emit_count);
            end
        end
    endtask

    task automatic accept_one;
        input integer request_index;
        integer start_accepts;
        begin
            start_accepts = accept_count;
            @(negedge clk);
            req = {N_REQ{1'b0}};
            req[request_index] = 1'b1;
            wait_for_accepts(start_accepts + 1);
            if (last_ack != request_index) begin
                $fatal(1, "Request %0d acknowledged %0d",
                       request_index, last_ack);
            end
            req = {N_REQ{1'b0}};
        end
    endtask

    task automatic round_trip_one;
        input integer request_index;
        integer start_emits;
        begin
            start_emits = emit_count;
            accept_one(request_index);
            wait_for_emits(start_emits + 1);
            if (queue_read != queue_write) begin
                $fatal(1, "Single-event scoreboard did not drain");
            end
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            queue_write = 0;
            queue_read = 0;
            accept_count = 0;
            emit_count = 0;
            decoded_ack = -1;
            last_ack = -1;
            max_fifo_level = 0;
            stall_cycles = 0;
            prior_stall = 1'b0;
            stalled_addr = {ADDR_W{1'b0}};
            for (monitor_index = 0; monitor_index < N_REQ;
                 monitor_index = monitor_index + 1) begin
                service_count[monitor_index] = 0;
            end
        end else begin
            decoded_ack = decode_onehot(req_ack);
            if (decoded_ack == -2) begin
                $fatal(1, "req_ack contains X/Z");
            end else if (decoded_ack == -3) begin
                $fatal(1, "req_ack is multi-hot");
            end

            if (fifo_level > FIFO_DEPTH) begin
                $fatal(1, "FIFO level %0d exceeds depth %0d",
                       fifo_level, FIFO_DEPTH);
            end
            if (fifo_level > max_fifo_level) begin
                max_fifo_level = fifo_level;
            end

            if (prior_stall) begin
                if ((aer_valid !== 1'b1) || (aer_addr !== stalled_addr)) begin
                    $fatal(1,
                           "FIFO output changed while stalled: expected %0d got valid=%b addr=%0d",
                           stalled_addr, aer_valid, aer_addr);
                end
            end
            prior_stall = (aer_valid === 1'b1) && (aer_ready === 1'b0);
            if (prior_stall) begin
                stalled_addr = aer_addr;
                stall_cycles = stall_cycles + 1;
            end

            if ((aer_valid === 1'b1) && (aer_ready === 1'b1)) begin
                if (queue_read >= queue_write) begin
                    $fatal(1, "Output %0d with empty scoreboard", aer_addr);
                end
                if (aer_addr !== expected[queue_read]) begin
                    $fatal(1, "FIFO order mismatch: expected %0d got %0d",
                           expected[queue_read], aer_addr);
                end
                queue_read = queue_read + 1;
                emit_count = emit_count + 1;
            end

            if (decoded_ack >= 0) begin
                if (req[decoded_ack] !== 1'b1) begin
                    $fatal(1, "Ack %0d is not a subset of req", decoded_ack);
                end
                if (queue_write >= MAX_QUEUE) begin
                    $fatal(1, "Scoreboard overflow");
                end
                expected[queue_write] = decoded_ack;
                queue_write = queue_write + 1;
                accept_count = accept_count + 1;
                service_count[decoded_ack] = service_count[decoded_ack] + 1;
                last_ack = decoded_ack;
            end
        end
    end

    initial begin
        repeat (TIMEOUT_CYCLES) @(posedge clk);
        $fatal(1, "Global timeout in tb_aer_v1_fifo");
    end

    initial begin
        rst = 1'b1;
        req = {N_REQ{1'b0}};
        aer_ready = 1'b0;
        single_checks = 0;
        directed_capacity = 0;
        fairness_low = 0;
        fairness_victim = 0;
        reset_stall_checks = 0;

        if ((FIFO_DEPTH < 1) || (N_ROWS < 2) || (N_COLS < 2) ||
            (N_ROWS != N_COLS) || ((N_ROWS & (N_ROWS - 1)) != 0) ||
            ((N_COLS & (N_COLS - 1)) != 0) ||
            (CAPACITY_BASE + FIFO_DEPTH + 1 >= N_REQ)) begin
            $fatal(1, "Unsupported tb_aer_v1_fifo parameter configuration");
        end

        repeat (4) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        aer_ready = 1'b1;
        @(negedge clk);

        // Complete address mapping check through arbiter + FIFO.
        for (test_index = 0; test_index < N_REQ; test_index = test_index + 1) begin
            round_trip_one(test_index);
            single_checks = single_checks + 1;
        end

        // A reset while a valid output is stalled must abandon all buffered
        // events and return both valid and FIFO occupancy to zero.
        apply_reset();
        aer_ready = 1'b0;
        accept_one(RESET_REQUEST_INDEX);
        wait_cycles = 0;
        while (aer_valid !== 1'b1) begin
            @(negedge clk);
            wait_cycles = wait_cycles + 1;
            if (wait_cycles > 20) begin
                $fatal(1, "Timeout creating stalled FIFO output");
            end
        end
        repeat (3) @(negedge clk);
        apply_reset();
        reset_stall_checks = 1;

        // Keep a request asserted through synchronous reset. Reset must gate
        // acknowledge, clear all valid state, and create no post-reset ghost.
        @(negedge clk);
        req[RESET_REQUEST_INDEX] = 1'b1;
        aer_ready = 1'b0;
        rst = 1'b1;
        repeat (2) begin
            @(posedge clk);
            @(negedge clk);
            if ((|req_ack) || (aer_valid !== 1'b0) || (fifo_level !== 0)) begin
                $fatal(1, "Request was acknowledged or retained during reset");
            end
        end
        req = {N_REQ{1'b0}};
        rst = 1'b0;
        aer_ready = 1'b1;
        repeat (3) @(negedge clk);
        if ((aer_valid !== 1'b0) || (emit_count != 0) ||
            (queue_read != queue_write)) begin
            $fatal(1, "Ghost event appeared after request-held reset");
        end
        reset_stall_checks = 2;

        // With the consumer blocked, capacity is FIFO_DEPTH entries plus the
        // arbiter's registered holding slot. The following request must wait.
        aer_ready = 1'b0;
        for (test_index = 0; test_index < FIFO_DEPTH + 1;
             test_index = test_index + 1) begin
            accept_one(CAPACITY_BASE + test_index);
        end
        directed_capacity = accept_count;
        if (directed_capacity != FIFO_DEPTH + 1) begin
            $fatal(1, "Expected buffered capacity %0d, got %0d",
                   FIFO_DEPTH + 1, directed_capacity);
        end

        @(negedge clk);
        req = {N_REQ{1'b0}};
        req[CAPACITY_BASE + FIFO_DEPTH + 1] = 1'b1;
        repeat (4) begin
            @(negedge clk);
            if (accept_count != directed_capacity) begin
                $fatal(1, "Accepted beyond blocked capacity");
            end
        end
        release_accepts_before = accept_count;
        release_emits_before = emit_count;
        aer_ready = 1'b1;
        @(posedge clk);
        @(negedge clk);
        if ((accept_count != release_accepts_before + 1) ||
            (emit_count != release_emits_before + 1) ||
            (fifo_level != FIFO_DEPTH)) begin
            $fatal(1,
                   "Full FIFO pop/push inserted a bubble: accepts %0d->%0d emits %0d->%0d level=%0d",
                   release_accepts_before, accept_count,
                   release_emits_before, emit_count, fifo_level);
        end
        req = {N_REQ{1'b0}};
        directed_capacity = directed_capacity + 1;
        wait_for_emits(directed_capacity);
        if (max_fifo_level != FIFO_DEPTH) begin
            $fatal(1, "FIFO never reached depth %0d (max %0d)",
                   FIFO_DEPTH, max_fifo_level);
        end
        if (stall_cycles == 0) begin
            $fatal(1, "No FIFO output stall observed");
        end

        // Two continuously replenished sources must receive exactly equal
        // service for an even number of round-robin acceptance opportunities.
        apply_reset();
        @(negedge clk);
        req[0] = 1'b1;
        req[VICTIM_INDEX] = 1'b1;
        wait_for_accepts(RR_GRANTS);
        req = {N_REQ{1'b0}};
        wait_for_emits(RR_GRANTS);
        fairness_low = service_count[0];
        fairness_victim = service_count[VICTIM_INDEX];
        if ((fairness_low != RR_GRANTS/2) ||
            (fairness_victim != RR_GRANTS/2)) begin
            $fatal(1, "RR FIFO fairness failed: low=%0d victim=%0d",
                   fairness_low, fairness_victim);
        end
        if (queue_read != queue_write) begin
            $fatal(1, "Final V1 FIFO scoreboard is not empty");
        end

        $display("AER_V1_FIFO_PASS depth=%0d singles=%0d capacity=%0d rr=%0d/%0d reset_stall=%0d",
                 FIFO_DEPTH, single_checks, FIFO_DEPTH + 1,
                 fairness_low, fairness_victim, reset_stall_checks);
        $finish;
    end

endmodule
