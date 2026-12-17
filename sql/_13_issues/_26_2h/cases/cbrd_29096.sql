/**
 *  This test case verifies CBRD-29096: a single-table LIMIT query without ORDER BY scans the whole table instead of
 *  the index of its range predicate
 *
 *  A query without ORDER BY stops at its LIMIT in any scan, but the optimizer charged its index scan for the whole
 *  key range and chose the sequential scan, which reads the heap from its start to the first matching row. The fix
 *  charges the index scan for the rows it reads before the LIMIT. Each case prints the plan or the trace. The cases where a filter
 *  is left to the heap row, where the LIMIT takes most of the range, and where no LIMIT is given keep the sequential
 *  scan.
 *
 *  Coverage:
 *    Case 1:  a range on the primary key with LIMIT scans the index
 *    Case 2:  a LIMIT with an offset scans the index
 *    Case 3:  a LIMIT of 1000 rows scans the index
 *    Case 4:  a range on a secondary index with LIMIT scans that index
 *    Case 5:  each arm of a UNION ALL with its own LIMIT scans the index
 *    Case 6:  a prepared range with a bound LIMIT scans the index
 *    Case 7:  a prepared range whose first bound LIMIT takes most of the range scans the table
 *    Case 8:  guard - a filter left to the heap row keeps the sequential scan
 *    Case 9:  guard - a LIMIT that takes most of the range keeps the sequential scan
 *    Case 10: guard - the same range without LIMIT keeps the sequential scan
 */
drop table if exists t_user;

-- 50,000 short rows loaded in key order: the whole-range cost of the index scan is past the larger one of 1.2 times
-- and 50 above the cost of the sequential scan, so that a plan priced by the whole range is the sequential scan
create table t_user (k varchar(32) primary key, v varchar(40), n int);
insert into t_user
  select 'user' || lpad(rownum, 10, '0'), rpad('b', 40, 'b'), rownum
  from db_class a, db_class b, db_class c, db_class d limit 50000;
create index i_user_n on t_user (n);
update statistics on t_user with fullscan;

evaluate 'Case 1: a range on the primary key with LIMIT scans the index; result = 3 rows from the start of the range';
--@queryplan
select k, n from t_user where k >= 'user0000010001' limit 3;

evaluate 'Case 2: a LIMIT with an offset scans the index; result = 3 rows after the first 10 of the range';
--@queryplan
select k, n from t_user where k >= 'user0000010001' limit 10, 3;

evaluate 'Case 3: a LIMIT of 1000 rows scans the index; result = 1000 rows, the first of the range';
--@queryplan
select count(*), min(n), max(n) from (select /*+ NO_MERGE */ n, v from t_user where k >= 'user0000010001' limit 1000) x;

evaluate 'Case 4: a range on a secondary index with LIMIT scans that index; result = 3 rows from the start of the range';
--@queryplan
select k, n from t_user where n > 10000 limit 3;

evaluate 'Case 5: each arm of a UNION ALL with its own LIMIT scans the index; result = 2 rows of each arm';
--@queryplan
(select k, n from t_user where k >= 'user0000010001' limit 2)
union all
(select k, n from t_user where k >= 'user0000020001' limit 2);

-- Cases 6 and 7 print the trace: the plan of a prepared statement is the one made before its values are known, and the
-- first execution plans it again under them
evaluate 'Case 6: a prepared range with a bound LIMIT scans the index; result = 3 rows, then 2 rows';
prepare q_few from 'select k, n from t_user where k >= ? limit ?';
set trace on;
execute q_few using 'user0000010001', 3;
show trace;
execute q_few using 'user0000020001', 2;
show trace;
set trace off;
deallocate prepare q_few;

evaluate 'Case 7: a prepared range whose first bound LIMIT takes most of the range scans the table; result = 35000 rows';
prepare q_many from 'select /*+ NO_PARALLEL_SCAN */ count(*) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ n, v from t_user where k >= ? limit ?) y';
set trace on;
execute q_many using 'user0000010001', 35000;
show trace;
set trace off;
deallocate prepare q_many;

evaluate 'Case 8: guard - a filter left to the heap row keeps the sequential scan; result = 0 rows';
--@queryplan
select k, n from t_user where k >= 'user0000010001' and instr(v, 'z') > 0 limit 3;

evaluate 'Case 9: guard - a LIMIT that takes most of the range keeps the sequential scan; result = 35000 rows';
--@queryplan
select count(*) from (select /*+ NO_MERGE */ n, v from t_user where k >= 'user0000010001' limit 35000) x;

evaluate 'Case 10: guard - the same range without LIMIT keeps the sequential scan; result = 40000 rows';
--@queryplan
select count(v) from t_user where k >= 'user0000010001';

drop table if exists t_user;
