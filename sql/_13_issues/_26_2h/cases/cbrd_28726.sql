/**
 *  This test case verifies CBRD-28726: a query with ORDER BY and LIMIT that gets multiple range optimization
 *  on a function index scan fails with an internal error with FOR UPDATE, UPDATE, or INCR()
 *
 *  On a function index such as (i, j, sqrt(d)), a condition on the function expression stays a data filter
 *  when the scan locks the rows or reads them again, and in some forms also without a lock.
 *  The optimizer still chose multiple range optimization, and the key limit for it could not be made,
 *  so the client failed with an internal error, and a debug build stopped on an assertion.
 *  The fix gives up multiple range optimization when the index scan keeps a data filter,
 *  so these queries sort the rows. Each case prints its plan and its rows,
 *  next to a twin without the index where the plan changes.
 *
 *  Coverage:
 *    Case 1:  FOR UPDATE with a condition on sqrt(d) sorts and returns the first two rows in j order
 *    Case 2:  FOR UPDATE with (i, sqrt(d)) IN sorts and returns the first two rows in j order
 *    Case 3:  INCR() with a condition on sqrt(d) returns the first two rows in j order
 *    Case 4:  UPDATE with ORDER BY and LIMIT and a condition on sqrt(d) updates the first two rows in j order
 *    Case 5:  a condition on round(d) without a lock sorts and returns the first two rows in j order
 *    Case 6:  a BETWEEN on round(d) without a lock sorts and returns the first two rows in j order
 *    Case 7:  FOR UPDATE that selects only the key columns sorts
 *    Case 8:  FOR UPDATE with a host variable in the condition and in LIMIT sorts
 *    Case 9:  a condition on sqrt(d) without a lock keeps multiple range optimization
 *    Case 10: FOR UPDATE with a condition on a plain column keeps multiple range optimization
 */
drop table if exists t_func;

-- 3000 rows: every 97th i and every 13th d are NULL
create table t_func (id int, i int, d double, p varchar(20), j int, c int);
insert into t_func select rownum, case when rownum % 97 = 0 then null else rownum % 10 end, case when rownum % 13 = 0 then null else rownum * 3 end, 'p' || rownum, rownum % 7, rownum * 3 from db_class a, db_class b, db_class c limit 3000;
create index i_func_sqrt on t_func (i, j, sqrt(d));
create index i_func_round on t_func (i, j, round(d));
create index i_func_col on t_func (i, j, c);
update statistics on t_func with fullscan;

evaluate 'Case 1: FOR UPDATE with a condition on sqrt(d) sorts and returns the first two rows in j order';
--@queryplan
select p from t_func where i in (3, 2, 7) and sqrt(d) < 7 using index i_func_sqrt(+) order by j limit 2 for update;
--@queryplan
select p from t_func where i in (3, 2, 7) and sqrt(d) < 7 using index none order by j limit 2;

evaluate 'Case 2: FOR UPDATE with (i, sqrt(d)) IN sorts and returns the first two rows in j order';
--@queryplan
select p from t_func where (i, sqrt(d)) in ((3, 3), (2, 6), (7, 9)) using index i_func_sqrt(+) order by j limit 2 for update;
--@queryplan
select p from t_func where (i, sqrt(d)) in ((3, 3), (2, 6), (7, 9)) using index none order by j limit 2;

-- Cases 3 and 4 run with autocommit off and roll back what they change
evaluate 'Case 3: INCR() with a condition on sqrt(d) returns the first two rows in j order';
autocommit off;
--@queryplan
select p, incr(c) from t_func where i in (3, 2, 7) and sqrt(d) < 7 using index i_func_sqrt(+) order by j limit 2;
select id, c from t_func where id in (2, 7) order by id;
rollback;

evaluate 'Case 4: UPDATE with ORDER BY and LIMIT and a condition on sqrt(d) updates the first two rows in j order';
--@queryplan
update t_func set p = 'x' where i in (3, 2, 7) and sqrt(d) < 7 using index i_func_sqrt(+) order by j limit 2;
select id, p from t_func where p = 'x' order by id;
rollback;
autocommit on;

evaluate 'Case 5: a condition on round(d) without a lock sorts and returns the first two rows in j order';
--@queryplan
select p from t_func where i in (3, 2, 7) and round(d) < 50 using index i_func_round(+) order by j limit 2;
--@queryplan
select p from t_func where i in (3, 2, 7) and round(d) < 50 using index none order by j limit 2;

evaluate 'Case 6: a BETWEEN on round(d) without a lock sorts and returns the first two rows in j order';
--@queryplan
select p from t_func where i in (3, 2, 7) and round(d) between 3 and 60 using index i_func_round(+) order by j limit 2;
--@queryplan
select p from t_func where i in (3, 2, 7) and round(d) between 3 and 60 using index none order by j limit 2;

evaluate 'Case 7: FOR UPDATE that selects only the key columns sorts';
--@queryplan
select i, j, sqrt(d) from t_func where i in (3, 2, 7) and sqrt(d) < 7 using index i_func_sqrt(+) order by j limit 2 for update;

evaluate 'Case 8: FOR UPDATE with a host variable in the condition and in LIMIT sorts';
prepare q_func from 'select p from t_func where i in (3, 2, 7) and sqrt(d) < ? using index i_func_sqrt(+) order by j limit ? for update';
--@queryplan
execute q_func using 7, 2;
deallocate prepare q_func;

evaluate 'Case 9: a condition on sqrt(d) without a lock keeps multiple range optimization';
--@queryplan
select p from t_func where i in (3, 2, 7) and sqrt(d) < 7 using index i_func_sqrt(+) order by j limit 2;

evaluate 'Case 10: FOR UPDATE with a condition on a plain column keeps multiple range optimization';
--@queryplan
select p from t_func where i in (3, 2, 7) and c < 100 using index i_func_col(+) order by j limit 2 for update;

drop table t_func;
