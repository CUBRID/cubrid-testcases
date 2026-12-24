/**
 *  This test case verifies CBRD-29073: A debug server stops on an assertion when MAX gives up reading the
 *  bound of an index and reads the rows
 *
 *  MAX or MIN of the first column of an index and COUNT (*) can be answered from the index or its statistics,
 *  without reading rows. An execution can give that up: a read from the last key toward the first stops when
 *  it cannot latch the previous leaf page at once, and COUNT (*) reads the rows under REPEATABLE READ. Before
 *  the fix such an execution changed the plan itself. A debug server then stopped, because the plan had no
 *  program for an aggregate that now needed one, and every later execution of the same plan read the rows too.
 *  The fix keeps the choice of the plan and what one execution did apart.
 *
 *  Over a partitioned table, giving up left the error of the failed read behind, on which a debug server
 *  stopped when it opened the next partition, and the aggregates after the one that gave up got no value:
 *  COUNT (b) returned 0 and MIN (b) returned NULL. When parallel workers then read the rows, a COUNT (*) that
 *  was answered before MAX gave up was added to the rows they counted and came out twice as large.
 *
 *  Coverage:
 *    Case 1:  MAX over keys that are NULL in every row returns NULL, also when the plan runs again
 *    Case 2:  MAX with other aggregates over the same rows returns the same values as MAX (a + 0)
 *    Case 3:  MIN over an index whose first column is descending returns NULL
 *    Case 4:  COUNT (*) is answered without a scan
 *    Case 5:  the same COUNT (*) reads the rows under REPEATABLE READ
 *    Case 6:  the same COUNT (*) is answered without a scan again under READ COMMITTED
 *    Case 7:  MAX over a partitioned table whose keys are NULL in every row returns NULL
 *    Case 8:  the other aggregates of such a query return their values, wherever MAX stands among them
 *    Case 9:  COUNT (*) beside MAX counts every row once when parallel workers read them
 */

drop table if exists t_29073, c_29073, p_29073, q_29073;

-- 20,000 rows put the NULL keys on many leaf pages, so that MAX walks over the leaf pages from the last one back
create table t_29073 (a int, b int);
create index i_t_29073 on t_29073 (a, b);
insert into t_29073 select null, rownum from db_class x, db_class y, db_class z limit 20000;

evaluate 'Case 1: MAX over keys that are NULL in every row, three times; result = NULL';
select max (a) from t_29073;
select max (a) from t_29073;
select max (a) from t_29073;

evaluate 'Case 2: MAX with other aggregates, and its twin that cannot use the index bound; the same values';
select max (a), sum (b + 1), count (*) from t_29073;
select max (a + 0), sum (b + 1), count (*) from t_29073;

evaluate 'Case 3: MIN over an index whose first column is descending; result = NULL';
drop index i_t_29073 on t_29073;
create index i_t_29073_d on t_29073 (a desc, b);
select min (a) from t_29073;
select min (a) from t_29073;

create table c_29073 (id int primary key, v int);
insert into c_29073 select rownum, rownum from db_class x, db_class y limit 1000;

-- the trace stays on until the end of the file: show trace prints the scan of the query before it
set trace on;

evaluate 'Case 4: COUNT (*) is answered without a scan; the trace shows noscan';
select count (*) from c_29073;
show trace;

evaluate 'Case 5: the same COUNT (*) under REPEATABLE READ; the trace shows a scan that reads the rows';
set transaction isolation level repeatable read;
select count (*) from c_29073;
show trace;

evaluate 'Case 6: the same COUNT (*) under READ COMMITTED again; the trace shows noscan';
set transaction isolation level read committed;
select count (*) from c_29073;
show trace;

set trace off;

create table p_29073 (a int, b int not null, primary key (b)) partition by hash (b) partitions 3;
create index i_p_29073 on p_29073 (a, b);
insert into p_29073 select null, rownum from db_class x, db_class y, db_class z limit 20000;

evaluate 'Case 7: MAX over a partitioned table with NULL keys only, twice; result = NULL';
select max (a) from p_29073;
select max (a) from p_29073;

evaluate 'Case 8: other aggregates before and after MAX; count = 20000, min = 1, max (b) = 20000, sum = 90000';
select count (b), max (a) from p_29073;
select max (a), count (b) from p_29073;
select count (*), min (b), max (a) from p_29073;
select min (b), max (a), max (b), count (*) from p_29073;
select count (*), min (b), sum (b % 10), max (a) from p_29073;

-- the rows fill enough pages for the parallel scan that the hint asks for
create table q_29073 (a int, b int not null, c varchar (200), primary key (b)) partition by hash (b) partitions 3;
create index i_q_29073 on q_29073 (a, b);
insert into q_29073 select null, rownum, repeat ('x', 150) from db_class x, db_class y, db_class z limit 60000;

evaluate 'Case 9: MAX with COUNT (*) under the PARALLEL hint, three times, and with COUNT (b); count = 60000';
select /*+ PARALLEL (4) */ max (a), count (*) from q_29073;
select /*+ PARALLEL (4) */ max (a), count (*) from q_29073;
select /*+ PARALLEL (4) */ max (a), count (*) from q_29073;
select /*+ PARALLEL (4) */ count (*), min (b), max (a), count (b) from q_29073;

drop table t_29073, c_29073, p_29073, q_29073;
