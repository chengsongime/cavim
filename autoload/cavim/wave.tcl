# Run the checks and the insertion in one Verdi event on the same nWave ID.
proc cv_wave_session {} {
    if {![llength [wvGetAllWindows]]} {
        error "no nWave window. Open the FSDB in Verdi first"
    }
    set w [wvGetCurrentWindow -active]
    if {$w eq "" || $w eq "0"} {
        error "no active nWave window. Select the waveform window first"
    }
    set db [wvGetActiveFileName -win $w]
    if {$db eq ""} {
        error "no active waveform database. Open an FSDB in nWave"
    }
    return [list $w $db]
}

proc cv_wave_add {scope name} {
    lassign [cv_wave_session] w db
    if {[wvIsSignalExistInWaveform -win $w -scope $scope] ne "1"} {
        error "scope $scope missing in $db. Check eda.wave_scope and the active FSDB"
    }
    set path $scope/$name
    if {[wvIsSignalExistInWaveform -win $w -signal $path] ne "1"} {
        error "signal $path not visible in $db. Check the bit range and dump coverage: structs and arrays need \"+struct\", \"+packedmda\" or \"+all\" in \$fsdbDumpvars"
    }
    if {[wvAddSignal -win $w $path] ne "1"} {
        error "nWave refused $path in $db"
    }
    return "added $path in $db"
}

# The reply has one status per request, in order. Neither Tcl scripts nor
# database names are interpolated into the command stream by the caller.
# Checking costs about 5 ms a signal: stop after `ms` and answer for the first
# ones, the caller sends the rest again. Adding costs nWave 40-180 ms a call,
# however many signals it names, so there is one call.
proc cv_wave_batch {pairs {ms 4000}} {
    lassign [cv_wave_session] w db
    set statuses {}
    set found {}
    set scopes [dict create]
    set start [clock milliseconds]
    foreach pair $pairs {
        if {[llength $statuses] && [clock milliseconds] - $start > $ms} {
            break
        }
        lassign $pair scope name
        set path $scope/$name
        if {[catch {
            if {![dict exists $scopes $scope]} {
                dict set scopes $scope [wvIsSignalExistInWaveform -win $w -scope $scope]
            }
            if {[dict get $scopes $scope] ne "1"} {
                set status scope
            } elseif {[wvIsSignalExistInWaveform -win $w -signal $path] ne "1"} {
                set status missing
            } else {
                set status added
                lappend found $path
            }
        }]} {
            set status error
        }
        lappend statuses $status
    }
    if {[llength $found] && ([catch {wvAddSignal -win $w {*}$found} added] || $added ne "1")} {
        # Nothing says which one: ask one by one.
        set i -1
        set f -1
        foreach status $statuses {
            incr i
            if {$status eq "added" && ([catch {wvAddSignal -win $w [lindex $found [incr f]]} added] || $added ne "1")} {
                lset statuses $i refused
            }
        }
    }
    return "[join $statuses ,]\t$db"
}

# Open another waveform in the running Verdi, in its nWave or a new one.
proc cv_wave_open {file} {
    set w [wvGetCurrentWindow -active]
    if {$w eq "" || $w eq "0"} {
        set w [wvCreateWindow]
    }
    if {[wvOpenFile -win $w $file] eq "0"} {
        error "nWave cannot open $file"
    }
    set db [wvGetActiveFileName -win $w]
    if {[file normalize $db] ne [file normalize $file]} {
        error "nWave still shows $db"
    }
    return "opened $db"
}
