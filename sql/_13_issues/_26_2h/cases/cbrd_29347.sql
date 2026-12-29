/**
 *  This test case verifies CBRD-29347: MERGE into a view with LIMIT or ROWNUM read rows outside the view when its INSERT
 *  clause had no WHERE clause, or when it had no INSERT clause
 *
 *  The view was merged into the statement as if it were the only table read, so its LIMIT or ROWNUM counted the rows
 *  joined with the source instead of the rows of the view. Now such a view is read as a derived table, whatever clauses
 *  the MERGE has: with an INSERT clause the statement is refused with "Vclass ... is not updatable" (-494), and with an
 *  UPDATE clause only it changes the rows of the view only. An assignment to a computed column of such a view is
 *  refused with -494, whether it could be inverted or not, and DELETE WHERE sees the values after the update, as in a
 *  view that is merged.
 *
 *  The base table holds ids 1, 4, 3 in this order, and the views show id 1 only unless a case says otherwise. Each case
 *  prints the rows of the base table after the statement and then restores them.
 *
 *  Coverage:
 *    Case 1:  INSERT clause only, without and with a WHERE clause, LIMIT view: both refused with -494
 *    Case 2:  INSERT clause only, without and with a WHERE clause, ROWNUM view: both refused with -494
 *    Case 3:  UPDATE and INSERT clauses without WHERE, LIMIT view and ROWNUM view: refused with -494
 *    Case 4:  INSERT clause without WHERE, view over the LIMIT view: refused with -494
 *    Case 5:  UPDATE clause only, the source has no row for the view: nothing is updated
 *    Case 6:  UPDATE clause only, the source has a row for the view: only id 1 is updated
 *    Case 7:  UPDATE ... DELETE WHERE, the source has no row for the view: nothing is deleted
 *    Case 8:  UPDATE clause only, LIMIT 1, 1 view (id 4) and a view over the LIMIT view
 *    Case 9:  the same statements prepared with a host variable
 *    Case 10: WITH CHECK OPTION views with LIMIT and ROWNUM: an UPDATE clause that breaks the condition is refused
 *    Case 11: a view without LIMIT or ROWNUM as the target, and a LIMIT view as the source, still run
 *    Case 12: UPDATE clause only, columns computed in the view (n + 1; a view over it; ORDER BY a column the view does
 *             not show): refused with -494
 *    Case 13: DELETE WHERE on a renamed column of the view sees the value after the update; assignment to a computed
 *             column with DELETE WHERE: refused with -494
 *    Case 14: DELETE WHERE reads another column of the view over the assigned attribute, and view columns whose names
 *             are swapped; assignment to the computed column n * 2: refused with -494
 *    Case 15: assignment to a column that cannot be inverted (id + n, ROWNUM): refused with -494
 *    Case 16: prepared with host variables: a computed column is refused with -494 at prepare, a renamed column with
 *             DELETE WHERE on another column over the same attribute runs
 *    Case 17: multi-column assignment from a subquery: DELETE WHERE on an assigned column is refused with the same
 *             error as for a table, not compared with the old value; DELETE WHERE on a source column runs
 */

drop view if exists v_29347_w, v_29347_e, v_29347_ve, v_29347_h, v_29347_a, v_29347_s;
drop view if exists v_29347_vl, v_29347_l, v_29347_r, v_29347_m, v_29347_cl, v_29347_cr, v_29347_p;
drop table if exists t_29347, s_29347, s2_29347;
create table t_29347 (id int, n int) dont_reuse_oid;
create table s_29347 (id int, n int) dont_reuse_oid;
create table s2_29347 (id int, n int) dont_reuse_oid;
insert into t_29347 values (1, 10), (4, 5), (3, 30);
insert into s_29347 values (1, 100), (2, 200), (3, 300), (4, 400), (9, 900);
insert into s2_29347 values (2, 200), (3, 300), (4, 400), (9, 900);
create view v_29347_l as select id, n from t_29347 limit 1;
create view v_29347_r as select id, n from t_29347 where rownum <= 1;
create view v_29347_m as select id, n from t_29347 limit 1, 1;
create view v_29347_vl as select id, n from v_29347_l;
create view v_29347_p as select id, n from t_29347 where id <= 1;
select id from v_29347_l;
select id from v_29347_r;
select id from v_29347_m;

autocommit off;

evaluate 'Case 1: INSERT clause only, without and with WHERE, LIMIT view; error -494 twice, rows unchanged';
merge into v_29347_l d using s_29347 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29347_l d using s_29347 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n) where s.n > 0;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 2: INSERT clause only, without and with WHERE, ROWNUM view; error -494 twice, rows unchanged';
merge into v_29347_r d using s_29347 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29347_r d using s_29347 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n) where s.n > 0;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 3: UPDATE and INSERT clauses without WHERE, LIMIT view and ROWNUM view; error -494 twice, rows unchanged';
merge into v_29347_l d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
merge into v_29347_r d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 4: INSERT clause without WHERE, view over the LIMIT view; error -494, rows unchanged';
merge into v_29347_vl d using s_29347 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 5: UPDATE clause only, no source row for the view, LIMIT view and ROWNUM view; rows unchanged';
merge into v_29347_l d using s2_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n;
select id, n from t_29347 order by id, n;
merge into v_29347_r d using s2_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n where s.n > 0;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 6: UPDATE clause only, a source row for the view, LIMIT view (n 100) and ROWNUM view (n 101); only id 1 updated';
merge into v_29347_l d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n;
select id, n from t_29347 order by id, n;
merge into v_29347_r d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n + 1;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 7: UPDATE ... DELETE WHERE, no source row for the view, LIMIT view and ROWNUM view; rows unchanged';
merge into v_29347_l d using s2_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n delete where d.n > 0;
merge into v_29347_r d using s2_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n delete where d.n > 0;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 8: UPDATE clause only, LIMIT 1, 1 view; only id 4 updated. View over the LIMIT view; nothing more updated';
merge into v_29347_m d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n;
select id, n from t_29347 order by id, n;
merge into v_29347_vl d using s2_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n + 1;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 9: prepared with a host variable; UPDATE clause only updates nothing, INSERT clause gives error -494';
prepare st from 'merge into v_29347_l d using s2_29347 s on (d.id = s.id) when matched then update set d.n = ?';
execute st using 77;
execute st using 78;
select id, n from t_29347 order by id, n;
deallocate prepare st;
prepare st from 'merge into v_29347_l d using s_29347 s on (d.id = s.id) when not matched then insert values (s.id, ?)';
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 10: WITH CHECK OPTION, LIMIT view and ROWNUM view with n < 500; n = 900 refused twice, rows unchanged; n = 400 through the LIMIT view updates id 1';
create view v_29347_cl as select id, n from t_29347 where n < 500 order by id limit 1 with check option;
create view v_29347_cr as select id, n from t_29347 where rownum <= 1 and n < 500 with check option;
commit;
merge into v_29347_cl d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = 900;
merge into v_29347_cr d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = 900;
select id, n from t_29347 order by id, n;
merge into v_29347_cl d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = 400;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 11: target view with id <= 1, UPDATE and INSERT clauses; id 1 updated, 2, 3, 4, 9 inserted. LIMIT view as the source; only id 1 updated';
merge into v_29347_p d using s_29347 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select id, n from t_29347 order by id, n;
rollback;
merge into t_29347 d using v_29347_l s on (d.id = s.id)
  when matched then update set d.n = s.n * 2
  when not matched then insert values (s.id, s.n);
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 12: computed column n + 1, 3 * (n + 1) in a view over it, n + 1 ordered by a hidden column; error -494 three times, rows unchanged';
create view v_29347_e as select id, n + 1 as amount from t_29347 limit 1;
create view v_29347_ve (id, w) as select id, amount * 3 from v_29347_e limit 1;
create view v_29347_h as select n + 1 as amount from t_29347 order by id limit 1;
create view v_29347_a as select id, n as a, n as b, n * 2 as dbl, id + n as x, rownum as r from t_29347 limit 1;
create view v_29347_s as select id as n, n as id from t_29347 limit 1;
commit;
merge into v_29347_e d using s_29347 s on (d.id = s.id)
  when matched then update set d.amount = 100;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_ve d using s_29347 s on (d.id = s.id)
  when matched then update set d.w = 300;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_h d using s_29347 s on (s.id = 1)
  when matched then update set d.amount = 50;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 13: DELETE WHERE on the assigned column; new value of a renamed column: id 1 deleted, its old value: id 1 kept with n = 0, computed column: error -494, rows unchanged';
merge into v_29347_a d using s_29347 s on (d.id = s.id)
  when matched then update set d.a = 0 delete where d.a = 0;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_a d using s_29347 s on (d.id = s.id)
  when matched then update set d.a = 0 delete where d.a = 10;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_e d using s_29347 s on (d.id = s.id)
  when matched then update set d.amount = d.amount + s.n delete where d.amount = 111;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 14: DELETE WHERE on other columns over the assigned one; b over n: id 1 deleted, 2 * n = 8: error -494 and rows unchanged, swapped names: id 1 kept with n = 11';
merge into v_29347_a d using s_29347 s on (d.id = s.id)
  when matched then update set d.a = 0 delete where d.b = 0;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_a d using s_29347 s on (d.id = s.id)
  when matched then update set d.dbl = 8 delete where d.x = 5;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_s d using s_29347 s on (d.n = s.id)
  when matched then update set d.id = d.id + 1 delete where d.id = 12;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 15: assignment to id + n and to ROWNUM; refused twice, rows unchanged';
merge into v_29347_a d using s_29347 s on (d.id = s.id)
  when matched then update set d.x = 5;
merge into v_29347_a d using s_29347 s on (d.id = s.id)
  when matched then update set d.r = 5;
select id, n from t_29347 order by id, n;
rollback;

evaluate 'Case 16: prepared with host variables; computed column: error -494 at prepare. a = 8 with DELETE WHERE b = 9: n = 8, with b = 8: id 1 deleted';
prepare st from 'merge into v_29347_e d using s_29347 s on (d.id = s.id) when matched then update set d.amount = ? delete where d.amount = ?';
prepare st from 'merge into v_29347_a d using s_29347 s on (d.id = s.id) when matched then update set d.a = ? delete where d.b = ?';
execute st using 8, 9;
select id, n from t_29347 order by id, n;
rollback;
execute st using 8, 8;
select id, n from t_29347 order by id, n;
rollback;
deallocate prepare st;

evaluate 'Case 17: (k, m) = (subquery) with DELETE WHERE m = 100, refused for the LIMIT view and the table alike, rows unchanged. With DELETE WHERE s.n = 0: id 1 becomes (11, 100)';
create view v_29347_w as select id as k, n as m from t_29347 limit 1;
commit;
merge into v_29347_w d using s_29347 s on (d.k = s.id)
  when matched then update set (d.k, d.m) = (select s.id + 10, s.n from db_root) delete where d.m = 100;
merge into t_29347 d using s_29347 s on (d.id = s.id)
  when matched then update set (d.id, d.n) = (select s.id + 10, s.n from db_root) delete where d.n = 100;
select id, n from t_29347 order by id, n;
rollback;
merge into v_29347_w d using s_29347 s on (d.k = s.id)
  when matched then update set (d.k, d.m) = (select s.id + 10, s.n from db_root) delete where s.n = 0;
select id, n from t_29347 order by id, n;
rollback;

autocommit on;

drop view v_29347_w, v_29347_e, v_29347_ve, v_29347_h, v_29347_a, v_29347_s;
drop view v_29347_vl, v_29347_l, v_29347_r, v_29347_m, v_29347_cl, v_29347_cr, v_29347_p;
drop table t_29347, s_29347, s2_29347;
