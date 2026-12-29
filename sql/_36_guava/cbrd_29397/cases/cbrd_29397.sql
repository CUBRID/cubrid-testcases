/**
 * This test case verifies CBRD-29397: a query that reads two set operations with a WITH clause and runs their
 * subqueries in parallel.
 *
 * A worker that ran the subquery of a WITH clause itself (not as a parallel job) left the memory of that subquery
 * uncleared, and the main thread freed it from its own heap later: cub_server aborted in scan_batch_keep_free ().
 * Every query must return its rows, and the server must stay up.
 *
 * Coverage:
 *   Case 1: the query from the report (UNION and UNION ALL operands, each with a WITH clause)
 *   Case 2: Case 1 with NO_PARALLEL_SUBQUERY on every SELECT - must match Case 1
 *   Case 3: the same set operations through views
 *   Case 4: Case 3 with NO_PARALLEL_SUBQUERY - must match Case 3
 *   Case 5: DIFFERENCE and INTERSECT in place of UNION
 *   Case 6: Case 5 with NO_PARALLEL_SUBQUERY - must match Case 5
 *   Case 7: three operands whose WITH clauses read a table
 *   Case 8: Case 7 with NO_PARALLEL_SUBQUERY - must match Case 7
 *   Case 9: the text of Case 7 again: the plan comes from the XASL cache
 *   Case 10: a subquery run on the main thread fails while its sibling subqueries still run as parallel jobs, inside a
 *            derived table run inline (one operand of UNION ALL), three times - the conversion error each time
 *   Case 11: Case 10 without the derived table: the block that fails is the UNION ALL operand itself, three times
 *   Case 12: a block with no set operation whose subquery on the main thread fails while the jobs of its sibling
 *            subqueries are still queued, three times - the conversion error each time, not "Has been interrupted."
 *   Case 13: the transaction goes on after the errors
 *   Case 14: the server is still up
 *
 * How verified: the trace of each parallel case shows "parallel workers" on the set operations; the serial twin right
 *   after it returns the same rows. Without the fix cub_server aborts at Case 1. Without waiting for the jobs of the
 *   failed block, the clear of the inline derived table reaches a subquery a worker still runs: cub_server aborts in
 *   Case 10 (with the first fix only) or Case 11 (also before it). When the failed block ran the queued jobs itself to
 *   end them, each set ER_INTERRUPTED over the conversion error: Case 12 returned "Has been interrupted.".
 */
drop view if exists v1_29397, v2_29397;
drop table if exists t_29397, big_29397, mid_29397;

create table t_29397 (id int primary key, g int);
insert into t_29397 select rownum, mod (rownum, 10) from db_attribute a, db_attribute b limit 1000;
create table big_29397 (id int primary key, a int, s varchar (40));
insert into big_29397 select rownum, mod (rownum, 97), cast (rownum as varchar) from db_attribute a, db_attribute b, db_attribute c limit 60000;
create table mid_29397 (id int primary key, s varchar (40));
insert into mid_29397 select id, s from big_29397 where id <= 30000;
insert into mid_29397 values (30001, 'x');
update statistics on big_29397, mid_29397;
create view v1_29397 as with x (n) as (select 1 from dual) select n from x union select n + 1 from x;
create view v2_29397 as with x (n) as (select 1 from dual) select n from x union all select n + 1 from x;

set trace on;

evaluate 'Case 1: the query from the report - parallel';
select * from (with x (n) as (select 1 from dual) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select 1 from dual) select n from x union all select n + 1 from x) b
order by 1;
show trace;

evaluate 'Case 2: Case 1 without parallel subqueries - must match Case 1';
select /*+ no_parallel_subquery */ * from (with x (n) as (select 1 from dual) select /*+ no_parallel_subquery */ n from x union select /*+ no_parallel_subquery */ n + 1 from x) a
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select 1 from dual) select /*+ no_parallel_subquery */ n from x union all select /*+ no_parallel_subquery */ n + 1 from x) b
order by 1;

evaluate 'Case 3: the same through views - parallel';
select * from v1_29397 union all select * from v2_29397 order by 1;
show trace;

evaluate 'Case 4: Case 3 without parallel subqueries - must match Case 3';
select /*+ no_parallel_subquery */ * from v1_29397 union all select /*+ no_parallel_subquery */ * from v2_29397 order by 1;

evaluate 'Case 5: DIFFERENCE and INTERSECT in place of UNION - parallel';
select * from (with x (n) as (select 1 from dual) select n + 1 from x difference select n from x) a
union all
select * from (with x (n) as (select 2 from dual) select n from x intersect select n from x) b
order by 1;
show trace;

evaluate 'Case 6: Case 5 without parallel subqueries - must match Case 5';
select /*+ no_parallel_subquery */ * from (with x (n) as (select 1 from dual) select /*+ no_parallel_subquery */ n + 1 from x difference select /*+ no_parallel_subquery */ n from x) a
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select 2 from dual) select /*+ no_parallel_subquery */ n from x intersect select /*+ no_parallel_subquery */ n from x) b
order by 1;

evaluate 'Case 7: three operands whose WITH clauses read a table - parallel';
select * from (with x (n) as (select count (*) from t_29397 where g < 5) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select max (id) from t_29397) select n from x union all select n + 1 from x) b
union all
select * from (with x (n) as (select min (id) from t_29397) select n from x union select n + 1 from x) c
order by 1;
show trace;

evaluate 'Case 8: Case 7 without parallel subqueries - must match Case 7';
select /*+ no_parallel_subquery */ * from (with x (n) as (select count (*) from t_29397 where g < 5) select /*+ no_parallel_subquery */ n from x union select /*+ no_parallel_subquery */ n + 1 from x) a
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select max (id) from t_29397) select /*+ no_parallel_subquery */ n from x union all select /*+ no_parallel_subquery */ n + 1 from x) b
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select min (id) from t_29397) select /*+ no_parallel_subquery */ n from x union select /*+ no_parallel_subquery */ n + 1 from x) c
order by 1;

evaluate 'Case 9: the text of Case 7 again - the plan comes from the XASL cache';
select * from (with x (n) as (select count (*) from t_29397 where g < 5) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select max (id) from t_29397) select n from x union all select n + 1 from x) b
union all
select * from (with x (n) as (select min (id) from t_29397) select n from x union select n + 1 from x) c
order by 1;
show trace;

set trace off;

evaluate 'Case 10: a subquery on the main thread fails while parallel jobs run, in an inline derived table - conversion error, 3 times';
select * from (select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
               from (select count (*) c from mid_29397) p,
                    (select count (b2.s || b1.s) c from big_29397 b1, big_29397 b2 where b1.a = b2.a and b1.s < b2.s) q,
                    (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r) a
union all
select count (*), 1, 1 from mid_29397;
select * from (select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
               from (select count (*) c from mid_29397) p,
                    (select count (b2.s || b1.s) c from big_29397 b1, big_29397 b2 where b1.a = b2.a and b1.s < b2.s) q,
                    (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r) a
union all
select count (*), 1, 1 from mid_29397;
select * from (select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
               from (select count (*) c from mid_29397) p,
                    (select count (b2.s || b1.s) c from big_29397 b1, big_29397 b2 where b1.a = b2.a and b1.s < b2.s) q,
                    (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r) a
union all
select count (*), 1, 1 from mid_29397;

evaluate 'Case 11: Case 10 without the derived table - conversion error, 3 times';
select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
from (select count (*) c from mid_29397) p,
     (select count (b2.s || b1.s) c from big_29397 b1, big_29397 b2 where b1.a = b2.a and b1.s < b2.s) q,
     (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r
union all
select count (*), 1, 1 from mid_29397;
select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
from (select count (*) c from mid_29397) p,
     (select count (b2.s || b1.s) c from big_29397 b1, big_29397 b2 where b1.a = b2.a and b1.s < b2.s) q,
     (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r
union all
select count (*), 1, 1 from mid_29397;
select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
from (select count (*) c from mid_29397) p,
     (select count (b2.s || b1.s) c from big_29397 b1, big_29397 b2 where b1.a = b2.a and b1.s < b2.s) q,
     (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r
union all
select count (*), 1, 1 from mid_29397;

evaluate 'Case 12: the failed block ends its queued jobs without replacing its error - conversion error, 3 times';
select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
from (select count (*) c from mid_29397) p,
     (select count (*) c from big_29397) q,
     (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r;
select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
from (select count (*) c from mid_29397) p,
     (select count (*) c from big_29397) q,
     (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r;
select /*+ no_merge ordered */ p.c c1, q.c c2, r.c c3
from (select count (*) c from mid_29397) p,
     (select count (*) c from big_29397) q,
     (select /*+ no_parallel_subquery */ max (cast (s as int)) c from mid_29397) r;

evaluate 'Case 13: the transaction goes on after the errors';
select count (*), max (id) from mid_29397;
select count (*) from big_29397 where a = 1;

evaluate 'Case 14: the server is still up';
select count (*) from t_29397;

drop view v1_29397, v2_29397;
drop table t_29397, big_29397, mid_29397;
