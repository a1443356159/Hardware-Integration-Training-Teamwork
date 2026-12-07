# Run with: vivado -mode batch -source scripts/build.tcl
set root [file dirname [file dirname [file normalize [info script]]]]
cd $root
file mkdir build

create_project -in_memory -part xc7a100tcsg324-1
read_verilog -sv [glob rtl/*.sv]
read_mem [glob assets/*.mem]
read_xdc constraints/nexys4-ddr.xdc
synth_design -top starbreak_top
opt_design
place_design
route_design
report_timing_summary -file build/timing.rpt
report_utilization -file build/utilization.rpt
report_drc -file build/drc.rpt

foreach delay {max min} {
    set worst [get_timing_paths -delay_type $delay -max_paths 1]
    if {[llength $worst] == 0 || [get_property SLACK $worst] < 0} {
        error "Timing check failed. See build/timing.rpt."
    }
}
write_bitstream -force build/starbreak.bit
