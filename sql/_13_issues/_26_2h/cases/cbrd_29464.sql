/**
 *  This test case verifies CBRD-29464: rows do not depend on NL memoize or on the subquery cache when a
 *  condition holds ROWNUM
 *
 *  NL memoize kept the inner rows of a key and replayed them although a condition on the inner scan read
 *  ROWNUM next to a column, so the query returned more rows than without memoize. Such a condition is evaluated
 *  now after the join, once the row has its number, and a row that it drops has used its number. The key of the
 *  subquery cache missed a column of the outer query that only a ROWNUM or ORDERBY_NUM () condition of the
 *  subquery reads, so one outer row got the result of another. A set or a JSON document of the outer row that the
 *  subquery scans was missed too. The fix takes them into the key.
 *
 *  Cases 1 to 9 run each query with the feature and without it (memoize_memory_limit=0 or NO_SUBQUERY_CACHE),
 *  and the two results must match. MEMOIZE and SUBQUERY_CACHE in a trace show that the feature ran. CTP masks
 *  the digits of a trace.
 *
 *  Coverage:
 *    Case 1:  the queries of the issue and their variants, with memoize, without it and as a derived table
 *    Case 2:  ROWNUM without a column keeps memoize
 *    Case 3:  ROWNUM of a correlated subquery on the inner scan keeps memoize
 *    Case 4:  EXISTS with ROWNUM and an outer column that only this condition reads
 *    Case 5:  a scalar subquery with the same condition, with a join, and in a derived table
 *    Case 6:  ORDERBY_NUM () and an outer column that only this condition reads
 *    Case 7:  a ROWNUM or ORDERBY_NUM () bound with an outer column that becomes the key limit of an index scan
 *    Case 8:  a subquery that reads a set or a JSON document of the outer row
 *    Case 9:  a subquery with ROWNUM and no outer column in the condition keeps the subquery cache
 *    Case 10: an upper bound of ROWNUM beside a condition with ROWNUM and a column
 *    Case 11: a condition with ROWNUM and a column in a query with an analytic function is refused
 *    Case 12: a condition with ROWNUM and a column beside LIMIT is refused
 *    Case 13: outer join, OR with AND, IN of a subquery and a range over two terms with ROWNUM and a column
 *    Case 14: ROWNUM alone in a join with ORDERBY_NUM (), in a loose index scan and with a constant ORDER BY
 *    Case 15: ROWNUM alone in a derived table of a query with an analytic function
 *    Case 16: ROWNUM beside a column, LEVEL and SYS_CONNECT_BY_PATH in WHERE of a hierarchical query
 *    Case 17: a bound of ROWNUM that reads ROWNUM in CASE
 *    Case 18: a long OR with ROWNUM and an AND
 *    Case 19: (+) beside or inside an OR with ROWNUM and an AND, with CONNECT BY and without it
 *    Case 20: as Case 11, with the analytic function only in ORDER BY (CBRD-29609)
 *    Case 21: as Case 11, in a hierarchical query, also with LEVEL beside ROWNUM (CBRD-29609)
 *    Case 22: an analytic function beside an aggregate keeps the condition, which filters the rows of the groups
 *    Case 23: as Case 11, in an UPDATE with an analytic function in SET or in ORDER BY (CBRD-29609)
 *    Case 24: ROWNUM alone in IS NULL, IS NOT NULL and IFNULL, where IS NULL stopped the server (CBRD-29609)
 */
drop table if exists c_one, c_many, c_sub, c_key, c_doc, c_num, c_ref, c_upd, c_new;
drop view if exists v_num;

create table c_one (nu int);
insert into c_one values (1);
-- nu has 3 values and fl has 2 over 30 rows, so that the keys of memoize and of the subquery cache repeat. Rows
-- of one nu have both values of fl, so that a key without fl returns the result of another row
create table c_many (pk int primary key, nn int not null, nu int, fl int);
insert into c_many select rownum, mod (rownum, 13), mod (rownum, 3), mod (rownum, 2) from db_class a, db_class b limit 30;
create index i_many_nu on c_many (nu);
create table c_sub (pk int primary key, v int);
insert into c_sub values (1, 1), (2, 2), (3, 3), (4, 4);
-- the index covers the subqueries of Case 7, so that no data filter keeps the bound out of the key limit
create table c_key (k int, v int);
insert into c_key values (1, 10), (1, 20), (1, 30);
create index i_key on c_key (k, v);
-- every row has the same k, and the rows of one n differ in the set and in the document
create table c_doc (id int primary key, k int, n int, s set int, j json);
insert into c_doc values (1, 1, 1, {5, 6}, '[5, 6]'), (2, 1, 2, {15, 16}, '[15, 16]'), (3, 1, 1, {25, 26}, '[25, 26]'), (4, 1, 2, {15, 16}, '[15, 16]');
create table c_num (id int primary key, a int, b int);
-- the rows of one a stand together, so that the first rows hold one value of a
insert into c_num select rownum, (rownum - 1) / 10 + 1, mod (rownum, 5) from db_class a, db_class b limit 100;
create index i_num on c_num (a, id);
create table c_ref (a int primary key, v int);
insert into c_ref select rownum, 11 - rownum from db_class limit 10;
update statistics on c_one, c_many, c_sub, c_key, c_doc, c_num, c_ref with fullscan;


evaluate 'Case 1: ROWNUM and a column of the join in one term; result = memoize off = a derived table that numbers the rows, 57 and 15 for the first two';
set trace on;
-- each join of three tables shows MEMOIZE; the last query has one outer row, so memoize has nothing to keep
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when i.nn >= 5 then rownum else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
show trace;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when i.nn >= (select count (*) from c_sub s where s.pk = i.pk) - 1 then rownum else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
show trace;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when o.nn >= 5 then inst_num () else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
show trace;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and i.pk <= (case when rownum <= 5 then 12 else 40 end) using index o.i_many_nu, i.i_many_nu;
show trace;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (rownum <= i.pk or i.nn = 3) using index o.i_many_nu, i.i_many_nu;
show trace;
select /*+ recompile use_nl ordered */ count (*) from c_one z left join c_many i on z.nu = i.nu where (case when i.nn >= 5 then rownum else 0 end) <= 3;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when i.nn >= 5 then rownum else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
show trace;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when i.nn >= (select count (*) from c_sub s where s.pk = i.pk) - 1 then rownum else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when o.nn >= 5 then inst_num () else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and i.pk <= (case when rownum <= 5 then 12 else 40 end) using index o.i_many_nu, i.i_many_nu;
select /*+ recompile use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (rownum <= i.pk or i.nn = 3) using index o.i_many_nu, i.i_many_nu;
select /*+ recompile use_nl ordered */ count (*) from c_one z left join c_many i on z.nu = i.nu where (case when i.nn >= 5 then rownum else 0 end) <= 3;
set system parameters 'memoize_memory_limit=default';
select count (*) from (select /*+ recompile use_nl ordered */ i.pk i_pk, i.nn i_nn, o.nn o_nn, rownum rn from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu using index o.i_many_nu, i.i_many_nu) v where (case when i_nn >= 5 then rn else 0 end) <= 15;
select count (*) from (select /*+ recompile use_nl ordered */ i.pk i_pk, i.nn i_nn, o.nn o_nn, rownum rn from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu using index o.i_many_nu, i.i_many_nu) v where (case when i_nn >= (select count (*) from c_sub s where s.pk = i_pk) - 1 then rn else 0 end) <= 15;
select count (*) from (select /*+ recompile use_nl ordered */ i.pk i_pk, i.nn i_nn, o.nn o_nn, rownum rn from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu using index o.i_many_nu, i.i_many_nu) v where (case when o_nn >= 5 then rn else 0 end) <= 15;
select count (*) from (select /*+ recompile use_nl ordered */ i.pk i_pk, i.nn i_nn, o.nn o_nn, rownum rn from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu using index o.i_many_nu, i.i_many_nu) v where i_pk <= (case when rn <= 5 then 12 else 40 end);
select count (*) from (select /*+ recompile use_nl ordered */ i.pk i_pk, i.nn i_nn, o.nn o_nn, rownum rn from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu using index o.i_many_nu, i.i_many_nu) v where (rn <= i_pk or i_nn = 3);
select count (*) from (select /*+ recompile use_nl ordered */ i.nn i_nn, rownum rn from c_one z left join c_many i on z.nu = i.nu) v where (case when i_nn >= 5 then rn else 0 end) <= 3;


evaluate 'Case 2: ROWNUM without a column keeps memoize; result = memoize off';
select /*+ recompile use_nl ordered */ o.nn, count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when mod (rownum, 2) = 1 then rownum else 0 end) <= 15 group by o.nn using index o.i_many_nu, i.i_many_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o.nn, count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when mod (rownum, 2) = 1 then rownum else 0 end) <= 15 group by o.nn using index o.i_many_nu, i.i_many_nu order by 1;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 3: ROWNUM of a correlated subquery keeps memoize; result = memoize off';
select /*+ recompile use_nl ordered */ i.nn, count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and i.nn >= (select count (*) from c_sub s where s.pk >= i.nu and rownum <= 2) group by i.nn using index o.i_many_nu, i.i_many_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ i.nn, count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and i.nn >= (select count (*) from c_sub s where s.pk >= i.nu and rownum <= 2) group by i.nn using index o.i_many_nu, i.i_many_nu order by 1;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 4: EXISTS with ROWNUM and an outer column; result = NO_SUBQUERY_CACHE';
select /*+ recompile */ o.pk, o.nu, o.fl from c_many o where exists (select 1 from c_sub s where s.pk = o.nu and case when o.fl = 1 then rownum else 9 end <= 1) order by o.pk;
show trace;
select /*+ recompile */ o.pk, o.nu, o.fl from c_many o where exists (select /*+ no_subquery_cache */ 1 from c_sub s where s.pk = o.nu and case when o.fl = 1 then rownum else 9 end <= 1) order by o.pk;


evaluate 'Case 5: a scalar subquery with ROWNUM and an outer column; result = NO_SUBQUERY_CACHE';
select /*+ recompile */ o.pk, (select count (*) from c_sub s where s.pk >= o.nu and case when o.fl = 1 then rownum else 9 end <= 2) c from c_many o where o.pk <= 12 order by o.pk;
show trace;
select /*+ recompile */ o.pk, (select /*+ no_subquery_cache */ count (*) from c_sub s where s.pk >= o.nu and case when o.fl = 1 then rownum else 9 end <= 2) c from c_many o where o.pk <= 12 order by o.pk;
select /*+ recompile */ o.pk, (select count (*) from c_sub s, c_sub r where s.pk = r.pk and s.pk >= o.nu and if (o.fl = 1, rownum, 9) <= 2) c from c_many o where o.pk <= 12 order by o.pk;
select /*+ recompile */ o.pk, (select /*+ no_subquery_cache */ count (*) from c_sub s, c_sub r where s.pk = r.pk and s.pk >= o.nu and if (o.fl = 1, rownum, 9) <= 2) c from c_many o where o.pk <= 12 order by o.pk;
select /*+ recompile */ o.pk, (select count (*) from (select s.pk from c_sub s where s.pk >= o.nu and if (o.fl = 1, rownum, 9) <= 2) d) c from c_many o where o.pk <= 12 order by o.pk;
select /*+ recompile */ o.pk, (select /*+ no_subquery_cache */ count (*) from (select /*+ no_subquery_cache */ s.pk from c_sub s where s.pk >= o.nu and if (o.fl = 1, rownum, 9) <= 2) d) c from c_many o where o.pk <= 12 order by o.pk;


evaluate 'Case 6: ORDERBY_NUM () and an outer column, sorted and read in key order; result = NO_SUBQUERY_CACHE';
select /*+ recompile */ o.pk, (select s.v from c_sub s where s.pk >= o.nu order by s.v for elt (orderby_num (), if (o.fl = 1, 1, 0), 0, 0, 0) = 1) c from c_many o where o.pk <= 12 order by o.pk;
show trace;
select /*+ recompile */ o.pk, (select /*+ no_subquery_cache */ s.v from c_sub s where s.pk >= o.nu order by s.v for elt (orderby_num (), if (o.fl = 1, 1, 0), 0, 0, 0) = 1) c from c_many o where o.pk <= 12 order by o.pk;
select /*+ recompile */ o.pk, (select s.pk from c_sub s where s.pk >= o.nu order by s.pk for elt (orderby_num (), if (o.fl = 1, 1, 0), 0, 0, 0) = 1) c from c_many o where o.pk <= 12 order by o.pk;
select /*+ recompile */ o.pk, (select /*+ no_subquery_cache */ s.pk from c_sub s where s.pk >= o.nu order by s.pk for elt (orderby_num (), if (o.fl = 1, 1, 0), 0, 0, 0) = 1) c from c_many o where o.pk <= 12 order by o.pk;


evaluate 'Case 7: a bound that becomes the key limit of an index scan; result = NO_SUBQUERY_CACHE';
select /*+ recompile */ o.id, (select sum (i.v) from c_key i where i.k = o.k and rownum <= case when o.n = 1 then 1 else 2 end) c from c_doc o order by o.id;
show trace;
select /*+ recompile */ o.id, (select /*+ no_subquery_cache */ sum (i.v) from c_key i where i.k = o.k and rownum <= case when o.n = 1 then 1 else 2 end) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select i.v from c_key i where i.k = o.k order by i.v for orderby_num () = if (o.n = 1, 1, 2)) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select /*+ no_subquery_cache */ i.v from c_key i where i.k = o.k order by i.v for orderby_num () = if (o.n = 1, 1, 2)) c from c_doc o order by o.id;


evaluate 'Case 8: a set and a JSON document of the outer row; result = NO_SUBQUERY_CACHE';
select /*+ recompile */ o.id, (select sum (t.x) from table (o.s) as t (x) where t.x >= o.k) c from c_doc o order by o.id;
show trace;
select /*+ recompile */ o.id, (select /*+ no_subquery_cache */ sum (t.x) from table (o.s) as t (x) where t.x >= o.k) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select max (t.x) from table (o.s) as t (x) where rownum <= if (o.n = 1, 1, 2)) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select /*+ no_subquery_cache */ max (t.x) from table (o.s) as t (x) where rownum <= if (o.n = 1, 1, 2)) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select sum (t.x) from json_table (o.j, '$[*]' columns (x int path '$')) t where t.x >= o.k) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select /*+ no_subquery_cache */ sum (t.x) from json_table (o.j, '$[*]' columns (x int path '$')) t where t.x >= o.k) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select max (t.x) from json_table (o.j, '$[*]' columns (x int path '$')) t where rownum <= if (o.n = 1, 1, 2)) c from c_doc o order by o.id;
select /*+ recompile */ o.id, (select /*+ no_subquery_cache */ max (t.x) from json_table (o.j, '$[*]' columns (x int path '$')) t where rownum <= if (o.n = 1, 1, 2)) c from c_doc o order by o.id;


evaluate 'Case 9: ROWNUM without an outer column keeps the subquery cache; result = NO_SUBQUERY_CACHE';
select /*+ recompile */ o.pk, (select sum (s.v) from c_sub s where s.pk >= o.nu and rownum <= 2) c from c_many o where o.pk <= 12 order by o.pk;
show trace;
-- the trace goes off before the last query, whose plan no show trace reads
set trace off;
select /*+ recompile */ o.pk, (select /*+ no_subquery_cache */ sum (s.v) from c_sub s where s.pk >= o.nu and rownum <= 2) c from c_many o where o.pk <= 12 order by o.pk;


evaluate 'Case 10: an upper bound of ROWNUM beside a mixed condition; result = each statement gives the row of the next one, which numbers the rows in a derived table';
select count (*), max (id) from c_num where rownum <= 10 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn <= 10 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum < 11 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn < 11 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where 10 >= rownum and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where 10 >= rn and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum <= 10.5 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn <= 10.5 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum <= 3.5 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn <= 3.5 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum < 3.5 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn < 3.5 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum < 3 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn < 3 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum = 2 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn = 2 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum = 2.5 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn = 2.5 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum <= 0 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn <= 0 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum <= -1 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn <= -1 and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum <= null and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn <= null and mod (rn + b, 2) = 0;
select count (*), max (id) from c_num where rownum > 2 and rownum <= 7 and mod (rownum + b, 2) = 0 using index none;
select count (*), max (id) from (select id, b, rownum rn from c_num using index none) v where rn > 2 and rn <= 7 and mod (rn + b, 2) = 0;
-- a host variable: 3.5, NULL and a negative number, then 3.5 again
prepare q_bound from 'select count (*), max (id) from c_num where rownum <= ? and mod (rownum + b, 2) = 0 using index none';
execute q_bound using 3.5;
execute q_bound using null;
execute q_bound using -1;
execute q_bound using 3.5;
deallocate prepare q_bound;
-- the bound changes with the outer row, up and down, and is NULL for a = 4
select r.a, r.v, (select /*+ no_subquery_cache */ count (*) from c_num n where rownum <= r.a and mod (rownum + n.b, 2) = 0) c_up, (select /*+ no_subquery_cache */ count (*) from c_num n where rownum <= nullif (r.v, 7) and mod (rownum + n.b, 2) = 0) c_down from c_ref r order by r.a;
select r.a, r.v, (select /*+ no_subquery_cache */ count (*) from (select b, rownum rn from c_num) n where n.rn <= r.a and mod (n.rn + n.b, 2) = 0) c_up, (select /*+ no_subquery_cache */ count (*) from (select b, rownum rn from c_num) n where n.rn <= nullif (r.v, 7) and mod (n.rn + n.b, 2) = 0) c_down from c_ref r order by r.a;


evaluate 'Case 11: a mixed condition in a query with an analytic function is refused; result = errors, then a derived table gives 1, 2, 3, 5';
select id, count (*) over () c from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2);
select id, row_number () over (order by id) c from c_num where id <= 6 and rownum <= (select count (*) from c_ref r where r.a <= c_num.id);
select id, count (*) over () c from (select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) using index none) v order by id;


evaluate 'Case 12: a mixed condition beside LIMIT is refused; result = errors, then the first 3 rows of the derived table';
select id from c_num where mod (rownum, 2) = 1 or id = 2 limit 3;
delete from c_num where mod (rownum, 2) = 1 or id = 2 limit 3;
select id from (select id from c_num where mod (rownum, 2) = 1 or id = 2 using index none) v order by id limit 3;


evaluate 'Case 13: rewrites that would drop a row before it has its number; result = each statement gives the rows of the next one';
select r.a, n.id from c_ref r left join c_num n on n.id = r.a and n.b > 2 where rownum <= n.id or rownum = 1 order by r.a;
select a, id from (select r.a, n.id, rownum rn from c_ref r left join c_num n on n.id = r.a and n.b > 2) v where rn <= id or rn = 1 order by a;
select id from c_num where id <= 20 and ((a = 1 and rownum <= 2) or b = 3) using index none order by id;
select id from (select id, a, b, rownum rn from c_num where id <= 20 using index none) v where (a = 1 and rn <= 2) or b = 3 order by id;
select id from c_num where id <= 20 and rownum + b in (select r.a from c_ref r where r.v > 5) using index none order by id;
select id from (select id, b, rownum rn from c_num where id <= 20 using index none) v where rn + b in (select r.a from c_ref r where r.v > 5) order by id;
select id from c_num where id <= 20 and b >= rownum - 5 and b <= 3 using index none order by id;
select id from (select id, b, rownum rn from c_num where id <= 20 and b <= 3 using index none) v where b >= rn - 5 order by id;


evaluate 'Case 14: a number beside ORDER BY, a loose index scan and a constant ORDER BY; result = 10, 15, 20 twice, then 1 twice, then the 3 rows from 3 to 5, then the rows 1 and 5; an OR with an upper bound = 4 rows up to 5, 4 rows up to 8, then the rows 1, 2, 3, 5 and 1, 2, 3, 8 with 1 to 4';
-- the hint and the column of r give a plan that sorts c_num and keeps 3 rows below the join when WHERE has no ROWNUM
select /*+ recompile use_nl */ n.id, r.v from c_num n left join c_ref r on n.a = r.a where rownum > 5 order by n.b, n.id for orderby_num () <= 3;
select id, v from (select /*+ no_merge use_nl */ n.id, n.b, r.v, rownum rn from c_num n left join c_ref r on n.a = r.a) q where rn > 5 order by b, id limit 3;
select /*+ recompile index_ls */ distinct a from c_num where a > 0 and rownum <= 3 using index i_num;
select /*+ recompile no_index_ls */ distinct a from c_num where a > 0 and rownum <= 3 using index i_num;
select count (*), min (id), max (id) from (select /*+ recompile no_merge */ id from c_num where a = 1 and rownum > 2 order by a for orderby_num () <= 3) q;
-- the first comparison alone is an upper bound, the OR is not
select count (*), min (id), max (id) from (select /*+ recompile no_merge */ id from c_num where a = 1 and (rownum <= 1 or rownum > 4) order by a for orderby_num () <= 2) q;
select count (*), min (id), max (id) from (select /*+ recompile no_merge */ id from c_num where a = 1 and (rownum <= 3 or id = 5) order by a for orderby_num () <= 4) q;
select count (*), min (id), max (id) from (select /*+ recompile no_merge */ id from c_num where a = 1 and (rownum <= 3 or id = 8) and rownum <= 9 order by a for orderby_num () <= 4) q;
-- one counter for the number of the derived table and the one of the query would lose the last row
select id, rownum from (select id from c_num where a = 1 and (rownum <= 3 or id = 5) using index i_num) v where rownum <= 4 order by id;
select id, rownum from (select id from c_num where a = 1 and (rownum <= 3 or id = 8) and rownum <= 9 using index i_num) v where rownum <= 4 order by id;


evaluate 'Case 15: a derived table that numbers its rows below an analytic function; result = 3 rows with 3, twice';
select id, count (*) over () c from (select id from c_num where rownum <= 3 using index none) v order by id;
select id, count (*) over () c from (select /*+ no_merge */ id from c_num where rownum <= 3 using index none) v order by id;


evaluate 'Case 16: a hierarchical query with a number beside a column, LEVEL and SYS_CONNECT_BY_PATH; result = each statement gives the rows of the next one';
select id from c_num where mod (rownum, 2) = 1 or id = 2 start with id = 1 connect by prior id = id - 1 and id <= 6 order by id;
select id from (select id, rownum rn from (select id from c_num start with id = 1 connect by prior id = id - 1 and id <= 6) d) v where mod (rn, 2) = 1 or id = 2 order by id;
select id from c_num where rownum <= 3 or level = 5 start with id = 1 connect by prior id = id - 1 and id <= 6 order by id;
select id from (select id, l, rownum rn from (select id, level l from c_num start with id = 1 connect by prior id = id - 1 and id <= 6) d) v where rn <= 3 or l = 5 order by id;
select id from c_num where rownum <= length (sys_connect_by_path (id, '/')) - 3 start with id = 1 connect by prior id = id - 1 and id <= 6 order by id;
select id from (select id, p, rownum rn from (select id, sys_connect_by_path (id, '/') p from c_num start with id = 1 connect by prior id = id - 1 and id <= 6) d) v where rn <= length (p) - 3 order by id;


evaluate 'Case 17: a bound that reads ROWNUM in CASE, over an index; result = 4 rows up to 4, twice';
select count (*), max (id) from (select /*+ recompile no_merge */ id from c_num where a > 0 and rownum <= case when rownum < 5 then 10 else 3 end using index i_num) q;
select count (*), max (id) from (select /*+ no_merge */ id, rownum rn from c_num where a > 0 using index i_num) v where rn <= case when rn < 5 then 10 else 3 end;


evaluate 'Case 18: an OR of 451 operands with ROWNUM and an AND, more than max_recursion_sql_depth; result = 100, 100';
select count (*) from c_num where rownum = 1 or rownum = 2 or rownum = 3 or rownum = 4 or rownum = 5 or rownum = 6 or rownum = 7 or rownum = 8 or rownum = 9 or rownum = 10 or rownum = 11 or rownum = 12 or rownum = 13 or rownum = 14 or rownum = 15 or rownum = 16 or rownum = 17 or rownum = 18 or rownum = 19 or rownum = 20 or rownum = 21 or rownum = 22 or rownum = 23 or rownum = 24 or rownum = 25 or rownum = 26 or rownum = 27 or rownum = 28 or rownum = 29 or rownum = 30 or rownum = 31 or rownum = 32 or rownum = 33 or rownum = 34 or rownum = 35 or rownum = 36 or rownum = 37 or rownum = 38 or rownum = 39 or rownum = 40 or rownum = 41 or rownum = 42 or rownum = 43 or rownum = 44 or rownum = 45 or rownum = 46 or rownum = 47 or rownum = 48 or rownum = 49 or rownum = 50 or rownum = 51 or rownum = 52 or rownum = 53 or rownum = 54 or rownum = 55 or rownum = 56 or rownum = 57 or rownum = 58 or rownum = 59 or rownum = 60 or rownum = 61 or rownum = 62 or rownum = 63 or rownum = 64 or rownum = 65 or rownum = 66 or rownum = 67 or rownum = 68 or rownum = 69 or rownum = 70 or rownum = 71 or rownum = 72 or rownum = 73 or rownum = 74 or rownum = 75 or rownum = 76 or rownum = 77 or rownum = 78 or rownum = 79 or rownum = 80 or rownum = 81 or rownum = 82 or rownum = 83 or rownum = 84 or rownum = 85 or rownum = 86 or rownum = 87 or rownum = 88 or rownum = 89 or rownum = 90 or rownum = 91 or rownum = 92 or rownum = 93 or rownum = 94 or rownum = 95 or rownum = 96 or rownum = 97 or rownum = 98 or rownum = 99 or rownum = 100 or rownum = 101 or rownum = 102 or rownum = 103 or rownum = 104 or rownum = 105 or rownum = 106 or rownum = 107 or rownum = 108 or rownum = 109 or rownum = 110 or rownum = 111 or rownum = 112 or rownum = 113 or rownum = 114 or rownum = 115 or rownum = 116 or rownum = 117 or rownum = 118 or rownum = 119 or rownum = 120 or rownum = 121 or rownum = 122 or rownum = 123 or rownum = 124 or rownum = 125 or rownum = 126 or rownum = 127 or rownum = 128 or rownum = 129 or rownum = 130 or rownum = 131 or rownum = 132 or rownum = 133 or rownum = 134 or rownum = 135 or rownum = 136 or rownum = 137 or rownum = 138 or rownum = 139 or rownum = 140 or rownum = 141 or rownum = 142 or rownum = 143 or rownum = 144 or rownum = 145 or rownum = 146 or rownum = 147 or rownum = 148 or rownum = 149 or rownum = 150 or rownum = 151 or rownum = 152 or rownum = 153 or rownum = 154 or rownum = 155 or rownum = 156 or rownum = 157 or rownum = 158 or rownum = 159 or rownum = 160 or rownum = 161 or rownum = 162 or rownum = 163 or rownum = 164 or rownum = 165 or rownum = 166 or rownum = 167 or rownum = 168 or rownum = 169 or rownum = 170 or rownum = 171 or rownum = 172 or rownum = 173 or rownum = 174 or rownum = 175 or rownum = 176 or rownum = 177 or rownum = 178 or rownum = 179 or rownum = 180 or rownum = 181 or rownum = 182 or rownum = 183 or rownum = 184 or rownum = 185 or rownum = 186 or rownum = 187 or rownum = 188 or rownum = 189 or rownum = 190 or rownum = 191 or rownum = 192 or rownum = 193 or rownum = 194 or rownum = 195 or rownum = 196 or rownum = 197 or rownum = 198 or rownum = 199 or rownum = 200 or rownum = 201 or rownum = 202 or rownum = 203 or rownum = 204 or rownum = 205 or rownum = 206 or rownum = 207 or rownum = 208 or rownum = 209 or rownum = 210 or rownum = 211 or rownum = 212 or rownum = 213 or rownum = 214 or rownum = 215 or rownum = 216 or rownum = 217 or rownum = 218 or rownum = 219 or rownum = 220 or rownum = 221 or rownum = 222 or rownum = 223 or rownum = 224 or rownum = 225 or rownum = 226 or rownum = 227 or rownum = 228 or rownum = 229 or rownum = 230 or rownum = 231 or rownum = 232 or rownum = 233 or rownum = 234 or rownum = 235 or rownum = 236 or rownum = 237 or rownum = 238 or rownum = 239 or rownum = 240 or rownum = 241 or rownum = 242 or rownum = 243 or rownum = 244 or rownum = 245 or rownum = 246 or rownum = 247 or rownum = 248 or rownum = 249 or rownum = 250 or rownum = 251 or rownum = 252 or rownum = 253 or rownum = 254 or rownum = 255 or rownum = 256 or rownum = 257 or rownum = 258 or rownum = 259 or rownum = 260 or rownum = 261 or rownum = 262 or rownum = 263 or rownum = 264 or rownum = 265 or rownum = 266 or rownum = 267 or rownum = 268 or rownum = 269 or rownum = 270 or rownum = 271 or rownum = 272 or rownum = 273 or rownum = 274 or rownum = 275 or rownum = 276 or rownum = 277 or rownum = 278 or rownum = 279 or rownum = 280 or rownum = 281 or rownum = 282 or rownum = 283 or rownum = 284 or rownum = 285 or rownum = 286 or rownum = 287 or rownum = 288 or rownum = 289 or rownum = 290 or rownum = 291 or rownum = 292 or rownum = 293 or rownum = 294 or rownum = 295 or rownum = 296 or rownum = 297 or rownum = 298 or rownum = 299 or rownum = 300 or rownum = 301 or rownum = 302 or rownum = 303 or rownum = 304 or rownum = 305 or rownum = 306 or rownum = 307 or rownum = 308 or rownum = 309 or rownum = 310 or rownum = 311 or rownum = 312 or rownum = 313 or rownum = 314 or rownum = 315 or rownum = 316 or rownum = 317 or rownum = 318 or rownum = 319 or rownum = 320 or rownum = 321 or rownum = 322 or rownum = 323 or rownum = 324 or rownum = 325 or rownum = 326 or rownum = 327 or rownum = 328 or rownum = 329 or rownum = 330 or rownum = 331 or rownum = 332 or rownum = 333 or rownum = 334 or rownum = 335 or rownum = 336 or rownum = 337 or rownum = 338 or rownum = 339 or rownum = 340 or rownum = 341 or rownum = 342 or rownum = 343 or rownum = 344 or rownum = 345 or rownum = 346 or rownum = 347 or rownum = 348 or rownum = 349 or rownum = 350 or rownum = 351 or rownum = 352 or rownum = 353 or rownum = 354 or rownum = 355 or rownum = 356 or rownum = 357 or rownum = 358 or rownum = 359 or rownum = 360 or rownum = 361 or rownum = 362 or rownum = 363 or rownum = 364 or rownum = 365 or rownum = 366 or rownum = 367 or rownum = 368 or rownum = 369 or rownum = 370 or rownum = 371 or rownum = 372 or rownum = 373 or rownum = 374 or rownum = 375 or rownum = 376 or rownum = 377 or rownum = 378 or rownum = 379 or rownum = 380 or rownum = 381 or rownum = 382 or rownum = 383 or rownum = 384 or rownum = 385 or rownum = 386 or rownum = 387 or rownum = 388 or rownum = 389 or rownum = 390 or rownum = 391 or rownum = 392 or rownum = 393 or rownum = 394 or rownum = 395 or rownum = 396 or rownum = 397 or rownum = 398 or rownum = 399 or rownum = 400 or rownum = 401 or rownum = 402 or rownum = 403 or rownum = 404 or rownum = 405 or rownum = 406 or rownum = 407 or rownum = 408 or rownum = 409 or rownum = 410 or rownum = 411 or rownum = 412 or rownum = 413 or rownum = 414 or rownum = 415 or rownum = 416 or rownum = 417 or rownum = 418 or rownum = 419 or rownum = 420 or rownum = 421 or rownum = 422 or rownum = 423 or rownum = 424 or rownum = 425 or rownum = 426 or rownum = 427 or rownum = 428 or rownum = 429 or rownum = 430 or rownum = 431 or rownum = 432 or rownum = 433 or rownum = 434 or rownum = 435 or rownum = 436 or rownum = 437 or rownum = 438 or rownum = 439 or rownum = 440 or rownum = 441 or rownum = 442 or rownum = 443 or rownum = 444 or rownum = 445 or rownum = 446 or rownum = 447 or rownum = 448 or rownum = 449 or rownum = 450 or (rownum > 450 and rownum < 452);
select count (*) from c_num where rownum = 1 or rownum = 2 or rownum = 3 or rownum = 4 or rownum = 5 or rownum = 6 or rownum = 7 or rownum = 8 or rownum = 9 or rownum = 10 or rownum = 11 or rownum = 12 or rownum = 13 or rownum = 14 or rownum = 15 or rownum = 16 or rownum = 17 or rownum = 18 or rownum = 19 or rownum = 20 or rownum = 21 or rownum = 22 or rownum = 23 or rownum = 24 or rownum = 25 or rownum = 26 or rownum = 27 or rownum = 28 or rownum = 29 or rownum = 30 or rownum = 31 or rownum = 32 or rownum = 33 or rownum = 34 or rownum = 35 or rownum = 36 or rownum = 37 or rownum = 38 or rownum = 39 or rownum = 40 or rownum = 41 or rownum = 42 or rownum = 43 or rownum = 44 or rownum = 45 or rownum = 46 or rownum = 47 or rownum = 48 or rownum = 49 or rownum = 50 or rownum = 51 or rownum = 52 or rownum = 53 or rownum = 54 or rownum = 55 or rownum = 56 or rownum = 57 or rownum = 58 or rownum = 59 or rownum = 60 or rownum = 61 or rownum = 62 or rownum = 63 or rownum = 64 or rownum = 65 or rownum = 66 or rownum = 67 or rownum = 68 or rownum = 69 or rownum = 70 or rownum = 71 or rownum = 72 or rownum = 73 or rownum = 74 or rownum = 75 or rownum = 76 or rownum = 77 or rownum = 78 or rownum = 79 or rownum = 80 or rownum = 81 or rownum = 82 or rownum = 83 or rownum = 84 or rownum = 85 or rownum = 86 or rownum = 87 or rownum = 88 or rownum = 89 or rownum = 90 or rownum = 91 or rownum = 92 or rownum = 93 or rownum = 94 or rownum = 95 or rownum = 96 or rownum = 97 or rownum = 98 or rownum = 99 or rownum = 100 or rownum = 101 or rownum = 102 or rownum = 103 or rownum = 104 or rownum = 105 or rownum = 106 or rownum = 107 or rownum = 108 or rownum = 109 or rownum = 110 or rownum = 111 or rownum = 112 or rownum = 113 or rownum = 114 or rownum = 115 or rownum = 116 or rownum = 117 or rownum = 118 or rownum = 119 or rownum = 120 or rownum = 121 or rownum = 122 or rownum = 123 or rownum = 124 or rownum = 125 or rownum = 126 or rownum = 127 or rownum = 128 or rownum = 129 or rownum = 130 or rownum = 131 or rownum = 132 or rownum = 133 or rownum = 134 or rownum = 135 or rownum = 136 or rownum = 137 or rownum = 138 or rownum = 139 or rownum = 140 or rownum = 141 or rownum = 142 or rownum = 143 or rownum = 144 or rownum = 145 or rownum = 146 or rownum = 147 or rownum = 148 or rownum = 149 or rownum = 150 or rownum = 151 or rownum = 152 or rownum = 153 or rownum = 154 or rownum = 155 or rownum = 156 or rownum = 157 or rownum = 158 or rownum = 159 or rownum = 160 or rownum = 161 or rownum = 162 or rownum = 163 or rownum = 164 or rownum = 165 or rownum = 166 or rownum = 167 or rownum = 168 or rownum = 169 or rownum = 170 or rownum = 171 or rownum = 172 or rownum = 173 or rownum = 174 or rownum = 175 or rownum = 176 or rownum = 177 or rownum = 178 or rownum = 179 or rownum = 180 or rownum = 181 or rownum = 182 or rownum = 183 or rownum = 184 or rownum = 185 or rownum = 186 or rownum = 187 or rownum = 188 or rownum = 189 or rownum = 190 or rownum = 191 or rownum = 192 or rownum = 193 or rownum = 194 or rownum = 195 or rownum = 196 or rownum = 197 or rownum = 198 or rownum = 199 or rownum = 200 or rownum = 201 or rownum = 202 or rownum = 203 or rownum = 204 or rownum = 205 or rownum = 206 or rownum = 207 or rownum = 208 or rownum = 209 or rownum = 210 or rownum = 211 or rownum = 212 or rownum = 213 or rownum = 214 or rownum = 215 or rownum = 216 or rownum = 217 or rownum = 218 or rownum = 219 or rownum = 220 or rownum = 221 or rownum = 222 or rownum = 223 or rownum = 224 or rownum = 225 or rownum = 226 or rownum = 227 or rownum = 228 or rownum = 229 or rownum = 230 or rownum = 231 or rownum = 232 or rownum = 233 or rownum = 234 or rownum = 235 or rownum = 236 or rownum = 237 or rownum = 238 or rownum = 239 or rownum = 240 or rownum = 241 or rownum = 242 or rownum = 243 or rownum = 244 or rownum = 245 or rownum = 246 or rownum = 247 or rownum = 248 or rownum = 249 or rownum = 250 or rownum = 251 or rownum = 252 or rownum = 253 or rownum = 254 or rownum = 255 or rownum = 256 or rownum = 257 or rownum = 258 or rownum = 259 or rownum = 260 or rownum = 261 or rownum = 262 or rownum = 263 or rownum = 264 or rownum = 265 or rownum = 266 or rownum = 267 or rownum = 268 or rownum = 269 or rownum = 270 or rownum = 271 or rownum = 272 or rownum = 273 or rownum = 274 or rownum = 275 or rownum = 276 or rownum = 277 or rownum = 278 or rownum = 279 or rownum = 280 or rownum = 281 or rownum = 282 or rownum = 283 or rownum = 284 or rownum = 285 or rownum = 286 or rownum = 287 or rownum = 288 or rownum = 289 or rownum = 290 or rownum = 291 or rownum = 292 or rownum = 293 or rownum = 294 or rownum = 295 or rownum = 296 or rownum = 297 or rownum = 298 or rownum = 299 or rownum = 300 or rownum = 301 or rownum = 302 or rownum = 303 or rownum = 304 or rownum = 305 or rownum = 306 or rownum = 307 or rownum = 308 or rownum = 309 or rownum = 310 or rownum = 311 or rownum = 312 or rownum = 313 or rownum = 314 or rownum = 315 or rownum = 316 or rownum = 317 or rownum = 318 or rownum = 319 or rownum = 320 or rownum = 321 or rownum = 322 or rownum = 323 or rownum = 324 or rownum = 325 or rownum = 326 or rownum = 327 or rownum = 328 or rownum = 329 or rownum = 330 or rownum = 331 or rownum = 332 or rownum = 333 or rownum = 334 or rownum = 335 or rownum = 336 or rownum = 337 or rownum = 338 or rownum = 339 or rownum = 340 or rownum = 341 or rownum = 342 or rownum = 343 or rownum = 344 or rownum = 345 or rownum = 346 or rownum = 347 or rownum = 348 or rownum = 349 or rownum = 350 or rownum = 351 or rownum = 352 or rownum = 353 or rownum = 354 or rownum = 355 or rownum = 356 or rownum = 357 or rownum = 358 or rownum = 359 or rownum = 360 or rownum = 361 or rownum = 362 or rownum = 363 or rownum = 364 or rownum = 365 or rownum = 366 or rownum = 367 or rownum = 368 or rownum = 369 or rownum = 370 or rownum = 371 or rownum = 372 or rownum = 373 or rownum = 374 or rownum = 375 or rownum = 376 or rownum = 377 or rownum = 378 or rownum = 379 or rownum = 380 or rownum = 381 or rownum = 382 or rownum = 383 or rownum = 384 or rownum = 385 or rownum = 386 or rownum = 387 or rownum = 388 or rownum = 389 or rownum = 390 or rownum = 391 or rownum = 392 or rownum = 393 or rownum = 394 or rownum = 395 or rownum = 396 or rownum = 397 or rownum = 398 or rownum = 399 or rownum = 400 or rownum = 401 or rownum = 402 or rownum = 403 or rownum = 404 or rownum = 405 or rownum = 406 or rownum = 407 or rownum = 408 or rownum = 409 or rownum = 410 or rownum = 411 or rownum = 412 or rownum = 413 or rownum = 414 or rownum = 415 or rownum = 416 or rownum = 417 or rownum = 418 or rownum = 419 or rownum = 420 or rownum = 421 or rownum = 422 or rownum = 423 or rownum = 424 or rownum = 425 or rownum = 426 or rownum = 427 or rownum = 428 or rownum = 429 or rownum = 430 or rownum = 431 or rownum = 432 or rownum = 433 or rownum = 434 or rownum = 435 or rownum = 436 or rownum = 437 or rownum = 438 or rownum = 439 or rownum = 440 or rownum = 441 or rownum = 442 or rownum = 443 or rownum = 444 or rownum = 445 or rownum = 446 or rownum = 447 or rownum = 448 or rownum = 449 or rownum = 450 or (rownum > 450 and a = 1);


evaluate 'Case 19: (+) with an OR that holds ROWNUM and an AND; result = each statement gives the rows of the next one, then six errors';
-- the row 5 has no match in c_ref
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.b = r.a (+) and (n.id = 3 or (n.id = 5 and rownum = 5)) start with n.id = 1 connect by prior n.id = n.id - 1 and n.id <= 6 order by n.id;
select id, v from (select id, v, rownum rn from (select n.id, r.v from c_num n left join c_ref r on n.b = r.a start with n.id = 1 connect by prior n.id = n.id - 1 and n.id <= 6) d) q where id = 3 or (id = 5 and rn = 5) order by id;
-- a (+) inside the OR, with the number in a function
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where (n.b = r.a (+) and if (rownum <= 2, 1, 0) = 1) or (n.b = r.a (+) and if (rownum = 5, 1, 0) = 1) start with n.id = 1 connect by prior n.id = n.id - 1 and n.id <= 6 order by n.id;
select id, v from (select id, v, rownum rn from (select n.id, r.v from c_num n left join c_ref r on n.b = r.a start with n.id = 1 connect by prior n.id = n.id - 1 and n.id <= 6) d) q where rn <= 2 or rn = 5 order by id;
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.id <= 6 and ((n.b = r.a (+) and if (rownum <= 2, 1, 0) = 1) or (n.b = r.a (+) and if (rownum = 5, 1, 0) = 1)) using index n.none order by n.id;
select id, v from (select /*+ no_merge ordered use_nl */ n.id, r.v, rownum rn from c_num n left join c_ref r on n.b = r.a where n.id <= 6 using index n.none) q where rn <= 2 or rn = 5 order by id;
-- a (+) inside the OR beside ROWNUM and a column, and ON with ROWNUM
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where (n.b = r.a (+) and n.id = 3) or (n.b = r.a (+) and n.id = 5 and rownum = 5) start with n.id = 1 connect by prior n.id = n.id - 1 and n.id <= 6 order by n.id;
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.id <= 6 and ((n.b = r.a (+) and n.id = 3) or (n.b = r.a (+) and n.id = 5 and rownum = 5)) using index n.none order by n.id;
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.id <= 6 and (n.b = r.a (+) and r.v (+) >= rownum) using index n.none order by n.id;
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.id <= 6 and (n.b = r.a (+) and (n.id = 3 or (r.v (+) = 9 and rownum = 2))) using index n.none order by n.id;
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.b = r.a (+) and (n.id = 3 or (r.v (+) = 9 and rownum = 2)) start with n.id = 1 connect by prior n.id = n.id - 1 and n.id <= 6 order by n.id;
select /*+ recompile ordered use_nl */ n.id, r.v from c_num n, c_ref r where n.id <= 6 and (n.b = r.a (+) and (n.id = 3 or (r.v (+) = 9 and if (rownum = 2, 1, 0) = 1))) using index n.none order by n.id;


evaluate 'Case 20: a mixed condition with an analytic function only in ORDER BY is refused; result = twelve errors, then 1, 2, 3, 5 twice, then 3 rows, then 1 to 4 with 6 and 1 to 3 with 6';
select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id);
select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by 0 - row_number () over (order by id);
select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by case when rank () over (order by id) > 3 then 0 else 1 end, id;
select id, row_number () over (order by id) r from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by r;
select id, row_number () over (order by id) r from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by 2;
select id from c_num where id <= 6 and rownum <= (select count (*) from c_ref r where r.a <= c_num.id) order by count (*) over (partition by b), id;
select count (*) from (select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id)) v;
(select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id)) union all (select a from c_ref);
prepare q_order from 'select id from c_num where id <= ? and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id)';
create view v_num as select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id);
create table c_new as select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id);
insert into c_one select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) order by row_number () over (order by id);
-- the number is given in a derived table, then in a query whose only analytic function is in a subquery of ORDER BY
select id from (select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) using index none) v order by row_number () over (order by id);
select id from c_num where id <= 6 and (mod (rownum, 2) = 1 or id = 2) using index none order by (select max (x) from (select row_number () over (order by a) x from c_ref) q), id;
-- ROWNUM without a column is still permitted
select count (*) from (select /*+ no_merge */ id from c_num where rownum <= 3 order by row_number () over (order by id)) v;
-- LEVEL and ROWNUM of a subquery are no values of the row
select id, count (*) over () c from c_num where id <= 6 and rownum <= (select max (level) from c_sub start with pk = 1 connect by prior pk = pk - 1) using index none;
select id, count (*) over () c from c_num where id <= 6 and rownum <= (select max (case when rownum <= 3 then rownum else 0 end) from c_sub) using index none;


evaluate 'Case 21: a mixed condition in a hierarchical query with an analytic function is refused; result = seven errors, then 1, 2, 3, 5 with 1 to 4, then 2 and 3';
select id, row_number () over (order by id) r from c_num where mod (rownum, 2) = 1 or id = 2 start with id = 1 connect by prior id = id - 1 and id <= 6;
select id from c_num where mod (rownum, 2) = 1 or id = 2 start with id = 1 connect by prior id = id - 1 and id <= 6 order by row_number () over (order by id);
select id, count (*) over () c from c_num where case when id = 2 then 1 else mod (rownum, 2) end = 1 start with id = 1 connect by prior id = id - 1 and id <= 6;
select id, count (*) over () c from c_num where rownum <= 3 or level = 5 start with id = 1 connect by prior id = id - 1 and id <= 6;
select id, count (*) over () c from c_num where mod (rownum, 2) = 1 or connect_by_isleaf = 1 start with id = 1 connect by prior id = id - 1 and id <= 6;
select id, count (*) over () c from c_num where rownum <= length (sys_connect_by_path (id, '/')) - 3 start with id = 1 connect by prior id = id - 1 and id <= 6;
select id, count (*) over () c from c_num where mod (rownum, 2) = 1 or prior id = 1 start with id = 1 connect by prior id = id - 1 and id <= 6;
select id, row_number () over (order by id) r from (select id from c_num where mod (rownum, 2) = 1 or id = 2 start with id = 1 connect by prior id = id - 1 and id <= 6) v order by id;
-- ROWNUM and LEVEL in two conditions are still permitted
select id, count (*) over () c from c_num where rownum <= 2 and level > 1 start with id = 1 connect by prior id = id - 1 and id <= 6 order by id;


evaluate 'Case 22: an aggregate beside an analytic function; result = each statement gives the rows of the next one';
select b, count (*) c, row_number () over (order by b) r from c_num where id <= 20 and (mod (rownum, 2) = 1 or id = 2) group by b using index none order by b;
select b, count (*) c, row_number () over (order by b) r from (select id, b, rownum rn from c_num where id <= 20 using index none) v where mod (rn, 2) = 1 or id = 2 group by b order by b;
select b, count (*) c from c_num where id <= 20 and (mod (rownum, 2) = 1 or id = 2) group by b using index none order by row_number () over (order by b desc);
select b, count (*) c from (select id, b, rownum rn from c_num where id <= 20 using index none) v where mod (rn, 2) = 1 or id = 2 group by b order by b desc;
select b, count (*) c, row_number () over (order by b) r from c_num where case when level = 2 then 1 else mod (rownum, 2) end = 1 start with id = 1 connect by prior id = id - 1 and id <= 20 group by b order by b;
select b, count (*) c, row_number () over (order by b) r from (select b, l, rownum rn from (select b, level l from c_num start with id = 1 connect by prior id = id - 1 and id <= 20) d) v where case when l = 2 then 1 else mod (rn, 2) end = 1 group by b order by b;


evaluate 'Case 23: a mixed condition in an UPDATE with an analytic function is refused; result = two errors and unchanged rows, then the rows 1, 2, 3, 5 with 0';
create table c_upd (id int primary key, v int);
insert into c_upd select id, id from c_num where id <= 6;
update c_upd set v = 10 * count (*) over () where mod (rownum, 2) = 1 or id = 2;
update c_upd set v = 0 where mod (rownum, 2) = 1 or id = 2 order by row_number () over (order by id);
select id, v from c_upd order by id;
update c_upd set v = 0 where mod (rownum, 2) = 1 or id = 2 using index none;
select id, v from c_upd order by id;


evaluate 'Case 24: ROWNUM alone in IS NULL, IS NOT NULL and IFNULL; result = no row five times, then 1, 2, 3 twice';
select id from c_num where rownum is null;
select id, count (*) over () c from c_num where inst_num () is null;
select id from c_num where rownum is null start with id = 1 connect by prior id = id - 1 and id <= 6;
delete from c_upd where rownum is null;
select o.id from c_num o where o.id <= 6 and exists (select 1 from c_ref r where r.a = o.id and rownum is null);
select id from c_num where id <= 3 and rownum is not null order by id;
select id from c_num where ifnull (rownum, 0) <= 3 using index none order by id;


drop table c_one, c_many, c_sub, c_key, c_doc, c_num, c_ref, c_upd;
