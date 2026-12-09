// Operand isolation: y follows a while en is high, else 0.
// This is its own module on purpose. The synthesis flow keeps the hierarchy, so
// ABC cannot see through this AND and rewrite it away. Inside the read mux the
// isolation is logically redundant with the output masking, and without the
// module boundary ABC removes it and the address toggles the whole mux tree.
module sram_iso #(
    parameter N = 1
) (
    input  [N-1:0] a,
    input          en,
    output [N-1:0] y
);
    assign y = a & {N{en}};
endmodule
