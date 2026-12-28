# Stands for Verdi: runs the init Tcl the plugin wrote, with the commands it
# uses as stubs.  Slow to start and to exit, as Verdi is: CV_START_MS and
# CV_CLOSE_MS in the environment.
set init ""
for {set i 0} {$i < [llength $argv]} {incr i} {
    switch -- [lindex $argv $i] {
        -play { set init [lindex $argv [incr i]] }
    }
}
proc srcShowFile args { return 1 }
proc debExit {} { after $::env(CV_CLOSE_MS) { exit 0 } }
proc wvGetAllWindows {} { return {} }
puts "cwd: [pwd]"
puts "args: $argv"
flush stdout
after $::env(CV_START_MS) { source $init }
vwait forever
