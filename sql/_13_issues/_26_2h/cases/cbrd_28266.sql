/**
 *  This test case verifies CBRD-28266: a system parameter change is checked for its value
 *  before it is applied.
 *
 *  Before the fix the client accepted values that do not fit the parameter:
 *  'nan' for a float parameter, an integer list longer than its limit (1023 values), and a
 *  time value whose conversion to the stored unit (milliseconds) overflows an integer.
 *  Now each change is rejected with a bad value error.
 *
 *  Coverage:
 *    Case 1:  float parameter, 'nan' is rejected
 *    Case 2:  integer list parameter, 1024 values (24 'default' lists of 41 values and 40 zeros) are rejected
 *    Case 3:  integer list parameter, 1025 values ('default' expanded 25 times) are rejected
 *    Case 4:  time parameter, values out of the integer range after the unit conversion are rejected
 *    Case 5:  time parameter, values in range are still accepted (control)
 */

-- Case 1
set system parameters 'deadlock_detection_interval_in_secs=nan';

-- Case 2
set system parameters 'call_stack_dump_activation_list=default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0';

-- Case 3
set system parameters 'call_stack_dump_activation_list=default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default,default';

-- Case 4
set system parameters 'sql_trace_slow=1e300';
set system parameters 'sql_trace_slow=-1e300';
set system parameters 'sql_trace_slow=1e19';
set system parameters 'sql_trace_slow=1e300h';
set system parameters 'sql_trace_slow=9.3e18';

-- Case 5
set system parameters 'sql_trace_slow=1000';
set system parameters 'sql_trace_slow=10s';
set system parameters 'sql_trace_slow=-1';
