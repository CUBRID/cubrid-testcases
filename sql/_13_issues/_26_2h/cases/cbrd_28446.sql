/*
 * This test case verifies CBRD-28446 : ROWNUM projected over an ordered input
 * (an unmerged ordered inline view or an index scan) must follow the input
 * order, also when the inner blocks run in parallel.
 *
 * Bug: CBRD-27135 let a block with ROWNUM in its select list run its list and
 * index specs in parallel. The main thread then numbered the rows in the order
 * the worker lists were merged, so ROWNUM no longer matched the sort order of
 * the view (or the key order of the index) and changed from run to run.
 * Fix: a block with ROWNUM keeps its list and index specs serial again. Heap
 * specs keep the parallel renumbering of CBRD-27135 (a heap has no row order).
 *
 * Self-checking: rk holds the serial rank of every row (row_number () over
 * (order by a, id) with NO_PARALLEL_SCAN; a is unique). Each check joins the
 * numbered rows with rk on a and prints OK only when every row got ROWNUM equal
 * to its rank. RECOMPILE keeps a cached plan out of the picture.
 *
 * Table sizing: eight md5 strings per row (incompressible, 256 bytes) make
 * the temp list of the ordered views (20000 rows) long enough that the workers
 * split it into several parts; with two md5 strings the list stayed in one
 * part and kept its order even without the fix. px_tb and the index i_tb_ac
 * (a, c) are both above the parallel scan threshold that the CTP test_mode=yes
 * sets (32 pages), so without the fix the ROWNUM block scans the list or the
 * index in parallel (Cases 1, 3, 5, 6, 7, 8 printed NOK).
 *
 * Coverage:
 *   Case 1: ROWNUM over a DISTINCT + ORDER BY view (Jira repro)
 *   Case 2: ROWNUM over a GROUP BY + ORDER BY DESC view
 *   Case 3: ROWNUM over a UNION ALL + ORDER BY view
 *   Case 4: ROWNUM over an ORDER BY + LIMIT view
 *   Case 5: ROWNUM over a CTE with DISTINCT + ORDER BY
 *   Case 6: INSERT ... SELECT ROWNUM over the Case 1 view
 *   Case 7: ROWNUM over a covering index scan (key order)
 *   Case 8: ROWNUM over a non-covering index scan vs NO_PARALLEL_SCAN (the heap
 *           lookup may read the rows in heap order, so the serial run is the reference)
 *   Case 9: WHERE ROWNUM <= 1000 over the Case 1 view (already serial, guard)
 *   Case 10: ROWNUM over a heap scan still forms 1..N (parallel kept, guard)
 *   Case 11: trace, Case 1 shape -> the view list scan is serial, the heap scan
 *            inside the view stays parallel
 *   Case 12: trace, Case 7 shape -> the index scan is serial
 *   Case 13: trace, Case 10 shape and the index without ROWNUM -> still parallel
 */

drop table if exists px_res;
drop table if exists rk;
drop table if exists px_tb;

create table px_tb (id int primary key, a int, c int, b varchar(256));
insert into px_tb
select rownum, mod(rownum * 7919, 100003), mod(rownum, 10), concat(md5(rownum), md5(rownum + 1), md5(rownum + 2), md5(rownum + 3), md5(rownum + 4), md5(rownum + 5), md5(rownum + 6), md5(rownum + 7))
from db_class x, db_class y, db_class z limit 20000;
create index i_tb_ac on px_tb (a, c);
update statistics on px_tb;

create table rk (a int primary key, r int);
insert into rk select a, rn from (select /*+ NO_PARALLEL_SCAN */ row_number() over (order by a, id) rn, a from px_tb) w;
select count(*), min(r), max(r) from rk;

evaluate 'Case 1: ROWNUM over a DISTINCT + ORDER BY view';
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (y.rn = rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x) y, rk
where y.a = rk.a;

evaluate 'Case 2: ROWNUM over a GROUP BY + ORDER BY DESC view';
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (y.rn = 20001 - rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, x.a from (select a, id, max(b) b from px_tb group by a, id order by a desc, id desc) x) y, rk
where y.a = rk.a;

evaluate 'Case 3: ROWNUM over a UNION ALL + ORDER BY view';
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (y.rn = rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, x.a from (select a, id, b from px_tb where c < 5 union all select a, id, b from px_tb where c >= 5 order by 1, 2) x) y, rk
where y.a = rk.a;

evaluate 'Case 4: ROWNUM over an ORDER BY + LIMIT view';
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (y.rn = rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, x.a from (select a, id, b from px_tb order by a, id limit 20000) x) y, rk
where y.a = rk.a;

evaluate 'Case 5: ROWNUM over a CTE with DISTINCT + ORDER BY';
with x as (select distinct a, id, b from px_tb order by a, id)
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (y.rn = rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, x.a from x) y, rk
where y.a = rk.a;

evaluate 'Case 6: INSERT ... SELECT ROWNUM over the Case 1 view';
create table px_res (rn int, a int);
insert into px_res select rownum, x.a from (select distinct a, id, b from px_tb order by a, id) x;
select if (count(*) = 20000 and sum(if (px_res.rn = rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from px_res, rk
where px_res.a = rk.a;

evaluate 'Case 7: ROWNUM over a covering index scan';
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (y.rn = rk.r, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, a, c from px_tb where a >= 0 using index i_tb_ac(+)) y, rk
where y.a = rk.a;

evaluate 'Case 8: ROWNUM over a non-covering index scan vs NO_PARALLEL_SCAN';
select /*+ RECOMPILE */ if (count(*) = 20000 and sum(if (p.rn = s.rn, 1, 0)) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, a, b from px_tb where a >= 0 using index i_tb_ac(+)) p,
     (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, a, b from px_tb where a >= 0 using index i_tb_ac(+)) s
where p.a = s.a;

evaluate 'Case 9: WHERE ROWNUM <= 1000 over the Case 1 view';
select /*+ RECOMPILE */ if (count(*) = 1000 and sum(if (y.rn = rk.r, 1, 0)) = 1000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x where rownum <= 1000) y, rk
where y.a = rk.a;

evaluate 'Case 10: ROWNUM over a heap scan forms 1..N';
select /*+ RECOMPILE */ if (count(*) = 20000 and count(distinct rn) = 20000 and min(rn) = 1 and max(rn) = 20000, 'OK', 'NOK') result
from (select /*+ NO_MERGE */ rownum rn, a from px_tb) y;

set trace on;

evaluate 'Case 11: trace, ROWNUM over the ordered view -> list scan serial, heap scan parallel';
select /*+ RECOMPILE */ sum(rn) from (select /*+ NO_MERGE */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x) y;
show trace;

evaluate 'Case 12: trace, ROWNUM over the index -> index scan serial';
select /*+ RECOMPILE */ sum(rn) from (select /*+ NO_MERGE */ rownum rn, a, c from px_tb where a >= 0 using index i_tb_ac(+)) y;
show trace;

evaluate 'Case 13: trace, ROWNUM over the heap and the index without ROWNUM -> parallel';
select /*+ RECOMPILE */ sum(rn) from (select /*+ NO_MERGE */ rownum rn, a from px_tb) y;
show trace;
select /*+ RECOMPILE */ count(c) from (select /*+ NO_MERGE */ a, c from px_tb where a >= 0 using index i_tb_ac(+)) y;
show trace;

set trace off;

drop table px_res;
drop table rk;
drop table px_tb;
