// 64-bit synchronous single-port SRAM macro model (default 256 x 64 = 16 Kbit).
//
//   ce, we     op = write if ce&we, read if ce&~we, else idle
//   be[7:0]    byte-lane write enables
//   sleep      data-retention mode: all operations are ignored and no clock
//              reaches the array; stored data is kept
//   rdata      registered read data, valid in the cycle after a read
//
// ARCH selects the low-power architecture (see sram_array / sram_rdmux):
//   0 baseline   enable flops; output register loads every cycle
//   1 gated      per-(row,lane) clock gates; output register clock-gated
//   2 banked     ARCH 1 + banked read mux with operand isolation + per-bank
//                write-data isolation
// Functionally all three are identical for valid reads; ARCH 1 and 2 also
// hold rdata when no read happens (ARCH 0 does not).
module sram64 #(
    parameter DEPTH  = 256,
    parameter AW     = 8,
    parameter W      = 64,
    parameter BE     = 8,
    parameter NBANKS = 4,
    parameter ARCH   = 0
) (
    input            clk,
    input            ce,
    input            we,
    input            sleep,
    input  [BE-1:0]  be,
    input  [AW-1:0]  addr,
    input  [W-1:0]   wdata,
    output [W-1:0]   rdata
);
    wire act = ce & ~sleep;
    wire wr  = act & we;
    wire rd  = act & ~we;

    wire [DEPTH*W-1:0] q;
    wire [W-1:0]       dout;

    sram_array #(.DEPTH(DEPTH), .AW(AW), .W(W), .BE(BE), .NBANKS(NBANKS), .ARCH(ARCH))
        u_array (.clk(clk), .we(wr), .waddr(addr), .be(be), .wdata(wdata), .q(q));

    sram_rdmux #(.DEPTH(DEPTH), .AW(AW), .W(W), .NBANKS(NBANKS), .ARCH(ARCH))
        u_rd (.addr(addr), .re(rd), .q(q), .dout(dout));

    reg [W-1:0] rdata_q;
    generate
        if (ARCH == 0) begin : g_out_free
            always @(posedge clk) rdata_q <= dout;
        end else begin : g_out_gated
            wire gclk_rd;
            sram_icg u_cg_rd (.clk(clk), .en(rd), .gclk(gclk_rd));
            always @(posedge gclk_rd) rdata_q <= dout;
        end
    endgenerate
    assign rdata = rdata_q;
endmodule
