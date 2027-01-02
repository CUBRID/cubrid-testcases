/**
 *  This test case verifies CBRD-29553: COLLATE on the result of an aggregate or analytic function of an ENUM column returned a broken string
 *
 *  Type checking turns COLLATE on an ENUM into a CAST to a string. The XASL left that CAST out unless its argument
 *  was a column or a CAST, so the ENUM value that a function returned was read as a string: a debug server stopped at
 *  an assert and a release server returned a broken string. The CAST stays now for every ENUM argument that COLLATE
 *  turns into a string. A comparison with COLLATE keeps the ENUM type of its operand, and that CAST only labels the
 *  value as before.
 *
 *  Coverage:
 *    Case 1: MAX and MIN of an ENUM column with COLLATE return the string of the element
 *    Case 2: analytic functions of an ENUM column with COLLATE
 *    Case 3: a function over the collated result, and a comparison in HAVING that the collation decides
 *    Case 4: CREATE TABLE AS SELECT and INSERT SELECT store the string
 *    Case 5: a NULL result stays NULL
 *    Case 6: the forms that were right return the same values
 *    Case 7: a comparison with COLLATE over an ENUM operand and a constant that is no element returns rows as before
 *    Case 8: two COLLATEs on an ENUM, one of them in a view, store the string of the element
 *    Case 9: COLLATE on a CAST to ENUM is the key of an index
 */

drop view if exists v_en_coll;
drop table if exists t_en_coll, t_en_ctas, t_en_two, t_en_key;
create table t_en_coll (id int, e enum ('x', 'y'));
insert into t_en_coll values (1, 'x'), (2, 'y');


evaluate 'Case 1: MAX and MIN with COLLATE: y, x';
select max (e) collate utf8_en_ci as mx, min (e) collate utf8_en_ci as mn from t_en_coll;


evaluate 'Case 2: analytic functions with COLLATE';
select id, lag (e) over (order by id) collate utf8_en_ci as lg, max (e) over () collate utf8_en_ci as mx, first_value (e) over (order by id) collate utf8_en_ci as fv from t_en_coll order by id;


evaluate 'Case 3: length of the collated result is 1, and Y equals y in utf8_en_ci';
select length (max (e) collate utf8_en_ci) as len from t_en_coll;
select max (e) as mx from t_en_coll having max (e) collate utf8_en_ci = 'Y';
select max (e) as mx from t_en_coll having max (e) collate utf8_bin = 'Y';


evaluate 'Case 4: CREATE TABLE AS SELECT and INSERT SELECT';
create table t_en_ctas as select max (e) collate utf8_en_ci as mx from t_en_coll;
insert into t_en_ctas select min (e) collate utf8_en_ci from t_en_coll;
select mx, length (mx) as len from t_en_ctas order by mx;
drop table t_en_ctas;


evaluate 'Case 5: a NULL result stays NULL';
select max (e) collate utf8_en_ci as mx from t_en_coll where id > 9;


evaluate 'Case 6: the forms that were right';
select cast (max (e) as varchar) collate utf8_en_ci as c1, max (e collate utf8_en_ci) as c2 from t_en_coll;
select id, e collate utf8_en_ci as c1, coalesce (e, e) collate utf8_en_ci as c2, nvl (e, 'x') collate utf8_en_ci as c3 from t_en_coll order by id;
select mx collate utf8_en_ci as c1 from (select max (e) as mx from t_en_coll) d;


evaluate 'Case 7: a comparison with COLLATE and a constant that is no element; result = no row, then id = 1, 2, then id = 1, then no row';
select id from t_en_coll where (e = 'q') collate utf8_en_ci order by id;
select id from t_en_coll where (e <> 'q') collate utf8_en_ci order by id;
select id from t_en_coll where (e in ('q', 'x')) collate utf8_en_ci order by id;
select max (e) as mx from t_en_coll having (max (e) = 'q') collate utf8_en_ci;
select id, max (e) collate utf8_en_ci as mx from t_en_coll group by id order by id;


evaluate 'Case 8: two COLLATEs on an ENUM; result = x and y with length 1, then y with length 1';
create view v_en_coll as select id, e collate utf8_en_ci as c from t_en_coll;
create table t_en_two (id int, c varchar (10) collate utf8_bin);
insert into t_en_two select id, c collate utf8_bin from v_en_coll;
select id, c, length (c) as len from t_en_two order by id;
drop table t_en_two;
create table t_en_two as select (max (e) collate utf8_en_ci) collate utf8_bin as c from t_en_coll;
select c, length (c) as len from t_en_two;


evaluate 'Case 9: COLLATE on a CAST to ENUM as the key of an index; result = 1 x, 2 y';
create table t_en_key (s varchar (10));
create index i_en_key on t_en_key (s);
insert into t_en_key values ('x'), ('y');
select /*+ ordered */ o.id, i.s from t_en_coll o, t_en_key i where i.s = cast (o.e as enum ('x', 'y')) collate utf8_bin using index i_en_key (+) order by o.id;


drop view if exists v_en_coll;
drop table if exists t_en_coll, t_en_ctas, t_en_two, t_en_key;
