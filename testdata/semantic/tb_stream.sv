`timescale 1ns/1ps
module TB_STREAM;
logic clk = 0;
logic rst_n = 0;
logic in_valid = 0;
logic in_ready;
logic [7:0] in_data;
logic tx;
logic sts_busy;
logic [1:0] cfg_mode;
logic [15:0] cfg_div;
logic stalled = 0;

CHIP_TOP U_DUT (.*);
always #5 clk = ~clk;

initial begin
    #50000;
    $fatal(1, "timeout");
end

// Check at the accepting edge, before delayed register updates.
always @(posedge clk) begin
    if (in_valid && !in_ready) stalled = 1;
end

task automatic check_bit(input logic expected);
    repeat (cfg_div + 1) begin
        if (tx !== expected || sts_busy !== 1'b1)
            $fatal(1, "bad UART bit at %t", $time);
        @(negedge clk);
    end
endtask

task automatic burst(input integer length);
    integer sent, received, bit_idx;
    logic [7:0] expected;
    fork
        begin
            for (sent = 0; sent < length; sent = sent + 1) begin
                in_data = 8'hf0 + sent;
                in_valid = 1;
                do @(posedge clk); while (in_ready !== 1'b1);
                @(negedge clk);
            end
            in_valid = 0;
        end
        begin
            for (received = 0; received < length; received = received + 1) begin
                expected = 8'hf0 + received;
                case (cfg_mode)
                    1: expected = expected + 1;
                    2: expected = expected << 1;
                    default: ;
                endcase
                while (tx !== 1'b0) @(negedge clk);
                check_bit(0);
                for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1)
                    check_bit(expected[bit_idx]);
                check_bit(1);
                if (sts_busy !== 1'b0) $fatal(1, "missing idle");
            end
        end
    join
    repeat (5) begin
        @(negedge clk);
        if (tx !== 1'b1 || sts_busy !== 1'b0) $fatal(1, "unexpected frame");
    end
endtask

initial begin
    cfg_div = 0;
    cfg_mode = 0;
    repeat (3) @(negedge clk);
    if (tx !== 1'b1 || sts_busy !== 1'b0) $fatal(1, "reset");
    rst_n = 1;
    burst(40);
    if (!stalled) $fatal(1, "FIFO never filled");
    cfg_div = 2;
    cfg_mode = 1;
    burst(17);
    cfg_mode = 2;
    burst(3);
    $display("PASS 60 UART frames with backpressure");
    $finish;
end
endmodule
