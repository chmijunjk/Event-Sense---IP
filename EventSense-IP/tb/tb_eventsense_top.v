`timescale 1ns / 1ps

module tb_eventsense_top;

    reg clk;
    reg rst;
    reg in_valid;
    reg [11:0] sample_in;

    wire out_valid;
    wire [11:0] smooth_out;
    wire signed [15:0] baseline_out;
    wire signed [15:0] corrected_out;
    wire freeze_baseline;
    wire event_flag;
    wire signed [15:0] event_value;

    integer i;
    integer raw;
    integer fout;
    integer out_index;

    eventsense_top dut (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .sample_in(sample_in),
        .out_valid(out_valid),
        .smooth_out(smooth_out),
        .baseline_out(baseline_out),
        .corrected_out(corrected_out),
        .freeze_baseline(freeze_baseline),
        .event_flag(event_flag),
        .event_value(event_value)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    always @(posedge clk) begin
        if (rst) begin
            out_index <= 0;
        end else if (out_valid) begin
            $fwrite(
                fout,
                "%0d,%0d,%0d,%0d,%0d,%0d\n",
                out_index,
                smooth_out,
                baseline_out,
                corrected_out,
                event_flag,
                event_value
            );
            out_index <= out_index + 1;
        end
    end

    initial begin
        fout = $fopen("tb_eventsense_output.csv", "w");
        $fwrite(fout, "index,smooth,baseline,corrected,event_flag,event_value\n");

        rst = 1'b1;
        in_valid = 1'b0;
        sample_in = 12'd0;
        out_index = 0;

        repeat (5) @(posedge clk);
        rst = 1'b0;

        for (i = 0; i < 240; i = i + 1) begin
            raw = 900 + (i / 8);

            if (i >= 40 && i < 95) begin
                raw = raw + 420;
            end

            if (i >= 135 && i < 190) begin
                raw = raw + 650;
            end

            if ((i % 17) == 0) begin
                raw = raw + 35;
            end

            if ((i % 23) == 0) begin
                raw = raw - 28;
            end

            @(posedge clk);
            in_valid <= 1'b1;
            sample_in <= raw[11:0];
        end

        @(posedge clk);
        in_valid <= 1'b0;
        sample_in <= 12'd0;

        repeat (20) @(posedge clk);
        $fclose(fout);
        $finish;
    end

endmodule

