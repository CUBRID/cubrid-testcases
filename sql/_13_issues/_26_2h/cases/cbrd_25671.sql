/**
 *  This test case verifies CBRD-25671: the column DEFAULT specification at CREATE TABLE
 *
 *  A DEFAULT with the hierarchical query pseudo-columns LEVEL, CONNECT_BY_ISLEAF or
 *  CONNECT_BY_ISCYCLE was accepted, and the column got NULL as its DEFAULT, because the
 *  DDL evaluates a DEFAULT on the client, where these pseudo-columns give NULL.
 *  The fix refuses them in every DEFAULT, and the cases check after each refusal that
 *  the catalog did not change. The stored functions of the issue are checked by the TC
 *  of CBRD-25672 in sql/_05_plcsql.
 *
 *  Coverage:
 *    Case 1:  CREATE TABLE refuses DEFAULT LEVEL, CONNECT_BY_ISLEAF and CONNECT_BY_ISCYCLE
 *    Case 2:  a pseudo-column in parentheses or inside an expression is refused as well
 *    Case 3:  ALTER TABLE ADD, MODIFY, CHANGE and ALTER COLUMN SET DEFAULT refuse it
 *    Case 4:  CREATE TABLE AS SELECT, a view column and ALTER TABLE ADD CLASS ATTRIBUTE refuse it
 *    Case 5:  a parameter of a PL/CSQL or Java stored procedure refuses it as its DEFAULT
 *    Case 6:  other DEFAULTs are still accepted, a string literal level among them
 */

drop view if exists v_def;
drop table if exists t_bare_level, t_bare_leaf, t_bare_cycle, t_paren_level, t_expr_leaf, t_expr_cycle, t_alter, t_ctas, t_ok;

evaluate 'Case 1: CREATE TABLE refuses DEFAULT LEVEL, CONNECT_BY_ISLEAF and CONNECT_BY_ISCYCLE; result = 3 errors, no table';
create table t_bare_level (id int, v int default level);
create table t_bare_leaf (id int, v int default connect_by_isleaf);
create table t_bare_cycle (id int, v int default connect_by_iscycle);
select count(*) from db_class where class_name in ('t_bare_level', 't_bare_leaf', 't_bare_cycle');

evaluate 'Case 2: a pseudo-column in parentheses or inside an expression is refused; result = 3 errors, no table';
create table t_paren_level (id int, v int default (level));
create table t_expr_leaf (id int, v int default (connect_by_isleaf + 0));
create table t_expr_cycle (id int, v varchar(10) default ('x' || connect_by_iscycle));
select count(*) from db_class where class_name in ('t_paren_level', 't_expr_leaf', 't_expr_cycle');

evaluate 'Case 3: ALTER TABLE ADD, MODIFY, CHANGE and ALTER COLUMN SET DEFAULT refuse it; result = 4 errors, columns unchanged';
create table t_alter (id int, v int default 1);
alter table t_alter add column w int default level;
alter table t_alter modify column v int default level;
alter table t_alter change column v v int default connect_by_isleaf;
alter table t_alter alter column v set default connect_by_iscycle;
select attr_name, default_value from db_attribute where class_name = 't_alter' order by attr_name;

evaluate 'Case 4: CREATE TABLE AS SELECT, a view column and ALTER TABLE ADD CLASS ATTRIBUTE refuse it; result = 3 errors, nothing created or added';
create table t_ctas (id int, v int default level) as select 1 as id;
create view v_def (a int default connect_by_isleaf) as select 1 as a;
alter table t_alter add class attribute ca int default connect_by_iscycle;
select count(*) from db_class where class_name in ('t_ctas', 'v_def');
select attr_name, attr_type from db_attribute where class_name = 't_alter' order by attr_name;

-- CREATE OR REPLACE: the procedures of this case are never created, so there is nothing to drop first
evaluate 'Case 5: a stored procedure parameter refuses DEFAULT LEVEL; result = 2 errors, no procedure';
create or replace procedure p_level_plcsql (a int default level) as begin null; end;
create or replace procedure p_level_java (a int default level) as language java name 'NoSuchClass.call(int)';
select count(*) from db_stored_procedure where sp_name in ('p_level_plcsql', 'p_level_java');

evaluate 'Case 6: other DEFAULTs are still accepted, a string literal level among them';
create table t_ok (id int, a varchar(10) default 'level', b int default (1 + 2), c int default -5);
insert into t_ok (id) values (1);
select id, a, b, c from t_ok order by id;
select attr_name, default_value from db_attribute where class_name = 't_ok' order by attr_name;

drop view if exists v_def;
drop table if exists t_bare_level, t_bare_leaf, t_bare_cycle, t_paren_level, t_expr_leaf, t_expr_cycle, t_alter, t_ctas, t_ok;
