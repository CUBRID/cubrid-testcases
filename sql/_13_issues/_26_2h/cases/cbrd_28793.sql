/**
 *  This test case verifies CBRD-28793: INSERT ... SELECT ... ON DUPLICATE KEY UPDATE accepts a column
 *  of a SEMI / ANTI JOIN inner table and stores the value of an inner row that is not a match
 *
 *  The ON DUPLICATE KEY UPDATE of an INSERT ... SELECT can name the tables in the FROM of the SELECT,
 *  but the check that keeps the columns of a SEMI or ANTI JOIN inner table inside the ON condition of
 *  that join looked only at the clauses of the SELECT. An ANTI JOIN keeps an outer row only when no
 *  inner row matched, so c2 = t2.c2 stored the value of the t2 row that matched another t1 row.
 *  The fix checks the assignments too. It does not check the ON condition of the SELECT again: the
 *  SELECT passed that check before constant folding, which can reduce the ON condition to a constant.
 *
 *  Every case runs the INSERT with a SEMI JOIN and with an ANTI JOIN, and then prints t3.
 *
 *  Coverage:
 *    Case 1:  an inner column in the ON DUPLICATE KEY UPDATE is refused, and t3 does not change
 *    Case 2:  the ON condition of the SELECT is checked as in the SELECT alone - one that folds
 *             to a constant runs, one without an outer column is refused
 */

drop table if exists t1, t2, t3;

create table t1 (c1 int);
create table t2 (c1 int, c2 int);
create table t3 (c1 int primary key, c2 int);

insert into t1 values (1), (2);
insert into t2 values (1, 100);
insert into t3 values (1, 0), (2, 0);


evaluate 'Case 1: an inner column in the ON DUPLICATE KEY UPDATE is refused, and t3 does not change';
insert into t3 (c1) select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 on duplicate key update c2 = t2.c2;
insert into t3 (c1) select t1.c1 from t1 anti join t2 on t1.c1 = t2.c1 on duplicate key update c2 = t2.c2;
select c1, c2 from t3 order by c1;


evaluate 'Case 2: the ON condition of the SELECT is checked as in the SELECT alone - one that folds to a constant runs, one without an outer column is refused';
insert into t3 (c1) select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1 on duplicate key update c2 = t1.c1 + 10;
insert into t3 (c1) select t1.c1 from t1 anti join t2 on t1.c1 = t2.c1 or 1 = 1 on duplicate key update c2 = t1.c1 + 10;
insert into t3 (c1) select t1.c1 from t1 semi join t2 on 1 = 1 on duplicate key update c2 = t1.c1 + 10;
insert into t3 (c1) select t1.c1 from t1 anti join t2 on 1 = 1 on duplicate key update c2 = t1.c1 + 10;
select c1, c2 from t3 order by c1;


drop table t1, t2, t3;
