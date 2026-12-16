/**
 *  This test case verifies CBRD-28785: INSERT, REPLACE, and MERGE with an INSERT clause into a view whose query has
 *  the NO_MERGE or QUERY_CACHE hint turned the target view into a derived table and failed
 *
 *  A derived table cannot be the target of an insert, and an insert does not read rows from its target, so the view
 *  query of the target is merged into the statement whatever its hints. Each case prints the rows of the base table
 *  after the statement. The statements that read the view (UPDATE, DELETE, and the source of INSERT ... SELECT) still
 *  read it as a derived table: Cases 9 and 10 print their plans, which show it.
 *
 *  Coverage:
 *    Case 1:   INSERT VALUES into a NO_MERGE view
 *    Case 2:   INSERT ... SELECT into a NO_MERGE view
 *    Case 3:   INSERT ... ON DUPLICATE KEY UPDATE into a NO_MERGE view
 *    Case 4:   REPLACE into a NO_MERGE view
 *    Case 5:   INSERT VALUES into a QUERY_CACHE view
 *    Case 6:   MERGE with UPDATE and INSERT clauses into a NO_MERGE view
 *    Case 7:   MERGE with an INSERT clause only into a QUERY_CACHE view
 *    Case 8:   MERGE with an UPDATE clause only into a NO_MERGE view
 *    Case 9:   UPDATE and DELETE of a NO_MERGE view
 *    Case 10:  INSERT ... SELECT from a NO_MERGE view into a NO_MERGE view
 *    Case 11:  the same statements into a view without a hint give the same rows
 *    Case 12:  MERGE with an INSERT clause into a view that cannot be merged for its query, a LIMIT view without a hint
 *              and an ORDERBY_NUM () range view with NO_MERGE, is still refused: merged, the statement would read
 *              and update the rows outside the LIMIT or the range
 */

drop view if exists v_28785_m, v_28785_nm, v_28785_qc, v_28785_l, v_28785_o;
drop table if exists t_28785, s_28785;
create table t_28785 (id int primary key, n int) dont_reuse_oid;
create table s_28785 (id int, n int);
insert into s_28785 values (7, 70), (8, 80);
create view v_28785_m as select id, n from t_28785;
create view v_28785_nm as select /*+ NO_MERGE */ id, n from t_28785;
create view v_28785_qc as select /*+ QUERY_CACHE */ id, n from t_28785;

evaluate 'Case 1: INSERT VALUES into a NO_MERGE view; result = (1, 10), (2, 20)';
insert into v_28785_nm values (1, 10), (2, 20);
select id, n from t_28785 order by id;

evaluate 'Case 2: INSERT ... SELECT into a NO_MERGE view; result = (7, 70), (8, 80) added';
insert into v_28785_nm (id, n) select id, n from s_28785;
select id, n from t_28785 order by id;

evaluate 'Case 3: INSERT ... ON DUPLICATE KEY UPDATE into a NO_MERGE view; result = id 1 gets 12, (3, 30) added';
insert into v_28785_nm values (1, 11) on duplicate key update n = 12;
insert into v_28785_nm values (3, 30) on duplicate key update n = 31;
select id, n from t_28785 order by id;

evaluate 'Case 4: REPLACE into a NO_MERGE view; result = id 2 gets 21, (4, 40) added';
replace into v_28785_nm values (2, 21);
replace into v_28785_nm values (4, 40);
select id, n from t_28785 order by id;

evaluate 'Case 5: INSERT VALUES into a QUERY_CACHE view; result = (5, 50) added';
insert into v_28785_qc values (5, 50);
select id, n from t_28785 order by id;

evaluate 'Case 6: MERGE with UPDATE and INSERT clauses into a NO_MERGE view; result = ids 7 and 8 get n + 1, (9, 90) added';
insert into s_28785 values (9, 90);
merge into v_28785_nm d using s_28785 s on (d.id = s.id)
  when matched then update set d.n = s.n + 1
  when not matched then insert values (s.id, s.n);
select id, n from t_28785 order by id;

evaluate 'Case 7: MERGE with an INSERT clause only into a QUERY_CACHE view; result = (10, 100) added';
insert into s_28785 values (10, 100);
merge into v_28785_qc d using s_28785 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select id, n from t_28785 order by id;

evaluate 'Case 8: MERGE with an UPDATE clause only into a NO_MERGE view; result = ids 7 to 10 get the source n + 2';
merge into v_28785_nm d using s_28785 s on (d.id = s.id)
  when matched then update set d.n = s.n + 2;
select id, n from t_28785 order by id;

evaluate 'Case 9: UPDATE and DELETE of a NO_MERGE view; result = the view read as a derived table, id 1 gets 13, id 2 deleted';
--@queryplan
update v_28785_nm set n = 13 where id = 1;
--@queryplan
delete from v_28785_nm where id = 2;
select id, n from t_28785 order by id;

evaluate 'Case 10: INSERT ... SELECT from a NO_MERGE view into a NO_MERGE view; result = the source view read as a derived table, the target merged, ids 101 and 103 to 105 added';
--@queryplan
insert into v_28785_nm (id, n) select id + 100, n from v_28785_nm where id < 6;
select id, n from t_28785 order by id;

evaluate 'Case 11: the same statements into a view without a hint; result = the rows of Case 10';
delete from t_28785;
insert into v_28785_m values (1, 10), (2, 20);
insert into v_28785_m (id, n) select id, n from s_28785 where id < 9;
insert into v_28785_m values (1, 11) on duplicate key update n = 12;
insert into v_28785_m values (3, 30) on duplicate key update n = 31;
replace into v_28785_m values (2, 21);
replace into v_28785_m values (4, 40);
insert into v_28785_m values (5, 50);
merge into v_28785_m d using (select id, n from s_28785 where id < 10) s on (d.id = s.id)
  when matched then update set d.n = s.n + 1
  when not matched then insert values (s.id, s.n);
merge into v_28785_m d using s_28785 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_28785_m d using s_28785 s on (d.id = s.id)
  when matched then update set d.n = s.n + 2;
update v_28785_m set n = 13 where id = 1;
delete from v_28785_m where id = 2;
insert into v_28785_m (id, n) select id + 100, n from v_28785_m where id < 6;
select id, n from t_28785 order by id;

evaluate 'Case 12: MERGE with an INSERT clause into a LIMIT view and an ORDERBY_NUM () range view with NO_MERGE; result = both refused, the rows of Case 11 unchanged';
create view v_28785_l as select id, n from t_28785 limit 2;
create view v_28785_o as select /*+ NO_MERGE */ id, n from t_28785 order by id for orderby_num () between 2 and 3;
merge into v_28785_l d using s_28785 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n) where s.n > 0;
merge into v_28785_o d using s_28785 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select id, n from t_28785 order by id;

drop view v_28785_l, v_28785_o;
drop view v_28785_m, v_28785_nm, v_28785_qc;
drop table t_28785, s_28785;
