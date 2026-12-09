# Constraints for sram64. $period (ns) is set by the caller.
create_clock -name clk -period $period [get_ports clk]
set data_in [get_ports {ce we sleep be* addr* wdata*}]
set_input_delay  0.5 -clock clk $data_in
set_output_delay 0.5 -clock clk [get_ports rdata*]
set_driving_cell -lib_cell sky130_fd_sc_hd__buf_2 -pin X $data_in
set_load 0.02 [get_ports rdata*]
