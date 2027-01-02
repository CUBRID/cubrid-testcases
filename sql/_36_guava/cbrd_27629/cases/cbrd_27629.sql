/**
 *  This test case verifies CBRD-27629: collation names are accepted in any letter case, as charset
 *  names already are.
 *
 *  lang_get_collation_by_name compared names with strcmp, so COLLATE utf8_bin worked but
 *  COLLATE UTF8_BIN failed with Unknown collation. The fix compares
 *  them with strcasecmp. The COLLATE modifier, column, table and CAST collations, SET NAMES and the
 *  intl_collation parameter all look names up through this function.
 *
 *  Cases 1 to 8 check that the name is accepted, and Cases 2, 3, 5, 6 and 7 also that the named
 *  collation is applied: utf8_en_ci treats a and A as equal and utf8_en_cs does not. Case 9 checks
 *  that unknown names and charset mismatches still fail and that the refused table is not created.
 *  Cases 10 to 14 check other statements that name a collation in upper case, and the refusal of
 *  unknown names in them. The names are printed from the collation id, so
 *  collation(), SHOW CREATE TABLE and SHOW CREATE VIEW show the lowercase name. Only built-in
 *  collations are used, since LDML collations need a locale library.
 *
 *  Coverage:
 *    Case 1:  the reported query, COLLATE modifier with an upper case, quoted and mixed case name
 *    Case 2:  the collation named in upper case is applied to the comparison
 *    Case 3:  column collations, the reported CREATE TABLE
 *    Case 4:  table collation in CREATE TABLE and ALTER TABLE, column collation in ALTER ... MODIFY
 *    Case 5:  CAST with CHARSET and COLLATE
 *    Case 6:  COLLATE in a view definition and in ORDER BY
 *    Case 7:  the intl_collation parameter
 *    Case 8:  SET NAMES ... COLLATE
 *    Case 9:  unknown names and charset mismatches still fail
 *    Case 10: a charset introducer takes a collation in upper case, and a collation of another charset fails
 *    Case 11: ENUM and the CHARSET and COLLATE clauses of CREATE and ALTER TABLE take names in upper case
 *    Case 12: a trigger condition with a collation in upper case applies that collation when the trigger fires
 *    Case 13: intl_collation refuses an unknown name and keeps its value, and a name of another charset sets the charset of literals
 *    Case 14: an unknown name fails in a column, in CAST and in SET NAMES, and the session collation stays
 */

drop view if exists v1;
drop table if exists t1, t2, t3, t4, t5, t6, t7, t8;


evaluate 'Case 1: the reported query, COLLATE modifier with an upper case, quoted and mixed case name';
select collation ('a' collate utf8_bin);
select collation ('a' collate UTF8_BIN);
select collation ('a' collate 'UTF8_BIN');
select collation ('a' collate uTf8_bIn);


evaluate 'Case 2: the collation named in upper case is applied to the comparison';
select 'a' collate UTF8_EN_CI = 'A', 'a' collate UTF8_EN_CS = 'A', 'a' collate Utf8_En_Ci = 'A';


evaluate 'Case 3: column collations, the reported CREATE TABLE';
create table t1 (id int, c varchar(10) collate UTF8_EN_CI, d varchar(10) charset UTF8 collate Utf8_En_Cs);
insert into t1 values (1, 'a', 'a'), (2, 'A', 'A'), (3, 'b', 'b'), (4, 'B', 'B');
show create table t1;
select id from t1 where c = 'A' order by id;
select id from t1 where d = 'A' order by id;


evaluate 'Case 4: table collation in CREATE TABLE and ALTER TABLE, column collation in ALTER ... MODIFY';
create table t2 (c varchar(10)) collate UTF8_EN_CI;
show create table t2;
alter table t2 collate UTF8_BIN;
alter table t2 modify c varchar(10) collate UTF8_EN_CS;
show create table t2;


evaluate 'Case 5: CAST with CHARSET and COLLATE';
select collation (cast ('a' as varchar(10) charset utf8 collate UTF8_EN_CI));
select cast ('a' as varchar(10) charset utf8 collate UTF8_EN_CI) = 'A';


evaluate 'Case 6: COLLATE in a view definition and in ORDER BY';
-- the view and the ORDER BY read the rows that Case 3 inserted into t1
create view v1 as select id, c collate UTF8_BIN as c from t1;
show create view v1;
select c from v1 where c = 'A';
select c from t1 order by c collate UTF8_BIN, id;


-- Cases 7 and 8 keep one CAS, so that the session parameters they set apply to the next statements
--+ holdcas on;
evaluate 'Case 7: the intl_collation parameter';
set system parameters 'intl_collation=UTF8_EN_CI';
select collation ('a');
select 'a' = 'A';
set system parameters 'intl_collation=default';
select collation ('a');


evaluate 'Case 8: SET NAMES ... COLLATE';
set names utf8 collate UTF8_EN_CI;
select collation ('a');
set names utf8;
select collation ('a');
--+ holdcas off;


evaluate 'Case 9: unknown names and charset mismatches still fail';
select 'a' collate UTF8_XX;
select cast ('a' as varchar(10) charset utf8 collate ISO88591_BIN);
create table t3 (c varchar(10) charset utf8 collate ISO88591_BIN);
-- The two mismatches above fail with the same error code as an unknown name. The statement below
-- shows that ISO88591_BIN is found, so that the two errors come from the charset mismatch.
select collation (cast ('a' as varchar(10) charset iso88591 collate ISO88591_BIN));
select count (*) from db_class where class_name = 't3';


evaluate 'Case 10: a charset introducer takes a collation in upper case, and a collation of another charset fails';
select collation (_utf8'a' collate UTF8_EN_CI), _utf8'a' collate Utf8_En_Ci = 'A';
select collation (_iso88591'a' collate ISO88591_EN_CI), collation (_euckr'a' collate EUCKR_BIN);
-- expected error: the iso88591 literal cannot take a utf8 collation
select _iso88591'a' collate UTF8_BIN;


evaluate 'Case 11: ENUM and the CHARSET and COLLATE clauses of CREATE and ALTER TABLE take names in upper case';
create table t4 (id int, e enum ('a', 'B') collate UTF8_EN_CI);
insert into t4 values (1, 'A'), (2, 'b');
select id, e from t4 order by id;
create table t5 (c varchar(10)) charset utf8 collate UTF8_EN_CI;
show create table t5;
alter table t5 charset utf8 collate Utf8_En_Cs;
show create table t5;


evaluate 'Case 12: a trigger condition with a collation in upper case applies that collation when the trigger fires';
create table t6 (id int, c varchar(10) collate utf8_en_ci);
create table t7 (id int);
create trigger tr1 before insert on t6 if new.c collate UTF8_BIN = 'A' execute insert into t7 values (new.id);
insert into t6 values (1, 'a'), (2, 'A');
select id from t7 order by id;


-- Cases 13 and 14 keep one CAS, so that the session parameters they set apply to the next statements
--+ holdcas on;
evaluate 'Case 13: intl_collation refuses an unknown name and keeps its value, and a name of another charset sets the charset of literals';
set system parameters 'intl_collation=UTF8_EN_CI';
-- expected error: no collation has this name
set system parameters 'intl_collation=UTF8_XX';
select collation ('a');
set system parameters 'intl_collation=ISO88591_EN_CI';
select charset ('a'), collation ('a'), 'a' = 'A';
set system parameters 'intl_collation=default';
select charset ('a'), collation ('a');


evaluate 'Case 14: an unknown name fails in a column, in CAST and in SET NAMES, and the session collation stays';
-- expected error: no collation has this name, so the table is not created
create table t8 (c varchar(10) collate UTF8_XX);
select count (*) from db_class where class_name = 't8';
-- expected error: no collation has this name
select cast ('a' as varchar(10) collate UTF8_XX);
set names utf8 collate UTF8_EN_CI;
-- expected error: no collation has this name, so the session keeps utf8_en_ci
set names utf8 collate UTF8_XX;
select collation ('a');
set names utf8;
--+ holdcas off;


drop trigger tr1;
drop view v1;
drop table t1, t2, t4, t5, t6, t7;
