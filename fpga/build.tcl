# Build the bitstream from source. Do not run this directly: use build.bat
# (or, from this folder:  vivado -mode batch -source build.tcl).
# Paths are relative to this folder on purpose: Vivado splits absolute paths that contain spaces.
cd [file dirname [file normalize [info script]]]
set part "xc7a35tcpg236-1"          ;# Basys 3
file mkdir build bitstream

read_verilog [list src/uart_rx.v src/uart_tx.v src/i2s_mic.v src/lcd_i2c.v src/audio_out.v src/top_full.v]
read_xdc constraints/basys3.xdc

synth_design -top top_full -part $part
opt_design
place_design
route_design

report_timing_summary -file build/timing.rpt
report_utilization    -file build/utilization.rpt
write_bitstream -force build/voicebridge_full.bit
file copy -force build/voicebridge_full.bit bitstream/voicebridge_full.bit
puts "SUCCESS: bitstream/voicebridge_full.bit"
