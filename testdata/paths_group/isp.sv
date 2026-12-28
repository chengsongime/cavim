// 图像处理
module ISP();
    wire [11:0] local_data; // 本地数据
    SRC U_SRC (
        .out_data(local_data)  // 输出
    );
endmodule
