package util;
    function automatic int unsigned ceil_div(input int unsigned value, input int unsigned by);
        if (by == 0)
            $fatal(1, "Division by zero!");
        ceil_div = (value + by - 1) / by;
    endfunction
endpackage
