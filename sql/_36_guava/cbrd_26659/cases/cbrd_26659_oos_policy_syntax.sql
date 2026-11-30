/**
 *  This test case verifies CBRD-26659: syntax and context rules of the STORAGE clause of a column
 *
 *  A column definition takes STORAGE DEFAULT, PREFER_INLINE, PREFER_OUTLINE, FORCE_OUTLINE or
 *  FORCE_INLINE. The parser rejects any other form of the clause and a STORAGE clause on a SHARED or
 *  CLASS attribute. CREATE and ALTER reject a STORAGE clause on a VCLASS attribute, and PREFER_INLINE,
 *  PREFER_OUTLINE and FORCE_OUTLINE on a fixed-size type. Since CBRD-27259 a fixed-size type accepts
 *  STORAGE DEFAULT and FORCE_INLINE and keeps no policy. The policy words are not reserved words.
 *  The cases print the rows of t_ps_policy and its SHOW CREATE TABLE text, which names the policy of
 *  each column, so that a refused statement that changed the table shows in the answer file.
 *
 *  Coverage:
 *    Case 1:  STORAGE without a policy, with an unknown policy, a number or a quoted string is a syntax error
 *    Case 2:  MODIFY changes the policy of a VARCHAR column from FORCE_OUTLINE to FORCE_INLINE and keeps the rows
 *    Case 3:  STORAGE with an equals sign, and two STORAGE clauses in one column, are syntax errors
 *    Case 4:  a fixed-size column accepts STORAGE DEFAULT in CREATE, ADD, MODIFY and CHANGE and FORCE_INLINE in CREATE, and keeps no policy
 *    Case 5:  STORAGE DEFAULT on a SHARED, CLASS or VCLASS attribute is rejected with an error
 *    Case 6:  STORAGE PREFER_OUTLINE on a fixed-size, SHARED, CLASS or VCLASS attribute is rejected with an error
 *    Case 7:  STORAGE PREFER_INLINE on a fixed-size, SHARED, CLASS or VCLASS attribute is rejected with an error
 *    Case 8:  STORAGE FORCE_OUTLINE on a fixed-size, SHARED, CLASS or VCLASS attribute is rejected with an error
 *    Case 9:  the refused statements created no class and left the definition of t_ps_policy as Case 4 printed it
 *    Case 10: the same SHARED, CLASS and VCLASS attributes without STORAGE are accepted
 *    Case 11: the policy words name a table and its columns, and ADD and CHANGE take STORAGE among other column options
 */

drop table if exists t_ps_policy, t_ps_bad, force_outline;
drop view if exists t_ps_bad_view;

create table t_ps_policy (id int primary key, c varchar(100) storage force_outline, note int not null default 77);
insert into t_ps_policy values (1, 'head-middle-tail-one', 101), (2, 'head-middle-tail-two', 202);
show create table t_ps_policy;

evaluate 'Case 1: STORAGE without a policy, with an unknown policy, a number or a quoted string is a syntax error';
alter table t_ps_policy modify c varchar(100) storage;
alter table t_ps_policy modify c varchar(100) storage unknown_policy;
alter table t_ps_policy modify c varchar(100) storage 1;
alter table t_ps_policy modify c varchar(100) storage 'force_outline';
select id, c, note from t_ps_policy order by id;

evaluate 'Case 2: MODIFY changes the policy of a VARCHAR column from FORCE_OUTLINE to FORCE_INLINE and keeps the rows';
alter table t_ps_policy modify c varchar(100) storage force_inline;
select id, c, note from t_ps_policy order by id;
show create table t_ps_policy;

evaluate 'Case 3: STORAGE with an equals sign, and two STORAGE clauses in one column, are syntax errors';
alter table t_ps_policy modify c varchar(100) storage = force_outline;
alter table t_ps_policy modify c varchar(100) storage force_outline storage force_outline;
alter table t_ps_policy modify c varchar(100) storage prefer_inline storage force_outline;
alter table t_ps_policy modify c varchar(100) storage default storage prefer_outline;
select id, c, note from t_ps_policy order by id;

evaluate 'Case 4: a fixed-size column accepts STORAGE DEFAULT in CREATE, ADD, MODIFY and CHANGE and FORCE_INLINE in CREATE, and keeps no policy';
create table t_ps_bad (c int storage default);
show create table t_ps_bad;
drop table t_ps_bad;
create table t_ps_bad (c bit(128) storage default);
show create table t_ps_bad;
drop table t_ps_bad;
create table t_ps_bad (c int storage force_inline);
show create table t_ps_bad;
drop table t_ps_bad;
alter table t_ps_policy add fixed_col int storage default;
show create table t_ps_policy;
alter table t_ps_policy drop fixed_col;
alter table t_ps_policy modify note int storage default;
alter table t_ps_policy change note note int storage default;
select id, c, note from t_ps_policy order by id;
show create table t_ps_policy;

-- the parser refuses STORAGE on a SHARED or CLASS attribute while it parses the statement, and CREATE and ALTER
-- refuse STORAGE on a VCLASS attribute, and a policy other than DEFAULT and FORCE_INLINE on a fixed-size type, when they run.
-- Cases 5 to 8 expect each CREATE to be refused, so none of them drops t_ps_bad or t_ps_bad_view first: both were
-- dropped at the top of the file, and Case 9 checks that neither exists after those cases.
evaluate 'Case 5: STORAGE DEFAULT on a SHARED, CLASS or VCLASS attribute is rejected with an error';
create table t_ps_bad (c varchar(100) shared 'x' storage default);
create table t_ps_bad class attribute (c varchar(100) storage default);
create vclass t_ps_bad_view (c varchar(100) storage default);
alter table t_ps_policy add class attribute rejected_class varchar(100) storage default;
alter table t_ps_policy add rejected_shared varchar(100) shared 'new-shared' storage default;
select id, c, note from t_ps_policy order by id;

evaluate 'Case 6: STORAGE PREFER_OUTLINE on a fixed-size, SHARED, CLASS or VCLASS attribute is rejected with an error';
create table t_ps_bad (c int storage prefer_outline);
create table t_ps_bad (c bit(128) storage prefer_outline);
create table t_ps_bad (c varchar(100) shared 'x' storage prefer_outline);
create table t_ps_bad class attribute (c varchar(100) storage prefer_outline);
create vclass t_ps_bad_view (c varchar(100) storage prefer_outline);
alter table t_ps_policy add class attribute rejected_class varchar(100) storage prefer_outline;
alter table t_ps_policy add rejected_shared varchar(100) shared 'new-shared' storage prefer_outline;
alter table t_ps_policy add rejected int storage prefer_outline;
alter table t_ps_policy modify note int storage prefer_outline;
alter table t_ps_policy change note note int storage prefer_outline;
select id, c, note from t_ps_policy order by id;

evaluate 'Case 7: STORAGE PREFER_INLINE on a fixed-size, SHARED, CLASS or VCLASS attribute is rejected with an error';
create table t_ps_bad (c int storage prefer_inline);
create table t_ps_bad (c bit(128) storage prefer_inline);
create table t_ps_bad (c varchar(100) shared 'x' storage prefer_inline);
create table t_ps_bad class attribute (c varchar(100) storage prefer_inline);
create vclass t_ps_bad_view (c varchar(100) storage prefer_inline);
alter table t_ps_policy add class attribute rejected_class varchar(100) storage prefer_inline;
alter table t_ps_policy add rejected_shared varchar(100) shared 'new-shared' storage prefer_inline;
alter table t_ps_policy add rejected int storage prefer_inline;
alter table t_ps_policy modify note int storage prefer_inline;
alter table t_ps_policy change note note int storage prefer_inline;
select id, c, note from t_ps_policy order by id;

evaluate 'Case 8: STORAGE FORCE_OUTLINE on a fixed-size, SHARED, CLASS or VCLASS attribute is rejected with an error';
create table t_ps_bad (c int storage force_outline);
create table t_ps_bad (c bit(128) storage force_outline);
create table t_ps_bad (c varchar(100) shared 'x' storage force_outline);
create table t_ps_bad class attribute (c varchar(100) storage force_outline);
create vclass t_ps_bad_view (c varchar(100) storage force_outline);
alter table t_ps_policy add class attribute rejected_class varchar(100) storage force_outline;
alter table t_ps_policy add rejected_shared varchar(100) shared 'new-shared' storage force_outline;
alter table t_ps_policy add rejected int storage force_outline;
alter table t_ps_policy modify note int storage force_outline;
alter table t_ps_policy change note note int storage force_outline;
select id, c, note from t_ps_policy order by id;

evaluate 'Case 9: the refused statements created no class and left the definition of t_ps_policy as Case 4 printed it';
select count(*) from db_class where class_name in ('t_ps_bad', 't_ps_bad_view');
show create table t_ps_policy;

-- unlike Cases 5 to 8, no STORAGE clause: this case checks that the rest of each refused definition is valid
evaluate 'Case 10: the same SHARED, CLASS and VCLASS attributes without STORAGE are accepted';
create table t_ps_bad (c varchar(100) shared 'x');
show create table t_ps_bad;
drop table t_ps_bad;
create table t_ps_bad class attribute (c varchar(100));
show create table t_ps_bad;
drop table t_ps_bad;
create vclass t_ps_bad_view (c varchar(100));
select class_name from db_class where class_name = 't_ps_bad_view';
drop view t_ps_bad_view;
create table t_ps_bad (c int);
alter table t_ps_bad add class attribute rejected_class varchar(100);
alter table t_ps_bad add rejected_shared varchar(100) shared 'new-shared';
show create table t_ps_bad;
drop table t_ps_bad;

evaluate 'Case 11: the policy words name a table and its columns, and ADD and CHANGE take STORAGE among other column options';
create table force_outline (storage int, prefer_inline int, prefer_outline int, force_outline varchar(100) not null default 'seed' storage force_outline comment 'policy token');
insert into force_outline (storage, prefer_inline, prefer_outline, force_outline) values (7, 11, 13, 'identifier-value');
select storage, prefer_inline, prefer_outline, force_outline from force_outline;
alter table force_outline add extra varchar(100) storage prefer_inline default 'extra-value' not null;
select storage, force_outline, extra from force_outline;
alter table force_outline change extra extra_name varchar(120) comment 'kept' storage force_outline not null default 'new-default';
select storage, force_outline, extra_name from force_outline;
show create table force_outline;

drop table force_outline, t_ps_policy;
