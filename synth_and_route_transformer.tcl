# Run in Vivado batch mode:
# vivado -mode batch -source synth_and_route_transformer.tcl \
#   -tclargs xc7a35tcpg236-1 design_files.f 10.000

if {$argc != 3} {
    error "Usage: -tclargs FULL_FPGA_PART DESIGN_FILES CLOCK_PERIOD_NS"
}

lassign $argv part manifest period_ns
set top Transformer_Block_Top
set manifest [file normalize $manifest]

if {![regexp {^[0-9]+(\.[0-9]+)?$} $period_ns] ||
    [scan $period_ns %f period] != 1 || $period <= 0} {
    error "Clock period must be a positive decimal number in ns"
}

set fd [open $manifest r]
set lines [split [read $fd] "\n"]
close $fd

set root [file dirname $manifest]
set sources {}
set missing {}
set line_number 0

foreach line $lines {
    incr line_number
    set entry [string trim $line]

    if {$entry eq "" || [string index $entry 0] eq "#"} {
        continue
    }
    if {[string tolower [file extension $entry]] ni {.v .sv}} {
        error "Manifest line $line_number: expected a .v or .sv source path"
    }

    set path [file normalize [file join $root $entry]]

    if {![file isfile $path]} {
        lappend missing "  line $line_number: $entry"
    }
    if {$path in $sources} {
        error "Manifest line $line_number: duplicate source $entry"
    }

    lappend sources $path
}

if {[llength $missing] > 0} {
    error "Fix these missing paths in $manifest:\n[join $missing \n]"
}
if {[llength $sources] == 0} {
    error "No RTL sources in $manifest"
}

# Keep relative includes rooted alongside design_files.f.
cd $root
set out [file join $root synth_results]
file mkdir $out

read_verilog -sv $sources

set xdc [file join $out transformer_clock.xdc]
set fd [open $xdc w]
puts $fd [format {create_clock -name core_clk -period %s [get_ports clk]} $period]
close $fd
read_xdc $xdc

synth_design -top $top -part $part -mode out_of_context -flatten_hierarchy rebuilt
if {[llength [get_clocks -quiet core_clk]] == 0} {
    error "Clock core_clk was not found after synthesis"
}

report_utilization -file [file join $out utilization.rpt]
report_utilization -hierarchical -file [file join $out utilization_hierarchical.rpt]
report_timing_summary -file [file join $out timing_summary.rpt]
report_timing -max_paths 10 -file [file join $out critical_paths.rpt]
write_checkpoint -force [file join $out transformer_post_synth.dcp]

puts "Synthesis complete: $top on $part, clock target $period ns"
puts "Reports and checkpoint: $out"

# Implement the synthesized design and save post-route results.
set impl_out [file join $root impl_results]
file mkdir $impl_out

opt_design
place_design
route_design

report_utilization -file [file join $impl_out utilization.rpt]
report_utilization -hierarchical -file [file join $impl_out utilization_hierarchical.rpt]
report_timing_summary -file [file join $impl_out timing_summary.rpt]
report_timing -delay_type max -max_paths 20 \
    -file [file join $impl_out critical_paths.rpt]
write_checkpoint -force [file join $impl_out transformer_post_route.dcp]

puts "Routing complete: $top on $part, clock target $period ns"
puts "Post-route reports and checkpoint: $impl_out"