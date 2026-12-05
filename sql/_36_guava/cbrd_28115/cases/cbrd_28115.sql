/**
 *  This test case verifies CBRD-28115: A correlated range on an index column uses only one bound as the
 *  key range and keeps the other as a key filter
 *
 *  A pair of comparison terms on one column (col >= X AND col < Y) was put together as one range only
 *  when both bounds were constants, or both were plain columns of one table. When a bound was an
 *  expression of the columns of another table, such as SUBSTR (a.id, 1, 3), the two terms stayed apart,
 *  the index scan took one of them as the key range and the other as a key filter, and for every outer
 *  row it read the index from its first key up to the bound. The fix pairs the two terms when both
 *  bounds are expressions an index scan can take as a key bound and read the same tables, none of them
 *  the table of the column itself.
 *  The plan of each query shows whether the index scan has one term on its index line or keeps a second
 *  one on a filtr line, and the rewritten statement shows the range.
 *  Each query of Case 1 to Case 6 is followed by a twin that wraps the column in CONCAT or adds 0 to it,
 *  so that the twin takes no index range, and the twin must print the same rows.
 *
 *  Coverage:
 *    Case 1:  a correlated subquery, both bounds are expressions of the outer column - one range
 *    Case 2:  a join, both bounds are expressions of the outer table - one range
 *    Case 3:  one bound is a column and the other an expression of the same table - one range
 *    Case 4:  a number range, greater than and less than or equal (n, n + 3] - one range
 *    Case 5:  a date range of one day [d, d + 1) - one range
 *    Case 6:  the ON condition of a left outer join, with an outer row that matches nothing - one range
 *    Case 7:  the bounds read different tables - the terms stay apart
 *    Case 8:  a bound reads the table of the column itself - the terms stay apart
 *    Case 9:  a bound is a subquery, or calls RANDOM - the terms stay apart
 *    Case 10: the pairs that were already put together, constants and plain columns - one range as before
 */

drop table if exists t_seq, t_outer, t_inner, t_other;

create table t_seq (n int);
insert into t_seq with recursive r (n) as (select 1 union all select n + 1 from r where n < 100) select n from r;

-- t_outer: id is n * 100 padded to five letters, lo is the first three letters of id
-- the row with id 09000 matches no row of t_inner in any case, Case 6 reads it
create table t_outer (id varchar (10) primary key, lo varchar (10), n int, d date);
insert into t_outer
  select lpad (to_char (n * 100), 5, '0'), substr (lpad (to_char (n * 100), 5, '0'), 1, 3), n * 100,
         date '2026-01-01' + n
  from t_seq where n <= 20 or n = 90;

-- t_inner: id is n padded to five letters, n goes up from 1 without a gap, d repeats over 60 days
create table t_inner (id varchar (10) primary key, n int, d date, vote int);
insert into t_inner
  select lpad (to_char (k), 5, '0'), k, date '2026-01-01' + mod (k, 60), mod (k, 10)
  from (select (a.n - 1) * 100 + b.n as k from t_seq a, t_seq b where a.n <= 30) x;
create index i_inner_n on t_inner (n);
create index i_inner_d on t_inner (d);

-- t_other: the keys of t_outer, for the bounds that read a third table
create table t_other (id varchar (10) primary key, hi varchar (10));
insert into t_other select id, lo || '~' from t_outer;

update statistics on t_seq with fullscan;
update statistics on t_outer with fullscan;
update statistics on t_inner with fullscan;
update statistics on t_other with fullscan;

evaluate 'Case 1: a correlated subquery, both bounds are expressions of the outer column - one range';
--@queryplan
select o.id,
       (select count (*) from t_inner i where i.id >= substr (o.id, 1, 3) and i.id < substr (o.id, 1, 3) || '~') cnt
from t_outer o where o.id <= '00500' order by o.id;
select o.id,
       (select count (*) from t_inner i
        where concat (i.id, '') >= substr (o.id, 1, 3) and concat (i.id, '') < substr (o.id, 1, 3) || '~') cnt
from t_outer o where o.id <= '00500' order by o.id;

evaluate 'Case 2: a join, both bounds are expressions of the outer table - one range';
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where i.id >= substr (o.id, 1, 3) and i.id < substr (o.id, 1, 3) || '~' and o.id <= '00500'
group by o.id order by o.id;
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where concat (i.id, '') >= substr (o.id, 1, 3) and concat (i.id, '') < substr (o.id, 1, 3) || '~' and o.id <= '00500'
group by o.id order by o.id;

evaluate 'Case 3: one bound is a column and the other an expression of the same table - one range';
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where i.id >= o.lo and i.id < o.lo || '~' and o.id <= '00500'
group by o.id order by o.id;
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where concat (i.id, '') >= o.lo and concat (i.id, '') < o.lo || '~' and o.id <= '00500'
group by o.id order by o.id;

evaluate 'Case 4: a number range, greater than and less than or equal (n, n + 3] - one range';
--@queryplan
select /*+ ordered use_nl use_idx */ o.n, count (*), min (i.n), max (i.n)
from t_outer o, t_inner i
where i.n > o.n and i.n <= o.n + 3 and o.n <= 500
group by o.n order by o.n;
select /*+ ordered use_nl */ o.n, count (*), min (i.n), max (i.n)
from t_outer o, t_inner i
where i.n + 0 > o.n and i.n + 0 <= o.n + 3 and o.n <= 500
group by o.n order by o.n;

evaluate 'Case 5: a date range of one day [d, d + 1) - one range';
--@queryplan
select /*+ ordered use_nl use_idx */ o.d, count (*), min (i.d), max (i.d)
from t_outer o, t_inner i
where i.d >= o.d and i.d < o.d + 1 and o.n <= 500
group by o.d order by o.d;
select /*+ ordered use_nl */ o.d, count (*), min (i.d), max (i.d)
from t_outer o, t_inner i
where i.d + 0 >= o.d and i.d + 0 < o.d + 1 and o.n <= 500
group by o.d order by o.d;

evaluate 'Case 6: the ON condition of a left outer join, with an outer row that matches nothing - one range';
--@queryplan
select /*+ ordered use_nl */ o.id, count (i.id), min (i.id), max (i.id)
from t_outer o left outer join t_inner i on i.id >= substr (o.id, 1, 3) || '5' and i.id < substr (o.id, 1, 3) || '7'
where o.id in ('00100', '01000', '02000', '09000')
group by o.id order by o.id;
select /*+ ordered use_nl */ o.id, count (i.id), min (i.id), max (i.id)
from t_outer o left outer join t_inner i
     on concat (i.id, '') >= substr (o.id, 1, 3) || '5' and concat (i.id, '') < substr (o.id, 1, 3) || '7'
where o.id in ('00100', '01000', '02000', '09000')
group by o.id order by o.id;

evaluate 'Case 7: the bounds read different tables - the terms stay apart';
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_other x, t_inner i
where x.id = o.id and i.id >= substr (o.id, 1, 3) and i.id < substr (x.hi, 1, 4) and o.id <= '00500'
group by o.id order by o.id;

evaluate 'Case 8: a bound reads the table of the column itself - the terms stay apart';
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where i.id >= substr (o.id, 1, 3) and i.id < substr (o.id, 1, 3) || to_char (i.vote) and o.id <= '00500'
group by o.id order by o.id;

evaluate 'Case 9: a bound is a subquery, or calls RANDOM - the terms stay apart';
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where i.id >= substr (o.id, 1, 3) and i.id < (select max (x.hi) from t_other x where x.id = o.id) and o.id <= '00500'
group by o.id order by o.id;
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_inner i
where i.id >= substr (o.id, 1, 3) and i.id < substr (o.id, 1, 3) || '~' || substr (to_char (random ()), 1, 0)
  and o.id <= '00500'
group by o.id order by o.id;

evaluate 'Case 10: the pairs that were already put together, constants and plain columns - one range as before';
--@queryplan
select count (*), min (i.id), max (i.id) from t_inner i where i.id >= '001' and i.id < '001~';
--@queryplan
select /*+ ordered use_nl */ o.id, count (*), min (i.id), max (i.id)
from t_outer o, t_other x, t_inner i
where x.id = o.id and i.id >= x.id and i.id < x.hi and o.id <= '00500'
group by o.id order by o.id;

drop table if exists t_seq, t_outer, t_inner, t_other;
