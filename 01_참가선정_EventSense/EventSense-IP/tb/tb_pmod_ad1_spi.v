`timescale 1ns / 1ps

// Self-checking testbench for pmod_ad1_spi with an AD7476A behavioral model.
// The model launches bits on CS/SCLK falling edges with a realistic 20 ns
// data-access delay (datasheet max 40 ns at 3.3 V) to prove the master's
// capture timing has margin.
module tb_pmod_ad1_spi;

    reg clk = 0;
    reg rst = 1;
    reg start = 0;
    wire busy;
    wire done;
    wire [11:0] data0;
    wire [11:0] data1;
    wire cs_n;
    wire sclk;
    wire sdata0;
    wire sdata1;

    pmod_ad1_spi #(.CLK_DIV(10)) dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .busy(busy),
        .done(done),
        .data0(data0),
        .data1(data1),
        .cs_n(cs_n),
        .sclk(sclk),
        .sdata0(sdata0),
        .sdata1(sdata1)
    );

    always #5 clk = ~clk;  // 100 MHz

    // ---- AD7476A behavioral model (two independent channels) ----
    reg [11:0] adc0_sample;
    reg [11:0] adc1_sample;
    reg [15:0] mdl_shift0;
    reg [15:0] mdl_shift1;
    reg sd0_r = 1'bz;
    reg sd1_r = 1'bz;
    assign sdata0 = sd0_r;
    assign sdata1 = sd1_r;

    localparam T_ACCESS = 20;  // ns

    always @(negedge cs_n) begin
        mdl_shift0 = {4'b0000, adc0_sample};
        mdl_shift1 = {4'b0000, adc1_sample};
        sd0_r <= #(T_ACCESS) mdl_shift0[15];
        sd1_r <= #(T_ACCESS) mdl_shift1[15];
        mdl_shift0 = {mdl_shift0[14:0], 1'b0};
        mdl_shift1 = {mdl_shift1[14:0], 1'b0};
    end

    always @(negedge sclk) begin
        if (!cs_n) begin
            sd0_r <= #(T_ACCESS) mdl_shift0[15];
            sd1_r <= #(T_ACCESS) mdl_shift1[15];
            mdl_shift0 = {mdl_shift0[14:0], 1'b0};
            mdl_shift1 = {mdl_shift1[14:0], 1'b0};
        end
    end

    always @(posedge cs_n) begin
        sd0_r <= #(T_ACCESS) 1'bz;
        sd1_r <= #(T_ACCESS) 1'bz;
    end

    // ---- Frame length check ----
    integer fall_edges;
    always @(negedge sclk) if (!cs_n) fall_edges = fall_edges + 1;

    task run_conversion(input [11:0] v0, input [11:0] v1);
        begin
            adc0_sample = v0;
            adc1_sample = v1;
            fall_edges = 0;
            @(posedge clk);
            start <= 1'b1;
            @(posedge clk);
            start <= 1'b0;
            @(posedge done);
            @(posedge clk);
            if (data0 !== v0 || data1 !== v1) begin
                $display("FAIL: sent d0=%h d1=%h, got d0=%h d1=%h", v0, v1, data0, data1);
                $fatal(1);
            end
            if (fall_edges !== 16) begin
                $display("FAIL: %0d SCLK falling edges in frame, expected 16", fall_edges);
                $fatal(1);
            end
            if (cs_n !== 1'b1 || busy !== 1'b0) begin
                $display("FAIL: bus not idle after done");
                $fatal(1);
            end
        end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        rst <= 0;
        repeat (4) @(posedge clk);

        run_conversion(12'h123, 12'hABC);
        run_conversion(12'hFFF, 12'h000);
        run_conversion(12'h800, 12'h001);
        run_conversion(12'h5A5, 12'hA5A);

        $display("PASS: pmod_ad1_spi returned 4/4 correct 12-bit pairs with 16-edge frames");
        $finish;
    end

    initial begin
        #200000;
        $display("FAIL: timeout");
        $fatal(1);
    end

endmodule
