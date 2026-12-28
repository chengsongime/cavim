// What `k` is only the parameter says: a use nobody can tell.
module C #(
    parameter type item_t = types_pkg::in_t
) (
    input  item_t [1:0][1:0] k,
    output logic             q
);
    assign q = k[1][0].mm;
endmodule
