/**
 *  This test case verifies CBRD-29457: an INSERT with a serial in ON DUPLICATE KEY UPDATE fails after the serial is created again
 *
 *  A plan lists the serials it uses, and leaves the plan cache when one of them is dropped or changed. A serial in
 *  the values of ON DUPLICATE KEY UPDATE was not in the list, so the cached plan went on with the dropped serial and
 *  failed with -776. After the fix the statement is compiled again. Each case runs one statement, creates the serial
 *  again from 500, and runs the same statement text again.
 *
 *  Coverage:
 *    Case 1:  NEXT_VALUE
 *    Case 2:  NEXT_VALUE inside an expression
 *    Case 3:  CURRENT_VALUE
 *    Case 4:  SERIAL_NEXT_VALUE with a count
 *    Case 5:  INSERT ... SELECT
 *    Case 6:  two serials, of which the second is created again
 *    Case 7:  the same serial in VALUES and in ON DUPLICATE KEY UPDATE, which worked before the fix too
 *    Case 8:  a serial next to a subquery
 *    Case 9:  ALTER SERIAL instead of DROP and CREATE, which worked before the fix too
 */

drop table if exists od;
drop serial if exists sr;
drop serial if exists sr2;

create table od (id int primary key, v int, w int);
insert into od values (1, 0, 0);

evaluate 'Case 1: NEXT_VALUE; result = 10 and then 500';
create serial sr start with 10;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value;
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value;
select v from od;
drop serial sr;

evaluate 'Case 2: NEXT_VALUE inside an expression; result = 11 and then 501';
create serial sr start with 10;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value + 1;
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value + 1;
select v from od;
drop serial sr;

evaluate 'Case 3: CURRENT_VALUE; result = 10 and then 500';
create serial sr start with 10;
insert into od values (1, 1, 1) on duplicate key update v = sr.current_value;
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od values (1, 1, 1) on duplicate key update v = sr.current_value;
select v from od;
drop serial sr;

evaluate 'Case 4: SERIAL_NEXT_VALUE with a count; result = 11 and then 501';
create serial sr start with 10;
insert into od values (1, 1, 1) on duplicate key update v = serial_next_value (sr, 2);
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od values (1, 1, 1) on duplicate key update v = serial_next_value (sr, 2);
select v from od;
drop serial sr;

evaluate 'Case 5: INSERT ... SELECT; result = 10 and then 500';
create serial sr start with 10;
insert into od select 1, 1, 1 from db_root on duplicate key update v = sr.next_value;
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od select 1, 1, 1 from db_root on duplicate key update v = sr.next_value;
select v from od;
drop serial sr;

evaluate 'Case 6: two serials, of which the second is created again; result = (10, 20) and then (11, 500)';
create serial sr start with 10;
create serial sr2 start with 20;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value, w = sr2.next_value;
select v, w from od;
drop serial sr2;
create serial sr2 start with 500;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value, w = sr2.next_value;
select v, w from od;
drop serial sr;
drop serial sr2;

evaluate 'Case 7: the same serial in VALUES and in ON DUPLICATE KEY UPDATE; result = 11 and then 501, for VALUES takes a number first';
create serial sr start with 10;
insert into od values (1, sr.next_value, 1) on duplicate key update v = sr.next_value;
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od values (1, sr.next_value, 1) on duplicate key update v = sr.next_value;
select v from od;
drop serial sr;

evaluate 'Case 8: a serial next to a subquery; result = 13 and then 503';
create serial sr start with 10;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value + (select 3 from db_root);
select v from od;
drop serial sr;
create serial sr start with 500;
insert into od values (1, 1, 1) on duplicate key update v = sr.next_value + (select 3 from db_root);
select v from od;
drop serial sr;

evaluate 'Case 9: ALTER SERIAL instead of DROP and CREATE; result = 10 and then 500';
create serial sr start with 10;
insert into od values (1, 1, 1) on duplicate key update w = sr.next_value;
select w from od;
alter serial sr start with 500 cache 10;
insert into od values (1, 1, 1) on duplicate key update w = sr.next_value;
select w from od;
drop serial sr;

drop table od;
