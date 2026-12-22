/**
 *  This test case verifies CBRD-29199: IN subquery whose select item calls NEXT_VALUE returns fewer
 *  rows once it is unnested into a SEMI JOIN
 *
 *  An unnested IN or NOT IN subquery moves its select item, its WHERE and the left side of the IN
 *  into the ON of a SEMI JOIN or an ANTI JOIN. The nested loop join evaluates the ON again for each
 *  pair of rows, so NEXT_VALUE or a session variable assignment gave another value for each outer row,
 *  and the query lost or added rows and used more serial values. The fix does not unnest such
 *  a subquery. Each case prints the rows that come back and then the next value of the serial, or
 *  the session variable, which shows how many times the expression was evaluated.
 *
 *  Coverage:
 *    Case 1:  NEXT_VALUE in the select item of an IN subquery is evaluated once for each subquery row
 *    Case 2:  NEXT_VALUE in the select item of an = ANY subquery is evaluated once for each subquery row
 *    Case 3:  NEXT_VALUE in the select item of an IN subquery that joins two tables is evaluated once for each joined row
 *    Case 4:  a session variable assignment in the select item of an IN subquery is evaluated once for each subquery row
 *    Case 5:  NEXT_VALUE in the WHERE of an IN subquery is evaluated once for each subquery row
 *    Case 6:  NEXT_VALUE in the WHERE of a NOT IN subquery is evaluated once for each subquery row
 *    Case 7:  NEXT_VALUE on the left side of IN is evaluated once for each outer row
 */

drop table if exists t1, t2, t3;
drop serial if exists s1;

create table t1 (c1 int not null, c2 int);
create table t2 (c1 int not null);
create table t3 (c1 int not null);
insert into t1 values (1, 10), (1, 20), (2, 30), (3, 40);
insert into t2 values (1), (2);
insert into t3 values (1), (2);
create serial s1 start with 1 nocache;


evaluate 'Case 1: NEXT_VALUE in the select item of an IN subquery is evaluated once for each subquery row; result = 10, 20, 30 and next value 3';
select t1.c2 from t1 where t1.c1 in (select s1.next_value + t2.c1 - t2.c1 from t2) order by t1.c2;
select s1.next_value as nv from db_root;


evaluate 'Case 2: NEXT_VALUE in the select item of an = ANY subquery is evaluated once for each subquery row; result = 10, 20, 30 and next value 3';
alter serial s1 start with 1;
select t1.c2 from t1 where t1.c1 = any (select s1.next_value + t2.c1 - t2.c1 from t2) order by t1.c2;
select s1.next_value as nv from db_root;


evaluate 'Case 3: NEXT_VALUE in the select item of an IN subquery that joins two tables is evaluated once for each joined row; result = 10, 20, 30 and next value 3';
alter serial s1 start with 1;
select t1.c2 from t1 where t1.c1 in (select s1.next_value + t2.c1 - t2.c1 from t2, t3 where t2.c1 = t3.c1) order by t1.c2;
select s1.next_value as nv from db_root;


evaluate 'Case 4: a session variable assignment in the select item of an IN subquery is evaluated once for each subquery row; result = 10, 20, 30 and variable 2';
set @v1 = 0;
select t1.c2 from t1 where t1.c1 in (select (@v1 := @v1 + 1) + t2.c1 - t2.c1 from t2) order by t1.c2;
select @v1 as v1 from db_root;


evaluate 'Case 5: NEXT_VALUE in the WHERE of an IN subquery is evaluated once for each subquery row; result = 10, 20, 30 and next value 3';
alter serial s1 start with 1;
select t1.c2 from t1 where t1.c1 in (select t2.c1 from t2 where s1.next_value + t2.c1 - t2.c1 <= 2) order by t1.c2;
select s1.next_value as nv from db_root;


evaluate 'Case 6: NEXT_VALUE in the WHERE of a NOT IN subquery is evaluated once for each subquery row; result = 40 and next value 3';
alter serial s1 start with 1;
select t1.c2 from t1 where t1.c1 not in (select t2.c1 from t2 where s1.next_value + t2.c1 - t2.c1 <= 2);
select s1.next_value as nv from db_root;


evaluate 'Case 7: NEXT_VALUE on the left side of IN is evaluated once for each outer row; result = 1, 2 and next value 3';
alter serial s1 start with 1;
select t2.c1 from t2 where s1.next_value + t2.c1 - t2.c1 in (select t3.c1 from t3) order by t2.c1;
select s1.next_value as nv from db_root;


drop variable @v1;
drop serial s1;
drop table t1, t2, t3;
