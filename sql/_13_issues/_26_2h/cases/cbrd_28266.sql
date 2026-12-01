/**
 *  This test case verifies CBRD-28266: a system parameter change is checked for its value
 *  before it is applied.
 *
 *  Before the fix the client accepted values that do not fit the parameter:
 *  nan or inf for a float parameter, an integer list longer than its limit (1023 values), and a
 *  time value whose conversion to the stored unit (milliseconds) overflows an integer.
 *  A time value that does not fit in an integer was also cut to its lower 32 bits
 *  (4294967396 became 100, -4294967297 became -1).
 *  Now each change is rejected with a bad value error.
 *
 *  Coverage:
 *    Case 1:  float parameter, nan, inf and -inf are rejected
 *    Case 2:  integer list parameter, 1024 values (24 default lists of 41 values and 40 zeros) are rejected
 *    Case 3:  integer list parameter, 1025 values (default expanded 25 times) are rejected
 *    Case 4:  time parameter, values out of the integer range after the unit conversion are rejected
 *    Case 5:  time parameter, values in range are still accepted (control)
 *    Case 6:  time parameter, values that do not fit in an integer without a unit conversion are rejected
 *    Case 7:  the same parameters still accept values that fit (control)
 */

evaluate 'Case 1: a float parameter rejects nan, inf and -inf; result = Error:-839 for each';
set system parameters 'deadlock_detection_interval_in_secs=nan';
set system parameters 'deadlock_detection_interval_in_secs=inf';
set system parameters 'deadlock_detection_interval_in_secs=-inf';

evaluate 'Case 2: an integer list parameter rejects 1024 values; result = Error:-839';
set system parameters 'call_stack_dump_activation_list=default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0';

evaluate 'Case 3: an integer list parameter rejects 1025 values; result = Error:-839';
set system parameters 'call_stack_dump_activation_list=default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default';

evaluate 'Case 4: a time parameter rejects values out of the integer range after the unit conversion; result = Error:-839 for each';
set system parameters 'sql_trace_slow=1e300';
set system parameters 'sql_trace_slow=-1e300';
set system parameters 'sql_trace_slow=1e19';
set system parameters 'sql_trace_slow=1e300h';
set system parameters 'sql_trace_slow=9.3e18';

evaluate 'Case 5: a time parameter still accepts values in range; result = 0 for each';
set system parameters 'sql_trace_slow=1000';
set system parameters 'sql_trace_slow=10s';
set system parameters 'sql_trace_slow=-1';

evaluate 'Case 6: a time parameter rejects a value that does not fit in an integer; result = Error:-839 for each';
set system parameters 'log_trace_flush_time=4294967396';
set system parameters 'lock_timeout=-4294967297';

evaluate 'Case 7: the same parameters still accept values that fit; result = 0 for each';
set system parameters 'log_trace_flush_time=100';
set system parameters 'lock_timeout=-1';

set system parameters 'deadlock_detection_interval_in_secs=default';
set system parameters 'call_stack_dump_activation_list=default';
set system parameters 'sql_trace_slow=default';
set system parameters 'log_trace_flush_time=default';
set system parameters 'lock_timeout=default';
