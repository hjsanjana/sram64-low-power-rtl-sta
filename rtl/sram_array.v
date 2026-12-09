// Storage array: DEPTH words of W bits, written in BE byte lanes.
//   ARCH 0  enable flops: every bit has a recirculating enable.
//   ARCH 1  one clock gate per (row, byte lane): the 8 flops of a lane only
//           see a clock edge when that lane is written.
//   ARCH 2  as ARCH 1, plus (a) two-level clock gating: a bank-level clock gate
//           in front of the row/lane gates, so an idle bank's row gates see no
//           clock at all; and (b) write data isolated per bank, so a write bus
//           toggle only reaches the 1/NBANKS of the rows it can write.
module sram_array #(
    parameter DEPTH  = 256,
    parameter AW     = 8,
    parameter W      = 64,
    parameter BE     = 8,
    parameter NBANKS = 4,
    parameter ARCH   = 0
) (
    input                clk,
    input                we,
    input  [AW-1:0]      waddr,
    input  [BE-1:0]      be,
    input  [W-1:0]       wdata,
    output [DEPTH*W-1:0] q
);
    localparam BW  = W / BE;                 // bits per byte lane
    localparam BD  = DEPTH / NBANKS;         // words per bank
    localparam BAW = AW - $clog2(NBANKS);    // bank-local address bits

    // per-bank write data and clock (ARCH 2). The write data is zero unless
    // that bank is being written; the bank clock only runs in that case.
    wire [NBANKS*W-1:0] wdata_bank;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [NBANKS-1:0]   bank_clk;     // only used by ARCH 2
    /* verilator lint_on UNUSEDSIGNAL */
    genvar k, r, b;
    // write address / byte enables (ARCH 2): isolated while no write is in
    // progress, so bus noise does not toggle the row decoders
    wire [AW-1:0] waddr_i;
    wire [BE-1:0] be_i;
    generate
        if (ARCH == 2) begin : g_isowr
            sram_iso #(.N(AW + BE)) u_iso (.a({waddr, be}), .en(we), .y({waddr_i, be_i}));
        end else begin : g_rawwr
            assign waddr_i = waddr;
            assign be_i    = be;
        end
    endgenerate

    generate
        for (k = 0; k < NBANKS; k = k + 1) begin : g_bank
            wire bank_we = we & (waddr_i[AW-1:BAW] == k);
            assign wdata_bank[k*W +: W] = wdata & {W{bank_we}};
            if (ARCH == 2) begin : g_bcg
                sram_icg u_cg (.clk(clk), .en(bank_we), .gclk(bank_clk[k]));
            end else begin : g_nobcg
                assign bank_clk[k] = clk;
            end
        end
    endgenerate

    generate
        for (r = 0; r < DEPTH; r = r + 1) begin : g_row
            wire row_sel = (waddr_i == r);
            wire [W-1:0] wd = (ARCH == 2) ? wdata_bank[(r / BD)*W +: W] : wdata;
            for (b = 0; b < BE; b = b + 1) begin : g_lane
                wire wen = we & row_sel & be_i[b];
                reg [BW-1:0] lane;
                if (ARCH == 0) begin : g_en
                    always @(posedge clk) if (wen) lane <= wd[b*BW +: BW];
                end else begin : g_cg
                    wire gclk;
                    sram_icg u_cg (.clk(bank_clk[r / BD]), .en(wen), .gclk(gclk));
                    always @(posedge gclk) lane <= wd[b*BW +: BW];
                end
                assign q[r*W + b*BW +: BW] = lane;
            end
        end
    endgenerate
endmodule
