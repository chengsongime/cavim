module top (
  input  logic clk_i,
  input  logic scan,
  output logic q_o
);
  k_inc u_inc (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .q_o    (q_o)
  );
  k_macro u_macro (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .q_o    (q_o)
  );
  k_lost u_lost (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .q_o    (q_o)
  );
  k_both u_both (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .q_o    (q_o)
  );
  k_front u_front (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .q_o    (q_o)
  );
  k_own u_own (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .q_o    (q_o)
  );
  k_body #(
    .A (1),
    .D (8),
    .F (9)
  ) u_body (
    .clk_i  (clk_i),
    .q_o    (q_o)
  );
  k_body95 #(
    .A (1),
    .D (8),
    .F (9)
  ) u_body95 (
    .clk_i  (clk_i),
    .q_o    (q_o)
  );
  k_param #(
    .A (1),
    .D (8),
    .F (9)
  ) u_param (
    .clk_i  (clk_i),
    .q_o    (q_o)
  );
  k_name #(
    .A (1),
    .D (8),
    .F (9)
  ) u_name (
    .clk_i  (clk_i),
    .q_o    (q_o)
  );
  k_neg u_neg (
    .clk_i  (clk_i),
    .scan_i (scan),
    .q_o    (q_o)
  );
  k_loc u_loc (
    .clk_i  (clk_i),
    .old_i  (scan),
    .test_i (scan),
    .dft_i  (scan),
    .q_o    (q_o)
  );
  k_files #(
    .A (1),
    .B (5),
    .D (8),
    .F (9),
    .G (6),
    .H (7)
  ) u_files (
    .clk_i  (clk_i),
    .q_o    (q_o)
  );
  k_last #(
    .A (1),
    .D (8),
    .F (9)
  ) u_last (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .func_i (scan),
    .q_o    (q_o)
  );
  k_twice u_twice (
    .clk_i  (clk_i),
    .scan_i (scan),
    .old_i  (scan),
    .never_i (scan),
    .q_o    (q_o)
  );
  k_brings #(
    .A (1),
    .D (8),
    .F (9),
    .G (6),
    .H (7),
    .K (3)
  ) u_brings (
    .clk_i (clk_i),
    .q_o   (q_o)
  );
endmodule
