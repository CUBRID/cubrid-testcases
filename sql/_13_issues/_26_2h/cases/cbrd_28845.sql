/**
 *  This test case verifies CBRD-28845: A NATURAL JOIN right after a SEMI / ANTI JOIN matches
 *  the columns of the inner table instead of the join result
 *
 *  The result of a SEMI or ANTI JOIN holds only the columns of its outer table, so a NATURAL
 *  JOIN right after it must join the outer table. It joined the inner table instead. When the
 *  inner table had a column of the same name, the join condition referenced the inner table
 *  and the query failed with -494. When it had none, the join had no condition and returned
 *  every row of the NATURAL JOIN table. The fix skips the inner tables of SEMI and ANTI JOINs
 *  when it pairs the tables of a NATURAL JOIN, for the join condition, for the columns of
 *  SELECT * and for a common column named without its table.
 *
 *  Every case runs a SEMI JOIN and an ANTI JOIN.
 *
 *  Coverage:
 *    Case 1:  the inner table has a column of the same name - the NATURAL JOIN joins the outer table
 *    Case 2:  the inner table has no column of the same name - SELECT * lists the common column once
 *    Case 3:  two SEMI / ANTI JOINs in a row - a common column named without its table is the merged column
 *    Case 4:  a NATURAL RIGHT or LEFT JOIN - the common column has the value of the table that keeps all its rows
 */

drop table if exists t1, t2, t3, t4, t5;

create table t1 (c1 int, c2 int);
create table t2 (c1 int, c3 int);
create table t3 (c1 int, c4 int);
create table t4 (c5 int);
create table t5 (c6 int);

insert into t1 values (1, 10), (2, 20), (3, 30);
insert into t2 values (1, 100);
insert into t3 values (1, 1000), (2, 2000);
insert into t4 values (1);
insert into t5 values (20);


evaluate 'Case 1: the inner table has a column of the same name - the NATURAL JOIN joins the outer table';
select t1.c1, t3.c4 from t1 semi join t2 on t1.c1 = t2.c1 natural join t3;
select t1.c1, t3.c4 from t1 anti join t2 on t1.c1 = t2.c1 natural join t3;


evaluate 'Case 2: the inner table has no column of the same name - SELECT * lists the common column once';
select * from t1 semi join t4 on t1.c1 = t4.c5 natural join t3;
select * from t1 anti join t4 on t1.c1 = t4.c5 natural join t3;


evaluate 'Case 3: two SEMI / ANTI JOINs in a row - a common column named without its table is the merged column';
select c1, c4 from t1 anti join t5 on t1.c2 = t5.c6 semi join t4 on t1.c1 = t4.c5 natural join t3;


evaluate 'Case 4: a NATURAL RIGHT or LEFT JOIN - the common column has the value of the table that keeps all its rows';
select * from t1 semi join t4 on t1.c1 = t4.c5 natural right join t3 order by 1, 2, 3;
select c1, c2, c4 from t1 anti join t4 on t1.c1 = t4.c5 natural right join t3 order by 1, 2, 3;
select * from t1 anti join t4 on t1.c1 = t4.c5 natural left join t3 order by 1, 2, 3;


drop table t1, t2, t3, t4, t5;
