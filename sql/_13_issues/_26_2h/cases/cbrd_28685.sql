/**
 *  This test case verifies CBRD-28685: a SEMI or ANTI JOIN whose inner side is a derived table that
 *  reads the outer table makes a debug server abort
 *
 *  Such a derived table runs again for each row of the outer table, and its result is freed when that
 *  row ends. The inner scan of a SEMI or ANTI JOIN stops at the first row that matches, and it kept the
 *  page of that row after the result was freed. The page was released later from the freed result, and
 *  a debug server aborted: at the end of the query when the match was on a page kept in memory, and at
 *  the end of the first outer row when the match was on a page of a temp file on disk. The fix releases
 *  the page when the inner scan stops.
 *
 *  Each case prints the rows of t1 that the join keeps, so a server that aborts prints an error instead.
 *
 *  Coverage:
 *    Case 1:  SEMI JOIN with a derived table that reads t1 and fits in the pages kept in memory
 *    Case 2:  ANTI JOIN with the derived table of Case 1
 *    Case 3:  SEMI JOIN with a derived table that reads t1 and runs past the pages kept in memory, with the match on a page on disk
 *    Case 4:  ANTI JOIN with the derived table of Case 3
 */
drop table if exists t1, t2, t3;

create table t1 (c1 int, c2 int);
-- the scan of t1 reads the rows in the order of insertion, so the inner scan for (3, 3) runs last
insert into t1 values (1, 1), (2, 200), (3, 3);
-- t2 x t3 gives the derived table of Cases 3 and 4 about 10,000 rows of one int for each row of t1, about 10 list file pages, past the 4 pages that a temp file keeps in memory (temp_file_memory_size_in_pages default); the ordered hint keeps t2 outer, so the rows come in the order of t2.c1 and the match for t1.c2 + 900 comes after about 9,000 rows, on a page on disk
create table t2 (c1 int);
insert into t2 select level from db_root connect by level <= 1000;
create table t3 (c1 int);
insert into t3 select level from db_root connect by level <= 10;


evaluate 'Case 1: SEMI JOIN with a derived table that reads t1 and fits in the pages kept in memory';
select t1.c1, t1.c2 from t1 semi join (select t2.c1 from t2, t3 where t2.c1 = t1.c1 and t3.c1 = t1.c1) dt on dt.c1 = t1.c2 order by t1.c1;


evaluate 'Case 2: ANTI JOIN with the derived table of Case 1';
select t1.c1, t1.c2 from t1 anti join (select t2.c1 from t2, t3 where t2.c1 = t1.c1 and t3.c1 = t1.c1) dt on dt.c1 = t1.c2 order by t1.c1;


evaluate 'Case 3: SEMI JOIN with a derived table that reads t1 and runs past the pages kept in memory, with the match on a page on disk';
select t1.c1, t1.c2 from t1 semi join (select /*+ ordered */ t2.c1 from t2, t3 where t2.c1 >= t1.c1) dt on dt.c1 = t1.c2 + 900 order by t1.c1;


evaluate 'Case 4: ANTI JOIN with the derived table of Case 3';
select t1.c1, t1.c2 from t1 anti join (select /*+ ordered */ t2.c1 from t2, t3 where t2.c1 >= t1.c1) dt on dt.c1 = t1.c2 + 900 order by t1.c1;


drop table t1, t2, t3;
