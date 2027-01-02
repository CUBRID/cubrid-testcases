/**
 *  This test case verifies CBRD-27430: on the folded server every session-scoped compile
 *  parameter is part of the plan-cache key, so a SET in a session recompiles the same statement
 *  text instead of reusing a plan compiled under the old setting.
 *
 *  Before the fold each cub_cas kept these settings per process and printed only the values that
 *  differed from the defaults into the key. The folded server prints the session-effective value
 *  of every PRM_FOR_QRY_STRING parameter that differs from its default (ansi_quotes,
 *  no_backslash_escapes, return_null_on_function_errors, the cost_* parameters and more).
 *
 *  How judged: literal expected values. The same statement text is run before and after the
 *  SET without a recompile hint; a stale plan would return the old value. The pre-fold build
 *  passes these cases through its per-process settings and is expected to pass them too.
 *
 *  Coverage:
 *    Case 1:  no_backslash_escapes toggled between two runs of the same text; result = 4, 3, 4
 *    Case 2:  return_null_on_function_errors toggled; result = error, then NULL
 *    Case 3:  EXECUTE ... USING a session variable compiled in the server; result = 42
 */

evaluate 'Case 1: no_backslash_escapes toggled between runs of the same text; result = 4, 3, 4';
select length ('a\tb') from db_root;
set system parameters 'no_backslash_escapes=no';
select length ('a\tb') from db_root;
set system parameters 'no_backslash_escapes=yes';
select length ('a\tb') from db_root;


evaluate 'Case 2: return_null_on_function_errors toggled; result = error, then NULL';
select hour ('25:61:61') from db_root;
set system parameters 'return_null_on_function_errors=yes';
select hour ('25:61:61') from db_root;
set system parameters 'return_null_on_function_errors=no';


evaluate 'Case 3: EXECUTE ... USING a session variable; result = 42';
set @sess_v = 41;
prepare st_sess from 'select ? + 1 from db_root';
execute st_sess using @sess_v;
deallocate prepare st_sess;

deallocate variable @sess_v;
