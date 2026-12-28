/**
 *  This test case verifies CBRD-27135: the parallel scan keeps its fast "gather: mergeable list"
 *  path for queries that use ROWNUM.
 *
 *  Before the fix any ROWNUM (inst_num) in the query blocked the mergeable list path, so a heap
 *  scan was demoted to "gather: row by row".
 *
 *  The fix (engine PR #7567) accepts two ROWNUM forms.
 *    - SELECT ROWNUM, ... with ROWNUM only as a pass-through output column: workers leave the
 *      value empty and the main thread assigns 1..N when it merges the worker lists.
 *    - WHERE ROWNUM <= N or < N, a single upper-bound term: workers draw global numbers from a
 *      shared atomic counter and stop once the quota is used. The bound is read once per
 *      execution, also from a host variable. NULL and bounds of 0 or below give no row, and a
 *      bound past BIGINT gives every row.
 *  Other uses stay off the mergeable list path: ROWNUM in an expression or a CASE condition,
 *  ROWNUM = k, ORDER BY ... LIMIT, GROUP BY or aggregates in the same block. With the second form
 *  an index scan and a scan of a temporary list stay serial.
 *
 *  The mapping between rows and numbers depends on worker scheduling, so a case prints only the
 *  numbers or their count, sum, min, max and count distinct. Cases 21 and 22 print rows too,
 *  because their scans stay serial and the mapping is fixed. Each parallel query either prints
 *  fixed values or is followed by its NO_PARALLEL_SCAN twin, whose values must be the same, and
 *  the trace of the twin of Case 3 shows that NO_PARALLEL_SCAN took effect. Every case shows a
 *  trace, because two traps make a case pass while testing nothing.
 *    - a derived table without NO_MERGE is folded into the enclosing aggregate, and the aggregate
 *      rule blocks the fast path before the ROWNUM rule runs.
 *    - a ROWNUM that nobody reads is folded to the constant 1.
 *  RECOMPILE keeps a plan cached by an earlier statement out of each case, and Case 20 runs one
 *  query twice without it.
 *
 *  cbrd_25447 Case 20 already pins the mergeable list for count(*) over a NO_MERGE derived table
 *  with ROWNUM in its select list. This test case checks what that one does not.
 *
 *  Coverage:
 *    Case 1:  SELECT ROWNUM, no qualifying row - mergeable list
 *    Case 2:  20 qualifying rows spread over the workers - numbers 1..20
 *    Case 3:  all rows - count, sum, min, max and count distinct of ROWNUM, same as serial
 *    Case 4:  WHERE ROWNUM <= 5 - numbers 1..5, mergeable list
 *    Case 5:  WHERE ROWNUM < 5 - numbers 1..4, mergeable list
 *    Case 6:  WHERE ROWNUM folded into an aggregate - stays off the mergeable list, count 3
 *    Case 7:  fractional bounds (<= 0.6, < 1.4, <= 2.5) - counts 0, 1 and 2, same as serial
 *    Case 8:  ROWNUM and ROWNUM + 1 together - the expression alone keeps it row by row,
 *             r = rn + 1 on every row, same as serial
 *    Case 9:  ROWNUM in a CASE condition - stays row by row, same as serial
 *    Case 10: ORDER BY ... LIMIT with ROWNUM - stays blocked, 3 numbers
 *    Case 11: GROUP BY with max(ROWNUM) - stays blocked, same totals as serial
 *    Case 12: partitioned table - numbers stay 1..N across partitions
 *    Case 13: partitioned table - the WHERE ROWNUM quota is global
 *    Case 14: partitioned table, WHERE ROWNUM <= 10005 (more rows than one partition holds) -
 *             numbers 1..10005, same as serial
 *    Case 15: two plain ROWNUM columns - mergeable list, both get the same number on every row
 *    Case 16: WHERE ROWNUM = 1 and ROWNUM = 3 are no upper bound - stay row by row (as before
 *             the fix), one row each
 *    Case 17: WHERE ROWNUM <= 0 and <= -3 - no row, mergeable list
 *    Case 18: a bound past BIGINT - every row, mergeable list, same as serial
 *    Case 19: the bound from a host variable, executed with 5, 3, 0, NULL and 2.5 -
 *             numbers 1..5, 1..3, none, none and 1..2, mergeable list
 *    Case 20: WHERE ROWNUM <= 4 run twice without RECOMPILE - numbers 1..4 both times
 *    Case 21: WHERE ROWNUM <= 5 over an index - stays serial (as before the fix),
 *             the first 5 keys, while the same index without ROWNUM is scanned in parallel
 *    Case 22: WHERE ROWNUM <= 5 over a sorted derived table that is not merged - the scan of the
 *             list stays serial (as before the fix), the first 5 rows in the sort order, while
 *             the same list without ROWNUM is scanned in parallel
 *    Case 23: rows with a value longer than a page before two ROWNUM columns - numbers 1..N on
 *             every row, same as serial
 *    Case 24: WHERE ROWNUM <= 10005 and plain SELECT ROWNUM - the number of each row equals its
 *             position in the merged list
 *    Case 25: a parallel partition followed by a serial one - numbers 1..N continue into the
 *             serial partition, same as serial
 *    Case 26: a negative NUMERIC bound and a DOUBLE bound past BIGINT - no row and every row,
 *             mergeable list, same as serial
 *    Case 27: ROWNUM >= 2 AND ROWNUM <= 5, and ROWNUM <= 3 OR ROWNUM = 7 - no upper bound, row by
 *             row, same as serial
 */

-- 20,000 rows with three md5 strings each (incompressible): about 190 heap pages, past the
-- parallel heap scan threshold of 32 pages that CTP sets with test_mode=yes. val = id mod 1000
drop table if exists px_rn;
create table px_rn (id int, val int, pad varchar(100));
insert into px_rn
select rownum, rownum % 1000, concat(md5(rownum), md5(rownum + 7919), md5(rownum * 31 + 7))
from db_class a, db_class b, db_class c, db_class d, db_class e limit 20000;

set trace on;

evaluate 'Case 1: SELECT ROWNUM with no qualifying row; result = gather: mergeable list';
select /*+ recompile PARALLEL(8) */ rownum, id from px_rn where id > 20000;
show trace;

evaluate 'Case 2: 20 qualifying rows over all workers; result = numbers 1..20';
select /*+ recompile PARALLEL(8) */ rownum from px_rn where val = 7 order by 1;
show trace;

evaluate 'Case 3: all rows, ROWNUM statistics; result = same as serial';
select /*+ recompile */ count(*) c, sum(rn) sm, min(rn) mn, max(rn) mx, count(distinct rn) dc
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn) t;
show trace;
select /*+ recompile */ count(*) c, sum(rn) sm, min(rn) mn, max(rn) mx, count(distinct rn) dc
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn) t;
show trace;

evaluate 'Case 4: WHERE ROWNUM <= 5; result = numbers 1..5';
-- only rn is printed: which rows are drawn depends on the workers
select /*+ recompile */ rn
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 5) t order by rn;
show trace;

evaluate 'Case 5: WHERE ROWNUM < 5; result = numbers 1..4';
select /*+ recompile */ rn
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum < 5) t order by rn;
show trace;

evaluate 'Case 6: WHERE ROWNUM folded into an aggregate; result = not mergeable list, count 3';
select /*+ recompile */ count(*) from (select /*+ PARALLEL(8) */ id from px_rn where rownum <= 3) t;
show trace;

evaluate 'Case 7: fractional WHERE ROWNUM bounds; result = counts 0, 1 and 2, same as serial';
select /*+ recompile */ pa.c, pb.c, pc.c
from (select count(*) c from (select /*+ PARALLEL(8) NO_MERGE */ id from px_rn where rownum <= 0.6) t) pa,
     (select count(*) c from (select /*+ PARALLEL(8) NO_MERGE */ id from px_rn where rownum < 1.4) t) pb,
     (select count(*) c from (select /*+ PARALLEL(8) NO_MERGE */ id from px_rn where rownum <= 2.5) t) pc;
show trace;
select /*+ recompile */ sa.c, sb.c, sc.c
from (select count(*) c from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ id from px_rn where rownum <= 0.6) t) sa,
     (select count(*) c from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ id from px_rn where rownum < 1.4) t) sb,
     (select count(*) c from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ id from px_rn where rownum <= 2.5) t) sc;

evaluate 'Case 8: ROWNUM and ROWNUM + 1 together; result = row by row, no row with r <> rn + 1, same as serial';
-- the plain rn would pass on its own, so only the expression r keeps it row by row
select /*+ recompile */ count(*) c, min(r) mn, max(r) mx, sum(case when r = rn + 1 then 0 else 1 end) bad
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, rownum + 1 r, id from px_rn) t;
show trace;
select /*+ recompile */ count(*) c, min(r) mn, max(r) mx, sum(case when r = rn + 1 then 0 else 1 end) bad
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, rownum + 1 r, id from px_rn) t;

evaluate 'Case 9: ROWNUM in a CASE condition; result = row by row, one first row, same as serial';
-- unblocked, every worker would tag its own first row as first
select /*+ recompile */ count(*) c, sum(case tag when 'first' then 1 else 0 end) f
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, case when rownum = 1 then 'first' else 'other' end tag, id
      from px_rn) t;
show trace;
select /*+ recompile */ count(*) c, sum(case tag when 'first' then 1 else 0 end) f
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, case when rownum = 1 then 'first' else 'other' end tag, id
      from px_rn) t;

evaluate 'Case 10: ORDER BY ... LIMIT with ROWNUM; result = stays blocked, 3 numbers';
-- count(distinct rn) keeps ROWNUM referenced, otherwise it is folded to a constant
select /*+ recompile */ count(distinct rn)
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn order by id limit 3) t;
show trace;

evaluate 'Case 11: GROUP BY with max(ROWNUM); result = stays blocked, same totals as serial';
select /*+ recompile */ count(*) g, sum(cnt) tot, max(mr) gmx
from (select /*+ PARALLEL(8) */ val, count(*) cnt, max(rownum) mr from px_rn group by val) t;
show trace;
select /*+ recompile */ count(*) g, sum(cnt) tot, max(mr) gmx
from (select /*+ NO_PARALLEL_SCAN */ val, count(*) cnt, max(rownum) mr from px_rn group by val) t;

set trace off;

-- the same rows in two range partitions of 10,000 rows, about 95 heap pages each: every
-- partition has to pass the threshold of 32 pages on its own or it is scanned serially
drop table if exists px_pt;
create table px_pt (id int, val int, pad varchar(100))
partition by range (id) (
  partition pa values less than (10001),
  partition pb values less than (20001)
);
insert into px_pt
select rownum, rownum % 1000, concat(md5(rownum), md5(rownum + 7919), md5(rownum * 31 + 7))
from db_class a, db_class b, db_class c, db_class d, db_class e limit 20000;

set trace on;

evaluate 'Case 12: partitioned table, numbers stay 1..N across partitions; result = same as serial';
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_pt) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_pt) t;

evaluate 'Case 13: partitioned table, the WHERE ROWNUM quota is global; result = numbers 1..5';
select /*+ recompile */ rn
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_pt where rownum <= 5) t order by rn;
show trace;

evaluate 'Case 14: partitioned table, WHERE ROWNUM <= 10005 needs rows of both partitions; result = 10005 numbers 1..10005, same as serial';
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_pt where rownum <= 10005) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_pt where rownum <= 10005) t;

evaluate 'Case 15: two plain ROWNUM columns; result = mergeable list, a = b on every row, same as serial';
-- the merge writes the number into every pass-through ROWNUM column of a row
select /*+ recompile */ count(*) c, sum(case when a = b then 0 else 1 end) bad, min(a) mn, max(b) mx, count(distinct a) d
from (select /*+ PARALLEL(8) NO_MERGE */ rownum a, rownum b, id from px_rn) t;
show trace;
select /*+ recompile */ count(*) c, sum(case when a = b then 0 else 1 end) bad, min(a) mn, max(b) mx, count(distinct a) d
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum a, rownum b, id from px_rn) t;

evaluate 'Case 16: WHERE ROWNUM = 1 and ROWNUM = 3 are no upper bound; result = row by row, one row each';
select /*+ recompile */ rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum = 1) t;
show trace;
select /*+ recompile */ rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum = 3) t;
show trace;

evaluate 'Case 17: WHERE ROWNUM <= 0 and <= -3; result = no row, mergeable list';
select /*+ recompile */ rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 0) t;
show trace;
select /*+ recompile */ rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= -3) t;
show trace;

evaluate 'Case 18: a bound past BIGINT; result = every row, mergeable list, same as serial';
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 99999999999999999999) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn where rownum <= 99999999999999999999) t;

evaluate 'Case 19: the bound from a host variable; result = numbers 1..5, 1..3, none, none and 1..2, mergeable list';
-- the bound is read once per execution, so each execution of the same plan takes its own value
prepare q_rn from 'select rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= ?) t order by rn';
execute q_rn using 5;
show trace;
execute q_rn using 3;
execute q_rn using 0;
execute q_rn using null;
show trace;
execute q_rn using 2.5;
deallocate prepare q_rn;

evaluate 'Case 20: WHERE ROWNUM <= 4 run twice without RECOMPILE; result = numbers 1..4 both times';
-- no recompile, so the second run can take the plan of the first from the plan cache, and the
-- quota of the second run must start again from 0
select rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 4) t order by rn;
select rn from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 4) t order by rn;
show trace;

set trace off;

-- i_pad on the 96 characters of pad: 146 leaf pages (SHOW INDEX CAPACITY), past the threshold
-- of 32 pages, so that an index scan of it runs in parallel
create index i_pad on px_rn (pad);
update statistics on px_rn with fullscan;

set trace on;

evaluate 'Case 21: WHERE ROWNUM <= 5 over the index i_pad; result = serial index scan, the first 5 keys, same as serial';
-- a serial index scan numbers the rows in key order, so the rows of the five numbers are fixed
select /*+ recompile */ rn, id
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where pad >= '0' and rownum <= 5 using index i_pad) t order by rn;
show trace;
select /*+ recompile */ rn, id
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn where pad >= '0' and rownum <= 5 using index i_pad) t order by rn;
-- control: without ROWNUM the scan of the same index runs in parallel
select /*+ recompile */ count(*), sum(id)
from (select /*+ PARALLEL(8) NO_MERGE */ id from px_rn where pad >= '0' using index i_pad) t;
show trace;

evaluate 'Case 22: WHERE ROWNUM <= 5 over a sorted derived table that is not merged; result = serial scan of the list, the first 5 rows in the sort order';
-- DISTINCT keeps the derived table as a sorted list of about 150 pages
select /*+ recompile */ rn, val, id
from (select /*+ NO_MERGE */ rownum rn, x.val, x.id
      from (select distinct val, id, pad from px_rn order by val, id) x where rownum <= 5) y order by rn;
show trace;
-- control: in the same NO_MERGE block without ROWNUM the scan of the list runs in parallel
select /*+ recompile */ count(*), sum(id) from (select /*+ NO_MERGE */ x.val, x.id from (select distinct val, id, pad from px_rn order by val, id) x) y;
show trace;

set trace off;

-- px_big: the rows of px_rn, and in one row of 400 a value of 19,200 characters (150 sha2
-- digests), longer than a page of 16 KB. The heap keeps that value out of the row, so px_big
-- has 189 heap pages, past the threshold of 32 pages
drop table if exists px_big;
create table px_big (id int, pad varchar(100), big varchar(40000));
insert into px_big
select id, pad, case when id % 400 = 0 then
  sha2(id * 1000 + 0, 512) || sha2(id * 1000 + 1, 512) || sha2(id * 1000 + 2, 512) || sha2(id * 1000 + 3, 512) || sha2(id * 1000 + 4, 512) ||
  sha2(id * 1000 + 5, 512) || sha2(id * 1000 + 6, 512) || sha2(id * 1000 + 7, 512) || sha2(id * 1000 + 8, 512) || sha2(id * 1000 + 9, 512) ||
  sha2(id * 1000 + 10, 512) || sha2(id * 1000 + 11, 512) || sha2(id * 1000 + 12, 512) || sha2(id * 1000 + 13, 512) || sha2(id * 1000 + 14, 512) ||
  sha2(id * 1000 + 15, 512) || sha2(id * 1000 + 16, 512) || sha2(id * 1000 + 17, 512) || sha2(id * 1000 + 18, 512) || sha2(id * 1000 + 19, 512) ||
  sha2(id * 1000 + 20, 512) || sha2(id * 1000 + 21, 512) || sha2(id * 1000 + 22, 512) || sha2(id * 1000 + 23, 512) || sha2(id * 1000 + 24, 512) ||
  sha2(id * 1000 + 25, 512) || sha2(id * 1000 + 26, 512) || sha2(id * 1000 + 27, 512) || sha2(id * 1000 + 28, 512) || sha2(id * 1000 + 29, 512) ||
  sha2(id * 1000 + 30, 512) || sha2(id * 1000 + 31, 512) || sha2(id * 1000 + 32, 512) || sha2(id * 1000 + 33, 512) || sha2(id * 1000 + 34, 512) ||
  sha2(id * 1000 + 35, 512) || sha2(id * 1000 + 36, 512) || sha2(id * 1000 + 37, 512) || sha2(id * 1000 + 38, 512) || sha2(id * 1000 + 39, 512) ||
  sha2(id * 1000 + 40, 512) || sha2(id * 1000 + 41, 512) || sha2(id * 1000 + 42, 512) || sha2(id * 1000 + 43, 512) || sha2(id * 1000 + 44, 512) ||
  sha2(id * 1000 + 45, 512) || sha2(id * 1000 + 46, 512) || sha2(id * 1000 + 47, 512) || sha2(id * 1000 + 48, 512) || sha2(id * 1000 + 49, 512) ||
  sha2(id * 1000 + 50, 512) || sha2(id * 1000 + 51, 512) || sha2(id * 1000 + 52, 512) || sha2(id * 1000 + 53, 512) || sha2(id * 1000 + 54, 512) ||
  sha2(id * 1000 + 55, 512) || sha2(id * 1000 + 56, 512) || sha2(id * 1000 + 57, 512) || sha2(id * 1000 + 58, 512) || sha2(id * 1000 + 59, 512) ||
  sha2(id * 1000 + 60, 512) || sha2(id * 1000 + 61, 512) || sha2(id * 1000 + 62, 512) || sha2(id * 1000 + 63, 512) || sha2(id * 1000 + 64, 512) ||
  sha2(id * 1000 + 65, 512) || sha2(id * 1000 + 66, 512) || sha2(id * 1000 + 67, 512) || sha2(id * 1000 + 68, 512) || sha2(id * 1000 + 69, 512) ||
  sha2(id * 1000 + 70, 512) || sha2(id * 1000 + 71, 512) || sha2(id * 1000 + 72, 512) || sha2(id * 1000 + 73, 512) || sha2(id * 1000 + 74, 512) ||
  sha2(id * 1000 + 75, 512) || sha2(id * 1000 + 76, 512) || sha2(id * 1000 + 77, 512) || sha2(id * 1000 + 78, 512) || sha2(id * 1000 + 79, 512) ||
  sha2(id * 1000 + 80, 512) || sha2(id * 1000 + 81, 512) || sha2(id * 1000 + 82, 512) || sha2(id * 1000 + 83, 512) || sha2(id * 1000 + 84, 512) ||
  sha2(id * 1000 + 85, 512) || sha2(id * 1000 + 86, 512) || sha2(id * 1000 + 87, 512) || sha2(id * 1000 + 88, 512) || sha2(id * 1000 + 89, 512) ||
  sha2(id * 1000 + 90, 512) || sha2(id * 1000 + 91, 512) || sha2(id * 1000 + 92, 512) || sha2(id * 1000 + 93, 512) || sha2(id * 1000 + 94, 512) ||
  sha2(id * 1000 + 95, 512) || sha2(id * 1000 + 96, 512) || sha2(id * 1000 + 97, 512) || sha2(id * 1000 + 98, 512) || sha2(id * 1000 + 99, 512) ||
  sha2(id * 1000 + 100, 512) || sha2(id * 1000 + 101, 512) || sha2(id * 1000 + 102, 512) || sha2(id * 1000 + 103, 512) || sha2(id * 1000 + 104, 512) ||
  sha2(id * 1000 + 105, 512) || sha2(id * 1000 + 106, 512) || sha2(id * 1000 + 107, 512) || sha2(id * 1000 + 108, 512) || sha2(id * 1000 + 109, 512) ||
  sha2(id * 1000 + 110, 512) || sha2(id * 1000 + 111, 512) || sha2(id * 1000 + 112, 512) || sha2(id * 1000 + 113, 512) || sha2(id * 1000 + 114, 512) ||
  sha2(id * 1000 + 115, 512) || sha2(id * 1000 + 116, 512) || sha2(id * 1000 + 117, 512) || sha2(id * 1000 + 118, 512) || sha2(id * 1000 + 119, 512) ||
  sha2(id * 1000 + 120, 512) || sha2(id * 1000 + 121, 512) || sha2(id * 1000 + 122, 512) || sha2(id * 1000 + 123, 512) || sha2(id * 1000 + 124, 512) ||
  sha2(id * 1000 + 125, 512) || sha2(id * 1000 + 126, 512) || sha2(id * 1000 + 127, 512) || sha2(id * 1000 + 128, 512) || sha2(id * 1000 + 129, 512) ||
  sha2(id * 1000 + 130, 512) || sha2(id * 1000 + 131, 512) || sha2(id * 1000 + 132, 512) || sha2(id * 1000 + 133, 512) || sha2(id * 1000 + 134, 512) ||
  sha2(id * 1000 + 135, 512) || sha2(id * 1000 + 136, 512) || sha2(id * 1000 + 137, 512) || sha2(id * 1000 + 138, 512) || sha2(id * 1000 + 139, 512) ||
  sha2(id * 1000 + 140, 512) || sha2(id * 1000 + 141, 512) || sha2(id * 1000 + 142, 512) || sha2(id * 1000 + 143, 512) || sha2(id * 1000 + 144, 512) ||
  sha2(id * 1000 + 145, 512) || sha2(id * 1000 + 146, 512) || sha2(id * 1000 + 147, 512) || sha2(id * 1000 + 148, 512) || sha2(id * 1000 + 149, 512)
end
from px_rn;

set trace on;

evaluate 'Case 23: rows with a value longer than a page before two ROWNUM columns; result = numbers 1..N on every row, same as serial';
-- rn and rnb follow big in the select list, so the merge writes them after the long value
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx, sum(rn) sm,
       sum(case when rnb = rn then 0 else 1 end) bad, count(big) wide, max(length(big)) len
from (select /*+ PARALLEL(8) NO_MERGE */ big, rownum rn, id, rownum rnb from px_big) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx, sum(rn) sm,
       sum(case when rnb = rn then 0 else 1 end) bad, count(big) wide, max(length(big)) len
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ big, rownum rn, id, rownum rnb from px_big) t;

evaluate 'Case 24: the number of each row equals its position in the merged list; result = no row out of place';
-- the outer block reads the merged list serially and numbers it again as r2, so rn = r2 on every
-- row only when the merge numbered the rows by their position, with WHERE ROWNUM and without
select /*+ recompile */ count(*) c, sum(case when rn = r2 then 0 else 1 end) bad
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rn, rownum r2
      from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 10005) t) u;
show trace;
select /*+ recompile */ count(*) c, sum(case when rn = r2 then 0 else 1 end) bad
from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rn, rownum r2
      from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn) t) u;
show trace;

set trace off;

-- px_mix: 10,000 rows in pa, about 95 heap pages past the threshold of 32 pages, and 100 rows in
-- pb, one page below it, so pa is scanned in parallel and pb serially after it
drop table if exists px_mix;
create table px_mix (id int, val int, pad varchar(100))
partition by range (id) (
  partition pa values less than (10001),
  partition pb values less than (20001)
);
insert into px_mix
select rownum, rownum % 1000, concat(md5(rownum), md5(rownum + 7919), md5(rownum * 31 + 7))
from db_class a, db_class b, db_class c, db_class d, db_class e limit 10000;
insert into px_mix
select 10000 + rownum, rownum % 1000, concat(md5(rownum), md5(rownum + 7919), md5(rownum * 31 + 7))
from db_class a, db_class b limit 100;

set trace on;

evaluate 'Case 25: a parallel partition followed by a serial one; result = numbers 1..10100 and 1..10050, same as serial';
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_mix) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_mix) t;
-- the WHERE ROWNUM quota reaches into the serial partition
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_mix where rownum <= 10050) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_mix where rownum <= 10050) t;

evaluate 'Case 26: a negative NUMERIC bound and a DOUBLE bound past BIGINT; result = no row and every row, mergeable list, same as serial';
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= -99999999999999999999) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn where rownum <= -99999999999999999999) t;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 1e30) t;
show trace;
select /*+ recompile */ count(*) c, count(distinct rn) d, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn where rownum <= 1e30) t;

evaluate 'Case 27: an AND and an OR of two ROWNUM terms are no upper bound; result = row by row, same as serial';
select /*+ recompile */ count(*) c, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum >= 2 and rownum <= 5) t;
show trace;
select /*+ recompile */ count(*) c, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn where rownum >= 2 and rownum <= 5) t;
-- an OR of ROWNUM terms cannot stop the scan, ROWNUM OR a column is refused by the parser
select /*+ recompile */ count(*) c, min(rn) mn, max(rn) mx
from (select /*+ PARALLEL(8) NO_MERGE */ rownum rn, id from px_rn where rownum <= 3 or rownum = 7) t;
show trace;
select /*+ recompile */ count(*) c, min(rn) mn, max(rn) mx
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ rownum rn, id from px_rn where rownum <= 3 or rownum = 7) t;

set trace off;

drop table if exists px_rn, px_pt, px_big, px_mix;
