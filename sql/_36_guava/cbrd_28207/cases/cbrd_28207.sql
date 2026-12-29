/**
 *  This test case verifies CBRD-28207: Substituting an equality or a constant column of a derived table
 *  into other terms breaks them
 *
 *  Defect 1 - the range conversion makes a RANGE of an equality inside an OR or an IN list. When the other
 *  ranges go away, the constant folding of a false disjunct or the range intersection, a lone join range
 *  such as w2.c range (x.c =) is left. It failed with System error (generate var), and with
 *  Outer join query optimization failed for an outer join. The planner now turns it back into an equality.
 *  Defect 2 - a term on a constant column (5 as c) of a derived table was replaced by its copy with the
 *  constant (y.c = y.c became 5 = 5). Where an outer join pads the derived table with NULL, the NULL rows
 *  that the term must filter came back. The constant is no longer put into such a term there.
 *
 *  Coverage:
 *    Case 1:  a join range left alone by a false disjunct runs - left, comma, inner and right join, CTE
 *    Case 2:  the same query runs with USE_HASH and USE_MERGE, and the hint shows in the plan
 *    Case 3:  operands of other types and of another collation run
 *    Case 4:  a join range left alone by the range intersection runs
 *    Case 5:  DELETE with a join range left alone deletes the matching row
 *    Case 6:  controls - the query on a table, and an OR that keeps both ranges
 *    Case 7:  WHERE on a constant column of the NULL-padded derived table filters the NULL rows
 *    Case 8:  HAVING without an aggregate filters the NULL rows too
 *    Case 9:  the ON condition of a later join reads the NULL row
 *    Case 10: a RIGHT OUTER after the LEFT OUTER, and UPDATE, filter the NULL rows
 *    Case 11: controls - the ON condition of the join that pads the derived table, and an inner join
 */
drop table if exists t28207_w1, t28207_w2, t28207_q1, t28207_q2, t28207_r, t28207_s1, t28207_s2;
create table t28207_w1 (a int, b int, c int);
create table t28207_w2 (a int, b int, c int);
insert into t28207_w1 values (1, 3, 1), (2, 3, 5);
insert into t28207_w2 values (1, 0, 1), (2, 0, 2);
create table t28207_q1 (a int);
create table t28207_q2 (a int, b int);
create table t28207_r (a int);
insert into t28207_q1 values (1), (2), (5);
insert into t28207_q2 values (1, 1);
insert into t28207_r values (5);
create table t28207_s1 (a int, b int, s varchar (10));
create table t28207_s2 (a int, s varchar (10));
insert into t28207_s1 values (1, 3, 'abc'), (2, 3, 'xyz');
insert into t28207_s2 values (1, 'ABC'), (2, 'abc'), (3, 'zzz');

-- x.b = 3 folds x.b = 2 to false, which leaves w2.c range (x.c =) alone
evaluate 'Case 1: a join range left alone by a false disjunct runs';
select x.a, w2.a from t28207_w2 w2 left join (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  on (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
select x.a, w2.a from t28207_w2 w2 inner join (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  on (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
select x.a, w2.a from (select /*+ NO_MERGE */ a, b, c from t28207_w1) x right join t28207_w2 w2
  on (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c + 1) and x.b = 3 order by 1, 2;
with x as (select /*+ NO_MERGE */ a, b, c from t28207_w1)
  select x.a, w2.a from t28207_w2 w2, x where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
-- two disjuncts before the join range fold away
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (x.b = 2 or x.b = 4 or w2.c = x.c) and x.b = 3 order by 2;

evaluate 'Case 2: the join range runs with USE_HASH and USE_MERGE';
--@queryplan
select /*+ USE_HASH */ x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
--@queryplan
select /*+ USE_MERGE */ x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;

evaluate 'Case 3: operands of other types and of another collation run';
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, cast (c as varchar (10)) c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
select /*+ USE_HASH */ x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, cast (c as double) c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
-- x.s compares in iso88591_en_ci, so abc matches ABC
select x.a, s2.a from t28207_s2 s2, (select /*+ NO_MERGE */ a, b, cast (s as varchar (10) collate iso88591_en_ci) s from t28207_s1) x
  where (x.b = 2 or s2.s = x.s) and x.b = 3 order by 1, 2;

-- w2.c < 3 rules out the constant range next to the join range
evaluate 'Case 4: a join range left alone by the range intersection runs';
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where w2.c in (x.c, 7) and w2.c < 3 order by 2;
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (w2.c = x.c or w2.c = 5) and w2.c < 3 order by 2;
select x.a, w2.a from t28207_w2 w2 left join (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  on w2.c in (x.c, 7) and w2.c < 3 order by 2;

evaluate 'Case 5: DELETE with a join range left alone deletes the matching row';
create table t28207_d (a int, b int, c int);
insert into t28207_d select * from t28207_w2;
delete d from t28207_d d, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x where (x.b = 2 or d.c = x.c) and x.b = 3;
select * from t28207_d order by 1;
drop table t28207_d;

evaluate 'Case 6: controls - the query on a table, and an OR that keeps both ranges';
--@queryplan
select /*+ USE_HASH */ x.a, w2.a from t28207_w2 w2, t28207_w1 x where (x.b = 2 or w2.c = x.c) and x.b = 3 order by 2;
select x.a, w2.a from t28207_w2 w2, (select /*+ NO_MERGE */ a, b, c from t28207_w1) x
  where (x.b = 2 or w2.c = x.c) and x.b > 1 order by 1, 2;

-- q1.a = 2 and 5 have no row in y, so the LEFT OUTER pads y with NULL for them
evaluate 'Case 7: WHERE on a constant column of the NULL-padded derived table filters the NULL rows';
select q1.a, y.c from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a where y.c = y.c order by 1;
-- without NO_MERGE the view is not merged either: its constant column is on the NULL-padded side
select q1.a, y.c from t28207_q1 q1 left join (select a, 5 as c from t28207_q2) y
  on q1.a = y.a where y.c = y.c order by 1;
select q1.a, y.c from (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y right join t28207_q1 q1
  on q1.a = y.a where y.c = y.c order by 1;
select q1.a, y.c from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 'x' as c from t28207_q2) y
  on q1.a = y.a where y.c = y.c order by 1;
-- controls - y.c = y.c + 0 and y.c = q1.a kept their NULL test before the fix too
select q1.a, y.c from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a where y.c = y.c + 0 order by 1;
select q1.a, y.c from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a where y.c = q1.a order by 1;

evaluate 'Case 8: HAVING without an aggregate filters the NULL rows too';
select q1.a, y.c from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a group by q1.a, y.c having y.c = y.c order by 1;

evaluate 'Case 9: the ON condition of a later join reads the NULL row';
select q1.a, y.c, z.a from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a left join t28207_r z on y.c = y.c order by 1;
-- control - z.a = y.c kept its NULL test before the fix too
select q1.a, y.c, z.a from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a left join t28207_r z on z.a = y.c order by 1;

evaluate 'Case 10: a RIGHT OUTER after the LEFT OUTER, and UPDATE, filter the NULL rows';
select q1.a, y.c, q3.a from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a right join t28207_q1 q3 on q3.a = q1.a where y.c = y.c order by 3;
create table t28207_u (a int);
insert into t28207_u select a from t28207_q1;
update t28207_u u left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y on u.a = y.a
  set u.a = u.a + 100 where y.c = y.c;
select a from t28207_u order by 1;
drop table t28207_u;

-- these ON conditions read the real rows of y, so the constant may be put in
evaluate 'Case 11: controls - the ON condition of the join that pads y, and an inner join';
select q1.a, y.c from (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y right join t28207_q1 q1
  on q1.a = y.a and q1.a = y.c order by 1;
select q1.a, y.c from t28207_q1 q1 left join (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  on q1.a = y.a and y.c = y.c order by 1;
select q1.a, y.c from t28207_q1 q1, (select /*+ NO_MERGE */ a, 5 as c from t28207_q2) y
  where q1.a = y.a and y.c = y.c order by 1;

drop table t28207_w1, t28207_w2, t28207_q1, t28207_q2, t28207_r, t28207_s1, t28207_s2;
