/**
 *  This test case verifies CBRD-28446: ROWNUM over an ordered inline view or an index scan must follow the input order when parallel scans are enabled
 *
 *  CBRD-27135 let a block with ROWNUM in its select list scan its temp list and index specs in parallel.
 *  The main thread then numbered the rows in the order in which the worker lists were merged,
 *  so ROWNUM no longer matched the sort order of the view or the key order of the index and changed from run to run.
 *  The fix keeps the list and index specs of a block with ROWNUM serial, and heap specs keep the parallel renumbering of CBRD-27135.
 *
 *  Cases 1 to 7 and 9 number the rows of px_tb and print the row count, sum of rn, the order-sensitive signature sum of rn times a,
 *  and the first three and last three pairs of rn and a.
 *  The same query with NO_PARALLEL_SCAN in the ROWNUM block follows as the serial twin and prints the same values.
 *  Column a is unique, so the serial numbering of these cases is fixed.
 *  Case 8 joins the parallel and the serial numbering on a and prints the sum of their products,
 *  which equals the sum of rn squared only when every row gets the same number in both.
 *  Case 10 prints only values that do not depend on the row order, and Cases 11 to 13 print traces.
 *
 *  Coverage:
 *    Case 1:  ROWNUM over a DISTINCT + ORDER BY view follows the sort order
 *    Case 2:  ROWNUM over a GROUP BY + ORDER BY DESC view follows the sort order
 *    Case 3:  ROWNUM over a UNION ALL + ORDER BY view follows the sort order
 *    Case 4:  ROWNUM over an ORDER BY + LIMIT view follows the sort order
 *    Case 5:  ROWNUM over a CTE with DISTINCT + ORDER BY follows the sort order
 *    Case 6:  INSERT SELECT with ROWNUM over the Case 1 view stores the sort order
 *    Case 7:  ROWNUM over a covering index scan follows the key order
 *    Case 8:  ROWNUM over a non-covering index scan numbers every row as the serial scan does
 *    Case 9:  WHERE ROWNUM over the Case 1 view keeps the first rows of the sort order
 *    Case 10: ROWNUM over a heap scan still numbers the rows 1 to N
 *    Case 11: trace of the Case 1 shape - the view list scan is serial and the heap scan inside the view stays parallel
 *    Case 12: trace of the Case 7 shape - the index scan is serial
 *    Case 13: trace of the Case 10 shape, of the index and of the Case 1 temp list without ROWNUM - all stay parallel
 */

drop table if exists px_res, px_ser, px_tb;

-- 20000 rows with eight incompressible md5 strings each: about 470 heap pages, about 80 pages of i_tb_acd with the md5 key part d, and a temp list of a few hundred pages for each ordered view,
-- all past the parallel scan threshold of 32 pages under CTP test_mode=yes, so that without the fix several workers scan the list and the index of the ROWNUM block,
-- with two md5 strings per row the temp list stayed in one part and kept its order even without the fix
create table px_tb (id int primary key, a int, c int, d varchar(32), b varchar(256));
insert into px_tb
select rownum, mod(rownum * 7919, 100003), mod(rownum, 10), md5(rownum * 3), concat(md5(rownum), md5(rownum + 1), md5(rownum + 2), md5(rownum + 3), md5(rownum + 4), md5(rownum + 5), md5(rownum + 6), md5(rownum + 7))
from db_class x, db_class y, db_class z limit 20000;
create index i_tb_acd on px_tb (a, c, d);
update statistics on px_tb;

evaluate 'Case 1: ROWNUM over a DISTINCT + ORDER BY view follows the sort order';
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x) y;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x) y;

evaluate 'Case 2: ROWNUM over a GROUP BY + ORDER BY DESC view follows the sort order';
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, x.a from (select a, id, max(b) b from px_tb group by a, id order by a desc, id desc) x) y;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, x.a from (select a, id, max(b) b from px_tb group by a, id order by a desc, id desc) x) y;

evaluate 'Case 3: ROWNUM over a UNION ALL + ORDER BY view follows the sort order';
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, x.a from (select a, id, b from px_tb where c < 5 union all select a, id, b from px_tb where c >= 5 order by 1, 2) x) y;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, x.a from (select a, id, b from px_tb where c < 5 union all select a, id, b from px_tb where c >= 5 order by 1, 2) x) y;

evaluate 'Case 4: ROWNUM over an ORDER BY + LIMIT view follows the sort order';
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, x.a from (select a, id, b from px_tb order by a, id limit 20000) x) y;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, x.a from (select a, id, b from px_tb order by a, id limit 20000) x) y;

evaluate 'Case 5: ROWNUM over a CTE with DISTINCT + ORDER BY follows the sort order';
with x as (select distinct a, id, b from px_tb order by a, id)
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, x.a from x) y;
with x as (select distinct a, id, b from px_tb order by a, id)
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, x.a from x) y;

evaluate 'Case 6: INSERT SELECT with ROWNUM over the Case 1 view stores the sort order';
create table px_res (rn int, a int);
create table px_ser (rn int, a int);
insert into px_res select rownum, x.a from (select distinct a, id, b from px_tb order by a, id) x;
insert into px_ser select /*+ NO_PARALLEL_SCAN */ rownum, x.a from (select distinct a, id, b from px_tb order by a, id) x;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends from px_res;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends from px_ser;

evaluate 'Case 7: ROWNUM over a covering index scan follows the key order';
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, a, c from px_tb where a >= 0 using index i_tb_acd(+)) y;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 19997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, a, c from px_tb where a >= 0 using index i_tb_acd(+)) y;

-- the non-covering scan reads the heap in OID order after the index, so the numbering follows the heap layout and only the join of the two numberings is fixed
evaluate 'Case 8: ROWNUM over a non-covering index scan numbers every row as the serial scan does';
select count(*), sum(cast(p.rn as bigint) * s.rn)
from (select /*+ NO_MERGE */ rownum rn, a, b from px_tb where a >= 0 using index i_tb_acd(+)) p,
     (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, a, b from px_tb where a >= 0 using index i_tb_acd(+)) s
where p.a = s.a;

evaluate 'Case 9: WHERE ROWNUM over the Case 1 view keeps the first rows of the sort order';
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x where rownum <= 1000) y;
select count(*), sum(rn), sum(cast(rn as bigint) * a), group_concat(if(rn <= 3 or rn > 997, concat(lpad(rn, 5, '0'), ':', a), null) order by 1) rows_at_ends
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x where rownum <= 1000) y;

-- a heap has no row order, so this case prints only values that do not depend on which row gets which number
evaluate 'Case 10: ROWNUM over a heap scan still numbers the rows 1 to N';
select count(*), count(distinct rn), min(rn), max(rn), sum(rn), sum(a)
from (select /*+ NO_MERGE */ rownum rn, a from px_tb) y;
select count(*), count(distinct rn), min(rn), max(rn), sum(rn), sum(a)
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, a from px_tb) y;

-- NO_PARALLEL_SCAN on the outer block keeps the scan of the small derived table y serial, so that only the scans inside y can print parallel lines
set trace on;

evaluate 'Case 11: trace of the Case 1 shape - the view list scan is serial and the heap scan inside the view stays parallel';
select /*+ RECOMPILE NO_PARALLEL_SCAN */ sum(rn) from (select /*+ NO_MERGE */ rownum rn, x.a from (select distinct a, id, b from px_tb order by a, id) x) y;
show trace;

evaluate 'Case 12: trace of the Case 7 shape - the index scan is serial';
select /*+ RECOMPILE NO_PARALLEL_SCAN */ sum(rn) from (select /*+ NO_MERGE */ rownum rn, a, c from px_tb where a >= 0 using index i_tb_acd(+)) y;
show trace;

evaluate 'Case 13: trace of the Case 10 shape, of the index and of the Case 1 temp list without ROWNUM - all stay parallel';
select /*+ RECOMPILE NO_PARALLEL_SCAN */ sum(rn) from (select /*+ NO_MERGE */ rownum rn, a from px_tb) y;
show trace;
select /*+ RECOMPILE NO_PARALLEL_SCAN */ count(c) from (select /*+ NO_MERGE */ a, c from px_tb where a >= 0 using index i_tb_acd(+)) y;
show trace;
select /*+ RECOMPILE NO_PARALLEL_SCAN */ count(a) from (select /*+ NO_MERGE */ x.a from (select distinct a, id, b from px_tb order by a, id) x) y;
show trace;

set trace off;

drop table px_res, px_ser, px_tb;
