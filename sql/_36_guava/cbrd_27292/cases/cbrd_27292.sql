/**
 *  This test case verifies CBRD-27292: a parallel scan whose spec has neither a predicate
 *  nor a "rest" regu list (constant output, e.g. SELECT 1 FROM t) keeps the mergeable list
 *  gather, and a BUILDVALUE without any aggregate never takes that gather.
 *
 *  The px_scan checker used to downgrade a heap, index or list spec with an empty predicate
 *  and an empty rest regu list to CANNOT_LIST_MERGE, so a constant-output heap scan was
 *  gathered row by row. The fix (engine PR #7767) drops that downgrade. Without it, a
 *  BUILDVALUE proc with no aggregate (a HAVING without GROUP BY or aggregate function) could
 *  reach the mergeable list gather, whose result handler reads proc.buildlist from a
 *  buildvalue node. The fix also marks every BUILDVALUE proc CANNOT_LIST_MERGE, so it stays
 *  row by row.
 *
 *  Relation to cbrd_25447: its item 19 already shows a heap constant-output scan
 *  (select null ... with an inst_num limit) gathered as mergeable list. This case adds the
 *  index scan, the list (temp) scan, the parallel = serial results of constant-output scans,
 *  other constant select lists, ROWNUM and LIMIT, stored functions, and the BUILDVALUE with
 *  and without aggregate, which cbrd_25447 does not cover.
 *
 *  Each parallel statement is followed by the same statement under NO_PARALLEL_SCAN. The
 *  rows of a constant-output scan go into rp27292 (parallel) and rs27292 (serial), and the
 *  case prints the row count and the values of both tables. CTP masks the digits of a
 *  trace, so the traces show the gather mode and the parallel workers line as tokens.
 *
 *  Coverage:
 *    Case 1:  SELECT 1 FROM t (heap scan, empty pred + rest): mergeable list, parallel = serial,
 *             and the serial twin shows no parallel workers line
 *    Case 2:  SELECT 1 FROM a NO_MERGE derived table (list scan): mergeable list,
 *             parallel = serial. A derived table spec fetches every derived column into its
 *             pred or rest regu list, so it never had an empty pred + rest - result check only.
 *             The serial twin puts NO_PARALLEL_SCAN in the derived table as well, because the
 *             hint of the outer block does not reach it, and its trace shows no parallel line.
 *    Case 3:  SELECT 1 FROM t HAVING sys_timestamp IS NOT NULL (BUILDVALUE, no aggregate), as a
 *             query and inside INSERT ... SELECT: row by row, one row valued 1 on both sides
 *    Case 4:  the same BUILDVALUE reached with a real predicate, WHERE id > 0 HAVING 1=1, as a
 *             query and inside INSERT ... SELECT: row by row, one row valued 1 on both sides
 *    Case 5:  SELECT 1 FROM tk FORCE INDEX (idx_k) WHERE k > 0 (index scan, key range only):
 *             mergeable list, parallel = serial. The key column is a referenced attribute, so
 *             the index spec keeps it in its rest regu list - result check only, as in Case 2.
 *    Case 6:  several constants, a NULL and an expression in the select list: mergeable list,
 *             parallel = serial
 *    Case 7:  SELECT DISTINCT 1: mergeable list, one row valued 1 on both sides
 *    Case 8:  ROWNUM numbering, ROWNUM <= 10 and LIMIT 10 over a constant-output scan:
 *             mergeable list, the same row numbers and row counts as the serial scan
 *    Case 9:  ROWNUM BETWEEN 5 AND 10, a ROWNUM condition that the workers cannot share:
 *             row by row, the same six rows as the serial scan (a guard, the same before the fix)
 *    Case 10: a Java stored function with a constant argument as the only output: one not
 *             declared PARALLEL_ENABLE stays row by row (a guard, the same before the fix),
 *             one declared PARALLEL_ENABLE takes the mergeable list (runs only on builds with
 *             CBRD-27299), parallel = serial for both
 *    Case 11: BUILDVALUE with an aggregate, COUNT and HAVING COUNT: buildvalue gather,
 *             parallel = serial (a guard, the same before the fix)
 *
 *  HAVING sys_timestamp IS NOT NULL never folds to a constant, so Case 3 builds a BUILDVALUE
 *  whatever happens to a constant HAVING (a constant-true HAVING without GROUP BY used to be
 *  dropped in type checking). Case 4 is the WHERE ... HAVING 1=1 shape from the engine PR review.
 */

drop table if exists t27292, h27292, tk27292, rp27292, rs27292;

-- h27292: one row with a 1920-byte payload of 60 md5 digests, which does not compress
create table h27292 (v varchar(2000));
insert into h27292
select (select group_concat(md5(to_char(level)) separator '') from db_root connect by level <= 30)
    || (select group_concat(md5(to_char(level + 30)) separator '') from db_root connect by level <= 30);

-- t27292: 1000 rows with the payload, about 145 heap pages, past the parallel heap scan threshold
-- of test_mode (32 pages), so that every scan of t27292 without NO_PARALLEL_SCAN runs in parallel.
-- The derived table of Case 2 keeps the payload, so its temp list is about as large.
create table t27292 (id int, pad varchar(2000));
insert into t27292 select level, (select v from h27292) from db_root connect by level <= 1000;

-- tk27292: 50000 distinct keys, idx_k has about 70 leaf pages, about twice the threshold of 32 pages
-- that a parallel index scan compares with its index pages
create table tk27292 (k int);
insert into tk27292 select rownum from t27292 a, (select level from db_root connect by level <= 50) b;
create index idx_k on tk27292 (k);

-- the rows of each parallel statement go into rp27292 and those of its serial twin into rs27292
create table rp27292 (one int, b varchar(10), c int, d int);
create table rs27292 (one int, b varchar(10), c int, d int);

-- SpTest.testInt returns its argument plus one, f_jn27292 is not declared PARALLEL_ENABLE and f_jp27292 is
create function f_jn27292 (x int) return int as language java name 'SpTest.testInt(int) return int';
create function f_jp27292 (x int) return int parallel_enable as language java name 'SpTest.testInt(int) return int';

evaluate 'Case 1: constant output over a heap scan, mergeable list; parallel = serial';
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from t27292;
show trace;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from t27292;
show trace;
set trace off;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 2: constant output over a list scan, mergeable list; parallel = serial';
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from (select /*+ no_merge */ id, pad from t27292) d;
show trace;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from (select /*+ no_merge no_parallel_scan */ id, pad from t27292) d;
show trace;
set trace off;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 3: BUILDVALUE without aggregate (HAVING sys_timestamp), row by row; result = one row valued 1';
set trace on;
select /*+ parallel(4) */ 1 from t27292 having sys_timestamp is not null;
show trace;
set trace off;
select /*+ no_parallel_scan */ 1 from t27292 having sys_timestamp is not null;
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from t27292 having sys_timestamp is not null;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from t27292 having sys_timestamp is not null;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 4: BUILDVALUE without aggregate (WHERE id > 0 HAVING 1=1), row by row; result = one row valued 1';
set trace on;
select /*+ parallel(4) */ 1 from t27292 where id > 0 having 1=1;
show trace;
set trace off;
select /*+ no_parallel_scan */ 1 from t27292 where id > 0 having 1=1;
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from t27292 where id > 0 having 1=1;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from t27292 where id > 0 having 1=1;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 5: constant output over an index scan, mergeable list; parallel = serial';
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from tk27292 force index (idx_k) where k > 0;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from tk27292 force index (idx_k) where k > 0;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 6: constants, a NULL and an expression as the select list, mergeable list; parallel = serial';
set trace on;
insert into rp27292 select /*+ parallel(4) */ 1, 'x', null, 2 + 3 from t27292;
show trace;
set trace off;
insert into rs27292 select /*+ no_parallel_scan */ 1, 'x', null, 2 + 3 from t27292;
select one, b, c, d, count(*) from rp27292 group by one, b, c, d order by 1, 2, 3, 4;
select one, b, c, d, count(*) from rs27292 group by one, b, c, d order by 1, 2, 3, 4;
delete from rp27292;
delete from rs27292;

evaluate 'Case 7: DISTINCT over a constant-output scan, mergeable list; result = one row valued 1';
set trace on;
select /*+ parallel(4) */ distinct 1 from t27292;
show trace;
set trace off;
select /*+ no_parallel_scan */ distinct 1 from t27292;

evaluate 'Case 8: ROWNUM numbering, ROWNUM <= 10 and LIMIT 10, mergeable list; parallel = serial';
-- the numbers that ROWNUM gives go into one, so a number that is missing or given twice shows
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ rownum from t27292;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ rownum from t27292;
select count(*), count(distinct one), min(one), max(one), sum(one) from rp27292;
select count(*), count(distinct one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from t27292 where rownum <= 10;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from t27292 where rownum <= 10;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from t27292 limit 10;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from t27292 limit 10;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 9: ROWNUM BETWEEN 5 AND 10 over a constant-output scan, row by row; result = 6 rows on both sides';
set trace on;
insert into rp27292 (one) select /*+ parallel(4) */ 1 from t27292 where rownum between 5 and 10;
show trace;
set trace off;
insert into rs27292 (one) select /*+ no_parallel_scan */ 1 from t27292 where rownum between 5 and 10;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 10: a Java stored function of a constant as the only output, row by row when not declared and mergeable list when declared PARALLEL_ENABLE; parallel = serial';
-- DISTINCT keeps the output to one row, and the INSERT ... SELECT that follows checks the row count.
-- No trace after those INSERT statements: show trace after an INSERT ... SELECT that calls a stored function prints null
set trace on;
select /*+ parallel(4) */ distinct f_jn27292 (3) from t27292;
show trace;
set trace off;
select /*+ no_parallel_scan */ distinct f_jn27292 (3) from t27292;
insert into rp27292 (one) select /*+ parallel(4) */ f_jn27292 (3) from t27292;
insert into rs27292 (one) select /*+ no_parallel_scan */ f_jn27292 (3) from t27292;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;
set trace on;
select /*+ parallel(4) */ distinct f_jp27292 (4) from t27292;
show trace;
set trace off;
select /*+ no_parallel_scan */ distinct f_jp27292 (4) from t27292;
insert into rp27292 (one) select /*+ parallel(4) */ f_jp27292 (4) from t27292;
insert into rs27292 (one) select /*+ no_parallel_scan */ f_jp27292 (4) from t27292;
select count(*), count(one), min(one), max(one), sum(one) from rp27292;
select count(*), count(one), min(one), max(one), sum(one) from rs27292;
delete from rp27292;
delete from rs27292;

evaluate 'Case 11: BUILDVALUE with an aggregate (COUNT, HAVING COUNT), buildvalue gather; parallel = serial';
set trace on;
select /*+ parallel(4) */ count(*), sum(id) from t27292;
show trace;
set trace off;
select /*+ no_parallel_scan */ count(*), sum(id) from t27292;
set trace on;
select /*+ parallel(4) */ 1 from t27292 having count(*) > 999;
show trace;
set trace off;
select /*+ no_parallel_scan */ 1 from t27292 having count(*) > 999;

drop function f_jn27292;
drop function f_jp27292;
drop table t27292, h27292, tk27292, rp27292, rs27292;
