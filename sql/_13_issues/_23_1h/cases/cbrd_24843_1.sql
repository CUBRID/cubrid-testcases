/**
 *  This test case verifies CBRD-24843: eliminate joins must not occur unless all columns of
 *  the primary key and foreign key are used as join predicates.
 *
 *  t_child has the foreign key (p_a, p_b) that references the primary key (a, b) of t_parent.
 *  The optimizer may drop t_parent from the join only when the join predicates match both
 *  key columns pair by pair. Each check runs as an ANSI join (odd-numbered case) and, right
 *  after it, as the same join in comma syntax (the next even-numbered case). The trace shows
 *  whether t_parent was eliminated - an eliminated join prints a rewritten query on t_child
 *  alone with is not null filters on p_a and p_b.
 *
 *  Coverage:
 *    Case 1:  c.p_b = p.b is missing, t_parent stays in the join
 *    Case 2:  Case 1 in comma join syntax, t_parent stays in the join
 *    Case 3:  c.p_a = p.a is missing, t_parent stays in the join
 *    Case 4:  Case 3 in comma join syntax, t_parent stays in the join
 *    Case 5:  c.p_b = p.b is missing and c.p_a = p.a is repeated, t_parent stays in the join
 *    Case 6:  Case 5 in comma join syntax, t_parent stays in the join
 *    Case 7:  c.p_a = p.a and c.p_b = p.b are both given, repeated, t_parent is eliminated
 *    Case 8:  Case 7 in comma join syntax, t_parent is eliminated
 *    Case 9:  c.p_a = p.a and c.p_b = p.a is a mixed match, t_parent stays in the join
 *    Case 10: Case 9 in comma join syntax, t_parent stays in the join
 *    Case 11: a full match plus the mixed term c.p_b = p.a, t_parent stays in the join
 *    Case 12: Case 11 in comma join syntax, t_parent stays in the join
 */

drop table if exists t_child;
drop table if exists t_parent;
create table t_parent (a int, b int, c int, primary key (a, b));
create table t_child (a int auto_increment primary key, b int);
alter table t_child add column p_a int;
alter table t_child add column p_b int;
alter table t_child add constraint foreign key (p_a, p_b) references t_parent (a, b);
-- 9 child rows: 3 with only p_a set, 3 with only p_b set, and 3 with both set
insert into t_parent values (1, 1, 1), (2, 2, 2), (3, 3, 3);
insert into t_child select null, (b * -1), a, NULL from t_parent;
insert into t_child select null, (b * -1) * 10, NULL, b from t_parent;
insert into t_child select null, (b * -1) * 100, a, b from t_parent;
update statistics on t_child, t_parent with fullscan;

-- every query sorts by c.b, c.a: c.b leads and has no index, so the scan and
-- join plan of the query stays as without the sort; c.a is the primary key,
-- so the order is always well-defined even if c.b repeats
-- every query has the recompile hint: Case 7 and Case 8 become the same rewritten
-- query once t_parent is eliminated, so without the hint Case 8 reuses the cached
-- plan of Case 7 and its Query Plan trace is empty
set trace on;


evaluate 'Case 1: c.p_b = p.b is missing, t_parent stays in the join';
-- ANSI join syntax
select /*+ recompile */
    c.*
from
    t_parent as p
    inner join t_child as c on c.p_a = p.a
order by
    c.b, c.a;
show trace;

evaluate 'Case 2: Case 1 in comma join syntax, t_parent stays in the join';
-- comma join syntax
select /*+ recompile */
    c.*
from
    t_child as c,
    t_parent as p
where
    c.p_a = p.a
order by
    c.b, c.a;
show trace;


evaluate 'Case 3: c.p_a = p.a is missing, t_parent stays in the join';
-- ANSI join syntax
select /*+ recompile */
    c.*
from
    t_parent as p
    inner join t_child as c on c.p_b = p.b
order by
    c.b, c.a;
show trace;

evaluate 'Case 4: Case 3 in comma join syntax, t_parent stays in the join';
-- comma join syntax
select /*+ recompile */
    c.*
from
    t_child as c,
    t_parent as p
where
    c.p_b = p.b
order by
    c.b, c.a;
show trace;


evaluate 'Case 5: c.p_b = p.b is missing and c.p_a = p.a is repeated, t_parent stays in the join';
-- ANSI join syntax
select /*+ recompile */
    c.*
from
    t_parent as p
    inner join t_child as c on c.p_a = p.a and c.p_a = p.a
order by
    c.b, c.a;
show trace;

evaluate 'Case 6: Case 5 in comma join syntax, t_parent stays in the join';
-- comma join syntax
select /*+ recompile */
    c.*
from
    t_child as c,
    t_parent as p
where
    c.p_a = p.a and c.p_a = p.a
order by
    c.b, c.a;
show trace;


evaluate 'Case 7: c.p_a = p.a and c.p_b = p.b are both given, repeated, t_parent is eliminated';
-- ANSI join syntax
select /*+ recompile */
    c.*
from
    t_parent as p
    inner join t_child as c on c.p_a = p.a and c.p_b = p.b and c.p_a = p.a and c.p_b = p.b
order by
    c.b, c.a;
show trace;

evaluate 'Case 8: Case 7 in comma join syntax, t_parent is eliminated';
-- comma join syntax
select /*+ recompile */
    c.*
from
    t_child as c,
    t_parent as p
where
    c.p_a = p.a and c.p_b = p.b and c.p_a = p.a and c.p_b = p.b
order by
    c.b, c.a;
show trace;


evaluate 'Case 9: c.p_a = p.a and c.p_b = p.a is a mixed match, t_parent stays in the join';
-- ANSI join syntax
select /*+ recompile */
    c.*
from
    t_parent as p
    inner join t_child as c on c.p_a = p.a and c.p_b = p.a
order by
    c.b, c.a;
show trace;

evaluate 'Case 10: Case 9 in comma join syntax, t_parent stays in the join';
-- comma join syntax
select /*+ recompile */
    c.*
from
    t_child as c,
    t_parent as p
where
    c.p_a = p.a and c.p_b = p.a
order by
    c.b, c.a;
show trace;


evaluate 'Case 11: a full match plus the mixed term c.p_b = p.a, t_parent stays in the join';
-- ANSI join syntax
select /*+ recompile */
    c.*
from
    t_parent as p
    inner join t_child as c on c.p_a = p.a and c.p_b = p.b and c.p_a = p.a and c.p_b = p.a
order by
    c.b, c.a;
show trace;

evaluate 'Case 12: Case 11 in comma join syntax, t_parent stays in the join';
-- comma join syntax
select /*+ recompile */
    c.*
from
    t_child as c,
    t_parent as p
where
    c.p_a = p.a and c.p_b = p.b and c.p_a = p.a and c.p_b = p.a
order by
    c.b, c.a;
show trace;


set trace off;
drop table if exists t_child;
drop table if exists t_parent;
