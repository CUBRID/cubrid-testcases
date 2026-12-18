/**
 *  This test case verifies CBRD-27561: a serial NEXTVAL evaluated in a PARALLEL_ENABLE
 *  function argument must not run beside other parallel threads of its transaction.
 *
 *  NEXTVAL updates the serial row in a system operation, and the thread that opens a
 *  system operation holds the transaction mutex rmutex_topop until the operation ends.
 *  While a thread calls a stored function it is registered in the PL session, and the
 *  mutex lets another thread of the transaction re-enter it through a registered owner
 *  instead of waiting. A PARALLEL_ENABLE function evaluates its arguments after that
 *  registration. Two parallel subqueries that updated different serials through such an
 *  argument therefore opened and closed system operations at the same time, and a debug
 *  server aborted on an rmutex assertion. A parallel hash join that evaluates such an
 *  argument in its join predicates has the same exposure.
 *
 *  The fix (engine PR #8106) runs the subqueries of a statement serially when the
 *  statement has both a stored function or method call and a NEXTVAL. It also keeps a
 *  hash join serial when a PARALLEL_ENABLE function argument in its join predicates
 *  holds a NEXTVAL. A PARALLEL_ENABLE function without NEXTVAL, and NEXTVAL without a
 *  stored function, keep their parallel plans. The arguments of a function without
 *  PARALLEL_ENABLE are checked too: that function also evaluates them after the
 *  registration, so a NEXTVAL there runs the subqueries serially, and so does a
 *  session variable there, as it does anywhere else in the statement.
 *
 *  Two subqueries collide only when their serials are on different heap pages. NEXTVAL
 *  latches the page of its serial before it opens the system operation, so two serials on
 *  one page are updated one after the other. The serials of Cases 1 to 8 are on one page,
 *  and these cases check the plan. Without the fix a debug server can still abort in
 *  Case 5, when one hash join worker creates a temp file while another updates the serial.
 *
 *  CTP runs with test_mode=yes, which masks the digits of a trace, and the traces show
 *  whether the line under UNION, or the lines under SCAN (hash_probe), carry parallel
 *  workers. The results of Cases 1 to 8 are counts that do not depend on the serial
 *  values.
 *
 *  Case 9 creates 400 serials between its two, as the issue does, so that they are on
 *  different pages, and a debug server without the fix aborts on it. A release server
 *  without the fix can hang there, because a thread waits forever for rmutex_topop.
 *
 *  Coverage:
 *    Case 1:  PARALLEL_ENABLE function over NEXTVAL in both UNION ALL branches,
 *             the subqueries run serially
 *    Case 2:  PARALLEL_ENABLE function over a column, the subqueries stay parallel
 *    Case 3:  NEXTVAL without a stored function, the subqueries stay parallel
 *    Case 4:  the function in one branch and NEXTVAL in the other, the subqueries
 *             run serially (the rule covers the whole statement)
 *    Case 5:  NEXTVAL in a PARALLEL_ENABLE function argument of a hash join
 *             predicate, the hash join runs serially
 *    Case 6:  hash join predicate with the function over a column, or with NEXTVAL
 *             outside the function argument, the hash join stays parallel
 *    Case 7:  NEXTVAL in the argument of a function without PARALLEL_ENABLE, the
 *             subqueries run serially
 *    Case 8:  a session variable in the argument of a function without
 *             PARALLEL_ENABLE, the subqueries run serially
 *    Case 9:  the query of Case 1 over two serials on different heap pages, every
 *             NEXTVAL gives its own value and the server keeps running
 *
 *  A function without PARALLEL_ENABLE inside a UNION ALL branch already keeps that
 *  UNION ALL serial, so Cases 7 and 8 call it in an outer derived table, above a
 *  UNION ALL that would otherwise run its branches in parallel.
 */

-- CBRD-27361: the hash join's runtime filter stays off, so that the cases keep testing the parallel hash join
-- paths they were written for
set system parameters 'hash_join_runtime_filter=no';

drop table if exists t_u, t_ha, t_hb;
drop serial if exists s_a;
drop serial if exists s_b;
drop serial if exists s_first;
drop serial if exists s_last;

-- UNION ALL input, each branch reads 2000 rows
create table t_u (a int);
insert into t_u select rownum from db_class c1, db_class c2, db_class c3 limit 10000;

-- hash join inputs of 100000 rows on 221 pages each, of which only ids 99001 to 100000 match. CTP runs with
-- test_mode=yes, which lowers parallel_hash_join_page_threshold to 0 pages, and the build input is larger than the
-- max_hash_list_scan_size of 256k that Cases 5 and 6 set, so that the join can spill.
create table t_ha (id int, v int);
insert into t_ha select rownum, mod (rownum, 100) from db_class a, db_class b, db_class c, db_class d limit 100000;
create table t_hb (id int, v int);
insert into t_hb select rownum + 99000, mod (rownum, 100) from db_class a, db_class b, db_class c, db_class d limit 100000;

create or replace function f_pe (x int) return int parallel_enable as
begin
  return x + 1;
end;

create or replace function f_npe (x int) return int as
begin
  return x + 1;
end;

create serial s_a;
create serial s_b;

update statistics on t_u, t_ha, t_hb with fullscan;

set trace on;


evaluate 'Case 1: PARALLEL_ENABLE function over NEXTVAL in both UNION ALL branches; no parallel workers';
select /*+ recompile */ count(*), count(distinct x) from (select f_pe (s_a.nextval) as x from t_u where a between 1 and 2000 union all select f_pe (s_b.nextval) + 100000 as x from t_u where a between 2001 and 4000) u;
show trace;


evaluate 'Case 2: PARALLEL_ENABLE function over a column in both UNION ALL branches; parallel workers';
select /*+ recompile */ count(*), count(distinct x) from (select f_pe (a) as x from t_u where a between 1 and 2000 union all select f_pe (a) + 100000 as x from t_u where a between 2001 and 4000) u;
show trace;


evaluate 'Case 3: NEXTVAL without a stored function in both UNION ALL branches; parallel workers';
select /*+ recompile */ count(*), count(distinct x) from (select s_a.nextval as x from t_u where a between 1 and 2000 union all select s_b.nextval + 100000 as x from t_u where a between 2001 and 4000) u;
show trace;


evaluate 'Case 4: PARALLEL_ENABLE function in one branch and NEXTVAL in the other; no parallel workers';
select /*+ recompile */ count(*), count(distinct x) from (select f_pe (a) as x from t_u where a between 1 and 2000 union all select s_b.nextval + 100000 as x from t_u where a between 2001 and 4000) u;
show trace;


-- a small hash list budget makes the hash join spill, so that its probe and its spilled parts can run in parallel
set system parameters 'max_hash_list_scan_size=256k';


evaluate 'Case 5: NEXTVAL in a PARALLEL_ENABLE function argument of a hash join predicate; no parallel workers';
select /*+ recompile use_hash no_parallel_scan no_parallel_subquery */ count(*) from t_ha a, t_hb b where a.id = b.id and a.v + b.v + 0 * f_pe (s_a.nextval) >= 0;
show trace;


evaluate 'Case 6: hash join predicate with the function over a column, or with NEXTVAL outside the function; parallel workers';
select /*+ recompile use_hash no_parallel_scan no_parallel_subquery */ count(*) from t_ha a, t_hb b where a.id = b.id and a.v + b.v + 0 * f_pe (a.v) >= 0;
show trace;
select /*+ recompile use_hash no_parallel_scan no_parallel_subquery */ count(*) from t_ha a, t_hb b where a.id = b.id and a.v + b.v + 0 * f_pe (a.v) + 0 * s_a.nextval >= 0;
show trace;


set system parameters 'max_hash_list_scan_size=default';


evaluate 'Case 7: NEXTVAL in the argument of a function without PARALLEL_ENABLE; no parallel workers';
select /*+ recompile */ count(*), count(distinct y) from (select f_npe (s_a.nextval) as y from (select a as x from t_u where a between 1 and 2000 union all select a + 100000 as x from t_u where a between 2001 and 4000) u) v;
show trace;


evaluate 'Case 8: session variable in the argument of a function without PARALLEL_ENABLE; no parallel workers';
set @v = 1;
select /*+ recompile */ count(*), count(distinct y) from (select f_npe (@v) as y from (select a as x from t_u where a between 1 and 2000 union all select a + 100000 as x from t_u where a between 2001 and 4000) u) v;
show trace;


set trace off;
deallocate variable @v;


-- p_fill (1) creates the 400 serials between s_first and s_last, and p_fill (0) drops them
-- it commits each drop, because a transaction that drops hundreds of serials stops a debug server (CBRD-28695)
create or replace procedure p_fill (is_create int) as
begin
  for i in 1 .. 400 loop
    if is_create = 1 then
      execute immediate 'create serial s_fill_' || i;
    else
      execute immediate 'drop serial if exists s_fill_' || i;
      commit;
    end if;
  end loop;
end;
call p_fill (0);
create serial s_first;
call p_fill (1);
create serial s_last;


evaluate 'Case 9: PARALLEL_ENABLE function over NEXTVAL of two serials on different heap pages; count = distinct = 4000, max = 102001, current_val = 2000';
select count(*), count(distinct x), max(x) from (select f_pe (s_first.nextval) as x from t_u where a between 1 and 2000 union all select f_pe (s_last.nextval) + 100000 as x from t_u where a between 2001 and 4000) u;
-- each serial advanced once for each row of its branch
select name, current_val from db_serial where name in ('s_first', 's_last') order by name;


call p_fill (0);
drop procedure p_fill;
drop serial s_first;
drop serial s_last;

drop function f_pe;
drop function f_npe;
drop serial s_a;
drop serial s_b;
drop table t_u, t_ha, t_hb;

-- restore default so it does not leak into later cases
set system parameters 'hash_join_runtime_filter=default';
