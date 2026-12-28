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
 *  Each query of Cases 9 to 12 and 14 is followed by a no_multi_range_opt twin that must return the same rows.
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

drop table if exists t_double, t_numeric, t_float;
drop table if exists chain_smallint, chain_int, chain_bigint, chain_numeric;
drop table if exists limit_outer, limit_inner, limit_duplicate;
drop table if exists t_char, t_char_long, t_varchar;
drop table if exists t_bigint_high, t_middle, t_bigint_low;
drop table if exists set_double, set_numeric, set_float;
drop table if exists json_string, json_number, json_decimal;
drop table if exists mro_outer, mro_inner;
drop table if exists double_first, double_middle, double_last;

-- tables that two or more cases share
create table t_double (ca double, cb int);
create table t_numeric (ca numeric(10,2), cb int);
create table t_float (ca float, cb int);
insert into t_double values (0.1, 1), (1.5, 2), (2.3, 3);
insert into t_float values (0.1, 1), (1.5, 2), (2.3, 3);
insert into t_numeric select rownum / 100.0, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_numeric on t_numeric (ca);

create table chain_smallint (ca smallint, cb int);
create table chain_bigint (ca bigint, cb int);
insert into chain_smallint values (1, 1), (2, 2), (3, 3);
insert into chain_bigint values (1, 1), (2, 2), (4, 4);
update statistics on chain_smallint, chain_bigint;

create table limit_outer (ca int, cb int, cc int);
create table limit_inner (ca double primary key);
insert into limit_outer values (1, 1, 1), (1, 2, 2), (1, 3, 3), (2, 4, 4), (2, 5, 5);
insert into limit_outer select mod(rownum, 50) + 10, rownum, rownum + 100 from db_class a, db_class b, db_class c limit 5000;
insert into limit_inner values (3), (4), (5);
create index i_limit_outer on limit_outer (ca, cb, cc);
-- the key has duplicates: a unique one can turn the EXISTS into an inner join, which does not take the same path
create table limit_duplicate (ca int);
insert into limit_duplicate values (3), (3), (4), (5);
create index i_limit_duplicate on limit_duplicate (ca);
update statistics on limit_outer, limit_inner, limit_duplicate;


evaluate 'Case 1: three written comparisons before UPDATE STATISTICS; result = 1 row';
-- this case needs the plan made without statistics: Case 2 updates the statistics of these tables
select a.cb, b.ca, c.cb from t_double a, t_numeric b, t_float c where a.ca = b.ca and b.ca = c.ca and a.ca = c.ca order by a.cb, b.ca, c.cb;


evaluate 'Case 2: a chain of DOUBLE, NUMERIC and FLOAT; result = 3 rows';
update statistics on t_double, t_numeric, t_float;

select a.cb, b.ca, c.cb from t_double a, t_numeric b, t_float c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.ca, c.cb;


evaluate 'Case 3: UPDATE with the join of Case 2; result = 101, 102, 103';
-- the plan uses the statistics that Case 2 updated
update t_double a, t_numeric b, t_float c set a.cb = a.cb + 100 where a.ca = b.ca and b.ca = c.ca;
select ca, cb from t_double order by ca, cb;


evaluate 'Case 4: a chain of CHAR, CHAR and VARCHAR; result = 2 rows';
create table t_char (ca char(5), cb int);
create table t_char_long (ca char(10), cb int);
create table t_varchar (ca varchar(10), cb int);
insert into t_char values ('k1', 1), ('k2', 2);
insert into t_varchar values ('k1        ', 1), ('k2        ', 2);
insert into t_char_long select 'k' || rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_char_long on t_char_long (ca);
update statistics on t_char, t_char_long, t_varchar;

select a.cb, b.cb, c.cb from t_char a, t_char_long b, t_varchar c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


evaluate 'Case 5: a chain of BIGINT, DOUBLE and BIGINT; result = 2 rows';
-- 9007199254740993 is 2^53 + 1, the first integer that a DOUBLE cannot hold
create table t_bigint_high (ca bigint, cb int);
create table t_middle (ca double, cb int);
create table t_bigint_low (ca bigint, cb int);
insert into t_bigint_high values (9007199254740993, 1), (7, 2);
insert into t_bigint_low values (9007199254740992, 1), (7, 2);
insert into t_middle select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
insert into t_middle values (9007199254740992, 0);
create index i_middle on t_middle (ca);
update statistics on t_bigint_high, t_middle, t_bigint_low;

select a.cb, b.cb, c.cb from t_bigint_high a, t_middle b, t_bigint_low c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


evaluate 'Case 6: a chain of SET columns with different element types; result = 2 rows';
create table set_double (ca set(double), cb int);
create table set_numeric (ca set(numeric(10,2)), cb int);
create table set_float (ca set(float), cb int);
insert into set_double values ({0.1}, 1), ({1.5}, 2);
insert into set_float values ({0.1}, 1), ({1.5}, 2);
insert into set_numeric select {rownum / 100.0}, rownum from db_class a, db_class b, db_class c limit 1000;
update statistics on set_double, set_numeric, set_float;

select a.cb, b.cb, c.cb from set_double a, set_numeric b, set_float c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


evaluate 'Case 7: a chain of SMALLINT, INT and BIGINT joins the two small tables first; result = 2 rows';
create table chain_int (ca int, cb int);
insert into chain_int select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_chain_int on chain_int (ca);
update statistics on chain_int;

--@queryplan
select a.cb, b.cb, c.cb from chain_smallint a, chain_int b, chain_bigint c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


evaluate 'Case 8: a chain of JSON columns with different value types; result = 1 row';
create table json_string (ca json);
create table json_number (ca json);
create table json_decimal (ca json);
insert into json_string values ('"1"');
insert into json_number values ('1');
insert into json_decimal values ('"1.0"');

select a.ca, b.ca, c.ca from json_string a, json_decimal c, json_number b where a.ca = b.ca and b.ca = c.ca;


evaluate 'Case 9: ORDER BY LIMIT on the outer table of an INT = DOUBLE join; result = 2 rows';
select a.cb from limit_outer a, limit_inner b where a.cc = b.ca and a.ca in (1, 2) order by a.cb limit 2;
select /*+ no_multi_range_opt */ a.cb from limit_outer a, limit_inner b where a.cc = b.ca and a.ca in (1, 2) order by a.cb limit 2;


evaluate 'Case 10: ORDER BY LIMIT with an expression in the join comparison; result = 2 rows';
select a.cb from limit_outer a, limit_inner b where a.cc + 0 = b.ca and a.ca in (1, 2) order by a.cb limit 2;
select /*+ no_multi_range_opt */ a.cb from limit_outer a, limit_inner b where a.cc + 0 = b.ca and a.ca in (1, 2) order by a.cb limit 2;


evaluate 'Case 11: ORDER BY LIMIT with EXISTS; result = 2 rows';
select a.cb from limit_outer a where a.ca in (1, 2) and exists (select 1 from limit_duplicate b where b.ca = a.cc) order by a.cb limit 2;
select /*+ no_multi_range_opt */ a.cb from limit_outer a where a.ca in (1, 2) and exists (select 1 from limit_duplicate b where b.ca = a.cc) order by a.cb limit 2;


evaluate 'Case 12: ORDER BY LIMIT with NOT EXISTS; result = 2 rows';
select a.cb from limit_outer a where a.ca in (1, 2) and not exists (select 1 from limit_duplicate b where b.ca = a.cc) order by a.cb desc limit 2;
select /*+ no_multi_range_opt */ a.cb from limit_outer a where a.ca in (1, 2) and not exists (select 1 from limit_duplicate b where b.ca = a.cc) order by a.cb desc limit 2;


evaluate 'Case 13: a chain of SMALLINT, NUMERIC and BIGINT joins the two small tables first; result = 2 rows';
create table chain_numeric (ca numeric(10,0), cb int);
insert into chain_numeric select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_chain_numeric on chain_numeric (ca);
update statistics on chain_numeric;

--@queryplan
select a.cb, b.cb, c.cb from chain_smallint a, chain_numeric b, chain_bigint c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


evaluate 'Case 14: ORDER BY LIMIT with the join column before the sort column in the index keeps multi_range_opt; result = 2 rows';
create table mro_outer (ca int, cb int, cc int);
create table mro_inner (ca int primary key);
insert into mro_outer select mod(rownum, 5), rownum, mod(rownum, 7) from db_class a, db_class b, db_class c limit 5000;
insert into mro_inner select rownum from db_class a, db_class b, db_class c limit 5000;
create index i_mro_outer on mro_outer (ca, cc, cb);
update statistics on mro_outer, mro_inner;

-- cc = 3 by a subquery: with a constant the join comparison becomes a dummy join term
--@queryplan
select a.cb from mro_outer a, mro_inner b where a.cc = b.ca and a.ca in (1, 2) and a.cc = (select min(ca) + 2 from mro_inner) order by a.cb limit 2;
select /*+ no_multi_range_opt */ a.cb from mro_outer a, mro_inner b where a.cc = b.ca and a.ca in (1, 2) and a.cc = (select min(ca) + 2 from mro_inner) order by a.cb limit 2;


evaluate 'Case 15: a chain of DOUBLE columns joins the two small tables first; result = 2 rows';
create table double_first (ca double, cb int);
create table double_middle (ca double, cb int);
create table double_last (ca double, cb int);
insert into double_first values (1, 1), (2, 2), (3, 3);
insert into double_last values (1, 1), (2, 2), (4, 4);
insert into double_middle select rownum, rownum from db_class a, db_class b, db_class c limit 5000;
create index i_double_middle on double_middle (ca);
update statistics on double_first, double_middle, double_last;

--@queryplan
select a.cb, b.cb, c.cb from double_first a, double_middle b, double_last c where a.ca = b.ca and b.ca = c.ca order by a.cb, b.cb, c.cb;


drop table t_double, t_numeric, t_float;
drop table chain_smallint, chain_int, chain_bigint, chain_numeric;
drop table limit_outer, limit_inner, limit_duplicate;
drop table t_char, t_char_long, t_varchar;
drop table t_bigint_high, t_middle, t_bigint_low;
drop table set_double, set_numeric, set_float;
drop table json_string, json_number, json_decimal;
drop table mro_outer, mro_inner;
drop table double_first, double_middle, double_last;
