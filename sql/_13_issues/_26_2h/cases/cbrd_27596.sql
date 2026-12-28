/**
 *  This test case verifies CBRD-27596: a stored function not declared PARALLEL_ENABLE anywhere in
 *  a subquery of a parallel heap scan no longer runs in the scan workers.
 *
 *  Before the fix the parallel scan checker looked only at the predicates of the first table of the
 *  subquery. A function in its select list, aggregate, GROUP BY, ORDER BY, key range, later join table,
 *  nested block or hierarchical query ran in a worker: one that runs SQL never returned, and an
 *  optdebug server aborted at the first call. Now such a scan is serial, or row by row when the
 *  subquery is in the outer select list or an aggregate argument, the rule a function written there follows.
 *
 *  Every tested query is followed by its no_parallel_scan twin and the result blocks must match,
 *  except the f_sq queries of Case 1 and Case 5, which must match the f_pn query next to them.
 *  The subqueries read a one-page table, so the hint on the outer block is the whole twin. f_pn and
 *  f_pp differ only in the declaration, and f_sq runs a query and returns the same values. f_jq is
 *  a Java function that runs a query on the server-side connection. The parallel workers line under
 *  the scan of t_big shows the plan, and CTP masks digits, so only that line and its gather kind
 *  are checked.
 *
 *  Coverage:
 *    Case 1:  subquery select list (the issue), also under an outer GROUP BY, serial
 *    Case 2:  subquery aggregate, GROUP BY, HAVING, ORDER BY LIMIT, PARTITION BY, serial
 *    Case 3:  subquery key range, later NL table, hash join and UNION ALL, serial
 *    Case 4:  nested subquery, derived table and IN subquery inside the subquery, serial
 *    Case 5:  subquery in the outer select list or aggregate argument, row by row
 *    Case 6:  key range of the inner table of an outer NL join, serial
 *    Case 7:  uncorrelated scalar subquery, with ROWNUM and with the select list
 *    Case 8:  the declared function in the same places keeps the parallel plans
 *    Case 9:  subqueries without a function keep their parallel plans
 *    Case 10: function in the predicate of the first table of the subquery, serial as before
 *    Case 11: function in the input or the WHERE of JSON_TABLE and TABLE () in the subquery, serial
 *    Case 12: function in the ratio of PERCENTILE_CONT/DISC, serial in the subquery, row by row over the parallel scan
 *    Case 13: function in START WITH, CONNECT BY or the WHERE of a hierarchical subquery, serial
 *    Case 14: Java function that runs SQL, serial in the subquery select list, row by row in the outer select list
 *    Case 15: function in the WHERE of a subquery that reads a covering index (a key filter before CBRD-28426),
 *             serial, declared function parallel
 *    Case 16: function in the ROWNUM and ORDERBY_NUM bounds of the subquery, serial, declared function parallel
 *    Case 17: function in the aggregates, HAVING and GROUPBY_NUM of a GROUP BY subquery, over an aggregate
 *             and in an analytic function, serial, declared function parallel
 *    Case 18: function in the ON condition of a left outer join in the subquery, serial, declared function parallel
 *    Case 19: function in the ON condition of a hash left outer join in the subquery, serial, declared function parallel
 */

drop table if exists t_big, t_small, t_one, t_key;

-- 65536 rows of (int, int): about 145 heap pages, 4.5x the 32-page parallel scan threshold of test_mode
create table t_big (a int, b int);
insert into t_big select rownum, rownum from db_class x, db_class y, db_class z, db_class w limit 65536;
-- three rows read by every subquery: one page, never scanned in parallel itself
create table t_small (a int primary key, b int);
insert into t_small values (1, 1), (2, 2), (3, 3);
-- the one row that f_jq reads
create table t_one (a int);
insert into t_one values (1);
-- the same rows as t_small under an index on both columns, which covers the subquery of Case 15
create table t_key (a int, b int);
create index i_key_ab on t_key (a, b);
insert into t_key values (1, 1), (2, 2), (3, 3);
update statistics on t_big, t_small, t_one, t_key with fullscan;

create function f_pn (n int) return int as begin return n + 1; end;
create function f_pp (n int) return int parallel_enable as begin return n + 1; end;
create function f_sq (n int) return int as v int; begin select b into v from t_small where a = 1; return n + v; end;
-- CTP SpTest8.SP3 runs select * from the named table through jdbc:default:connection and returns the
-- first column of the first row
create function f_jq (t varchar) return int as language java name 'SpTest8.SP3(java.lang.String) return int';
-- the first call prepares the query of f_jq, so that the first show trace of Case 14 prints the plan
-- of the query of Case 14, not that of the query of f_jq
select f_jq ('t_one') from db_root;

set trace on;


evaluate 'Case 1: subquery select list, also under an outer GROUP BY, serial; result = no_parallel_scan';
select /*+ recompile */ count(*) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*) from t_big where a <= 10 and b > (select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*) from t_big where a <= 10 and b > (select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ mod (a, 2) g, sum (a) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1) group by mod (a, 2) order by 1;
select /*+ recompile no_parallel_scan */ mod (a, 2) g, sum (a) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1) group by mod (a, 2) order by 1;


evaluate 'Case 2: subquery aggregate, GROUP BY, HAVING, ORDER BY LIMIT, PARTITION BY, serial; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select min (f_pn (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select min (f_pn (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 group by f_pn (z.b));
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 group by f_pn (z.b));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 having f_pn (max (z.b)) > 2);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 having f_pn (max (z.b)) > 2);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = mod (t_big.a, 3) + 1 order by f_pn (z.b) limit 1);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = mod (t_big.a, 3) + 1 order by f_pn (z.b) limit 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) over (partition by f_pn (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) over (partition by f_pn (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);


evaluate 'Case 3: subquery key range, later NL table, hash join and UNION ALL, serial; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = f_pn (mod (t_big.a, 3)));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = f_pn (mod (t_big.a, 3)));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_nl */ max (z.b) from t_small z, t_small y where z.a = mod (t_big.a, 3) + 1 and y.a = z.a and f_pn (y.b) > 2);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_nl */ max (z.b) from t_small z, t_small y where z.a = mod (t_big.a, 3) + 1 and y.a = z.a and f_pn (y.b) > 2);
-- the hash join and the UNION ALL are checked by their results only: f_sq runs SQL, which a parallel
-- worker cannot run, so a worker that called it would not return these results
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_hash */ max (z.b) from t_small z, t_small y where z.a = mod (t_big.a, 3) + 1 and y.a = z.a and f_sq (y.b) > 2);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_hash */ max (z.b) from t_small z, t_small y where z.a = mod (t_big.a, 3) + 1 and y.a = z.a and f_sq (y.b) > 2);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (u.v) from (select f_sq (z.b) v from t_small z where z.a = mod (t_big.a, 3) + 1 union all select 0 from db_root) u);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (u.v) from (select f_sq (z.b) v from t_small z where z.a = mod (t_big.a, 3) + 1 union all select 0 from db_root) u);


evaluate 'Case 4: nested subquery, derived table and IN subquery inside the subquery, serial; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select (select f_pn (y.b) from t_small y where y.a = z.a) from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select (select f_pn (y.b) from t_small y where y.a = z.a) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (d.v) from (select y.a, f_pn (y.b) v from t_small y limit 10) d where d.a = mod (t_big.a, 3) + 1);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (d.v) from (select y.a, f_pn (y.b) v from t_small y limit 10) d where d.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 and z.b in (select f_pn (w.b) - 1 from t_small w));
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 and z.b in (select f_pn (w.b) - 1 from t_small w));


evaluate 'Case 5: subquery in the outer select list or aggregate argument, row by row; result = no_parallel_scan';
select /*+ recompile */ a, (select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1) v from t_big where a <= 3 order by a;
show trace;
select /*+ recompile no_parallel_scan */ a, (select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1) v from t_big where a <= 3 order by a;
select /*+ recompile */ a, (select f_sq (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1) v from t_big where a <= 3 order by a;
select /*+ recompile */ max ((select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1)), sum (a) from t_big where a <= 10;
show trace;
select /*+ recompile no_parallel_scan */ max ((select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1)), sum (a) from t_big where a <= 10;
select /*+ recompile */ mod (a, 3) g, max ((select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1)) m, count(*) from t_big where a <= 10 group by mod (a, 3) order by 1;
select /*+ recompile no_parallel_scan */ mod (a, 3) g, max ((select f_pn (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1)) m, count(*) from t_big where a <= 10 group by mod (a, 3) order by 1;


evaluate 'Case 6: key range of the inner table of an outer NL join, serial; result = no_parallel_scan';
select /*+ recompile ordered use_nl */ count(*), sum (t_big.a) from t_big, t_small y where t_big.a <= 10 and y.a = f_pn (mod (t_big.a, 3));
show trace;
select /*+ recompile ordered use_nl no_parallel_scan */ count(*), sum (t_big.a) from t_big, t_small y where t_big.a <= 10 and y.a = f_pn (mod (t_big.a, 3));


evaluate 'Case 7: uncorrelated scalar subquery, with ROWNUM and with the select list; result = no_parallel_scan';
-- results only: whether these plans may stay parallel is left to a later change
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = 1);
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = 1);
select /*+ recompile */ count(*) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = 1) and rownum <= 100;
select /*+ recompile no_parallel_scan */ count(*) from t_big where a <= 10 and b > (select f_sq (z.b) from t_small z where z.a = 1) and rownum <= 100;
select /*+ recompile */ a, f_pn (b) from t_big where a <= 3 and b > (select f_pn (z.b) from t_small z where z.a = 1) order by a;
select /*+ recompile no_parallel_scan */ a, f_pn (b) from t_big where a <= 3 and b > (select f_pn (z.b) from t_small z where z.a = 1) order by a;


evaluate 'Case 8: the declared function in the same places keeps the parallel plans; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pp (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pp (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ max ((select f_pp (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1)), sum (a) from t_big where a <= 10;
show trace;
select /*+ recompile no_parallel_scan */ max ((select f_pp (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1)), sum (a) from t_big where a <= 10;
select /*+ recompile ordered use_nl */ count(*), sum (t_big.a) from t_big, t_small y where t_big.a <= 10 and y.a = f_pp (mod (t_big.a, 3));
show trace;
select /*+ recompile ordered use_nl no_parallel_scan */ count(*), sum (t_big.a) from t_big, t_small y where t_big.a <= 10 and y.a = f_pp (mod (t_big.a, 3));


evaluate 'Case 9: subqueries without a function keep their parallel plans; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = mod (t_big.a, 3) + 1 order by abs (z.b) limit 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = mod (t_big.a, 3) + 1 order by abs (z.b) limit 1);
select /*+ recompile ordered use_nl */ count(*), sum (t_big.a) from t_big, t_small y where t_big.a <= 10 and y.a = abs (mod (t_big.a, 3)) + 1;
show trace;
select /*+ recompile ordered use_nl no_parallel_scan */ count(*), sum (t_big.a) from t_big, t_small y where t_big.a <= 10 and y.a = abs (mod (t_big.a, 3)) + 1;


evaluate 'Case 10: function in the predicate of the subquery first table, serial as before; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = mod (t_big.a, 3) + 1 and f_pn (z.b) > 0);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a = mod (t_big.a, 3) + 1 and f_pn (z.b) > 0);


evaluate 'Case 11: function in the input or the WHERE of JSON_TABLE and TABLE () in the subquery, serial; result = no_parallel_scan';
-- the scan of the subquery evaluates its JSON document or set when it opens, and its WHERE per row
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (j.c) from json_table (json_array (f_pn (mod (t_big.a, 3))), '$[*]' columns (c int path '$')) as j);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (j.c) from json_table (json_array (f_pn (mod (t_big.a, 3))), '$[*]' columns (c int path '$')) as j);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (j.c) from json_table ('[1, 2, 3]', '$[*]' columns (c int path '$')) as j where f_pn (j.c) > mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (j.c) from json_table ('[1, 2, 3]', '$[*]' columns (c int path '$')) as j where f_pn (j.c) > mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (s.c) from table ({f_pn (mod (t_big.a, 3)), 0}) as s (c));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (s.c) from table ({f_pn (mod (t_big.a, 3)), 0}) as s (c));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (s.c) from table ({1, 2, 3}) as s (c) where f_pn (s.c) > mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (s.c) from table ({1, 2, 3}) as s (c) where f_pn (s.c) > mod (t_big.a, 3) + 1);


evaluate 'Case 12: function in the ratio of PERCENTILE_CONT/DISC, serial in the subquery, row by row over the parallel scan; result = no_parallel_scan';
-- the ratio is evaluated with the operands for every row, by a worker too when the parallel scan
-- aggregates in its workers, so over t_big the main thread aggregates the rows of the parallel scan
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select percentile_cont (f_pn (0) / 10.0) within group (order by z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select percentile_cont (f_pn (0) / 10.0) within group (order by z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1);
select /*+ recompile */ percentile_disc (f_pn (0) / 10.0) within group (order by a), count(*) from t_big;
show trace;
select /*+ recompile no_parallel_scan */ percentile_disc (f_pn (0) / 10.0) within group (order by a), count(*) from t_big;


evaluate 'Case 13: function in START WITH, CONNECT BY or the WHERE of a hierarchical subquery, serial; result = no_parallel_scan';
-- these sit on the CONNECT BY node of the subquery: START WITH of a join, CONNECT BY with and without
-- PRIOR, and the WHERE. The chain 1 -> 2 -> 3 starts at mod (t_big.a, 3) + 1, and the last subquery has no
-- function and stays parallel. count (z.b), since count(*) here counts the START WITH rows (CBRD-27461)
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z, t_small y where y.a = z.a start with f_pn (z.a) = mod (t_big.a, 3) + 2 connect by prior z.a + 1 = z.a);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z, t_small y where y.a = z.a start with f_pn (z.a) = mod (t_big.a, 3) + 2 connect by prior z.a + 1 = z.a);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a = f_pn (z.a) - 2);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a = f_pn (z.a) - 2);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a + 1 = z.a and f_pn (z.b) > 0);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a + 1 = z.a and f_pn (z.b) > 0);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z where f_sq (z.b) > 2 start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a + 1 = z.a);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z where f_sq (z.b) > 2 start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a + 1 = z.a);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a + 1 = z.a);
show trace;
-- trace goes off before the last query that no show trace reads: its plan would stay in the
-- session and the next case's first show trace over a cached plan would print it
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z start with z.a = mod (t_big.a, 3) + 1 connect by prior z.a + 1 = z.a);


evaluate 'Case 14: Java function that runs SQL, serial in the subquery select list, row by row in the outer select list; result = no_parallel_scan';
-- the Java form of Case 1 and Case 5: f_jq opens jdbc:default:connection, which needs the callback to
-- the client that a parallel worker cannot make
set trace on;
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_jq ('t_one') + z.b from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_jq ('t_one') + z.b from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ a, (select f_jq ('t_one') + z.b from t_small z where z.a = mod (t_big.a, 3) + 1) v from t_big where a <= 3 order by a;
show trace;
-- trace goes off before the last query, as at the end of Case 13
set trace off;
select /*+ recompile no_parallel_scan */ a, (select f_jq ('t_one') + z.b from t_small z where z.a = mod (t_big.a, 3) + 1) v from t_big where a <= 3 order by a;
set trace on;


evaluate 'Case 15: function in the WHERE of a subquery that reads a covering index, a key filter before CBRD-28426, serial, declared function parallel; result = no_parallel_scan';
-- the index covers the subquery. Before CBRD-28426 the call was a key filter of i_key_ab, which the fix checks.
-- Since CBRD-28426 a covering scan leaves a call that may wait to the if predicate of the subquery block
-- (is_covered_if_term), which made the outer scan serial before the fix too, so this case no longer reaches that check
-- each query with f_pn is followed by the same query with f_pp, whose plan the fix must keep parallel
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (k.b) from t_key k where k.a = mod (t_big.a, 3) + 1 and f_pn (k.b) > 0 using index i_key_ab);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (k.b) from t_key k where k.a = mod (t_big.a, 3) + 1 and f_pn (k.b) > 0 using index i_key_ab);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (k.b) from t_key k where k.a = mod (t_big.a, 3) + 1 and f_pp (k.b) > 0 using index i_key_ab);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (k.b) from t_key k where k.a = mod (t_big.a, 3) + 1 and f_pp (k.b) > 0 using index i_key_ab);


evaluate 'Case 16: function in the ROWNUM and ORDERBY_NUM bounds of the subquery, serial, declared function parallel; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 and rownum <= f_pn (1));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 and rownum <= f_pn (1));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 and rownum <= f_pp (1));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select count (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 and rownum <= f_pp (1));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a <= mod (t_big.a, 3) + 1 order by z.b desc for orderby_num () = f_pn (0));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a <= mod (t_big.a, 3) + 1 order by z.b desc for orderby_num () = f_pn (0));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a <= mod (t_big.a, 3) + 1 order by z.b desc for orderby_num () = f_pp (0));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select z.b from t_small z where z.a <= mod (t_big.a, 3) + 1 order by z.b desc for orderby_num () = f_pp (0));


evaluate 'Case 17: function in the aggregates, HAVING and GROUPBY_NUM of a GROUP BY subquery, over an aggregate and in an analytic function, serial, declared function parallel; result = no_parallel_scan';
-- unlike Case 2, the function is the argument of an aggregate of a GROUP BY, in its HAVING and
-- GROUPBY_NUM bound, takes an aggregate as its argument with and without GROUP BY, and is the
-- argument of an analytic function
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pn (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pn (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pp (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pp (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a having f_pn (max (z.b)) > 2);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a having f_pn (max (z.b)) > 2);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a having f_pp (max (z.b)) > 2);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a having f_pp (max (z.b)) > 2);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 group by z.a having groupby_num () = f_pn (0));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 group by z.a having groupby_num () = f_pn (0));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 group by z.a having groupby_num () = f_pp (0));
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (z.b) from t_small z where z.a <= mod (t_big.a, 3) + 1 group by z.a having groupby_num () = f_pp (0));
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pn (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pn (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pp (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pp (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1 group by z.a);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pn (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pn (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pp (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select f_pp (max (z.b)) from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pn (z.b)) over () from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pn (z.b)) over () from t_small z where z.a = mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pp (z.b)) over () from t_small z where z.a = mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select max (f_pp (z.b)) over () from t_small z where z.a = mod (t_big.a, 3) + 1);


evaluate 'Case 18: function in the ON condition of a left outer join in the subquery, serial, declared function parallel; result = no_parallel_scan';
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_nl */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pn (y.b) > 2 where z.a <= mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_nl */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pn (y.b) > 2 where z.a <= mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_nl */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pp (y.b) > 2 where z.a <= mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_nl */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pp (y.b) > 2 where z.a <= mod (t_big.a, 3) + 1);


evaluate 'Case 19: function in the ON condition of a hash left outer join in the subquery, serial, declared function parallel; result = no_parallel_scan';
-- the term reads both tables, so it stays in the ON condition that the hash probe evaluates instead of moving to the scan of y
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_hash */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pn (y.b) > z.b + mod (z.a, 2) where z.a <= mod (t_big.a, 3) + 1);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_hash */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pn (y.b) > z.b + mod (z.a, 2) where z.a <= mod (t_big.a, 3) + 1);
select /*+ recompile */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_hash */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pp (y.b) > z.b + mod (z.a, 2) where z.a <= mod (t_big.a, 3) + 1);
show trace;
-- trace goes off before the last query, as at the end of Case 13
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum (a) from t_big where a <= 10 and b > (select /*+ ordered use_hash */ count (y.b) from t_small z left join t_small y on y.a = z.a and f_pp (y.b) > z.b + mod (z.a, 2) where z.a <= mod (t_big.a, 3) + 1);

drop function f_pn, f_pp, f_sq, f_jq;
drop table t_big, t_small, t_one, t_key;
