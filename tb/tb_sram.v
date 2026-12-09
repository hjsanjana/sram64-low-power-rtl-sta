// Self-checking testbench for sram64. Runs unchanged on the RTL (Verilator,
// Icarus) and on the synthesized gate-level netlist (Icarus).
//
// Plusargs:
//   +vec=<file>   replay an op file (see scripts/gen_vectors.py) as the
//                 measured window; the waveform dump covers only that window
//   +n=<count>    number of ops in the vector file
//   +vcd=<file>   waveform for activity-based power (gate-level runs); starts
//                 with the vector window and ends with it
//   +rand=<count> random regression ops (default 20000)
//   +quick        only fill/read-back the array, then the vector window
//
// Op word (96 bits, hex): {wdata[63:0], addr[15:0], be[7:0], ctrl[7:0]}
//   ctrl[0]=ce  ctrl[1]=we  ctrl[2]=sleep
`timescale 1ns/1ps
module tb;
    parameter DEPTH = 256;
    parameter AW    = 8;
    parameter ARCH  = 0;
    localparam W = 64, BE = 8;

    reg           clk = 1'b0;
    reg           ce = 0, we = 0, sleep = 0;
    reg  [BE-1:0] be = 0;
    reg  [AW-1:0] addr = 0;
    reg  [W-1:0]  wdata = 0;
    wire [W-1:0]  rdata;

`ifdef GATE
    // synthesized netlist: already specialised, no parameters to set
    sram64 dut (
`else
    sram64 #(.DEPTH(DEPTH), .AW(AW), .ARCH(ARCH)) dut (
`endif
        .clk(clk), .ce(ce), .we(we), .sleep(sleep),
        .be(be), .addr(addr), .wdata(wdata), .rdata(rdata));

    always #5 clk = ~clk;

    reg [W-1:0] model [0:DEPTH-1];
    reg [W-1:0] last_read;          // value rdata must hold (ARCH 1/2)
    reg         have_read = 1'b0;   // rdata is X until the first read
    integer errors = 0, checks = 0;
    integer seed = 32'h5eed;
    integer i, j, n_rand, n_vec;
    reg [8*256-1:0] vecfile, vcdfile;
    reg [95:0] vec [0:65535];

    // one clock cycle with the given inputs; model + checks
    task cycle(input c, input w, input s, input [BE-1:0] b,
               input [AW-1:0] a, input [W-1:0] d);
        reg [W-1:0] m, exp;
        integer k;
        reg is_read;
        begin
            @(negedge clk);
            ce = c; we = w; sleep = s; be = b; addr = a; wdata = d;
            @(posedge clk);
            is_read = 1'b0;
            if (c && !s) begin
                if (w) begin
                    m = model[a];
                    for (k = 0; k < BE; k = k + 1)
                        if (b[k]) m[k*8 +: 8] = d[k*8 +: 8];
                    model[a] = m;
                end else begin
                    exp = model[a];
                    is_read = 1'b1;
                end
            end
            #1;
            if (is_read) begin
                checks = checks + 1;
                last_read = exp;
                have_read = 1'b1;
                if (rdata !== exp) begin
                    errors = errors + 1;
                    if (errors < 10)
                        $display("MISMATCH addr=%0d got=%h exp=%h t=%0t", a, rdata, exp, $time);
                end
            end else if (ARCH != 0 && have_read) begin
                // ARCH 1/2 hold the output register when no read happens
                checks = checks + 1;
                if (rdata !== last_read) begin
                    errors = errors + 1;
                    if (errors < 10)
                        $display("HOLD VIOLATION got=%h exp=%h t=%0t", rdata, last_read, $time);
                end
            end
        end
    endtask

    function [W-1:0] rnd64(input integer unused);
        begin
            rnd64 = {$random(seed), $random(seed)};
        end
    endfunction

    reg [AW-1:0] ra;
    reg [7:0] rb;
    integer sel;
    reg quick;
    initial begin
        if (!$value$plusargs("rand=%d", n_rand)) n_rand = 20000;
        n_vec = 0;
        last_read = {W{1'b0}};

        // 1. fill every word, then read every word back
        for (i = 0; i < DEPTH; i = i + 1) model[i] = {W{1'b0}};
        cycle(1, 1, 0, 8'hFF, 0, 64'h0);            // first op defines last_read via a read below
        cycle(1, 0, 0, 8'h00, 0, 64'h0);
        for (i = 0; i < DEPTH; i = i + 1) cycle(1, 1, 0, 8'hFF, i, rnd64(0));
        for (i = 0; i < DEPTH; i = i + 1) cycle(1, 0, 0, 8'h00, i, 64'h0);

        quick = $test$plusargs("quick");

        // 2. every byte-lane mask on a few addresses
        for (i = 0; i < (quick ? 0 : 256); i = i + 1) begin
            ra = (i * 7) % DEPTH;
            cycle(1, 1, 0, 8'hFF, ra, rnd64(0));
            cycle(1, 1, 0, i[7:0], ra, rnd64(0));
            cycle(1, 0, 0, 8'h00, ra, 64'h0);
        end

        // 3. sleep: writes and reads are ignored, contents survive
        for (i = 0; i < (quick ? 0 : 8); i = i + 1) cycle(1, 1, 0, 8'hFF, (i * 37) % DEPTH, rnd64(0));
        for (i = 0; i < (quick ? 0 : 40); i = i + 1)
            cycle(1, i[0], 1, 8'hFF, $random(seed), rnd64(0));   // ce=1 but asleep
        for (i = 0; i < (quick ? 0 : 8); i = i + 1) cycle(1, 0, 0, 8'h00, (i * 37) % DEPTH, 64'h0);

        // 4. random regression: reads, writes, idle, sleep
        for (i = 0; i < (quick ? 0 : n_rand); i = i + 1) begin
            sel = $random(seed) & 15;
            ra  = $random(seed);
            rb  = $random(seed);
            if (sel < 6)       cycle(1, 0, 0, rb, ra, rnd64(0));             // read
            else if (sel < 11) cycle(1, 1, 0, rb, ra, rnd64(0));             // write
            else if (sel < 13) cycle(0, $random(seed), 0, rb, ra, rnd64(0)); // idle, bus noise
            else if (sel < 14) cycle(1, $random(seed), 1, rb, ra, rnd64(0)); // asleep
            else               cycle(1, 0, 0, 8'h00, ra, 64'h0);             // read
        end

        // 5. measured window: replay a workload; dump only this window
        if ($value$plusargs("vec=%s", vecfile)) begin
            if (!$value$plusargs("n=%d", n_vec)) n_vec = 1000;
            $readmemh(vecfile, vec);
            // settle one idle cycle so the window starts from a known state,
            // then start the dump: the VCD covers exactly the replayed window
            cycle(0, 0, 0, 8'h00, 0, 64'h0);
            if ($value$plusargs("vcd=%s", vcdfile)) begin
                $dumpfile(vcdfile);
                $dumpvars(0, dut);
            end
            for (j = 0; j < n_vec; j = j + 1)
                cycle(vec[j][0], vec[j][1], vec[j][2], vec[j][15:8],
                      vec[j][16 +: AW], vec[j][95:32]);
        end

        if (errors == 0) $display("TB PASS: %0d checks, ARCH=%0d, DEPTH=%0d", checks, ARCH, DEPTH);
        else begin
            $display("TB FAIL: %0d errors in %0d checks", errors, checks);
            $fatal(1, "testbench failed");
        end
        $finish;
    end
endmodule
