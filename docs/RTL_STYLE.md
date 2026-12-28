# RTL 编码规范

适用于本项目后续编写的 SystemVerilog 示例、模板、片段和代码生成设计。已有工程沿用自己的约定，第三方 IP 和工具生成的端口保留原名。工程的 `lazyverilog.toml` 决定实际 lint 规则。

## 先按功能命名，再按接口分组

信号名回答“这是什么、属于哪个接口”。端口方向看 `input`、`output`、`inout`，寄存器行为看时序逻辑。新代码省去方向标记 `i_`、`o_`、`_i`、`_o` 和实现标记 `w_`、`r_`，也不要求每个寄存器都有 `_q`、`_d`。

| 对象 | 约定 | 示例 |
|---|---|---|
| 文件、模块、实例 | 文件名小写，模块名大写，实例以 `U_` 开头并大写 | `uart_tx.sv`、`UART_TX`、`U_UART_TX` |
| 参数、局部参数、枚举值 | 大写，单词间用下划线 | `DATA_WIDTH`、`FIFO_DEPTH`、`WAIT_DATA` |
| 端口、内部信号、类型 | 小写，单词间用下划线 | `pixel_cnt`、`fifo_full`、`state_t` |
| 时钟、复位 | 多时钟域加域名，低有效加 `_n` | `clk`、`rst_n`、`axi_clk`、`axi_rst_n`、`cs_n` |
| 控制、状态 | 名称说明作用 | `cnt_en`、`cnt_clr`、`frame_done`、`overflow_err`、`flush_req`、`flush_ack` |

代码按功能分段，RTL 注释用英文。寄存器赋值带延迟：在模块体声明 `parameter DLY = 0.1;`，时序非阻塞赋值包括复位分支都写 `<= #DLY`。仿真时间单位为 1 ns 时，精度应不粗于 100 ps。

## 接口与顶层连线

使用 `<接口名>_<信号功能>`。端口声明、内部连线声明、例化映射都将同组成员连续排列，组间留空行。按接口分组时保留握手的两个方向。例如 `in_ready` 是接收端的输出，仍属于 `in` 组。

| 接口 | 同组信号示例 |
|---|---|
| 输入流、输出流 | `in_valid`、`in_ready`、`in_data`、`in_last` 和对应的 `out_*` |
| FIFO 写、读 | `wr_valid`、`wr_ready`、`wr_data` 和 `rd_valid`、`rd_ready`、`rd_data` |
| 图像流 | `isp_valid`、`isp_ready`、`isp_data`、`isp_sof`、`isp_eof`、`isp_sol`、`isp_eol` |
| AXI | `axi_mst_awaddr`、`axi_mst_awvalid`、`axi_mst_awready`，从端用 `axi_slv_*` |
| 其他总线与存储 | `axis_mst_tdata`、`apb_slv_paddr`、`ahb_mst_haddr`、`sram_wdata` |
| 配置、状态、中断、调试、寄存器访问 | `cfg_width`、`sts_busy`、`irq_done`、`dbg_sel`、`reg_addr`、`reg_wdata` |

`:cvconnectcheck` 按以下项目基线提示缺项。协议字段忽略大小写检查重复，实际连线保持大小写精确匹配。`mst`、`out` 表示发起端，`slv`、`in` 表示接收端。没有角色后缀时按已识别字段的方向推断。自定义扩展字段仍做两端兼容性检查。

| 接口 | 基线字段 | 从接收端返回的基线字段 |
|---|---|---|
| [AXI](https://developer.arm.com/documentation/ihi0022/latest/) | AW、W、B、AR、R 各自的 valid 和 ready，加 awaddr、wdata、wstrb、bresp、araddr、rdata、rresp | awready、wready、bvalid、bresp、arready、rvalid、rdata、rresp |
| [APB](https://developer.arm.com/documentation/ihi0024/latest/) | paddr、psel、penable、pwrite、pwdata、prdata、pready | prdata、pready |
| [AXI-Stream](https://developer.arm.com/documentation/ihi0051/latest/) | tvalid、tready、tdata | tready |
| Stream | valid、ready、data（有其他载荷字段时不要求 data） | ready |

检查覆盖握手位宽、AXI4 常用控制字段和数据字节选通比例。允许部分接口，不校验总线事务时序。时钟域不明时按 `unknown` 处理，请核对 `clock_domains` 并独立完成 CDC 签核。

AXI 保留协议字段拼写，按 AW、W、B、AR、R 通道分段。多个接口优先用功能区分，如 `isp_axi_mst_*`、`dma_axi_mst_*`。同构通道可用 `axi_mst0_*`、`axi_mst1_*`。

子模块按本地角色命名，顶层按这条链路的用途命名。例如将 `U_ISP.out` 接到 `U_DMA.in`，顶层使用 `isp` 组。下表中的组名是端口名前缀。

| U_ISP | 顶层信号 | U_DMA | 驱动端 |
|---|---|---|---|
| `out_valid` | `isp_valid` | `in_valid` | U_ISP |
| `out_ready` | `isp_ready` | `in_ready` | U_DMA |
| `out_data` | `isp_data` | `in_data` | U_ISP |
| `out_last` | `isp_last` | `in_last` | U_ISP |

## 状态机、计数器与流水线

单个状态机用 `cur_st`、`nxt_st`。多个状态机按功能区分，如 `wr_cur_st`、`wr_nxt_st` 和 `rd_cur_st`、`rd_nxt_st`，枚举值相应使用 `WR_IDLE`、`RD_IDLE` 等。

普通寄存器直接用 `pixel_cnt`、`wr_ptr`、`busy`。确实要单独计算下一值时再声明 `nxt_pixel_cnt`、`nxt_wr_ptr`。固定延迟用 `isp_data_d1`、`isp_data_d2`，对应控制信号用 `isp_valid_d1`、`isp_valid_d2`。有停顿或背压时优先按处理阶段命名，如 `decode_data`、`execute_data`。

下面的单拍传输控制器在启动后等待输入握手，接收一次后回到空闲状态。

```systemverilog
module RX_CTRL (
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    // Input stream
    input  logic in_valid,
    output logic in_ready
);

parameter DLY = 0.1;
typedef enum logic {IDLE, WAIT_DATA} state_t;
state_t cur_st, nxt_st;

assign in_ready = (cur_st == WAIT_DATA);

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        cur_st <= #DLY IDLE;
    else
        cur_st <= #DLY nxt_st;
end

always_comb begin
    nxt_st = cur_st;
    case (cur_st)
        IDLE:      if (start)                nxt_st = WAIT_DATA;
        WAIT_DATA: if (in_valid && in_ready) nxt_st = IDLE;
        default:                             nxt_st = IDLE;
    endcase
end

endmodule
```

## 工具适配

- [Demo](../demo/rtl/chip_top.sv)、RTL 和顶层模板、[片段](EXTRAS.md#代码模板)已采用上述命名。随包格式器会合并端口间的空行，模板用接口标题保留分组。已有工程继续沿用自己的配置。
- AutoFF 识别模块体内的 `cur_st/nxt_st`、`<功能>_cur_st/<功能>_nxt_st` 和 `<名称>/nxt_<名称>`。类型写法需一致，可分行、可颠倒顺序。仍支持旧式同一条声明中两个信号、一个匹配 `[autoff] register_pattern`（默认 `^r_`）。没有设置它时，`<名称>_d/<名称>_q` 也是一对。不从其他模块、过程局部变量、generate 块或未打包数组推断配对。
- 在声明上使用 `:cvaction` → AutoFF，或在模块内选 AutoFF All。先写好 `always_ff` 的复位和采样分支，两个分支都要有 `begin/end`，`end` 前只留缩进。工具把 `if` 当作复位、`else` 当作采样，需在预览中核对分支和时钟。多个来源或多个可用时序块时按寄存器选择，取消任意一步会放弃整次操作。已有分支赋值保留，按工程设置生成 `#DLY`。
- 缺少状态复位时，本模块直接定义的枚举列出成员供选择。`cur_st` 等使用外部类型或逻辑向量时，显式输入 `pkg::IDLE`、`IDLE` 或 `2'b01` 等编码。输入的外部名称和编码位宽由使用者核对。普通数据寄存器默认复位到 `'0`。
- AutoInst 按模块端口顺序展开，保留切片、拼接、常量、显式空接和命名参数。默认 `{port}` 下，若同组至少两个已有简单连接指向同一前缀且字段匹配，例如 `out_valid(isp_valid)`、`out_ready(isp_ready)`，缺失的 `out_last` 补成 `out_last(isp_last)`。有冲突时用原端口名，显式配置的其他命名模板优先。位置连接、`.*`、实例数组和一条语句内多个实例不自动改写。
- AutoWire 默认按首次映射顺序声明有驱动的信号，包括由下游输出的 `ready`，不补仅有输入的信号。Interface 优先沿用已显示的驱动线。Interface 和 Connect 对 `out_*` 到 `in_*` 的流按生产者实例推荐线名，反向 `ready` 沿用同组前缀。
- 目前可用 `:cvinterface` 和 `:cvconnect` 逐对连接端口。同层按组连接用 `:cvconnectgroup U_ISP.out U_DMA.in isp` 或双实例表 `gC`，跨层可用 `:cvconnectgroup U_ISP.U_SRC.out U_DMA.U_DST.in isp`，导出用 `:cvconnectexport U_ISP_CORE.out isp`。保留反向字段的实际方向。
