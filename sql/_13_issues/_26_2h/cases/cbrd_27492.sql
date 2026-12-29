/**
 * This test case verifies CBRD-27492 : a MERGE that updates many target rows
 * never returned.
 *
 * Bug: MERGE opens its statement-level system operation before executing its
 * UPDATE / INSERT sub-SELECTs. The GROUP BY that MERGE adds for the duplicate
 * target check abandons hash aggregation (every target OID is unique) and,
 * since CBRD-27177, sorted in parallel. A sort worker that had to create a
 * temporary file (empty temp file cache, e.g. right after server start) called
 * log_sysop_start on the transaction of the leader and blocked forever on the
 * rmutex_topop the leader held, while the leader waited for the worker.
 *
 * Fix: parallel execution is disabled for the SELECTs MERGE generates and,
 * for anything else that decides a parallel degree while a system operation
 * is open (a derived table in the USING clause has no MERGE flag), in
 * compute_parallel_degree. The parallel index scan, which does not use that
 * function, makes the same check.
 *
 * Before the fix the first MERGE hung when no cached temp file was available.
 * The deadlock does not depend on the statement shape, so every case below
 * reproduced it on a freshly started server. A SQL test case cannot restart the
 * server, so a temp file that an earlier test case left behind can hide the hang
 * here. CBRD-27562 later removed the system operation from the creation of a
 * temporary file, so on a current build this file checks only the results of the
 * MERGE. The shell test case shell/_06_issues/_26_2h/cbrd_27492 in
 * cubrid-testcases-private-ex restarts the server before each MERGE and counts the
 * parallel worker threads while the MERGE runs, which shows a MERGE that went
 * parallel on a current build. The affected-row count and the count of updated
 * rows are the check. They do not show which of the two parts of the fix kept a
 * MERGE serial.
 *
 * Coverage:
 *   Case 1: WHEN MATCHED UPDATE, every row of the target matches
 *   Case 2: WHEN MATCHED UPDATE and WHEN NOT MATCHED INSERT in one MERGE
 *   Case 3: USING a derived table with ORDER BY (no MERGE flag on the nested
 *           SELECT, its ORDER BY sort is gated at run time)
 *   Case 4: USING a derived table joined with USE_HASH
 */
drop table if exists t1, t2, t3;

-- t1 has 10000 rows on 133 pages, and the MERGE of each case matches at least 8000 of them. The GROUP BY that MERGE
-- adds gives up hash aggregation when the first 2000 rows are all distinct, and then it sorts. CTP runs with
-- test_mode=yes, which lowers parallel_sort_page_threshold from 256 pages to 0, so that sort is a candidate for
-- parallel execution on a host with 3 or more cores.
create table t1 (a int primary key, b int, c int, d char(10), e char(100), f char(500), index i_t1_b(b));
create table t2 (a int, b int, c int, d char(10), e char(100), f char(500), index i_t2_b(b), primary key(a, b)) partition by hash(b) partitions 3;
create table t3 (b int, x int);

insert into t1 select rownum, rownum, rownum, rownum||'', rownum||'', rownum||'' from db_class c1, db_class c2, db_class c3 limit 10000;
insert into t3 select b, b*2 from t1;


evaluate 'Case 1: WHEN MATCHED UPDATE, every row of the target matches; 10000 rows affected, 10000 rows updated';
insert into t2 select a, b, c, d, e, f from t1;
select count(*) from t2;

merge into t2 using t1 on (t1.a=t2.a) when matched then update set t2.b=t1.a+1, t2.c=t1.c, t2.d=t1.d;
select count(*) from t2 where b = a + 1;


evaluate 'Case 2: WHEN MATCHED UPDATE and WHEN NOT MATCHED INSERT in one MERGE; 10000 rows affected, 8000 of them updated';
truncate table t2;
insert into t2 select a, b, c, d, e, f from t1 where a <= 8000;
select count(*) from t2;

merge into t2 using t1 on (t1.a=t2.a)
when matched then update set t2.b=t1.a+1, t2.c=t1.c, t2.d=t1.d
when not matched then insert values (t1.a, t1.b, t1.c, t1.d, t1.e, t1.f);
select count(*) from t2;
select count(*) from t2 where b = a + 1;


evaluate 'Case 3: USING a derived table with ORDER BY; 10000 rows affected, 10000 rows updated';
truncate table t2;
insert into t2 select a, b, c, d, e, f from t1;

merge into t2 using (select a, b, c, d from t1 order by b desc) s on (s.a=t2.a) when matched then update set t2.b=s.a+1, t2.c=s.c, t2.d=s.d;
select count(*) from t2 where b = a + 1;


evaluate 'Case 4: USING a derived table joined with USE_HASH; 10000 rows affected, 10000 rows updated, 10000 rows with c = a * 2';
truncate table t2;
insert into t2 select a, b, c, d, e, f from t1;

merge into t2 using (select /*+ USE_HASH */ t1.a, t1.c, t1.d, t3.x from t1, t3 where t1.b = t3.b) s on (s.a=t2.a) when matched then update set t2.b=s.a+1, t2.c=s.x, t2.d=s.d;
select count(*) from t2 where b = a + 1;
select count(*) from t2 where c = a * 2;

drop table t1, t2, t3;
