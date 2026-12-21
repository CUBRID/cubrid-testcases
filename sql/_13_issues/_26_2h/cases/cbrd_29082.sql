/**
 *  This test case verifies CBRD-29082: MERGE with an INSERT clause only into a UNION ALL view (or a view of more than
 *  one query) matched the rows of the first query only and inserted the rows not matched into its class
 *
 *  Such a view has no single class to insert into, and INSERT into it is refused ("Multiple insert targets not
 *  allowed."). MERGE with an INSERT clause only took the view as its first query: the ON condition did not see the
 *  rows of the other queries, so a row already in the view through them was inserted again into the first class.
 *  Now the statement is refused with "Vclass ... is not updatable" (-494). The answer compares the error code, not the
 *  message text, and every semantic error of the parser is -494. So each case prints the rows of the base tables
 *  after the statement, which show that the refused statement changed nothing.
 *
 *  The tables are created with DONT_REUSE_OID because a view over a REUSE_OID table is not updatable: without it every
 *  MERGE and INSERT below is refused for that reason ("... marked as REUSE_OID", -494 too), before and after the fix,
 *  and the TC no longer tells them apart. Keep the keyword.
 *
 *  The cases do not restore the rows that a statement inserted, except Cases 6 and 7, so on a build where one case
 *  differs the later cases differ as well; only the first difference tells where the regression is.
 *
 *  Coverage:
 *    Case 1: MERGE with an INSERT clause only into a UNION ALL view is refused with -494, rows unchanged
 *            (before the fix: ids 2 and 3 were inserted into the first table, id 2 twice in the view)
 *    Case 2: the same with a WHERE on the INSERT clause
 *    Case 3: MERGE with an INSERT clause only into a view of two queries (ALTER VIEW ... ADD QUERY) is refused
 *            with -494
 *    Case 4: MERGE with an INSERT clause only into a view over the UNION ALL view and into a view over the view
 *            of two queries is refused with -494
 *    Case 5: INSERT into the same views is refused as before
 *    Case 6: MERGE with an UPDATE clause only into the UNION ALL view and the view of two queries still runs
 *    Case 7: MERGE with an INSERT clause only into a view of one query still runs
 *    Case 8: the Case 1 statement prepared with a host variable is refused with -494 (at prepare)
 *    Case 9: MERGE with an INSERT clause only into a UNION, an INTERSECT and a DIFFERENCE view is refused with -494
 *            (before the fix: -494 too, but "INSERT is not authorized on ..." for INTERSECT and DIFFERENCE)
 *    Case 10: MERGE with an UPDATE and an INSERT clause into the UNION ALL view is refused with -494 (CBRD-29025)
 *    Case 11: MERGE with an INSERT clause only into views of one query that the fix also sends through the fetch of
 *             the view for update: a join view, an aggregate view, a view with CHECK OPTION, a view with LIMIT and a
 *             view on a partitioned table. The join, aggregate and LIMIT views are refused, the CHECK OPTION view
 *             only for a row out of the view, and the view on the partitioned table inserts the rows not matched,
 *             as a view of one query does; the rows show what was inserted
 *             (before the fix: the same; this case only guards that the views of one query behave as before.
 *             The LIMIT view gave -758 only before CBRD-29025, which made it -494)
 */

drop view if exists v_29082_j, v_29082_g, v_29082_c, v_29082_l, v_29082_p;
drop table if exists p_29082;
drop view if exists v_29082_d, v_29082_i, v_29082_ud, v_29082_vq, v_29082_vu, v_29082_q, v_29082_u, v_29082_1;
drop table if exists u1_29082, u2_29082, s_29082;
-- a view over a REUSE_OID table is not updatable, so the tables keep dont_reuse_oid; without it every case below is
-- refused for that reason
create table u1_29082 (id int primary key, n int) dont_reuse_oid;
create table u2_29082 (id int primary key, n int) dont_reuse_oid;
create table s_29082 (id int, n int) dont_reuse_oid;
insert into u1_29082 values (1, 10);
insert into u2_29082 values (2, 20);
insert into s_29082 values (1, 100), (2, 200), (3, 300);
create view v_29082_u as select id, n from u1_29082 union all select id, n from u2_29082;
create view v_29082_q as select id, n from u1_29082;
alter view v_29082_q add query select id, n from u2_29082;
create view v_29082_vu as select id, n from v_29082_u where id > 0;
create view v_29082_vq as select id, n from v_29082_q;
create view v_29082_1 as select id, n from u1_29082 where id < 100;
create view v_29082_ud as select id, n from u1_29082 union select id, n from u2_29082;
create view v_29082_i as select id, n from u1_29082 intersect select id, n from u2_29082;
create view v_29082_d as select id, n from u1_29082 difference select id, n from u2_29082;

evaluate 'Case 1: MERGE with an INSERT clause only into a UNION ALL view; error -494, rows unchanged';
merge into v_29082_u d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;
select id, n from v_29082_u order by id, n;

evaluate 'Case 2: the same with a WHERE on the INSERT clause; error -494, rows unchanged';
merge into v_29082_u d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n) where s.id > 2;
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 3: MERGE with an INSERT clause only into a view of two queries; error -494, rows unchanged';
merge into v_29082_q d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 4: MERGE with an INSERT clause only into a view over the UNION ALL view and over the view of two queries; error -494 twice, rows unchanged';
merge into v_29082_vu d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_vq d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 5: INSERT into the same views; refused as before, rows unchanged';
insert into v_29082_u values (4, 400);
insert into v_29082_q values (4, 400);
insert into v_29082_vu values (4, 400);
insert into v_29082_vq values (4, 400);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 6: MERGE with an UPDATE clause only into the UNION ALL view and the view of two queries; ids 1 and 2 updated in their own tables';
merge into v_29082_u d using s_29082 s on (d.id = s.id)
  when matched then update set d.n = s.n;
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;
merge into v_29082_q d using s_29082 s on (d.id = s.id)
  when matched then update set d.n = s.n + 1;
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;
update u1_29082 set n = 10;
update u2_29082 set n = 20;

evaluate 'Case 7: MERGE with an INSERT clause only into a view of one query; ids 2 and 3 inserted into u1_29082';
merge into v_29082_1 d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;
delete from u1_29082 where id > 1;

evaluate 'Case 8: the Case 1 statement prepared with a host variable; error -494, rows unchanged';
prepare st from 'merge into v_29082_u d using s_29082 s on (d.id = s.id) when not matched then insert values (s.id, ?)';
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 9: MERGE with an INSERT clause only into a UNION, an INTERSECT and a DIFFERENCE view; error -494 three times, rows unchanged';
merge into v_29082_ud d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_i d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_d d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 10: MERGE with an UPDATE and an INSERT clause into the UNION ALL view; error -494, rows unchanged';
merge into v_29082_u d using s_29082 s on (d.id = s.id)
  when matched then update set d.n = s.n
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'u2' t, id, n from u2_29082 order by 1, 2;

evaluate 'Case 11: MERGE with an INSERT clause only into a join, an aggregate, a CHECK OPTION, a LIMIT and a partitioned table view; the first four refused except the CHECK OPTION view for id 2 only, the partitioned table view inserts ids 2 and 3';
create table p_29082 (id int primary key, n int) dont_reuse_oid partition by range (id) (partition p0 values less than (3), partition p1 values less than maxvalue);
insert into p_29082 values (1, 10);
create view v_29082_j as select a.id, a.n from u1_29082 a, u2_29082 b where a.id < b.id;
create view v_29082_g as select id, sum (n) n from u1_29082 group by id;
create view v_29082_c as select id, n from u1_29082 where id < 3 with check option;
create view v_29082_l as select id, n from u1_29082 order by id limit 10;
create view v_29082_p as select id, n from p_29082;
merge into v_29082_j d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_g d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_c d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_l d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
merge into v_29082_p d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n);
select 'u1' t, id, n from u1_29082 union all select 'p' t, id, n from p_29082 order by 1, 2;
merge into v_29082_c d using s_29082 s on (d.id = s.id)
  when not matched then insert values (s.id, s.n) where s.id < 3;
select 'u1' t, id, n from u1_29082 order by 2;
drop view v_29082_j, v_29082_g, v_29082_c, v_29082_l, v_29082_p;
drop table p_29082;

drop view v_29082_d, v_29082_i, v_29082_ud, v_29082_vq, v_29082_vu, v_29082_q, v_29082_u, v_29082_1;
drop table u1_29082, u2_29082, s_29082;
