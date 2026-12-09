# OpenSTA timing summary: one "TIMING <class> <slack_ns> <start> <end>" line per
# path class, plus hold and design-rule counts. Ideal clocks (no CTS here).
# Environment: LIB NETLIST PERIOD(ns)
read_liberty $::env(LIB)
read_verilog $::env(NETLIST)
link_design sram64
set period $::env(PERIOD)
source [file join [file dirname [info script]] .. sdc sram.sdc]

proc worst {label args} {
    set paths [find_timing_paths {*}$args -group_path_count 1]
    if {[llength $paths] == 0} { puts "TIMING $label none"; return }
    set p [lindex $paths 0]
    puts "TIMING $label [format %.3f [get_property $p slack]] [get_full_name [get_property $p startpoint]] [get_full_name [get_property $p endpoint]]"
}
worst setup_all     -path_delay max
worst in2reg        -path_delay max -from [all_inputs] -to [all_registers -data_pins]
worst reg2reg       -path_delay max -from [all_registers -clock_pins] -to [all_registers -data_pins]
worst reg2out       -path_delay max -from [all_registers -clock_pins] -to [all_outputs]
worst hold_all      -path_delay min
if {[llength [get_pins -quiet -hierarchical */GATE]] > 0} {
    worst gating    -path_delay max -to [get_pins -hierarchical */GATE]
} else {
    puts "TIMING gating none"
}
sta::redirect_string_begin
report_check_types -max_slew -max_capacitance -violators
set drc [sta::redirect_string_end]
puts "TIMING_DRC violators=[regexp -all {VIOLATED} $drc]"
