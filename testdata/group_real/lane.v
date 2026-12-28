`timescale 1ns/1ps
module LANE #(parameter W = 8) (input clk);
wire             valid;
wire             ready;
wire [3:0]       len;
generate if (1) begin : g_cmd
    CMD_M U_CMD (.clk(clk), .m_axis_desc_valid(valid), .m_axis_desc_ready(ready), .m_axis_desc_len(len));
end endgenerate
CMD_S U_SINK (.clk(clk), .s_axis_desc_valid(valid), .s_axis_desc_ready(ready), .s_axis_desc_len(len),
              .s_axis_desc_tag({2{1'b0}}));
endmodule

// An error the group commands must live with: nothing here is touched.
module BROKEN (input clk);
wire x = no_such_name;
endmodule
