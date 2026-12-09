// Integrated clock gate. In simulation: a latch that is transparent while the
// clock is low, so the enable cannot glitch the gated clock. For synthesis
// (-DSYNTH_ICG) the module wraps the sky130 library ICG cell directly, so the
// netlist uses the same cell the timing and power tools characterise.
module sram_icg (
    input  clk,
    input  en,
    output gclk
);
`ifdef SYNTH_ICG
    sky130_fd_sc_hd__dlclkp_1 u_cg (.CLK(clk), .GATE(en), .GCLK(gclk));
`else
    reg en_l;
    always_latch if (!clk) en_l = en;
    assign gclk = clk & en_l;
`endif
endmodule
