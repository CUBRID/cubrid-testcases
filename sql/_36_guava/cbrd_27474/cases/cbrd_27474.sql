/**
 *  This test case verifies CBRD-27474: the optimizer discounts a parallel nested loop,
 *  hash join, and input scan toward their parallel cost, and prefers such a plan over
 *  one it cannot parallelize when their serial costs are close. A LIMIT that can stop
 *  the joins early turns the discount off; a LIMIT above an aggregate does not.
 *
 *  Out of scope for this sql TC: the real data buffer size (a server-start parameter)
 *  and the hash-join split cost (needs a build input past max_hash_list_scan_size,
 *  which this data does not reach).
 *
 *  Coverage:
 *    Case 1: 12 driving rows, hash join over a parallel scan of t_27474_b, allowed
 *    Case 2: NO_PARALLEL_SCAN and NO_PARALLEL_HASH_JOIN together, serial nested loop
 *    Case 3: one driving row, nested loop cheaper even against the parallel discount
 *    Case 4: no LIMIT, discounted parallel nested loop driven by t_27474_b
 *    Case 5: LIMIT stops the joins, no discount, nested loop driven by t_27474_m
 *    Case 6: LIMIT above an aggregate does not stop the joins, discount kept
 *    Case 7: hash join result of 256 pages or more, parallel hash join driving a
 *      parallel nested loop
 *    Case 8: same join without b.pad, lists under 256 pages, neither join is discounted
 *    Case 9: PARALLEL(2), at the parallelism-2-or-under boundary, no discount
 *    Case 10: PARALLEL(4), past the boundary, discounted like the default degree
 *    Case 11: NO_PARALLEL_SCAN alone also serializes the plan
 *    Case 12: NO_PARALLEL_HASH_JOIN alone also serializes the plan
 *    Case 13: PARALLEL(3) on the Case 8 join, divisor 1.5, b input scan discounted
 *    Case 14: PARALLEL(2) on the same join, divisor 1.0, b input scan not discounted
 *    Case 15: FOR UPDATE keeps the scans serial, no discount, unlike Case 4
 *    Case 16: the Case 4 join as the source of MERGE, no discount, unlike Case 4
 */

drop table if exists t_27474_d;
drop table if exists t_27474_m;
drop table if exists t_27474_b;
drop table if exists t_27474_x;
create table t_27474_d (id int primary key, name varchar(20));
create table t_27474_m (id int primary key, d_id int, pad char(40));
create table t_27474_b (id int primary key, m_id int, v int, pad varchar(600));
-- the target of the MERGE of Case 16
create table t_27474_x (id int primary key, m_id int);

-- 25 rows, 1 page: stays the driving side, never crosses a parallel threshold
insert into t_27474_d
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 25)
select n, 'N' || n from cte;

-- 10,000 rows, 57 pages: under the 256-page parallel_scan_page_threshold, so a
-- sequential scan of t_27474_m is never priced as parallel (Case 5, 7, 8)
insert into t_27474_m
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 100)
select rownum, mod (rownum, 25) + 1, 'm' from cte a, cte b;

-- 30,000 rows, 1,113 pages: past the 256-page parallel_scan_page_threshold, so
-- a sequential scan of t_27474_b alone is priced as parallel (Case 8) whenever
-- the divisor is above 1.0, i.e. parallelism 3 or more (Case 14's PARALLEL(2)
-- stays at divisor 1.0, so b's own scan is not discounted there either).
-- A hash join over it is priced as parallel only when the projected list it
-- builds or probes also reaches the separate 256-page
-- parallel_hash_join_page_threshold: with b.pad projected, Case 7's list does;
-- without it, Case 8's list does not, so only the join there stays unparallel
insert into t_27474_b
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 200)
select rownum, mod (rownum * 7919, 10000) + 1, mod (rownum, 100),
       md5 (rownum) || md5 (rownum + 1) || md5 (rownum + 2) || md5 (rownum + 3) || md5 (rownum + 4)
       || md5 (rownum + 5) || md5 (rownum + 6) || md5 (rownum + 7) || md5 (rownum + 8) || md5 (rownum + 9)
       || md5 (rownum + 10) || md5 (rownum + 11) || md5 (rownum + 12) || md5 (rownum + 13) || md5 (rownum + 14)
from cte a, cte b
limit 30000;

create index i_27474_m_d on t_27474_m (d_id);
create index i_27474_b_m on t_27474_b (m_id);
update statistics on t_27474_d, t_27474_m, t_27474_b with fullscan;

set trace on;

-- Case 1-8 assume the default parallelism of 4 (discount divisor MIN(2, 4/2) = 2);
-- Case 9/10 pin PARALLEL(2) and PARALLEL(4) instead so the degree-2 boundary does
-- not depend on that default
evaluate 'Case 1: 12 driving rows: hash join over a parallel scan of t_27474_b';
select /*+ recompile */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;
show trace;

evaluate 'Case 2: same query, parallel execution off: serial nested loop, same result';
select /*+ recompile NO_PARALLEL_SCAN NO_PARALLEL_HASH_JOIN */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;
show trace;

evaluate 'Case 3: one driving row: nested loop is cheaper even against the parallel discount';
select /*+ recompile */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name = 'N1' and m.d_id = d.id and b.m_id = m.id;
show trace;

set trace off;

-- the rows of Case 4 and Case 5 come in no fixed order: plans only
set optimization level 514;

evaluate 'Case 4: no LIMIT: discounted, parallel nested loop driven by t_27474_b';
--@queryplan
select /*+ recompile */ b.id, m.id
from t_27474_b b, t_27474_m m
where b.m_id = m.id and b.v = 7;

evaluate 'Case 5: LIMIT stops the joins: no discount, nested loop driven by t_27474_m';
--@queryplan
select /*+ recompile */ b.id, m.id
from t_27474_b b, t_27474_m m
where b.m_id = m.id and b.v = 7
limit 10;

set optimization level 1;

evaluate 'Case 6: LIMIT above an aggregate does not stop the joins: discount kept';
--@queryplan
select /*+ recompile */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id
limit 1;

evaluate 'Case 7: hash join result of 256 pages or more: parallel hash join driving a parallel nested loop';
--@queryplan
select /*+ recompile ordered use_hash(b) use_nl(d) */ count (*), sum (b.v), max (b.pad)
from t_27474_m m, t_27474_b b, t_27474_d d
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;

-- b's own scan stays "parallel sscan" here: at 1,113 pages it alone crosses the
-- parallel threshold, whether or not the hash join around it is discounted
evaluate 'Case 8: same join without b.pad, lists under 256 pages: neither the hash join nor the nested loop is discounted';
--@queryplan
select /*+ recompile ordered use_hash(b) use_nl(d) */ count (*), sum (b.v)
from t_27474_m m, t_27474_b b, t_27474_d d
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;

set trace on;

evaluate 'Case 9: PARALLEL(2), at the parallelism-2-or-under boundary: no discount, serial nested loop';
select /*+ recompile parallel(2) */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;
show trace;

evaluate 'Case 10: PARALLEL(4), past the boundary: discounted like the default degree, parallel hash join';
select /*+ recompile parallel(4) */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;
show trace;

evaluate 'Case 11: NO_PARALLEL_SCAN alone also serializes the plan';
select /*+ recompile NO_PARALLEL_SCAN */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;
show trace;

evaluate 'Case 12: NO_PARALLEL_HASH_JOIN alone also serializes the plan';
select /*+ recompile NO_PARALLEL_HASH_JOIN */ count (*), sum (b.v), max (b.pad)
from t_27474_d d, t_27474_m m, t_27474_b b
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;
show trace;

set trace off;

-- the degree divided by 2.0 gives the divisor: 1.0 at PARALLEL(2), no discount;
-- 1.5 at PARALLEL(3), the first degree with a discount
evaluate 'Case 13: PARALLEL(3), first degree past the boundary: divisor 1.5, b input scan discounted';
--@queryplan
select /*+ recompile ordered use_hash(b) use_nl(d) parallel(3) */ count (*), sum (b.v)
from t_27474_m m, t_27474_b b, t_27474_d d
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;

evaluate 'Case 14: PARALLEL(2), same plan shape: divisor 1.0, b input scan not discounted';
--@queryplan
select /*+ recompile ordered use_hash(b) use_nl(d) parallel(2) */ count (*), sum (b.v)
from t_27474_m m, t_27474_b b, t_27474_d d
where d.name in ('N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'N10', 'N11', 'N12') and m.d_id = d.id and b.m_id = m.id;

-- the executor runs these serially whatever the plan; plans only, as in Case 4
set optimization level 514;

evaluate 'Case 15: FOR UPDATE keeps the scans serial: no discount, unlike Case 4';
--@queryplan
select /*+ recompile */ b.id, m.id
from t_27474_b b, t_27474_m m
where b.m_id = m.id and b.v = 7
for update;

evaluate 'Case 16: the Case 4 join as the source of MERGE: no discount, unlike Case 4';
--@queryplan
merge /*+ recompile */ into t_27474_x x
using (select b.id as bid, m.id as mid from t_27474_b b, t_27474_m m where b.m_id = m.id and b.v = 7) q
on (x.id = q.bid)
when not matched then insert values (q.bid, q.mid);

set optimization level 1;

drop table t_27474_x;
drop table t_27474_d;
drop table t_27474_m;
drop table t_27474_b;
