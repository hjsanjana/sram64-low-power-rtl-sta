# OpenSTA activity-based power from a gate-level VCD.
# Environment: LIB NETLIST PERIOD(ns) VCD SCOPE
read_liberty $::env(LIB)
read_verilog $::env(NETLIST)
link_design sram64
set period $::env(PERIOD)
source [file join [file dirname [info script]] .. sdc sram.sdc]
read_vcd -scope $::env(SCOPE) $::env(VCD)
report_power -digits 6
# per-instance totals; the hierarchical blocks (u_array, u_rd) come first
report_power -instances [get_cells -hierarchical *] -digits 6
