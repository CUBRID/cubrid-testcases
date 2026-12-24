/**
 *  This test case verifies CBRD-29294: Chained equalities over mixed column types, and MRO with expression or
 *  EXISTS join keys, return wrong rows
 *
 *  For a.ca = b.ca and b.ca = c.ca the optimizer put the three columns into one equivalence class whatever their
 *  types were. It then used a.ca = c.ca in place of a comparison of the query, although the two types on its sides
 *  convert in their own way and can differ. Columns now share a class only when their types compare in one value space.
 *  In Cases 1 to 7, 13 and 15 the middle table is large and the other two are small, so that joining the small ones
 *  first is cheaper.
 *  Multiple Key Ranges Optimization (MRO) of ORDER BY ... LIMIT keeps only the first rows of the outer table. To find
 *  the comparisons that drop such rows later, it looked only at the classes and at the terms left at the join node, and
 *  now looks at every comparison of the query.
 *
 *  Coverage:
 *    Case 1:  three written comparisons before UPDATE STATISTICS keep only the row that meets all of them
 *    Case 2:  a chain of DOUBLE, NUMERIC and FLOAT returns every row that meets the two written comparisons
 *    Case 3:  UPDATE with the join of Case 2 updates the same rows
 *    Case 4:  a chain of CHAR, CHAR and VARCHAR returns every row that meets the two written comparisons
 *    Case 5:  a chain of BIGINT, DOUBLE and BIGINT returns every row that meets the two written comparisons
 *    Case 6:  a chain of SET columns with different element types returns every row that meets the two comparisons
 *    Case 7:  a chain of SMALLINT, INT and BIGINT still joins the two small tables first, by the derived comparison
 *    Case 8:  a chain of JSON columns, whose values differ in type themselves, returns every row that meets the two
 *             written comparisons
 *    Case 9:  ORDER BY ... LIMIT on the outer table of an INT = DOUBLE join does not cut the rows before the join
 *    Case 10: the same as Case 9 when the comparison has an expression on the outer table
 *    Case 11: the same as Case 9 for EXISTS, with INT columns only
 *    Case 12: the same as Case 9 for NOT EXISTS, with INT columns only
 *    Case 13: a chain of SMALLINT, NUMERIC and BIGINT still joins the two small tables first, by the derived comparison
 *    Case 14: ORDER BY ... LIMIT still uses MRO (multi_range_opt in the plan) when the join column is a key column
 *             before the sort column
 *    Case 15: a chain of DOUBLE columns still joins the two small tables first, by the derived comparison
 */

drop table if exists t_dbl, t_num, t_flt;
drop table if exists t_chr, t_pad, t_vch;
drop table if exists t_big, t_mid, t_low;
drop table if exists s_dbl, s_num, s_flt;
drop table if exists w_sml, w_int, w_big;
drop table if exists j_str, j_int, j_dec;
drop table if exists m_out, m_inn, m_dup;
drop table if exists w_num;
drop table if exists k_out, k_inn;
drop table if exists d_one, d_mid, d_two;

create table t_dbl (ca double, cb int);
create table t_num (ca numeric(10,2), cb int);
create table t_flt (ca float, cb int);
insert into t_dbl values (0.1, 1), (1.5, 2), (2.3, 3);
insert into t_flt values (0.1, 1), (1.5, 2), (2.3, 3);
insert into t_num select rownum / 100.0, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_num on t_num (ca);


-- this case needs the plan made without statistics: it runs before the UPDATE STATISTICS below
evaluate 'Case 1: three written comparisons before UPDATE STATISTICS; result = 1 row';
select a.cb, b.ca, c.cb from t_dbl a, t_num b, t_flt c where a.ca = b.ca and b.ca = c.ca and a.ca = c.ca order by a.cb, b.ca, c.cb;


update statistics on t_dbl, t_num, t_flt;

evaluate 'Case 2: a chain of DOUBLE, NUMERIC and FLOAT; result = 3 rows';
select a.cb, b.ca, c.cb from t_dbl a, t_num b, t_flt c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.ca, c.cb;


evaluate 'Case 3: UPDATE with the join of Case 2; result = 101, 102, 103';
update t_dbl a, t_num b, t_flt c set a.cb = a.cb + 100 where a.ca = b.ca and b.ca = c.ca;
select ca, cb from t_dbl order by ca, cb;


create table t_chr (ca char(5), cb int);
create table t_pad (ca char(10), cb int);
create table t_vch (ca varchar(10), cb int);
insert into t_chr values ('k1', 1), ('k2', 2);
insert into t_vch values ('k1        ', 1), ('k2        ', 2);
insert into t_pad select 'k' || rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_pad on t_pad (ca);
update statistics on t_chr, t_pad, t_vch;

evaluate 'Case 4: a chain of CHAR, CHAR and VARCHAR; result = 2 rows';
select a.cb, b.cb, c.cb from t_chr a, t_pad b, t_vch c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


-- 9007199254740993 is 2^53 + 1, the first integer that a DOUBLE cannot hold
create table t_big (ca bigint, cb int);
create table t_mid (ca double, cb int);
create table t_low (ca bigint, cb int);
insert into t_big values (9007199254740993, 1), (7, 2);
insert into t_low values (9007199254740992, 1), (7, 2);
insert into t_mid select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
insert into t_mid values (9007199254740992, 0);
create index i_mid on t_mid (ca);
update statistics on t_big, t_mid, t_low;

evaluate 'Case 5: a chain of BIGINT, DOUBLE and BIGINT; result = 2 rows';
select a.cb, b.cb, c.cb from t_big a, t_mid b, t_low c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


create table s_dbl (ca set(double), cb int);
create table s_num (ca set(numeric(10,2)), cb int);
create table s_flt (ca set(float), cb int);
insert into s_dbl values ({0.1}, 1), ({1.5}, 2);
insert into s_flt values ({0.1}, 1), ({1.5}, 2);
insert into s_num select {rownum / 100.0}, rownum from db_class a, db_class b, db_class c limit 1000;
update statistics on s_dbl, s_num, s_flt;

evaluate 'Case 6: a chain of SET columns with different element types; result = 2 rows';
select a.cb, b.cb, c.cb from s_dbl a, s_num b, s_flt c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


create table w_sml (ca smallint, cb int);
create table w_int (ca int, cb int);
create table w_big (ca bigint, cb int);
insert into w_sml values (1, 1), (2, 2), (3, 3);
insert into w_big values (1, 1), (2, 2), (4, 4);
insert into w_int select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_int on w_int (ca);
update statistics on w_sml, w_int, w_big;

evaluate 'Case 7: a chain of SMALLINT, INT and BIGINT joins the two small tables first; result = 2 rows';
--@queryplan
select a.cb, b.cb, c.cb from w_sml a, w_int b, w_big c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


create table j_str (ca json);
create table j_int (ca json);
create table j_dec (ca json);
insert into j_str values ('"1"');
insert into j_int values ('1');
insert into j_dec values ('"1.0"');

evaluate 'Case 8: a chain of JSON columns with different value types; result = 1 row';
select a.ca, b.ca, c.ca from j_str a, j_dec c, j_int b where a.ca = b.ca and b.ca = c.ca;


create table m_out (ca int, cb int, cc int);
create table m_inn (ca double primary key);
insert into m_out values (1, 1, 1), (1, 2, 2), (1, 3, 3), (2, 4, 4), (2, 5, 5);
insert into m_out select mod(rownum, 50) + 10, rownum, rownum + 100 from db_class a, db_class b, db_class c limit 5000;
insert into m_inn values (3), (4), (5);
create index i_out on m_out (ca, cb, cc);
update statistics on m_out, m_inn;

evaluate 'Case 9: ORDER BY LIMIT on the outer table of an INT = DOUBLE join; result = 2 rows';
select a.ca, a.cb from m_out a, m_inn b where a.cc = b.ca and a.ca in (1, 2) order by a.cb limit 2;


evaluate 'Case 10: ORDER BY LIMIT with an expression in the join comparison; result = 2 rows';
select a.ca, a.cb from m_out a, m_inn b where a.cc + 0 = b.ca and a.ca in (1, 2) order by a.cb limit 2;


-- the key has duplicates: a unique one can turn the EXISTS into an inner join, which does not take the same path
create table m_dup (ca int);
insert into m_dup values (3), (3), (4), (5);
create index i_dup on m_dup (ca);
update statistics on m_dup;

evaluate 'Case 11: ORDER BY LIMIT with EXISTS; result = 2 rows';
select a.ca, a.cb from m_out a where a.ca in (1, 2) and exists (select 1 from m_dup b where b.ca = a.cc) order by a.cb limit 2;


evaluate 'Case 12: ORDER BY LIMIT with NOT EXISTS; result = 2 rows';
select a.ca, a.cb from m_out a where a.ca in (1, 2) and not exists (select 1 from m_dup b where b.ca = a.cc) order by a.cb desc limit 2;


create table w_num (ca numeric(10,0), cb int);
insert into w_num select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_wnum on w_num (ca);
update statistics on w_num;

evaluate 'Case 13: a chain of SMALLINT, NUMERIC and BIGINT joins the two small tables first; result = 2 rows';
--@queryplan
select a.cb, b.cb, c.cb from w_sml a, w_num b, w_big c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


create table k_out (ca int, cb int, cc int);
create table k_inn (ca int primary key);
insert into k_out select mod(rownum, 5), rownum, mod(rownum, 7) from db_class a, db_class b, db_class c limit 5000;
insert into k_inn select rownum from db_class a, db_class b, db_class c limit 5000;
create index i_kout on k_out (ca, cc, cb);
update statistics on k_out, k_inn;

evaluate 'Case 14: ORDER BY LIMIT with the join column before the sort column in the index keeps multi_range_opt; result = 2 rows';
-- cc = 3 by a subquery: with a constant the join comparison becomes a dummy join term
--@queryplan
select a.ca, a.cb from k_out a, k_inn b where a.cc = b.ca and a.ca in (1, 2) and a.cc = (select min(ca) + 2 from k_inn) order by a.cb limit 2;


create table d_one (ca double, cb int);
create table d_mid (ca double, cb int);
create table d_two (ca double, cb int);
insert into d_one values (1, 1), (2, 2), (3, 3);
insert into d_two values (1, 1), (2, 2), (4, 4);
insert into d_mid select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_dmid on d_mid (ca);
update statistics on d_one, d_mid, d_two;

evaluate 'Case 15: a chain of DOUBLE columns joins the two small tables first; result = 2 rows';
--@queryplan
select a.cb, b.cb, c.cb from d_one a, d_mid b, d_two c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


drop table t_dbl, t_num, t_flt;
drop table t_chr, t_pad, t_vch;
drop table t_big, t_mid, t_low;
drop table s_dbl, s_num, s_flt;
drop table w_sml, w_int, w_big;
drop table j_str, j_int, j_dec;
drop table m_out, m_inn, m_dup;
drop table w_num;
drop table k_out, k_inn;
drop table d_one, d_mid, d_two;
