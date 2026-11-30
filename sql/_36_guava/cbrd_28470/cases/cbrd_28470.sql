/**
 *  This test case verifies CBRD-28470: ALTER TABLE ... AUTO_INCREMENT = n and
 *  ALTER SERIAL ... START WITH n set the start_val of the serial to n.
 *
 *  Before the fix neither statement changed the start_val, so the start_val of the
 *  auto increment serial kept the value of its CREATE TABLE.
 *
 *  Coverage:
 *    Case 1:  ALTER TABLE ... AUTO_INCREMENT = 200 sets the start_val to 200
 *    Case 2:  a refused AUTO_INCREMENT value past the maximum leaves the start_val at 200
 *    Case 3:  ALTER SERIAL ... START WITH 300 on the auto increment serial sets the start_val
 *             to 300 and leaves the min_val at 200
 *    Case 4:  a rolled back AUTO_INCREMENT = 500 shows 500 in its transaction and 300 after it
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

drop table t_ai;
