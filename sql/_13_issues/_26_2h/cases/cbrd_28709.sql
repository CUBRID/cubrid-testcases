/**
 *  This test case verifies CBRD-28709: a UNION operand with INCR or DECR must give the result of a serial run
 *
 *  A click counter (INCR, DECR, WITH INCREMENT FOR) adds a hidden column to the list of its select.
 *  Without ORDER BY in the operand, the UNION then joined lists of different column counts, and a sort or a read past
 *  the narrower tuple failed an assertion in a debug build or, at a null bitmap boundary of 32 columns,
 *  shifted the values of the other operand by one column in a release build.
 *  A click counter operand that is not the first one also ran in a parallel query worker,
 *  which opened the lock scope of the statement in the worker and read the counter out of the serial order.
 *  The fix wraps such an operand in a derived table that keeps only its visible columns,
 *  and runs the subqueries of a statement with a click counter below the top select serially.
 *  The classes that the click counters of a query write are collected when its XASL is generated, so a counter
 *  below such a wrapper still counts as a write of the query when a function runs it inside a DML statement.
 *  The target of a click counter is looked up and checked for the UPDATE authorization inside such a wrapper too,
 *  so an operand that a rewrite moved into a derived table, for its hidden ORDER BY column or for a LIMIT
 *  on the UNION, increments for a user with UPDATE and is refused for a user without it.
 *
 *  Each case prints the rows of the UNION and then the counters of the table.
 *
 *  Coverage:
 *    Case 1:  DECR in the second operand returns the rows in the order of the operands and decrements the counter
 *    Case 2:  INCR in the middle of three operands returns the rows in the order of the operands
 *    Case 3:  INCR in the first operand with ORDER BY on the UNION
 *    Case 4:  WITH INCREMENT FOR and ORDER BY with LIMIT on the UNION
 *    Case 5:  32 visible columns and INCR in the first operand keep the values of the second operand
 *    Case 6:  the same 32 columns with INCR in the second operand
 *    Case 7:  another operand that reads the same row sees the counter in the order of the operands
 *    Case 8:  UNION DISTINCT and DIFFERENCE with a click counter operand
 *    Case 9:  a click counter operand that returns two rows still fails, and the counters stay unchanged
 *    Case 10: a function that runs a click counter operand on the table that the outer UPDATE changes is refused
 *             and the counters stay unchanged, while the same function in an UPDATE of another table increments
 *    Case 11: nested UNION ALL groups with INCR and DECR operands return the rows in the serial order
 *    Case 12: a click counter operand with a hidden ORDER BY column increments, as the second and as the first operand
 *    Case 13: LIMIT on a UNION ALL with a click counter operand returns the rows in the order of the operands
 *             and increments
 *    Case 14: with only SELECT on the table, a click counter in a UNION operand is refused in each form,
 *             and the counters stay unchanged
 *    Case 15: with UPDATE on the table, the same user increments through a UNION operand
 *    Case 16: a view column that reaches another class by a path is refused as a click counter target
 *             in a UNION operand, the class stays unchanged, and a plain column of the view increments
 *    Case 17: the trace of a UNION ALL without a click counter shows parallel workers (control), and the trace
 *             of the same UNION ALL with DECR in the second operand shows none and that operand in a derived table
 *    Case 18: a prepared UNION ALL with host variables gives the values of a serial run and increments on each
 *             of two executions, for an operand that a later operand reads again and for a hidden ORDER BY column
 *             with a bound LIMIT
 *    Case 19: DIFFERENCE and INTERSECT whose first operand is a UNION ALL with INCR compare only the visible
 *             columns: DIFFERENCE removes and INTERSECT keeps the other row, and INTERSECT keeps the counter row
 *    Case 20: a partitioned click counter target in an operand with a hidden ORDER BY column increments,
 *             as the second operand of a UNION ALL and under ORDER BY
 *    Case 21: 64 visible columns and INCR in the first operand keep the values of the second operand
 *    Case 22: a function that runs a partitioned click counter operand with a hidden ORDER BY column is refused
 *             in an UPDATE of the partitioned table, and increments in an UPDATE of another table
 *    Case 23: a click counter in the top select only keeps the parallel workers of the UNION that its IN subquery
 *             is rewritten into (a derived table), as the same query without a click counter does (control)
 *    Case 24: prepared UNION ALL statements with a click counter that are not put in the plan cache increment on
 *             each of two executions, with a bound LIMIT under ORDER BY and with a hidden ORDER BY column
 */

--+ holdcas on;

drop view if exists v_cnt_path;
drop table if exists t_cnt_link;
drop table if exists t_cnt, t_wide, t_cnt_pref;

-- the indexes are not unique: an operand that looks up one key of a unique index stays on the main thread (CBRD-29365), and these cases are about the operands that go to workers
create table t_cnt (id int not null, nm varchar(10), cnt int, x int);
create index i_t_cnt on t_cnt (id);
insert into t_cnt values (1, 'a', 0, 1), (2, 'b', 0, 2), (3, 'c', 0, 3);
create table t_wide (id int not null, c1 int, c2 int, c3 int, c4 int, c5 int, c6 int, c7 int, c8 int, c9 int, c10 int, c11 int, c12 int, c13 int, c14 int, c15 int, c16 int, c17 int, c18 int, c19 int, c20 int, c21 int, c22 int, c23 int, c24 int, c25 int, c26 int, c27 int, c28 int, c29 int, c30 int, c31 int, cnt int);
create index i_t_wide on t_wide (id);
insert into t_wide values (1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0);

-- no ORDER BY on the UNION ALL: a sort over the result takes another path than the operand lists that this case checks
-- no NO_PARALLEL_SUBQUERY hint either: each operand returns one row, and the case checks that the engine itself runs the click counter operand in the serial order
evaluate 'Case 1: DECR in the second operand returns the rows and decrements the counter';
(select 'z', 0 from db_root) union all (select nm, decr(cnt) from t_cnt where id = 1);
select id, cnt from t_cnt order by id;

-- no ORDER BY on the UNION ALL: a sort over the result takes another path than the operand lists that this case checks
-- no NO_PARALLEL_SUBQUERY hint either: each operand returns one row, and the case checks that the engine itself runs the click counter operand in the serial order
evaluate 'Case 2: INCR in the middle of three operands';
(select 'y', 0 from db_root) union all (select nm, incr(cnt) from t_cnt where id = 2) union all (select 'z', 0 from db_root);
select id, cnt from t_cnt order by id;

evaluate 'Case 3: INCR in the first operand with ORDER BY on the UNION';
(select nm, incr(cnt) from t_cnt where id = 1) union all (select 'z', 0 from db_root) order by 1;
(select nm, incr(cnt) from t_cnt where id = 3) union all (select nm, cnt from t_cnt order by x desc) order by 1, 2;
select id, cnt from t_cnt order by id;

evaluate 'Case 4: WITH INCREMENT FOR and ORDER BY with LIMIT on the UNION';
(select nm, cnt from t_cnt where id = 2 with increment for cnt) union all (select 'z', 0 from db_root) order by 1;
(select nm, incr(cnt) from t_cnt where id = 2) union all (select 'z', 0 from db_root) order by 1 limit 1;
select id, cnt from t_cnt order by id;

-- 32 visible columns need a null bitmap of 4 bytes and 33 columns one of 5 bytes, so a hidden column moves the data of the narrower operand
evaluate 'Case 5: 32 visible columns and INCR in the first operand keep the values of the second operand';
(select c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15, c16, c17, c18, c19, c20, c21, c22, c23, c24, c25, c26, c27, c28, c29, c30, c31, incr(cnt) from t_wide where id = 1) union all (select null, 102, null, 104, null, 106, null, 108, null, 110, null, 112, null, 114, null, 116, null, 118, null, 120, null, 122, null, 124, null, 126, null, 128, null, 130, null, 132 from db_root);
select id, cnt from t_wide order by id;

evaluate 'Case 6: the same 32 columns with INCR in the second operand';
(select null, 102, null, 104, null, 106, null, 108, null, 110, null, 112, null, 114, null, 116, null, 118, null, 120, null, 122, null, 124, null, 126, null, 128, null, 130, null, 132 from db_root) union all (select c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15, c16, c17, c18, c19, c20, c21, c22, c23, c24, c25, c26, c27, c28, c29, c30, c31, incr(cnt) from t_wide where id = 1);
select id, cnt from t_wide order by id;

update t_cnt set cnt = 0;

-- no ORDER BY on the UNION ALL: a sort over the result takes another path than the operand lists that this case checks
-- no NO_PARALLEL_SUBQUERY hint either: each operand returns one row, and the case checks that the engine itself runs the click counter operand in the serial order
evaluate 'Case 7: another operand that reads the same row sees the counter in the order of the operands';
(select nm, cnt from t_cnt where id = 1) union all (select nm, decr(cnt) from t_cnt where id = 1);
(select nm, cnt from t_cnt where id = 1) union all (select nm, incr(cnt) from t_cnt where id = 1) union all (select nm, cnt from t_cnt where id = 1);
(select nm, incr(cnt) from t_cnt where id = 1) union all (select nm, cnt from t_cnt where id = 1);
select id, cnt from t_cnt order by id;

evaluate 'Case 8: UNION DISTINCT and DIFFERENCE with a click counter operand';
(select 'z', 0 from db_root) union (select nm, incr(cnt) from t_cnt where id = 3) order by 1;
(select nm, cnt from t_cnt) difference (select nm, incr(cnt) from t_cnt where id = 3) order by 1;
select id, cnt from t_cnt order by id;

evaluate 'Case 9: a click counter operand that returns two rows still fails, and the counters stay unchanged';
(select nm, incr(cnt) from t_cnt where id in (1, 2)) union all (select 'z', 0 from db_root) order by 1;
select id, cnt from t_cnt order by id;

update t_cnt set cnt = 0;
create or replace function f_exec (q varchar) return int as begin execute immediate q; return 1; end;

-- the third and fourth statements put the click counter below a wrapper, the third for its hidden ORDER BY column
evaluate 'Case 10: a function that runs a click counter operand on the table that the outer UPDATE changes is refused, and the counters stay unchanged';
update t_cnt set cnt = f_exec ('select incr (cnt) from t_cnt where id = 1') where id = 2;
update t_cnt set cnt = f_exec ('select incr (cnt) from t_cnt where id = 1 union all select 0 from db_root') where id = 2;
update t_cnt set cnt = f_exec ('select 0 from db_root union all select incr (cnt) from t_cnt where id = 1') where id = 2;
update t_cnt set cnt = f_exec ('select 0 from db_root union all (select incr (cnt) from t_cnt where id = 1 order by x + 1)') where id = 2;
select id, cnt from t_cnt order by id;
update t_wide set cnt = f_exec ('select 0 from db_root union all select incr (cnt) from t_cnt where id = 1') where id = 1;
select id, cnt from t_cnt order by id;
select id, cnt from t_wide order by id;

update t_cnt set cnt = 0;

-- no ORDER BY on the UNION ALL: a sort over the result takes another path than the operand lists that this case checks
-- no NO_PARALLEL_SUBQUERY hint either: each operand returns one row, and the case checks that the engine itself runs the click counter operand in the serial order
evaluate 'Case 11: nested UNION ALL groups with INCR and DECR operands return the rows in the serial order';
((select 'y', 0 from db_root) union all (select nm, incr(cnt) from t_cnt where id = 3)) union all ((select nm, cnt from t_cnt where id = 3) union all (select nm, decr(cnt) from t_cnt where id = 3));
select id, cnt from t_cnt order by id;

update t_cnt set cnt = 0;

evaluate 'Case 12: a click counter operand with a hidden ORDER BY column increments, as the second and as the first operand';
select 0 from db_root union all (select incr (cnt) from t_cnt where id = 1 order by x + 1) order by 1;
(select incr (cnt) from t_cnt where id = 1 order by x + 1) union all select 0 from db_root order by 1;
select id, cnt from t_cnt order by id;

-- no ORDER BY on the UNION ALL: the rewrite of this case moves the whole UNION into a derived table only for a LIMIT without ORDER BY
evaluate 'Case 13: LIMIT on a UNION ALL with a click counter operand returns the rows in the order of the operands and increments';
(select nm, incr (cnt) from t_cnt where id = 2) union all (select 'z', 0 from db_root) limit 1;
(select 'z', 0 from db_root) union all (select nm, incr (cnt) from t_cnt where id = 2) limit 2;
select id, cnt from t_cnt order by id;

create user u_cnt;
grant select on t_cnt to u_cnt;

evaluate 'Case 14: with only SELECT on the table, a click counter in a UNION operand is refused in each form, and the counters stay unchanged';
call login('u_cnt', '') on class db_user;
(select 'z', 0 from db_root) union all (select nm, incr (cnt) from dba.t_cnt where id = 3);
(select nm, cnt from dba.t_cnt where id = 3 with increment for cnt) union all (select 'z', 0 from db_root);
select 0 from db_root union all (select incr (cnt) from dba.t_cnt where id = 3 order by x + 1);
(select nm, decr (cnt) from dba.t_cnt where id = 3) union all (select 'z', 0 from db_root) limit 1;
call login('dba', '') on class db_user;
select id, cnt from t_cnt order by id;

grant update on t_cnt to u_cnt;

evaluate 'Case 15: with UPDATE on the table, the same user increments through a UNION operand';
call login('u_cnt', '') on class db_user;
(select 'z', 0 from db_root) union all (select nm, incr (cnt) from dba.t_cnt where id = 3) order by 1;
select 0 from db_root union all (select incr (cnt) from dba.t_cnt where id = 3 order by x + 1) order by 1;
call login('dba', '') on class db_user;
select id, cnt from t_cnt order by id;

-- a column of an object type can refer only to a class with DONT_REUSE_OID, and so can a click counter through a view
create table t_cnt_pref (id int primary key, hits int) dont_reuse_oid;
insert into t_cnt_pref values (1, 100);
create table t_cnt_link (id int primary key, pref t_cnt_pref, own int) dont_reuse_oid;
insert into t_cnt_link select 1, p, 5 from t_cnt_pref p where p.id = 1;
create view v_cnt_path as select l.id, l.pref.hits h, l.own from t_cnt_link l;
grant select, update on v_cnt_path to u_cnt;

-- u_cnt has SELECT and UPDATE on the view only, and h reaches t_cnt_pref, on which the view gives no UPDATE
evaluate 'Case 16: a view column that reaches another class by a path is refused as a click counter target in a UNION operand, the class stays unchanged, and a plain column of the view increments';
call login('u_cnt', '') on class db_user;
select 0 from db_root union all select incr (h) from dba.v_cnt_path where id = 1;
select 0 from db_root union all (select incr (h) from dba.v_cnt_path where id = 1 order by own + 1);
select 0 from db_root union all select incr (h) from dba.v_cnt_path where id = 1 limit 2;
select 0 from db_root union all select incr (own) from dba.v_cnt_path where id = 1 order by 1;
call login('dba', '') on class db_user;
select id, hits from t_cnt_pref order by id;
select id, own from t_cnt_link order by id;

update t_cnt set cnt = 0;

-- no ORDER BY on the UNION ALL statements: each operand returns one row, and the traces are those of the unsorted UNION ALL that Case 1 runs
-- CTP prints the numbers of a trace as ?, so the parallel workers line under UNION shows only that the operands ran as parallel jobs
-- the column x gives these statements a form that no earlier statement has, so that each trace prints its query plan
evaluate 'Case 17: the trace of a UNION ALL without a click counter shows parallel workers, and with DECR in the second operand it shows none and a derived table';
set trace on;
(select nm, cnt, x from t_cnt where id = 1) union all (select nm, cnt, x from t_cnt where id = 2);
show trace;
(select nm, cnt, x from t_cnt where id = 1) union all (select nm, decr(cnt), x from t_cnt where id = 2);
show trace;
set trace off;
select id, cnt from t_cnt order by id;

update t_cnt set cnt = 0;

-- no ORDER BY on the first prepared UNION ALL: as in Case 7, each operand returns one row, and the case checks the values in the serial order of the operands
evaluate 'Case 18: a prepared UNION ALL with host variables gives the values of a serial run and increments on each of two executions';
prepare st_cnt from '(select nm, cnt from t_cnt where id = ?) union all (select nm, incr (cnt) from t_cnt where id = ?) union all (select nm, cnt from t_cnt where id = ?)';
execute st_cnt using 3, 3, 3;
execute st_cnt using 3, 3, 3;
deallocate prepare st_cnt;
-- no ORDER BY on the second: as in Case 13, only a LIMIT without ORDER BY moves the whole UNION into a derived table
prepare st_cnt from 'select 0 from db_root union all (select incr (cnt) from t_cnt where id = ? order by x + 1) limit ?';
execute st_cnt using 2, 2;
execute st_cnt using 2, 2;
deallocate prepare st_cnt;
select id, cnt from t_cnt order by id;

update t_cnt set cnt = 0;

-- the counter operand is inside a UNION ALL that is itself the first operand of DIFFERENCE or INTERSECT
evaluate 'Case 19: DIFFERENCE and INTERSECT over a UNION ALL with INCR in its first operand compare the visible columns only';
((select nm, incr(cnt) from t_cnt where id = 1) union all (select 'z', 0 from db_root)) difference (select 'z', 0 from db_root) order by 1, 2;
((select nm, incr(cnt) from t_cnt where id = 1) union all (select 'z', 0 from db_root)) intersect (select 'z', 0 from db_root) order by 1, 2;
((select nm, incr(cnt) from t_cnt where id = 2) union all (select 'z', 0 from db_root)) intersect (select 'b', 0 from db_root) order by 1, 2;
select id, cnt from t_cnt order by id;

drop table if exists t_cnt_part;
create table t_cnt_part (id int not null, nm varchar(10), cnt int, x int) partition by hash (id) partitions 2;
create index i_t_cnt_part on t_cnt_part (id);
insert into t_cnt_part values (1, 'a', 0, 1), (2, 'b', 0, 2);

-- no ORDER BY on the first UNION ALL: each operand returns one row, and the first operand reads the row before the counter operand changes it
evaluate 'Case 20: a partitioned click counter target in an operand with a hidden ORDER BY column increments';
(select nm, cnt from t_cnt_part where id = 1) union all (select nm, incr (cnt) from t_cnt_part where id = 1 order by x + 1);
select 0 from db_root union all (select incr (cnt) from t_cnt_part where id = 2 order by x + 1) order by 1;
select id, cnt from t_cnt_part order by id;

drop table if exists t_wide64;
create table t_wide64 (id int not null, c1 int, c2 int, c3 int, c4 int, c5 int, c6 int, c7 int, c8 int, c9 int, c10 int, c11 int, c12 int, c13 int, c14 int, c15 int, c16 int, c17 int, c18 int, c19 int, c20 int, c21 int, c22 int, c23 int, c24 int, c25 int, c26 int, c27 int, c28 int, c29 int, c30 int, c31 int, c32 int, c33 int, c34 int, c35 int, c36 int, c37 int, c38 int, c39 int, c40 int, c41 int, c42 int, c43 int, c44 int, c45 int, c46 int, c47 int, c48 int, c49 int, c50 int, c51 int, c52 int, c53 int, c54 int, c55 int, c56 int, c57 int, c58 int, c59 int, c60 int, c61 int, c62 int, c63 int, cnt int);
create index i_t_wide64 on t_wide64 (id);
insert into t_wide64 values (1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 0);

-- no ORDER BY on the UNION ALL: as in Case 5 and the 32-column repro of the issue, each operand returns one row and the values are read from the operand lists
-- 64 visible columns and 65 with the hidden one lie on the two sides of a null bitmap boundary, as 32 and 33 do in Case 5
evaluate 'Case 21: 64 visible columns and INCR in the first operand keep the values of the second operand';
(select c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15, c16, c17, c18, c19, c20, c21, c22, c23, c24, c25, c26, c27, c28, c29, c30, c31, c32, c33, c34, c35, c36, c37, c38, c39, c40, c41, c42, c43, c44, c45, c46, c47, c48, c49, c50, c51, c52, c53, c54, c55, c56, c57, c58, c59, c60, c61, c62, c63, incr(cnt) from t_wide64 where id = 1) union all (select null, 102, null, 104, null, 106, null, 108, null, 110, null, 112, null, 114, null, 116, null, 118, null, 120, null, 122, null, 124, null, 126, null, 128, null, 130, null, 132, null, 134, null, 136, null, 138, null, 140, null, 142, null, 144, null, 146, null, 148, null, 150, null, 152, null, 154, null, 156, null, 158, null, 160, null, 162, null, 164 from db_root);
select id, cnt from t_wide64 order by id;

-- Case 10 with the partitioned target of Case 20 in an operand with a hidden ORDER BY column
evaluate 'Case 22: a function that runs a partitioned click counter operand is refused in an UPDATE of that table, and increments in an UPDATE of another table';
update t_cnt_part set cnt = f_exec ('select 0 from db_root union all (select incr (cnt) from t_cnt_part where id = 1 order by x + 1)') where id = 2;
select id, cnt from t_cnt_part order by id;
update t_cnt set cnt = f_exec ('select 0 from db_root union all (select incr (cnt) from t_cnt_part where id = 1 order by x + 1)') where id = 2;
select id, cnt from t_cnt_part order by id;

drop table t_cnt_part, t_wide64;

update t_cnt set cnt = 0;

-- the click counter is in the top select only, so the UNION that its IN subquery is rewritten into (a derived table joined with t_cnt) keeps its parallel workers;
-- the first statement is the control without a click counter
evaluate 'Case 23: a click counter in the top select only keeps the parallel workers of the UNION ALL in its subquery';
set trace on;
select nm, cnt, x from t_cnt where id = 1 and x in ((select 1 from db_root) union all (select 2 from db_root));
show trace;
select nm, incr(cnt), x from t_cnt where id = 1 and x in ((select 1 from db_root) union all (select 2 from db_root));
show trace;
set trace off;
select id, cnt from t_cnt order by id;

update t_cnt set cnt = 0;

-- a statement with ROW_COUNT () is not put in the plan cache, so each EXECUTE binds the values into a copy of the rewritten statement and checks its types again,
-- as every statement does on a server with max_plan_cache_entries=-1; ROW_COUNT () >= -1 is always true
evaluate 'Case 24: prepared UNION ALL statements with a click counter that are not put in the plan cache increment on each of two executions';
prepare st_cnt from '(select nm, incr (cnt) from t_cnt where id = ? and row_count () >= -1) union all (select ''z'', 0 from db_root) order by 1 limit ?';
execute st_cnt using 1, 1;
execute st_cnt using 1, 1;
deallocate prepare st_cnt;
-- no ORDER BY on the second: as in Case 13, only a LIMIT without ORDER BY moves the whole UNION into a derived table
prepare st_cnt from 'select 0 from db_root union all (select incr (cnt) from t_cnt where id = ? and row_count () >= -1 order by x + 1) limit ?';
execute st_cnt using 2, 2;
execute st_cnt using 2, 2;
deallocate prepare st_cnt;
select id, cnt from t_cnt order by id;

drop function f_exec;
drop view v_cnt_path;
drop table t_cnt_link;
drop table t_cnt, t_wide, t_cnt_pref;
drop user u_cnt;

--+ holdcas off;
