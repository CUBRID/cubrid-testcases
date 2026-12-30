/**
 *  This test case verifies CBRD-29464: rows do not depend on NL memoize or on the subquery cache when a
 *  condition holds ROWNUM
 *
 *  NL memoize kept the inner rows of a key and replayed them although a condition on the inner scan read
 *  ROWNUM next to a column, so the query returned more rows than without memoize. Such a condition is refused
 *  now (CBRD-29021), because the scan cannot evaluate it. The key of the subquery cache missed a column of the
 *  outer query that only a ROWNUM or ORDERBY_NUM () condition of the subquery reads, so one outer row got the
 *  result of another. A set or a JSON document of the outer row that the subquery scans was missed too. The fix
 *  takes them into the key.
 *
 *  Cases 2 to 9 run each query with the feature and without it (memoize_memory_limit=0 or NO_SUBQUERY_CACHE),
 *  and the two results must match. MEMOIZE and SUBQUERY_CACHE in a trace show that the feature ran. CTP masks
 *  the digits of a trace.
 *
 *  Coverage:
 *    Case 1:  the queries of the issue and their variants are refused
 *    Case 2:  ROWNUM without a column keeps memoize
 *    Case 3:  ROWNUM of a correlated subquery on the inner scan keeps memoize
 *    Case 4:  EXISTS with ROWNUM and an outer column that only this condition reads
 *    Case 5:  a scalar subquery with the same condition, with a join, and in a derived table
 *    Case 6:  ORDERBY_NUM () and an outer column that only this condition reads
 *    Case 7:  a ROWNUM or ORDERBY_NUM () bound with an outer column that becomes the key limit of an index scan
 *    Case 8:  a subquery that reads a set or a JSON document of the outer row
 *    Case 9:  a subquery with ROWNUM and no outer column in the condition keeps the subquery cache
 */
drop table if exists c_one, c_many, c_sub, c_key, c_doc;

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
update statistics on c_one, c_many, c_sub, c_key, c_doc with fullscan;


evaluate 'Case 1: ROWNUM and a column of the join in one term are refused; result = errors';
select /*+ use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when i.nn >= 5 then rownum else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
select /*+ use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when i.nn >= (select count (*) from c_sub s where s.pk = i.pk) - 1 then rownum else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
select /*+ use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and (case when o.nn >= 5 then inst_num () else 0 end) <= 15 using index o.i_many_nu, i.i_many_nu;
select /*+ use_nl ordered */ count (*) from c_one z, c_many o, c_many i where z.nu = o.nu and o.nu = i.nu and i.pk <= (case when rownum <= 5 then 12 else 40 end) using index o.i_many_nu, i.i_many_nu;
select /*+ use_nl ordered */ count (*) from c_one z left join c_many i on z.nu = i.nu where (case when i.nn >= 5 then rownum else 0 end) <= 3;

set trace on;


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


drop table c_one, c_many, c_sub, c_key, c_doc;
