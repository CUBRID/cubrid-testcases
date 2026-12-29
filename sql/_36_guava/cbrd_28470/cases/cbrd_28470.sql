/**
 *  This test case verifies CBRD-28470: ALTER TABLE ... AUTO_INCREMENT = n and
 *  ALTER SERIAL ... START WITH n set the start_val of the serial to n, TRUNCATE
 *  restarts an auto increment serial at its start_val, and the start_val stays
 *  within the min_val and the max_val of the serial.
 *
 *  Before the fix neither ALTER statement changed the start_val, so the start_val of
 *  the auto increment serial kept the value of its CREATE TABLE. TRUNCATE restarted
 *  the serial at its min_val, and ALTER SERIAL and ALTER TABLE ... MODIFY accepted a
 *  MINVALUE, a MAXVALUE, or a column type that left the start_val out of range.
 *
 *  Coverage:
 *    Case 1:  ALTER TABLE ... AUTO_INCREMENT = 200 sets the start_val to 200
 *    Case 2:  a refused AUTO_INCREMENT value past the maximum leaves the start_val at 200
 *    Case 3:  ALTER SERIAL ... START WITH 300 on the auto increment serial sets the start_val
 *             to 300 and leaves the min_val at 200
 *    Case 4:  a rolled back AUTO_INCREMENT = 500 shows 500 in its transaction and 300 after it
 *    Case 5:  TRUNCATE restarts the auto increment serial at the start_val 300, not the
 *             min_val 200
 *    Case 6:  ALTER SERIAL ... MINVALUE above the start_val is refused and leaves the serial
 *             as it was
 *    Case 7:  ALTER SERIAL ... MAXVALUE below the start_val of a descending serial is refused
 *             and leaves the serial as it was
 *    Case 8:  ALTER SERIAL ... START WITH and MINVALUE together raise the start_val and the
 *             min_val
 *    Case 9:  narrowing an auto increment column below the start_val is refused and leaves
 *             the column and the serial as they were
 */

drop table if exists t_ai;

create table t_ai (id smallint auto_increment);

evaluate 'Case 1: ALTER TABLE ... AUTO_INCREMENT = 200 sets the start_val to 200';
alter table t_ai auto_increment = 200;
select name, start_val, current_val, min_val from _db_serial where class_name = 't_ai';

evaluate 'Case 2: a refused AUTO_INCREMENT value past the maximum leaves the start_val at 200; result = Error:-1055';
-- 40000 is past the maximum of SMALLINT, 32767
alter table t_ai auto_increment = 40000;
select name, start_val, current_val, min_val from _db_serial where class_name = 't_ai';

evaluate 'Case 3: ALTER SERIAL ... START WITH 300 on the auto increment serial sets the start_val to 300 and leaves the min_val at 200';
alter serial t_ai_ai_id start with 300;
select name, start_val, current_val, min_val from _db_serial where class_name = 't_ai';

evaluate 'Case 4: a rolled back AUTO_INCREMENT = 500 shows 500 in its transaction and 300 after it';
autocommit off;
alter table t_ai auto_increment = 500;
select name, start_val, current_val, min_val from _db_serial where class_name = 't_ai';
rollback;
select name, start_val, current_val, min_val from _db_serial where class_name = 't_ai';
autocommit on;

evaluate 'Case 5: TRUNCATE restarts the auto increment serial at the start_val 300, not the min_val 200';
insert into t_ai values (null);
truncate table t_ai;
insert into t_ai values (null);
select id from t_ai;

drop table t_ai;

evaluate 'Case 6: ALTER SERIAL ... MINVALUE above the start_val is refused and leaves the serial as it was; result = Error:-495';
drop serial if exists s_asc;
create serial s_asc start with 20 increment by 10;
-- two values move the current_val past the MINVALUE 25, so only the start_val 20 refuses it
select s_asc.next_value;
select s_asc.next_value;
alter serial s_asc minvalue 25;
select name, start_val, current_val, min_val from _db_serial where name = 's_asc';

evaluate 'Case 7: ALTER SERIAL ... MAXVALUE below the start_val of a descending serial is refused and leaves the serial as it was; result = Error:-495';
drop serial if exists s_desc;
create serial s_desc start with 100 increment by -10 maxvalue 1000;
-- two values move the current_val below the MAXVALUE 95, so only the start_val 100 refuses it
select s_desc.next_value;
select s_desc.next_value;
alter serial s_desc maxvalue 95;
select name, start_val, current_val, max_val from _db_serial where name = 's_desc';
drop serial s_desc;

evaluate 'Case 8: ALTER SERIAL ... START WITH and MINVALUE together raise the start_val and the min_val';
-- s_asc is the serial of Case 6: the MINVALUE 25 is above its start_val 20 and below the new
-- START WITH 40, so the statement passes only when the new start_val is checked
alter serial s_asc start with 40 minvalue 25;
select name, start_val, current_val, min_val from _db_serial where name = 's_asc';
drop serial s_asc;

evaluate 'Case 9: narrowing an auto increment column below the start_val is refused and leaves the column and the serial as they were; result = Error:-931';
drop table if exists t_narrow;
create table t_narrow (id bigint auto_increment(40000, 1));
alter serial t_narrow_ai_id minvalue 1 maxvalue 40001 cycle;
-- the third value wraps the serial below the SMALLINT maximum without putting a row in the
-- table, so only the start_val 40000 stops the narrowing, not the current_val or a row
select t_narrow_ai_id.next_value;
select t_narrow_ai_id.next_value;
select t_narrow_ai_id.next_value;
alter table t_narrow modify id smallint;
select name, start_val, current_val, max_val from _db_serial where class_name = 't_narrow';
select attr_name, data_type from db_attribute where class_name = 't_narrow';
drop table t_narrow;
