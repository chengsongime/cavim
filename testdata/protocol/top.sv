module TOP(input logic pixel, core, input logic [3:0] narrow);
    SOURCE U_A(.clk(pixel));
    SINK U_B(.clk(core), .bad_data(narrow));
    SINK U_SAME(.clk(pixel));
    SINK U_UNKNOWN(.clk(core & pixel));
    LEFT U_L(.c(pixel));
    RIGHT U_R(.c(core));
endmodule
