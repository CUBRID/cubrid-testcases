/**
 * This test case verifies CBRD-28051: reject at DDL time a user table whose fixed-length part alone exceeds one page
 * Scenario: CREATE, ALTER ... ADD/MODIFY/CHANGE, CREATE ... UNDER, CREATE ... LIKE and CREATE ... AS SELECT whose
 *           fixed-length columns make every record larger than the maximum record size (16236 bytes, 16K page).
 * Description: A fixed-length column takes its full size even when NULL and cannot move to out-of-row storage (OOS),
 *              so such a table could store no row. The DDL fails with ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE (-1433)
 *              and the schema does not change. The smallest record is
 *              32 (MVCC header) + bound bits + variable offset table + sum of the fixed column sizes.
 *
 * Coverage:
 *   Case 1:  a table whose smallest record is exactly the maximum record size is created and stores rows
 *   Case 2:  a table whose smallest record is one byte over the limit is rejected and is not created
 *   Case 3:  with a variable column the offset table counts, a table at the limit is created and stores a row
 *            with every variable value NULL, while a row with a non-NULL variable value can still be too large
 *   Case 4:  a table with a variable column one byte over the limit is rejected and is not created
 *   Case 5:  ADD COLUMN over the limit on a table with a row is rejected, and the schema and the row stay as they
 *            were and the row stays updatable
 *   Case 6:  ADD COLUMN that keeps the table under the limit is accepted
 *   Case 7:  MODIFY and CHANGE over the limit on an empty table are rejected, and the schema does not change
 *   Case 8:  MODIFY to the limit is accepted and the table stores a row
 *   Case 9:  CREATE ... UNDER whose subclass would be over the limit is rejected
 *   Case 10: ADD COLUMN on a superclass that pushes only its subclass over the limit is rejected for both
 *   Case 11: CREATE ... LIKE copies a schema at the limit and the copy stores a row
 *   Case 12: CREATE ... AS SELECT over the limit is rejected
 *   Case 13: CREATE INDEX and DROP COLUMN, which do not raise the smallest record, are accepted at the limit
 *   Case 14: a view with a column over the limit is created, because a view stores no row
 */

drop table if exists t_ok, t_ok_var, t_over, t_over_var, t_photo, t_m, t_p1, t_c1, t_p2, t_c2, t_like, t_ctas;
drop view if exists v_big;

evaluate 'Case 1: a table at the limit of 16236 bytes is created and stores rows; result = 2 rows';
-- 32 + 4 + 4 (int) + 16196 (bit(129568)) = 16236 bytes, the maximum record size
create table t_ok (id int, b bit(129568));
insert into t_ok values (1, B'1');
insert into t_ok (id) values (2);
select id, bit_length (b) from t_ok order by id;

evaluate 'Case 2: a table one byte over the limit is rejected; result = -1433 and no table';
-- 32 + 4 + 4 (int) + 16197 (bit(129576)) = 16237 bytes
create table t_over (id int, b bit(129576));
select count (*) from db_class where class_name = 't_over';

evaluate 'Case 3: with a variable column a table at the limit is created and stores a row with a NULL variable value; result = 1 row, -1397 for a non-NULL value';
-- with a variable column the 4-byte offset table counts: 32 + 4 + 4 + 4 + 16192 = 16236
create table t_ok_var (id int, b bit(129536), v varchar(10));
-- the smallest record has every variable value NULL; a non-NULL value can still exceed the limit
insert into t_ok_var (id) values (1);
insert into t_ok_var (id, v) values (2, 'a');
select id, v from t_ok_var;

evaluate 'Case 4: a table with a variable column one byte over the limit is rejected; result = -1433 and no table';
-- 32 + 4 + 4 + 4 + 16193 (bit(129544)) = 16237 bytes
create table t_over_var (id int, b bit(129544), v varchar(10));
select count (*) from db_class where class_name = 't_over_var';

evaluate 'Case 5: ADD COLUMN over the limit on a table with a row is rejected and the schema and the row stay unchanged and updatable; result = -1433';
create table t_photo (id int, view_count int, image bit(120000));
insert into t_photo values (1, 0, B'1');
alter table t_photo add column thumbnail bit(16000);
show create table t_photo;
update t_photo set view_count = view_count + 1 where id = 1;
select id, view_count from t_photo;

evaluate 'Case 6: ADD COLUMN that keeps the table under the limit is accepted; result = view_count 2';
alter table t_photo add column thumbnail bit(9000);
update t_photo set view_count = view_count + 1 where id = 1;
select id, view_count, thumbnail from t_photo;

evaluate 'Case 7: MODIFY and CHANGE over the limit on an empty table are rejected and the schema does not change; result = -1433 twice';
create table t_m (id int, b bit(8));
alter table t_m modify b bit(136000);
alter table t_m change b b2 bit(136000);
show create table t_m;

evaluate 'Case 8: MODIFY to the limit is accepted and the table stores a row; result = 1 row';
alter table t_m modify b bit(129568);
insert into t_m values (1, B'1');
select id from t_m;

evaluate 'Case 9: CREATE UNDER whose subclass would be over the limit is rejected; result = -1433 and no table';
-- t_c1: 32 + 4 + 10000 + 7500 = 17536 bytes
create table t_p1 (a bit(80000));
create table t_c1 under t_p1 (c bit(60000));
select count (*) from db_class where class_name = 't_c1';

evaluate 'Case 10: ADD COLUMN on a superclass that pushes only its subclass over the limit is rejected for both; result = -1433';
create table t_p2 (a bit(80000));
create table t_c2 under t_p2 (c bit(40000));
alter table t_p2 add column d bit(16000);
show create table t_p2;
show create table t_c2;

evaluate 'Case 11: CREATE LIKE copies a schema at the limit and the copy stores a row; result = 1 row';
create table t_like like t_ok;
insert into t_like values (1, B'1');
select id from t_like;

evaluate 'Case 12: CREATE AS SELECT over the limit is rejected; result = -1433 and no table';
create table t_ctas as select 1 as id, cast (B'1' as bit(136000)) as b;
select count (*) from db_class where class_name = 't_ctas';

evaluate 'Case 13: CREATE INDEX and DROP COLUMN do not raise the smallest record and are accepted at the limit';
create index i_ok_id on t_ok (id);
alter table t_ok drop column b;
show create table t_ok;

evaluate 'Case 14: a view with a column over the limit is created because a view stores no row; result = 1 view';
create view v_big (b bit(136000)) as select cast (null as bit(136000));
select count (*) from db_class where class_name = 'v_big';

drop view v_big;
drop table t_ok, t_ok_var, t_photo, t_m, t_p1, t_c2, t_p2, t_like;
drop table if exists t_over, t_over_var, t_c1, t_ctas;
