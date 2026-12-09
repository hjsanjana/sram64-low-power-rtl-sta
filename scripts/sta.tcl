# OpenSTA: timing report and (optionally) activity-based power.
# Environment: LIB NETLIST PERIOD(ns)  [VCD SCOPE]  [REPORT]
read_liberty $::env(LIB)
read_verilog $::env(NETLIST)
link_design sram64
set period $::env(PERIOD)
source [file join [file dirname [info script]] .. sdc sram.sdc]
if {[info exists ::env(VCD)]} {
    read_vcd -scope $::env(SCOPE) $::env(VCD)
    report_power
}
