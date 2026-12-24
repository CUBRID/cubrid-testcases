/**
 *  This test case verifies CBRD-28659: a session that turned plan_cache_bind_sensitivity on planned a prepared
 *  statement again by its bound value, and the sessions with the default setting went on with that plan
 *
 *  With the parameter on, a prepared statement is planned again when a bound value differs much from the one
 *  its plan was made for, and the plan cache entry is compiled again with the new plan. The parameter was not
 *  a part of the plan cache key, so that entry was the one the statements run with the default setting use
 *  too: after a session with the parameter on had run the statement with a value that prefers the index, a
 *  statement prepared with the default setting took the index scan for a value that matches nine rows in ten.
 *  The fix puts the parameter into the key when it is on, as a BIND_SENSITIVE hint in the statement text is.
 *
 *  t_28659 has 18000 rows. k is 1 in 16200 of them and distinct in the others, and no row has k = 4000. The
 *  trace of each execution shows the scan: a table scan for k = 1, an index scan for k = 4000. The statement
 *  has the no_parallel_scan hint, so that the trace of the table scan has no line of parallel workers.
 *  plan_cache_bind_variants is 0: with plan variants every bound value takes its own plan (CBRD-29324), which
 *  would hide a plan that another session left in the plan cache entry.
 *
 *  Coverage:
 *    Case 1: the default setting, k = 1 - a table scan
 *    Case 2: the parameter on, k = 4000, 1 and 4000 again - the statement is planned again for each value
 *    Case 3: the default setting again, a new PREPARE, k = 1 - the table scan of Case 1, not the index scan
 *            Case 2 left
 *    Case 4: a statement prepared with the default setting and executed after the parameter is turned on - it
 *            is not planned again by its value (its plan cache key is the one of the default setting), and a
 *            new PREPARE with the default setting takes the table scan
 */

drop table if exists t_28659;
create table t_28659 (k int, v int, pad varchar(200));
insert into t_28659
  select case when mod (level, 10) = 0 then 18000 + level / 10 else 1 end, mod (level, 5000) + 1, 'p' || repeat ('x', 149)
    from db_root connect by level <= 18000;
create index i_t_28659_k on t_28659 (k);
update statistics on t_28659 with fullscan;

set system parameters 'plan_cache_bind_variants=0';
set trace on;

evaluate 'Case 1: the default setting, k = 1 - 16200 by a table scan';
prepare s from 'select /*+ no_parallel_scan */ count (*) from t_28659 where k = ? and pad like ''%x%''';
execute s using 1;
show trace;
deallocate prepare s;

evaluate 'Case 2: the parameter on, k = 4000, 1 and 4000 - 0 by the index, 16200 by a table scan, 0 by the index';
set system parameters 'plan_cache_bind_sensitivity=yes';
prepare s from 'select /*+ no_parallel_scan */ count (*) from t_28659 where k = ? and pad like ''%x%''';
execute s using 4000;
show trace;
execute s using 1;
show trace;
execute s using 4000;
show trace;
deallocate prepare s;

evaluate 'Case 3: the default setting again, a new PREPARE, k = 1 - 16200 by a table scan';
set system parameters 'plan_cache_bind_sensitivity=no';
prepare s from 'select /*+ no_parallel_scan */ count (*) from t_28659 where k = ? and pad like ''%x%''';
execute s using 1;
show trace;
deallocate prepare s;

evaluate 'Case 4: a statement prepared before the parameter is turned on - k = 4000 keeps the table scan, and so does k = 1 of a new PREPARE with the default setting';
prepare s from 'select /*+ no_parallel_scan */ count (*) from t_28659 where k = ? and pad like ''%x%''';
execute s using 1;
show trace;
set system parameters 'plan_cache_bind_sensitivity=yes';
execute s using 4000;
show trace;
deallocate prepare s;
set system parameters 'plan_cache_bind_sensitivity=no';
prepare s from 'select /*+ no_parallel_scan */ count (*) from t_28659 where k = ? and pad like ''%x%''';
execute s using 1;
show trace;
deallocate prepare s;

set trace off;
set system parameters 'plan_cache_bind_variants=default';
drop table t_28659;
