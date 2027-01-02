/**
 *  This test case verifies CBRD-27618: a trigger condition or action that a
 *  session has compiled is compiled again when a class it refers to changes.
 *  That an action fails to compile after a rename or an owner change, whether
 *  or not it fired before, is checked by rename2-3 and change_owner2-3 in
 *  sql/_33_elderberry/cbrd_23844/cbrd_24195.
 *  The sessions of the repro of the issue, which one session cannot hold, are
 *  checked by the shell TC shell/_06_issues/_26_2h/cbrd_27618 of
 *  cubrid-testcases-private-ex.
 *
 *  When the condition or the action fails to compile, the statement that fired
 *  the trigger ends with the error, and the changes of that statement and of
 *  the triggers it fired are rolled back.
 *
 *  Coverage:
 *    Case 1: after trig1 has fired, it writes to a new dst1 created after dst1
 *            is renamed to old1
 *    Case 2: after the action of trig2a has fired trig2b, the insert into src2
 *            fails once dst2 is renamed to old2, since the action of trig2b no
 *            longer compiles
 *    Case 3: when cond3 is renamed to old3 before trig3 first fires, the
 *            condition of trig3 fails to compile
 *    Case 4: when cond4 is renamed to old4 after trig4 has evaluated its
 *            condition, the condition fails to compile
 *    Case 5: the inserts that failed in Cases 2 to 4 left no row, in src2 and
 *            in mid2 that trig2a wrote to, in src3 and in src4
 *    Case 6: after trig5 has fired, it writes to a new dst5 created after the
 *            owner of dst5 is changed
 */

drop table if exists src1, dst1, old1, src2, mid2, dst2, old2, src3, cond3, dst3, old3, src4, cond4, dst4, old4, src5, dst5;

evaluate 'Case 1: after trig1 has fired, it writes to the new dst1; result = 2';
create table src1 (c1 int);
create table dst1 (c1 int);
create trigger trig1 after insert on src1 execute insert into dst1 values (obj.c1);
insert into src1 values (1);
rename table dst1 to old1;
create table dst1 (c1 int);
insert into src1 values (2);
select c1 from dst1;

evaluate 'Case 2: the insert into src2 fails with an error once dst2 is renamed';
create table src2 (c1 int);
create table mid2 (c1 int);
create table dst2 (c1 int);
create trigger trig2a after insert on src2 execute insert into mid2 values (obj.c1);
create trigger trig2b after insert on mid2 execute insert into dst2 values (obj.c1);
insert into src2 values (1);
rename table dst2 to old2;
insert into src2 values (2);

evaluate 'Case 3: the condition of trig3 fails to compile with an error when cond3 is renamed before it fires';
create table src3 (c1 int);
create table cond3 (c1 int);
create table dst3 (c1 int);
create trigger trig3 after insert on src3 if (select count(*) from cond3) > 0 execute insert into dst3 values (obj.c1);
rename table cond3 to old3;
insert into src3 values (1);

evaluate 'Case 4: the condition of trig4 fails to compile with an error when cond4 is renamed after it was evaluated';
create table src4 (c1 int);
create table cond4 (c1 int);
create table dst4 (c1 int);
create trigger trig4 after insert on src4 if (select count(*) from cond4) > 0 execute insert into dst4 values (obj.c1);
insert into src4 values (1);
rename table cond4 to old4;
insert into src4 values (2);

evaluate 'Case 5: the failed inserts left no row; result = src2 1, mid2 1, old2 1, src3 none, src4 1';
select c1 from src2 order by 1;
select c1 from mid2 order by 1;
select c1 from old2 order by 1;
select c1 from src3 order by 1;
select c1 from src4 order by 1;

create user u_27618;

evaluate 'Case 6: after trig5 has fired, it writes to the new dst5 created after the owner change; result = 2, then 1';
create table src5 (c1 int);
create table dst5 (c1 int);
create trigger trig5 after insert on src5 execute insert into dst5 values (obj.c1);
insert into src5 values (1);
alter table dst5 owner to u_27618;
create table dst5 (c1 int);
insert into src5 values (2);
select c1 from dst5 order by 1;
select c1 from u_27618.dst5 order by 1;

drop table src1, dst1, old1, src2, mid2, old2, src3, dst3, old3, src4, dst4, old4, src5, dst5, u_27618.dst5;
drop user u_27618;
