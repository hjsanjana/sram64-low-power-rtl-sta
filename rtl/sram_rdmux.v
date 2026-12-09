// Read multiplexer.
//   ARCH 0/1  one flat DEPTH:1 mux per bit. The address always propagates
//             through it, whether or not a read is in progress.
//   ARCH 2    banked: each bank has its own (DEPTH/NBANKS):1 mux whose local
//             address is forced to 0 unless that bank is being read, and whose
//             output is masked the same way. Unselected banks see constant
//             inputs and do not toggle; the 4 masked outputs are OR-ed.
module sram_rdmux #(
    parameter DEPTH  = 256,
    parameter AW     = 8,
    parameter W      = 64,
    parameter NBANKS = 4,
    parameter ARCH   = 0
) (
    input  [AW-1:0]      addr,
    /* verilator lint_off UNUSEDSIGNAL */
    input                re,      // only used by the banked (ARCH 2) read path
    /* verilator lint_on UNUSEDSIGNAL */
    input  [DEPTH*W-1:0] q,
    output [W-1:0]       dout
);
    localparam BD  = DEPTH / NBANKS;
    localparam BAW = AW - $clog2(NBANKS);
    genvar k;
    generate
        if (ARCH < 2) begin : g_flat
            assign dout = q[addr*W +: W];
        end else begin : g_banked
            wire [NBANKS*W-1:0] bout;
            for (k = 0; k < NBANKS; k = k + 1) begin : g_bank
                wire              bsel = re & (addr[AW-1:BAW] == k);
                wire [BAW-1:0]    la;                      // local address, 0 unless selected
                sram_iso #(.N(BAW)) u_iso (.a(addr[BAW-1:0]), .en(bsel), .y(la));
                wire [BD*W-1:0]   bq   = q[k*BD*W +: BD*W];
                assign bout[k*W +: W] = bq[la*W +: W] & {W{bsel}};
            end
            // OR the (masked) bank outputs together
            wire [(NBANKS+1)*W-1:0] acc;
            assign acc[W-1:0] = {W{1'b0}};
            for (k = 0; k < NBANKS; k = k + 1) begin : g_or
                assign acc[(k+1)*W +: W] = acc[k*W +: W] | bout[k*W +: W];
            end
            assign dout = acc[NBANKS*W +: W];
        end
    endgenerate
endmodule
