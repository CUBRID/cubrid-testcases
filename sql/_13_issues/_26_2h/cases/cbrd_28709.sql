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
 *
 *  Each case prints the rows of the UNION and then the counters of the table.
 *
 *  Coverage:
 *    Case 1:  DECR in the second operand returns the rows and decrements the counter
 *    Case 2:  INCR in the middle of three operands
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
 */

drop table if exists t_cnt, t_wide;

create table t_cnt (id int primary key, nm varchar(10), cnt int, x int);
insert into t_cnt values (1, 'a', 0, 1), (2, 'b', 0, 2), (3, 'c', 0, 3);
create table t_wide (id int primary key, c1 int, c2 int, c3 int, c4 int, c5 int, c6 int, c7 int, c8 int, c9 int, c10 int, c11 int, c12 int, c13 int, c14 int, c15 int, c16 int, c17 int, c18 int, c19 int, c20 int, c21 int, c22 int, c23 int, c24 int, c25 int, c26 int, c27 int, c28 int, c29 int, c30 int, c31 int, cnt int);
insert into t_wide values (1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0);

-- no ORDER BY on the UNION ALL: a sort over the result takes another path than the operand lists that this case checks
evaluate 'Case 1: DECR in the second operand returns the rows and decrements the counter';
(select 'z', 0 from db_root) union all (select nm, decr(cnt) from t_cnt where id = 1);
select id, cnt from t_cnt order by id;

-- no ORDER BY on the UNION ALL: a sort over the result takes another path than the operand lists that this case checks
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
evaluate 'Case 11: nested UNION ALL groups with INCR and DECR operands return the rows in the serial order';
((select 'y', 0 from db_root) union all (select nm, incr(cnt) from t_cnt where id = 3)) union all ((select nm, cnt from t_cnt where id = 3) union all (select nm, decr(cnt) from t_cnt where id = 3));
select id, cnt from t_cnt order by id;

drop function f_exec;
drop table t_cnt, t_wide;
