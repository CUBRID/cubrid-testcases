/**
 *  This test case verifies CBRD-28551: MIN/MAX at the bound of a multi-column index whose first column
 *  is NULL in every row leaks the prefixed key buffer of each key it skips
 *
 *  MIN or MAX of the first column of an index reads the leaf from the index bound and skips the keys
 *  whose first column is NULL. A key that shares a prefix with the other keys of its page comes back
 *  in a buffer of its own, and before the fix each skipped key leaked that buffer, so a debug server
 *  aborted at the end of the request. The fix clears the key of each skipped slot.
 *
 *  The trace of a MIN/MAX shows how it was evaluated: a SCAN line with noscan and agl and the name of
 *  the index means that the value came from the index bound, and a heap scan line without agl means
 *  that the rows were read. MIN (a + 0) and MAX (a + 0) cannot use the index bound, and in Cases 1, 2,
 *  6, 7 and 8 they must return the same value as the query at the bound: they follow it, except in
 *  Case 2, where the twin comes first so that Case 3 is the statement right after MAX (a). Cases 1 and 6
 *  also show the trace of their twin. CTP masks the digits of a trace.
 *  Cases 2 and 7 print no trace: their MAX or MIN reads the index from its last key toward the first
 *  over NULL keys, and that read gives up and reads the rows when it cannot latch the previous leaf
 *  page at once, so its trace can change from run to run.
 *
 *  Coverage:
 *    Case 1:  MIN of a first column that is NULL in every row returns NULL
 *    Case 2:  MAX of the same column returns NULL
 *    Case 3:  the next statement runs on the same server
 *    Case 4:  MIN of the second column does not take the index bound and returns its smallest value
 *    Case 5:  MIN and MAX of a first column that holds strings long enough to be compressed in the key
 *    Case 6:  MIN and MAX of a first column that is NULL in most rows return the smallest and the largest
 *             of the other values
 *    Case 7:  Case 6 with other values over an index whose first column is descending
 *    Case 8:  (control) MIN and MAX skip the keys that the transaction deleted and return the next value
 */

drop table if exists t_28551;

-- 20000 rows put the NULL keys on many leaf pages of 16K: the keys of one page share the prefix
-- (NULL, 'v<n>') that the leak needs, and the request-end check of a debug server catches it
-- 20000 rows: 65 heap pages. CTP runs SQL tests with test_mode=yes, which lowers the parallel heap scan
-- threshold from its default of 256 pages to 32 when parallel_scan_page_threshold is not set; 65 pages is
-- about 2 times 32, so on a server with more than 2 cores a trace that reads the rows (the twins, Case 4)
-- has a parallel workers line under its SCAN line
create table t_28551 (a smallint, b varchar, c varchar);
create index i_t_28551 on t_28551 (a, b desc, c desc);
insert into t_28551 (b, c)
  select 'v' || to_char (mod (rownum, 20)), to_char (rownum) from db_class x, db_class y, db_class z limit 20000;

-- the trace stays on until the end of the file: show trace prints the plan and the scan of the query before it
set trace on;

evaluate 'Case 1: MIN of a first column that is NULL in every row; result = NULL';
select min (a) from t_28551;
show trace;
select min (a + 0) from t_28551;
show trace;

evaluate 'Case 2: MAX of the same column; result = NULL';
select max (a + 0) from t_28551;
select max (a) from t_28551;

evaluate 'Case 3: the next statement runs on the same server; result = 20000';
select count (*) from t_28551;

evaluate 'Case 4: MIN of the second column; result = v0';
select min (b) from t_28551;
show trace;

drop table t_28551;

-- strings of 300 bytes are stored compressed in the key, and reading the first column decompresses
-- them into a buffer of its own that the request must free
drop table if exists t_28551_c;
create table t_28551_c (a varchar, b int);
create index i_t_28551_c on t_28551_c (a, b);
insert into t_28551_c values (repeat ('x', 300), 1), (repeat ('y', 300), 2);

evaluate 'Case 5: MIN and MAX of a compressed first column; result = 300 x, 300 y';
select min (a) from t_28551_c;
show trace;
select max (a) from t_28551_c;
show trace;

drop table t_28551_c;

-- 20000 rows as in Case 1, but a is -3 in 1000 rows and 42 in 1000 rows: the NULL keys come first in
-- the index, so MIN skips 18000 of them before it returns -3 from the first key that is not NULL, and
-- MAX reads 42 from the last key; 65 heap pages as in Case 1, so the trace of the twin has a parallel workers line
drop table if exists t_28551_p;
create table t_28551_p (a smallint, b varchar, c varchar);
create index i_t_28551_p on t_28551_p (a, b desc, c desc);
insert into t_28551_p (a, b, c)
  select case when rownum <= 1000 then -3 when rownum <= 2000 then 42 end, 'v' || to_char (mod (rownum, 20)),
         to_char (rownum)
  from db_class x, db_class y, db_class z limit 20000;

evaluate 'Case 6: MIN and MAX of a first column that is NULL in most rows; result = -3, 42';
select min (a), max (a) from t_28551_p;
show trace;
select min (a + 0), max (a + 0) from t_28551_p;
show trace;

drop table t_28551_p;

-- Case 7: the rows of Case 6 with -7 and 35 in a, under an index whose first column is descending: there MIN reads
-- the index from its last key toward the first and skips the NULL keys at that end, so it prints no trace, as Case 2
-- a server that aborts at the end of Case 7 still answers the next few statements, so Case 8 stays right after it:
-- before the fix (11.5.0.3189-db28403 debug), a file of Case 7 and Case 8 alone failed from the insert of Case 8 on
drop table if exists t_28551_d;
create table t_28551_d (a smallint, b varchar, c varchar);
create index i_t_28551_d on t_28551_d (a desc, b desc, c desc);
insert into t_28551_d (a, b, c)
  select case when rownum <= 1000 then -7 when rownum <= 2000 then 35 end, 'v' || to_char (mod (rownum, 20)),
         to_char (rownum)
  from db_class x, db_class y, db_class z limit 20000;

evaluate 'Case 7: Case 6 with other values over an index whose first column is descending; result = -7, 35';
select min (a), max (a) from t_28551_d;
select min (a + 0), max (a + 0) from t_28551_d;

drop table t_28551_d;

-- Case 8 (control): no key is NULL, a is -3 in 2000 rows and 42 in 18000 rows, and the transaction deletes every -3,
-- so MIN skips 2000 keys that its snapshot does not see before it reaches 42; the fix clears such a key too
-- before the fix this case did not fail the request-end check either (11.5.0.3189-db28403 debug), so it checks
-- only the value and the trace of the path that skips such keys
drop table if exists t_28551_v;
create table t_28551_v (a smallint, b varchar, c varchar);
create index i_t_28551_v on t_28551_v (a, b desc, c desc);
insert into t_28551_v (a, b, c)
  select case when rownum <= 2000 then -3 else 42 end, 'v' || to_char (mod (rownum, 20)), to_char (rownum)
  from db_class x, db_class y, db_class z limit 20000;

autocommit off;
delete from t_28551_v where a = -3;

evaluate 'Case 8: MIN and MAX after the transaction deleted every -3; result = 42, 42';
select min (a), max (a) from t_28551_v;
show trace;
select min (a + 0), max (a + 0) from t_28551_v;

rollback;
autocommit on;

drop table t_28551_v;
set trace off;
