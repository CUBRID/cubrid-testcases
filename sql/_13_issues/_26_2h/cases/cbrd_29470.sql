/**
 *  This test case verifies CBRD-29470: UPDATE of a computed column of a LIMIT view failed with "System error (spec not
 *  found for name)" when the statement had a join or a WHERE clause, or when the view had ORDER BY too
 *
 *  Such a view is not merged into the statement but read as a derived table, and the assignment to its computed column
 *  reached the XASL generation as it was. Now an assignment to a computed column of a view read as a derived table is
 *  refused with -494 ("Column ... cannot be updated: it is an expression of a view that is not merged into the
 *  statement"), whether the expression could be inverted or not. A column the view shows as it is (renamed) is still
 *  updated. A LIMIT or ROWNUM view without ORDER BY that is alone in an UPDATE without WHERE is merged, and its computed
 *  column is inverted as before (Case 1, Case 21); with ORDER BY it is refused even alone (Case 4). A view without LIMIT
 *  or ROWNUM is merged into a join as before (Case 22).
 *
 *  The base table t_29470 holds (1, 10, 5), (2, 20, 6), (3, 30, 7) and the views show id 1 only unless a case says
 *  otherwise. The views without ORDER BY read id < 2, so that the row LIMIT or ROWNUM takes does not depend on the scan
 *  order. Each case prints the rows of the updated table after the statement and then restores them.
 *
 *  Coverage (computed columns are refused with -494 and the rows stay, unless a case says otherwise):
 *    Case 1:  LIMIT view with ROWNUM and subquery columns alone in an UPDATE without WHERE: merged, so its computed
 *             column is inverted and id 1 gets n = 99 as in Case 21
 *    Case 2:  LIMIT view joined with a table; the first statement prints its message, which tells the refusal from the
 *             System error of a build without the fix (the error code is -494 in both)
 *    Case 3:  LIMIT view with a WHERE clause that is true, and one that is false for the row of the view
 *    Case 4:  ORDER BY and LIMIT view, also ordered by a column the view does not show
 *    Case 5:  ROWNUM view joined with a table
 *    Case 6:  views over the ORDER BY and LIMIT view, with an expression at each level
 *    Case 7:  the assigned value and the WHERE clause read the assigned column; UPDATE with ORDER BY and LIMIT
 *    Case 8:  several columns assigned by a subquery, and two views updated in one statement
 *    Case 9:  LIMIT view of a join: a computed column of either table, and of both
 *    Case 10: views without LIMIT on either side of an outer join (CBRD-20079): read as derived tables, refused
 *    Case 11: LIMIT view on the inner side of an outer join
 *    Case 12: view of a partitioned table: a computed column is refused, a renamed one moves the row to another
 *             partition
 *    Case 13: columns that cannot be inverted (id + m, ROWNUM, a subquery)
 *    Case 14: two view columns over one table column assigned in one statement
 *    Case 15: WITH CHECK OPTION: a computed column is refused; a renamed column is checked with the new value
 *    Case 16: NULL assigned
 *    Case 17: prepared with host variables: a computed column is refused at prepare, so the two EXECUTE and the
 *             DEALLOCATE of that name fail with -995 (no prepared statement of the name), which is expected; a renamed
 *             column is updated with the values of two executions
 *    Case 18: LIMIT view joined with a table, a column that is only renamed: updated
 *    Case 19: LIMIT view of a join used twice in one statement: computed columns are refused; renamed columns get the
 *             values to the same rows when only the SET order is changed
 *    Case 20: LIMIT view joined with a UNION ALL view: computed columns are refused; a renamed column over a column of
 *             the UNION ALL view is updated in both tables
 *    Case 21: the LIMIT view alone in an UPDATE without WHERE is merged: its computed column is inverted, n = 99
 *    Case 22: a view without LIMIT joined with a table is merged: its computed column is inverted, ids 1 and 2 of
 *             s_29470 get n = 99
 */

drop view if exists v_29470_vv, v_29470_v, v_29470_l, v_29470_o, v_29470_h, v_29470_r, v_29470_m, v_29470_j, v_29470_c;
drop view if exists v_29470_g, v_29470_a, v_29470_b, v_29470_p, v_29470_k, v_29470_uj, v_29470_uj2, v_29470_u, v_29470_u2;
drop table if exists t_29470, s_29470, p_29470, u1_29470, u2_29470;
create table t_29470 (id int, n int, m int) dont_reuse_oid;
create table s_29470 (id int, n int) dont_reuse_oid;
create table p_29470 (id int, n int) dont_reuse_oid
  partition by range (id) (partition p0 values less than (5), partition p1 values less than maxvalue);
insert into t_29470 values (1, 10, 5), (2, 20, 6), (3, 30, 7);
insert into s_29470 values (1, 100), (2, 200);
insert into p_29470 values (1, 10), (2, 20);
create table u1_29470 (id int, n int) dont_reuse_oid;
create table u2_29470 (id int, n int) dont_reuse_oid;
insert into u1_29470 values (1, 10);
insert into u2_29470 values (2, 20);

create view v_29470_l as
  select id, n + 1 as amount, n as rn, id + m as two, rownum as r, (select max(id) from s_29470) as sq from t_29470 where id < 2 limit 1;
create view v_29470_o as select id, n + 1 as amount, m, n as rn from t_29470 order by id limit 1;
create view v_29470_h as select n + 1 as amount from t_29470 order by id desc limit 1;
create view v_29470_r as select id, n + 1 as amount from t_29470 where id < 2 and rownum <= 1;
create view v_29470_v as select id, amount * 2 as dbl, m from v_29470_o;
create view v_29470_vv as select id, dbl - 3 as z from v_29470_v where id < 10;
create view v_29470_m as select id, n + 1 as amount, -m as neg from t_29470 order by id limit 2;
create view v_29470_j as
  select a.id, a.n + 1 as an, b.n * 2 as bn, a.n + b.n as ab from t_29470 a, s_29470 b where a.id = b.id order by a.id limit 1;
create view v_29470_k as
  select y.id, y.n + 1 as amount, y.n as rn from t_29470 x, t_29470 y where x.id = y.id order by y.id limit 2;
create view v_29470_c as select id, n + 1 as amount, n as rn from t_29470 where n < 500 order by id limit 1 with check option;
create view v_29470_g as select id, n + 1 as amount from t_29470 where id < 2 limit 1;
create view v_29470_a as select id, n * 2 as dbl from t_29470;
create view v_29470_b as select id, n + 1 as amount from s_29470;
create view v_29470_u as select id, n from u1_29470 union all select id, n from u2_29470;
create view v_29470_u2 as select id, n + 1 as n from u1_29470 union all select id, n from u2_29470;
create view v_29470_uj as
  select u.id, u.n + 1 as amount, u.n as un from s_29470 x, v_29470_u u where x.id = u.id order by u.id limit 5;
create view v_29470_uj2 as
  select u.id, u.n + 1 as amount from s_29470 x, v_29470_u2 u where x.id = u.id order by u.id limit 5;
create view v_29470_p as select id + 1 as next_id, n + 1 as amount, id as pid from p_29470 order by id limit 1;

autocommit off;

evaluate 'Case 1: LIMIT view with ROWNUM and subquery columns, no join and no WHERE; merged, id 1 gets n = 99';
update v_29470_l set amount = 100;
select * from t_29470 order by id;
rollback;

evaluate 'Case 2: LIMIT view joined with a table, a constant and a value of the joined row; error -494 twice, rows unchanged';
--+ server-message on
update v_29470_l d, s_29470 s set d.amount = 100 where d.id = s.id;
--+ server-message off
-- the JDBC run of CTP turns autocommit on while it handles the server-message command, so turn it off again
autocommit off;
select * from t_29470 order by id;
update v_29470_l d, s_29470 s set d.amount = s.n + 2 where d.id = s.id;
select * from t_29470 order by id;
rollback;

evaluate 'Case 3: LIMIT view with WHERE id = 1 and id = 2; error -494 twice, rows unchanged';
update v_29470_l set amount = 100 where id = 1;
select * from t_29470 order by id;
update v_29470_l set amount = 200 where id = 2;
select * from t_29470 order by id;
rollback;

evaluate 'Case 4: ORDER BY and LIMIT view, and one ordered by a hidden column; error -494 twice, rows unchanged';
update v_29470_o set amount = 100;
select * from t_29470 order by id;
rollback;
update v_29470_h set amount = 50;
select * from t_29470 order by id;
rollback;

evaluate 'Case 5: ROWNUM view joined with a table; error -494, rows unchanged';
update v_29470_r d, s_29470 s set d.amount = s.n where d.id = s.id;
select * from t_29470 order by id;
rollback;

evaluate 'Case 6: (n + 1) * 2, (n + 1) * 2 - 3, and a join with two columns; error -494 three times, rows unchanged';
update v_29470_v set dbl = 100;
select * from t_29470 order by id;
rollback;
update v_29470_vv set z = 197 where id = 1;
select * from t_29470 order by id;
rollback;
update v_29470_v d, s_29470 s set d.dbl = s.n, d.m = s.id + 70 where d.id = s.id;
select * from t_29470 order by id;
rollback;

evaluate 'Case 7: amount + 5 where amount = 11, and UPDATE with ORDER BY id DESC LIMIT 1; error -494 twice, rows unchanged';
update v_29470_o set amount = amount + 5 where amount = 11;
select * from t_29470 order by id;
rollback;
update v_29470_m set amount = amount + 5, neg = neg - 1 order by id desc limit 1;
select * from t_29470 order by id;
rollback;

evaluate 'Case 8: two columns from a subquery, and two views in one statement; error -494 twice, rows unchanged';
update v_29470_m d set (amount, neg) = (select s.n, -9 from s_29470 s where s.id = d.id);
select * from t_29470 order by id;
rollback;
update v_29470_o a, v_29470_m b set a.amount = 100, b.neg = -50 where a.id + 1 = b.id;
select * from t_29470 order by id;
rollback;

evaluate 'Case 9: LIMIT view of a join; a.n + 1, b.n * 2, a.n + b.n: error -494 three times, rows of both tables unchanged';
update v_29470_j set an = 100 where id = 1;
select * from t_29470 order by id;
rollback;
update v_29470_j set bn = 14 where id = 1;
select * from s_29470 order by id;
rollback;
update v_29470_j set ab = 1 where id = 1;
select * from t_29470 order by id;
select * from s_29470 order by id;
rollback;

evaluate 'Case 10: outer join of two views; error -494, rows of both tables unchanged';
update v_29470_a a right outer join v_29470_b b on a.id = b.id and a.id = 1 set a.dbl = 150, b.amount = 50;
select * from t_29470 order by id;
select * from s_29470 order by id;
rollback;

evaluate 'Case 11: LIMIT view on the inner side of an outer join; error -494, rows unchanged';
update s_29470 s left outer join v_29470_l v on s.id = v.id set v.amount = 100;
select * from t_29470 order by id;
rollback;

evaluate 'Case 12: partitioned table; computed amount and next_id: error -494 twice. Renamed pid = 9: id 1 becomes 9 and moves to partition p1';
update v_29470_p set amount = 100 where next_id = 2;
select * from p_29470 order by id;
update v_29470_p set next_id = 10 where next_id = 2;
select * from p_29470 order by id;
update v_29470_p set pid = 9 where next_id = 2;
select * from p_29470 order by id;
select * from p_29470 partition (p1);
rollback;

evaluate 'Case 13: id + m, ROWNUM and a subquery; error -494 three times, rows unchanged';
update v_29470_l set two = 1 where id = 1;
update v_29470_l set r = 1 where id = 1;
update v_29470_l set sq = 1 where id = 1;
select * from t_29470 order by id;
rollback;

evaluate 'Case 14: rn and amount both read n; error -494, rows unchanged';
update v_29470_l set rn = 1, amount = 5 where id = 1;
select * from t_29470 order by id;
rollback;

evaluate 'Case 15: WITH CHECK OPTION n < 500; amount: error -494 twice. Renamed rn = 500: check option error and rows unchanged, rn = 499 through a join: id 1 gets n = 499';
update v_29470_c set amount = 501;
select * from t_29470 order by id;
update v_29470_c d, s_29470 s set d.amount = 500 where d.id = s.id;
select * from t_29470 order by id;
update v_29470_c set rn = 500;
select * from t_29470 order by id;
update v_29470_c d, s_29470 s set d.rn = 499 where d.id = s.id;
select * from t_29470 order by id;
rollback;

evaluate 'Case 16: NULL assigned; error -494, rows unchanged';
update v_29470_l set amount = null where id = 1;
select * from t_29470 order by id;
rollback;

evaluate 'Case 17: prepared with host variables; computed column: error -494 at prepare, then -995 expected for the two EXECUTE and the DEALLOCATE of the name not prepared. Renamed column: id 1 gets n = 101, then n = 201';
prepare st from 'update v_29470_o d, s_29470 s set d.amount = ? + s.id where d.id = s.id and d.amount > ?';
execute st using 100, 0;
select * from t_29470 order by id;
execute st using 200, 50;
select * from t_29470 order by id;
deallocate prepare st;
rollback;
prepare st from 'update v_29470_o d, s_29470 s set d.rn = ? + s.id where d.id = s.id and d.rn > ?';
execute st using 100, 0;
select * from t_29470 order by id;
execute st using 200, 50;
select * from t_29470 order by id;
deallocate prepare st;
rollback;

evaluate 'Case 18: LIMIT view joined with a table, renamed column; id 1 gets n = 100';
update v_29470_l d, s_29470 s set d.rn = s.n where d.id = s.id;
select * from t_29470 order by id;
rollback;

evaluate 'Case 19: LIMIT 2 view of a join used twice; computed columns: error -494 twice. Renamed columns, then the same with the SET order changed; ids 1 and 2 get n = 100 and 200 both times';
update v_29470_k a, v_29470_k b set a.amount = 101, b.amount = 201 where a.id = 1 and b.id = 2;
select * from t_29470 order by id;
rollback;
update v_29470_k a, v_29470_k b set b.amount = 201, a.amount = 101 where a.id = 1 and b.id = 2;
select * from t_29470 order by id;
rollback;
update v_29470_k a, v_29470_k b set a.rn = 100, b.rn = 200 where a.id = 1 and b.id = 2;
select * from t_29470 order by id;
rollback;
update v_29470_k a, v_29470_k b set b.rn = 200, a.rn = 100 where a.id = 1 and b.id = 2;
select * from t_29470 order by id;
rollback;

evaluate 'Case 20: LIMIT view joined with a UNION ALL view; computed columns: error -494 three times, rows unchanged. Renamed un: id 1 of u1 gets n = 99, id 2 of u2 gets n = 40';
update v_29470_uj set amount = 100 where id = 1;
update v_29470_uj set amount = amount * 2 where id = 2;
select * from u1_29470 union all select * from u2_29470 order by 1;
rollback;
update v_29470_uj2 set amount = 100 where id = 1;
select * from u1_29470 union all select * from u2_29470 order by 1;
rollback;
update v_29470_uj set un = 99 where id = 1;
update v_29470_uj set un = un * 2 where id = 2;
select * from u1_29470 union all select * from u2_29470 order by 1;
rollback;

evaluate 'Case 21: the LIMIT view alone without WHERE is merged; id 1 gets n = 99';
update v_29470_g set amount = 100;
select * from t_29470 order by id;
rollback;

evaluate 'Case 22: a view without LIMIT joined with a table is merged; ids 1 and 2 of s_29470 get n = 99';
update v_29470_b d, t_29470 t set d.amount = 100 where d.id = t.id;
select * from s_29470 order by id;
rollback;

autocommit on;

drop view v_29470_uj, v_29470_uj2, v_29470_u, v_29470_u2;
drop view v_29470_vv, v_29470_v, v_29470_l, v_29470_o, v_29470_h, v_29470_r, v_29470_m, v_29470_j, v_29470_c;
drop view v_29470_a, v_29470_b, v_29470_p, v_29470_k, v_29470_g;
drop table t_29470, s_29470, p_29470, u1_29470, u2_29470;
