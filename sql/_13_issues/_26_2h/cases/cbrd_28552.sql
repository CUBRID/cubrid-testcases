/**
 *  This test case verifies CBRD-28552: a server crash after a merge join whose input is built by
 *  an index skip scan on a parallel worker
 *
 *  Index skip scan copies each next value of the first index column into the key range. When a
 *  parallel worker builds the merge join input with that scan, the copies come from the worker
 *  heap, and before the fix the main thread freed them in its own heap at the end of the query,
 *  which crashed the server now and then. The fix releases them on the thread that ran the scan.
 *
 *  Coverage:
 *    Case 1:  the index skip scan alone returns the counts of every first column value
 *    Case 2:  the merge join over the index skip scan input returns the same rows 20 times in a row, and the
 *             plan and the trace of the first run show that parallel workers build the input with the skip scan
 *    Case 3:  the next statement runs on the same server
 */

drop table if exists t_28552_i, t_28552_o;

-- t_28552_i has 7 values of its first index column a, so the skip scan iterates 7 times, and
-- 3000 rows put the index over more than one page; t_28552_o is the outer side of the semi join
create table t_28552_i (a varchar (20), b int, c int);
create index i_t_28552_i on t_28552_i (a, b);
insert into t_28552_i select 'k' || to_char (mod (rownum, 7)), mod (rownum, 13), rownum from db_class x, db_class y limit 3000;
create table t_28552_o (a varchar (20), d int);
insert into t_28552_o select 'k' || to_char (mod (rownum, 9)), rownum from db_class limit 40;
update statistics on t_28552_i with fullscan;
update statistics on t_28552_o with fullscan;

evaluate 'Case 1: the index skip scan alone; result = 7 rows of 33';
select /*+ index_ss */ i.a, count (*) from t_28552_i i where i.b = 5 group by i.a order by i.a;

-- each run is one chance for the crash: before the fix one run in a few crashed the server
evaluate 'Case 2: the merge join over the index skip scan input, 20 runs; result = 7 rows each, and the plan and the trace of the first run show the index skip scan input and its parallel workers';
set trace on;
--@queryplan
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
show trace;
set trace off;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;
select /*+ index_ss use_merge */ o.a, count (*) from t_28552_o o where o.a in (select i.a from t_28552_i i where i.b = 5) group by o.a order by o.a;

evaluate 'Case 3: the next statement runs on the same server; result = 3000';
select count (*) from t_28552_i;

drop table t_28552_i, t_28552_o;
