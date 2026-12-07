/**
 *  This test case verifies CBRD-28565: MIN or MAX read at the end of an index is NULL when a condition with a
 *  correlated subquery rejects the first key
 *
 *  A MIN/MAX only scan of a covering index read one key a pass, and the condition with the subquery is evaluated
 *  after the index scan. When it rejected the first key the scan had no row and MIN/MAX was NULL. Each case prints
 *  the aggregate of the index scan and, in a query of its own, the same aggregate of an expression (c + 0), which
 *  no index reads. The two are not in one select list: an aggregate the index cannot read turns the min/max only
 *  scan off.
 *
 *  Coverage:
 *    Case 1: the issue - MIN on a descending index with a correlated ALL subquery and a range
 *    Case 2: EXISTS, NOT EXISTS, IN and scalar subqueries in place of ALL
 *    Case 3: MIN and MAX on an ascending index
 *    Case 4: MIN and MAX in one query, both ends rejected (the scan turns back for the second)
 *    Case 5: the first 2500 keys of 3000 rejected
 *    Case 6: the MIN query as a correlated subquery of another query, run for each outer row
 *    Case 7: no condition outside the index - MIN and MAX as before, also run for each outer row
 *
 *  The subquery conditions are not EXISTS over an equality, which the optimizer turns into an anti join, so that
 *  the aggregate is read by the min/max only scan. The trace of the query of Case 1 shows that scan.
 */

drop table if exists o, i, r, x;

evaluate 'Case 1: the issue - MIN on a descending index with a correlated ALL subquery and a range';
create table o (c int);
create unique index i_o on o (c desc);
create table i (c int);
create index i_i on i (c desc);
insert into o values (-30), (-20), (5);
insert into i values (0), (7);

-- the trace shows that the index scan of o is the min/max only scan (min_max_only), the path of the issue
set trace on;
select min(o.c) from o where (1 < all (select i.c from i where o.c between -25 and o.c)) and o.c <= 0;
show trace;
set trace off;
select min(o.c + 0) from o where (1 < all (select i.c from i where o.c between -25 and o.c)) and o.c <= 0;
select max(o.c) from o where (1 < all (select i.c from i where o.c between -25 and o.c)) and o.c <= 0;
select max(o.c + 0) from o where (1 < all (select i.c from i where o.c between -25 and o.c)) and o.c <= 0;

evaluate 'Case 2: EXISTS, NOT EXISTS, IN and scalar subqueries in place of ALL';
select min(o.c) from o where not exists (select 1 from i where o.c between -25 and o.c) and o.c <= 0;
select min(o.c + 0) from o where not exists (select 1 from i where o.c between -25 and o.c) and o.c <= 0;
select min(o.c) from o where exists (select 1 from i where o.c = -30) and o.c <= 0;
select min(o.c + 0) from o where exists (select 1 from i where o.c = -30) and o.c <= 0;
select min(o.c) from o where o.c not in (select -20 from i where o.c = o.c) and o.c <= 0;
select min(o.c + 0) from o where o.c not in (select -20 from i where o.c = o.c) and o.c <= 0;
select min(o.c) from o where (select count(*) from i where o.c = -20) = 0 and o.c <= 0;
select min(o.c + 0) from o where (select count(*) from i where o.c = -20) = 0 and o.c <= 0;

drop table o, i;

evaluate 'Case 3: MIN and MAX on an ascending index';
create table o (c int);
create unique index i_o on o (c);
create table i (c int);
insert into o values (-30), (-20), (-10), (5);
insert into i values (-30), (5);

select min(o.c) from o where (select count(*) from i where i.c = o.c) = 0 and o.c <= 10;
select min(o.c + 0) from o where (select count(*) from i where i.c = o.c) = 0 and o.c <= 10;
select max(o.c) from o where (select count(*) from i where i.c = o.c) = 0 and o.c <= 10;
select max(o.c + 0) from o where (select count(*) from i where i.c = o.c) = 0 and o.c <= 10;

evaluate 'Case 4: MIN and MAX in one query, both ends rejected (the scan turns back for the second)';
-- a third key that qualifies: the MIN pass stops at its first qualifying key and leaves the next keys in the
-- covering list, so with only two qualifying keys the key it leaves next is also the MAX
insert into o values (0);
select min(o.c), max(o.c) from o where (select count(*) from i where i.c = o.c) = 0 and o.c <= 10;
select min(o.c + 0), max(o.c + 0) from o where (select count(*) from i where i.c = o.c) = 0 and o.c <= 10;
select min(o.c), max(o.c) from o where (select count(*) from i where i.c = o.c) = 0 and o.c > -100;
select min(o.c + 0), max(o.c + 0) from o where (select count(*) from i where i.c = o.c) = 0 and o.c > -100;

drop table o, i;

evaluate 'Case 5: the first 2500 keys of 3000 rejected';
create table o (c int);
create unique index i_o on o (c);
create table r (lo int, hi int);
insert into o select rownum from db_class a, db_class b, db_class c limit 3000;
insert into r values (1, 2500);

select min(o.c) from o where (select count(*) from r where r.lo <= o.c and o.c <= r.hi) = 0 and o.c >= 1;
select min(o.c + 0) from o where (select count(*) from r where r.lo <= o.c and o.c <= r.hi) = 0 and o.c >= 1;
select max(o.c) from o where not exists (select 1 from r where o.c > 2600 and r.lo = 1) and o.c >= 1;
select max(o.c + 0) from o where not exists (select 1 from r where o.c > 2600 and r.lo = 1) and o.c >= 1;

drop table o, r;

evaluate 'Case 6: the MIN query as a correlated subquery of another query, run for each outer row';
create table o (c int);
create unique index i_o on o (c);
create table i (c int);
create table x (k int);
insert into o values (1), (2), (3), (4), (5), (6);
insert into i values (1), (2), (4), (5);
insert into x values (0), (2), (3), (5), (7);

select x.k, (select min(o.c) from o where o.c >= x.k and (select count(*) from i where i.c = o.c) = 0) as m
  from x order by x.k;
select x.k, (select min(o.c + 0) from o where o.c >= x.k and (select count(*) from i where i.c = o.c) = 0) as m0
  from x order by x.k;

evaluate 'Case 7: no condition outside the index - MIN and MAX as before, also run for each outer row';
select min(o.c), max(o.c) from o where o.c >= 2;
select min(o.c), max(o.c) from o where o.c between 2 and 5;
select min(o.c), max(o.c) from o;
select x.k, (select min(o.c) from o where o.c >= x.k) as mn, (select max(o.c) from o where o.c <= x.k) as mx from x order by x.k;

drop table o, i, x;
