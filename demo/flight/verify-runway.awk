BEGIN {
    FS = ","
    time_name = "Time"
    height_name = "/fdm/jsbsim/position/h-agl-ft"
    speed_name = "/fdm/jsbsim/velocities/vg-fps"
    nose_name = "/fdm/jsbsim/gear/unit/WOW"
    left_name = "/fdm/jsbsim/gear/unit[1]/WOW"
    right_name = "/fdm/jsbsim/gear/unit[2]/WOW"
}
NR == 1 {
    for (field = 1; field <= NF; field++) column[$field] = field
    if (!(column[time_name] && column[height_name] && column[speed_name] &&
          column[nose_name] && column[left_name] && column[right_name])) exit 1
    next
}
function numeric(value) {
    return value ~ /^[-+]?[0-9]+([.][0-9]+)?([eE][-+]?[0-9]+)?$/
}
{
    timestamp = $(column[time_name])
    height = $(column[height_name])
    speed = $(column[speed_name])
    nose = $(column[nose_name])
    left = $(column[left_name])
    right = $(column[right_name])
    if (!numeric(timestamp) || !numeric(height) || !numeric(speed) ||
        nose !~ /^[01]$/ || left !~ /^[01]$/ || right !~ /^[01]$/ ||
        (NR > 2 && timestamp + 0 <= previous_time)) {
        invalid = 1
        exit 1
    }
    previous_time = timestamp + 0
    if (NR == 2) started_on_ground = nose && left && right && speed < 0.5
    if (!liftoff && !nose && !left && !right) liftoff = previous_time
    if (liftoff && height > peak) peak = height + 0
    if (peak > 50 && !touchdown && left && right) touchdown = previous_time
    stopped = nose && left && right && speed >= 0 && speed < 0.5
    if (touchdown && stopped && !stop) stop = previous_time
    if (stop && !stopped) stop = 0
}
END {
    if (invalid || !started_on_ground ||
        liftoff < 20 || liftoff > 28 || peak < 50 || peak > 110 ||
        touchdown < 34 || touchdown > 45 || stop < 42 || stop > 54 ||
        stop <= touchdown || previous_time < 54.99 || previous_time > 55.01) {
        printf "FAIL runway: liftoff %.2f s, peak %.2f ft AGL, touchdown %.2f s, stop %.2f s, end %.2f s.\n", \
            liftoff, peak, touchdown, stop, previous_time
        exit 1
    }
    printf "OK runway: liftoff %.2f s, peak %.2f ft AGL, touchdown %.2f s, stop %.2f s.\n", \
        liftoff, peak, touchdown, stop
}
