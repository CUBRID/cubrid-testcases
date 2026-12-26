/**
 *  This test case verifies CBRD-28795: An EXISTS subquery on a unique key returns an outer row
 *  more than once when the other side of the key equality calls RANDOM ()
 *
 *  A SEMI JOIN whose ON equates the primary key of the inner table with an expression that does
 *  not read the inner table became an INNER JOIN. When that expression calls a function that gives
 *  another value on each call, the nested loop join evaluates it again for each inner row, so one
 *  outer row could match two inner rows and the INNER JOIN returned it twice. The fix keeps such
 *  a SEMI JOIN. The cases write the SEMI JOIN out, because an EXISTS subquery that calls such
 *  a function is no longer unnested into one since CBRD-29199. The random values pick which outer
 *  rows come back, so each case prints how many c2 values come back and how many returned rows
 *  repeat an outer row, two numbers that do not depend on the random values.
 *
 *  Coverage:
 *    Case 1:  RANDOM () on the other side of the key equality returns each outer row once
 *    Case 2:  DRANDOM () on the other side of the key equality returns each outer row once
 */

drop table if exists t1, t2;

create table t1 (c1 int, c2 int);
create table t2 (c1 int primary key);
-- each t1 row has two t2 rows that the random term can match, c2 and c2 + 1
insert into t1 select level, mod(level, 2) + 1 from db_root connect by level <= 100;
insert into t2 values (1), (2), (3);


evaluate 'Case 1: RANDOM () on the other side of the key equality returns each outer row once; result = 0 repeated rows';
select count(distinct t1.c2) as c2_values, count(*) - count(distinct t1.c1) as repeated_rows from t1 semi join t2 on t2.c1 = t1.c2 + mod(random(), 2);


evaluate 'Case 2: DRANDOM () on the other side of the key equality returns each outer row once; result = 0 repeated rows';
select count(distinct t1.c2) as c2_values, count(*) - count(distinct t1.c1) as repeated_rows from t1 semi join t2 on t2.c1 = t1.c2 + cast(floor(drandom() * 2) as int);


drop table t1, t2;
