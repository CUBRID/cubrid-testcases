/**
 *  This test case verifies CBRD-28220: CREATE OR REPLACE VIEW over an existing view crashes the client
 *  when the new query has a NULL-typed column
 *
 *  A view column derived from a NULL literal or a NULL-typed expression is typed VARCHAR without a data type node.
 *  Replacing an existing view (CREATE OR REPLACE VIEW, ALTER VIEW ... AS) applies the collation of the old view
 *  to each new string column, and that step read the missing data type node and crashed the client (CAS).
 *  The fix leaves such a column with the default domain, the same as when the view is first created.
 *
 *  Coverage:
 *    Case 1:  a NULL literal replaces a NULL column
 *    Case 2:  a scalar subquery folded to empty replaces an integer column
 *    Case 3:  a NULL literal replaces a string column
 *    Case 4:  a view with an explicit column list
 *    Case 5:  a UNION ALL of NULL literals
 *    Case 6:  a view over a table, with one column replaced by NULL
 *    Case 7:  a view replaced twice, the first one with a collated column
 *    Case 8:  NULL-typed expressions replace an integer column
 *    Case 9:  ALTER VIEW ... AS with a NULL literal and a NULL-typed expression
 *    Case 10: the replaced columns get the domain of a newly created view
 */

drop view if exists v0, v1, v2, v3, v4, v5, v6, v7, v8, v9;
drop table if exists t_base;

create table t_base (a int, s varchar(10));
insert into t_base values (1, 'a'), (2, 'b');

evaluate 'Case 1: a NULL literal replaces a NULL column';
create view v1 as select null m from db_root;
create or replace view v1 as select null m from db_root;
select * from v1;

evaluate 'Case 2: a scalar subquery folded to empty replaces an integer column';
create view v2 as select 1 m from db_root;
create or replace view v2 as select (select a from t_base where 1 = 0) m from db_root;
-- only the row count is printed: the value of m is the subject of CBRD-28224
select count(*) from v2;

evaluate 'Case 3: a NULL literal replaces a string column';
create view v3 as select 'abc' m from db_root;
create or replace view v3 as select null m from db_root;
select * from v3;

evaluate 'Case 4: a view with an explicit column list';
create view v4 (m, n) as select 1, 2 from db_root;
create or replace view v4 (m, n) as select null, 'x' from db_root;
select * from v4;

evaluate 'Case 5: a UNION ALL of NULL literals';
create view v5 as select null m from db_root;
create or replace view v5 as select null m from db_root union all select null from db_root;
select * from v5;

evaluate 'Case 6: a view over a table, with one column replaced by NULL';
create view v6 as select a, s from t_base;
create or replace view v6 as select a, null s from t_base;
select * from v6 order by a;

evaluate 'Case 7: a view replaced twice, the first one with a collated column';
create view v7 as select 'x' collate utf8_bin m from db_root;
create or replace view v7 as select null m from db_root;
create or replace view v7 as select null m, null n from db_root;
select * from v7;

evaluate 'Case 8: NULL-typed expressions replace an integer column';
create view v8 as select 1 m from db_root;
create or replace view v8 as select concat(null, null) m from db_root;
select * from v8;
create or replace view v8 as select nvl(null, null) m, null + null n from db_root;
select * from v8;
create or replace view v8 as select case when 1 = 1 then null end m from db_root;
select * from v8;

evaluate 'Case 9: ALTER VIEW ... AS with a NULL literal and a NULL-typed expression';
create view v9 as select 1 m from db_root;
alter view v9 as select null m from db_root;
select * from v9;
alter view v9 as select concat(null, null) m from db_root;
select * from v9;

evaluate 'Case 10: the replaced columns get the domain of a newly created view';
-- v0 is only created, never replaced
create view v0 as select null m from db_root;
select class_name, attr_name, data_type, prec, charset, collation from db_attribute
where class_name in ('v0', 'v1', 'v2', 'v3', 'v4', 'v5', 'v6', 'v7', 'v8', 'v9') order by class_name, def_order;

drop view v0, v1, v2, v3, v4, v5, v6, v7, v8, v9;
drop table t_base;
