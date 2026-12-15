/**
 *  This test case verifies CBRD-28747: the first execution peek and the BIND_SENSITIVE hint of a statement whose top is a set operation
 *
 *  A prepared statement planned with unbound host-variable markers is planned again under the values
 *  at its first execution. The mark that asks for it is read from the top of the plan, and a UNION ALL
 *  did not take it from its members, so it kept the plan chosen with the default selectivity.
 *  The BIND_SENSITIVE hint attaches to the SELECT it is written in, and a UNION ALL statement did not
 *  look at the hints of its members, so the hint was ignored.
 *  In t_skew 99 percent of the rows have a = 1, so a = 1 is read best by a table scan and a value
 *  that no row has by the index i_skew_a. The traces show which scan each member runs.
 *
 *  Coverage:
 *    Case 1:  a SELECT is planned under its first value - a table scan for a = 1
 *    Case 2:  a UNION ALL is planned under its first values - a table scan in both members
 *    Case 3:  without the hint a UNION ALL keeps the plan of its first values - an index scan for a rare value, then still an index scan for a = 1
 *    Case 4:  BIND_SENSITIVE in the first member of a UNION ALL - an index scan for a rare value, then a table scan for a = 1
 *    Case 5:  BIND_SENSITIVE in the second member of a UNION ALL - the same as Case 4
 *    Case 6:  a nested UNION ALL whose host variable is in its innermost first member is planned under its first value - a table scan there for a = 1
 */
drop table if exists t_skew;
create table t_skew (a int, c char(200));
-- 20,000 rows, 19,800 of them with a = 1: the histogram prices a = 1 at 99 percent of the rows
insert into t_skew select case when rownum <= 19800 then 1 else rownum end, 'x' from db_class t_a, db_class t_b, db_class t_c limit 20000;
create index i_skew_a on t_skew (a);
update statistics on t_skew with fullscan;
set trace on;

evaluate 'Case 1: a SELECT is planned under its first value - a table scan for a = 1';
prepare q_sel from 'select count(c) from t_skew where a = ?';
execute q_sel using 1;
show trace;
deallocate prepare q_sel;

evaluate 'Case 2: a UNION ALL is planned under its first values - a table scan in both members';
prepare q_uni from 'select count(c) from t_skew where a = ? union all select count(c) from t_skew where a = ?';
execute q_uni using 1, 1;
show trace;
deallocate prepare q_uni;

-- plan_cache_bind_sensitivity is no by default: without the hint a later value does not replan the statement
evaluate 'Case 3: without the hint a UNION ALL keeps the plan of its first values - index scans for a = 1 too';
prepare q_no_hint from 'select count(c) from t_skew t_x where a = ? union all select count(c) from t_skew t_y where a = ?';
execute q_no_hint using 30000, 30000;
show trace;
execute q_no_hint using 1, 1;
show trace;
deallocate prepare q_no_hint;

evaluate 'Case 4: BIND_SENSITIVE in the first member - an index scan for a rare value, then a table scan for a = 1';
prepare q_hint_first from 'select /*+ BIND_SENSITIVE */ count(c) from t_skew where a = ? union all select count(c) from t_skew where a = ?';
execute q_hint_first using 30000, 30000;
show trace;
execute q_hint_first using 1, 1;
show trace;
deallocate prepare q_hint_first;

evaluate 'Case 5: BIND_SENSITIVE in the second member - the same as Case 4';
prepare q_hint_second from 'select count(c) from t_skew where a = ? union all select /*+ BIND_SENSITIVE */ count(c) from t_skew where a = ?';
execute q_hint_second using 30000, 30000;
show trace;
execute q_hint_second using 1, 1;
show trace;
deallocate prepare q_hint_second;

-- A union all B union all C parses as (A union all B) union all C: only A, the first member of the inner UNION ALL, has a host variable
evaluate 'Case 6: a nested UNION ALL with its host variable in the innermost first member - a table scan there for a = 1';
prepare q_nested from 'select count(c) from t_skew where a = ? union all select count(c) from t_skew where a = 19801 union all select count(c) from t_skew where a = 19802';
execute q_nested using 1;
show trace;
deallocate prepare q_nested;

set trace off;
drop table t_skew;
