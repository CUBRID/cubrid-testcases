/**
 *  This test case verifies CBRD-28583: a query execution keeps the first cache fix of the latest
 *  representation of a class and lends it to the later requests of the same execution, also when
 *  parallel workers read the class.
 *
 *  The execution keeps the fixes on the thread that runs it, and parallel workers read the class
 *  on threads of their own. Cases 1 to 4 each run a statement whose plan scans r28583_pq in
 *  parallel, show its trace, and follow it with a parallel(0) twin that returns the same rows,
 *  and Case 3 compares the inserted rows with a parallel(0) SELECT. Each UPDATE of Cases 4 and 5 is
 *  rolled back, so that every twin starts from the same rows. CTP masks
 *  the digits of a trace, so the traces show the parallel scan only as the parallel workers lines
 *  and their tokens. Case 5 runs an UPDATE shaped like that of Case 4 twice and shows the trace
 *  of the second run, whose plan comes from the plan cache, and its twin compiles the plan again.
 *  The output is the same with and without the change. A regression shows as output that differs
 *  from this answer file, or as a debug build that stops on the assert in
 *  heap_classrepr_free_to_cache () when a representation that an execution lent is freed on
 *  another thread. The cases live in their own file because they need the large table r28583_pq.
 *
 *  Coverage:
 *    Case 1:  GROUP BY over a parallel heap scan
 *    Case 2:  hash join whose r28583_pq input is scanned in parallel, and GROUP BY
 *    Case 3:  INSERT of the rows of a GROUP BY over a parallel heap scan
 *    Case 4:  UPDATE of r28583_pq whose uncorrelated subquery scans r28583_pq in parallel
 *    Case 5:  an UPDATE shaped like that of Case 4 runs twice, the second time from the plan
 *             cache, and once with recompile
 */

drop table if exists r28583_pq, r28583_pg, r28583_ps;

-- 100,000 rows with a 100-byte pad: 993 heap pages, 31 times the parallel heap scan threshold of 32 pages that test_mode sets under CTP and 3.9 times the default of 256 pages, so that a scan of r28583_pq runs in parallel; compute_parallel_degree () checks the threshold before it reads the PARALLEL hint
create table r28583_pq (id int primary key, g int, v int, pad varchar(100));
insert into r28583_pq select rownum, mod (rownum, 7), rownum, repeat ('p', 100) from db_class a, db_class b, db_class c, db_class d limit 100000;
create table r28583_pg (g int primary key, name varchar(10));
insert into r28583_pg select rownum - 1, 'g' || (rownum - 1) from db_class limit 7;
create table r28583_ps (g int primary key, c int, s bigint);
update statistics on r28583_pq, r28583_pg with fullscan;

-- under CTP, test_mode also sets the parallel sort and hash join page thresholds to 0, so the GROUPBY and PROBE lines of the traces show parallel workers
-- recompile keeps the plan in the trace of a statement that compiles: a trace of a plan read from the plan cache prints no Query Plan section
set trace on;


evaluate 'Case 1: GROUP BY over a parallel heap scan; result = parallel(0)';
select /*+ recompile parallel(4) */ g, count (*), sum (v) from r28583_pq group by g order by g;
show trace;
select /*+ recompile parallel(0) */ g, count (*), sum (v) from r28583_pq group by g order by g;
show trace;


evaluate 'Case 2: hash join whose r28583_pq input is scanned in parallel, and GROUP BY; result = parallel(0)';
select /*+ recompile parallel(4) use_hash */ p.name, count (*), sum (q.v) from r28583_pq q, r28583_pg p where q.g = p.g and q.v > 30000 group by p.name order by p.name;
show trace;
-- the parallel(0) twin runs its text for the first time, so it compiles anyway and differs from its pair only in the degree
select /*+ parallel(0) use_hash */ p.name, count (*), sum (q.v) from r28583_pq q, r28583_pg p where q.g = p.g and q.v > 30000 group by p.name order by p.name;


evaluate 'Case 3: INSERT of the rows of a GROUP BY over a parallel heap scan; result = parallel(0)';
insert /*+ recompile */ into r28583_ps select /*+ parallel(4) */ g, count (*), sum (v) from r28583_pq where id > 20000 group by g;
show trace;
select g, c, s from r28583_ps order by g;
select /*+ parallel(0) */ g, count (*), sum (v) from r28583_pq where id > 20000 group by g order by g;


evaluate 'Case 4: UPDATE of r28583_pq whose uncorrelated subquery scans r28583_pq in parallel; result = parallel(0)';
autocommit off;
update /*+ recompile */ r28583_pq set v = v + 2 where g = 5 and id > (select /*+ parallel(4) */ max (id) - 70 from r28583_pq where g = 5);
show trace;
-- a show trace after a run from the plan cache prints the plan of an earlier compiled statement that no show trace has read, so trace stays off until the run of Case 5 whose trace is shown
set trace off;
select id, g, v from r28583_pq where id > 99920 and g in (4, 5) order by id;
rollback;
-- the parallel(0) twin runs its text for the first time, so it compiles anyway and differs from its pair only in the degree
update r28583_pq set v = v + 2 where g = 5 and id > (select /*+ parallel(0) */ max (id) - 70 from r28583_pq where g = 5);
select id, g, v from r28583_pq where id > 99920 and g in (4, 5) order by id;
rollback;


evaluate 'Case 5: an UPDATE shaped like that of Case 4 runs twice, the second time from the plan cache, and once with recompile; result = recompile';
-- the second run of the statement text reads its plan from the plan cache, and the twin with recompile compiles it again
update r28583_pq set v = v + 3 where g = 5 and id > (select /*+ parallel(4) */ max (id) - 70 from r28583_pq where g = 5);
rollback;
set trace on;
update r28583_pq set v = v + 3 where g = 5 and id > (select /*+ parallel(4) */ max (id) - 70 from r28583_pq where g = 5);
show trace;
select id, g, v from r28583_pq where id > 99920 and g in (4, 5) order by id;
rollback;
update /*+ recompile */ r28583_pq set v = v + 3 where g = 5 and id > (select /*+ parallel(4) */ max (id) - 70 from r28583_pq where g = 5);
select id, g, v from r28583_pq where id > 99920 and g in (4, 5) order by id;
rollback;
autocommit on;
set trace off;


drop table r28583_pq, r28583_pg, r28583_ps;
