/**
 *  This test case verifies CBRD-28978: INSERT ... SELECT ... ON DUPLICATE KEY UPDATE into a view crashed the client
 *  (csql, CAS) when the ON DUPLICATE KEY UPDATE assignments failed the check made after the view was translated
 *
 *  Two view columns that read the same base column pass the check made on the view (they are two columns there),
 *  but once the view is translated both assignments target the same base column. The check then fails and returns
 *  no statement, which mq_translate_insert () read at once. Now the statement is refused with "There are multiple
 *  assignments to ..." (-494) and changes nothing. The VALUES form never reached that code and is refused as before
 *  (-227). The answer compares the error code, not the message text.
 *
 *  The same change rewrote how mq_invert_subqueries () drops a view column that cannot be inverted, which every
 *  UPDATE and INSERT through an updatable view uses; Cases 5-7 check that those still run. Case 8 covers CASE and
 *  DECODE with no ELSE or default under collation checking, whose loop now stops on a missing argument.
 *
 *  Coverage:
 *    Case 1:  INSERT ... SELECT ... ON DUPLICATE KEY UPDATE of two view columns over one base column is refused
 *             with -494, rows unchanged (crashed before the fix)
 *    Case 2:  the same with VALUES is refused with -227, rows unchanged (as before the fix)
 *    Case 3:  the same INSERT ... SELECT assigning only one of the two columns still runs
 *    Case 4:  INSERT ... SELECT ... ON DUPLICATE KEY UPDATE into an ordinary view still runs
 *    Case 5:  UPDATE and INSERT through a view with a column that cannot be inverted (a * b) still run
 *    Case 6:  UPDATE through a UNION ALL view still runs on both tables
 *    Case 7:  UPDATE through the view of Case 1 setting one of the two columns still runs
 *    Case 8:  CASE with no ELSE and DECODE with no default over mixed collations
 *    Case 9:  Case 1 with host variables is refused at PREPARE with -494 (EXECUTE and DEALLOCATE then get -995),
 *             rows unchanged from Case 7 (crashed before the fix)
 */

drop view if exists v_28978_dup, v_28978_m, v_28978_inv, v_28978_u;
drop table if exists t_28978, t2_28978, s_28978, c_28978;
create table t_28978 (id int primary key, a int, b int) dont_reuse_oid;
create table t2_28978 (id int primary key, a int, b int) dont_reuse_oid;
create table s_28978 (id int, a int) dont_reuse_oid;
insert into t_28978 values (1, 10, 20), (2, 30, 40);
insert into t2_28978 values (1, 1, 1);
insert into s_28978 values (1, 99), (3, 98);
create view v_28978_dup (id, x, y) as select id, a, a from t_28978;
create view v_28978_m (id, x, z) as select id, a, b from t_28978;
create view v_28978_inv (id, p, b) as select id, a * b, b from t_28978;
create view v_28978_u (id, a) as select id, a from t_28978 union all select id, a from t2_28978;

evaluate 'Case 1: INSERT ... SELECT ... ODKU of two view columns over one base column; refused, rows unchanged';
insert into v_28978_dup (id, x) select id, a from s_28978 on duplicate key update x = 1, y = 2;
select id, a, b from t_28978 order by id;

evaluate 'Case 2: the same with VALUES; refused, rows unchanged';
insert into v_28978_dup (id, x) values (1, 5) on duplicate key update x = 1, y = 2;
select id, a, b from t_28978 order by id;

evaluate 'Case 3: INSERT ... SELECT ... ODKU of one of the two columns; id 1 updated, id 3 inserted';
insert into v_28978_dup (id, x) select id, a from s_28978 on duplicate key update y = 7;
select id, a, b from t_28978 order by id;

evaluate 'Case 4: INSERT ... SELECT ... ODKU into an ordinary view; id 1 and 3 updated';
insert into v_28978_m (id, x) select id, a from s_28978 on duplicate key update z = x + 1;
select id, a, b from t_28978 order by id;

evaluate 'Case 5: UPDATE and INSERT through a view with a column that cannot be inverted';
update v_28978_inv set b = 21 where id = 1;
insert into v_28978_inv (id, b) values (9, 90);
select id, p, b from v_28978_inv order by id;

evaluate 'Case 6: UPDATE through a UNION ALL view; rows of both tables updated';
update v_28978_u set a = a + 100;
select id, a from v_28978_u order by id, a;

evaluate 'Case 7: UPDATE through the view of Case 1 setting one of the two columns';
update v_28978_dup set y = 8 where id = 2;
select id, x, y from v_28978_dup order by id;

evaluate 'Case 8: CASE with no ELSE and DECODE with no default over mixed collations';
create table c_28978 (id int, s1 varchar(10) collate utf8_bin, s2 varchar(10) collate utf8_en_ci);
insert into c_28978 values (1, 'a', 'B'), (2, 'c', 'D'), (3, 'e', 'F');
select id, case when id = 1 then s1 when id = 2 then s2 end as r from c_28978 order by id;
select id, case id when 1 then s1 when 2 then 'x' collate utf8_en_ci end as r from c_28978 order by id;
select id, decode (id, 1, s1, 2, s2) as r from c_28978 order by id;
select id, decode (id, 1, s1, 2, 'y' collate utf8_en_ci) as r from c_28978 order by id;

evaluate 'Case 9: Case 1 with host variables; refused at PREPARE, rows unchanged';
prepare st from 'insert into v_28978_dup (id, x) select id, a from s_28978 where id > ? on duplicate key update x = ?, y = ?';
execute st using 0, 1, 2;
deallocate prepare st;
select id, a, b from t_28978 order by id;

drop view v_28978_dup, v_28978_m, v_28978_inv, v_28978_u;
drop table t_28978, t2_28978, s_28978, c_28978;
