/**
 *  This test case verifies CBRD-29025: MERGE with an INSERT clause into a view that cannot be merged for its query
 *  (LIMIT, ORDERBY_NUM () range) was refused with no error message (-2)
 *
 *  The INSERT clause needs a class to insert into, and such a view is read as a derived table, which has none. The
 *  statement is still refused (merged, it would read and update the rows outside the LIMIT or the range), but now
 *  with "Vclass ... is not updatable" (-494). The answer compares the error code, not the message text; each case
 *  prints the rows of the base table after the statement, which show that the refused statement changed nothing.
 *
 *  Coverage:
 *    Case 1:  MERGE with UPDATE and INSERT clauses into a LIMIT view is refused with -494
 *    Case 2:  MERGE with an INSERT clause only into a LIMIT view is refused with -494
 *    Case 3:  MERGE with UPDATE and INSERT clauses into an ORDERBY_NUM () range view is refused with -494
 *    Case 4:  MERGE with UPDATE ... DELETE WHERE and INSERT clauses into an ORDERBY_NUM () range view is refused
 *             with -494
 *    Case 5:  MERGE with an INSERT clause into a view over a LIMIT view or over an ORDERBY_NUM () range view is refused
 *             with -494, leaving the base table unchanged
 *    Case 6:  MERGE with an UPDATE clause only into the same views still runs, on the rows of the view only
 *    Case 7:  a LIMIT view as the source (USING) of MERGE with an INSERT clause still runs
 *    Case 8:  MERGE with UPDATE and INSERT clauses into a view that can be merged still runs
 *    Case 9:  the same statements prepared with a host variable give the same results
 *    Case 10: MERGE with UPDATE and INSERT clauses into a UNION ALL view, a view of two queries (ALTER VIEW ... ADD QUERY)
 *             and a view over the UNION ALL view is refused with -494 (the target is a derived table before
 *             mq_translate_merge ()); with an UPDATE clause only it still runs
 */

drop view if exists v_29025_vu, v_29025_q, v_29025_u, v_29025_vl, v_29025_vo, v_29025_l, v_29025_o, v_29025_m;
drop table if exists t_29025, s_29025, u1_29025, u2_29025;
create table t_29025 (id int primary key, n int) dont_reuse_oid;
create table s_29025 (id int, n int) dont_reuse_oid;
insert into t_29025 values (1, 10), (2, 20), (3, 30), (4, 40);
insert into s_29025 values (1, 100), (2, 200), (3, 300), (4, 400), (5, 500);
create view v_29025_l as select id, n from t_29025 order by id limit 2;
create view v_29025_o as select id, n from t_29025 order by id for orderby_num () between 2 and 3;
create view v_29025_vl as select id, n from v_29025_l;
create view v_29025_vo as select id, n from v_29025_o where id > 0;
create view v_29025_m as select id, n from t_29025;

evaluate 'Case 1: MERGE with UPDATE and INSERT clauses into a LIMIT view; error -494, rows unchanged';
merge into v_29025_l d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n) where s.n > 0;
select id, n from t_29025 order by id;

evaluate 'Case 2: MERGE with an INSERT clause only into a LIMIT view; error -494, rows unchanged';
merge into v_29025_l d using s_29025 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select id, n from t_29025 order by id;

evaluate 'Case 3: MERGE with UPDATE and INSERT clauses into an ORDERBY_NUM () range view; error -494, rows unchanged';
merge into v_29025_o d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select id, n from t_29025 order by id;

evaluate 'Case 4: MERGE with UPDATE ... DELETE WHERE and INSERT clauses into an ORDERBY_NUM () range view; error -494, rows unchanged';
merge into v_29025_o d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n delete where d.n > 250
  when not matched then insert values (s.id, s.n);
select id, n from t_29025 order by id;

evaluate 'Case 5: MERGE with an INSERT clause into a view over a LIMIT view and over a range view; error -494, rows unchanged';
merge into v_29025_vl d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
merge into v_29025_vo d using s_29025 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select id, n from t_29025 order by id;

evaluate 'Case 6: MERGE with an UPDATE clause only into the LIMIT view (rows 1, 2) and the range view (rows 2, 3)';
merge into v_29025_l d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n;
select id, n from t_29025 order by id;
merge into v_29025_o d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n + 1;
select id, n from t_29025 order by id;
update t_29025 set n = id * 10;

evaluate 'Case 7: a LIMIT view as the source of MERGE with an INSERT clause; rows 1, 2 updated, nothing inserted';
merge into t_29025 d using v_29025_l s on (d.id = s.id)
  when matched then update set d.n = s.n * 2
  when not matched then insert values (s.id, s.n);
select id, n from t_29025 order by id;
update t_29025 set n = id * 10;

evaluate 'Case 8: MERGE with UPDATE and INSERT clauses into a view that can be merged; rows 1-4 updated, 5 inserted';
merge into v_29025_m d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select id, n from t_29025 order by id;
delete from t_29025 where id = 5;
update t_29025 set n = id * 10;

evaluate 'Case 9: the same statements prepared with a host variable; error -494 for Cases 1 and 3, rows unchanged';
prepare st from 'merge into v_29025_l d using s_29025 s on (d.id = s.id) when matched then update set d.n = ? when not matched then insert values (s.id, s.n)';
prepare st from 'merge into v_29025_o d using s_29025 s on (d.id = s.id) when matched then update set d.n = s.n when not matched then insert values (s.id, ?)';
select id, n from t_29025 order by id;

evaluate 'Case 10: MERGE with UPDATE and INSERT clauses into a UNION ALL view, a view of two queries and a view over the UNION ALL view; error -494, rows unchanged; with an UPDATE clause only, ids 1 and 2 updated';
create table u1_29025 (id int primary key, n int) dont_reuse_oid;
create table u2_29025 (id int primary key, n int) dont_reuse_oid;
insert into u1_29025 values (1, 10);
insert into u2_29025 values (2, 20);
create view v_29025_u as select id, n from u1_29025 union all select id, n from u2_29025;
create view v_29025_vu as select id, n from v_29025_u where id > 0;
create view v_29025_q as select id, n from u1_29025;
alter view v_29025_q add query select id, n from u2_29025;
merge into v_29025_u d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
merge into v_29025_vu d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
merge into v_29025_q d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select id, n from u1_29025 union all select id, n from u2_29025 order by 1;
merge into v_29025_u d using s_29025 s on (d.id = s.id)
  when matched then update set d.n = s.n;
select id, n from u1_29025 union all select id, n from u2_29025 order by 1;

drop view v_29025_vu, v_29025_q, v_29025_u, v_29025_vl, v_29025_vo, v_29025_l, v_29025_o, v_29025_m;
drop table t_29025, s_29025, u1_29025, u2_29025;
