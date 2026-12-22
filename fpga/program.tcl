# Send a bitstream to the Basys 3 over USB (JTAG). Do not run this directly: use program.bat.
#   program.bat                 -> bitstream/voicebridge_full.bit
#   program.bat check           -> only check that the board is found
#   program.bat C:\path\x.bit   -> another file
cd [file dirname [file normalize [info script]]]
set arg [lindex $argv 0]
set bit bitstream/voicebridge_full.bit
if {$arg ne "" && $arg ne "check"} { set bit [file normalize $arg] }

if {$arg ne "check" && ![file exists $bit]} {
    puts "ERROR: bitstream not found: $bit"
    puts "Run build.bat first, or restore fpga/bitstream/voicebridge_full.bit."
    exit 1
}

open_hw_manager
if {[catch {connect_hw_server} err]} {
    puts "ERROR: cannot start the Vivado hardware server: $err"
    exit 1
}
if {[catch {open_hw_target} err]} {
    puts "ERROR: Basys 3 not found. Check the USB cable (it must carry data), the power switch,"
    puts "and that jumper JP1 is on JTAG. Detail: $err"
    exit 1
}
set dev [lindex [get_hw_devices xc7a35t*] 0]
if {$dev eq ""} {
    puts "ERROR: a board was found but it is not an xc7a35t (Basys 3)."
    exit 1
}
current_hw_device $dev
puts "FOUND: $dev"

if {$arg ne "check"} {
    set_property PROGRAM.FILE $bit $dev
    program_hw_devices $dev
    puts "SUCCESS: programmed $bit"
}
close_hw_manager
