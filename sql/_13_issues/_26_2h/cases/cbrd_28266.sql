/**
 *  This test case verifies CBRD-28266: a system parameter change is checked for its value
 *  before it is applied.
 *
 *  Before the fix the client accepted values that do not fit the parameter:
 *  nan for a float parameter, an integer list longer than its limit (1023 values), and a
 *  time value whose conversion to the stored unit (milliseconds) overflows an integer.
 *  Now each change is rejected with a bad value error.
 *
 *  Coverage:
 *    Case 1:  float parameter, nan is rejected
 *    Case 2:  integer list parameter, 1024 values (24 default lists of 41 values and 40 zeros) are rejected
 *    Case 3:  integer list parameter, 1025 values (default expanded 25 times) are rejected
 *    Case 4:  time parameter, values out of the integer range after the unit conversion are rejected
 *    Case 5:  time parameter, values in range are still accepted (control)
 */

evaluate 'Case 1: a float parameter rejects nan; result = Error:-839';
set system parameters 'deadlock_detection_interval_in_secs=nan';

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

set system parameters 'deadlock_detection_interval_in_secs=default';
set system parameters 'call_stack_dump_activation_list=default';
set system parameters 'sql_trace_slow=default';
